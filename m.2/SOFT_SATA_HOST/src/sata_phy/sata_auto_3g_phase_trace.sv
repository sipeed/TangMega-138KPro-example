// sata_auto_3g_phase_trace: optional sink-only ordered phase trace.
//
// Diagnostic-only observability for the first-3G phase and the table-12
// no-settle timeout. The module only observes existing controller/rate/OOB
// and read-only link-tap statuses; its sole output is the captured snapshot.
// No signal feeds back into negotiation/DRP/link/OOB paths.
//
// Snapshot layout (420 bits, three 140-bit pages):
//
// Page 0 = snapshot[139:0] - first-freeze capture:
//   [39:0]   freeze header:
//            [0] valid, [1] event_overflow, [2] phase_active_seen,
//            [5:3] freeze_cause, [9:6] frozen_state,
//            [11:10] frozen_expected, [13:12] frozen_programmed,
//            [14] cdr_lock_at_freeze, [15] word_align_at_freeze,
//            [16] signal_detect_at_freeze, [17] align_locked_at_freeze,
//            [18] host_rx_enable_at_freeze, [19] rate_error_at_freeze,
//            [22:20] link_rx_state_at_freeze,
//            [25:23] link_rx_streak_at_freeze,
//            [26] link_rx_valid_at_freeze,
//            [27] link_rx_decode_err_at_freeze,
//            [28] link_rx_tap_enable_at_freeze,
//            [29] rx_sync_valid_at_freeze,
//            [30] table12_commit_seen, [31] table12_settle_seen,
//            [32] table11_seen, [33] hp6_enter_seen,
//            [34] alignp_raw_seen, [35] alignp_qual_seen,
//            [36] accept_seen, [37] cdr_lock_seen,
//            [38] word_align_seen, [39] link_align_seen.
//   [139:40] 10-entry ring, entry i = [40+10*i +: 10]:
//            [4:0] event code (1..31, 0 = empty slot),
//            [9:5] saturating delta ticks (one tick = 256 drp_clk cycles).
//            Entry 0 is oldest and entry 9 is newest.
//
// Page 1 = snapshot[279:140] - phase-end summary (latched at phase end with
// _next semantics, i.e. including the phase-end-causing cycle):
//   [139]    F1  summary_valid
//   [138:137] F2-F3 end_cause: 01 lock, 10 table-11 fall, 11 expected-left-3G
//   [136]    F4  ln2r_at_freeze
//   [135]    F5  ln2r_at_end
//   [134]    F6  word_at_end
//   [133]    F7  cdr_at_end
//   [132]    F8  count_sat (C1 saturated at 255)
//   [131]    F9  sum_sat (dur_sum saturated at 2^20-1)
//   [130]    F10 dur_sat (a per-window duration counter reached 4095)
//   [129:122] C1  cdr_window_count
//   [121:114] C2  word_align_rise_count
//   [113:106] C3  alignp_unqual_rise_count
//   [105:98]  C4  alignp_qual_rise_count
//   [97:96]   C5  accept_count
//   [95:88]   C6  hp6_enter_count
//   [87:80]   C7  peer_cominit_count
//   [79:72]   C8  peer_comwake_count
//   [71:64]   C9  ln2_ready_rise_count
//   [63:56]   C10 ready_window_count
//   [55:44]   dur_first (12 ticks)
//   [43:32]   dur_min (12 ticks)
//   [31:20]   dur_max (12 ticks)
//   [19:0]    dur_sum (20 ticks, sat 2^20-1)
//
// Page 2 = snapshot[419:280] - phase-end tail/ring:
//   [139:125] reserved 0
//   [124]     event_overflow_at_end
//   [123:112] dur_tail2[1] (most recent completed window, ticks)
//   [111:100] dur_tail2[0] (previous completed window, ticks)
//   [99:0]    ring-at-end (newest-10 events at phase end)
//
// Event/freeze capture is in drp_clk. Inputs pass per-bit 2FF synchronizers;
// the link-phase tap bits are independent drp_clk-observed diagnostic
// levels, not an atomic rx_clk snapshot, so transitional combinations are
// possible. Two bundled-data/toggle transfers move the 140-bit block-0 and
// the 280-bit phase-end summary to clk. The console snapshot is zero until
// capture and holds until reset.
//
// Phase-end semantics:
// - Live machinery (prev regs, seen flags, ring, counters, duration engine)
//   runs until the phase-end latch; block-0 capture is freeze_now && !frozen.
// - phase_end_now = phase_active && !phase_end_latched &&
//   (hp8_success_pf || table11_commit || live_expected != 2'd1).
// - Event codes 12/13/14 are independent RISE edges of
//   unqual_now = raw_alignp && !align_locked,
//   qual_now   = raw_alignp &&  align_locked,
//   accept_evt = live_accept.
// - Per-window duration tick = 256 drp_clk cycles (2.048 us).
// - Saturation is always flagged (F8/F9/F10) or a documented terminal value;
//   nothing is silently capped.

