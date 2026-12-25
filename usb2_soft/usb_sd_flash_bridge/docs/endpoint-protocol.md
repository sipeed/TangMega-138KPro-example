# usb_sd_flash_bridge endpoint protocol

This document describes the USB identity, framing, commands and responses
of the `usb_sd_flash_bridge` demo. All multi-byte fields are little-endian.
The reference implementation of the host side is
[`host/soft_usb_bridge.py`](../host/soft_usb_bridge.py).

## 1. USB device identity

| Item | Value |
|---|---|
| VID / PID | `0x359F` / `0x2011` |
| bcdUSB | `0x0210` (BOS + MS OS 2.0 descriptors) |
| bcdDevice | `0x0100` |
| Device class | `0xFF` (vendor-specific) |
| Manufacturer string | `Sipeed` |
| Product string | `USB2 SPIBridge` |
| Serial string | `SVC00001` |
| Configuration | 1 vendor-specific configuration, interface 0 (`bInterfaceClass/SubClass/Protocol = 0xFF/0xFF/0xFF`) |
| Endpoints | 6 bulk endpoints: `0x01`/`0x81` (EP1), `0x02`/`0x82` (EP2), `0x0F`/`0x8F` (EP15) |
| Bulk max packet | 512 bytes at High Speed, 64 bytes at Full Speed |

The BOS descriptor carries a Microsoft OS 2.0 platform capability
(`wIndex = 7`, vendor request `bRequest = 0x17`, descriptor set length 164)
that supplies a WinUSB-compatible ID and device interface GUID. Windows 10
and later can bind WinUSB automatically; no vendor driver is required.

| Endpoint pair | OUT | IN | Function |
|---|---|---|---|
| EP1 | `0x01` | `0x81` | SD card raw-LBA bridge |
| EP2 | `0x02` | `0x82` | Flash B SPI bridge |
| EP15 | `0x0F` | `0x8F` | Flash A SPI bridge (MSPI pins reused as GPIO) |

EP15 is intentionally assigned the far endpoint number to reduce the chance
of accidental Flash A access.

**Ordering rule:** issue one command at a time per endpoint pair and read
the complete response (12-byte header + declared body) before sending the
next request on that endpoint. Commands on different endpoint pairs are
independent.

## 2. Framing

The bulk endpoints are byte streams. Each command is one fixed request
header followed by an optional payload. Each response is one fixed response
header followed by an optional body.

### 2.1 Host-to-device request header (16 bytes)

| Offset | Size | Field | Description |
|---|---|---|---|
| 0 | 2 | `MAGIC` | Always `0x53 0x55` (`"SU"`) |
| 2 | 1 | `OPCODE` | Operation code |
| 3 | 1 | `FLAGS` | Reserved; send `0x00` |
| 4 | 2 | `SEQ` | Host sequence number; echoed in the response |
| 6 | 4 | `ADDR` | Address / LBA / opcode-specific argument |
| 10 | 2 | `LEN` | Payload byte count (or requested body length for read ops) |
| 12 | 4 | `AUX` | Auxiliary / opcode-specific argument |
| 16 | `LEN` | `PAYLOAD` | Present only for commands that take a payload |

The length field is 16 bits, so payloads are limited to 65535 bytes; the
per-command limits below are much smaller.

### 2.2 Device-to-host response header (12 bytes)

| Offset | Size | Field | Description |
|---|---|---|---|
| 0 | 2 | `MAGIC` | Always `0x53 0x55` |
| 2 | 1 | `OPCODE` | Echo of the request opcode |
| 3 | 1 | `STATUS` | `0x00` = OK; other values are endpoint-specific errors |
| 4 | 2 | `SEQ` | Echo of the request sequence number |
| 6 | 2 | `LEN` | Body length in bytes |
| 8 | 4 | `AUX` | Endpoint-specific; on errors see below |
| 12 | `LEN` | `BODY` | Response body |

A host reader must keep reading until `LEN` body bytes have arrived; a
single bulk `read()` may return only part of the header or body.

