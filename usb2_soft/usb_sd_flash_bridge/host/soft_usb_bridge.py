#!/usr/bin/env python3
"""Reference host utility for the usb_sd_flash_bridge USB2.0 demo.

The device enumerates as VID:PID 359F:2011 (vendor-specific interface 0)
with three bulk endpoint pairs:

  EP1  OUT 0x01 / IN 0x81  SD card raw-LBA bridge
  EP2  OUT 0x02 / IN 0x82  Flash B SPI bridge
  EP15 OUT 0x0F / IN 0x8F  Flash A SPI bridge (configuration flash)

The host framing is a 16-byte little-endian header (MAGIC "SU", OPCODE,
FLAGS, SEQ, ADDR, LEN, AUX) optionally followed by LEN payload bytes; the
device answers with a 12-byte header (MAGIC "SU", OPCODE, STATUS, SEQ, LEN,
AUX) followed by LEN body bytes.  See docs/endpoint-protocol.md.

Requirements: Python 3.8+ and PyUSB with a libusb backend
(`python3 -m pip install pyusb`).  On Linux, grant access to the device
with root, a udev rule, or an appropriate user/group permission.

Examples:
  python3 soft_usb_bridge.py info
  python3 soft_usb_bridge.py flash-id --ep 2
  python3 soft_usb_bridge.py flash-read --ep 2 --addr 0 --len 16
  python3 soft_usb_bridge.py flash-write --ep 2 --addr 0x1000 --in data.bin
  python3 soft_usb_bridge.py sd-init
  python3 soft_usb_bridge.py sd-width --bits 4
  python3 soft_usb_bridge.py sd-read --lba 0 --count 1 --out lba0.bin

Flash A (EP15) can overwrite the FPGA configuration image; write/erase
operations on EP15 additionally require --allow-flash-a.
"""

import argparse
import hashlib
import os
import struct
import sys

try:
    import usb.core
    import usb.util
except ImportError as exc:  # pragma: no cover - dependency check
    sys.stderr.write("error: PyUSB is required (python3 -m pip install pyusb)\n")
    raise SystemExit(1) from exc

VID = 0x359F
PID = 0x2011

MAGIC = b"SU"
ENDPOINTS = {
    1: (0x01, 0x81),
    2: (0x02, 0x82),
    15: (0x0F, 0x8F),
}

# Flash bridge (EP2 = Flash B, EP15 = Flash A)
FLASH_GET_ID = 0x01
FLASH_CAPS = 0x02
FLASH_ERASE_SECTOR = 0x10
FLASH_PAGE_PROGRAM = 0x11
FLASH_WRITE_STREAM = 0x12
FLASH_READ = 0x13
FLASH_ERASE_BLOCK = 0x14
FLASH_STATUS = 0x20
FLASH_COMMIT = 0x7F

FLASH_READ_MAX = 16372
FLASH_STREAM_MAX = 2048
FLASH_SECTOR_SIZE = 4096
FLASH_BLOCK_SIZE = 65536

FLASH_STATUS_NAMES = {
    0x00: "OK",
    0x01: "BAD_CMD",
    0x02: "BAD_ARG",
    0x03: "WIP_TIMEOUT",
}

# SD bridge (EP1)
SD_INIT = 0x01
SD_READ_BLOCK = 0x30
SD_READ_BLOCKS = 0x31
SD_WRITE_BLOCK = 0x40
SD_WRITE_BLOCKS = 0x41
SD_SET_BLKLEN = 0x50
SD_SET_WIDTH = 0x51
SD_STATUS = 0x60
SD_DIAG_BUSY = 0x61
SD_COMMIT = 0x7F

SD_BLOCK_SIZE = 512
SD_MULTIBLOCK_CAP = 16

SD_STATUS_NAMES = {
    0x00: "OK",
    0x01: "BAD_CMD",
    0x02: "BAD_ARG",
    0x03: "DEV_ERR",
}


class BridgeError(RuntimeError):
    """Protocol or USB transport failure."""


class Response:
    __slots__ = ("status", "body", "aux")

    def __init__(self, status, body, aux):
        self.status = status
        self.body = body
        self.aux = aux


def auto_int(value):
    """Parse decimal or 0x-prefixed integer arguments."""
    try:
        return int(value, 0)
    except ValueError as exc:
        raise argparse.ArgumentTypeError(f"invalid integer: {value!r}") from exc


def is_timeout(exc):
    errno = getattr(exc, "errno", None)
    if errno == 110:
        return True
    name = exc.__class__.__name__.lower()
    return "timeout" in name or "timed out" in str(exc).lower()


def find_devices():
    try:
        devs = usb.core.find(find_all=True, idVendor=VID, idProduct=PID)
    except usb.core.USBError as exc:
        raise BridgeError(f"USB enumeration failed: {exc}") from exc
    return list(devs or [])


