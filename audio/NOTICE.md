<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->
<!-- Author: Rosemary_HSN -->

# License notice for `audio/`

- Original audio demo top-level/driver RTL, project files and documentation
  authored for this directory are original project work under **Apache-2.0**
  (code) / **CC-BY-SA-4.0** (docs) unless a file header or notice says
  otherwise.
- **Third-party SD-card SPI example code without explicit license:**
  `audio_music/src/sd_card/sd_ctrl_top.v`, `sd_init.v`, `sd_read.v`,
  `sd_write.v` carry `Copyright(C) 正点原子 2018-2028` and `All rights
  reserved` (Alientek, www.openedv.com) with no open-source license text in
  the source tree. `audio_music/src/sd_card/sd_ctrl_read.v` and
  `sd_ctrl_read_top.v` carry no copyright/license header but use the same
  Chinese-comment SD SPI interface style; their origin is not independently
  confirmed, so they are treated conservatively together with this third-party
  group. These files are retained with attribution for demo reproducibility,
  are **not** covered by this repository's Apache-2.0 grant, and should be
  treated as all-rights-reserved until the copyright holder's redistribution
  terms are confirmed.
- GOWIN vendor IP/generated files (audio FIFO, PLLs, generated `.vo`,
  `.vg`, reports) are subject to GOWIN terms
  ([`../LICENSES/GOWIN-IP-NOTICE.md`](../LICENSES/GOWIN-IP-NOTICE.md)).

See [`../THIRD-PARTY-NOTICES.md`](../THIRD-PARTY-NOTICES.md),
[`../LICENSING.md`](../LICENSING.md) and
[`../SOURCE-OFFER.md`](../SOURCE-OFFER.md).
