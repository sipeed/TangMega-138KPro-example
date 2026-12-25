[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)    [![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC_BY--SA_4.0-lightgrey.svg)](https://creativecommons.org/licenses/by-sa/4.0/)  

# Tang Mega 138K Pro example

---
板卡介绍: [点我](https://wiki.sipeed.com/hardware/zh/tang/tang-mega-138k/mega-138k.html)
Introduction: [Click me](https://wiki.sipeed.com/hardware/en/tang/tang-mega-138k/mega-138k.html)
---

## Examples

This repository is being reorganized, and the verified DEMOs will be marked with ✅.


If you have any suggestions for these routines or find any bugs, please submit an issue.

***

### ae350

RISC-V AE350 Linux hardware demo for the Tang Mega 138K Pro board: AE350 SoC, 1 GiB DDR3, 4-bit SD card with hard DMA, RGMII Ethernet, I2C fan controller and WS2812 support. Currently a demo; see the roadmap in [`ae350/readme.md`](ae350/readme.md). RTL project is in [`ae350/ae350_linux_demo`](ae350/ae350_linux_demo/). Planned porting work: Tang Mega 138K (`GW5AST-LV484PGAC1/I0`; verify exact PG484A part/device marking).

Software (Linux kernel, bootloader, OpenSBI, rootfs and SD-card image): [Tang-Mega-138K-Linux](https://github.com/sipeed/Tang-Mega-138K-Linux).

> **Software repository note:** the primary repository is
> [sipeed/Tang-Mega-138K-Linux](https://github.com/sipeed/Tang-Mega-138K-Linux).
> While push permission to the primary repository is unavailable, a
> **temporary backup** is hosted at
> [kyonmiriam/Tang-Mega-138K-Linux](https://github.com/kyonmiriam/Tang-Mega-138K-Linux).
> The backup address is temporary and will be retired once the primary
> repository can be updated.

<br>

***

### audio

Play music or sine wave audio using the onboard audio DAC

<br>

***

### cam2hdmi_alt ✅

Output the images captured by OV5640 via DVI (HDMI)

<br>

***

### ddr_test ✅

An example to test onboard ddr memory, use the onboard LEDs or GAO to view the results.

<br>

***

### dvp_rgb

Demo with OV5640 camera and 480x272 rgb_screen.

Status: Unreviewed

TODOs:

- [ ] Add support for other screen resolutions(In progress)
- [ ] Check and upload the new demo.

<br>

***

### key_led  ✅

6 Leds with 3 Function keys.

<br>

***

### led

6 Leds with 1 Reset Keys

<br>

***

#### simple_video_out

Dual Hdmi Display example based on [svo](https://github.com/cliffordwolf/SimpleVOut)

![svo_example](./.assets/svo_example.png)

<br>

***

### pro_ddr_test ✅

Another example to test onboard ddr memory, use uart to view test results.

<br>

***

### rgb_screen

Demo to test RGB Screen.

<br>

***

### pcie_dma_demo 

Pcie Demo. Read its PDF for more information.

![pcie_speed_demo](./.assets/pcie_speed_demo.png)

Status: Unreviewed

TODOs:
- [ ] Transplant [DEMO for 138K](https://github.com/sipeed/TangMega-138K-example/tree/main/pcie_dma_demo)(In progress)
- [ ] Check and upload the new demo.

<br>

***

### m.2

SATA host demo using the onboard M.2 B-key interface (Q1 LN2/LN3), with a USB-UART debug console and raw UART-FIS passthrough mode.

TODOs:
- [ ] AHB port for AE350 SoC integration(in progress).
- [ ] Add SATA device demo.

<br>

***

### SFP+ ✅

**customized_phy**: Read [Gowin Customized PHY IP](sfp+/docs/manual/IPUG1024-1.5E_Gowin_Customized_PHY_IP%20User_Guide.pdf) For more information.

**10G_Serial_Ethernet**: DEMO for 10GbE Ethernet UDP Send Test Using SFP+.

### udp_rgmii_send

DEMO for 1GbE Ethernet UDP Send Test Using RJ45.

<br>

***

### usb2_soft ✅

A series about USB2 soft_PHY demo.
Support both high-speed & full-speed, use the onboard USB-C port marked **SOFT-USB**.

TODOs:
- [ ] Add **WINUSB** demo.

<br>

***

### ws2812

A demo to drive onboard ws2812, without reset key.

<br>

***

## License and third-party notices

Original hardware/RTL sources, scripts, project configuration and tools
authored for this repository are provided under **Apache-2.0** (see
[`LICENSE`](LICENSE)). Original documentation (`README.md` and the original
Markdown guides) is provided under **CC-BY-SA-4.0**, matching the software
companion repository convention.

GOWIN vendor-generated/protected IP files, generated netlists and GOWIN
manuals retain GOWIN's own terms; third-party components (for example RXV,
LiteEth, LiteSDCard, SVO, OpenCores I2C, verilog-uart and the GPL-2.0 PCIe
host driver) retain their respective licenses. See:

- [`LICENSING.md`](LICENSING.md) — license scope map and GPL boundary
- [`THIRD-PARTY-NOTICES.md`](THIRD-PARTY-NOTICES.md) — component/vendor
  notices and compliance notes
- [`SOURCE-OFFER.md`](SOURCE-OFFER.md) — source/rebuild map for prebuilt
  bitstreams and demo binaries
- [`LICENSES/`](LICENSES/README.md) — full license texts

<br>

***
