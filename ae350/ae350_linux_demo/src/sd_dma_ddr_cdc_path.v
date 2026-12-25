// ---------------------------------------------------------------------------
// sd_dma_ddr_cdc_path — LiteSDCard DMA (Wishbone master) -> AE350 DDR memory,
// with the clock-domain crossing handled correctly.
//
// Same arbitration topology as the `sd_dma_ddr_path`
// (wb_ahb_master + ahb_mux2 + gw_ahb_ddr3_top), but the glue's Wishbone DMA
// master enters through `wb_cdc_bridge` instead of being sampled directly by the
// DDR-domain logic.  The bridge/arbiter/width-conversion all stay in the DDR
// data-memory domain (clk_b = DDR_HCLK = 50 MHz); only the single-outstanding
// Wishbone transaction and its response cross to/from the glue domain
// (clk_a = EXTS_HCLK = 100 MHz).
//
// Clock/reset boundary:
//   * clk_a / rst_n_a : glue + AE350 Extended AHB slave (EXTS_HCLK/EXTS_HRSTN).
//   * clk_b / rst_n_b : AE350 A25 data-memory AHB + gw_ahb_ddr3_top
//                       (DDR_HCLK/DDR_HRSTN).
//
// This module instantiates `wb_ahb_master` and `ahb_mux2` unchanged and adds
// the `wb_cdc_bridge`.
//
// Hardening boundary. This wrapper is purely structural; it
// introduces no logic and therefore no new hang path.  The DDR-side HRESP
// error reaches the bridge as `m_err` (via ahb_mux2 p1_hresp ->
// wb_ahb_master m_hresp -> wb_err), and `wb_cdc_bridge` treats a single-cycle
// m_err as a terminal response exactly like m_ack, so a one-cycle ERROR cannot
// deadlock the crossing.  Likewise, both resets are passed straight to the
// bridge, where a B-only reset during an in-flight request triggers the bounded
// A-side abort described in `wb_cdc_bridge.v`; no wrapper state can remain
// parked.  Keeping both domains' resets here (rst_n_a = EXTS/glue,
// rst_n_b = DDR) is what lets the bridge detect cross-domain reset skew.
//
// ---------------------------------------------------------------------------
`default_nettype none

module sd_dma_ddr_cdc_path #(
    parameter integer WB_ADDR_W = 30
) (
    // ---- Glue / Extended-AHB clock domain (domain A) --------------------
    input  wire                  clk_a,        // = EXTS_HCLK (ae350_ahb_clk, 100 MHz)
    input  wire                  rst_n_a,      // = EXTS_HRSTN

    // ---- DDR data-memory AHB clock domain (domain B) --------------------
    input  wire                  clk_b,        // = DDR_HCLK (ae350_ddr_clk, 50 MHz)
    input  wire                  rst_n_b,      // = DDR_HRSTN

    // --- AE350 A25 data-memory AHB master (domain B) ---------------------
    input  wire [31:0]           soc_haddr,
    input  wire [2:0]            soc_hburst,
    input  wire [3:0]            soc_hprot,
    input  wire [2:0]            soc_hsize,
    input  wire [1:0]            soc_htrans,
    input  wire [63:0]           soc_hwdata,
    input  wire                  soc_hwrite,
    output wire [63:0]           soc_hrdata,
    output wire                  soc_hready,
    output wire                  soc_hresp,

    // --- AHB master to gw_ahb_ddr3_top's H* slave port (domain B) --------
    output wire [31:0]           ddr_haddr,
    output wire [2:0]            ddr_hburst,
    output wire [3:0]            ddr_hprot,
    output wire [2:0]            ddr_hsize,
    output wire [1:0]            ddr_htrans,
    output wire [63:0]           ddr_hwdata,
    output wire                  ddr_hwrite,
    input  wire [63:0]           ddr_hrdata,
    input  wire                  ddr_hready,
    input  wire                  ddr_hresp,

    // --- LiteSDCard shared DMA Wishbone master (domain A, from the glue)
    input  wire [WB_ADDR_W-1:0]  dma_wb_adr,
    input  wire [31:0]           dma_wb_dat_w,
    input  wire [3:0]            dma_wb_sel,
    input  wire                  dma_wb_cyc,
    input  wire                  dma_wb_stb,
    input  wire                  dma_wb_we,
    output wire [31:0]           dma_wb_dat_r,
    output wire                  dma_wb_ack,
    output wire                  dma_wb_err
);

    // Wishbone master produced in the DDR domain by the CDC bridge.
    wire [WB_ADDR_W-1:0] wb_adr_b;
    wire [31:0]          wb_dat_w_b;
    wire [3:0]           wb_sel_b;
    wire                 wb_cyc_b;
    wire                 wb_stb_b;
    wire                 wb_we_b;
    wire [31:0]          wb_dat_r_b;
    wire                 wb_ack_b;
    wire                 wb_err_b;

    wb_cdc_bridge #(
        .ADDR_W (WB_ADDR_W)
    ) u_wb_cdc_bridge (
        .clk_a   (clk_a),
        .rst_n_a (rst_n_a),
        .s_adr   (dma_wb_adr),
        .s_dat_w (dma_wb_dat_w),
        .s_sel   (dma_wb_sel),
        .s_cyc   (dma_wb_cyc),
        .s_stb   (dma_wb_stb),
        .s_we    (dma_wb_we),
        .s_dat_r (dma_wb_dat_r),
        .s_ack   (dma_wb_ack),
        .s_err   (dma_wb_err),

        .clk_b   (clk_b),
        .rst_n_b (rst_n_b),
        .m_adr   (wb_adr_b),
        .m_dat_w (wb_dat_w_b),
        .m_sel   (wb_sel_b),
        .m_cyc   (wb_cyc_b),
        .m_stb   (wb_stb_b),
        .m_we    (wb_we_b),
        .m_dat_r (wb_dat_r_b),
        .m_ack   (wb_ack_b),
        .m_err   (wb_err_b)
    );

    // 32-bit Wishbone -> 64-bit AHB64 single-beat master, in the DDR domain.
    wire [31:0] dma_haddr;
    wire [2:0]  dma_hburst;
    wire [3:0]  dma_hprot;
    wire [2:0]  dma_hsize;
    wire [1:0]  dma_htrans;
    wire [63:0] dma_hwdata;
    wire        dma_hwrite;
    wire [63:0] dma_hrdata;
    wire        dma_hready;
    wire        dma_hresp;
    wire        dma_req;
    wire        dma_grant;

    wb_ahb_master #(
        .ADDR_W (WB_ADDR_W)
    ) u_wb_ahb_master (
        .clk        (clk_b),
        .rst_n      (rst_n_b),
        .wb_adr     (wb_adr_b),
        .wb_dat_w   (wb_dat_w_b),
        .wb_sel     (wb_sel_b),
        .wb_cyc     (wb_cyc_b),
        .wb_stb     (wb_stb_b),
        .wb_we      (wb_we_b),
        .wb_dat_r   (wb_dat_r_b),
        .wb_ack     (wb_ack_b),
        .wb_err     (wb_err_b),
        .m_haddr    (dma_haddr),
        .m_hburst   (dma_hburst),
        .m_hprot    (dma_hprot),
        .m_hsize    (dma_hsize),
        .m_htrans   (dma_htrans),
        .m_hwdata   (dma_hwdata),
        .m_hwrite   (dma_hwrite),
        .m_hrdata   (dma_hrdata),
        .m_hready   (dma_hready),
        .m_hresp    (dma_hresp),
        .m_req      (dma_req),
        .m_grant    (dma_grant)
    );

    ahb_mux2 u_ahb_mux2 (
        .clk         (clk_b),
        .rst_n       (rst_n_b),
        .p0_haddr    (soc_haddr),
        .p0_hburst   (soc_hburst),
        .p0_hprot    (soc_hprot),
        .p0_hsize    (soc_hsize),
        .p0_htrans   (soc_htrans),
        .p0_hwdata   (soc_hwdata),
        .p0_hwrite   (soc_hwrite),
        .p0_hrdata   (soc_hrdata),
        .p0_hready   (soc_hready),
        .p0_hresp    (soc_hresp),
        .p1_haddr    (dma_haddr),
        .p1_hburst   (dma_hburst),
        .p1_hprot    (dma_hprot),
        .p1_hsize    (dma_hsize),
        .p1_htrans   (dma_htrans),
        .p1_hwdata   (dma_hwdata),
        .p1_hwrite   (dma_hwrite),
        .p1_req      (dma_req),
        .p1_grant    (dma_grant),
        .p1_hrdata   (dma_hrdata),
        .p1_hready   (dma_hready),
        .p1_hresp    (dma_hresp),
        .s_haddr     (ddr_haddr),
        .s_hburst    (ddr_hburst),
        .s_hprot     (ddr_hprot),
        .s_hsize     (ddr_hsize),
        .s_htrans    (ddr_htrans),
        .s_hwdata    (ddr_hwdata),
        .s_hwrite    (ddr_hwrite),
        .s_hrdata    (ddr_hrdata),
        .s_hready    (ddr_hready),
        .s_hresp     (ddr_hresp)
    );

endmodule

`default_nettype wire
