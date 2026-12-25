# USB SD / Flash bridge quick start

This quick start shows how to bring up the `usb_sd_flash_bridge` demo on
the Sipeed Tang MEGA 138K Pro board, verify USB enumeration, and use the
reference host utility on Flash B, Flash A and the SD card.

## Hardware setup

- Tang MEGA 138K Pro board with a sufficient power supply (use the 12 V DC
  input if the board is not reliably powered from USB alone).
- USB-C data cable to the **SOFT-USB** port for the USB 2.0 device link;
  another USB-C cable to the **JTAG|UART** port is needed only for
  programming with the onboard debugger.
- An SDHC/SDXC card in the microSD/TF slot for EP1.
- A host PC with Python 3 and PyUSB for the reference utility:

```bash
python3 -m pip install pyusb
```

On Linux, either run the utility with sufficient permissions or install a
udev rule so the device is accessible without root:

```text
# /etc/udev/rules.d/99-usb-sd-flash-bridge.rules
SUBSYSTEM=="usb", ATTR{idVendor}=="359f", ATTR{idProduct}=="2011", MODE="0666"
```

Reload rules with `sudo udevadm control --reload-rules && sudo udevadm trigger`.
On Windows 10/11 the built-in MS OS 2.0 (WCID20) descriptors let Windows
bind WinUSB automatically without a driver installation; Device Manager
shows `USB2 SPIBridge`. The reference utility uses PyUSB and a libusb
backend. This demo has been tested on both Windows (WinUSB) and Linux
(libusb/PyUSB) hosts.

## Load the bitstream

1. Options:
   - Open `usb_sd_flash_bridge.gprj` in GOWIN IDE V1.9.12.04 (64-bit,
     build 89079) and run the build + download flow, or
   - Unzip `usb_sd_flash_bridge.fs.7z` and use GOWIN Programmer to download
     `usb_sd_flash_bridge.fs`.
