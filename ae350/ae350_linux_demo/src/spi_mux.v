// spi_mux.v — atcspi200 shared-master target MUX.
//
// The WS2812 data path is register-select only: the Linux atcspi200 CS is not
// asserted during the observed WS2812 transfers, so a CS-qualified WS2812
// path would hold `ws_din` low and no frame reaches H16.
//
// Routing rule:
//   * WS2812 is the reset/default target. `ws_din` follows `spi_mosi`
//     whenever the registered target select is WS2812 (`sel_fb = 0`); it has
//     no CS or SCLK dependency on the live path.
//   * Flash B is selected only while the registered target select is 1
//     (`sel_fb = 1`). Its clock/data are gated by that bit and its CS follows
//     the raw controller CSN.
//   * The decoded cs0/cs1 inputs are retained only for the defensive
//     simultaneous-CS fail-safe. In the live top they are complementary
//     (`spi_cs0_n = spi_csn_out | spi_sel_fb`,
//      `spi_cs1_n = spi_csn_out | ~spi_sel_fb`), so both-active is impossible;
//     the fail-safe parks both targets if an integration ever violates it.
//
// The target select source is the APB local register at 0xF8000500
// (`spi_sel_fb`, 0 = WS2812, 1 = Flash B) implemented in apb_to_wb_bridge.
// The bit is registered here on APB_CLK while SCLK is low, giving a
// glitch-free one-cycle switch. Reset forces `sel_fb = 0`, so the boot-safe
// idle target is WS2812 and all Flash B outputs are idle
// (`fb_clk = 0`, `fb_mosi = 0`, `fb_cs_n = 1`, HOLD#/WP# high).
//
// Targets:
//   cs0 = on-board WS2812 data input (H16, MOSI only; SCLK/MISO unused)
//   cs1 = Flash B raw SPI (L25/T22/R21/P20/R20/R22)
//

`timescale 1ns/1ps

module spi_mux #(
    // 0 = CS is synchronous to clk (APB_CLK integration)
    // 1 = CS is asynchronous; insert a 2-FF synchronizer first.
    // This parameter only affects the defensive both-CS fail-safe decode;
    // the target select itself is the registered APB select.
    parameter bit CS_ASYNC = 1'b0
) (
    input  wire clk,
    input  wire rst_n,

    // atcspi200 side
    input  wire spi_sclk,
    input  wire spi_mosi,
    // The OE term is not part of the WS2812 gate; this port is retained only
    // so the top-level port map stays unchanged.
    // verilator lint_off UNUSEDSIGNAL
    input  wire spi_mosi_oe,   // atcspi200 MOSI output enable (unused)
    // verilator lint_on UNUSEDSIGNAL
    input  wire spi_miso_in,   // from Flash B MISO pad
    input  wire spi_csn,       // raw atcspi200 CSN (active low)
    input  wire spi_sel_fb,    // APB target select: 0 = WS2812, 1 = Flash B
    input  wire spi_cs0_n,     // decoded WS2812 select (fail-safe only)
    input  wire spi_cs1_n,     // decoded Flash B select (fail-safe only)

    // PL SPI owner side (local register file inside apb_to_wb_bridge at
    // 0xF8002000; shadowed by the RXV SDHCI window in the current top). The
    // PL master shares the WS2812/Flash B pads; the normal WS2812 route is
    // the atcspi200 CS0 path. Ownership is registered and changes only while
    // both masters are idle.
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

  // ------------------------------------------------------------------
  // CS synchronization / fail-safe decode
  // ------------------------------------------------------------------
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

  // Defensive simultaneous-CS condition. The live decoded selects are
  // mutually exclusive; this term only exists to park both targets if an
  // integration ever asserts both.
  wire both_cs = cs0_act & cs1_act;

  // ------------------------------------------------------------------
  // Registered target select (APB 0xF8000500 -> APB_CLK register)
  // ------------------------------------------------------------------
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

  // ------------------------------------------------------------------
  // SoC (atcspi200) target routing
  // ------------------------------------------------------------------
  // WS2812 (H16): drive the atcspi200 MOSI only while the registered target
  // select is WS2812 (target 0 / CS0), CS0 is asserted, and the defensive
  // simultaneous-CS fail-safe is clear. In every other state the SoC side of
  // the pad is driven low, including the idle reset gap after CS0 deasserts.
  // This gate is SoC-only; the PL owner below can drive its own WS2812 data
  // without the atcspi200 CS/OE dependency.
  wire soc_ws_din = (!sel_fb && !spi_cs0_n && !both_cs)
                    ? spi_mosi : 1'b0;

  // Flash B: selected only with sel_fb=1 and no simultaneous-CS condition.
  // CS follows the raw controller CSN so the external flash sees the
  // controller's frame; clock/data are gated by the registered select.
  wire soc_fb_clk  = (sel_fb && !both_cs) ? spi_sclk : 1'b0;
  wire soc_fb_mosi = (sel_fb && !both_cs) ? spi_mosi : 1'b0;
  wire soc_fb_cs_n = (sel_fb && !both_cs) ? spi_csn : 1'b1;

  // ------------------------------------------------------------------
  // Shared-pad ownership MUX (registered, glitch-free)
  // ------------------------------------------------------------------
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
