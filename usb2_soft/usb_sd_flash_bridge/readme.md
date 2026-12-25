[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)    [![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC_BY--SA_4.0-lightgrey.svg)](https://creativecommons.org/licenses/by-sa/4.0/)

# usb_sd_flash_bridge - USB2.0 soft-PHY SD / Flash bridge for Sipeed Tang MEGA 138K Pro FPGA Boards

This demo implements a standalone USB 2.0 device on the GOWIN GW5AST-138K
using the **GOWIN USB 2.0 SoftPHY** and **GOWIN USB 2.0 Device Controller**
IPs, without any external USB chip. It connects to the USB-C port marked
**SOFT-USB** on the Sipeed [Tang MEGA 138K Pro](https://wiki.sipeed.com/hardware/en/tang/tang-mega-138k/mega-138k-pro.html).

The device is a vendor-specific, high-speed bulk device (`359F:2011`,
product string `USB2 SPIBridge`) with six bulk endpoints grouped into three
bridges:

- **EP1** (`0x01` / `0x81`): raw SD-card LBA bridge in native SD mode
  (1-bit or 4-bit bus, single- and multi-block 512-byte transfers).
- **EP2** (`0x02` / `0x82`): SPI Flash bridge for the board's secondary
  Flash B.
- **EP15** (`0x0F` / `0x8F`): the same SPI Flash bridge for Flash A, using
  the MSPI/configuration pins reused as general-purpose I/O.

A Microsoft OS 2.0 (MS OS 2.0 / WCID20) descriptor set is included for
automatic WinUSB binding on Windows 10 and later, without a custom driver;
Linux and macOS hosts can access the device directly through libusb /
PyUSB. The demo has been tested on both Windows (WinUSB) and Linux
(libusb/PyUSB) hosts.

## Background

This project was originally developed as a programming/flashing bridge for
early AE350 SoC bring-up, before U-Boot was ported to the board. It was used
to write SD-card images and Flash contents from a PC over the USB **SOFT-USB**
port. It has since been developed into the standalone USB 2.0 SD/Flash
bridge demo described here; the AE350 SoC and its fabric are not part of
this bitstream.

## Main features

- USB 2.0 High-Speed (480 Mbps) device using the GOWIN USB 2.0 SoftPHY +
  Device Controller on GW5AST-138K; full-speed descriptors are included by
  the IP (64-byte bulk packets).
- Vendor-specific device `359F:2011` with six 512-byte high-speed bulk
  endpoints and MS OS 2.0 (WCID20) descriptors for WinUSB binding.
- Simple framed command protocol (16-byte request header, 12-byte response
  header, optional payload) with sequence echo, framing checks and status
  codes.
- **EP1 SD bridge**: native SD mode with the LiteSDCard core, 400 kHz
  initialization and 15 MHz data clock, 1-bit/4-bit bus width selection,
  raw-LBA single-block and multi-block read/write (up to 16 blocks per
  command recommended).
- **EP2 Flash B bridge**: 30 MHz SPI, JEDEC ID, capability query, status
  register, 4 KiB sector erase, 64 KiB block erase, page program,
  multi-page write stream (up to 2048 bytes per command) and reads (up to
  16372 bytes per command). The bridge polls the flash busy (WIP) bit and
  completes the command only when the operation finishes.
- **EP15 Flash A bridge**: same controller as EP2, routed to the
  configuration flash through the reused MSPI pins. Only single-bit,
  non-persistent flash commands are issued, so the FPGA can still be
  configured from Flash A after using the bridge.
- Board status and per-endpoint activity LEDs, plus the configuration
  READY/DONE pins reused as an always-lit ready indicator and a heartbeat.
- Reference host utility [`host/soft_usb_bridge.py`](host/soft_usb_bridge.py)
  for probing, reading and writing Flash B / Flash A and the SD card
  (PyUSB).

This demo is tested on Sipeed Tang MEGA 138K Pro
(**GW5AST-LV138FP676AC1/I0** or **GW5AST-LV138FP676AES**, target
`gw5ast138b-007`). The prebuilt bitstream was built with GOWIN IDE
**V1.9.12.04 (64-bit, build 89079)**.

**FPGA revision note:** This FPGA design targets the **rev. B** device and
has been hardware-tested to be fully compatible with both **rev. B** and
**rev. C**.

## Directory structure

```
| -- docs
|    |-- quickstart.md               --> hardware bring-up and host usage
|    |-- endpoint-protocol.md        --> USB framing and command reference
|    `-- third-party-notices.md      --> third-party RTL notice
| -- host
|    `-- soft_usb_bridge.py          --> reference PyUSB host utility
| -- impl
|    `-- usb_sd_flash_bridge_process_config.json
| -- src
|    |-- usb_sd_flash_bridge_top.v   --> top level
|    |-- usb_descriptor.v            --> device/configuration/string descriptors
|    |-- usb_wcid.v                  --> MS OS 2.0 (WinUSB) responder
|    |-- flash_spi_ctrl.v            --> EP2 / EP15 flash bridge controller
|    |-- spi_master.v                --> SPI master
|    |-- litesdcard_adapter.v        --> EP1 SD host bridge
|    |-- litesdcard/
|    |   `-- litesdcard_standalone.v --> LiteSDCard standalone core
|    |-- sync_fifo/                  --> USB and endpoint FIFOs
|    |-- gowin_pll/                  --> Gowin_PLL_F / Gowin_PLL_B IP
|    |-- usb2_0_softphy/             --> Gowin USB 2.0 SoftPHY IP
|    |-- usb_device_controller/      --> Gowin USB 2.0 Device Controller IP
|    |-- t3_diag_cfg.vh              --> optional diagnostic build switches
|    `-- usb_sd_flash_bridge.cst / .sdc
| -- usb_sd_flash_bridge.fs.7z       --> prebuilt bitstream (zipped)
` -- usb_sd_flash_bridge.gprj        --> GOWIN project
```

## Flash layout and MultiBoot

The Tang MEGA 138K Pro has a 16 MiB configuration Flash A connected to the
MSPI pins. The AE350 demos and this service bridge use a two-image PL
layout inside Flash A:

| Flash A range | Size | Purpose |
|---|---:|---|
| `0x000000..0x5FFFFF` | 6 MiB | PL slot 1 - application FPGA bitstream (AE350 demo) |
| `0x600000..0x7FFFFF` | 2 MiB | PS software slot 1 (AE350 use) |
| `0x800000..0xDFFFFF` | 6 MiB | PL slot 2 - SOFT_USB service bitstream (`usb_sd_flash_bridge`) |
| `0xE00000..0xFFFFFF` | 2 MiB | PS software slot 2 (AE350 use) |

The project carries the GOWIN MultiBoot / MSPI Jump options in
`impl/usb_sd_flash_bridge_process_config.json`:

- `Multi_Boot=true`, `MSPI=true`, `MSPI_JUMP=true`
- 24-bit address width and Quad mode for both MultiBoot and MSPI Jump
- `MULTIBOOT_SPI_FLASH_ADDRESS=000000` (next MultiBoot target: PL slot 1)
- `MULTIJUMP_SPI_FLASH_ADDRESS=800000` (this image's own slot: PL slot 2)

The prebuilt `.fs` header records `MultiBootSPIAddr=0x000000` and
`MspiJumpSPIAddr=0x800000`. With both images programmed in Flash A:

- Power-on configuration from Flash A starts at the base address
  `0x000000` (PL slot 1, the AE350 application).
- PL JTAG **op-1 Reprogram** reconfigures from Flash A using the recorded
  MultiBoot / MSPI Jump pointers. On hardware it has been observed to switch
  between the slot-1 AE350 image and the slot-2 `usb_sd_flash_bridge` image
  when both are programmed; the long-term rotation behavior of repeated
  op-1 operations is not independently guaranteed. op-1 does not write
  Flash A.
- PL JTAG **op-2 SRAM Program** loads a bitstream into volatile SRAM only.
  It does not modify Flash A or the MultiBoot slots; a power-cycle returns
  to configuration from Flash A slot 1.

When burning the images into Flash A, program the AE350 application at
`0x000000` and `usb_sd_flash_bridge` at `0x800000`. If you place an image at
a different offset, update its MultiBoot / MSPI Jump options and rebuild so
that the `.fs` header matches your layout. See
[`ae350/docs/flash-multiboot.md`](../../ae350/docs/flash-multiboot.md) for
the complete Flash A slot map and AE350/SOFT_USB pairing notes.

## Getting started

Requirements:

- GOWIN IDE **V1.9.12.04 (64-bit, build 89079)** for rebuilding.
- Sipeed Tang MEGA 138K Pro board.
- SDHC/SDXC card for EP1 (SD card slot).
- USB-C data cable for the **SOFT-USB** port (USB 2.0 device side).
- A host with Python 3 and PyUSB for the reference utility (optional; any
  libusb/WinUSB host code can speak the documented protocol).

Steps:

1. Open `usb_sd_flash_bridge.gprj` in GOWIN IDE and build the project, or
   unzip `usb_sd_flash_bridge.fs.7z` and load the `.fs` image with GOWIN
   Programmer. The archive contains `usb_sd_flash_bridge.fs` (42,303,726
   bytes, SHA-256
   `20b2057e45a29ba39e967326b001e6b3d32b8ed5a75c4f8ef56032a790056f3c`).
   For evaluation, loading the bitstream into SRAM is enough. The project
   is built for the two-image Flash A MultiBoot layout described in
   [Flash layout and MultiBoot](#flash-layout-and-multiboot); if you burn it
   into Flash A, place it at `0x800000` (PL slot 2) or adjust the MultiBoot /
   MSPI Jump options to match your layout.
2. Connect the USB-C cable to the **SOFT-USB** port after the bitstream has
   been loaded and is driving the USB PHY. Disconnect the SOFT-USB cable
   before loading an unrelated bitstream.
3. Verify enumeration:
   - Linux: `lsusb -d 359f:2011` shows the device, and `dmesg` reports a
     480 Mbps device.
   - Windows 10/11: Device Manager shows `USB2 SPIBridge` bound to WinUSB
     automatically through the built-in MS OS 2.0 descriptors (no driver
     installation needed).
4. Run the reference host utility, for example:

```bash
python3 -m pip install pyusb
python3 host/soft_usb_bridge.py info
python3 host/soft_usb_bridge.py flash-id --ep 2
python3 host/soft_usb_bridge.py sd-init
python3 host/soft_usb_bridge.py sd-read --lba 0 --count 1 --out lba0.bin
```

See [docs/quickstart.md](docs/quickstart.md) for detailed examples, LED
checks and troubleshooting, and
[docs/endpoint-protocol.md](docs/endpoint-protocol.md) for the complete
command protocol.

## LED indicators

The six user LEDs are active low (the pin is driven low to light the LED;
`LED[0]` is on the far right, matching the other `usb2_soft` demos):

| LED | Pin | Meaning | Normal state |
|---|---|---|---|
| `LED[0]` | J14 | Both PLLs locked (clock tree ready) | ON |
| `LED[1]` | R26 | USB link is at High Speed | ON |
| `LED[2]` | L20 | USB device configured / online | ON |
| `LED[3]` | M25 | EP1 (SD) bridge activity | Lit ~140 ms after any byte moves |
| `LED[4]` | N21 | EP2 (Flash B) bridge activity | Lit ~140 ms after any byte moves |
| `LED[5]` | N23 | EP15 (Flash A) bridge activity | Lit ~140 ms after any byte moves |

The configuration `READY` pin (V11) is reused as `led_ready` and is driven
low (constantly lit when the bitstream is configured); the `DONE` pin
(W10) is reused as `led_done` and blinks at about 1.8 Hz as a heartbeat.

If `LED[0]` is off, the clock tree is not locked. If `LED[1]` is off while
the device is connected, the link fell back to full speed or the cable /
signal integrity is poor. If `LED[2]` is off, the host has not configured
the device.

## Pin summary

| Interface | Signal | FPGA pin |
|---|---|---|
| System clock | `CLK_IN` (50 MHz) | P16 |
| SOFT-USB | `usb_dxp_io` / `usb_dxn_io` | M21 / M22 |
| SOFT-USB | `usb_rxdp_i` (P/N) | U21 / V21 |
| SOFT-USB | `usb_rxdn_i` (P/N) | T20 / U20 |
| SOFT-USB | `usb_pullup_en_o` | M19 |
| SOFT-USB | `usb_term_dp_io` / `usb_term_dn_io` | T19 / U19 |
| SD card | `sd_clk` | D23 |
| SD card | `sd_cmd` | D24 |
| SD card | `sd_dat0` / `sd_dat1` / `sd_dat2` / `sd_dat3` | H23 / J23 / A25 / B25 |
| SD card | `sd_cd_n` | J15 |
| Flash B | `flashb_csn` / `flashb_clk` | L25 / P20 |
| Flash B | `flashb_mosi` / `flashb_miso` | R21 / T22 |
| Flash B | `flashb_wpn` / `flashb_holdn` | R22 / R20 |
| Flash A (MSPI) | `flasha_csn` / `flasha_clk` | P18 / H13 |
| Flash A (MSPI) | `flasha_mosi` / `flasha_miso` | R14 / R15 |
| Flash A (MSPI) | `flasha_wpn` / `flasha_holdn` | P14 / N14 |

The exact I/O standards and constraints are in
`src/usb_sd_flash_bridge.cst`.

## Important

- **Raw bridge only.** The design does not implement a USB mass-storage
  class or a filesystem. EP1 reads and writes raw 512-byte LBAs; host
  software is responsible for partitioning, filesystems and checksums.
- **Raw LBA writes destroy card data.** There is no write protection or
  backup in the device. Back up or use a spare SD card when experimenting.
  The SD card should be SDHC/SDXC (block-addressed, CMD8-capable); legacy
  byte-addressed SDSC/MMC cards are not supported by this adapter.
- **Flash A is the FPGA configuration flash.** Erasing or programming
  Flash A through EP15 can overwrite the configuration bitstream and make
  the FPGA unbootable until it is reflashed through JTAG. The reference
  host utility refuses EP15 write/erase operations unless
  `--allow-flash-a` is given. Only single-bit, non-persistent flash
  commands are issued by the bridge, so reconfiguration from Flash A still
  works when the configuration area is preserved.
- **Flash B is a separate user SPI flash** (W25Q128JV-class, 16 MiB,
  JEDEC ID `EF 40 18` on the tested board). Writes are destructive; back up
  the affected sectors first.
- **Connect the SOFT-USB cable only when this bitstream is loaded.** Do not
  leave it connected across an unrelated bitstream or while reprogramming
  the FPGA.
- **One outstanding command per endpoint.** Wait for the full IN response
  before issuing the next request to the same endpoint pair.
- **SD multi-block read limitation.** High-throughput multi-block
  `READ_BLOCKS` transfers can occasionally return a truncated USB response
  on hardware (observed roughly 1% of 16-block commands in 4-bit read
  stress). The device stays enumerated and the command can be recovered by
  draining the IN endpoint and retrying when the SD bridge reports a clean
  state; the reference host utility performs this bounded retry
  automatically. If the SD bridge latches a sticky fault (for example
  after a stalled write), reset the USB device (replug) and run `SD_INIT`
  again. Keep multi-block counts at 16 or below.
- **Host-gone response pause.** If the host stops draining an IN response
  for more than about 4 seconds, the SD adapter aborts the response and
  latches a sticky fault until USB reset. Always drain pending IN data
  before re-issuing a command after a timeout.

## Development

The top module is `src/usb_sd_flash_bridge_top.v`. USB device control and
descriptors are in `src/usb_descriptor.v` and `src/usb_wcid.v`; the EP2 and
EP15 flash bridges use `src/flash_spi_ctrl.v` + `src/spi_master.v`; the
EP1 SD bridge uses `src/litesdcard_adapter.v` with the bundled
`src/litesdcard/litesdcard_standalone.v` core. The Gowin USB PHY,
controller and PLL IP metadata (`.ipc`/`.mod` and configuration headers)
are included next to their generated sources.

For protocol details, see:

- [docs/quickstart.md](docs/quickstart.md)
- [docs/endpoint-protocol.md](docs/endpoint-protocol.md)
- [docs/third-party-notices.md](docs/third-party-notices.md)

## Acknowledgements

- [enjoy-digital/litesdcard](https://github.com/enjoy-digital/litesdcard)
  (BSD-2-Clause; standalone wrapper generated from commit
  `17718d9258ac2dd62ac23e2eecd7ac613a050986`, see
  [docs/third-party-notices.md](docs/third-party-notices.md)).
- GOWIN USB 2.0 SoftPHY and USB 2.0 Device Controller IP documentation and
  the existing `usb2_soft` reference projects for the USB front-end pin map.
