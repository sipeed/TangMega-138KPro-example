# SATA debug console UART protocol

The demo exposes a human-readable debug console and a raw UART-FIS mode on
the board debug UART at **115200 8N1**.

## 1. Physical layer

| Item | Value |
|---|---|
| Baud / framing | 115200, 8 data bits, no parity, 1 stop bit, no flow control |
| FPGA TX / RX (dock UART) | `P15` / `N16` |
| Alternate console (PS UART1 header) | FPGA TX `U22`, FPGA RX `V22`, 3.3 V LVCMOS |
| UART clock | 50 MHz fabric clock, 8x oversampling (`PRESCALE = 54`) |

The console runs from `key0`; `key0` resets the design. The dock UART and
the alternate header share the console: TX is driven on both pins and the
RX inputs are combined. Drive only one RX source at a time.

## 2. Framing

- Output is printable ASCII, one message per line, terminated with `CR LF`.
- Input is not echoed.
- Console commands are a **single character**; no newline is required.
  Spaces, CR and LF are ignored.
- Output lines are serialized. A status line takes roughly 9 ms at 115200.
- Counters are saturating.

## 3. Message types

### 3.1 Boot banner

```text
sata host dbg console
? help
```

### 3.2 Status line

Printed every 1 s, every 100 ms in verbose mode (`v`), or on demand with
`s` / `S`:

```text
S st=XX rate=XX link=X t=X/X try=X fsm=X cr=XX cw=XX sw=XX er=XX rxb=XXXX up=XXXXXXXX cfg=X xy=X ch=X drv=X e=XXXX rdy=XX drp=XXX sel=X
```

| Field | Meaning |
|---|---|
| `st` | PHY status bits: `[7]` OOB PLL lock, `[6]` lane PLL lock, `[5]` eidle normal, `[4]` word-align link, `[3]` CDR lock, `[2]` signal detect, `[1]` rate done, `[0]` rate error |
| `rate` | `[7:6]` TX tier, `[5:4]` RX tier, `[3:2]` rate attempt, `[1]` rate busy |
| `link` | SATA link state: 0 IDLE, 1 ACQUIRE, 2 LOCKED, 3 LOST, 4 TEST |
| `t` | TX/RX tier: 3 = 6.0 Gbps, 2 = 3.0 Gbps, 1 = 1.5 Gbps, 0 = no clock |
| `try` | rate attempt counter |
| `fsm` | rate controller state |
| `cr` / `cw` | COMRESET / COMWAKE event counts |
| `sw` / `er` | rate-table switch / rate-error event counts |
| `rxb` | UART bytes received, saturating |
| `up` | uptime in seconds (hex) |
| `cfg` | `{ms5351_program_done, sys_twi_conflict}` |
| `xy` | `{SCL level, SDA level}` at the SYS_TWI pins |
| `ch` | SYS_TWI mux channel |
| `drv` | `{SCL released, SDA released}` |
| `e` | SCL/SDA edge counts |
| `rdy` | debug ready flags: `[7]` rate start, `[6]` rate done, `[5]` rate busy, `[4]` eidle normal, `[3]` OOB lock, `[2]` LN3 ready, `[1]` LN2 ready, `[0]` PHY ready |
| `drp` | DRP/eidle probe status |
| `sel` | probe-step counter |

### 3.3 PHY dump line

Printed on `d` / `D`:

```text
D eidle=XXXXXXXX normal=N pll=N oob=N align=N cdr=N sd=N k=N rxk=XX rxd=XX rxa=XX rxe=XX sl=X sdl=X sdr=XX sdf=XX og=XXXX ob=X oc=X oh=XXXX ol=XXXX tx=X xo=X tw=XX txm=XXXXXXXX
```

| Field | Meaning |
|---|---|
| `eidle` | last eidle CSR readback |
| `normal` | eidle CSR normal state |
| `pll` / `oob` | lane PLL lock / OOB PLL lock |
| `align` / `cdr` / `sd` / `k` | word align / CDR lock / signal detect / K28.5 lock |
| `rxk` / `rxd` / `rxa` / `rxe` | RX K28.5 / D10.2 / ALIGN / error counters |
| `sl` / `sdl` / `sdr` / `sdf` | character slot / synced SD level / windowed SD-high fraction / SD fall count |
| `og` / `ob` / `oc` | raw OOB gap / valid-gap count / gap class (1 COMWAKE, 2 COMINIT/COMRESET) |
| `oh` / `ol` | last signal-detect high / low width |
| `tx` / `xo` | TX test mode / OOB disable |
| `tw` | SFP1 TX FIFO usage (0 in SATA) |
| `txm` | link debug word |

### 3.4 Event lines

Event lines report COMRESET, COMWAKE, rate-table switch, rate completion and
rate-error events as they occur.

## 4. Console commands

