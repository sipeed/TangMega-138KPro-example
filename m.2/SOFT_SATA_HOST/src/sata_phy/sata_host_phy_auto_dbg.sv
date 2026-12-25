module sata_host_phy_auto_dbg (
    input  wire        clk,
    input  wire        rst_n,

    input  wire [3:0]  state,
    input  wire [1:0]  expected_tier,
    input  wire [1:0]  auto_tier,
    input  wire [1:0]  fast_tier,
    input  wire        fast_tier_valid,
    input  wire        fast_tier_stb,
    input  wire        alignp_raw,
    input  wire        align_locked,
    input  wire        accept,
    input  wire        hp7_timeout,
    input  wire        seq_commit,
    input  wire        seq_error,
    input  wire        rate_done,
    input  wire        rate_ready,
    input  wire        phy_ready,
    input  wire        rx_sync_valid,
    input  wire        boot_done,

    output wire [31:0] dbg_auto,
    output wire [31:0] dbg_auto2,
    output wire [31:0] dbg_auto3
);

localparam [3:0] ST_HP7  = 4'd11;
localparam [3:0] ST_HP8  = 4'd12;
localparam [3:0] ST_DROP = 4'd13;
localparam [3:0] ST_HP1  = 4'd0;
localparam [3:0] ST_HP2B = 4'd3;

reg [9:0] ev6;
reg [9:0] ev3;
reg [9:0] ev15;
reg [2:0] first6g;
reg [2:0] first3g;
reg [2:0] first15g;
reg [2:0] firstraw6g;
reg [2:0] firstraw3g;
reg [2:0] firstraw15g;
reg       first6g_set;
reg       first3g_set;
reg       first15g_set;
reg       firstraw6g_set;
reg       firstraw3g_set;
reg       firstraw15g_set;
reg       hp8_sync6;
reg       hp8_loss6;
reg       seq_err6;
reg       seq_commit6;
reg       rate_done6;
reg       hp8_sync3;
reg       hp8_loss3;
reg       seq_err3;
reg       seq_commit3;
reg       rate_done3;
reg       hp8_sync15;
reg       hp8_loss15;
reg       seq_err15;
reg       seq_commit15;
reg       rate_done15;
reg       fast_fresh;
reg [3:0] prev_state;
reg [1:0] prev_expected;

wire qual = alignp_raw && align_locked;
wire fresh_clear = ((state == 4'd9) && (prev_state != 4'd9))
                   || (expected_tier != prev_expected);
