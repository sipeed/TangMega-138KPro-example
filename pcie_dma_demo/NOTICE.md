<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
<!-- Author: Rosemary_HSN -->

# License notice for `pcie_dma_demo/`

The PCIe DMA demo RTL/project configuration and original demo scripts are
GOWIN/Sipeed demo material, and original documentation in `pcie_dma_demo/`
is **CC-BY-SA-4.0** unless a file header or notice says otherwise. The
design uses GOWIN PCIe/SerDes vendor IP and generated files, which remain
subject to GOWIN software/IP license terms
([`../LICENSES/GOWIN-IP-NOTICE.md`](../LICENSES/GOWIN-IP-NOTICE.md)). The
GOWIN user guides under `docs/` are GOWIN copyrighted reference documents
and are not CC-BY-SA-4.0.

Host-side test software under `gowin_pcie_demo/gowin_pcie_demo/`:

- `driver/gowin_demo_drv.c` — Copyright Shanghai Gowin Semiconductor
  Technology Co.,Ltd.; the kernel module declares `MODULE_LICENSE("GPL")`
  and is **GPL-2.0** ([`../LICENSES/GPL-2.0.txt`](../LICENSES/GPL-2.0.txt)).
- `include/gowin_pcie_bar_drv_uapi.h`, `include/gowin_pcie_test_drv_uapi.h`
  — Shanghai Gowin copyright/All-rights-reserved headers with **no GPL
  notice**. They are shared UAPI headers used by the GPL kernel module and
  the userspace app; they are treated here as GOWIN PCIe demo material and
  are not counted as GPL-2.0 source.
- `apps/Makefile`, `apps/dma_demo/Makefile` — Copyright 2018-2022 Xilinx,
  Inc.; headers declare a **BSD-style** license (canonical BSD-3-Clause text
  in [`../LICENSES/BSD-3-Clause.txt`](../LICENSES/BSD-3-Clause.txt); the
  Xilinx `LICENSE` file referenced by the header is not present in this demo
  bundle).
- `apps/dma_demo/dma_demo.c`, `apps/libs/gowin_utils.*`, `utils/*` and the
  prebuilt binary `apps/dma_demo/dma_demo` are GOWIN PCIe demo material;
  `bin/gowin_demo` is a shell wrapper script that loads the kernel module
  and invokes the built `dma_demo`. See
  [`../SOURCE-OFFER.md`](../SOURCE-OFFER.md).

**GPL boundary:** the GPL-2.0 PCIe kernel driver is host-side demo software
only. Do not copy it into FPGA RTL or link it into the fabric; see
[`../LICENSING.md`](../LICENSING.md).
