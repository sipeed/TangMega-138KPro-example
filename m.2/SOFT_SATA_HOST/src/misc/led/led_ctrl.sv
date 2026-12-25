// led_ctrl: single board-indicator module.
//
// Wraps the two LED functions so top only instantiates one block:
//   sata_usr_led   : 6 board USR_LEDs (rate/link/ready display)
//   sata_ready_done: ready/done pair (V11/W10)
//
// The 6 USR_LEDs on this dock are active-low, so the active-high outputs of
// sata_usr_led are inverted here. The PMOD probe output (heartbeat) and the
// ready/done pins keep their own polarity.
module led_ctrl (
    input  wire       clk,
    input  wire       rst_n,

    // PHY status
    input  wire       phy_pll_lock,
    input  wire       rx_signal_detect,
    input  wire       rx_word_align_link,
    input  wire       rx_cdr_lock,
    input  wire       rx_k_lock,
    input  wire       tx_clk_alive,
    input  wire       rx_clk_alive,

    // Speed negotiation
    input  wire       rate_busy,
    input  wire       rate_done,
    input  wire       rate_error,
    input  wire [1:0] rate_tier,

    // Board clock-chip status
    input  wire       ms5351_program_done,
    input  wire       system_ready,
    input  wire       sys_twi_conflict,

    // Board indicators
    output wire       led_pll_lock,
    output wire       led_cdr_lock,
    output wire       led_signal_detect,
    output wire       led_align_link,
    output wire       led_k_lock,
    output wire       led_ready,
    output wire       led_sys_twi_conflict,
    output wire       led_heartbeat,
    output wire       ready_led,
    output wire       done_led
);

    wire led_pll_lock_h, led_cdr_lock_h, led_signal_detect_h;
    wire led_align_link_h, led_k_lock_h, led_ready_h;

    // sata_usr_led reports "active"; the dock LEDs are wired active-low.
    assign led_pll_lock      = ~led_pll_lock_h;
    assign led_cdr_lock      = ~led_cdr_lock_h;
    assign led_signal_detect = ~led_signal_detect_h;
    assign led_align_link    = ~led_align_link_h;
    assign led_k_lock        = ~led_k_lock_h;
    assign led_ready         = ~led_ready_h;

    sata_usr_led u_usr_led (
        .clk             (clk),
        .rst_n           (rst_n),
        .pll_lock        (phy_pll_lock),
        .signal_detect   (rx_signal_detect),
        .word_align_link (rx_word_align_link),
        .cdr_lock_in     (rx_cdr_lock),
        .k_lock_in       (rx_k_lock),
        .link_ok         (rate_done & ~rate_error),
        .link_busy       (rate_busy),
        .ready_in        (system_ready & tx_clk_alive & rx_clk_alive & ~sys_twi_conflict),
        .sys_twi_conflict(sys_twi_conflict),
        .rate_tier       (rate_tier),
        .led_pll_lock    (led_pll_lock_h),
        .led_cdr_lock    (led_cdr_lock_h),
        .led_signal_detect(led_signal_detect_h),
        .led_align_link  (led_align_link_h),
        .led_k_lock      (led_k_lock_h),
        .led_ready       (led_ready_h),
        .led_sys_twi_conflict(led_sys_twi_conflict),
        .led_heartbeat   (led_heartbeat)
    );

    // Ready/done: sticky activity latch + 3-state done indicator.
    sata_ready_done u_ready_done (
        .clk         (clk),
        .rst_n       (rst_n),
        .alive_event (ms5351_program_done),
        .system_ready(system_ready),
        .ready_led   (ready_led),
        .done_led    (done_led)
    );

endmodule
