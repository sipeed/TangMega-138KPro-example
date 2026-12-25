<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
<!-- Author: Rosemary_HSN -->

# License notice for `usb2_soft/`

Original USB2 soft-PHY demo RTL, `usb_sd_flash_bridge` RTL, the reference
host utility (`usb_sd_flash_bridge/host/soft_usb_bridge.py`), project files
and original documentation in this directory are original project work under
**Apache-2.0** (code) / **CC-BY-SA-4.0** (docs) unless a file header or
notice says otherwise.

Third-party and vendor material:

- **GOWIN USB 2.0 IP and generated files:** USB 2.0 SoftPHY, USB 2.0 Device
  Controller, Host Controller, integer-division/PLL/FIFO IP and generated
  `.vo`/`.vg`/constraint/report files in the demo directories. Copyright
  GOWIN Semiconductor Corporation; subject to GOWIN software/IP license
  terms (`../LICENSES/GOWIN-IP-NOTICE.md`). The vendor manuals under
  `docs/manuals/` are GOWIN copyrighted reference documents under GOWIN
  terms and are not CC-BY-SA-4.0.
- **LiteSDCard (BSD-2-Clause):**
  `usb_sd_flash_bridge/src/litesdcard/litesdcard_standalone.v` is a
  machine-generated standalone wrapper from
  [enjoy-digital/litesdcard](https://github.com/enjoy-digital/litesdcard)
  commit `17718d9258ac2dd62ac23e2eecd7ac613a050986`; Copyright 2017-2024
  Enjoy-Digital, Copyright 2017-2018 LambdaConcept. See
  [`usb_sd_flash_bridge/docs/third-party-notices.md`](usb_sd_flash_bridge/docs/third-party-notices.md).
- **Jakub Cabal UART (MIT):** `usb_uart_loopback/src/uart/uart_rx.vhd`,
  `uart_tx.vhd`; copyright Jakub Cabal `<jakubcabal@gmail.com>`,
  `uart_for_fpga`; MIT text in `../LICENSES/MIT.txt`.
- **Files without an explicit license (GaoYun Semi / Winson headers):**
  `usb_cy_bulkloop/src/sync_fifo/usb_fifo.v`,
  `usb_cy_streamer/src/sync_fifo/usb_fifo.v`,
  `usb_uart_loopback/src/sync_fifo/usb_fifo.v`,
  `usb_uart_loopback/src/uart/uart.v`,
  `usb_uart_loopback/src/uart/usb_uart_config.v`, and the tracked backup
  duplicates `usb_cy_bulkloop/src/uart/usb_uart_config.v.bak`,
  `usb_cy_streamer/src/uart/usb_uart_config.v.bak`,
  `usb_uart_loopback/src/uart/usb_uart_config.v.bak` carry `Created by
  :GaoYun Semi` / `Author :winson(Winson)` headers with no explicit
  open-source license text. They are retained with attribution for demo
  reproducibility, are not covered by the repository's Apache-2.0 grant, and
  should be treated as all-rights-reserved until the authors' redistribution
  terms are confirmed.

The prebuilt `*.fs.7z` / `usb_uart_loopback.fs` bitstreams correspond to the
tracked source and project configuration in each demo directory; see
[`../SOURCE-OFFER.md`](../SOURCE-OFFER.md). Full license texts are in
[`../LICENSES/`](../LICENSES/README.md); see
[`../THIRD-PARTY-NOTICES.md`](../THIRD-PARTY-NOTICES.md) and
[`../LICENSING.md`](../LICENSING.md) for details and the GPL boundary (no
GPL software is included in this directory or linked into the USB RTL).
