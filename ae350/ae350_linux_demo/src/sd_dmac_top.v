// sd_dmac_top_nodma — hard-DMAC wrapper, no LiteSD built-in DMA.
// It instantiates the generated noDMA glue, the AHB FIFO and the ext-AHB mux.

`default_nettype none

module sd_dmac_top_nodma (
    // APB/Wishbone CSR side
    input  wire [31:0] csr_wb_adr,
    input  wire [31:0] csr_wb_dat_w,
    input  wire [3:0]  csr_wb_sel,
    input  wire        csr_wb_cyc,
    input  wire        csr_wb_stb,
    input  wire        csr_wb_we,
    output wire [31:0] csr_wb_dat_r,
    output wire        csr_wb_ack,
    output wire        csr_wb_err,
    output wire        ext_irq,

    // SD card pads
    input  wire        hclk,
    input  wire        hresetn,
    output wire        sd_clk,
    inout  wire        sd_cmd,
    inout  wire [3:0]  sd_data,
    input  wire        sd_cd_n,

    // Extended AHB SoC side
    input  wire        exts_clk,
    input  wire        exts_rst_n,
    input  wire [31:0] exts_haddr,
    input  wire [2:0]  exts_hburst,
    input  wire [3:0]  exts_hprot,
    input  wire        exts_hsel,
    input  wire [2:0]  exts_hsize,
    input  wire [1:0]  exts_htrans,
    input  wire [31:0] exts_hwdata,
    input  wire        exts_hwrite,
    output wire [31:0] exts_hrdata,
    output wire        exts_hready,
    output wire        exts_hresp,

    // LiteEth ext-AHB side (for non-SD addresses)
    output wire [31:0] eth_haddr,
    output wire [2:0]  eth_hburst,
    output wire [3:0]  eth_hprot,
    output wire        eth_hsel,
    output wire [2:0]  eth_hsize,
    output wire [1:0]  eth_htrans,
    output wire [31:0] eth_hwdata,
    output wire        eth_hwrite,
    input  wire [31:0] eth_hrdata,
    input  wire        eth_hready,
    input  wire        eth_hresp,

    // SD block size; hard-DMAC controls are decoded from SD_DMA_CTRL.
    input  wire [15:0] block_bytes,

    // ATCDMAC300 handshake
    output wire        tx_req,
    input  wire        tx_ack,
    output wire        rx_req,
    input  wire        rx_ack,
    output wire        err
);

    wire [31:0] sd_haddr;
    wire [2:0]  sd_hburst;
    wire [3:0]  sd_hprot;
    wire        sd_hsel;
    wire [2:0]  sd_hsize;
    wire [1:0]  sd_htrans;
    wire [31:0] sd_hwdata;
    wire        sd_hwrite;

    wire        sd_tx_valid, sd_tx_ready;
    wire [7:0]  sd_tx_data;
    wire        sd_tx_last;
    wire        sd_rx_valid, sd_rx_ready;
    wire [7:0]  sd_rx_data;
    wire        sd_rx_last;

    wire [31:0] fifo_hrdata;
    wire        fifo_hready;
    wire        fifo_hresp;
    wire [3:0]  fifo_state;

    wire        ctrl_hard_dmac;
    wire        ctrl_req_enable;
    wire        ctrl_clear;
    wire        ctrl_err_clear;
    wire [31:0] ctrl_csr_dat_r;
    wire        ctrl_csr_ack;
    wire        ctrl_csr_err;

    wire        csr_hit = (csr_wb_adr[15:0] == 16'h040C);
    // The generated glue expects a window-relative 32-bit byte address
    // ([31:16] == 0).  Normalize so an absolute 0xF800xxxx input also works.
    wire [31:0] glue_csr_adr = {16'd0, csr_wb_adr[15:0]};
    wire        glue_csr_cyc = csr_wb_cyc & ~csr_hit;
    wire        glue_csr_stb = csr_wb_stb & ~csr_hit;
    wire [31:0] glue_csr_dat_r;
    wire        glue_csr_ack;
    wire        glue_csr_err;

    ext_ahb_sd_liteeth_mux u_ext_mux (
        .clk(exts_clk), .rst_n(exts_rst_n),
        .s_haddr(exts_haddr), .s_hburst(exts_hburst), .s_hprot(exts_hprot),
        .s_hsel(exts_hsel), .s_hsize(exts_hsize), .s_htrans(exts_htrans),
        .s_hwdata(exts_hwdata), .s_hwrite(exts_hwrite),
        .s_hrdata(exts_hrdata), .s_hready(exts_hready), .s_hresp(exts_hresp),
        .eth_haddr(eth_haddr), .eth_hburst(eth_hburst), .eth_hprot(eth_hprot),
        .eth_hsel(eth_hsel), .eth_hsize(eth_hsize), .eth_htrans(eth_htrans),
        .eth_hwdata(eth_hwdata), .eth_hwrite(eth_hwrite),
        .eth_hrdata(eth_hrdata), .eth_hready(eth_hready), .eth_hresp(eth_hresp),
        .sd_haddr(sd_haddr), .sd_hburst(sd_hburst), .sd_hprot(sd_hprot),
        .sd_hsel(sd_hsel), .sd_hsize(sd_hsize), .sd_htrans(sd_htrans),
        .sd_hwdata(sd_hwdata), .sd_hwrite(sd_hwrite),
        .sd_hrdata(fifo_hrdata), .sd_hready(fifo_hready), .sd_hresp(fifo_hresp)
    );

    sd_dmac_fifo u_fifo (
        .sd_clk(hclk), .sd_rst_n(hresetn),
        .hard_dmac(ctrl_hard_dmac), .req_enable(ctrl_req_enable),
        .clear(ctrl_clear), .err_clear(ctrl_err_clear),
        .block_bytes(block_bytes),
        .sd_tx_valid(sd_tx_valid), .sd_tx_ready(sd_tx_ready),
        .sd_tx_data(sd_tx_data), .sd_tx_last(sd_tx_last),
        .sd_rx_valid(sd_rx_valid), .sd_rx_ready(sd_rx_ready),
        .sd_rx_data(sd_rx_data), .sd_rx_last(sd_rx_last),
        .ahb_clk(exts_clk), .ahb_rst_n(exts_rst_n),
        .ahb_hsel(sd_hsel), .ahb_haddr(sd_haddr), .ahb_hsize(sd_hsize),
        .ahb_hburst(sd_hburst), .ahb_htrans(sd_htrans),
        .ahb_hwrite(sd_hwrite), .ahb_hwdata(sd_hwdata),
        .ahb_hreadyout(fifo_hready), .ahb_hresp(fifo_hresp),
        .ahb_hrdata(fifo_hrdata),
        .tx_req(tx_req), .tx_ack(tx_ack),
        .rx_req(rx_req), .rx_ack(rx_ack),
        .err(err), .state(fifo_state)
    );

    // SD_DMA_CTRL: 0xF800040C -> window offset 0x040C.  Only this word is
    // intercepted; every other CSR address goes to the generated glue.
    sd_dma_ctrl u_sd_dma_ctrl (
        .clk(hclk), .rst_n(hresetn),
        .csr_adr(csr_wb_adr), .csr_dat_w(csr_wb_dat_w), .csr_sel(csr_wb_sel),
        .csr_cyc(csr_wb_cyc), .csr_stb(csr_wb_stb), .csr_we(csr_wb_we),
        .csr_dat_r(ctrl_csr_dat_r), .csr_ack(ctrl_csr_ack),
        .csr_err(ctrl_csr_err),
        .err_in(err), .state_in(fifo_state),
        .hard_dmac(ctrl_hard_dmac), .req_enable(ctrl_req_enable),
        .clear(ctrl_clear), .err_clear(ctrl_err_clear)
    );

    sd_litesdcard_glue_nodma u_glue (
        .csr_wb_adr(glue_csr_adr), .csr_wb_dat_w(csr_wb_dat_w),
        .csr_wb_sel(csr_wb_sel), .csr_wb_cyc(glue_csr_cyc),
        .csr_wb_stb(glue_csr_stb), .csr_wb_we(csr_wb_we),
        .csr_wb_dat_r(glue_csr_dat_r), .csr_wb_ack(glue_csr_ack),
        .csr_wb_err(glue_csr_err), .ext_irq(ext_irq),
        .hclk(hclk), .hresetn(hresetn),
        .sd_clk(sd_clk), .sd_cmd(sd_cmd), .sd_data(sd_data),
        .sd_cd_n(sd_cd_n),
        .sd_tx_valid(sd_tx_valid), .sd_tx_ready(sd_tx_ready),
        .sd_tx_data(sd_tx_data), .sd_tx_last(sd_tx_last),
        .sd_rx_valid(sd_rx_valid), .sd_rx_ready(sd_rx_ready),
        .sd_rx_data(sd_rx_data), .sd_rx_last(sd_rx_last)
    );

    assign csr_wb_dat_r = csr_hit ? ctrl_csr_dat_r : glue_csr_dat_r;
    assign csr_wb_ack   = csr_hit ? ctrl_csr_ack   : glue_csr_ack;
    assign csr_wb_err   = csr_hit ? ctrl_csr_err   : glue_csr_err;

endmodule

`default_nettype wire
