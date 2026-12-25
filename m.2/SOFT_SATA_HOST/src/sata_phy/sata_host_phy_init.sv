// sata_host_phy_init: SATA host PHY initialization / RSN controller.
//
// Implementation summary:
//   - single 2-bit rate code (00=1.5G, 01=3G, 10=6G) on rate_q/rate_tier
//   - strict ladder: host window 60 ms, dwell 20 ms, align-loss reload 134218 us
//   - ALIGNP acceptance is tier-free (source-side pending + cdr_lock)
//   - accepted ALIGNP goes directly from HP6 to HP7
//   - hot-COMINIT mapped to the host state set with budget drops
//   - finite 1,000,000-cycle handshake/phase guards
//   - 23-bit saturated HP6 counter and 26-bit saturated host-tier counter
//
// The controller owns the HP1..HP8/REWIN/DROP/DWELL order, the host
// window/dwell ladder, and the fixed/AUTO mode selection.

module sata_host_phy_init #(
    parameter integer CLK_MHZ = 125,
    parameter [1:0] LOWEST_TIER = 2'b00,
    parameter [1:0] HIGHEST_TIER = 2'b10,
    // Host AUTO rendezvous ladder. Disabled by default for the fixed path;
    // top passes 1 for the production AUTO path.
    parameter bit AUTO_LADDER_EN = 1'b0,
    parameter integer HOST_WIN_US = 60000,
    parameter integer DWELL_US = 20000,
    // 2^24 cycles at the 125 MHz controller clock, rounded up from
    // 134217.728 us.
    parameter integer ALIGN_LOSS_US = 134218
)(
    input  wire        clk,
    input  wire        rst_n,
    input  wire        start,

    input  wire        rx_cominit,
    input  wire        rx_comwake,
    input  wire        rx_active,
    input  wire        rx_sync_valid,
    input  wire        align_locked,

    input  wire        hp6_accept,
    input  wire        alignp_clean_level,
    input  wire        cdr_lock,
    input  wire        link_lock,
    input  wire        rx_elecidle,
    input  wire        rst_busy_s,
    input  wire        hp7_qualified,

    input  wire        oob_done,
    input  wire        rate_done,
    // Settle-qualified host TX/PLL/clk readiness for the selected rate.  It is
    // the level form of rate_done, not the pulse, so the dwell exit can require
    // a completed rate application before COMRESET.
    input  wire        rate_ready,

    output reg         oob_comreset,
    output reg         oob_comwake,
    output reg         oob_stop,

    output reg         link_rx_enable,
    output reg         link_tx_enable,
    output reg         tx_d10_2,
    output reg         tx_alignp,
    output reg         hp7_clear,
    output wire        hp6_accept_flush,
    output reg         link_align_clear,

    output reg         rate_req,
    output wire [1:0]  rate_tier,

    output reg         phy_ready,

    output reg         dbg_accept,
    output reg         dbg_hp7_timeout
);

localparam [3:0] ST_HP1    = 4'd0;
localparam [3:0] ST_HP1W   = 4'd1;
localparam [3:0] ST_HP2    = 4'd2;
localparam [3:0] ST_HP2B   = 4'd3;
localparam [3:0] ST_HP3    = 4'd4;
localparam [3:0] ST_HP4    = 4'd5;
localparam [3:0] ST_HP4W   = 4'd6;
localparam [3:0] ST_HP5    = 4'd7;
localparam [3:0] ST_HP5B   = 4'd8;
localparam [3:0] ST_HP6    = 4'd9;
// state code 4'd10 is reserved/unused
localparam [3:0] ST_HP7    = 4'd11;
localparam [3:0] ST_HP8    = 4'd12;
localparam [3:0] ST_DROP   = 4'd13;
localparam [3:0] ST_DWELL  = 4'd14;
localparam [3:0] ST_REWIN  = 4'd15;

localparam [20:0] HS_TIMEOUT_CYCLES = 21'd1_000_000;
localparam [20:0] HS_LAST = 21'd999_999;
localparam [8:0]  COMRESET_GUARD = 9'd162;
localparam [8:0]  COMWAKE_GUARD = 9'd155;
localparam [5:0]  ELECIDLE_GUARD = 6'd32;
// 32 drp cycles > 28-cycle worst-case flush/pending 2FF bound.
localparam [5:0]  ARM_LOW_CYCLES = 32;

localparam [31:0] HOST_WIN_LIMIT = CLK_MHZ * HOST_WIN_US;
localparam [31:0] DWELL_LIMIT = CLK_MHZ * DWELL_US;
localparam [31:0] ALIGN_LOSS_LIMIT = CLK_MHZ * ALIGN_LOSS_US;
localparam [22:0] DWELL_TERM    = DWELL_LIMIT[22:0]    - 23'd1;
localparam [22:0] HOST_WIN_TERM = HOST_WIN_LIMIT[22:0] - 23'd1;