def open_bridge(ep_number, timeout_ms):
    if ep_number not in ENDPOINTS:
        raise BridgeError(f"unsupported endpoint pair EP{ep_number}")
    devs = find_devices()
    if not devs:
        raise BridgeError(f"device {VID:04x}:{PID:04x} not found")
    if len(devs) > 1:
        raise BridgeError(
            f"found {len(devs)} devices with ID {VID:04x}:{PID:04x}; "
            "disconnect the others before using this utility"
        )
    dev = devs[0]
    ep_out_addr, ep_in_addr = ENDPOINTS[ep_number]
    try:
        cfg = dev.get_active_configuration()
    except usb.core.USBError as exc:
        raise BridgeError(f"cannot read USB configuration: {exc}") from exc
    if cfg is None:
        try:
            dev.set_configuration()
            cfg = dev.get_active_configuration()
        except usb.core.USBError as exc:
            raise BridgeError(f"cannot configure USB device: {exc}") from exc
    intf = None
    ep_out = ep_in = None
    for candidate in cfg:
        found_out = usb.util.find_descriptor(
            candidate, bEndpointAddress=ep_out_addr
        )
        found_in = usb.util.find_descriptor(
            candidate, bEndpointAddress=ep_in_addr
        )
        if found_out is not None and found_in is not None:
            intf, ep_out, ep_in = candidate, found_out, found_in
            break
    if intf is None:
        raise BridgeError(
            f"endpoint pair {ep_out_addr:#04x}/{ep_in_addr:#04x} not found "
            "in the active USB configuration"
        )
    try:
        usb.util.claim_interface(dev, intf.bInterfaceNumber)
    except usb.core.USBError as exc:
        raise BridgeError(
            f"cannot claim USB interface {intf.bInterfaceNumber}: {exc}"
        ) from exc
    return Bridge(dev, intf.bInterfaceNumber, ep_out_addr, ep_in_addr,
                  ep_number, timeout_ms)


class Bridge:
    def __init__(self, dev, interface, ep_out, ep_in, ep_number, timeout_ms):
        self.dev = dev
        self.interface = interface
        self.ep_out = ep_out
        self.ep_in = ep_in
        self.ep_number = ep_number
        self.timeout_ms = timeout_ms
        self.seq = 0

    def close(self):
        try:
            usb.util.release_interface(self.dev, self.interface)
        except usb.core.USBError:
            pass
        try:
            usb.util.dispose_resources(self.dev)
        except usb.core.USBError:
            pass

    def _write_all(self, data, timeout_ms):
        written = 0
        while written < len(data):
            try:
                n = self.dev.write(
                    self.ep_out, data[written:], timeout=timeout_ms
                )
            except usb.core.USBError as exc:
                raise BridgeError(f"USB write error on EP{self.ep_number}: {exc}") from exc
            if not n:
                raise BridgeError("USB write returned 0 bytes")
            written += n

    def _read_exact(self, want, timeout_ms, label="response"):
        if want <= 0:
            return b""
        data = bytearray()
        grace = 2
        while len(data) < want:
            size = min(want - len(data), 16384)
            try:
                chunk = self.dev.read(self.ep_in, size, timeout=timeout_ms)
            except usb.core.USBError as exc:
                if is_timeout(exc) and data and grace > 0:
                    grace -= 1
                    try:
                        chunk = self.dev.read(
                            self.ep_in, size, timeout=min(timeout_ms, 500)
                        )
                    except usb.core.USBError as exc2:
                        raise BridgeError(
                            f"{label}: short response ({len(data)}/{want} bytes): {exc2}"
                        ) from exc2
                elif is_timeout(exc):
                    raise BridgeError(
                        f"{label}: timeout waiting for data ({len(data)}/{want} bytes)"
                    ) from exc
                else:
                    raise BridgeError(f"{label}: USB read error: {exc}") from exc
            if not chunk:
                raise BridgeError(
                    f"{label}: empty USB read ({len(data)}/{want} bytes)"
                )
            data.extend(bytes(chunk))
        return bytes(data)

    def drain(self, timeout_ms=150, max_reads=64):
        """Discard stale bytes left on the IN endpoint (bounded)."""
        dropped = 0
        for _ in range(max_reads):
            try:
                chunk = self.dev.read(self.ep_in, 4096, timeout=timeout_ms)
            except usb.core.USBError:
                break
            if not chunk:
                break
            dropped += len(chunk)
        return dropped

    def command(self, op, addr=0, length=0, aux=0, payload=None, timeout_ms=None):
        timeout = self.timeout_ms if timeout_ms is None else timeout_ms
        if payload is not None and len(payload) != length:
            raise BridgeError(
                f"payload length {len(payload)} does not match header length {length}"
            )
        self.seq = (self.seq + 1) & 0xFFFF
        header = struct.pack(
            "<2sBBHIHI",
            MAGIC,
            op & 0xFF,
            0,
            self.seq,
            addr & 0xFFFFFFFF,
            length & 0xFFFF,
            aux & 0xFFFFFFFF,
        )
        self._write_all(header + (payload or b""), timeout)
        raw = self._read_exact(12, timeout, "response header")
        magic, rop, status, rseq, rlen, raux = struct.unpack("<2sBBHHI", raw)
        if magic != MAGIC:
            raise BridgeError(f"bad response magic {magic!r}")
        if rop != (op & 0xFF):
            raise BridgeError(
                f"opcode desync: sent 0x{op & 0xff:02x}, got 0x{rop:02x}"
            )
        if rseq != self.seq:
            raise BridgeError(
                f"sequence desync: sent {self.seq}, got {rseq}"
            )
        body = self._read_exact(rlen, timeout, "response body") if rlen else b""
        return Response(status, body, raux)


