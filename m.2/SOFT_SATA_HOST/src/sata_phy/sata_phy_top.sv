// sata_phy_top: SATA physical layer boundary.
//
// Owns everything between the SerDes primitive and the link layer:
//   - the GTR12 SerDes instance (TX = Q1 LN3, RX = Q1 LN2)
//   - OOB generation and detection (Gen1-rate bursts)
//   - speed negotiation / rate-table replay through DRP
//   - electrical-idle control through DRP
//   - TX/RX rate monitors
//
// Layer contract:
//   Above this module there is only 80-bit fabric data and events. No CSR
//   address, DRP handshake, OOB timing or SerDes status escapes.
//   Below it, nothing knows about SATA protocol framing.
//
// Reserved seams for the next layers:
//   link_tx_data/link_tx_wren/tx_fifo_full : link -> PHY transmit path
//   link_rx_data/link_rx_valid             : PHY -> link receive path
//   link_align_locked                      : link -> PHY (ALIGN achieved)
//   rx_cominit/rx_comwake                  : PHY -> link (OOB requests)
//   rate_done/rate_error                   : PHY -> link (negotiation over)
//
module sata_phy_top #(
    parameter integer HOST_EXPECTED_TIER = 2,
    parameter integer HOST_LOWEST_TIER = 0,
    parameter integer HOST_BOOT_REPLAY_1P5 = 0,
    parameter integer HOST_BOOT_TABLE = 2,
    parameter integer HOST_TIER6_TABLE = 7,
    parameter bit HOST_AUTO_LADDER_EN = 1'b0,
    parameter integer HOST_WIN_US = 60000,
    parameter integer HOST_DWELL_US = 20000,
    parameter integer HOST_ALIGN_LOSS_US = 134218,
    parameter [31:0] RELOCK_RELEASE_WORD = 32'h000A2213,
    parameter bit HOST_AUTO_3G_PHASE_TRACE = 1'b0
) (
    input  wire        por_n,
    input  wire        clk,          // 50 MHz fabric clock (debug/CDC domain)

    // Board clock tree (see board/clk_init)
    input  wire        oob_clk,
    input  wire        oob_pll_lock,
    output wire        tx_pcs_clk,   // 80-bit word clock from the PCS
    output wire        rx_pcs_clk,
    input  wire        tx_word_clk,  // same word clocks back into the IP
    input  wire        rx_word_clk,

    // Link-layer seam: transmit
    input  wire [79:0] link_tx_data,
    input  wire        link_tx_wren,
    input  wire        tx_test_en,
    input  wire        oob_disable,
    output wire        tx_fifo_full,

    // Link-layer seam: receive
    output wire [87:0] link_rx_data,
    output wire        link_rx_valid,
    input  wire        link_align_locked,
    input  wire        link_hp7_done,
    input  wire        link_alignp_pulse,
    input  wire        link_hp6_accept_req,
    input  wire        link_alignp_clean_level,
    input  wire        link_sync_valid,
    /* verilator lint_off UNUSEDSIGNAL */
    input  wire [11:0] link_phase_trace,
    /* verilator lint_on UNUSEDSIGNAL */
    output wire        link_rx_enable,
    output wire        link_tx_enable,
    output wire        link_hp7_accept,
    output wire        link_hp7_clear,
    output wire        link_align_clear,
    output wire        link_rst_busy,
    output wire        link_rx_elecidle,
    output wire        link_hp6_accept_flush,
    input  wire [23:0] eidle_peek_addr,
    input  wire        dbg_wr_start,
    input  wire [31:0] dbg_wr_data,

    // OOB events for the link layer
    output wire        rx_cominit,
    output wire        rx_comwake,

    // Status / debug
    output wire        phy_pll_lock,
    output wire        phy_ready,
    output wire        rx_signal_detect,
    output wire        rx_cdr_lock,
    output wire        rx_k_lock,
    output wire        rx_word_align_link,
    output wire        eidle_csr_normal,
    output wire [31:0] eidle_csr_readback,
    output wire        rate_busy,
    output wire        rate_done,
    output wire        rate_error,
    output wire [1:0]  rate_attempt,
    output wire [3:0]  rate_state,
    output wire [1:0]  tx_rate_tier,
    output wire [1:0]  rx_rate_tier,
    output wire        tx_clk_alive,
    output wire        rx_clk_alive,
    output wire [7:0]  debug_ready,
    output wire [8:0]  debug_drp,
    output wire [39:0] debug_rx,
    output wire [16:0] debug_sd,
    output wire [31:0] debug_oob,
    output wire [31:0] debug_sd2,
    output wire [95:0] debug_auto,
    output wire [4:0]  tx_rate_class,
    output wire        rate_seq_tgl,
    output wire        oob_comreset_tgl,
    output wire        oob_comwake_tgl,

    // Witness snapshot page select (read-only display mux); only consumed
    // under HOST_AUTO_3G_PHASE_TRACE (undriven and unused in TRACE=0
    // builds).
    input  wire [1:0]  snap_page
);

    // -----------------------------------------------------------------------
    // PHY DRP port (driven by sata_drp_subsystem below; declared early for
    // the clock-domain bridges that ride on drp_clk)
    // -----------------------------------------------------------------------
    wire        drp_clk;
    wire        drp_ready;
    wire        drp_rdvld;
    wire [31:0] drp_rddata;
    wire        drp_resp_a;
    wire [23:0] drp_addr;
    wire        drp_wren;
    wire [31:0] drp_wrdata;
    wire [7:0]  drp_strb;
    wire        drp_rden;
    wire        eidle_busy;
    reg  [7:0]  drp_heartbeat;

    // Fast eidle path: direct UPAR writes after the boot/readback is normal.
    wire        fast_eidle_req;
    wire        fast_eidle_ready;
    wire [23:0] fast_eidle_addr;
    wire [31:0] fast_eidle_wdata;
    wire [7:0]  fast_eidle_strb;

    // Declared before use: debug_ready peeks at both of these, and a
    // forward reference would create a separate implicit net.
    wire        rate_start;
    wire        oob_lock_drp;

    // Host PHY-init seam.
    wire        host_oob_comreset;
    wire        host_oob_comwake;
    wire        host_oob_stop;
    wire        host_link_rx_enable;
    wire        host_link_tx_enable;
    wire        host_tx_d10_2;
    wire        host_tx_alignp;
    wire        host_hp7_clear;
    wire        host_hp6_accept_flush;
    wire        host_link_align_clear;
    wire        host_seq_start;
    wire [3:0]  host_seq_table;
    wire        host_rate_done;
    wire        host_phy_ready;
    wire        host_hp7_accept;
    wire [3:0]  host_dbg_state;
    wire [3:0]  host_state_now;
    wire        host_dbg_boot_done;
    wire        host_dbg_boot_active;
    wire [1:0]  host_dbg_expected;
    wire [95:0] host_dbg_auto_drp;
    wire [1:0]  host_fast_tier_drp;
    wire        host_fast_valid_drp;
    wire        host_fast_stb_drp;
    wire        host_proxy_busy;
    wire        host_proxy_valid;
    wire [7:0]  host_proxy_epoch;

    // -----------------------------------------------------------------------
    // SerDes status
    // -----------------------------------------------------------------------
    wire ln2_rx_aempty;
    wire ln2_rx_cdr_lock;
    wire ln2_signal_detect;
    wire ln2_word_align_link;
    wire ln2_k_lock;
    wire ln2_ready;
    wire ln2_pll_lock;
    wire ln3_ready;
    wire ln3_pll_lock;

    assign phy_pll_lock = ln2_pll_lock & ln3_pll_lock;
    assign phy_ready    = host_phy_ready;
    assign debug_ready  = {rate_start, rate_done, rate_busy, eidle_csr_normal,
                           oob_lock_drp, ln3_ready, ln2_ready, phy_ready};
    assign debug_drp    = {eidle_busy, drp_heartbeat};
    assign rx_signal_detect  = ln2_signal_detect;
    assign rx_cdr_lock       = ln2_rx_cdr_lock;
    assign rx_k_lock         = ln2_k_lock;
    assign rx_word_align_link = ln2_word_align_link;

    // -----------------------------------------------------------------------
    // RX monitor (rx_pcs_clk domain) with Gray-coded counters
    // -----------------------------------------------------------------------
    wire [7:0] rxm_k_g, rxm_d_g, rxm_a_g, rxm_e_g;
    wire [2:0] rxm_s_g;

    sata_rx_mon u_rx_mon (
        .clk           (rx_pcs_clk),
        .por_n         (por_n),
        .rx_data       (link_rx_data),
        .rx_valid      (link_rx_valid),
        .cnt_k_gray    (rxm_k_g),
        .cnt_d10_gray  (rxm_d_g),
        .cnt_align_gray(rxm_a_g),
        .cnt_err_gray  (rxm_e_g),
        .slot_gray     (rxm_s_g)
    );

    reg [7:0] rxk_s1, rxk_s2, rxd_s1, rxd_s2;
    reg [7:0] rxa_s1, rxa_s2, rxe_s1, rxe_s2;
    reg [2:0] rxs_s1, rxs_s2;

    always @(posedge clk or negedge por_n) begin
        if (!por_n) begin
            rxk_s1 <= 8'd0; rxk_s2 <= 8'd0;
            rxd_s1 <= 8'd0; rxd_s2 <= 8'd0;
            rxa_s1 <= 8'd0; rxa_s2 <= 8'd0;
            rxe_s1 <= 8'd0; rxe_s2 <= 8'd0;
            rxs_s1 <= 3'd0; rxs_s2 <= 3'd0;
        end else begin
            rxk_s1 <= rxm_k_g; rxk_s2 <= rxk_s1;
            rxd_s1 <= rxm_d_g; rxd_s2 <= rxd_s1;
            rxa_s1 <= rxm_a_g; rxa_s2 <= rxa_s1;
            rxe_s1 <= rxm_e_g; rxe_s2 <= rxe_s1;
            rxs_s1 <= rxm_s_g; rxs_s2 <= rxs_s1;
        end
    end

    function [7:0] g2b8(input [7:0] g);
        integer t;
        begin
            g2b8[7] = g[7];
            for (t = 6; t >= 0; t = t - 1)
                g2b8[t] = g2b8[t+1] ^ g[t];
        end
    endfunction

    function [2:0] g2b3(input [2:0] g);
        begin
            g2b3[2] = g[2];
            g2b3[1] = g2b3[2] ^ g[1];
            g2b3[0] = g2b3[1] ^ g[0];
        end
    endfunction

    assign debug_rx = {g2b8(rxe_s2), g2b8(rxa_s2), g2b8(rxd_s2),
                       g2b8(rxk_s2), g2b3(rxs_s2), 5'b0};

    // -----------------------------------------------------------------------
    // Reset / clock-domain bridges
    // -----------------------------------------------------------------------
    // por_n is generated in the 50 MHz domain, so every other domain gets an
    // async-assert / sync-release copy before it is used as an async reset.
    reg [1:0] drp_rst_sync;
    always @(posedge drp_clk or negedge por_n) begin
        if (!por_n)
            drp_rst_sync <= 2'b00;
        else
            drp_rst_sync <= {drp_rst_sync[0], 1'b1};
    end
    wire drp_rst_n = drp_rst_sync[1];
    // Identical duplicate reset synchronizer for the HP11 settle proxy only.
    reg [1:0] drp_rst_proxy_sync;
    always @(posedge drp_clk or negedge por_n) begin
        if (!por_n)
            drp_rst_proxy_sync <= 2'b00;
        else
            drp_rst_proxy_sync <= {drp_rst_proxy_sync[0], 1'b1};
    end
    wire drp_rst_proxy_n = drp_rst_proxy_sync[1];

    always @(posedge drp_clk or negedge drp_rst_n) begin
        if (!drp_rst_n)
            drp_heartbeat <= 8'd0;
        else
            drp_heartbeat <= drp_heartbeat + 8'd1;
    end

    reg [1:0] tx_rst_sync;
    always @(posedge tx_word_clk or negedge por_n) begin
        if (!por_n)
            tx_rst_sync <= 2'b00;
        else
            tx_rst_sync <= {tx_rst_sync[0], 1'b1};
    end
    wire tx_rst_n = tx_rst_sync[1];

    // OOB logic runs on the free-running 125 MHz PLL, gated by its lock.
    wire oob_rst_n = por_n & oob_pll_lock;
    wire por_n_oob;
    sata_cdc_level #(.WIDTH(1)) u_por_n_oob (
        .dst_clk   (oob_clk),
        .dst_rst_n (oob_rst_n),
        .src_level (1'b1),
        .dst_level (por_n_oob)
    );

    sata_cdc_level #(.WIDTH(1)) u_oob_lock_drp (
        .dst_clk   (drp_clk),
        .dst_rst_n (drp_rst_n),
        .src_level (oob_pll_lock),
        .dst_level (oob_lock_drp)
    );

    // -----------------------------------------------------------------------
    // OOB request crossing: drp_clk (rate controller) -> oob_clk (OOB engine)
    // The same toggles are exported for the debug counters.
    // -----------------------------------------------------------------------
    reg cr_tgl_drp, cw_tgl_drp, stop_tgl_drp;

    wire oob_req_comreset = host_oob_comreset;
    wire oob_req_comwake  = host_oob_comwake;
    wire oob_req_stop     = host_oob_stop;

    always @(posedge drp_clk or negedge drp_rst_n) begin
        if (!drp_rst_n) begin
            cr_tgl_drp   <= 1'b0;
            cw_tgl_drp   <= 1'b0;
            stop_tgl_drp <= 1'b0;
        end else begin
            if (oob_req_comreset) cr_tgl_drp   <= ~cr_tgl_drp;
            if (oob_req_comwake)  cw_tgl_drp   <= ~cw_tgl_drp;
            if (oob_req_stop)     stop_tgl_drp <= ~stop_tgl_drp;
        end
    end

    wire [2:0] oob_tgl_oob;
    sata_cdc_level #(.WIDTH(3)) u_oob_req_sync (
        .dst_clk   (oob_clk),
        .dst_rst_n (por_n_oob),
        .src_level ({cr_tgl_drp, cw_tgl_drp, stop_tgl_drp}),
        .dst_level (oob_tgl_oob)
    );

    reg [2:0] oob_tgl_d;
    always @(posedge oob_clk or negedge por_n_oob) begin
        if (!por_n_oob)
            oob_tgl_d <= 3'b000;
        else
            oob_tgl_d <= oob_tgl_oob;
    end

    wire oob_comreset_p = oob_tgl_oob[2] ^ oob_tgl_d[2];
    wire oob_comwake_p  = oob_tgl_oob[1] ^ oob_tgl_d[1];
    wire oob_stop_p     = oob_tgl_oob[0] ^ oob_tgl_d[0];

    // -----------------------------------------------------------------------
    // OOB engine
    // -----------------------------------------------------------------------
    wire oob_tx_eidle;
    wire oob_tx_busy;
    wire oob_tx_done;
    wire oob_tx_d10;
    wire oob_rx_cominit;
    wire oob_rx_comwake;

    wire rate_done_oob;
    sata_cdc_level #(.WIDTH(1)) u_rate_done_oob (
        .dst_clk   (oob_clk),
        .dst_rst_n (por_n_oob),
        .src_level (rate_done),
        .dst_level (rate_done_oob)
    );

    wire tx_test_oob;
    sata_cdc_level #(.WIDTH(1)) u_tx_test_oob (
        .dst_clk   (oob_clk),
        .dst_rst_n (por_n_oob),
        .src_level (tx_test_en),
        .dst_level (tx_test_oob)
    );

    wire link_rx_enable_oob;
    sata_cdc_level #(.WIDTH(1)) u_link_rx_en_oob (
        .dst_clk   (oob_clk),
        .dst_rst_n (por_n_oob),
        .src_level (link_rx_enable),
        .dst_level (link_rx_enable_oob)
    );

    wire line_active_oob = rate_done_oob | tx_test_oob | link_rx_enable_oob;

    wire ln3_tx_full;
    wire tx_full_oob;
    sata_cdc_level #(.WIDTH(1)) u_tx_full_oob (
        .dst_clk   (oob_clk),
        .dst_rst_n (por_n_oob),
        .src_level (ln3_tx_full),
        .dst_level (tx_full_oob)
    );

    sata_oob_tx #(
        .CLK_MHZ     (125),
        .BURST_COUNT (6)
    ) u_oob_tx (
        .clk            (oob_clk),
        .rst_n          (por_n_oob),
        .start_comreset (oob_comreset_p),
        .start_comwake  (oob_comwake_p),
        .stop           (oob_stop_p),
        .tx_word_ce     (1'b1),
        .tx_full        (tx_full_oob),
        .eidle_req      (oob_tx_eidle),
        .line_active    (line_active_oob),
        .tx_wren        (),
        .tx_data        (),
        .busy           (oob_tx_busy),
        .done           (oob_tx_done),
        .d10_2          (oob_tx_d10),
        .state          ()
    );

    wire [15:0] oob_last_gap;
    wire [1:0]  oob_last_class;
    wire        oob_rx_active;
    wire [3:0]  oob_wake_gap_any;

    sata_oob_rx #(
        .BURST_MIN_CYCLES    (2),
        .BURST_MAX_CYCLES    (20),
        .WAKE_GAP_MIN_CYCLES (12),
        .WAKE_GAP_MAX_CYCLES (15),
        .INIT_GAP_MIN_CYCLES (36),
        .INIT_GAP_MAX_CYCLES (44),
        .WAKE_OFF_CYCLES     (22),
        .INIT_OFF_CYCLES     (66),
        .MIN_VALID_GAPS      (3),
        .SD_INVERT           (1'b0)
    ) u_oob_rx (
        .clk            (oob_clk),
        .rst_n          (por_n_oob),
        .signal_detect  (ln2_signal_detect),
        .inhibit        (1'b0),
        .clear          (oob_stop_p),
        .wake_arm       (oob_comwake_p),
        .cominit_detect (oob_rx_cominit),
        .comwake_detect (oob_rx_comwake),
        .active         (oob_rx_active),
        .gap_cycles     (),
        .burst_count    (),
        .gap_class      (),
        .last_gap       (oob_last_gap),
        .last_burst     (),
        .last_class     (oob_last_class),
        .last_hi_dbg    (),
        .wake_gap_count (),
        .wake_det_edges (),
        .wake_level_at_arm(),
        .wake_sd_rise_any(),
        .wake_sd_fall_any(),
        .wake_arm_seen  (),
        .wake_gap_any   (oob_wake_gap_any)
    );

    // Snapshot the detector view every ~480 us and hand it to the 50 MHz
    // domain with a toggle, so the console never reads a torn value while
    // an OOB train is being measured.
    reg [15:0] oob_snap_div;
    reg        oob_snap_tgl;
    reg [15:0] oob_gap_q;
    reg [1:0]  oob_class_q;
    reg [3:0]  oob_wake_gap_any_q;

    always @(posedge oob_clk or negedge por_n_oob) begin
        if (!por_n_oob) begin
            oob_snap_div <= 16'd0;
            oob_snap_tgl <= 1'b0;
            oob_gap_q    <= 16'd0;
            oob_class_q  <= 2'd0;
            oob_wake_gap_any_q <= 4'd0;
        end else if (oob_snap_div == 16'd0) begin
            oob_gap_q    <= oob_last_gap;
            oob_class_q  <= oob_last_class;
            oob_wake_gap_any_q <= oob_wake_gap_any;
            oob_snap_tgl <= ~oob_snap_tgl;
            oob_snap_div <= 16'd59999;
        end else begin
            oob_snap_div <= oob_snap_div - 16'd1;
        end
    end

    reg [2:0] oob_tgl_sync;
    reg [15:0] dbg_gap;
    reg [1:0]  dbg_class;
    reg [3:0]  dbg_wake_gap_any;

    always @(posedge clk or negedge por_n) begin
        if (!por_n) begin
            oob_tgl_sync <= 3'b000;
            dbg_gap      <= 16'd0;
            dbg_class    <= 2'd0;
            dbg_wake_gap_any <= 4'd0;
        end else begin
            oob_tgl_sync <= {oob_tgl_sync[1:0], oob_snap_tgl};
            if (oob_tgl_sync[2] ^ oob_tgl_sync[1]) begin
                dbg_gap   <= oob_gap_q;
                dbg_class <= oob_class_q;
                dbg_wake_gap_any <= oob_wake_gap_any_q;
            end
        end
    end

    // og = full 16-bit last raw gap.  ob = sticky post-arm wake-width gap
    // count (raw classifier, not necessarily a valid train); oc = last valid
    // class.  The last valid burst count is not exposed in this build.
    assign debug_oob = {10'b0, dbg_class, dbg_wake_gap_any, dbg_gap};

    // -----------------------------------------------------------------------
    // Raw squelch activity (oob_clk domain -> 50 MHz debug)
    // -----------------------------------------------------------------------
    wire        sdm_level;
    wire [7:0]  sdm_high_frac, sdm_fall_g;

    sata_sd_mon u_sd_mon (
        .clk           (oob_clk),
        .por_n         (por_n_oob),
        .signal_detect (ln2_signal_detect),
        .level         (sdm_level),
        .rise_gray     (),
        .fall_gray     (sdm_fall_g),
        .high_frac     (sdm_high_frac),
        .last_high     (),
        .last_low      ()
    );

    reg        sdl_s1, sdl_s2;
    reg [7:0]  sdhf_s1, sdhf_s2, sdf_s1, sdf_s2;
    always @(posedge clk or negedge por_n) begin
        if (!por_n) begin
            sdl_s1 <= 1'b0; sdl_s2 <= 1'b0;
            sdhf_s1 <= 8'd0; sdhf_s2 <= 8'd0;
            sdf_s1 <= 8'd0; sdf_s2 <= 8'd0;
        end else begin
            sdl_s1 <= sdm_level; sdl_s2 <= sdl_s1;
            sdhf_s1 <= sdm_high_frac; sdhf_s2 <= sdhf_s1;
            sdf_s1 <= sdm_fall_g; sdf_s2 <= sdf_s1;
        end
    end

    // SATA build: sdr = windowed SD-high fraction (0..255, last 1.05 ms);
    // sdf stays the sticky fall count.
    assign debug_sd = {sdl_s2, sdhf_s2, g2b8(sdf_s2)};

    assign rx_cominit = oob_rx_cominit;
    assign rx_comwake = oob_rx_comwake;

    // -----------------------------------------------------------------------
    // OOB -> drp_clk status
    // -----------------------------------------------------------------------
    wire rate_oob_done;
    sata_cdc_pulse u_oob_done_pulse (
        .src_clk   (oob_clk),
        .src_rst_n (por_n_oob),
        .src_pulse (oob_tx_done),
        .dst_clk   (drp_clk),
        .dst_rst_n (drp_rst_n),
        .dst_pulse (rate_oob_done)
    );

    wire [3:0] oob_status_drp;
    sata_cdc_level #(.WIDTH(4)) u_oob_status_drp (
        .dst_clk   (drp_clk),
        .dst_rst_n (drp_rst_n),
        .src_level ({oob_rx_active, oob_tx_eidle, oob_rx_cominit,
                     oob_rx_comwake}),
        .dst_level (oob_status_drp)
    );
    wire oob_rx_active_drp  = oob_status_drp[3];
    wire oob_tx_eidle_drp   = oob_status_drp[2];
    wire oob_rx_cominit_drp = oob_status_drp[1];
    wire oob_rx_comwake_drp = oob_status_drp[0];

    // -----------------------------------------------------------------------
    // Rate monitors
    // -----------------------------------------------------------------------
    wire rx_rate_valid;
    wire rx_rate_stb;
    wire [15:0] tx_rate_delta;
    assign tx_rate_class = tx_rate_delta[13:9];
    sata_rate_mon #(
        .WINDOW_BITS (14),
        .HI_BIT      (13),
        .MID_BIT     (12),
        .LO_BIT      (11)
    ) u_mon_tx (
        .tx_clk  (tx_word_clk),
        .ref_clk (oob_clk),
        .rst_n   (por_n_oob),
        .tier    (tx_rate_tier),
        .valid   (),
        .sample_stb(),
        .alive   (tx_clk_alive),
        .delta   (tx_rate_delta)
    );

    sata_rate_mon #(
        .WINDOW_BITS (14),
        .HI_BIT      (13),
        .MID_BIT     (12),
        .LO_BIT      (11)
    ) u_mon_rx (
        .tx_clk  (rx_word_clk),
        .ref_clk (oob_clk),
        .rst_n   (por_n_oob),
        .tier    (rx_rate_tier),
        .valid   (rx_rate_valid),
        .sample_stb(rx_rate_stb),
        .alive   (rx_clk_alive),
        .delta   ()
    );

    wire [1:0] fast_rx_tier;
    wire       fast_rx_valid;
    wire       fast_rx_stb;
    sata_rate_mon #(
        .WINDOW_BITS (12),
        .HI_BIT      (11),
        .MID_BIT     (10),
        .LO_BIT      (9)
    ) u_mon_rx_fast (
        .tx_clk  (rx_word_clk),
        .ref_clk (oob_clk),
        .rst_n   (por_n_oob),
        .tier    (fast_rx_tier),
        .valid   (fast_rx_valid),
        .sample_stb(fast_rx_stb),
        .alive   (),
        .delta   ()
    );

    reg [1:0] fast_rx_tier_snap;
    reg       fast_rx_valid_snap;
    reg       fast_toggle;
    always @(posedge oob_clk or negedge por_n_oob) begin
        if (!por_n_oob) begin
            fast_rx_tier_snap  <= 2'd0;
            fast_rx_valid_snap <= 1'b0;
            fast_toggle        <= 1'b0;
        end else if (fast_rx_stb) begin
            fast_rx_tier_snap  <= fast_rx_tier;
            fast_rx_valid_snap <= fast_rx_valid;
            fast_toggle        <= ~fast_toggle;
        end
    end

    reg [2:0] fast_toggle_sync;
    always @(posedge drp_clk or negedge drp_rst_n) begin
        if (!drp_rst_n)
            fast_toggle_sync <= 3'b000;
        else
            fast_toggle_sync <= {fast_toggle_sync[1:0], fast_toggle};
    end
    wire fast_sample_drp = fast_toggle_sync[1] ^ fast_toggle_sync[2];

    reg [1:0] fast_tier_latched;
    reg       fast_valid_latched;
    always @(posedge drp_clk or negedge drp_rst_n) begin
        if (!drp_rst_n) begin
            fast_tier_latched  <= 2'd0;
            fast_valid_latched <= 1'b0;
        end else if (fast_sample_drp) begin
            fast_tier_latched  <= fast_rx_tier_snap;
            fast_valid_latched <= fast_rx_valid_snap;
        end
    end
    assign host_fast_tier_drp  = fast_tier_latched;
    assign host_fast_valid_drp = fast_valid_latched;
    assign host_fast_stb_drp   = fast_sample_drp;


    // -----------------------------------------------------------------------
    // Speed negotiation
    // -----------------------------------------------------------------------
    wire        rate_seq_commit;
    wire        hp11_proxy_busy;
    wire        hp11_proxy_failed;
    wire        hp11_rate_valid;
    wire [7:0]  hp11_rate_epoch;
    wire        seq_busy;
    wire        seq_error;
    wire        hp11_fast_holdoff = host_seq_start || host_proxy_busy;
    // 'x' console switch: hold the rate controller off so the TX stays in
    // electrical idle while RX monitoring continues (spontaneous-vs-response
    // test for the peer's COMINIT).
    reg [1:0] oob_dis_sync;
    always @(posedge drp_clk or negedge drp_rst_n) begin
        if (!drp_rst_n)
            oob_dis_sync <= 2'b00;
        else
            oob_dis_sync <= {oob_dis_sync[0], oob_disable};
    end

    // ln2_ready/ln3_ready come from the SerDes PCS domain; synchronise them
    // (and CDR lock) into the drp clock before they gate the rate FSM. Raw
    // levels used combinationally can produce a spurious start edge.
    wire        ln2_ready_drp, ln3_ready_drp, cdr_lock_drp;
    wire        ln3_pll_lock_drp;
    wire        ln2_signal_detect_drp;
    sata_cdc_level #(.WIDTH(5)) u_ready_gate_sync (
        .dst_clk   (drp_clk),
        .dst_rst_n (drp_rst_n),
        .src_level ({ln3_pll_lock, ln3_ready, ln2_ready, ln2_rx_cdr_lock,
                     ln2_signal_detect}),
        .dst_level ({ln3_pll_lock_drp, ln3_ready_drp, ln2_ready_drp,
                     cdr_lock_drp, ln2_signal_detect_drp})
    );
    // User-authorized qualitative status mapping (documented port polarity):
    // signal_detect_o=0 means RX electrical idle; ready_o=0 means channel
    // not ready (qualitative pause mapping for the source-side busy window).
    wire rx_elecidle_drp = ~ln2_signal_detect_drp;
    wire rst_busy_s_drp  = ~ln2_ready_drp;
    assign link_rst_busy  = rst_busy_s_drp;
    assign link_rx_elecidle = rx_elecidle_drp;

    // The TX rate monitor needs one full 131 us window after reset. Hold the
    // host PHY-init start off until that independent witness is valid; the
    // real start level then reaches the controller as a normal edge.
    assign rate_start = eidle_csr_normal & ln2_ready_drp & ln3_ready_drp
                        & oob_lock_drp & ~oob_dis_sync[1] & tx_clk_alive;

    // HP6: the rate FSM consumes the link ALIGN lock qualified by ln2_ready
    // and CDR. The link RX is enabled by the rate FSM at WAIT_ALIGN, so a link
    // lock can complete HP6 before rate_done.
    wire phy_align_drp;
    sata_cdc_level #(.WIDTH(1)) u_phy_align_sync (
        .dst_clk   (drp_clk),
        .dst_rst_n (drp_rst_n),
        .src_level (ln2_word_align_link),
        .dst_level (phy_align_drp)
    );
    // link_align_locked arrives in the oob/ctl domain; synchronise it before
    // the drp-domain rate FSM uses it.
    wire link_align_drp;
    sata_cdc_level #(.WIDTH(1)) u_link_align_sync (
        .dst_clk   (drp_clk),
        .dst_rst_n (drp_rst_n),
        .src_level (link_align_locked),
        .dst_level (link_align_drp)
    );
    wire link_hp7_done_drp;
    sata_cdc_level #(.WIDTH(1)) u_link_hp7_done_sync (
        .dst_clk   (drp_clk),
        .dst_rst_n (drp_rst_n),
        .src_level (link_hp7_done),
        .dst_level (link_hp7_done_drp)
    );

    wire host_alignp_pulse_drp;
    wire host_sync_valid_drp;
    sata_cdc_pulse u_host_alignp_sync (
        .src_clk   (oob_clk),
        .src_rst_n (por_n_oob),
        .src_pulse (link_alignp_pulse),
        .dst_clk   (drp_clk),
        .dst_rst_n (drp_rst_n),
        .dst_pulse (host_alignp_pulse_drp)
    );
    sata_cdc_level #(.WIDTH(1)) u_host_sync_sync (
        .dst_clk   (drp_clk),
        .dst_rst_n (drp_rst_n),
        .src_level (link_sync_valid),
        .dst_level (host_sync_valid_drp)
    );
    wire host_hp6_accept_drp;
    wire alignp_clean_level_drp;
    sata_cdc_level #(.WIDTH(1)) u_host_hp6_accept_sync (
        .dst_clk   (drp_clk),
        .dst_rst_n (drp_rst_n),
        .src_level (link_hp6_accept_req),
        .dst_level (host_hp6_accept_drp)
    );
    sata_cdc_level #(.WIDTH(1)) u_alignp_clean_level_sync (
        .dst_clk   (drp_clk),
        .dst_rst_n (drp_rst_n),
        .src_level (link_alignp_clean_level),
        .dst_level (alignp_clean_level_drp)
    );

    // HP6: the link ALIGN lock must be ready/CDR qualified; the PHY window
    // stays evidence only (oh[15]).
    wire align_locked_exp = link_align_drp & ln2_ready_drp & cdr_lock_drp;
    wire leave_boot = (host_state_now == 4'd13) || (host_state_now == 4'd14);

    sata_hp11_settle_proxy #(
        .SETTLE_CYCLES(125)
    ) u_hp11_settle_proxy (
        .clk(drp_clk),
        .rst_n(drp_rst_proxy_n),
        .enable(1'b1),
        // Boot replay masks the proxy, but the mask must not outlive the
        // boot into the first rate change. Release at ST_DROP/ST_DWELL.
        .boot(((host_dbg_boot_active
                | (host_dbg_boot_done && !leave_boot)
                | (HOST_BOOT_REPLAY_1P5
                   ? (seq_busy | rate_seq_commit | seq_error)
                   : 1'b0))
               && !leave_boot)),
        .seq_start(host_seq_start),
        .seq_table_id(host_seq_table),
        .seq_commit(rate_seq_commit),
        .seq_error(seq_error),
        .tx_ready(ln3_ready_drp),
        .tx_pll_lock(ln3_pll_lock_drp),
        .tx_clk_alive(tx_clk_alive),
        .busy(hp11_proxy_busy),
        .failed(hp11_proxy_failed),
        .phy_rate_strobe(),
        .phy_rate_valid(hp11_rate_valid),
        .phy_rate_tier(),
        .phy_rate_epoch(hp11_rate_epoch)
    );

    assign host_proxy_busy  = hp11_proxy_busy;
    assign host_proxy_valid = hp11_rate_valid;
    assign host_proxy_epoch = hp11_rate_epoch;
    assign host_hp7_accept  = host_link_tx_enable & ~host_tx_alignp;

    wire host_hp7_clear_oob;
    sata_cdc_pulse u_host_hp7_clear_oob (
        .src_clk   (drp_clk),
        .src_rst_n (drp_rst_n),
        .src_pulse (host_hp7_clear),
        .dst_clk   (oob_clk),
        .dst_rst_n (por_n_oob),
        .dst_pulse (host_hp7_clear_oob)
    );
    assign link_hp7_clear = host_hp7_clear_oob;

    wire host_hp6_accept_flush_oob;
    sata_cdc_level #(.WIDTH(1)) u_host_hp6_accept_flush_oob (
        .dst_clk   (oob_clk),
        .dst_rst_n (por_n_oob),
        .src_level (host_hp6_accept_flush),
        .dst_level (host_hp6_accept_flush_oob)
    );
    assign link_hp6_accept_flush = host_hp6_accept_flush_oob;

    wire host_link_align_clear_oob;
    sata_cdc_pulse u_host_align_clear_oob (
        .src_clk   (drp_clk),
        .src_rst_n (drp_rst_n),
        .src_pulse (host_link_align_clear),
        .dst_clk   (oob_clk),
        .dst_rst_n (por_n_oob),
        .dst_pulse (host_link_align_clear_oob)
    );
    assign link_align_clear = host_link_align_clear_oob;

    generate
        if (1'b1) begin : g_host_phy_init
            sata_host_phy_adapter #(
                .EXPECTED_TIER (HOST_EXPECTED_TIER),
                .LOWEST_TIER   (HOST_LOWEST_TIER),
                .BOOT_REPLAY_1P5(HOST_BOOT_REPLAY_1P5),
                .BOOT_TABLE    (HOST_BOOT_TABLE),
                .TIER6_TABLE   (HOST_TIER6_TABLE),
                .CLK_MHZ       (125),
                .AUTO_LADDER_EN(HOST_AUTO_LADDER_EN),
                .HOST_WIN_US   (HOST_WIN_US),
                .DWELL_US      (HOST_DWELL_US),
                .ALIGN_LOSS_US (HOST_ALIGN_LOSS_US),
                .PROXY_EPOCH_CHECK(HOST_AUTO_LADDER_EN)
            ) u_host_phy_init (
                .clk             (drp_clk),
                .rst_n           (drp_rst_n),
                .start           (rate_start),
                .rx_cominit      (oob_rx_cominit_drp),
                .rx_comwake      (oob_rx_comwake_drp),
                .rx_active       (oob_rx_active_drp),
                .alignp_pulse    (host_alignp_pulse_drp),
                .align_locked    (align_locked_exp),
                .hp7_qualified   (link_hp7_done_drp),
                .hp6_accept      (host_hp6_accept_drp),
                .alignp_clean_level(alignp_clean_level_drp),
                .cdr_lock        (cdr_lock_drp),
                .link_lock       (link_align_drp),
                .rx_elecidle     (rx_elecidle_drp),
                .rst_busy_s      (rst_busy_s_drp),
                .fast_measured_tier (host_fast_tier_drp),
                .fast_measured_valid(host_fast_valid_drp),
                .fast_measured_stb  (host_fast_stb_drp),
                .rx_sync_valid   (host_sync_valid_drp),
                .oob_done        (rate_oob_done),
                .proxy_busy      (host_proxy_busy),
                .proxy_valid     (host_proxy_valid),
                .proxy_epoch     (host_proxy_epoch),
                .seq_commit      (rate_seq_commit),
                .seq_error       (seq_error),
                .phy_ready_gate  (ln2_ready_drp & ln3_ready_drp & ln3_pll_lock_drp),
                .oob_comreset    (host_oob_comreset),
                .oob_comwake     (host_oob_comwake),
                .oob_stop        (host_oob_stop),
                .link_rx_enable  (host_link_rx_enable),
                .link_tx_enable  (host_link_tx_enable),
                .tx_d10_2        (host_tx_d10_2),
                .tx_alignp       (host_tx_alignp),
                .hp7_clear       (host_hp7_clear),
                .hp6_accept_flush(host_hp6_accept_flush),
                .link_align_clear(host_link_align_clear),
                .seq_start       (host_seq_start),
                .seq_table_id    (host_seq_table),
                .dbg_state       (host_dbg_state),
                .state_now       (host_state_now),
                .dbg_boot_done   (host_dbg_boot_done),
                .dbg_boot_active (host_dbg_boot_active),
                .dbg_expected    (host_dbg_expected),
                .dbg_auto        (host_dbg_auto_drp),
                .rate_done       (host_rate_done),
                .phy_ready       (host_phy_ready)
            );
        end
    endgenerate

    assign link_rx_enable  = host_link_rx_enable;
    assign link_tx_enable  = host_link_tx_enable;
    assign link_hp7_accept = host_hp7_accept;

    // Legacy-controller-derived status outputs are constant in the active
    // host path; preserve those active values.
    assign rate_attempt = 2'b00;
    assign rate_busy    = 1'b0;
    assign rate_error   = 1'b0;
    assign rate_state   = 4'h0;
    assign rate_done    = host_rate_done;

    wire [1:0] host_pll_lock_clk;
    sata_cdc_level #(.WIDTH(2)) u_host_pll_lock_dbg_sync (
        .dst_clk   (clk),
        .dst_rst_n (por_n),
        .src_level ({ln3_pll_lock, ln2_pll_lock}),
        .dst_level (host_pll_lock_clk)
    );
    // Diagnostic-only host status (printed oh[9:0] / debug_sd2_host[25:16]):
    // level signals only; pulse events remain in the auto3 sticky bits.
    // drp_clk is physically oob_clk (same net), so tx_clk_alive is in the
    // same physical domain; the vector is level-synced to the console clk.
    // This field is read-only telemetry and does not feed functional logic.
    wire [9:0] host_dbg_status_drp = {
        2'b0,                  // [9:8] reserved (tied 0)
        tx_clk_alive,          // [7] printed oh[7]
        hp11_proxy_busy,       // [6] printed oh[6]
        hp11_proxy_failed,     // [5] printed oh[5]
        hp11_rate_valid,       // [4] printed oh[4]
        seq_busy,              // [3] printed oh[3]
        ln3_pll_lock_drp,      // [2] printed oh[2]
        ln3_ready_drp,         // [1] printed oh[1]
        ln2_ready_drp          // [0] printed oh[0]
    };
    wire [9:0] host_dbg_status_clk;
    sata_cdc_level #(.WIDTH(10)) u_host_status_dbg_sync (
        .dst_clk   (clk),
        .dst_rst_n (por_n),
        .src_level (host_dbg_status_drp),
        .dst_level (host_dbg_status_clk)
    );
    wire [31:0] eidle_reset_raw;
    wire        seq_commit_t12;

    wire [419:0] phase_trace_snap_clk;
    wire [31:0] host_auto2_live_drp = host_dbg_auto_drp[63:32];
    generate
        if (HOST_AUTO_3G_PHASE_TRACE) begin : g_auto_3g_phase_trace
            sata_auto_3g_phase_trace u_phase_trace (
                .drp_clk        (drp_clk),
                .drp_rst_n      (drp_rst_n),
                .clk            (clk),
                .rst_n          (por_n),
                .host_state     (host_state_now),
                .auto2_live     (host_auto2_live_drp),
                .table12_commit (seq_commit_t12),
                .table11_commit (rate_seq_commit && (host_seq_table == 4'd11)),
                .host_rate_done (host_rate_done),
                .host_alignp_pulse(host_alignp_pulse_drp),
                .align_locked   (align_locked_exp),
                .host_comreset  (host_oob_comreset),
                .host_comwake   (host_oob_comwake),
                .peer_cominit   (oob_rx_cominit_drp),
                .peer_comwake   (oob_rx_comwake_drp),
                .peer_rx_active (oob_rx_active_drp),
                .cdr_lock       (cdr_lock_drp),
                .rx_sync_valid  (host_sync_valid_drp),
                .link_align_drp (link_align_drp),
                .host_link_rx_enable(host_link_rx_enable),
                .rate_error     (rate_error),
                .ln2_signal_detect(ln2_signal_detect),
                .ln2_ready      (ln2_ready_drp),
                .phy_align_drp  (phy_align_drp),
                .link_phase_trace(link_phase_trace),
                .snapshot       (phase_trace_snap_clk)
            );
        end else begin : g_no_auto_3g_phase_trace
            assign phase_trace_snap_clk = 420'd0;
        end
    endgenerate

    wire [31:0] debug_sd2_host = {
        host_dbg_state, host_pll_lock_clk[1], host_pll_lock_clk[0],
        2'b0,
        host_dbg_status_clk[7:0],
        host_dbg_boot_done, host_dbg_boot_active, host_dbg_expected,
        HOST_AUTO_3G_PHASE_TRACE
        ? (snap_page == 2'b01 ? phase_trace_snap_clk[279:268] :
           snap_page == 2'b10 ? phase_trace_snap_clk[419:408] :
                                phase_trace_snap_clk[139:128])
        : 12'b0
    };
    assign debug_sd2 = debug_sd2_host;

    wire [95:0] host_dbg_auto_clk;
    sata_cdc_level #(.WIDTH(96)) u_host_auto_dbg_sync (
        .dst_clk   (clk),
        .dst_rst_n (por_n),
        .src_level (host_dbg_auto_drp),
        .dst_level (host_dbg_auto_clk)
    );
    assign debug_auto = HOST_AUTO_3G_PHASE_TRACE
        ? (snap_page == 2'b01 ? phase_trace_snap_clk[267:172] :
           snap_page == 2'b10 ? phase_trace_snap_clk[407:312] :
                                phase_trace_snap_clk[127:32])
        : host_dbg_auto_clk;

    assign rate_seq_tgl       = 1'b0;
    assign oob_comreset_tgl   = cr_tgl_drp;
    assign oob_comwake_tgl    = cw_tgl_drp;

    sata_drp_subsystem #(
        .HP11_TIMEOUT_CYCLES(6750),
        .RELOCK_RELEASE_WORD(RELOCK_RELEASE_WORD)
    ) u_drp (
        .clk             (drp_clk),
        .rst_n           (drp_rst_n),
        // Runtime eidle writes are handled by u_eidle_fast; this task only
        // performs the boot write and readback probe.
        .eidle_req       (1'b0),
        .eidle_csr_addr  (eidle_peek_addr),
        .dbg_wr_start    (dbg_wr_start),
        .dbg_addr        (eidle_peek_addr),
        .dbg_wrdata      (dbg_wr_data),
        .dbg_busy        (),
        .dbg_rd_start    (1'b0),
        .dbg_rd_addr     (24'h0),
        .dbg_rd_busy     (),
        .dbg_rd_done     (),
        .dbg_rd_data     (),
        .eidle_applied   (),
        .eidle_csr_normal(eidle_csr_normal),
        .eidle_probe_count(),
        .eidle_busy      (eidle_busy),
        .eidle_reset     (eidle_reset_raw),
        .seq_start       (host_seq_start),
        .seq_enable      (1'b1),
        .seq_cancel      (1'b0),
        .seq_table_id    (host_seq_table),
        .seq_busy        (seq_busy),
        .seq_done        (),
        .seq_error       (seq_error),
        .seq_commit      (rate_seq_commit),
        .seq_commit_t12  (seq_commit_t12),
        .drp_addr        (drp_addr),
        .drp_wren        (drp_wren),
        .drp_wrdata      (drp_wrdata),
        .drp_strb        (drp_strb),
        .drp_rden        (drp_rden),
        .drp_ready       (drp_ready),
        .drp_rdvld       (drp_rdvld),
        .drp_rddata      (drp_rddata),
        .drp_resp        (drp_resp_a)
    );

    // -----------------------------------------------------------------------
    // Fast eidle path
    //
    // Runtime 1/7 toggles bypass sata_drp_eidle, the local arbiter and the
    // Gowin UPAR arbiter.  The boot write/readback stays on the normal DRP
    // path; only eidle_csr_normal is consumed here.
    // -----------------------------------------------------------------------
    assign eidle_csr_readback = HOST_AUTO_3G_PHASE_TRACE
        ? (snap_page == 2'b01 ? phase_trace_snap_clk[171:140] :
           snap_page == 2'b10 ? phase_trace_snap_clk[311:280] :
                                phase_trace_snap_clk[31:0])
        : eidle_reset_raw;

    sata_drp_eidle_fast u_eidle_fast (
        .clk              (drp_clk),
        .rst_n            (drp_rst_n),
        .eidle_req        (oob_tx_eidle_drp),
        .eidle_csr_normal (eidle_csr_normal),
        .holdoff          (hp11_fast_holdoff),
        .fast_req         (fast_eidle_req),
        .fast_addr        (fast_eidle_addr),
        .fast_wdata       (fast_eidle_wdata),
        .fast_strb        (fast_eidle_strb),
        .fast_ready       (fast_eidle_ready),
        .applied          (),
        .min_interval     (),
        .last_interval    (),
        .last_latency     ()
    );

    // -----------------------------------------------------------------------
    // Transmit path: OOB engine owns the line while it is active, otherwise
    // the link layer may stream data. This is the reserved link seam.
    // -----------------------------------------------------------------------
    wire [2:0] tx_status_sync;
    sata_cdc_level #(.WIDTH(3)) u_tx_status_sync (
        .dst_clk   (tx_word_clk),
        .dst_rst_n (tx_rst_n),
        .src_level ({oob_tx_busy, oob_tx_eidle, oob_tx_d10}),
        .dst_level (tx_status_sync)
    );

    wire tx_oob_active = tx_status_sync[2] & ~tx_status_sync[1];
    wire tx_oob_d10    = tx_status_sync[0];

    wire host_tx_d10_2_tx;
    sata_cdc_level #(.WIDTH(1)) u_host_d10_tx (
        .dst_clk   (tx_word_clk),
        .dst_rst_n (tx_rst_n),
        .src_level (host_tx_d10_2),
        .dst_level (host_tx_d10_2_tx)
    );

    assign tx_fifo_full = ln3_tx_full;

    // TX OOB selection: tx_oob_active/d10 drive the TX data mux.

    wire [79:0] ln3_tx_data  = tx_oob_active ? (tx_oob_d10 ? {8{10'h04A}} : {8{10'h078}})
                             : host_tx_d10_2_tx ? {8{10'h04A}}
                             : link_tx_data;
    wire        ln3_tx_wren  = tx_oob_active ? ~ln3_tx_full
                             : host_tx_d10_2_tx ? ~ln3_tx_full
                             : (link_tx_wren & ~ln3_tx_full);

    // -----------------------------------------------------------------------
    // SerDes primitive
    // -----------------------------------------------------------------------
    SerDes_Top u_serdes (
        .por_n_i(por_n),
        .fabric_clk_life_div(2'b00),

        .Customized_PHY_Top_q1_ln2_rx_pcs_clkout_o(rx_pcs_clk),
        .Customized_PHY_Top_q1_ln2_rx_data_o(link_rx_data),
        .Customized_PHY_Top_q1_ln2_rx_valid_o(link_rx_valid),
        .Customized_PHY_Top_q1_ln2_rx_fifo_aempty_o(ln2_rx_aempty),
        .Customized_PHY_Top_q1_ln2_signal_detect_o(ln2_signal_detect),
        .Customized_PHY_Top_q1_ln2_rx_cdr_lock_o(ln2_rx_cdr_lock),
        .Customized_PHY_Top_q1_ln2_pll_lock_o(ln2_pll_lock),
        .Customized_PHY_Top_q1_ln2_word_align_link_o(ln2_word_align_link),
        .Customized_PHY_Top_q1_ln2_k_lock_o(ln2_k_lock),
        .Customized_PHY_Top_q1_ln2_ready_o(ln2_ready),

        .Customized_PHY_Top_q1_ln3_tx_pcs_clkout_o(tx_pcs_clk),
        .Customized_PHY_Top_q1_ln3_pll_lock_o(ln3_pll_lock),
        .Customized_PHY_Top_q1_ln3_ready_o(ln3_ready),

        .Customized_PHY_Top_q1_ln2_rx_clk_i(rx_word_clk),
        .Customized_PHY_Top_q1_ln2_rx_fifo_rden_i(~ln2_rx_aempty),
        .Customized_PHY_Top_q1_ln2_tx_clk_i(rx_word_clk),
        .Customized_PHY_Top_q1_ln2_tx_data_i(80'b0),
        .Customized_PHY_Top_q1_ln2_tx_fifo_wren_i(1'b0),
        .Customized_PHY_Top_q1_ln2_pma_rstn_i(1'b1),
        .Customized_PHY_Top_q1_ln2_pcs_rx_rst_i(1'b0),
        .Customized_PHY_Top_q1_ln2_pcs_tx_rst_i(1'b0),
        .Customized_PHY_Top_q1_ln2_cc_clk_i(rx_word_clk),

        .Customized_PHY_Top_q1_ln3_rx_clk_i(tx_word_clk),
        .Customized_PHY_Top_q1_ln3_rx_fifo_rden_i(1'b0),
        .Customized_PHY_Top_q1_ln3_tx_clk_i(tx_word_clk),
        .Customized_PHY_Top_q1_ln3_tx_data_i(ln3_tx_data),
        .Customized_PHY_Top_q1_ln3_tx_fifo_wren_i(ln3_tx_wren),
        .Customized_PHY_Top_q1_ln3_tx_fifo_full_o(ln3_tx_full),
        .Customized_PHY_Top_q1_ln3_pma_rstn_i(1'b1),
        .Customized_PHY_Top_q1_ln3_pcs_rx_rst_i(1'b0),
        .Customized_PHY_Top_q1_ln3_pcs_tx_rst_i(1'b0),
        .Customized_PHY_Top_q1_ln3_cc_clk_i(tx_word_clk),

        .Customized_PHY_Top_drp_clk_o(drp_clk),
        .Customized_PHY_Top_drp_ready_o(drp_ready),
        .Customized_PHY_Top_drp_rdvld_o(drp_rdvld),
        .Customized_PHY_Top_drp_rddata_o(drp_rddata),
        .Customized_PHY_Top_drp_resp_o(drp_resp_a),
        .Customized_PHY_Top_drp_addr_i(drp_addr),
        .Customized_PHY_Top_drp_wren_i(drp_wren),
        .Customized_PHY_Top_drp_wrdata_i(drp_wrdata),
        .Customized_PHY_Top_drp_strb_i(drp_strb),
        .Customized_PHY_Top_drp_rden_i(drp_rden),

        .fast_eidle_req  (fast_eidle_req),
        .fabric_ln1_ctrl_i(2'b11), // SATA: LN1 unused, keep normal
        .upar_clk_fabric_i(oob_clk), // UPAR clock from fabric
        .fast_eidle_addr (fast_eidle_addr),
        .fast_eidle_wdata(fast_eidle_wdata),
        .fast_eidle_strb (fast_eidle_strb),
        .fast_eidle_ready(fast_eidle_ready),
        .fast_eidle_busy (),

        // Q1 LN1 group (SFP1 loopback lane): held in reset and unused here.
        // Only one group may drive the quad's DRP at a time; this one is
        // tied off and its lane PMA stays in reset.
        .Customized_PHY_Q1L1_q1_ln1_rx_clk_i(rx_word_clk),
        .Customized_PHY_Q1L1_q1_ln1_rx_fifo_rden_i(1'b0),
        .Customized_PHY_Q1L1_q1_ln1_tx_clk_i(tx_word_clk),
        .Customized_PHY_Q1L1_q1_ln1_tx_data_i(80'b0),
        .Customized_PHY_Q1L1_q1_ln1_tx_fifo_wren_i(1'b0),
        .Customized_PHY_Q1L1_q1_ln1_pma_rstn_i(1'b0),
        .Customized_PHY_Q1L1_q1_ln1_pcs_rx_rst_i(1'b1),
        .Customized_PHY_Q1L1_q1_ln1_pcs_tx_rst_i(1'b1),
        .Customized_PHY_Q1L1_q1_ln1_cc_clk_i(tx_word_clk),
        .Customized_PHY_Q1L1_drp_addr_i(24'h000000),
        .Customized_PHY_Q1L1_drp_wren_i(1'b0),
        .Customized_PHY_Q1L1_drp_wrdata_i(32'h00000000),
        .Customized_PHY_Q1L1_drp_strb_i(8'h00),
        .Customized_PHY_Q1L1_drp_rden_i(1'b0)
    );

endmodule
