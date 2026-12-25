<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
<!-- Author: Rosemary_HSN -->

# License texts

This directory contains the full license texts referenced by
[`../LICENSING.md`](../LICENSING.md) and
[`../THIRD-PARTY-NOTICES.md`](../THIRD-PARTY-NOTICES.md). The license texts
are the standard texts from the corresponding upstream projects/authors
(only trailing whitespace/indentation was normalized); the texts themselves
remain under their respective copyright and license terms.

| File | License / SPDX | Used by |
| --- | --- | --- |
| `Apache-2.0.txt` | Apache-2.0 | Original scripts, RTL/tools, build recipes, configuration and project sources in this repository (root `LICENSE`); RXV SDHCI files by Jamie Iles |
| `CC-BY-SA-4.0.txt` | CC-BY-SA-4.0 | Original documentation (`README.md`, `docs/`, component READMEs and NOTICE files) |
| `BSD-2-Clause.txt` | BSD-2-Clause | LiteEth glue (`eth_liteeth_glue.v`), AE350 LiteSDCard-derived glue (`sd_litesdcard_glue*.v`) and LiteSDCard (`usb_sd_flash_bridge/src/litesdcard/litesdcard_standalone.v`) |
| `BSD-3-Clause.txt` | BSD-3-Clause | Xilinx BSD-style headers in the PCIe demo userspace Makefiles (canonical BSD-3-Clause text; the Xilinx `LICENSE` file referenced by the Makefile headers is not shipped in this demo bundle) |
| `ISC.txt` | ISC | SVO (Simple Video Out) core files by Clifford Wolf in `simple_video_out/svo/` |
| `MIT.txt` | MIT | MIT-licensed AE350 helper files, Alex Forencich UART files in `m.2/`, and Jakub Cabal UART files in `usb2_soft/usb_uart_loopback/` |
| `GPL-2.0.txt` | GPL-2.0 | GOWIN PCIe demo kernel module source `pcie_dma_demo/.../driver/gowin_demo_drv.c` (declares `MODULE_LICENSE("GPL")`) |
| `OpenCores-I2C-License.txt` | Richard Herveille / OpenCores permissive I2C notice | I2C master files in `cam2hdmi_alt/cam2dvi/src/i2c_master/` and `dvp_rgb/ov5640_480_272/src/i2c_master/` |
| `GOWIN-IP-NOTICE.md` | Vendor notice (not an open-source license) | GOWIN-generated/protected IP, generated netlists and vendor manuals |

Third-party files whose source tree contains no explicit open-source license
are recorded separately in [`../THIRD-PARTY-NOTICES.md`](../THIRD-PARTY-NOTICES.md)
(Alientek SD-card SPI example files, LAKKA MS5351/pro_ddr files, Caojie
syn_gen/testpattern files and GaoYun Semi / Winson USB/UART files); no
license text is invented for those files.

The exact components, paths, pinned upstream sources and build-reproduction
information are listed in [`../THIRD-PARTY-NOTICES.md`](../THIRD-PARTY-NOTICES.md),
[`../LICENSING.md`](../LICENSING.md) and [`../SOURCE-OFFER.md`](../SOURCE-OFFER.md).
