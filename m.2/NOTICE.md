<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
<!-- Author: Rosemary_HSN -->

# License notice for `m.2/`

The original SATA host RTL, PHY/link/transport state machines, console,
project configuration and scripts in `SOFT_SATA_HOST/` are original project
work under **Apache-2.0** unless a file header or notice says otherwise.
Documentation in `m.2/readme.md` and `m.2/docs/` is **CC-BY-SA-4.0**.

Third-party and vendor material:

- **Alex Forencich verilog-uart (MIT):**
  `SOFT_SATA_HOST/src/misc/uart/uart.v`, `uart_tx.v`, `uart_rx.v`.
  Copyright 2014-2017 Alex Forencich; full MIT header is retained in the
  files; standard text in [`../LICENSES/MIT.txt`](../LICENSES/MIT.txt).
- **MS5351 files without explicit license:**
  `SOFT_SATA_HOST/src/clk_init/ms5351/v5351_ssc.sv` credits `LAKKA` in its
  header and contains no explicit open-source license text.
  `SOFT_SATA_HOST/src/clk_init/ms5351/simple_iic.sv` has no license/author
  header and shares the adjacent MS5351 Chinese-comment style; its origin is
  not independently confirmed, so it is treated conservatively with this
  third-party group. They are retained with attribution for demo
  reproducibility, are not covered by the repository's Apache-2.0 grant, and
  should be treated as all-rights-reserved until the authors' redistribution
  terms are confirmed. `m.2/readme.md` acknowledges
  [ZiyangYE/verilog_5351](https://github.com/ZiyangYE/verilog_5351) as a
  reference project.
- **GOWIN vendor IP and generated files:** `src/serdes/` (Customized PHY /
  SerDes), PLLs, `upar_arbiter` and other generated/protected IP files under
  `SOFT_SATA_HOST/src/`, plus `.ipc`, `.mod`, `.vo`, `.vg` and generated
  reports. Copyright GOWIN Semiconductor Corporation; subject to GOWIN
  software/IP license terms (`../LICENSES/GOWIN-IP-NOTICE.md`).

The prebuilt bitstream `SOFT_SATA_HOST/SOFT_SATA_HOST.fs.7z` corresponds to
the tracked source and project configuration; see
[`../SOURCE-OFFER.md`](../SOURCE-OFFER.md). Full license texts are in
[`../LICENSES/`](../LICENSES/README.md); see
[`../THIRD-PARTY-NOTICES.md`](../THIRD-PARTY-NOTICES.md) and
[`../LICENSING.md`](../LICENSING.md) for the GPL boundary (no GPL software
is included in this directory or linked into the SATA RTL).
