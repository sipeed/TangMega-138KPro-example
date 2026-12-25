// SPDX-License-Identifier: MIT
//
// PL I2C target subsystem for the AE350 Tang Mega 138K Pro board, including
// the virtual ADT7475 fan controller.
//
// This file contains the complete PL I2C subsystem:
//   * i2c_target_pca9548  0x70 external-mux control + 0x71 logical ports
//   * pl_gowin_adc_temp   the single Gowin ADCULC temperature owner
//   * i2c_target_adt7475  0x2e ADT7475-compatible register target
//   * adt7475_fan_ctrl    PWM, tach and failsafe controller
//   * pl_i2c_fan_top      integration wrapper used by the top level
//
// The ADC sampler is instantiated once, in ae350_linux_demo.v, and
// feeds the ADT7475 temp1/2/3 registers through the wrapper. The external
// mux (0x70) semantics and the 0x71 commit-at-STOP rule are unchanged. The
// TMP75 target at 0x48 is not instantiated: the ADC is the single temperature
// source.
//
// One physical IOBUF per I2C pad is owned by the top level
// (pl_i2c_top_tap).  This file contains no pad buffers.

`default_nettype none

// ---------------------------------------------------------------------------
// Gowin ADC internal-temperature sampler (UG299 ADCULC, temperature
// mode).  This is the single temperature owner.
//
// The ADC hard macro has no CPU-visible register interface on GW5AST-138.
// This sampler owns the whole acquisition path:
//   * free-running request tick every TICK_CYCLES (1,250,000 cycles = 125 ms
//     at the 10 MHz PERIPH_CLK, i.e. 8 Hz),
//   * one adcreqi request, held for at least 16 PERIPH_CLK cycles so the
//     2.5 MHz internal OSC domain cannot miss the edge (100 ns is shorter
//     than one OSC period), then released,
//   * adcrdy is synchronised (2 FF) and adcvalue is captured on the
//     synchronised completion edge; a bounded 2 ms timeout keeps the last
//     value and raises a sticky internal error instead of waiting forever,
//   * a sliding 4-tap boxcar filter on the signed 14-bit adcvalue
//     (0.25 degC/LSB), with rounding: (sum + 2) >>> 2.  The first valid
//     output appears after four conversions; afterwards the filtered value
//     updates every 125 ms.  Filter latency for a step is 3 x 125 ms =
//     375 ms.
//
// ADCVALUE is signed two's-complement, data/4 = degC (UG299 2.3.1), i.e.
// 0.25 degC/LSB.  The ADC runs in temperature mode, so VSENCTL is unused;
// fscal/offset use the UG299 temperature defaults (730 / -1180).  Clock
// select is the internal 2.5 MHz OSC; no package pin is used.
// ---------------------------------------------------------------------------
module pl_gowin_adc_temp #(
    parameter integer TICK_CYCLES    = 1_250_000,
    parameter integer TIMEOUT_CYCLES = 20_000
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        shutdown_i,
    input  wire        one_shot_i,
    output reg         adcreqi_o,
    output reg signed [13:0] temp_o,
    output wire        temp_valid_o,
    output reg         adc_error_o
);

    reg temp_valid_o_r;

    wire        adcrdy_i;
    wire [13:0] adcvalue_i;

    // Four-stage LUT1 identity delay on the ADC valid launch. The
    // stages are combinational sub-cycle delays: every sampled PERIPH_CLK
    // edge sees the same settled value.
    wire temp_valid_o_h1, temp_valid_o_h2, temp_valid_o_h3, temp_valid_o_h4;
    LUT1 #(.INIT(2'h2)) temp_valid_o_0 (.F(temp_valid_o_h1), .I0(temp_valid_o_r));
    LUT1 #(.INIT(2'h2)) temp_valid_o_1 (.F(temp_valid_o_h2), .I0(temp_valid_o_h1));
    LUT1 #(.INIT(2'h2)) temp_valid_o_2 (.F(temp_valid_o_h3), .I0(temp_valid_o_h2));
    LUT1 #(.INIT(2'h2)) temp_valid_o_3 (.F(temp_valid_o_h4), .I0(temp_valid_o_h3));
    assign temp_valid_o = temp_valid_o_h4;

    // UG299 Table 4-8 temperature defaults: OSC 2.5 MHz, /1, Sample Rate
    // 128 (encoded as 5 -> 128), Sample Count 1024 (encoded as 4), fscal
    // 730, offset -1180.  ADC_MODE=0 selects temperature mode.
    ADCULC #(
        .DYN_BKEN          ("FALSE"),
        .BUF_VCC_EN        (1'b0),
        .BUF_VCCM_EN       (1'b0),
        .BUF_MIPI_M0_EN    (3'b000),
        .BUF_MIPI_M1_EN    (3'b000),
        .BUF_SERDES_Q0_EN  (3'b000),
        .BUF_BK6_EN        (6'b000000),
        .BUF_BK7_EN        (6'b000000),
        .CLK_SEL           (1'b0),
        .PIOCLK_SEL        (1'b0),
        .VSEN_CTL          (3'b000),
        .VSEN_CTL_SEL      (1'b0),
        .ADC_MODE          (1'b0),
        .DIV_CTL           (2'd0),
        .SAMPLE_CNT_SEL    (3'd4),
        .RATE_CHANGE_CTRL  (3'd5)
    ) u_adc (
        .ADCINBK6A    (1'b0),
        .ADCINBK6B    (1'b0),
        .ADCINBK7A    (1'b0),
        .ADCINBK7B    (1'b0),
        .VSENCTL      (3'b000),
        .FSCAL_VALUE  (10'd730),
        .OFFSET_VALUE (12'shB64),
        .ADCEN        (1'b1),
        .CLK          (clk),
        .DRSTN        (rst_n),
        .ADCREQI      (adcreqi_o),
        .ADCRDY       (adcrdy_i),
        .ADCVALUE     (adcvalue_i)
    );

    // ------------------------------------------------------------------
    // Completion synchroniser.  adcvalue is captured only on the
    // synchronised rising edge; it is stable for a full 125 ms period, so
    // the capture is a safe quasi-static multi-bit transfer.
    // ------------------------------------------------------------------
    // Identity stage on adcrdy_ff[1]; every read site of the bit uses the
    // staged net.
    wire adcrdy_ff1_h;
    reg [2:0] adcrdy_ff;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            adcrdy_ff <= 3'b000;
        else
            adcrdy_ff <= {adc_adcrdy_ff_1_h2, adc_adcrdy_ff_0_h2, adcrdy_i};
    end
    LUT1 #(.INIT(2'h2)) adc_adcrdy1_h (.F(adcrdy_ff1_h), .I0(adcrdy_ff[1]));
    wire adcrdy_rise = adc_adcrdy_ff_1_h2 & ~adc_adcrdy_ff_2_h2;

    // ------------------------------------------------------------------
    // Free-running 8 Hz request tick and bounded completion wait.
    // ------------------------------------------------------------------
    localparam [1:0] S_IDLE = 2'd0,
                     S_REQ  = 2'd1,
                     S_DONE = 2'd2;

    reg [1:0]  state;
    reg [31:0] tick_cnt;
    reg [31:0] wait_cnt;
    reg [4:0]  hold_cnt;
    reg [3:0]  done_cnt;
    reg [1:0]  fill_cnt;

    reg signed [13:0] s0, s1, s2;
    // Identity stages on state[1], tick_cnt[5]/[10], wait_cnt[16]/[20],
    // s0[0]/[1], fill_cnt[0]. One LUT1 per bit; every read site of the
    // staged bit in this module uses the staged net.
    wire state_0_h;
    LUT1 #(.INIT(2'h2)) adc_state0_h (.F(state_0_h), .I0(state[0]));
    wire tick_cnt_20_h;
    LUT1 #(.INIT(2'h2)) adc_tick20_h (.F(tick_cnt_20_h), .I0(tick_cnt[20]));
    wire s1_11_h;
    LUT1 #(.INIT(2'h2)) adc_s1_11_h (.F(s1_11_h), .I0(s1[11]));
    wire state_1_h;
    LUT1 #(.INIT(2'h2)) adc_state1_h (.F(state_1_h), .I0(state[1]));
    wire tick_cnt_5_h;
    LUT1 #(.INIT(2'h2)) adc_tick5_h (.F(tick_cnt_5_h), .I0(tick_cnt[5]));
    wire tick_cnt_10_h;
    LUT1 #(.INIT(2'h2)) adc_tick10_h (.F(tick_cnt_10_h), .I0(tick_cnt[10]));
    wire wait_cnt_16_h;
    LUT1 #(.INIT(2'h2)) adc_wait16_h (.F(wait_cnt_16_h), .I0(wait_cnt[16]));
    wire wait_cnt_20_h;
    LUT1 #(.INIT(2'h2)) adc_wait20_h (.F(wait_cnt_20_h), .I0(wait_cnt[20]));
    wire s0_0_h;
    LUT1 #(.INIT(2'h2)) adc_s0_0_h (.F(s0_0_h), .I0(s0[0]));
    wire s0_1_h;
    LUT1 #(.INIT(2'h2)) adc_s0_1_h (.F(s0_1_h), .I0(s0[1]));
    wire fill_cnt_0_h;
    LUT1 #(.INIT(2'h2)) adc_fill0_h (.F(fill_cnt_0_h), .I0(fill_cnt[0]));
    wire adc_s2_13_h;
    LUT1 #(.INIT(2'h2)) s2_13_0_3 (.F(adc_s2_13_h), .I0(s2[13]));
    wire adc_s2_13_h1;
    LUT1 #(.INIT(2'h2)) s2_13_1_3 (.F(adc_s2_13_h1), .I0(adc_s2_13_h));
    wire adc_s2_13_h2;
    LUT1 #(.INIT(2'h2)) s2_13_2_3 (.F(adc_s2_13_h2), .I0(adc_s2_13_h1));
    wire adc_s2_12_h;
    LUT1 #(.INIT(2'h2)) s2_12_0_3 (.F(adc_s2_12_h), .I0(s2[12]));
    wire adc_s2_12_h1;
    LUT1 #(.INIT(2'h2)) s2_12_1_3 (.F(adc_s2_12_h1), .I0(adc_s2_12_h));
    wire adc_s2_12_h2;
    LUT1 #(.INIT(2'h2)) s2_12_2_3 (.F(adc_s2_12_h2), .I0(adc_s2_12_h1));
    wire adc_s2_11_h;
    LUT1 #(.INIT(2'h2)) s2_11_0_3 (.F(adc_s2_11_h), .I0(s2[11]));
    wire adc_s2_11_h1;
    LUT1 #(.INIT(2'h2)) s2_11_1_3 (.F(adc_s2_11_h1), .I0(adc_s2_11_h));
    wire adc_s2_11_h2;
    LUT1 #(.INIT(2'h2)) s2_11_2_3 (.F(adc_s2_11_h2), .I0(adc_s2_11_h1));
    wire adc_s2_10_h;
    LUT1 #(.INIT(2'h2)) s2_10_0_3 (.F(adc_s2_10_h), .I0(s2[10]));
    wire adc_s2_10_h1;
    LUT1 #(.INIT(2'h2)) s2_10_1_3 (.F(adc_s2_10_h1), .I0(adc_s2_10_h));
    wire adc_s2_10_h2;
    LUT1 #(.INIT(2'h2)) s2_10_2_3 (.F(adc_s2_10_h2), .I0(adc_s2_10_h1));
    wire adc_s2_9_h;
    LUT1 #(.INIT(2'h2)) s2_9_0_3 (.F(adc_s2_9_h), .I0(s2[9]));
    wire adc_s2_9_h1;
    LUT1 #(.INIT(2'h2)) s2_9_1_3 (.F(adc_s2_9_h1), .I0(adc_s2_9_h));
    wire adc_s2_9_h2;
    LUT1 #(.INIT(2'h2)) s2_9_2_3 (.F(adc_s2_9_h2), .I0(adc_s2_9_h1));
    wire adc_s2_8_h;
    LUT1 #(.INIT(2'h2)) s2_8_0_3 (.F(adc_s2_8_h), .I0(s2[8]));
    wire adc_s2_8_h1;
    LUT1 #(.INIT(2'h2)) s2_8_1_3 (.F(adc_s2_8_h1), .I0(adc_s2_8_h));
    wire adc_s2_8_h2;
    LUT1 #(.INIT(2'h2)) s2_8_2_3 (.F(adc_s2_8_h2), .I0(adc_s2_8_h1));
    wire adc_s2_7_h;
    LUT1 #(.INIT(2'h2)) s2_7_0_3 (.F(adc_s2_7_h), .I0(s2[7]));
    wire adc_s2_7_h1;
    LUT1 #(.INIT(2'h2)) s2_7_1_3 (.F(adc_s2_7_h1), .I0(adc_s2_7_h));
    wire adc_s2_7_h2;
    LUT1 #(.INIT(2'h2)) s2_7_2_3 (.F(adc_s2_7_h2), .I0(adc_s2_7_h1));
    wire adc_s2_6_h;
    LUT1 #(.INIT(2'h2)) s2_6_0_3 (.F(adc_s2_6_h), .I0(s2[6]));
    wire adc_s2_6_h1;
    LUT1 #(.INIT(2'h2)) s2_6_1_3 (.F(adc_s2_6_h1), .I0(adc_s2_6_h));
    wire adc_s2_6_h2;
    LUT1 #(.INIT(2'h2)) s2_6_2_3 (.F(adc_s2_6_h2), .I0(adc_s2_6_h1));
    wire adc_s2_5_h;
    LUT1 #(.INIT(2'h2)) s2_5_0_3 (.F(adc_s2_5_h), .I0(s2[5]));
    wire adc_s2_5_h1;
    LUT1 #(.INIT(2'h2)) s2_5_1_3 (.F(adc_s2_5_h1), .I0(adc_s2_5_h));
    wire adc_s2_5_h2;
    LUT1 #(.INIT(2'h2)) s2_5_2_3 (.F(adc_s2_5_h2), .I0(adc_s2_5_h1));
    wire adc_s2_4_h;
    LUT1 #(.INIT(2'h2)) s2_4_0_3 (.F(adc_s2_4_h), .I0(s2[4]));
    wire adc_s2_4_h1;
    LUT1 #(.INIT(2'h2)) s2_4_1_3 (.F(adc_s2_4_h1), .I0(adc_s2_4_h));
    wire adc_s2_4_h2;
    LUT1 #(.INIT(2'h2)) s2_4_2_3 (.F(adc_s2_4_h2), .I0(adc_s2_4_h1));
    wire adc_s2_3_h;
    LUT1 #(.INIT(2'h2)) s2_3_0_3 (.F(adc_s2_3_h), .I0(s2[3]));
    wire adc_s2_3_h1;
    LUT1 #(.INIT(2'h2)) s2_3_1_3 (.F(adc_s2_3_h1), .I0(adc_s2_3_h));
    wire adc_s2_3_h2;
    LUT1 #(.INIT(2'h2)) s2_3_2_3 (.F(adc_s2_3_h2), .I0(adc_s2_3_h1));
    wire adc_s2_2_h;
    LUT1 #(.INIT(2'h2)) s2_2_0_3 (.F(adc_s2_2_h), .I0(s2[2]));
    wire adc_s2_2_h1;
    LUT1 #(.INIT(2'h2)) s2_2_1_3 (.F(adc_s2_2_h1), .I0(adc_s2_2_h));
    wire adc_s2_2_h2;
    LUT1 #(.INIT(2'h2)) s2_2_2_3 (.F(adc_s2_2_h2), .I0(adc_s2_2_h1));
    wire adc_s2_1_h;
    LUT1 #(.INIT(2'h2)) s2_1_0_3 (.F(adc_s2_1_h), .I0(s2[1]));
    wire adc_s2_1_h1;
    LUT1 #(.INIT(2'h2)) s2_1_1_3 (.F(adc_s2_1_h1), .I0(adc_s2_1_h));
    wire adc_s2_1_h2;
    LUT1 #(.INIT(2'h2)) s2_1_2_3 (.F(adc_s2_1_h2), .I0(adc_s2_1_h1));
    wire adc_s2_0_h;
    LUT1 #(.INIT(2'h2)) s2_0_0_3 (.F(adc_s2_0_h), .I0(s2[0]));
    wire adc_s2_0_h1;
    LUT1 #(.INIT(2'h2)) s2_0_1_3 (.F(adc_s2_0_h1), .I0(adc_s2_0_h));
    wire adc_s2_0_h2;
    LUT1 #(.INIT(2'h2)) s2_0_2_3 (.F(adc_s2_0_h2), .I0(adc_s2_0_h1));
    wire adc_s1_13_h;
    LUT1 #(.INIT(2'h2)) s1_13_0_3 (.F(adc_s1_13_h), .I0(s1[13]));
    wire adc_s1_13_h1;
    LUT1 #(.INIT(2'h2)) s1_13_1_3 (.F(adc_s1_13_h1), .I0(adc_s1_13_h));
    wire adc_s1_13_h2;
    LUT1 #(.INIT(2'h2)) s1_13_2_3 (.F(adc_s1_13_h2), .I0(adc_s1_13_h1));
    wire adc_s1_12_h;
    LUT1 #(.INIT(2'h2)) s1_12_0_3 (.F(adc_s1_12_h), .I0(s1[12]));
    wire adc_s1_12_h1;
    LUT1 #(.INIT(2'h2)) s1_12_1_3 (.F(adc_s1_12_h1), .I0(adc_s1_12_h));
    wire adc_s1_12_h2;
    LUT1 #(.INIT(2'h2)) s1_12_2_3 (.F(adc_s1_12_h2), .I0(adc_s1_12_h1));
    wire adc_s1_11_h_e;
    LUT1 #(.INIT(2'h2)) s1_11_1_3 (.F(adc_s1_11_h_e), .I0(s1_11_h));
    wire adc_s1_11_h2;
    LUT1 #(.INIT(2'h2)) s1_11_2_3 (.F(adc_s1_11_h2), .I0(adc_s1_11_h_e));
    wire adc_s1_10_h;
    LUT1 #(.INIT(2'h2)) s1_10_0_3 (.F(adc_s1_10_h), .I0(s1[10]));
    wire adc_s1_10_h1;
    LUT1 #(.INIT(2'h2)) s1_10_1_3 (.F(adc_s1_10_h1), .I0(adc_s1_10_h));
    wire adc_s1_10_h2;
    LUT1 #(.INIT(2'h2)) s1_10_2_3 (.F(adc_s1_10_h2), .I0(adc_s1_10_h1));
    wire adc_s1_9_h;
    LUT1 #(.INIT(2'h2)) s1_9_0_3 (.F(adc_s1_9_h), .I0(s1[9]));
    wire adc_s1_9_h1;
    LUT1 #(.INIT(2'h2)) s1_9_1_3 (.F(adc_s1_9_h1), .I0(adc_s1_9_h));
    wire adc_s1_9_h2;
    LUT1 #(.INIT(2'h2)) s1_9_2_3 (.F(adc_s1_9_h2), .I0(adc_s1_9_h1));
    wire adc_s1_8_h;
    LUT1 #(.INIT(2'h2)) s1_8_0_3 (.F(adc_s1_8_h), .I0(s1[8]));
    wire adc_s1_8_h1;
    LUT1 #(.INIT(2'h2)) s1_8_1_3 (.F(adc_s1_8_h1), .I0(adc_s1_8_h));
    wire adc_s1_8_h2;
    LUT1 #(.INIT(2'h2)) s1_8_2_3 (.F(adc_s1_8_h2), .I0(adc_s1_8_h1));
    wire adc_s1_7_h;
    LUT1 #(.INIT(2'h2)) s1_7_0_3 (.F(adc_s1_7_h), .I0(s1[7]));
    wire adc_s1_7_h1;
    LUT1 #(.INIT(2'h2)) s1_7_1_3 (.F(adc_s1_7_h1), .I0(adc_s1_7_h));
    wire adc_s1_7_h2;
    LUT1 #(.INIT(2'h2)) s1_7_2_3 (.F(adc_s1_7_h2), .I0(adc_s1_7_h1));
    wire adc_s1_6_h;
    LUT1 #(.INIT(2'h2)) s1_6_0_3 (.F(adc_s1_6_h), .I0(s1[6]));
    wire adc_s1_6_h1;
    LUT1 #(.INIT(2'h2)) s1_6_1_3 (.F(adc_s1_6_h1), .I0(adc_s1_6_h));
    wire adc_s1_6_h2;
    LUT1 #(.INIT(2'h2)) s1_6_2_3 (.F(adc_s1_6_h2), .I0(adc_s1_6_h1));
    wire adc_s1_5_h;
    LUT1 #(.INIT(2'h2)) s1_5_0_3 (.F(adc_s1_5_h), .I0(s1[5]));
    wire adc_s1_5_h1;
    LUT1 #(.INIT(2'h2)) s1_5_1_3 (.F(adc_s1_5_h1), .I0(adc_s1_5_h));
    wire adc_s1_5_h2;
    LUT1 #(.INIT(2'h2)) s1_5_2_3 (.F(adc_s1_5_h2), .I0(adc_s1_5_h1));
    wire adc_s1_4_h;
    LUT1 #(.INIT(2'h2)) s1_4_0_3 (.F(adc_s1_4_h), .I0(s1[4]));
    wire adc_s1_4_h1;
    LUT1 #(.INIT(2'h2)) s1_4_1_3 (.F(adc_s1_4_h1), .I0(adc_s1_4_h));
    wire adc_s1_4_h2;
    LUT1 #(.INIT(2'h2)) s1_4_2_3 (.F(adc_s1_4_h2), .I0(adc_s1_4_h1));
    wire adc_s1_3_h;
    LUT1 #(.INIT(2'h2)) s1_3_0_3 (.F(adc_s1_3_h), .I0(s1[3]));
    wire adc_s1_3_h1;
    LUT1 #(.INIT(2'h2)) s1_3_1_3 (.F(adc_s1_3_h1), .I0(adc_s1_3_h));
    wire adc_s1_3_h2;
    LUT1 #(.INIT(2'h2)) s1_3_2_3 (.F(adc_s1_3_h2), .I0(adc_s1_3_h1));
    wire adc_s1_2_h;
    LUT1 #(.INIT(2'h2)) s1_2_0_3 (.F(adc_s1_2_h), .I0(s1[2]));
    wire adc_s1_2_h1;
    LUT1 #(.INIT(2'h2)) s1_2_1_3 (.F(adc_s1_2_h1), .I0(adc_s1_2_h));
    wire adc_s1_2_h2;
    LUT1 #(.INIT(2'h2)) s1_2_2_3 (.F(adc_s1_2_h2), .I0(adc_s1_2_h1));
    wire adc_s1_1_h;
    LUT1 #(.INIT(2'h2)) s1_1_0_3 (.F(adc_s1_1_h), .I0(s1[1]));
    wire adc_s1_1_h1;
    LUT1 #(.INIT(2'h2)) s1_1_1_3 (.F(adc_s1_1_h1), .I0(adc_s1_1_h));
    wire adc_s1_1_h2;
    LUT1 #(.INIT(2'h2)) s1_1_2_3 (.F(adc_s1_1_h2), .I0(adc_s1_1_h1));
    wire adc_s1_0_h;
    LUT1 #(.INIT(2'h2)) s1_0_0_3 (.F(adc_s1_0_h), .I0(s1[0]));
    wire adc_s1_0_h1;
    LUT1 #(.INIT(2'h2)) s1_0_1_3 (.F(adc_s1_0_h1), .I0(adc_s1_0_h));
    wire adc_s1_0_h2;
    LUT1 #(.INIT(2'h2)) s1_0_2_3 (.F(adc_s1_0_h2), .I0(adc_s1_0_h1));
    wire adc_s0_13_h;
    LUT1 #(.INIT(2'h2)) s0_13_0_3 (.F(adc_s0_13_h), .I0(s0[13]));
    wire adc_s0_13_h1;
    LUT1 #(.INIT(2'h2)) s0_13_1_3 (.F(adc_s0_13_h1), .I0(adc_s0_13_h));
    wire adc_s0_13_h2;
    LUT1 #(.INIT(2'h2)) s0_13_2_3 (.F(adc_s0_13_h2), .I0(adc_s0_13_h1));
    wire adc_s0_12_h;
    LUT1 #(.INIT(2'h2)) s0_12_0_3 (.F(adc_s0_12_h), .I0(s0[12]));
    wire adc_s0_12_h1;
    LUT1 #(.INIT(2'h2)) s0_12_1_3 (.F(adc_s0_12_h1), .I0(adc_s0_12_h));
    wire adc_s0_12_h2;
    LUT1 #(.INIT(2'h2)) s0_12_2_3 (.F(adc_s0_12_h2), .I0(adc_s0_12_h1));
    wire adc_s0_11_h;
    LUT1 #(.INIT(2'h2)) s0_11_0_3 (.F(adc_s0_11_h), .I0(s0[11]));
    wire adc_s0_11_h1;
    LUT1 #(.INIT(2'h2)) s0_11_1_3 (.F(adc_s0_11_h1), .I0(adc_s0_11_h));
    wire adc_s0_11_h2;
    LUT1 #(.INIT(2'h2)) s0_11_2_3 (.F(adc_s0_11_h2), .I0(adc_s0_11_h1));
    wire adc_s0_10_h;
    LUT1 #(.INIT(2'h2)) s0_10_0_3 (.F(adc_s0_10_h), .I0(s0[10]));
    wire adc_s0_10_h1;
    LUT1 #(.INIT(2'h2)) s0_10_1_3 (.F(adc_s0_10_h1), .I0(adc_s0_10_h));
    wire adc_s0_10_h2;
    LUT1 #(.INIT(2'h2)) s0_10_2_3 (.F(adc_s0_10_h2), .I0(adc_s0_10_h1));
    wire adc_s0_9_h;
    LUT1 #(.INIT(2'h2)) s0_9_0_3 (.F(adc_s0_9_h), .I0(s0[9]));
    wire adc_s0_9_h1;
    LUT1 #(.INIT(2'h2)) s0_9_1_3 (.F(adc_s0_9_h1), .I0(adc_s0_9_h));
    wire adc_s0_9_h2;
    LUT1 #(.INIT(2'h2)) s0_9_2_3 (.F(adc_s0_9_h2), .I0(adc_s0_9_h1));
    wire adc_s0_8_h;
    LUT1 #(.INIT(2'h2)) s0_8_0_3 (.F(adc_s0_8_h), .I0(s0[8]));
    wire adc_s0_8_h1;
    LUT1 #(.INIT(2'h2)) s0_8_1_3 (.F(adc_s0_8_h1), .I0(adc_s0_8_h));
    wire adc_s0_8_h2;
    LUT1 #(.INIT(2'h2)) s0_8_2_3 (.F(adc_s0_8_h2), .I0(adc_s0_8_h1));
    wire adc_s0_7_h;
    LUT1 #(.INIT(2'h2)) s0_7_0_3 (.F(adc_s0_7_h), .I0(s0[7]));
    wire adc_s0_7_h1;
    LUT1 #(.INIT(2'h2)) s0_7_1_3 (.F(adc_s0_7_h1), .I0(adc_s0_7_h));
    wire adc_s0_7_h2;
    LUT1 #(.INIT(2'h2)) s0_7_2_3 (.F(adc_s0_7_h2), .I0(adc_s0_7_h1));
    wire adc_s0_6_h;
    LUT1 #(.INIT(2'h2)) s0_6_0_3 (.F(adc_s0_6_h), .I0(s0[6]));
    wire adc_s0_6_h1;
    LUT1 #(.INIT(2'h2)) s0_6_1_3 (.F(adc_s0_6_h1), .I0(adc_s0_6_h));
    wire adc_s0_6_h2;
    LUT1 #(.INIT(2'h2)) s0_6_2_3 (.F(adc_s0_6_h2), .I0(adc_s0_6_h1));
    wire adc_s0_5_h;
    LUT1 #(.INIT(2'h2)) s0_5_0_3 (.F(adc_s0_5_h), .I0(s0[5]));
    wire adc_s0_5_h1;
    LUT1 #(.INIT(2'h2)) s0_5_1_3 (.F(adc_s0_5_h1), .I0(adc_s0_5_h));
    wire adc_s0_5_h2;
    LUT1 #(.INIT(2'h2)) s0_5_2_3 (.F(adc_s0_5_h2), .I0(adc_s0_5_h1));
    wire adc_s0_4_h;
    LUT1 #(.INIT(2'h2)) s0_4_0_3 (.F(adc_s0_4_h), .I0(s0[4]));
    wire adc_s0_4_h1;
    LUT1 #(.INIT(2'h2)) s0_4_1_3 (.F(adc_s0_4_h1), .I0(adc_s0_4_h));
    wire adc_s0_4_h2;
    LUT1 #(.INIT(2'h2)) s0_4_2_3 (.F(adc_s0_4_h2), .I0(adc_s0_4_h1));
    wire adc_s0_3_h;
    LUT1 #(.INIT(2'h2)) s0_3_0_3 (.F(adc_s0_3_h), .I0(s0[3]));
    wire adc_s0_3_h1;
    LUT1 #(.INIT(2'h2)) s0_3_1_3 (.F(adc_s0_3_h1), .I0(adc_s0_3_h));
    wire adc_s0_3_h2;
    LUT1 #(.INIT(2'h2)) s0_3_2_3 (.F(adc_s0_3_h2), .I0(adc_s0_3_h1));
    wire adc_s0_2_h;
    LUT1 #(.INIT(2'h2)) s0_2_0_3 (.F(adc_s0_2_h), .I0(s0[2]));
    wire adc_s0_2_h1;
    LUT1 #(.INIT(2'h2)) s0_2_1_3 (.F(adc_s0_2_h1), .I0(adc_s0_2_h));
    wire adc_s0_2_h2;
    LUT1 #(.INIT(2'h2)) s0_2_2_3 (.F(adc_s0_2_h2), .I0(adc_s0_2_h1));
    wire adc_s0_1_h_e;
    LUT1 #(.INIT(2'h2)) s0_1_1_3 (.F(adc_s0_1_h_e), .I0(s0_1_h));
    wire adc_s0_1_h2;
    LUT1 #(.INIT(2'h2)) s0_1_2_3 (.F(adc_s0_1_h2), .I0(adc_s0_1_h_e));
    wire adc_s0_0_h_e;
    LUT1 #(.INIT(2'h2)) s0_0_1_3 (.F(adc_s0_0_h_e), .I0(s0_0_h));
    wire adc_s0_0_h2;
    LUT1 #(.INIT(2'h2)) s0_0_2_3 (.F(adc_s0_0_h2), .I0(adc_s0_0_h_e));
    wire adc_adcrdy_ff_2_h;
    LUT1 #(.INIT(2'h2)) adcrdy_ff_2_0_3 (.F(adc_adcrdy_ff_2_h), .I0(adcrdy_ff[2]));
    wire adc_adcrdy_ff_2_h1;
    LUT1 #(.INIT(2'h2)) adcrdy_ff_2_1_3 (.F(adc_adcrdy_ff_2_h1), .I0(adc_adcrdy_ff_2_h));
    wire adc_adcrdy_ff_2_h2;
    LUT1 #(.INIT(2'h2)) adcrdy_ff_2_2_3 (.F(adc_adcrdy_ff_2_h2), .I0(adc_adcrdy_ff_2_h1));
    wire adc_adcrdy_ff_1_h;
    LUT1 #(.INIT(2'h2)) adcrdy_ff_1_1_3 (.F(adc_adcrdy_ff_1_h), .I0(adcrdy_ff1_h));
    wire adc_adcrdy_ff_1_h2;
    LUT1 #(.INIT(2'h2)) adcrdy_ff_1_2_3 (.F(adc_adcrdy_ff_1_h2), .I0(adc_adcrdy_ff_1_h));
    wire adc_adcrdy_ff_0_h;
    LUT1 #(.INIT(2'h2)) adcrdy_ff_0_0_3 (.F(adc_adcrdy_ff_0_h), .I0(adcrdy_ff[0]));
    wire adc_adcrdy_ff_0_h1;
    LUT1 #(.INIT(2'h2)) adcrdy_ff_0_1_3 (.F(adc_adcrdy_ff_0_h1), .I0(adc_adcrdy_ff_0_h));
    wire adc_adcrdy_ff_0_h2;
    LUT1 #(.INIT(2'h2)) adcrdy_ff_0_2_3 (.F(adc_adcrdy_ff_0_h2), .I0(adc_adcrdy_ff_0_h1));
    wire adc_fill_cnt_1_h;
    LUT1 #(.INIT(2'h2)) fill_cnt_1_0_3 (.F(adc_fill_cnt_1_h), .I0(fill_cnt[1]));
    wire adc_fill_cnt_1_h1;
    LUT1 #(.INIT(2'h2)) fill_cnt_1_1_3 (.F(adc_fill_cnt_1_h1), .I0(adc_fill_cnt_1_h));
    wire adc_fill_cnt_1_h2;
    LUT1 #(.INIT(2'h2)) fill_cnt_1_2_3 (.F(adc_fill_cnt_1_h2), .I0(adc_fill_cnt_1_h1));
    wire adc_fill_cnt_0_h;
    LUT1 #(.INIT(2'h2)) fill_cnt_0_1_3 (.F(adc_fill_cnt_0_h), .I0(fill_cnt_0_h));
    wire adc_fill_cnt_0_h2;
    LUT1 #(.INIT(2'h2)) fill_cnt_0_2_3 (.F(adc_fill_cnt_0_h2), .I0(adc_fill_cnt_0_h));
    wire adc_done_cnt_3_h;
    LUT1 #(.INIT(2'h2)) done_cnt_3_0_3 (.F(adc_done_cnt_3_h), .I0(done_cnt[3]));
    wire adc_done_cnt_3_h1;
    LUT1 #(.INIT(2'h2)) done_cnt_3_1_3 (.F(adc_done_cnt_3_h1), .I0(adc_done_cnt_3_h));
    wire adc_done_cnt_3_h2;
    LUT1 #(.INIT(2'h2)) done_cnt_3_2_3 (.F(adc_done_cnt_3_h2), .I0(adc_done_cnt_3_h1));
    wire adc_done_cnt_2_h;
    LUT1 #(.INIT(2'h2)) done_cnt_2_0_3 (.F(adc_done_cnt_2_h), .I0(done_cnt[2]));
    wire adc_done_cnt_2_h1;
    LUT1 #(.INIT(2'h2)) done_cnt_2_1_3 (.F(adc_done_cnt_2_h1), .I0(adc_done_cnt_2_h));
    wire adc_done_cnt_2_h2;
    LUT1 #(.INIT(2'h2)) done_cnt_2_2_3 (.F(adc_done_cnt_2_h2), .I0(adc_done_cnt_2_h1));
    wire adc_done_cnt_1_h;
    LUT1 #(.INIT(2'h2)) done_cnt_1_0_3 (.F(adc_done_cnt_1_h), .I0(done_cnt[1]));
    wire adc_done_cnt_1_h1;
    LUT1 #(.INIT(2'h2)) done_cnt_1_1_3 (.F(adc_done_cnt_1_h1), .I0(adc_done_cnt_1_h));
    wire adc_done_cnt_1_h2;
    LUT1 #(.INIT(2'h2)) done_cnt_1_2_3 (.F(adc_done_cnt_1_h2), .I0(adc_done_cnt_1_h1));
    wire adc_done_cnt_0_h;
    LUT1 #(.INIT(2'h2)) done_cnt_0_0_3 (.F(adc_done_cnt_0_h), .I0(done_cnt[0]));
    wire adc_done_cnt_0_h1;
    LUT1 #(.INIT(2'h2)) done_cnt_0_1_3 (.F(adc_done_cnt_0_h1), .I0(adc_done_cnt_0_h));
    wire adc_done_cnt_0_h2;
    LUT1 #(.INIT(2'h2)) done_cnt_0_2_3 (.F(adc_done_cnt_0_h2), .I0(adc_done_cnt_0_h1));
    wire adc_hold_cnt_4_h;
    LUT1 #(.INIT(2'h2)) hold_cnt_4_0_3 (.F(adc_hold_cnt_4_h), .I0(hold_cnt[4]));
    wire adc_hold_cnt_4_h1;
    LUT1 #(.INIT(2'h2)) hold_cnt_4_1_3 (.F(adc_hold_cnt_4_h1), .I0(adc_hold_cnt_4_h));
    wire adc_hold_cnt_4_h2;
    LUT1 #(.INIT(2'h2)) hold_cnt_4_2_3 (.F(adc_hold_cnt_4_h2), .I0(adc_hold_cnt_4_h1));
    wire adc_hold_cnt_3_h;
    LUT1 #(.INIT(2'h2)) hold_cnt_3_0_3 (.F(adc_hold_cnt_3_h), .I0(hold_cnt[3]));
    wire adc_hold_cnt_3_h1;
    LUT1 #(.INIT(2'h2)) hold_cnt_3_1_3 (.F(adc_hold_cnt_3_h1), .I0(adc_hold_cnt_3_h));
    wire adc_hold_cnt_3_h2;
    LUT1 #(.INIT(2'h2)) hold_cnt_3_2_3 (.F(adc_hold_cnt_3_h2), .I0(adc_hold_cnt_3_h1));
    wire adc_hold_cnt_2_h;
    LUT1 #(.INIT(2'h2)) hold_cnt_2_0_3 (.F(adc_hold_cnt_2_h), .I0(hold_cnt[2]));
    wire adc_hold_cnt_2_h1;
    LUT1 #(.INIT(2'h2)) hold_cnt_2_1_3 (.F(adc_hold_cnt_2_h1), .I0(adc_hold_cnt_2_h));
    wire adc_hold_cnt_2_h2;
    LUT1 #(.INIT(2'h2)) hold_cnt_2_2_3 (.F(adc_hold_cnt_2_h2), .I0(adc_hold_cnt_2_h1));
    wire adc_hold_cnt_1_h;
    LUT1 #(.INIT(2'h2)) hold_cnt_1_0_3 (.F(adc_hold_cnt_1_h), .I0(hold_cnt[1]));
    wire adc_hold_cnt_1_h1;
    LUT1 #(.INIT(2'h2)) hold_cnt_1_1_3 (.F(adc_hold_cnt_1_h1), .I0(adc_hold_cnt_1_h));
    wire adc_hold_cnt_1_h2;
    LUT1 #(.INIT(2'h2)) hold_cnt_1_2_3 (.F(adc_hold_cnt_1_h2), .I0(adc_hold_cnt_1_h1));
    wire adc_hold_cnt_0_h;
    LUT1 #(.INIT(2'h2)) hold_cnt_0_0_3 (.F(adc_hold_cnt_0_h), .I0(hold_cnt[0]));
    wire adc_hold_cnt_0_h1;
    LUT1 #(.INIT(2'h2)) hold_cnt_0_1_3 (.F(adc_hold_cnt_0_h1), .I0(adc_hold_cnt_0_h));
    wire adc_hold_cnt_0_h2;
    LUT1 #(.INIT(2'h2)) hold_cnt_0_2_3 (.F(adc_hold_cnt_0_h2), .I0(adc_hold_cnt_0_h1));
    wire adc_wait_cnt_31_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_31_0_3 (.F(adc_wait_cnt_31_h), .I0(wait_cnt[31]));
    wire adc_wait_cnt_31_h1;
    LUT1 #(.INIT(2'h2)) wait_cnt_31_1_3 (.F(adc_wait_cnt_31_h1), .I0(adc_wait_cnt_31_h));
    wire adc_wait_cnt_31_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_31_2_3 (.F(adc_wait_cnt_31_h2), .I0(adc_wait_cnt_31_h1));
    wire adc_wait_cnt_30_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_30_0_3 (.F(adc_wait_cnt_30_h), .I0(wait_cnt[30]));
    wire adc_wait_cnt_30_h1;
    LUT1 #(.INIT(2'h2)) wait_cnt_30_1_3 (.F(adc_wait_cnt_30_h1), .I0(adc_wait_cnt_30_h));
    wire adc_wait_cnt_30_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_30_2_3 (.F(adc_wait_cnt_30_h2), .I0(adc_wait_cnt_30_h1));
    wire adc_wait_cnt_29_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_29_0_3 (.F(adc_wait_cnt_29_h), .I0(wait_cnt[29]));
    wire adc_wait_cnt_29_h1;
    LUT1 #(.INIT(2'h2)) wait_cnt_29_1_3 (.F(adc_wait_cnt_29_h1), .I0(adc_wait_cnt_29_h));
    wire adc_wait_cnt_29_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_29_2_3 (.F(adc_wait_cnt_29_h2), .I0(adc_wait_cnt_29_h1));
    wire adc_wait_cnt_28_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_28_0_3 (.F(adc_wait_cnt_28_h), .I0(wait_cnt[28]));
    wire adc_wait_cnt_28_h1;
    LUT1 #(.INIT(2'h2)) wait_cnt_28_1_3 (.F(adc_wait_cnt_28_h1), .I0(adc_wait_cnt_28_h));
    wire adc_wait_cnt_28_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_28_2_3 (.F(adc_wait_cnt_28_h2), .I0(adc_wait_cnt_28_h1));
    wire adc_wait_cnt_27_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_27_0_3 (.F(adc_wait_cnt_27_h), .I0(wait_cnt[27]));
    wire adc_wait_cnt_27_h1;
    LUT1 #(.INIT(2'h2)) wait_cnt_27_1_3 (.F(adc_wait_cnt_27_h1), .I0(adc_wait_cnt_27_h));
    wire adc_wait_cnt_27_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_27_2_3 (.F(adc_wait_cnt_27_h2), .I0(adc_wait_cnt_27_h1));
    wire adc_wait_cnt_26_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_26_0_3 (.F(adc_wait_cnt_26_h), .I0(wait_cnt[26]));
    wire adc_wait_cnt_26_h1;
    LUT1 #(.INIT(2'h2)) wait_cnt_26_1_3 (.F(adc_wait_cnt_26_h1), .I0(adc_wait_cnt_26_h));
    wire adc_wait_cnt_26_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_26_2_3 (.F(adc_wait_cnt_26_h2), .I0(adc_wait_cnt_26_h1));
    wire adc_wait_cnt_25_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_25_0_3 (.F(adc_wait_cnt_25_h), .I0(wait_cnt[25]));
    wire adc_wait_cnt_25_h1;
    LUT1 #(.INIT(2'h2)) wait_cnt_25_1_3 (.F(adc_wait_cnt_25_h1), .I0(adc_wait_cnt_25_h));
    wire adc_wait_cnt_25_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_25_2_3 (.F(adc_wait_cnt_25_h2), .I0(adc_wait_cnt_25_h1));
    wire adc_wait_cnt_24_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_24_0_3 (.F(adc_wait_cnt_24_h), .I0(wait_cnt[24]));
    wire adc_wait_cnt_24_h1;
    LUT1 #(.INIT(2'h2)) wait_cnt_24_1_3 (.F(adc_wait_cnt_24_h1), .I0(adc_wait_cnt_24_h));
    wire adc_wait_cnt_24_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_24_2_3 (.F(adc_wait_cnt_24_h2), .I0(adc_wait_cnt_24_h1));
    wire adc_wait_cnt_23_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_23_0_3 (.F(adc_wait_cnt_23_h), .I0(wait_cnt[23]));
    wire adc_wait_cnt_23_h1;
    LUT1 #(.INIT(2'h2)) wait_cnt_23_1_3 (.F(adc_wait_cnt_23_h1), .I0(adc_wait_cnt_23_h));
    wire adc_wait_cnt_23_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_23_2_3 (.F(adc_wait_cnt_23_h2), .I0(adc_wait_cnt_23_h1));
    wire adc_wait_cnt_22_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_22_0_3 (.F(adc_wait_cnt_22_h), .I0(wait_cnt[22]));
    wire adc_wait_cnt_22_h1;
    LUT1 #(.INIT(2'h2)) wait_cnt_22_1_3 (.F(adc_wait_cnt_22_h1), .I0(adc_wait_cnt_22_h));
    wire adc_wait_cnt_22_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_22_2_3 (.F(adc_wait_cnt_22_h2), .I0(adc_wait_cnt_22_h1));
    wire adc_wait_cnt_21_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_21_0_3 (.F(adc_wait_cnt_21_h), .I0(wait_cnt[21]));
    wire adc_wait_cnt_21_h1;
    LUT1 #(.INIT(2'h2)) wait_cnt_21_1_3 (.F(adc_wait_cnt_21_h1), .I0(adc_wait_cnt_21_h));
    wire adc_wait_cnt_21_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_21_2_3 (.F(adc_wait_cnt_21_h2), .I0(adc_wait_cnt_21_h1));
    wire adc_wait_cnt_20_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_20_1_3 (.F(adc_wait_cnt_20_h), .I0(wait_cnt_20_h));
    wire adc_wait_cnt_20_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_20_2_3 (.F(adc_wait_cnt_20_h2), .I0(adc_wait_cnt_20_h));
    wire adc_wait_cnt_19_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_19_0_3 (.F(adc_wait_cnt_19_h), .I0(wait_cnt[19]));
    wire adc_wait_cnt_19_h1;
    LUT1 #(.INIT(2'h2)) wait_cnt_19_1_3 (.F(adc_wait_cnt_19_h1), .I0(adc_wait_cnt_19_h));
    wire adc_wait_cnt_19_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_19_2_3 (.F(adc_wait_cnt_19_h2), .I0(adc_wait_cnt_19_h1));
    wire adc_wait_cnt_18_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_18_0_3 (.F(adc_wait_cnt_18_h), .I0(wait_cnt[18]));
    wire adc_wait_cnt_18_h1;
    LUT1 #(.INIT(2'h2)) wait_cnt_18_1_3 (.F(adc_wait_cnt_18_h1), .I0(adc_wait_cnt_18_h));
    wire adc_wait_cnt_18_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_18_2_3 (.F(adc_wait_cnt_18_h2), .I0(adc_wait_cnt_18_h1));
    wire adc_wait_cnt_17_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_17_0_3 (.F(adc_wait_cnt_17_h), .I0(wait_cnt[17]));
    wire adc_wait_cnt_17_h1;
    LUT1 #(.INIT(2'h2)) wait_cnt_17_1_3 (.F(adc_wait_cnt_17_h1), .I0(adc_wait_cnt_17_h));
    wire adc_wait_cnt_17_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_17_2_3 (.F(adc_wait_cnt_17_h2), .I0(adc_wait_cnt_17_h1));
    wire adc_wait_cnt_16_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_16_1_3 (.F(adc_wait_cnt_16_h), .I0(wait_cnt_16_h));
    wire adc_wait_cnt_16_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_16_2_3 (.F(adc_wait_cnt_16_h2), .I0(adc_wait_cnt_16_h));
    wire adc_wait_cnt_15_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_15_0_3 (.F(adc_wait_cnt_15_h), .I0(wait_cnt[15]));
    wire adc_wait_cnt_15_h1;
    LUT1 #(.INIT(2'h2)) wait_cnt_15_1_3 (.F(adc_wait_cnt_15_h1), .I0(adc_wait_cnt_15_h));
    wire adc_wait_cnt_15_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_15_2_3 (.F(adc_wait_cnt_15_h2), .I0(adc_wait_cnt_15_h1));
    wire adc_wait_cnt_14_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_14_0_3 (.F(adc_wait_cnt_14_h), .I0(wait_cnt[14]));
    wire adc_wait_cnt_14_h1;
    LUT1 #(.INIT(2'h2)) wait_cnt_14_1_3 (.F(adc_wait_cnt_14_h1), .I0(adc_wait_cnt_14_h));
    wire adc_wait_cnt_14_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_14_2_3 (.F(adc_wait_cnt_14_h2), .I0(adc_wait_cnt_14_h1));
    wire adc_wait_cnt_13_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_13_0_3 (.F(adc_wait_cnt_13_h), .I0(wait_cnt[13]));
    wire adc_wait_cnt_13_h1;
    LUT1 #(.INIT(2'h2)) wait_cnt_13_1_3 (.F(adc_wait_cnt_13_h1), .I0(adc_wait_cnt_13_h));
    wire adc_wait_cnt_13_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_13_2_3 (.F(adc_wait_cnt_13_h2), .I0(adc_wait_cnt_13_h1));
    wire adc_wait_cnt_12_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_12_0_3 (.F(adc_wait_cnt_12_h), .I0(wait_cnt[12]));
    wire adc_wait_cnt_12_h1;
    LUT1 #(.INIT(2'h2)) wait_cnt_12_1_3 (.F(adc_wait_cnt_12_h1), .I0(adc_wait_cnt_12_h));
    wire adc_wait_cnt_12_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_12_2_3 (.F(adc_wait_cnt_12_h2), .I0(adc_wait_cnt_12_h1));
    wire adc_wait_cnt_11_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_11_0_3 (.F(adc_wait_cnt_11_h), .I0(wait_cnt[11]));
    wire adc_wait_cnt_11_h1;
    LUT1 #(.INIT(2'h2)) wait_cnt_11_1_3 (.F(adc_wait_cnt_11_h1), .I0(adc_wait_cnt_11_h));
    wire adc_wait_cnt_11_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_11_2_3 (.F(adc_wait_cnt_11_h2), .I0(adc_wait_cnt_11_h1));
    wire adc_wait_cnt_10_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_10_0_3 (.F(adc_wait_cnt_10_h), .I0(wait_cnt[10]));
    wire adc_wait_cnt_10_h1;
    LUT1 #(.INIT(2'h2)) wait_cnt_10_1_3 (.F(adc_wait_cnt_10_h1), .I0(adc_wait_cnt_10_h));
    wire adc_wait_cnt_10_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_10_2_3 (.F(adc_wait_cnt_10_h2), .I0(adc_wait_cnt_10_h1));
    wire adc_wait_cnt_9_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_9_0_3 (.F(adc_wait_cnt_9_h), .I0(wait_cnt[9]));
    wire adc_wait_cnt_9_h1;
    LUT1 #(.INIT(2'h2)) wait_cnt_9_1_3 (.F(adc_wait_cnt_9_h1), .I0(adc_wait_cnt_9_h));
    wire adc_wait_cnt_9_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_9_2_3 (.F(adc_wait_cnt_9_h2), .I0(adc_wait_cnt_9_h1));
    wire adc_wait_cnt_8_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_8_0_3 (.F(adc_wait_cnt_8_h), .I0(wait_cnt[8]));
    wire adc_wait_cnt_8_h1;
    LUT1 #(.INIT(2'h2)) wait_cnt_8_1_3 (.F(adc_wait_cnt_8_h1), .I0(adc_wait_cnt_8_h));
    wire adc_wait_cnt_8_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_8_2_3 (.F(adc_wait_cnt_8_h2), .I0(adc_wait_cnt_8_h1));
    wire adc_wait_cnt_7_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_7_0_3 (.F(adc_wait_cnt_7_h), .I0(wait_cnt[7]));
    wire adc_wait_cnt_7_h1;
    LUT1 #(.INIT(2'h2)) wait_cnt_7_1_3 (.F(adc_wait_cnt_7_h1), .I0(adc_wait_cnt_7_h));
    wire adc_wait_cnt_7_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_7_2_3 (.F(adc_wait_cnt_7_h2), .I0(adc_wait_cnt_7_h1));
    wire adc_wait_cnt_6_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_6_0_3 (.F(adc_wait_cnt_6_h), .I0(wait_cnt[6]));
    wire adc_wait_cnt_6_h1;
    LUT1 #(.INIT(2'h2)) wait_cnt_6_1_3 (.F(adc_wait_cnt_6_h1), .I0(adc_wait_cnt_6_h));
    wire adc_wait_cnt_6_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_6_2_3 (.F(adc_wait_cnt_6_h2), .I0(adc_wait_cnt_6_h1));
    wire adc_wait_cnt_5_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_5_0_3 (.F(adc_wait_cnt_5_h), .I0(wait_cnt[5]));
    wire adc_wait_cnt_5_h1;
    LUT1 #(.INIT(2'h2)) wait_cnt_5_1_3 (.F(adc_wait_cnt_5_h1), .I0(adc_wait_cnt_5_h));
    wire adc_wait_cnt_5_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_5_2_3 (.F(adc_wait_cnt_5_h2), .I0(adc_wait_cnt_5_h1));
    wire adc_wait_cnt_4_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_4_0_3 (.F(adc_wait_cnt_4_h), .I0(wait_cnt[4]));
    wire adc_wait_cnt_4_h1;
    LUT1 #(.INIT(2'h2)) wait_cnt_4_1_3 (.F(adc_wait_cnt_4_h1), .I0(adc_wait_cnt_4_h));
    wire adc_wait_cnt_4_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_4_2_3 (.F(adc_wait_cnt_4_h2), .I0(adc_wait_cnt_4_h1));
    wire adc_wait_cnt_3_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_3_0_3 (.F(adc_wait_cnt_3_h), .I0(wait_cnt[3]));
    wire adc_wait_cnt_3_h1;
    LUT1 #(.INIT(2'h2)) wait_cnt_3_1_3 (.F(adc_wait_cnt_3_h1), .I0(adc_wait_cnt_3_h));
    wire adc_wait_cnt_3_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_3_2_3 (.F(adc_wait_cnt_3_h2), .I0(adc_wait_cnt_3_h1));
    wire adc_wait_cnt_2_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_2_0_3 (.F(adc_wait_cnt_2_h), .I0(wait_cnt[2]));
    wire adc_wait_cnt_2_h1;
    LUT1 #(.INIT(2'h2)) wait_cnt_2_1_3 (.F(adc_wait_cnt_2_h1), .I0(adc_wait_cnt_2_h));
    wire adc_wait_cnt_2_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_2_2_3 (.F(adc_wait_cnt_2_h2), .I0(adc_wait_cnt_2_h1));
    wire adc_wait_cnt_1_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_1_0_3 (.F(adc_wait_cnt_1_h), .I0(wait_cnt[1]));
    wire adc_wait_cnt_1_h1;
    LUT1 #(.INIT(2'h2)) wait_cnt_1_1_3 (.F(adc_wait_cnt_1_h1), .I0(adc_wait_cnt_1_h));
    wire adc_wait_cnt_1_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_1_2_3 (.F(adc_wait_cnt_1_h2), .I0(adc_wait_cnt_1_h1));
    wire adc_wait_cnt_0_h;
    LUT1 #(.INIT(2'h2)) wait_cnt_0_0_3 (.F(adc_wait_cnt_0_h), .I0(wait_cnt[0]));
    wire adc_wait_cnt_0_h1;
    LUT1 #(.INIT(2'h2)) wait_cnt_0_1_3 (.F(adc_wait_cnt_0_h1), .I0(adc_wait_cnt_0_h));
    wire adc_wait_cnt_0_h2;
    LUT1 #(.INIT(2'h2)) wait_cnt_0_2_3 (.F(adc_wait_cnt_0_h2), .I0(adc_wait_cnt_0_h1));
    wire adc_tick_cnt_31_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_31_0_3 (.F(adc_tick_cnt_31_h), .I0(tick_cnt[31]));
    wire adc_tick_cnt_31_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_31_1_3 (.F(adc_tick_cnt_31_h1), .I0(adc_tick_cnt_31_h));
    wire adc_tick_cnt_31_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_31_2_3 (.F(adc_tick_cnt_31_h2), .I0(adc_tick_cnt_31_h1));
    wire adc_tick_cnt_30_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_30_0_3 (.F(adc_tick_cnt_30_h), .I0(tick_cnt[30]));
    wire adc_tick_cnt_30_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_30_1_3 (.F(adc_tick_cnt_30_h1), .I0(adc_tick_cnt_30_h));
    wire adc_tick_cnt_30_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_30_2_3 (.F(adc_tick_cnt_30_h2), .I0(adc_tick_cnt_30_h1));
    wire adc_tick_cnt_29_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_29_0_3 (.F(adc_tick_cnt_29_h), .I0(tick_cnt[29]));
    wire adc_tick_cnt_29_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_29_1_3 (.F(adc_tick_cnt_29_h1), .I0(adc_tick_cnt_29_h));
    wire adc_tick_cnt_29_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_29_2_3 (.F(adc_tick_cnt_29_h2), .I0(adc_tick_cnt_29_h1));
    wire adc_tick_cnt_28_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_28_0_3 (.F(adc_tick_cnt_28_h), .I0(tick_cnt[28]));
    wire adc_tick_cnt_28_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_28_1_3 (.F(adc_tick_cnt_28_h1), .I0(adc_tick_cnt_28_h));
    wire adc_tick_cnt_28_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_28_2_3 (.F(adc_tick_cnt_28_h2), .I0(adc_tick_cnt_28_h1));
    wire adc_tick_cnt_27_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_27_0_3 (.F(adc_tick_cnt_27_h), .I0(tick_cnt[27]));
    wire adc_tick_cnt_27_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_27_1_3 (.F(adc_tick_cnt_27_h1), .I0(adc_tick_cnt_27_h));
    wire adc_tick_cnt_27_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_27_2_3 (.F(adc_tick_cnt_27_h2), .I0(adc_tick_cnt_27_h1));
    wire adc_tick_cnt_26_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_26_0_3 (.F(adc_tick_cnt_26_h), .I0(tick_cnt[26]));
    wire adc_tick_cnt_26_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_26_1_3 (.F(adc_tick_cnt_26_h1), .I0(adc_tick_cnt_26_h));
    wire adc_tick_cnt_26_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_26_2_3 (.F(adc_tick_cnt_26_h2), .I0(adc_tick_cnt_26_h1));
    wire adc_tick_cnt_25_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_25_0_3 (.F(adc_tick_cnt_25_h), .I0(tick_cnt[25]));
    wire adc_tick_cnt_25_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_25_1_3 (.F(adc_tick_cnt_25_h1), .I0(adc_tick_cnt_25_h));
    wire adc_tick_cnt_25_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_25_2_3 (.F(adc_tick_cnt_25_h2), .I0(adc_tick_cnt_25_h1));
    wire adc_tick_cnt_24_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_24_0_3 (.F(adc_tick_cnt_24_h), .I0(tick_cnt[24]));
    wire adc_tick_cnt_24_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_24_1_3 (.F(adc_tick_cnt_24_h1), .I0(adc_tick_cnt_24_h));
    wire adc_tick_cnt_24_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_24_2_3 (.F(adc_tick_cnt_24_h2), .I0(adc_tick_cnt_24_h1));
    wire adc_tick_cnt_23_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_23_0_3 (.F(adc_tick_cnt_23_h), .I0(tick_cnt[23]));
    wire adc_tick_cnt_23_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_23_1_3 (.F(adc_tick_cnt_23_h1), .I0(adc_tick_cnt_23_h));
    wire adc_tick_cnt_23_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_23_2_3 (.F(adc_tick_cnt_23_h2), .I0(adc_tick_cnt_23_h1));
    wire adc_tick_cnt_22_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_22_0_3 (.F(adc_tick_cnt_22_h), .I0(tick_cnt[22]));
    wire adc_tick_cnt_22_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_22_1_3 (.F(adc_tick_cnt_22_h1), .I0(adc_tick_cnt_22_h));
    wire adc_tick_cnt_22_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_22_2_3 (.F(adc_tick_cnt_22_h2), .I0(adc_tick_cnt_22_h1));
    wire adc_tick_cnt_21_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_21_0_3 (.F(adc_tick_cnt_21_h), .I0(tick_cnt[21]));
    wire adc_tick_cnt_21_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_21_1_3 (.F(adc_tick_cnt_21_h1), .I0(adc_tick_cnt_21_h));
    wire adc_tick_cnt_21_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_21_2_3 (.F(adc_tick_cnt_21_h2), .I0(adc_tick_cnt_21_h1));
    wire adc_tick_cnt_20_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_20_1_3 (.F(adc_tick_cnt_20_h), .I0(tick_cnt_20_h));
    wire adc_tick_cnt_20_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_20_2_3 (.F(adc_tick_cnt_20_h2), .I0(adc_tick_cnt_20_h));
    wire adc_tick_cnt_19_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_19_0_3 (.F(adc_tick_cnt_19_h), .I0(tick_cnt[19]));
    wire adc_tick_cnt_19_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_19_1_3 (.F(adc_tick_cnt_19_h1), .I0(adc_tick_cnt_19_h));
    wire adc_tick_cnt_19_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_19_2_3 (.F(adc_tick_cnt_19_h2), .I0(adc_tick_cnt_19_h1));
    wire adc_tick_cnt_18_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_18_0_3 (.F(adc_tick_cnt_18_h), .I0(tick_cnt[18]));
    wire adc_tick_cnt_18_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_18_1_3 (.F(adc_tick_cnt_18_h1), .I0(adc_tick_cnt_18_h));
    wire adc_tick_cnt_18_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_18_2_3 (.F(adc_tick_cnt_18_h2), .I0(adc_tick_cnt_18_h1));
    wire adc_tick_cnt_17_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_17_0_3 (.F(adc_tick_cnt_17_h), .I0(tick_cnt[17]));
    wire adc_tick_cnt_17_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_17_1_3 (.F(adc_tick_cnt_17_h1), .I0(adc_tick_cnt_17_h));
    wire adc_tick_cnt_17_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_17_2_3 (.F(adc_tick_cnt_17_h2), .I0(adc_tick_cnt_17_h1));
    wire adc_tick_cnt_16_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_16_0_3 (.F(adc_tick_cnt_16_h), .I0(tick_cnt[16]));
    wire adc_tick_cnt_16_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_16_1_3 (.F(adc_tick_cnt_16_h1), .I0(adc_tick_cnt_16_h));
    wire adc_tick_cnt_16_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_16_2_3 (.F(adc_tick_cnt_16_h2), .I0(adc_tick_cnt_16_h1));
    wire adc_tick_cnt_15_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_15_0_3 (.F(adc_tick_cnt_15_h), .I0(tick_cnt[15]));
    wire adc_tick_cnt_15_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_15_1_3 (.F(adc_tick_cnt_15_h1), .I0(adc_tick_cnt_15_h));
    wire adc_tick_cnt_15_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_15_2_3 (.F(adc_tick_cnt_15_h2), .I0(adc_tick_cnt_15_h1));
    wire adc_tick_cnt_14_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_14_0_3 (.F(adc_tick_cnt_14_h), .I0(tick_cnt[14]));
    wire adc_tick_cnt_14_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_14_1_3 (.F(adc_tick_cnt_14_h1), .I0(adc_tick_cnt_14_h));
    wire adc_tick_cnt_14_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_14_2_3 (.F(adc_tick_cnt_14_h2), .I0(adc_tick_cnt_14_h1));
    wire adc_tick_cnt_13_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_13_0_3 (.F(adc_tick_cnt_13_h), .I0(tick_cnt[13]));
    wire adc_tick_cnt_13_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_13_1_3 (.F(adc_tick_cnt_13_h1), .I0(adc_tick_cnt_13_h));
    wire adc_tick_cnt_13_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_13_2_3 (.F(adc_tick_cnt_13_h2), .I0(adc_tick_cnt_13_h1));
    wire adc_tick_cnt_12_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_12_0_3 (.F(adc_tick_cnt_12_h), .I0(tick_cnt[12]));
    wire adc_tick_cnt_12_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_12_1_3 (.F(adc_tick_cnt_12_h1), .I0(adc_tick_cnt_12_h));
    wire adc_tick_cnt_12_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_12_2_3 (.F(adc_tick_cnt_12_h2), .I0(adc_tick_cnt_12_h1));
    wire adc_tick_cnt_11_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_11_0_3 (.F(adc_tick_cnt_11_h), .I0(tick_cnt[11]));
    wire adc_tick_cnt_11_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_11_1_3 (.F(adc_tick_cnt_11_h1), .I0(adc_tick_cnt_11_h));
    wire adc_tick_cnt_11_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_11_2_3 (.F(adc_tick_cnt_11_h2), .I0(adc_tick_cnt_11_h1));
    wire adc_tick_cnt_10_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_10_1_3 (.F(adc_tick_cnt_10_h), .I0(tick_cnt_10_h));
    wire adc_tick_cnt_10_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_10_2_3 (.F(adc_tick_cnt_10_h2), .I0(adc_tick_cnt_10_h));
    wire adc_tick_cnt_9_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_9_0_3 (.F(adc_tick_cnt_9_h), .I0(tick_cnt[9]));
    wire adc_tick_cnt_9_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_9_1_3 (.F(adc_tick_cnt_9_h1), .I0(adc_tick_cnt_9_h));
    wire adc_tick_cnt_9_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_9_2_3 (.F(adc_tick_cnt_9_h2), .I0(adc_tick_cnt_9_h1));
    wire adc_tick_cnt_8_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_8_0_3 (.F(adc_tick_cnt_8_h), .I0(tick_cnt[8]));
    wire adc_tick_cnt_8_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_8_1_3 (.F(adc_tick_cnt_8_h1), .I0(adc_tick_cnt_8_h));
    wire adc_tick_cnt_8_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_8_2_3 (.F(adc_tick_cnt_8_h2), .I0(adc_tick_cnt_8_h1));
    wire adc_tick_cnt_7_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_7_0_3 (.F(adc_tick_cnt_7_h), .I0(tick_cnt[7]));
    wire adc_tick_cnt_7_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_7_1_3 (.F(adc_tick_cnt_7_h1), .I0(adc_tick_cnt_7_h));
    wire adc_tick_cnt_7_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_7_2_3 (.F(adc_tick_cnt_7_h2), .I0(adc_tick_cnt_7_h1));
    wire adc_tick_cnt_6_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_6_0_3 (.F(adc_tick_cnt_6_h), .I0(tick_cnt[6]));
    wire adc_tick_cnt_6_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_6_1_3 (.F(adc_tick_cnt_6_h1), .I0(adc_tick_cnt_6_h));
    wire adc_tick_cnt_6_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_6_2_3 (.F(adc_tick_cnt_6_h2), .I0(adc_tick_cnt_6_h1));
    wire adc_tick_cnt_5_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_5_1_3 (.F(adc_tick_cnt_5_h), .I0(tick_cnt_5_h));
    wire adc_tick_cnt_5_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_5_2_3 (.F(adc_tick_cnt_5_h2), .I0(adc_tick_cnt_5_h));
    wire adc_tick_cnt_4_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_4_0_3 (.F(adc_tick_cnt_4_h), .I0(tick_cnt[4]));
    wire adc_tick_cnt_4_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_4_1_3 (.F(adc_tick_cnt_4_h1), .I0(adc_tick_cnt_4_h));
    wire adc_tick_cnt_4_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_4_2_3 (.F(adc_tick_cnt_4_h2), .I0(adc_tick_cnt_4_h1));
    wire adc_tick_cnt_3_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_3_0_3 (.F(adc_tick_cnt_3_h), .I0(tick_cnt[3]));
    wire adc_tick_cnt_3_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_3_1_3 (.F(adc_tick_cnt_3_h1), .I0(adc_tick_cnt_3_h));
    wire adc_tick_cnt_3_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_3_2_3 (.F(adc_tick_cnt_3_h2), .I0(adc_tick_cnt_3_h1));
    wire adc_tick_cnt_2_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_2_0_3 (.F(adc_tick_cnt_2_h), .I0(tick_cnt[2]));
    wire adc_tick_cnt_2_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_2_1_3 (.F(adc_tick_cnt_2_h1), .I0(adc_tick_cnt_2_h));
    wire adc_tick_cnt_2_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_2_2_3 (.F(adc_tick_cnt_2_h2), .I0(adc_tick_cnt_2_h1));
    wire adc_tick_cnt_1_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_1_0_3 (.F(adc_tick_cnt_1_h), .I0(tick_cnt[1]));
    wire adc_tick_cnt_1_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_1_1_3 (.F(adc_tick_cnt_1_h1), .I0(adc_tick_cnt_1_h));
    wire adc_tick_cnt_1_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_1_2_3 (.F(adc_tick_cnt_1_h2), .I0(adc_tick_cnt_1_h1));
    wire adc_tick_cnt_0_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_0_0_3 (.F(adc_tick_cnt_0_h), .I0(tick_cnt[0]));
    wire adc_tick_cnt_0_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_0_1_3 (.F(adc_tick_cnt_0_h1), .I0(adc_tick_cnt_0_h));
    wire adc_tick_cnt_0_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_0_2_3 (.F(adc_tick_cnt_0_h2), .I0(adc_tick_cnt_0_h1));
    wire adc_state_1_h;
    LUT1 #(.INIT(2'h2)) state_1_1_3 (.F(adc_state_1_h), .I0(state_1_h));
    wire adc_state_1_h2;
    LUT1 #(.INIT(2'h2)) state_1_2_3 (.F(adc_state_1_h2), .I0(adc_state_1_h));
    wire adc_state_0_h;
    LUT1 #(.INIT(2'h2)) state_0_1_3 (.F(adc_state_0_h), .I0(state_0_h));
    wire adc_state_0_h2;
    LUT1 #(.INIT(2'h2)) state_0_2_3 (.F(adc_state_0_h2), .I0(adc_state_0_h));
    wire [1:0]  state_h    = {adc_state_1_h2, adc_state_0_h2};
    wire [31:0] tick_cnt_h = {{adc_tick_cnt_31_h2,adc_tick_cnt_30_h2,adc_tick_cnt_29_h2,adc_tick_cnt_28_h2,adc_tick_cnt_27_h2,adc_tick_cnt_26_h2,adc_tick_cnt_25_h2,adc_tick_cnt_24_h2,adc_tick_cnt_23_h2,adc_tick_cnt_22_h2,adc_tick_cnt_21_h2}, adc_tick_cnt_20_h2, {adc_tick_cnt_19_h2,adc_tick_cnt_18_h2,adc_tick_cnt_17_h2,adc_tick_cnt_16_h2,adc_tick_cnt_15_h2,adc_tick_cnt_14_h2,adc_tick_cnt_13_h2,adc_tick_cnt_12_h2,adc_tick_cnt_11_h2},
                              adc_tick_cnt_10_h2, {adc_tick_cnt_9_h2,adc_tick_cnt_8_h2,adc_tick_cnt_7_h2,adc_tick_cnt_6_h2}, adc_tick_cnt_5_h2,
                              {adc_tick_cnt_4_h2,adc_tick_cnt_3_h2,adc_tick_cnt_2_h2,adc_tick_cnt_1_h2,adc_tick_cnt_0_h2}};
    wire [31:0] wait_cnt_h = {{adc_wait_cnt_31_h2,adc_wait_cnt_30_h2,adc_wait_cnt_29_h2,adc_wait_cnt_28_h2,adc_wait_cnt_27_h2,adc_wait_cnt_26_h2,adc_wait_cnt_25_h2,adc_wait_cnt_24_h2,adc_wait_cnt_23_h2,adc_wait_cnt_22_h2,adc_wait_cnt_21_h2}, adc_wait_cnt_20_h2, {adc_wait_cnt_19_h2,adc_wait_cnt_18_h2,adc_wait_cnt_17_h2},
                              adc_wait_cnt_16_h2, {adc_wait_cnt_15_h2,adc_wait_cnt_14_h2,adc_wait_cnt_13_h2,adc_wait_cnt_12_h2,adc_wait_cnt_11_h2,adc_wait_cnt_10_h2,adc_wait_cnt_9_h2,adc_wait_cnt_8_h2,adc_wait_cnt_7_h2,adc_wait_cnt_6_h2,adc_wait_cnt_5_h2,adc_wait_cnt_4_h2,adc_wait_cnt_3_h2,adc_wait_cnt_2_h2,adc_wait_cnt_1_h2,adc_wait_cnt_0_h2}};
    wire [1:0]  fill_cnt_h = {adc_fill_cnt_1_h2, adc_fill_cnt_0_h2};
    wire [13:0] s1_h       = {{adc_s1_13_h2,adc_s1_12_h2}, adc_s1_11_h2, {adc_s1_10_h2,adc_s1_9_h2,adc_s1_8_h2,adc_s1_7_h2,adc_s1_6_h2,adc_s1_5_h2,adc_s1_4_h2,adc_s1_3_h2,adc_s1_2_h2,adc_s1_1_h2,adc_s1_0_h2}};
    wire [13:0] s0_h       = {{adc_s0_13_h2,adc_s0_12_h2,adc_s0_11_h2,adc_s0_10_h2,adc_s0_9_h2,adc_s0_8_h2,adc_s0_7_h2,adc_s0_6_h2,adc_s0_5_h2,adc_s0_4_h2,adc_s0_3_h2,adc_s0_2_h2}, adc_s0_1_h2, adc_s0_0_h2};
    wire signed [16:0] sum_next =
        {{3{s0_h[13]}}, s0_h} + {{3{s1_h[13]}}, s1_h} +
        {{3{adc_s2_13_h2}}, {adc_s2_13_h2,adc_s2_12_h2,adc_s2_11_h2,adc_s2_10_h2,adc_s2_9_h2,adc_s2_8_h2,adc_s2_7_h2,adc_s2_6_h2,adc_s2_5_h2,adc_s2_4_h2,adc_s2_3_h2,adc_s2_2_h2,adc_s2_1_h2,adc_s2_0_h2}} + {{3{adcvalue_i[13]}}, adcvalue_i} +
        17'sd2;
    wire signed [13:0] avg_next = sum_next[15:2];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state        <= S_IDLE;
            adcreqi_o    <= 1'b0;
            tick_cnt     <= 32'd0;
            wait_cnt     <= 32'd0;
            hold_cnt     <= 5'd0;
            done_cnt     <= 4'd0;
            fill_cnt     <= 2'd0;
            s0           <= 14'sd0;
            s1           <= 14'sd0;
            s2           <= 14'sd0;
            temp_o       <= 14'sd0;
            temp_valid_o_r <= 1'b0;
            adc_error_o  <= 1'b0;
        end else begin
            temp_valid_o_r <= 1'b0;

            case (state_h)
                S_IDLE: begin
                    adcreqi_o <= 1'b0;
                    if ((tick_cnt_h >= (TICK_CYCLES - 1) && !shutdown_i) ||
                        one_shot_i) begin
                        tick_cnt <= 32'd0;
                        wait_cnt <= 32'd0;
                        hold_cnt <= 5'd0;
                        done_cnt <= 4'd0;
                        adcreqi_o <= 1'b1;
                        state     <= S_REQ;
                    end else if (tick_cnt_h < (TICK_CYCLES - 1)) begin
                        tick_cnt <= tick_cnt_h + 32'd1;
                    end
                end

                S_REQ: begin
                    if (adcrdy_rise) begin
                        adcreqi_o <= 1'b0;
                        s2 <= s1_h;
                        s1 <= s0_h;
                        s0 <= $signed(adcvalue_i);
                        if (fill_cnt_h == 2'd3) begin
                            temp_o <= avg_next;
                            temp_valid_o_r <= 1'b1;
                        end else begin
                            fill_cnt <= fill_cnt_h + 2'd1;
                        end
                        state <= S_DONE;
                    end else if ({adc_hold_cnt_4_h2,adc_hold_cnt_3_h2,adc_hold_cnt_2_h2,adc_hold_cnt_1_h2,adc_hold_cnt_0_h2} < 5'd16) begin
                        hold_cnt  <= {adc_hold_cnt_4_h2,adc_hold_cnt_3_h2,adc_hold_cnt_2_h2,adc_hold_cnt_1_h2,adc_hold_cnt_0_h2} + 5'd1;
                        adcreqi_o <= 1'b1;
                    end else begin
                        adcreqi_o <= 1'b0;
                        if (wait_cnt_h >= (TIMEOUT_CYCLES - 1)) begin
                            adc_error_o <= 1'b1;
                            state       <= S_DONE;
                        end else begin
                            wait_cnt <= wait_cnt_h + 32'd1;
                        end
                    end
                end

                S_DONE: begin
                    adcreqi_o <= 1'b0;
                    // Wait for adcrdy to return low before the next request;
                    // the bounded counter prevents a stuck-high level from
                    // blocking the sampler forever (the error is already
                    // sticky if the completion never arrived).
                    if ({adc_done_cnt_3_h2,adc_done_cnt_2_h2,adc_done_cnt_1_h2,adc_done_cnt_0_h2} >= 4'd15 || !adc_adcrdy_ff_1_h2) begin
                        state <= S_IDLE;
                    end else begin
                        done_cnt <= {adc_done_cnt_3_h2,adc_done_cnt_2_h2,adc_done_cnt_1_h2,adc_done_cnt_0_h2} + 4'd1;
                    end
                end

                default: state <= S_IDLE;
            endcase
        end
    end

endmodule

module i2c_target_pca9548 #(
    parameter [6:0] ADDR_EXT = 7'h70,
    parameter [6:0] ADDR_PL  = 7'h71,
    parameter [2:0] PARK_CH  = 3'd6,
    parameter [31:0] TIMEOUT_CYCLES = 32'd250_000
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        scl_i,
    input  wire        sda_i,
    output wire        sda_low_o,
    output wire        scl_low_o,
    output wire [2:0]  ext_sel_o,
    output wire [7:0]  ext_ctrl_o,
    output wire [7:0]  pl_port_mask_o,
    output wire        irq_o
);

    // ------------------------------------------------------------------
    // Pad-boundary pipeline.
    //
    // Connecting the pad inputs and pad outputs combinationally into the FSM
    // block would couple the I2C/select pads directly. Because the I2C pads
    // (K25/K26) and the select pads
    // (P26/P19/N19) sit in the same I/O-ring region as the vendor Flash-A
    // controller (IOR94..IOR107), that direct pad coupling pulled the whole
    // target next to the Flash-A logic.  These small pad-side registers give
    // the placer a clean boundary: only registered signals cross into or out
    // of the FSM, and the pad-facing flops can stay at the pad ring.
    //
    // One target-clock cycle (100 ns at the 10 MHz PERIPH_CLK) is added on
    // each side. That is negligible against a 2.5 us 400 kHz I2C bit (25x
    // oversampling) and for the static mux select; no protocol or register
    // semantics change.
    // ------------------------------------------------------------------
    (* syn_preserve = 1, syn_keep = 1, keep = 1 *) reg scl_pipe;
    (* syn_preserve = 1, syn_keep = 1, keep = 1 *) reg sda_pipe;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            scl_pipe <= 1'b1;
            sda_pipe <= 1'b1;
        end else begin
            scl_pipe <= scl_i;
            sda_pipe <= sda_i;
        end
    end

    // ------------------------------------------------------------------
    // Input synchronisation and 3-tap majority filter (10 MHz
    // PERIPH_CLK from PLL CLKOUT4, 25x oversampling at 400 kHz).
    // ------------------------------------------------------------------
    reg [1:0] scl_sync;
    reg [1:0] sda_sync;
    reg [2:0] scl_hist;
    reg [2:0] sda_hist;
    reg       scl_q;
    reg       sda_q;

    wire sda_sync_1_h;
    LUT1 #(.INIT(2'h2)) pca_sda_sync1_h (.F(sda_sync_1_h), .I0(sda_sync[1]));
    wire sda_hist_2_h;
    LUT1 #(.INIT(2'h2)) pca_sda_hist2_h (.F(sda_hist_2_h), .I0(sda_hist[2]));
    wire scl_sync_1_h;
    LUT1 #(.INIT(2'h2)) pca_scl_sync1_h (.F(scl_sync_1_h), .I0(scl_sync[1]));

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            scl_sync <= 2'b11;
            sda_sync <= 2'b11;
            scl_hist <= 3'b111;
            sda_hist <= 3'b111;
            scl_q    <= 1'b1;
            sda_q    <= 1'b1;
        end else begin
            scl_sync <= {pca_scl_sync_0_h2, scl_pipe};
            sda_sync <= {pca_sda_sync_0_h2, sda_pipe};
            scl_hist <= {{pca_scl_hist_1_h2,pca_scl_hist_0_h2}, pca_scl_sync_1_h7};
            sda_hist <= {{pca_sda_hist_1_h2,pca_sda_hist_0_h2}, pca_sda_sync_1_h2};
            scl_q    <= scl_f;
            sda_q    <= sda_f;
        end
    end

    wire scl_f = (pca_scl_hist_0_h2 & pca_scl_hist_1_h2) |
                 (pca_scl_hist_1_h2 & pca_scl_hist_2_h2) |
                 (pca_scl_hist_0_h2 & pca_scl_hist_2_h2);
    wire sda_f = (pca_sda_hist_0_h2 & pca_sda_hist_1_h2) |
                 (pca_sda_hist_1_h2 & pca_sda_hist_2_h2) |
                 (pca_sda_hist_0_h2 & pca_sda_hist_2_h2);

    wire scl_rise = scl_f & ~scl_q;
    wire scl_fall = ~scl_f & scl_q;
    wire sda_rise = sda_f & ~pca_sda_q_0_h2;
    wire sda_fall = ~sda_f & pca_sda_q_0_h2;

    wire start = scl_f & sda_fall;
    wire stop  = scl_f & sda_rise;

    // ------------------------------------------------------------------
    // Control registers and select.
    // ------------------------------------------------------------------
    reg [7:0] ctrl70;
    reg [7:0] ctrl71;
    reg [7:0] pending;
    reg [1:0] wr_target;   // 0 none, 1 = 0x70, 2 = 0x71
    reg       wr_got_data;
    reg [2:0] sel_r;

    // Coalesced one-hot value written back into ctrl70 at STOP.
    wire [7:0] ctrl70_coalesced =
        (pending == 8'h00) ? 8'h00 :
        (pending[0])       ? 8'h01 :
        (pending[1])       ? 8'h02 :
        (pending[2])       ? 8'h04 :
        (pending[3])       ? 8'h08 :
        (pending[4])       ? 8'h10 :
        (pending[5])       ? 8'h20 :
        (pending[6])       ? 8'h40 : 8'h80;

    // Lowest-set-bit priority encoder for the external mux.
    wire [2:0] sel_coalesced =
        (pending == 8'h00) ? PARK_CH :
        (pending[0])       ? 3'd0 :
        (pending[1])       ? 3'd1 :
        (pending[2])       ? 3'd2 :
        (pending[3])       ? 3'd3 :
        (pending[4])       ? 3'd4 :
        (pending[5])       ? 3'd5 :
        (pending[6])       ? 3'd6 : 3'd7;

    // Hold hardening: commit the control registers on the falling
    // edge from a posedge commit pulse.  The former pending -> ctrl70
    // path was hold-limited by ~0.6 ns of periph_clk insertion skew
    // (+0.008 ns single-corner); a half-cycle capture removes that
    // same-edge dependency while keeping the write committed only at
    // STOP and visible to the next posedge transaction.
    reg       ctrl_commit_pend;
    reg [1:0] ctrl_commit_target;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ctrl_commit_pend   <= 1'b0;
            ctrl_commit_target <= 2'd0;
        end else begin
            ctrl_commit_pend <= stop && wr_got_data &&
                                ({pca_wr_target_1_h4,pca_wr_target_0_h4} != 2'd0);
            if (stop && wr_got_data) begin
                ctrl_commit_target <= {pca_wr_target_1_h4,pca_wr_target_0_h4};
            end
        end
    end

    always @(negedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ctrl70 <= 8'h00;
            ctrl71 <= 8'h00;
            sel_r  <= PARK_CH;
        end else if (pca_ctrl_commit_pend_0_h2) begin
            if ({pca_ctrl_commit_target_1_h2,pca_ctrl_commit_target_0_h2} == 2'd1) begin
                ctrl70 <= ctrl70_coalesced;
                sel_r  <= sel_coalesced;
            end else if ({pca_ctrl_commit_target_1_h2,pca_ctrl_commit_target_0_h2} == 2'd2) begin
                ctrl71 <= pending;
            end
        end
    end

    // ------------------------------------------------------------------
    // Target FSM.
    // ------------------------------------------------------------------
    localparam [2:0] S_IDLE     = 3'd0,
                     S_ADDR     = 3'd1,
                     S_ADDR_ACK = 3'd2,
                     S_RX       = 3'd3,
                     S_RX_ACK   = 3'd4,
                     S_TX       = 3'd5,
                     S_TX_ACK   = 3'd6,
                     S_WAIT     = 3'd7;

    reg [2:0]  state;
    reg [7:0]  shift;
    reg [7:0]  rx_byte;
    reg [7:0]  tx_shift;
    reg [3:0]  bitcnt;
    reg [2:0]  tx_bit;
    reg [6:0]  cur_addr;
    reg        cur_rw;
    reg        addr_match;
    reg        sda_low_r;
    reg        ack_hold;

    wire state_0_h;
    LUT1 #(.INIT(2'h2)) pca_state0_h (.F(state_0_h), .I0(state[0]));
    wire state_1_h;
    LUT1 #(.INIT(2'h2)) pca_state1_h (.F(state_1_h), .I0(state[1]));
    // Identity stages on state[2], rx_byte[4]/[6] and shift[1]; every read
    // site of each staged bit in this module uses the staged net.
    wire state_2_h;
    LUT1 #(.INIT(2'h2)) pca_state2_h (.F(state_2_h), .I0(state[2]));
    wire [2:0] state_h = {pca_state_2_h2, pca_state_1_h2, pca_state_0_h2};

    wire rx_byte_1_h;
    LUT1 #(.INIT(2'h2)) pca_rx_byte1_h (.F(rx_byte_1_h), .I0(rx_byte[1]));
    wire rx_byte_4_h;
    LUT1 #(.INIT(2'h2)) pca_rx_byte4_h (.F(rx_byte_4_h), .I0(rx_byte[4]));
    wire rx_byte_6_h;
    LUT1 #(.INIT(2'h2)) pca_rx_byte6_h (.F(rx_byte_6_h), .I0(rx_byte[6]));
    wire [7:0] rx_byte_h = {pca_rx_byte_7_h2, pca_rx_byte_6_h2, pca_rx_byte_5_h2, pca_rx_byte_4_h2,
                            {pca_rx_byte_3_h2,pca_rx_byte_2_h2}, pca_rx_byte_1_h2, pca_rx_byte_0_h2};
    wire tx_shift_0_h;
    LUT1 #(.INIT(2'h2)) pca_tx_shift0_h (.F(tx_shift_0_h), .I0(tx_shift[0]));

    wire shift_1_h;
    LUT1 #(.INIT(2'h2)) pca_shift1_h (.F(shift_1_h), .I0(shift[1]));
    wire [7:0] shift_next = {{pca_shift_6_h4,pca_shift_5_h3,pca_shift_4_h3,pca_shift_3_h3,pca_shift_2_h4}, pca_shift_1_h2, pca_shift_0_h2, sda_f};

    // Hold hardening: stage the transmit-byte load/shift events on
    // the rising edge and apply them to tx_shift on the falling edge.
    // The old state -> tx_shift load path was hold-limited by ~0.57 ns of
    // periph_clk insertion skew despite the short 2-level data path
    // (+0.002 ns single-corner).  The half-cycle capture removes that
    // same-edge dependency; tx_shift contents and the SDA bit sequence are
    // unchanged (the shift/load event still occurs on the same SCL edge,
    // half a periph_clk period later).
    reg [7:0] pca_tx_load_q;
    reg       pca_tx_load_en;
    reg       pca_tx_shift_en;

    wire pca_tx_load = ((state_h == S_ADDR_ACK) && scl_fall && pca_addr_match_0_h2 &&
                        pca_ack_hold_0_h2 && (pca_cur_rw_0_h2 == 1'b1)) ||
                       ((state_h == S_TX_ACK) && scl_fall &&
                        (sda_f == 1'b0));
    wire pca_tx_shift = (state_h == S_TX) && scl_fall && ({pca_tx_bit_2_h2,pca_tx_bit_1_h2,pca_tx_bit_0_h2} != 3'd7);
    wire [7:0] pca_tx_load_val =
        ({pca_cur_addr_6_h2,pca_cur_addr_5_h2,pca_cur_addr_4_h3,pca_cur_addr_3_h2,pca_cur_addr_2_h2,pca_cur_addr_1_h2,pca_cur_addr_0_h2} == ADDR_EXT) ? ctrl70 : ctrl71;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pca_tx_load_en  <= 1'b0;
            pca_tx_shift_en <= 1'b0;
            pca_tx_load_q   <= 8'h00;
        end else begin
            pca_tx_load_en  <= pca_tx_load;
            pca_tx_shift_en <= pca_tx_shift;
            if (pca_tx_load)
                pca_tx_load_q <= pca_tx_load_val;
        end
    end

    always @(negedge clk or negedge rst_n) begin
        if (!rst_n)
            tx_shift <= 8'h00;
        else if (pca_pca_tx_load_en_0_h2)
            tx_shift <= {pca_tx_load_q[7],pca_tx_load_q[6],pca_tx_load_q[5],pca_tx_load_q[4],pca_tx_load_q[3],pca_tx_load_q[2],pca_tx_load_q[1],pca_pca_tx_load_q_0_h2};
        else if (pca_tx_shift_en)
            tx_shift <= {{pca_tx_shift_6_h2,pca_tx_shift_5_h2,pca_tx_shift_4_h2,pca_tx_shift_3_h2,pca_tx_shift_2_h2,pca_tx_shift_1_h2}, pca_tx_shift_0_h2, 1'b0};
    end

    // Bus timeout: a target must never hold SDA through a stuck SCL.
    // Default: 250,000 cycles / 10 MHz = 25 ms.
    reg [31:0] timeout_cnt;
    wire timeout_cnt_19_h;
    LUT1 #(.INIT(2'h2)) pca_timeout19_h (.F(timeout_cnt_19_h), .I0(timeout_cnt[19]));
    wire timeout_cnt_23_h;
    LUT1 #(.INIT(2'h2)) pca_timeout23_h (.F(timeout_cnt_23_h), .I0(timeout_cnt[23]));
    wire pca_pca_tx_load_en_0_h;
    LUT1 #(.INIT(2'h2)) pca_tx_load_en_0_0_3 (.F(pca_pca_tx_load_en_0_h), .I0(pca_tx_load_en));
    wire pca_pca_tx_load_en_0_h1;
    LUT1 #(.INIT(2'h2)) pca_tx_load_en_0_1_3 (.F(pca_pca_tx_load_en_0_h1), .I0(pca_pca_tx_load_en_0_h));
    wire pca_pca_tx_load_en_0_h2;
    LUT1 #(.INIT(2'h2)) pca_tx_load_en_0_2_3 (.F(pca_pca_tx_load_en_0_h2), .I0(pca_pca_tx_load_en_0_h1));
    wire pca_pca_tx_load_q_0_h;
    LUT1 #(.INIT(2'h2)) pca_tx_load_q_0_0_3 (.F(pca_pca_tx_load_q_0_h), .I0(pca_tx_load_q[0]));
    wire pca_pca_tx_load_q_0_h1;
    LUT1 #(.INIT(2'h2)) pca_tx_load_q_0_1_3 (.F(pca_pca_tx_load_q_0_h1), .I0(pca_pca_tx_load_q_0_h));
    wire pca_pca_tx_load_q_0_h2;
    LUT1 #(.INIT(2'h2)) pca_tx_load_q_0_2_3 (.F(pca_pca_tx_load_q_0_h2), .I0(pca_pca_tx_load_q_0_h1));
    wire pca_ctrl_commit_target_1_h;
    LUT1 #(.INIT(2'h2)) ctrl_commit_target_1_0_3 (.F(pca_ctrl_commit_target_1_h), .I0(ctrl_commit_target[1]));
    wire pca_ctrl_commit_target_1_h1;
    LUT1 #(.INIT(2'h2)) ctrl_commit_target_1_1_3 (.F(pca_ctrl_commit_target_1_h1), .I0(pca_ctrl_commit_target_1_h));
    wire pca_ctrl_commit_target_1_h2;
    LUT1 #(.INIT(2'h2)) ctrl_commit_target_1_2_3 (.F(pca_ctrl_commit_target_1_h2), .I0(pca_ctrl_commit_target_1_h1));
    wire pca_ctrl_commit_target_0_h;
    LUT1 #(.INIT(2'h2)) ctrl_commit_target_0_0_3 (.F(pca_ctrl_commit_target_0_h), .I0(ctrl_commit_target[0]));
    wire pca_ctrl_commit_target_0_h1;
    LUT1 #(.INIT(2'h2)) ctrl_commit_target_0_1_3 (.F(pca_ctrl_commit_target_0_h1), .I0(pca_ctrl_commit_target_0_h));
    wire pca_ctrl_commit_target_0_h2;
    LUT1 #(.INIT(2'h2)) ctrl_commit_target_0_2_3 (.F(pca_ctrl_commit_target_0_h2), .I0(pca_ctrl_commit_target_0_h1));
    wire pca_ctrl_commit_pend_0_h;
    LUT1 #(.INIT(2'h2)) ctrl_commit_pend_0_0_3 (.F(pca_ctrl_commit_pend_0_h), .I0(ctrl_commit_pend));
    wire pca_ctrl_commit_pend_0_h1;
    LUT1 #(.INIT(2'h2)) ctrl_commit_pend_0_1_3 (.F(pca_ctrl_commit_pend_0_h1), .I0(pca_ctrl_commit_pend_0_h));
    wire pca_ctrl_commit_pend_0_h2;
    LUT1 #(.INIT(2'h2)) ctrl_commit_pend_0_2_3 (.F(pca_ctrl_commit_pend_0_h2), .I0(pca_ctrl_commit_pend_0_h1));
    wire pca_wr_target_1_h;
    LUT1 #(.INIT(2'h2)) wr_target_1_0_5 (.F(pca_wr_target_1_h), .I0(wr_target[1]));
    wire pca_wr_target_1_h1;
    LUT1 #(.INIT(2'h2)) wr_target_1_1_5 (.F(pca_wr_target_1_h1), .I0(pca_wr_target_1_h));
    wire pca_wr_target_1_h2;
    LUT1 #(.INIT(2'h2)) wr_target_1_2_5 (.F(pca_wr_target_1_h2), .I0(pca_wr_target_1_h1));
    wire pca_wr_target_1_h3;
    LUT1 #(.INIT(2'h2)) wr_target_1_3_5 (.F(pca_wr_target_1_h3), .I0(pca_wr_target_1_h2));
    wire pca_wr_target_1_h4;
    LUT1 #(.INIT(2'h2)) wr_target_1_4_5 (.F(pca_wr_target_1_h4), .I0(pca_wr_target_1_h3));
    wire pca_wr_target_0_h;
    LUT1 #(.INIT(2'h2)) wr_target_0_0_5 (.F(pca_wr_target_0_h), .I0(wr_target[0]));
    wire pca_wr_target_0_h1;
    LUT1 #(.INIT(2'h2)) wr_target_0_1_5 (.F(pca_wr_target_0_h1), .I0(pca_wr_target_0_h));
    wire pca_wr_target_0_h2;
    LUT1 #(.INIT(2'h2)) wr_target_0_2_5 (.F(pca_wr_target_0_h2), .I0(pca_wr_target_0_h1));
    wire pca_wr_target_0_h3;
    LUT1 #(.INIT(2'h2)) wr_target_0_3_5 (.F(pca_wr_target_0_h3), .I0(pca_wr_target_0_h2));
    wire pca_wr_target_0_h4;
    LUT1 #(.INIT(2'h2)) wr_target_0_4_5 (.F(pca_wr_target_0_h4), .I0(pca_wr_target_0_h3));
    wire pca_timeout_cnt_31_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_31_0_3 (.F(pca_timeout_cnt_31_h), .I0(timeout_cnt[31]));
    wire pca_timeout_cnt_31_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_31_1_3 (.F(pca_timeout_cnt_31_h1), .I0(pca_timeout_cnt_31_h));
    wire pca_timeout_cnt_31_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_31_2_3 (.F(pca_timeout_cnt_31_h2), .I0(pca_timeout_cnt_31_h1));
    wire pca_timeout_cnt_30_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_30_0_3 (.F(pca_timeout_cnt_30_h), .I0(timeout_cnt[30]));
    wire pca_timeout_cnt_30_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_30_1_3 (.F(pca_timeout_cnt_30_h1), .I0(pca_timeout_cnt_30_h));
    wire pca_timeout_cnt_30_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_30_2_3 (.F(pca_timeout_cnt_30_h2), .I0(pca_timeout_cnt_30_h1));
    wire pca_timeout_cnt_29_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_29_0_3 (.F(pca_timeout_cnt_29_h), .I0(timeout_cnt[29]));
    wire pca_timeout_cnt_29_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_29_1_3 (.F(pca_timeout_cnt_29_h1), .I0(pca_timeout_cnt_29_h));
    wire pca_timeout_cnt_29_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_29_2_3 (.F(pca_timeout_cnt_29_h2), .I0(pca_timeout_cnt_29_h1));
    wire pca_timeout_cnt_28_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_28_0_3 (.F(pca_timeout_cnt_28_h), .I0(timeout_cnt[28]));
    wire pca_timeout_cnt_28_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_28_1_3 (.F(pca_timeout_cnt_28_h1), .I0(pca_timeout_cnt_28_h));
    wire pca_timeout_cnt_28_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_28_2_3 (.F(pca_timeout_cnt_28_h2), .I0(pca_timeout_cnt_28_h1));
    wire pca_timeout_cnt_27_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_27_0_3 (.F(pca_timeout_cnt_27_h), .I0(timeout_cnt[27]));
    wire pca_timeout_cnt_27_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_27_1_3 (.F(pca_timeout_cnt_27_h1), .I0(pca_timeout_cnt_27_h));
    wire pca_timeout_cnt_27_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_27_2_3 (.F(pca_timeout_cnt_27_h2), .I0(pca_timeout_cnt_27_h1));
    wire pca_timeout_cnt_26_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_26_0_3 (.F(pca_timeout_cnt_26_h), .I0(timeout_cnt[26]));
    wire pca_timeout_cnt_26_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_26_1_3 (.F(pca_timeout_cnt_26_h1), .I0(pca_timeout_cnt_26_h));
    wire pca_timeout_cnt_26_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_26_2_3 (.F(pca_timeout_cnt_26_h2), .I0(pca_timeout_cnt_26_h1));
    wire pca_timeout_cnt_25_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_25_0_3 (.F(pca_timeout_cnt_25_h), .I0(timeout_cnt[25]));
    wire pca_timeout_cnt_25_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_25_1_3 (.F(pca_timeout_cnt_25_h1), .I0(pca_timeout_cnt_25_h));
    wire pca_timeout_cnt_25_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_25_2_3 (.F(pca_timeout_cnt_25_h2), .I0(pca_timeout_cnt_25_h1));
    wire pca_timeout_cnt_24_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_24_0_3 (.F(pca_timeout_cnt_24_h), .I0(timeout_cnt[24]));
    wire pca_timeout_cnt_24_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_24_1_3 (.F(pca_timeout_cnt_24_h1), .I0(pca_timeout_cnt_24_h));
    wire pca_timeout_cnt_24_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_24_2_3 (.F(pca_timeout_cnt_24_h2), .I0(pca_timeout_cnt_24_h1));
    wire pca_timeout_cnt_23_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_23_1_3 (.F(pca_timeout_cnt_23_h), .I0(timeout_cnt_23_h));
    wire pca_timeout_cnt_23_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_23_2_3 (.F(pca_timeout_cnt_23_h2), .I0(pca_timeout_cnt_23_h));
    wire pca_timeout_cnt_22_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_22_0_3 (.F(pca_timeout_cnt_22_h), .I0(timeout_cnt[22]));
    wire pca_timeout_cnt_22_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_22_1_3 (.F(pca_timeout_cnt_22_h1), .I0(pca_timeout_cnt_22_h));
    wire pca_timeout_cnt_22_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_22_2_3 (.F(pca_timeout_cnt_22_h2), .I0(pca_timeout_cnt_22_h1));
    wire pca_timeout_cnt_21_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_21_0_6 (.F(pca_timeout_cnt_21_h), .I0(timeout_cnt[21]));
    wire pca_timeout_cnt_21_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_21_1_6 (.F(pca_timeout_cnt_21_h1), .I0(pca_timeout_cnt_21_h));
    wire pca_timeout_cnt_21_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_21_2_6 (.F(pca_timeout_cnt_21_h2), .I0(pca_timeout_cnt_21_h1));
    wire pca_timeout_cnt_21_h3;
    LUT1 #(.INIT(2'h2)) timeout_cnt_21_3_6 (.F(pca_timeout_cnt_21_h3), .I0(pca_timeout_cnt_21_h2));
    wire pca_timeout_cnt_21_h4;
    LUT1 #(.INIT(2'h2)) timeout_cnt_21_4_6 (.F(pca_timeout_cnt_21_h4), .I0(pca_timeout_cnt_21_h3));
    wire pca_timeout_cnt_21_h5;
    LUT1 #(.INIT(2'h2)) timeout_cnt_21_5_6 (.F(pca_timeout_cnt_21_h5), .I0(pca_timeout_cnt_21_h4));
    wire pca_timeout_cnt_20_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_20_0_3 (.F(pca_timeout_cnt_20_h), .I0(timeout_cnt[20]));
    wire pca_timeout_cnt_20_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_20_1_3 (.F(pca_timeout_cnt_20_h1), .I0(pca_timeout_cnt_20_h));
    wire pca_timeout_cnt_20_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_20_2_3 (.F(pca_timeout_cnt_20_h2), .I0(pca_timeout_cnt_20_h1));
    wire pca_timeout_cnt_19_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_19_1_3 (.F(pca_timeout_cnt_19_h), .I0(timeout_cnt_19_h));
    wire pca_timeout_cnt_19_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_19_2_3 (.F(pca_timeout_cnt_19_h2), .I0(pca_timeout_cnt_19_h));
    wire pca_timeout_cnt_18_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_18_0_3 (.F(pca_timeout_cnt_18_h), .I0(timeout_cnt[18]));
    wire pca_timeout_cnt_18_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_18_1_3 (.F(pca_timeout_cnt_18_h1), .I0(pca_timeout_cnt_18_h));
    wire pca_timeout_cnt_18_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_18_2_3 (.F(pca_timeout_cnt_18_h2), .I0(pca_timeout_cnt_18_h1));
    wire pca_timeout_cnt_17_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_17_0_3 (.F(pca_timeout_cnt_17_h), .I0(timeout_cnt[17]));
    wire pca_timeout_cnt_17_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_17_1_3 (.F(pca_timeout_cnt_17_h1), .I0(pca_timeout_cnt_17_h));
    wire pca_timeout_cnt_17_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_17_2_3 (.F(pca_timeout_cnt_17_h2), .I0(pca_timeout_cnt_17_h1));
    wire pca_timeout_cnt_16_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_16_0_3 (.F(pca_timeout_cnt_16_h), .I0(timeout_cnt[16]));
    wire pca_timeout_cnt_16_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_16_1_3 (.F(pca_timeout_cnt_16_h1), .I0(pca_timeout_cnt_16_h));
    wire pca_timeout_cnt_16_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_16_2_3 (.F(pca_timeout_cnt_16_h2), .I0(pca_timeout_cnt_16_h1));
    wire pca_timeout_cnt_15_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_15_0_3 (.F(pca_timeout_cnt_15_h), .I0(timeout_cnt[15]));
    wire pca_timeout_cnt_15_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_15_1_3 (.F(pca_timeout_cnt_15_h1), .I0(pca_timeout_cnt_15_h));
    wire pca_timeout_cnt_15_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_15_2_3 (.F(pca_timeout_cnt_15_h2), .I0(pca_timeout_cnt_15_h1));
    wire pca_timeout_cnt_14_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_14_0_3 (.F(pca_timeout_cnt_14_h), .I0(timeout_cnt[14]));
    wire pca_timeout_cnt_14_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_14_1_3 (.F(pca_timeout_cnt_14_h1), .I0(pca_timeout_cnt_14_h));
    wire pca_timeout_cnt_14_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_14_2_3 (.F(pca_timeout_cnt_14_h2), .I0(pca_timeout_cnt_14_h1));
    wire pca_timeout_cnt_13_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_13_0_7 (.F(pca_timeout_cnt_13_h), .I0(timeout_cnt[13]));
    wire pca_timeout_cnt_13_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_13_1_7 (.F(pca_timeout_cnt_13_h1), .I0(pca_timeout_cnt_13_h));
    wire pca_timeout_cnt_13_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_13_2_7 (.F(pca_timeout_cnt_13_h2), .I0(pca_timeout_cnt_13_h1));
    wire pca_timeout_cnt_13_h3;
    LUT1 #(.INIT(2'h2)) timeout_cnt_13_3_7 (.F(pca_timeout_cnt_13_h3), .I0(pca_timeout_cnt_13_h2));
    wire pca_timeout_cnt_13_h4;
    LUT1 #(.INIT(2'h2)) timeout_cnt_13_4_7 (.F(pca_timeout_cnt_13_h4), .I0(pca_timeout_cnt_13_h3));
    wire pca_timeout_cnt_13_h5;
    LUT1 #(.INIT(2'h2)) timeout_cnt_13_5_7 (.F(pca_timeout_cnt_13_h5), .I0(pca_timeout_cnt_13_h4));
    wire pca_timeout_cnt_13_h6;
    LUT1 #(.INIT(2'h2)) timeout_cnt_13_6_7 (.F(pca_timeout_cnt_13_h6), .I0(pca_timeout_cnt_13_h5));
    wire pca_timeout_cnt_12_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_12_0_5 (.F(pca_timeout_cnt_12_h), .I0(timeout_cnt[12]));
    wire pca_timeout_cnt_12_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_12_1_5 (.F(pca_timeout_cnt_12_h1), .I0(pca_timeout_cnt_12_h));
    wire pca_timeout_cnt_12_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_12_2_5 (.F(pca_timeout_cnt_12_h2), .I0(pca_timeout_cnt_12_h1));
    wire pca_timeout_cnt_12_h3;
    LUT1 #(.INIT(2'h2)) timeout_cnt_12_3_5 (.F(pca_timeout_cnt_12_h3), .I0(pca_timeout_cnt_12_h2));
    wire pca_timeout_cnt_12_h4;
    LUT1 #(.INIT(2'h2)) timeout_cnt_12_4_5 (.F(pca_timeout_cnt_12_h4), .I0(pca_timeout_cnt_12_h3));
    wire pca_timeout_cnt_11_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_11_0_3 (.F(pca_timeout_cnt_11_h), .I0(timeout_cnt[11]));
    wire pca_timeout_cnt_11_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_11_1_3 (.F(pca_timeout_cnt_11_h1), .I0(pca_timeout_cnt_11_h));
    wire pca_timeout_cnt_11_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_11_2_3 (.F(pca_timeout_cnt_11_h2), .I0(pca_timeout_cnt_11_h1));
    wire pca_timeout_cnt_10_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_10_0_3 (.F(pca_timeout_cnt_10_h), .I0(timeout_cnt[10]));
    wire pca_timeout_cnt_10_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_10_1_3 (.F(pca_timeout_cnt_10_h1), .I0(pca_timeout_cnt_10_h));
    wire pca_timeout_cnt_10_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_10_2_3 (.F(pca_timeout_cnt_10_h2), .I0(pca_timeout_cnt_10_h1));
    wire pca_timeout_cnt_9_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_9_0_3 (.F(pca_timeout_cnt_9_h), .I0(timeout_cnt[9]));
    wire pca_timeout_cnt_9_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_9_1_3 (.F(pca_timeout_cnt_9_h1), .I0(pca_timeout_cnt_9_h));
    wire pca_timeout_cnt_9_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_9_2_3 (.F(pca_timeout_cnt_9_h2), .I0(pca_timeout_cnt_9_h1));
    wire pca_timeout_cnt_8_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_8_0_3 (.F(pca_timeout_cnt_8_h), .I0(timeout_cnt[8]));
    wire pca_timeout_cnt_8_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_8_1_3 (.F(pca_timeout_cnt_8_h1), .I0(pca_timeout_cnt_8_h));
    wire pca_timeout_cnt_8_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_8_2_3 (.F(pca_timeout_cnt_8_h2), .I0(pca_timeout_cnt_8_h1));
    wire pca_timeout_cnt_7_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_7_0_3 (.F(pca_timeout_cnt_7_h), .I0(timeout_cnt[7]));
    wire pca_timeout_cnt_7_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_7_1_3 (.F(pca_timeout_cnt_7_h1), .I0(pca_timeout_cnt_7_h));
    wire pca_timeout_cnt_7_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_7_2_3 (.F(pca_timeout_cnt_7_h2), .I0(pca_timeout_cnt_7_h1));
    wire pca_timeout_cnt_6_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_6_0_3 (.F(pca_timeout_cnt_6_h), .I0(timeout_cnt[6]));
    wire pca_timeout_cnt_6_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_6_1_3 (.F(pca_timeout_cnt_6_h1), .I0(pca_timeout_cnt_6_h));
    wire pca_timeout_cnt_6_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_6_2_3 (.F(pca_timeout_cnt_6_h2), .I0(pca_timeout_cnt_6_h1));
    wire pca_timeout_cnt_5_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_5_0_3 (.F(pca_timeout_cnt_5_h), .I0(timeout_cnt[5]));
    wire pca_timeout_cnt_5_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_5_1_3 (.F(pca_timeout_cnt_5_h1), .I0(pca_timeout_cnt_5_h));
    wire pca_timeout_cnt_5_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_5_2_3 (.F(pca_timeout_cnt_5_h2), .I0(pca_timeout_cnt_5_h1));
    wire pca_timeout_cnt_4_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_4_0_3 (.F(pca_timeout_cnt_4_h), .I0(timeout_cnt[4]));
    wire pca_timeout_cnt_4_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_4_1_3 (.F(pca_timeout_cnt_4_h1), .I0(pca_timeout_cnt_4_h));
    wire pca_timeout_cnt_4_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_4_2_3 (.F(pca_timeout_cnt_4_h2), .I0(pca_timeout_cnt_4_h1));
    wire pca_timeout_cnt_3_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_3_0_3 (.F(pca_timeout_cnt_3_h), .I0(timeout_cnt[3]));
    wire pca_timeout_cnt_3_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_3_1_3 (.F(pca_timeout_cnt_3_h1), .I0(pca_timeout_cnt_3_h));
    wire pca_timeout_cnt_3_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_3_2_3 (.F(pca_timeout_cnt_3_h2), .I0(pca_timeout_cnt_3_h1));
    wire pca_timeout_cnt_2_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_2_0_3 (.F(pca_timeout_cnt_2_h), .I0(timeout_cnt[2]));
    wire pca_timeout_cnt_2_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_2_1_3 (.F(pca_timeout_cnt_2_h1), .I0(pca_timeout_cnt_2_h));
    wire pca_timeout_cnt_2_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_2_2_3 (.F(pca_timeout_cnt_2_h2), .I0(pca_timeout_cnt_2_h1));
    wire pca_timeout_cnt_1_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_1_0_3 (.F(pca_timeout_cnt_1_h), .I0(timeout_cnt[1]));
    wire pca_timeout_cnt_1_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_1_1_3 (.F(pca_timeout_cnt_1_h1), .I0(pca_timeout_cnt_1_h));
    wire pca_timeout_cnt_1_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_1_2_3 (.F(pca_timeout_cnt_1_h2), .I0(pca_timeout_cnt_1_h1));
    wire pca_timeout_cnt_0_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_0_0_3 (.F(pca_timeout_cnt_0_h), .I0(timeout_cnt[0]));
    wire pca_timeout_cnt_0_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_0_1_3 (.F(pca_timeout_cnt_0_h1), .I0(pca_timeout_cnt_0_h));
    wire pca_timeout_cnt_0_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_0_2_3 (.F(pca_timeout_cnt_0_h2), .I0(pca_timeout_cnt_0_h1));
    wire pca_ack_hold_0_h;
    LUT1 #(.INIT(2'h2)) ack_hold_0_0_3 (.F(pca_ack_hold_0_h), .I0(ack_hold));
    wire pca_ack_hold_0_h1;
    LUT1 #(.INIT(2'h2)) ack_hold_0_1_3 (.F(pca_ack_hold_0_h1), .I0(pca_ack_hold_0_h));
    wire pca_ack_hold_0_h2;
    LUT1 #(.INIT(2'h2)) ack_hold_0_2_3 (.F(pca_ack_hold_0_h2), .I0(pca_ack_hold_0_h1));
    wire pca_sda_q_0_h;
    LUT1 #(.INIT(2'h2)) sda_q_0_0_3 (.F(pca_sda_q_0_h), .I0(sda_q));
    wire pca_sda_q_0_h1;
    LUT1 #(.INIT(2'h2)) sda_q_0_1_3 (.F(pca_sda_q_0_h1), .I0(pca_sda_q_0_h));
    wire pca_sda_q_0_h2;
    LUT1 #(.INIT(2'h2)) sda_q_0_2_3 (.F(pca_sda_q_0_h2), .I0(pca_sda_q_0_h1));
    wire pca_sda_low_r_0_h;
    LUT1 #(.INIT(2'h2)) sda_low_r_0_0_3 (.F(pca_sda_low_r_0_h), .I0(sda_low_r));
    wire pca_sda_low_r_0_h1;
    LUT1 #(.INIT(2'h2)) sda_low_r_0_1_3 (.F(pca_sda_low_r_0_h1), .I0(pca_sda_low_r_0_h));
    wire pca_sda_low_r_0_h2;
    LUT1 #(.INIT(2'h2)) sda_low_r_0_2_3 (.F(pca_sda_low_r_0_h2), .I0(pca_sda_low_r_0_h1));
    // PCA sda_low_r identity chain (sda_low_r -> sda_low_pipe); the final
    // leg is regenerated. Combinational identity only; the pipe's 1-clk
    // latency is unchanged.
    wire pca_sda_low_r_0_h3;
    LUT1 #(.INIT(2'h2)) sda_low_r_0_3_3 (.F(pca_sda_low_r_0_h3), .I0(pca_sda_low_r_0_h2));
    wire pca_sda_low_r_0_h4;
    LUT1 #(.INIT(2'h2)) sda_low_r_0_4_3 (.F(pca_sda_low_r_0_h4), .I0(pca_sda_low_r_0_h3));
    wire pca_sda_low_r_0_h5;
    LUT1 #(.INIT(2'h2)) sda_low_r_0_5_3 (.F(pca_sda_low_r_0_h5), .I0(pca_sda_low_r_0_h4));
    wire pca_addr_match_0_h;
    LUT1 #(.INIT(2'h2)) addr_match_0_0_3 (.F(pca_addr_match_0_h), .I0(addr_match));
    wire pca_addr_match_0_h1;
    LUT1 #(.INIT(2'h2)) addr_match_0_1_3 (.F(pca_addr_match_0_h1), .I0(pca_addr_match_0_h));
    wire pca_addr_match_0_h2;
    LUT1 #(.INIT(2'h2)) addr_match_0_2_3 (.F(pca_addr_match_0_h2), .I0(pca_addr_match_0_h1));
    wire pca_cur_rw_0_h;
    LUT1 #(.INIT(2'h2)) cur_rw_0_0_3 (.F(pca_cur_rw_0_h), .I0(cur_rw));
    wire pca_cur_rw_0_h1;
    LUT1 #(.INIT(2'h2)) cur_rw_0_1_3 (.F(pca_cur_rw_0_h1), .I0(pca_cur_rw_0_h));
    wire pca_cur_rw_0_h2;
    LUT1 #(.INIT(2'h2)) cur_rw_0_2_3 (.F(pca_cur_rw_0_h2), .I0(pca_cur_rw_0_h1));
    wire pca_cur_addr_6_h;
    LUT1 #(.INIT(2'h2)) cur_addr_6_0_3 (.F(pca_cur_addr_6_h), .I0(cur_addr[6]));
    wire pca_cur_addr_6_h1;
    LUT1 #(.INIT(2'h2)) cur_addr_6_1_3 (.F(pca_cur_addr_6_h1), .I0(pca_cur_addr_6_h));
    wire pca_cur_addr_6_h2;
    LUT1 #(.INIT(2'h2)) cur_addr_6_2_3 (.F(pca_cur_addr_6_h2), .I0(pca_cur_addr_6_h1));
    wire pca_cur_addr_5_h;
    LUT1 #(.INIT(2'h2)) cur_addr_5_0_3 (.F(pca_cur_addr_5_h), .I0(cur_addr[5]));
    wire pca_cur_addr_5_h1;
    LUT1 #(.INIT(2'h2)) cur_addr_5_1_3 (.F(pca_cur_addr_5_h1), .I0(pca_cur_addr_5_h));
    wire pca_cur_addr_5_h2;
    LUT1 #(.INIT(2'h2)) cur_addr_5_2_3 (.F(pca_cur_addr_5_h2), .I0(pca_cur_addr_5_h1));
    wire pca_cur_addr_4_h;
    LUT1 #(.INIT(2'h2)) cur_addr_4_0_4 (.F(pca_cur_addr_4_h), .I0(cur_addr[4]));
    wire pca_cur_addr_4_h1;
    LUT1 #(.INIT(2'h2)) cur_addr_4_1_4 (.F(pca_cur_addr_4_h1), .I0(pca_cur_addr_4_h));
    wire pca_cur_addr_4_h2;
    LUT1 #(.INIT(2'h2)) cur_addr_4_2_4 (.F(pca_cur_addr_4_h2), .I0(pca_cur_addr_4_h1));
    wire pca_cur_addr_4_h3;
    LUT1 #(.INIT(2'h2)) cur_addr_4_3_4 (.F(pca_cur_addr_4_h3), .I0(pca_cur_addr_4_h2));
    wire pca_cur_addr_3_h;
    LUT1 #(.INIT(2'h2)) cur_addr_3_0_3 (.F(pca_cur_addr_3_h), .I0(cur_addr[3]));
    wire pca_cur_addr_3_h1;
    LUT1 #(.INIT(2'h2)) cur_addr_3_1_3 (.F(pca_cur_addr_3_h1), .I0(pca_cur_addr_3_h));
    wire pca_cur_addr_3_h2;
    LUT1 #(.INIT(2'h2)) cur_addr_3_2_3 (.F(pca_cur_addr_3_h2), .I0(pca_cur_addr_3_h1));
    wire pca_cur_addr_2_h;
    LUT1 #(.INIT(2'h2)) cur_addr_2_0_3 (.F(pca_cur_addr_2_h), .I0(cur_addr[2]));
    wire pca_cur_addr_2_h1;
    LUT1 #(.INIT(2'h2)) cur_addr_2_1_3 (.F(pca_cur_addr_2_h1), .I0(pca_cur_addr_2_h));
    wire pca_cur_addr_2_h2;
    LUT1 #(.INIT(2'h2)) cur_addr_2_2_3 (.F(pca_cur_addr_2_h2), .I0(pca_cur_addr_2_h1));
    wire pca_cur_addr_1_h;
    LUT1 #(.INIT(2'h2)) cur_addr_1_0_3 (.F(pca_cur_addr_1_h), .I0(cur_addr[1]));
    wire pca_cur_addr_1_h1;
    LUT1 #(.INIT(2'h2)) cur_addr_1_1_3 (.F(pca_cur_addr_1_h1), .I0(pca_cur_addr_1_h));
    wire pca_cur_addr_1_h2;
    LUT1 #(.INIT(2'h2)) cur_addr_1_2_3 (.F(pca_cur_addr_1_h2), .I0(pca_cur_addr_1_h1));
    wire pca_cur_addr_0_h;
    LUT1 #(.INIT(2'h2)) cur_addr_0_0_3 (.F(pca_cur_addr_0_h), .I0(cur_addr[0]));
    wire pca_cur_addr_0_h1;
    LUT1 #(.INIT(2'h2)) cur_addr_0_1_3 (.F(pca_cur_addr_0_h1), .I0(pca_cur_addr_0_h));
    wire pca_cur_addr_0_h2;
    LUT1 #(.INIT(2'h2)) cur_addr_0_2_3 (.F(pca_cur_addr_0_h2), .I0(pca_cur_addr_0_h1));
    wire pca_tx_bit_2_h;
    LUT1 #(.INIT(2'h2)) tx_bit_2_0_3 (.F(pca_tx_bit_2_h), .I0(tx_bit[2]));
    wire pca_tx_bit_2_h1;
    LUT1 #(.INIT(2'h2)) tx_bit_2_1_3 (.F(pca_tx_bit_2_h1), .I0(pca_tx_bit_2_h));
    wire pca_tx_bit_2_h2;
    LUT1 #(.INIT(2'h2)) tx_bit_2_2_3 (.F(pca_tx_bit_2_h2), .I0(pca_tx_bit_2_h1));
    wire pca_tx_bit_1_h;
    LUT1 #(.INIT(2'h2)) tx_bit_1_0_3 (.F(pca_tx_bit_1_h), .I0(tx_bit[1]));
    wire pca_tx_bit_1_h1;
    LUT1 #(.INIT(2'h2)) tx_bit_1_1_3 (.F(pca_tx_bit_1_h1), .I0(pca_tx_bit_1_h));
    wire pca_tx_bit_1_h2;
    LUT1 #(.INIT(2'h2)) tx_bit_1_2_3 (.F(pca_tx_bit_1_h2), .I0(pca_tx_bit_1_h1));
    wire pca_tx_bit_0_h;
    LUT1 #(.INIT(2'h2)) tx_bit_0_0_3 (.F(pca_tx_bit_0_h), .I0(tx_bit[0]));
    wire pca_tx_bit_0_h1;
    LUT1 #(.INIT(2'h2)) tx_bit_0_1_3 (.F(pca_tx_bit_0_h1), .I0(pca_tx_bit_0_h));
    wire pca_tx_bit_0_h2;
    LUT1 #(.INIT(2'h2)) tx_bit_0_2_3 (.F(pca_tx_bit_0_h2), .I0(pca_tx_bit_0_h1));
    wire pca_bitcnt_3_h;
    LUT1 #(.INIT(2'h2)) bitcnt_3_0_3 (.F(pca_bitcnt_3_h), .I0(bitcnt[3]));
    wire pca_bitcnt_3_h1;
    LUT1 #(.INIT(2'h2)) bitcnt_3_1_3 (.F(pca_bitcnt_3_h1), .I0(pca_bitcnt_3_h));
    wire pca_bitcnt_3_h2;
    LUT1 #(.INIT(2'h2)) bitcnt_3_2_3 (.F(pca_bitcnt_3_h2), .I0(pca_bitcnt_3_h1));
    wire pca_bitcnt_2_h;
    LUT1 #(.INIT(2'h2)) bitcnt_2_0_3 (.F(pca_bitcnt_2_h), .I0(bitcnt[2]));
    wire pca_bitcnt_2_h1;
    LUT1 #(.INIT(2'h2)) bitcnt_2_1_3 (.F(pca_bitcnt_2_h1), .I0(pca_bitcnt_2_h));
    wire pca_bitcnt_2_h2;
    LUT1 #(.INIT(2'h2)) bitcnt_2_2_3 (.F(pca_bitcnt_2_h2), .I0(pca_bitcnt_2_h1));
    wire pca_bitcnt_1_h;
    LUT1 #(.INIT(2'h2)) bitcnt_1_0_3 (.F(pca_bitcnt_1_h), .I0(bitcnt[1]));
    wire pca_bitcnt_1_h1;
    LUT1 #(.INIT(2'h2)) bitcnt_1_1_3 (.F(pca_bitcnt_1_h1), .I0(pca_bitcnt_1_h));
    wire pca_bitcnt_1_h2;
    LUT1 #(.INIT(2'h2)) bitcnt_1_2_3 (.F(pca_bitcnt_1_h2), .I0(pca_bitcnt_1_h1));
    wire pca_bitcnt_0_h;
    LUT1 #(.INIT(2'h2)) bitcnt_0_0_3 (.F(pca_bitcnt_0_h), .I0(bitcnt[0]));
    wire pca_bitcnt_0_h1;
    LUT1 #(.INIT(2'h2)) bitcnt_0_1_3 (.F(pca_bitcnt_0_h1), .I0(pca_bitcnt_0_h));
    wire pca_bitcnt_0_h2;
    LUT1 #(.INIT(2'h2)) bitcnt_0_2_3 (.F(pca_bitcnt_0_h2), .I0(pca_bitcnt_0_h1));
    wire pca_tx_shift_7_h;
    LUT1 #(.INIT(2'h2)) tx_shift_7_0_3 (.F(pca_tx_shift_7_h), .I0(tx_shift[7]));
    wire pca_tx_shift_7_h1;
    LUT1 #(.INIT(2'h2)) tx_shift_7_1_3 (.F(pca_tx_shift_7_h1), .I0(pca_tx_shift_7_h));
    wire pca_tx_shift_7_h2;
    LUT1 #(.INIT(2'h2)) tx_shift_7_2_3 (.F(pca_tx_shift_7_h2), .I0(pca_tx_shift_7_h1));
    wire pca_tx_shift_6_h;
    LUT1 #(.INIT(2'h2)) tx_shift_6_0_3 (.F(pca_tx_shift_6_h), .I0(tx_shift[6]));
    wire pca_tx_shift_6_h1;
    LUT1 #(.INIT(2'h2)) tx_shift_6_1_3 (.F(pca_tx_shift_6_h1), .I0(pca_tx_shift_6_h));
    wire pca_tx_shift_6_h2;
    LUT1 #(.INIT(2'h2)) tx_shift_6_2_3 (.F(pca_tx_shift_6_h2), .I0(pca_tx_shift_6_h1));
    wire pca_tx_shift_5_h;
    LUT1 #(.INIT(2'h2)) tx_shift_5_0_3 (.F(pca_tx_shift_5_h), .I0(tx_shift[5]));
    wire pca_tx_shift_5_h1;
    LUT1 #(.INIT(2'h2)) tx_shift_5_1_3 (.F(pca_tx_shift_5_h1), .I0(pca_tx_shift_5_h));
    wire pca_tx_shift_5_h2;
    LUT1 #(.INIT(2'h2)) tx_shift_5_2_3 (.F(pca_tx_shift_5_h2), .I0(pca_tx_shift_5_h1));
    wire pca_tx_shift_4_h;
    LUT1 #(.INIT(2'h2)) tx_shift_4_0_3 (.F(pca_tx_shift_4_h), .I0(tx_shift[4]));
    wire pca_tx_shift_4_h1;
    LUT1 #(.INIT(2'h2)) tx_shift_4_1_3 (.F(pca_tx_shift_4_h1), .I0(pca_tx_shift_4_h));
    wire pca_tx_shift_4_h2;
    LUT1 #(.INIT(2'h2)) tx_shift_4_2_3 (.F(pca_tx_shift_4_h2), .I0(pca_tx_shift_4_h1));
    wire pca_tx_shift_3_h;
    LUT1 #(.INIT(2'h2)) tx_shift_3_0_3 (.F(pca_tx_shift_3_h), .I0(tx_shift[3]));
    wire pca_tx_shift_3_h1;
    LUT1 #(.INIT(2'h2)) tx_shift_3_1_3 (.F(pca_tx_shift_3_h1), .I0(pca_tx_shift_3_h));
    wire pca_tx_shift_3_h2;
    LUT1 #(.INIT(2'h2)) tx_shift_3_2_3 (.F(pca_tx_shift_3_h2), .I0(pca_tx_shift_3_h1));
    wire pca_tx_shift_2_h;
    LUT1 #(.INIT(2'h2)) tx_shift_2_0_3 (.F(pca_tx_shift_2_h), .I0(tx_shift[2]));
    wire pca_tx_shift_2_h1;
    LUT1 #(.INIT(2'h2)) tx_shift_2_1_3 (.F(pca_tx_shift_2_h1), .I0(pca_tx_shift_2_h));
    wire pca_tx_shift_2_h2;
    LUT1 #(.INIT(2'h2)) tx_shift_2_2_3 (.F(pca_tx_shift_2_h2), .I0(pca_tx_shift_2_h1));
    wire pca_tx_shift_1_h;
    LUT1 #(.INIT(2'h2)) tx_shift_1_0_3 (.F(pca_tx_shift_1_h), .I0(tx_shift[1]));
    wire pca_tx_shift_1_h1;
    LUT1 #(.INIT(2'h2)) tx_shift_1_1_3 (.F(pca_tx_shift_1_h1), .I0(pca_tx_shift_1_h));
    wire pca_tx_shift_1_h2;
    LUT1 #(.INIT(2'h2)) tx_shift_1_2_3 (.F(pca_tx_shift_1_h2), .I0(pca_tx_shift_1_h1));
    wire pca_tx_shift_0_h;
    LUT1 #(.INIT(2'h2)) tx_shift_0_1_3 (.F(pca_tx_shift_0_h), .I0(tx_shift_0_h));
    wire pca_tx_shift_0_h2;
    LUT1 #(.INIT(2'h2)) tx_shift_0_2_3 (.F(pca_tx_shift_0_h2), .I0(pca_tx_shift_0_h));
    wire pca_rx_byte_7_h;
    LUT1 #(.INIT(2'h2)) rx_byte_7_0_3 (.F(pca_rx_byte_7_h), .I0(rx_byte[7]));
    wire pca_rx_byte_7_h1;
    LUT1 #(.INIT(2'h2)) rx_byte_7_1_3 (.F(pca_rx_byte_7_h1), .I0(pca_rx_byte_7_h));
    wire pca_rx_byte_7_h2;
    LUT1 #(.INIT(2'h2)) rx_byte_7_2_3 (.F(pca_rx_byte_7_h2), .I0(pca_rx_byte_7_h1));
    wire pca_rx_byte_6_h;
    LUT1 #(.INIT(2'h2)) rx_byte_6_1_3 (.F(pca_rx_byte_6_h), .I0(rx_byte_6_h));
    wire pca_rx_byte_6_h2;
    LUT1 #(.INIT(2'h2)) rx_byte_6_2_3 (.F(pca_rx_byte_6_h2), .I0(pca_rx_byte_6_h));
    wire pca_rx_byte_5_h;
    LUT1 #(.INIT(2'h2)) rx_byte_5_0_3 (.F(pca_rx_byte_5_h), .I0(rx_byte[5]));
    wire pca_rx_byte_5_h1;
    LUT1 #(.INIT(2'h2)) rx_byte_5_1_3 (.F(pca_rx_byte_5_h1), .I0(pca_rx_byte_5_h));
    wire pca_rx_byte_5_h2;
    LUT1 #(.INIT(2'h2)) rx_byte_5_2_3 (.F(pca_rx_byte_5_h2), .I0(pca_rx_byte_5_h1));
    wire pca_rx_byte_4_h;
    LUT1 #(.INIT(2'h2)) rx_byte_4_1_3 (.F(pca_rx_byte_4_h), .I0(rx_byte_4_h));
    wire pca_rx_byte_4_h2;
    LUT1 #(.INIT(2'h2)) rx_byte_4_2_3 (.F(pca_rx_byte_4_h2), .I0(pca_rx_byte_4_h));
    wire pca_rx_byte_3_h;
    LUT1 #(.INIT(2'h2)) rx_byte_3_0_3 (.F(pca_rx_byte_3_h), .I0(rx_byte[3]));
    wire pca_rx_byte_3_h1;
    LUT1 #(.INIT(2'h2)) rx_byte_3_1_3 (.F(pca_rx_byte_3_h1), .I0(pca_rx_byte_3_h));
    wire pca_rx_byte_3_h2;
    LUT1 #(.INIT(2'h2)) rx_byte_3_2_3 (.F(pca_rx_byte_3_h2), .I0(pca_rx_byte_3_h1));
    wire pca_rx_byte_2_h;
    LUT1 #(.INIT(2'h2)) rx_byte_2_0_3 (.F(pca_rx_byte_2_h), .I0(rx_byte[2]));
    wire pca_rx_byte_2_h1;
    LUT1 #(.INIT(2'h2)) rx_byte_2_1_3 (.F(pca_rx_byte_2_h1), .I0(pca_rx_byte_2_h));
    wire pca_rx_byte_2_h2;
    LUT1 #(.INIT(2'h2)) rx_byte_2_2_3 (.F(pca_rx_byte_2_h2), .I0(pca_rx_byte_2_h1));
    wire pca_rx_byte_1_h;
    LUT1 #(.INIT(2'h2)) rx_byte_1_1_3 (.F(pca_rx_byte_1_h), .I0(rx_byte_1_h));
    wire pca_rx_byte_1_h2;
    LUT1 #(.INIT(2'h2)) rx_byte_1_2_3 (.F(pca_rx_byte_1_h2), .I0(pca_rx_byte_1_h));
    wire pca_rx_byte_0_h;
    LUT1 #(.INIT(2'h2)) rx_byte_0_0_3 (.F(pca_rx_byte_0_h), .I0(rx_byte[0]));
    wire pca_rx_byte_0_h1;
    LUT1 #(.INIT(2'h2)) rx_byte_0_1_3 (.F(pca_rx_byte_0_h1), .I0(pca_rx_byte_0_h));
    wire pca_rx_byte_0_h2;
    LUT1 #(.INIT(2'h2)) rx_byte_0_2_3 (.F(pca_rx_byte_0_h2), .I0(pca_rx_byte_0_h1));
    wire pca_shift_7_h;
    LUT1 #(.INIT(2'h2)) shift_7_0_3 (.F(pca_shift_7_h), .I0(shift[7]));
    wire pca_shift_7_h1;
    LUT1 #(.INIT(2'h2)) shift_7_1_3 (.F(pca_shift_7_h1), .I0(pca_shift_7_h));
    wire pca_shift_7_h2;
    LUT1 #(.INIT(2'h2)) shift_7_2_3 (.F(pca_shift_7_h2), .I0(pca_shift_7_h1));
    wire pca_shift_6_h;
    LUT1 #(.INIT(2'h2)) shift_6_0_5 (.F(pca_shift_6_h), .I0(shift[6]));
    wire pca_shift_6_h1;
    LUT1 #(.INIT(2'h2)) shift_6_1_5 (.F(pca_shift_6_h1), .I0(pca_shift_6_h));
    wire pca_shift_6_h2;
    LUT1 #(.INIT(2'h2)) shift_6_2_5 (.F(pca_shift_6_h2), .I0(pca_shift_6_h1));
    wire pca_shift_6_h3;
    LUT1 #(.INIT(2'h2)) shift_6_3_5 (.F(pca_shift_6_h3), .I0(pca_shift_6_h2));
    wire pca_shift_6_h4;
    LUT1 #(.INIT(2'h2)) shift_6_4_5 (.F(pca_shift_6_h4), .I0(pca_shift_6_h3));
    wire pca_shift_5_h;
    LUT1 #(.INIT(2'h2)) shift_5_0_4 (.F(pca_shift_5_h), .I0(shift[5]));
    wire pca_shift_5_h1;
    LUT1 #(.INIT(2'h2)) shift_5_1_4 (.F(pca_shift_5_h1), .I0(pca_shift_5_h));
    wire pca_shift_5_h2;
    LUT1 #(.INIT(2'h2)) shift_5_2_4 (.F(pca_shift_5_h2), .I0(pca_shift_5_h1));
    wire pca_shift_5_h3;
    LUT1 #(.INIT(2'h2)) shift_5_3_4 (.F(pca_shift_5_h3), .I0(pca_shift_5_h2));
    wire pca_shift_4_h;
    LUT1 #(.INIT(2'h2)) shift_4_0_4 (.F(pca_shift_4_h), .I0(shift[4]));
    wire pca_shift_4_h1;
    LUT1 #(.INIT(2'h2)) shift_4_1_4 (.F(pca_shift_4_h1), .I0(pca_shift_4_h));
    wire pca_shift_4_h2;
    LUT1 #(.INIT(2'h2)) shift_4_2_4 (.F(pca_shift_4_h2), .I0(pca_shift_4_h1));
    wire pca_shift_4_h3;
    LUT1 #(.INIT(2'h2)) shift_4_3_4 (.F(pca_shift_4_h3), .I0(pca_shift_4_h2));
    wire pca_shift_3_h;
    LUT1 #(.INIT(2'h2)) shift_3_0_4 (.F(pca_shift_3_h), .I0(shift[3]));
    wire pca_shift_3_h1;
    LUT1 #(.INIT(2'h2)) shift_3_1_4 (.F(pca_shift_3_h1), .I0(pca_shift_3_h));
    wire pca_shift_3_h2;
    LUT1 #(.INIT(2'h2)) shift_3_2_4 (.F(pca_shift_3_h2), .I0(pca_shift_3_h1));
    wire pca_shift_3_h3;
    LUT1 #(.INIT(2'h2)) shift_3_3_4 (.F(pca_shift_3_h3), .I0(pca_shift_3_h2));
    wire pca_shift_2_h;
    LUT1 #(.INIT(2'h2)) shift_2_0_5 (.F(pca_shift_2_h), .I0(shift[2]));
    wire pca_shift_2_h1;
    LUT1 #(.INIT(2'h2)) shift_2_1_5 (.F(pca_shift_2_h1), .I0(pca_shift_2_h));
    wire pca_shift_2_h2;
    LUT1 #(.INIT(2'h2)) shift_2_2_5 (.F(pca_shift_2_h2), .I0(pca_shift_2_h1));
    wire pca_shift_2_h3;
    LUT1 #(.INIT(2'h2)) shift_2_3_5 (.F(pca_shift_2_h3), .I0(pca_shift_2_h2));
    wire pca_shift_2_h4;
    LUT1 #(.INIT(2'h2)) shift_2_4_5 (.F(pca_shift_2_h4), .I0(pca_shift_2_h3));
    wire pca_shift_1_h;
    LUT1 #(.INIT(2'h2)) shift_1_1_3 (.F(pca_shift_1_h), .I0(shift_1_h));
    wire pca_shift_1_h2;
    LUT1 #(.INIT(2'h2)) shift_1_2_3 (.F(pca_shift_1_h2), .I0(pca_shift_1_h));
    wire pca_shift_0_h;
    LUT1 #(.INIT(2'h2)) shift_0_0_3 (.F(pca_shift_0_h), .I0(shift[0]));
    wire pca_shift_0_h1;
    LUT1 #(.INIT(2'h2)) shift_0_1_3 (.F(pca_shift_0_h1), .I0(pca_shift_0_h));
    wire pca_shift_0_h2;
    LUT1 #(.INIT(2'h2)) shift_0_2_3 (.F(pca_shift_0_h2), .I0(pca_shift_0_h1));
    wire pca_sda_hist_2_h;
    LUT1 #(.INIT(2'h2)) sda_hist_2_1_3 (.F(pca_sda_hist_2_h), .I0(sda_hist_2_h));
    wire pca_sda_hist_2_h2;
    LUT1 #(.INIT(2'h2)) sda_hist_2_2_3 (.F(pca_sda_hist_2_h2), .I0(pca_sda_hist_2_h));
    wire pca_sda_hist_1_h;
    LUT1 #(.INIT(2'h2)) sda_hist_1_0_3 (.F(pca_sda_hist_1_h), .I0(sda_hist[1]));
    wire pca_sda_hist_1_h1;
    LUT1 #(.INIT(2'h2)) sda_hist_1_1_3 (.F(pca_sda_hist_1_h1), .I0(pca_sda_hist_1_h));
    wire pca_sda_hist_1_h2;
    LUT1 #(.INIT(2'h2)) sda_hist_1_2_3 (.F(pca_sda_hist_1_h2), .I0(pca_sda_hist_1_h1));
    wire pca_sda_hist_0_h;
    LUT1 #(.INIT(2'h2)) sda_hist_0_0_3 (.F(pca_sda_hist_0_h), .I0(sda_hist[0]));
    wire pca_sda_hist_0_h1;
    LUT1 #(.INIT(2'h2)) sda_hist_0_1_3 (.F(pca_sda_hist_0_h1), .I0(pca_sda_hist_0_h));
    wire pca_sda_hist_0_h2;
    LUT1 #(.INIT(2'h2)) sda_hist_0_2_3 (.F(pca_sda_hist_0_h2), .I0(pca_sda_hist_0_h1));
    wire pca_scl_hist_2_h;
    LUT1 #(.INIT(2'h2)) scl_hist_2_0_3 (.F(pca_scl_hist_2_h), .I0(scl_hist[2]));
    wire pca_scl_hist_2_h1;
    LUT1 #(.INIT(2'h2)) scl_hist_2_1_3 (.F(pca_scl_hist_2_h1), .I0(pca_scl_hist_2_h));
    wire pca_scl_hist_2_h2;
    LUT1 #(.INIT(2'h2)) scl_hist_2_2_3 (.F(pca_scl_hist_2_h2), .I0(pca_scl_hist_2_h1));
    wire pca_scl_hist_1_h;
    LUT1 #(.INIT(2'h2)) scl_hist_1_0_3 (.F(pca_scl_hist_1_h), .I0(scl_hist[1]));
    wire pca_scl_hist_1_h1;
    LUT1 #(.INIT(2'h2)) scl_hist_1_1_3 (.F(pca_scl_hist_1_h1), .I0(pca_scl_hist_1_h));
    wire pca_scl_hist_1_h2;
    LUT1 #(.INIT(2'h2)) scl_hist_1_2_3 (.F(pca_scl_hist_1_h2), .I0(pca_scl_hist_1_h1));
    wire pca_scl_hist_0_h;
    LUT1 #(.INIT(2'h2)) scl_hist_0_0_3 (.F(pca_scl_hist_0_h), .I0(scl_hist[0]));
    wire pca_scl_hist_0_h1;
    LUT1 #(.INIT(2'h2)) scl_hist_0_1_3 (.F(pca_scl_hist_0_h1), .I0(pca_scl_hist_0_h));
    wire pca_scl_hist_0_h2;
    LUT1 #(.INIT(2'h2)) scl_hist_0_2_3 (.F(pca_scl_hist_0_h2), .I0(pca_scl_hist_0_h1));
    wire pca_sda_sync_1_h;
    LUT1 #(.INIT(2'h2)) sda_sync_1_1_3 (.F(pca_sda_sync_1_h), .I0(sda_sync_1_h));
    wire pca_sda_sync_1_h2;
    LUT1 #(.INIT(2'h2)) sda_sync_1_2_3 (.F(pca_sda_sync_1_h2), .I0(pca_sda_sync_1_h));
    wire pca_sda_sync_0_h;
    LUT1 #(.INIT(2'h2)) sda_sync_0_0_3 (.F(pca_sda_sync_0_h), .I0(sda_sync[0]));
    wire pca_sda_sync_0_h1;
    LUT1 #(.INIT(2'h2)) sda_sync_0_1_3 (.F(pca_sda_sync_0_h1), .I0(pca_sda_sync_0_h));
    wire pca_sda_sync_0_h2;
    LUT1 #(.INIT(2'h2)) sda_sync_0_2_3 (.F(pca_sda_sync_0_h2), .I0(pca_sda_sync_0_h1));
    wire pca_scl_sync_1_h;
    LUT1 #(.INIT(2'h2)) scl_sync_1_1_3 (.F(pca_scl_sync_1_h), .I0(scl_sync_1_h));
    wire pca_scl_sync_1_h2;
    LUT1 #(.INIT(2'h2)) scl_sync_1_2_3 (.F(pca_scl_sync_1_h2), .I0(pca_scl_sync_1_h));
    wire pca_scl_sync_1_h3;
    LUT1 #(.INIT(2'h2)) scl_sync_1_3_3 (.F(pca_scl_sync_1_h3), .I0(pca_scl_sync_1_h2));
    wire pca_scl_sync_1_h4;
    LUT1 #(.INIT(2'h2)) scl_sync_1_4_3 (.F(pca_scl_sync_1_h4), .I0(pca_scl_sync_1_h3));
    wire pca_scl_sync_1_h5;
    LUT1 #(.INIT(2'h2)) scl_sync_1_5_3 (.F(pca_scl_sync_1_h5), .I0(pca_scl_sync_1_h4));
    wire pca_scl_sync_1_h6;
    LUT1 #(.INIT(2'h2)) scl_sync_1_6_3 (.F(pca_scl_sync_1_h6), .I0(pca_scl_sync_1_h5));
    wire pca_scl_sync_1_h7;
    LUT1 #(.INIT(2'h2)) scl_sync_1_7_3 (.F(pca_scl_sync_1_h7), .I0(pca_scl_sync_1_h6));
    wire pca_scl_sync_0_h;
    LUT1 #(.INIT(2'h2)) scl_sync_0_0_3 (.F(pca_scl_sync_0_h), .I0(scl_sync[0]));
    wire pca_scl_sync_0_h1;
    LUT1 #(.INIT(2'h2)) scl_sync_0_1_3 (.F(pca_scl_sync_0_h1), .I0(pca_scl_sync_0_h));
    wire pca_scl_sync_0_h2;
    LUT1 #(.INIT(2'h2)) scl_sync_0_2_3 (.F(pca_scl_sync_0_h2), .I0(pca_scl_sync_0_h1));
    wire pca_state_2_h;
    LUT1 #(.INIT(2'h2)) state_2_1_3 (.F(pca_state_2_h), .I0(state_2_h));
    wire pca_state_2_h2;
    LUT1 #(.INIT(2'h2)) state_2_2_3 (.F(pca_state_2_h2), .I0(pca_state_2_h));
    wire pca_state_1_h;
    LUT1 #(.INIT(2'h2)) state_1_1_3 (.F(pca_state_1_h), .I0(state_1_h));
    wire pca_state_1_h2;
    LUT1 #(.INIT(2'h2)) state_1_2_3 (.F(pca_state_1_h2), .I0(pca_state_1_h));
    wire pca_state_0_h;
    LUT1 #(.INIT(2'h2)) state_0_1_3 (.F(pca_state_0_h), .I0(state_0_h));
    wire pca_state_0_h2;
    LUT1 #(.INIT(2'h2)) state_0_2_3 (.F(pca_state_0_h2), .I0(pca_state_0_h));
    wire [31:0] timeout_cnt_h = {{pca_timeout_cnt_31_h2,pca_timeout_cnt_30_h2,pca_timeout_cnt_29_h2,pca_timeout_cnt_28_h2,pca_timeout_cnt_27_h2,pca_timeout_cnt_26_h2,pca_timeout_cnt_25_h2,pca_timeout_cnt_24_h2}, pca_timeout_cnt_23_h2,
                                 {pca_timeout_cnt_22_h2,pca_timeout_cnt_21_h5,pca_timeout_cnt_20_h2}, pca_timeout_cnt_19_h2,
                                 {pca_timeout_cnt_18_h2,pca_timeout_cnt_17_h2,pca_timeout_cnt_16_h2,pca_timeout_cnt_15_h2,pca_timeout_cnt_14_h2,pca_timeout_cnt_13_h6,pca_timeout_cnt_12_h4,pca_timeout_cnt_11_h2,pca_timeout_cnt_10_h2,pca_timeout_cnt_9_h2,pca_timeout_cnt_8_h2,pca_timeout_cnt_7_h2,pca_timeout_cnt_6_h2,pca_timeout_cnt_5_h2,pca_timeout_cnt_4_h2,pca_timeout_cnt_3_h2,pca_timeout_cnt_2_h2,pca_timeout_cnt_1_h2,pca_timeout_cnt_0_h2}};
    wire timeout = (timeout_cnt_h >= TIMEOUT_CYCLES);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            timeout_cnt <= 32'd0;
        end else if (scl_f == 1'b0) begin
            if (!timeout)
                timeout_cnt <= timeout_cnt_h + 32'd1;
        end else begin
            timeout_cnt <= 32'd0;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state        <= S_IDLE;
            shift        <= 8'h00;
            rx_byte      <= 8'h00;
            bitcnt       <= 4'd0;
            tx_bit       <= 3'd0;
            cur_addr     <= 7'h00;
            cur_rw       <= 1'b0;
            addr_match   <= 1'b0;
            sda_low_r    <= 1'b0;
            pending      <= 8'h00;
            wr_target    <= 2'd0;
            wr_got_data  <= 1'b0;
            ack_hold     <= 1'b0;
        end else if (timeout) begin
            // Abort a stuck transaction without touching the bus.
            state       <= S_IDLE;
            sda_low_r   <= 1'b0;
            wr_target   <= 2'd0;
            wr_got_data <= 1'b0;
            ack_hold    <= 1'b0;
        end else if (start) begin
            // START (including repeated START) always re-synchronises.
            state       <= S_ADDR;
            shift       <= 8'h00;
            bitcnt      <= 4'd0;
            sda_low_r   <= 1'b0;
            wr_target   <= 2'd0;
            wr_got_data <= 1'b0;
            ack_hold    <= 1'b0;
        end else if (stop) begin
            // Commit a control write only at STOP (glitch-free rule).
            // The ctrl70/ctrl71/sel_r capture itself is performed on the
            // falling edge by the ctrl_commit_pend block above.
            state       <= S_IDLE;
            sda_low_r   <= 1'b0;
            wr_target   <= 2'd0;
            wr_got_data <= 1'b0;
        end else begin
            case (state_h)
                S_IDLE: begin
                    sda_low_r <= 1'b0;
                end

                S_ADDR: begin
                    if (scl_rise) begin
                        shift  <= shift_next;
                        bitcnt <= {pca_bitcnt_3_h2,pca_bitcnt_2_h2,pca_bitcnt_1_h2,pca_bitcnt_0_h2} + 4'd1;
                        if ({pca_bitcnt_3_h2,pca_bitcnt_2_h2,pca_bitcnt_1_h2,pca_bitcnt_0_h2} == 4'd7) begin
                            cur_addr   <= shift_next[7:1];
                            cur_rw     <= shift_next[0];
                            addr_match <= (shift_next[7:1] == ADDR_EXT) ||
                                          (shift_next[7:1] == ADDR_PL);
                            state      <= S_ADDR_ACK;
                        end
                    end
                end

                S_ADDR_ACK: begin
                    if (scl_fall) begin
                        if (!pca_addr_match_0_h2) begin
                            // NACK: release immediately and let STOP/START
                            // resynchronise the engine.
                            sda_low_r <= 1'b0;
                            state     <= S_WAIT;
                        end else if (!pca_ack_hold_0_h2) begin
                            sda_low_r <= 1'b1;     // drive ACK (9th clock)
                            ack_hold  <= 1'b1;
                        end else begin
                            // 9th falling edge: end ACK and start data phase.
                            ack_hold <= 1'b0;
                            if (pca_cur_rw_0_h2 == 1'b0) begin
                                sda_low_r   <= 1'b0;
                                wr_target   <= ({pca_cur_addr_6_h2,pca_cur_addr_5_h2,pca_cur_addr_4_h3,pca_cur_addr_3_h2,pca_cur_addr_2_h2,pca_cur_addr_1_h2,pca_cur_addr_0_h2} == ADDR_EXT) ? 2'd1 : 2'd2;
                                wr_got_data <= 1'b0;
                                bitcnt      <= 4'd0;
                                shift       <= 8'h00;
                                state       <= S_RX;
                            end else begin
                                tx_bit    <= 3'd0;
                                sda_low_r <= ~(({pca_cur_addr_6_h2,pca_cur_addr_5_h2,pca_cur_addr_4_h3,pca_cur_addr_3_h2,pca_cur_addr_2_h2,pca_cur_addr_1_h2,pca_cur_addr_0_h2} == ADDR_EXT) ? ctrl70[7] : ctrl71[7]);
                                state     <= S_TX;
                            end
                        end
                    end
                end

                S_RX: begin
                    if (scl_rise) begin
                        shift  <= shift_next;
                        bitcnt <= {pca_bitcnt_3_h2,pca_bitcnt_2_h2,pca_bitcnt_1_h2,pca_bitcnt_0_h2} + 4'd1;
                        if ({pca_bitcnt_3_h2,pca_bitcnt_2_h2,pca_bitcnt_1_h2,pca_bitcnt_0_h2} == 4'd7) begin
                            rx_byte <= shift_next;
                            state   <= S_RX_ACK;
                        end
                    end
                end

                S_RX_ACK: begin
                    if (scl_fall) begin
                        if (!pca_ack_hold_0_h2) begin
                            sda_low_r <= 1'b1;     // drive data ACK
                            ack_hold  <= 1'b1;
                        end else begin
                            sda_low_r   <= 1'b0;   // release after ACK
                            ack_hold    <= 1'b0;
                            pending     <= rx_byte_h;
                            wr_got_data <= 1'b1;
                            bitcnt      <= 4'd0;
                            shift       <= 8'h00;
                            state       <= S_RX;
                        end
                    end
                end

                S_TX: begin
                    if (scl_fall) begin
                        if ({pca_tx_bit_2_h2,pca_tx_bit_1_h2,pca_tx_bit_0_h2} == 3'd7) begin
                            sda_low_r <= 1'b0;     // release for master ACK
                            state     <= S_TX_ACK;
                        end else begin
                            tx_bit    <= {pca_tx_bit_2_h2,pca_tx_bit_1_h2,pca_tx_bit_0_h2} + 3'd1;
                            sda_low_r <= ~pca_tx_shift_6_h2;
                        end
                    end
                end

                S_TX_ACK: begin
                    if (scl_fall) begin
                        if (sda_f == 1'b0) begin // master ACK: repeat byte
                            tx_bit    <= 3'd0;
                            sda_low_r <= ~(({pca_cur_addr_6_h2,pca_cur_addr_5_h2,pca_cur_addr_4_h3,pca_cur_addr_3_h2,pca_cur_addr_2_h2,pca_cur_addr_1_h2,pca_cur_addr_0_h2} == ADDR_EXT) ? ctrl70[7] : ctrl71[7]);
                            state     <= S_TX;
                        end else begin
                            sda_low_r <= 1'b0;
                            state     <= S_WAIT;
                        end
                    end
                end

                S_WAIT: begin
                    sda_low_r <= 1'b0;
                end

                default: state <= S_IDLE;
            endcase
        end
    end

    // ------------------------------------------------------------------
    // Pad-side output pipeline (see the note at the top of the sync
    // block).  These flops are the only pad-facing output drivers, so the
    // FSM block is not combinationally tied to the I/O ring.
    // ------------------------------------------------------------------
    (* syn_preserve = 1, syn_keep = 1, keep = 1 *) reg sda_low_pipe;
    (* syn_preserve = 1, syn_keep = 1, keep = 1 *) reg [2:0] sel_pipe;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sda_low_pipe <= 1'b0;
            sel_pipe     <= PARK_CH;
        end else begin
            sda_low_pipe <= pca_sda_low_r_0_h5;
            sel_pipe     <= sel_r;
        end
    end

    // ------------------------------------------------------------------
    // Outputs.  The pad-side pipeline registers are the only drivers of
    // the pad-facing outputs.  sda_low_o is the only low-side request;
    // the PL never drives SDA high.  scl_low_o stays 0 (no clock
    // stretching).
    // ------------------------------------------------------------------
    assign sda_low_o      = sda_low_pipe;
    assign scl_low_o      = 1'b0;
    assign ext_sel_o      = sel_pipe;
    assign ext_ctrl_o     = ctrl70;
    assign pl_port_mask_o = ctrl71;
    assign irq_o          = 1'b0;

endmodule

// ---------------------------------------------------------------------------
// ADT7475-compatible target at 0x2e (128-byte register file, status, limits).
// Port 0 of the 0x71 logical switch gates the address decode when
// GATE_EN=1.  Temperature comes from the single ADC owner; temp2/temp3 are
// aliases of temp1, not separate sensors.
// ---------------------------------------------------------------------------
module i2c_target_adt7475 #(
    parameter [6:0]  ADDR           = 7'h2e,
    parameter integer GATE_EN       = 1,
    parameter [31:0] TIMEOUT_CYCLES = 32'd250_000
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        scl_i,
    input  wire        sda_i,
    output wire        sda_low_o,
    output wire        scl_low_o,
    input  wire        port_en_i,
    input  wire signed [9:0] temp_q_i,      // 0.25 degC units
    input  wire        temp_valid_i,
    input  wire [15:0] tach_count_i,
    input  wire [7:0]  pwm_effective_i,
    input  wire [7:0]  fan_status_i,
    output wire [7:0]  reg_pwm1_o,
    output wire [7:0]  reg_pwm_config1_o,
    output wire [7:0]  reg_pwm_min1_o,
    output wire [7:0]  reg_pwm_max1_o,
    output wire [7:0]  reg_tmin_o,
    output wire [7:0]  reg_therm_o,
    output wire [7:0]  reg_trange_o,
    output wire [7:0]  reg_fan_ctrl_o,
    output wire [9:0]  temp_override_o,
    output wire        temp_override_en_o,
    output wire [7:0]  status1_o,
    output wire [7:0]  status2_o
);

    // ------------------------------------------------------------------
    // Pad-side pipeline, synchroniser and 3-tap majority filter.
    // ------------------------------------------------------------------
    (* syn_preserve = 1, syn_keep = 1, keep = 1 *) reg scl_pipe;
    (* syn_preserve = 1, syn_keep = 1, keep = 1 *) reg sda_pipe;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            scl_pipe <= 1'b1;
            sda_pipe <= 1'b1;
        end else begin
            scl_pipe <= scl_i;
            sda_pipe <= sda_i;
        end
    end

    reg [1:0] scl_sync;
    reg [1:0] sda_sync;
    reg [2:0] scl_hist;
    reg [2:0] sda_hist;
    reg       scl_q;
    reg       sda_q;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            scl_sync <= 2'b11;
            sda_sync <= 2'b11;
            scl_hist <= 3'b111;
            sda_hist <= 3'b111;
            scl_q    <= 1'b1;
            sda_q    <= 1'b1;
        end else begin
            scl_sync <= {scl_sync[0], scl_pipe};
            sda_sync <= {adt_sda_sync_1_h4, sda_pipe};
            scl_hist <= {adt_scl_hist_1_h2, adt_scl_hist_0_h2, scl_sync[1]};
            sda_hist <= {adt_sda_hist_1_h2, adt_sda_hist_0_h2, sda_sync[1]};
            scl_q    <= scl_f;
            sda_q    <= sda_f;
        end
    end

    // ADT scl_hist filter-vector stage (3 bits, depth 3). The shift
    // self-read and the filter read the staged finals.
    wire adt_scl_hist_2_h, adt_scl_hist_2_h1, adt_scl_hist_2_h2;
    LUT1 #(.INIT(2'h2)) adt_scl_hist_2_0 (.F(adt_scl_hist_2_h), .I0(scl_hist[2]));
    LUT1 #(.INIT(2'h2)) adt_scl_hist_2_1 (.F(adt_scl_hist_2_h1), .I0(adt_scl_hist_2_h));
    LUT1 #(.INIT(2'h2)) adt_scl_hist_2_2 (.F(adt_scl_hist_2_h2), .I0(adt_scl_hist_2_h1));
    wire adt_scl_hist_1_h, adt_scl_hist_1_h1, adt_scl_hist_1_h2;
    LUT1 #(.INIT(2'h2)) adt_scl_hist_1_0 (.F(adt_scl_hist_1_h), .I0(scl_hist[1]));
    LUT1 #(.INIT(2'h2)) adt_scl_hist_1_1 (.F(adt_scl_hist_1_h1), .I0(adt_scl_hist_1_h));
    LUT1 #(.INIT(2'h2)) adt_scl_hist_1_2 (.F(adt_scl_hist_1_h2), .I0(adt_scl_hist_1_h1));
    wire adt_scl_hist_0_h, adt_scl_hist_0_h1, adt_scl_hist_0_h2;
    LUT1 #(.INIT(2'h2)) adt_scl_hist_0_0 (.F(adt_scl_hist_0_h), .I0(scl_hist[0]));
    LUT1 #(.INIT(2'h2)) adt_scl_hist_0_1 (.F(adt_scl_hist_0_h1), .I0(adt_scl_hist_0_h));
    LUT1 #(.INIT(2'h2)) adt_scl_hist_0_2 (.F(adt_scl_hist_0_h2), .I0(adt_scl_hist_0_h1));
    wire scl_f = (adt_scl_hist_0_h2 & adt_scl_hist_1_h2) |
                 (adt_scl_hist_1_h2 & adt_scl_hist_2_h2) |
                 (adt_scl_hist_0_h2 & adt_scl_hist_2_h2);
    // ADT sda_q/sda_hist capture stages (3-deep identity LUT1). The
    // shift/filter and the start/stop decode read the staged finals.
    wire adt_sda_q_h, adt_sda_q_h1, adt_sda_q_h2;
    LUT1 #(.INIT(2'h2)) adt_sda_q_0 (.F(adt_sda_q_h), .I0(sda_q));
    LUT1 #(.INIT(2'h2)) adt_sda_q_1 (.F(adt_sda_q_h1), .I0(adt_sda_q_h));
    LUT1 #(.INIT(2'h2)) adt_sda_q_2 (.F(adt_sda_q_h2), .I0(adt_sda_q_h1));
    wire adt_sda_sync_1_h, adt_sda_sync_1_h1, adt_sda_sync_1_h2, adt_sda_sync_1_h3, adt_sda_sync_1_h4;
    LUT1 #(.INIT(2'h2)) adt_sda_sync_1_0 (.F(adt_sda_sync_1_h), .I0(sda_sync[0]));
    LUT1 #(.INIT(2'h2)) adt_sda_sync_1_1 (.F(adt_sda_sync_1_h1), .I0(adt_sda_sync_1_h));
    LUT1 #(.INIT(2'h2)) adt_sda_sync_1_2 (.F(adt_sda_sync_1_h2), .I0(adt_sda_sync_1_h1));
    LUT1 #(.INIT(2'h2)) adt_sda_sync_1_3 (.F(adt_sda_sync_1_h3), .I0(adt_sda_sync_1_h2));
    LUT1 #(.INIT(2'h2)) adt_sda_sync_1_4 (.F(adt_sda_sync_1_h4), .I0(adt_sda_sync_1_h3));
    wire adt_sda_hist_0_h, adt_sda_hist_0_h1, adt_sda_hist_0_h2;
    LUT1 #(.INIT(2'h2)) adt_sda_hist_0_0 (.F(adt_sda_hist_0_h), .I0(sda_hist[0]));
    LUT1 #(.INIT(2'h2)) adt_sda_hist_0_1 (.F(adt_sda_hist_0_h1), .I0(adt_sda_hist_0_h));
    LUT1 #(.INIT(2'h2)) adt_sda_hist_0_2 (.F(adt_sda_hist_0_h2), .I0(adt_sda_hist_0_h1));
    wire adt_sda_hist_1_h, adt_sda_hist_1_h1, adt_sda_hist_1_h2;
    LUT1 #(.INIT(2'h2)) adt_sda_hist_1_0 (.F(adt_sda_hist_1_h), .I0(sda_hist[1]));
    LUT1 #(.INIT(2'h2)) adt_sda_hist_1_1 (.F(adt_sda_hist_1_h1), .I0(adt_sda_hist_1_h));
    LUT1 #(.INIT(2'h2)) adt_sda_hist_1_2 (.F(adt_sda_hist_1_h2), .I0(adt_sda_hist_1_h1));
    wire adt_sda_hist_2_h, adt_sda_hist_2_h1, adt_sda_hist_2_h2;
    LUT1 #(.INIT(2'h2)) adt_sda_hist_2_0 (.F(adt_sda_hist_2_h), .I0(sda_hist[2]));
    LUT1 #(.INIT(2'h2)) adt_sda_hist_2_1 (.F(adt_sda_hist_2_h1), .I0(adt_sda_hist_2_h));
    LUT1 #(.INIT(2'h2)) adt_sda_hist_2_2 (.F(adt_sda_hist_2_h2), .I0(adt_sda_hist_2_h1));
    wire sda_f = (adt_sda_hist_0_h2 & adt_sda_hist_1_h2) |
                 (adt_sda_hist_1_h2 & adt_sda_hist_2_h2) |
                 (adt_sda_hist_0_h2 & adt_sda_hist_2_h2);

    wire scl_rise = scl_f & ~scl_q;
    wire scl_fall = ~scl_f & scl_q;
    wire start    = scl_f & ~sda_f & adt_sda_q_h2;
    wire stop     = scl_f & sda_f & ~adt_sda_q_h2;

    // ------------------------------------------------------------------
    // Staged write (single byte, committed only at STOP).
    // ------------------------------------------------------------------
    reg        pend_we;
    reg [6:0]  pend_addr;
    reg [7:0]  pend_data;

    function wr_allowed(input [6:0] a);
        begin
            wr_allowed = 1'b1;
            if (a == 7'h3D || a == 7'h3E || a == 7'h3F)
                wr_allowed = 1'b0;
            else if (a == 7'h20 || a == 7'h21)
                wr_allowed = 1'b0;
            else if (a >= 7'h25 && a <= 7'h2F)
                wr_allowed = 1'b0;
            else if (a == 7'h41 || a == 7'h42)
                wr_allowed = 1'b0;
            else if (a == 7'h76 || a == 7'h77)
                wr_allowed = 1'b0;
            else if (a == 7'h7F)
                wr_allowed = 1'b0;
        end
    endfunction

    wire commit = stop && pend_we && wr_allowed({adt_pend_addr_6_h2,adt_pend_addr_5_h2,adt_pend_addr_4_h2,adt_pend_addr_3_h2,adt_pend_addr_2_h2,adt_pend_addr_1_h2,adt_pend_addr_0_h2}) && init_done_h2;

    // ------------------------------------------------------------------
    // Neutral LUT1 delay on the ADT write data (pend_data -> regs[...]).
    // Real cells, not an alias; the ADT write semantics are unchanged.
    wire [7:0] pend_data_b;
    LUT1 pd0 (.F(pend_data_b[0]), .I0(pend_data[0]));
    defparam pd0.INIT = 2'h2;
    LUT1 pd1 (.F(pend_data_b[1]), .I0(pend_data[1]));
    defparam pd1.INIT = 2'h2;
    LUT1 pd2 (.F(pend_data_b[2]), .I0(pend_data[2]));
    defparam pd2.INIT = 2'h2;
    LUT1 pd3 (.F(pend_data_b[3]), .I0(pend_data[3]));
    defparam pd3.INIT = 2'h2;
    LUT1 pd4 (.F(pend_data_b[4]), .I0(pend_data[4]));
    defparam pd4.INIT = 2'h2;
    LUT1 pd5 (.F(pend_data_b[5]), .I0(pend_data[5]));
    defparam pd5.INIT = 2'h2;
    LUT1 pd6 (.F(pend_data_b[6]), .I0(pend_data[6]));
    defparam pd6.INIT = 2'h2;
    LUT1 pd7 (.F(pend_data_b[7]), .I0(pend_data[7]));
    defparam pd7.INIT = 2'h2;
    wire pend_data_b3_h;
    LUT1 #(.INIT(2'h2)) adt_pend_data3_h (.F(pend_data_b3_h), .I0(pend_data_b[3]));
    // BSRAM register file: 128 x 8, one write port, one synchronous read
    // port.  The former asynchronous-reset defaults are written through the
    // normal write port by init_done's 128-cycle boot sequence.  The
    // init_idx[0] launch stage is applied at the call site.
    // ------------------------------------------------------------------
    function [7:0] init_default(input [6:0] a);
        begin
            case (a)
                7'h20: init_default = 8'h55;
                7'h21: init_default = 8'h45;
                7'h30: init_default = 8'h80;
                7'h31: init_default = 8'h80;
                7'h32: init_default = 8'h80;
                7'h38: init_default = 8'hFF;
                7'h39: init_default = 8'hFF;
                7'h3A: init_default = 8'hFF;
                7'h3D: init_default = 8'h75;
                7'h3E: init_default = 8'h41;
                7'h3F: init_default = 8'h68;
                7'h40: init_default = 8'h00;
                7'h43: init_default = 8'h00;
                7'h44: init_default = 8'h00;
                7'h45: init_default = 8'hFF;
                7'h46: init_default = 8'h00;
                7'h47: init_default = 8'hFF;
                7'h4E: init_default = 8'h40;
                7'h4F: init_default = 8'h90;
                7'h50: init_default = 8'h40;
                7'h51: init_default = 8'h90;
                7'h52: init_default = 8'h40;
                7'h53: init_default = 8'h90;
                7'h54: init_default = 8'hFF;
                7'h55: init_default = 8'hFF;
                7'h56: init_default = 8'hFF;
                7'h57: init_default = 8'hFF;
                7'h58: init_default = 8'hFF;
                7'h59: init_default = 8'hFF;
                7'h5C: init_default = 8'hE0;
                7'h5D: init_default = 8'hE0;
                7'h5E: init_default = 8'hE0;
                7'h5F: init_default = 8'h08;
                7'h60: init_default = 8'h08;
                7'h61: init_default = 8'h08;
                7'h62: init_default = 8'h00;
                7'h63: init_default = 8'h00;
                7'h64: init_default = 8'h00;
                7'h65: init_default = 8'h00;
                7'h66: init_default = 8'h00;
                7'h67: init_default = 8'h54;
                7'h68: init_default = 8'h54;
                7'h69: init_default = 8'h54;
                7'h6A: init_default = 8'h95;
                7'h6B: init_default = 8'h95;
                7'h6C: init_default = 8'h95;
                7'h6D: init_default = 8'h44;
                7'h6E: init_default = 8'h44;
                7'h70: init_default = 8'h00;
                7'h71: init_default = 8'h00;
                7'h72: init_default = 8'h00;
                7'h73: init_default = 8'h00;
                7'h76: init_default = 8'h0D;
                7'h77: init_default = 8'h00;
                7'h78: init_default = 8'h01;
                7'h7A: init_default = 8'h00;
                7'h7B: init_default = 8'h00;
                7'h7C: init_default = 8'h00;
                7'h7D: init_default = 8'h01;
                7'h7E: init_default = 8'h02;
                7'h7F: init_default = 8'h00;
                default: init_default = 8'h00;
            endcase
        end
    endfunction

    reg [7:0] init_idx;
    reg       init_done;
    wire init_done_h;
    LUT1 #(.INIT(2'h2)) init_done_0_3 (.F(init_done_h), .I0(init_done));
    wire init_done_h1;
    LUT1 #(.INIT(2'h2)) init_done_1_3 (.F(init_done_h1), .I0(init_done_h));
    wire init_done_h2;
    LUT1 #(.INIT(2'h2)) init_done_2_3 (.F(init_done_h2), .I0(init_done_h1));
    // Init-sequence launch stages. init_idx[0] and init_idx[7] are staged
    // (depth 3); bit 7 feeds the terminal compare and increment through
    // init_idx_s, while the regs/shadow address selects use init_idx_s[6:0].
    wire init_idx0_h1, init_idx0_h2, init_idx0_h3;
    LUT1 #(.INIT(2'h2)) u_init_idx0_1 (.F(init_idx0_h1), .I0(init_idx[0]));
    LUT1 #(.INIT(2'h2)) u_init_idx0_2 (.F(init_idx0_h2), .I0(init_idx0_h1));
    LUT1 #(.INIT(2'h2)) u_init_idx0_3 (.F(init_idx0_h3), .I0(init_idx0_h2));
    wire init_idx7_h1, init_idx7_h2, init_idx7_h3;
    LUT1 #(.INIT(2'h2)) u_init_idx7_1 (.F(init_idx7_h1), .I0(init_idx[7]));
    LUT1 #(.INIT(2'h2)) u_init_idx7_2 (.F(init_idx7_h2), .I0(init_idx7_h1));
    LUT1 #(.INIT(2'h2)) u_init_idx7_3 (.F(init_idx7_h3), .I0(init_idx7_h2));
    wire [7:0] init_idx_s = {init_idx7_h3, init_idx[6:1], init_idx0_h3};
    wire [7:0] init_data = init_default(init_idx_s[6:0]);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            init_idx  <= 8'd0;
            init_done <= 1'b0;
        end else if (!init_done_h2) begin
            if (init_idx_s == 8'd127)
                init_done <= 1'b1;
            else
                init_idx <= init_idx_s + 8'd1;
        end
    end

    (* syn_ramstyle = "block_ram", ram_style = "block" *) reg [7:0] regs [0:127];

    wire       init_we = !init_done_h2;
    wire [6:0] wr_addr = init_we ? init_idx_s[6:0] : {adt_pend_addr_6_h2,adt_pend_addr_5_h2,adt_pend_addr_4_h2,adt_pend_addr_3_h2,adt_pend_addr_2_h2,adt_pend_addr_1_h2,adt_pend_addr_0_h2};
    wire [7:0] wr_data = init_we ? init_data : {adt_pend_data_7_h2,adt_pend_data_6_h2,adt_pend_data_5_h2,adt_pend_data_4_h2,adt_pend_data_3_h,adt_pend_data_2_h2,adt_pend_data_1_h2,adt_pend_data_0_h2};
    wire       wr_en   = init_we | commit;

    always @(posedge clk) begin
        if (wr_en)
            regs[wr_addr] <= wr_data;
    end

    wire rd_addr_0_h_mid, rd_addr_0_d;
    LUT1 #(.INIT(2'h2)) adt_rd0_a (.F(rd_addr_0_h_mid), .I0(rd_addr[0]));
    LUT1 #(.INIT(2'h2)) adt_rd0_b (.F(rd_addr_0_d), .I0(rd_addr_0_h_mid));
    wire rd_addr_1_h_mid, rd_addr_1_d;
    LUT1 #(.INIT(2'h2)) adt_rd1_a (.F(rd_addr_1_h_mid), .I0(rd_addr[1]));
    LUT1 #(.INIT(2'h2)) adt_rd1_b (.F(rd_addr_1_d), .I0(rd_addr_1_h_mid));
    wire rd_addr_2_h_mid, rd_addr_2_d;
    LUT1 #(.INIT(2'h2)) adt_rd2_a (.F(rd_addr_2_h_mid), .I0(rd_addr[2]));
    LUT1 #(.INIT(2'h2)) adt_rd2_b (.F(rd_addr_2_d), .I0(rd_addr_2_h_mid));
    wire rd_addr_3_h_mid, rd_addr_3_d;
    LUT1 #(.INIT(2'h2)) adt_rd3_a (.F(rd_addr_3_h_mid), .I0(rd_addr[3]));
    LUT1 #(.INIT(2'h2)) adt_rd3_b (.F(rd_addr_3_d), .I0(rd_addr_3_h_mid));
    wire rd_addr_4_h_mid, rd_addr_4_d;
    LUT1 #(.INIT(2'h2)) adt_rd4_a (.F(rd_addr_4_h_mid), .I0(rd_addr[4]));
    LUT1 #(.INIT(2'h2)) adt_rd4_b (.F(rd_addr_4_d), .I0(rd_addr_4_h_mid));
    wire rd_addr_5_h_mid, rd_addr_5_d;
    LUT1 #(.INIT(2'h2)) adt_rd5_a (.F(rd_addr_5_h_mid), .I0(rd_addr[5]));
    LUT1 #(.INIT(2'h2)) adt_rd5_b (.F(rd_addr_5_d), .I0(rd_addr_5_h_mid));
    wire rd_addr_6_h;
    LUT1 #(.INIT(2'h2)) adt_rd6_a (.F(rd_addr_6_h), .I0(rd_addr[6]));
    wire [6:0] rd_addr_d = {adt_rd_addr_6_h3, adt_rd_addr_5_h3, adt_rd_addr_4_h,
                            adt_rd_addr_3_h, adt_rd_addr_2_h3, adt_rd_addr_1_h,
                            adt_rd_addr_0_h4};

    reg [6:0] rd_addr_q;
    reg [7:0] bram_rdata;
    always @(posedge clk) begin
        rd_addr_q  <= rd_addr_d;
        bram_rdata <= regs[rd_addr_d];
    end

    // Shadow set of the registers read continuously by fan/status/alarm and
    // tach-min logic.  Init and commit update these in lockstep with BSRAM.
    reg [7:0] sh_pwm1, sh_pwm_max, sh_pwm_cfg, sh_pwm_min;
    reg [7:0] sh_tmin, sh_therm, sh_fan_ctrl;
    reg [7:0] sh_ovr_lo, sh_ovr_hi;
    reg [7:0] sh_in1_lo, sh_in1_hi, sh_in2_lo, sh_in2_hi;
    reg [7:0] sh_t1_lo, sh_t1_hi, sh_t2_lo, sh_t2_hi, sh_t3_lo, sh_t3_hi;
    reg [7:0] sh_therm2, sh_therm3;
    reg [7:0] sh_tach_min_lo, sh_tach_min_hi;
    reg [7:0] sh_trange;

    wire       sh_we   = init_we | commit;
    wire [6:0] sh_addr = init_we ? init_idx_s[6:0] : {adt_pend_addr_6_h2,adt_pend_addr_5_h2,adt_pend_addr_4_h2,adt_pend_addr_3_h2,adt_pend_addr_2_h2,adt_pend_addr_1_h2,adt_pend_addr_0_h2};
    wire [7:0] sh_data = init_we ? init_data :
                         {{adt_pend_data_7_h2,adt_pend_data_6_h2,adt_pend_data_5_h2,adt_pend_data_4_h2}, adt_pend_data_3_h, {adt_pend_data_2_h2,adt_pend_data_1_h2,adt_pend_data_0_h2}};

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sh_pwm1        <= 8'h80;
            sh_pwm_max     <= 8'hFF;
            sh_pwm_cfg     <= 8'hE0;
            sh_pwm_min     <= 8'h00;
            sh_tmin        <= 8'h54;
            sh_therm       <= 8'h95;
            sh_fan_ctrl    <= 8'h02;
            sh_ovr_lo      <= 8'h00;
            sh_ovr_hi      <= 8'h00;
            sh_in1_lo      <= 8'h00;
            sh_in1_hi      <= 8'hFF;
            sh_in2_lo      <= 8'h00;
            sh_in2_hi      <= 8'hFF;
            sh_t1_lo       <= 8'h40;
            sh_t1_hi       <= 8'h90;
            sh_t2_lo       <= 8'h40;
            sh_t2_hi       <= 8'h90;
            sh_t3_lo       <= 8'h40;
            sh_t3_hi       <= 8'h90;
            sh_therm2      <= 8'h95;
            sh_therm3      <= 8'h95;
            sh_tach_min_lo <= 8'hFF;
            sh_tach_min_hi <= 8'hFF;
            sh_trange      <= 8'h08;
        end else if (sh_we) begin
            case (sh_addr)
                7'h30: sh_pwm1        <= sh_data;
                7'h38: sh_pwm_max     <= sh_data;
                7'h5C: sh_pwm_cfg     <= sh_data;
                7'h64: sh_pwm_min     <= sh_data;
                7'h67: sh_tmin        <= sh_data;
                7'h6A: sh_therm       <= sh_data;
                7'h7E: sh_fan_ctrl    <= sh_data;
                7'h7A: sh_ovr_lo      <= sh_data;
                7'h7B: sh_ovr_hi      <= sh_data;
                7'h44: sh_in1_lo      <= sh_data;
                7'h45: sh_in1_hi      <= sh_data;
                7'h46: sh_in2_lo      <= sh_data;
                7'h47: sh_in2_hi      <= sh_data;
                7'h4E: sh_t1_lo       <= sh_data;
                7'h4F: sh_t1_hi       <= sh_data;
                7'h50: sh_t2_lo       <= sh_data;
                7'h51: sh_t2_hi       <= sh_data;
                7'h52: sh_t3_lo       <= sh_data;
                7'h53: sh_t3_hi       <= sh_data;
                7'h6B: sh_therm2      <= sh_data;
                7'h6C: sh_therm3      <= sh_data;
                7'h54: sh_tach_min_lo <= sh_data;
                7'h55: sh_tach_min_hi <= sh_data;
                7'h5F: sh_trange      <= sh_data;
                default: ;
            endcase
        end
    end

    // Temperature encoding.  temp_q_i is signed 0.25 degC.  The register
    // format is 10-bit offset binary: code = temp_q + 256, i.e. 0x100 is
    // 0 degC.  The upper 8 bits live in 0x25/0x26/0x27; the low two bits
    // live in 0x77 bits 3:2, 5:4 and 7:6.
    // ------------------------------------------------------------------
    function [9:0] temp_code(input signed [10:0] q);
        begin
            if (q < -11'sd256)
                temp_code = 10'd0;
            else if (q > 11'sd767)
                temp_code = 10'd1023;
            else
                temp_code = q[9:0] + 10'd256;
        end
    endfunction

    wire signed [10:0] t1q = {temp_q_i[9], temp_q_i};
    // Only one physical sensor exists.  temp2/temp3 are read-only
    // aliases of temp1 so the in-tree driver sees a consistent three-
    // channel ADT7475 map; they are NOT independent measurements.
    wire signed [10:0] t2q = t1q;
    wire signed [10:0] t3q = t1q;
    wire [9:0] t1code = temp_code(t1q);
    wire [9:0] t2code = temp_code(t2q);
    wire [9:0] t3code = temp_code(t3q);

    wire [7:0] ext2 = {t3code[1:0], t2code[1:0], t1code[1:0], 2'b00};

    // ------------------------------------------------------------------
    // Status bits.  Alarm bit positions are the ones used by
    // drivers/hwmon/adt7475.c:
    //   STATUS1: bit0 in0, bit1 in1, bit2 in2, bit3 in3,
    //            bit4 temp1, bit5 temp2, bit6 temp3
    //   STATUS2: bit0 in4, bit2 fan1, bit3 fan2, bit4 fan3, bit5 fan4,
    //            bit6 remote1 fault, bit7 remote2 fault
    // ------------------------------------------------------------------
    wire [7:0] t1_byte = t1code[9:2];
    wire [7:0] t2_byte = t2code[9:2];
    wire [7:0] t3_byte = t3code[9:2];

    // Registered read-view of the temperature bytes: the I2C read mux
    // selects these registers instead of the live arithmetic, breaking
    // the temp->tx_shift combinational path.
    // Capture on the falling edge so the ADC temp code is settled after
    // the rising edge; the I2C read mux still sees stable previous bytes.
    reg [7:0] t1_byte_r, t2_byte_r, t3_byte_r;
    reg [7:0] ext2_r;
    always @(negedge clk or negedge rst_n) begin
        if (!rst_n) begin
            t1_byte_r <= 8'h40;
            t2_byte_r <= 8'h40;
            t3_byte_r <= 8'h40;
            ext2_r    <= 8'h00;
        end else begin
            t1_byte_r <= t1_byte;
            t2_byte_r <= t2_byte;
            t3_byte_r <= t3_byte;
            ext2_r    <= ext2;
        end
    end
    wire [7:0] in1_byte = 8'h55;
    wire [7:0] in2_byte = 8'h45;
    wire [15:0] tach_min1 = {sh_tach_min_hi, sh_tach_min_lo};

    wire in1_alarm = (in1_byte > sh_in1_hi) || (in1_byte < sh_in1_lo);
    wire in2_alarm = (in2_byte > sh_in2_hi) || (in2_byte < sh_in2_lo);
    wire t1_alarm  = (t1_byte > sh_t1_hi) || (t1_byte < sh_t1_lo) ||
                     (t1_byte >= {adt_sh_therm_7_h2,adt_sh_therm_6_h2,adt_sh_therm_5_h2,adt_sh_therm_4_h2,adt_sh_therm_3_h2,adt_sh_therm_2_h2,adt_sh_therm_1_h2,adt_sh_therm_0_h2});
    wire t2_alarm  = (t2_byte > sh_t2_hi) || (t2_byte < sh_t2_lo) ||
                     (t2_byte >= sh_therm2);
    wire t3_alarm  = (t3_byte > sh_t3_hi) || (t3_byte < sh_t3_lo) ||
                     (t3_byte >= sh_therm3);
    wire fan1_alarm = ((tach_count_i != 16'hFFFF) &&
                       (tach_min1 != 16'hFFFF) &&
                       (tach_count_i > tach_min1)) || fan_status_i[1];

    assign status1_o = {1'b0, t3_alarm, t2_alarm, t1_alarm,
                        1'b0, in2_alarm, in1_alarm, 1'b0};
    assign status2_o = {~temp_valid_i, ~temp_valid_i,
                        1'b0, 1'b0, 1'b0, fan1_alarm, 1'b0, 1'b0};

    // ------------------------------------------------------------------
    // Register read mux.
    // ------------------------------------------------------------------
    function [7:0] reg_rd(input [6:0] a, input [7:0] mem_data);
        begin
            case (a)
                7'h3D: reg_rd = 8'h75;
                7'h3E: reg_rd = 8'h41;
                7'h3F: reg_rd = 8'h68;
                7'h20: reg_rd = in1_byte;
                7'h21: reg_rd = in2_byte;
                7'h25: reg_rd = t1_byte_r;
                7'h26: reg_rd = t2_byte_r;
                7'h27: reg_rd = t3_byte_r;
                7'h28: reg_rd = tach_count_i[7:0];
                7'h29: reg_rd = tach_count_i[15:8];
                7'h2A: reg_rd = 8'hFF;
                7'h2B: reg_rd = 8'hFF;
                7'h2C: reg_rd = 8'hFF;
                7'h2D: reg_rd = 8'hFF;
                7'h2E: reg_rd = 8'hFF;
                7'h2F: reg_rd = 8'hFF;
                7'h30: reg_rd = (sh_pwm_cfg[7:5] == 3'b111) ?
                                sh_pwm1 : pwm_effective_i;
                7'h41: reg_rd = status1_o;
                7'h42: reg_rd = status2_o;
                7'h77: reg_rd = ext2_r;
                7'h7F: reg_rd = fan_status_i;
                default: reg_rd = mem_data;
            endcase
        end
    endfunction

    wire [7:0] rd_mux = reg_rd(rd_addr_q,
                               init_done_h2 ? bram_rdata : init_default(rd_addr_q));

    // Target FSM.
    // ------------------------------------------------------------------
    localparam [3:0] S_IDLE     = 4'd0,
                     S_ADDR     = 4'd1,
                     S_ADDR_ACK = 4'd2,
                     S_RX       = 4'd3,
                     S_RX_ACK   = 4'd4,
                     S_TX       = 4'd5,
                     S_TX_ACK   = 4'd6,
                     S_WAIT     = 4'd7,
                     S_RD       = 4'd8;

    reg [3:0]  state;
    reg [7:0]  shift;
    reg [7:0]  rx_byte;
    reg [7:0]  tx_shift;
    reg [8:0]  phase;   // one-hot bit phase (retimed)
    reg [2:0]  tx_bit;
    reg [6:0]  ptr;
    reg [6:0]  rd_addr;
    reg        rd_load_q;
    reg        cur_rw;
    reg        addr_match;
    reg        sda_low_r;
    reg        ack_hold;
    reg        first_is_ptr;

    wire state_3_h;
    LUT1 #(.INIT(2'h2)) adt_state3_h (.F(state_3_h), .I0(state[3]));
    wire state_1_h;
    LUT1 #(.INIT(2'h2)) adt_state1_h (.F(state_1_h), .I0(state[1]));
    wire [3:0] state_h = {adt_state_3_h2, adt_state_2_h2, adt_state_1_h2, adt_state_0_h2};

    wire rx_byte_2_h;
    LUT1 #(.INIT(2'h2)) adt_rx_byte2_h (.F(rx_byte_2_h), .I0(rx_byte[2]));
    wire rx_byte_3_h;
    LUT1 #(.INIT(2'h2)) adt_rx_byte3_h (.F(rx_byte_3_h), .I0(rx_byte[3]));
    wire rx_byte_5_h;
    LUT1 #(.INIT(2'h2)) adt_rx_byte5_h (.F(rx_byte_5_h), .I0(rx_byte[5]));
    wire rx_byte_7_h;
    LUT1 #(.INIT(2'h2)) adt_rx_byte7_h (.F(rx_byte_7_h), .I0(rx_byte[7]));
    wire [7:0] rx_byte_d = {adt_rx_byte_7_h2, adt_rx_byte_6_h2, adt_rx_byte_5_h2, adt_rx_byte_4_h4,
                            adt_rx_byte_3_h2, adt_rx_byte_2_h2, adt_rx_byte_1_h2, adt_rx_byte_0_h5};

    // Two-LUT1 identity delay on first_is_ptr for hold margin. The single
    // read below is the S_RX_ACK branch select.
    wire first_is_ptr_h_mid;
    LUT1 first_is_ptr_h_a (.F(first_is_ptr_h_mid), .I0(first_is_ptr));
    defparam first_is_ptr_h_a.INIT = 2'h2;
    wire first_is_ptr_d;
    LUT1 first_is_ptr_h_b (.F(first_is_ptr_d), .I0(first_is_ptr_h_mid));
    defparam first_is_ptr_h_b.INIT = 2'h2;


    // Two-LUT1 identity delay on shift[0] for hold margin (shift_next[1]);
    // shift[0] has no other load than shift_next[1].
    wire shift0_h_mid;
    LUT1 shift0_h_a (.F(shift0_h_mid), .I0(shift[0]));
    defparam shift0_h_a.INIT = 2'h2;
    wire shift0_d;
    LUT1 shift0_h_b (.F(shift0_d), .I0(shift0_h_mid));
    defparam shift0_h_b.INIT = 2'h2;
    // Identity stages on shift[1]/[2]/[3]/[4]/[6]; every read site of each
    // staged bit in this module uses the staged net.
    wire shift_1_h;
    LUT1 #(.INIT(2'h2)) adt_shift1_h (.F(shift_1_h), .I0(shift[1]));
    wire shift_2_h;
    LUT1 #(.INIT(2'h2)) adt_shift2_h (.F(shift_2_h), .I0(shift[2]));
    wire shift_3_h;
    LUT1 #(.INIT(2'h2)) adt_shift3_h (.F(shift_3_h), .I0(shift[3]));
    wire shift_4_h;
    LUT1 #(.INIT(2'h2)) adt_shift4_h (.F(shift_4_h), .I0(shift[4]));
    wire shift_6_h;
    LUT1 #(.INIT(2'h2)) adt_shift6_h (.F(shift_6_h), .I0(shift[6]));
    wire [7:0] shift_next = {adt_shift_6_h2, adt_shift_5_h2, adt_shift_4_h5, adt_shift_3_h2,
                             adt_shift_2_h2, adt_shift_1_h2, adt_shift_0_h, sda_f};

    reg [31:0] timeout_cnt;

    wire timeout_cnt_14_h;
    LUT1 #(.INIT(2'h2)) adt_timeout14_h (.F(timeout_cnt_14_h), .I0(timeout_cnt[14]));
    wire timeout_cnt_16_h;
    LUT1 #(.INIT(2'h2)) adt_timeout16_h (.F(timeout_cnt_16_h), .I0(timeout_cnt[16]));
    wire timeout_cnt_29_h;
    LUT1 #(.INIT(2'h2)) adt_timeout29_h (.F(timeout_cnt_29_h), .I0(timeout_cnt[29]));

    // Two-LUT1 identity delay on timeout_cnt[25] so the carry into bit 26
    // gains hold margin. TIMEOUT_CYCLES is 18-bit, so the delayed bit does
    // not reach the timeout compare through any fast path.
    wire timeout25_h_mid;
    LUT1 timeout25_h_a (.F(timeout25_h_mid), .I0(timeout_cnt[25]));
    defparam timeout25_h_a.INIT = 2'h2;
    wire timeout25_d;
    LUT1 timeout25_h_b (.F(timeout25_d), .I0(timeout25_h_mid));
    defparam timeout25_h_b.INIT = 2'h2;
    wire adt_sh_therm_7_h;
    LUT1 #(.INIT(2'h2)) sh_therm_7_0_3 (.F(adt_sh_therm_7_h), .I0(sh_therm[7]));
    wire adt_sh_therm_7_h1;
    LUT1 #(.INIT(2'h2)) sh_therm_7_1_3 (.F(adt_sh_therm_7_h1), .I0(adt_sh_therm_7_h));
    wire adt_sh_therm_7_h2;
    LUT1 #(.INIT(2'h2)) sh_therm_7_2_3 (.F(adt_sh_therm_7_h2), .I0(adt_sh_therm_7_h1));
    wire adt_sh_therm_6_h;
    LUT1 #(.INIT(2'h2)) sh_therm_6_0_3 (.F(adt_sh_therm_6_h), .I0(sh_therm[6]));
    wire adt_sh_therm_6_h1;
    LUT1 #(.INIT(2'h2)) sh_therm_6_1_3 (.F(adt_sh_therm_6_h1), .I0(adt_sh_therm_6_h));
    wire adt_sh_therm_6_h2;
    LUT1 #(.INIT(2'h2)) sh_therm_6_2_3 (.F(adt_sh_therm_6_h2), .I0(adt_sh_therm_6_h1));
    wire adt_sh_therm_5_h;
    LUT1 #(.INIT(2'h2)) sh_therm_5_0_3 (.F(adt_sh_therm_5_h), .I0(sh_therm[5]));
    wire adt_sh_therm_5_h1;
    LUT1 #(.INIT(2'h2)) sh_therm_5_1_3 (.F(adt_sh_therm_5_h1), .I0(adt_sh_therm_5_h));
    wire adt_sh_therm_5_h2;
    LUT1 #(.INIT(2'h2)) sh_therm_5_2_3 (.F(adt_sh_therm_5_h2), .I0(adt_sh_therm_5_h1));
    wire adt_sh_therm_4_h;
    LUT1 #(.INIT(2'h2)) sh_therm_4_0_3 (.F(adt_sh_therm_4_h), .I0(sh_therm[4]));
    wire adt_sh_therm_4_h1;
    LUT1 #(.INIT(2'h2)) sh_therm_4_1_3 (.F(adt_sh_therm_4_h1), .I0(adt_sh_therm_4_h));
    wire adt_sh_therm_4_h2;
    LUT1 #(.INIT(2'h2)) sh_therm_4_2_3 (.F(adt_sh_therm_4_h2), .I0(adt_sh_therm_4_h1));
    wire adt_sh_therm_3_h;
    LUT1 #(.INIT(2'h2)) sh_therm_3_0_3 (.F(adt_sh_therm_3_h), .I0(sh_therm[3]));
    wire adt_sh_therm_3_h1;
    LUT1 #(.INIT(2'h2)) sh_therm_3_1_3 (.F(adt_sh_therm_3_h1), .I0(adt_sh_therm_3_h));
    wire adt_sh_therm_3_h2;
    LUT1 #(.INIT(2'h2)) sh_therm_3_2_3 (.F(adt_sh_therm_3_h2), .I0(adt_sh_therm_3_h1));
    wire adt_sh_therm_2_h;
    LUT1 #(.INIT(2'h2)) sh_therm_2_0_3 (.F(adt_sh_therm_2_h), .I0(sh_therm[2]));
    wire adt_sh_therm_2_h1;
    LUT1 #(.INIT(2'h2)) sh_therm_2_1_3 (.F(adt_sh_therm_2_h1), .I0(adt_sh_therm_2_h));
    wire adt_sh_therm_2_h2;
    LUT1 #(.INIT(2'h2)) sh_therm_2_2_3 (.F(adt_sh_therm_2_h2), .I0(adt_sh_therm_2_h1));
    wire adt_sh_therm_1_h;
    LUT1 #(.INIT(2'h2)) sh_therm_1_0_3 (.F(adt_sh_therm_1_h), .I0(sh_therm[1]));
    wire adt_sh_therm_1_h1;
    LUT1 #(.INIT(2'h2)) sh_therm_1_1_3 (.F(adt_sh_therm_1_h1), .I0(adt_sh_therm_1_h));
    wire adt_sh_therm_1_h2;
    LUT1 #(.INIT(2'h2)) sh_therm_1_2_3 (.F(adt_sh_therm_1_h2), .I0(adt_sh_therm_1_h1));
    wire adt_sh_therm_0_h;
    LUT1 #(.INIT(2'h2)) sh_therm_0_0_3 (.F(adt_sh_therm_0_h), .I0(sh_therm[0]));
    wire adt_sh_therm_0_h1;
    LUT1 #(.INIT(2'h2)) sh_therm_0_1_3 (.F(adt_sh_therm_0_h1), .I0(adt_sh_therm_0_h));
    wire adt_sh_therm_0_h2;
    LUT1 #(.INIT(2'h2)) sh_therm_0_2_3 (.F(adt_sh_therm_0_h2), .I0(adt_sh_therm_0_h1));
    wire adt_sh_tmin_7_h;
    LUT1 #(.INIT(2'h2)) sh_tmin_7_0_3 (.F(adt_sh_tmin_7_h), .I0(sh_tmin[7]));
    wire adt_sh_tmin_7_h1;
    LUT1 #(.INIT(2'h2)) sh_tmin_7_1_3 (.F(adt_sh_tmin_7_h1), .I0(adt_sh_tmin_7_h));
    wire adt_sh_tmin_7_h2;
    LUT1 #(.INIT(2'h2)) sh_tmin_7_2_3 (.F(adt_sh_tmin_7_h2), .I0(adt_sh_tmin_7_h1));
    wire adt_sh_tmin_6_h;
    LUT1 #(.INIT(2'h2)) sh_tmin_6_0_3 (.F(adt_sh_tmin_6_h), .I0(sh_tmin[6]));
    wire adt_sh_tmin_6_h1;
    LUT1 #(.INIT(2'h2)) sh_tmin_6_1_3 (.F(adt_sh_tmin_6_h1), .I0(adt_sh_tmin_6_h));
    wire adt_sh_tmin_6_h2;
    LUT1 #(.INIT(2'h2)) sh_tmin_6_2_3 (.F(adt_sh_tmin_6_h2), .I0(adt_sh_tmin_6_h1));
    wire adt_sh_tmin_5_h;
    LUT1 #(.INIT(2'h2)) sh_tmin_5_0_3 (.F(adt_sh_tmin_5_h), .I0(sh_tmin[5]));
    wire adt_sh_tmin_5_h1;
    LUT1 #(.INIT(2'h2)) sh_tmin_5_1_3 (.F(adt_sh_tmin_5_h1), .I0(adt_sh_tmin_5_h));
    wire adt_sh_tmin_5_h2;
    LUT1 #(.INIT(2'h2)) sh_tmin_5_2_3 (.F(adt_sh_tmin_5_h2), .I0(adt_sh_tmin_5_h1));
    wire adt_sh_tmin_4_h;
    LUT1 #(.INIT(2'h2)) sh_tmin_4_0_3 (.F(adt_sh_tmin_4_h), .I0(sh_tmin[4]));
    wire adt_sh_tmin_4_h1;
    LUT1 #(.INIT(2'h2)) sh_tmin_4_1_3 (.F(adt_sh_tmin_4_h1), .I0(adt_sh_tmin_4_h));
    wire adt_sh_tmin_4_h2;
    LUT1 #(.INIT(2'h2)) sh_tmin_4_2_3 (.F(adt_sh_tmin_4_h2), .I0(adt_sh_tmin_4_h1));
    wire adt_sh_tmin_3_h;
    LUT1 #(.INIT(2'h2)) sh_tmin_3_0_3 (.F(adt_sh_tmin_3_h), .I0(sh_tmin[3]));
    wire adt_sh_tmin_3_h1;
    LUT1 #(.INIT(2'h2)) sh_tmin_3_1_3 (.F(adt_sh_tmin_3_h1), .I0(adt_sh_tmin_3_h));
    wire adt_sh_tmin_3_h2;
    LUT1 #(.INIT(2'h2)) sh_tmin_3_2_3 (.F(adt_sh_tmin_3_h2), .I0(adt_sh_tmin_3_h1));
    wire adt_sh_tmin_2_h;
    LUT1 #(.INIT(2'h2)) sh_tmin_2_0_3 (.F(adt_sh_tmin_2_h), .I0(sh_tmin[2]));
    wire adt_sh_tmin_2_h1;
    LUT1 #(.INIT(2'h2)) sh_tmin_2_1_3 (.F(adt_sh_tmin_2_h1), .I0(adt_sh_tmin_2_h));
    wire adt_sh_tmin_2_h2;
    LUT1 #(.INIT(2'h2)) sh_tmin_2_2_3 (.F(adt_sh_tmin_2_h2), .I0(adt_sh_tmin_2_h1));
    wire adt_sh_tmin_1_h;
    LUT1 #(.INIT(2'h2)) sh_tmin_1_0_3 (.F(adt_sh_tmin_1_h), .I0(sh_tmin[1]));
    wire adt_sh_tmin_1_h1;
    LUT1 #(.INIT(2'h2)) sh_tmin_1_1_3 (.F(adt_sh_tmin_1_h1), .I0(adt_sh_tmin_1_h));
    wire adt_sh_tmin_1_h2;
    LUT1 #(.INIT(2'h2)) sh_tmin_1_2_3 (.F(adt_sh_tmin_1_h2), .I0(adt_sh_tmin_1_h1));
    wire adt_sh_tmin_0_h;
    LUT1 #(.INIT(2'h2)) sh_tmin_0_0_3 (.F(adt_sh_tmin_0_h), .I0(sh_tmin[0]));
    wire adt_sh_tmin_0_h1;
    LUT1 #(.INIT(2'h2)) sh_tmin_0_1_3 (.F(adt_sh_tmin_0_h1), .I0(adt_sh_tmin_0_h));
    wire adt_sh_tmin_0_h2;
    LUT1 #(.INIT(2'h2)) sh_tmin_0_2_3 (.F(adt_sh_tmin_0_h2), .I0(adt_sh_tmin_0_h1));
    wire adt_pend_data_7_h;
    LUT1 #(.INIT(2'h2)) pend_data_7_1_3 (.F(adt_pend_data_7_h), .I0(pend_data_b[7]));
    wire adt_pend_data_7_h2;
    LUT1 #(.INIT(2'h2)) pend_data_7_2_3 (.F(adt_pend_data_7_h2), .I0(adt_pend_data_7_h));
    wire adt_pend_data_6_h;
    LUT1 #(.INIT(2'h2)) pend_data_6_1_3 (.F(adt_pend_data_6_h), .I0(pend_data_b[6]));
    wire adt_pend_data_6_h2;
    LUT1 #(.INIT(2'h2)) pend_data_6_2_3 (.F(adt_pend_data_6_h2), .I0(adt_pend_data_6_h));
    wire adt_pend_data_5_h;
    LUT1 #(.INIT(2'h2)) pend_data_5_1_3 (.F(adt_pend_data_5_h), .I0(pend_data_b[5]));
    wire adt_pend_data_5_h2;
    LUT1 #(.INIT(2'h2)) pend_data_5_2_3 (.F(adt_pend_data_5_h2), .I0(adt_pend_data_5_h));
    wire adt_pend_data_4_h;
    LUT1 #(.INIT(2'h2)) pend_data_4_1_3 (.F(adt_pend_data_4_h), .I0(pend_data_b[4]));
    wire adt_pend_data_4_h2;
    LUT1 #(.INIT(2'h2)) pend_data_4_2_3 (.F(adt_pend_data_4_h2), .I0(adt_pend_data_4_h));
    wire adt_pend_data_3_h;
    LUT1 #(.INIT(2'h2)) pend_data_3_2_3 (.F(adt_pend_data_3_h), .I0(pend_data_b3_h));
    wire adt_pend_data_2_h;
    LUT1 #(.INIT(2'h2)) pend_data_2_1_3 (.F(adt_pend_data_2_h), .I0(pend_data_b[2]));
    wire adt_pend_data_2_h2;
    LUT1 #(.INIT(2'h2)) pend_data_2_2_3 (.F(adt_pend_data_2_h2), .I0(adt_pend_data_2_h));
    wire adt_pend_data_1_h;
    LUT1 #(.INIT(2'h2)) pend_data_1_1_3 (.F(adt_pend_data_1_h), .I0(pend_data_b[1]));
    wire adt_pend_data_1_h2;
    LUT1 #(.INIT(2'h2)) pend_data_1_2_3 (.F(adt_pend_data_1_h2), .I0(adt_pend_data_1_h));
    wire adt_pend_data_0_h;
    LUT1 #(.INIT(2'h2)) pend_data_0_1_3 (.F(adt_pend_data_0_h), .I0(pend_data_b[0]));
    wire adt_pend_data_0_h2;
    LUT1 #(.INIT(2'h2)) pend_data_0_2_3 (.F(adt_pend_data_0_h2), .I0(adt_pend_data_0_h));
    wire adt_pend_addr_6_h;
    LUT1 #(.INIT(2'h2)) pend_addr_6_0_3 (.F(adt_pend_addr_6_h), .I0(pend_addr[6]));
    wire adt_pend_addr_6_h1;
    LUT1 #(.INIT(2'h2)) pend_addr_6_1_3 (.F(adt_pend_addr_6_h1), .I0(adt_pend_addr_6_h));
    wire adt_pend_addr_6_h2;
    LUT1 #(.INIT(2'h2)) pend_addr_6_2_3 (.F(adt_pend_addr_6_h2), .I0(adt_pend_addr_6_h1));
    wire adt_pend_addr_5_h;
    LUT1 #(.INIT(2'h2)) pend_addr_5_0_3 (.F(adt_pend_addr_5_h), .I0(pend_addr[5]));
    wire adt_pend_addr_5_h1;
    LUT1 #(.INIT(2'h2)) pend_addr_5_1_3 (.F(adt_pend_addr_5_h1), .I0(adt_pend_addr_5_h));
    wire adt_pend_addr_5_h2;
    LUT1 #(.INIT(2'h2)) pend_addr_5_2_3 (.F(adt_pend_addr_5_h2), .I0(adt_pend_addr_5_h1));
    wire adt_pend_addr_4_h;
    LUT1 #(.INIT(2'h2)) pend_addr_4_0_3 (.F(adt_pend_addr_4_h), .I0(pend_addr[4]));
    wire adt_pend_addr_4_h1;
    LUT1 #(.INIT(2'h2)) pend_addr_4_1_3 (.F(adt_pend_addr_4_h1), .I0(adt_pend_addr_4_h));
    wire adt_pend_addr_4_h2;
    LUT1 #(.INIT(2'h2)) pend_addr_4_2_3 (.F(adt_pend_addr_4_h2), .I0(adt_pend_addr_4_h1));
    wire adt_pend_addr_3_h;
    LUT1 #(.INIT(2'h2)) pend_addr_3_0_3 (.F(adt_pend_addr_3_h), .I0(pend_addr[3]));
    wire adt_pend_addr_3_h1;
    LUT1 #(.INIT(2'h2)) pend_addr_3_1_3 (.F(adt_pend_addr_3_h1), .I0(adt_pend_addr_3_h));
    wire adt_pend_addr_3_h2;
    LUT1 #(.INIT(2'h2)) pend_addr_3_2_3 (.F(adt_pend_addr_3_h2), .I0(adt_pend_addr_3_h1));
    wire adt_pend_addr_2_h;
    LUT1 #(.INIT(2'h2)) pend_addr_2_0_3 (.F(adt_pend_addr_2_h), .I0(pend_addr[2]));
    wire adt_pend_addr_2_h1;
    LUT1 #(.INIT(2'h2)) pend_addr_2_1_3 (.F(adt_pend_addr_2_h1), .I0(adt_pend_addr_2_h));
    wire adt_pend_addr_2_h2;
    LUT1 #(.INIT(2'h2)) pend_addr_2_2_3 (.F(adt_pend_addr_2_h2), .I0(adt_pend_addr_2_h1));
    wire adt_pend_addr_1_h;
    LUT1 #(.INIT(2'h2)) pend_addr_1_0_3 (.F(adt_pend_addr_1_h), .I0(pend_addr[1]));
    wire adt_pend_addr_1_h1;
    LUT1 #(.INIT(2'h2)) pend_addr_1_1_3 (.F(adt_pend_addr_1_h1), .I0(adt_pend_addr_1_h));
    wire adt_pend_addr_1_h2;
    LUT1 #(.INIT(2'h2)) pend_addr_1_2_3 (.F(adt_pend_addr_1_h2), .I0(adt_pend_addr_1_h1));
    wire adt_pend_addr_0_h;
    LUT1 #(.INIT(2'h2)) pend_addr_0_0_3 (.F(adt_pend_addr_0_h), .I0(pend_addr[0]));
    wire adt_pend_addr_0_h1;
    LUT1 #(.INIT(2'h2)) pend_addr_0_1_3 (.F(adt_pend_addr_0_h1), .I0(adt_pend_addr_0_h));
    wire adt_pend_addr_0_h2;
    LUT1 #(.INIT(2'h2)) pend_addr_0_2_3 (.F(adt_pend_addr_0_h2), .I0(adt_pend_addr_0_h1));
    wire adt_timeout_cnt_31_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_31_0_3 (.F(adt_timeout_cnt_31_h), .I0(timeout_cnt[31]));
    wire adt_timeout_cnt_31_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_31_1_3 (.F(adt_timeout_cnt_31_h1), .I0(adt_timeout_cnt_31_h));
    wire adt_timeout_cnt_31_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_31_2_3 (.F(adt_timeout_cnt_31_h2), .I0(adt_timeout_cnt_31_h1));
    wire adt_timeout_cnt_30_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_30_0_3 (.F(adt_timeout_cnt_30_h), .I0(timeout_cnt[30]));
    wire adt_timeout_cnt_30_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_30_1_3 (.F(adt_timeout_cnt_30_h1), .I0(adt_timeout_cnt_30_h));
    wire adt_timeout_cnt_30_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_30_2_3 (.F(adt_timeout_cnt_30_h2), .I0(adt_timeout_cnt_30_h1));
    wire adt_timeout_cnt_29_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_29_1_3 (.F(adt_timeout_cnt_29_h), .I0(timeout_cnt_29_h));
    wire adt_timeout_cnt_29_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_29_2_3 (.F(adt_timeout_cnt_29_h2), .I0(adt_timeout_cnt_29_h));
    wire adt_timeout_cnt_28_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_28_0_3 (.F(adt_timeout_cnt_28_h), .I0(timeout_cnt[28]));
    wire adt_timeout_cnt_28_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_28_1_3 (.F(adt_timeout_cnt_28_h1), .I0(adt_timeout_cnt_28_h));
    wire adt_timeout_cnt_28_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_28_2_3 (.F(adt_timeout_cnt_28_h2), .I0(adt_timeout_cnt_28_h1));
    wire adt_timeout_cnt_27_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_27_0_3 (.F(adt_timeout_cnt_27_h), .I0(timeout_cnt[27]));
    wire adt_timeout_cnt_27_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_27_1_3 (.F(adt_timeout_cnt_27_h1), .I0(adt_timeout_cnt_27_h));
    wire adt_timeout_cnt_27_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_27_2_3 (.F(adt_timeout_cnt_27_h2), .I0(adt_timeout_cnt_27_h1));
    wire adt_timeout_cnt_26_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_26_0_3 (.F(adt_timeout_cnt_26_h), .I0(timeout_cnt[26]));
    wire adt_timeout_cnt_26_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_26_1_3 (.F(adt_timeout_cnt_26_h1), .I0(adt_timeout_cnt_26_h));
    wire adt_timeout_cnt_26_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_26_2_3 (.F(adt_timeout_cnt_26_h2), .I0(adt_timeout_cnt_26_h1));
    wire adt_timeout_cnt_25_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_25_2_3 (.F(adt_timeout_cnt_25_h), .I0(timeout25_d));
    wire adt_timeout_cnt_24_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_24_0_5 (.F(adt_timeout_cnt_24_h), .I0(timeout_cnt[24]));
    wire adt_timeout_cnt_24_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_24_1_5 (.F(adt_timeout_cnt_24_h1), .I0(adt_timeout_cnt_24_h));
    wire adt_timeout_cnt_24_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_24_2_5 (.F(adt_timeout_cnt_24_h2), .I0(adt_timeout_cnt_24_h1));
    wire adt_timeout_cnt_24_h3;
    LUT1 #(.INIT(2'h2)) timeout_cnt_24_3_5 (.F(adt_timeout_cnt_24_h3), .I0(adt_timeout_cnt_24_h2));
    wire adt_timeout_cnt_24_h4;
    LUT1 #(.INIT(2'h2)) timeout_cnt_24_4_5 (.F(adt_timeout_cnt_24_h4), .I0(adt_timeout_cnt_24_h3));
    wire adt_timeout_cnt_23_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_23_0_3 (.F(adt_timeout_cnt_23_h), .I0(timeout_cnt[23]));
    wire adt_timeout_cnt_23_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_23_1_3 (.F(adt_timeout_cnt_23_h1), .I0(adt_timeout_cnt_23_h));
    wire adt_timeout_cnt_23_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_23_2_3 (.F(adt_timeout_cnt_23_h2), .I0(adt_timeout_cnt_23_h1));
    wire adt_timeout_cnt_22_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_22_0_3 (.F(adt_timeout_cnt_22_h), .I0(timeout_cnt[22]));
    wire adt_timeout_cnt_22_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_22_1_3 (.F(adt_timeout_cnt_22_h1), .I0(adt_timeout_cnt_22_h));
    wire adt_timeout_cnt_22_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_22_2_3 (.F(adt_timeout_cnt_22_h2), .I0(adt_timeout_cnt_22_h1));
    wire adt_timeout_cnt_21_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_21_0_3 (.F(adt_timeout_cnt_21_h), .I0(timeout_cnt[21]));
    wire adt_timeout_cnt_21_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_21_1_3 (.F(adt_timeout_cnt_21_h1), .I0(adt_timeout_cnt_21_h));
    wire adt_timeout_cnt_21_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_21_2_3 (.F(adt_timeout_cnt_21_h2), .I0(adt_timeout_cnt_21_h1));
    wire adt_timeout_cnt_20_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_20_0_3 (.F(adt_timeout_cnt_20_h), .I0(timeout_cnt[20]));
    wire adt_timeout_cnt_20_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_20_1_3 (.F(adt_timeout_cnt_20_h1), .I0(adt_timeout_cnt_20_h));
    wire adt_timeout_cnt_20_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_20_2_3 (.F(adt_timeout_cnt_20_h2), .I0(adt_timeout_cnt_20_h1));
    wire adt_timeout_cnt_19_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_19_0_3 (.F(adt_timeout_cnt_19_h), .I0(timeout_cnt[19]));
    wire adt_timeout_cnt_19_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_19_1_3 (.F(adt_timeout_cnt_19_h1), .I0(adt_timeout_cnt_19_h));
    wire adt_timeout_cnt_19_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_19_2_3 (.F(adt_timeout_cnt_19_h2), .I0(adt_timeout_cnt_19_h1));
    wire adt_timeout_cnt_18_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_18_0_3 (.F(adt_timeout_cnt_18_h), .I0(timeout_cnt[18]));
    wire adt_timeout_cnt_18_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_18_1_3 (.F(adt_timeout_cnt_18_h1), .I0(adt_timeout_cnt_18_h));
    wire adt_timeout_cnt_18_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_18_2_3 (.F(adt_timeout_cnt_18_h2), .I0(adt_timeout_cnt_18_h1));
    wire adt_timeout_cnt_17_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_17_0_3 (.F(adt_timeout_cnt_17_h), .I0(timeout_cnt[17]));
    wire adt_timeout_cnt_17_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_17_1_3 (.F(adt_timeout_cnt_17_h1), .I0(adt_timeout_cnt_17_h));
    wire adt_timeout_cnt_17_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_17_2_3 (.F(adt_timeout_cnt_17_h2), .I0(adt_timeout_cnt_17_h1));
    wire adt_timeout_cnt_16_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_16_1_3 (.F(adt_timeout_cnt_16_h), .I0(timeout_cnt_16_h));
    wire adt_timeout_cnt_16_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_16_2_3 (.F(adt_timeout_cnt_16_h2), .I0(adt_timeout_cnt_16_h));
    wire adt_timeout_cnt_15_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_15_0_3 (.F(adt_timeout_cnt_15_h), .I0(timeout_cnt[15]));
    wire adt_timeout_cnt_15_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_15_1_3 (.F(adt_timeout_cnt_15_h1), .I0(adt_timeout_cnt_15_h));
    wire adt_timeout_cnt_15_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_15_2_3 (.F(adt_timeout_cnt_15_h2), .I0(adt_timeout_cnt_15_h1));
    wire adt_timeout_cnt_14_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_14_1_3 (.F(adt_timeout_cnt_14_h), .I0(timeout_cnt_14_h));
    wire adt_timeout_cnt_14_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_14_2_3 (.F(adt_timeout_cnt_14_h2), .I0(adt_timeout_cnt_14_h));
    wire adt_timeout_cnt_13_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_13_0_3 (.F(adt_timeout_cnt_13_h), .I0(timeout_cnt[13]));
    wire adt_timeout_cnt_13_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_13_1_3 (.F(adt_timeout_cnt_13_h1), .I0(adt_timeout_cnt_13_h));
    wire adt_timeout_cnt_13_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_13_2_3 (.F(adt_timeout_cnt_13_h2), .I0(adt_timeout_cnt_13_h1));
    wire adt_timeout_cnt_12_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_12_0_3 (.F(adt_timeout_cnt_12_h), .I0(timeout_cnt[12]));
    wire adt_timeout_cnt_12_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_12_1_3 (.F(adt_timeout_cnt_12_h1), .I0(adt_timeout_cnt_12_h));
    wire adt_timeout_cnt_12_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_12_2_3 (.F(adt_timeout_cnt_12_h2), .I0(adt_timeout_cnt_12_h1));
    wire adt_timeout_cnt_11_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_11_0_3 (.F(adt_timeout_cnt_11_h), .I0(timeout_cnt[11]));
    wire adt_timeout_cnt_11_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_11_1_3 (.F(adt_timeout_cnt_11_h1), .I0(adt_timeout_cnt_11_h));
    wire adt_timeout_cnt_11_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_11_2_3 (.F(adt_timeout_cnt_11_h2), .I0(adt_timeout_cnt_11_h1));
    wire adt_timeout_cnt_10_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_10_0_3 (.F(adt_timeout_cnt_10_h), .I0(timeout_cnt[10]));
    wire adt_timeout_cnt_10_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_10_1_3 (.F(adt_timeout_cnt_10_h1), .I0(adt_timeout_cnt_10_h));
    wire adt_timeout_cnt_10_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_10_2_3 (.F(adt_timeout_cnt_10_h2), .I0(adt_timeout_cnt_10_h1));
    wire adt_timeout_cnt_9_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_9_0_3 (.F(adt_timeout_cnt_9_h), .I0(timeout_cnt[9]));
    wire adt_timeout_cnt_9_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_9_1_3 (.F(adt_timeout_cnt_9_h1), .I0(adt_timeout_cnt_9_h));
    wire adt_timeout_cnt_9_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_9_2_3 (.F(adt_timeout_cnt_9_h2), .I0(adt_timeout_cnt_9_h1));
    wire adt_timeout_cnt_8_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_8_0_3 (.F(adt_timeout_cnt_8_h), .I0(timeout_cnt[8]));
    wire adt_timeout_cnt_8_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_8_1_3 (.F(adt_timeout_cnt_8_h1), .I0(adt_timeout_cnt_8_h));
    wire adt_timeout_cnt_8_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_8_2_3 (.F(adt_timeout_cnt_8_h2), .I0(adt_timeout_cnt_8_h1));
    wire adt_timeout_cnt_7_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_7_0_3 (.F(adt_timeout_cnt_7_h), .I0(timeout_cnt[7]));
    wire adt_timeout_cnt_7_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_7_1_3 (.F(adt_timeout_cnt_7_h1), .I0(adt_timeout_cnt_7_h));
    wire adt_timeout_cnt_7_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_7_2_3 (.F(adt_timeout_cnt_7_h2), .I0(adt_timeout_cnt_7_h1));
    wire adt_timeout_cnt_6_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_6_0_3 (.F(adt_timeout_cnt_6_h), .I0(timeout_cnt[6]));
    wire adt_timeout_cnt_6_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_6_1_3 (.F(adt_timeout_cnt_6_h1), .I0(adt_timeout_cnt_6_h));
    wire adt_timeout_cnt_6_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_6_2_3 (.F(adt_timeout_cnt_6_h2), .I0(adt_timeout_cnt_6_h1));
    wire adt_timeout_cnt_5_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_5_0_3 (.F(adt_timeout_cnt_5_h), .I0(timeout_cnt[5]));
    wire adt_timeout_cnt_5_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_5_1_3 (.F(adt_timeout_cnt_5_h1), .I0(adt_timeout_cnt_5_h));
    wire adt_timeout_cnt_5_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_5_2_3 (.F(adt_timeout_cnt_5_h2), .I0(adt_timeout_cnt_5_h1));
    wire adt_timeout_cnt_4_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_4_0_3 (.F(adt_timeout_cnt_4_h), .I0(timeout_cnt[4]));
    wire adt_timeout_cnt_4_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_4_1_3 (.F(adt_timeout_cnt_4_h1), .I0(adt_timeout_cnt_4_h));
    wire adt_timeout_cnt_4_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_4_2_3 (.F(adt_timeout_cnt_4_h2), .I0(adt_timeout_cnt_4_h1));
    wire adt_timeout_cnt_3_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_3_0_3 (.F(adt_timeout_cnt_3_h), .I0(timeout_cnt[3]));
    wire adt_timeout_cnt_3_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_3_1_3 (.F(adt_timeout_cnt_3_h1), .I0(adt_timeout_cnt_3_h));
    wire adt_timeout_cnt_3_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_3_2_3 (.F(adt_timeout_cnt_3_h2), .I0(adt_timeout_cnt_3_h1));
    wire adt_timeout_cnt_2_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_2_0_3 (.F(adt_timeout_cnt_2_h), .I0(timeout_cnt[2]));
    wire adt_timeout_cnt_2_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_2_1_3 (.F(adt_timeout_cnt_2_h1), .I0(adt_timeout_cnt_2_h));
    wire adt_timeout_cnt_2_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_2_2_3 (.F(adt_timeout_cnt_2_h2), .I0(adt_timeout_cnt_2_h1));
    wire adt_timeout_cnt_1_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_1_0_3 (.F(adt_timeout_cnt_1_h), .I0(timeout_cnt[1]));
    wire adt_timeout_cnt_1_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_1_1_3 (.F(adt_timeout_cnt_1_h1), .I0(adt_timeout_cnt_1_h));
    wire adt_timeout_cnt_1_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_1_2_3 (.F(adt_timeout_cnt_1_h2), .I0(adt_timeout_cnt_1_h1));
    wire adt_timeout_cnt_0_h;
    LUT1 #(.INIT(2'h2)) timeout_cnt_0_0_3 (.F(adt_timeout_cnt_0_h), .I0(timeout_cnt[0]));
    wire adt_timeout_cnt_0_h1;
    LUT1 #(.INIT(2'h2)) timeout_cnt_0_1_3 (.F(adt_timeout_cnt_0_h1), .I0(adt_timeout_cnt_0_h));
    wire adt_timeout_cnt_0_h2;
    LUT1 #(.INIT(2'h2)) timeout_cnt_0_2_3 (.F(adt_timeout_cnt_0_h2), .I0(adt_timeout_cnt_0_h1));
    wire adt_first_is_ptr_0_h;
    LUT1 #(.INIT(2'h2)) first_is_ptr_0_2_3 (.F(adt_first_is_ptr_0_h), .I0(first_is_ptr_d));
    wire adt_ack_hold_0_h;
    LUT1 #(.INIT(2'h2)) ack_hold_0_0_3 (.F(adt_ack_hold_0_h), .I0(ack_hold));
    wire adt_ack_hold_0_h1;
    LUT1 #(.INIT(2'h2)) ack_hold_0_1_3 (.F(adt_ack_hold_0_h1), .I0(adt_ack_hold_0_h));
    wire adt_ack_hold_0_h2;
    LUT1 #(.INIT(2'h2)) ack_hold_0_2_3 (.F(adt_ack_hold_0_h2), .I0(adt_ack_hold_0_h1));
    wire adt_sda_low_r_0_h;
    LUT1 #(.INIT(2'h2)) sda_low_r_0_0_3 (.F(adt_sda_low_r_0_h), .I0(sda_low_r));
    wire adt_sda_low_r_0_h1;
    LUT1 #(.INIT(2'h2)) sda_low_r_0_1_3 (.F(adt_sda_low_r_0_h1), .I0(adt_sda_low_r_0_h));
    wire adt_sda_low_r_0_h2;
    LUT1 #(.INIT(2'h2)) sda_low_r_0_2_3 (.F(adt_sda_low_r_0_h2), .I0(adt_sda_low_r_0_h1));
    wire adt_addr_match_0_h;
    LUT1 #(.INIT(2'h2)) addr_match_0_0_3 (.F(adt_addr_match_0_h), .I0(addr_match));
    wire adt_addr_match_0_h1;
    LUT1 #(.INIT(2'h2)) addr_match_0_1_3 (.F(adt_addr_match_0_h1), .I0(adt_addr_match_0_h));
    wire adt_addr_match_0_h2;
    LUT1 #(.INIT(2'h2)) addr_match_0_2_3 (.F(adt_addr_match_0_h2), .I0(adt_addr_match_0_h1));
    wire adt_cur_rw_0_h;
    LUT1 #(.INIT(2'h2)) cur_rw_0_0_3 (.F(adt_cur_rw_0_h), .I0(cur_rw));
    wire adt_cur_rw_0_h1;
    LUT1 #(.INIT(2'h2)) cur_rw_0_1_3 (.F(adt_cur_rw_0_h1), .I0(adt_cur_rw_0_h));
    wire adt_cur_rw_0_h2;
    LUT1 #(.INIT(2'h2)) cur_rw_0_2_3 (.F(adt_cur_rw_0_h2), .I0(adt_cur_rw_0_h1));
    wire adt_rd_load_q_0_h;
    LUT1 #(.INIT(2'h2)) rd_load_q_0_0_3 (.F(adt_rd_load_q_0_h), .I0(rd_load_q));
    wire adt_rd_load_q_0_h1;
    LUT1 #(.INIT(2'h2)) rd_load_q_0_1_3 (.F(adt_rd_load_q_0_h1), .I0(adt_rd_load_q_0_h));
    wire adt_rd_load_q_0_h2;
    LUT1 #(.INIT(2'h2)) rd_load_q_0_2_3 (.F(adt_rd_load_q_0_h2), .I0(adt_rd_load_q_0_h1));
    wire adt_rd_addr_6_h;
    LUT1 #(.INIT(2'h2)) rd_addr_6_1_4 (.F(adt_rd_addr_6_h), .I0(rd_addr_6_h));
    wire adt_rd_addr_6_h2;
    LUT1 #(.INIT(2'h2)) rd_addr_6_2_4 (.F(adt_rd_addr_6_h2), .I0(adt_rd_addr_6_h));
    wire adt_rd_addr_6_h3;
    LUT1 #(.INIT(2'h2)) rd_addr_6_3_4 (.F(adt_rd_addr_6_h3), .I0(adt_rd_addr_6_h2));
    wire adt_rd_addr_5_h;
    LUT1 #(.INIT(2'h2)) rd_addr_5_2_4 (.F(adt_rd_addr_5_h), .I0(rd_addr_5_d));
    wire adt_rd_addr_5_h3;
    LUT1 #(.INIT(2'h2)) rd_addr_5_3_4 (.F(adt_rd_addr_5_h3), .I0(adt_rd_addr_5_h));
    wire adt_rd_addr_4_h;
    LUT1 #(.INIT(2'h2)) rd_addr_4_2_3 (.F(adt_rd_addr_4_h), .I0(rd_addr_4_d));
    wire adt_rd_addr_3_h;
    LUT1 #(.INIT(2'h2)) rd_addr_3_2_3 (.F(adt_rd_addr_3_h), .I0(rd_addr_3_d));
    wire adt_rd_addr_2_h;
    LUT1 #(.INIT(2'h2)) rd_addr_2_2_4 (.F(adt_rd_addr_2_h), .I0(rd_addr_2_d));
    wire adt_rd_addr_2_h3;
    LUT1 #(.INIT(2'h2)) rd_addr_2_3_4 (.F(adt_rd_addr_2_h3), .I0(adt_rd_addr_2_h));
    wire adt_rd_addr_1_h;
    LUT1 #(.INIT(2'h2)) rd_addr_1_2_3 (.F(adt_rd_addr_1_h), .I0(rd_addr_1_d));
    wire adt_rd_addr_0_h;
    LUT1 #(.INIT(2'h2)) rd_addr_0_2_5 (.F(adt_rd_addr_0_h), .I0(rd_addr_0_d));
    wire adt_rd_addr_0_h3;
    LUT1 #(.INIT(2'h2)) rd_addr_0_3_5 (.F(adt_rd_addr_0_h3), .I0(adt_rd_addr_0_h));
    wire adt_rd_addr_0_h4;
    LUT1 #(.INIT(2'h2)) rd_addr_0_4_5 (.F(adt_rd_addr_0_h4), .I0(adt_rd_addr_0_h3));
    wire adt_ptr_6_h;
    LUT1 #(.INIT(2'h2)) ptr_6_0_3 (.F(adt_ptr_6_h), .I0(ptr[6]));
    wire adt_ptr_6_h1;
    LUT1 #(.INIT(2'h2)) ptr_6_1_3 (.F(adt_ptr_6_h1), .I0(adt_ptr_6_h));
    wire adt_ptr_6_h2;
    LUT1 #(.INIT(2'h2)) ptr_6_2_3 (.F(adt_ptr_6_h2), .I0(adt_ptr_6_h1));
    wire adt_ptr_5_h;
    LUT1 #(.INIT(2'h2)) ptr_5_0_3 (.F(adt_ptr_5_h), .I0(ptr[5]));
    wire adt_ptr_5_h1;
    LUT1 #(.INIT(2'h2)) ptr_5_1_3 (.F(adt_ptr_5_h1), .I0(adt_ptr_5_h));
    wire adt_ptr_5_h2;
    LUT1 #(.INIT(2'h2)) ptr_5_2_3 (.F(adt_ptr_5_h2), .I0(adt_ptr_5_h1));
    wire adt_ptr_4_h;
    LUT1 #(.INIT(2'h2)) ptr_4_0_6 (.F(adt_ptr_4_h), .I0(ptr[4]));
    wire adt_ptr_4_h1;
    LUT1 #(.INIT(2'h2)) ptr_4_1_6 (.F(adt_ptr_4_h1), .I0(adt_ptr_4_h));
    wire adt_ptr_4_h2;
    LUT1 #(.INIT(2'h2)) ptr_4_2_6 (.F(adt_ptr_4_h2), .I0(adt_ptr_4_h1));
    wire adt_ptr_4_h3;
    LUT1 #(.INIT(2'h2)) ptr_4_3_6 (.F(adt_ptr_4_h3), .I0(adt_ptr_4_h2));
    wire adt_ptr_4_h4;
    LUT1 #(.INIT(2'h2)) ptr_4_4_6 (.F(adt_ptr_4_h4), .I0(adt_ptr_4_h3));
    wire adt_ptr_4_h5;
    LUT1 #(.INIT(2'h2)) ptr_4_5_6 (.F(adt_ptr_4_h5), .I0(adt_ptr_4_h4));
    wire adt_ptr_3_h;
    LUT1 #(.INIT(2'h2)) ptr_3_0_3 (.F(adt_ptr_3_h), .I0(ptr[3]));
    wire adt_ptr_3_h1;
    LUT1 #(.INIT(2'h2)) ptr_3_1_3 (.F(adt_ptr_3_h1), .I0(adt_ptr_3_h));
    wire adt_ptr_3_h2;
    LUT1 #(.INIT(2'h2)) ptr_3_2_3 (.F(adt_ptr_3_h2), .I0(adt_ptr_3_h1));
    wire adt_ptr_2_h;
    LUT1 #(.INIT(2'h2)) ptr_2_0_5 (.F(adt_ptr_2_h), .I0(ptr[2]));
    wire adt_ptr_2_h1;
    LUT1 #(.INIT(2'h2)) ptr_2_1_5 (.F(adt_ptr_2_h1), .I0(adt_ptr_2_h));
    wire adt_ptr_2_h2;
    LUT1 #(.INIT(2'h2)) ptr_2_2_5 (.F(adt_ptr_2_h2), .I0(adt_ptr_2_h1));
    wire adt_ptr_2_h3;
    LUT1 #(.INIT(2'h2)) ptr_2_3_5 (.F(adt_ptr_2_h3), .I0(adt_ptr_2_h2));
    wire adt_ptr_2_h4;
    LUT1 #(.INIT(2'h2)) ptr_2_4_5 (.F(adt_ptr_2_h4), .I0(adt_ptr_2_h3));
    wire adt_ptr_1_h;
    LUT1 #(.INIT(2'h2)) ptr_1_0_3 (.F(adt_ptr_1_h), .I0(ptr[1]));
    wire adt_ptr_1_h1;
    LUT1 #(.INIT(2'h2)) ptr_1_1_3 (.F(adt_ptr_1_h1), .I0(adt_ptr_1_h));
    wire adt_ptr_1_h2;
    LUT1 #(.INIT(2'h2)) ptr_1_2_3 (.F(adt_ptr_1_h2), .I0(adt_ptr_1_h1));
    wire adt_ptr_0_h;
    LUT1 #(.INIT(2'h2)) ptr_0_0_3 (.F(adt_ptr_0_h), .I0(ptr[0]));
    wire adt_ptr_0_h1;
    LUT1 #(.INIT(2'h2)) ptr_0_1_3 (.F(adt_ptr_0_h1), .I0(adt_ptr_0_h));
    wire adt_ptr_0_h2;
    LUT1 #(.INIT(2'h2)) ptr_0_2_3 (.F(adt_ptr_0_h2), .I0(adt_ptr_0_h1));
    wire adt_tx_bit_2_h;
    LUT1 #(.INIT(2'h2)) tx_bit_2_0_3 (.F(adt_tx_bit_2_h), .I0(tx_bit[2]));
    wire adt_tx_bit_2_h1;
    LUT1 #(.INIT(2'h2)) tx_bit_2_1_3 (.F(adt_tx_bit_2_h1), .I0(adt_tx_bit_2_h));
    wire adt_tx_bit_2_h2;
    LUT1 #(.INIT(2'h2)) tx_bit_2_2_3 (.F(adt_tx_bit_2_h2), .I0(adt_tx_bit_2_h1));
    wire adt_tx_bit_1_h;
    LUT1 #(.INIT(2'h2)) tx_bit_1_0_3 (.F(adt_tx_bit_1_h), .I0(tx_bit[1]));
    wire adt_tx_bit_1_h1;
    LUT1 #(.INIT(2'h2)) tx_bit_1_1_3 (.F(adt_tx_bit_1_h1), .I0(adt_tx_bit_1_h));
    wire adt_tx_bit_1_h2;
    LUT1 #(.INIT(2'h2)) tx_bit_1_2_3 (.F(adt_tx_bit_1_h2), .I0(adt_tx_bit_1_h1));
    wire adt_tx_bit_0_h;
    LUT1 #(.INIT(2'h2)) tx_bit_0_0_3 (.F(adt_tx_bit_0_h), .I0(tx_bit[0]));
    wire adt_tx_bit_0_h1;
    LUT1 #(.INIT(2'h2)) tx_bit_0_1_3 (.F(adt_tx_bit_0_h1), .I0(adt_tx_bit_0_h));
    wire adt_tx_bit_0_h2;
    LUT1 #(.INIT(2'h2)) tx_bit_0_2_3 (.F(adt_tx_bit_0_h2), .I0(adt_tx_bit_0_h1));
    wire adt_phase_8_h;
    LUT1 #(.INIT(2'h2)) phase_8_0_3 (.F(adt_phase_8_h), .I0(phase[8]));
    wire adt_phase_8_h1;
    LUT1 #(.INIT(2'h2)) phase_8_1_3 (.F(adt_phase_8_h1), .I0(adt_phase_8_h));
    wire adt_phase_8_h2;
    LUT1 #(.INIT(2'h2)) phase_8_2_3 (.F(adt_phase_8_h2), .I0(adt_phase_8_h1));
    wire adt_phase_7_h;
    LUT1 #(.INIT(2'h2)) phase_7_0_3 (.F(adt_phase_7_h), .I0(phase[7]));
    wire adt_phase_7_h1;
    LUT1 #(.INIT(2'h2)) phase_7_1_3 (.F(adt_phase_7_h1), .I0(adt_phase_7_h));
    wire adt_phase_7_h2;
    LUT1 #(.INIT(2'h2)) phase_7_2_3 (.F(adt_phase_7_h2), .I0(adt_phase_7_h1));
    wire adt_phase_6_h;
    LUT1 #(.INIT(2'h2)) phase_6_0_3 (.F(adt_phase_6_h), .I0(phase[6]));
    wire adt_phase_6_h1;
    LUT1 #(.INIT(2'h2)) phase_6_1_3 (.F(adt_phase_6_h1), .I0(adt_phase_6_h));
    wire adt_phase_6_h2;
    LUT1 #(.INIT(2'h2)) phase_6_2_3 (.F(adt_phase_6_h2), .I0(adt_phase_6_h1));
    wire adt_phase_5_h;
    LUT1 #(.INIT(2'h2)) phase_5_0_3 (.F(adt_phase_5_h), .I0(phase[5]));
    wire adt_phase_5_h1;
    LUT1 #(.INIT(2'h2)) phase_5_1_3 (.F(adt_phase_5_h1), .I0(adt_phase_5_h));
    wire adt_phase_5_h2;
    LUT1 #(.INIT(2'h2)) phase_5_2_3 (.F(adt_phase_5_h2), .I0(adt_phase_5_h1));
    wire adt_phase_4_h;
    LUT1 #(.INIT(2'h2)) phase_4_0_3 (.F(adt_phase_4_h), .I0(phase[4]));
    wire adt_phase_4_h1;
    LUT1 #(.INIT(2'h2)) phase_4_1_3 (.F(adt_phase_4_h1), .I0(adt_phase_4_h));
    wire adt_phase_4_h2;
    LUT1 #(.INIT(2'h2)) phase_4_2_3 (.F(adt_phase_4_h2), .I0(adt_phase_4_h1));
    wire adt_phase_3_h;
    LUT1 #(.INIT(2'h2)) phase_3_0_3 (.F(adt_phase_3_h), .I0(phase[3]));
    wire adt_phase_3_h1;
    LUT1 #(.INIT(2'h2)) phase_3_1_3 (.F(adt_phase_3_h1), .I0(adt_phase_3_h));
    wire adt_phase_3_h2;
    LUT1 #(.INIT(2'h2)) phase_3_2_3 (.F(adt_phase_3_h2), .I0(adt_phase_3_h1));
    wire adt_phase_2_h;
    LUT1 #(.INIT(2'h2)) phase_2_0_3 (.F(adt_phase_2_h), .I0(phase[2]));
    wire adt_phase_2_h1;
    LUT1 #(.INIT(2'h2)) phase_2_1_3 (.F(adt_phase_2_h1), .I0(adt_phase_2_h));
    wire adt_phase_2_h2;
    LUT1 #(.INIT(2'h2)) phase_2_2_3 (.F(adt_phase_2_h2), .I0(adt_phase_2_h1));
    wire adt_phase_1_h;
    LUT1 #(.INIT(2'h2)) phase_1_0_3 (.F(adt_phase_1_h), .I0(phase[1]));
    wire adt_phase_1_h1;
    LUT1 #(.INIT(2'h2)) phase_1_1_3 (.F(adt_phase_1_h1), .I0(adt_phase_1_h));
    wire adt_phase_1_h2;
    LUT1 #(.INIT(2'h2)) phase_1_2_3 (.F(adt_phase_1_h2), .I0(adt_phase_1_h1));
    wire adt_phase_0_h;
    LUT1 #(.INIT(2'h2)) phase_0_0_3 (.F(adt_phase_0_h), .I0(phase[0]));
    wire adt_phase_0_h1;
    LUT1 #(.INIT(2'h2)) phase_0_1_3 (.F(adt_phase_0_h1), .I0(adt_phase_0_h));
    wire adt_phase_0_h2;
    LUT1 #(.INIT(2'h2)) phase_0_2_3 (.F(adt_phase_0_h2), .I0(adt_phase_0_h1));
    wire adt_tx_shift_7_h;
    LUT1 #(.INIT(2'h2)) tx_shift_7_0_3 (.F(adt_tx_shift_7_h), .I0(tx_shift[7]));
    wire adt_tx_shift_7_h1;
    LUT1 #(.INIT(2'h2)) tx_shift_7_1_3 (.F(adt_tx_shift_7_h1), .I0(adt_tx_shift_7_h));
    wire adt_tx_shift_7_h2;
    LUT1 #(.INIT(2'h2)) tx_shift_7_2_3 (.F(adt_tx_shift_7_h2), .I0(adt_tx_shift_7_h1));
    wire adt_tx_shift_6_h;
    LUT1 #(.INIT(2'h2)) tx_shift_6_0_3 (.F(adt_tx_shift_6_h), .I0(tx_shift[6]));
    wire adt_tx_shift_6_h1;
    LUT1 #(.INIT(2'h2)) tx_shift_6_1_3 (.F(adt_tx_shift_6_h1), .I0(adt_tx_shift_6_h));
    wire adt_tx_shift_6_h2;
    LUT1 #(.INIT(2'h2)) tx_shift_6_2_3 (.F(adt_tx_shift_6_h2), .I0(adt_tx_shift_6_h1));
    wire adt_tx_shift_5_h;
    LUT1 #(.INIT(2'h2)) tx_shift_5_0_3 (.F(adt_tx_shift_5_h), .I0(tx_shift[5]));
    wire adt_tx_shift_5_h1;
    LUT1 #(.INIT(2'h2)) tx_shift_5_1_3 (.F(adt_tx_shift_5_h1), .I0(adt_tx_shift_5_h));
    wire adt_tx_shift_5_h2;
    LUT1 #(.INIT(2'h2)) tx_shift_5_2_3 (.F(adt_tx_shift_5_h2), .I0(adt_tx_shift_5_h1));
    wire adt_tx_shift_4_h;
    LUT1 #(.INIT(2'h2)) tx_shift_4_0_3 (.F(adt_tx_shift_4_h), .I0(tx_shift[4]));
    wire adt_tx_shift_4_h1;
    LUT1 #(.INIT(2'h2)) tx_shift_4_1_3 (.F(adt_tx_shift_4_h1), .I0(adt_tx_shift_4_h));
    wire adt_tx_shift_4_h2;
    LUT1 #(.INIT(2'h2)) tx_shift_4_2_3 (.F(adt_tx_shift_4_h2), .I0(adt_tx_shift_4_h1));
    wire adt_tx_shift_3_h;
    LUT1 #(.INIT(2'h2)) tx_shift_3_0_3 (.F(adt_tx_shift_3_h), .I0(tx_shift[3]));
    wire adt_tx_shift_3_h1;
    LUT1 #(.INIT(2'h2)) tx_shift_3_1_3 (.F(adt_tx_shift_3_h1), .I0(adt_tx_shift_3_h));
    wire adt_tx_shift_3_h2;
    LUT1 #(.INIT(2'h2)) tx_shift_3_2_3 (.F(adt_tx_shift_3_h2), .I0(adt_tx_shift_3_h1));
    wire adt_tx_shift_2_h;
    LUT1 #(.INIT(2'h2)) tx_shift_2_0_3 (.F(adt_tx_shift_2_h), .I0(tx_shift[2]));
    wire adt_tx_shift_2_h1;
    LUT1 #(.INIT(2'h2)) tx_shift_2_1_3 (.F(adt_tx_shift_2_h1), .I0(adt_tx_shift_2_h));
    wire adt_tx_shift_2_h2;
    LUT1 #(.INIT(2'h2)) tx_shift_2_2_3 (.F(adt_tx_shift_2_h2), .I0(adt_tx_shift_2_h1));
    wire adt_tx_shift_1_h;
    LUT1 #(.INIT(2'h2)) tx_shift_1_0_3 (.F(adt_tx_shift_1_h), .I0(tx_shift[1]));
    wire adt_tx_shift_1_h1;
    LUT1 #(.INIT(2'h2)) tx_shift_1_1_3 (.F(adt_tx_shift_1_h1), .I0(adt_tx_shift_1_h));
    wire adt_tx_shift_1_h2;
    LUT1 #(.INIT(2'h2)) tx_shift_1_2_3 (.F(adt_tx_shift_1_h2), .I0(adt_tx_shift_1_h1));
    wire adt_tx_shift_0_h;
    LUT1 #(.INIT(2'h2)) tx_shift_0_0_3 (.F(adt_tx_shift_0_h), .I0(tx_shift[0]));
    wire adt_tx_shift_0_h1;
    LUT1 #(.INIT(2'h2)) tx_shift_0_1_3 (.F(adt_tx_shift_0_h1), .I0(adt_tx_shift_0_h));
    wire adt_tx_shift_0_h2;
    LUT1 #(.INIT(2'h2)) tx_shift_0_2_3 (.F(adt_tx_shift_0_h2), .I0(adt_tx_shift_0_h1));
    wire adt_rx_byte_7_h;
    LUT1 #(.INIT(2'h2)) rx_byte_7_1_3 (.F(adt_rx_byte_7_h), .I0(rx_byte_7_h));
    wire adt_rx_byte_7_h2;
    LUT1 #(.INIT(2'h2)) rx_byte_7_2_3 (.F(adt_rx_byte_7_h2), .I0(adt_rx_byte_7_h));
    wire adt_rx_byte_6_h;
    LUT1 #(.INIT(2'h2)) rx_byte_6_0_3 (.F(adt_rx_byte_6_h), .I0(rx_byte[6]));
    wire adt_rx_byte_6_h1;
    LUT1 #(.INIT(2'h2)) rx_byte_6_1_3 (.F(adt_rx_byte_6_h1), .I0(adt_rx_byte_6_h));
    wire adt_rx_byte_6_h2;
    LUT1 #(.INIT(2'h2)) rx_byte_6_2_3 (.F(adt_rx_byte_6_h2), .I0(adt_rx_byte_6_h1));
    wire adt_rx_byte_5_h;
    LUT1 #(.INIT(2'h2)) rx_byte_5_1_3 (.F(adt_rx_byte_5_h), .I0(rx_byte_5_h));
    wire adt_rx_byte_5_h2;
    LUT1 #(.INIT(2'h2)) rx_byte_5_2_3 (.F(adt_rx_byte_5_h2), .I0(adt_rx_byte_5_h));
    wire adt_rx_byte_4_h;
    LUT1 #(.INIT(2'h2)) rx_byte_4_0_5 (.F(adt_rx_byte_4_h), .I0(rx_byte[4]));
    wire adt_rx_byte_4_h1;
    LUT1 #(.INIT(2'h2)) rx_byte_4_1_5 (.F(adt_rx_byte_4_h1), .I0(adt_rx_byte_4_h));
    wire adt_rx_byte_4_h2;
    LUT1 #(.INIT(2'h2)) rx_byte_4_2_5 (.F(adt_rx_byte_4_h2), .I0(adt_rx_byte_4_h1));
    wire adt_rx_byte_4_h3;
    LUT1 #(.INIT(2'h2)) rx_byte_4_3_5 (.F(adt_rx_byte_4_h3), .I0(adt_rx_byte_4_h2));
    wire adt_rx_byte_4_h4;
    LUT1 #(.INIT(2'h2)) rx_byte_4_4_5 (.F(adt_rx_byte_4_h4), .I0(adt_rx_byte_4_h3));
    wire adt_rx_byte_3_h;
    LUT1 #(.INIT(2'h2)) rx_byte_3_1_3 (.F(adt_rx_byte_3_h), .I0(rx_byte_3_h));
    wire adt_rx_byte_3_h2;
    LUT1 #(.INIT(2'h2)) rx_byte_3_2_3 (.F(adt_rx_byte_3_h2), .I0(adt_rx_byte_3_h));
    wire adt_rx_byte_2_h;
    LUT1 #(.INIT(2'h2)) rx_byte_2_1_3 (.F(adt_rx_byte_2_h), .I0(rx_byte_2_h));
    wire adt_rx_byte_2_h2;
    LUT1 #(.INIT(2'h2)) rx_byte_2_2_3 (.F(adt_rx_byte_2_h2), .I0(adt_rx_byte_2_h));
    wire adt_rx_byte_1_h;
    LUT1 #(.INIT(2'h2)) rx_byte_1_0_3 (.F(adt_rx_byte_1_h), .I0(rx_byte[1]));
    wire adt_rx_byte_1_h1;
    LUT1 #(.INIT(2'h2)) rx_byte_1_1_3 (.F(adt_rx_byte_1_h1), .I0(adt_rx_byte_1_h));
    wire adt_rx_byte_1_h2;
    LUT1 #(.INIT(2'h2)) rx_byte_1_2_3 (.F(adt_rx_byte_1_h2), .I0(adt_rx_byte_1_h1));
    wire adt_rx_byte_0_h;
    LUT1 #(.INIT(2'h2)) rx_byte_0_0_6 (.F(adt_rx_byte_0_h), .I0(rx_byte[0]));
    wire adt_rx_byte_0_h1;
    LUT1 #(.INIT(2'h2)) rx_byte_0_1_6 (.F(adt_rx_byte_0_h1), .I0(adt_rx_byte_0_h));
    wire adt_rx_byte_0_h2;
    LUT1 #(.INIT(2'h2)) rx_byte_0_2_6 (.F(adt_rx_byte_0_h2), .I0(adt_rx_byte_0_h1));
    wire adt_rx_byte_0_h3;
    LUT1 #(.INIT(2'h2)) rx_byte_0_3_6 (.F(adt_rx_byte_0_h3), .I0(adt_rx_byte_0_h2));
    wire adt_rx_byte_0_h4;
    LUT1 #(.INIT(2'h2)) rx_byte_0_4_6 (.F(adt_rx_byte_0_h4), .I0(adt_rx_byte_0_h3));
    wire adt_rx_byte_0_h5;
    LUT1 #(.INIT(2'h2)) rx_byte_0_5_6 (.F(adt_rx_byte_0_h5), .I0(adt_rx_byte_0_h4));
    wire adt_shift_7_h;
    LUT1 #(.INIT(2'h2)) shift_7_0_3 (.F(adt_shift_7_h), .I0(shift[7]));
    wire adt_shift_7_h1;
    LUT1 #(.INIT(2'h2)) shift_7_1_3 (.F(adt_shift_7_h1), .I0(adt_shift_7_h));
    wire adt_shift_7_h2;
    LUT1 #(.INIT(2'h2)) shift_7_2_3 (.F(adt_shift_7_h2), .I0(adt_shift_7_h1));
    wire adt_shift_6_h;
    LUT1 #(.INIT(2'h2)) shift_6_1_3 (.F(adt_shift_6_h), .I0(shift_6_h));
    wire adt_shift_6_h2;
    LUT1 #(.INIT(2'h2)) shift_6_2_3 (.F(adt_shift_6_h2), .I0(adt_shift_6_h));
    wire adt_shift_5_h;
    LUT1 #(.INIT(2'h2)) shift_5_0_3 (.F(adt_shift_5_h), .I0(shift[5]));
    wire adt_shift_5_h1;
    LUT1 #(.INIT(2'h2)) shift_5_1_3 (.F(adt_shift_5_h1), .I0(adt_shift_5_h));
    wire adt_shift_5_h2;
    LUT1 #(.INIT(2'h2)) shift_5_2_3 (.F(adt_shift_5_h2), .I0(adt_shift_5_h1));
    wire adt_shift_4_h;
    LUT1 #(.INIT(2'h2)) shift_4_1_3 (.F(adt_shift_4_h), .I0(shift_4_h));
    wire adt_shift_4_h2;
    LUT1 #(.INIT(2'h2)) shift_4_2_3 (.F(adt_shift_4_h2), .I0(adt_shift_4_h));
    wire adt_shift_4_h3;
    LUT1 #(.INIT(2'h2)) adt_shift_4_3_4 (.F(adt_shift_4_h3), .I0(adt_shift_4_h2));
    wire adt_shift_4_h4;
    LUT1 #(.INIT(2'h2)) adt_shift_4_4_4 (.F(adt_shift_4_h4), .I0(adt_shift_4_h3));
    wire adt_shift_4_h5;
    LUT1 #(.INIT(2'h2)) adt_shift_4_5_4 (.F(adt_shift_4_h5), .I0(adt_shift_4_h4));
    wire adt_shift_3_h;
    LUT1 #(.INIT(2'h2)) shift_3_1_3 (.F(adt_shift_3_h), .I0(shift_3_h));
    wire adt_shift_3_h2;
    LUT1 #(.INIT(2'h2)) shift_3_2_3 (.F(adt_shift_3_h2), .I0(adt_shift_3_h));
    wire adt_shift_2_h;
    LUT1 #(.INIT(2'h2)) shift_2_1_3 (.F(adt_shift_2_h), .I0(shift_2_h));
    wire adt_shift_2_h2;
    LUT1 #(.INIT(2'h2)) shift_2_2_3 (.F(adt_shift_2_h2), .I0(adt_shift_2_h));
    wire adt_shift_1_h;
    LUT1 #(.INIT(2'h2)) shift_1_1_3 (.F(adt_shift_1_h), .I0(shift_1_h));
    wire adt_shift_1_h2;
    LUT1 #(.INIT(2'h2)) shift_1_2_3 (.F(adt_shift_1_h2), .I0(adt_shift_1_h));
    wire adt_shift_0_h;
    LUT1 #(.INIT(2'h2)) shift_0_2_3 (.F(adt_shift_0_h), .I0(shift0_d));
    wire adt_state_3_h;
    LUT1 #(.INIT(2'h2)) state_3_1_3 (.F(adt_state_3_h), .I0(state_3_h));
    wire adt_state_3_h2;
    LUT1 #(.INIT(2'h2)) state_3_2_3 (.F(adt_state_3_h2), .I0(adt_state_3_h));
    wire adt_state_2_h;
    LUT1 #(.INIT(2'h2)) state_2_0_3 (.F(adt_state_2_h), .I0(state[2]));
    wire adt_state_2_h1;
    LUT1 #(.INIT(2'h2)) state_2_1_3 (.F(adt_state_2_h1), .I0(adt_state_2_h));
    wire adt_state_2_h2;
    LUT1 #(.INIT(2'h2)) state_2_2_3 (.F(adt_state_2_h2), .I0(adt_state_2_h1));
    wire adt_state_1_h;
    LUT1 #(.INIT(2'h2)) state_1_1_3 (.F(adt_state_1_h), .I0(state_1_h));
    wire adt_state_1_h2;
    LUT1 #(.INIT(2'h2)) state_1_2_3 (.F(adt_state_1_h2), .I0(adt_state_1_h));
    wire adt_state_0_h;
    LUT1 #(.INIT(2'h2)) state_0_0_3 (.F(adt_state_0_h), .I0(state[0]));
    wire adt_state_0_h1;
    LUT1 #(.INIT(2'h2)) state_0_1_3 (.F(adt_state_0_h1), .I0(adt_state_0_h));
    wire adt_state_0_h2;
    LUT1 #(.INIT(2'h2)) state_0_2_3 (.F(adt_state_0_h2), .I0(adt_state_0_h1));
    wire [31:0] timeout_cnt_next_in =
        {{adt_timeout_cnt_31_h2,adt_timeout_cnt_30_h2}, adt_timeout_cnt_29_h2, {adt_timeout_cnt_28_h2,adt_timeout_cnt_27_h2,adt_timeout_cnt_26_h2},
         adt_timeout_cnt_25_h, {adt_timeout_cnt_24_h4,adt_timeout_cnt_23_h2,adt_timeout_cnt_22_h2,adt_timeout_cnt_21_h2,adt_timeout_cnt_20_h2,adt_timeout_cnt_19_h2,adt_timeout_cnt_18_h2,adt_timeout_cnt_17_h2}, adt_timeout_cnt_16_h2,
         adt_timeout_cnt_15_h2, adt_timeout_cnt_14_h2, {adt_timeout_cnt_13_h2,adt_timeout_cnt_12_h2,adt_timeout_cnt_11_h2,adt_timeout_cnt_10_h2,adt_timeout_cnt_9_h2,adt_timeout_cnt_8_h2,adt_timeout_cnt_7_h2,adt_timeout_cnt_6_h2,adt_timeout_cnt_5_h2,adt_timeout_cnt_4_h2,adt_timeout_cnt_3_h2,adt_timeout_cnt_2_h2,adt_timeout_cnt_1_h2,adt_timeout_cnt_0_h2}};
    wire timeout = ({adt_timeout_cnt_31_h2,adt_timeout_cnt_30_h2,adt_timeout_cnt_29_h2,adt_timeout_cnt_28_h2,adt_timeout_cnt_27_h2,adt_timeout_cnt_26_h2,adt_timeout_cnt_25_h,adt_timeout_cnt_24_h4,adt_timeout_cnt_23_h2,adt_timeout_cnt_22_h2,adt_timeout_cnt_21_h2,adt_timeout_cnt_20_h2,adt_timeout_cnt_19_h2,adt_timeout_cnt_18_h2,adt_timeout_cnt_17_h2,adt_timeout_cnt_16_h2,adt_timeout_cnt_15_h2,adt_timeout_cnt_14_h2,adt_timeout_cnt_13_h2,adt_timeout_cnt_12_h2,adt_timeout_cnt_11_h2,adt_timeout_cnt_10_h2,adt_timeout_cnt_9_h2,adt_timeout_cnt_8_h2,adt_timeout_cnt_7_h2,adt_timeout_cnt_6_h2,adt_timeout_cnt_5_h2,adt_timeout_cnt_4_h2,adt_timeout_cnt_3_h2,adt_timeout_cnt_2_h2,adt_timeout_cnt_1_h2,adt_timeout_cnt_0_h2} >= TIMEOUT_CYCLES);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            timeout_cnt <= 32'd0;
        end else if (scl_f == 1'b0) begin
            if (!timeout)
                timeout_cnt <= timeout_cnt_next_in + 32'd1;
        end else begin
            timeout_cnt <= 32'd0;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state       <= S_IDLE;
            shift       <= 8'h00;
            rx_byte     <= 8'h00;
            tx_shift    <= 8'h00;
            phase <= 9'h001;
            tx_bit      <= 3'd0;
            ptr         <= 7'h00;
            rd_addr     <= 7'h00;
            rd_load_q   <= 1'b0;
            cur_rw      <= 1'b0;
            addr_match  <= 1'b0;
            sda_low_r   <= 1'b0;
            ack_hold    <= 1'b0;
            first_is_ptr<= 1'b0;
            pend_we     <= 1'b0;
            pend_addr   <= 7'h00;
            pend_data   <= 8'h00;
        end else if (timeout) begin
            state       <= S_IDLE;
            sda_low_r   <= 1'b0;
            ack_hold    <= 1'b0;
            pend_we     <= 1'b0;
            rd_load_q   <= 1'b0;
        end else if (start) begin
            // A repeated START re-synchronises the byte engine but keeps
            // the register pointer.  The staged write is discarded.
            first_is_ptr <= (state_h == S_IDLE);
            state        <= S_ADDR;
            shift        <= 8'h00;
            phase <= 9'h001;
            sda_low_r    <= 1'b0;
            ack_hold     <= 1'b0;
            pend_we      <= 1'b0;
            rd_load_q    <= 1'b0;
        end else if (stop) begin
            state       <= S_IDLE;
            sda_low_r   <= 1'b0;
            ack_hold    <= 1'b0;
            pend_we     <= 1'b0;
            rd_load_q   <= 1'b0;
        end else begin
            case (state_h)
                S_IDLE: begin
                    sda_low_r <= 1'b0;
                end

                S_ADDR: begin
                    if (scl_rise) begin
                        shift  <= shift_next;
                        phase <= {{adt_phase_7_h2,adt_phase_6_h2,adt_phase_5_h2,adt_phase_4_h2,adt_phase_3_h2,adt_phase_2_h2,adt_phase_1_h2,adt_phase_0_h2}, 1'b0};
                        if (adt_phase_7_h2) begin
                            cur_rw     <= shift_next[0];
                            addr_match <= (shift_next[7:1] == ADDR) &&
                                          ((GATE_EN == 0) || port_en_i);
                            state      <= S_ADDR_ACK;
                        end
                    end
                end

                S_ADDR_ACK: begin
                    if (scl_fall) begin
                        if (!adt_addr_match_0_h2) begin
                            sda_low_r <= 1'b0;
                            state     <= S_WAIT;
                        end else if (!adt_ack_hold_0_h2) begin
                            sda_low_r <= 1'b1;
                            ack_hold  <= 1'b1;
                        end else begin
                            ack_hold <= 1'b0;
                            if (adt_cur_rw_0_h2 == 1'b0) begin
                                sda_low_r <= 1'b0;
                                phase <= 9'h001;
                                shift     <= 8'h00;
                                state     <= S_RX;
                            end else begin
                                rd_addr   <= {adt_ptr_6_h2,adt_ptr_5_h2,adt_ptr_4_h5,adt_ptr_3_h2,adt_ptr_2_h4,adt_ptr_1_h2,adt_ptr_0_h2};
                                state     <= S_RD;
                            end
                        end
                    end
                end

                S_RX: begin
                    if (scl_rise) begin
                        shift  <= shift_next;
                        phase <= {{adt_phase_7_h2,adt_phase_6_h2,adt_phase_5_h2,adt_phase_4_h2,adt_phase_3_h2,adt_phase_2_h2,adt_phase_1_h2,adt_phase_0_h2}, 1'b0};
                        if (adt_phase_7_h2) begin
                            rx_byte <= shift_next;
                            state   <= S_RX_ACK;
                        end
                    end
                end

                S_RX_ACK: begin
                    if (scl_fall) begin
                        if (!adt_ack_hold_0_h2) begin
                            sda_low_r <= 1'b1;
                            ack_hold  <= 1'b1;
                        end else begin
                            sda_low_r <= 1'b0;
                            ack_hold  <= 1'b0;
                            if (adt_first_is_ptr_0_h) begin
                                ptr          <= rx_byte_d[6:0];
                                first_is_ptr <= 1'b0;
                            end else begin
                                pend_we   <= 1'b1;
                                pend_addr <= {adt_ptr_6_h2,adt_ptr_5_h2,adt_ptr_4_h5,adt_ptr_3_h2,adt_ptr_2_h4,adt_ptr_1_h2,adt_ptr_0_h2};
                                pend_data <= rx_byte_d;
                                ptr       <= {adt_ptr_6_h2,adt_ptr_5_h2,adt_ptr_4_h5,adt_ptr_3_h2,adt_ptr_2_h4,adt_ptr_1_h2,adt_ptr_0_h2} + 7'd1;
                            end
                            phase <= 9'h001;
                            shift  <= 8'h00;
                            state  <= S_RX;
                        end
                    end
                end

                S_RD: begin
                    if (!adt_rd_load_q_0_h2) begin
                        rd_load_q <= 1'b1;
                        sda_low_r <= 1'b0;
                    end else begin
                        tx_shift  <= rd_mux;
                        tx_bit    <= 3'd0;
                        sda_low_r <= ~rd_mux[7];
                        rd_load_q <= 1'b0;
                        state     <= S_TX;
                    end
                end

                S_TX: begin
                    if (scl_fall) begin
                        if ({adt_tx_bit_2_h2,adt_tx_bit_1_h2,adt_tx_bit_0_h2} == 3'd7) begin
                            sda_low_r <= 1'b0;
                            state     <= S_TX_ACK;
                        end else begin
                            tx_bit    <= {adt_tx_bit_2_h2,adt_tx_bit_1_h2,adt_tx_bit_0_h2} + 3'd1;
                            tx_shift  <= {{adt_tx_shift_6_h2,adt_tx_shift_5_h2,adt_tx_shift_4_h2,adt_tx_shift_3_h2,adt_tx_shift_2_h2,adt_tx_shift_1_h2,adt_tx_shift_0_h2}, 1'b0};
                            sda_low_r <= ~adt_tx_shift_6_h2;
                        end
                    end
                end

                S_TX_ACK: begin
                    if (scl_fall) begin
                        if (sda_f == 1'b0) begin
                            ptr       <= {adt_ptr_6_h2,adt_ptr_5_h2,adt_ptr_4_h5,adt_ptr_3_h2,adt_ptr_2_h4,adt_ptr_1_h2,adt_ptr_0_h2} + 7'd1;
                            rd_addr   <= {adt_ptr_6_h2,adt_ptr_5_h2,adt_ptr_4_h5,adt_ptr_3_h2,adt_ptr_2_h4,adt_ptr_1_h2,adt_ptr_0_h2} + 7'd1;
                            state     <= S_RD;
                        end else begin
                            sda_low_r <= 1'b0;
                            state     <= S_WAIT;
                        end
                    end
                end

                S_WAIT: begin
                    sda_low_r <= 1'b0;
                end

                default: state <= S_IDLE;
            endcase
        end
    end

    // ------------------------------------------------------------------
    // Pad-side outputs.
    // ------------------------------------------------------------------
    (* syn_preserve = 1, syn_keep = 1, keep = 1 *) reg sda_low_pipe;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            sda_low_pipe <= 1'b0;
        else
            sda_low_pipe <= adt_sda_low_r_0_h2;
    end

    assign sda_low_o = sda_low_pipe;
    assign scl_low_o = 1'b0;

    // ------------------------------------------------------------------
    // Register snapshots consumed by the fan controller.
    // ------------------------------------------------------------------
    assign reg_pwm1_o        = sh_pwm1;
    assign reg_pwm_config1_o = sh_pwm_cfg;
    assign reg_pwm_min1_o    = sh_pwm_min;
    assign reg_pwm_max1_o    = sh_pwm_max;
    assign reg_tmin_o        = {adt_sh_tmin_7_h2,adt_sh_tmin_6_h2,adt_sh_tmin_5_h2,adt_sh_tmin_4_h2,adt_sh_tmin_3_h2,adt_sh_tmin_2_h2,adt_sh_tmin_1_h2,adt_sh_tmin_0_h2};
    assign reg_therm_o       = {adt_sh_therm_7_h2,adt_sh_therm_6_h2,adt_sh_therm_5_h2,adt_sh_therm_4_h2,adt_sh_therm_3_h2,adt_sh_therm_2_h2,adt_sh_therm_1_h2,adt_sh_therm_0_h2};
    assign reg_trange_o      = sh_trange;
    // 3-deep identity on the temp-override enable select for the cross-module
    // ADT->fan_ctrl CE path (u_fan_ctrl auto_active CE). Combinational identity
    // only; function unchanged.
    wire adt_temp_ovr_en_h;
    LUT1 #(.INIT(2'h2)) adt_temp_ovr_en_h_lut (.F(adt_temp_ovr_en_h), .I0(sh_fan_ctrl[3]));
    wire adt_temp_ovr_en_h1;
    LUT1 #(.INIT(2'h2)) adt_temp_ovr_en_h1_lut (.F(adt_temp_ovr_en_h1), .I0(adt_temp_ovr_en_h));
    wire adt_temp_ovr_en_h2;
    LUT1 #(.INIT(2'h2)) adt_temp_ovr_en_h2_lut (.F(adt_temp_ovr_en_h2), .I0(adt_temp_ovr_en_h1));
    assign reg_fan_ctrl_o    = {sh_fan_ctrl[7:4], adt_temp_ovr_en_h2, sh_fan_ctrl[2:0]};
    assign temp_override_o   = {sh_ovr_hi[1:0], sh_ovr_lo};
    assign temp_override_en_o= adt_temp_ovr_en_h2;

endmodule

// ---------------------------------------------------------------------------
// Fan controller: 8-bit PWM at 10 MHz / 512 = 19.53 kHz, 90.09 kHz tach
// tick, TMIN..THERM automatic curve, temperature/tach failsafe.
// ---------------------------------------------------------------------------
module adt7475_fan_ctrl #(
    parameter integer TACH_TICK_DIV = 111,
    parameter integer PWM_PERIOD    = 512,
    parameter integer TACH_PPR      = 2
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire signed [9:0] temp_q_i,      // 0.25 degC units
    input  wire        temp_valid_i,
    input  wire        tach_i,
    input  wire [7:0]  pwm_reg_i,           // 0x30
    input  wire [7:0]  pwm_config_i,        // 0x5C
    input  wire [7:0]  pwm_min_i,           // 0x64
    input  wire [7:0]  pwm_max_i,           // 0x38
    input  wire [7:0]  tmin_i,              // 0x67
    input  wire [7:0]  therm_i,             // 0x6A
    input  wire [7:0]  fan_ctrl_i,          // 0x7E
    output wire [7:0]  pwm_duty_o,
    output wire        pwm_pin_o,
    output wire [15:0] tach_count_o,
    output wire [7:0]  fan_status_o
);

    // ------------------------------------------------------------------
    // Signed temperature conversion helpers.  Register temperature bytes
    // are offset binary: degC = byte - 64.
    // ------------------------------------------------------------------
    wire signed [15:0] tq_w    = {{6{temp_q_i[9]}}, temp_q_i};
    wire signed [15:0] tmin_q  = ($signed({8'b0, tmin_i})  - 16'sd64) * 4;
    wire signed [15:0] therm_q = ($signed({8'b0, therm_i}) - 16'sd64) * 4;
    wire signed [15:0] span_q  = therm_q - tmin_q;
    wire signed [15:0] delta_q = tq_w - tmin_q;

    wire temp_fault = !temp_valid_i || (tq_w < -16'sd220) || (tq_w > 16'sd600);

    // Temperature hysteresis at the lower knee (auto_active) and at the
    // 100% knee (full_latch).  Each is 1 degC wide.
    reg auto_active;
    reg full_latch;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            auto_active <= 1'b0;
            full_latch  <= 1'b0;
        end else begin
            if (tq_w >= tmin_q + 16'sd4)
                auto_active <= 1'b1;
            else if (tq_w <= tmin_q)
                auto_active <= 1'b0;

            if (tq_w >= therm_q)
                full_latch <= 1'b1;
            else if (tq_w <= therm_q - 16'sd4)
                full_latch <= 1'b0;
        end
    end

    // ------------------------------------------------------------------
    // Auto-curve linear interpolation via a sequential 24/12-bit divider.
    // One result takes 24 periph_clk cycles (2.4 us at 10 MHz); the
    // temperature updates at 8 Hz, so the latency is negligible.  Keeping
    // the divider sequential removes a large combinational cloud from the
    // I2C/peripheral placement region (timing-closure fix).
    // ------------------------------------------------------------------
    reg [7:0]  auto_duty_r;
    reg [23:0] div_num;
    reg [11:0] div_den;
    reg [23:0] div_rem;
    wire div_rem_18_h;
    LUT1 #(.INIT(2'h2)) div_rem18_h (.F(div_rem_18_h), .I0(div_rem[18]));
    wire div_rem_22_h;
    LUT1 #(.INIT(2'h2)) div_rem22_h (.F(div_rem_22_h), .I0(div_rem[22]));
    wire [22:0] div_rem_h = {fan_div_rem_22_h2, {fan_div_rem_21_h2,fan_div_rem_20_h2,fan_div_rem_19_h2}, fan_div_rem_18_h2,
                             {fan_div_rem_17_h2,fan_div_rem_16_h2,fan_div_rem_15_h2,fan_div_rem_14_h2,fan_div_rem_13_h2,fan_div_rem_12_h2,fan_div_rem_11_h2,fan_div_rem_10_h2,fan_div_rem_9_h2,fan_div_rem_8_h2,fan_div_rem_7_h3,fan_div_rem_6_h2,fan_div_rem_5_h2,fan_div_rem_4_h2,fan_div_rem_3_h2,fan_div_rem_2_h2,fan_div_rem_1_h2,fan_div_rem_0_h2}};
    reg [23:0] div_quo;
    reg [7:0]  div_cnt;
    reg        div_busy;
    // Identity stages on div_num[11] and div_cnt[4]; every read site of each
    // bit in this module uses the staged net.
    wire div_num_11_h;
    LUT1 #(.INIT(2'h2)) fan_divnum11_h (.F(div_num_11_h), .I0(div_num[11]));
    wire div_cnt_4_h;
    LUT1 #(.INIT(2'h2)) fan_divcnt4_h (.F(div_cnt_4_h), .I0(div_cnt[4]));
    wire [23:0] div_num_h = {{fan_div_num_23_h2,fan_div_num_22_h2,fan_div_num_21_h2,fan_div_num_20_h2,fan_div_num_19_h2,fan_div_num_18_h2,fan_div_num_17_h2,fan_div_num_16_h2,fan_div_num_15_h2,fan_div_num_14_h2,fan_div_num_13_h2,fan_div_num_12_h2}, fan_div_num_11_h2, {fan_div_num_10_h2,fan_div_num_9_h2,fan_div_num_8_h2,fan_div_num_7_h2,fan_div_num_6_h2,fan_div_num_5_h2,fan_div_num_4_h2,fan_div_num_3_h2,fan_div_num_2_h2,fan_div_num_1_h2,fan_div_num_0_h2}};
    wire [7:0]  div_cnt_h = {{fan_div_cnt_7_h2,fan_div_cnt_6_h2,fan_div_cnt_5_h2}, fan_div_cnt_4_h2, {fan_div_cnt_3_h2,fan_div_cnt_2_h2,fan_div_cnt_1_h2,fan_div_cnt_0_h2}};

    // Two-LUT1 identity delay on div_busy so
    // every load of the busy qualifier (the div_quo/div_rem/div_num/
    // auto_duty enables that synthesis converts into data muxes) gains
    // hold margin.  Function unchanged; 0 FF.
    wire div_busy_h1;
    LUT1 div_busy_h1_lut (.F(div_busy_h1), .I0(div_busy));
    defparam div_busy_h1_lut.INIT = 2'h2;
    wire div_busy_d;

    // div_quo[0] -> div_quo[1] is a pure shift segment with no logic to
    // absorb skew. Only the shift connection is delayed; the final auto_duty
    // adder keeps the direct div_quo[0] load.
    wire div_quo0_h_mid;
    LUT1 div_quo0_h_a (.F(div_quo0_h_mid), .I0(div_quo[0]));
    defparam div_quo0_h_a.INIT = 2'h2;
    wire div_quo0_d;
    LUT1 div_quo0_h_b (.F(div_quo0_d), .I0(div_quo0_h_mid));
    defparam div_quo0_h_b.INIT = 2'h2;
    LUT1 div_busy_d_lut (.F(div_busy_d), .I0(div_busy_h1));
    defparam div_busy_d_lut.INIT = 2'h2;

    wire signed [15:0] auto_delta = tq_w - tmin_q;
    wire [23:0] auto_num = (24'd255 - {16'd0, pwm_min_i}) *
                           auto_delta[15:0];
    wire [11:0] auto_den = span_q[11:0];
    wire        auto_linear = auto_active && !fan_full_latch_0_h2 &&
                              (span_q > 16'sd4) &&
                              (tq_w > tmin_q) && (tq_w < therm_q);
    wire [7:0]  auto_special =
        (!auto_active)        ? pwm_min_i :
        fan_full_latch_0_h2            ? 8'hFF :
        (span_q <= 16'sd4)    ? ((tq_w >= therm_q) ? 8'hFF : pwm_min_i) :
        (tq_w <= tmin_q)      ? pwm_min_i :
        (tq_w >= therm_q)     ? 8'hFF : pwm_min_i;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            auto_duty_r <= 8'd0;
            div_num     <= 24'd0;
            div_den     <= 12'd0;
            div_rem     <= 24'd0;
            div_quo     <= 24'd0;
            div_cnt     <= 8'd0;
            div_busy    <= 1'b0;
        end else if (!fan_div_busy_0_h) begin
            if (auto_linear) begin
                div_num  <= auto_num;
                div_den  <= auto_den;
                div_rem  <= 24'd0;
                div_quo  <= 24'd0;
                div_cnt  <= 8'd0;
                div_busy <= 1'b1;
            end else begin
                auto_duty_r <= auto_special;
            end
        end else begin
            if (div_cnt_h < 8'd24) begin
                if ({div_rem_h, div_num_h[23]} >= {12'd0, {fan_div_den_11_h2,fan_div_den_10_h2,fan_div_den_9_h2,fan_div_den_8_h2,fan_div_den_7_h2,fan_div_den_6_h2,fan_div_den_5_h2,fan_div_den_4_h2,fan_div_den_3_h2,fan_div_den_2_h2,fan_div_den_1_h2,fan_div_den_0_h2}}) begin
                    div_rem <= {div_rem_h, div_num_h[23]} - {12'd0, {fan_div_den_11_h2,fan_div_den_10_h2,fan_div_den_9_h2,fan_div_den_8_h2,fan_div_den_7_h2,fan_div_den_6_h2,fan_div_den_5_h2,fan_div_den_4_h2,fan_div_den_3_h2,fan_div_den_2_h2,fan_div_den_1_h2,fan_div_den_0_h2}};
                    div_quo <= {{fan_div_quo_22_h2,fan_div_quo_21_h2,fan_div_quo_20_h2,fan_div_quo_19_h2,fan_div_quo_18_h2,fan_div_quo_17_h2,fan_div_quo_16_h2,fan_div_quo_15_h2,fan_div_quo_14_h2,fan_div_quo_13_h2,fan_div_quo_12_h2,fan_div_quo_11_h2,fan_div_quo_10_h2,fan_div_quo_9_h2,fan_div_quo_8_h2,fan_div_quo_7_h2,fan_div_quo_6_h2,fan_div_quo_5_h2,fan_div_quo_4_h2,fan_div_quo_3_h2,fan_div_quo_2_h2,fan_div_quo_1_h2}, fan_div_quo_0_h, 1'b1};
                end else begin
                    div_rem <= {div_rem_h, div_num_h[23]};
                    div_quo <= {{fan_div_quo_22_h2,fan_div_quo_21_h2,fan_div_quo_20_h2,fan_div_quo_19_h2,fan_div_quo_18_h2,fan_div_quo_17_h2,fan_div_quo_16_h2,fan_div_quo_15_h2,fan_div_quo_14_h2,fan_div_quo_13_h2,fan_div_quo_12_h2,fan_div_quo_11_h2,fan_div_quo_10_h2,fan_div_quo_9_h2,fan_div_quo_8_h2,fan_div_quo_7_h2,fan_div_quo_6_h2,fan_div_quo_5_h2,fan_div_quo_4_h2,fan_div_quo_3_h2,fan_div_quo_2_h2,fan_div_quo_1_h2}, fan_div_quo_0_h, 1'b0};
                end
                div_num <= {div_num_h[22:0], 1'b0};
                div_cnt <= div_cnt_h + 8'd1;
            end else begin
                auto_duty_r <= pwm_min_i + {fan_div_quo_7_h2,fan_div_quo_6_h2,fan_div_quo_5_h2,fan_div_quo_4_h2,fan_div_quo_3_h2,fan_div_quo_2_h2,fan_div_quo_1_h2,fan_div_quo_0_h};
                div_busy    <= 1'b0;
            end
        end
    end

    wire [7:0] auto_duty = ({fan_auto_duty_r_7_h2,fan_auto_duty_r_6_h2,fan_auto_duty_r_5_h2,fan_auto_duty_r_4_h2,fan_auto_duty_r_3_h2,fan_auto_duty_r_2_h2,fan_auto_duty_r_1_h2,fan_auto_duty_r_0_h2} > pwm_max_i) ? pwm_max_i : {fan_auto_duty_r_7_h2,fan_auto_duty_r_6_h2,fan_auto_duty_r_5_h2,fan_auto_duty_r_4_h2,fan_auto_duty_r_3_h2,fan_auto_duty_r_2_h2,fan_auto_duty_r_1_h2,fan_auto_duty_r_0_h2};

    // ------------------------------------------------------------------
    // Control-mode selection and failsafe.
    // ------------------------------------------------------------------
    reg [7:0] duty_pre;
    always @* begin
        case (pwm_config_i[7:5])
            3'b111:  duty_pre = pwm_reg_i;   // manual
            3'b011:  duty_pre = 8'hFF;       // full speed
            default: duty_pre = auto_duty;   // automatic
        endcase
    end

    wire tach_stall = (tach_count_o == 16'hFFFF) && (duty_pre != 8'h00);
    wire temp_failsafe = fan_ctrl_i[1] && temp_fault;
    wire tach_failsafe = fan_ctrl_i[0] && tach_stall;
    wire force_full    = fan_ctrl_i[2];
    wire failsafe      = force_full || temp_failsafe || tach_failsafe;

    assign pwm_duty_o = failsafe ? 8'hFF : duty_pre;

    assign fan_status_o = {4'b0000,
                           (pwm_duty_o == 8'hFF),
                           failsafe,
                           tach_stall,
                           temp_fault};

    // ------------------------------------------------------------------
    // PWM generator: 9-bit free-running counter, 19.53 kHz at 10 MHz.
    // ------------------------------------------------------------------
    reg [8:0] pwm_cnt;

    wire pwm_cnt_0_hold;
    LUT1 pwm_cnt_0_hold_lut (.F(pwm_cnt_0_hold), .I0(pwm_cnt[0]));
    defparam pwm_cnt_0_hold_lut.INIT = 2'h2;
    wire [8:0] pwm_cnt_hold = {{fan_pwm_cnt_8_h2,fan_pwm_cnt_7_h2,fan_pwm_cnt_6_h2,fan_pwm_cnt_5_h2,fan_pwm_cnt_4_h2,fan_pwm_cnt_3_h2,fan_pwm_cnt_2_h2,fan_pwm_cnt_1_h2}, fan_pwm_cnt_0_h2};

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            pwm_cnt <= 9'd0;
        else if ({fan_pwm_cnt_8_h2,fan_pwm_cnt_7_h2,fan_pwm_cnt_6_h2,fan_pwm_cnt_5_h2,fan_pwm_cnt_4_h2,fan_pwm_cnt_3_h2,fan_pwm_cnt_2_h2,fan_pwm_cnt_1_h2,fan_pwm_cnt_0_h2} == (PWM_PERIOD - 1))
            pwm_cnt <= 9'd0;
        else
            pwm_cnt <= pwm_cnt_hold + 9'd1;
    end

    wire pwm_raw = (pwm_duty_o == 8'hFF) ? 1'b1 :
                   ({1'b0, {fan_pwm_cnt_8_h2,fan_pwm_cnt_7_h2,fan_pwm_cnt_6_h2,fan_pwm_cnt_5_h2,fan_pwm_cnt_4_h2,fan_pwm_cnt_3_h2,fan_pwm_cnt_2_h2,fan_pwm_cnt_1_h2,fan_pwm_cnt_0_h2}} < {1'b0, pwm_duty_o, 1'b0});
    assign pwm_pin_o = pwm_config_i[4] ? ~pwm_raw : pwm_raw;

    // ------------------------------------------------------------------
    // Tach measurement.
    // ------------------------------------------------------------------
    reg [3:0] tach_ff;

    // Two-LUT1 identity delay on the tach_ff[1] -> tach_ff[2] shift segment.
    // tach_ff[1] has no other load.
    wire tach_ff1_h_mid;
    LUT1 tach_ff1_h_a (.F(tach_ff1_h_mid), .I0(tach_ff[1]));
    defparam tach_ff1_h_a.INIT = 2'h2;
    wire tach_ff1_d;
    LUT1 tach_ff1_h_b (.F(tach_ff1_d), .I0(tach_ff1_h_mid));
    defparam tach_ff1_h_b.INIT = 2'h2;
    wire tach_ff2_h_mid, tach_ff2_d;
    LUT1 #(.INIT(2'h2)) tach_ff2_h_a (.F(tach_ff2_h_mid), .I0(tach_ff[2]));
    LUT1 #(.INIT(2'h2)) tach_ff2_h_b (.F(tach_ff2_d), .I0(tach_ff2_h_mid));
    wire tach_ff3_h_mid, tach_ff3_d;
    LUT1 #(.INIT(2'h2)) tach_ff3_h_a (.F(tach_ff3_h_mid), .I0(tach_ff[3]));
    LUT1 #(.INIT(2'h2)) tach_ff3_h_b (.F(tach_ff3_d), .I0(tach_ff3_h_mid));
    // Identity stage on tach_ff[0]; the bit's only read site is the shift.
    wire tach_ff0_h;
    LUT1 #(.INIT(2'h2)) fan_tach_ff0_h (.F(tach_ff0_h), .I0(tach_ff[0]));
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            tach_ff <= 4'b1111;
        else
            tach_ff <= {fan_tach_ff_2_h4, fan_tach_ff_1_h, fan_tach_ff_0_h6, tach_i};
    end
    wire tach_edge = fan_tach_ff_2_h4 & ~fan_tach_ff_3_h3;

    reg [15:0] tick_cnt;
    wire tick = ({fan_tick_cnt_15_h2,fan_tick_cnt_14_h2,fan_tick_cnt_13_h2,fan_tick_cnt_12_h2,fan_tick_cnt_11_h2,fan_tick_cnt_10_h2,fan_tick_cnt_9_h2,fan_tick_cnt_8_h2,fan_tick_cnt_7_h2,fan_tick_cnt_6_h2,fan_tick_cnt_5_h2,fan_tick_cnt_4_h2,fan_tick_cnt_3_h2,fan_tick_cnt_2_h2,fan_tick_cnt_1_h2,fan_tick_cnt_0_h2} == (TACH_TICK_DIV - 1));
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            tick_cnt <= 16'd0;
        else if (tick)
            tick_cnt <= 16'd0;
        else
            tick_cnt <= {fan_tick_cnt_15_h2,fan_tick_cnt_14_h2,fan_tick_cnt_13_h2,fan_tick_cnt_12_h2,fan_tick_cnt_11_h2,fan_tick_cnt_10_h2,fan_tick_cnt_9_h2,fan_tick_cnt_8_h2,fan_tick_cnt_7_h2,fan_tick_cnt_6_h2,fan_tick_cnt_5_h2,fan_tick_cnt_4_h2,fan_tick_cnt_3_h2,fan_tick_cnt_2_h2,fan_tick_cnt_1_h2,fan_tick_cnt_0_h2} + 16'd1;
    end

    function [15:0] scale_tach(input [15:0] c);
        reg [31:0] s;
        begin
            s = c * TACH_PPR;
            if (s > 32'h0000FFFF)
                scale_tach = 16'hFFFF;
            else
                scale_tach = s[15:0];
        end
    endfunction

    // Identity stages on tach_cnt[3]/[8]/[13] and tach_cnt[14]; every read
    // site of tach_cnt (increment + scale_tach) uses the staged vector.
    wire tach_cnt_3_h;
    LUT1 #(.INIT(2'h2)) fan_tach_cnt3_h (.F(tach_cnt_3_h), .I0(tach_cnt[3]));
    wire tach_cnt_8_h;
    LUT1 #(.INIT(2'h2)) fan_tach_cnt8_h (.F(tach_cnt_8_h), .I0(tach_cnt[8]));
    wire tach_cnt_13_h;
    LUT1 #(.INIT(2'h2)) fan_tach_cnt13_h (.F(tach_cnt_13_h), .I0(tach_cnt[13]));
    wire tach_cnt_14_h;
    LUT1 #(.INIT(2'h2)) fan_tach_cnt14_h (.F(tach_cnt_14_h), .I0(tach_cnt[14]));
    wire [15:0] tach_cnt_h =
        {fan_tach_cnt_15_h2, fan_tach_cnt_14_h2, fan_tach_cnt_13_h2, {fan_tach_cnt_12_h2,fan_tach_cnt_11_h2,fan_tach_cnt_10_h2,fan_tach_cnt_9_h2},
         fan_tach_cnt_8_h2, {fan_tach_cnt_7_h2,fan_tach_cnt_6_h2,fan_tach_cnt_5_h2,fan_tach_cnt_4_h2}, fan_tach_cnt_3_h2, {fan_tach_cnt_2_h2,fan_tach_cnt_1_h2,fan_tach_cnt_0_h2}};
    wire [15:0] tach_scale_w;
    assign tach_scale_w = scale_tach(tach_cnt_h);

    // Per-bit two-LUT1 identity delay on the captured tach value bits 1..11
    // for hold margin. scale_tach stays the single definition of the scaling.
    wire [15:0] tach_scale_h;
    wire tach_h1_mid;
    LUT1 tach_h1_a (.F(tach_h1_mid), .I0(tach_scale_w[1]));
    defparam tach_h1_a.INIT = 2'h2;
    LUT1 tach_h1_b (.F(tach_scale_h[1]), .I0(tach_h1_mid));
    defparam tach_h1_b.INIT = 2'h2;

    wire tach_h2_mid;
    LUT1 tach_h2_a (.F(tach_h2_mid), .I0(tach_scale_w[2]));
    defparam tach_h2_a.INIT = 2'h2;
    LUT1 tach_h2_b (.F(tach_scale_h[2]), .I0(tach_h2_mid));
    defparam tach_h2_b.INIT = 2'h2;

    wire tach_h3_mid;
    LUT1 tach_h3_a (.F(tach_h3_mid), .I0(tach_scale_w[3]));
    defparam tach_h3_a.INIT = 2'h2;
    LUT1 tach_h3_b (.F(tach_scale_h[3]), .I0(tach_h3_mid));
    defparam tach_h3_b.INIT = 2'h2;

    wire tach_h4_mid;
    LUT1 tach_h4_a (.F(tach_h4_mid), .I0(tach_scale_w[4]));
    defparam tach_h4_a.INIT = 2'h2;
    LUT1 tach_h4_b (.F(tach_scale_h[4]), .I0(tach_h4_mid));
    defparam tach_h4_b.INIT = 2'h2;

    wire tach_h5_mid;
    LUT1 tach_h5_a (.F(tach_h5_mid), .I0(tach_scale_w[5]));
    defparam tach_h5_a.INIT = 2'h2;
    LUT1 tach_h5_b (.F(tach_scale_h[5]), .I0(tach_h5_mid));
    defparam tach_h5_b.INIT = 2'h2;

    wire tach_h6_mid;
    LUT1 tach_h6_a (.F(tach_h6_mid), .I0(tach_scale_w[6]));
    defparam tach_h6_a.INIT = 2'h2;
    LUT1 tach_h6_b (.F(tach_scale_h[6]), .I0(tach_h6_mid));
    defparam tach_h6_b.INIT = 2'h2;

    wire tach_h7_mid;
    LUT1 tach_h7_a (.F(tach_h7_mid), .I0(tach_scale_w[7]));
    defparam tach_h7_a.INIT = 2'h2;
    LUT1 tach_h7_b (.F(tach_scale_h[7]), .I0(tach_h7_mid));
    defparam tach_h7_b.INIT = 2'h2;

    wire tach_h8_mid;
    LUT1 tach_h8_a (.F(tach_h8_mid), .I0(tach_scale_w[8]));
    defparam tach_h8_a.INIT = 2'h2;
    LUT1 tach_h8_b (.F(tach_scale_h[8]), .I0(tach_h8_mid));
    defparam tach_h8_b.INIT = 2'h2;

    wire tach_h9_mid;
    LUT1 tach_h9_a (.F(tach_h9_mid), .I0(tach_scale_w[9]));
    defparam tach_h9_a.INIT = 2'h2;
    LUT1 tach_h9_b (.F(tach_scale_h[9]), .I0(tach_h9_mid));
    defparam tach_h9_b.INIT = 2'h2;

    wire tach_h10_mid;
    LUT1 tach_h10_a (.F(tach_h10_mid), .I0(tach_scale_w[10]));
    defparam tach_h10_a.INIT = 2'h2;
    LUT1 tach_h10_b (.F(tach_scale_h[10]), .I0(tach_h10_mid));
    defparam tach_h10_b.INIT = 2'h2;

    wire tach_h11_mid;
    LUT1 tach_h11_a (.F(tach_h11_mid), .I0(tach_scale_w[11]));
    defparam tach_h11_a.INIT = 2'h2;
    LUT1 tach_h11_b (.F(tach_scale_h[11]), .I0(tach_h11_mid));
    defparam tach_h11_b.INIT = 2'h2;
    wire fan_no_edge_cnt_15_h;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_15_0_3 (.F(fan_no_edge_cnt_15_h), .I0(no_edge_cnt[15]));
    wire fan_no_edge_cnt_15_h1;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_15_1_3 (.F(fan_no_edge_cnt_15_h1), .I0(fan_no_edge_cnt_15_h));
    wire fan_no_edge_cnt_15_h2;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_15_2_3 (.F(fan_no_edge_cnt_15_h2), .I0(fan_no_edge_cnt_15_h1));
    wire fan_no_edge_cnt_14_h;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_14_0_3 (.F(fan_no_edge_cnt_14_h), .I0(no_edge_cnt[14]));
    wire fan_no_edge_cnt_14_h1;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_14_1_3 (.F(fan_no_edge_cnt_14_h1), .I0(fan_no_edge_cnt_14_h));
    wire fan_no_edge_cnt_14_h2;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_14_2_3 (.F(fan_no_edge_cnt_14_h2), .I0(fan_no_edge_cnt_14_h1));
    wire fan_no_edge_cnt_13_h;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_13_0_3 (.F(fan_no_edge_cnt_13_h), .I0(no_edge_cnt[13]));
    wire fan_no_edge_cnt_13_h1;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_13_1_3 (.F(fan_no_edge_cnt_13_h1), .I0(fan_no_edge_cnt_13_h));
    wire fan_no_edge_cnt_13_h2;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_13_2_3 (.F(fan_no_edge_cnt_13_h2), .I0(fan_no_edge_cnt_13_h1));
    wire fan_no_edge_cnt_12_h;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_12_0_3 (.F(fan_no_edge_cnt_12_h), .I0(no_edge_cnt[12]));
    wire fan_no_edge_cnt_12_h1;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_12_1_3 (.F(fan_no_edge_cnt_12_h1), .I0(fan_no_edge_cnt_12_h));
    wire fan_no_edge_cnt_12_h2;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_12_2_3 (.F(fan_no_edge_cnt_12_h2), .I0(fan_no_edge_cnt_12_h1));
    wire fan_no_edge_cnt_11_h;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_11_0_3 (.F(fan_no_edge_cnt_11_h), .I0(no_edge_cnt[11]));
    wire fan_no_edge_cnt_11_h1;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_11_1_3 (.F(fan_no_edge_cnt_11_h1), .I0(fan_no_edge_cnt_11_h));
    wire fan_no_edge_cnt_11_h2;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_11_2_3 (.F(fan_no_edge_cnt_11_h2), .I0(fan_no_edge_cnt_11_h1));
    wire fan_no_edge_cnt_10_h;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_10_0_3 (.F(fan_no_edge_cnt_10_h), .I0(no_edge_cnt[10]));
    wire fan_no_edge_cnt_10_h1;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_10_1_3 (.F(fan_no_edge_cnt_10_h1), .I0(fan_no_edge_cnt_10_h));
    wire fan_no_edge_cnt_10_h2;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_10_2_3 (.F(fan_no_edge_cnt_10_h2), .I0(fan_no_edge_cnt_10_h1));
    wire fan_no_edge_cnt_9_h;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_9_0_3 (.F(fan_no_edge_cnt_9_h), .I0(no_edge_cnt[9]));
    wire fan_no_edge_cnt_9_h1;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_9_1_3 (.F(fan_no_edge_cnt_9_h1), .I0(fan_no_edge_cnt_9_h));
    wire fan_no_edge_cnt_9_h2;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_9_2_3 (.F(fan_no_edge_cnt_9_h2), .I0(fan_no_edge_cnt_9_h1));
    wire fan_no_edge_cnt_8_h;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_8_0_3 (.F(fan_no_edge_cnt_8_h), .I0(no_edge_cnt[8]));
    wire fan_no_edge_cnt_8_h1;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_8_1_3 (.F(fan_no_edge_cnt_8_h1), .I0(fan_no_edge_cnt_8_h));
    wire fan_no_edge_cnt_8_h2;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_8_2_3 (.F(fan_no_edge_cnt_8_h2), .I0(fan_no_edge_cnt_8_h1));
    wire fan_no_edge_cnt_7_h;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_7_0_3 (.F(fan_no_edge_cnt_7_h), .I0(no_edge_cnt[7]));
    wire fan_no_edge_cnt_7_h1;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_7_1_3 (.F(fan_no_edge_cnt_7_h1), .I0(fan_no_edge_cnt_7_h));
    wire fan_no_edge_cnt_7_h2;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_7_2_3 (.F(fan_no_edge_cnt_7_h2), .I0(fan_no_edge_cnt_7_h1));
    wire fan_no_edge_cnt_6_h;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_6_0_3 (.F(fan_no_edge_cnt_6_h), .I0(no_edge_cnt[6]));
    wire fan_no_edge_cnt_6_h1;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_6_1_3 (.F(fan_no_edge_cnt_6_h1), .I0(fan_no_edge_cnt_6_h));
    wire fan_no_edge_cnt_6_h2;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_6_2_3 (.F(fan_no_edge_cnt_6_h2), .I0(fan_no_edge_cnt_6_h1));
    wire fan_no_edge_cnt_5_h;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_5_0_3 (.F(fan_no_edge_cnt_5_h), .I0(no_edge_cnt[5]));
    wire fan_no_edge_cnt_5_h1;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_5_1_3 (.F(fan_no_edge_cnt_5_h1), .I0(fan_no_edge_cnt_5_h));
    wire fan_no_edge_cnt_5_h2;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_5_2_3 (.F(fan_no_edge_cnt_5_h2), .I0(fan_no_edge_cnt_5_h1));
    wire fan_no_edge_cnt_4_h;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_4_0_3 (.F(fan_no_edge_cnt_4_h), .I0(no_edge_cnt[4]));
    wire fan_no_edge_cnt_4_h1;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_4_1_3 (.F(fan_no_edge_cnt_4_h1), .I0(fan_no_edge_cnt_4_h));
    wire fan_no_edge_cnt_4_h2;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_4_2_3 (.F(fan_no_edge_cnt_4_h2), .I0(fan_no_edge_cnt_4_h1));
    wire fan_no_edge_cnt_3_h;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_3_0_3 (.F(fan_no_edge_cnt_3_h), .I0(no_edge_cnt[3]));
    wire fan_no_edge_cnt_3_h1;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_3_1_3 (.F(fan_no_edge_cnt_3_h1), .I0(fan_no_edge_cnt_3_h));
    wire fan_no_edge_cnt_3_h2;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_3_2_3 (.F(fan_no_edge_cnt_3_h2), .I0(fan_no_edge_cnt_3_h1));
    wire fan_no_edge_cnt_2_h;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_2_0_3 (.F(fan_no_edge_cnt_2_h), .I0(no_edge_cnt[2]));
    wire fan_no_edge_cnt_2_h1;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_2_1_3 (.F(fan_no_edge_cnt_2_h1), .I0(fan_no_edge_cnt_2_h));
    wire fan_no_edge_cnt_2_h2;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_2_2_3 (.F(fan_no_edge_cnt_2_h2), .I0(fan_no_edge_cnt_2_h1));
    wire fan_no_edge_cnt_1_h;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_1_0_3 (.F(fan_no_edge_cnt_1_h), .I0(no_edge_cnt[1]));
    wire fan_no_edge_cnt_1_h1;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_1_1_3 (.F(fan_no_edge_cnt_1_h1), .I0(fan_no_edge_cnt_1_h));
    wire fan_no_edge_cnt_1_h2;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_1_2_3 (.F(fan_no_edge_cnt_1_h2), .I0(fan_no_edge_cnt_1_h1));
    wire fan_no_edge_cnt_0_h;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_0_0_3 (.F(fan_no_edge_cnt_0_h), .I0(no_edge_cnt[0]));
    wire fan_no_edge_cnt_0_h1;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_0_1_3 (.F(fan_no_edge_cnt_0_h1), .I0(fan_no_edge_cnt_0_h));
    wire fan_no_edge_cnt_0_h2;
    LUT1 #(.INIT(2'h2)) no_edge_cnt_0_2_3 (.F(fan_no_edge_cnt_0_h2), .I0(fan_no_edge_cnt_0_h1));
    wire fan_div_den_11_h;
    LUT1 #(.INIT(2'h2)) div_den_11_0_3 (.F(fan_div_den_11_h), .I0(div_den[11]));
    wire fan_div_den_11_h1;
    LUT1 #(.INIT(2'h2)) div_den_11_1_3 (.F(fan_div_den_11_h1), .I0(fan_div_den_11_h));
    wire fan_div_den_11_h2;
    LUT1 #(.INIT(2'h2)) div_den_11_2_3 (.F(fan_div_den_11_h2), .I0(fan_div_den_11_h1));
    wire fan_div_den_10_h;
    LUT1 #(.INIT(2'h2)) div_den_10_0_3 (.F(fan_div_den_10_h), .I0(div_den[10]));
    wire fan_div_den_10_h1;
    LUT1 #(.INIT(2'h2)) div_den_10_1_3 (.F(fan_div_den_10_h1), .I0(fan_div_den_10_h));
    wire fan_div_den_10_h2;
    LUT1 #(.INIT(2'h2)) div_den_10_2_3 (.F(fan_div_den_10_h2), .I0(fan_div_den_10_h1));
    wire fan_div_den_9_h;
    LUT1 #(.INIT(2'h2)) div_den_9_0_3 (.F(fan_div_den_9_h), .I0(div_den[9]));
    wire fan_div_den_9_h1;
    LUT1 #(.INIT(2'h2)) div_den_9_1_3 (.F(fan_div_den_9_h1), .I0(fan_div_den_9_h));
    wire fan_div_den_9_h2;
    LUT1 #(.INIT(2'h2)) div_den_9_2_3 (.F(fan_div_den_9_h2), .I0(fan_div_den_9_h1));
    wire fan_div_den_8_h;
    LUT1 #(.INIT(2'h2)) div_den_8_0_3 (.F(fan_div_den_8_h), .I0(div_den[8]));
    wire fan_div_den_8_h1;
    LUT1 #(.INIT(2'h2)) div_den_8_1_3 (.F(fan_div_den_8_h1), .I0(fan_div_den_8_h));
    wire fan_div_den_8_h2;
    LUT1 #(.INIT(2'h2)) div_den_8_2_3 (.F(fan_div_den_8_h2), .I0(fan_div_den_8_h1));
    wire fan_div_den_7_h;
    LUT1 #(.INIT(2'h2)) div_den_7_0_3 (.F(fan_div_den_7_h), .I0(div_den[7]));
    wire fan_div_den_7_h1;
    LUT1 #(.INIT(2'h2)) div_den_7_1_3 (.F(fan_div_den_7_h1), .I0(fan_div_den_7_h));
    wire fan_div_den_7_h2;
    LUT1 #(.INIT(2'h2)) div_den_7_2_3 (.F(fan_div_den_7_h2), .I0(fan_div_den_7_h1));
    wire fan_div_den_6_h;
    LUT1 #(.INIT(2'h2)) div_den_6_0_3 (.F(fan_div_den_6_h), .I0(div_den[6]));
    wire fan_div_den_6_h1;
    LUT1 #(.INIT(2'h2)) div_den_6_1_3 (.F(fan_div_den_6_h1), .I0(fan_div_den_6_h));
    wire fan_div_den_6_h2;
    LUT1 #(.INIT(2'h2)) div_den_6_2_3 (.F(fan_div_den_6_h2), .I0(fan_div_den_6_h1));
    wire fan_div_den_5_h;
    LUT1 #(.INIT(2'h2)) div_den_5_0_3 (.F(fan_div_den_5_h), .I0(div_den[5]));
    wire fan_div_den_5_h1;
    LUT1 #(.INIT(2'h2)) div_den_5_1_3 (.F(fan_div_den_5_h1), .I0(fan_div_den_5_h));
    wire fan_div_den_5_h2;
    LUT1 #(.INIT(2'h2)) div_den_5_2_3 (.F(fan_div_den_5_h2), .I0(fan_div_den_5_h1));
    wire fan_div_den_4_h;
    LUT1 #(.INIT(2'h2)) div_den_4_0_3 (.F(fan_div_den_4_h), .I0(div_den[4]));
    wire fan_div_den_4_h1;
    LUT1 #(.INIT(2'h2)) div_den_4_1_3 (.F(fan_div_den_4_h1), .I0(fan_div_den_4_h));
    wire fan_div_den_4_h2;
    LUT1 #(.INIT(2'h2)) div_den_4_2_3 (.F(fan_div_den_4_h2), .I0(fan_div_den_4_h1));
    wire fan_div_den_3_h;
    LUT1 #(.INIT(2'h2)) div_den_3_0_3 (.F(fan_div_den_3_h), .I0(div_den[3]));
    wire fan_div_den_3_h1;
    LUT1 #(.INIT(2'h2)) div_den_3_1_3 (.F(fan_div_den_3_h1), .I0(fan_div_den_3_h));
    wire fan_div_den_3_h2;
    LUT1 #(.INIT(2'h2)) div_den_3_2_3 (.F(fan_div_den_3_h2), .I0(fan_div_den_3_h1));
    wire fan_div_den_2_h;
    LUT1 #(.INIT(2'h2)) div_den_2_0_3 (.F(fan_div_den_2_h), .I0(div_den[2]));
    wire fan_div_den_2_h1;
    LUT1 #(.INIT(2'h2)) div_den_2_1_3 (.F(fan_div_den_2_h1), .I0(fan_div_den_2_h));
    wire fan_div_den_2_h2;
    LUT1 #(.INIT(2'h2)) div_den_2_2_3 (.F(fan_div_den_2_h2), .I0(fan_div_den_2_h1));
    wire fan_div_den_1_h;
    LUT1 #(.INIT(2'h2)) div_den_1_0_3 (.F(fan_div_den_1_h), .I0(div_den[1]));
    wire fan_div_den_1_h1;
    LUT1 #(.INIT(2'h2)) div_den_1_1_3 (.F(fan_div_den_1_h1), .I0(fan_div_den_1_h));
    wire fan_div_den_1_h2;
    LUT1 #(.INIT(2'h2)) div_den_1_2_3 (.F(fan_div_den_1_h2), .I0(fan_div_den_1_h1));
    wire fan_div_den_0_h;
    LUT1 #(.INIT(2'h2)) div_den_0_0_3 (.F(fan_div_den_0_h), .I0(div_den[0]));
    wire fan_div_den_0_h1;
    LUT1 #(.INIT(2'h2)) div_den_0_1_3 (.F(fan_div_den_0_h1), .I0(fan_div_den_0_h));
    wire fan_div_den_0_h2;
    LUT1 #(.INIT(2'h2)) div_den_0_2_3 (.F(fan_div_den_0_h2), .I0(fan_div_den_0_h1));
    wire fan_full_latch_0_h;
    LUT1 #(.INIT(2'h2)) full_latch_0_0_3 (.F(fan_full_latch_0_h), .I0(full_latch));
    wire fan_full_latch_0_h1;
    LUT1 #(.INIT(2'h2)) full_latch_0_1_3 (.F(fan_full_latch_0_h1), .I0(fan_full_latch_0_h));
    wire fan_full_latch_0_h2;
    LUT1 #(.INIT(2'h2)) full_latch_0_2_3 (.F(fan_full_latch_0_h2), .I0(fan_full_latch_0_h1));
    wire fan_auto_duty_r_7_h;
    LUT1 #(.INIT(2'h2)) auto_duty_r_7_0_3 (.F(fan_auto_duty_r_7_h), .I0(auto_duty_r[7]));
    wire fan_auto_duty_r_7_h1;
    LUT1 #(.INIT(2'h2)) auto_duty_r_7_1_3 (.F(fan_auto_duty_r_7_h1), .I0(fan_auto_duty_r_7_h));
    wire fan_auto_duty_r_7_h2;
    LUT1 #(.INIT(2'h2)) auto_duty_r_7_2_3 (.F(fan_auto_duty_r_7_h2), .I0(fan_auto_duty_r_7_h1));
    wire fan_auto_duty_r_6_h;
    LUT1 #(.INIT(2'h2)) auto_duty_r_6_0_3 (.F(fan_auto_duty_r_6_h), .I0(auto_duty_r[6]));
    wire fan_auto_duty_r_6_h1;
    LUT1 #(.INIT(2'h2)) auto_duty_r_6_1_3 (.F(fan_auto_duty_r_6_h1), .I0(fan_auto_duty_r_6_h));
    wire fan_auto_duty_r_6_h2;
    LUT1 #(.INIT(2'h2)) auto_duty_r_6_2_3 (.F(fan_auto_duty_r_6_h2), .I0(fan_auto_duty_r_6_h1));
    wire fan_auto_duty_r_5_h;
    LUT1 #(.INIT(2'h2)) auto_duty_r_5_0_3 (.F(fan_auto_duty_r_5_h), .I0(auto_duty_r[5]));
    wire fan_auto_duty_r_5_h1;
    LUT1 #(.INIT(2'h2)) auto_duty_r_5_1_3 (.F(fan_auto_duty_r_5_h1), .I0(fan_auto_duty_r_5_h));
    wire fan_auto_duty_r_5_h2;
    LUT1 #(.INIT(2'h2)) auto_duty_r_5_2_3 (.F(fan_auto_duty_r_5_h2), .I0(fan_auto_duty_r_5_h1));
    wire fan_auto_duty_r_4_h;
    LUT1 #(.INIT(2'h2)) auto_duty_r_4_0_3 (.F(fan_auto_duty_r_4_h), .I0(auto_duty_r[4]));
    wire fan_auto_duty_r_4_h1;
    LUT1 #(.INIT(2'h2)) auto_duty_r_4_1_3 (.F(fan_auto_duty_r_4_h1), .I0(fan_auto_duty_r_4_h));
    wire fan_auto_duty_r_4_h2;
    LUT1 #(.INIT(2'h2)) auto_duty_r_4_2_3 (.F(fan_auto_duty_r_4_h2), .I0(fan_auto_duty_r_4_h1));
    wire fan_auto_duty_r_3_h;
    LUT1 #(.INIT(2'h2)) auto_duty_r_3_0_3 (.F(fan_auto_duty_r_3_h), .I0(auto_duty_r[3]));
    wire fan_auto_duty_r_3_h1;
    LUT1 #(.INIT(2'h2)) auto_duty_r_3_1_3 (.F(fan_auto_duty_r_3_h1), .I0(fan_auto_duty_r_3_h));
    wire fan_auto_duty_r_3_h2;
    LUT1 #(.INIT(2'h2)) auto_duty_r_3_2_3 (.F(fan_auto_duty_r_3_h2), .I0(fan_auto_duty_r_3_h1));
    wire fan_auto_duty_r_2_h;
    LUT1 #(.INIT(2'h2)) auto_duty_r_2_0_3 (.F(fan_auto_duty_r_2_h), .I0(auto_duty_r[2]));
    wire fan_auto_duty_r_2_h1;
    LUT1 #(.INIT(2'h2)) auto_duty_r_2_1_3 (.F(fan_auto_duty_r_2_h1), .I0(fan_auto_duty_r_2_h));
    wire fan_auto_duty_r_2_h2;
    LUT1 #(.INIT(2'h2)) auto_duty_r_2_2_3 (.F(fan_auto_duty_r_2_h2), .I0(fan_auto_duty_r_2_h1));
    wire fan_auto_duty_r_1_h;
    LUT1 #(.INIT(2'h2)) auto_duty_r_1_0_3 (.F(fan_auto_duty_r_1_h), .I0(auto_duty_r[1]));
    wire fan_auto_duty_r_1_h1;
    LUT1 #(.INIT(2'h2)) auto_duty_r_1_1_3 (.F(fan_auto_duty_r_1_h1), .I0(fan_auto_duty_r_1_h));
    wire fan_auto_duty_r_1_h2;
    LUT1 #(.INIT(2'h2)) auto_duty_r_1_2_3 (.F(fan_auto_duty_r_1_h2), .I0(fan_auto_duty_r_1_h1));
    wire fan_auto_duty_r_0_h;
    LUT1 #(.INIT(2'h2)) auto_duty_r_0_0_3 (.F(fan_auto_duty_r_0_h), .I0(auto_duty_r[0]));
    wire fan_auto_duty_r_0_h1;
    LUT1 #(.INIT(2'h2)) auto_duty_r_0_1_3 (.F(fan_auto_duty_r_0_h1), .I0(fan_auto_duty_r_0_h));
    wire fan_auto_duty_r_0_h2;
    LUT1 #(.INIT(2'h2)) auto_duty_r_0_2_3 (.F(fan_auto_duty_r_0_h2), .I0(fan_auto_duty_r_0_h1));
    wire fan_pwm_cnt_8_h;
    LUT1 #(.INIT(2'h2)) pwm_cnt_8_0_3 (.F(fan_pwm_cnt_8_h), .I0(pwm_cnt[8]));
    wire fan_pwm_cnt_8_h1;
    LUT1 #(.INIT(2'h2)) pwm_cnt_8_1_3 (.F(fan_pwm_cnt_8_h1), .I0(fan_pwm_cnt_8_h));
    wire fan_pwm_cnt_8_h2;
    LUT1 #(.INIT(2'h2)) pwm_cnt_8_2_3 (.F(fan_pwm_cnt_8_h2), .I0(fan_pwm_cnt_8_h1));
    wire fan_pwm_cnt_7_h;
    LUT1 #(.INIT(2'h2)) pwm_cnt_7_0_3 (.F(fan_pwm_cnt_7_h), .I0(pwm_cnt[7]));
    wire fan_pwm_cnt_7_h1;
    LUT1 #(.INIT(2'h2)) pwm_cnt_7_1_3 (.F(fan_pwm_cnt_7_h1), .I0(fan_pwm_cnt_7_h));
    wire fan_pwm_cnt_7_h2;
    LUT1 #(.INIT(2'h2)) pwm_cnt_7_2_3 (.F(fan_pwm_cnt_7_h2), .I0(fan_pwm_cnt_7_h1));
    wire fan_pwm_cnt_6_h;
    LUT1 #(.INIT(2'h2)) pwm_cnt_6_0_3 (.F(fan_pwm_cnt_6_h), .I0(pwm_cnt[6]));
    wire fan_pwm_cnt_6_h1;
    LUT1 #(.INIT(2'h2)) pwm_cnt_6_1_3 (.F(fan_pwm_cnt_6_h1), .I0(fan_pwm_cnt_6_h));
    wire fan_pwm_cnt_6_h2;
    LUT1 #(.INIT(2'h2)) pwm_cnt_6_2_3 (.F(fan_pwm_cnt_6_h2), .I0(fan_pwm_cnt_6_h1));
    wire fan_pwm_cnt_5_h;
    LUT1 #(.INIT(2'h2)) pwm_cnt_5_0_3 (.F(fan_pwm_cnt_5_h), .I0(pwm_cnt[5]));
    wire fan_pwm_cnt_5_h1;
    LUT1 #(.INIT(2'h2)) pwm_cnt_5_1_3 (.F(fan_pwm_cnt_5_h1), .I0(fan_pwm_cnt_5_h));
    wire fan_pwm_cnt_5_h2;
    LUT1 #(.INIT(2'h2)) pwm_cnt_5_2_3 (.F(fan_pwm_cnt_5_h2), .I0(fan_pwm_cnt_5_h1));
    wire fan_pwm_cnt_4_h;
    LUT1 #(.INIT(2'h2)) pwm_cnt_4_0_3 (.F(fan_pwm_cnt_4_h), .I0(pwm_cnt[4]));
    wire fan_pwm_cnt_4_h1;
    LUT1 #(.INIT(2'h2)) pwm_cnt_4_1_3 (.F(fan_pwm_cnt_4_h1), .I0(fan_pwm_cnt_4_h));
    wire fan_pwm_cnt_4_h2;
    LUT1 #(.INIT(2'h2)) pwm_cnt_4_2_3 (.F(fan_pwm_cnt_4_h2), .I0(fan_pwm_cnt_4_h1));
    wire fan_pwm_cnt_3_h;
    LUT1 #(.INIT(2'h2)) pwm_cnt_3_0_3 (.F(fan_pwm_cnt_3_h), .I0(pwm_cnt[3]));
    wire fan_pwm_cnt_3_h1;
    LUT1 #(.INIT(2'h2)) pwm_cnt_3_1_3 (.F(fan_pwm_cnt_3_h1), .I0(fan_pwm_cnt_3_h));
    wire fan_pwm_cnt_3_h2;
    LUT1 #(.INIT(2'h2)) pwm_cnt_3_2_3 (.F(fan_pwm_cnt_3_h2), .I0(fan_pwm_cnt_3_h1));
    wire fan_pwm_cnt_2_h;
    LUT1 #(.INIT(2'h2)) pwm_cnt_2_0_3 (.F(fan_pwm_cnt_2_h), .I0(pwm_cnt[2]));
    wire fan_pwm_cnt_2_h1;
    LUT1 #(.INIT(2'h2)) pwm_cnt_2_1_3 (.F(fan_pwm_cnt_2_h1), .I0(fan_pwm_cnt_2_h));
    wire fan_pwm_cnt_2_h2;
    LUT1 #(.INIT(2'h2)) pwm_cnt_2_2_3 (.F(fan_pwm_cnt_2_h2), .I0(fan_pwm_cnt_2_h1));
    wire fan_pwm_cnt_1_h;
    LUT1 #(.INIT(2'h2)) pwm_cnt_1_0_3 (.F(fan_pwm_cnt_1_h), .I0(pwm_cnt[1]));
    wire fan_pwm_cnt_1_h1;
    LUT1 #(.INIT(2'h2)) pwm_cnt_1_1_3 (.F(fan_pwm_cnt_1_h1), .I0(fan_pwm_cnt_1_h));
    wire fan_pwm_cnt_1_h2;
    LUT1 #(.INIT(2'h2)) pwm_cnt_1_2_3 (.F(fan_pwm_cnt_1_h2), .I0(fan_pwm_cnt_1_h1));
    wire fan_pwm_cnt_0_h;
    LUT1 #(.INIT(2'h2)) pwm_cnt_0_1_3 (.F(fan_pwm_cnt_0_h), .I0(pwm_cnt_0_hold));
    wire fan_pwm_cnt_0_h2;
    LUT1 #(.INIT(2'h2)) pwm_cnt_0_2_3 (.F(fan_pwm_cnt_0_h2), .I0(fan_pwm_cnt_0_h));
    wire fan_div_busy_0_h;
    LUT1 #(.INIT(2'h2)) div_busy_0_2_3 (.F(fan_div_busy_0_h), .I0(div_busy_d));
    wire fan_div_cnt_7_h;
    LUT1 #(.INIT(2'h2)) div_cnt_7_0_3 (.F(fan_div_cnt_7_h), .I0(div_cnt[7]));
    wire fan_div_cnt_7_h1;
    LUT1 #(.INIT(2'h2)) div_cnt_7_1_3 (.F(fan_div_cnt_7_h1), .I0(fan_div_cnt_7_h));
    wire fan_div_cnt_7_h2;
    LUT1 #(.INIT(2'h2)) div_cnt_7_2_3 (.F(fan_div_cnt_7_h2), .I0(fan_div_cnt_7_h1));
    wire fan_div_cnt_6_h;
    LUT1 #(.INIT(2'h2)) div_cnt_6_0_3 (.F(fan_div_cnt_6_h), .I0(div_cnt[6]));
    wire fan_div_cnt_6_h1;
    LUT1 #(.INIT(2'h2)) div_cnt_6_1_3 (.F(fan_div_cnt_6_h1), .I0(fan_div_cnt_6_h));
    wire fan_div_cnt_6_h2;
    LUT1 #(.INIT(2'h2)) div_cnt_6_2_3 (.F(fan_div_cnt_6_h2), .I0(fan_div_cnt_6_h1));
    wire fan_div_cnt_5_h;
    LUT1 #(.INIT(2'h2)) div_cnt_5_0_3 (.F(fan_div_cnt_5_h), .I0(div_cnt[5]));
    wire fan_div_cnt_5_h1;
    LUT1 #(.INIT(2'h2)) div_cnt_5_1_3 (.F(fan_div_cnt_5_h1), .I0(fan_div_cnt_5_h));
    wire fan_div_cnt_5_h2;
    LUT1 #(.INIT(2'h2)) div_cnt_5_2_3 (.F(fan_div_cnt_5_h2), .I0(fan_div_cnt_5_h1));
    wire fan_div_cnt_4_h;
    LUT1 #(.INIT(2'h2)) div_cnt_4_1_3 (.F(fan_div_cnt_4_h), .I0(div_cnt_4_h));
    wire fan_div_cnt_4_h2;
    LUT1 #(.INIT(2'h2)) div_cnt_4_2_3 (.F(fan_div_cnt_4_h2), .I0(fan_div_cnt_4_h));
    wire fan_div_cnt_3_h;
    LUT1 #(.INIT(2'h2)) div_cnt_3_0_3 (.F(fan_div_cnt_3_h), .I0(div_cnt[3]));
    wire fan_div_cnt_3_h1;
    LUT1 #(.INIT(2'h2)) div_cnt_3_1_3 (.F(fan_div_cnt_3_h1), .I0(fan_div_cnt_3_h));
    wire fan_div_cnt_3_h2;
    LUT1 #(.INIT(2'h2)) div_cnt_3_2_3 (.F(fan_div_cnt_3_h2), .I0(fan_div_cnt_3_h1));
    wire fan_div_cnt_2_h;
    LUT1 #(.INIT(2'h2)) div_cnt_2_0_3 (.F(fan_div_cnt_2_h), .I0(div_cnt[2]));
    wire fan_div_cnt_2_h1;
    LUT1 #(.INIT(2'h2)) div_cnt_2_1_3 (.F(fan_div_cnt_2_h1), .I0(fan_div_cnt_2_h));
    wire fan_div_cnt_2_h2;
    LUT1 #(.INIT(2'h2)) div_cnt_2_2_3 (.F(fan_div_cnt_2_h2), .I0(fan_div_cnt_2_h1));
    wire fan_div_cnt_1_h;
    LUT1 #(.INIT(2'h2)) div_cnt_1_0_3 (.F(fan_div_cnt_1_h), .I0(div_cnt[1]));
    wire fan_div_cnt_1_h1;
    LUT1 #(.INIT(2'h2)) div_cnt_1_1_3 (.F(fan_div_cnt_1_h1), .I0(fan_div_cnt_1_h));
    wire fan_div_cnt_1_h2;
    LUT1 #(.INIT(2'h2)) div_cnt_1_2_3 (.F(fan_div_cnt_1_h2), .I0(fan_div_cnt_1_h1));
    wire fan_div_cnt_0_h;
    LUT1 #(.INIT(2'h2)) div_cnt_0_0_3 (.F(fan_div_cnt_0_h), .I0(div_cnt[0]));
    wire fan_div_cnt_0_h1;
    LUT1 #(.INIT(2'h2)) div_cnt_0_1_3 (.F(fan_div_cnt_0_h1), .I0(fan_div_cnt_0_h));
    wire fan_div_cnt_0_h2;
    LUT1 #(.INIT(2'h2)) div_cnt_0_2_3 (.F(fan_div_cnt_0_h2), .I0(fan_div_cnt_0_h1));
    wire fan_div_quo_23_h;
    LUT1 #(.INIT(2'h2)) div_quo_23_0_3 (.F(fan_div_quo_23_h), .I0(div_quo[23]));
    wire fan_div_quo_23_h1;
    LUT1 #(.INIT(2'h2)) div_quo_23_1_3 (.F(fan_div_quo_23_h1), .I0(fan_div_quo_23_h));
    wire fan_div_quo_23_h2;
    LUT1 #(.INIT(2'h2)) div_quo_23_2_3 (.F(fan_div_quo_23_h2), .I0(fan_div_quo_23_h1));
    wire fan_div_quo_22_h;
    LUT1 #(.INIT(2'h2)) div_quo_22_0_3 (.F(fan_div_quo_22_h), .I0(div_quo[22]));
    wire fan_div_quo_22_h1;
    LUT1 #(.INIT(2'h2)) div_quo_22_1_3 (.F(fan_div_quo_22_h1), .I0(fan_div_quo_22_h));
    wire fan_div_quo_22_h2;
    LUT1 #(.INIT(2'h2)) div_quo_22_2_3 (.F(fan_div_quo_22_h2), .I0(fan_div_quo_22_h1));
    wire fan_div_quo_21_h;
    LUT1 #(.INIT(2'h2)) div_quo_21_0_3 (.F(fan_div_quo_21_h), .I0(div_quo[21]));
    wire fan_div_quo_21_h1;
    LUT1 #(.INIT(2'h2)) div_quo_21_1_3 (.F(fan_div_quo_21_h1), .I0(fan_div_quo_21_h));
    wire fan_div_quo_21_h2;
    LUT1 #(.INIT(2'h2)) div_quo_21_2_3 (.F(fan_div_quo_21_h2), .I0(fan_div_quo_21_h1));
    wire fan_div_quo_20_h;
    LUT1 #(.INIT(2'h2)) div_quo_20_0_3 (.F(fan_div_quo_20_h), .I0(div_quo[20]));
    wire fan_div_quo_20_h1;
    LUT1 #(.INIT(2'h2)) div_quo_20_1_3 (.F(fan_div_quo_20_h1), .I0(fan_div_quo_20_h));
    wire fan_div_quo_20_h2;
    LUT1 #(.INIT(2'h2)) div_quo_20_2_3 (.F(fan_div_quo_20_h2), .I0(fan_div_quo_20_h1));
    wire fan_div_quo_19_h;
    LUT1 #(.INIT(2'h2)) div_quo_19_0_3 (.F(fan_div_quo_19_h), .I0(div_quo[19]));
    wire fan_div_quo_19_h1;
    LUT1 #(.INIT(2'h2)) div_quo_19_1_3 (.F(fan_div_quo_19_h1), .I0(fan_div_quo_19_h));
    wire fan_div_quo_19_h2;
    LUT1 #(.INIT(2'h2)) div_quo_19_2_3 (.F(fan_div_quo_19_h2), .I0(fan_div_quo_19_h1));
    wire fan_div_quo_18_h;
    LUT1 #(.INIT(2'h2)) div_quo_18_0_3 (.F(fan_div_quo_18_h), .I0(div_quo[18]));
    wire fan_div_quo_18_h1;
    LUT1 #(.INIT(2'h2)) div_quo_18_1_3 (.F(fan_div_quo_18_h1), .I0(fan_div_quo_18_h));
    wire fan_div_quo_18_h2;
    LUT1 #(.INIT(2'h2)) div_quo_18_2_3 (.F(fan_div_quo_18_h2), .I0(fan_div_quo_18_h1));
    wire fan_div_quo_17_h;
    LUT1 #(.INIT(2'h2)) div_quo_17_0_3 (.F(fan_div_quo_17_h), .I0(div_quo[17]));
    wire fan_div_quo_17_h1;
    LUT1 #(.INIT(2'h2)) div_quo_17_1_3 (.F(fan_div_quo_17_h1), .I0(fan_div_quo_17_h));
    wire fan_div_quo_17_h2;
    LUT1 #(.INIT(2'h2)) div_quo_17_2_3 (.F(fan_div_quo_17_h2), .I0(fan_div_quo_17_h1));
    wire fan_div_quo_16_h;
    LUT1 #(.INIT(2'h2)) div_quo_16_0_3 (.F(fan_div_quo_16_h), .I0(div_quo[16]));
    wire fan_div_quo_16_h1;
    LUT1 #(.INIT(2'h2)) div_quo_16_1_3 (.F(fan_div_quo_16_h1), .I0(fan_div_quo_16_h));
    wire fan_div_quo_16_h2;
    LUT1 #(.INIT(2'h2)) div_quo_16_2_3 (.F(fan_div_quo_16_h2), .I0(fan_div_quo_16_h1));
    wire fan_div_quo_15_h;
    LUT1 #(.INIT(2'h2)) div_quo_15_0_3 (.F(fan_div_quo_15_h), .I0(div_quo[15]));
    wire fan_div_quo_15_h1;
    LUT1 #(.INIT(2'h2)) div_quo_15_1_3 (.F(fan_div_quo_15_h1), .I0(fan_div_quo_15_h));
    wire fan_div_quo_15_h2;
    LUT1 #(.INIT(2'h2)) div_quo_15_2_3 (.F(fan_div_quo_15_h2), .I0(fan_div_quo_15_h1));
    wire fan_div_quo_14_h;
    LUT1 #(.INIT(2'h2)) div_quo_14_0_3 (.F(fan_div_quo_14_h), .I0(div_quo[14]));
    wire fan_div_quo_14_h1;
    LUT1 #(.INIT(2'h2)) div_quo_14_1_3 (.F(fan_div_quo_14_h1), .I0(fan_div_quo_14_h));
    wire fan_div_quo_14_h2;
    LUT1 #(.INIT(2'h2)) div_quo_14_2_3 (.F(fan_div_quo_14_h2), .I0(fan_div_quo_14_h1));
    wire fan_div_quo_13_h;
    LUT1 #(.INIT(2'h2)) div_quo_13_0_3 (.F(fan_div_quo_13_h), .I0(div_quo[13]));
    wire fan_div_quo_13_h1;
    LUT1 #(.INIT(2'h2)) div_quo_13_1_3 (.F(fan_div_quo_13_h1), .I0(fan_div_quo_13_h));
    wire fan_div_quo_13_h2;
    LUT1 #(.INIT(2'h2)) div_quo_13_2_3 (.F(fan_div_quo_13_h2), .I0(fan_div_quo_13_h1));
    wire fan_div_quo_12_h;
    LUT1 #(.INIT(2'h2)) div_quo_12_0_3 (.F(fan_div_quo_12_h), .I0(div_quo[12]));
    wire fan_div_quo_12_h1;
    LUT1 #(.INIT(2'h2)) div_quo_12_1_3 (.F(fan_div_quo_12_h1), .I0(fan_div_quo_12_h));
    wire fan_div_quo_12_h2;
    LUT1 #(.INIT(2'h2)) div_quo_12_2_3 (.F(fan_div_quo_12_h2), .I0(fan_div_quo_12_h1));
    wire fan_div_quo_11_h;
    LUT1 #(.INIT(2'h2)) div_quo_11_0_3 (.F(fan_div_quo_11_h), .I0(div_quo[11]));
    wire fan_div_quo_11_h1;
    LUT1 #(.INIT(2'h2)) div_quo_11_1_3 (.F(fan_div_quo_11_h1), .I0(fan_div_quo_11_h));
    wire fan_div_quo_11_h2;
    LUT1 #(.INIT(2'h2)) div_quo_11_2_3 (.F(fan_div_quo_11_h2), .I0(fan_div_quo_11_h1));
    wire fan_div_quo_10_h;
    LUT1 #(.INIT(2'h2)) div_quo_10_0_3 (.F(fan_div_quo_10_h), .I0(div_quo[10]));
    wire fan_div_quo_10_h1;
    LUT1 #(.INIT(2'h2)) div_quo_10_1_3 (.F(fan_div_quo_10_h1), .I0(fan_div_quo_10_h));
    wire fan_div_quo_10_h2;
    LUT1 #(.INIT(2'h2)) div_quo_10_2_3 (.F(fan_div_quo_10_h2), .I0(fan_div_quo_10_h1));
    wire fan_div_quo_9_h;
    LUT1 #(.INIT(2'h2)) div_quo_9_0_3 (.F(fan_div_quo_9_h), .I0(div_quo[9]));
    wire fan_div_quo_9_h1;
    LUT1 #(.INIT(2'h2)) div_quo_9_1_3 (.F(fan_div_quo_9_h1), .I0(fan_div_quo_9_h));
    wire fan_div_quo_9_h2;
    LUT1 #(.INIT(2'h2)) div_quo_9_2_3 (.F(fan_div_quo_9_h2), .I0(fan_div_quo_9_h1));
    wire fan_div_quo_8_h;
    LUT1 #(.INIT(2'h2)) div_quo_8_0_3 (.F(fan_div_quo_8_h), .I0(div_quo[8]));
    wire fan_div_quo_8_h1;
    LUT1 #(.INIT(2'h2)) div_quo_8_1_3 (.F(fan_div_quo_8_h1), .I0(fan_div_quo_8_h));
    wire fan_div_quo_8_h2;
    LUT1 #(.INIT(2'h2)) div_quo_8_2_3 (.F(fan_div_quo_8_h2), .I0(fan_div_quo_8_h1));
    wire fan_div_quo_7_h;
    LUT1 #(.INIT(2'h2)) div_quo_7_0_3 (.F(fan_div_quo_7_h), .I0(div_quo[7]));
    wire fan_div_quo_7_h1;
    LUT1 #(.INIT(2'h2)) div_quo_7_1_3 (.F(fan_div_quo_7_h1), .I0(fan_div_quo_7_h));
    wire fan_div_quo_7_h2;
    LUT1 #(.INIT(2'h2)) div_quo_7_2_3 (.F(fan_div_quo_7_h2), .I0(fan_div_quo_7_h1));
    wire fan_div_quo_6_h;
    LUT1 #(.INIT(2'h2)) div_quo_6_0_3 (.F(fan_div_quo_6_h), .I0(div_quo[6]));
    wire fan_div_quo_6_h1;
    LUT1 #(.INIT(2'h2)) div_quo_6_1_3 (.F(fan_div_quo_6_h1), .I0(fan_div_quo_6_h));
    wire fan_div_quo_6_h2;
    LUT1 #(.INIT(2'h2)) div_quo_6_2_3 (.F(fan_div_quo_6_h2), .I0(fan_div_quo_6_h1));
    wire fan_div_quo_5_h;
    LUT1 #(.INIT(2'h2)) div_quo_5_0_3 (.F(fan_div_quo_5_h), .I0(div_quo[5]));
    wire fan_div_quo_5_h1;
    LUT1 #(.INIT(2'h2)) div_quo_5_1_3 (.F(fan_div_quo_5_h1), .I0(fan_div_quo_5_h));
    wire fan_div_quo_5_h2;
    LUT1 #(.INIT(2'h2)) div_quo_5_2_3 (.F(fan_div_quo_5_h2), .I0(fan_div_quo_5_h1));
    wire fan_div_quo_4_h;
    LUT1 #(.INIT(2'h2)) div_quo_4_0_3 (.F(fan_div_quo_4_h), .I0(div_quo[4]));
    wire fan_div_quo_4_h1;
    LUT1 #(.INIT(2'h2)) div_quo_4_1_3 (.F(fan_div_quo_4_h1), .I0(fan_div_quo_4_h));
    wire fan_div_quo_4_h2;
    LUT1 #(.INIT(2'h2)) div_quo_4_2_3 (.F(fan_div_quo_4_h2), .I0(fan_div_quo_4_h1));
    wire fan_div_quo_3_h;
    LUT1 #(.INIT(2'h2)) div_quo_3_0_3 (.F(fan_div_quo_3_h), .I0(div_quo[3]));
    wire fan_div_quo_3_h1;
    LUT1 #(.INIT(2'h2)) div_quo_3_1_3 (.F(fan_div_quo_3_h1), .I0(fan_div_quo_3_h));
    wire fan_div_quo_3_h2;
    LUT1 #(.INIT(2'h2)) div_quo_3_2_3 (.F(fan_div_quo_3_h2), .I0(fan_div_quo_3_h1));
    wire fan_div_quo_2_h;
    LUT1 #(.INIT(2'h2)) div_quo_2_0_3 (.F(fan_div_quo_2_h), .I0(div_quo[2]));
    wire fan_div_quo_2_h1;
    LUT1 #(.INIT(2'h2)) div_quo_2_1_3 (.F(fan_div_quo_2_h1), .I0(fan_div_quo_2_h));
    wire fan_div_quo_2_h2;
    LUT1 #(.INIT(2'h2)) div_quo_2_2_3 (.F(fan_div_quo_2_h2), .I0(fan_div_quo_2_h1));
    wire fan_div_quo_1_h;
    LUT1 #(.INIT(2'h2)) div_quo_1_0_3 (.F(fan_div_quo_1_h), .I0(div_quo[1]));
    wire fan_div_quo_1_h1;
    LUT1 #(.INIT(2'h2)) div_quo_1_1_3 (.F(fan_div_quo_1_h1), .I0(fan_div_quo_1_h));
    wire fan_div_quo_1_h2;
    LUT1 #(.INIT(2'h2)) div_quo_1_2_3 (.F(fan_div_quo_1_h2), .I0(fan_div_quo_1_h1));
    wire fan_div_quo_0_h;
    LUT1 #(.INIT(2'h2)) div_quo_0_2_3 (.F(fan_div_quo_0_h), .I0(div_quo0_d));
    wire fan_div_rem_22_h;
    LUT1 #(.INIT(2'h2)) div_rem_22_1_3 (.F(fan_div_rem_22_h), .I0(div_rem_22_h));
    wire fan_div_rem_22_h2;
    LUT1 #(.INIT(2'h2)) div_rem_22_2_3 (.F(fan_div_rem_22_h2), .I0(fan_div_rem_22_h));
    wire fan_div_rem_21_h;
    LUT1 #(.INIT(2'h2)) div_rem_21_0_3 (.F(fan_div_rem_21_h), .I0(div_rem[21]));
    wire fan_div_rem_21_h1;
    LUT1 #(.INIT(2'h2)) div_rem_21_1_3 (.F(fan_div_rem_21_h1), .I0(fan_div_rem_21_h));
    wire fan_div_rem_21_h2;
    LUT1 #(.INIT(2'h2)) div_rem_21_2_3 (.F(fan_div_rem_21_h2), .I0(fan_div_rem_21_h1));
    wire fan_div_rem_20_h;
    LUT1 #(.INIT(2'h2)) div_rem_20_0_3 (.F(fan_div_rem_20_h), .I0(div_rem[20]));
    wire fan_div_rem_20_h1;
    LUT1 #(.INIT(2'h2)) div_rem_20_1_3 (.F(fan_div_rem_20_h1), .I0(fan_div_rem_20_h));
    wire fan_div_rem_20_h2;
    LUT1 #(.INIT(2'h2)) div_rem_20_2_3 (.F(fan_div_rem_20_h2), .I0(fan_div_rem_20_h1));
    wire fan_div_rem_19_h;
    LUT1 #(.INIT(2'h2)) div_rem_19_0_3 (.F(fan_div_rem_19_h), .I0(div_rem[19]));
    wire fan_div_rem_19_h1;
    LUT1 #(.INIT(2'h2)) div_rem_19_1_3 (.F(fan_div_rem_19_h1), .I0(fan_div_rem_19_h));
    wire fan_div_rem_19_h2;
    LUT1 #(.INIT(2'h2)) div_rem_19_2_3 (.F(fan_div_rem_19_h2), .I0(fan_div_rem_19_h1));
    wire fan_div_rem_18_h;
    LUT1 #(.INIT(2'h2)) div_rem_18_1_3 (.F(fan_div_rem_18_h), .I0(div_rem_18_h));
    wire fan_div_rem_18_h2;
    LUT1 #(.INIT(2'h2)) div_rem_18_2_3 (.F(fan_div_rem_18_h2), .I0(fan_div_rem_18_h));
    wire fan_div_rem_17_h;
    LUT1 #(.INIT(2'h2)) div_rem_17_0_3 (.F(fan_div_rem_17_h), .I0(div_rem[17]));
    wire fan_div_rem_17_h1;
    LUT1 #(.INIT(2'h2)) div_rem_17_1_3 (.F(fan_div_rem_17_h1), .I0(fan_div_rem_17_h));
    wire fan_div_rem_17_h2;
    LUT1 #(.INIT(2'h2)) div_rem_17_2_3 (.F(fan_div_rem_17_h2), .I0(fan_div_rem_17_h1));
    wire fan_div_rem_16_h;
    LUT1 #(.INIT(2'h2)) div_rem_16_0_3 (.F(fan_div_rem_16_h), .I0(div_rem[16]));
    wire fan_div_rem_16_h1;
    LUT1 #(.INIT(2'h2)) div_rem_16_1_3 (.F(fan_div_rem_16_h1), .I0(fan_div_rem_16_h));
    wire fan_div_rem_16_h2;
    LUT1 #(.INIT(2'h2)) div_rem_16_2_3 (.F(fan_div_rem_16_h2), .I0(fan_div_rem_16_h1));
    wire fan_div_rem_15_h;
    LUT1 #(.INIT(2'h2)) div_rem_15_0_3 (.F(fan_div_rem_15_h), .I0(div_rem[15]));
    wire fan_div_rem_15_h1;
    LUT1 #(.INIT(2'h2)) div_rem_15_1_3 (.F(fan_div_rem_15_h1), .I0(fan_div_rem_15_h));
    wire fan_div_rem_15_h2;
    LUT1 #(.INIT(2'h2)) div_rem_15_2_3 (.F(fan_div_rem_15_h2), .I0(fan_div_rem_15_h1));
    wire fan_div_rem_14_h;
    LUT1 #(.INIT(2'h2)) div_rem_14_0_3 (.F(fan_div_rem_14_h), .I0(div_rem[14]));
    wire fan_div_rem_14_h1;
    LUT1 #(.INIT(2'h2)) div_rem_14_1_3 (.F(fan_div_rem_14_h1), .I0(fan_div_rem_14_h));
    wire fan_div_rem_14_h2;
    LUT1 #(.INIT(2'h2)) div_rem_14_2_3 (.F(fan_div_rem_14_h2), .I0(fan_div_rem_14_h1));
    wire fan_div_rem_13_h;
    LUT1 #(.INIT(2'h2)) div_rem_13_0_3 (.F(fan_div_rem_13_h), .I0(div_rem[13]));
    wire fan_div_rem_13_h1;
    LUT1 #(.INIT(2'h2)) div_rem_13_1_3 (.F(fan_div_rem_13_h1), .I0(fan_div_rem_13_h));
    wire fan_div_rem_13_h2;
    LUT1 #(.INIT(2'h2)) div_rem_13_2_3 (.F(fan_div_rem_13_h2), .I0(fan_div_rem_13_h1));
    wire fan_div_rem_12_h;
    LUT1 #(.INIT(2'h2)) div_rem_12_0_3 (.F(fan_div_rem_12_h), .I0(div_rem[12]));
    wire fan_div_rem_12_h1;
    LUT1 #(.INIT(2'h2)) div_rem_12_1_3 (.F(fan_div_rem_12_h1), .I0(fan_div_rem_12_h));
    wire fan_div_rem_12_h2;
    LUT1 #(.INIT(2'h2)) div_rem_12_2_3 (.F(fan_div_rem_12_h2), .I0(fan_div_rem_12_h1));
    wire fan_div_rem_11_h;
    LUT1 #(.INIT(2'h2)) div_rem_11_0_3 (.F(fan_div_rem_11_h), .I0(div_rem[11]));
    wire fan_div_rem_11_h1;
    LUT1 #(.INIT(2'h2)) div_rem_11_1_3 (.F(fan_div_rem_11_h1), .I0(fan_div_rem_11_h));
    wire fan_div_rem_11_h2;
    LUT1 #(.INIT(2'h2)) div_rem_11_2_3 (.F(fan_div_rem_11_h2), .I0(fan_div_rem_11_h1));
    wire fan_div_rem_10_h;
    LUT1 #(.INIT(2'h2)) div_rem_10_0_3 (.F(fan_div_rem_10_h), .I0(div_rem[10]));
    wire fan_div_rem_10_h1;
    LUT1 #(.INIT(2'h2)) div_rem_10_1_3 (.F(fan_div_rem_10_h1), .I0(fan_div_rem_10_h));
    wire fan_div_rem_10_h2;
    LUT1 #(.INIT(2'h2)) div_rem_10_2_3 (.F(fan_div_rem_10_h2), .I0(fan_div_rem_10_h1));
    wire fan_div_rem_9_h;
    LUT1 #(.INIT(2'h2)) div_rem_9_0_3 (.F(fan_div_rem_9_h), .I0(div_rem[9]));
    wire fan_div_rem_9_h1;
    LUT1 #(.INIT(2'h2)) div_rem_9_1_3 (.F(fan_div_rem_9_h1), .I0(fan_div_rem_9_h));
    wire fan_div_rem_9_h2;
    LUT1 #(.INIT(2'h2)) div_rem_9_2_3 (.F(fan_div_rem_9_h2), .I0(fan_div_rem_9_h1));
    wire fan_div_rem_8_h;
    LUT1 #(.INIT(2'h2)) div_rem_8_0_3 (.F(fan_div_rem_8_h), .I0(div_rem[8]));
    wire fan_div_rem_8_h1;
    LUT1 #(.INIT(2'h2)) div_rem_8_1_3 (.F(fan_div_rem_8_h1), .I0(fan_div_rem_8_h));
    wire fan_div_rem_8_h2;
    LUT1 #(.INIT(2'h2)) div_rem_8_2_3 (.F(fan_div_rem_8_h2), .I0(fan_div_rem_8_h1));
    wire fan_div_rem_7_h;
    LUT1 #(.INIT(2'h2)) div_rem_7_0_4 (.F(fan_div_rem_7_h), .I0(div_rem[7]));
    wire fan_div_rem_7_h1;
    LUT1 #(.INIT(2'h2)) div_rem_7_1_4 (.F(fan_div_rem_7_h1), .I0(fan_div_rem_7_h));
    wire fan_div_rem_7_h2;
    LUT1 #(.INIT(2'h2)) div_rem_7_2_4 (.F(fan_div_rem_7_h2), .I0(fan_div_rem_7_h1));
    wire fan_div_rem_7_h3;
    LUT1 #(.INIT(2'h2)) div_rem_7_3_4 (.F(fan_div_rem_7_h3), .I0(fan_div_rem_7_h2));
    wire fan_div_rem_6_h;
    LUT1 #(.INIT(2'h2)) div_rem_6_0_3 (.F(fan_div_rem_6_h), .I0(div_rem[6]));
    wire fan_div_rem_6_h1;
    LUT1 #(.INIT(2'h2)) div_rem_6_1_3 (.F(fan_div_rem_6_h1), .I0(fan_div_rem_6_h));
    wire fan_div_rem_6_h2;
    LUT1 #(.INIT(2'h2)) div_rem_6_2_3 (.F(fan_div_rem_6_h2), .I0(fan_div_rem_6_h1));
    wire fan_div_rem_5_h;
    LUT1 #(.INIT(2'h2)) div_rem_5_0_3 (.F(fan_div_rem_5_h), .I0(div_rem[5]));
    wire fan_div_rem_5_h1;
    LUT1 #(.INIT(2'h2)) div_rem_5_1_3 (.F(fan_div_rem_5_h1), .I0(fan_div_rem_5_h));
    wire fan_div_rem_5_h2;
    LUT1 #(.INIT(2'h2)) div_rem_5_2_3 (.F(fan_div_rem_5_h2), .I0(fan_div_rem_5_h1));
    wire fan_div_rem_4_h;
    LUT1 #(.INIT(2'h2)) div_rem_4_0_3 (.F(fan_div_rem_4_h), .I0(div_rem[4]));
    wire fan_div_rem_4_h1;
    LUT1 #(.INIT(2'h2)) div_rem_4_1_3 (.F(fan_div_rem_4_h1), .I0(fan_div_rem_4_h));
    wire fan_div_rem_4_h2;
    LUT1 #(.INIT(2'h2)) div_rem_4_2_3 (.F(fan_div_rem_4_h2), .I0(fan_div_rem_4_h1));
    wire fan_div_rem_3_h;
    LUT1 #(.INIT(2'h2)) div_rem_3_0_3 (.F(fan_div_rem_3_h), .I0(div_rem[3]));
    wire fan_div_rem_3_h1;
    LUT1 #(.INIT(2'h2)) div_rem_3_1_3 (.F(fan_div_rem_3_h1), .I0(fan_div_rem_3_h));
    wire fan_div_rem_3_h2;
    LUT1 #(.INIT(2'h2)) div_rem_3_2_3 (.F(fan_div_rem_3_h2), .I0(fan_div_rem_3_h1));
    wire fan_div_rem_2_h;
    LUT1 #(.INIT(2'h2)) div_rem_2_0_3 (.F(fan_div_rem_2_h), .I0(div_rem[2]));
    wire fan_div_rem_2_h1;
    LUT1 #(.INIT(2'h2)) div_rem_2_1_3 (.F(fan_div_rem_2_h1), .I0(fan_div_rem_2_h));
    wire fan_div_rem_2_h2;
    LUT1 #(.INIT(2'h2)) div_rem_2_2_3 (.F(fan_div_rem_2_h2), .I0(fan_div_rem_2_h1));
    wire fan_div_rem_1_h;
    LUT1 #(.INIT(2'h2)) div_rem_1_0_3 (.F(fan_div_rem_1_h), .I0(div_rem[1]));
    wire fan_div_rem_1_h1;
    LUT1 #(.INIT(2'h2)) div_rem_1_1_3 (.F(fan_div_rem_1_h1), .I0(fan_div_rem_1_h));
    wire fan_div_rem_1_h2;
    LUT1 #(.INIT(2'h2)) div_rem_1_2_3 (.F(fan_div_rem_1_h2), .I0(fan_div_rem_1_h1));
    wire fan_div_rem_0_h;
    LUT1 #(.INIT(2'h2)) div_rem_0_0_3 (.F(fan_div_rem_0_h), .I0(div_rem[0]));
    wire fan_div_rem_0_h1;
    LUT1 #(.INIT(2'h2)) div_rem_0_1_3 (.F(fan_div_rem_0_h1), .I0(fan_div_rem_0_h));
    wire fan_div_rem_0_h2;
    LUT1 #(.INIT(2'h2)) div_rem_0_2_3 (.F(fan_div_rem_0_h2), .I0(fan_div_rem_0_h1));
    wire fan_div_num_23_h;
    LUT1 #(.INIT(2'h2)) div_num_23_0_3 (.F(fan_div_num_23_h), .I0(div_num[23]));
    wire fan_div_num_23_h1;
    LUT1 #(.INIT(2'h2)) div_num_23_1_3 (.F(fan_div_num_23_h1), .I0(fan_div_num_23_h));
    wire fan_div_num_23_h2;
    LUT1 #(.INIT(2'h2)) div_num_23_2_3 (.F(fan_div_num_23_h2), .I0(fan_div_num_23_h1));
    wire fan_div_num_22_h;
    LUT1 #(.INIT(2'h2)) div_num_22_0_3 (.F(fan_div_num_22_h), .I0(div_num[22]));
    wire fan_div_num_22_h1;
    LUT1 #(.INIT(2'h2)) div_num_22_1_3 (.F(fan_div_num_22_h1), .I0(fan_div_num_22_h));
    wire fan_div_num_22_h2;
    LUT1 #(.INIT(2'h2)) div_num_22_2_3 (.F(fan_div_num_22_h2), .I0(fan_div_num_22_h1));
    wire fan_div_num_21_h;
    LUT1 #(.INIT(2'h2)) div_num_21_0_3 (.F(fan_div_num_21_h), .I0(div_num[21]));
    wire fan_div_num_21_h1;
    LUT1 #(.INIT(2'h2)) div_num_21_1_3 (.F(fan_div_num_21_h1), .I0(fan_div_num_21_h));
    wire fan_div_num_21_h2;
    LUT1 #(.INIT(2'h2)) div_num_21_2_3 (.F(fan_div_num_21_h2), .I0(fan_div_num_21_h1));
    wire fan_div_num_20_h;
    LUT1 #(.INIT(2'h2)) div_num_20_0_3 (.F(fan_div_num_20_h), .I0(div_num[20]));
    wire fan_div_num_20_h1;
    LUT1 #(.INIT(2'h2)) div_num_20_1_3 (.F(fan_div_num_20_h1), .I0(fan_div_num_20_h));
    wire fan_div_num_20_h2;
    LUT1 #(.INIT(2'h2)) div_num_20_2_3 (.F(fan_div_num_20_h2), .I0(fan_div_num_20_h1));
    wire fan_div_num_19_h;
    LUT1 #(.INIT(2'h2)) div_num_19_0_3 (.F(fan_div_num_19_h), .I0(div_num[19]));
    wire fan_div_num_19_h1;
    LUT1 #(.INIT(2'h2)) div_num_19_1_3 (.F(fan_div_num_19_h1), .I0(fan_div_num_19_h));
    wire fan_div_num_19_h2;
    LUT1 #(.INIT(2'h2)) div_num_19_2_3 (.F(fan_div_num_19_h2), .I0(fan_div_num_19_h1));
    wire fan_div_num_18_h;
    LUT1 #(.INIT(2'h2)) div_num_18_0_3 (.F(fan_div_num_18_h), .I0(div_num[18]));
    wire fan_div_num_18_h1;
    LUT1 #(.INIT(2'h2)) div_num_18_1_3 (.F(fan_div_num_18_h1), .I0(fan_div_num_18_h));
    wire fan_div_num_18_h2;
    LUT1 #(.INIT(2'h2)) div_num_18_2_3 (.F(fan_div_num_18_h2), .I0(fan_div_num_18_h1));
    wire fan_div_num_17_h;
    LUT1 #(.INIT(2'h2)) div_num_17_0_3 (.F(fan_div_num_17_h), .I0(div_num[17]));
    wire fan_div_num_17_h1;
    LUT1 #(.INIT(2'h2)) div_num_17_1_3 (.F(fan_div_num_17_h1), .I0(fan_div_num_17_h));
    wire fan_div_num_17_h2;
    LUT1 #(.INIT(2'h2)) div_num_17_2_3 (.F(fan_div_num_17_h2), .I0(fan_div_num_17_h1));
    wire fan_div_num_16_h;
    LUT1 #(.INIT(2'h2)) div_num_16_0_3 (.F(fan_div_num_16_h), .I0(div_num[16]));
    wire fan_div_num_16_h1;
    LUT1 #(.INIT(2'h2)) div_num_16_1_3 (.F(fan_div_num_16_h1), .I0(fan_div_num_16_h));
    wire fan_div_num_16_h2;
    LUT1 #(.INIT(2'h2)) div_num_16_2_3 (.F(fan_div_num_16_h2), .I0(fan_div_num_16_h1));
    wire fan_div_num_15_h;
    LUT1 #(.INIT(2'h2)) div_num_15_0_3 (.F(fan_div_num_15_h), .I0(div_num[15]));
    wire fan_div_num_15_h1;
    LUT1 #(.INIT(2'h2)) div_num_15_1_3 (.F(fan_div_num_15_h1), .I0(fan_div_num_15_h));
    wire fan_div_num_15_h2;
    LUT1 #(.INIT(2'h2)) div_num_15_2_3 (.F(fan_div_num_15_h2), .I0(fan_div_num_15_h1));
    wire fan_div_num_14_h;
    LUT1 #(.INIT(2'h2)) div_num_14_0_3 (.F(fan_div_num_14_h), .I0(div_num[14]));
    wire fan_div_num_14_h1;
    LUT1 #(.INIT(2'h2)) div_num_14_1_3 (.F(fan_div_num_14_h1), .I0(fan_div_num_14_h));
    wire fan_div_num_14_h2;
    LUT1 #(.INIT(2'h2)) div_num_14_2_3 (.F(fan_div_num_14_h2), .I0(fan_div_num_14_h1));
    wire fan_div_num_13_h;
    LUT1 #(.INIT(2'h2)) div_num_13_0_3 (.F(fan_div_num_13_h), .I0(div_num[13]));
    wire fan_div_num_13_h1;
    LUT1 #(.INIT(2'h2)) div_num_13_1_3 (.F(fan_div_num_13_h1), .I0(fan_div_num_13_h));
    wire fan_div_num_13_h2;
    LUT1 #(.INIT(2'h2)) div_num_13_2_3 (.F(fan_div_num_13_h2), .I0(fan_div_num_13_h1));
    wire fan_div_num_12_h;
    LUT1 #(.INIT(2'h2)) div_num_12_0_3 (.F(fan_div_num_12_h), .I0(div_num[12]));
    wire fan_div_num_12_h1;
    LUT1 #(.INIT(2'h2)) div_num_12_1_3 (.F(fan_div_num_12_h1), .I0(fan_div_num_12_h));
    wire fan_div_num_12_h2;
    LUT1 #(.INIT(2'h2)) div_num_12_2_3 (.F(fan_div_num_12_h2), .I0(fan_div_num_12_h1));
    wire fan_div_num_11_h;
    LUT1 #(.INIT(2'h2)) div_num_11_1_3 (.F(fan_div_num_11_h), .I0(div_num_11_h));
    wire fan_div_num_11_h2;
    LUT1 #(.INIT(2'h2)) div_num_11_2_3 (.F(fan_div_num_11_h2), .I0(fan_div_num_11_h));
    wire fan_div_num_10_h;
    LUT1 #(.INIT(2'h2)) div_num_10_0_3 (.F(fan_div_num_10_h), .I0(div_num[10]));
    wire fan_div_num_10_h1;
    LUT1 #(.INIT(2'h2)) div_num_10_1_3 (.F(fan_div_num_10_h1), .I0(fan_div_num_10_h));
    wire fan_div_num_10_h2;
    LUT1 #(.INIT(2'h2)) div_num_10_2_3 (.F(fan_div_num_10_h2), .I0(fan_div_num_10_h1));
    wire fan_div_num_9_h;
    LUT1 #(.INIT(2'h2)) div_num_9_0_3 (.F(fan_div_num_9_h), .I0(div_num[9]));
    wire fan_div_num_9_h1;
    LUT1 #(.INIT(2'h2)) div_num_9_1_3 (.F(fan_div_num_9_h1), .I0(fan_div_num_9_h));
    wire fan_div_num_9_h2;
    LUT1 #(.INIT(2'h2)) div_num_9_2_3 (.F(fan_div_num_9_h2), .I0(fan_div_num_9_h1));
    wire fan_div_num_8_h;
    LUT1 #(.INIT(2'h2)) div_num_8_0_3 (.F(fan_div_num_8_h), .I0(div_num[8]));
    wire fan_div_num_8_h1;
    LUT1 #(.INIT(2'h2)) div_num_8_1_3 (.F(fan_div_num_8_h1), .I0(fan_div_num_8_h));
    wire fan_div_num_8_h2;
    LUT1 #(.INIT(2'h2)) div_num_8_2_3 (.F(fan_div_num_8_h2), .I0(fan_div_num_8_h1));
    wire fan_div_num_7_h;
    LUT1 #(.INIT(2'h2)) div_num_7_0_3 (.F(fan_div_num_7_h), .I0(div_num[7]));
    wire fan_div_num_7_h1;
    LUT1 #(.INIT(2'h2)) div_num_7_1_3 (.F(fan_div_num_7_h1), .I0(fan_div_num_7_h));
    wire fan_div_num_7_h2;
    LUT1 #(.INIT(2'h2)) div_num_7_2_3 (.F(fan_div_num_7_h2), .I0(fan_div_num_7_h1));
    wire fan_div_num_6_h;
    LUT1 #(.INIT(2'h2)) div_num_6_0_3 (.F(fan_div_num_6_h), .I0(div_num[6]));
    wire fan_div_num_6_h1;
    LUT1 #(.INIT(2'h2)) div_num_6_1_3 (.F(fan_div_num_6_h1), .I0(fan_div_num_6_h));
    wire fan_div_num_6_h2;
    LUT1 #(.INIT(2'h2)) div_num_6_2_3 (.F(fan_div_num_6_h2), .I0(fan_div_num_6_h1));
    wire fan_div_num_5_h;
    LUT1 #(.INIT(2'h2)) div_num_5_0_3 (.F(fan_div_num_5_h), .I0(div_num[5]));
    wire fan_div_num_5_h1;
    LUT1 #(.INIT(2'h2)) div_num_5_1_3 (.F(fan_div_num_5_h1), .I0(fan_div_num_5_h));
    wire fan_div_num_5_h2;
    LUT1 #(.INIT(2'h2)) div_num_5_2_3 (.F(fan_div_num_5_h2), .I0(fan_div_num_5_h1));
    wire fan_div_num_4_h;
    LUT1 #(.INIT(2'h2)) div_num_4_0_3 (.F(fan_div_num_4_h), .I0(div_num[4]));
    wire fan_div_num_4_h1;
    LUT1 #(.INIT(2'h2)) div_num_4_1_3 (.F(fan_div_num_4_h1), .I0(fan_div_num_4_h));
    wire fan_div_num_4_h2;
    LUT1 #(.INIT(2'h2)) div_num_4_2_3 (.F(fan_div_num_4_h2), .I0(fan_div_num_4_h1));
    wire fan_div_num_3_h;
    LUT1 #(.INIT(2'h2)) div_num_3_0_3 (.F(fan_div_num_3_h), .I0(div_num[3]));
    wire fan_div_num_3_h1;
    LUT1 #(.INIT(2'h2)) div_num_3_1_3 (.F(fan_div_num_3_h1), .I0(fan_div_num_3_h));
    wire fan_div_num_3_h2;
    LUT1 #(.INIT(2'h2)) div_num_3_2_3 (.F(fan_div_num_3_h2), .I0(fan_div_num_3_h1));
    wire fan_div_num_2_h;
    LUT1 #(.INIT(2'h2)) div_num_2_0_3 (.F(fan_div_num_2_h), .I0(div_num[2]));
    wire fan_div_num_2_h1;
    LUT1 #(.INIT(2'h2)) div_num_2_1_3 (.F(fan_div_num_2_h1), .I0(fan_div_num_2_h));
    wire fan_div_num_2_h2;
    LUT1 #(.INIT(2'h2)) div_num_2_2_3 (.F(fan_div_num_2_h2), .I0(fan_div_num_2_h1));
    wire fan_div_num_1_h;
    LUT1 #(.INIT(2'h2)) div_num_1_0_3 (.F(fan_div_num_1_h), .I0(div_num[1]));
    wire fan_div_num_1_h1;
    LUT1 #(.INIT(2'h2)) div_num_1_1_3 (.F(fan_div_num_1_h1), .I0(fan_div_num_1_h));
    wire fan_div_num_1_h2;
    LUT1 #(.INIT(2'h2)) div_num_1_2_3 (.F(fan_div_num_1_h2), .I0(fan_div_num_1_h1));
    wire fan_div_num_0_h;
    LUT1 #(.INIT(2'h2)) div_num_0_0_3 (.F(fan_div_num_0_h), .I0(div_num[0]));
    wire fan_div_num_0_h1;
    LUT1 #(.INIT(2'h2)) div_num_0_1_3 (.F(fan_div_num_0_h1), .I0(fan_div_num_0_h));
    wire fan_div_num_0_h2;
    LUT1 #(.INIT(2'h2)) div_num_0_2_3 (.F(fan_div_num_0_h2), .I0(fan_div_num_0_h1));
    wire fan_tach_cnt_15_h;
    LUT1 #(.INIT(2'h2)) tach_cnt_15_0_3 (.F(fan_tach_cnt_15_h), .I0(tach_cnt[15]));
    wire fan_tach_cnt_15_h1;
    LUT1 #(.INIT(2'h2)) tach_cnt_15_1_3 (.F(fan_tach_cnt_15_h1), .I0(fan_tach_cnt_15_h));
    wire fan_tach_cnt_15_h2;
    LUT1 #(.INIT(2'h2)) tach_cnt_15_2_3 (.F(fan_tach_cnt_15_h2), .I0(fan_tach_cnt_15_h1));
    wire fan_tach_cnt_14_h;
    LUT1 #(.INIT(2'h2)) tach_cnt_14_1_3 (.F(fan_tach_cnt_14_h), .I0(tach_cnt_14_h));
    wire fan_tach_cnt_14_h2;
    LUT1 #(.INIT(2'h2)) tach_cnt_14_2_3 (.F(fan_tach_cnt_14_h2), .I0(fan_tach_cnt_14_h));
    wire fan_tach_cnt_13_h;
    LUT1 #(.INIT(2'h2)) tach_cnt_13_1_3 (.F(fan_tach_cnt_13_h), .I0(tach_cnt_13_h));
    wire fan_tach_cnt_13_h2;
    LUT1 #(.INIT(2'h2)) tach_cnt_13_2_3 (.F(fan_tach_cnt_13_h2), .I0(fan_tach_cnt_13_h));
    wire fan_tach_cnt_12_h;
    LUT1 #(.INIT(2'h2)) tach_cnt_12_0_3 (.F(fan_tach_cnt_12_h), .I0(tach_cnt[12]));
    wire fan_tach_cnt_12_h1;
    LUT1 #(.INIT(2'h2)) tach_cnt_12_1_3 (.F(fan_tach_cnt_12_h1), .I0(fan_tach_cnt_12_h));
    wire fan_tach_cnt_12_h2;
    LUT1 #(.INIT(2'h2)) tach_cnt_12_2_3 (.F(fan_tach_cnt_12_h2), .I0(fan_tach_cnt_12_h1));
    wire fan_tach_cnt_11_h;
    LUT1 #(.INIT(2'h2)) tach_cnt_11_0_3 (.F(fan_tach_cnt_11_h), .I0(tach_cnt[11]));
    wire fan_tach_cnt_11_h1;
    LUT1 #(.INIT(2'h2)) tach_cnt_11_1_3 (.F(fan_tach_cnt_11_h1), .I0(fan_tach_cnt_11_h));
    wire fan_tach_cnt_11_h2;
    LUT1 #(.INIT(2'h2)) tach_cnt_11_2_3 (.F(fan_tach_cnt_11_h2), .I0(fan_tach_cnt_11_h1));
    wire fan_tach_cnt_10_h;
    LUT1 #(.INIT(2'h2)) tach_cnt_10_0_3 (.F(fan_tach_cnt_10_h), .I0(tach_cnt[10]));
    wire fan_tach_cnt_10_h1;
    LUT1 #(.INIT(2'h2)) tach_cnt_10_1_3 (.F(fan_tach_cnt_10_h1), .I0(fan_tach_cnt_10_h));
    wire fan_tach_cnt_10_h2;
    LUT1 #(.INIT(2'h2)) tach_cnt_10_2_3 (.F(fan_tach_cnt_10_h2), .I0(fan_tach_cnt_10_h1));
    wire fan_tach_cnt_9_h;
    LUT1 #(.INIT(2'h2)) tach_cnt_9_0_3 (.F(fan_tach_cnt_9_h), .I0(tach_cnt[9]));
    wire fan_tach_cnt_9_h1;
    LUT1 #(.INIT(2'h2)) tach_cnt_9_1_3 (.F(fan_tach_cnt_9_h1), .I0(fan_tach_cnt_9_h));
    wire fan_tach_cnt_9_h2;
    LUT1 #(.INIT(2'h2)) tach_cnt_9_2_3 (.F(fan_tach_cnt_9_h2), .I0(fan_tach_cnt_9_h1));
    wire fan_tach_cnt_8_h;
    LUT1 #(.INIT(2'h2)) tach_cnt_8_1_3 (.F(fan_tach_cnt_8_h), .I0(tach_cnt_8_h));
    wire fan_tach_cnt_8_h2;
    LUT1 #(.INIT(2'h2)) tach_cnt_8_2_3 (.F(fan_tach_cnt_8_h2), .I0(fan_tach_cnt_8_h));
    wire fan_tach_cnt_7_h;
    LUT1 #(.INIT(2'h2)) tach_cnt_7_0_3 (.F(fan_tach_cnt_7_h), .I0(tach_cnt[7]));
    wire fan_tach_cnt_7_h1;
    LUT1 #(.INIT(2'h2)) tach_cnt_7_1_3 (.F(fan_tach_cnt_7_h1), .I0(fan_tach_cnt_7_h));
    wire fan_tach_cnt_7_h2;
    LUT1 #(.INIT(2'h2)) tach_cnt_7_2_3 (.F(fan_tach_cnt_7_h2), .I0(fan_tach_cnt_7_h1));
    wire fan_tach_cnt_6_h;
    LUT1 #(.INIT(2'h2)) tach_cnt_6_0_3 (.F(fan_tach_cnt_6_h), .I0(tach_cnt[6]));
    wire fan_tach_cnt_6_h1;
    LUT1 #(.INIT(2'h2)) tach_cnt_6_1_3 (.F(fan_tach_cnt_6_h1), .I0(fan_tach_cnt_6_h));
    wire fan_tach_cnt_6_h2;
    LUT1 #(.INIT(2'h2)) tach_cnt_6_2_3 (.F(fan_tach_cnt_6_h2), .I0(fan_tach_cnt_6_h1));
    wire fan_tach_cnt_5_h;
    LUT1 #(.INIT(2'h2)) tach_cnt_5_0_3 (.F(fan_tach_cnt_5_h), .I0(tach_cnt[5]));
    wire fan_tach_cnt_5_h1;
    LUT1 #(.INIT(2'h2)) tach_cnt_5_1_3 (.F(fan_tach_cnt_5_h1), .I0(fan_tach_cnt_5_h));
    wire fan_tach_cnt_5_h2;
    LUT1 #(.INIT(2'h2)) tach_cnt_5_2_3 (.F(fan_tach_cnt_5_h2), .I0(fan_tach_cnt_5_h1));
    wire fan_tach_cnt_4_h;
    LUT1 #(.INIT(2'h2)) tach_cnt_4_0_3 (.F(fan_tach_cnt_4_h), .I0(tach_cnt[4]));
    wire fan_tach_cnt_4_h1;
    LUT1 #(.INIT(2'h2)) tach_cnt_4_1_3 (.F(fan_tach_cnt_4_h1), .I0(fan_tach_cnt_4_h));
    wire fan_tach_cnt_4_h2;
    LUT1 #(.INIT(2'h2)) tach_cnt_4_2_3 (.F(fan_tach_cnt_4_h2), .I0(fan_tach_cnt_4_h1));
    wire fan_tach_cnt_3_h;
    LUT1 #(.INIT(2'h2)) tach_cnt_3_1_3 (.F(fan_tach_cnt_3_h), .I0(tach_cnt_3_h));
    wire fan_tach_cnt_3_h2;
    LUT1 #(.INIT(2'h2)) tach_cnt_3_2_3 (.F(fan_tach_cnt_3_h2), .I0(fan_tach_cnt_3_h));
    wire fan_tach_cnt_2_h;
    LUT1 #(.INIT(2'h2)) tach_cnt_2_0_3 (.F(fan_tach_cnt_2_h), .I0(tach_cnt[2]));
    wire fan_tach_cnt_2_h1;
    LUT1 #(.INIT(2'h2)) tach_cnt_2_1_3 (.F(fan_tach_cnt_2_h1), .I0(fan_tach_cnt_2_h));
    wire fan_tach_cnt_2_h2;
    LUT1 #(.INIT(2'h2)) tach_cnt_2_2_3 (.F(fan_tach_cnt_2_h2), .I0(fan_tach_cnt_2_h1));
    wire fan_tach_cnt_1_h;
    LUT1 #(.INIT(2'h2)) tach_cnt_1_0_3 (.F(fan_tach_cnt_1_h), .I0(tach_cnt[1]));
    wire fan_tach_cnt_1_h1;
    LUT1 #(.INIT(2'h2)) tach_cnt_1_1_3 (.F(fan_tach_cnt_1_h1), .I0(fan_tach_cnt_1_h));
    wire fan_tach_cnt_1_h2;
    LUT1 #(.INIT(2'h2)) tach_cnt_1_2_3 (.F(fan_tach_cnt_1_h2), .I0(fan_tach_cnt_1_h1));
    wire fan_tach_cnt_0_h;
    LUT1 #(.INIT(2'h2)) tach_cnt_0_0_3 (.F(fan_tach_cnt_0_h), .I0(tach_cnt[0]));
    wire fan_tach_cnt_0_h1;
    LUT1 #(.INIT(2'h2)) tach_cnt_0_1_3 (.F(fan_tach_cnt_0_h1), .I0(fan_tach_cnt_0_h));
    wire fan_tach_cnt_0_h2;
    LUT1 #(.INIT(2'h2)) tach_cnt_0_2_3 (.F(fan_tach_cnt_0_h2), .I0(fan_tach_cnt_0_h1));
    wire fan_tick_cnt_15_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_15_0_3 (.F(fan_tick_cnt_15_h), .I0(tick_cnt[15]));
    wire fan_tick_cnt_15_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_15_1_3 (.F(fan_tick_cnt_15_h1), .I0(fan_tick_cnt_15_h));
    wire fan_tick_cnt_15_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_15_2_3 (.F(fan_tick_cnt_15_h2), .I0(fan_tick_cnt_15_h1));
    wire fan_tick_cnt_14_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_14_0_3 (.F(fan_tick_cnt_14_h), .I0(tick_cnt[14]));
    wire fan_tick_cnt_14_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_14_1_3 (.F(fan_tick_cnt_14_h1), .I0(fan_tick_cnt_14_h));
    wire fan_tick_cnt_14_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_14_2_3 (.F(fan_tick_cnt_14_h2), .I0(fan_tick_cnt_14_h1));
    wire fan_tick_cnt_13_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_13_0_3 (.F(fan_tick_cnt_13_h), .I0(tick_cnt[13]));
    wire fan_tick_cnt_13_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_13_1_3 (.F(fan_tick_cnt_13_h1), .I0(fan_tick_cnt_13_h));
    wire fan_tick_cnt_13_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_13_2_3 (.F(fan_tick_cnt_13_h2), .I0(fan_tick_cnt_13_h1));
    wire fan_tick_cnt_12_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_12_0_3 (.F(fan_tick_cnt_12_h), .I0(tick_cnt[12]));
    wire fan_tick_cnt_12_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_12_1_3 (.F(fan_tick_cnt_12_h1), .I0(fan_tick_cnt_12_h));
    wire fan_tick_cnt_12_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_12_2_3 (.F(fan_tick_cnt_12_h2), .I0(fan_tick_cnt_12_h1));
    wire fan_tick_cnt_11_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_11_0_3 (.F(fan_tick_cnt_11_h), .I0(tick_cnt[11]));
    wire fan_tick_cnt_11_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_11_1_3 (.F(fan_tick_cnt_11_h1), .I0(fan_tick_cnt_11_h));
    wire fan_tick_cnt_11_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_11_2_3 (.F(fan_tick_cnt_11_h2), .I0(fan_tick_cnt_11_h1));
    wire fan_tick_cnt_10_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_10_0_3 (.F(fan_tick_cnt_10_h), .I0(tick_cnt[10]));
    wire fan_tick_cnt_10_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_10_1_3 (.F(fan_tick_cnt_10_h1), .I0(fan_tick_cnt_10_h));
    wire fan_tick_cnt_10_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_10_2_3 (.F(fan_tick_cnt_10_h2), .I0(fan_tick_cnt_10_h1));
    wire fan_tick_cnt_9_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_9_0_3 (.F(fan_tick_cnt_9_h), .I0(tick_cnt[9]));
    wire fan_tick_cnt_9_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_9_1_3 (.F(fan_tick_cnt_9_h1), .I0(fan_tick_cnt_9_h));
    wire fan_tick_cnt_9_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_9_2_3 (.F(fan_tick_cnt_9_h2), .I0(fan_tick_cnt_9_h1));
    wire fan_tick_cnt_8_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_8_0_3 (.F(fan_tick_cnt_8_h), .I0(tick_cnt[8]));
    wire fan_tick_cnt_8_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_8_1_3 (.F(fan_tick_cnt_8_h1), .I0(fan_tick_cnt_8_h));
    wire fan_tick_cnt_8_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_8_2_3 (.F(fan_tick_cnt_8_h2), .I0(fan_tick_cnt_8_h1));
    wire fan_tick_cnt_7_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_7_0_3 (.F(fan_tick_cnt_7_h), .I0(tick_cnt[7]));
    wire fan_tick_cnt_7_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_7_1_3 (.F(fan_tick_cnt_7_h1), .I0(fan_tick_cnt_7_h));
    wire fan_tick_cnt_7_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_7_2_3 (.F(fan_tick_cnt_7_h2), .I0(fan_tick_cnt_7_h1));
    wire fan_tick_cnt_6_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_6_0_3 (.F(fan_tick_cnt_6_h), .I0(tick_cnt[6]));
    wire fan_tick_cnt_6_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_6_1_3 (.F(fan_tick_cnt_6_h1), .I0(fan_tick_cnt_6_h));
    wire fan_tick_cnt_6_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_6_2_3 (.F(fan_tick_cnt_6_h2), .I0(fan_tick_cnt_6_h1));
    wire fan_tick_cnt_5_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_5_0_3 (.F(fan_tick_cnt_5_h), .I0(tick_cnt[5]));
    wire fan_tick_cnt_5_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_5_1_3 (.F(fan_tick_cnt_5_h1), .I0(fan_tick_cnt_5_h));
    wire fan_tick_cnt_5_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_5_2_3 (.F(fan_tick_cnt_5_h2), .I0(fan_tick_cnt_5_h1));
    wire fan_tick_cnt_4_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_4_0_3 (.F(fan_tick_cnt_4_h), .I0(tick_cnt[4]));
    wire fan_tick_cnt_4_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_4_1_3 (.F(fan_tick_cnt_4_h1), .I0(fan_tick_cnt_4_h));
    wire fan_tick_cnt_4_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_4_2_3 (.F(fan_tick_cnt_4_h2), .I0(fan_tick_cnt_4_h1));
    wire fan_tick_cnt_3_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_3_0_3 (.F(fan_tick_cnt_3_h), .I0(tick_cnt[3]));
    wire fan_tick_cnt_3_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_3_1_3 (.F(fan_tick_cnt_3_h1), .I0(fan_tick_cnt_3_h));
    wire fan_tick_cnt_3_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_3_2_3 (.F(fan_tick_cnt_3_h2), .I0(fan_tick_cnt_3_h1));
    wire fan_tick_cnt_2_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_2_0_3 (.F(fan_tick_cnt_2_h), .I0(tick_cnt[2]));
    wire fan_tick_cnt_2_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_2_1_3 (.F(fan_tick_cnt_2_h1), .I0(fan_tick_cnt_2_h));
    wire fan_tick_cnt_2_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_2_2_3 (.F(fan_tick_cnt_2_h2), .I0(fan_tick_cnt_2_h1));
    wire fan_tick_cnt_1_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_1_0_3 (.F(fan_tick_cnt_1_h), .I0(tick_cnt[1]));
    wire fan_tick_cnt_1_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_1_1_3 (.F(fan_tick_cnt_1_h1), .I0(fan_tick_cnt_1_h));
    wire fan_tick_cnt_1_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_1_2_3 (.F(fan_tick_cnt_1_h2), .I0(fan_tick_cnt_1_h1));
    wire fan_tick_cnt_0_h;
    LUT1 #(.INIT(2'h2)) tick_cnt_0_0_3 (.F(fan_tick_cnt_0_h), .I0(tick_cnt[0]));
    wire fan_tick_cnt_0_h1;
    LUT1 #(.INIT(2'h2)) tick_cnt_0_1_3 (.F(fan_tick_cnt_0_h1), .I0(fan_tick_cnt_0_h));
    wire fan_tick_cnt_0_h2;
    LUT1 #(.INIT(2'h2)) tick_cnt_0_2_3 (.F(fan_tick_cnt_0_h2), .I0(fan_tick_cnt_0_h1));
    wire fan_tach_ff_3_h;
    LUT1 #(.INIT(2'h2)) tach_ff_3_2_4 (.F(fan_tach_ff_3_h), .I0(tach_ff3_d));
    wire fan_tach_ff_3_h3;
    LUT1 #(.INIT(2'h2)) tach_ff_3_3_4 (.F(fan_tach_ff_3_h3), .I0(fan_tach_ff_3_h));
    wire fan_tach_ff_2_h;
    LUT1 #(.INIT(2'h2)) tach_ff_2_2_5 (.F(fan_tach_ff_2_h), .I0(tach_ff2_d));
    wire fan_tach_ff_2_h3;
    LUT1 #(.INIT(2'h2)) tach_ff_2_3_5 (.F(fan_tach_ff_2_h3), .I0(fan_tach_ff_2_h));
    wire fan_tach_ff_2_h4;
    LUT1 #(.INIT(2'h2)) tach_ff_2_4_5 (.F(fan_tach_ff_2_h4), .I0(fan_tach_ff_2_h3));
    wire fan_tach_ff_1_h;
    LUT1 #(.INIT(2'h2)) tach_ff_1_2_3 (.F(fan_tach_ff_1_h), .I0(tach_ff1_d));
    wire fan_tach_ff_0_h;
    LUT1 #(.INIT(2'h2)) tach_ff_0_1_7 (.F(fan_tach_ff_0_h), .I0(tach_ff0_h));
    wire fan_tach_ff_0_h2;
    LUT1 #(.INIT(2'h2)) tach_ff_0_2_7 (.F(fan_tach_ff_0_h2), .I0(fan_tach_ff_0_h));
    wire fan_tach_ff_0_h3;
    LUT1 #(.INIT(2'h2)) tach_ff_0_3_7 (.F(fan_tach_ff_0_h3), .I0(fan_tach_ff_0_h2));
    wire fan_tach_ff_0_h4;
    LUT1 #(.INIT(2'h2)) tach_ff_0_4_7 (.F(fan_tach_ff_0_h4), .I0(fan_tach_ff_0_h3));
    wire fan_tach_ff_0_h5;
    LUT1 #(.INIT(2'h2)) tach_ff_0_5_7 (.F(fan_tach_ff_0_h5), .I0(fan_tach_ff_0_h4));
    wire fan_tach_ff_0_h6;
    LUT1 #(.INIT(2'h2)) tach_ff_0_6_7 (.F(fan_tach_ff_0_h6), .I0(fan_tach_ff_0_h5));
    reg [15:0] tach_cnt;
    reg [15:0] no_edge_cnt;
    reg [15:0] tach_latched;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tach_cnt     <= 16'd0;
            no_edge_cnt  <= 16'd0;
            tach_latched <= 16'hFFFF;
        end else begin
            if (tach_edge) begin
                tach_latched <= {tach_scale_w[15:12], tach_scale_h[11:1], tach_scale_w[0]};
                tach_cnt     <= 16'd0;
                no_edge_cnt  <= 16'd0;
            end else if (tick) begin
                if (tach_cnt_h != 16'hFFFF)
                    tach_cnt <= tach_cnt_h + 16'd1;
                if ({fan_no_edge_cnt_15_h2,fan_no_edge_cnt_14_h2,fan_no_edge_cnt_13_h2,fan_no_edge_cnt_12_h2,fan_no_edge_cnt_11_h2,fan_no_edge_cnt_10_h2,fan_no_edge_cnt_9_h2,fan_no_edge_cnt_8_h2,fan_no_edge_cnt_7_h2,fan_no_edge_cnt_6_h2,fan_no_edge_cnt_5_h2,fan_no_edge_cnt_4_h2,fan_no_edge_cnt_3_h2,fan_no_edge_cnt_2_h2,fan_no_edge_cnt_1_h2,fan_no_edge_cnt_0_h2} != 16'hFFFF)
                    no_edge_cnt <= {fan_no_edge_cnt_15_h2,fan_no_edge_cnt_14_h2,fan_no_edge_cnt_13_h2,fan_no_edge_cnt_12_h2,fan_no_edge_cnt_11_h2,fan_no_edge_cnt_10_h2,fan_no_edge_cnt_9_h2,fan_no_edge_cnt_8_h2,fan_no_edge_cnt_7_h2,fan_no_edge_cnt_6_h2,fan_no_edge_cnt_5_h2,fan_no_edge_cnt_4_h2,fan_no_edge_cnt_3_h2,fan_no_edge_cnt_2_h2,fan_no_edge_cnt_1_h2,fan_no_edge_cnt_0_h2} + 16'd1;
            end
        end
    end

    assign tach_count_o = ({fan_no_edge_cnt_15_h2,fan_no_edge_cnt_14_h2,fan_no_edge_cnt_13_h2,fan_no_edge_cnt_12_h2,fan_no_edge_cnt_11_h2,fan_no_edge_cnt_10_h2,fan_no_edge_cnt_9_h2,fan_no_edge_cnt_8_h2,fan_no_edge_cnt_7_h2,fan_no_edge_cnt_6_h2,fan_no_edge_cnt_5_h2,fan_no_edge_cnt_4_h2,fan_no_edge_cnt_3_h2,fan_no_edge_cnt_2_h2,fan_no_edge_cnt_1_h2,fan_no_edge_cnt_0_h2} == 16'hFFFF) ? 16'hFFFF : tach_latched;

endmodule

// ---------------------------------------------------------------------------
// Integration wrapper: existing 0x70/0x71 PCA9548 targets + the 0x2e
// ADT7475 target gated by 0x71 port 0 + the fan controller.  Only the
// low-side requests of the two I2C engines are ORed; neither drives high.
// temp_q_i/temp_valid_i are fed by the single top-level ADC owner.
// ---------------------------------------------------------------------------
module pl_i2c_fan_top #(
    parameter integer GATE_BY_PORT0 = 1,
    parameter [31:0]  TIMEOUT_CYCLES = 32'd250_000,
    parameter integer TACH_TICK_DIV = 111,
    parameter integer PWM_PERIOD    = 512,
    parameter integer TACH_PPR      = 2
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        scl_i,
    input  wire        sda_i,
    output wire        sda_low_o,
    output wire        scl_low_o,
    output wire [2:0]  ext_sel_o,
    output wire [7:0]  ext_ctrl_o,
    output wire [7:0]  pl_port_mask_o,
    input  wire signed [9:0] temp_q_i,
    input  wire        temp_valid_i,
    input  wire        tach_i,
    output wire        fan_pwm_o,
    output wire [7:0]  fan_status_o,
    output wire [7:0]  status1_o,
    output wire [7:0]  status2_o,
    output wire        irq_o
);

    wire        mux_sda_low;
    wire        mux_scl_low;
    wire [7:0]  pl_mask;

    i2c_target_pca9548 #(
        .TIMEOUT_CYCLES(TIMEOUT_CYCLES)
    ) u_pca9548 (
        .clk            (clk),
        .rst_n          (rst_n),
        .scl_i          (scl_i),
        .sda_i          (sda_i),
        .sda_low_o      (mux_sda_low),
        .scl_low_o      (mux_scl_low),
        .ext_sel_o      (ext_sel_o),
        .ext_ctrl_o     (ext_ctrl_o),
        .pl_port_mask_o (pl_mask),
        .irq_o          ()
    );

    wire        adt_sda_low;
    wire        adt_scl_low;
    wire [7:0]  reg_pwm1;
    wire [7:0]  reg_pwm_config1;
    wire [7:0]  reg_pwm_min1;

    // Two-LUT1 identity delay per bit on
    // the ADT shadow pwm_min feed into the fan controller (the
    // sh_pwm_min -> auto_duty_r hold rows).  reg_pwm_min1 has this one
    // consumer; the I2C readback path is untouched.
    wire [7:0] pwm_min_h1;
    LUT1 pmh0a (.F(pwm_min_h1[0]), .I0(reg_pwm_min1[0]));
    defparam pmh0a.INIT = 2'h2;
    LUT1 pmh1a (.F(pwm_min_h1[1]), .I0(reg_pwm_min1[1]));
    defparam pmh1a.INIT = 2'h2;
    LUT1 pmh2a (.F(pwm_min_h1[2]), .I0(reg_pwm_min1[2]));
    defparam pmh2a.INIT = 2'h2;
    LUT1 pmh3a (.F(pwm_min_h1[3]), .I0(reg_pwm_min1[3]));
    defparam pmh3a.INIT = 2'h2;
    LUT1 pmh4a (.F(pwm_min_h1[4]), .I0(reg_pwm_min1[4]));
    defparam pmh4a.INIT = 2'h2;
    LUT1 pmh5a (.F(pwm_min_h1[5]), .I0(reg_pwm_min1[5]));
    defparam pmh5a.INIT = 2'h2;
    LUT1 pmh6a (.F(pwm_min_h1[6]), .I0(reg_pwm_min1[6]));
    defparam pmh6a.INIT = 2'h2;
    LUT1 pmh7a (.F(pwm_min_h1[7]), .I0(reg_pwm_min1[7]));
    defparam pmh7a.INIT = 2'h2;
    wire [7:0] pwm_min_d;
    LUT1 pmh0b (.F(pwm_min_d[0]), .I0(pwm_min_h1[0]));
    defparam pmh0b.INIT = 2'h2;
    LUT1 pmh1b (.F(pwm_min_d[1]), .I0(pwm_min_h1[1]));
    defparam pmh1b.INIT = 2'h2;
    LUT1 pmh2b (.F(pwm_min_d[2]), .I0(pwm_min_h1[2]));
    defparam pmh2b.INIT = 2'h2;
    LUT1 pmh3b (.F(pwm_min_d[3]), .I0(pwm_min_h1[3]));
    defparam pmh3b.INIT = 2'h2;
    LUT1 pmh4b (.F(pwm_min_d[4]), .I0(pwm_min_h1[4]));
    defparam pmh4b.INIT = 2'h2;
    LUT1 pmh5b (.F(pwm_min_d[5]), .I0(pwm_min_h1[5]));
    defparam pmh5b.INIT = 2'h2;
    LUT1 pmh6b (.F(pwm_min_d[6]), .I0(pwm_min_h1[6]));
    defparam pmh6b.INIT = 2'h2;
    LUT1 pmh7b (.F(pwm_min_d[7]), .I0(pwm_min_h1[7]));
    defparam pmh7b.INIT = 2'h2;    wire [7:0]  reg_pwm_max1;
    wire [7:0]  reg_tmin;
    wire [7:0]  reg_therm;
    wire [7:0]  reg_trange;
    wire [7:0]  reg_fan_ctrl;
    wire [9:0]  temp_override;
    wire        temp_override_en;
    wire [7:0]  adt_status1;
    wire [7:0]  adt_status2;
    wire [7:0]  pwm_duty;
    wire [15:0] tach_count;
    wire        fan_pwm_raw;

    wire [9:0] eff_temp  = temp_override_en ? temp_override : temp_q_i;
    wire       eff_valid = temp_override_en ? 1'b1 : temp_valid_i;

    // The ADT target's status byte needs the fan controller's stall/fault
    // flags and the controller needs the committed control registers, so
    // the two blocks are connected through registered/combinational
    // snapshots only; there is no state feedback loop.
    wire [7:0] fan_status;

    i2c_target_adt7475 #(
        .ADDR           (7'h2e),
        .GATE_EN        (GATE_BY_PORT0),
        .TIMEOUT_CYCLES (TIMEOUT_CYCLES)
    ) u_adt7475 (
        .clk                 (clk),
        .rst_n               (rst_n),
        .scl_i               (scl_i),
        .sda_i               (sda_i),
        .sda_low_o           (adt_sda_low),
        .scl_low_o           (adt_scl_low),
        .port_en_i           (pl_mask[0]),
        .temp_q_i            (eff_temp),
        .temp_valid_i        (eff_valid),
        .tach_count_i        (tach_count),
        .pwm_effective_i     (pwm_duty),
        .fan_status_i        (fan_status),
        .reg_pwm1_o          (reg_pwm1),
        .reg_pwm_config1_o   (reg_pwm_config1),
        .reg_pwm_min1_o      (reg_pwm_min1),
        .reg_pwm_max1_o      (reg_pwm_max1),
        .reg_tmin_o          (reg_tmin),
        .reg_therm_o         (reg_therm),
        .reg_trange_o        (reg_trange),
        .reg_fan_ctrl_o      (reg_fan_ctrl),
        .temp_override_o     (temp_override),
        .temp_override_en_o  (temp_override_en),
        .status1_o           (adt_status1),
        .status2_o           (adt_status2)
    );

    adt7475_fan_ctrl #(
        .TACH_TICK_DIV (TACH_TICK_DIV),
        .PWM_PERIOD    (PWM_PERIOD),
        .TACH_PPR      (TACH_PPR)
    ) u_fan_ctrl (
        .clk          (clk),
        .rst_n        (rst_n),
        .temp_q_i     (eff_temp),
        .temp_valid_i (eff_valid),
        .tach_i       (tach_i),
        .pwm_reg_i    (reg_pwm1),
        .pwm_config_i (reg_pwm_config1),
        .pwm_min_i    (pwm_min_d),
        .pwm_max_i    (reg_pwm_max1),
        .tmin_i       (reg_tmin),
        .therm_i      (reg_therm),
        .fan_ctrl_i   (reg_fan_ctrl),
        .pwm_duty_o   (pwm_duty),
        .pwm_pin_o    (fan_pwm_raw),
        .tach_count_o (tach_count),
        .fan_status_o (fan_status)
    );

    // Pad-boundary pipeline (same intent as the target pipeline above): the
    // two targets' low requests are already registered;
    // this stage decouples the OR from the I2C pads.  One 10 MHz cycle
    // (100 ns) is negligible against a 2.5 us 400 kHz I2C bit.
    (* syn_preserve = 1, syn_keep = 1, keep = 1 *) reg sda_low_pipe;
    (* syn_preserve = 1, syn_keep = 1, keep = 1 *) reg scl_low_pipe;
    (* syn_preserve = 1, syn_keep = 1, keep = 1 *) reg fan_pwm_pipe;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sda_low_pipe <= 1'b0;
            scl_low_pipe <= 1'b0;
            fan_pwm_pipe <= 1'b1;   // fail-safe 100% from reset
        end else begin
            sda_low_pipe <= mux_sda_low | adt_sda_low;
            scl_low_pipe <= mux_scl_low | adt_scl_low;
            fan_pwm_pipe <= fan_pwm_raw;
        end
    end

    assign sda_low_o      = sda_low_pipe;
    assign scl_low_o      = scl_low_pipe;
    assign fan_pwm_o      = fan_pwm_pipe;
    assign pl_port_mask_o = pl_mask;
    assign fan_status_o   = fan_status;
    assign status1_o      = adt_status1;
    assign status2_o      = adt_status2;
    assign irq_o          = 1'b0;

endmodule

`default_nettype wire
