// SATA status LEDs: heartbeat + 3-state link indicator + rate display.
//
// Behavior:
//   - heartbeat: slow toggle, signs of life;
//   - ready-style LEDs follow live conditions;
//   - link LED is a 3-state indicator: off = idle/error, blink =
//     fallback in progress, solid on = linked (or word aligned);
//   - blink: slow square wave taken from the heartbeat counter, so the
//     link LED is visually distinct from the breathing DONE indicator
//     (which lives in sata_ready_done).
//
// PHY rate display reuses the cdr_lock/k_lock LEDs once the link is up:
//   {cdr,k} = rate_tier (measured RX tier: 3/2/1/0 -> 11/10/01/00),
//   otherwise they show the raw lock inputs.

module sata_usr_led #(
    parameter integer HEARTBEAT_BIT = 24
) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       pll_lock,
    input  wire       signal_detect,
    input  wire       word_align_link,
    input  wire       cdr_lock_in,
    input  wire       k_lock_in,
    input  wire       link_ok,
    input  wire       link_busy,
    input  wire       ready_in,
    input  wire       sys_twi_conflict,
    input  wire [1:0] rate_tier,
    output wire       led_pll_lock,
    output wire       led_cdr_lock,
    output wire       led_signal_detect,
    output wire       led_align_link,
    output wire       led_k_lock,
    output wire       led_ready,
    output wire       led_sys_twi_conflict,
    output wire       led_heartbeat
);

reg [1:0] ok_s;
reg [1:0] busy_s;
reg [1:0] tier_s;
reg [26:0] hb_cnt;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        ok_s   <= 2'b00;
        busy_s <= 2'b00;
        tier_s <= 2'b00;
    end else begin
        ok_s   <= {ok_s[0], link_ok};
        busy_s <= {busy_s[0], link_busy};
        tier_s <= {tier_s[0], rate_tier[0]};
    end
end

reg [1:0] tier_hi_s;
always @(posedge clk or negedge rst_n) begin
    if (!rst_n)
        tier_hi_s <= 2'b00;
    else
        tier_hi_s <= {tier_hi_s[0], rate_tier[1]};
end

wire link_ok_s  = ok_s[1];
wire link_busy_s = busy_s[1];
wire [1:0] rate_tier_s = {tier_hi_s[1], tier_s[1]};

// Heartbeat: slow toggle from a free-running counter MSB.
always @(posedge clk or negedge rst_n) begin
    if (!rst_n)
        hb_cnt <= 27'd0;
    else
        hb_cnt <= hb_cnt + 1'b1;
end
assign led_heartbeat = hb_cnt[HEARTBEAT_BIT];

// 3-state link indicator: solid when linked/aligned, blinking while the
// fallback controller is working, off otherwise.
wire blink = hb_cnt[HEARTBEAT_BIT-1];

assign led_align_link = (word_align_link | link_ok_s) ? 1'b1 :
                        (link_busy_s ? blink : 1'b0);

// Rate display reuses cdr/k LEDs once linked; raw locks before that.
assign {led_cdr_lock, led_k_lock} = link_ok_s ? rate_tier_s : {cdr_lock_in, k_lock_in};

assign led_pll_lock      = pll_lock;
assign led_signal_detect = signal_detect;
assign led_ready         = ready_in;
assign led_sys_twi_conflict     = sys_twi_conflict;

endmodule
