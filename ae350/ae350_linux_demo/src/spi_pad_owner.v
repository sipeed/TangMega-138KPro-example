// spi_pad_owner.v - glitch-free 2:1 ownership MUX for the shared SPI pads.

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

    assign pad_hold_n = 1'b1;
    assign pad_wp_n   = 1'b1;

    assign soc_miso_out = owner_actual ? 1'b1
                                       : (soc_fb_cs_n == 1'b0 ? soc_miso : 1'b1);

    assign pl_miso_out = (owner_actual && !pl_cs1_n && !both_pl_cs)
                       ? pad_miso : 1'b1;

endmodule