### 2.3 Framing error handling

- A header whose first two bytes are not `0x53 0x55` is treated as a
  framing error. The bridge does not execute the command; it consumes at
  most one page (256 bytes on flash) or the declared payload (on SD) and
  answers `STATUS = 0x01` (BAD_CMD). On the SD bridge the declared payload
  up to 512 bytes is drained; longer declared lengths are drained in full
  on aborted multi-block commands.
- Commands with `LEN = 0` must be sent with no payload. Commands that take
  a payload must set `LEN` to the exact payload size.
- Hosts should drain any pending IN data before re-issuing a command after
  a timeout (see the 4-second host-gone rule in section 5.6).

## 3. Status codes

Flash bridge (EP2 / EP15):

| Code | Name | Meaning |
|---|---|---|
| `0x00` | OK | Command completed |
| `0x01` | BAD_CMD | Unknown opcode or bad frame magic |
| `0x02` | BAD_ARG | Length or alignment rejected; no SPI activity |
| `0x03` | WIP_TIMEOUT | Device-managed flash busy wait bound expired |

SD bridge (EP1):

| Code | Name | Meaning |
|---|---|---|
| `0x00` | OK | Command completed |
| `0x01` | BAD_CMD | Unknown opcode or bad frame magic |
| `0x02` | BAD_ARG | Length, LBA range or width argument rejected |
| `0x03` | DEV_ERR | SD card / controller error or sticky refusal |

### 3.1 Flash bridge response AUX

The flash bridge echoes the request `AUX` field in every response,
including error responses.

### 3.2 SD bridge error AUX

For any SD error (`STATUS != 0x00`) the response body is empty and `AUX`
contains error telemetry instead of the request AUX:

```
AUX[31:24] = 0x00
AUX[23:16] = fail_step   (sequencer step or failure class)
AUX[15:0]  = fail_status (LiteSDCard CSR event / status bits, or argument)
```

In byte order in the 12-byte response header: byte 8 = `fail_status[7:0]`,
byte 9 = `fail_status[15:8]`, byte 10 = `fail_step`, byte 11 = `0x00`.

Common `fail_step` codes:

| Code | Meaning |
|---|---|
| `0x00`..`0x12` | SD_INIT ladder step number (18 = between ACMD41 polls) |
| `0x80` | READ before SD_INIT |
| `0x81` / `0x82` | CMD17 timeout / command event error |
| `0x83` | source data wait exhausted |
| `0x84` / `0x85` | data_event timeout / error |
| `0x86` | READ_BLOCKS bad length or LBA wrap |
| `0x87` | multi-block read CMD12 stop failure |
| `0x8C` | response TX stall abort (sticky) |
| `0x90` | SET_WIDTH before SD_INIT |
| `0x91` / `0x92` | CMD55 / ACMD6 failure |
| `0x93` | SET_WIDTH bad width argument |
| `0xA0` | SET_BLKLEN bad length |
| `0xA1` | WRITE before SD_INIT |
| `0xA2` | WRITE_BLOCK length not 512 |
| `0xA3` / `0xA4` | CMD24 timeout / command event error |
| `0xA5` | write sink stream stalled (`sink_stuck`) |
| `0xA6` / `0xA7` | write data_event timeout / error |
| `0xA8` | sticky sink-stuck refusal |
| `0xA9` | WRITE_BLOCKS bad length or LBA wrap |
| `0xAA` | multi-block write CMD12 stop failure |

## 4. Flash bridge protocol (EP2 = Flash B, EP15 = Flash A)

Both endpoints run the same controller (`flash_spi_ctrl`), with a 30 MHz
SPI clock (`SPI_DIV = 0`, mode 0, MSB first) and device-managed busy
polling. Write-protect (`WPN`) and `HOLDN` pins are driven high.

### 4.1 Command set

