// sfp1_loopback: Q1 LN1 SerDes bring-up test for the external SFP loopback.
//
// The Q1L1 group of SerDes_Top (Q1 Lane1) is configured for 8B10B, K28.5
// word alignment and two-word clock correction on master lane Q1 Lane1.
// The SATA group (LN2/LN3) is held in reset in this build.
// This module streams a repeating ALIGN-style group and checks what the
// loopback returns:
//
//   TX word (8 characters, 80 bits):
//     K28.5, D10.2, D10.2, D21.5, N, N+1, N+2, N+3     (N += 4 per word)
//
//   BC 4A is also the clock-correction pattern; the K28.5 head is what the
//   IP word aligner locks to.
//
// The checker is rotation safe: the 8-character window the IP presents does
// not have to start at the K28.5, so the head is verified modulo-8 from the
// detected K position.  Data integrity is inferred from adjacent-byte
// increments, which survive any window rotation and ALIGN insert/delete.
//
// Counters live in the RX fabric clock domain, are Gray coded and
// synchronized into the 50 MHz console domain (same scheme as sata_rx_mon).
module sfp1_loopback #(
    parameter USE_DRP_LOADER = 1'b0
) (
    input  wire        por_n,
    input  wire        clk,           // 50 MHz console domain
    input  wire        tx_clk,        // TX word clock (line/80)
    input  wire        rx_clk,        // RX word clock (line/80)
    input  wire        oob_clk,       // free-running 125 MHz OOB clock
    input  wire        oob_disable,   // console 'x': static eidle hold (t=3)
    input  wire [1:0]  tx_mode,       // console 't': 0 ALIGN, 1 K28.5, 2 D21.5, 3 OOB
    input  wire        tx_vld_shot,   // console 'h': drain + 2-write hold shot
    input  wire        tx_vld_hold,   // console 'H': continuous wren hold
    input  wire [1:0]  cm_life_div,
    input  wire        t2a_trig_low,   // console 'y': T2a low-only triple
    input  wire        t2a_trig_comb,  // console 'Y': T2a combined triple
    input  wire        t2a_trig_read,  // console 'u': T2a read-only triple
    input  wire        peek_trig,      // console 'E': peek 0x80881c+ln*0x14
    input  wire [1:0]  peek_sel,       // console 'a' sel[1:0]: LN0..LN3
    input  wire        peek_wr_trig,   // console 'w'/'W': poke dbg_wr_data
    input  wire [31:0] peek_wr_data,   // console dbg_wr_data (1 or FFFFFFFF)
    input  wire        peek_wr_full,   // console 'W' in SFP1: full-word FF
    output wire        peek_ok_tgl,    // toggles per clean E/W completion
    output wire [31:0] t2a_rdata,      // last T2a/peek readback (clk domain)
    output wire        t2a_done,       // sticky to next trigger
    output wire        t2a_err,        // sticky DRP resp seen

    output wire        tx_pcs_clk,    // to clk_init word clocks
    output wire        rx_pcs_clk,

    output wire        pll_lock,
    output wire        ready,
    output wire        signal_detect,
    output wire        cdr_lock,
    output wire        k_lock,
    output wire        word_align_link,

    output wire [7:0]  word_cnt,      // valid RX words seen
    output wire [7:0]  align_cnt,     // ALIGN heads (K28.5+D10.2+D10.2+D21.5)
    output wire [7:0]  inc_cnt,       // adjacent-byte increments
    output wire [7:0]  err_cnt,       // 8B10B decode/disparity/head errors
    output wire [2:0]  align_slot,    // last K28.5 character position

    // Debug visibility for the SFP1 bring-up.
    output wire [7:0]  dbg_drp_index,
    output wire        dbg_drp_done,
    output wire        dbg_ip_ready,
    output wire        dbg_tx_afull,
    output wire        dbg_tx_full,
    output wire        dbg_rx_aempty,
    output wire        dbg_rx_empty,
    output wire        dbg_txclk_hb,
    output wire        dbg_rxclk_hb,
    output wire        dbg_txwr_hb,
    output wire        dbg_rxrd_hb,
    output wire [7:0]  dbg_tx_wr_cnt,
    output wire [7:0]  dbg_rx_rd_cnt,
    output wire [19:0] dbg_tx_word,
    output wire [4:0]  dbg_tx_wrusewd,

    // OOB test visibility (second test path; console 't' = 3).
    output wire        dbg_eidle_normal,
    output wire        dbg_eidle_busy,
    output wire [7:0]  dbg_eidle_probe,
    output wire [15:0] dbg_oob_gap,
    output wire [3:0]  dbg_oob_burst,
    output wire [1:0]  dbg_oob_class,
    output wire [15:0] dbg_eidle_min,
    // TX-waveform telemetry (no new console-ROM fields; packed into the zero
    // fields of txm/ol by top.v): last RX burst-high width (oob_clk) and last
    // UPAR eidle write latency in drp_clk_o cycles.  Latency exposes only
    // [13:0] (upper 2b dropped; practical values are < 100, min 7).
    output wire [15:0] dbg_oob_lasthi,
    output wire [13:0] dbg_eidle_lastlat,
    output wire        drp_clk
);

    // Q1L1 OOB waveform: nominal SATA timing (all trims zero).
    localparam integer OOB_RESET_GAP_TRIM = 0;
    localparam integer OOB_WAKE_GAP_TRIM  = 0;
    localparam integer OOB_EIDLE_PRECOMP = 0;
    localparam integer OOB_WAKE_PRECOMP = 0;
    localparam integer OOB_RESET_DEASSERT_EXTRA = 0;
    // Burst-shortening changes the observed gap rather than the returned
    // high time; keep disabled.
    localparam integer OOB_BURST_SHORTEN  = 0;

    localparam [9:0] CH_K285 = {1'b0, 1'b1, 8'hBC};
    localparam [9:0] CH_D102 = {1'b0, 1'b0, 8'h4A};
    localparam [9:0] CH_D215 = {1'b0, 1'b0, 8'hB5};
    localparam [79:0] PATTERN_D24_3 = {8{10'h078}};
    localparam [79:0] PATTERN_D10_2 = {8{10'h04A}};

    // -----------------------------------------------------------------------
    // Transmit pattern
    // -----------------------------------------------------------------------
    reg [1:0] tx_rst_sync;
    always @(posedge tx_clk or negedge por_n) begin
        if (!por_n)
            tx_rst_sync <= 2'b00;
        else
            tx_rst_sync <= {tx_rst_sync[0], 1'b1};
    end
    wire tx_rst_n = tx_rst_sync[1];

    reg  [7:0]  tx_ctr;
    wire [79:0] tx_word_align = { {1'b0, 1'b0, (tx_ctr + 8'd3)},
                                  {1'b0, 1'b0, (tx_ctr + 8'd2)},
                                  {1'b0, 1'b0, (tx_ctr + 8'd1)},
                                  {1'b0, 1'b0,  tx_ctr},
                                  CH_D215, CH_D102, CH_D102, CH_K285 };
    wire [79:0] tx_word_data = (tx_mode == 2'd1) ? {8{CH_K285}}  :
                               (tx_mode == 2'd2) ? {8{CH_D215}}  :
                                                   tx_word_align;
    wire [79:0] tx_word;

    always @(posedge tx_clk or negedge tx_rst_n) begin
        if (!tx_rst_n)
            tx_ctr <= 8'd0;
        else
            tx_ctr <= tx_ctr + 8'd4;
    end

    // -----------------------------------------------------------------------
    // SerDes primitive
    // -----------------------------------------------------------------------
    wire [87:0] rx_data;
    wire        rx_valid;
    wire        rx_aempty;
    wire        rx_empty;
    wire [4:0]  rx_rdusewd;
    wire [4:0]  tx_wrusewd;
    wire        tx_afull;
    wire        tx_full;
    wire        refclk_o;
    wire        ip_pll_lock;
    wire        ip_ready;
    wire        ip_signal_detect;
    wire        ip_cdr_lock;
    wire        ip_k_lock;
    wire        ip_word_align_link;
    wire [31:0] drp_rddata;
    wire        drp_clk_o;
    wire        drp_ready_o;
    wire        drp_rdvld_o;
    wire        drp_resp_o;
    wire [23:0] sfp1_drp_addr;
    wire        sfp1_drp_wren;
    wire [31:0] sfp1_drp_wrdata;
    wire [7:0]  sfp1_drp_strb;
    wire        sfp1_drp_rden;
    wire        sfp1_drp_done;

    // Fast eidle bypass for the Q1L1 loopback lane.
    wire        fast_eidle_req;
    wire [23:0] fast_eidle_addr;
    wire [31:0] fast_eidle_wdata;
    wire [7:0]  fast_eidle_strb;
    wire        fast_eidle_ready;

    wire tx_fifo_wren;
    wire rx_fifo_rden = ~rx_aempty;

    SerDes_Top u_serdes (
        .por_n_i(por_n),
        .fabric_clk_life_div(cm_life_div),

        // Fast eidle bypass for the Q1L1 loopback lane.
        .fast_eidle_req(fast_eidle_req),
        .fabric_ln1_ctrl_i(ln1_ctrl),
        .upar_clk_fabric_i(oob_clk),
        .fast_eidle_addr(fast_eidle_addr),
        .fast_eidle_wdata(fast_eidle_wdata),
        .fast_eidle_strb(fast_eidle_strb),
        .fast_eidle_ready(fast_eidle_ready),

        // Q1 LN2/LN3 group (SATA): held in reset, unused in the loopback test.
        .Customized_PHY_Top_q1_ln2_rx_clk_i(rx_clk),
        .Customized_PHY_Top_q1_ln2_rx_fifo_rden_i(1'b0),
        .Customized_PHY_Top_q1_ln2_tx_clk_i(tx_clk),
        .Customized_PHY_Top_q1_ln2_tx_data_i(80'b0),
        .Customized_PHY_Top_q1_ln2_tx_fifo_wren_i(1'b0),
        .Customized_PHY_Top_q1_ln2_pma_rstn_i(1'b0),
        .Customized_PHY_Top_q1_ln2_pcs_rx_rst_i(1'b1),
        .Customized_PHY_Top_q1_ln2_pcs_tx_rst_i(1'b1),
        .Customized_PHY_Top_q1_ln2_cc_clk_i(tx_clk),
        .Customized_PHY_Top_q1_ln3_rx_clk_i(rx_clk),
        .Customized_PHY_Top_q1_ln3_rx_fifo_rden_i(1'b0),
        .Customized_PHY_Top_q1_ln3_tx_clk_i(tx_clk),
        .Customized_PHY_Top_q1_ln3_tx_data_i(80'b0),
        .Customized_PHY_Top_q1_ln3_tx_fifo_wren_i(1'b0),
        .Customized_PHY_Top_q1_ln3_pma_rstn_i(1'b0),
        .Customized_PHY_Top_q1_ln3_pcs_rx_rst_i(1'b1),
        .Customized_PHY_Top_q1_ln3_pcs_tx_rst_i(1'b1),
        .Customized_PHY_Top_q1_ln3_cc_clk_i(tx_clk),
        .Customized_PHY_Top_drp_addr_i(24'h000000),
        .Customized_PHY_Top_drp_wren_i(1'b0),
        .Customized_PHY_Top_drp_wrdata_i(32'h00000000),
        .Customized_PHY_Top_drp_strb_i(8'h00),
        .Customized_PHY_Top_drp_rden_i(1'b0),

        // Q1 LN1 group (loopback lane): fully connected.
        .Customized_PHY_Q1L1_q1_ln1_rx_pcs_clkout_o(rx_pcs_clk),
        .Customized_PHY_Q1L1_q1_ln1_rx_data_o(rx_data),
        .Customized_PHY_Q1L1_q1_ln1_rx_fifo_rdusewd_o(rx_rdusewd),
        .Customized_PHY_Q1L1_q1_ln1_rx_fifo_aempty_o(rx_aempty),
        .Customized_PHY_Q1L1_q1_ln1_rx_fifo_empty_o(rx_empty),
        .Customized_PHY_Q1L1_q1_ln1_rx_valid_o(rx_valid),
        .Customized_PHY_Q1L1_q1_ln1_tx_pcs_clkout_o(tx_pcs_clk),
        .Customized_PHY_Q1L1_q1_ln1_tx_fifo_wrusewd_o(tx_wrusewd),
        .Customized_PHY_Q1L1_q1_ln1_tx_fifo_afull_o(tx_afull),
        .Customized_PHY_Q1L1_q1_ln1_tx_fifo_full_o(tx_full),
        .Customized_PHY_Q1L1_q1_ln1_refclk_o(refclk_o),
        .Customized_PHY_Q1L1_q1_ln1_signal_detect_o(ip_signal_detect),
        .Customized_PHY_Q1L1_q1_ln1_rx_cdr_lock_o(ip_cdr_lock),
        .Customized_PHY_Q1L1_q1_ln1_pll_lock_o(ip_pll_lock),
        .Customized_PHY_Q1L1_q1_ln1_k_lock_o(ip_k_lock),
        .Customized_PHY_Q1L1_q1_ln1_word_align_link_o(ip_word_align_link),
        .Customized_PHY_Q1L1_q1_ln1_ready_o(ip_ready),

        .Customized_PHY_Q1L1_drp_clk_o(drp_clk_o),
        .Customized_PHY_Q1L1_drp_ready_o(drp_ready_o),
        .Customized_PHY_Q1L1_drp_rdvld_o(drp_rdvld_o),
        .Customized_PHY_Q1L1_drp_rddata_o(drp_rddata),
        .Customized_PHY_Q1L1_drp_resp_o(drp_resp_o),

        .Customized_PHY_Q1L1_q1_ln1_rx_clk_i(rx_clk),
        .Customized_PHY_Q1L1_q1_ln1_rx_fifo_rden_i(rx_fifo_rden),
        .Customized_PHY_Q1L1_q1_ln1_tx_clk_i(tx_clk),
        .Customized_PHY_Q1L1_q1_ln1_tx_data_i(tx_word),
        .Customized_PHY_Q1L1_q1_ln1_tx_fifo_wren_i(tx_fifo_wren),
        .Customized_PHY_Q1L1_q1_ln1_pma_rstn_i(1'b1),
        .Customized_PHY_Q1L1_q1_ln1_pcs_rx_rst_i(1'b0),
        .Customized_PHY_Q1L1_q1_ln1_pcs_tx_rst_i(1'b0),
        .Customized_PHY_Q1L1_q1_ln1_cc_clk_i(tx_clk),

        .Customized_PHY_Q1L1_drp_addr_i(sfp1_drp_addr),
        .Customized_PHY_Q1L1_drp_wren_i(sfp1_drp_wren),
        .Customized_PHY_Q1L1_drp_wrdata_i(sfp1_drp_wrdata),
        .Customized_PHY_Q1L1_drp_strb_i(sfp1_drp_strb),
        .Customized_PHY_Q1L1_drp_rden_i(sfp1_drp_rden)
    );

    assign drp_clk = drp_clk_o;

    // The combined IP's static csr carries the Q1L1 1.5G image, so the DRP
    // loader is disabled by default.  The Q1L1 DRP port then belongs to the
    // eidle controller (OOB test).  With USE_DRP_LOADER=1 the loader runs
    // first and the eidle controller takes over after the table completes.
    wire [7:0]  sfp1_drp_index;
    wire        ldr_done;
    wire [23:0] ldr_addr;
    wire        ldr_wren;
    wire [31:0] ldr_wrdata;
    wire [7:0]  ldr_strb;
    wire        ldr_rden;

    generate
    if (USE_DRP_LOADER) begin : g_drp_load
        sfp1_drp_load u_drp_load (
            .clk       (drp_clk_o),
            .rst_n     (por_n),
            .drp_addr  (ldr_addr),
            .drp_wren  (ldr_wren),
            .drp_wrdata(ldr_wrdata),
            .drp_strb  (ldr_strb),
            .drp_rden  (ldr_rden),
            .drp_ready (drp_ready_o),
            .done      (ldr_done),
            .index     (sfp1_drp_index)
        );
    end else begin : g_static_cfg
        assign ldr_addr   = 24'h000000;
        assign ldr_wren   = 1'b0;
        assign ldr_wrdata = 32'h00000000;
        assign ldr_strb   = 8'h00;
        assign ldr_rden   = 1'b0;
        assign ldr_done   = 1'b1;
        assign sfp1_drp_index = 8'h00;
    end
    endgenerate

    // -----------------------------------------------------------------------
    // OOB test path (second test set; console 't' = 3 selects it)
    //
    // The SATA OOB transmitter and receiver run on the free-running 125 MHz
    // oob_clk.  One train is issued every ~16.8 ms, alternating between
    // COMRESET (320 ns gap) and COMWAKE (106.7 ns gap); the eidle controller
    // writes Q1 LN1 0x9005a4 (1 = squelch, 7 = transmit) through the group
    // DRP port.  The same loopback returns the bursts to the RX, so both OOB
    // classes can be checked without a SATA peer.
    // -----------------------------------------------------------------------
    reg [1:0] oob_rst_sync;
    always @(posedge oob_clk or negedge por_n) begin
        if (!por_n)
            oob_rst_sync <= 2'b00;
        else
            oob_rst_sync <= {oob_rst_sync[0], 1'b1};
    end
    wire por_n_oob = oob_rst_sync[1];

    reg [20:0] oob_period;
    reg        oob_phase;
    reg        oob_start_cr;
    reg        oob_start_cw;
    wire       oob_start = oob_start_cr | oob_start_cw;
    always @(posedge oob_clk or negedge por_n_oob) begin
        if (!por_n_oob) begin
            oob_period   <= 21'd0;
            oob_phase    <= 1'b0;
            oob_start_cr <= 1'b0;
            oob_start_cw <= 1'b0;
        end else if (oob_period == 21'h1FFFFF) begin
            // Trains always alternate CR/CW (CR-only mode removed).
            oob_period   <= 21'd0;
            oob_phase    <= ~oob_phase;
            oob_start_cr <= ~oob_phase;
            oob_start_cw <=  oob_phase;
        end else begin
            oob_period   <= oob_period + 1'b1;
            oob_start_cr <= 1'b0;
            oob_start_cw <= 1'b0;
        end
    end

    wire oob_tx_eidle, oob_tx_busy, oob_tx_d10;
    sata_oob_tx #(
        .CLK_MHZ     (125),
        .BURST_COUNT (6),
        .RESET_GAP_TRIM_CYCLES (OOB_RESET_GAP_TRIM),
        .WAKE_GAP_TRIM_CYCLES  (OOB_WAKE_GAP_TRIM),
        .BURST_SHORTEN_CYCLES  (OOB_BURST_SHORTEN),
        .EIDLE_PRECOMP_CYCLES  (OOB_EIDLE_PRECOMP),
        .WAKE_PRECOMP_CYCLES   (OOB_WAKE_PRECOMP),
        .RESET_DEASSERT_EXTRA_CYCLES (OOB_RESET_DEASSERT_EXTRA)
    ) u_oob_tx (
        .clk            (oob_clk),
        .rst_n          (por_n_oob),
        .start_comreset (oob_start_cr),
        .start_comwake  (oob_start_cw),
        .stop           (1'b0),
        .tx_word_ce     (1'b1),
        .tx_full        (1'b0),
        .line_active    (1'b0),
        .eidle_req      (oob_tx_eidle),
        .tx_wren        (),
        .tx_data        (),
        .busy           (oob_tx_busy),
        .done           (),
        .d10_2          (oob_tx_d10),
        .state          ()
    );

    wire [15:0] oob_last_gap;
    wire [3:0]  oob_last_burst;
    wire [1:0]  oob_last_class;
    wire [15:0] oob_last_hi;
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
        .signal_detect  (ip_signal_detect),
        .inhibit        (1'b0),
        .clear          (oob_start),
        .wake_arm       (1'b0),
        .cominit_detect (),
        .comwake_detect (),
        .active         (),
        .gap_cycles     (),
        .burst_count    (),
        .gap_class      (),
        .last_gap       (oob_last_gap),
        .last_burst     (oob_last_burst),
        .last_class     (oob_last_class),
        .last_hi_dbg    (oob_last_hi),
        .wake_gap_count (),
        .wake_det_edges (),
        .wake_level_at_arm (),
        .wake_sd_rise_any (),
        .wake_sd_fall_any (),
        .wake_arm_seen  (),
        .wake_gap_any   ()
    );

    // OOB status crossing into the LN1 TX fabric clock.
    wire [2:0] oob_tx_stat_tx;
    sata_cdc_level #(.WIDTH(3)) u_oob_tx_stat_tx (
        .dst_clk   (tx_clk),
        .dst_rst_n (tx_rst_n),
        .src_level ({oob_tx_busy, oob_tx_eidle, oob_tx_d10}),
        .dst_level (oob_tx_stat_tx)
    );

    wire oob_mode = (tx_mode == 2'd3);
    wire oob_mode_tx;
    sata_cdc_level #(.WIDTH(1)) u_oob_mode_tx (
        .dst_clk   (tx_clk),
        .dst_rst_n (tx_rst_n),
        .src_level (oob_mode),
        .dst_level (oob_mode_tx)
    );

    wire oob_active_tx = oob_tx_stat_tx[2] & ~oob_tx_stat_tx[1] & oob_mode_tx;
    wire oob_d10_tx    = oob_tx_stat_tx[0];

    // Static-hold measurement: the console 'x' switch (when t=3) holds the
    // eidle request high.  Filter signal_detect like sata_oob_rx, record the
    // longest filtered-low interval, and count filtered high edges.  A
    // working hold has high_cnt=0; any high edge means the line left eidle.
    wire [1:0] static_hold_oob;
    sata_cdc_level #(.WIDTH(2)) u_static_hold_oob (
        .dst_clk   (oob_clk),
        .dst_rst_n (por_n_oob),
        .src_level ({oob_disable, oob_mode}),
        .dst_level (static_hold_oob)
    );
    wire static_hold_oob_w = static_hold_oob[1] & static_hold_oob[0];

    // CTRL_I eidle (SFP1/Q1LN1): the 808830[1:0] select stays 00
    // (default) so fabric owns eidle; 11 = normal differential, 00 = idle.
    // Driven from the OOB request (precomp already baked into oob_tx):
    // mode 0 forces 11, mode 3 follows the train, x-hold forces 00.
    // Reset-safe: static_hold_oob resets to 0 and oob_tx_eidle is mode-gated,
    // so CTRL idles at 11 and boot/link training is untouched.  Registered
    // once in oob_clk (reset 11) so no combinational glitch reaches the pin.
    // RX untouched.
    wire ln1_ctrl_eidle = (static_hold_oob == 2'b11) ? 1'b1 :
                          (static_hold_oob[0] ? oob_tx_eidle : 1'b0);
    reg [1:0] ln1_ctrl;
    always @(posedge oob_clk or negedge por_n_oob) begin
        if (!por_n_oob)
            ln1_ctrl <= 2'b11;
        else
            ln1_ctrl <= ln1_ctrl_eidle ? 2'b00 : 2'b11;
    end

    reg        sd_meta, sd_sync;
    reg  [1:0] sd_hist;
    reg        sd_filt;
    reg        sd_filt_d;
    reg [15:0] sd_low_cnt;
    reg [15:0] sd_low_max;
    reg [15:0] sd_low_last;
    reg  [3:0] sd_high_cnt;
    reg        static_hold_oob_d;

    wire [2:0] sd_filt_next = {sd_hist, sd_sync};

    always @(posedge oob_clk or negedge por_n_oob) begin
        if (!por_n_oob) begin
            sd_meta   <= 1'b0;
            sd_sync   <= 1'b0;
            sd_hist   <= 2'b00;
            sd_filt   <= 1'b0;
            sd_filt_d <= 1'b0;
        end else begin
            sd_meta   <= ip_signal_detect;
            sd_sync   <= sd_meta;
            sd_hist   <= sd_filt_next[1:0];
            sd_filt_d <= sd_filt;

            if (sd_filt_next == 3'b111)
                sd_filt <= 1'b1;
            else if (sd_filt_next == 3'b000)
                sd_filt <= 1'b0;
        end
    end

    always @(posedge oob_clk or negedge por_n_oob) begin
        if (!por_n_oob) begin
            sd_low_cnt      <= 16'd0;
            sd_low_max      <= 16'd0;
            sd_low_last     <= 16'd0;
            sd_high_cnt     <= 4'd0;
            static_hold_oob_d <= 1'b0;
        end else begin
            static_hold_oob_d <= static_hold_oob_w;

            if (static_hold_oob_w && !static_hold_oob_d) begin
                sd_low_cnt  <= 16'd0;
                sd_low_max  <= 16'd0;
                sd_low_last <= 16'd0;
                sd_high_cnt <= sd_filt ? 4'd1 : 4'd0;
            end else if (!sd_filt) begin
                if (sd_low_cnt != 16'hffff)
                    sd_low_cnt <= sd_low_cnt + 16'd1;
                if (sd_low_cnt > sd_low_max)
                    sd_low_max <= sd_low_cnt;
            end else begin
                if (sd_low_cnt != 16'd0) begin
                    sd_low_last <= sd_low_cnt;
                    if (sd_low_cnt > sd_low_max)
                        sd_low_max <= sd_low_cnt;
                end
                sd_low_cnt <= 16'd0;
            end

            if (static_hold_oob_w && sd_filt && !sd_filt_d &&
                (sd_high_cnt != 4'hf))
                sd_high_cnt <= sd_high_cnt + 4'd1;
        end
    end

    assign tx_word = oob_active_tx ? (oob_d10_tx ? PATTERN_D10_2 : PATTERN_D24_3)
                                   : tx_word_data;

    reg tx_shot_s1, tx_shot_s2, tx_shot_s3;
    reg tx_hold_s1, tx_hold_s2;
    always @(posedge tx_clk or negedge tx_rst_n) begin
        if (!tx_rst_n) begin
            tx_shot_s1 <= 1'b0;
            tx_shot_s2 <= 1'b0;
            tx_shot_s3 <= 1'b0;
            tx_hold_s1 <= 1'b0;
            tx_hold_s2 <= 1'b0;
        end else begin
            tx_shot_s1 <= tx_vld_shot;
            tx_shot_s2 <= tx_shot_s1;
            tx_shot_s3 <= tx_shot_s2;
            tx_hold_s1 <= tx_vld_hold;
            tx_hold_s2 <= tx_hold_s1;
        end
    end
    wire tx_shot_pulse = tx_shot_s2 & ~tx_shot_s3;

    localparam [1:0] VLD_IDLE = 2'd0, VLD_DRAIN = 2'd1, VLD_HOLD = 2'd2;
    reg [1:0]  vld_state;
    reg [1:0]  vld_hold_cnt;
    reg [9:0]  vld_drain_cnt;
    always @(posedge tx_clk or negedge tx_rst_n) begin
        if (!tx_rst_n) begin
            vld_state    <= VLD_IDLE;
            vld_hold_cnt <= 2'd0;
            vld_drain_cnt <= 10'd0;
        end else begin
            case (vld_state)
                VLD_IDLE: begin
                    vld_hold_cnt  <= 2'd0;
                    vld_drain_cnt <= 10'd0;
                    if (tx_shot_pulse && !oob_mode_tx)
                        vld_state <= VLD_DRAIN;
                end
                VLD_DRAIN: begin
                    if (tx_wrusewd == 5'd0) begin
                        vld_state    <= VLD_HOLD;
                        vld_hold_cnt <= 2'd1;
                    end else if (vld_drain_cnt == 10'h3FF) begin
                        vld_state <= VLD_IDLE;
                    end else begin
                        vld_drain_cnt <= vld_drain_cnt + 10'd1;
                    end
                end
                VLD_HOLD: begin
                    if (vld_hold_cnt == 2'd0)
                        vld_state <= VLD_IDLE;
                    else
                        vld_hold_cnt <= vld_hold_cnt - 2'd1;
                end
                default: vld_state <= VLD_IDLE;
            endcase
        end
    end
    wire tx_vld_block = tx_hold_s2 | (vld_state != VLD_IDLE);

    assign tx_fifo_wren = tx_vld_block ? 1'b0 :
                          (oob_mode_tx ? (oob_active_tx ? ~tx_full : 1'b0)
                                       : ~tx_afull);

    // OOB status crossing into the group DRP clock for the eidle controller.
    reg [1:0] drp_rst_sync;
    always @(posedge drp_clk_o or negedge por_n) begin
        if (!por_n)
            drp_rst_sync <= 2'b00;
        else
            drp_rst_sync <= {drp_rst_sync[0], 1'b1};
    end
    wire drp_rst_n = drp_rst_sync[1];

    wire [1:0] oob_tx_stat_drp;
    sata_cdc_level #(.WIDTH(2)) u_oob_tx_stat_drp (
        .dst_clk   (drp_clk_o),
        .dst_rst_n (drp_rst_n),
        .src_level ({oob_tx_eidle, oob_tx_d10}),
        .dst_level (oob_tx_stat_drp)
    );
    wire oob_mode_drp;
    sata_cdc_level #(.WIDTH(1)) u_oob_mode_drp (
        .dst_clk   (drp_clk_o),
        .dst_rst_n (drp_rst_n),
        .src_level (oob_mode),
        .dst_level (oob_mode_drp)
    );
    wire oob_eidle_drp = oob_tx_stat_drp[1] & oob_mode_drp;

    // Simple write-only eidle controller: boot-write 7, then follow the OOB
    // transmitter's eidle request with 1/7 writes.  Unlike the SATA bring-up
    // probe controller this does not gate on a readback, so continuous eidle
    // toggling cannot stall it.
    wire [23:0] eidle_addr;
    wire        eidle_wren;
    wire [31:0] eidle_wrdata;
    wire [7:0]  eidle_strb;
    wire        eidle_rden;
    wire        eidle_busy;
    wire        eidle_done;
    wire        eidle_rst_n = drp_rst_n & ldr_done;

    reg         eidle_applied;   // last written value: 0 = 7 normal, 1 = 1 idle
    reg         eidle_wr_val;
    reg         eidle_wr_req;
    reg         eidle_boot_done;
    reg  [7:0]  eidle_wr_count;

    // Static-hold test ('x' while in mode 3): hold the TX eidle request
    // high for as long as 'x' is on, and measure the longest
    // signal_detect low interval.  og= shows it in oob_clk cycles; oc=3
    // marks the static-hold test.
    wire oob_disable_drp;
    sata_cdc_level #(.WIDTH(1)) u_oob_disable_drp (
        .dst_clk   (drp_clk_o),
        .dst_rst_n (drp_rst_n),
        .src_level (oob_disable),
        .dst_level (oob_disable_drp)
    );

    wire static_hold_drp = oob_disable_drp & oob_mode_drp;
    // Runtime eidle register writes are enabled; the x-hold CTRL path is
    // handled separately.
    localparam EIDLE_REG_RUNTIME = 1'b1;
    wire eidle_req_eff = EIDLE_REG_RUNTIME ?
                         (static_hold_drp ? 1'b1 : oob_eidle_drp) : 1'b0;

    reg  [15:0] eidle_cycle;
    reg  [15:0] eidle_last_done_cycle;
    reg  [15:0] eidle_min_interval;

    sata_drp_ctrl u_eidle_drp (
        .clk        (drp_clk_o),
        .rst_n      (eidle_rst_n),
        .req        (eidle_wr_req),
        .we         (1'b1),
        .addr       (24'h9005a4),
        .wdata      (eidle_wr_val ? 32'h0000_0001 : 32'h0000_0007),
        .busy       (eidle_busy),
        .done       (eidle_done),
        .rdata      (),
        .drp_addr   (eidle_addr),
        .drp_wren   (eidle_wren),
        .drp_wrdata (eidle_wrdata),
        .drp_strb   (eidle_strb),
        .drp_rden   (eidle_rden),
        .drp_ready  (drp_ready_o),
        .drp_rdvld  (1'b0),
        .drp_rddata (32'h00000000),
        .drp_resp   (1'b0)
    );

    always @(posedge drp_clk_o or negedge eidle_rst_n) begin
        if (!eidle_rst_n) begin
            eidle_applied        <= 1'b0;
            eidle_wr_val         <= 1'b0;
            eidle_wr_req         <= 1'b1;
            eidle_boot_done      <= 1'b0;
            eidle_wr_count       <= 8'd0;
            eidle_cycle          <= 16'd0;
            eidle_last_done_cycle<= 16'd0;
            eidle_min_interval   <= 16'hFFFF;
        end else begin
            eidle_cycle <= eidle_cycle + 16'd1;

            if (eidle_wr_req) begin
                if (eidle_done) begin
                    eidle_wr_req    <= 1'b0;
                    eidle_applied   <= eidle_wr_val;
                    eidle_boot_done <= 1'b1;
                    eidle_wr_count  <= eidle_wr_count + 8'd1;

                    if (eidle_boot_done) begin
                        if (((eidle_cycle - eidle_last_done_cycle) != 16'd0) &&
                            ((eidle_cycle - eidle_last_done_cycle) < eidle_min_interval))
                            eidle_min_interval <= eidle_cycle - eidle_last_done_cycle;
                    end
                    eidle_last_done_cycle <= eidle_cycle;
                end
            end
            // Runtime eidle writes are handled by sata_drp_eidle_fast /
            // the direct SerDes_Top UPAR bypass.  This controller only
            // performs the initial boot write (7 = normal).
        end
    end

    // Fast write-only eidle controller for the SFP1 loopback OOB test.
    // The direct UPAR bypass in SerDes_Top is shared with the SATA group;
    // the arbiter still owns all non-eidle traffic.
    wire [15:0] fast_eidle_min;
    wire [15:0] fast_eidle_last;
    wire [15:0] fast_eidle_latency;
    wire        fast_eidle_applied;

    sata_drp_eidle_fast #(
        .CSR_ADDR (24'h9005a4)
    ) u_eidle_fast (
        .clk              (drp_clk_o),
        .rst_n            (eidle_rst_n),
        .eidle_req        (eidle_req_eff),
        .eidle_csr_normal (eidle_boot_done),
        .holdoff          (1'b0),
        .fast_req         (fast_eidle_req),
        .fast_addr        (fast_eidle_addr),
        .fast_wdata       (fast_eidle_wdata),
        .fast_strb        (fast_eidle_strb),
        .fast_ready       (fast_eidle_ready),
        .applied          (fast_eidle_applied),
        .min_interval     (fast_eidle_min),
        .last_interval    (fast_eidle_last),
        .last_latency     (fast_eidle_latency)
    );

    // Readiness is the completed boot write, not the instantaneous 1/7
    // runtime value; system_ready and the console `normal` field need to
    // stay stable while OOB toggles the CSR.
    wire eidle_normal = eidle_boot_done;
    wire [7:0] eidle_probe = eidle_wr_count;

    // All T2a/peek DRP-mux nets are declared here, ahead of the mux assigns
    // below, so no implicit 1-bit net can sneak in if widths change later.
    wire [23:0] peek_addr;
    wire        peek_wren;
    wire [31:0] peek_wrdata;
    wire [7:0]  peek_strb;
    wire        peek_rden;
    wire        peek_busy;
    wire        peek_done_drp;
    wire        peek_err_drp;
    wire [31:0] peek_rdata_drp;
    wire [31:0] t2a_rdata_raw;
    wire [31:0] peek_rdata;
    wire        peek_done;
    wire        peek_err;
    reg         peek_tgl;
    reg         peek_show;
    reg         peek_done_d;
    reg         peek_ok;
    reg         peek_wr_tgl;
    reg [1:0]   peek_wr_trig_dly;
    wire        peek_trig_drp;
    wire        peek_wr_trig_drp;
    wire [31:0] peek_wr_data_drp;
    wire        peek_wr_full_drp;
    wire [1:0]  peek_sel_drp;
    wire [23:0] t2a_addr;
    wire        t2a_wren;
    wire [31:0] t2a_wrdata;
    wire [7:0]  t2a_strb;
    wire        t2a_rden;
    wire        t2a_busy;

    assign sfp1_drp_addr   = t2a_busy ? t2a_addr   : (peek_busy ? peek_addr   : (ldr_done ? eidle_addr   : ldr_addr));
    assign sfp1_drp_wren   = t2a_busy ? t2a_wren   : (peek_busy ? peek_wren   : (ldr_done ? eidle_wren   : ldr_wren));
    assign sfp1_drp_wrdata = t2a_busy ? t2a_wrdata : (peek_busy ? peek_wrdata : (ldr_done ? eidle_wrdata : ldr_wrdata));
    assign sfp1_drp_strb   = t2a_busy ? t2a_strb   : (peek_busy ? peek_strb   : (ldr_done ? eidle_strb   : ldr_strb));
    assign sfp1_drp_rden   = t2a_busy ? t2a_rden   : (peek_busy ? peek_rden   : (ldr_done ? eidle_rden   : ldr_rden));

    // T2a trim writer: borrows the group DRP port only after boot
    // (eidle_boot_done) and only while busy; the boot write path is untouched.
    reg         t2a_low_tgl;
    reg         t2a_comb_tgl;
    reg         t2a_read_tgl;
    wire        t2a_low_drp;
    wire        t2a_comb_drp;
    wire        t2a_read_drp;
    wire        t2a_done_drp;
    wire        t2a_err_drp;
    wire [31:0] t2a_rdata_drp;

    always @(posedge clk or negedge por_n) begin
        if (!por_n) begin
            t2a_low_tgl  <= 1'b0;
            t2a_comb_tgl <= 1'b0;
            t2a_read_tgl <= 1'b0;
        end else begin
            if (t2a_trig_low)
                t2a_low_tgl <= ~t2a_low_tgl;
            if (t2a_trig_comb)
                t2a_comb_tgl <= ~t2a_comb_tgl;
            if (t2a_trig_read)
                t2a_read_tgl <= ~t2a_read_tgl;
        end
    end

    sata_cdc_level #(.WIDTH(1)) u_t2a_low_cdc (
        .dst_clk   (drp_clk_o),
        .dst_rst_n (drp_rst_n),
        .src_level (t2a_low_tgl),
        .dst_level (t2a_low_drp)
    );
    sata_cdc_level #(.WIDTH(1)) u_t2a_comb_cdc (
        .dst_clk   (drp_clk_o),
        .dst_rst_n (drp_rst_n),
        .src_level (t2a_comb_tgl),
        .dst_level (t2a_comb_drp)
    );
    sata_cdc_level #(.WIDTH(1)) u_t2a_read_cdc (
        .dst_clk   (drp_clk_o),
        .dst_rst_n (drp_rst_n),
        .src_level (t2a_read_tgl),
        .dst_level (t2a_read_drp)
    );

    sata_t2a_poke u_t2a (
        .clk            (drp_clk_o),
        .rst_n          (eidle_rst_n),
        .enable         (eidle_boot_done && !peek_busy),
        .trig_low_tgl   (t2a_low_drp),
        .trig_comb_tgl  (t2a_comb_drp),
        .trig_read_tgl  (t2a_read_drp),
        .busy           (t2a_busy),
        .done           (t2a_done_drp),
        .err            (t2a_err_drp),
        .last_rdata     (t2a_rdata_drp),
        .drp_addr       (t2a_addr),
        .drp_wren       (t2a_wren),
        .drp_wrdata     (t2a_wrdata),
        .drp_strb       (t2a_strb),
        .drp_rden       (t2a_rden),
        .drp_ready      (drp_ready_o),
        .drp_rdvld      (drp_rdvld_o),
        .drp_rddata     (drp_rddata),
        .drp_resp       (drp_resp_o)
    );

    sata_cdc_level #(.WIDTH(32)) u_t2a_rdata_cdc (
        .dst_clk   (clk),
        .dst_rst_n (por_n),
        .src_level (t2a_rdata_drp),
        .dst_level (t2a_rdata_raw)
    );
    sata_cdc_level #(.WIDTH(1)) u_t2a_done_cdc (
        .dst_clk   (clk),
        .dst_rst_n (por_n),
        .src_level (t2a_done_drp),
        .dst_level (t2a_done)
    );
    sata_cdc_level #(.WIDTH(1)) u_t2a_err_cdc (
        .dst_clk   (clk),
        .dst_rst_n (por_n),
        .src_level (t2a_err_drp),
        .dst_level (t2a_err)
    );

    // -----------------------------------------------------------------------
    // 8088 peek/poke: read-only E, read-modify-write W/w on addrs[sel][1:0].  Borrows the group DRP port below the
    // eidle engine (never mid-transaction: enable requires !eidle_busy &&
    // !t2a_busy && mode 0; press E/W in mode 0).  Result reuses the eidle
    // display slot while peek_show sticks; any T2a run hands it back.
    // T2a likewise waits out peek (its enable has !peek_busy).
    // (peek_* wires/regs are declared ahead of u_t2a; see above.)
    // -----------------------------------------------------------------------
    always @(posedge clk or negedge por_n) begin
        if (!por_n) begin
            peek_tgl    <= 1'b0;
            peek_show   <= 1'b0;
            peek_done_d <= 1'b0;
            peek_ok     <= 1'b0;
            peek_wr_tgl <= 1'b0;
            peek_wr_trig_dly <= 2'b00;
        end else begin
            peek_done_d <= peek_done;
            if (peek_trig)
                peek_tgl <= ~peek_tgl;
            // w/W sets wr_data and pulses in the SAME console cycle; the
            // two CDCs can skew by a cycle, so delay the toggle 2 cycles
            // (fire on 10, i.e. two cycles after the pulse) to let
            // wr_data settle before the edge is visible downstream.
            peek_wr_trig_dly <= {peek_wr_trig_dly[0], peek_wr_trig};
            if (peek_wr_trig_dly == 2'b10)
                peek_wr_tgl <= ~peek_wr_tgl;
            // A new E/W/w clears the stale value immediately; a T2a run
            // reclaims the shared display slot.  Edge-detect the sticky
            // done level so the slot never snaps back to peek data, and
            // only show clean reads (err => retry, slot keeps old value).
            // Completion toggle for scripting: flips once per CLEAN run,
            // so identical-value rereads are still detectable.  No flip on
            // err / dropped / gated runs — re-press after checking eidle=.
            if (peek_trig || peek_wr_trig ||
                t2a_trig_low || t2a_trig_comb || t2a_trig_read)
                peek_show <= 1'b0;
            else if (peek_done && !peek_done_d && !peek_err) begin
                peek_show <= 1'b1;
                peek_ok   <= ~peek_ok;
            end
        end
    end

    assign t2a_rdata = peek_show ? peek_rdata : t2a_rdata_raw;
    assign peek_ok_tgl = peek_ok;

    sata_cdc_level #(.WIDTH(1)) u_peek_trig_cdc (
        .dst_clk   (drp_clk_o),
        .dst_rst_n (drp_rst_n),
        .src_level (peek_tgl),
        .dst_level (peek_trig_drp)
    );
    sata_cdc_level #(.WIDTH(1)) u_peek_wr_full_cdc (
        .dst_clk   (drp_clk_o),
        .dst_rst_n (drp_rst_n),
        .src_level (peek_wr_full),
        .dst_level (peek_wr_full_drp)
    );
    sata_cdc_level #(.WIDTH(1)) u_peek_wr_trig_cdc (
        .dst_clk   (drp_clk_o),
        .dst_rst_n (drp_rst_n),
        .src_level (peek_wr_tgl),
        .dst_level (peek_wr_trig_drp)
    );
    sata_cdc_level #(.WIDTH(32)) u_peek_wr_data_cdc (
        .dst_clk   (drp_clk_o),
        .dst_rst_n (drp_rst_n),
        .src_level (peek_wr_data),
        .dst_level (peek_wr_data_drp)
    );
    sata_cdc_level #(.WIDTH(2)) u_peek_sel_cdc (
        .dst_clk   (drp_clk_o),
        .dst_rst_n (drp_rst_n),
        .src_level (peek_sel),
        .dst_level (peek_sel_drp)
    );

    sata_drp_peek4 u_peek (
        .clk            (drp_clk_o),
        .rst_n          (eidle_rst_n),
        .enable         (eidle_boot_done && !eidle_busy && !t2a_busy && !oob_mode_drp),
        .trig_tgl       (peek_trig_drp),
        .wr_trig_tgl    (peek_wr_trig_drp),
        .wr_data        (peek_wr_data_drp),
        .wr_full        (peek_wr_full_drp),
        .sel            (peek_sel_drp),
        .busy           (peek_busy),
        .done           (peek_done_drp),
        .err            (peek_err_drp),
        .rdata          (peek_rdata_drp),
        .ridx           (),
        .drp_addr       (peek_addr),
        .drp_wren       (peek_wren),
        .drp_wrdata     (peek_wrdata),
        .drp_strb       (peek_strb),
        .drp_rden       (peek_rden),
        .drp_ready      (drp_ready_o),
        .drp_rdvld      (drp_rdvld_o),
        .drp_rddata     (drp_rddata),
        .drp_resp       (drp_resp_o)
    );

    sata_cdc_level #(.WIDTH(32)) u_peek_rdata_cdc (
        .dst_clk   (clk),
        .dst_rst_n (por_n),
        .src_level (peek_rdata_drp),
        .dst_level (peek_rdata)
    );
    sata_cdc_level #(.WIDTH(1)) u_peek_done_cdc (
        .dst_clk   (clk),
        .dst_rst_n (por_n),
        .src_level (peek_done_drp),
        .dst_level (peek_done)
    );
    sata_cdc_level #(.WIDTH(1)) u_peek_err_cdc (
        .dst_clk   (clk),
        .dst_rst_n (por_n),
        .src_level (peek_err_drp),
        .dst_level (peek_err)
    );

    // -----------------------------------------------------------------------
    // Receive checker (rx fabric clock domain)
    // -----------------------------------------------------------------------
    reg [1:0] rx_rst_sync;
    always @(posedge rx_clk or negedge por_n) begin
        if (!por_n)
            rx_rst_sync <= 2'b00;
        else
            rx_rst_sync <= {rx_rst_sync[0], 1'b1};
    end
    wire rx_rst_n = rx_rst_sync[1];

    reg [7:0] is_k;
    reg [7:0] is_k285;
    reg [7:0] is_d10;
    reg [7:0] is_d215;
    reg [7:0] dec_err;
    reg [7:0] disp_err;
    reg [6:0] inc_hit;
    integer   i;

    always @(*) begin
        for (i = 0; i < 8; i = i + 1) begin
            is_k[i]    =  rx_data[10*i + 8];
            is_k285[i] =  rx_data[10*i + 8] & (rx_data[10*i +: 8] == 8'hBC);
            is_d10[i]  = ~rx_data[10*i + 8] & (rx_data[10*i +: 8] == 8'h4A);
            is_d215[i] = ~rx_data[10*i + 8] & (rx_data[10*i +: 8] == 8'hB5);
            dec_err[i] =  rx_data[80 + i];
            disp_err[i]=  rx_data[10*i + 9];
        end
        for (i = 0; i < 7; i = i + 1)
            inc_hit[i] = ~is_k[i] & ~is_k[i+1] &
                         (rx_data[10*(i+1) +: 8] == (rx_data[10*i +: 8] + 8'd1));
    end

    wire any_k = |is_k285;

    // K28.5 position in the window; the window rotation is stable, but the
    // head may wrap, so the follow-up characters are indexed modulo 8.
    reg [2:0] slot;
    integer   j;
    always @(*) begin
        slot = 3'd0;
        for (j = 0; j < 8; j = j + 1)
            if (is_k285[j])
                slot = j[2:0];
    end

    wire [2:0] slot_n1 = slot + 3'd1;
    wire [2:0] slot_n2 = slot + 3'd2;
    wire [2:0] slot_n3 = slot + 3'd3;

    wire head_ok = any_k & is_d10[slot_n1] & is_d10[slot_n2] & is_d215[slot_n3];
    wire head_bad = any_k & ~head_ok;

    wire [2:0] inc_this = inc_hit[0] + inc_hit[1] + inc_hit[2] +
                          inc_hit[3] + inc_hit[4] + inc_hit[5] + inc_hit[6];

    // Errors are only meaningful once word alignment is up: the first words
    // after PLL lock are expected to be garbage.
    reg [1:0] wa_sync;
    always @(posedge rx_clk or negedge por_n) begin
        if (!por_n)
            wa_sync <= 2'b00;
        else
            wa_sync <= {wa_sync[0], ip_word_align_link};
    end
    wire wa_rx = wa_sync[1];

    wire any_err = wa_rx & (|(dec_err | disp_err) | head_bad);

    reg [7:0] bin_word, bin_align, bin_inc, bin_err;
    reg [2:0] bin_slot;
    reg [7:0] gr_word, gr_align, gr_inc, gr_err;
    reg [2:0] gr_slot;

    wire [8:0] inc_sum = {1'b0, bin_inc} + {6'b0, inc_this};

    always @(posedge rx_clk or negedge rx_rst_n) begin
        if (!rx_rst_n) begin
            bin_word  <= 8'd0;
            bin_align <= 8'd0;
            bin_inc   <= 8'd0;
            bin_err   <= 8'd0;
            bin_slot  <= 3'd0;
        end else if (rx_valid) begin
            if (bin_word != 8'hFF)
                bin_word <= bin_word + 8'd1;
            if (head_ok) begin
                if (bin_align != 8'hFF)
                    bin_align <= bin_align + 8'd1;
                bin_slot <= slot;
            end
            if (inc_sum[8])
                bin_inc <= 8'hFF;
            else
                bin_inc <= inc_sum[7:0];
            if (any_err && (bin_err != 8'hFF))
                bin_err <= bin_err + 8'd1;
        end
    end

    // Gray code in the source domain, then 2FF into the console domain.
    function [7:0] b2g8(input [7:0] b);
        b2g8 = b ^ (b >> 1);
    endfunction

    function [7:0] g2b8(input [7:0] g);
        integer n;
        begin
            g2b8[7] = g[7];
            for (n = 6; n >= 0; n = n - 1)
                g2b8[n] = g2b8[n+1] ^ g[n];
        end
    endfunction

    function [2:0] g2b3(input [2:0] g);
        begin
            g2b3[2] = g[2];
            g2b3[1] = g2b3[2] ^ g[1];
            g2b3[0] = g2b3[1] ^ g[0];
        end
    endfunction

    function [4:0] g2b5(input [4:0] g);
        integer n;
        begin
            g2b5[4] = g[4];
            for (n = 3; n >= 0; n = n - 1)
                g2b5[n] = g2b5[n+1] ^ g[n];
        end
    endfunction

    always @(posedge rx_clk or negedge rx_rst_n) begin
        if (!rx_rst_n) begin
            gr_word  <= 8'd0;
            gr_align <= 8'd0;
            gr_inc   <= 8'd0;
            gr_err   <= 8'd0;
            gr_slot  <= 3'd0;
        end else begin
            gr_word  <= b2g8(bin_word);
            gr_align <= b2g8(bin_align);
            gr_inc   <= b2g8(bin_inc);
            gr_err   <= b2g8(bin_err);
            gr_slot  <= bin_slot ^ (bin_slot >> 1);
        end
    end

    reg [7:0] gw1, gw2, ga1, ga2, gi1, gi2, ge1, ge2;
    reg [2:0] gs1, gs2;
    reg       pll_s1, pll_s2, rdy_s1, rdy_s2, sd_s1, sd_s2;
    reg       cdr_s1, cdr_s2, k_s1, k_s2, wa_s1, wa_s2;

    always @(posedge clk or negedge por_n) begin
        if (!por_n) begin
            gw1 <= 8'd0; gw2 <= 8'd0;
            ga1 <= 8'd0; ga2 <= 8'd0;
            gi1 <= 8'd0; gi2 <= 8'd0;
            ge1 <= 8'd0; ge2 <= 8'd0;
            gs1 <= 3'd0; gs2 <= 3'd0;
            pll_s1 <= 1'b0; pll_s2 <= 1'b0;
            rdy_s1 <= 1'b0; rdy_s2 <= 1'b0;
            sd_s1  <= 1'b0; sd_s2  <= 1'b0;
            cdr_s1 <= 1'b0; cdr_s2 <= 1'b0;
            k_s1   <= 1'b0; k_s2   <= 1'b0;
            wa_s1  <= 1'b0; wa_s2  <= 1'b0;
        end else begin
            gw1 <= gr_word;  gw2 <= gw1;
            ga1 <= gr_align; ga2 <= ga1;
            gi1 <= gr_inc;   gi2 <= gi1;
            ge1 <= gr_err;   ge2 <= ge1;
            gs1 <= gr_slot;  gs2 <= gs1;
            pll_s1 <= ip_pll_lock;         pll_s2 <= pll_s1;
            rdy_s1 <= ip_ready;            rdy_s2 <= rdy_s1;
            sd_s1  <= ip_signal_detect;    sd_s2  <= sd_s1;
            cdr_s1 <= ip_cdr_lock;         cdr_s2 <= cdr_s1;
            k_s1   <= ip_k_lock;           k_s2   <= k_s1;
            wa_s1  <= ip_word_align_link;  wa_s2  <= wa_s1;
        end
    end

    // -----------------------------------------------------------------------
    // Debug visibility: clock/FIFO heartbeats
    // -----------------------------------------------------------------------
    reg [23:0] tx_hb_cnt, tx_wr_cnt24;
    reg [23:0] rx_hb_cnt, rx_rd_cnt24;
    reg [7:0]  tx_wr_cnt, rx_rd_cnt;

    reg [4:0] tx_wrusewd_gray;
    always @(posedge tx_clk or negedge tx_rst_n) begin
        if (!tx_rst_n)
            tx_wrusewd_gray <= 5'd0;
        else
            tx_wrusewd_gray <= tx_wrusewd ^ (tx_wrusewd >> 1);
    end

    reg [4:0] twg_s1, twg_s2;
    always @(posedge clk or negedge por_n) begin
        if (!por_n) begin
            twg_s1 <= 5'd0;
            twg_s2 <= 5'd0;
        end else begin
            twg_s1 <= tx_wrusewd_gray;
            twg_s2 <= twg_s1;
        end
    end

    always @(posedge tx_clk or negedge tx_rst_n) begin
        if (!tx_rst_n) begin
            tx_hb_cnt   <= 24'd0;
            tx_wr_cnt24 <= 24'd0;
            tx_wr_cnt   <= 8'd0;
        end else begin
            tx_hb_cnt <= tx_hb_cnt + 1'b1;
            if (tx_fifo_wren) begin
                tx_wr_cnt24 <= tx_wr_cnt24 + 1'b1;
                tx_wr_cnt   <= tx_wr_cnt + 1'b1;
            end
        end
    end

    always @(posedge rx_clk or negedge rx_rst_n) begin
        if (!rx_rst_n) begin
            rx_hb_cnt   <= 24'd0;
            rx_rd_cnt24 <= 24'd0;
            rx_rd_cnt   <= 8'd0;
        end else begin
            rx_hb_cnt <= rx_hb_cnt + 1'b1;
            if (rx_fifo_rden) begin
                rx_rd_cnt24 <= rx_rd_cnt24 + 1'b1;
                rx_rd_cnt   <= rx_rd_cnt + 1'b1;
            end
        end
    end

    reg txclk_hb_s1, txclk_hb_s2, rxclk_hb_s1, rxclk_hb_s2;
    reg txwr_hb_s1, txwr_hb_s2, rxrd_hb_s1, rxrd_hb_s2;

    always @(posedge clk or negedge por_n) begin
        if (!por_n) begin
            txclk_hb_s1 <= 1'b0; txclk_hb_s2 <= 1'b0;
            rxclk_hb_s1 <= 1'b0; rxclk_hb_s2 <= 1'b0;
            txwr_hb_s1  <= 1'b0; txwr_hb_s2  <= 1'b0;
            rxrd_hb_s1  <= 1'b0; rxrd_hb_s2  <= 1'b0;
        end else begin
            txclk_hb_s1 <= tx_hb_cnt[23];   txclk_hb_s2 <= txclk_hb_s1;
            rxclk_hb_s1 <= rx_hb_cnt[23];   rxclk_hb_s2 <= rxclk_hb_s1;
            txwr_hb_s1  <= tx_wr_cnt24[23]; txwr_hb_s2  <= txwr_hb_s1;
            rxrd_hb_s1  <= rx_rd_cnt24[23]; rxrd_hb_s2  <= rxrd_hb_s1;
        end
    end

    assign dbg_drp_index = sfp1_drp_index;
    assign dbg_drp_done  = ldr_done;
    assign dbg_ip_ready  = ip_ready;
    assign dbg_tx_afull  = tx_afull;
    assign dbg_tx_full   = tx_full;
    assign dbg_rx_aempty = rx_aempty;
    assign dbg_rx_empty  = rx_empty;
    assign dbg_txclk_hb  = txclk_hb_s2;
    assign dbg_rxclk_hb  = rxclk_hb_s2;
    assign dbg_txwr_hb   = txwr_hb_s2;
    assign dbg_rxrd_hb   = rxrd_hb_s2;
    assign dbg_tx_wr_cnt = tx_wr_cnt;
    assign dbg_rx_rd_cnt = rx_rd_cnt;
    assign dbg_tx_word   = tx_word[19:0];
    assign dbg_tx_wrusewd = g2b5(twg_s2);

    wire [15:0] sd_low_max_50;
    wire [3:0]  sd_high_cnt_50;
    sata_cdc_level #(.WIDTH(16)) u_sd_low_max_cdc (
        .dst_clk   (clk),
        .dst_rst_n (por_n),
        .src_level (sd_low_max),
        .dst_level (sd_low_max_50)
    );
    sata_cdc_level #(.WIDTH(4)) u_sd_high_cnt_cdc (
        .dst_clk   (clk),
        .dst_rst_n (por_n),
        .src_level (sd_high_cnt),
        .dst_level (sd_high_cnt_50)
    );
    wire static_hold_50 = oob_disable & oob_mode;

    wire [15:0] oob_last_hi_50;
    wire [15:0] eidle_latency_50;
    sata_cdc_level #(.WIDTH(16)) u_oob_lasthi_cdc (
        .dst_clk   (clk),
        .dst_rst_n (por_n),
        .src_level (oob_last_hi),
        .dst_level (oob_last_hi_50)
    );
    sata_cdc_level #(.WIDTH(16)) u_eidle_lat_cdc (
        .dst_clk   (clk),
        .dst_rst_n (por_n),
        .src_level (fast_eidle_latency),
        .dst_level (eidle_latency_50)
    );
    assign dbg_oob_lasthi    = oob_last_hi_50;
    assign dbg_eidle_lastlat = eidle_latency_50[13:0];

    assign dbg_eidle_normal = eidle_normal;
    assign dbg_eidle_busy   = eidle_busy;
    assign dbg_eidle_probe  = eidle_probe;
    assign dbg_oob_gap      = static_hold_50 ? sd_low_max_50 : oob_last_gap;
    assign dbg_oob_burst    = static_hold_50 ? sd_high_cnt_50 : oob_last_burst;
    assign dbg_oob_class    = static_hold_50 ? 2'd3 : oob_last_class;
    assign dbg_eidle_min    = fast_eidle_min;

    assign word_cnt       = g2b8(gw2);
    assign align_cnt      = g2b8(ga2);
    assign inc_cnt        = g2b8(gi2);
    assign err_cnt        = g2b8(ge2);
    assign align_slot     = g2b3(gs2);

    assign pll_lock         = pll_s2;
    assign ready            = rdy_s2;
    assign signal_detect    = sd_s2;
    assign cdr_lock         = cdr_s2;
    assign k_lock           = k_s2;
    assign word_align_link  = wa_s2;

endmodule