// Exact balanced constant comparator for x >= HS_LAST (999999 = 0x0F423F,
// 21-bit value; nibbles F,4,2,3,F). Identical truth value for every input.
function hs_cnt_ge_last;
    input [20:0] v;
    reg g4, e4, g3, e3, g2, e2, g1, e1, g0, e0;
    reg g43, e43, g21, e21, g4321, e4321;
    begin
        g4 = 1'b0;
        e4 = (v[19:16] == 4'hF);
        g3 = (v[15:12] >  4'h4);
        e3 = (v[15:12] == 4'h4);
        g2 = (v[11:8]  >  4'h2);
        e2 = (v[11:8]  == 4'h2);
        g1 = (v[7:4]   >  4'h3);
        e1 = (v[7:4]   == 4'h3);
        g0 = 1'b0;
        e0 = (v[3:0]   == 4'hF);
        g43 = g4 | (e4 & g3);
        e43 = e4 & e3;
        g21 = g2 | (e2 & g1);
        e21 = e2 & e1;
        g4321 = g43 | (e43 & g21);
        e4321 = e43 & e21;
        hs_cnt_ge_last = v[20] | g4321 | (e4321 & g0) | (e4321 & e0);
    end
endfunction

wire [22:0] hp6_cnt_term = (AUTO_LADDER_EN ? HOST_WIN_LIMIT[22:0] : 23'd1_000_000) - 23'd1;
wire [22:0] hp7_cnt_term = AUTO_LADDER_EN ? (HOST_WIN_LIMIT[22:0] - 23'd1) : 23'd999_999;

reg [3:0]  state_q;
reg [22:0] hp6_cnt;
reg [1:0]  rate_q;
reg [1:0]  rate_q_d;
reg        oob_done_d;
reg        oob_done_low_seen;
reg        rate_done_low_seen;
reg        seen_cominit;
reg        seen_comwake;
/* verilator lint_off UNUSEDSIGNAL */
reg        hp7_qualified_d;
/* verilator lint_on UNUSEDSIGNAL */
reg        hp7_qualified_low_seen;
reg        rate_done_d;
reg        started;
reg [1:0]  host_wins_exp;
reg [22:0] hp7_cnt;
reg [22:0] dwell_cnt;
reg [22:0] drop_cnt;
reg [13:0] host_tier_hi;
reg [11:0] host_tier_lo;
reg [24:0] hp8_cnt;
reg        dwell_reached;
reg        dwell_guard_reached;
reg        host_tier_budget_reached;
reg        hot_cominit_restart_q;
reg [25:0] host_tier_budget_q;
reg [1:0]  tier_windows_q;
reg [20:0] hs_cr_cnt;
reg [20:0] hs_cw_cnt;
reg [20:0] elec_cnt;
reg [9:0]  rewin_cnt;
reg [4:0]  host_min16;
reg        accept_armed;
reg [5:0]  flush_low_cnt;

wire hs_cr_term = hs_cnt_ge_last(hs_cr_cnt);
wire hs_cw_term = hs_cnt_ge_last(hs_cw_cnt);
wire elec_term  = hs_cnt_ge_last(elec_cnt);
// COMRESET_GUARD=162 and COMWAKE_GUARD=155 are below 256: any high bit
// already exceeds the guard; otherwise compare the low byte exactly.
wire hs_cr_guard = (|hs_cr_cnt[20:8])
                   || (hs_cr_cnt[7:0] >= COMRESET_GUARD[7:0]);
wire hs_cw_guard = (|hs_cw_cnt[20:8])
                   || (hs_cw_cnt[7:0] >= COMWAKE_GUARD[7:0]);
wire hp6_term = (hp6_cnt >= hp6_cnt_term);
wire hp7_term = (hp7_cnt >= hp7_cnt_term);
wire drop_term = (drop_cnt >= HOST_WIN_LIMIT[22:0] - 23'd1);
wire hp8_term = (hp8_cnt >= ALIGN_LOSS_LIMIT[24:0] - 25'd1);

wire [13:0] host_tier_budget_hi = host_tier_budget_q[25:12];
wire [11:0] host_tier_budget_lo = host_tier_budget_q[11:0];

// 14-bit hi compare: chunks c0=[1:0] ... c6=[13:12]
wire [6:0] hi_gt_c, hi_eq_c;
assign hi_gt_c[0] = (host_tier_hi[1:0]   >  host_tier_budget_hi[1:0]);
assign hi_eq_c[0] = (host_tier_hi[1:0]   == host_tier_budget_hi[1:0]);
assign hi_gt_c[1] = (host_tier_hi[3:2]   >  host_tier_budget_hi[3:2]);
assign hi_eq_c[1] = (host_tier_hi[3:2]   == host_tier_budget_hi[3:2]);
assign hi_gt_c[2] = (host_tier_hi[5:4]   >  host_tier_budget_hi[5:4]);
assign hi_eq_c[2] = (host_tier_hi[5:4]   == host_tier_budget_hi[5:4]);
assign hi_gt_c[3] = (host_tier_hi[7:6]   >  host_tier_budget_hi[7:6]);
assign hi_eq_c[3] = (host_tier_hi[7:6]   == host_tier_budget_hi[7:6]);
assign hi_gt_c[4] = (host_tier_hi[9:8]   >  host_tier_budget_hi[9:8]);
assign hi_eq_c[4] = (host_tier_hi[9:8]   == host_tier_budget_hi[9:8]);
assign hi_gt_c[5] = (host_tier_hi[11:10] >  host_tier_budget_hi[11:10]);
assign hi_eq_c[5] = (host_tier_hi[11:10] == host_tier_budget_hi[11:10]);
assign hi_gt_c[6] = (host_tier_hi[13:12] >  host_tier_budget_hi[13:12]);
assign hi_eq_c[6] = (host_tier_hi[13:12] == host_tier_budget_hi[13:12]);

wire hi_gt_65 = hi_gt_c[6] | (hi_eq_c[6] & hi_gt_c[5]);
wire hi_eq_65 = hi_eq_c[6] & hi_eq_c[5];
wire hi_gt_43 = hi_gt_c[4] | (hi_eq_c[4] & hi_gt_c[3]);
wire hi_eq_43 = hi_eq_c[4] & hi_eq_c[3];
wire hi_gt_21 = hi_gt_c[2] | (hi_eq_c[2] & hi_gt_c[1]);
wire hi_eq_21 = hi_eq_c[2] & hi_eq_c[1];
wire hi_gt_6543 = hi_gt_65 | (hi_eq_65 & hi_gt_43);
wire hi_eq_6543 = hi_eq_65 & hi_eq_43;
wire hi_gt_210 = hi_gt_21 | (hi_eq_21 & hi_gt_c[0]);
wire hi_eq_210 = hi_eq_21 & hi_eq_c[0];
wire host_tier_hi_gt = hi_gt_6543 | (hi_eq_6543 & hi_gt_210);
wire host_tier_hi_match = hi_eq_6543 & hi_eq_210;
reg  host_tier_hi_match_q;

// 12-bit lo compare: chunks c0=[1:0] ... c5=[11:10]
wire [5:0] lo_gt_c, lo_eq_c;
assign lo_gt_c[0] = (host_tier_lo[1:0]   >  host_tier_budget_lo[1:0]);
assign lo_eq_c[0] = (host_tier_lo[1:0]   == host_tier_budget_lo[1:0]);
assign lo_gt_c[1] = (host_tier_lo[3:2]   >  host_tier_budget_lo[3:2]);
assign lo_eq_c[1] = (host_tier_lo[3:2]   == host_tier_budget_lo[3:2]);
assign lo_gt_c[2] = (host_tier_lo[5:4]   >  host_tier_budget_lo[5:4]);
assign lo_eq_c[2] = (host_tier_lo[5:4]   == host_tier_budget_lo[5:4]);
assign lo_gt_c[3] = (host_tier_lo[7:6]   >  host_tier_budget_lo[7:6]);
assign lo_eq_c[3] = (host_tier_lo[7:6]   == host_tier_budget_lo[7:6]);
assign lo_gt_c[4] = (host_tier_lo[9:8]   >  host_tier_budget_lo[9:8]);
assign lo_eq_c[4] = (host_tier_lo[9:8]   == host_tier_budget_lo[9:8]);
assign lo_gt_c[5] = (host_tier_lo[11:10] >  host_tier_budget_lo[11:10]);
assign lo_eq_c[5] = (host_tier_lo[11:10] == host_tier_budget_lo[11:10]);

wire lo_gt_54 = lo_gt_c[5] | (lo_eq_c[5] & lo_gt_c[4]);
wire lo_eq_54 = lo_eq_c[5] & lo_eq_c[4];
wire lo_gt_32 = lo_gt_c[3] | (lo_eq_c[3] & lo_gt_c[2]);
wire lo_eq_32 = lo_eq_c[3] & lo_eq_c[2];
wire lo_gt_10 = lo_gt_c[1] | (lo_eq_c[1] & lo_gt_c[0]);
wire lo_eq_10 = lo_eq_c[1] & lo_eq_c[0];
wire lo_gt_5432 = lo_gt_54 | (lo_eq_54 & lo_gt_32);
wire lo_eq_5432 = lo_eq_54 & lo_eq_32;
wire lo_gt = lo_gt_5432 | (lo_eq_5432 & lo_gt_10);
wire lo_eq = lo_eq_5432 & lo_eq_10;
wire host_tier_lo_ge = lo_gt | lo_eq;
wire host_tier_budget_now = host_tier_hi_gt || (host_tier_hi_match_q && host_tier_lo_ge);
wire host_tier_all_ones = &{host_tier_hi, host_tier_lo};
wire host_tier_hi_lt = ~(host_tier_hi_gt | host_tier_hi_match);
wire host_tier_lo_lt = ~host_tier_lo_ge;
wire host_tier_lt_budget = host_tier_hi_lt
                         | (host_tier_hi_match & host_tier_lo_lt);

function [1:0] next_lower_tier;
    input [1:0] tier;
    begin
        case (tier)
            2'b10:   next_lower_tier = 2'b01;
            2'b01:   next_lower_tier = 2'b00;
            default: next_lower_tier = LOWEST_TIER;
        endcase
    end
endfunction

function [1:0] tier_windows;
    input [1:0] tier;
    begin
        case (tier)
            2'b10:   tier_windows = 2'd1;  // 6G
            2'b01:   tier_windows = 2'd2;  // 3G
            default: tier_windows = 2'd3;  // 1.5G
        endcase
    end
endfunction

// Keep the host budget as a constant select, not a runtime multiply.
// The old expression inferred a DSP on the 8 ns oob_clk path; this form is
// the same HOST_WIN_LIMIT * (tier_windows + 2) value, folded at elaboration.
function [31:0] host_tier_budget_for;
    input [1:0] tier;
    begin
        case (tier)
            2'b10:   host_tier_budget_for = HOST_WIN_LIMIT + HOST_WIN_LIMIT
                                          + HOST_WIN_LIMIT;
            2'b01:   host_tier_budget_for = HOST_WIN_LIMIT + HOST_WIN_LIMIT
                                          + HOST_WIN_LIMIT + HOST_WIN_LIMIT;
            default: host_tier_budget_for = HOST_WIN_LIMIT + HOST_WIN_LIMIT
                                          + HOST_WIN_LIMIT + HOST_WIN_LIMIT
                                          + HOST_WIN_LIMIT;
        endcase
    end
endfunction

wire rate_done_rise = rate_done && !rate_done_d;
wire oob_done_rise = oob_done && !oob_done_d;
wire hp7_sync_ok = hp7_qualified_low_seen && hp7_qualified;
wire align_loss_now = rx_elecidle || !alignp_clean_level;

// Exact state equality predecode.
wire st_hp1   = (state_q == ST_HP1);
wire st_hp5b  = (state_q == ST_HP5B);
wire st_hp6   = (state_q == ST_HP6);
wire st_hp7   = (state_q == ST_HP7);
wire st_hp8   = (state_q == ST_HP8);
wire st_drop  = (state_q == ST_DROP);
wire st_rewin = (state_q == ST_REWIN);

// Hot-COMINIT rule: WAIT_ELECNIDLE(=HP5B) onward except HOST_RATE_SWITCH
// (DROP/DWELL) and reset/COMRESET/COMWAKE drain states.
wire unsolicited_cominit = rx_cominit
                           && (st_hp5b || st_hp6 || st_hp7 || st_hp8 || st_rewin);
wire hot_cominit_budget_hit = AUTO_LADDER_EN
                              && (st_hp6 || st_hp7)
                              && (host_tier_budget_reached
                                  || host_tier_budget_now);

assign hp6_accept_flush = !accept_armed || rx_elecidle || rst_busy_s || (state_q != ST_HP6);
assign rate_tier = rate_q;

// Registered high-half prefilter for the host-tier split compare.
always @(posedge clk or negedge rst_n) begin
    if (!rst_n || st_drop
        || (st_hp1 && !hot_cominit_restart_q))
        host_tier_hi_match_q <= 1'b0;
    else
        host_tier_hi_match_q <= host_tier_hi_match;
end

// Sticky host-tier budget witness: set one drp_clk after budget_now first
// qualifies in AUTO HP6/HP7; cleared on reset/!started/DROP/ST_HP1 non-hot.
always @(posedge clk or negedge rst_n) begin
    if (!rst_n)
        host_tier_budget_reached <= 1'b0;
    else if (!started || st_drop
             || (st_hp1 && !hot_cominit_restart_q))
        host_tier_budget_reached <= 1'b0;
    else if (AUTO_LADDER_EN
             && (st_hp6 || st_hp7)
             && host_tier_budget_now)
        host_tier_budget_reached <= 1'b1;
end

// Decoupled host-tier budget/window update block (one-cycle settle after
// rate_q changes; hierarchical overrides while rate_q is unchanged hold).
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        rate_q_d           <= HIGHEST_TIER;
        host_tier_budget_q <= host_tier_budget_for(HIGHEST_TIER);
        tier_windows_q     <= tier_windows(HIGHEST_TIER);
    end else if (!started) begin
        rate_q_d           <= HIGHEST_TIER;
        host_tier_budget_q <= host_tier_budget_for(HIGHEST_TIER);
        tier_windows_q     <= tier_windows(HIGHEST_TIER);
    end else begin
        rate_q_d <= rate_q;
        if (rate_q != rate_q_d) begin
            host_tier_budget_q <= host_tier_budget_for(rate_q);
            tier_windows_q     <= tier_windows(rate_q);
        end
    end
end

// Dedicated ST_DROP timeout counter (no main-FSM assignments).
always @(posedge clk or negedge rst_n) begin
    if (!rst_n)
        drop_cnt <= 23'd0;
    else if (state_q != ST_DROP)
        drop_cnt <= 23'd0;
    else if (rate_done_low_seen && rate_done_rise)
        drop_cnt <= 23'd0;
    else if (drop_term)
        drop_cnt <= drop_cnt;
    else
        drop_cnt <= drop_cnt + 23'd1;
end

// Exact 23-bit dwell/guard comparator trees (all 23-bit patterns).
wire [5:0] dwell_gt_c, dwell_eq_c;
assign dwell_gt_c[0] = (dwell_cnt[3:0]   >  DWELL_TERM[3:0]);
assign dwell_eq_c[0] = (dwell_cnt[3:0]   == DWELL_TERM[3:0]);
assign dwell_gt_c[1] = (dwell_cnt[7:4]   >  DWELL_TERM[7:4]);
assign dwell_eq_c[1] = (dwell_cnt[7:4]   == DWELL_TERM[7:4]);
assign dwell_gt_c[2] = (dwell_cnt[11:8]  >  DWELL_TERM[11:8]);
assign dwell_eq_c[2] = (dwell_cnt[11:8]  == DWELL_TERM[11:8]);
assign dwell_gt_c[3] = (dwell_cnt[15:12] >  DWELL_TERM[15:12]);
assign dwell_eq_c[3] = (dwell_cnt[15:12] == DWELL_TERM[15:12]);
assign dwell_gt_c[4] = (dwell_cnt[19:16] >  DWELL_TERM[19:16]);
assign dwell_eq_c[4] = (dwell_cnt[19:16] == DWELL_TERM[19:16]);
assign dwell_gt_c[5] = (dwell_cnt[22:20] >  DWELL_TERM[22:20]);
assign dwell_eq_c[5] = (dwell_cnt[22:20] == DWELL_TERM[22:20]);
wire dwell_gt_54 = dwell_gt_c[5] | (dwell_eq_c[5] & dwell_gt_c[4]);
wire dwell_eq_54 = dwell_eq_c[5] & dwell_eq_c[4];
wire dwell_gt_32 = dwell_gt_c[3] | (dwell_eq_c[3] & dwell_gt_c[2]);
wire dwell_eq_32 = dwell_eq_c[3] & dwell_eq_c[2];
wire dwell_gt_10 = dwell_gt_c[1] | (dwell_eq_c[1] & dwell_gt_c[0]);
wire dwell_eq_10 = dwell_eq_c[1] & dwell_eq_c[0];
wire dwell_gt_5432 = dwell_gt_54 | (dwell_eq_54 & dwell_gt_32);
wire dwell_eq_5432 = dwell_eq_54 & dwell_eq_32;
wire dwell_gt = dwell_gt_5432 | (dwell_eq_5432 & dwell_gt_10);
wire dwell_eq = dwell_eq_5432 & dwell_eq_10;
wire dwell_ge = dwell_gt | dwell_eq;

wire [5:0] guard_gt_c, guard_eq_c;
assign guard_gt_c[0] = (dwell_cnt[3:0]   >  HOST_WIN_TERM[3:0]);
assign guard_eq_c[0] = (dwell_cnt[3:0]   == HOST_WIN_TERM[3:0]);
assign guard_gt_c[1] = (dwell_cnt[7:4]   >  HOST_WIN_TERM[7:4]);
assign guard_eq_c[1] = (dwell_cnt[7:4]   == HOST_WIN_TERM[7:4]);
assign guard_gt_c[2] = (dwell_cnt[11:8]  >  HOST_WIN_TERM[11:8]);
assign guard_eq_c[2] = (dwell_cnt[11:8]  == HOST_WIN_TERM[11:8]);
assign guard_gt_c[3] = (dwell_cnt[15:12] >  HOST_WIN_TERM[15:12]);
assign guard_eq_c[3] = (dwell_cnt[15:12] == HOST_WIN_TERM[15:12]);
assign guard_gt_c[4] = (dwell_cnt[19:16] >  HOST_WIN_TERM[19:16]);
assign guard_eq_c[4] = (dwell_cnt[19:16] == HOST_WIN_TERM[19:16]);
assign guard_gt_c[5] = (dwell_cnt[22:20] >  HOST_WIN_TERM[22:20]);
assign guard_eq_c[5] = (dwell_cnt[22:20] == HOST_WIN_TERM[22:20]);
wire guard_gt_54 = guard_gt_c[5] | (guard_eq_c[5] & guard_gt_c[4]);
wire guard_eq_54 = guard_eq_c[5] & guard_eq_c[4];
wire guard_gt_32 = guard_gt_c[3] | (guard_eq_c[3] & guard_gt_c[2]);
wire guard_eq_32 = guard_eq_c[3] & guard_eq_c[2];
wire guard_gt_10 = guard_gt_c[1] | (guard_eq_c[1] & guard_gt_c[0]);
wire guard_eq_10 = guard_eq_c[1] & guard_eq_c[0];
wire guard_gt_5432 = guard_gt_54 | (guard_eq_54 & guard_gt_32);
wire guard_eq_5432 = guard_eq_54 & guard_eq_32;
wire guard_gt = guard_gt_5432 | (guard_eq_5432 & guard_gt_10);
wire guard_eq = guard_eq_5432 & guard_eq_10;
wire guard_ge = guard_gt | guard_eq;

wire dwell_now       = dwell_ge;
wire dwell_guard_now = guard_ge;
wire dwell_exit_now  = (dwell_reached || dwell_now)
                       && (rate_ready || dwell_guard_reached
                           || dwell_guard_now);

wire host_wins_more = (host_wins_exp + 2'd1 < tier_windows_q);
wire rate_above_lowest = (rate_q != LOWEST_TIER);
wire hot_cominit_drop_pre = AUTO_LADDER_EN && rx_cominit && (st_hp6 || st_hp7) && rate_above_lowest;
wire hot_cominit_budget_drop = hot_cominit_drop_pre && (host_tier_budget_reached || host_tier_budget_now);

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        state_q        <= ST_HP1;
        hp6_cnt        <= 23'd0;
        rate_q         <= HIGHEST_TIER;
        oob_done_d     <= 1'b0;
        oob_done_low_seen <= 1'b0;
        rate_done_low_seen <= 1'b0;
        seen_cominit   <= 1'b0;
        seen_comwake   <= 1'b0;
        hp7_qualified_d <= 1'b0;
        hp7_qualified_low_seen <= 1'b0;
        rate_done_d    <= 1'b0;
        started        <= 1'b0;
        hot_cominit_restart_q <= 1'b0;
        host_wins_exp  <= 2'd0;
        hp7_cnt        <= 23'd0;
        dwell_cnt      <= 23'd0;
        host_tier_hi   <= 14'd0;
        host_tier_lo   <= 12'd0;
        hp8_cnt        <= 25'd0;
        dwell_reached  <= 1'b0;
        dwell_guard_reached <= 1'b0;
        oob_comreset   <= 1'b0;
        oob_comwake    <= 1'b0;
        oob_stop       <= 1'b0;
        link_rx_enable <= 1'b0;
        link_tx_enable <= 1'b0;
        tx_d10_2       <= 1'b0;
        tx_alignp      <= 1'b0;
        hp7_clear      <= 1'b0;
        link_align_clear <= 1'b0;
        rate_req       <= 1'b0;
        phy_ready      <= 1'b0;
        dbg_accept     <= 1'b0;
        dbg_hp7_timeout <= 1'b0;
        hs_cr_cnt      <= 21'd0;
        hs_cw_cnt      <= 21'd0;
        elec_cnt       <= 21'd0;
        rewin_cnt      <= 10'd0;
        host_min16     <= 5'd0;
        accept_armed   <= 1'b0;
        flush_low_cnt  <= 6'd0;
    end else begin
        oob_done_d   <= oob_done;
        hp7_qualified_d <= hp7_qualified;
        rate_done_d  <= rate_done;
        hot_cominit_restart_q <= 1'b0;
        oob_comreset <= 1'b0;
        oob_comwake  <= 1'b0;
        oob_stop     <= 1'b0;
        hp7_clear    <= 1'b0;
        link_align_clear <= 1'b0;
        dbg_accept     <= 1'b0;
        dbg_hp7_timeout <= 1'b0;

        if (!started) begin
            if (start) begin
                started       <= 1'b1;
                rate_q        <= HIGHEST_TIER;
                dwell_reached <= 1'b0;
                dwell_guard_reached <= 1'b0;
                state_q       <= ST_HP1;
                hp6_cnt       <= 23'd0;
                host_wins_exp <= 2'd0;
                host_tier_hi  <= 14'd0;
                host_tier_lo  <= 12'd0;
                accept_armed  <= 1'b0;
                flush_low_cnt <= 6'd0;
            end
        end else begin
            // 26-bit split host-tier counter: increments only while below the
            // configured budget, not sticky-hit, and not all-ones; holds at
            // budget/all-ones/sticky without wrapping.
            if (AUTO_LADDER_EN && (st_hp6 || st_hp7)
                && host_tier_lt_budget
                && !host_tier_budget_reached
                && !host_tier_all_ones) begin
                if (host_tier_lo == 12'hFFF) begin
                    host_tier_lo <= 12'd0;
                    host_tier_hi <= host_tier_hi + 14'd1;
                end else begin
                    host_tier_lo <= host_tier_lo + 12'd1;
                end
            end

            if (unsolicited_cominit) begin
                if (hot_cominit_budget_hit) begin
                    // Budget hit: drop one tier (or bottom restart) and clear
                    // host-tier counters/window progress.
                    host_tier_hi <= 14'd0;
                    host_tier_lo <= 12'd0;
                    host_wins_exp <= 2'd0;
                    oob_stop      <= 1'b1;
                    tx_d10_2      <= 1'b0;
                    tx_alignp     <= 1'b0;
                    link_rx_enable <= 1'b0;
                    link_tx_enable <= 1'b0;
                    rate_req      <= 1'b0;
                    phy_ready     <= 1'b0;
                    accept_armed  <= 1'b0;
                    flush_low_cnt <= 6'd0;
                    if (hot_cominit_budget_drop) begin
                        rate_q <= next_lower_tier(rate_q);
                        rate_done_low_seen <= 1'b0;
                        hp7_clear     <= 1'b1;
                        link_align_clear <= 1'b1;
                        state_q <= ST_DROP;
                    end else begin
                        state_q <= ST_HP1;
                    end
                end else begin
                    // Default hot-COMINIT branch: restart OOB with
                    // COMRESET at the unchanged rate/tier, preserving the
                    // host-tier counters/window/tier state.
                    hot_cominit_restart_q <= 1'b1;
                    state_q        <= ST_HP1;
                    seen_cominit   <= 1'b0;
                    seen_comwake   <= 1'b0;
                    hp7_qualified_low_seen <= 1'b0;
                    oob_comreset   <= 1'b0;
                    oob_comwake    <= 1'b0;
                    oob_stop       <= 1'b1;
                    tx_d10_2       <= 1'b0;
                    tx_alignp      <= 1'b0;
                    link_rx_enable <= 1'b0;
                    link_tx_enable <= 1'b0;
                    rate_req       <= 1'b0;
                    phy_ready      <= 1'b0;
                    accept_armed   <= 1'b0;
                    flush_low_cnt  <= 6'd0;
                end
            end else begin
            case (state_q)
                ST_HP1: begin
                    link_rx_enable <= 1'b0;
                    link_tx_enable <= 1'b0;
                    tx_d10_2       <= 1'b0;
                    tx_alignp      <= 1'b0;
                    rate_req       <= 1'b0;
                    phy_ready      <= 1'b0;
                    hp6_cnt        <= 23'd0;
                    hp7_cnt        <= 23'd0;
                    hp8_cnt        <= 25'd0;
                    dwell_cnt      <= 23'd0;
                    rewin_cnt      <= 10'd0;
                    host_min16     <= 5'd0;
                    hs_cr_cnt      <= 21'd0;
                    hs_cw_cnt      <= 21'd0;
                    elec_cnt       <= 21'd0;
                    accept_armed   <= 1'b0;
                    flush_low_cnt  <= 6'd0;
                    hp7_qualified_low_seen <= 1'b0;
                    hp7_qualified_d <= 1'b0;
                    oob_done_low_seen <= 1'b0;
                    rate_done_low_seen <= 1'b0;
                    if (!hot_cominit_restart_q) begin
                        host_wins_exp  <= 2'd0;
                        host_tier_hi   <= 14'd0;
                        host_tier_lo   <= 12'd0;
                    end
                    dwell_reached  <= 1'b0;
                    dwell_guard_reached <= 1'b0;
                    seen_cominit   <= 1'b0;
                    seen_comwake   <= 1'b0;
                    oob_comreset   <= 1'b1;
                    hp7_clear      <= 1'b1;
                    link_align_clear <= 1'b1;
                    state_q        <= ST_HP1W;
                end

                ST_HP1W: begin
                    if (hs_cr_term) begin
                        oob_stop <= 1'b1;
                        state_q  <= ST_HP1;
                    end else begin
                        hs_cr_cnt <= hs_cr_cnt + 21'd1;
                        if (!oob_done)
                            oob_done_low_seen <= 1'b1;
                        if (oob_done_low_seen && oob_done_rise)
                            state_q <= ST_HP2;
                    end
                end

                ST_HP2: begin
                    if (hs_cr_term) begin
                        oob_stop <= 1'b1;
                        state_q  <= ST_HP1;
                    end else begin
                        hs_cr_cnt <= hs_cr_cnt + 21'd1;
                        if (rx_cominit && hs_cr_guard)
                            seen_cominit <= 1'b1;
                        if (seen_cominit && !rx_active)
                            state_q <= ST_HP2B;
                    end
                end

                ST_HP2B: begin
                    if (hs_cr_term) begin
                        oob_stop <= 1'b1;
                        state_q  <= ST_HP1;
                    end else begin
                        hs_cr_cnt <= hs_cr_cnt + 21'd1;
                        if (!rx_cominit) begin
                            seen_cominit <= 1'b0;
                            state_q <= ST_HP3;
                        end
                    end
                end

                ST_HP3: begin
                    state_q <= ST_HP4;
                end

                ST_HP4: begin
                    oob_done_low_seen <= 1'b0;
                    seen_comwake <= 1'b0;
                    hs_cw_cnt <= 21'd0;
                    oob_comwake <= 1'b1;
                    state_q     <= ST_HP4W;
                end

                ST_HP4W: begin
                    if (hs_cw_term) begin
                        oob_stop <= 1'b1;
                        state_q  <= ST_HP1;
                    end else begin
                        hs_cw_cnt <= hs_cw_cnt + 21'd1;
                        if (!oob_done)
                            oob_done_low_seen <= 1'b1;
                        if (oob_done_low_seen && oob_done_rise) begin
                            if (rx_comwake && hs_cw_guard) begin
                                elec_cnt  <= 21'd0;
                                state_q   <= ST_HP5B;
                            end else begin
                                state_q <= ST_HP5;
                            end
                        end
                    end
                end

                ST_HP5: begin
                    if (hs_cw_term) begin
                        oob_stop <= 1'b1;
                        state_q  <= ST_HP1;
                    end else begin
                        hs_cw_cnt <= hs_cw_cnt + 21'd1;
                        if (rx_comwake && hs_cw_guard)
                            seen_comwake <= 1'b1;
                        if (seen_comwake && !rx_active) begin
                            elec_cnt <= 21'd0;
                            state_q  <= ST_HP5B;
                        end
                    end
                end

                ST_HP5B: begin
                    // WAIT_ELECNIDLE: exit after >32 idle-free cycles; no
                    // wait for rx_comwake deassertion.
                    if (elec_term) begin
                        oob_stop <= 1'b1;
                        state_q  <= ST_HP1;
                    end else if (!rx_elecidle && elec_cnt > ELECIDLE_GUARD) begin
                        hp6_cnt       <= 23'd0;
                        accept_armed  <= 1'b0;
                        flush_low_cnt <= 6'd0;
                        hp7_clear     <= 1'b1;
                        link_align_clear <= 1'b1;
                        state_q       <= ST_HP6;
                    end else begin
                        elec_cnt <= elec_cnt + 21'd1;
                    end
                end

                ST_HP6: begin
                    link_rx_enable <= 1'b1;
                    tx_d10_2       <= 1'b1;
                    link_tx_enable <= 1'b0;
                    tx_alignp      <= 1'b0;
                    rate_req       <= 1'b0;
                    phy_ready      <= 1'b0;

                    if (rx_elecidle || rst_busy_s) begin
                        // Idle/busy: unarmed, flush high, expiry only here.
                        accept_armed  <= 1'b0;
                        flush_low_cnt <= 6'd0;
                        if (hp6_term) begin
                            if (AUTO_LADDER_EN) begin
                                if (host_wins_more) begin
                                    // HOST_REWIN: re-arm the same tier.
                                    host_wins_exp <= host_wins_exp + 2'd1;
                                    hp6_cnt       <= 23'd0;
                                    hp7_clear     <= 1'b1;
                                    link_align_clear <= 1'b1;
                                    tx_d10_2      <= 1'b0;
                                    link_rx_enable <= 1'b0;
                                    link_tx_enable <= 1'b0;
                                    tx_alignp     <= 1'b0;
                                    phy_ready     <= 1'b0;
                                    accept_armed  <= 1'b0;
                                    flush_low_cnt <= 6'd0;
                                    rewin_cnt     <= 10'd0;
                                    state_q       <= ST_REWIN;
                                end else if (rate_above_lowest) begin
                                    // Last window: commit one lower tier.
                                    rate_q <= next_lower_tier(rate_q);
                                    host_wins_exp <= 2'd0;
                                    rate_done_low_seen <= 1'b0;
                                    hp6_cnt       <= 23'd0;
                                    hp7_clear     <= 1'b1;
                                    link_align_clear <= 1'b1;
                                    oob_stop      <= 1'b1;
                                    tx_d10_2      <= 1'b0;
                                    link_rx_enable <= 1'b0;
                                    link_tx_enable <= 1'b0;
                                    tx_alignp     <= 1'b0;
                                    phy_ready     <= 1'b0;
                                    accept_armed  <= 1'b0;
                                    flush_low_cnt <= 6'd0;
                                    state_q       <= ST_DROP;
                                end else begin
                                    host_wins_exp <= 2'd0;
                                    hp6_cnt       <= 23'd0;
                                    oob_stop      <= 1'b1;
                                    tx_d10_2      <= 1'b0;
                                    link_rx_enable <= 1'b0;
                                    link_tx_enable <= 1'b0;
                                    tx_alignp     <= 1'b0;
                                    phy_ready     <= 1'b0;
                                    accept_armed  <= 1'b0;
                                    flush_low_cnt <= 6'd0;
                                    state_q       <= ST_HP1;
                                end
                            end else begin
                                oob_stop      <= 1'b1;
                                tx_d10_2      <= 1'b0;
                                link_rx_enable <= 1'b0;
                                link_tx_enable <= 1'b0;
                                tx_alignp     <= 1'b0;
                                phy_ready     <= 1'b0;
                                accept_armed  <= 1'b0;
                                flush_low_cnt <= 6'd0;
                                state_q       <= ST_HP1;
                            end
                        end else if (hp6_cnt < hp6_cnt_term) begin
                            hp6_cnt <= hp6_cnt + 23'd1;
                        end
                    end else if (!accept_armed) begin
                        // Active unarmed: hold flush high and count consecutive
                        // active hp6_accept==0 cycles; arm on the 32nd.
                        if (hp6_accept) begin
                            flush_low_cnt <= 6'd0;
                        end else if (flush_low_cnt == ARM_LOW_CYCLES - 6'd1) begin
                            accept_armed  <= 1'b1;
                            flush_low_cnt <= ARM_LOW_CYCLES;
                        end else if (flush_low_cnt < ARM_LOW_CYCLES) begin
                            flush_low_cnt <= flush_low_cnt + 6'd1;
                        end
                        if (hp6_cnt < hp6_cnt_term)
                            hp6_cnt <= hp6_cnt + 23'd1;
                    end else if (accept_armed && hp6_accept && cdr_lock) begin
                        // Fresh pending pending + cdr_lock while active/armed:
                        // direct tier-free accept to HP7, no rate request.
                        dbg_accept     <= 1'b1;
                        rate_req       <= 1'b0;
                        tx_d10_2       <= 1'b0;
                        oob_stop       <= 1'b1;
                        hp7_clear      <= 1'b1;
                        link_tx_enable <= 1'b1;
                        tx_alignp      <= 1'b1;
                        state_q        <= ST_HP7;
                        hp7_cnt        <= 23'd0;
                        host_min16     <= 5'd0;
                        hp7_qualified_low_seen <= 1'b0;
                        hp7_qualified_d <= 1'b0;
                        accept_armed   <= 1'b0;
                        flush_low_cnt  <= 6'd0;
                    end else begin
                        // Armed waiting for fresh pending/cdr_lock: suppress
                        // expiry while active, saturating counter.
                        if (hp6_cnt < hp6_cnt_term)
                            hp6_cnt <= hp6_cnt + 23'd1;
                    end
                end

                ST_HP7: begin
                    link_rx_enable <= 1'b1;
                    link_tx_enable <= 1'b1;
                    tx_d10_2       <= 1'b0;
                    tx_alignp      <= 1'b1;
                    rate_req       <= 1'b0;

                    if (!hp7_qualified)
                        hp7_qualified_low_seen <= 1'b1;
                    if (hp7_sync_ok && host_min16 != 5'd16)
                        host_min16 <= host_min16 + 5'd1;

                    if (!rx_elecidle && hp7_sync_ok && host_min16 == 5'd16) begin
                        tx_alignp    <= 1'b0;
                        phy_ready    <= AUTO_LADDER_EN ? (rx_sync_valid & align_locked)
                                                       : rx_sync_valid;
                        hp8_cnt      <= 25'd0;
                        state_q      <= ST_HP8;
                    end else if (hp7_term) begin
                        dbg_hp7_timeout <= 1'b1;
                        if (AUTO_LADDER_EN) begin
                            if (host_wins_more) begin
                                host_wins_exp <= host_wins_exp + 2'd1;
                                hp6_cnt       <= 23'd0;
                                hp7_cnt       <= 23'd0;
                                hp7_clear     <= 1'b1;
                                link_align_clear <= 1'b1;
                                tx_alignp     <= 1'b0;
                                link_rx_enable <= 1'b0;
                                link_tx_enable <= 1'b0;
                                phy_ready     <= 1'b0;
                                accept_armed  <= 1'b0;
                                flush_low_cnt <= 6'd0;
                                rewin_cnt     <= 10'd0;
                                state_q       <= ST_REWIN;
                            end else if (rate_above_lowest) begin
                                rate_q <= next_lower_tier(rate_q);
                                rate_done_low_seen <= 1'b0;
                                host_wins_exp <= 2'd0;
                                hp7_cnt       <= 23'd0;
                                hp7_clear     <= 1'b1;
                                link_align_clear <= 1'b1;
                                oob_stop      <= 1'b1;
                                tx_alignp     <= 1'b0;
                                link_rx_enable <= 1'b0;
                                link_tx_enable <= 1'b0;
                                phy_ready     <= 1'b0;
                                accept_armed  <= 1'b0;
                                flush_low_cnt <= 6'd0;
                                state_q       <= ST_DROP;
                            end else begin
                                host_wins_exp <= 2'd0;
                                hp7_cnt       <= 23'd0;
                                oob_stop      <= 1'b1;
                                tx_alignp     <= 1'b0;
                                link_rx_enable <= 1'b0;
                                link_tx_enable <= 1'b0;
                                phy_ready     <= 1'b0;
                                accept_armed  <= 1'b0;
                                flush_low_cnt <= 6'd0;
                                state_q       <= ST_HP1;
                            end
                        end else begin
                            oob_stop      <= 1'b1;
                            tx_alignp     <= 1'b0;
                            link_rx_enable <= 1'b0;
                            link_tx_enable <= 1'b0;
                            phy_ready     <= 1'b0;
                            accept_armed  <= 1'b0;
                            flush_low_cnt <= 6'd0;
                            state_q       <= ST_HP1;
                        end
                    end else if (hp7_cnt < hp7_cnt_term) begin
                        hp7_cnt <= hp7_cnt + 23'd1;
                    end
                end

                ST_DROP: begin
                    link_rx_enable <= 1'b0;
                    link_tx_enable <= 1'b0;
                    tx_d10_2       <= 1'b0;
                    tx_alignp      <= 1'b0;
                    phy_ready      <= 1'b0;
                    rate_req       <= 1'b1;
                    host_tier_hi   <= 14'd0;
                    host_tier_lo   <= 12'd0;
                    if (!rate_done)
                        rate_done_low_seen <= 1'b1;
                    if (rate_done_low_seen && rate_done_rise) begin
                        rate_req       <= 1'b0;
                        dwell_cnt      <= 23'd0;
                        dwell_reached  <= 1'b0;
                        dwell_guard_reached <= 1'b0;
                        state_q        <= ST_DWELL;
                    end else if (drop_term) begin
                        rate_req <= 1'b0;
                        oob_stop <= 1'b1;
                        state_q  <= ST_HP1;
                    end
                end

                ST_DWELL: begin
                    link_rx_enable <= 1'b0;
                    link_tx_enable <= 1'b0;
                    tx_d10_2       <= 1'b0;
                    tx_alignp      <= 1'b0;
                    phy_ready      <= 1'b0;
                    rate_req       <= 1'b0;
                    if (dwell_now)
                        dwell_reached <= 1'b1;
                    if (dwell_guard_now)
                        dwell_guard_reached <= 1'b1;
                    if (dwell_exit_now) begin
                        oob_stop <= 1'b1;
                        state_q  <= ST_HP1;
                        dwell_reached <= 1'b0;
                        dwell_guard_reached <= 1'b0;
                    end else begin
                        dwell_cnt <= dwell_cnt + 23'd1;
                    end
                end

                ST_REWIN: begin
                    link_rx_enable <= 1'b0;
                    link_tx_enable <= 1'b0;
                    tx_d10_2       <= 1'b0;
                    tx_alignp      <= 1'b0;
                    phy_ready      <= 1'b0;
                    rate_req       <= 1'b0;
                    if ((rewin_cnt >= 10'd16 && !link_lock)
                        || rewin_cnt >= 10'd1023) begin
                        hp6_cnt       <= 23'd0;
                        accept_armed  <= 1'b0;
                        flush_low_cnt <= 6'd0;
                        state_q       <= ST_HP6;
                    end else if (rewin_cnt < 10'd1023) begin
                        rewin_cnt <= rewin_cnt + 10'd1;
                    end
                end

                ST_HP8: begin
                    link_rx_enable <= 1'b1;
                    link_tx_enable <= 1'b1;
                    tx_d10_2       <= 1'b0;
                    tx_alignp      <= 1'b0;
                    rate_req       <= 1'b0;
                    phy_ready      <= AUTO_LADDER_EN ? (rx_sync_valid & align_locked)
                                                     : rx_sync_valid;
                    if (align_loss_now) begin
                        if (hp8_term) begin
                            state_q        <= ST_HP1;
                            oob_stop       <= 1'b1;
                            link_rx_enable <= 1'b0;
                            link_tx_enable <= 1'b0;
                            phy_ready      <= 1'b0;
                            tx_alignp      <= 1'b0;
                            rate_req       <= 1'b0;
                            hp8_cnt        <= 25'd0;
                            accept_armed   <= 1'b0;
                            flush_low_cnt  <= 6'd0;
                            if (AUTO_LADDER_EN && rate_q != HIGHEST_TIER) begin
                                rate_q <= HIGHEST_TIER;
                                host_wins_exp <= 2'd0;
                                host_tier_hi  <= 14'd0;
                                host_tier_lo  <= 12'd0;
                            end
                        end else begin
                            hp8_cnt <= hp8_cnt + 25'd1;
                        end
                    end else begin
                        hp8_cnt <= 25'd0;
                    end
                end

                default: begin
                    state_q        <= ST_HP1;
                    rate_req       <= 1'b0;
                    tx_d10_2       <= 1'b0;
                    tx_alignp      <= 1'b0;
                    link_rx_enable <= 1'b0;
                    link_tx_enable <= 1'b0;
                    phy_ready      <= 1'b0;
                    accept_armed   <= 1'b0;
                    flush_low_cnt  <= 6'd0;
                end
            endcase
            end
        end
    end
end

// Width fit checks: elaboration guard for the timer widths.
initial begin
    if (HOST_WIN_LIMIT > 23'h7FFFFF)
        $error("HOST_WIN_LIMIT does not fit 23 bits");
    if (DWELL_LIMIT > 23'h7FFFFF)
        $error("DWELL_LIMIT does not fit 23 bits");
    if (ALIGN_LOSS_LIMIT > 25'h1FFFFFF)
        $error("ALIGN_LOSS_LIMIT does not fit 25 bits");
    if (23'd1_000_000 > 23'h7FFFFF)
        $error("fixed 1,000,000-cycle timeout does not fit 23 bits");
    if (HS_TIMEOUT_CYCLES > (HS_LAST + 21'd1))
        $error("handshake timeout constant inconsistent");
    if (host_tier_budget_for(LOWEST_TIER) > 26'h3FFFFFF)
        $error("host tier budget does not fit 26 bits");
    if (host_tier_budget_for(2'b01) > 26'h3FFFFFF)
        $error("3G host tier budget does not fit 26 bits");
    if (host_tier_budget_for(HIGHEST_TIER) > 26'h3FFFFFF)
        $error("6G host tier budget does not fit 26 bits");
end

endmodule
