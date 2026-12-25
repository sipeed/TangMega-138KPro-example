// Copyright 2026 AE350 project contributors
// SPDX-License-Identifier: Apache-2.0
//
// RXV SDHCI pad/interrupt wrapper for the AE350 A-path (PIO first).
//
// This wrapper instantiates the vendored RXV SDHCI core directly (not the
// vendor's SDHCIAXI Verilog block-design wrapper).  The AXI4-Lite control port
// is brought out unchanged.  The SDHCI SDMA AXI4 manager is connected to a
// fault-sink, always-OKAY null responder so that the wrapper can be
// integrated without a DMA path while the PIO-first work proceeds. It is NOT
// a memory or a safety guarantee; PIO must be enforced.
//
// SD pad tri-state contract (from the vendored SDHCI/SDCmdEngine/SDDataEngine):
//   cmd_o / dat_o : value to drive when the pad is enabled.
//   cmd_t / dat_t : ACTIVE-LOW tri-state control.  0 = drive, 1 = high-Z.
// The pad wrapper below implements that contract.  GowinSynthesis pushes an
// internal tri-state (`pad = t ? 1'bz : o`) to a top-level IOBUF.
//
// RXV.svh compatibility: this bundle ships the one-line portability copy
// (`default_nettype wire`) used by Gowin synthesis. Vendor SDHCI sources are
// otherwise unchanged; the patched SDHCIRegs.sv carries the DAT1 card-int
// change.

`include "RXV.svh"
`default_nettype wire

