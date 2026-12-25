[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)    [![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC_BY--SA_4.0-lightgrey.svg)](https://creativecommons.org/licenses/by-sa/4.0/)
<!-- Author: Rosemary_HSN -->

# Licensing and GPL boundary

TangMega-138KPro-example is the **hardware/RTL companion repository** for the
Tang MEGA 138K Pro AE350 Linux demo. The software side lives separately in
[sipeed/Tang-Mega-138K-Linux](https://github.com/sipeed/Tang-Mega-138K-Linux)
(temporary backup while primary-repo push access is unavailable:
[kyonmiriam/Tang-Mega-138K-Linux](https://github.com/kyonmiriam/Tang-Mega-138K-Linux);
the backup address is temporary). This page is the quick map of which license
applies to which parts of the hardware repository and records the boundary
with the software repository.

- Full license texts: [`LICENSES/`](LICENSES/README.md)
- Detailed component/vendor notices:
  [`THIRD-PARTY-NOTICES.md`](THIRD-PARTY-NOTICES.md)
- Prebuilt bitstream/artifact source-offer map:
  [`SOURCE-OFFER.md`](SOURCE-OFFER.md)
- Component notices: [`ae350/NOTICE.md`](ae350/NOTICE.md),
  [`m.2/NOTICE.md`](m.2/NOTICE.md), [`usb2_soft/NOTICE.md`](usb2_soft/NOTICE.md),
  [`pcie_dma_demo/NOTICE.md`](pcie_dma_demo/NOTICE.md),
  [`simple_video_out/NOTICE.md`](simple_video_out/NOTICE.md),
  [`audio/NOTICE.md`](audio/NOTICE.md),
  [`cam2hdmi_alt/NOTICE.md`](cam2hdmi_alt/NOTICE.md),
  [`pro_ddr_test/NOTICE.md`](pro_ddr_test/NOTICE.md),
  [`usb2_soft/usb_sd_flash_bridge/docs/third-party-notices.md`](usb2_soft/usb_sd_flash_bridge/docs/third-party-notices.md)

## Quick license map

| Path / material | License | Notes |
| --- | --- | --- |
| Root `LICENSE`; original scripts, RTL/tools, configuration, project files and source authored for this repository (including the custom AE350 RTL, `m.2/SOFT_SATA_HOST` RTL, `usb2_soft/usb_sd_flash_bridge` RTL/host utility, and original demo code) | **Apache-2.0** | Original AE350/Sipeed work; full text in `LICENSES/Apache-2.0.txt`. Files with a more specific header control over this summary |
| `README.md`, `docs/`, component READMEs, `LICENSING.md`, `THIRD-PARTY-NOTICES.md`, `SOURCE-OFFER.md`, `NOTICE.md` files and other original documentation | **CC-BY-SA-4.0** | Original documentation; same documentation convention as the software companion repository |
| `ae350/ae350_linux_demo/src/BitSync.sv`, `RXV*.sv`, `RXV.svh`, `SDClockGen.sv`, `SDCmdEngine.sv`, `SDDataEngine.sv`, `SDDataFifo.sv`, `SDHCI.sv`, `SDHCIDMA.sv`, `SDHCIRegs.sv` | **Apache-2.0** | RXV SDHCI core by Jamie Iles (SPDX headers on the files) |
| `ae350/ae350_linux_demo/src/i2c_target_pca9548.v`, `pl_i2c_top_tap.v` | **MIT** | SPDX-License-Identifier: MIT headers |
| `ae350/ae350_linux_demo/src/eth_liteeth_glue.v` | **BSD-2-Clause** | Machine-generated Migen/LiteEth glue; LiteEth copyright Enjoy-Digital |
| `ae350/ae350_linux_demo/src/sd_litesdcard_glue.v`, `sd_litesdcard_glue_dual.v` | **BSD-2-Clause** | Machine-generated Migen LiteSDCard-derived CSR/DMA glue; copyright Enjoy-Digital / LambdaConcept |
| `usb2_soft/usb_sd_flash_bridge/src/litesdcard/litesdcard_standalone.v` | **BSD-2-Clause** | LiteSDCard standalone wrapper, commit `17718d9258ac2dd62ac23e2eecd7ac613a050986` |
| `simple_video_out/svo/src/hdmi/*.v`, `simple_video_out/svo/src/svo_hdmi.v` | **ISC** | SVO Simple Video Out core, Copyright 2014 Clifford Wolf |
| `cam2hdmi_alt/cam2dvi/src/i2c_master/`, `dvp_rgb/ov5640_480_272/src/i2c_master/` | **OpenCores I2C permissive notice** | WISHBONE I2C master by Richard Herveille, Copyright 2001; notice retained in headers and `LICENSES/OpenCores-I2C-License.txt` |
| `m.2/SOFT_SATA_HOST/src/misc/uart/uart.v`, `uart_tx.v`, `uart_rx.v` | **MIT** | Alex Forencich verilog-uart, Copyright 2014-2017 |
| `usb2_soft/usb_uart_loopback/src/uart/uart_rx.vhd`, `uart_tx.vhd` | **MIT** | Jakub Cabal `uart_for_fpga` |
| `pcie_dma_demo/gowin_pcie_demo/gowin_pcie_demo/driver/gowin_demo_drv.c` and its module build | **GPL-2.0** | Host-side Linux kernel module source (`MODULE_LICENSE("GPL")`), Copyright Shanghai Gowin Semiconductor; separate from the FPGA RTL/bitstream. `include/*_drv_uapi.h` and the userspace apps carry GOWIN demo copyright headers without GPL text and are not counted as GPL sources; treat them as GOWIN demo material |
| `pcie_dma_demo/gowin_pcie_demo/gowin_pcie_demo/apps/Makefile`, `apps/dma_demo/Makefile` | **BSD-style (Xilinx)** | Copyright 2018-2022 Xilinx, Inc.; header declares BSD-style license; standard BSD-3-Clause text in `LICENSES/BSD-3-Clause.txt` |
| `audio/audio_music/src/sd_card/` | **Third-party, no explicit license** | `sd_ctrl_top.v`, `sd_init.v`, `sd_read.v`, `sd_write.v` carry Copyright 正点原子 (Alientek) 2018-2028, all rights reserved; `sd_ctrl_read.v`/`sd_ctrl_read_top.v` carry no license header and use the same SD SPI/commented style (origin unconfirmed, treated conservatively as third-party); see `THIRD-PARTY-NOTICES.md` |
| `m.2/SOFT_SATA_HOST/src/clk_init/ms5351/v5351_ssc.sv`, `simple_iic.sv`, `pro_ddr_test/src/top.v` (LAKKA/MS5351 notes) | **Third-party / unconfirmed, no explicit license** | `v5351_ssc.sv` credits LAKKA; `simple_iic.sv` has no header and shares the adjacent MS5351 Chinese-comment style; `pro_ddr_test/src/top.v` has a `by:LAKKA` timing comment; reference project acknowledgment in `m.2/readme.md`; see `THIRD-PARTY-NOTICES.md` |
| `cam2hdmi_alt/cam2dvi/src/syn_gen.v`, `testpattern.v` | **Third-party, no explicit license** | Header records author Caojie; no explicit license text in the source tree; see `THIRD-PARTY-NOTICES.md` |
| `usb2_soft/usb_cy_bulkloop/src/sync_fifo/usb_fifo.v`, `usb2_soft/usb_cy_streamer/src/sync_fifo/usb_fifo.v`, `usb2_soft/usb_uart_loopback/src/sync_fifo/usb_fifo.v`, `usb2_soft/usb_uart_loopback/src/uart/uart.v`, `usb2_soft/usb_uart_loopback/src/uart/usb_uart_config.v`, and the three tracked `src/uart/usb_uart_config.v.bak` files (`usb_cy_bulkloop`, `usb_cy_streamer`, `usb_uart_loopback`) | **Third-party, no explicit license** | Headers credit GaoYun Semi / Winson; no explicit license text in the source tree; see `THIRD-PARTY-NOTICES.md` |
| GOWIN-generated/protected IP files, `.ipc`/`.mod` vendor IP configuration, `.vo`/`.vg` generated netlists and GOWIN manuals | **GOWIN vendor terms** | Copyright GOWIN Semiconductor Corporation; **not** Apache-2.0/CC-BY-SA-4.0; see `LICENSES/GOWIN-IP-NOTICE.md` |
| Prebuilt `.fs.7z` / `.fs` bitstreams, `.gar`, and demo binaries | Corresponding source in this repo unless noted | See `SOURCE-OFFER.md`; bitstreams/archives retain their embedded vendor/IP terms |

If a file carries an explicit SPDX header, copyright notice or a more
specific notice, that notice controls over this summary.

## GPL boundary and isolation from software

The hardware/RTL repository and the software repository
([Tang-Mega-138K-Linux](https://github.com/sipeed/Tang-Mega-138K-Linux)) are
**separate works**:

- The FPGA RTL and generated bitstreams in this repository are built without
  Linux kernel, U-Boot, Buildroot, musl or other GPL software. The interface
  to the software stack is the documented board/boot/ABI/device interface
  (bitstream + SD card + DTB + U-Boot/Linux handoff), not incorporation of
  GPL source into the RTL.
- The only GPL-2.0 source in this repository is the host-side PCIe demo
  kernel module `pcie_dma_demo/.../driver/gowin_demo_drv.c` (and its module
  build, declared by `MODULE_LICENSE("GPL")`); it is a host test driver for
  the PCIe demo, not part of any FPGA fabric. The UAPI headers
  `include/*_drv_uapi.h` carry GOWIN copyright/All-rights-reserved text with
  no GPL notice and are treated as GOWIN demo material shared with the
  userspace app. Keep the GPL driver isolated from the RTL/bitstream; do not
  copy it into Apache-2.0 RTL sources.
- Do **not** copy GPL-licensed files or prebuilt GPL binaries from
  `Tang-Mega-138K-Linux` (Linux, U-Boot, Buildroot artifacts, rootfs helpers,
  kernel modules, firmware, initramfs binaries) into this hardware
  repository or link them into the FPGA RTL. Keep GPL software in the
  software repository; share only Apache-2.0/otherwise-compatible files.
- The GOWIN vendor IP and vendor documentation remain under GOWIN terms in
  both repositories; the open-source licenses of this repository do not
  re-license them.

## Root LICENSE scope

The root [`LICENSE`](LICENSE) file contains the Apache-2.0 notice for the
original Apache-2.0 code in this repository. It does **not** re-license the
GOWIN vendor IP/documentation, BSD/MIT/ISC/OpenCores files, the GPL-2.0 PCIe
driver, or other third-party material listed in
[`THIRD-PARTY-NOTICES.md`](THIRD-PARTY-NOTICES.md).

The documentation badges at the top of the main Markdown guide files indicate
the repository's documentation convention (CC-BY-SA-4.0 for original
documentation) and, for pages that discuss the project as a whole, the
Apache-2.0 original code convention.

## External tools mentioned in documentation

Some guides mention optional host tools that are **not included** in this
repository, such as the GOWIN IDE/Programmer, GOWIN IP licenses, OpenOCD
(GPL-2.0+), GDB (GPL-3.0+) and other host utilities. Those tools remain under
their own licenses; installing or using them does not change the license of
this repository's original RTL/docs.
