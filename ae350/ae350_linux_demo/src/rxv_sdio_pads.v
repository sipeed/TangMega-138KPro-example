// Copyright 2026 AE350 project contributors
// SPDX-License-Identifier: Apache-2.0
//
// Generic tri-state SD pad wrapper for the RXV SDHCI.
//
// SDHCI's cmd_t/dat_t are active-low tri-state controls:
//   0 -> drive cmd_o/dat_o onto the pad
//   1 -> high-Z (the card or the board pull-up drives the pad)
//
// GowinSynthesis maps these internal tri-states to top-level IOBUF
// primitives when the inout pad is a top-level port.  No vendor-specific
// primitive is instantiated here so that Verilator and Gowin use the same RTL.
//
// Board note: SD_CMD and SD_DAT[3:0] still need their external pull-ups; this
// wrapper intentionally does not instantiate pull-up primitives.

`default_nettype wire

module rxv_sdio_pads (
    input  wire        cmd_o,
    input  wire        cmd_t,
    output wire        cmd_i,
    inout  wire        sd_cmd,

    input  wire [ 3:0] dat_o,
    input  wire [ 3:0] dat_t,
    output wire [ 3:0] dat_i,
    inout  wire [ 3:0] sd_dat
);

    assign sd_cmd = cmd_t ? 1'bz : cmd_o;
    assign cmd_i  = sd_cmd;

    genvar i;
    generate
        for (i = 0; i < 4; i = i + 1) begin : g_dat
            assign sd_dat[i] = dat_t[i] ? 1'bz : dat_o[i];
            assign dat_i[i]  = sd_dat[i];
        end
    endgenerate

endmodule