2. For a quick evaluation, download the bitstream to SRAM (volatile).
   - The project and prebuilt bitstream carry GOWIN MultiBoot / MSPI Jump
     options for a two-image flash layout: **MSPI Jump address `0x800000`**
     (the image's own slot) and **next MultiBoot address `0x000000`**.
   - If you burn the image into Flash A, burn it at `0x800000` (or change
     the MultiBoot / MSPI Jump options in the project to match your flash
     layout). Do not overwrite a configuration area you still need without
     a backup and a JTAG recovery path. See
     [`ae350/docs/flash-multiboot.md`](../../../ae350/docs/flash-multiboot.md)
     for the Flash A slot map and the AE350/SOFT_USB MultiBoot pairing.
3. After the bitstream is loaded and the USB PHY is active, connect the
   USB-C cable to the **SOFT-USB** port. Disconnect that cable before
   loading any unrelated bitstream.

## Check enumeration and LEDs

The six user LEDs are active low (lit = pin driven low):

- `LED[0]` (J14): both PLLs locked — should be ON.
- `LED[1]` (R26): USB High-Speed link — should be ON at 480 Mbps.
- `LED[2]` (L20): USB configured / online — should be ON after the host
  configures the device.
- `LED[3]` (M25), `LED[4]` (N21), `LED[5]` (N23): flash briefly (~140 ms)
  whenever traffic moves through EP1 (SD), EP2 (Flash B) or EP15 (Flash A).
- `led_ready` (V11) is driven low (lit) and `led_done` (W10) blinks at
  about 1.8 Hz as a heartbeat.

Host checks:

```bash
# Linux
lsusb -d 359f:2011
lsusb -v -d 359f:2011 2>/dev/null | grep -E 'bcdUSB|iProduct|bNumEndpoints'
dmesg | tail -n 20        # should show a 480 Mbps device
```

The device reports VID:PID `359f:2011`, product string `USB2 SPIBridge`,
serial `SVC00001`, and endpoint pairs `0x01/0x81`, `0x02/0x82`,
`0x0F/0x8F`.

```bash
python3 host/soft_usb_bridge.py info
```

`info` prints the bus/address, speed, strings, interface and all six
endpoints without sending any device-specific commands.

## Probe the flashes

EP2 is Flash B (the board's 16 MiB user SPI flash, W25Q128JV-class,
JEDEC ID `EF 40 18` on the tested board). EP15 is Flash A (the FPGA
configuration flash, reached through the reused MSPI pins).

```bash
# Flash B and Flash A identification
python3 host/soft_usb_bridge.py flash-id --ep 2
python3 host/soft_usb_bridge.py flash-id --ep 15
python3 host/soft_usb_bridge.py flash-caps --ep 2
python3 host/soft_usb_bridge.py flash-status --ep 2
```

Expected `flash-caps` output on this bitstream:

```text
EP2 caps: version 1.0 caps=0x0007 (erase-block, device-managed-wip, write-stream)
```

Read a few bytes without changing anything:

```bash
python3 host/soft_usb_bridge.py flash-read --ep 2 --addr 0 --len 16
python3 host/soft_usb_bridge.py flash-read --ep 15 --addr 0x800000 --len 64
```

### Flash B scratch write example

Choose an unused 4 KiB sector on your Flash B (the last sector `0xFFF000`
is used here as an example; back it up first). This writes, verifies, and
restores the original sector content:

```bash
# 1. Back up the sector you are about to use
python3 host/soft_usb_bridge.py flash-read --ep 2 --addr 0xFFF000 --len 4096 --out flashb_bak.bin

# 2. Create a 4 KiB pattern file
python3 -c "open('pattern.bin','wb').write(bytes((i*7+3)&0xFF for i in range(4096)))"

# 3. Erase (4 KiB sectors covering the range) + write + verify
python3 host/soft_usb_bridge.py flash-write --ep 2 --addr 0xFFF000 --in pattern.bin
python3 host/soft_usb_bridge.py flash-verify --ep 2 --addr 0xFFF000 --in pattern.bin

# 4. Restore the backup (erases the sectors and programs the saved bytes)
python3 host/soft_usb_bridge.py flash-write --ep 2 --addr 0xFFF000 --in flashb_bak.bin
```

`flash-write` erases 4 KiB sectors covering the address range by default
(use `--erase block` for 64 KiB aligned block erase, or `--erase none` if
the area is already erased). It then sends the file as 2048-byte
`WRITE_STREAM` commands; the bridge splits each into 256-byte flash page
programs and waits for completion.

### Flash A safety

Flash A normally holds the FPGA configuration bitstream. Reads on EP15 are
always allowed:

```bash
python3 host/soft_usb_bridge.py flash-read --ep 15 --addr 0x000000 --len 64
```

Write and erase operations on EP15 require the explicit
`--allow-flash-a` flag:

```bash
# Only run this if you understand the flash layout and have a recovery path!
python3 host/soft_usb_bridge.py flash-erase-sector --ep 15 --addr 0x100000 --allow-flash-a
```

Overwriting the active configuration area can make the board unbootable
until the FPGA is reprogrammed through JTAG. Keep a backup of any Flash A
sector before modifying it, and never erase the configuration header
unless you are intentionally replacing the image.

## Use the SD card (EP1)

The bridge exposes raw 512-byte LBAs. It does not know about partitions or
filesystems, and it only supports block-addressed SDHC/SDXC cards.

```bash
python3 host/soft_usb_bridge.py sd-init
python3 host/soft_usb_bridge.py sd-status
python3 host/soft_usb_bridge.py sd-diag
```

`sd-init` runs the native SD initialization ladder and always leaves the
bus at **1-bit**. Use `sd-width` afterwards to switch to 4-bit operation:

```bash
python3 host/soft_usb_bridge.py sd-width --bits 4
```

Read the first block (LBA 0, usually an MBR or boot sector) and a
multi-block span:

```bash
python3 host/soft_usb_bridge.py sd-read --lba 0 --count 1 --out lba0.bin
python3 host/soft_usb_bridge.py sd-read --lba 0 --count 16 --blocks 16 --out first16.bin
```

- `--count` is the total number of 512-byte blocks.
- `--blocks` is the number of blocks per USB command (default 1, maximum
  recommended 16).
- Multi-block reads (`--blocks` > 1) automatically drain and retry a
  transport fault up to `--retry` times (default 2) if the SD bridge
  diagnostic reports a clean state. The note is printed on stderr.
- After a USB bus reset, re-plug or re-initialization, run `sd-init` and
  then `sd-width --bits 4` again, because `sd-init` returns to 1-bit.

### SD raw-LBA write example (destructive)

Use a spare card or a known scratch LBA inside your card's capacity. This
example backs up one block, writes a pattern, verifies it, and restores
the backup:

```bash
SCRATCH_LBA=2048   # change to a scratch LBA on your card

# 1. Back up the block
python3 host/soft_usb_bridge.py sd-read --lba "$SCRATCH_LBA" --count 1 --out sdbak.bin

# 2. Create a 512-byte pattern
python3 -c "open('pattern512.bin','wb').write(bytes((i*11+5)&0xFF for i in range(512)))"

# 3. Write and read back
python3 host/soft_usb_bridge.py sd-write --lba "$SCRATCH_LBA" --in pattern512.bin
python3 host/soft_usb_bridge.py sd-read --lba "$SCRATCH_LBA" --count 1 --out sdcheck.bin
cmp pattern512.bin sdcheck.bin

# 4. Restore the original block
python3 host/soft_usb_bridge.py sd-write --lba "$SCRATCH_LBA" --in sdbak.bin
```

`--blocks 16` can be used on `sd-write` to send 16 blocks per command for
faster writes; the default (1) is the most conservative.

## Error handling and recovery

The protocol uses `status` codes and, for the SD bridge, `fail_step` /
`fail_status` telemetry in the response `aux` field. The reference utility
prints them on failure, for example:

```text
error: READ_BLOCKS LBA 0 x4: status=0x03 (DEV_ERR) fail_step=0x87 fail_status=0x0004
```

- A **read transport fault** (USB timeout or short body) is automatically
  retried after draining the IN endpoint when the SD bridge diagnostic is
  clean.
- A **sticky fault** (write sink timeout, multi-block fault, or a response
  TX stall after the host stopped draining for ~4 s) makes the SD adapter
  refuse further card commands until reset. To recover: unplug/replug the
  SOFT-USB cable (or issue a USB device reset), wait a moment, then run
  `sd-init` and `sd-width --bits 4` again. The card itself may also need a
  power cycle if a write was interrupted.
- **Flash errors**: `status=0x03 (WIP_TIMEOUT)` means the bridge's bounded
  busy wait expired. Check `flash-status --ep <2|15>` and retry the
  operation; `0x01`/`0x02` are bad opcode / bad argument responses.
- Invalid lengths or misaligned erase addresses are rejected by the host
  utility before any USB traffic is sent.

## Limitations

- Raw bridges only: no filesystem, no mass-storage class, no CRC/hash
  engine in the device. Use host-side checksums and backups.
- One outstanding command per endpoint pair. Do not interleave commands on
  the same endpoint.
- SD multi-block reads can occasionally return a truncated response on
  hardware (see `readme.md`, "Important"); keep multi-block counts at 16 or
  below and allow retries.
- Flash A writes can destroy the FPGA configuration image. Always keep a
  backup and a JTAG recovery path.
- Reset does not preserve state: after any USB bus reset run `sd-init`
  again before using EP1.

See [endpoint-protocol.md](endpoint-protocol.md) for exact opcodes, frame
layouts, status codes and return-body formats.