def sd_error_text(resp):
    name = SD_STATUS_NAMES.get(resp.status, "UNKNOWN")
    fail_step = (resp.aux >> 16) & 0xFF
    fail_status = resp.aux & 0xFFFF
    return (
        f"status=0x{resp.status:02x} ({name}) "
        f"fail_step=0x{fail_step:02x} fail_status=0x{fail_status:04x}"
    )


def flash_error_text(resp):
    name = FLASH_STATUS_NAMES.get(resp.status, "UNKNOWN")
    return f"status=0x{resp.status:02x} ({name})"


def decode_sd_status(body):
    if len(body) != 4:
        raise BridgeError(f"SD status body is {len(body)} bytes (expected 4)")
    last_r1, flags, ocr_hi, ocr_lo = body
    return {
        "last_r1": last_r1,
        "sd_cd_n": (flags >> 7) & 1,
        "wr_crc_fail": (flags >> 4) & 1,
        "card_hc": flags & 1,
        "ocr_low16": (ocr_hi << 8) | ocr_lo,
    }


def format_sd_status(body):
    s = decode_sd_status(body)
    present = "yes" if s["sd_cd_n"] == 0 else "no"
    return (
        f"last_r1=0x{s['last_r1']:02x} card_present={present} "
        f"card_hc={s['card_hc']} crc_fail={s['wr_crc_fail']} "
        f"ocr_low16=0x{s['ocr_low16']:04x}"
    )


def decode_sd_diag(body):
    if len(body) != 20 or body[0] != 0xA5:
        raise BridgeError(
            f"unexpected SD diagnostic body (len={len(body)}, "
            f"magic=0x{body[0] if body else 0:02x})"
        )
    flags = body[1]
    return {
        "sticky": bool(flags & 0x08),
        "sd_cd_n": (flags >> 2) & 1,
        "card_hc": (flags >> 1) & 1,
        "init_done": bool(flags & 0x01),
        "csr_wr_count": int.from_bytes(body[2:6], "little"),
        "fail_step": body[6],
        "last_err": body[7],
        "last_r1": body[8],
        "card_detect": body[9] & 1,
    }


def parse_blocks_aux(aux, nblocks):
    """Validate the 0x31/0x41 success AUX layout."""
    blocks = (aux >> 8) & 0xFF
    events = (aux >> 4) & 0xF
    low = aux & 0xF
    upper = (aux >> 16) & 0xFFFF
    mirror = aux <= 0xF
    if mirror:
        ok = upper == 0 and nblocks == 1
    else:
        ok = upper == 0 and low == 0 and blocks == nblocks
    return ok, blocks, events, low, upper


def require_sd_ok(resp, what):
    if resp.status != 0:
        raise BridgeError(f"{what}: {sd_error_text(resp)}")


def require_flash_ok(resp, what):
    if resp.status != 0:
        raise BridgeError(f"{what}: {flash_error_text(resp)}")


def sd_diag(bridge, timeout_ms=2000):
    try:
        resp = bridge.command(SD_DIAG_BUSY, timeout_ms=min(bridge.timeout_ms, timeout_ms))
    except BridgeError:
        return None
    if resp.status != 0:
        return None
    try:
        return decode_sd_diag(resp.body)
    except BridgeError:
        return None


def sd_init(bridge, timeout_ms):
    resp = bridge.command(SD_INIT, timeout_ms=max(timeout_ms, 15000))
    require_sd_ok(resp, "SD_INIT")
    return resp.body


def sd_set_width(bridge, bits, timeout_ms):
    addr = 0 if bits == 1 else 2
    resp = bridge.command(SD_SET_WIDTH, addr=addr, timeout_ms=timeout_ms)
    require_sd_ok(resp, f"SET_WIDTH({bits}-bit)")
    return resp.body


def sd_status(bridge, timeout_ms):
    resp = bridge.command(SD_STATUS, timeout_ms=timeout_ms)
    require_sd_ok(resp, "SD STATUS")
    return resp.body


