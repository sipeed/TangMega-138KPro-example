// Copyright 2026 AE350 project contributors
// SPDX-License-Identifier: Apache-2.0
// Generic tri-state SD pad wrapper for the RXV SDHCI.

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
