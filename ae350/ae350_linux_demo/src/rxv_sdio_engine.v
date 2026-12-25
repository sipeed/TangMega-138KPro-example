// Copyright 2026 AE350 project contributors
// SPDX-License-Identifier: Apache-2.0
//
// APB4 window 0xF8002000..0xF8002FFF -> RXV SDHCI control port.
//
// This block integrates the APB window bridge, the RXV SDHCI wrapper and the
// PIO-only SDMA fault sink.
// The APB input is already gated by the top-level 0xF8002 window decode; the
// bridge still performs its own full-address window check and terminates an
// out-of-window access locally.

`default_nettype wire

module rxv_sdio_engine #(
    // 50 MHz RXV core / 50 => ~1 MHz SDHCI timeout clock.
    parameter int TMCLK_DIV     = 50,
    // Card detect debounce in APB clocks (18 => ~2.62 ms at 100 MHz).
    parameter int DEBOUNCE_BITS = 18
) (
    input  wire        clk,
    input  wire        resetn,
    input  wire        core_clk,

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

    output wire        irq,
    output wire        activity,

    output wire        sd_clk,
    inout  wire        sd_cmd,
    inout  wire [3:0]  sd_dat,
    input  wire        sd_cd_n
);

    wire [31:0] c_paddr;
    wire        c_psel;
    wire        c_penable;
    wire        c_pwrite;
    wire [31:0] c_pwdata;
    wire [3:0]  c_pstrb;
    wire [2:0]  c_pprot;
    wire [31:0] c_prdata;
    wire        c_pready;
    wire        c_pslverr;
    wire        core_resetn;

    wire        rxv_irq_core;
    (* ASYNC_REG = "TRUE" *) reg [1:0] irq_sync;
    always @(posedge clk or negedge resetn) begin
        if (!resetn) irq_sync <= 2'b00;
        else irq_sync <= {irq_sync[0], rxv_irq_core};
    end
    assign irq = irq_sync[1];

    wire [15:0] s_axi_awaddr;
    wire        s_axi_awvalid;
    wire        s_axi_awready;
    wire [31:0] s_axi_wdata;
    wire [3:0]  s_axi_wstrb;
    wire        s_axi_wvalid;
    wire        s_axi_wready;
    wire [1:0]  s_axi_bresp;
    wire        s_axi_bvalid;
    wire        s_axi_bready;
    wire [15:0] s_axi_araddr;
    wire        s_axi_arvalid;
    wire        s_axi_arready;
    wire [31:0] s_axi_rdata;
    wire [1:0]  s_axi_rresp;
    wire        s_axi_rvalid;
    wire        s_axi_rready;

    apb_async_bridge u_async (
        .pclk          (clk),
        .presetn       (resetn),
        .paddr         (paddr),
        .psel          (psel),
        .penable       (penable),
        .pwrite        (pwrite),
        .pwdata        (pwdata),
        .pstrb         (pstrb),
        .pprot         (pprot),
        .prdata        (prdata),
        .pready        (pready),
        .pslverr       (pslverr),
        .core_clk      (core_clk),
        .core_resetn   (core_resetn),
        .c_paddr       (c_paddr),
        .c_psel        (c_psel),
        .c_penable     (c_penable),
        .c_pwrite      (c_pwrite),
        .c_pwdata      (c_pwdata),
        .c_pstrb       (c_pstrb),
        .c_pprot       (c_pprot),
        .c_prdata      (c_prdata),
        .c_pready      (c_pready),
        .c_pslverr     (c_pslverr)
    );

    apb_rxv_glue u_apb (
        .pclk          (core_clk),
        .presetn       (core_resetn),
        .paddr         (c_paddr),
        .psel          (c_psel),
        .penable       (c_penable),
        .pwrite        (c_pwrite),
        .pwdata        (c_pwdata),
        .pstrb         (c_pstrb),
        .pprot         (c_pprot),
        .prdata        (c_prdata),
        .pready        (c_pready),
        .pslverr       (c_pslverr),
        .m_axi_awaddr  (s_axi_awaddr),
        .m_axi_awvalid (s_axi_awvalid),
        .m_axi_awready (s_axi_awready),
        .m_axi_wdata   (s_axi_wdata),
        .m_axi_wstrb   (s_axi_wstrb),
        .m_axi_wvalid  (s_axi_wvalid),
        .m_axi_wready  (s_axi_wready),
        .m_axi_bresp   (s_axi_bresp),
        .m_axi_bvalid  (s_axi_bvalid),
        .m_axi_bready  (s_axi_bready),
        .m_axi_araddr  (s_axi_araddr),
        .m_axi_arvalid (s_axi_arvalid),
        .m_axi_arready (s_axi_arready),
        .m_axi_rdata   (s_axi_rdata),
        .m_axi_rresp   (s_axi_rresp),
        .m_axi_rvalid  (s_axi_rvalid),
        .m_axi_rready  (s_axi_rready)
    );

    rxv_sdio_top #(
        .TMCLK_DIV     (TMCLK_DIV),
        .DEBOUNCE_BITS (DEBOUNCE_BITS)
    ) u_rxv (
        .clk           (core_clk),
        .resetn        (core_resetn),
        .s_axi_awaddr  (s_axi_awaddr),
        .s_axi_awvalid (s_axi_awvalid),
        .s_axi_awready (s_axi_awready),
        .s_axi_wdata   (s_axi_wdata),
        .s_axi_wstrb   (s_axi_wstrb),
        .s_axi_wvalid  (s_axi_wvalid),
        .s_axi_wready  (s_axi_wready),
        .s_axi_bresp   (s_axi_bresp),
        .s_axi_bvalid  (s_axi_bvalid),
        .s_axi_bready  (s_axi_bready),
        .s_axi_araddr  (s_axi_araddr),
        .s_axi_arvalid (s_axi_arvalid),
        .s_axi_arready (s_axi_arready),
        .s_axi_rdata   (s_axi_rdata),
        .s_axi_rresp   (s_axi_rresp),
        .s_axi_rvalid  (s_axi_rvalid),
        .s_axi_rready  (s_axi_rready),
        .irq           (rxv_irq_core),
        .activity      (activity),
        .sd_clk        (sd_clk),
        .sd_cmd        (sd_cmd),
        .sd_dat        (sd_dat),
        .sd_cd_n       (sd_cd_n)
    );

endmodule
