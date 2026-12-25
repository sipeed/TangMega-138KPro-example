# AE350 Linux quick start

This quick start shows how to build or program the AE350 Linux hardware demo
on the Sipeed Tang MEGA 138K Pro board and bring up the CPU serial console.

> **Temporary software backup:** the primary software repository is
> [sipeed/Tang-Mega-138K-Linux](https://github.com/sipeed/Tang-Mega-138K-Linux).
> While push permission to the primary repository is unavailable, a
> temporary backup is hosted at
> [kyonmiriam/Tang-Mega-138K-Linux](https://github.com/kyonmiriam/Tang-Mega-138K-Linux).
> The backup address is temporary and will be retired once the primary
> repository can be updated.

## Hardware and terminal

- Sipeed Tang MEGA 138K Pro board (GW5AST-138, device version B).
- A microSD/SD card with the software image prepared from
  [Tang-Mega-138K-Linux](https://github.com/sipeed/Tang-Mega-138K-Linux).
- A **3.3 V** USB-UART adapter connected to the CPU console on the board
  2x20 pin header:
  - adapter RX (input) <- board `R23` (`UART2_TXD`, `pin_header[11]`)
  - adapter TX (output) -> board `T25` (`UART2_RXD`, `pin_header[13]`)
  - adapter GND -> board GND
  - Do not connect a 5 V USB-UART adapter.
- A USB-C cable connected to the board's USB-C port marked **JTAG|UART** for
  FPGA configuration JTAG and the PL-side diagnostic UART on P15. This port is
  not the Linux CPU console.
- A serial terminal at **115200 8N1**, no flow control, raw mode:

```bash
stty -F /dev/ttyUSB<your-port> 115200 cs8 -cstopb -parenb -crtscts raw -echo
```

## 1. Build or program the FPGA bitstream

Using the prebuilt bitstream:

1. Extract `ae350_linux_demo/ae350_linux_demo.fs.7z` with 7-Zip
   (`7z x ae350_linux_demo/ae350_linux_demo.fs.7z`) to get
   `ae350_linux_demo.fs`.
2. Open GOWIN Programmer and download/program `ae350_linux_demo.fs`. Select
   external flash programming for persistent boot, or SRAM download for a
   temporary test.

For the legacy minimal demo, extract
`ae350_customized_demo/ae350_customized_demo.fs.7z` and program
`ae350_customized_demo.fs` in the same way (Flash A offset `0x000000` for
slot 1, or SRAM for a temporary test). The legacy project has no SD card,
Ethernet, I2C or other newer peripherals.

Or build from source with GOWIN IDE:

1. Open `ae350_linux_demo/ae350_linux_demo.gprj` (or
   `ae350_customized_demo/ae350_customized_demo.gprj` for the legacy demo)
   in GOWIN IDE V1.9.12.04 (64-bit).
2. Run synthesis and place-and-route to generate the bitstream.
3. Program the bitstream into the FPGA configuration flash for persistent
   boot, or download it to SRAM for a temporary test.

An **SRAM-only download is volatile**: it is lost on a power-cycle, and the
board reloads the image stored in external flash. If you use an SRAM
download for a quick test, do not power-cycle the board after loading.

The Flash A slot layout, the two-image GOWIN MultiBoot setup (AE350 app in
slot 1 at `0x000000`, SOFT_USB `usb_sd_flash_bridge` service image in slot 2
at `0x800000`), and the USB payload-update path are described in
[flash-multiboot.md](flash-multiboot.md).

## 2. Prepare the software SD card

The FPGA package contains the hardware design only. Use the software
repository for the bootloader, Linux kernel, device tree, root filesystem
and SD-card image:

- Primary: [https://github.com/sipeed/Tang-Mega-138K-Linux](https://github.com/sipeed/Tang-Mega-138K-Linux)
- Temporary backup (while primary-repo push permission is unavailable):
  [https://github.com/kyonmiriam/Tang-Mega-138K-Linux](https://github.com/kyonmiriam/Tang-Mega-138K-Linux)
  — the backup address is temporary.

The validated software setup uses a GPT SD card with a FAT32 boot partition
(partition 1) and an ext4 root partition (partition 2). Follow the
Tang-Mega-138K-Linux instructions to write or build the card image.

## 3. Boot and check the console

1. Insert the prepared SD card into the board SD slot.
2. Connect the 3.3 V USB-UART adapter to the 2x20 header pins listed above
   and open the header UART at 115200 8N1.
3. Power on or reset the board.

With the hardware bitstream loaded into external flash (or retained after an
SRAM download) and a valid SD card inserted, the header console shows the
U-Boot SPL/OpenSBI/U-Boot boot messages followed by the Linux kernel boot log
and a login prompt or shell (depending on the root filesystem configuration).

If the console stays silent or Linux does not start:

- Confirm that the FPGA bitstream was actually loaded (check `done_led`:
  brief on state while DDR3 initializes, then breathing when DDR3 is ready).
- If you used an SRAM download, confirm the board was not power-cycled; for
  persistent boot program the external FPGA flash instead.
- Confirm the 3.3 V USB-UART adapter is wired to header `R23`/`T25`/GND with
  TX and RX crossed, and that the terminal is 115200 8N1 with no flow control.
  The onboard USB-C `JTAG|UART` port is not the Linux CPU console.
- Confirm the SD card contains the software from Tang-Mega-138K-Linux and is
  inserted correctly.

## Ethernet

The board's RTL8211F PHY is connected through RGMII to LiteEth. In Linux it
appears as `eth0` (when enabled by the device tree in the software
repository). Use DHCP or a static address according to your network setup
and the Tang-Mega-138K-Linux documentation.

## Status LEDs and reset

- `ready_led`: follows the flash-chip-select activity latch.
- `done_led`: off during reset, on while waiting for DDR3 initialization,
  and breathing once DDR3 initialization is complete.
- `LED[5:0]`: active-low user LEDs connected to AE350 GPIO bits.
- Board reset: press the board reset button (`USR_RST`, U4) or assert the
  AE350 nSRST header input (`NSRST`, U17).

## Limitations and notes

- This package provides FPGA hardware/RTL and board documentation only.
  Linux software, U-Boot, OpenSBI and SD-card images are in
  [Tang-Mega-138K-Linux](https://github.com/sipeed/Tang-Mega-138K-Linux).
- The RXV SDHCI controller is present on PMOD0 in the RTL, but its PMOD0
  adapter pinout is unverified and it is disabled in the default Linux boot
  flow.
- The USB pins are safely parked and do not implement a USB device or host
  function.
- The WS2812 LED and Flash B share the atcspi200 SPI master; the normal
  WS2812 route is atcspi200 CS0.

See [hardware.md](hardware.md) for clocks, peripherals and board details,
and [flash-multiboot.md](flash-multiboot.md) for Flash A layout, MultiBoot
and the SOFT_USB service bitstream.