def sd_read_chunk(bridge, lba, nblocks, timeout_ms):
    if nblocks == 1:
        resp = bridge.command(
            SD_READ_BLOCK, addr=lba, length=SD_BLOCK_SIZE, timeout_ms=timeout_ms
        )
        if resp.status != 0:
            raise SurfaceError(
                f"READ_BLOCK LBA {lba}: {sd_error_text(resp)}"
            )
        if len(resp.body) != SD_BLOCK_SIZE:
            raise BridgeError(
                f"READ_BLOCK LBA {lba}: body {len(resp.body)} bytes (expected 512)"
            )
        return resp.body
    length = SD_BLOCK_SIZE * nblocks
    resp = bridge.command(
        SD_READ_BLOCKS, addr=lba, length=length, timeout_ms=timeout_ms
    )
    if resp.status != 0:
        # A status error is a device-reported fault; do not retry blindly.
        raise SurfaceError(
            f"READ_BLOCKS LBA {lba} x{nblocks}: {sd_error_text(resp)}"
        )
    ok, blocks, events, low, upper = parse_blocks_aux(resp.aux, nblocks)
    if not ok or not (events & 1):
        raise SurfaceError(
            f"READ_BLOCKS LBA {lba} x{nblocks}: unexpected success AUX "
            f"0x{resp.aux:08x} (blocks={blocks} events=0x{events:x} "
            f"low=0x{low:x} upper=0x{upper:04x})"
        )
    if len(resp.body) != length:
        raise BridgeError(
            f"READ_BLOCKS LBA {lba} x{nblocks}: body {len(resp.body)} bytes "
            f"(expected {length})"
        )
    return resp.body


class SurfaceError(BridgeError):
    """Device-reported SD fault (not a transport fault; do not auto-retry)."""


def sd_read_with_retry(bridge, lba, nblocks, timeout_ms, retries):
    attempt = 0
    while True:
        try:
            return sd_read_chunk(bridge, lba, nblocks, timeout_ms)
        except SurfaceError:
            raise
        except BridgeError as exc:
            if attempt >= retries:
                raise BridgeError(
                    f"READ_BLOCKS LBA {lba} x{nblocks} failed after "
                    f"{attempt + 1} attempt(s): {exc}"
                ) from exc
            attempt += 1
            dropped = bridge.drain()
            diag = sd_diag(bridge)
            if diag is None:
                raise BridgeError(
                    f"{exc}; SD bridge diagnostic read failed after draining "
                    f"{dropped} bytes (reset the USB device and run sd-init)"
                ) from exc
            if diag["sticky"] or diag["fail_step"]:
                raise BridgeError(
                    f"{exc}; SD bridge reports sticky fault "
                    f"(sticky={int(diag['sticky'])} "
                    f"fail_step=0x{diag['fail_step']:02x}); reset the USB "
                    "device (replug) and run sd-init again"
                ) from exc
            sys.stderr.write(
                f"note: transport fault ({exc}); drained {dropped} bytes, "
                f"retrying (attempt {attempt}/{retries})\n"
            )


def sd_write_chunk(bridge, lba, data, nblocks, timeout_ms):
    if nblocks == 1:
        resp = bridge.command(
            SD_WRITE_BLOCK,
            addr=lba,
            length=SD_BLOCK_SIZE,
            payload=data,
            timeout_ms=timeout_ms,
        )
        require_sd_ok(resp, f"WRITE_BLOCK LBA {lba}")
        if len(resp.body) != 4:
            raise BridgeError(
                f"WRITE_BLOCK LBA {lba}: body {len(resp.body)} bytes (expected 4)"
            )
        return resp.body
    length = SD_BLOCK_SIZE * nblocks
    resp = bridge.command(
        SD_WRITE_BLOCKS,
        addr=lba,
        length=length,
        payload=data,
        timeout_ms=timeout_ms,
    )
    require_sd_ok(resp, f"WRITE_BLOCKS LBA {lba} x{nblocks}")
    ok, blocks, events, low, upper = parse_blocks_aux(resp.aux, nblocks)
    if not ok:
        raise BridgeError(
            f"WRITE_BLOCKS LBA {lba} x{nblocks}: unexpected success AUX "
            f"0x{resp.aux:08x} (blocks={blocks} events=0x{events:x} "
            f"low=0x{low:x} upper=0x{upper:04x})"
        )
    if len(resp.body) != 4:
        raise BridgeError(
            f"WRITE_BLOCKS LBA {lba} x{nblocks}: body {len(resp.body)} bytes "
            "(expected 4)"
        )
    return resp.body


def flash_read_chunk(bridge, addr, length, timeout_ms):
    resp = bridge.command(
        FLASH_READ, addr=addr, length=length, timeout_ms=timeout_ms
    )
    require_flash_ok(resp, f"READ at 0x{addr:06x} len {length}")
    if len(resp.body) != length:
        raise BridgeError(
            f"READ at 0x{addr:06x}: body {len(resp.body)} bytes "
            f"(expected {length})"
        )
    return resp.body


def flash_read_all(bridge, addr, length, timeout_ms):
    out = bytearray()
    offset = 0
    while offset < length:
        n = min(length - offset, FLASH_READ_MAX)
        out.extend(flash_read_chunk(bridge, addr + offset, n, timeout_ms))
        offset += n
    return bytes(out)