| Opcode | Name | ADDR | LEN / payload | Response body | Behavior |
|---|---|---|---|---|---|
| `0x01` | `GET_ID` | - | 0 | 3 bytes | SPI `0x9F` JEDEC ID (`EF 40 18` on the tested W25Q128JV-class flash) |
| `0x02` | `FLASH_CAPS` | - | 0 | 8 bytes | `"SUC"`, major, minor, `caps_le16`, reserved; no SPI traffic |
| `0x10` | `ERASE_SECTOR` | 4 KiB sector address | 0 | 0 | SPI `0x20`; waits WIP clear up to 600 ms |
| `0x14` | `ERASE_BLOCK` | 64 KiB aligned address | 0 | 0 | SPI `0xD8`; waits WIP clear up to 2500 ms; misaligned returns BAD_ARG |
| `0x11` | `PAGE_PROGRAM` | flash byte address | 1..256 payload | 0 | SPI write-enable + `0x02`; waits WIP clear up to 10 ms |
| `0x12` | `WRITE_STREAM` | start byte address | 1..2048 payload | 0 | Splits the payload into sequential <=256-byte page programs with auto-incremented addresses; waits WIP after each page (10 ms per page) |
| `0x13` | `READ` | flash byte address | LEN 1..16372, no payload | LEN bytes | SPI `0x03` read; body is streamed on the IN endpoint |
| `0x20` | `STATUS` | - | 0 | 1 byte | SPI `0x05` read of the status register; immediate (not WIP-polled) |
| `0x7F` | `COMMIT` | - | 0 | 0 | No-op OK; erase/program are self-timed and already complete when their command responds |

Notes:

- `ADDR` is a 24-bit flash byte address; bits 31:24 are ignored.
- `FLASH_CAPS` body: `0x53 0x55 0x43` (`"SUC"`), version major = `0x01`,
  version minor = `0x00`, `caps` = `0x0007` (bit 0 = erase-block, bit 1 =
  device-managed WIP, bit 2 = true write stream), reserved = `0x0000`.
- Keep `PAGE_PROGRAM` and `WRITE_STREAM` writes within a 256-byte page
  boundary and start `WRITE_STREAM` at a 256-byte aligned address.
- Erase operations require the corresponding flash area to be 4 KiB
  (sector) or 64 KiB (block) aligned. The bridge rejects a misaligned
  `ERASE_BLOCK` with BAD_ARG and performs no SPI access; hosts should also
  align `ERASE_SECTOR` addresses to 4 KiB.
- The bridge waits for WIP clear internally using the status register; it
  responds only after the operation finishes (or answers `WIP_TIMEOUT`).
  `STATUS` remains available as an immediate single status-register read.
- Maximum read length per command is 16372 bytes (the endpoint IN FIFO is
  16 KiB and shares it with the 12-byte response header). Larger reads must
  be split into multiple `READ` commands by the host.
- A `READ` with `LEN = 0` or `LEN > 16372`, a `PAGE_PROGRAM` with `LEN = 0`
  or `LEN > 256`, and a `WRITE_STREAM` with `LEN = 0` or `LEN > 2048` are
  rejected with `BAD_ARG` and no SPI activity.

### 4.2 Example sequences

Identify and read:

```text
GET_ID                  -> body 3 bytes: EF 40 18
FLASH_CAPS              -> body: 53 55 43 01 00 07 00 00
READ addr=0x000000 LEN=16 -> body 16 bytes
STATUS                  -> body 1 byte (SR)
```

Erase/program/verify one sector:

```text
ERASE_SECTOR addr=0x001000
WRITE_STREAM addr=0x001000 LEN=2048 + 2048-byte payload
WRITE_STREAM addr=0x001800 LEN=2048 + 2048-byte payload
COMMIT
READ addr=0x001000 LEN=16372 ... (repeat in chunks)
```

## 5. SD bridge protocol (EP1)

EP1 drives the SD card in native SD mode through the bundled LiteSDCard
core. Initialization runs at 400 kHz; data transfers run at 15 MHz on
either a 1-bit or 4-bit bus. The card must be SDHC/SDXC (CMD8-capable,
block-addressed): the 32-bit `ADDR` field is passed directly as the block
address (LBA), and legacy byte-addressed SDSC/MMC cards are not supported.
The card detect pin is reported as telemetry only.

