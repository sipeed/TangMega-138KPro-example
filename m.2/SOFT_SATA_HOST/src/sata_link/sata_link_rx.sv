// sata_link_rx: SATA primitive detector (RX word clock domain).
//
// ALIGNP: K28.5, D10.2, D10.2, D27.3. The 8-symbol word can carry the
// 4-symbol primitive at any phase, and it may straddle two words, so a
// 16-symbol history (mid + new) is tested at the mid word's 8 starts with
// lookahead into the new word. A hit requires K28.5 with no K on the data
// symbols and no decoder/disparity error on the 4 symbols.
//
// Primitive schedulers:
//   * Phase-aware ALIGNP dword scheduler: four consecutive clean active
//     ALIGNP dword slots set locked/hp6_seen and the HP6 pending accept
//     together; idle/busy/electric-idle preserve partial phase runs while
//     flush clears pending and freezes runs.
//   * Gated phase-aware SYNCP dword scheduler: eight consecutive clean
//     scheduled SYNCP dwords (hp6_seen gated) latch sticky hp7_done.
//
// The phase-free match/alignp_hit/nonalignp_hit/sync_match/sync_hit wires
// and align_cnt/align_gray semantics are retained unchanged.

module sata_link_rx #(
    parameter [7:0]  CH_K285 = 8'hBC,
    parameter [7:0]  CH_D102 = 8'h4A,
    parameter [7:0]  CH_D273 = 8'h7B,
    parameter [7:0]  CH_K283 = 8'h7C,
    parameter [7:0]  CH_D214 = 8'h95,
    parameter [7:0]  CH_D215 = 8'hB5,
    parameter integer LOCK_STREAK = 4,
    parameter integer LOSS_WORDS  = 4096,
    parameter integer SYNC_LOSS_WORDS = 255,
    parameter integer HBA_RX_VALIDATE_EN = 0
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        enable,
    input  wire        clear_hp7,
    input  wire        clear_lock,
    input  wire        rst_busy,
    input  wire        rx_elecidle,
    input  wire        hp6_accept_flush,
    input  wire [87:0] rx_data,
    input  wire        rx_valid,
    output reg         locked,
    output reg  [7:0]  align_cnt,
    output reg  [3:0]  unlock_cnt,
    output wire [2:0]  state,
    output wire [7:0]  align_gray,
    output wire [3:0]  unlock_gray,
    output wire [2:0]  streak_dbg,
    output reg         hp7_done,
    output reg         sync_seen,
    output wire        hp6_accept_req,
    output wire        alignp_hit,
    output wire        nonalignp_hit,
    output wire        sync_hit,
    output reg         sync_valid_live
);

    // Symbol i of an incoming word, repacked as {dec, disp, K, byte}
    // (the PHY word is 8x10-bit at [10*i +: 10] plus dec_err at [80+i]).
    wire [87:0] win;
    genvar gi;
    generate
        for (gi = 0; gi < 8; gi = gi + 1) begin : g_win
            assign win[11*gi +: 11] = {rx_data[80+gi],
                                       rx_data[10*gi + 9],
                                       rx_data[10*gi + 8],
                                       rx_data[10*gi +: 8]};
        end
    endgenerate

    // History: [i*11 +: 11], i=0..7 = mid (previous word), i=8..15 = new.
    /* verilator lint_off UNUSEDSIGNAL */
    reg [175:0] hist;
    wire [175:0] hist_nxt = {win, hist[175:88]};

    wire [7:0] match, nonalign, sync_match;
    genvar gp;
    generate
        for (gp = 0; gp < 8; gp = gp + 1) begin : g_match
            wire [10:0] s0 = hist_nxt[11*gp   +: 11];
            wire [10:0] s1 = hist_nxt[11*(gp+1) +: 11];
            wire [10:0] s2 = hist_nxt[11*(gp+2) +: 11];
            wire [10:0] s3 = hist_nxt[11*(gp+3) +: 11];
            wire        d0 = s0[9] && !((HBA_RX_VALIDATE_EN != 0)
                                        && s0[8] && (s0[7:0] == CH_K283));
            wire        d1 = s1[9] && !((HBA_RX_VALIDATE_EN != 0)
                                        && s1[8] && (s1[7:0] == CH_K283));
            wire        d2 = s2[9] && !((HBA_RX_VALIDATE_EN != 0)
                                        && s2[8] && (s2[7:0] == CH_K283));
            wire        d3 = s3[9] && !((HBA_RX_VALIDATE_EN != 0)
                                        && s3[8] && (s3[7:0] == CH_K283));
            wire        noerr = !(|{s0[10], d0, s1[10], d1,
                                    s2[10], d2, s3[10], d3});
            assign match[gp] =  s0[8] && (s0[7:0] == CH_K285)
                             && !s1[8] && (s1[7:0] == CH_D102)
                             && !s2[8] && (s2[7:0] == CH_D102)
                             && !s3[8] && (s3[7:0] == CH_D273)
                             && noerr;
            assign nonalign[gp] =  s0[8] && (s0[7:0] == CH_K283)
                                && !s1[8] && !s2[8] && !s3[8]
                                && noerr;
            assign sync_match[gp] =  s0[8] && (s0[7:0] == CH_K283)
                                   && !s1[8] && (s1[7:0] == CH_D214)
                                   && !s2[8] && (s2[7:0] == CH_D215)
                                   && !s3[8] && (s3[7:0] == CH_D215)
                                   && noerr;
        end
    endgenerate

    wire hit        = rx_valid && (|match);
    assign sync_hit = rx_valid && (|sync_match);
    wire [3:0] non_cnt = {3'b0, nonalign[0]} + {3'b0, nonalign[1]}
                       + {3'b0, nonalign[2]} + {3'b0, nonalign[3]}
                       + {3'b0, nonalign[4]} + {3'b0, nonalign[5]}
                       + {3'b0, nonalign[6]} + {3'b0, nonalign[7]};

    assign alignp_hit    = hit;
    assign nonalignp_hit = rx_valid && (non_cnt != 4'd0);

    // -----------------------------------------------------------------------
    // Phase-aware scheduled dword primitives (distinct from retained witnesses)
    // -----------------------------------------------------------------------
    localparam [2:0] ST_IDLE = 3'd0,
                     ST_ACQ  = 3'd1,
                     ST_LOCK = 3'd2,
                     ST_LOST = 3'd3;
    localparam [12:0] LOSS_WORDS_M1 = LOSS_WORDS[12:0] - 13'd1;
    localparam [15:0] SYNC_LOSS_WORDS_M1 = SYNC_LOSS_WORDS[15:0] - 16'd1;

    reg [87:0] align_prev_word;
    reg        align_prev_valid;
    reg [11:0] align_run;       // [2:0] p0, [5:3] p1, [8:6] p2, [11:9] p3
    reg [3:0]  align_p_accept;  // per-phase pending bits

    reg [87:0] sync_prev_word;
    reg        sync_prev_valid;
    reg [15:0] host_sync_run;   // 4 bits per phase: [3:0]..[15:12]

    reg [2:0]  st;
    reg [12:0] since;
    reg [12:0] dead_cnt;
    reg        hp6_seen;
    reg [15:0] sync_gap;

    wire [175:0] alignp_hist_nxt = {win, align_prev_word};
    wire [175:0] sync_hist_nxt   = {win, sync_prev_word};

    wire [4:0] sched_alignp_dwin;
    wire [7:0] sched_alignp_dhist;
    wire [4:0] sched_sync_dwin;
    wire [7:0] sched_sync_dhist;
    /* verilator lint_on UNUSEDSIGNAL */

    genvar gapw, gaph, gsyw, gsyh;
    generate
        for (gapw = 0; gapw < 5; gapw = gapw + 1) begin : g_sched_alignp_win
            wire [10:0] s0 = win[11*gapw       +: 11];
            wire [10:0] s1 = win[11*(gapw+1)   +: 11];
            wire [10:0] s2 = win[11*(gapw+2)   +: 11];
            wire [10:0] s3 = win[11*(gapw+3)   +: 11];
            wire        d0 = s0[9] && !((HBA_RX_VALIDATE_EN != 0)
                                        && s0[8] && (s0[7:0] == CH_K283));
            wire        d1 = s1[9] && !((HBA_RX_VALIDATE_EN != 0)
                                        && s1[8] && (s1[7:0] == CH_K283));
            wire        d2 = s2[9] && !((HBA_RX_VALIDATE_EN != 0)
                                        && s2[8] && (s2[7:0] == CH_K283));
            wire        d3 = s3[9] && !((HBA_RX_VALIDATE_EN != 0)
                                        && s3[8] && (s3[7:0] == CH_K283));
            wire        noerr = !(|{s0[10], d0, s1[10], d1,
                                    s2[10], d2, s3[10], d3});
            assign sched_alignp_dwin[gapw] =
                   s0[8] && (s0[7:0] == CH_K285)
                && !s1[8] && (s1[7:0] == CH_D102)
                && !s2[8] && (s2[7:0] == CH_D102)
                && !s3[8] && (s3[7:0] == CH_D273)
                && noerr;
        end
        for (gaph = 0; gaph < 8; gaph = gaph + 1) begin : g_sched_alignp_hist
            wire [10:0] s0 = alignp_hist_nxt[11*gaph       +: 11];
            wire [10:0] s1 = alignp_hist_nxt[11*(gaph+1)   +: 11];
            wire [10:0] s2 = alignp_hist_nxt[11*(gaph+2)   +: 11];
            wire [10:0] s3 = alignp_hist_nxt[11*(gaph+3)   +: 11];
            wire        d0 = s0[9] && !((HBA_RX_VALIDATE_EN != 0)
                                        && s0[8] && (s0[7:0] == CH_K283));
            wire        d1 = s1[9] && !((HBA_RX_VALIDATE_EN != 0)
                                        && s1[8] && (s1[7:0] == CH_K283));
            wire        d2 = s2[9] && !((HBA_RX_VALIDATE_EN != 0)
                                        && s2[8] && (s2[7:0] == CH_K283));
            wire        d3 = s3[9] && !((HBA_RX_VALIDATE_EN != 0)
                                        && s3[8] && (s3[7:0] == CH_K283));
            wire        noerr = !(|{s0[10], d0, s1[10], d1,
                                    s2[10], d2, s3[10], d3});
            assign sched_alignp_dhist[gaph] =
                   s0[8] && (s0[7:0] == CH_K285)
                && !s1[8] && (s1[7:0] == CH_D102)
                && !s2[8] && (s2[7:0] == CH_D102)
                && !s3[8] && (s3[7:0] == CH_D273)
                && noerr;
        end
        for (gsyw = 0; gsyw < 5; gsyw = gsyw + 1) begin : g_sched_sync_win
            wire [10:0] s0 = win[11*gsyw       +: 11];
            wire [10:0] s1 = win[11*(gsyw+1)   +: 11];
            wire [10:0] s2 = win[11*(gsyw+2)   +: 11];
            wire [10:0] s3 = win[11*(gsyw+3)   +: 11];
            wire        d0 = s0[9] && !((HBA_RX_VALIDATE_EN != 0)
                                        && s0[8] && (s0[7:0] == CH_K283));
            wire        d1 = s1[9] && !((HBA_RX_VALIDATE_EN != 0)
                                        && s1[8] && (s1[7:0] == CH_K283));
            wire        d2 = s2[9] && !((HBA_RX_VALIDATE_EN != 0)
                                        && s2[8] && (s2[7:0] == CH_K283));
            wire        d3 = s3[9] && !((HBA_RX_VALIDATE_EN != 0)
                                        && s3[8] && (s3[7:0] == CH_K283));
            wire        noerr = !(|{s0[10], d0, s1[10], d1,
                                    s2[10], d2, s3[10], d3});
            assign sched_sync_dwin[gsyw] =
                   s0[8] && (s0[7:0] == CH_K283)
                && !s1[8] && (s1[7:0] == CH_D214)
                && !s2[8] && (s2[7:0] == CH_D215)
                && !s3[8] && (s3[7:0] == CH_D215)
                && noerr;
        end
        for (gsyh = 0; gsyh < 8; gsyh = gsyh + 1) begin : g_sched_sync_hist
            wire [10:0] s0 = sync_hist_nxt[11*gsyh       +: 11];
            wire [10:0] s1 = sync_hist_nxt[11*(gsyh+1)   +: 11];
            wire [10:0] s2 = sync_hist_nxt[11*(gsyh+2)   +: 11];
            wire [10:0] s3 = sync_hist_nxt[11*(gsyh+3)   +: 11];
            wire        d0 = s0[9] && !((HBA_RX_VALIDATE_EN != 0)
                                        && s0[8] && (s0[7:0] == CH_K283));
            wire        d1 = s1[9] && !((HBA_RX_VALIDATE_EN != 0)
                                        && s1[8] && (s1[7:0] == CH_K283));
            wire        d2 = s2[9] && !((HBA_RX_VALIDATE_EN != 0)
                                        && s2[8] && (s2[7:0] == CH_K283));
            wire        d3 = s3[9] && !((HBA_RX_VALIDATE_EN != 0)
                                        && s3[8] && (s3[7:0] == CH_K283));
            wire        noerr = !(|{s0[10], d0, s1[10], d1,
                                    s2[10], d2, s3[10], d3});
            assign sched_sync_dhist[gsyh] =
                   s0[8] && (s0[7:0] == CH_K283)
                && !s1[8] && (s1[7:0] == CH_D214)
                && !s2[8] && (s2[7:0] == CH_D215)
                && !s3[8] && (s3[7:0] == CH_D215)
                && noerr;
        end
    endgenerate

    wire sched_alignp_clean_word = (|sched_alignp_dwin)
                                   || (align_prev_valid
                                       && (|sched_alignp_dhist[7:5]));

    // -----------------------------------------------------------------------
    // G04 source-side phase-aware ALIGNP dword scheduler
    // Priority: reset/clear/disable > flush > rst_busy > rx_elecidle >
    //           active gap > active valid word.
    // -----------------------------------------------------------------------
    reg [11:0] align_run_nxt;
    reg [3:0]  align_p_accept_nxt;
    reg [87:0] align_prev_word_nxt;
    reg        align_prev_valid_nxt;
    reg        alignp_4th_event;

    always @* begin
        align_run_nxt         = align_run;
        align_p_accept_nxt    = align_p_accept;
        align_prev_word_nxt   = align_prev_word;
        align_prev_valid_nxt  = align_prev_valid;
        alignp_4th_event      = 1'b0;

        if (!rst_n || !enable || clear_hp7 || clear_lock) begin
            align_run_nxt        = 12'd0;
            align_p_accept_nxt   = 4'd0;
            align_prev_word_nxt  = 88'd0;
            align_prev_valid_nxt = 1'b0;
        end else if (hp6_accept_flush) begin
            // Flush clears pending/crossing lookahead and freezes align_run
            // (including active non-clean/gap branches).
            align_p_accept_nxt   = 4'd0;
            align_prev_word_nxt  = 88'd0;
            align_prev_valid_nxt = 1'b0;
        end else if (rst_busy) begin
            align_p_accept_nxt   = 4'd0;
            align_prev_word_nxt  = 88'd0;
            align_prev_valid_nxt = 1'b0;
        end else if (rx_elecidle) begin
            align_p_accept_nxt   = 4'd0;
            align_prev_word_nxt  = 88'd0;
            align_prev_valid_nxt = 1'b0;
        end else if (rx_valid) begin
            // p=0: current-word starts 0 then 4 (both wholly in W_n).
            if (sched_alignp_dwin[0]) begin
                if (align_run_nxt[2:0] >= (LOCK_STREAK[2:0] - 3'd1)) begin
                    align_p_accept_nxt[0] = 1'b1;
                    alignp_4th_event = 1'b1;
                    if (align_run_nxt[2:0] < LOCK_STREAK[2:0])
                        align_run_nxt[2:0] = align_run_nxt[2:0] + 3'd1;
                end else begin
                    align_run_nxt[2:0] = align_run_nxt[2:0] + 3'd1;
                end
            end else begin
                align_run_nxt[2:0] = 3'd0;
            end
            if (sched_alignp_dwin[4]) begin
                if (align_run_nxt[2:0] >= (LOCK_STREAK[2:0] - 3'd1)) begin
                    align_p_accept_nxt[0] = 1'b1;
                    alignp_4th_event = 1'b1;
                    if (align_run_nxt[2:0] < LOCK_STREAK[2:0])
                        align_run_nxt[2:0] = align_run_nxt[2:0] + 3'd1;
                end else begin
                    align_run_nxt[2:0] = align_run_nxt[2:0] + 3'd1;
                end
            end else begin
                align_run_nxt[2:0] = 3'd0;
            end

            // p=1: previous-word second slot (start 5) then current start 1.
            if (align_prev_valid) begin
                if (sched_alignp_dhist[5]) begin
                    if (align_run_nxt[5:3] >= (LOCK_STREAK[2:0] - 3'd1)) begin
                        align_p_accept_nxt[1] = 1'b1;
                        alignp_4th_event = 1'b1;
                        if (align_run_nxt[5:3] < LOCK_STREAK[2:0])
                            align_run_nxt[5:3] = align_run_nxt[5:3] + 3'd1;
                    end else begin
                        align_run_nxt[5:3] = align_run_nxt[5:3] + 3'd1;
                    end
                end else begin
                    align_run_nxt[5:3] = 3'd0;
                end
            end
            if (sched_alignp_dwin[1]) begin
                if (align_run_nxt[5:3] >= (LOCK_STREAK[2:0] - 3'd1)) begin
                    align_p_accept_nxt[1] = 1'b1;
                    alignp_4th_event = 1'b1;
                    if (align_run_nxt[5:3] < LOCK_STREAK[2:0])
                        align_run_nxt[5:3] = align_run_nxt[5:3] + 3'd1;
                end else begin
                    align_run_nxt[5:3] = align_run_nxt[5:3] + 3'd1;
                end
            end else begin
                align_run_nxt[5:3] = 3'd0;
            end

            // p=2: previous-word second slot (start 6) then current start 2.
            if (align_prev_valid) begin
                if (sched_alignp_dhist[6]) begin
                    if (align_run_nxt[8:6] >= (LOCK_STREAK[2:0] - 3'd1)) begin
                        align_p_accept_nxt[2] = 1'b1;
                        alignp_4th_event = 1'b1;
                        if (align_run_nxt[8:6] < LOCK_STREAK[2:0])
                            align_run_nxt[8:6] = align_run_nxt[8:6] + 3'd1;
                    end else begin
                        align_run_nxt[8:6] = align_run_nxt[8:6] + 3'd1;
                    end
                end else begin
                    align_run_nxt[8:6] = 3'd0;
                end
            end
            if (sched_alignp_dwin[2]) begin
                if (align_run_nxt[8:6] >= (LOCK_STREAK[2:0] - 3'd1)) begin
                    align_p_accept_nxt[2] = 1'b1;
                    alignp_4th_event = 1'b1;
                    if (align_run_nxt[8:6] < LOCK_STREAK[2:0])
                        align_run_nxt[8:6] = align_run_nxt[8:6] + 3'd1;
                end else begin
                    align_run_nxt[8:6] = align_run_nxt[8:6] + 3'd1;
                end
            end else begin
                align_run_nxt[8:6] = 3'd0;
            end

            // p=3: previous-word second slot (start 7) then current start 3.
            if (align_prev_valid) begin
                if (sched_alignp_dhist[7]) begin
                    if (align_run_nxt[11:9] >= (LOCK_STREAK[2:0] - 3'd1)) begin
                        align_p_accept_nxt[3] = 1'b1;
                        alignp_4th_event = 1'b1;
                        if (align_run_nxt[11:9] < LOCK_STREAK[2:0])
                            align_run_nxt[11:9] = align_run_nxt[11:9] + 3'd1;
                    end else begin
                        align_run_nxt[11:9] = align_run_nxt[11:9] + 3'd1;
                    end
                end else begin
                    align_run_nxt[11:9] = 3'd0;
                end
            end
            if (sched_alignp_dwin[3]) begin
                if (align_run_nxt[11:9] >= (LOCK_STREAK[2:0] - 3'd1)) begin
                    align_p_accept_nxt[3] = 1'b1;
                    alignp_4th_event = 1'b1;
                    if (align_run_nxt[11:9] < LOCK_STREAK[2:0])
                        align_run_nxt[11:9] = align_run_nxt[11:9] + 3'd1;
                end else begin
                    align_run_nxt[11:9] = align_run_nxt[11:9] + 3'd1;
                end
            end else begin
                align_run_nxt[11:9] = 3'd0;
            end

            align_prev_word_nxt  = win;
            align_prev_valid_nxt = 1'b1;
        end else begin
            // Active gap: clear runs/history, retain qualified pending.
            align_run_nxt        = 12'd0;
            align_prev_word_nxt  = 88'd0;
            align_prev_valid_nxt = 1'b0;
        end
    end

    // -----------------------------------------------------------------------
    // G13 gated phase-aware SYNCP dword scheduler
    // Priority: reset/clear/disable > rst_busy > rx_elecidle > active gap >
    //           active valid word; hp6_seen gates all counting.
    // -----------------------------------------------------------------------
    reg [15:0] host_sync_run_nxt;
    reg [87:0] sync_prev_word_nxt;
    reg        sync_prev_valid_nxt;
    reg        sync_clean_event;
    reg        sync_eighth_event;

    always @* begin
        host_sync_run_nxt    = host_sync_run;
        sync_prev_word_nxt   = sync_prev_word;
        sync_prev_valid_nxt  = sync_prev_valid;
        sync_clean_event     = 1'b0;
        sync_eighth_event    = 1'b0;

        if (!rst_n || !enable || clear_hp7 || clear_lock || !hp6_seen) begin
            host_sync_run_nxt    = 16'd0;
            sync_prev_word_nxt   = 88'd0;
            sync_prev_valid_nxt  = 1'b0;
        end else if (rst_busy) begin
            host_sync_run_nxt    = 16'd0;
            sync_prev_word_nxt   = 88'd0;
            sync_prev_valid_nxt  = 1'b0;
        end else if (rx_elecidle) begin
            // Electrical idle preserves partial run counters, clears lookahead.
            sync_prev_word_nxt   = 88'd0;
            sync_prev_valid_nxt  = 1'b0;
        end else if (!rx_valid) begin
            // Active gap clears all counters/history/lookahead.
            host_sync_run_nxt    = 16'd0;
            sync_prev_word_nxt   = 88'd0;
            sync_prev_valid_nxt  = 1'b0;
        end else begin
            // p=0: current-word starts 0 then 4.
            if (sched_sync_dwin[0]) begin
                sync_clean_event = 1'b1;
                if (host_sync_run_nxt[3:0] >= 4'd8)
                    host_sync_run_nxt[3:0] = 4'd8;
                else begin
                    host_sync_run_nxt[3:0] = host_sync_run_nxt[3:0] + 4'd1;
                    if (host_sync_run_nxt[3:0] == 4'd8)
                        sync_eighth_event = 1'b1;
                end
            end else begin
                host_sync_run_nxt[3:0] = 4'd0;
            end
            if (sched_sync_dwin[4]) begin
                sync_clean_event = 1'b1;
                if (host_sync_run_nxt[3:0] >= 4'd8)
                    host_sync_run_nxt[3:0] = 4'd8;
                else begin
                    host_sync_run_nxt[3:0] = host_sync_run_nxt[3:0] + 4'd1;
                    if (host_sync_run_nxt[3:0] == 4'd8)
                        sync_eighth_event = 1'b1;
                end
            end else begin
                host_sync_run_nxt[3:0] = 4'd0;
            end

            // p=1: previous-word second slot (start 5) then current start 1.
            if (sync_prev_valid) begin
                if (sched_sync_dhist[5]) begin
                    sync_clean_event = 1'b1;
                    if (host_sync_run_nxt[7:4] >= 4'd8)
                        host_sync_run_nxt[7:4] = 4'd8;
                    else begin
                        host_sync_run_nxt[7:4] = host_sync_run_nxt[7:4] + 4'd1;
                        if (host_sync_run_nxt[7:4] == 4'd8)
                            sync_eighth_event = 1'b1;
                    end
                end else begin
                    host_sync_run_nxt[7:4] = 4'd0;
                end
            end
            if (sched_sync_dwin[1]) begin
                sync_clean_event = 1'b1;
                if (host_sync_run_nxt[7:4] >= 4'd8)
                    host_sync_run_nxt[7:4] = 4'd8;
                else begin
                    host_sync_run_nxt[7:4] = host_sync_run_nxt[7:4] + 4'd1;
                    if (host_sync_run_nxt[7:4] == 4'd8)
                        sync_eighth_event = 1'b1;
                end
            end else begin
                host_sync_run_nxt[7:4] = 4'd0;
            end

            // p=2: previous-word second slot (start 6) then current start 2.
            if (sync_prev_valid) begin
                if (sched_sync_dhist[6]) begin
                    sync_clean_event = 1'b1;
                    if (host_sync_run_nxt[11:8] >= 4'd8)
                        host_sync_run_nxt[11:8] = 4'd8;
                    else begin
                        host_sync_run_nxt[11:8] = host_sync_run_nxt[11:8] + 4'd1;
                        if (host_sync_run_nxt[11:8] == 4'd8)
                            sync_eighth_event = 1'b1;
                    end
                end else begin
                    host_sync_run_nxt[11:8] = 4'd0;
                end
            end
            if (sched_sync_dwin[2]) begin
                sync_clean_event = 1'b1;
                if (host_sync_run_nxt[11:8] >= 4'd8)
                    host_sync_run_nxt[11:8] = 4'd8;
                else begin
                    host_sync_run_nxt[11:8] = host_sync_run_nxt[11:8] + 4'd1;
                    if (host_sync_run_nxt[11:8] == 4'd8)
                        sync_eighth_event = 1'b1;
                end
            end else begin
                host_sync_run_nxt[11:8] = 4'd0;
            end

            // p=3: previous-word second slot (start 7) then current start 3.
            if (sync_prev_valid) begin
                if (sched_sync_dhist[7]) begin
                    sync_clean_event = 1'b1;
                    if (host_sync_run_nxt[15:12] >= 4'd8)
                        host_sync_run_nxt[15:12] = 4'd8;
                    else begin
                        host_sync_run_nxt[15:12] = host_sync_run_nxt[15:12] + 4'd1;
                        if (host_sync_run_nxt[15:12] == 4'd8)
                            sync_eighth_event = 1'b1;
                    end
                end else begin
                    host_sync_run_nxt[15:12] = 4'd0;
                end
            end
            if (sched_sync_dwin[3]) begin
                sync_clean_event = 1'b1;
                if (host_sync_run_nxt[15:12] >= 4'd8)
                    host_sync_run_nxt[15:12] = 4'd8;
                else begin
                    host_sync_run_nxt[15:12] = host_sync_run_nxt[15:12] + 4'd1;
                    if (host_sync_run_nxt[15:12] == 4'd8)
                        sync_eighth_event = 1'b1;
                end
            end else begin
                host_sync_run_nxt[15:12] = 4'd0;
            end

            sync_prev_word_nxt  = win;
            sync_prev_valid_nxt = 1'b1;
        end
    end

    assign state = st;

    wire alignp_active_word = enable && !clear_hp7 && !clear_lock
                              && !hp6_accept_flush && !rst_busy
                              && !rx_elecidle && rx_valid;
    wire align_lock_event = alignp_4th_event
                            && ((st == ST_ACQ) || (st == ST_LOST));
    wire alignp_lock_loss = (st == ST_LOCK)
                            && ((rx_valid && alignp_active_word
                                 && !sched_alignp_clean_word
                                 && (since >= LOSS_WORDS_M1))
                                || (!rx_valid
                                    && (dead_cnt >= LOSS_WORDS_M1)));
    assign hp6_accept_req = |align_p_accept;

    always @(posedge clk) begin
        if (!rst_n) begin
            st                <= ST_IDLE;
            locked            <= 1'b0;
            hist              <= 176'b0;
            since             <= 13'd0;
            dead_cnt          <= 13'd0;
            align_cnt         <= 8'd0;
            unlock_cnt        <= 4'd0;
            hp6_seen          <= 1'b0;
            align_prev_word   <= 88'd0;
            align_prev_valid  <= 1'b0;
            align_run         <= 12'd0;
            align_p_accept    <= 4'd0;
            sync_prev_word    <= 88'd0;
            sync_prev_valid   <= 1'b0;
            host_sync_run     <= 16'd0;
        end else begin
            align_run        <= align_run_nxt;
            align_p_accept   <= align_p_accept_nxt;
            align_prev_word  <= align_prev_word_nxt;
            align_prev_valid <= align_prev_valid_nxt;
            host_sync_run    <= host_sync_run_nxt;
            sync_prev_word   <= sync_prev_word_nxt;
            sync_prev_valid  <= sync_prev_valid_nxt;

            if (!enable || clear_lock || (st == ST_IDLE))
                hist <= 176'b0;
            else if (rx_valid)
                hist <= hist_nxt;

            if (enable && st == ST_LOCK && !rx_valid) begin
                if (dead_cnt != LOSS_WORDS[12:0])
                    dead_cnt <= dead_cnt + 13'd1;
            end else if (rx_valid) begin
                dead_cnt <= 13'd0;
            end

            if (!enable || clear_lock) begin
                st         <= ST_IDLE;
                locked     <= 1'b0;
                since      <= 13'd0;
                dead_cnt   <= 13'd0;
                hp6_seen   <= 1'b0;
            end else begin
                case (st)
                    ST_IDLE: begin
                        locked   <= 1'b0;
                        since    <= 13'd0;
                        dead_cnt <= 13'd0;
                        hp6_seen <= 1'b0;
                        st       <= ST_ACQ;
                    end

                    ST_ACQ, ST_LOST: begin
                        if (align_lock_event) begin
                            locked   <= 1'b1;
                            hp6_seen <= 1'b1;
                            st       <= ST_LOCK;
                            since    <= 13'd0;
                            dead_cnt <= 13'd0;
                            if (align_cnt != 8'hFF)
                                align_cnt <= align_cnt + 8'd1;
                        end
                    end

                    ST_LOCK: begin
                        if (rx_valid) begin
                            if (hit && align_cnt != 8'hFF)
                                align_cnt <= align_cnt + 8'd1;
                            if (alignp_active_word) begin
                                if (sched_alignp_clean_word) begin
                                    since <= 13'd0;
                                end else if (since >= LOSS_WORDS_M1) begin
                                    locked <= 1'b0;
                                    since  <= 13'd0;
                                    st     <= ST_LOST;
                                    if (unlock_cnt != 4'hF)
                                        unlock_cnt <= unlock_cnt + 4'd1;
                                end else begin
                                    since <= since + 13'd1;
                                end
                            end
                        end else if (dead_cnt >= LOSS_WORDS_M1) begin
                            locked <= 1'b0;
                            since  <= 13'd0;
                            st     <= ST_LOST;
                            if (unlock_cnt != 4'hF)
                                unlock_cnt <= unlock_cnt + 4'd1;
                        end
                    end

                    default: begin
                        st       <= ST_IDLE;
                        locked   <= 1'b0;
                        since    <= 13'd0;
                        dead_cnt <= 13'd0;
                        hp6_seen <= 1'b0;
                    end
                endcase
            end
        end
    end

    // Sticky HP7 witnesses and live SYNCP witness.
    always @(posedge clk) begin
        if (!rst_n) begin
            hp7_done        <= 1'b0;
            sync_seen       <= 1'b0;
            sync_valid_live <= 1'b0;
            sync_gap        <= 16'd0;
        end else if (!enable || clear_hp7 || clear_lock) begin
            hp7_done        <= 1'b0;
            sync_seen       <= 1'b0;
            sync_valid_live <= 1'b0;
            sync_gap        <= 16'd0;
        end else begin
            if (sync_eighth_event)
                hp7_done <= 1'b1;
            if (sync_clean_event)
                sync_seen <= 1'b1;

            if (!locked || alignp_lock_loss) begin
                sync_valid_live <= 1'b0;
                sync_gap        <= 16'd0;
            end else if (sync_clean_event) begin
                if (hp6_seen && enable && !rst_busy && !rx_elecidle)
                    sync_valid_live <= 1'b1;
                sync_gap <= 16'd0;
            end else if (!rx_valid && !rst_busy && !rx_elecidle
                         && enable && hp6_seen) begin
                // Active rx_valid==0 gap (branch 4) clears live witness.
                sync_valid_live <= 1'b0;
                sync_gap        <= 16'd0;
            end else if (rx_valid && sync_valid_live && hp6_seen && enable
                         && !rst_busy && !rx_elecidle) begin
                if (sync_gap >= SYNC_LOSS_WORDS_M1) begin
                    sync_valid_live <= 1'b0;
                    sync_gap        <= 16'd0;
                end else begin
                    sync_gap <= sync_gap + 16'd1;
                end
            end
        end
    end

    wire [2:0] align_run_p0 = align_run[2:0];
    wire [2:0] align_run_p1 = align_run[5:3];
    wire [2:0] align_run_p2 = align_run[8:6];
    wire [2:0] align_run_p3 = align_run[11:9];
    wire [2:0] align_run_max01 = (align_run_p0 >= align_run_p1)
                               ? align_run_p0 : align_run_p1;
    wire [2:0] align_run_max23 = (align_run_p2 >= align_run_p3)
                               ? align_run_p2 : align_run_p3;
    assign streak_dbg  = (align_run_max01 >= align_run_max23)
                       ? align_run_max01 : align_run_max23;
    assign align_gray  = align_cnt  ^ (align_cnt  >> 1);
    assign unlock_gray = unlock_cnt ^ (unlock_cnt >> 1);

endmodule
