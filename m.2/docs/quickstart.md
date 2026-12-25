# SATA UART-FIS quick start

This quick start shows how to use the M.2 SATA host demo and its raw
UART-FIS mode on the Tang Mega 138K Pro board.

## Hardware and terminal

- Install an M.2 B-key SATA SSD in the board's M.2 slot for the default
  direct-attached setup. Port Multiplier tests require an external
  PMP/backplane with suitable power.
- Connect the board to a PC with USB-C. Use the debug UART port on the side
  marked **JTAG|UART**.
- Use the board debug UART at **115200 8N1**, no flow control, raw mode:

```bash
stty -F /dev/ttyUSB<your-port> 115200 cs8 -cstopb -parenb -crtscts raw -echo
```

- The same console is mirrored to the PS UART1 header: FPGA TX = `U22`,
  FPGA RX = `V22`, 3.3 V LVCMOS, 115200 8N1. Use an external 3.3 V USB-UART
  adapter only; never connect a 5 V adapter, and do not drive both UART RX
  inputs at the same time.

Wait until the SATA link is up. You can check with `s` (status line) or `d`
(PHY dump); `link=2` means the link is locked and `t=3/3` / `t=2/2` /
`t=1/1` shows the negotiated tier.

## Commands

| Input | Effect |
|---|---|
| `F` | Enter UART-FIS mode at the console command prompt (single character; no newline required; ignored while the console link engines are busy; inside console hex-parameter commands, `F` remains a normal hex digit) |
| `!` | Leave UART-FIS mode and return to the normal debug console |

While in UART-FIS mode, periodic console telemetry and single-character
commands are suppressed.

## Sending a FIS

Send one ASCII-HEX line with **8 hex digits per dword, dword 0 first**,
matching the FIS byte order on the wire, followed by newline/CR.

Example: Register H2D `IDENTIFY DEVICE` (`27 80 EC 00 ...` starts with
`2780EC00`):

```text
F
2780EC00 00000040 00000000 00000000 00000000
```

- Spaces and tabs are ignored; lowercase and uppercase hex are accepted.
- `#` and other non-hex characters invalidate subsequent nibble capture on
  that line; put comments on a separate line.
- A trailing CR/LF marks the last dword of the FIS.
- The raw mode does not validate or generate FIS contents. It forwards the
  bytes you send to the SATA link.

## Receiving a FIS

Every FIS received from the device is printed as one ASCII-HEX line, 8
characters per dword in wire byte order, terminated by `\n`. A dropped link
FIS (CRC/length/error marker) is printed as:

```text
EEEEEEEE
```

## Port Multiplier (PMP)

Raw UART-FIS mode can address a Port Multiplier through the PM Port field
(the low nibble of byte 1 in a Register H2D FIS): use `Fh` for the PMP
control port and `0`..`E` for device ports. Connect an external PMP/backplane
with suitable power for PMP tests.

PMP discovery uses a control-port software reset (`C=0`, PM Port `Fh`,
Control `04h`), followed by a release (`Control 00h`):

```text
270F0000 00000000 00000000 00000004 00000000
270F0000 00000000 00000000 00000000 00000000
```

The PMP replies with a Register D2H FIS carrying the PMP signature
(Count `01h`, LBA `01h/69h/96h`, PM Port `Fh`).

Read GSCR[2] (device port count) with READ PORT MULTIPLIER (`E4h`, PM Port
`Fh`, Features=`02h`, Device field `0Fh`):

```text
278FE400 0000000F 00000000 00000000 00000000
```

For a device-port command, set PM Port to the target port. For example,
IDENTIFY DEVICE on port 1:

```text
2781EC00 00000040 00000000 00000000 00000000
```

Use READ/WRITE PORT MULTIPLIER (`E4h`/`E8h`) on control port `Fh` for
GSCR/PSCR access; keep at most one command outstanding per device port
(command-based switching). See
[uart-console-protocol.md](uart-console-protocol.md#6-port-multiplier-pmp-raw-fis-usage)
for the register fields and limitations.

## Returning to the debug console

Send a single `!` character. Pending UART-FIS FIFO data is discarded, any
partial host TX FIS is aborted, and the normal console telemetry/commands
resume. While UART-FIS mode is active, the console does not decode
single-character commands (so `r` cannot exit the mode); use `!` or reset
(`key0`) to return.

## Limitations

- Raw FIS forwarding only: the AHCI HBA command engine is not connected to
  this demo top. The transport does not validate or synthesize FIS content.
- One UART-FIS user at a time on the shared UART endpoint.
- Console commands and telemetry are inactive while UART-FIS mode is active.
- Raw FIS commands can modify or corrupt the attached disk. Use a spare or
  backed-up SSD when sending non-read commands.

See [uart-console-protocol.md](uart-console-protocol.md) for the debug
console line format and command list.
