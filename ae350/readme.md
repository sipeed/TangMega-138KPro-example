[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)    [![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC_BY--SA_4.0-lightgrey.svg)](https://creativecommons.org/licenses/by-sa/4.0/)  

# AE350 Linux - a RISC-V Linux hardware demo for Sipeed Tang MEGA 138K Pro FPGA Boards

This project is the FPGA hardware (fabric) demo for running Linux on the
GOWIN GW5AST-138K AE350 RISC-V SoC on the Sipeed
[Tang MEGA 138K Pro](https://wiki.sipeed.com/hardware/en/tang/tang-mega-138k/mega-138k-pro.html).
It provides the AE350 SoC integration, a 1 GiB DDR3 memory path, a 4-bit SD
card host with DMA, RGMII Gigabit Ethernet, UART console, an I2C
fan/temperature controller, WS2812 LED control and SPI flash support.

Software (Linux kernel, U-Boot, OpenSBI, root filesystem and SD-card image)
is maintained in the companion repository:
[Tang-Mega-138K-Linux](https://github.com/sipeed/Tang-Mega-138K-Linux).

## Main features

- AE350 RISC-V SoC (A25 hard core) with an 800 MHz CPU core clock and
  100 MHz AHB/APB buses.
- 1 GiB DDR3 memory through the customized AHB-to-DDR3 bridge with write
  buffering.
- 4-bit SD card interface (LiteX LiteSDCard glue) with ATCDMAC300 hard DMA.
- RGMII Gigabit Ethernet (LiteEth) with the onboard RTL8211F PHY.
- Onboard I2C fan/temperature controller: ADT7475-compatible register target,
  PCA9548 mux control (0x70/0x71) and Gowin ADC temperature sensor.
- WS2812 addressable RGB LED on atcspi200 CS0 (H16), and Flash B SPI access
  on CS1.
- UART2 CPU console (115200 8N1, on the 2x20 pin header) and UART1 header.
- PL-side TX-only diagnostic UART on P15 (separate from the CPU console).
- Optional RXV SDHCI controller on PMOD0 (present in RTL; disabled in the
  default Linux boot flow; PMOD0 adapter pinout is unverified).
- USB pins are parked safely; this design does not implement a USB function.

This demo is tested on Sipeed Tang MEGA 138K Pro
(**GW5AST-LV138FPG676AC1/I0**, device version B).

## Directory structure

```
| -- ae350_linux_demo
|    |-- src                      --> RTL sources and constraints
|    |-- impl                     --> project process configuration
|    `-- ae350_linux_demo.gprj    --> GOWIN project
| -- docs
|    |-- quickstart.md            --> build/program and first boot
|    `-- hardware.md              --> clocks, peripherals and board notes
`-- readme.md
```

## Getting started

Requirements:

- GOWIN IDE V1.9.12.04 (64-bit, build 89079). The project configuration is
  prepared for this version; some generated IP/constraint files retain
  headers from earlier GOWIN tool versions.
- Sipeed Tang MEGA 138K Pro board with a GW5AST-138 device.
- A microSD/SD card prepared with the software image from
  [Tang-Mega-138K-Linux](https://github.com/sipeed/Tang-Mega-138K-Linux)
  (not included in this hardware package).
- A **3.3 V** USB-UART adapter for the CPU UART2 console, wired to the board
  2x20 pin header (see below). Do not use a 5 V adapter.
- A USB-C cable for the onboard **JTAG|UART** port, used for FPGA
  configuration JTAG (and the PL-side diagnostic UART on P15; it is not the
  Linux CPU console).

How to use:

- Open `ae350_linux_demo/ae350_linux_demo.gprj` in GOWIN IDE and run the
  synthesis/place-and-route flow, then download the bitstream; or program an
  already-built bitstream with GOWIN Programmer.
- For persistent/standalone boot, program the FPGA configuration flash.
  An SRAM-only download is volatile and is lost on a power-cycle (the board
  then reloads the external-flash image).
- Prepare the bootable SD card using the software and SD-image instructions
  in [Tang-Mega-138K-Linux](https://github.com/sipeed/Tang-Mega-138K-Linux).
- Connect the CPU console UART2 (115200 8N1, no flow control) to the board
  2x20 header:
  - adapter RX (input) <- board `R23` (`UART2_TXD`, `pin_header[11]`)
  - adapter TX (output) -> board `T25` (`UART2_RXD`, `pin_header[13]`)
  - common GND
- Insert the SD card and reset or power-cycle the board. U-Boot, OpenSBI and
  Linux boot messages appear on the header UART. See
  [docs/quickstart.md](docs/quickstart.md).

## Hardware notes

The board-level clocking, peripheral assignment, reset behavior and LED
indications are summarized in [docs/hardware.md](docs/hardware.md).

- `ready_led` follows the flash-chip-select activity latch.
- `done_led` is off during reset, on while the DDR3 controller is not yet
  initialized, and breathing when DDR3 initialization is complete.
- User LEDs `LED[5:0]` are active-low and allocated to AE350 GPIO bits.
- The board reset button (`USR_RST`) and the JTAG nSRST input (`NSRST`)
  both feed the internal active-low reset path.
- The onboard USB-C port marked **JTAG|UART** is not the Linux CPU console;
  CPU UART2 is on the 2x20 header pins given above.

## Status and roadmap

This design is currently a **demo**, not a complete production platform.

- Future work may add DMA for peripherals such as Ethernet and WiFi, a SATA
  HBA, a USB host controller, HDMI output, and other peripherals.
- The memory bandwidth of the GOWIN official reference example was very
  limited. Getting memory bandwidth from single-digit MB/s to the current
  demo level took a large amount of optimization effort. In the future we
  may consider a major redesign of the bus-matrix architecture.
- As the design becomes larger, unless GOWIN is willing to deeply optimize
  the official toolchain, we may consider using
  [NextGowin](https://github.com/ZiyangYE/NextGowin) with its local Linux
  port.

## Companion software

Linux kernel, bootloader, OpenSBI, root filesystem and SD-card images for
this hardware design live in:

- [sipeed/Tang-Mega-138K-Linux](https://github.com/sipeed/Tang-Mega-138K-Linux)

## Development

The top module is `src/ae350_linux_demo.v`. The AE350 SoC integration,
external peripheral fabric, DDR3 bridge (`src/ddr3_memory/gw_ahb_ddr3.v`),
LiteSDCard glue, LiteEth glue, I2C fan controller and RXV SDHCI wrapper are
under `src/`.

For more details, see:

- [docs/quickstart.md](docs/quickstart.md)
- [docs/hardware.md](docs/hardware.md)

## Acknowledgements

Reference projects:

- GOWIN RiscV_AE350_SOC reference design
- [LiteX](https://github.com/enjoy-digital/litex) LiteSDCard and LiteEth
- RXV SDHCI core (Jamie Iles)