module sata_auto_3g_phase_trace (
    input  wire         drp_clk,
    input  wire         drp_rst_n,
    input  wire         clk,
    input  wire         rst_n,

    // drp_clk-domain existing statuses/events (already synchronized)
    input  wire [3:0]   host_state,
    /* verilator lint_off UNUSEDSIGNAL */
    input  wire [31:0]  auto2_live,
    /* verilator lint_on UNUSEDSIGNAL */
    input  wire         table12_commit,
    input  wire         table11_commit,
    input  wire         host_rate_done,
    input  wire         host_alignp_pulse,
    input  wire         align_locked,
    input  wire         host_comreset,
    input  wire         host_comwake,
    input  wire         peer_cominit,
    input  wire         peer_comwake,
    input  wire         peer_rx_active,
    input  wire         cdr_lock,
    input  wire         rx_sync_valid,
    input  wire         link_align_drp,
    input  wire         host_link_rx_enable,
    input  wire         rate_error,

    // Inputs synchronized in this module (per-bit 2FF)
    input  wire         ln2_signal_detect,
    input  wire         ln2_ready,
    input  wire         phy_align_drp,
    input  wire [11:0]  link_phase_trace,

    output wire [419:0] snapshot
);

    localparam [3:0] ST_HP1  = 4'd0;
    localparam [3:0] ST_HP2B = 4'd3;
    localparam [3:0] ST_HP6  = 4'd9;
    localparam [3:0] ST_HP7  = 4'd11;
    localparam [3:0] ST_HP8  = 4'd12;
    localparam [3:0] ST_DROP = 4'd13;

    // -----------------------------------------------------------------------
    // Per-bit 2FF synchronizers for inputs originating outside drp_clk
    // -----------------------------------------------------------------------
    reg        sig_meta;
    reg        sig_sync;
    reg        ready_meta;
    reg        ready_sync;
    reg        word_meta;
    reg        word_sync;
    reg [11:0] tap_meta;
    reg [11:0] tap_sync;
    always @(posedge drp_clk or negedge drp_rst_n) begin
        if (!drp_rst_n) begin
            sig_meta   <= 1'b0;
            sig_sync   <= 1'b0;
            ready_meta <= 1'b0;
            ready_sync <= 1'b0;
            word_meta  <= 1'b0;
            word_sync  <= 1'b0;
            tap_meta   <= 12'd0;
            tap_sync   <= 12'd0;
        end else begin
            sig_meta   <= ln2_signal_detect;
            sig_sync   <= sig_meta;
            ready_meta <= ln2_ready;
            ready_sync <= ready_meta;
            word_meta  <= phy_align_drp;
            word_sync  <= word_meta;
            tap_meta   <= link_phase_trace;
            tap_sync   <= tap_meta;
        end
    end

    /* verilator lint_off UNUSEDSIGNAL */
    wire [1:0] tap_unused = tap_sync[11:10];
    /* verilator lint_on UNUSEDSIGNAL */
    wire       tap_rx_enable    = tap_sync[0];
    wire [2:0] tap_rx_state     = tap_sync[3:1];
    wire [2:0] tap_rx_streak    = tap_sync[6:4];
    wire       tap_locked       = tap_sync[7];
    wire       tap_valid        = tap_sync[8];
    wire       tap_decode_err   = tap_sync[9];

    wire [1:0] live_expected    = auto2_live[5:4];
    wire [1:0] live_programmed  = auto2_live[7:6];
    wire       live_raw_alignp  = auto2_live[12];
    wire       live_accept      = auto2_live[13];

    // -----------------------------------------------------------------------
    // drp_clk domain state
    // -----------------------------------------------------------------------
    reg         table12_seen;
    reg         settle_seen;
    reg         table11_seen;
    reg         phase_active;
    reg         phase_active_seen;
    reg         frozen;
    reg [3:0]   prev_state;
    reg         prev_host_cr;
    reg         prev_host_cw;
    reg         prev_peer_ci;
    reg         prev_peer_cw;
    reg         prev_peer_rx_active;
    reg         prev_cdr_lock;
    reg         prev_word_align;
    reg         prev_link_align;
    reg         prev_host_rx_enable;
    reg         prev_rate_error;
    reg         prev_rate_done;
    reg         prev_tap_locked;
    reg         prev_tap_enable;
    reg         prev_unqual;
    reg         prev_qual;
    reg         prev_accept;
    reg         prev_ready;
    reg         hp6_enter_seen;
    reg         alignp_raw_seen;
    reg         alignp_qual_seen;
    reg         accept_seen;
    reg         cdr_lock_seen;
    reg         word_align_seen;
    reg         link_align_seen;
    reg         valid_first_seen;
    reg         decode_err_first_seen;

    reg [99:0]  ring;
    reg         event_overflow;
    reg         have_event;
    reg [7:0]   tick_div;
    reg [4:0]   tick_count;

    reg [139:0] snap_drp;
    reg         cap_tgl;

    // Timing retime staging: the two snapshot loads
    // complete one drp_clk cycle after their triggers, sourced entirely
    // from registers; only the at-trigger comb fields below are staged.
    reg         freeze_d1;
    reg         phase_end_d1;
    reg [37:0]  header_r;
    reg [1:0]   end_cause_r;
    reg [2:0]   end_inputs_r;

    // Witness extension state
    reg [7:0]   c1_cdr_window;
    reg [7:0]   c2_word_rise;
    reg [7:0]   c3_unqual_rise;
    reg [7:0]   c4_qual_rise;
    reg [1:0]   c5_accept;
    reg [7:0]   c6_hp6_enter;
    reg [7:0]   c7_peer_cominit;
    reg [7:0]   c8_peer_comwake;
    reg [7:0]   c9_ready_rise;
    reg [7:0]   c10_ready_window;
    reg [7:0]   win_div;
    reg [11:0]  win_ticks;
    reg         ready_in_window;
    reg [11:0]  dur_first;
    reg [11:0]  dur_min;
    reg [11:0]  dur_max;
    reg [19:0]  dur_sum;
    reg [11:0]  dur_tail0;
    reg [11:0]  dur_tail1;
    reg         count_sat;
    reg         sum_sat;
    reg         dur_sat;
    reg         ln2r_at_freeze;
    reg         phase_end_latched;
    reg [279:0] snap2_drp;
    reg         cap2_tgl;

    wire raw_alignp = host_alignp_pulse || live_raw_alignp;
    wire unqual_now = raw_alignp && !align_locked;
    wire qual_now   = raw_alignp &&  align_locked;

    // Phase start and table commit/settle tracking (same first-3G definition
    // as the existing phase snapshot).
    wire phase_start_now = !frozen && !phase_active && table12_seen
                           && (live_expected == 2'd1);
    wire phase_log_en = phase_active || phase_start_now;

    wire table12_seen_next = table12_seen || table12_commit;
    wire settle_seen_next = settle_seen
                            || ((table12_seen || table12_commit)
                                && host_rate_done);
    wire table11_seen_next = table11_seen || table11_commit;
    wire phase_active_next = phase_active || phase_start_now;
    wire phase_active_seen_next = phase_active_seen || phase_start_now;

    // Shared state predecode (exact equality factors; no semantic change).
    wire host_hp1  = (host_state == ST_HP1);
    wire host_hp2b = (host_state == ST_HP2B);
    wire host_hp6  = (host_state == ST_HP6);
    wire host_hp7  = (host_state == ST_HP7);
    wire host_hp8  = (host_state == ST_HP8);
    wire host_drop = (host_state == ST_DROP);
    wire prev_hp1  = (prev_state == ST_HP1);
    wire prev_hp2b = (prev_state == ST_HP2B);
    wire prev_hp6  = (prev_state == ST_HP6);
    wire prev_hp7  = (prev_state == ST_HP7);
    wire prev_hp8  = (prev_state == ST_HP8);
    wire prev_drop = (prev_state == ST_DROP);

    // Freeze predicates mirror the existing snapshot module; captures are
    // entirely in drp_clk.  Causes 1..5 are gated by phase_active; cause 6 is
    // independent of phase_active and expected 3G.
    wire drop_restart_3g = phase_active && !frozen
                           && (live_expected == 2'd1)
                           && (prev_hp6 || prev_hp7 || prev_hp8)
                           && (host_drop || host_hp1 || host_hp2b);
    wire hp8_entry_3g = phase_active && !frozen
                        && (live_expected == 2'd1)
                        && host_hp8
                        && !prev_hp8
                        && rx_sync_valid && align_locked;
    wire table12_timeout = !frozen
                           && table12_seen && !settle_seen
                           && prev_drop && host_hp1;

    wire freeze_now = drop_restart_3g || hp8_entry_3g || table12_timeout;
    wire [2:0] drop_cause_now = prev_hp6 ? 3'd1 :
                                prev_hp7 ? 3'd2 :
                                prev_hp8 ? 3'd3 : 3'd0;
    wire [2:0] freeze_cause_now = drop_restart_3g ? drop_cause_now :
                                  hp8_entry_3g ? 3'd5 :
                                  table12_timeout ? 3'd6 : 3'd0;

    // Phase end (witness extension): decoupled from frozen so a lock or a
    // table-11 fall after an earlier freeze still terminates the summary.
    // hp8_success_pf mirrors hp8_entry_3g minus !frozen.
    wire hp8_success_pf = phase_active
                          && (live_expected == 2'd1)
                          && host_hp8
                          && !prev_hp8
                          && rx_sync_valid && align_locked;
    wire phase_end_now = phase_active && !phase_end_latched
                         && (hp8_success_pf || table11_commit
                             || (live_expected != 2'd1));
    wire [1:0] end_cause_now = hp8_success_pf ? 2'b01 :
                               table11_commit ? 2'b10 : 2'b11;

    // -----------------------------------------------------------------------
    // Non-freeze event selection: lowest-numbered code wins when multiple
    // conditions coincide in one cycle.
    // -----------------------------------------------------------------------
    wire hp6_enter  = host_hp6  && !prev_hp6;
    wire hp7_enter  = host_hp7  && !prev_hp7;
    wire hp8_enter  = host_hp8  && !prev_hp8;

    wire host_cr_evt     = host_comreset && !prev_host_cr;
    wire host_cw_evt     = host_comwake && !prev_host_cw;
    wire peer_ci_evt     = peer_cominit && !prev_peer_ci;
    wire peer_cw_evt     = peer_comwake && !prev_peer_cw;
    wire peer_rx_evt     = peer_rx_active && !prev_peer_rx_active;
    wire cdr_rise_evt    = cdr_lock && !prev_cdr_lock;
    wire cdr_fall_evt    = !cdr_lock && prev_cdr_lock;
    wire word_rise_evt   = word_sync && !prev_word_align;
    wire word_fall_evt   = !word_sync && prev_word_align;
    wire link_rise_evt   = link_align_drp && !prev_link_align;
    wire link_fall_evt   = !link_align_drp && prev_link_align;
    wire rxen_rise_evt   = host_link_rx_enable && !prev_host_rx_enable;
    wire rxen_fall_evt   = !host_link_rx_enable && prev_host_rx_enable;
    wire rerr_rise_evt   = rate_error && !prev_rate_error;
    wire rerr_fall_evt   = !rate_error && prev_rate_error;
    wire rdone_evt       = host_rate_done && !prev_rate_done;
    wire lrx_rise_evt    = tap_locked && !prev_tap_locked;
    wire lrx_fall_evt    = !tap_locked && prev_tap_locked;
    wire lrx_valid_evt   = tap_valid && !valid_first_seen;
    wire lrx_decerr_evt  = tap_decode_err && !decode_err_first_seen;
    wire tapen_rise_evt  = tap_rx_enable && !prev_tap_enable;
    wire tapen_fall_evt  = !tap_rx_enable && prev_tap_enable;
    // Witness edge semantics for codes 12/13/14 (independent edges).
    wire unqual_rise_evt = unqual_now && !prev_unqual;
    wire qual_rise_evt   = qual_now && !prev_qual;
    wire accept_evt      = live_accept && !prev_accept;
    wire ready_rise_evt  = ready_sync && !prev_ready;

    wire [31:1] evt_req;
    assign evt_req[1]  = phase_start_now;
    assign evt_req[2]  = host_cr_evt;
    assign evt_req[3]  = host_cw_evt;
    assign evt_req[4]  = peer_ci_evt;
    assign evt_req[5]  = peer_cw_evt;
    assign evt_req[6]  = peer_rx_evt;
    assign evt_req[7]  = 1'b0;
    assign evt_req[8]  = hp6_enter;
    assign evt_req[9]  = 1'b0;
    assign evt_req[10] = hp7_enter;
    assign evt_req[11] = hp8_enter;
    assign evt_req[12] = unqual_rise_evt;
    assign evt_req[13] = qual_rise_evt;
    assign evt_req[14] = accept_evt;
    assign evt_req[15] = cdr_rise_evt;
    assign evt_req[16] = cdr_fall_evt;
    assign evt_req[17] = word_rise_evt;
    assign evt_req[18] = word_fall_evt;
    assign evt_req[19] = link_rise_evt;
    assign evt_req[20] = link_fall_evt;
    assign evt_req[21] = rxen_rise_evt;
    assign evt_req[22] = rxen_fall_evt;
    assign evt_req[23] = rerr_rise_evt;
    assign evt_req[24] = rerr_fall_evt;
    assign evt_req[25] = rdone_evt;
    assign evt_req[26] = lrx_rise_evt;
    assign evt_req[27] = lrx_fall_evt;
    assign evt_req[28] = lrx_valid_evt;
    assign evt_req[29] = lrx_decerr_evt;
    assign evt_req[30] = tapen_rise_evt;
    assign evt_req[31] = tapen_fall_evt;

    // Direct first-seen event predicates (exact event_code_now == 28/29
    // under logged, non-freeze operation; lowest-numbered priority).
    wire first28_set = !phase_end_latched && phase_log_en && !freeze_now
                       && evt_req[28] && !(|evt_req[27:1]);
    wire first29_set = !phase_end_latched && phase_log_en && !freeze_now
                       && evt_req[29] && !(|evt_req[28:1]);

    wire [7:0] g0 = evt_req[8:1];
    wire [7:0] g1 = evt_req[16:9];
    wire [7:0] g2 = evt_req[24:17];
    wire [7:0] g3 = {1'b0, evt_req[31:25]};
    wire [3:0] g_any;
    assign g_any[0] = |g0;
    assign g_any[1] = |g1;
    assign g_any[2] = |g2;
    assign g_any[3] = |g3;
    wire any_event = g_any[0] | g_any[1] | g_any[2] | g_any[3];

    function [2:0] first8_offset;
        input [7:0] r;
        reg lo_any, hi_any;
        reg [1:0] lo_off, hi_off;
        begin
            lo_any = |r[3:0];
            hi_any = |r[7:4];
            lo_off = r[0] ? 2'd0 : r[1] ? 2'd1 : r[2] ? 2'd2 : 2'd3;
            hi_off = r[4] ? 2'd0 : r[5] ? 2'd1 : r[6] ? 2'd2 : 2'd3;
            first8_offset = lo_any ? {1'b0, lo_off}
                                   : hi_any ? {1'b1, hi_off} : 3'd7;
        end
    endfunction

    wire [4:0] event_code_now = !any_event ? 5'd0 :
        g_any[0] ? (5'd1  + {2'd0, first8_offset(g0)}) :
        g_any[1] ? (5'd9  + {2'd0, first8_offset(g1)}) :
        g_any[2] ? (5'd17 + {2'd0, first8_offset(g2)}) :
                   (5'd25 + {2'd0, first8_offset(g3)});

    // -----------------------------------------------------------------------
    // Tick/delta counter: one tick is 256 drp_clk cycles; the tick boundary
    // on the event edge is included in that event's delta.
    // -----------------------------------------------------------------------
    wire tick_boundary = (tick_div == 8'hFF);
    wire [4:0] tick_count_inc = (tick_count == 5'd31)
                                ? 5'd31
                                : (tick_count + {4'd0, tick_boundary});
    wire [4:0] event_delta = have_event ? tick_count_inc : 5'd0;

    // Post-freeze logging: freeze_now fires only once (it keeps !frozen), so
    // after the first freeze events log normally until the phase-end latch.
    wire log_event = !phase_end_latched
                     && (freeze_now || (phase_log_en && any_event));
    wire log_event_b0 = !phase_end_latched
                        && (freeze_now || (phase_log_en && any_event));
    wire log_event_b1 = !phase_end_latched
                        && (freeze_now || (phase_log_en && any_event));
    wire log_event_b2 = !phase_end_latched
                        && (freeze_now || (phase_log_en && any_event));
    wire log_event_b3 = !phase_end_latched
                        && (freeze_now || (phase_log_en && any_event));
    wire [4:0] log_code = freeze_now ? 5'd7 : event_code_now;
    wire [9:0] new_entry = {event_delta, log_code};
    wire [99:0] ring_shift = {new_entry, ring[99:10]};
    wire event_overflow_next = log_event
                               ? (event_overflow
                                  || (ring[9:0] != 10'd0))
                               : event_overflow;

    // Seen summary flags include current-cycle activity for freeze capture.
    wire hp6_enter_seen_next = hp6_enter_seen
                               || (phase_log_en && hp6_enter);
    wire alignp_raw_seen_next = alignp_raw_seen
                                || (phase_log_en && raw_alignp);
    wire alignp_qual_seen_next = alignp_qual_seen
                                 || (phase_log_en && raw_alignp
                                     && align_locked);
    wire accept_seen_next = accept_seen
                            || (phase_log_en && live_accept);
    wire cdr_lock_seen_next = cdr_lock_seen
                              || (phase_log_en && cdr_lock);
    wire word_align_seen_next = word_align_seen
                                || (phase_log_en && word_sync);
    wire link_align_seen_next = link_align_seen
                                || (phase_log_en && link_align_drp);

    // Header assembled for the freeze capture cycle including current-cycle
    // levels and summary flags.  header_r stages [39:2] at freeze_now; the
    // [1] overflow and [0] valid bits come from registers at the delayed
    // load (D3 retime) and are therefore not staged.
    wire [39:0] header_capture = {
        link_align_seen_next,        // [39]
        word_align_seen_next,        // [38]
        cdr_lock_seen_next,          // [37]
        accept_seen_next,            // [36]
        alignp_qual_seen_next,       // [35]
        alignp_raw_seen_next,        // [34]
        hp6_enter_seen_next,         // [33]
        table11_seen_next,           // [32]
        settle_seen_next,            // [31]
        table12_seen_next,           // [30]
        rx_sync_valid,               // [29]
        tap_rx_enable,               // [28]
        tap_decode_err,              // [27]
        tap_valid,                   // [26]
        tap_rx_streak,               // [25:23]
        tap_rx_state,                // [22:20]
        rate_error,                  // [19]
        host_link_rx_enable,         // [18]
        align_locked,                // [17]
        sig_sync,                    // [16]
        word_sync,                   // [15]
        cdr_lock,                    // [14]
        live_programmed,             // [13:12]
        live_expected,               // [11:10]
        host_state,                  // [9:6]
        freeze_cause_now,            // [5:3]
        phase_active_seen_next,      // [2]
        event_overflow_next,         // [1]
        1'b1                         // [0] valid set on capture
    };

    // ring_next feeds the ring register; the snapshot loads sample the
    // ring register one cycle after the trigger (D3 retime), which is
    // bit-identical to sampling ring_next on the trigger cycle.

    // -----------------------------------------------------------------------
    // Witness extension: phase-full counters and duration engine (combinational
    // _next values; registered below; the phase-end latch uses these _next
    // values so the phase-end-causing cycle is included).
    // -----------------------------------------------------------------------
    wire win_boundary = (win_div == 8'hFF);
    wire dur_sat_now  = cdr_lock && (win_ticks == 12'd4095);
    wire win_commit   = phase_log_en && cdr_fall_evt;
    wire first_window = (c1_cdr_window == 8'd0);

    wire [7:0]  c1_next  = (c1_cdr_window == 8'd255)
                           ? c1_cdr_window
                           : c1_cdr_window + {7'd0, win_commit};
    wire        count_sat_next = count_sat
                                 || (win_commit && (c1_cdr_window == 8'd255));
    wire [7:0]  c2_next  = (c2_word_rise == 8'd255)
                           ? c2_word_rise
                           : c2_word_rise + {7'd0, (phase_log_en
                                                    && word_rise_evt)};
    wire [7:0]  c3_next  = (c3_unqual_rise == 8'd255)
                           ? c3_unqual_rise
                           : c3_unqual_rise + {7'd0, (phase_log_en
                                                      && unqual_rise_evt)};
    wire [7:0]  c4_next  = (c4_qual_rise == 8'd255)
                           ? c4_qual_rise
                           : c4_qual_rise + {7'd0, (phase_log_en
                                                    && qual_rise_evt)};
    wire [1:0]  c5_next  = (c5_accept == 2'd3)
                           ? c5_accept
                           : c5_accept + {1'b0, (phase_log_en && accept_evt)};
    wire [7:0]  c6_next  = (c6_hp6_enter == 8'd255)
                           ? c6_hp6_enter
                           : c6_hp6_enter + {7'd0, (phase_log_en
                                                    && hp6_enter)};
    wire [7:0]  c7_next  = (c7_peer_cominit == 8'd255)
                           ? c7_peer_cominit
                           : c7_peer_cominit + {7'd0, (phase_log_en
                                                       && peer_ci_evt)};
    wire [7:0]  c8_next  = (c8_peer_comwake == 8'd255)
                           ? c8_peer_comwake
                           : c8_peer_comwake + {7'd0, (phase_log_en
                                                       && peer_cw_evt)};
    wire [7:0]  c9_next  = (c9_ready_rise == 8'd255)
                           ? c9_ready_rise
                           : c9_ready_rise + {7'd0, (phase_log_en
                                                     && ready_rise_evt)};
    wire [7:0]  c10_next = (c10_ready_window == 8'd255)
                           ? c10_ready_window
                           : c10_ready_window + {7'd0, (win_commit
                                                        && ready_in_window)};

    // Boundary-inclusive commit: a window ending exactly on a 256-cycle
    // boundary (win_div == 8'hFF on the commit edge) includes that final
    // tick; the value saturates at 4095 (flagged lower bound, F10).
    wire [11:0] dur_commit = (win_ticks == 12'd4095)
                              ? 12'd4095
                              : win_ticks + {11'd0, win_boundary};
    wire dur_commit_is_4095 = (win_ticks == 12'd4095)
                              || (win_boundary && (win_ticks == 12'd4094));
    wire        dur_sat_commit = win_commit && dur_commit_is_4095;
    wire [11:0] dur_first_next = (win_commit && first_window)
                                 ? dur_commit : dur_first;

    // Exact comparison identities for sat_inc(a) = min(a+1,4095):
    //   sat_inc(a) < b  <=> (a < b) && (a != b-1)
    //   sat_inc(a) > b  <=> (a >= b) && !(a==4095 && b==4095)
    wire min_lt0    = (win_ticks <  dur_min);
    wire min_inc_lt = min_lt0 && (win_ticks != (dur_min - 12'd1));
    wire dur_min_lt = win_boundary ? min_inc_lt : min_lt0;
    wire max_gt0    = (win_ticks >  dur_max);
    wire max_inc_gt = (win_ticks >= dur_max)
                      && !((&win_ticks) && (&dur_max));
    wire dur_max_gt = win_boundary ? max_inc_gt : max_gt0;
    wire dur_min_take = win_commit && (first_window || dur_min_lt);
    wire dur_max_take = win_commit && (first_window || dur_max_gt);

    wire [20:0] dur_sum_add  = {1'b0, dur_sum} + {9'd0, dur_commit};
    wire [19:0] dur_sum_next = !win_commit ? dur_sum :
                               dur_sum_add[20] ? 20'hFFFFF : dur_sum_add[19:0];
    wire        sum_sat_next = sum_sat
                               || (win_commit && dur_sum_add[20]);
    wire [11:0] dur_tail1_next = win_commit ? dur_commit : dur_tail1;
    wire [11:0] dur_tail0_next = win_commit ? dur_tail1 : dur_tail0;
    wire        dur_sat_next = dur_sat || dur_sat_now || dur_sat_commit;

    always @(posedge drp_clk or negedge drp_rst_n) begin
        if (!drp_rst_n) begin
            table12_seen         <= 1'b0;
            settle_seen          <= 1'b0;
            table11_seen         <= 1'b0;
            phase_active         <= 1'b0;
            phase_active_seen    <= 1'b0;
            frozen               <= 1'b0;
            prev_state           <= 4'd0;
            prev_host_cr         <= 1'b0;
            prev_host_cw         <= 1'b0;
            prev_peer_ci         <= 1'b0;
            prev_peer_cw         <= 1'b0;
            prev_peer_rx_active  <= 1'b0;
            prev_cdr_lock        <= 1'b0;
            prev_word_align      <= 1'b0;
            prev_link_align      <= 1'b0;
            prev_host_rx_enable  <= 1'b0;
            prev_rate_error      <= 1'b0;
            prev_rate_done       <= 1'b0;
            prev_tap_locked      <= 1'b0;
            prev_tap_enable      <= 1'b0;
            prev_unqual          <= 1'b0;
            prev_qual            <= 1'b0;
            prev_accept          <= 1'b0;
            prev_ready           <= 1'b0;
            hp6_enter_seen       <= 1'b0;
            alignp_raw_seen      <= 1'b0;
            alignp_qual_seen     <= 1'b0;
            accept_seen          <= 1'b0;
            cdr_lock_seen        <= 1'b0;
            word_align_seen      <= 1'b0;
            link_align_seen      <= 1'b0;
            valid_first_seen     <= 1'b0;
            decode_err_first_seen <= 1'b0;
            ring                 <= 100'd0;
            event_overflow       <= 1'b0;
            have_event           <= 1'b0;
            tick_div             <= 8'd0;
            tick_count           <= 5'd0;
            snap_drp             <= 140'd0;
            cap_tgl              <= 1'b0;
            freeze_d1            <= 1'b0;
            phase_end_d1         <= 1'b0;
            header_r             <= 38'd0;
            end_cause_r          <= 2'd0;
            end_inputs_r         <= 3'd0;
            c1_cdr_window        <= 8'd0;
            c2_word_rise         <= 8'd0;
            c3_unqual_rise       <= 8'd0;
            c4_qual_rise         <= 8'd0;
            c5_accept            <= 2'd0;
            c6_hp6_enter         <= 8'd0;
            c7_peer_cominit      <= 8'd0;
            c8_peer_comwake      <= 8'd0;
            c9_ready_rise        <= 8'd0;
            c10_ready_window     <= 8'd0;
            win_div              <= 8'd0;
            win_ticks            <= 12'd0;
            ready_in_window      <= 1'b0;
            dur_first            <= 12'd0;
            dur_min              <= 12'd0;
            dur_max              <= 12'd0;
            dur_sum              <= 20'd0;
            dur_tail0            <= 12'd0;
            dur_tail1            <= 12'd0;
            count_sat            <= 1'b0;
            sum_sat              <= 1'b0;
            dur_sat              <= 1'b0;
            ln2r_at_freeze       <= 1'b0;
            phase_end_latched    <= 1'b0;
            snap2_drp            <= 280'd0;
            cap2_tgl             <= 1'b0;
        end else begin
            // D3 retime: delayed snapshot loads fire one cycle after their
            // triggers and must run even when phase_end_latched is already
            // set (phase_end_d1 follows the latch by construction).  The
            // ring register here holds all events up to and including the
            // trigger-cycle event, and the counter/duration/flag registers
            // hold the at-trigger _next values; a pending delayed load is
            // cancelled by drp_rst_n like any other state.
            freeze_d1    <= 1'b0;
            phase_end_d1 <= 1'b0;
            if (freeze_d1) begin
                snap_drp <= {ring, header_r, event_overflow, 1'b1};
                cap_tgl  <= ~cap_tgl;
            end
            if (phase_end_d1) begin
                snap2_drp <= {
                    15'd0,                  // [279:265] reserved
                    event_overflow,         // [264]
                    dur_tail1,              // [263:252]
                    dur_tail0,              // [251:240]
                    ring,                   // [239:140]
                    // page 1 [139:0]
                    1'b1,                   // [139] F1 summary_valid
                    end_cause_r,            // [138:137] F2-F3
                    ln2r_at_freeze,         // [136] F4
                    end_inputs_r,           // [135:133] F5-F7
                    count_sat,              // [132] F8
                    sum_sat,                // [131] F9
                    dur_sat,                // [130] F10
                    c1_cdr_window,          // [129:122]
                    c2_word_rise,           // [121:114]
                    c3_unqual_rise,         // [113:106]
                    c4_qual_rise,           // [105:98]
                    c5_accept,              // [97:96]
                    c6_hp6_enter,           // [95:88]
                    c7_peer_cominit,        // [87:80]
                    c8_peer_comwake,        // [79:72]
                    c9_ready_rise,          // [71:64]
                    c10_ready_window,       // [63:56]
                    dur_first,              // [55:44]
                    dur_min,                // [43:32]
                    dur_max,                // [31:20]
                    dur_sum                 // [19:0]
                };
                cap2_tgl <= ~cap2_tgl;
            end
            if (!phase_end_latched) begin
            prev_state          <= host_state;
            prev_host_cr        <= host_comreset;
            prev_host_cw        <= host_comwake;
            prev_peer_ci        <= peer_cominit;
            prev_peer_cw        <= peer_comwake;
            prev_peer_rx_active <= peer_rx_active;
            prev_cdr_lock       <= cdr_lock;
            prev_word_align     <= word_sync;
            prev_link_align     <= link_align_drp;
            prev_host_rx_enable <= host_link_rx_enable;
            prev_rate_error     <= rate_error;
            prev_rate_done      <= host_rate_done;
            prev_tap_locked     <= tap_locked;
            prev_tap_enable     <= tap_rx_enable;
            prev_unqual         <= unqual_now;
            prev_qual           <= qual_now;
            prev_accept         <= live_accept;
            prev_ready          <= ready_sync;

            table12_seen      <= table12_seen_next;
            settle_seen       <= settle_seen_next;
            table11_seen      <= table11_seen_next;
            phase_active      <= phase_active_next;
            phase_active_seen <= phase_active_seen_next;
            hp6_enter_seen    <= hp6_enter_seen_next;
            alignp_raw_seen   <= alignp_raw_seen_next;
            alignp_qual_seen  <= alignp_qual_seen_next;
            accept_seen       <= accept_seen_next;
            cdr_lock_seen     <= cdr_lock_seen_next;
            word_align_seen   <= word_align_seen_next;
            link_align_seen   <= link_align_seen_next;

            if (first28_set)
                valid_first_seen <= 1'b1;
            if (first29_set)
                decode_err_first_seen <= 1'b1;

            if (log_event_b0) ring[24:0]  <= ring_shift[24:0];
            if (log_event_b1) ring[49:25] <= ring_shift[49:25];
            if (log_event_b2) ring[74:50] <= ring_shift[74:50];
            if (log_event_b3) ring[99:75] <= ring_shift[99:75];

            if (log_event) begin
                event_overflow <= event_overflow_next;
                have_event     <= 1'b1;
                tick_div       <= 8'd0;
                tick_count     <= 5'd0;
            end else if (tick_boundary) begin
                tick_div   <= 8'd0;
                tick_count <= tick_count_inc;
            end else begin
                tick_div <= tick_div + 8'd1;
            end

            if (freeze_now) begin
                // D3 retime: stage the at-freeze header fields and pulse
                // the delayed load; the snapshot completes next cycle.
                header_r       <= header_capture[39:2];
                freeze_d1      <= 1'b1;
                frozen         <= 1'b1;
                ln2r_at_freeze <= ready_sync;
            end

            // Witness extension: counters, duration engine, phase-end latch.
            c1_cdr_window    <= c1_next;
            c2_word_rise     <= c2_next;
            c3_unqual_rise   <= c3_next;
            c4_qual_rise     <= c4_next;
            c5_accept        <= c5_next;
            c6_hp6_enter     <= c6_next;
            c7_peer_cominit  <= c7_next;
            c8_peer_comwake  <= c8_next;
            c9_ready_rise    <= c9_next;
            c10_ready_window <= c10_next;
            count_sat        <= count_sat_next;
            sum_sat          <= sum_sat_next;
            dur_sat          <= dur_sat_next;
            dur_first        <= dur_first_next;
            if (dur_min_take) dur_min <= dur_commit;
            if (dur_max_take) dur_max <= dur_commit;
            dur_sum          <= dur_sum_next;
            dur_tail0        <= dur_tail0_next;
            dur_tail1        <= dur_tail1_next;

            // Per-window tick chain (independent of the event-delta chain).
            if (cdr_rise_evt) begin
                win_div         <= 8'd0;
                win_ticks       <= 12'd0;
                ready_in_window <= ready_sync;
            end else if (cdr_lock) begin
                ready_in_window <= ready_in_window || ready_sync;
                if (win_boundary) begin
                    win_div   <= 8'd0;
                    win_ticks <= win_ticks
                                 + {11'd0, (win_ticks != 12'd4095)};
                end else begin
                    win_div <= win_div + 8'd1;
                end
            end

            if (phase_end_now) begin
                // D3 retime: stage the at-end comb fields and pulse the
                // delayed load; the summary completes next cycle from
                // register values (the at-end _next values).
                phase_end_latched <= 1'b1;
                end_cause_r       <= end_cause_now;
                end_inputs_r      <= {ready_sync, word_sync, cdr_lock};
                phase_end_d1      <= 1'b1;
            end
        end
        end
    end

    // -----------------------------------------------------------------------
    // Console clk domain: bundled-data/toggle captures.  snap_clk and
    // snap2_clk stay zero until their first complete capture and then hold
    // until reset.
    // -----------------------------------------------------------------------
    reg         cons_sync1;
    reg         cons_sync2;
    reg         cons_sync3;
    reg [139:0] snap_clk;
    reg         cons2_sync1;
    reg         cons2_sync2;
    reg         cons2_sync3;
    reg [279:0] snap2_clk;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cons_sync1  <= 1'b0;
            cons_sync2  <= 1'b0;
            cons_sync3  <= 1'b0;
            snap_clk    <= 140'd0;
            cons2_sync1 <= 1'b0;
            cons2_sync2 <= 1'b0;
            cons2_sync3 <= 1'b0;
            snap2_clk   <= 280'd0;
        end else begin
            cons_sync1 <= cap_tgl;
            cons_sync2 <= cons_sync1;
            cons_sync3 <= cons_sync2;
            if (cons_sync2 ^ cons_sync3)
                snap_clk <= snap_drp;
            cons2_sync1 <= cap2_tgl;
            cons2_sync2 <= cons2_sync1;
            cons2_sync3 <= cons2_sync2;
            if (cons2_sync2 ^ cons2_sync3)
                snap2_clk <= snap2_drp;
        end
    end

    assign snapshot = {snap2_clk, snap_clk};

endmodule
