[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](https://opensource.org/licenses/Apache-2.0)    [![License: CC BY-SA 4.0](https://img.shields.io/badge/License-CC_BY--SA_4.0-lightgrey.svg)](https://creativecommons.org/licenses/by-sa/4.0/)  

# SATA - a SATA host demo for Sipeed Tang MEGA 138K Pro FPGA Boards

This project is a SATA host demo for the GOWIN GW5AST-138K on the Sipeed
[Tang MEGA 138K Pro](https://wiki.sipeed.com/hardware/en/tang/tang-mega-138k/mega-138k-pro.html).
It uses the onboard M.2 B-key SATA interface (Q1 LN2/LN3) and provides a
debug console plus a raw UART-FIS mode for sending and receiving SATA FIS
frames from a terminal.

## Main features

- M.2 B-key SATA host on Q1 LN2/LN3 with automatic rate negotiation.
- Debug console over the onboard USB-UART at 115200 8N1.
- Raw UART-FIS mode: send and receive SATA FIS frames as ASCII-HEX lines,
  including PM Port field addressing for Port Multiplier (PMP) devices.
- Status and link diagnostics on the onboard LEDs and UART console.
- Read-only IDENTIFY / READ probe commands from the console.

This demo is tested on Sipeed Tang MEGA 138K Pro
(**GW5AST-LV138FP676AC1/I0** or **GW5AST-LV138FP676AES**).

## SFP1 loopback variant

The default build (`USE_SFP1 = 0`) drives the M.2 SATA interface on Q1 LN2/LN3.
The same source also includes an optional SFP+ loopback test (`USE_SFP1 = 1`
in `src/top.v`) that uses Q1 LN1 for 8B/10B loopback data and SerDes/OOB
bring-up checks through the SFP+ cage. It is a hardware bring-up/diagnostic
variant, not a SATA storage port.

## Directory structure

```
| -- docs
|    |-- quickstart.md               --> UART-FIS quick start
|    `-- uart-console-protocol.md    --> debug console & UART-FIS protocol
| -- SOFT_SATA_HOST
|    |-- src                         --> project sources and constraints
|    |-- impl                        --> project configuration
|    |-- SOFT_SATA_HOST.fs.7z        --> prebuilt bitstream (zipped)
|    `-- SOFT_SATA_HOST.gprj         --> GOWIN project
```

## Getting started

Requirements:
- GOWIN IDE V1.9.12.04 (64-bit, build 89079) — the build-time version
  used for the project and the prebuilt bitstream.
- Sipeed Tang MEGA 138K Pro board.
- A M.2 B-key SATA SSD.
- USB-C data cable for the debug UART on the side marked **JTAG|UART**.

How to use:
- Install the M.2 SATA SSD in the onboard M.2 slot.
- Connect the board to your PC via the debug USB-C port.
- Open `SOFT_SATA_HOST/SOFT_SATA_HOST.gprj` in GOWIN IDE, or unzip
  `SOFT_SATA_HOST/SOFT_SATA_HOST.fs.7z` and download the bitstream with
  GOWIN Programmer.
- Open the debug UART at **115200 8N1**, no flow control, raw mode.
- Wait for the link to come up, then use the console or press `F` to enter
  raw UART-FIS mode. See [docs/quickstart.md](docs/quickstart.md).

Note: the USB-C cable must be connected to the USB-C port on the side with
the **JTAG|UART** mark.

## LEDs

This demo uses the onboard LEDs to show link and clock status
(`LED0` is on the far right):

| LED | Description | Expected situation |
|---|---|---|
| LED0 | SATA RX signal detect | ON when the link carries activity |
| LED1 | Word-align link / rate status | ON when linked; blinking during rate fallback |
| LED2 | Lane PLL lock | ON |
| LED3 | CDR lock; once linked, rate tier MSB | ON / tier indication |
| LED4 | K28.5 lock; once linked, rate tier LSB | ON / tier indication |
| LED5 | System ready | ON when clocks and SYS_TWI are ready |

Once linked, `{LED3, LED4}` indicates the negotiated rate:
`11` = 6 Gbps, `10` = 3 Gbps, `01` = 1.5 Gbps, `00` = no clock.

Additional status LEDs:
- `led_sys_twi_conflict`: ON on a SYS_TWI conflict.
- `led_usr_clk`: heartbeat.
- `ready_led` / `done_led`: clock-tree ready and system-ready indication.

The `key0` button resets the design.

## Important

- Raw UART-FIS mode forwards whatever SATA FIS bytes you send. It does not
  validate or synthesize FIS contents. Non-read FIS commands can modify or
  corrupt the attached disk; use a spare or backed-up SSD for experiments.
- Power Management (PM) support is integrated but has not yet been tested.
- Port Multiplier (PMP) support is integrated but has not yet been tested on
  this board. The default M.2 connection is direct-attached; PMP use requires
  an external Port Multiplier/backplane and suitable power.
- Only one RX source should drive the console UART at a time (dock UART or
  the optional 3.3 V header adapter, not both).
- Do not connect a 5 V USB-UART adapter to the 3.3 V PS UART1 header.

## Port Multiplier (PMP)

The raw UART-FIS mode can address a Port Multiplier through the 4-bit PM Port
field in each FIS:

- Control port: PM Port `Fh` (for example READ PORT MULTIPLIER `E4h` and
  WRITE PORT MULTIPLIER `E8h`).
- Device ports: PM Port `0`..`E`; for example, IDENTIFY DEVICE on port 1
  starts with `2781EC00` (port 0 is the direct-attached `2780EC00` form).
- Use command-based switching: keep at most one command outstanding per
  device port.

PMP discovery, register access examples and limitations are described in
[docs/uart-console-protocol.md](docs/uart-console-protocol.md#6-port-multiplier-pmp-raw-fis-usage)
and [docs/quickstart.md](docs/quickstart.md#port-multiplier-pmp).

## Future plans

- Add an AHB port and integrate the SATA host with the AE350 SoC (in progress).
- Long-term: add SATA device (target) mode support.

## Development

The top module is `src/top.v`. Link, transport and PHY logic live under
`src/sata_phy`, `src/sata_link` and `src/sata_transport`; console and
UART-FIS engines live under `src/misc/uart`.

For protocol details, see:
- [docs/quickstart.md](docs/quickstart.md)
- [docs/uart-console-protocol.md](docs/uart-console-protocol.md)
