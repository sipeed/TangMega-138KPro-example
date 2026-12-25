// Copyright 2026 AE350 project contributors
// SPDX-License-Identifier: Apache-2.0
//
// APB subwindow select for the RXV SDHCI window at 0xF8002000..0xF8002FFF.
// The APB access select is registered in pclk: psel/penable/paddr are captured
// and the slave-side selects/completions are driven from the registered
// copies, removing the long combinational APB_PSEL->rxv_psel->u_async/*/CE
// cone.
//
// The paddr/pwdata/pwrite/pstrb payload is already registered by
// `apb_fabric_slice` (s_paddr=paddr_q, s_pwdata=pwdata_q, s_pwrite=pwrite_q,
// s_pstrb=pstrb_q, s_pprot=pprot_q) before it reaches this window, so the
// u_async's req_*/timeout_cnt D/CE cones are cut together with the CE rows.
// No extended ports / no second data register stage are used.
//
// The precharge semantics `!psel || !penable` are preserved on the registered
// copies. The response is a legal APB wait: the +1 pclk wait (baseline 1 wait
// + the registration 1). PREADY/PSLVERR are only visible while the registered
// access phase (`psel_q & penable_q`) is active, so a stale completion cannot
// leak into a back-to-back setup phase. The one-shots (`*_done_q`) cover the
// exactly-once response; the registered select is one pclk later than the
// master's select (a legal wait).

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

    // The APB access select, registered: the raw decode is captured
    // in the pclk and the slave-side selects are driven from the registered
    // copies. The raw `rxv_hit` output is the registered select (the
    // convenience visibility for the top-level; no consumer depends on the
    // combinational form).
    reg        psel_q;
    reg        penable_q;
    reg        rxv_hit_q;
    wire       rxv_hit_raw = psel && (paddr[31:12] == 20'hF8002);

    // The low 12 bits select the 4 KiB subwindow offset for the RXV glue.
    // They are not otherwise consumed by this mux; keep them in the cone for
    // lint/synthesis auditability (`_unused_paddr` line).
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

    // The response registers (driven by the registered selects): the
    // precharge is the REGISTERED `!psel_q || !penable_q` (the original semantics
    // preserved); the completion is the one-shot. The PREADY/PSLVERR output
    // is additionally qualified with the REGISTERED access phase
    // (`psel_q & penable_q`), so the precharge's one-pclk lag cannot present
    // a stale completion in the first access cycle of a true back-to-back
    // transfer (PSEL held high, PENABLE low one cycle).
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
