// spi_mux.v — atcspi200 shared-master target MUX.

`timescale 1ns/1ps

module spi_mux #(
    parameter bit CS_ASYNC = 1'b0
) (
    input  wire clk,
    input  wire rst_n,

    // atcspi200 side
    input  wire spi_sclk,
    input  wire spi_mosi,
    input  wire spi_mosi_oe,   // atcspi200 MOSI output enable (unused)
    // verilator lint_on UNUSEDSIGNAL
    input  wire spi_miso_in,   // from Flash B MISO pad
    input  wire spi_csn,       // raw atcspi200 CSN (active low)
    input  wire spi_sel_fb,    // APB target select: 0 = WS2812, 1 = Flash B
    input  wire spi_cs0_n,     // decoded WS2812 select (fail-safe only)
    input  wire spi_cs1_n,     // decoded Flash B select (fail-safe only)

    input  wire pl_sclk,
    input  wire pl_mosi,
    input  wire pl_cs0_n,
    input  wire pl_cs1_n,
    input  wire pl_busy,
    input  wire pl_owner_req,
    output wire owner_actual,
    output wire pl_miso_out,

    // WS2812 side (H16)
    output wire ws_din,

    // Flash B side
    output wire fb_clk,
    output wire fb_mosi,
    output wire fb_cs_n,
    output wire fb_hold_n,
    output wire fb_wp_n,

    // back to the atcspi200 MISO input
    output wire spi_miso_out
);

  wire cs0_n_i;
  wire cs1_n_i;

  generate
    if (CS_ASYNC) begin : g_cs_async
      reg cs0_meta, cs0_sync;
      reg cs1_meta, cs1_sync;

      always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
          cs0_meta <= 1'b1;
          cs0_sync <= 1'b1;
          cs1_meta <= 1'b1;
          cs1_sync <= 1'b1;
        end else begin
          cs0_meta <= spi_cs0_n;
          cs0_sync <= cs0_meta;
          cs1_meta <= spi_cs1_n;
          cs1_sync <= cs1_meta;
        end
      end

      assign cs0_n_i = cs0_sync;
      assign cs1_n_i = cs1_sync;
    end else begin : g_cs_same_domain
      // Same clock domain (APB_CLK): no extra synchronizer.
      assign cs0_n_i = spi_cs0_n;
      assign cs1_n_i = spi_cs1_n;
    end
  endgenerate

  wire cs0_act = ~cs0_n_i;
  wire cs1_act = ~cs1_n_i;

  wire both_cs = cs0_act & cs1_act;

  wire sclk_idle = ~spi_sclk;

  reg sel_fb_q;

  always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      sel_fb_q <= 1'b0;
    end else if (sclk_idle) begin
      sel_fb_q <= spi_sel_fb;
    end
  end

  wire sel_fb = sel_fb_q;

  wire soc_ws_din = (!sel_fb && !spi_cs0_n && !both_cs)
                    ? spi_mosi : 1'b0;

  wire soc_fb_clk  = (sel_fb && !both_cs) ? spi_sclk : 1'b0;
  wire soc_fb_mosi = (sel_fb && !both_cs) ? spi_mosi : 1'b0;
  wire soc_fb_cs_n = (sel_fb && !both_cs) ? spi_csn : 1'b1;

  spi_pad_owner u_spi_pad_owner (
      .clk            (clk),
      .rst_n          (rst_n),
      .soc_ws_din     (soc_ws_din),
      .soc_fb_clk     (soc_fb_clk),
      .soc_fb_mosi    (soc_fb_mosi),
      .soc_fb_cs_n    (soc_fb_cs_n),
      .soc_miso       (spi_miso_in),
      .soc_csn        (spi_csn),
      .pl_sclk        (pl_sclk),
      .pl_mosi        (pl_mosi),
      .pl_cs0_n       (pl_cs0_n),
      .pl_cs1_n       (pl_cs1_n),
      .pl_busy        (pl_busy),
      .pl_owner_req   (pl_owner_req),
      .pad_miso       (spi_miso_in),
      .owner_actual   (owner_actual),
      .pad_ws_din     (ws_din),
      .pad_fb_clk     (fb_clk),
      .pad_fb_mosi    (fb_mosi),
      .pad_fb_cs_n    (fb_cs_n),
      .pad_hold_n     (fb_hold_n),
      .pad_wp_n       (fb_wp_n),
      .soc_miso_out   (spi_miso_out),
      .pl_miso_out    (pl_miso_out)
  );

endmodule