### 5.1 Command set

| Opcode | Name | ADDR | LEN / payload | Response body | Behavior |
|---|---|---|---|---|---|
| `0x01` | `SD_INIT` | - | 0 | 4-byte status | Full init ladder; resets the bus to 1-bit |
| `0x30` | `READ_BLOCK` | LBA | LEN 512, no payload | 512 bytes | CMD17 single-block read |
| `0x31` | `READ_BLOCKS` | start LBA | LEN = 512*N, no payload | 512*N bytes | CMD18 multi-block read + CMD12 stop |
| `0x40` | `WRITE_BLOCK` | LBA | LEN 512 + 512-byte payload | 4-byte status | CMD24 single-block write |
| `0x41` | `WRITE_BLOCKS` | start LBA | LEN = 512*N + payload | 4-byte status | CMD25 multi-block write + CMD12 stop |
| `0x50` | `SET_BLKLEN` | - | LEN 0 (or 512) | 4-byte status | Sets the core block length to 512 |
| `0x51` | `SET_WIDTH` | `ADDR[1:0]`: 0 = 1-bit, 2 = 4-bit | 0 | 4-byte status | CMD55 + ACMD6; the core width is updated only after ACMD6 succeeds |
| `0x60` | `STATUS` | - | 0 | 4-byte status | Returns last R1 and card flags/OCR |
| `0x61` | `DIAG_BUSY` | - | 0 | 20-byte diagnostic body | Read-only diagnostic telemetry; answered even when a sticky fault is latched |
| `0x7F` | `COMMIT` | - | 0 | 4-byte status | Same body as STATUS; no writes are buffered |

### 5.2 4-byte SD status body

Used by `SD_INIT`, `SET_BLKLEN`, `SET_WIDTH`, `WRITE_BLOCK`,
`WRITE_BLOCKS`, `STATUS`, and `COMMIT`:

| Byte | Bits | Meaning |
|---|---|---|
| 0 | `[7:0]` | `last_r1`: last short-response command byte |
| 1 | `[7]` | `sd_cd_n` (card detect, active low: 0 = card present) |
| 1 | `[4]` | `wr_crc_fail` (always 0 in this implementation) |
| 1 | `[0]` | `card_hc` (1 = block-addressed SDHC/SDXC) |
| 2 | `[7:0]` | `OCR[15:8]` |
| 3 | `[7:0]` | `OCR[7:0]` |

### 5.3 DIAG_BUSY body (20 bytes)

| Byte | Meaning |
|---|---|
| 0 | `0xA5` (magic) |
| 1 | Flags: bit 3 = `sticky` (sink/MB/TX-stall refusal latched), bit 2 = `sd_cd_n`, bit 1 = `card_hc`, bit 0 = `init_done` |
| 2..5 | LiteSDCard CSR write counter (little-endian 32-bit) |
| 6 | `fail_step` |
| 7 | `last_err` |
| 8 | `last_r1` |
| 9 | `{7'b0, sd_cd_n}` |
| 10..19 | Reserved zeros |

### 5.4 SD_INIT ladder

1. Configure core settings (1-bit), divider 149 (400 kHz), block length
   512, block count 1.
2. Initialize (80 card clocks), then CMD0, CMD8 (expects R7
   `0x08_0000_01AA`), CMD55 + ACMD41 polled at ~1 ms intervals until the
   OCR ready bit is set.
3. CMD2, CMD3 (read RCA), switch divider to 3 (15 MHz), CMD7 (select),
   CMD16 (512).

Every command is bounded; failures report `fail_step` equal to the ladder
step number (`0x00`..`0x12`) and `fail_status` with the captured event bits
(or ACMD41 poll count for step 10).

`SD_INIT` always returns the bus to **1-bit** mode. After `SD_INIT`, run
`SET_WIDTH` (addr = 2) to switch to 4-bit mode.

### 5.5 Single- and multi-block operations

