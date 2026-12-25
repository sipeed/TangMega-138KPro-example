[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)    [![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC_BY--SA_4.0-lightgrey.svg)](https://creativecommons.org/licenses/by-sa/4.0/)

# Third-party notices

This component notice complements the repository-level
[`LICENSING.md`](../../../LICENSING.md),
[`THIRD-PARTY-NOTICES.md`](../../../THIRD-PARTY-NOTICES.md) and
[`LICENSES/`](../../../LICENSES/README.md).

## LiteSDCard

`src/litesdcard/litesdcard_standalone.v` is a machine-generated standalone
wrapper (SDCore + SDPHY + CSR bus, no CPU/SoC/DMA) produced with Migen from
[enjoy-digital/litesdcard](https://github.com/enjoy-digital/litesdcard) at
commit `17718d9258ac2dd62ac23e2eecd7ac613a050986`.

LiteSDCard is distributed under the BSD 2-Clause license:

- Copyright 2017-2024 Enjoy-Digital
- Copyright 2017-2018 LambdaConcept

The full license notice is preserved at the top of
`src/litesdcard/litesdcard_standalone.v`.

Redistribution and use in source and binary forms, with or without
modification, are permitted provided that the following conditions are met:

1. Redistributions of source code must retain the above copyright notice,
   this list of conditions and the following disclaimer.
2. Redistributions in binary form must reproduce the above copyright
   notice, this list of conditions and the following disclaimer in the
   documentation and/or other materials provided with the distribution.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT OWNER OR CONTRIBUTORS BE
LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR
CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN
CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE)
ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
POSSIBILITY OF SUCH DAMAGE.

## GOWIN IP

`src/usb2_0_softphy/`, `src/usb_device_controller/`, and
`src/gowin_pll/` contain GOWIN generated/protected IP files for the
GW5AST-138 device as produced by GOWIN IDE V1.9.12.04. Their use is subject
to the applicable GOWIN software/IP license terms.
