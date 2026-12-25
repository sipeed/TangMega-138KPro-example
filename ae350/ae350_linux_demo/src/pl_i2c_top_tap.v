// SPDX-License-Identifier: MIT
// Top-level tap equations for the single-IOBUF-per-pad design.

`default_nettype none

module pl_i2c_top_tap (
    // SoC side (wrapper IOPORT mode).
    input  wire        soc_scl_out,     // active-low low request
    input  wire        soc_sda_out,     // active-low low request
    output wire        soc_scl_in,
    output wire        soc_sda_in,
    // PL target side.
    input  wire        pl_scl_low,      // active-high low request
    input  wire        pl_sda_low,
    // Pad side (to the single IOBUF).
    input  wire        pad_scl_in,
    input  wire        pad_sda_in,
    output wire        pad_scl_low,
    output wire        pad_sda_low,
    output wire        pad_scl_oen,     // IOBUF OEN, active-low
    output wire        pad_sda_oen,
    input  wire [31:0] gpio_pad_in,
    input  wire [31:0] soc_gpio_out,
    input  wire [31:0] soc_gpio_oe,     // assumed active-high
    input  wire [2:0]  pl_sel,
    output wire [31:0] gpio_pad_out,
    output wire [31:0] gpio_pad_oen,    // active-low
    output wire [31:0] soc_gpio_in
);

    // Wired-AND: either side may pull low; neither ever drives high.
    assign pad_scl_low = ~soc_scl_out | pl_scl_low;
    assign pad_sda_low = ~soc_sda_out | pl_sda_low;
    assign pad_scl_oen = ~pad_scl_low;
    assign pad_sda_oen = ~pad_sda_low;

    assign soc_scl_in = pad_scl_in;
    assign soc_sda_in = pad_sda_in;

    genvar i;
    generate
        for (i = 0; i < 32; i = i + 1) begin : g_gpio
            if (i >= 10 && i <= 12) begin : g_sel
                assign gpio_pad_out[i] = pl_sel[i - 10];
                assign gpio_pad_oen[i] = 1'b0;      // always driven
            end else begin : g_soc
                assign gpio_pad_out[i] = soc_gpio_out[i];
                assign gpio_pad_oen[i] = ~soc_gpio_oe[i];
            end
        end
    endgenerate

    assign soc_gpio_in = gpio_pad_in;

endmodule

`default_nettype wire
