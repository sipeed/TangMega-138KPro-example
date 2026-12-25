<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
<!-- Author: Rosemary_HSN -->

# License notice for `ae350/`

The custom AE350 RTL, project/constraint configuration, scripts and tools
authored for this directory are original project work under **Apache-2.0**
(root `LICENSE`, `../LICENSES/Apache-2.0.txt`) unless a file header or notice
says otherwise. Original documentation in `ae350/readme.md` and `ae350/docs/`
is **CC-BY-SA-4.0**.

Third-party and vendor material in this directory:

- **RXV SDHCI core (Jamie Iles, Apache-2.0):**
  `ae350_linux_demo/src/BitSync.sv`, `RXVADFF.sv`, `RXVDFF.sv`,
  `SDClockGen.sv`, `SDCmdEngine.sv`, `SDDataEngine.sv`, `SDDataFifo.sv`,
  `SDHCI.sv`, `SDHCIDMA.sv`, `SDHCIRegs.sv` and the accompanying `RXV.svh`.
  Copyright 2026 Jamie Iles; SPDX headers are present in the source files.
- **MIT-licensed AE350 helpers:** `ae350_linux_demo/src/i2c_target_pca9548.v`
  and `pl_i2c_top_tap.v` (SPDX-License-Identifier: MIT).
- **LiteEth glue (BSD-2-Clause):** `ae350_linux_demo/src/eth_liteeth_glue.v`
  is machine-generated using Migen for LiteEth (Copyright Enjoy-Digital;
  see `../LICENSES/BSD-2-Clause.txt`).
- **LiteSDCard-derived glue (BSD-2-Clause):**
  `ae350_linux_demo/src/sd_litesdcard_glue.v` and
  `sd_litesdcard_glue_dual.v` are machine-generated Migen glue derived from
  LiteSDCard (Copyright 2017-2024 Enjoy-Digital; Copyright 2017-2018
  LambdaConcept; see `../LICENSES/BSD-2-Clause.txt`). The generated files do
  not carry their own license header; the upstream LiteSDCard terms apply.
- **GOWIN vendor IP and generated files:** DDR3 memory interface, FIFOs,
  PLLs, RiscV_AE350_SOC and other generated/protected IP under
  `ae350_linux_demo/src/` and `ae350_customized_demo/src/`, plus `.ipc`,
  `.mod`, `.vo`, `.vg` and generated constraint/report files. Copyright
  GOWIN Semiconductor Corporation; subject to GOWIN software/IP license
  terms, not Apache-2.0/CC-BY-SA-4.0. See
  `../LICENSES/GOWIN-IP-NOTICE.md`.

Prebuilt legacy/Linux bitstreams (`*.fs.7z`) correspond to the tracked
source and project configuration in this directory; see
[`../SOURCE-OFFER.md`](../SOURCE-OFFER.md). Full license texts are in
[`../LICENSES/`](../LICENSES/README.md); details and GPL boundary are in
[`../THIRD-PARTY-NOTICES.md`](../THIRD-PARTY-NOTICES.md) and
[`../LICENSING.md`](../LICENSING.md).