module rxv_sdio_top #(
    // Base clock / tmclk_div gives the ~1 MHz data timeout clock.
    // This project uses 100 MHz / 100; the value is selectable for other clocks.
    parameter int TMCLK_DIV      = 100,
    // Card detect debounce in clock cycles (18 => ~2.62 ms at 100 MHz).
    parameter int DEBOUNCE_BITS  = 18,
    // SDMA burst size.  Must match the DRAM controller line size when SDMA
    // is eventually connected.  The null slave accepts any AXI4 length.
    parameter int DMA_LINE_BYTES = 64
) (
    input  logic        clk,
    input  logic        resetn,

    // AXI4-Lite control slave (16-bit address, 32-bit data)
    input  logic [15:0] s_axi_awaddr,
    input  logic        s_axi_awvalid,
    output logic        s_axi_awready,
    input  logic [31:0] s_axi_wdata,
    input  logic [ 3:0] s_axi_wstrb,
    input  logic        s_axi_wvalid,
    output logic        s_axi_wready,
    output logic [ 1:0] s_axi_bresp,
    output logic        s_axi_bvalid,
    input  logic        s_axi_bready,
    input  logic [15:0] s_axi_araddr,
    input  logic        s_axi_arvalid,
    output logic        s_axi_arready,
    output logic [31:0] s_axi_rdata,
    output logic [ 1:0] s_axi_rresp,
    output logic        s_axi_rvalid,
    input  logic        s_axi_rready,

    output logic        irq,
    output logic        activity,

    // SD bus
    output logic        sd_clk,
    inout  wire         sd_cmd,
    inout  wire  [ 3:0] sd_dat,
    input  logic        sd_cd_n
);

    // SDHCI <-> pad wrapper
    logic        cmd_o;
    logic        cmd_t;
    logic        cmd_i;
    logic [ 3:0] dat_o;
    logic [ 3:0] dat_t;
    logic [ 3:0] dat_i;

    // SDHCI SDMA AXI4 manager.  Only the signals required by the null slave
    // are declared; the manager's cache/prot outputs are constant (RXV drives
    // awcache/arcache = 4'b0011 and awprot/arprot = 3'b000) and are left
    // unconnected here, matching the vendor SDHCIAXI wrapper.
    logic [31:0] m_axi_awaddr;
    logic [ 7:0] m_axi_awlen;
    logic [ 2:0] m_axi_awsize;
    logic [ 1:0] m_axi_awburst;
    logic        m_axi_awvalid;
    logic        m_axi_awready;
    logic [31:0] m_axi_wdata;
    logic [ 3:0] m_axi_wstrb;
    logic        m_axi_wlast;
    logic        m_axi_wvalid;
    logic        m_axi_wready;
    logic [ 1:0] m_axi_bresp;
    logic        m_axi_bvalid;
    logic        m_axi_bready;
    logic [31:0] m_axi_araddr;
    logic [ 7:0] m_axi_arlen;
    logic [ 2:0] m_axi_arsize;
    logic [ 1:0] m_axi_arburst;
    logic        m_axi_arvalid;
    logic        m_axi_arready;
    logic [31:0] m_axi_rdata;
    logic [ 1:0] m_axi_rresp;
    logic        m_axi_rlast;
    logic        m_axi_rvalid;
    logic        m_axi_rready;

    /* verilator lint_off PINCONNECTEMPTY */
    SDHCI #(
        .tmclk_div     (TMCLK_DIV),
        .debounce_bits (DEBOUNCE_BITS),
        .dma_line_bytes(DMA_LINE_BYTES)
    ) u_sdhci (
        .clk           (clk),
        .resetn        (resetn),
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
        .irq           (irq),
        .activity      (activity),
        .m_axi_awaddr  (m_axi_awaddr),
        .m_axi_awlen   (m_axi_awlen),
        .m_axi_awsize  (m_axi_awsize),
        .m_axi_awburst (m_axi_awburst),
        .m_axi_awcache (),
        .m_axi_awprot  (),
        .m_axi_awvalid (m_axi_awvalid),
        .m_axi_awready (m_axi_awready),
        .m_axi_wdata   (m_axi_wdata),
        .m_axi_wstrb   (m_axi_wstrb),
        .m_axi_wlast   (m_axi_wlast),
        .m_axi_wvalid  (m_axi_wvalid),
        .m_axi_wready  (m_axi_wready),
        .m_axi_bresp   (m_axi_bresp),
        .m_axi_bvalid  (m_axi_bvalid),
        .m_axi_bready  (m_axi_bready),
        .m_axi_araddr  (m_axi_araddr),
        .m_axi_arlen   (m_axi_arlen),
        .m_axi_arsize  (m_axi_arsize),
        .m_axi_arburst (m_axi_arburst),
        .m_axi_arcache (),
        .m_axi_arprot  (),
        .m_axi_arvalid (m_axi_arvalid),
        .m_axi_arready (m_axi_arready),
        .m_axi_rdata   (m_axi_rdata),
        .m_axi_rresp   (m_axi_rresp),
        .m_axi_rlast   (m_axi_rlast),
        .m_axi_rvalid  (m_axi_rvalid),
        .m_axi_rready  (m_axi_rready),
        .sd_clk        (sd_clk),
        .cmd_o         (cmd_o),
        .cmd_t         (cmd_t),
        .cmd_i         (cmd_i),
        .dat_o         (dat_o),
        .dat_t         (dat_t),
        .dat_i         (dat_i),
        .cd_n          (sd_cd_n)
    );
    /* verilator lint_on PINCONNECTEMPTY */

    rxv_sdio_pads u_pads (
        .cmd_o (cmd_o),
        .cmd_t (cmd_t),
        .cmd_i (cmd_i),
        .sd_cmd(sd_cmd),
        .dat_o (dat_o),
        .dat_t (dat_t),
        .dat_i (dat_i),
        .sd_dat(sd_dat)
    );

    // PIO-only fault sink: the SDMA manager is terminated in a deterministic
    // always-OKAY null responder.  It is not memory and not a safety
    // guarantee: an SDMA card write can send the poison word to the card.
    // Software must force PIO (or clear the SDMA capability) until a real DMA
    // path exists.
    axil_null_slave u_dma_null (
        .clk           (clk),
        .resetn        (resetn),
        .s_axi_awaddr  (m_axi_awaddr),
        .s_axi_awlen   (m_axi_awlen),
        .s_axi_awsize  (m_axi_awsize),
        .s_axi_awburst (m_axi_awburst),
        .s_axi_awvalid (m_axi_awvalid),
        .s_axi_awready (m_axi_awready),
        .s_axi_wdata   (m_axi_wdata),
        .s_axi_wstrb   (m_axi_wstrb),
        .s_axi_wlast   (m_axi_wlast),
        .s_axi_wvalid  (m_axi_wvalid),
        .s_axi_wready  (m_axi_wready),
        .s_axi_bresp   (m_axi_bresp),
        .s_axi_bvalid  (m_axi_bvalid),
        .s_axi_bready  (m_axi_bready),
        .s_axi_araddr  (m_axi_araddr),
        .s_axi_arlen   (m_axi_arlen),
        .s_axi_arsize  (m_axi_arsize),
        .s_axi_arburst (m_axi_arburst),
        .s_axi_arvalid (m_axi_arvalid),
        .s_axi_arready (m_axi_arready),
        .s_axi_rdata   (m_axi_rdata),
        .s_axi_rresp   (m_axi_rresp),
        .s_axi_rlast   (m_axi_rlast),
        .s_axi_rvalid  (m_axi_rvalid),
        .s_axi_rready  (m_axi_rready)
    );

endmodule