def print_info():
    devs = find_devices()
    if not devs:
        print(f"no device {VID:04x}:{PID:04x} found")
        return 1
    print(f"found {len(devs)} device(s) {VID:04x}:{PID:04x}")
    for dev in devs:
        def safe(attr):
            try:
                value = getattr(dev, attr)
            except Exception:  # descriptor read can fail on some kernels
                return "?"
            return value if value not in (None, "") else "?"

        print(f"  bus {safe('bus')} address {safe('address')} "
              f"speed {safe('speed')} bcdUSB {safe('bcdUSB')}")
        print(f"  manufacturer: {safe('manufacturer')}")
        print(f"  product:      {safe('product')}")
        print(f"  serial:       {safe('serial_number')}")
        try:
            cfg = dev.get_active_configuration()
        except usb.core.USBError as exc:
            print(f"  configuration: unavailable ({exc})")
            continue
        if cfg is None:
            print("  configuration: none (not configured)")
            continue
        for intf in cfg:
            print(
                f"  interface {intf.bInterfaceNumber}: class "
                f"0x{intf.bInterfaceClass:02x} subclass "
                f"0x{intf.bInterfaceSubClass:02x} protocol "
                f"0x{intf.bInterfaceProtocol:02x}"
            )
            for ep in intf:
                print(
                    f"    endpoint 0x{ep.bEndpointAddress:02x} "
                    f"maxpacket {ep.wMaxPacketSize} "
                    f"attributes 0x{ep.bmAttributes:02x}"
                )
    return 0


def cmd_flash_id(args):
    bridge = open_bridge(args.ep, args.timeout_ms)
    try:
        resp = bridge.command(FLASH_GET_ID, timeout_ms=args.timeout_ms)
        require_flash_ok(resp, "GET_ID")
        if len(resp.body) != 3:
            raise BridgeError(f"GET_ID body is {len(resp.body)} bytes (expected 3)")
        print(f"EP{args.ep} JEDEC ID: " + " ".join(f"{b:02X}" for b in resp.body))
    finally:
        bridge.close()
    return 0


def cmd_flash_caps(args):
    bridge = open_bridge(args.ep, args.timeout_ms)
    try:
        resp = bridge.command(FLASH_CAPS, timeout_ms=args.timeout_ms)
        require_flash_ok(resp, "FLASH_CAPS")
        body = resp.body
        if len(body) != 8 or body[:3] != b"SUC":
            raise BridgeError(f"unexpected FLASH_CAPS body: {body.hex(' ')}")
        version = f"{body[3]}.{body[4]}"
        caps = body[5] | (body[6] << 8)
        names = []
        if caps & 0x1:
            names.append("erase-block")
        if caps & 0x2:
            names.append("device-managed-wip")
        if caps & 0x4:
            names.append("write-stream")
        print(
            f"EP{args.ep} caps: version {version} caps=0x{caps:04x}"
            + (f" ({', '.join(names)})" if names else "")
        )
    finally:
        bridge.close()
    return 0


def cmd_flash_status(args):
    bridge = open_bridge(args.ep, args.timeout_ms)
    try:
        resp = bridge.command(FLASH_STATUS, timeout_ms=args.timeout_ms)
        require_flash_ok(resp, "STATUS")
        if len(resp.body) != 1:
            raise BridgeError(f"STATUS body is {len(resp.body)} bytes (expected 1)")
        sr = resp.body[0]
        print(f"EP{args.ep} status register: 0x{sr:02x} (WIP={sr & 1})")
    finally:
        bridge.close()
    return 0


def cmd_flash_read(args):
    if args.length <= 0:
        raise BridgeError("--len must be > 0")
    if args.addr < 0 or args.addr + args.length > 0x1000000:
        raise BridgeError("read range must stay inside the 24-bit flash address space")
    if not args.out and args.length > 256:
        raise BridgeError("refusing to print more than 256 bytes; use --out FILE")
    bridge = open_bridge(args.ep, args.timeout_ms)
    try:
        data = flash_read_all(bridge, args.addr, args.length, args.timeout_ms)
    finally:
        bridge.close()
    if args.out:
        with open(args.out, "wb") as handle:
            handle.write(data)
        print(
            f"EP{args.ep} read {len(data)} bytes from 0x{args.addr:06x} -> "
            f"{args.out} sha256={hashlib.sha256(data).hexdigest()}"
        )
    else:
        print(f"EP{args.ep} read {len(data)} bytes from 0x{args.addr:06x}:")
        for off in range(0, len(data), 16):
            chunk = data[off:off + 16]
            print(f"  {args.addr + off:06x}: " + " ".join(f"{b:02x}" for b in chunk))
    return 0


def guard_flash_a_write(args):
    if args.ep == 15 and not getattr(args, "allow_flash_a", False):
        raise BridgeError(
            "refusing to modify Flash A (EP15) without --allow-flash-a; "
            "Flash A holds the FPGA configuration image"
        )


