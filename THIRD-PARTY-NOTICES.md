[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)    [![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC_BY--SA_4.0-lightgrey.svg)](https://creativecommons.org/licenses/by-sa/4.0/)
<!-- Author: Rosemary_HSN -->

# Third-party notices

This repository contains original FPGA hardware/RTL sources, project files
and documentation for Tang MEGA 138K Pro demos, together with GOWIN
vendor-generated IP, vendor documentation and third-party open-source
components. This file lists the third-party material, its copyright holders,
licenses and any compliance caveats.

- Full license texts: [`LICENSES/README.md`](LICENSES/README.md)
- License scope map and GPL boundary: [`LICENSING.md`](LICENSING.md)
- Prebuilt artifact source/reproduction map: [`SOURCE-OFFER.md`](SOURCE-OFFER.md)
- Component notices: [`ae350/NOTICE.md`](ae350/NOTICE.md),
  [`m.2/NOTICE.md`](m.2/NOTICE.md), [`usb2_soft/NOTICE.md`](usb2_soft/NOTICE.md),
  [`pcie_dma_demo/NOTICE.md`](pcie_dma_demo/NOTICE.md),
  [`simple_video_out/NOTICE.md`](simple_video_out/NOTICE.md),
  [`audio/NOTICE.md`](audio/NOTICE.md),
  [`cam2hdmi_alt/NOTICE.md`](cam2hdmi_alt/NOTICE.md),
  [`pro_ddr_test/NOTICE.md`](pro_ddr_test/NOTICE.md)

## Original work

- Original scripts, RTL/tools, project/constraint configuration and source
  authored for this repository (including the custom AE350 RTL,
  `m.2/SOFT_SATA_HOST` RTL, `usb2_soft/usb_sd_flash_bridge` RTL/host utility,
  and original demo code): **Apache-2.0** (`LICENSE`,
  `LICENSES/Apache-2.0.txt`).
- Original documentation (`README.md`, `docs/`, component READMEs and
  `NOTICE.md` files): **CC-BY-SA-4.0**.
- Files with their own SPDX/copyright header or component notice retain that
  license; the summary below is a guide, not a replacement for the file
  headers.

## GOWIN vendor IP, generated files and documentation

Copyright GOWIN Semiconductor Corporation / Shanghai Gowin Semiconductor
Technology Co.,Ltd. (and GOWIN headers in generated files). These are **not**
licensed under Apache-2.0 or CC-BY-SA-4.0; use is subject to the GOWIN
software/IP/documentation license terms. See
[`LICENSES/GOWIN-IP-NOTICE.md`](LICENSES/GOWIN-IP-NOTICE.md).

- Protected/generated IP RTL and wrappers (`.v`/`.sv` with GOWIN
  `Copyright ... Gowin Semiconductor` headers or `pragma protect` blocks),
  generated IP configuration (`.ipc`, `.mod`) and generated netlists
  (`.vo`, `.vg`) across the demo directories, including DDR3 memory
  interfaces, FIFOs, PLLs/clocks, Customized PHY / SerDes, DVI TX, Video
  Frame Buffer, Ten_Giga_Ethernet_MAC, Integer Division, GAO, USB 2.0
  SoftPHY/Device Controller/Host Controller, and RiscV_AE350_SOC.
- GOWIN-generated `.cst`/`.sdc` file headers in the demo projects.
- GOWIN vendor documents (PDF): `cam2hdmi_alt/docs/IPUG769-*.pdf`,
  `ddr_test/docs/IPUG281-*.pdf`, `key_led/docs/UG306*.pdf`,
  `pcie_dma_demo/docs/PCIe_demo_guide_*.pdf`,
  `sfp+/docs/manual/IPUG1024-*.pdf`,
  `sfp+/docs/manual/SUG114-*.pdf` and `usb2_soft/docs/manuals/{EN,ZH}/*.pdf`.
  These vendor manuals are included for reference under GOWIN terms and are
  not re-licensed as CC-BY-SA-4.0.

## AE350 RXV SDHCI (Jamie Iles)

Files: `ae350/ae350_linux_demo/src/BitSync.sv`,
`RXVADFF.sv`, `RXVDFF.sv`, `SDClockGen.sv`, `SDCmdEngine.sv`,
`SDDataEngine.sv`, `SDDataFifo.sv`, `SDHCI.sv`, `SDHCIDMA.sv`,
`SDHCIRegs.sv` (and the accompanying `RXV.svh`).
Copyright 2026 Jamie Iles. License: **Apache-2.0** (SPDX headers present in
the source files; `LICENSES/Apache-2.0.txt`).

## AE350 MIT helper files

Files: `ae350/ae350_linux_demo/src/i2c_target_pca9548.v`,
`pl_i2c_top_tap.v`. SPDX-License-Identifier: **MIT**
(`LICENSES/MIT.txt`).

## LiteEth glue (BSD-2-Clause)

File: `ae350/ae350_linux_demo/src/eth_liteeth_glue.v`, machine-generated
using Migen for the LiteEth AE350 integration. LiteEth is Copyright
Enjoy-Digital and distributed under **BSD-2-Clause**; see
[LiteEth](https://github.com/enjoy-digital/liteeth) and
`LICENSES/BSD-2-Clause.txt`.

## LiteSDCard (BSD-2-Clause)

Files:

- `usb2_soft/usb_sd_flash_bridge/src/litesdcard/litesdcard_standalone.v` —
  machine-generated standalone wrapper from
  [enjoy-digital/litesdcard](https://github.com/enjoy-digital/litesdcard)
  commit `17718d9258ac2dd62ac23e2eecd7ac613a050986`; the full notice is
  preserved at the top of the source file.
- `ae350/ae350_linux_demo/src/sd_litesdcard_glue.v` and
  `sd_litesdcard_glue_dual.v` — machine-generated Migen LiteSDCard-derived
  CSR/DMA glue (no standalone license header in the generated files; the
  upstream LiteSDCard terms apply).

Copyright 2017-2024 Enjoy-Digital; Copyright 2017-2018 LambdaConcept;
**BSD-2-Clause** (`LICENSES/BSD-2-Clause.txt`). Also see
[`usb2_soft/usb_sd_flash_bridge/docs/third-party-notices.md`](usb2_soft/usb_sd_flash_bridge/docs/third-party-notices.md).

## SVO — Simple Video Out (ISC)

Files under `simple_video_out/svo/src/hdmi/` (including `svo_utils.v`,
`svo_hdmi_top.v`, `svo_enc.v`, `svo_tmds.v`, `svo_vdma.v` and the other
SVO core sources) and `simple_video_out/svo/src/svo_hdmi.v`.
Copyright 2014 Clifford Wolf <clifford@clifford.at>; **ISC** license
(permission-to-use notice in each file; standard text in `LICENSES/ISC.txt`).

## I2C master core (Richard Herveille / OpenCores)

Files under `cam2hdmi_alt/cam2dvi/src/i2c_master/` (`i2c_master_bit_ctrl.v`,
`i2c_master_byte_ctrl.v`, `i2c_master_defines.v`, etc.) and
`dvp_rgb/ov5640_480_272/src/i2c_master/`.
Copyright 2001 Richard Herveille; WISHBONE I2C master downloaded from
OpenCores. License: permissive notice requiring the copyright statement and
associated disclaimer be retained; full notice is in
`LICENSES/OpenCores-I2C-License.txt` and in each source header.

## Alex Forencich verilog-uart (MIT)

Files: `m.2/SOFT_SATA_HOST/src/misc/uart/uart.v`, `uart_tx.v`, `uart_rx.v`.
Copyright 2014-2017 Alex Forencich; **MIT** license (full header retained in
the files; standard text in `LICENSES/MIT.txt`).

## Jakub Cabal UART (MIT)

Files: `usb2_soft/usb_uart_loopback/src/uart/uart_rx.vhd`, `uart_tx.vhd`.
Copyright Jakub Cabal <jakubcabal@gmail.com>, `uart_for_fpga`; **MIT**
license (header in the VHDL files; `LICENSES/MIT.txt`).

## GOWIN PCIe demo host software and Xilinx Makefiles

Under `pcie_dma_demo/gowin_pcie_demo/gowin_pcie_demo/`:

- `driver/gowin_demo_drv.c` — Shanghai Gowin Semiconductor copyright; the
  kernel module declares `MODULE_LICENSE("GPL")` and is **GPL-2.0**
  (`LICENSES/GPL-2.0.txt`). Host-side test driver only; keep separate from
  FPGA RTL/bitstream.
- `include/gowin_pcie_bar_drv_uapi.h`, `include/gowin_pcie_test_drv_uapi.h`
  — Shanghai Gowin copyright/All-rights-reserved headers with **no GPL
  notice**; these UAPI headers are treated as GOWIN PCIe demo material
  shared with the userspace app (not counted as GPL-2.0 source).
- `apps/Makefile`, `apps/dma_demo/Makefile` — Copyright 2018-2022 Xilinx,
  Inc.; headers declare a **BSD-style** license (standard canonical
  BSD-3-Clause text in `LICENSES/BSD-3-Clause.txt`; the Xilinx `LICENSE`
  file referenced by the header is not shipped in this demo bundle).
- `apps/dma_demo/dma_demo.c`, `apps/libs/gowin_utils.*`, `utils/*`, prebuilt
  `apps/dma_demo/dma_demo` and the shell wrapper `bin/gowin_demo` — GOWIN
  PCIe demo material; see [`pcie_dma_demo/NOTICE.md`](pcie_dma_demo/NOTICE.md)
  and [`SOURCE-OFFER.md`](SOURCE-OFFER.md).

## Third-party files without an explicit open-source license

The compliance scan found the following third-party copyright headers but no
explicit open-source license grant in the source tree. They are retained with
their original copyright notices for demo reproducibility; they are **not**
covered by this repository's Apache-2.0/CC-BY-SA-4.0 grant. Treat them as
all-rights-reserved and obtain permission from the copyright holder before
redistributing or reusing them outside this demo context:

- `audio/audio_music/src/sd_card/sd_ctrl_top.v`, `sd_init.v`, `sd_read.v`,
  `sd_write.v` — Copyright(C) 正点原子 (Alientek) 2018-2028, All rights
  reserved; header states 正点原子, www.openedv.com. `sd_ctrl_read.v` and
  `sd_ctrl_read_top.v` have no copyright/license header but use the same
  Chinese-comment SD SPI interface style; their origin is not independently
  confirmed, so they are treated conservatively with the same third-party
  notice. See [`audio/NOTICE.md`](audio/NOTICE.md).
- `m.2/SOFT_SATA_HOST/src/clk_init/ms5351/v5351_ssc.sv` — header credits
  LAKKA (`By: LAKKA`) with no explicit license text;
  `src/clk_init/ms5351/simple_iic.sv` has no license/author header and shares
  the adjacent MS5351 Chinese-comment style (treated conservatively as
  third-party/MS5351-reference-derived pending confirmation). `m.2/readme.md`
  acknowledges [ZiyangYE/verilog_5351](https://github.com/ZiyangYE/verilog_5351)
  as a reference project. See [`m.2/NOTICE.md`](m.2/NOTICE.md).
- `pro_ddr_test/src/top.v` — contains a timing-fix comment `//2024/04/14
  by:LAKKA`; no explicit open-source license text is present in the file.
  See [`pro_ddr_test/NOTICE.md`](pro_ddr_test/NOTICE.md).
- `cam2hdmi_alt/cam2dvi/src/syn_gen.v`, `testpattern.v` — headers record
  `Created by: Caojie`; no explicit open-source license text is present in
  the source tree. See [`cam2hdmi_alt/NOTICE.md`](cam2hdmi_alt/NOTICE.md).
- `usb2_soft/usb_cy_bulkloop/src/sync_fifo/usb_fifo.v`,
  `usb2_soft/usb_cy_streamer/src/sync_fifo/usb_fifo.v`,
  `usb2_soft/usb_uart_loopback/src/sync_fifo/usb_fifo.v`,
  `usb2_soft/usb_uart_loopback/src/uart/uart.v`,
  `usb2_soft/usb_uart_loopback/src/uart/usb_uart_config.v`, and the tracked
  backup duplicates `usb2_soft/usb_cy_bulkloop/src/uart/usb_uart_config.v.bak`,
  `usb2_soft/usb_cy_streamer/src/uart/usb_uart_config.v.bak`,
  `usb2_soft/usb_uart_loopback/src/uart/usb_uart_config.v.bak` — headers
  credit `GaoYun Semi` / `winson(Winson)`; no explicit open-source license
  text is present in the source tree. See
  [`usb2_soft/NOTICE.md`](usb2_soft/NOTICE.md).

## `m.2` reference projects and acknowledgements

`m.2/readme.md` acknowledges
[WangXuan95/FPGA-SATA-HBA](https://github.com/WangXuan95/FPGA-SATA-HBA),
[Alex Forencich/verilog-uart](https://github.com/alexforencich/verilog-uart)
(MIT, files listed above) and
[ZiyangYE/verilog_5351](https://github.com/ZiyangYE/verilog_5351). Original
SATA host RTL, PHY/link/transport state machines, console, docs and build
configuration in `m.2/SOFT_SATA_HOST/` are this repository's Apache-2.0
work unless a file header or notice says otherwise; GOWIN SerDes/PLL IP and
generated files remain under GOWIN terms.

## Upstream tools not included

GOWIN IDE/Programmer and GOWIN IP source are not included in this
repository. Optional host tools mentioned in guides (OpenOCD GPL-2.0+, GDB
GPL-3.0+, etc.) remain under their own licenses.
