// Copyright 2026 AE350 project contributors
// SPDX-License-Identifier: Apache-2.0
//
// Deterministic, always-OKAY AXI4 null responder for the RXV SDHCI SDMA port.
//
// Purpose: allow the SDHCI (which advertises SDMA) to be instantiated for the
// PIO-first path without a real DMA connection.  This block is not a memory,
// is not a safety guarantee, and must not be used as one.  PIO must be
// enforced in software; an SDMA card write can send POISON to the card.
//
// Behaviour:
//   * Writes: all AW/W beats are accepted and discarded.  B is always OKAY.
//   * Reads:  every beat returns the fixed poison word POISON (default
//            32'hBAD0C0DE) with RRESP OKAY.  RLAST is asserted on the final
//             beat of the requested AXI4 length.  The poison value is not
//             card data and cannot be configured to look like it.
//   * One write transaction and one read transaction may be outstanding at
//     the same time (one per direction).  AW-before-W and W-before-AW are both
//     accepted; within a direction the block is single-outstanding.
//   * All state is reset deterministically; no output is X in simulation.
//
// This is deliberately a "data sink" rather than a zero-filled memory: a
// zero-filled response is much easier for software to mistake for valid card
// data.  It is not a safe DMA substitute.  Software must force PIO (SDHCI
// quirk BROKEN_DMA / clear the SDMA capability) until a real DMA path is
// integrated.

`default_nettype wire

module axil_null_slave #(
    parameter [31:0] POISON = 32'hBAD0_C0DE
) (
    input  wire        clk,
    input  wire        resetn,

    // AXI4 write address
    input  wire [31:0] s_axi_awaddr,
    input  wire [ 7:0] s_axi_awlen,
    input  wire [ 2:0] s_axi_awsize,
    input  wire [ 1:0] s_axi_awburst,
    input  wire        s_axi_awvalid,
    output wire        s_axi_awready,

    // AXI4 write data
    input  wire [31:0] s_axi_wdata,
    input  wire [ 3:0] s_axi_wstrb,
    input  wire        s_axi_wlast,
    input  wire        s_axi_wvalid,
    output wire        s_axi_wready,

    // AXI4 write response
    output wire [ 1:0] s_axi_bresp,
    output wire        s_axi_bvalid,
    input  wire        s_axi_bready,

    // AXI4 read address
    input  wire [31:0] s_axi_araddr,
    input  wire [ 7:0] s_axi_arlen,
    input  wire [ 2:0] s_axi_arsize,
    input  wire [ 1:0] s_axi_arburst,
    input  wire        s_axi_arvalid,
    output wire        s_axi_arready,

    // AXI4 read data
    output wire [31:0] s_axi_rdata,
    output wire [ 1:0] s_axi_rresp,
    output wire        s_axi_rlast,
    output wire        s_axi_rvalid,
    input  wire        s_axi_rready
);

    localparam [0:0] WR_COLLECT = 1'b0;
    localparam [0:0] WR_RESP    = 1'b1;

    reg        wr_state;
    reg        aw_seen;
    reg        w_last_seen;
    reg        bvalid_r;

    reg        rd_state;
    reg [ 7:0] rd_beats_left;
    reg        rvalid_r;
    reg        rlast_r;
    reg [31:0] rdata_r;

    // Address, size, burst, wdata and wstrb are intentionally ignored: this
    // is a sink, not a memory.  `unused` matches Verilator's default unused
    // suppression regexp.
    wire unused_inputs = &{1'b0,
                           s_axi_awaddr, s_axi_awlen, s_axi_awsize, s_axi_awburst,
                           s_axi_wdata, s_axi_wstrb,
                           s_axi_araddr, s_axi_arsize, s_axi_arburst};

    // ------------------------------------------------------------------
    // Write channel: collect one address and one complete W burst, then B.
    // ------------------------------------------------------------------
    assign s_axi_awready = resetn && (wr_state == WR_COLLECT) && !aw_seen;
    assign s_axi_wready  = resetn && (wr_state == WR_COLLECT) && !w_last_seen;
    assign s_axi_bresp   = 2'b00;
    assign s_axi_bvalid  = bvalid_r;

    always @(posedge clk or negedge resetn) begin
        if (!resetn) begin
            wr_state    <= WR_COLLECT;
            aw_seen     <= 1'b0;
            w_last_seen <= 1'b0;
            bvalid_r    <= 1'b0;
        end else begin
            case (wr_state)
                WR_COLLECT: begin
                    if (s_axi_awvalid && s_axi_awready)
                        aw_seen <= 1'b1;
                    if (s_axi_wvalid && s_axi_wready && s_axi_wlast)
                        w_last_seen <= 1'b1;

                    if ((aw_seen || (s_axi_awvalid && s_axi_awready)) &&
                        (w_last_seen || (s_axi_wvalid && s_axi_wready && s_axi_wlast))) begin
                        wr_state <= WR_RESP;
                        bvalid_r <= 1'b1;
                    end
                end
                WR_RESP: begin
                    if (s_axi_bready) begin
                        bvalid_r    <= 1'b0;
                        aw_seen     <= 1'b0;
                        w_last_seen <= 1'b0;
                        wr_state    <= WR_COLLECT;
                    end
                end
                default: begin
                    wr_state    <= WR_COLLECT;
                    aw_seen     <= 1'b0;
                    w_last_seen <= 1'b0;
                    bvalid_r    <= 1'b0;
                end
            endcase
        end
    end

    // ------------------------------------------------------------------
    // Read channel: one AR, then a full R burst of poison data.
    // ------------------------------------------------------------------
    assign s_axi_arready = resetn && (rd_state == 1'b0);
    assign s_axi_rdata   = rdata_r;
    assign s_axi_rresp   = 2'b00;
    assign s_axi_rlast   = rlast_r;
    assign s_axi_rvalid  = rvalid_r;

    always @(posedge clk or negedge resetn) begin
        if (!resetn) begin
            rd_state      <= 1'b0;
            rd_beats_left <= 8'd0;
            rvalid_r      <= 1'b0;
            rlast_r       <= 1'b0;
            rdata_r       <= POISON;
        end else begin
            case (rd_state)
                1'b0: begin
                    if (s_axi_arvalid && s_axi_arready) begin
                        rd_beats_left <= s_axi_arlen;
                        rdata_r       <= POISON;
                        rlast_r       <= (s_axi_arlen == 8'd0);
                        rvalid_r      <= 1'b1;
                        rd_state      <= 1'b1;
                    end
                end
                1'b1: begin
                    if (rvalid_r && s_axi_rready) begin
                        if (rd_beats_left == 8'd0) begin
                            rvalid_r      <= 1'b0;
                            rlast_r       <= 1'b0;
                            rd_state      <= 1'b0;
                        end else begin
                            rd_beats_left <= rd_beats_left - 1'b1;
                            rlast_r       <= (rd_beats_left == 8'd1);
                        end
                    end
                end
                default: begin
                    rd_state      <= 1'b0;
                    rd_beats_left <= 8'd0;
                    rvalid_r      <= 1'b0;
                    rlast_r       <= 1'b0;
                    rdata_r       <= POISON;
                end
            endcase
        end
    end

endmodule
