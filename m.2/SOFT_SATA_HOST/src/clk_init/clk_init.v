// Clock subsystem: SerDes word clocks, OOB PLL and the clock-chip
// programmer that feeds them.
//
// Hierarchy:
//   clk_init
//     |- ms5351_ctrl  (SYS_TWI programming of U2 then U1; conflict detection)
//     `- Gowin_PLL_125M (free-running OOB clock)
//
// The MS5351 devices are the clock source for both Q1_REFCLK0 (125 MHz) and
// USR_CLK_IN (16 MHz), so they belong to this subsystem rather than to the
// board top. Everything here runs on the 50 MHz board clock except the word
// clocks, which are the SerDes PCS fabric outputs themselves (80-bit encoded
// word = line/80: 75 MHz at 6G, 18.75 MHz at 1.5G).
//
// Reset policy stays outside (sys_rstn_ctrl): this module reports
// ms5351_program_done/sys_twi_conflict.
module clk_init (
    input  wire clk,
    input  wire key0,

    // SYS_TWI to the two MS5351 clock generators
    inout  wire sda,
    inout  wire scl,
    output wire [2:0] twi_channel_sel,
    output wire ms5351_program_done,
    output wire sys_twi_conflict,
    output wire i2c_scl_released,
    output wire i2c_sda_released,
    input  wire twi_channel_force_en,
    input  wire [2:0] twi_channel_force,

    // SerDes PCS word clocks (source) and the same clocks to the fabric
    input  wire tx_pcs_clk,
    input  wire rx_pcs_clk,
    output wire tx_word_clk,
    output wire rx_word_clk,

    // Free-running OOB clock
    output wire oob_clk,
    output wire oob_pll_lock
);

    // -----------------------------------------------------------------------
    // MS5351 programming (U2 = 125 MHz + 16 MHz, U1 = 100 MHz)
    // -----------------------------------------------------------------------
    ms5351_ctrl u_ms5351 (
        .clk                (clk),
        .rst_n              (key0),
        .sda                (sda),
        .scl                (scl),
        .twi_channel_sel    (twi_channel_sel),
        .ms5351_program_done(ms5351_program_done),
        .sys_twi_conflict   (sys_twi_conflict),
        .i2c_scl_released   (i2c_scl_released),
        .i2c_sda_released   (i2c_sda_released),
        .twi_channel_force_en(twi_channel_force_en),
        .twi_channel_force  (twi_channel_force)
    );

    // -----------------------------------------------------------------------
    // SerDes word clocks
    //
    // The PCS fabric output is already the 80-bit word clock (line/80).
    // Do not divide it again: the old /4 CLKDIV4 made the link seam 4x slow
    // (measured 18.75 MHz at 6G, 4.6875 MHz at 1.5G).
    // -----------------------------------------------------------------------
    assign tx_word_clk = tx_pcs_clk;
    assign rx_word_clk = rx_pcs_clk;

    // -----------------------------------------------------------------------
    // Free-running 125 MHz OOB clock
    // -----------------------------------------------------------------------
    wire pll_reset = ~key0;

    Gowin_PLL_125M u_pll_oob_125m (
        .clkin    (clk),
        .init_clk (clk),
        .enclk0   (1'b1),
        .clkout0  (oob_clk),
        .lock     (oob_pll_lock),
        .reset    (pll_reset)
    );

endmodule