def cmd_flash_erase_sector(args):
    guard_flash_a_write(args)
    if args.addr < 0 or args.addr > 0xFFFFFF or args.addr % FLASH_SECTOR_SIZE:
        raise BridgeError("--addr must be a 4 KiB aligned 24-bit flash address")
    bridge = open_bridge(args.ep, args.timeout_ms)
    try:
        resp = bridge.command(
            FLASH_ERASE_SECTOR, addr=args.addr, timeout_ms=args.timeout_ms
        )
        require_flash_ok(resp, f"ERASE_SECTOR 0x{args.addr:06x}")
        print(f"EP{args.ep} erased 4 KiB sector at 0x{args.addr:06x}")
    finally:
        bridge.close()
    return 0


def cmd_flash_erase_block(args):
    guard_flash_a_write(args)
    if args.addr < 0 or args.addr > 0xFFFFFF or args.addr % FLASH_BLOCK_SIZE:
        raise BridgeError("--addr must be a 64 KiB aligned 24-bit flash address")
    bridge = open_bridge(args.ep, args.timeout_ms)
    try:
        resp = bridge.command(
            FLASH_ERASE_BLOCK, addr=args.addr, timeout_ms=args.timeout_ms
        )
        require_flash_ok(resp, f"ERASE_BLOCK 0x{args.addr:06x}")
        print(f"EP{args.ep} erased 64 KiB block at 0x{args.addr:06x}")
    finally:
        bridge.close()
    return 0


