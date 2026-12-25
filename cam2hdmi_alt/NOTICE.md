<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
<!-- Author: Rosemary_HSN -->

# License notice for `cam2hdmi_alt/`

- Original cam2dvi integration/wrapper RTL, project files and documentation
  authored for this demo are original project work under **Apache-2.0**
  (code) / **CC-BY-SA-4.0** (docs) unless a file header or notice says
  otherwise.
- **I2C master core (Richard Herveille / OpenCores permissive notice):**
  `cam2dvi/src/i2c_master/i2c_master_bit_ctrl.v`,
  `i2c_master_byte_ctrl.v`, `i2c_master_defines.v` and related files carry
  the Copyright 2001 Richard Herveille notice; see
  [`../LICENSES/OpenCores-I2C-License.txt`](../LICENSES/OpenCores-I2C-License.txt).
- **Files without explicit license (Caojie headers):** `cam2dvi/src/syn_gen.v`
  and `testpattern.v` record `Created by: Caojie` with no explicit
  open-source license text. They are retained with attribution for demo
  reproducibility, are not covered by the repository's Apache-2.0 grant, and
  should be treated as all-rights-reserved until the author's redistribution
  terms are confirmed.
- **GOWIN vendor IP and documentation:** DDR3 memory interface, DVI TX,
  Video Frame Buffer, FIFO/PLL IP and generated `.vo`/`.vg` files remain
  under GOWIN software/IP terms
  ([`../LICENSES/GOWIN-IP-NOTICE.md`](../LICENSES/GOWIN-IP-NOTICE.md)); the
  GOWIN IPUG769 documents under `docs/` are GOWIN copyrighted reference
  documents, not CC-BY-SA-4.0.

The prebuilt `cam2dvi/cam2dvi.fs.7z` corresponds to the tracked source and
project configuration; see [`../SOURCE-OFFER.md`](../SOURCE-OFFER.md) and
[`../THIRD-PARTY-NOTICES.md`](../THIRD-PARTY-NOTICES.md).
