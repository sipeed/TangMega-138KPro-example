[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)    [![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC_BY--SA_4.0-lightgrey.svg)](https://creativecommons.org/licenses/by-sa/4.0/)
<!-- Author: Rosemary_HSN -->

# Corresponding source and rebuild map for prebuilt artifacts

This repository ships prebuilt bitstreams, GOWIN project archives and demo
helper binaries so that a board can be brought up without rebuilding
everything first. Every prebuilt artifact here corresponds to source and
project configuration tracked in this repository (or to GOWIN vendor IP
supplied by GOWIN IDE); this page maps them to the rebuild path.

The GOWIN IDE/Programmer and encrypted GOWIN vendor IP are not included in
this repository; obtain them under GOWIN's terms. The software companion
(Linux kernel, U-Boot, OpenSBI, Buildroot, SD image) is a separate repository:
[sipeed/Tang-Mega-138K-Linux](https://github.com/sipeed/Tang-Mega-138K-Linux)
(temporary backup:
[kyonmiriam/Tang-Mega-138K-Linux](https://github.com/kyonmiriam/Tang-Mega-138K-Linux);
temporary address).

## Prebuilt bitstreams

| Artifact | Corresponding source / rebuild path | Notes |
| --- | --- | --- |
| `ae350/ae350_linux_demo/ae350_linux_demo.fs.7z` (inner `ae350_linux_demo.fs`) | Source and constraints in `ae350/ae350_linux_demo/` + `.gprj` + `impl/ae350_linux_demo_process_config.json`; built with GOWIN IDE V1.9.12.04 (64-bit, build 89079) | Custom AE350 Linux demo; includes GOWIN vendor IP and RXV/LiteEth-derived components plus LiteSDCard-derived `sd_litesdcard_glue*.v` listed in `THIRD-PARTY-NOTICES.md`; docs in `ae350/docs/` |
| `ae350/ae350_customized_demo/ae350_customized_demo.fs.7z` (inner `ae350_customized_demo.fs`) | Source in `ae350/ae350_customized_demo/` + `.gprj` + process config; built with GOWIN IDE V1.9.12.04 | Legacy minimal AE350 demo (DDR bridge fixes, vendor IP updated) |
| `usb2_soft/usb_sd_flash_bridge/usb_sd_flash_bridge.fs.7z` (inner `usb_sd_flash_bridge.fs`) | Source in `usb2_soft/usb_sd_flash_bridge/` + `.gprj` + `impl/usb_sd_flash_bridge_process_config.json`; built with GOWIN IDE V1.9.12.04 | Includes LiteSDCard BSD-2-Clause, GOWIN USB IP and original bridge RTL; host utility `host/soft_usb_bridge.py` |
| `m.2/SOFT_SATA_HOST/SOFT_SATA_HOST.fs.7z` | Source in `m.2/SOFT_SATA_HOST/` + `.gprj` + process config; built with GOWIN IDE V1.9.12.04 | Original SATA host demo; GOWIN SerDes/PLL IP, Alex Forencich UART and LAKKA MS5351 notice in `m.2/NOTICE.md` |
| `cam2hdmi_alt/cam2dvi/cam2dvi.fs.7z`, `ddr_test/Hynix_400MHz/ddr3_1v4_hs.fs.7z`, `dvp_rgb/ov5640_480_272/ov5640_480_272.fs.7z`, `key_led/key_led.fs.7z`, `led/led.fs.7z`, `pro_ddr_test/ddr_test_uart.fs.7z`, `rgb_screen/480_272_screen/480_272_screen.fs.7z`, `rgb_screen/800_480_screen/800_480_screen.fs.7z`, `sfp+/10G_Serial_Ethernet/XGbE_UDP/XGbE_UDP.fs.7z`, `simple_video_out/svo/hdmi.fs.7z`, `usb2_soft/usb_cy_bulkloop/cy_usb_bulkloop.fs.7z`, `usb2_soft/usb_cy_streamer/gowin_usb_refdesign.fs.7z`, `usb2_soft/usb_uart_loopback/usb_uart_loopback.fs.7z`, `ws2812/ws2812.fs.7z` | Each demo directory contains its RTL, constraints, `.gprj`/process config and (where applicable) IP configuration; rebuild in a compatible GOWIN IDE | Vendor IP, GOWIN docs and third-party components retain their notices; see `THIRD-PARTY-NOTICES.md` and component NOTICE files |
| `pcie_dma_demo/pcie_gen2(5G)/pcie_dma_demo_5g.fs.7z`, `pcie_dma_demo/pcie_gen3(8G)/pcie_dma_demo_8g.fs.7z` | Built from the PCIe project packaged in the matching `.gar` ZIP archive (`pcie_dma_demo_5g.gar` / `pcie_dma_demo_8g.gar`) | The PCIe source/config is inside `.gar`, not loose in the demo directory; GOWIN PCIe/SerDes IP and docs apply |
| `pcie_dma_demo/pcie_gen2(5G)/pcie_dma_demo_5g.gar`, `pcie_dma_demo/pcie_gen3(8G)/pcie_dma_demo_8g.gar` | GOWIN project archives (ZIP format) containing `pcie_dma_demo.gprj`, `.gprj.user`, `impl/*process_config.json`, `src/` RTL/constraints/IP/GAO files; extract the `.gar` and rebuild in a compatible GOWIN IDE | See `pcie_dma_demo/NOTICE.md`; vendor IP/docs retain GOWIN terms |
| `usb2_soft/usb_uart_loopback/usb_uart_loopback.fs` (unpacked) | Same source as `usb_uart_loopback.fs.7z` | GOWIN-generated bitstream text; see `usb2_soft/NOTICE.md` |

The `.fs` files are FPGA configuration images, not Linux/software binaries;
their source is the RTL/project content in this repository plus GOWIN vendor
IP generated from the tracked `.ipc`/`.mod` configurations.

## Generated netlists and GOWIN archives

- `*.vo` and `*.vg` files under demo `src/` and `temp/` directories are
  GOWIN synthesis/PnR-generated netlists for the corresponding project RTL
  and IP configuration in the same directory. Rebuild with GOWIN IDE; the
  encrypted vendor IP internals are supplied by GOWIN, not by this
  repository.
- `pcie_dma_demo/pcie_gen2(5G)/pcie_dma_demo_5g.gar` and
  `pcie_dma_demo/pcie_gen3(8G)/pcie_dma_demo_8g.gar` are GOWIN project
  archives (ZIP format) that contain the PCIe demo `pcie_dma_demo.gprj`,
  `.gprj.user`, process configuration and `src/` RTL/constraints/IP files.
  The `pcie_gen2(5G)` / `pcie_gen3(8G)` directories contain only the `.fs.7z`
  and `.gar` artifacts; extract the `.gar` to rebuild.

## PCIe host demo binaries

| Artifact | Corresponding source / rebuild path | License / notes |
| --- | --- | --- |
| `pcie_dma_demo/gowin_pcie_demo/gowin_pcie_demo/apps/dma_demo/dma_demo` | Source: `pcie_dma_demo/gowin_pcie_demo/gowin_pcie_demo/apps/dma_demo/dma_demo.c` + `apps/libs/gowin_utils.*` + `include/*`; rebuild with the Makefiles under `apps/` | GOWIN PCIe demo material; source and license notes in `pcie_dma_demo/NOTICE.md` |
| `pcie_dma_demo/gowin_pcie_demo/gowin_pcie_demo/bin/gowin_demo` | Shell wrapper script itself (tracked in `bin/gowin_demo`); it loads `driver/gowin_demo.ko` and invokes the built `dma_demo` | GOWIN PCIe demo helper script, not a compiled ELF |
| `pcie_dma_demo/gowin_pcie_demo/gowin_pcie_demo/utils/gw_reset`, `pcirescan`, `pcirescan_br` | Demo helper scripts in the same `utils/` directory | GOWIN PCIe demo material |
| `pcie_dma_demo/gowin_pcie_demo/gowin_pcie_demo/driver/gowin_demo_drv.c` | Source only (no prebuilt `.ko` shipped); build with the `driver/Makefile` against a matching Linux kernel | **GPL-2.0** (`MODULE_LICENSE("GPL")`); host-side test driver, keep out of FPGA RTL/bitstream |

## Software side

Linux kernel, U-Boot, OpenSBI, Buildroot rootfs, SD-card image builders and
their corresponding-source records live in the separate software repository
(primary or temporary backup above), not in this hardware repository. Do not
copy GPL software artifacts from there into this repository; see
[`LICENSING.md`](LICENSING.md).

If you need help locating the source or rebuild recipe for a specific
artifact, open an issue in this repository with the artifact path and hash.
