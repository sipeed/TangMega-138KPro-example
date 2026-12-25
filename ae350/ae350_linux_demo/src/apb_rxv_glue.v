// Copyright 2026 AE350 project contributors
// SPDX-License-Identifier: Apache-2.0
//
// Self-contained APB4 slave window for the RXV SDHCI AXI4-Lite control port.
//
//   APB4 window : 0xF8002000..0xF8002FFF (4 KiB)
//   AXI address : {4'b0000, paddr[11:0]} (RXV's 256-byte register window is
//                 aliased across its 64 KiB AXI4-Lite region)
//
// The outer APB request is captured in the setup phase. A registered retimer
// generates a real local APB setup+access sequence for apb_to_axil; the outer
// PREADY stays low until the bridge has captured the AXI response and is then
// asserted for exactly one cycle. Accesses outside the window are terminated
// locally with PRDATA=0, PREADY=1 and PSLVERR=0 and never reach the bridge.
//
// PPROT is accepted for APB4 compliance but is not forwarded: apb_to_axil has
// no PPROT port and AXI4-Lite has no protection sideband on this path.

module apb_rxv_glue (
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

    output wire [15:0] m_axi_awaddr,
    output wire        m_axi_awvalid,
    input  wire        m_axi_awready,
    output wire [31:0] m_axi_wdata,
    output wire [3:0]  m_axi_wstrb,
    output wire        m_axi_wvalid,
    input  wire        m_axi_wready,
    input  wire [1:0]  m_axi_bresp,
    input  wire        m_axi_bvalid,
    output wire        m_axi_bready,

    output wire [15:0] m_axi_araddr,
    output wire        m_axi_arvalid,
    input  wire        m_axi_arready,
    input  wire [31:0] m_axi_rdata,
    input  wire [1:0]  m_axi_rresp,
    input  wire        m_axi_rvalid,
    output wire        m_axi_rready
);

    localparam [19:0] WIN_BASE = 20'hF8002;

    localparam [2:0] ST_IDLE     = 3'd0,
                     ST_ARMED    = 3'd1,
                     ST_SETUP    = 3'd2,
                     ST_ACCESS   = 3'd3,
                     ST_DONE     = 3'd4,
                     ST_UNMAPPED = 3'd5;

    reg [2:0]  state;
    reg [11:0] req_offset;
    reg        req_write;
    reg [31:0] req_wdata;
    reg [3:0]  req_pstrb;
    reg        req_mapped;
    reg [31:0] rdata_q;
    reg        err_q;

    wire [31:0] bridge_prdata;
    wire        bridge_pready;
    wire        bridge_pslverr;
    // The bridge holds PREADY while local PSEL is high, so the local
    // select/penable stay asserted through the response cycle.  This is the
    // APB4-compliant internal handshake; the wrapper holds the outer response.
    wire        bridge_psel    = (state == ST_SETUP) || (state == ST_ACCESS) ||
                                 (state == ST_DONE);
    wire        bridge_penable = (state == ST_ACCESS) || (state == ST_DONE);
    wire [15:0] bridge_paddr   = {4'b0000, req_offset};

    wire _unused_pprot = &{1'b0, pprot};

    apb_to_axil_hold u_apb_to_axil (
        .clk        (pclk),
        .resetn     (presetn),
        .psel       (bridge_psel),
        .penable    (bridge_penable),
        .pwrite     (req_write),
        .paddr      (bridge_paddr),
        .pwdata     (req_wdata),
        .pstrb      (req_pstrb),
        .prdata     (bridge_prdata),
        .pready     (bridge_pready),
        .pslverr    (bridge_pslverr),
        .m_awaddr   (m_axi_awaddr),
        .m_awvalid  (m_axi_awvalid),
        .m_awready  (m_axi_awready),
        .m_wdata    (m_axi_wdata),
        .m_wstrb    (m_axi_wstrb),
        .m_wvalid   (m_axi_wvalid),
        .m_wready   (m_axi_wready),
        .m_bresp    (m_axi_bresp),
        .m_bvalid   (m_axi_bvalid),
        .m_bready   (m_axi_bready),
        .m_araddr   (m_axi_araddr),
        .m_arvalid  (m_axi_arvalid),
        .m_arready  (m_axi_arready),
        .m_rdata    (m_axi_rdata),
        .m_rresp    (m_axi_rresp),
        .m_rvalid   (m_axi_rvalid),
        .m_rready   (m_axi_rready)
    );

    always @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            state      <= ST_IDLE;
            req_offset <= 12'd0;
            req_write  <= 1'b0;
            req_wdata  <= 32'd0;
            req_pstrb  <= 4'd0;
            req_mapped <= 1'b0;
            rdata_q    <= 32'd0;
            err_q      <= 1'b0;
        end else begin
            case (state)
                ST_IDLE: begin
                    // Capture only a real APB setup phase. Holding PSEL and
                    // PENABLE high after ST_DONE must not re-trigger the same
                    // AXI write/read; a new transfer requires PENABLE low.
                    if (psel && !penable) begin
                        req_offset <= paddr[11:0];
                        req_write  <= pwrite;
                        req_wdata  <= pwdata;
                        req_pstrb  <= pstrb;
                        req_mapped <= (paddr[31:12] == WIN_BASE);
                        state      <= ST_ARMED;
                    end
                end

                ST_ARMED: begin
                    if (!psel) begin
                        state <= ST_IDLE;
                    end else if (penable) begin
                        state <= req_mapped ? ST_SETUP : ST_UNMAPPED;
                    end else begin
                        req_offset <= paddr[11:0];
                        req_write  <= pwrite;
                        req_wdata  <= pwdata;
                        req_pstrb  <= pstrb;
                        req_mapped <= (paddr[31:12] == WIN_BASE);
                    end
                end

                ST_SETUP: begin
                    state <= ST_ACCESS;
                end

                ST_ACCESS: begin
                    if (bridge_pready) begin
                        rdata_q <= req_write ? 32'd0 : bridge_prdata;
                        err_q   <= bridge_pslverr;
                        state   <= ST_DONE;
                    end
                end

                ST_DONE: begin
                    state <= ST_IDLE;
                end

                ST_UNMAPPED: begin
                    if (!psel) begin
                        state <= ST_IDLE;
                    end else if (penable) begin
                        state <= ST_IDLE;
                    end
                end

                default: begin
                    state <= ST_IDLE;
                end
            endcase
        end
    end

    assign prdata  = (state == ST_DONE) ? rdata_q : 32'd0;
    assign pready  = (state == ST_DONE) ||
                     ((state == ST_UNMAPPED) && psel && penable);
    assign pslverr = (state == ST_DONE) && err_q;

endmodule