wire fast_ok = !fresh_clear && (fast_fresh || fast_tier_stb)
               && fast_tier_valid && (fast_tier != 2'd0);
wire wrong = accept && fast_ok && (fast_tier != (expected_tier + 2'd1));
wire drop_restart = ((prev_state == 4'd9) || (prev_state == ST_HP7)
                     || (prev_state == ST_HP8))
                    && ((state == ST_DROP) || (state == ST_HP1)
                        || (state == ST_HP2B));
wire hp7_enter  = (state == ST_HP7)  && (prev_state != ST_HP7);
wire hp8_enter  = (state == ST_HP8)  && (prev_state != ST_HP8);
wire hp8_alive  = (state == ST_HP8);
wire hp8_ok     = hp8_alive && rx_sync_valid && align_locked;
wire hp8_lost   = hp8_alive && !(rx_sync_valid && align_locked);
// Preserve ev[5]/ev[4] positions as constant zero (removed event bits).
wire [9:0] ev_now = {drop_restart, hp8_enter, hp7_timeout, hp7_enter,
                     1'b0, 1'b0, wrong, accept, qual, alignp_raw};

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        ev6 <= 10'd0;
        ev3 <= 10'd0;
        ev15 <= 10'd0;
        first6g <= 3'd0;
        first3g <= 3'd0;
        first15g <= 3'd0;
        firstraw6g <= 3'd0;
        firstraw3g <= 3'd0;
        firstraw15g <= 3'd0;
        first6g_set <= 1'b0;
        first3g_set <= 1'b0;
        first15g_set <= 1'b0;
        firstraw6g_set <= 1'b0;
        firstraw3g_set <= 1'b0;
        firstraw15g_set <= 1'b0;
        hp8_sync6 <= 1'b0;
        hp8_loss6 <= 1'b0;
        seq_err6 <= 1'b0;
        seq_commit6 <= 1'b0;
        rate_done6 <= 1'b0;
        hp8_sync3 <= 1'b0;
        hp8_loss3 <= 1'b0;
        seq_err3 <= 1'b0;
        seq_commit3 <= 1'b0;
        rate_done3 <= 1'b0;
        hp8_sync15 <= 1'b0;
        hp8_loss15 <= 1'b0;
        seq_err15 <= 1'b0;
        seq_commit15 <= 1'b0;
        rate_done15 <= 1'b0;
        fast_fresh <= 1'b0;
        prev_state <= 4'd0;
        prev_expected <= 2'd0;
    end else begin
        prev_state <= state;
        prev_expected <= expected_tier;

        if ((state == 4'd9) && (prev_state != 4'd9))
            fast_fresh <= 1'b0;
        else if (fast_tier_stb)
            fast_fresh <= 1'b1;
        if (expected_tier != prev_expected)
            fast_fresh <= 1'b0;

        case (expected_tier)
            2'd2: ev6 <= ev6 | ev_now;
            2'd1: ev3 <= ev3 | ev_now;
            default: ev15 <= ev15 | ev_now;
        endcase

        if (accept) begin
            if ((expected_tier == 2'd2) && !first6g_set) begin
                first6g <= fast_ok ? {1'b0, fast_tier} : 3'd4;
                first6g_set <= 1'b1;
            end
            if ((expected_tier == 2'd1) && !first3g_set) begin
                first3g <= fast_ok ? {1'b0, fast_tier} : 3'd4;
                first3g_set <= 1'b1;
            end
            if ((expected_tier == 2'd0) && !first15g_set) begin
                first15g <= fast_ok ? {1'b0, fast_tier} : 3'd4;
                first15g_set <= 1'b1;
            end
        end

        if (alignp_raw) begin
            if ((expected_tier == 2'd2) && !firstraw6g_set) begin
                firstraw6g <= fast_ok ? {1'b0, fast_tier} : 3'd4;
                firstraw6g_set <= 1'b1;
            end
            if ((expected_tier == 2'd1) && !firstraw3g_set) begin
                firstraw3g <= fast_ok ? {1'b0, fast_tier} : 3'd4;
                firstraw3g_set <= 1'b1;
            end
            if ((expected_tier == 2'd0) && !firstraw15g_set) begin
                firstraw15g <= fast_ok ? {1'b0, fast_tier} : 3'd4;
                firstraw15g_set <= 1'b1;
            end
        end

        if (hp8_ok) begin
            if (expected_tier == 2'd2) hp8_sync6 <= 1'b1;
            if (expected_tier == 2'd1) hp8_sync3 <= 1'b1;
            if (expected_tier == 2'd0) hp8_sync15 <= 1'b1;
        end
        if (hp8_lost) begin
            if ((expected_tier == 2'd2) && hp8_sync6) hp8_loss6 <= 1'b1;
            if ((expected_tier == 2'd1) && hp8_sync3) hp8_loss3 <= 1'b1;
            if ((expected_tier == 2'd0) && hp8_sync15) hp8_loss15 <= 1'b1;
        end
        if (seq_error) begin
            if (expected_tier == 2'd2) seq_err6 <= 1'b1;
            if (expected_tier == 2'd1) seq_err3 <= 1'b1;
            if (expected_tier == 2'd0) seq_err15 <= 1'b1;
        end
        if (seq_commit) begin
            if (expected_tier == 2'd2) seq_commit6 <= 1'b1;
            if (expected_tier == 2'd1) seq_commit3 <= 1'b1;
            if (expected_tier == 2'd0) seq_commit15 <= 1'b1;
        end
        if (rate_done) begin
            if (expected_tier == 2'd2) rate_done6 <= 1'b1;
            if (expected_tier == 2'd1) rate_done3 <= 1'b1;
            if (expected_tier == 2'd0) rate_done15 <= 1'b1;
        end
    end
end

assign dbg_auto = {2'b0, ev15, ev3, ev6};

assign dbg_auto2 = {
    boot_done,
    2'b0,
    first15g,
    first3g,
    first6g,
    phy_ready,
    rate_done,
    seq_error,
    seq_commit,
    hp7_timeout,
    1'b0,
    accept,
    alignp_raw,
    align_locked,
    fast_tier_valid,
    fast_tier,
    auto_tier,
    expected_tier,
    state
};

assign dbg_auto3 = {
    7'b0,
    rate_ready,
    rate_done15,
    seq_commit15,
    seq_err15,
    hp8_loss15,
    hp8_sync15,
    rate_done3,
    seq_commit3,
    seq_err3,
    hp8_loss3,
    hp8_sync3,
    rate_done6,
    seq_commit6,
    seq_err6,
    hp8_loss6,
    hp8_sync6,
    firstraw15g,
    firstraw3g,
    firstraw6g
};

endmodule
