# Flash layout, MultiBoot, and SOFT_USB bridge

This page describes the Tang MEGA 138K Pro **Flash A** partition layout, the
GOWIN two-image MultiBoot arrangement used by the FPGA bitstreams in this
package, and how the AE350 demos work together with the SOFT_USB
`usb_sd_flash_bridge` service bitstream in
[`usb2_soft/usb_sd_flash_bridge`](../../usb2_soft/usb_sd_flash_bridge/).

## Flash devices

| Flash | Connection | Size | Notes |
|---|---|---:|---|
| **Flash A** | MSPI / configuration pins (`FLASH_SPI_*` / `flasha_*`) | 16 MiB | FPGA configuration flash; also holds PS software slots |
| **Flash B** | Separate SPI NOR (`flashb_*`) | 16 MiB | User flash (W25Q128JV-class); accessed through the AE350 atcspi200 CS1 or the SOFT_USB bridge EP2 |

GOWIN Programmer programs **Flash A** through JTAG. Flash B is a separate
device and is not a GOWIN Programmer configuration target.

## Flash A content layout

Flash A is 16 MiB (`0x000000..0xFFFFFF`). The ranges used by the AE350 demos
and the SOFT_USB service slot are:

| Flash A range | Size | Purpose |
|---|---:|---|
| `0x000000..0x5FFFFF` | 6 MiB | **PL slot 1** — application FPGA bitstream (for example `ae350_linux_demo` or `ae350_customized_demo`) |
| `0x600000..0x7FFFFF` | 2 MiB | **PS software slot 1** — AE350 XIP code/firmware slot (CPU XIP base `0x80000000`) |
| `0x800000..0xDFFFFF` | 6 MiB | **PL slot 2** — SOFT_USB service slot (`usb_sd_flash_bridge` or another SOFT_USB service image) |
| `0xE00000..0xFFFFFF` | 2 MiB | **PS software slot 2** — AE350/PS tail slot |

These are raw address ranges, not filesystems. Slot 1 for the PL bitstream is
fixed at `0x000000..0x5FFFFF`; slot 2 starts at the 8 MiB offset `0x800000`.
The `0x600000..0x7FFFFF` and `0xE00000..0xFFFFFF` ranges belong to the
AE350/PS use; the `0x800000..0xDFFFFF` range is reserved for the SOFT_USB
service image. Do not overwrite a slot that is still needed for configuration
or boot without a backup and a JTAG recovery path.

## Two-image MultiBoot design

The following GOWIN options are stored in each project's
`impl/<project>_process_config.json`:

- `MSPI=true`, `MSPI_JUMP=true`, `Multi_Boot=true`
- `MULTIBOOT_ADDRESS_WIDTH=24`, `MULTIBOOT_MODE=Quad`
- `MULTIJUMP_ADDRESS_WIDTH=24`, `MULTIJUMP_MODE=Quad`
- `MULTIBOOT_SPI_FLASH_ADDRESS` / `MULTIJUMP_SPI_FLASH_ADDRESS` set per slot

The resulting `.fs` headers record two Flash A addresses:

| Image / slot | `MultiBootSPIAddr` (alternate/fallback slot) | `MspiJumpSPIAddr` (image's own slot) |
|---|---|---|
| AE350 applications in **PL slot 1** (`ae350_linux_demo`, `ae350_customized_demo`) | `0x800000` | `0x000000` |
| SOFT_USB service in **PL slot 2** (`usb_sd_flash_bridge`) | `0x000000` | `0x800000` |

Both images are built with 24-bit Quad addressing. Each image's multiboot
block points at the other slot. With both images programmed into Flash A:

- A configuration from Flash A starts at the base address `0x000000`
  (PL slot 1).
- PL JTAG **op-1 Reprogram** reconfigures from Flash A using the
  MultiBoot/MSPI Jump pointers. On hardware it has been observed to switch
  between the slot-1 AE350 image and the slot-2 SOFT_USB service image when
  both are programmed; however, the long-term rotation behavior of repeated
  op-1 operations is not independently guaranteed. No flash write is
  performed by op-1.
- PL JTAG **op-2 SRAM Program** loads a bitstream to volatile SRAM only. It
  does not modify Flash A or the MultiBoot slots; a power-cycle returns to
  configuration from Flash A. Run an SRAM-loaded image without resetting or
  power-cycling the board, otherwise the volatile image is discarded and the
  board loads from Flash A again.

When programming a bitstream into Flash A, program each image at the offset
matching its header: AE350 applications at `0x000000`, the SOFT_USB service
image at `0x800000`. If you place an image at a different offset, update the
MultiBoot/MSPI Jump options in its project process configuration and rebuild
the bitstream so that its header matches the chosen layout.

## SOFT_USB service bitstream (`usb_sd_flash_bridge`)

The repository contains a standalone USB 2.0 High-Speed service bitstream at
[`usb2_soft/usb_sd_flash_bridge`](../../usb2_soft/usb_sd_flash_bridge/). It
uses the GOWIN USB 2.0 SoftPHY and Device Controller on the board's
**SOFT-USB** USB-C port and does not use the AE350 SoC or AE350 fabric.

It enumerates as VID:PID `359f:2011`, product string `USB2 SPIBridge`
(MS OS 2.0 / WinUSB compatible) with three raw bulk bridges:

| Endpoint pair | Function |
|---|---|
| EP1 (`0x01`/`0x81`) | SD card raw 512-byte LBA read/write (native SD mode, 1-bit or 4-bit) |
| EP2 (`0x02`/`0x82`) | Flash B (16 MiB user SPI flash) read/erase/program/verify |
| EP15 (`0x0F`/`0x8F`) | Flash A through the reused MSPI pins (read; write/erase require explicit `--allow-flash-a`) |

Its prebuilt bitstream is
`usb2_soft/usb_sd_flash_bridge/usb_sd_flash_bridge.fs.7z` (inner
`usb_sd_flash_bridge.fs`, SHA-256
`20b2057e45a29ba39e967326b001e6b3d32b8ed5a75c4f8ef56032a790056f3c`). It is
built for PL slot 2 (see the MultiBoot table above).

### Linkage with the AE350 demos

The service bitstream and the AE350 demos form a tooling pair:

1. Load the service bitstream into PL slot 2 (or SRAM op-2 for evaluation)
   and connect the USB-C cable to the **SOFT-USB** port. Disconnect the
   SOFT-USB cable before loading an unrelated bitstream.
2. Use the reference host utility
   `usb2_soft/usb_sd_flash_bridge/host/soft_usb_bridge.py` to update the SD
   card over EP1 (for example the software image from
   [Tang-Mega-138K-Linux](https://github.com/sipeed/Tang-Mega-138K-Linux);
   temporary backup while primary-repo push access is unavailable:
   [kyonmiriam/Tang-Mega-138K-Linux](https://github.com/kyonmiriam/Tang-Mega-138K-Linux),
   a temporary address), inspect or update Flash B over EP2, or inspect
   Flash A over EP15.
3. Switch back to the flash-resident AE350 image with PL JTAG op-1
   Reprogram (and reset/power-cycle the board if needed). Alternatively, load
   the AE350 bitstream with op-2 SRAM Program and use it without resetting or
   power-cycling the board, since a power-cycle discards the volatile SRAM
   image and reloads from Flash A slot 1.

Typical host commands:

```bash
python3 usb2_soft/usb_sd_flash_bridge/host/soft_usb_bridge.py info
python3 usb2_soft/usb_sd_flash_bridge/host/soft_usb_bridge.py flash-id --ep 2
python3 usb2_soft/usb_sd_flash_bridge/host/soft_usb_bridge.py flash-id --ep 15
python3 usb2_soft/usb_sd_flash_bridge/host/soft_usb_bridge.py sd-init
python3 usb2_soft/usb_sd_flash_bridge/host/soft_usb_bridge.py sd-width --bits 4
```

The service bitstream is a **payload/tooling path** only: it does not change
the AE350 RTL or replace AE350 boot validation. The `ae350_linux_demo` still
boots from its own bitstream (slot 1) and its Linux software from the SD
card (or the PS flash slots, where applicable). The legacy minimal demo has
no SD card, network, or Linux software path.

### Flash A safety through EP15

Flash A holds the FPGA configuration images. EP15 reads are safe, but writes
and erases are destructive and the reference host utility refuses them
without `--allow-flash-a`. Only single-bit, non-persistent flash commands are
issued, so reconfiguration from Flash A continues to work when the
configuration area is preserved. Before changing Flash A:

- back up the affected range (for example with `flash-read --ep 15 ... --out`);
- keep a JTAG recovery path with GOWIN Programmer;
- write only the intended target range — PL bitstream slot 1 at `0x000000`,
  PL service slot 2 at `0x800000`, or an AE350 PS software slot
  (`0x600000..0x7FFFFF` / `0xE00000..0xFFFFFF`) when updating PS firmware —
  and verify after writing.

## Legacy minimal demo bitstream

The legacy `ae350_customized_demo` project includes a prebuilt bitstream at
`ae350/ae350_customized_demo/ae350_customized_demo.fs.7z`. It was built from
the source project in this package with GOWIN IDE V1.9.12.04 (64-bit, build
89079) for `GW5AST-LV138FPG676AC1/I0`, device version B:

- Inner file: `ae350_customized_demo.fs` (42,303,727 bytes)
- SHA-256: `a3e8abe47e2096b28ac2e2869fef5eee93b7cd0873499b9e1e884ba661f61930`
- UserCode / CheckSum: `0x1D71`
- MultiBootSPIAddr `0x800000`, MspiJumpSPIAddr `0x000000` (PL slot 1)
- Timing closure: 0 setup / 0 hold violations (worst setup slack +0.016 ns,
  worst hold slack +0.139 ns)

Program it to Flash A at `0x000000` as an alternative to
`ae350_linux_demo`, or load it to SRAM for a temporary test. The legacy
minimal demo has no SD card, Ethernet, I2C or other newer peripherals; use
`ae350_linux_demo` for the Linux demo.
