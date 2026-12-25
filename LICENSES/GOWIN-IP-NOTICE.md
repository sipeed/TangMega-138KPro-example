<!-- SPDX-License-Identifier: CC-BY-SA-4.0 -->

# GOWIN vendor IP and documentation notice

This repository includes GOWIN vendor-generated IP files, generated netlists
and vendor reference documents. They are **not** licensed under this
repository's Apache-2.0 / CC-BY-SA-4.0 terms. Their use is subject to the
applicable GOWIN software, IP-core and documentation license terms accepted
with the GOWIN IDE/Programmer installation.

This notice covers, among others:

- GOWIN-generated and/or protected RTL wrappers and IP sources containing
  `Copyright ... Gowin Semiconductor Corporation` / `GOWIN Semiconductor
  Corporation` headers, `pragma protect` blocks, and IP configuration files
  (`.ipc`, `.mod`), for example DDR3 memory interfaces, FIFOs, PLLs, SerDes
  / Customized PHY, DVI TX, Video Frame Buffer, Ten_Giga_Ethernet_MAC,
  Integer Division, USB 2.0 SoftPHY / Device Controller / Host Controller,
  GAO and RiscV_AE350_SOC.
- GOWIN-generated netlists and implementation outputs (`.vo`, `.vg` and
  related generated reports) derived from those IP cores and the project
  sources.
- GOWIN vendor user guides, application notes and reference manuals under
  `cam2hdmi_alt/docs/`, `ddr_test/docs/`, `key_led/docs/`,
  `pcie_dma_demo/docs/`, `sfp+/docs/manual/` and
  `usb2_soft/docs/manuals/` (copyright GOWIN Semiconductor Corporation).

The corresponding `.ipc`/`.mod`/project files are retained in this
repository for build reproducibility. The encrypted/internal vendor source
is supplied by GOWIN IDE, not by this repository, and no GOWIN license text
is redistributed here. Refer to your GOWIN license agreement for the full
terms. Do not redistribute vendor IP files or vendor manuals separately from
the applicable GOWIN terms.