def cmd_flash_write(args):
    guard_flash_a_write(args)
    with open(args.input, "rb") as handle:
        data = handle.read()
    if not data:
        raise BridgeError("input file is empty")
    if args.addr < 0 or args.addr % 256:
        raise BridgeError("--addr must be 256-byte aligned")
    if args.addr + len(data) > 0x1000000:
        raise BridgeError("write range must stay inside the 24-bit flash address space")
    if args.erase == "block":
        if args.addr % FLASH_BLOCK_SIZE or len(data) % FLASH_BLOCK_SIZE:
            raise BridgeError(
                "--erase block requires a 64 KiB aligned address and file length"
            )
    bridge = open_bridge(args.ep, args.timeout_ms)
    try:
        if args.erase == "sector":
            start = args.addr - (args.addr % FLASH_SECTOR_SIZE)
            end = args.addr + len(data)
            end = ((end + FLASH_SECTOR_SIZE - 1) // FLASH_SECTOR_SIZE) * FLASH_SECTOR_SIZE
            count = (end - start) // FLASH_SECTOR_SIZE
            for sector in range(start, end, FLASH_SECTOR_SIZE):
                resp = bridge.command(
                    FLASH_ERASE_SECTOR, addr=sector, timeout_ms=args.timeout_ms
                )
                require_flash_ok(resp, f"ERASE_SECTOR 0x{sector:06x}")
            print(
                f"EP{args.ep} erased {count} x 4 KiB sector(s) covering "
                f"0x{start:06x}..0x{end - 1:06x}"
            )
        elif args.erase == "block":
            for block in range(args.addr, args.addr + len(data), FLASH_BLOCK_SIZE):
                resp = bridge.command(
                    FLASH_ERASE_BLOCK, addr=block, timeout_ms=args.timeout_ms
                )
                require_flash_ok(resp, f"ERASE_BLOCK 0x{block:06x}")
            print(
                f"EP{args.ep} erased {len(data) // FLASH_BLOCK_SIZE} x 64 KiB "
                f"block(s) at 0x{args.addr:06x}"
            )
        offset = 0
        while offset < len(data):
            chunk = data[offset:offset + FLASH_STREAM_MAX]
            resp = bridge.command(
                FLASH_WRITE_STREAM,
                addr=args.addr + offset,
                length=len(chunk),
                payload=chunk,
                timeout_ms=args.timeout_ms,
            )
            require_flash_ok(resp, f"WRITE_STREAM 0x{args.addr + offset:06x}")
            offset += len(chunk)
        print(
            f"EP{args.ep} wrote {len(data)} bytes at 0x{args.addr:06x} "
            f"sha256={hashlib.sha256(data).hexdigest()}"
        )
    finally:
        bridge.close()
    return 0


def cmd_flash_verify(args):
    with open(args.input, "rb") as handle:
        expected = handle.read()
    if not expected:
        raise BridgeError("input file is empty")
    if args.addr < 0 or args.addr + len(expected) > 0x1000000:
        raise BridgeError("verify range must stay inside the 24-bit flash address space")
    bridge = open_bridge(args.ep, args.timeout_ms)
    try:
        offset = 0
        while offset < len(expected):
            n = min(FLASH_READ_MAX, len(expected) - offset)
            got = flash_read_chunk(bridge, args.addr + offset, n, args.timeout_ms)
            if got != expected[offset:offset + n]:
                for i, (a, b) in enumerate(zip(got, expected[offset:offset + n])):
                    if a != b:
                        raise BridgeError(
                            f"VERIFY MISMATCH at 0x{args.addr + offset + i:06x}: "
                            f"flash=0x{a:02x} file=0x{b:02x}"
                        )
            offset += n
    finally:
        bridge.close()
    print(
        f"EP{args.ep} VERIFY MATCH {len(expected)} bytes at "
        f"0x{args.addr:06x} sha256={hashlib.sha256(expected).hexdigest()}"
    )
    return 0


def cmd_sd_init(args):
    bridge = open_bridge(1, args.timeout_ms)
    try:
        body = sd_init(bridge, args.timeout_ms)
        print(f"SD init OK: {format_sd_status(body)}")
    finally:
        bridge.close()
    return 0


def cmd_sd_status(args):
    bridge = open_bridge(1, args.timeout_ms)
    try:
        body = sd_status(bridge, args.timeout_ms)
        print(f"SD status: {format_sd_status(body)}")
    finally:
        bridge.close()
    return 0


def cmd_sd_diag(args):
    bridge = open_bridge(1, args.timeout_ms)
    try:
        resp = bridge.command(SD_DIAG_BUSY, timeout_ms=args.timeout_ms)
        require_sd_ok(resp, "DIAG_BUSY")
        d = decode_sd_diag(resp.body)
        print(
            "SD diag: "
            f"init_done={int(d['init_done'])} "
            f"card_hc={d['card_hc']} "
            f"sd_cd_n={d['sd_cd_n']} "
            f"sticky={int(d['sticky'])} "
            f"csr_wr_count={d['csr_wr_count']} "
            f"fail_step=0x{d['fail_step']:02x} "
            f"last_err=0x{d['last_err']:02x} "
            f"last_r1=0x{d['last_r1']:02x} "
            f"card_detect={d['card_detect']}"
        )
    finally:
        bridge.close()
    return 0


def cmd_sd_width(args):
    bridge = open_bridge(1, args.timeout_ms)
    try:
        body = sd_set_width(bridge, args.bits, args.timeout_ms)
        print(f"SD width set to {args.bits}-bit: {format_sd_status(body)}")
    finally:
        bridge.close()
    return 0


def cmd_sd_read(args):
    if args.count <= 0:
        raise BridgeError("--count must be > 0")
    if not 1 <= args.blocks <= SD_MULTIBLOCK_CAP:
        raise BridgeError(f"--blocks must be 1..{SD_MULTIBLOCK_CAP}")
    if args.retry < 0:
        raise BridgeError("--retry must be >= 0")
    if args.lba < 0 or args.lba + args.count > 0x100000000:
        raise BridgeError("LBA range out of bounds")
    if not args.out and args.count > 1:
        raise BridgeError("refusing to print more than one block; use --out FILE")
    bridge = open_bridge(1, args.timeout_ms)
    try:
        out_handle = open(args.out, "wb") if args.out else None
        digest = hashlib.sha256()
        collected = bytearray()
        remaining = args.count
        lba = args.lba
        try:
            while remaining > 0:
                n = min(args.blocks, remaining)
                data = sd_read_with_retry(
                    bridge, lba, n, args.timeout_ms, args.retry
                )
                digest.update(data)
                if out_handle:
                    out_handle.write(data)
                    out_handle.flush()
                else:
                    collected.extend(data)
                lba += n
                remaining -= n
        finally:
            if out_handle:
                out_handle.close()
    finally:
        bridge.close()
    if args.out:
        print(
            f"Read {args.count} block(s) from LBA {args.lba} -> {args.out} "
            f"sha256={digest.hexdigest()}"
        )
    else:
        print(f"Read {args.count} block(s) from LBA {args.lba}:")
        for off in range(0, len(collected), 16):
            chunk = collected[off:off + 16]
            print(f"  {off:04x}: " + " ".join(f"{b:02x}" for b in chunk))
        print(f"sha256={digest.hexdigest()}")
    return 0


def cmd_sd_write(args):
    if args.blocks < 1 or args.blocks > SD_MULTIBLOCK_CAP:
        raise BridgeError(f"--blocks must be 1..{SD_MULTIBLOCK_CAP}")
    with open(args.input, "rb") as handle:
        data = handle.read()
    if not data or len(data) % SD_BLOCK_SIZE:
        raise BridgeError("input file must be a non-empty multiple of 512 bytes")
    count = len(data) // SD_BLOCK_SIZE
    if args.lba < 0 or args.lba + count > 0x100000000:
        raise BridgeError("LBA range out of bounds")
    bridge = open_bridge(1, args.timeout_ms)
    try:
        offset = 0
        block = 0
        while block < count:
            n = min(args.blocks, count - block)
            chunk = data[offset:offset + n * SD_BLOCK_SIZE]
            sd_write_chunk(bridge, args.lba + block, chunk, n, args.timeout_ms)
            offset += len(chunk)
            block += n
    finally:
        bridge.close()
    print(
        f"Wrote {count} block(s) at LBA {args.lba} "
        f"sha256={hashlib.sha256(data).hexdigest()}"
    )
    return 0


def build_parser():
    parser = argparse.ArgumentParser(
        description="Reference host utility for the usb_sd_flash_bridge demo",
    )
    common = argparse.ArgumentParser(add_help=False)
    common.add_argument(
        "--timeout-ms",
        type=int,
        default=6000,
        help="USB transfer timeout in milliseconds (default: 6000)",
    )
    sub = parser.add_subparsers(dest="command", required=True)

    def add(name, func, help_text):
        p = sub.add_parser(name, parents=[common], help=help_text)
        p.set_defaults(func=func)
        return p

    add("info", lambda args: print_info(), "list the USB device and endpoints")

    flash_ep = dict(choices=(2, 15), type=int, required=True,
                    help="2 = Flash B, 15 = Flash A")

    p = add("flash-id", cmd_flash_id, "read the flash JEDEC ID")
    p.add_argument("--ep", **flash_ep)
    p = add("flash-caps", cmd_flash_caps, "read the flash bridge capabilities")
    p.add_argument("--ep", **flash_ep)
    p = add("flash-status", cmd_flash_status, "read the flash status register")
    p.add_argument("--ep", **flash_ep)

    p = add("flash-read", cmd_flash_read, "read flash bytes")
    p.add_argument("--ep", **flash_ep)
    p.add_argument("--addr", type=auto_int, required=True, help="byte address")
    p.add_argument("--len", dest="length", type=auto_int, required=True, help="byte count")
    p.add_argument("--out", help="write the data to this file")

    p = add("flash-erase-sector", cmd_flash_erase_sector, "erase one 4 KiB sector")
    p.add_argument("--ep", **flash_ep)
    p.add_argument("--addr", type=auto_int, required=True)
    p.add_argument("--allow-flash-a", action="store_true",
                   help="required for EP15 (Flash A) writes")

    p = add("flash-erase-block", cmd_flash_erase_block, "erase one 64 KiB block")
    p.add_argument("--ep", **flash_ep)
    p.add_argument("--addr", type=auto_int, required=True)
    p.add_argument("--allow-flash-a", action="store_true",
                   help="required for EP15 (Flash A) writes")

    p = add("flash-write", cmd_flash_write, "erase (optional) and program a file")
    p.add_argument("--ep", **flash_ep)
    p.add_argument("--addr", type=auto_int, required=True)
    p.add_argument("--in", dest="input", required=True, help="input file")
    p.add_argument("--erase", choices=("sector", "block", "none"),
                   default="sector", help="erase mode before writing (default: sector)")
    p.add_argument("--allow-flash-a", action="store_true",
                   help="required for EP15 (Flash A) writes")

    p = add("flash-verify", cmd_flash_verify, "compare flash contents with a file")
    p.add_argument("--ep", **flash_ep)
    p.add_argument("--addr", type=auto_int, required=True)
    p.add_argument("--in", dest="input", required=True, help="input file")

    add("sd-init", cmd_sd_init, "initialize the SD card (returns to 1-bit bus)")
    add("sd-status", cmd_sd_status, "show SD status / last R1")
    add("sd-diag", cmd_sd_diag, "show SD diagnostic telemetry")

    p = add("sd-width", cmd_sd_width, "set the SD bus width")
    p.add_argument("--bits", type=int, choices=(1, 4), required=True)

    p = add("sd-read", cmd_sd_read, "read raw SD card blocks")
    p.add_argument("--lba", type=auto_int, required=True)
    p.add_argument("--count", type=auto_int, default=1, help="block count")
    p.add_argument("--blocks", type=int, default=1,
                   help=f"blocks per command (1..{SD_MULTIBLOCK_CAP}, default 1)")
    p.add_argument("--retry", type=int, default=2,
                   help="transport-fault retries for multi-block reads (default 2)")
    p.add_argument("--out", help="write the data to this file")

    p = add("sd-write", cmd_sd_write, "write raw SD card blocks")
    p.add_argument("--lba", type=auto_int, required=True)
    p.add_argument("--in", dest="input", required=True, help="input file")
    p.add_argument("--blocks", type=int, default=1,
                   help=f"blocks per command (1..{SD_MULTIBLOCK_CAP}, default 1)")
    return parser


def main(argv=None):
    parser = build_parser()
    args = parser.parse_args(argv)
    if getattr(args, "timeout_ms", 1) <= 0:
        parser.error("--timeout-ms must be > 0")
    try:
        return args.func(args)
    except BridgeError as exc:
        sys.stderr.write(f"error: {exc}\n")
        return 1
    except OSError as exc:
        sys.stderr.write(f"error: {exc}\n")
        return 1
    except KeyboardInterrupt:
        sys.stderr.write("interrupted\n")
        return 130


if __name__ == "__main__":
    sys.exit(main())