| Char | Action |
|---|---|
| `?` | print help |
| `s` `S` | print a status line now |
| `d` `D` | dump PHY state |
| `v` `V` | toggle verbose telemetry (1 s / 100 ms) |
| `c` `C` | clear event counters and UART byte counter |
| `f` | print DRP clock frequency in 0.1 kHz units |
| `p` | send a Register H2D IDENTIFY DEVICE FIS (test mode off) |
| `q` | print FIS/PIO probe status |
| `i` | print IDENTIFY model/serial/capacity or read signature |
| `R` | send READ SECTORS LBA 0 (count 2) and select read display |
| `Q` | send READ SECTORS LBA 0 (count 4) |
| `A` | send READ SECTORS EXT LBA 0 (count 2, LBA48 fields) |
| `K<12 hex LBA><4 hex count>` | generic READ EXT (read-only), count 1..8 |
| `k` | toggle DMA-mode READ EXT for `K` |
| `t` | cycle TX test mode: off → ALIGN A → ALIGN B → ALIGNp |
| `x` | toggle OOB disable (TX silent, RX monitored) |
| `r` | restart the SATA logic (`por_n` low for 10 ms) |
| `F` | enter raw UART-FIS mode (see §5) |
| other | `? unknown command` |

`r` resets only the SATA logic; the clock chip and console stay running.
Use `c` to clear event counters.

## 5. Raw UART-FIS mode

Enter with `F` from the normal console prompt when the console read/write
link engines are idle. Leave with `!`.

- **Input:** 8 ASCII-HEX characters per 32-bit dword, dword 0 first, wire
  byte order = FIS byte order (`2780EC00` encodes bytes `27 80 EC 00`).
  CR/LF terminates the line and marks the last dword. Spaces/tabs/vtab are
  ignored; `#` or another non-hex character invalidates subsequent nibble
  capture until the next newline.
- **Output:** every received FIS is printed as one ASCII-HEX line, 8
  characters per dword in wire byte order, followed by `\n`. A dropped link
  FIS prints `EEEEEEEE\n`.
- **Exit:** `!` discards pending UART-FIS FIFO data, aborts a partial host
  TX FIS, and returns to console mode. Reset (`key0`) also returns to
  console mode.
- No FIS content validation or synthesis is performed; the bytes are
  forwarded to the SATA link.

See [quickstart.md](quickstart.md) for a worked example.

## 6. Port Multiplier (PMP) raw-FIS usage

PMP support is integrated but has not yet been tested on this board. Raw
UART-FIS mode provides FIS-level access only; an external PMP/backplane and
suitable power are required. This demo top does not expose AHCI HBA PMP/FBS
registers or scheduling.

### 6.1 PM Port field

Register H2D FIS byte 1 contains `C` (bit 7) and the 4-bit PM Port field
(bits 3:0):

- PM Port `Fh`: PMP control port.
- PM Port `0`..`E`: device port.
- For a command FIS (`C=1`), byte 1 is `80h | PM Port`. For example, PM
  Port 1 is `81h`; IDENTIFY DEVICE on port 1 starts with `2781EC00`
  (port 0 is `2780EC00`).

Device-to-host FIS byte 1 bits 3:0 carry the source PM Port; control-port
responses use PM Port `Fh`.

### 6.2 Discovery and register access

- **PMP discovery:** send a control-port software reset (`C=0`, PM Port
  `Fh`, Control `04h`), then release (`Control 00h`):

```text
270F0000 00000000 00000000 00000004 00000000
270F0000 00000000 00000000 00000000 00000000
```

  A PMP replies with a Register D2H FIS carrying the PMP signature
  (`Count=01h`, LBA `01h/69h/96h`, PM Port `Fh`).

- **READ PORT MULTIPLIER (`E4h`):** Register H2D FIS with `C=1`, PM Port
  `Fh`, Features = RegNum, Device = `(RS1<<6) | (RS2<<5) | PortNum`.
  - `PortNum = Fh` accesses GSCR (for example RegNum `00h` product ID,
    `01h` revision, `02h` device port count, `20h`/`21h` error/control,
    `40h`/`60h` features supported/enabled).
  - `PortNum = 0`..`E` accesses PSCR (`0` SStatus, `1` SError, `2` SControl).
  - The 64-bit register value is returned in the Register D2H FIS fields
    per SATA 3.2 Figure 433.

  Example: read GSCR[2] (device port count), PM Port `Fh`, Features `02h`,
  Device field `0Fh`:

```text
278FE400 0000000F 00000000 00000000 00000000
```

- **WRITE PORT MULTIPLIER (`E8h`):** same addressing with command `E8h`
  and the 64-bit value in the Count/LBA fields per SATA 3.2 Figure 435.
  Use it for PSCR[2] SControl or PSCR[1] SError W1C; PSCR[0] is read-only.
  Writing PSCR[2] SControl can enable/reset a device port and is
  state-changing.
- **Device commands:** set PM Port `0`..`E` as in §6.1. For example,
  IDENTIFY DEVICE on port 1:

```text
2781EC00 00000040 00000000 00000000 00000000
```

  Use command-based switching: keep at most one command outstanding per
  device port.

### 6.3 Limitations

- Raw UART-FIS is FIS-level only; it does not implement AHCI HBA PMP/FBS
  registers, context switching, or scheduling.
- PMP support is untested on this board; a physical PMP/backplane and
  multi-device power are required.
- Host TX errors (for example `R_ERR` or SYNC escape for an invalid port)
  are not printed as UART text; only RX link errors produce `EEEEEEEE`.
- PMP register/state changes and non-read device commands can alter the
  attached devices; use a suitable test setup.