- `READ_BLOCK`: issues CMD17 with `ADDR = LBA`; the 512-byte body is
  validated by data_event (including CRC/error) before the response header
  is sent. On success `AUX` low nibble = captured data_event nibble (bit 0
  = done).
- `WRITE_BLOCK`: requires `LEN = 512`; the 512-byte host payload is
  buffered first, then CMD24 streams it to the card. The response is sent
  only after data_event completes. Success `AUX` low nibble = data_event
  nibble.
- `READ_BLOCKS` (`0x31`): `LEN = 512*N` with `N = 1..127` (low 9 bits
  zero, no LBA wrap). The wire protocol accepts up to 127 blocks, but the
  reference host utility caps commands at **16 blocks** per command. The
  success `AUX` format is:

  ```text
  AUX = 0x00 00 [N] [events nibble] [0x0]
  ```

  where bits 15:8 = N, bits 7:4 = `4'b0001` (card read-complete event
  nibble), bits 3:0 = 0, bits 31:16 = 0.
- `WRITE_BLOCKS` (`0x41`): `LEN = 512*N` with the payload of `512*N` bytes
  immediately after the request header. Success `AUX` uses the same layout
  as `READ_BLOCKS` (bits 15:8 = N, bits 7:4 = card event nibble, bits 3:0
  = 0, upper 16 bits = 0); the response body is the 4-byte status word.
- `SET_WIDTH`: only `ADDR[1:0] == 0` (1-bit) or `2` (4-bit) is accepted;
  any other value returns `BAD_ARG` with `fail_step = 0x93`. A failed
  ACMD6 leaves the core and card at 1-bit.
- `SET_BLKLEN`: sets block length to 512; `LEN` must be 0 or 512.
- Unknown opcodes return `BAD_CMD`; commands with a declared payload are
  drained in a bounded way so the endpoint stream stays synchronized.

### 5.6 Sticky fault behavior and recovery

Three conditions latch a sticky refusal:

- a write data-phase sink wait timeout (`sink_stuck`, `fail_step = 0xA8`
  with the stalled byte index in `fail_status`),
- a multi-block / CMD12 fault or capture overflow (`mb_stuck`), or
- the host stops draining an IN response for about 4 seconds while the
  adapter holds data (`tx_stuck`, `fail_step = 0x8C`).

While any sticky flag is set, `SD_INIT`, `READ_BLOCK(S)`,
`WRITE_BLOCK(S)`, `SET_BLKLEN` and `SET_WIDTH` answer `DEV_ERR` with the
latched failure telemetry; `STATUS`, `DIAG_BUSY` and `COMMIT` still
respond. A USB bus reset (device reset / replug) clears the sticky state
and the SD core; run `SD_INIT` (and `SET_WIDTH` again if needed) after the
reset.

A transport-level read fault (USB timeout or short read body without a
sticky latch) can be recovered by draining the IN endpoint, confirming via
`DIAG_BUSY` that `sticky = 0` and `fail_step = 0`, and retrying the read.
The reference host utility implements this bounded retry for multi-block
reads. Multi-block reads on hardware can occasionally return a truncated
response; the device remains enumerated and the retry succeeds when the
diagnostic is clean.

## 6. Throughput and practical notes

| Parameter | Value |
|---|---|
| Flash SPI clock | 30 MHz (`SPI_DIV = 0` in the top module) |
| Flash read chunk | Up to 16372 bytes per `READ` command |
| Flash write stream | Up to 2048 bytes per `WRITE_STREAM` command |
| SD init clock | 400 kHz |
| SD data clock | 15 MHz (1-bit or 4-bit) |
| SD block size | 512 bytes |
| Recommended SD multiblock cap | 16 blocks per command |
| USB bulk packet (High Speed) | 512 bytes |

The host utility splits large flash operations into chunks automatically
and exposes `--blocks` for SD multi-block transfers (default 1 for
conservative operation). For a custom host, follow the framing and
ordering rules in sections 2 and 3 and handle short USB reads by reading
until the declared length is satisfied.
