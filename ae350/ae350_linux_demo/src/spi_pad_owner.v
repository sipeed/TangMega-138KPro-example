// spi_pad_owner.v - glitch-free 2:1 ownership MUX for the shared SPI pads.
//
// The SoC atcspi200 (through spi_mux.v) and the PL apb_spi_master both reach
// the same on-board devices:
//   * PL WS2812 data in (H16, TX-only, selected by CS0) -- the atcspi200
//     CS0 path is the normal WS2812 route
//   * Flash B SPI NOR (L25/T22/R21/P20/R20/R22, selected by CS1)
//
// Ownership is registered in the APB clock domain and only changes while both
// masters are idle:
//   * soc_idle  = the raw atcspi200 CSN is deasserted;
//   * pl_idle   = the PL controller is not busy and both manual CS lines are
//                 deasserted.
// This prevents a runt SCLK or a CS handover while a frame is in flight.
// Software sequence for the PL owner:
//   1. write CS = 2'b11 (both deasserted), owner_req=1;
//   2. poll STATUS.owner_actual until 1;
//   3. assert the wanted CS and start transfers.
// Switching back is the reverse (deassert CS, owner_req=0, poll owner_actual=0).
//
// Reset ownership is the SoC (owner_actual=0), preserving the atcspi200
// behaviour and the WS2812 path. The atcspi200 CS0 path is the normal WS2812
// route.
//
// All logic is in the APB clock domain; this module adds no clock domain.

`timescale 1ns/1ps

module spi_pad_owner (
    input  wire clk,
    input  wire rst_n,

    // SoC atcspi200 side (post spi_mux.v)
    input  wire soc_ws_din,      // already parked low by the WS2812 gate
    input  wire soc_fb_clk,
    input  wire soc_fb_mosi,
    input  wire soc_fb_cs_n,
    input  wire soc_miso,        // spi_mux.v MISO back to atcspi200
    input  wire soc_csn,         // raw atcspi200 CSN, 1 = idle

    // PL apb_spi_master side
    input  wire pl_sclk,
    input  wire pl_mosi,
    input  wire pl_cs0_n,
    input  wire pl_cs1_n,
    input  wire pl_busy,
    input  wire pl_owner_req,
    input  wire pad_miso,        // Flash B MISO pad

    // Ownership feedback
    output reg  owner_actual,    // 0 = SoC, 1 = PL

    // Pads
    output wire pad_ws_din,      // H16
    output wire pad_fb_clk,      // P20
    output wire pad_fb_mosi,     // R21
    output wire pad_fb_cs_n,     // L25
    output wire pad_hold_n,      // R20, inactive high
    output wire pad_wp_n,        // R22, inactive high

    // MISO returns
    output wire soc_miso_out,    // to atcspi200 SPI_MISO_IN
    output wire pl_miso_out      // to apb_spi_master miso_i
);

    wire soc_idle = soc_csn;
    wire pl_cs_idle = pl_cs0_n && pl_cs1_n;
    wire pl_idle = !pl_busy && pl_cs_idle;
    wire both_pl_cs = !pl_cs0_n && !pl_cs1_n;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            owner_actual <= 1'b0;
        else if (soc_idle && pl_idle && (owner_actual != pl_owner_req))
            owner_actual <= pl_owner_req;
    end

    // SoC-side pad values. soc_ws_din already includes the
    // (spi_mosi_oe & ~spi_csn_out) park, so an idle atcspi200 cannot drive
    // H16 high through this MUX.
    assign pad_ws_din = owner_actual
                      ? ((!pl_cs0_n && !both_pl_cs) ? pl_mosi : 1'b0)
                      : soc_ws_din;

    assign pad_fb_clk = owner_actual
                      ? ((!pl_cs1_n && !both_pl_cs) ? pl_sclk : 1'b0)
                      : soc_fb_clk;

    assign pad_fb_mosi = owner_actual
                       ? ((!pl_cs1_n && !both_pl_cs) ? pl_mosi : 1'b0)
                       : soc_fb_mosi;

    assign pad_fb_cs_n = owner_actual ? pl_cs1_n : soc_fb_cs_n;

    // HOLD#/WP# stay deasserted (high) for both owners. The MUX owns these
    // pads directly (spi_mux.v also drives them high; only one owner is
    // selected here).
    assign pad_hold_n = 1'b1;
    assign pad_wp_n   = 1'b1;

    // MISO: the non-owner sees the idle-high level; the owner sees the Flash B
    // pad only while its CS1 is assertable.
    assign soc_miso_out = owner_actual ? 1'b1
                                       : (soc_fb_cs_n == 1'b0 ? soc_miso : 1'b1);

    assign pl_miso_out = (owner_actual && !pl_cs1_n && !both_pl_cs)
                       ? pad_miso : 1'b1;

endmodule
