// Copyright 2026 AE350 project contributors
// SPDX-License-Identifier: Apache-2.0
//
// Single-outstanding APB bridge from the 100 MHz AE350 APB clock to the
// 50/25 MHz RXV core.  The APB master sees legal wait states; the core sees a
// normal APB setup/access transfer.  The request and response toggles are
// synchronized in both directions; request payload is held stable while the
// core-side transfer is active.
`default_nettype wire

module apb_async_bridge (
    input  wire        pclk,
    input  wire        presetn,

    input  wire [31:0] paddr,
    input  wire        psel,
    input  wire        penable,
    input  wire        pwrite,
    input  wire [31:0] pwdata,
    input  wire [3:0]  pstrb,
    input  wire [2:0]  pprot,
    output wire [31:0] prdata,
    output wire        pready,
    output wire        pslverr,

    input  wire        core_clk,
    output wire        core_resetn,

    output wire [31:0] c_paddr,
    output wire        c_psel,
    output wire        c_penable,
    output wire        c_pwrite,
    output wire [31:0] c_pwdata,
    output wire [3:0]  c_pstrb,
    output wire [2:0]  c_pprot,
    input  wire [31:0] c_prdata,
    input  wire        c_pready,
    input  wire        c_pslverr
);

    reg [31:0] req_addr;
    reg        req_accept_q;
    reg        req_write;
    reg [31:0] req_wdata;
    reg [3:0]  req_strb;
    reg [2:0]  req_pprot;
    reg        req_toggle;
    reg        busy;
    reg [31:0] rdata_q;
    reg        pready_q;
    reg        pslverr_q;
    reg [10:0] timeout_cnt;
    reg        timed_out;

    (* ASYNC_REG = "TRUE" *) reg [1:0] ack_sync;
    (* ASYNC_REG = "TRUE" *) reg [1:0] req_sync;
    reg        ack_toggle;
    reg        core_active;
    reg        core_penable;
    reg [31:0] core_rdata_q;
    reg        core_pslverr_q;
    (* ASYNC_REG = "TRUE" *) reg [1:0] core_rst_sync;

    assign core_resetn = core_rst_sync[1];
    assign prdata  = rdata_q;
    assign pready  = pready_q;
    assign pslverr = pslverr_q;

    assign c_paddr   = req_addr;
    assign c_pwrite  = req_write;
    assign c_pwdata  = req_wdata;
    assign c_pstrb   = req_strb;
    assign c_pprot   = req_pprot;
    assign c_psel    = core_active;
    assign c_penable = core_active & core_penable;

    // APB / 100 MHz side: accept one transaction, hold the payload, wait for
    // the synchronized core acknowledgement, then present the response.
    always @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            req_addr    <= 32'd0;
            req_accept_q <= 1'b0;
            req_write   <= 1'b0;
            req_wdata   <= 32'd0;
            req_strb    <= 4'd0;
            req_pprot   <= 3'd0;
            req_toggle  <= 1'b0;
            busy        <= 1'b0;
            rdata_q     <= 32'd0;
            pready_q    <= 1'b0;
            pslverr_q   <= 1'b0;
            timeout_cnt <= 11'd0;
            timed_out   <= 1'b0;
            ack_sync    <= 2'b00;
        end else begin
            ack_sync <= {ack_sync[0], ack_toggle};
            req_accept_q <= psel && penable && !busy && !pready_q &&
                            !timed_out && !req_accept_q;

            // A late core completion drains the timed-out transaction.  Do
            // not clear this flag on APB idle alone: a new request must not
            // reuse the old toggle until the core has drained it.
            if (timed_out && (ack_sync[1] == req_toggle)) begin
                timed_out <= 1'b0;
            end

            if (!psel || !penable) begin
                pready_q   <= 1'b0;
                pslverr_q  <= 1'b0;
                timeout_cnt <= 11'd0;
            end else if (timed_out) begin
                // Fail closed without issuing a new core request.  This
                // prevents a stale ACK from being mistaken for the new
                // transaction's response.
                pready_q   <= 1'b1;
                pslverr_q  <= 1'b1;
                timeout_cnt <= 11'd0;
            end else if (req_accept_q) begin
                req_addr   <= paddr;
                req_write  <= pwrite;
                req_wdata  <= pwdata;
                req_strb   <= pstrb;
                req_pprot  <= pprot;
                req_toggle <= ~req_toggle;
                busy       <= 1'b1;
                timeout_cnt <= 11'd0;
            end else if (busy && (ack_sync[1] == req_toggle)) begin
                rdata_q    <= core_rdata_q;
                pslverr_q  <= core_pslverr_q;
                pready_q   <= 1'b1;
                busy       <= 1'b0;
                timeout_cnt <= 11'd0;
            end else if (busy) begin
                if (timeout_cnt == 11'd2047) begin
                    rdata_q    <= 32'd0;
                    pslverr_q  <= 1'b1;
                    pready_q   <= 1'b1;
                    busy       <= 1'b0;
                    timed_out  <= 1'b1;
                    timeout_cnt <= 11'd0;
                end else begin
                    timeout_cnt <= timeout_cnt + 1'b1;
                end
            end
        end
    end

    // Core / 50 or 25 MHz side: one APB setup cycle, then access until the
    // downstream PREADY.  The ack toggle is held until the next request.
    always @(posedge core_clk) begin
        if (!core_resetn) begin
            req_sync    <= 2'b00;
            ack_toggle  <= 1'b0;
            core_active <= 1'b0;
            core_penable <= 1'b0;
            core_rdata_q <= 32'd0;
            core_pslverr_q <= 1'b0;
        end else begin
            req_sync <= {req_sync[0], req_toggle};

            if (!core_active) begin
                core_penable <= 1'b0;
                if (req_sync[1] != ack_toggle) begin
                    core_active <= 1'b1;
                end
            end else if (!core_penable) begin
                core_penable <= 1'b1;
            end else if (c_pready) begin
                // The downstream glue drives PRDATA/PSLVERR only during its
                // one-cycle ST_DONE state.  Capture them here, on the same
                // core edge as the acknowledgement, and hold across the CDC.
                core_rdata_q   <= c_prdata;
                core_pslverr_q <= c_pslverr;
                ack_toggle  <= req_sync[1];
                core_active <= 1'b0;
                core_penable <= 1'b0;
            end
        end
    end

    always @(posedge core_clk or negedge presetn) begin
        if (!presetn) core_rst_sync <= 2'b00;
        else core_rst_sync <= {core_rst_sync[0], 1'b1};
    end

endmodule
