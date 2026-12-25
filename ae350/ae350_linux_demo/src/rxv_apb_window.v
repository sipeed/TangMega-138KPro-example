// Copyright 2026 AE350 project contributors
// SPDX-License-Identifier: Apache-2.0
// APB subwindow select for the RXV SDHCI window at 0xF8002000..0xF8002FFF.

`default_nettype wire

module rxv_apb_window (
    input  wire        pclk,
    input  wire        presetn,
    input  wire [31:0] paddr,
    input  wire        psel,
    input  wire        penable,

    input  wire [31:0] bridge_prdata,
    input  wire        bridge_pready,
    input  wire        bridge_pslverr,
    output wire        bridge_psel,
    output wire        bridge_penable,

    input  wire [31:0] rxv_prdata,
    input  wire        rxv_pready,
    input  wire        rxv_pslverr,
    output wire        rxv_psel,
    output wire        rxv_penable,

    output wire [31:0] prdata,
    output wire        pready,
    output wire        pslverr,
    output wire        rxv_hit
);

    reg        psel_q;
    reg        penable_q;
    reg        rxv_hit_q;
    wire       rxv_hit_raw = psel && (paddr[31:12] == 20'hF8002);

    wire _unused_paddr = &{1'b0, paddr[11:0]};

    always @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            psel_q    <= 1'b0;
            penable_q <= 1'b0;
            rxv_hit_q <= 1'b0;
        end else begin
            psel_q    <= psel;
            penable_q <= penable;
            rxv_hit_q <= rxv_hit_raw;
        end
    end

    assign rxv_hit        = rxv_hit_q;
    assign bridge_psel    = psel_q & ~rxv_hit_q & ~bridge_done_q;
    assign bridge_penable = penable_q & ~rxv_hit_q & ~bridge_done_q;
    assign rxv_psel       = rxv_hit_q & ~rxv_done_q;
    assign rxv_penable    = penable_q & rxv_hit_q & ~rxv_done_q;

    reg [31:0] prdata_q;
    reg        pready_q;
    reg        pslverr_q;
    reg        bridge_done_q;
    reg        rxv_done_q;

    always @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            prdata_q      <= 32'd0;
            pready_q      <= 1'b0;
            pslverr_q     <= 1'b0;
            bridge_done_q <= 1'b0;
            rxv_done_q    <= 1'b0;
        end else if (!psel_q || !penable_q) begin
            // The registered APB setup phase: do not capture a stale PREADY.
            prdata_q      <= 32'd0;
            pready_q      <= 1'b0;
            pslverr_q     <= 1'b0;
            bridge_done_q <= 1'b0;
            rxv_done_q    <= 1'b0;
        end else if (!bridge_done_q && bridge_psel && bridge_penable && bridge_pready) begin
            prdata_q      <= bridge_prdata;
            pready_q      <= 1'b1;
            pslverr_q     <= bridge_pslverr;
            bridge_done_q <= 1'b1;
        end else if (!rxv_done_q && rxv_psel && rxv_penable && rxv_pready) begin
            prdata_q      <= rxv_prdata;
            pready_q      <= 1'b1;
            pslverr_q     <= rxv_pslverr;
            rxv_done_q    <= 1'b1;
        end
    end

    assign prdata  = prdata_q;
    assign pready  = pready_q & psel_q & penable_q;
    assign pslverr = pslverr_q & psel_q & penable_q;

endmodule
