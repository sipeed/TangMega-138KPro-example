// sata_host_phy_adapter: host PHY-init adapter around sata_host_phy_init.
//
// The controller (sata_host_phy_init) owns the HP1..HP8/REWIN/DROP/DWELL
// order, the host window/dwell ladder and the fixed/AUTO mode selection.
// This adapter pins the controller's initial/highest tier and supplies the
// integration seams the PHY top needs:
//
//   * debug-only raw ALIGNP pulse observation (not controller acceptance),
//   * the tier-free pending/clean/status handshake to the controller, and
//   * a drop-only rate-transition sequencer request (seq_start/seq_table_id)
//     plus a proxy busy/valid -> rate_done completion handshake.
//
// Asynchronous signal recovery is not supported in this design.

module sata_host_phy_adapter #(
    parameter integer EXPECTED_TIER = 2,
    parameter integer LOWEST_TIER = 0,
    parameter integer BOOT_REPLAY_1P5 = 0,
    parameter integer BOOT_TABLE = 2,
    parameter integer TIER6_TABLE = 7,
    parameter integer CLK_MHZ = 125,
    parameter bit AUTO_LADDER_EN = 1'b0,
    parameter integer HOST_WIN_US = 60000,
    parameter integer DWELL_US = 20000,
    parameter integer ALIGN_LOSS_US = 134218,
    parameter bit PROXY_EPOCH_CHECK = 1'b0
)(
    input  wire        clk,
    input  wire        rst_n,
    input  wire        start,

    input  wire        rx_cominit,
    input  wire        rx_comwake,
    input  wire        rx_active,

    input  wire        alignp_pulse,
    input  wire        align_locked,
    input  wire        hp7_qualified,
    input  wire        hp6_accept,
    input  wire        alignp_clean_level,
    input  wire        cdr_lock,
    input  wire        link_lock,
    input  wire        rx_elecidle,
    input  wire        rst_busy_s,
    input  wire [1:0]  fast_measured_tier,
    input  wire        fast_measured_valid,
    input  wire        fast_measured_stb,
    input  wire        rx_sync_valid,

    input  wire        oob_done,
    input  wire        proxy_busy,
    input  wire        proxy_valid,
    input  wire [7:0]  proxy_epoch,
    input  wire        seq_commit,
    input  wire        seq_error,
    input  wire        phy_ready_gate,

    output wire        oob_comreset,
    output wire        oob_comwake,
    output wire        oob_stop,
    output wire        link_rx_enable,
    output wire        link_tx_enable,
    output wire        tx_d10_2,
    output wire        tx_alignp,
    output wire        hp7_clear,
    output wire        hp6_accept_flush,
    output wire        link_align_clear,
    output wire        seq_start,
    output wire [3:0]  seq_table_id,
    output wire [3:0]  dbg_state,
    output wire [3:0]  state_now,
    output wire        dbg_boot_done,
    output wire        dbg_boot_active,
    output wire [1:0]  dbg_expected,
    output wire [95:0] dbg_auto,
    output wire        rate_done,
    output wire        phy_ready
);

    localparam [1:0] TIER_1P5 = 2'd0;
    localparam [1:0] TIER_3G  = 2'd1;
    localparam [1:0] TIER_6G  = 2'd2;

    localparam [3:0] ST_DROP = 4'd13;

    // The image starts at this tier and may descend one tier at a time.
    localparam [1:0] FIXED_TIER = EXPECTED_TIER[1:0];

    reg  [1:0] auto_tier_q;
    reg  [7:0] req_epoch_q;
    reg  [1:0] req_tier_q;
    reg        req_epoch_valid;
    reg        rate_applied_q;
    // New-ST_DROP entry/deferred-issue gap before the request issues.
    wire       ctl_drop_gap;
    // Live readiness: the settle-qualified completion latched, and the proxy
    // still reports TX ready/PLL lock/TX clock alive (not busy, not failed).
    // The level is not a link-lock or a raw DRP-ack witness.  It is gated off
    // through the new-ST_DROP gap until the request is issued.
    wire       rate_ready_comb = rate_applied_q && proxy_valid && !ctl_drop_gap;
    reg        rate_ready_q;
    wire       rate_ready = rate_ready_q && !ctl_drop_gap;

    wire        ctl_rate_req;
    wire [1:0]  ctl_rate_tier;
    wire        ctl_phy_ready;
    wire        ctl_accept;
    wire        ctl_hp7_timeout;

    reg        boot_done_q;
    wire        ctl_start = start && (BOOT_REPLAY_1P5 == 0 || boot_done_q);

    sata_host_phy_init #(
        .CLK_MHZ(CLK_MHZ),
        .LOWEST_TIER(LOWEST_TIER[1:0]),
        .HIGHEST_TIER(FIXED_TIER),
        .AUTO_LADDER_EN(AUTO_LADDER_EN),
        .HOST_WIN_US(HOST_WIN_US),
        .DWELL_US(DWELL_US),
        .ALIGN_LOSS_US(ALIGN_LOSS_US)
    ) u_controller (
        .clk(clk),
        .rst_n(rst_n),
        .start(ctl_start),

        .rx_cominit(rx_cominit),
        .rx_comwake(rx_comwake),
        .rx_active(rx_active),
        .rx_sync_valid(rx_sync_valid),
        .align_locked(align_locked),

        .hp6_accept(hp6_accept),
        .alignp_clean_level(alignp_clean_level),
        .cdr_lock(cdr_lock),
        .link_lock(link_lock),
        .rx_elecidle(rx_elecidle),
        .rst_busy_s(rst_busy_s),
        .hp7_qualified(hp7_qualified),

        .oob_done(oob_done),
        .rate_done(rate_done),
        .rate_ready(rate_ready),

        .oob_comreset(oob_comreset),
        .oob_comwake(oob_comwake),
        .oob_stop(oob_stop),

        .link_rx_enable(link_rx_enable),
        .link_tx_enable(link_tx_enable),
        .tx_d10_2(tx_d10_2),
        .tx_alignp(tx_alignp),
        .hp7_clear(hp7_clear),
        .hp6_accept_flush(hp6_accept_flush),
        .link_align_clear(link_align_clear),

        .rate_req(ctl_rate_req),
        .rate_tier(ctl_rate_tier),

        .phy_ready(ctl_phy_ready),
        .dbg_accept(ctl_accept),
        .dbg_hp7_timeout(ctl_hp7_timeout)
    );

    // Rate-transition request tracking. rate_req is issued only in ST_DROP;
    // a single issued bit converts it to exactly one seq_start pulse per
    // request. The table id is latched while the request is active.
    reg        seq_start_r;
    reg [3:0]  seq_table_id_r;
    reg        seq_issued;

    // Completion tracking: rate_done is only produced after proxy_busy has
    // been observed during this request and proxy_valid then rises. A valid
    // that is already high, or that appears without a preceding busy, is
    // stale and must not complete the request.  A genuine late completion
    // after the ST_DROP timeout is accepted once into the internal effective
    // rate_done_r pulse; the external output stays request-window-qualified.
    reg        rate_accept_q;
    reg        busy_seen;
    reg        proxy_valid_d;
    reg        boot_active_q;
    reg        boot_start_r;

    wire       rate_done_r;
    wire       accept_now;
    assign     ctl_drop_gap = (u_controller.state_q == ST_DROP) && !seq_issued;
    assign     rate_done_r = rate_accept_q && !ctl_drop_gap;
    assign     accept_now = !ctl_drop_gap && req_epoch_valid && busy_seen &&
                            proxy_valid && !proxy_valid_d &&
                            (!PROXY_EPOCH_CHECK ||
                             (proxy_epoch != req_epoch_q));

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            boot_done_q    <= 1'b0;
            boot_active_q  <= 1'b0;
            boot_start_r   <= 1'b0;
        end else begin
            boot_start_r <= 1'b0;
            if (!start) begin
                boot_done_q    <= 1'b0;
                boot_active_q  <= 1'b0;
            end else if (BOOT_REPLAY_1P5 != 0 && !boot_done_q) begin
                if (!boot_active_q) begin
                    boot_active_q  <= 1'b1;
                    boot_start_r   <= 1'b1;
                end else begin
                    if (seq_commit) begin
                        boot_done_q   <= 1'b1;
                        boot_active_q <= 1'b0;
                    end
                end
            end
        end
    end

    // Drop-only table selection: tables 11/12/TIER6_TABLE are applied once
    // in ST_DROP at the actual rate change. No accept replay is issued.
    function [3:0] table_for_rate;
        input [3:0] state;
        input [1:0] tier;
        begin
            table_for_rate = 4'd0;
            if (state == ST_DROP) begin
                case (tier)
                    TIER_1P5: table_for_rate = 4'd11;
                    TIER_3G:  table_for_rate = 4'd12;
                    TIER_6G:  table_for_rate = TIER6_TABLE[3:0];
                    default:  table_for_rate = 4'd0;
                endcase
            end
        end
    endfunction

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            seq_start_r    <= 1'b0;
            seq_table_id_r <= 4'd0;
            seq_issued     <= 1'b0;
            rate_accept_q  <= 1'b0;
            busy_seen      <= 1'b0;
            proxy_valid_d  <= 1'b0;
            req_epoch_q    <= 8'd0;
            req_tier_q     <= 2'd0;
            req_epoch_valid<= 1'b0;
            auto_tier_q    <= FIXED_TIER;
            rate_applied_q <= 1'b0;
            rate_ready_q   <= 1'b0;
        end else begin
            seq_start_r   <= 1'b0;
            rate_accept_q <= 1'b0;
            proxy_valid_d <= proxy_valid;
            rate_ready_q  <= rate_ready_comb;

            // Effective accepted-completion pulse updates the programmed tier
            // and (for a late completion) the readiness state one cycle on.
            if (rate_done_r) begin
                auto_tier_q    <= req_tier_q;
                rate_applied_q <= 1'b1;
            end
            // A fresh rate request or the new-ST_DROP gap invalidates the
            // previous readiness level until its own completion arrives.  Do
            // not clear on plain !rate_req: ST_DWELL holds rate_req low.
            if ((ctl_rate_req && !seq_issued) || ctl_drop_gap)
                rate_applied_q <= 1'b0;

            if (!ctl_rate_req)
                seq_issued <= 1'b0;

            // Pending-record clear/retain priority chain:
            // 1. new-ST_DROP gap supersedes any prior pending record;
            // 2. suppressed never-busy start clear at the drop_term boundary;
            // 3. completion acceptance clears pending/busy;
            // 4. timeout close clears anything except a busy genuine pending
            //    record; the issue branch runs only if none of 1-4 applied.
            if (ctl_drop_gap && req_epoch_valid) begin
                req_epoch_valid <= 1'b0;
                busy_seen       <= 1'b0;
                rate_accept_q   <= 1'b0;
            end else if (u_controller.drop_term &&
                         (u_controller.state_q == ST_DROP) &&
                         req_epoch_valid && !busy_seen && !proxy_busy) begin
                req_epoch_valid <= 1'b0;
                busy_seen       <= 1'b0;
                seq_issued      <= 1'b0;
            end else if (accept_now) begin
                req_epoch_valid <= 1'b0;
                busy_seen       <= 1'b0;
                rate_accept_q   <= 1'b1;
                if (ctl_rate_req && (u_controller.state_q == ST_DROP) &&
                    seq_issued)
                    rate_applied_q <= 1'b1;
            end else if (!ctl_rate_req) begin
                if (!(req_epoch_valid && busy_seen)) begin
                    req_epoch_valid <= 1'b0;
                    busy_seen       <= 1'b0;
                end
            end else if (!seq_issued) begin
                if (ctl_rate_tier == 2'd3) begin
                    // Unsupported tier encoding: never start a replay.
                    seq_issued     <= 1'b1;
                    seq_start_r    <= 1'b0;
                    seq_table_id_r <= 4'd0;
                end else if (!req_epoch_valid && !proxy_busy &&
                             (u_controller.state_q == ST_DROP) &&
                             !u_controller.drop_term) begin
                    seq_issued      <= 1'b1;
                    seq_start_r     <= 1'b1;
                    seq_table_id_r  <= table_for_rate(u_controller.state_q,
                                                      ctl_rate_tier);
                    req_epoch_q     <= proxy_epoch;
                    req_tier_q      <= ctl_rate_tier;
                    req_epoch_valid <= 1'b1;
                    busy_seen       <= 1'b0;
                end
            end else if (proxy_busy) begin
                if (seq_issued && req_epoch_valid)
                    busy_seen <= 1'b1;
            end

            if (!req_epoch_valid)
                busy_seen <= 1'b0;
        end
    end

    assign seq_start    = boot_start_r |
                          (seq_start_r && (u_controller.state_q == ST_DROP) &&
                           !u_controller.drop_term);
    assign seq_table_id = boot_active_q ? BOOT_TABLE[3:0] : seq_table_id_r;
    // O2: debug-only snapshot register.  The functional state/rate signals
    // feed the debug observation one cycle later.
    reg [3:0] dbg_state_q;
    reg [1:0] dbg_expected_q;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            dbg_state_q    <= 4'd0;
            dbg_expected_q <= FIXED_TIER;
        end else begin
            dbg_state_q    <= u_controller.state_q;
            dbg_expected_q <= AUTO_LADDER_EN ? auto_tier_q : FIXED_TIER;
        end
    end
    assign dbg_state       = dbg_state_q;
    assign state_now       = u_controller.state_q;
    assign dbg_boot_done   = boot_done_q;
    assign dbg_boot_active = boot_active_q;
    assign dbg_expected    = dbg_expected_q;
    // External completion stays request-window-qualified; late accepted
    // completions update only internal state/debug through rate_done_r.
    assign rate_done       = rate_done_r && (u_controller.state_q == ST_DROP) &&
                             ctl_rate_req;

    wire [31:0] dbg_auto_ev;
    wire [31:0] dbg_auto_live;
    wire [31:0] dbg_auto_aux;
    assign dbg_auto = {dbg_auto_aux, dbg_auto_live, dbg_auto_ev};

    sata_host_phy_auto_dbg u_auto_dbg (
        .clk            (clk),
        .rst_n          (rst_n),
        .state          (u_controller.state_q),
        .expected_tier  (u_controller.rate_q),
        .auto_tier      (auto_tier_q),
        .fast_tier      (fast_measured_tier),
        .fast_tier_valid(fast_measured_valid),
        .fast_tier_stb  (fast_measured_stb),
        .alignp_raw     (alignp_pulse),
        .align_locked   (align_locked),
        .accept         (ctl_accept),
        .hp7_timeout    (ctl_hp7_timeout),
        .seq_commit     (seq_commit),
        .seq_error      (seq_error),
        .rate_done      (rate_done_r),
        .rate_ready     (rate_ready),
        .phy_ready      (phy_ready),
        .rx_sync_valid  (rx_sync_valid),
        .boot_done      (boot_done_q),
        .dbg_auto       (dbg_auto_ev),
        .dbg_auto2      (dbg_auto_live),
        .dbg_auto3      (dbg_auto_aux)
    );

    // The controller ready is only meaningful once the external ln2/ln3/PLL
    // readiness gate is high.
    assign phy_ready = ctl_phy_ready & phy_ready_gate;

    initial begin
        if (EXPECTED_TIER < 0 || EXPECTED_TIER > 2) begin
            $error("sata_host_phy_adapter: EXPECTED_TIER=%0d is unsupported (0=1.5G, 1=3G, 2=6G)",
                   EXPECTED_TIER);
        end
        if (BOOT_TABLE < 0 || BOOT_TABLE > 10) begin
            $error("sata_host_phy_adapter: BOOT_TABLE=%0d is unsupported", BOOT_TABLE);
        end
        if (TIER6_TABLE < 0 || TIER6_TABLE > 9) begin
            $error("sata_host_phy_adapter: TIER6_TABLE=%0d is unsupported", TIER6_TABLE);
        end
    end

endmodule
