// Board top for the M.2 SATA host demo (Tang Mega 138K Pro).
//
// This file owns pins, the board clock tree, the MS5351 programmer and the
// debug/LED plumbing. SATA behaviour lives below the subsystem boundaries:
//
//   phy/       sata_phy_top: SerDes, OOB, rate negotiation, DRP, monitors
//   link/      8B10B alignment, SYNC, FIS framing
//   transport/ FIS command/data transport
//   debug/     status LEDs, ready/done indicator, telemetry UART
//   infra/     clock-domain crossing helpers
//
// Build variants:
//   USE_SFP1 = 0 (default)  SATA host on Q1 LN2/LN3
//   USE_SFP1 = 1            Q1 LN1 loopback bring-up
// Both variants share the SerDes_Top wrapper in src/serdes/serdes.v.

module top #(
    parameter USE_SFP1 = 1'b0,
    parameter integer HOST_EXPECTED_TIER = 2,
    parameter integer HOST_LOWEST_TIER = 0,
    parameter integer HOST_BOOT_REPLAY_1P5 = 0,
    parameter integer HOST_BOOT_TABLE = 2,
    parameter integer HOST_TIER6_TABLE = 8,
    parameter bit HOST_AUTO_LADDER_EN = 1'b1,
    parameter integer HOST_WIN_US = 60000,
    parameter integer HOST_DWELL_US = 20000,
    parameter integer HOST_ALIGN_LOSS_US = 134218,
    parameter [31:0] RELOCK_RELEASE_WORD = 32'h000A2213,
    parameter bit HOST_AUTO_3G_PHASE_TRACE = 1'b0
) (
    output led_pll_lock,
    output led_cdr_lock,
    output led_signal_detect,
    output led_align_link,
    output led_k_lock,
    output led_ready,
    output led_sys_twi_conflict,
    output led_usr_clk,
    output ready_led,
    output done_led,
    output uart_txd,
    output uart1_txd,      // U22: alternate console TX (CH343)
    output sfp_tx_disable_ln1,
    input  uart_rxd,
    input  uart1_rxd,      // V22: alternate console RX (CH343)
    output [2:0] twi_channel_sel,
    inout  scl,
    inout  sda,
    input  clk,
    input  usr_clk,
    input  key0,
    input  sfp1_rx_los,
    input  sfp1_mod_det
);

    // -----------------------------------------------------------------------
    // Board clock tree (clk_init owns the MS5351 programmers)
    // -----------------------------------------------------------------------
    wire ms5351_program_done;
    wire sys_twi_conflict;
    wire i2c_scl_released;
    wire i2c_sda_released;
    wire       twi_channel_force_en;
    wire [2:0] twi_channel_force;

    // The design only leaves reset once both MS5351s are programmed and the
    // shared SYS_TWI bus is not held by the other master (BL616).
    //
    // The console can also request a SATA-only restart ('r'): hold por_n low
    // for 10 ms so a capture can start before the first COMRESET.
    wire       sata_rst_req;
    localparam integer SATA_RST_CYCLES = 500_000;   // 10 ms at 50 MHz
    reg [19:0] sata_rst_cnt;

    always @(posedge clk or negedge key0) begin
        if (!key0)
            sata_rst_cnt <= 20'd0;
        else if (sata_rst_req)
            sata_rst_cnt <= SATA_RST_CYCLES[19:0];
        else if (sata_rst_cnt != 20'd0)
            sata_rst_cnt <= sata_rst_cnt - 1'b1;
    end

    wire sata_rst_n = (sata_rst_cnt == 20'd0);
    wire por_n;

    sys_rstn_ctrl u_sys_rstn (
        .clk                 (clk),
        .key0                (key0),
        .ms5351_program_done (ms5351_program_done),
        .sys_twi_conflict    (sys_twi_conflict),
        .sata_rst_n          (sata_rst_n),
        .por_n               (por_n)
    );

    // SerDes PCS clocks (from whichever PHY variant is active).  The PCS
    // fabric output is already the 80-bit word clock (line/80): 75 MHz at
    // 6G, 18.75 MHz at 1.5G.  No fabric divider.
    wire tx_pcs_clk;
    wire rx_pcs_clk;
    wire tx_word_clk;
    wire rx_word_clk;
    wire oob_clk;
    wire oob_pll_lock;

    clk_init u_clk_init (
        .clk                (clk),
        .key0               (key0),
        .sda                (sda),
        .scl                (scl),
        .twi_channel_sel    (twi_channel_sel),
        .ms5351_program_done(ms5351_program_done),
        .sys_twi_conflict   (sys_twi_conflict),
        .i2c_scl_released   (i2c_scl_released),
        .i2c_sda_released   (i2c_sda_released),
        .twi_channel_force_en(twi_channel_force_en),
        .twi_channel_force  (twi_channel_force),
        .tx_pcs_clk         (tx_pcs_clk),
        .rx_pcs_clk         (rx_pcs_clk),
        .tx_word_clk        (tx_word_clk),
        .rx_word_clk        (rx_word_clk),
        .oob_clk     (oob_clk),
        .oob_pll_lock(oob_pll_lock)
    );

    // -----------------------------------------------------------------------
    // PHY variant select
    //
    // The console telemetry below is shared: both variants drive the same
    // status/debug nets, so 's'/'d' keep working in the SFP1 build.  The
    // SFP1 branch maps its counters onto the SATA field names:
    //   rxk = valid words, rxd = ALIGN heads, rxa = byte increments,
    //   rxe = errors, sl = K28.5 character slot.
    // -----------------------------------------------------------------------
    wire        phy_pll_lock;
    wire        phy_ready;
    wire        rx_signal_detect;
    wire        rx_cdr_lock;
    // Display-only calmed copies for the board LEDs (SFP1 OOB trains would
    // otherwise flicker them at tens of Hz).  SATA branch passes raw.
    wire        led_sd_show;
    wire        led_cdr_show;
    wire        rx_k_lock;
    wire        rx_word_align_link;
    wire        eidle_csr_normal;
    wire [31:0] eidle_csr_readback;
    wire        t2a_trig_low;
    wire        t2a_trig_comb;
    wire        t2a_trig_read;
    wire        peek_trig;
    wire [31:0] sfp1_t2a_rdata;
    wire        sfp1_t2a_done;
    wire        sfp1_peek_ok_tgl;
    wire        sfp1_t2a_err;
    wire        rate_busy;
    wire        rate_done;
    wire        rate_error;
    wire [1:0]  rate_attempt;
    wire [3:0]  rate_state;
    wire [1:0]  tx_rate_tier;
    wire [1:0]  rx_rate_tier;
    wire [4:0]  tx_rate_class;
    wire        tx_clk_alive;
    wire        rx_clk_alive;
    wire [7:0]  debug_ready;
    wire [8:0]  debug_drp;
    wire [39:0] debug_rx;
    wire [16:0] debug_sd;
    wire [31:0] debug_oob;
    wire [31:0] debug_sd2;
    wire [95:0] debug_auto;
    wire [31:0] debug_tx;
    wire [63:0] debug_evt;
    wire [31:0] debug_rxprim;
    wire [63:0] debug_cap;
    wire        cap_dump_mode;
    wire        cap_req;      // console J-press toggle (capture page re-read)
    wire [63:0] debug_rok_seq;
    wire [31:0] debug_rok_raw;
    wire [31:0] debug_rok_meta;
    wire [3:0]  link_state;
    wire        rate_seq_tgl;
    wire        oob_comreset_tgl;
    wire        oob_comwake_tgl;
    // Witness snapshot page select from the console (driven only when
    // HOST_AUTO_3G_PHASE_TRACE enables the console page key; undriven and
    // unread in TRACE=0 builds).
    wire [1:0]  snap_page;

    function [7:0] gray8_to_bin;
        input [7:0] g;
        integer i;
        begin
            gray8_to_bin[7] = g[7];
            for (i = 6; i >= 0; i = i - 1)
                gray8_to_bin[i] = gray8_to_bin[i+1] ^ g[i];
        end
    endfunction

    // P2.1 UART-FIS front-end interface (console/UART clk domain).
    wire        uart_fis_raw_mode;
    wire [7:0]  uart_fis_tx_byte;
    wire        uart_fis_tx_valid;
    wire        uart_fis_tx_ready;
    wire [7:0]  uart_raw_rx_byte;
    wire        uart_raw_rx_valid;
    wire        uart_fis_console_rx_block;
    wire        uart_fis_console_param_busy;

    // Console outputs, consumed by the SATA variant only.
    wire [23:0] eidle_peek_addr;
    wire [2:0]  eidle_peek_sel;
    wire        dbg_wr_start;
    wire [31:0] dbg_wr_data;
    wire        dbg_wr_full;
    wire [1:0]  tx_test_mode;
    wire        oob_disable;
    wire        tx_vld_shot;
    wire        tx_vld_hold;

    // SATA-only seams.
    wire [87:0] link_rx_data;
    wire        link_rx_valid;
    wire        link_tx_full;
    wire [79:0] link_tx_data;
    wire        link_tx_wren;
    wire        link_tx_fis_ready;
    wire        link_tx_fis_done;
    wire        link_tx_fis_err;
    wire        link_rx_fis_valid;
    wire [63:0] link_rx_fis_data;
    wire [1:0]  link_rx_fis_valid_mask;
    wire        link_rx_fis_last;
    wire        link_rx_fis_err;
    wire        link_rx_fis_ready;
    wire [7:0]  link_rx_fis_type;
    wire        link_rx_fis_type_ok;
    wire        fis_rx32_valid;
    wire [31:0] fis_rx32_data;
    wire        fis_rx32_last;
    wire        fis_rx32_err;
    wire        fis_rx32_ready;
    wire        fis_tx_valid;
    wire [31:0] fis_tx_data;
    wire        fis_tx_last;
    wire        link_falling;
    wire        link_err_crc;
    wire        link_err_decode;
    wire        link_err_disparity;
    wire        link_err_unknown_type;
    wire        link_err_handshake;
    wire        link_err_link_seq;
    wire        link_err_internal;
    wire        link_pio_count_err;
    wire        fis_tx_abort;
    wire        fis_send_req;
    wire        fis_send_pulse_rx;
    wire        fis_read_req;
    wire        fis_read_pulse_rx;
    wire        fis_read4_req;
    wire        fis_read4_pulse_rx;
    wire        fis_read_ext_req;
    wire        fis_read_ext_pulse_rx;
    wire [47:0] fis_read_lba;
    wire [15:0] fis_read_count;
    wire        fis_read_param_tgl;
    wire        fis_dma_mode;
    wire        fis_dma_mode_rx;
    wire [7:0]  fis_dump_page;
    wire        fis_dump_sel;
    wire        fis_read_generic_pulse_rx;
    wire        fis_read_generic_req_rx;
    wire [47:0] fis_read_lba_rx;
    wire [15:0] fis_read_count_rx;
    reg  [47:0] fis_read_lba_q;
    reg  [15:0] fis_read_count_q;
    reg         fis_read_generic_req_q;

    wire [7:0]  fis_dump_page_rx;
    wire [31:0] rd_dump0_raw;
    wire [31:0] rd_dump1_raw;
    wire [31:0] rd_dump2_raw;
    wire [31:0] rd_dump3_raw;
    wire [31:0] rd_dump4_raw;
    wire [31:0] rd_dump5_raw;
    wire [31:0] rd_dump0_clk;
    wire [31:0] rd_dump1_clk;
    wire [31:0] rd_dump2_clk;
    wire [31:0] rd_dump3_clk;
    wire [31:0] rd_dump4_clk;
    wire [31:0] rd_dump5_clk;
    wire        fis_tx_enable_rx;
    wire        fis_rst_n;
    wire [31:0] fis_status;
    wire [31:0] fis_rx_d0;
    wire [31:0] fis_status_raw;
    wire [31:0] fis_rx_d0_raw;
    wire [31:0] id_model_lo_raw;
    wire [31:0] id_model_hi_raw;
    wire [31:0] id_serial_lo_raw;
    wire [31:0] id_serial_hi_raw;
    wire [31:0] id_cap_lo_raw;
    wire [31:0] id_cap_hi_raw;
    wire [31:0] id_model_lo;
    wire [31:0] id_model_hi;
    wire [31:0] id_serial_lo;
    wire [31:0] id_serial_hi;
    wire [31:0] id_cap_lo;
    wire [31:0] id_cap_hi;
    wire [31:0] sig_lo_raw;
    wire [31:0] sig_hi_raw;
    wire [31:0] sig2_lo_raw;
    wire [31:0] sig2_hi_raw;
    wire [31:0] sig_lo_clk;
    wire [31:0] sig_hi_clk;
    wire [31:0] sig2_lo_clk;
    wire [31:0] sig2_hi_clk;
    wire [31:0] id_model_lo_clk;
    wire [31:0] id_model_hi_clk;
    wire [31:0] id_serial_lo_clk;
    wire [31:0] id_serial_hi_clk;
    wire [31:0] id_cap_lo_clk;
    wire [31:0] id_cap_hi_clk;
    reg         read_display;
    wire        wr_host_begin;
    wire        wr_host_we;
    wire [15:0] wr_host_waddr;
    wire [31:0] wr_host_wdata;
    wire [15:0] wr_host_raddr;
    wire [31:0] wr_host_rdata;
    wire        wr_host_raddr_ok;
    wire        wr_host_arm;
    wire [31:0] wr_host_status;
    wire [7:0]  wr_host_count;
    wire        wr_host_ready;
    wire        wr_host_error;
    wire        wr_host_armed;
    wire [31:0] wr_host_token;
    wire [31:0] wr_engine_status;
    wire [7:0]  wr_engine_seq;
    wire        wr_host_start;
    wire        wr_host_flush;

    // SFP1 monitor outputs.
    wire [7:0] sfp1_word_cnt;
    wire [7:0] sfp1_align_cnt;
    wire [7:0] sfp1_inc_cnt;
    wire [7:0] sfp1_err_cnt;
    wire [2:0] sfp1_align_slot;

    wire [7:0]  sfp1_dbg_drp_index;
    wire        sfp1_dbg_drp_done;
    wire        sfp1_dbg_ip_ready;
    wire        sfp1_dbg_tx_afull;
    wire        sfp1_dbg_tx_full;
    wire        sfp1_dbg_rx_aempty;
    wire        sfp1_dbg_rx_empty;
    wire        sfp1_dbg_txclk_hb;
    wire        sfp1_dbg_rxclk_hb;
    wire        sfp1_dbg_txwr_hb;
    wire        sfp1_dbg_rxrd_hb;
    wire [7:0]  sfp1_dbg_tx_wr_cnt;
    wire [7:0]  sfp1_dbg_rx_rd_cnt;
    wire [19:0] sfp1_dbg_tx_word;
    wire [4:0]  sfp1_dbg_tx_wrusewd;
    wire        sfp1_dbg_eidle_normal;
    wire        sfp1_dbg_eidle_busy;
    wire [7:0]  sfp1_dbg_eidle_probe;
    wire [15:0] sfp1_dbg_oob_gap;
    wire [3:0]  sfp1_dbg_oob_burst;
    wire [1:0]  sfp1_dbg_oob_class;
    wire [15:0] sfp1_dbg_eidle_min;
    wire [15:0] sfp1_dbg_oob_lasthi;
    wire [13:0] sfp1_dbg_eidle_lastlat;

    wire        drp_clk_sfp1;
    wire [31:0] drp_freq_khz;
    wire [1:0]  cm_life_div;

    generate
    if (USE_SFP1) begin : g_sfp1
        // P2.1 UART-FIS engine is SATA-only; SFP1 keeps the console on the
        // shared UART and leaves the raw front-end inactive.
        assign uart_fis_raw_mode = 1'b0;
        assign uart_fis_tx_byte  = 8'd0;
        assign uart_fis_tx_valid = 1'b0;
        assign uart_fis_console_rx_block = 1'b0;
        /* verilator lint_off UNUSEDSIGNAL */
        wire unused_uart_fis_sfp1 = |{uart_fis_tx_ready, uart_raw_rx_byte,
                                      uart_raw_rx_valid,
                                      uart_fis_console_param_busy};
        /* verilator lint_on UNUSEDSIGNAL */
        assign wr_host_rdata     = 32'd0;
        assign wr_host_raddr_ok  = 1'b0;
        assign wr_host_status    = 32'd0;
        assign wr_host_count     = 8'd0;
        assign wr_host_ready     = 1'b0;
        assign wr_host_error     = 1'b0;
        assign wr_host_armed     = 1'b0;
        assign wr_host_token     = 32'd0;
        assign wr_engine_status  = 32'd0;
        assign wr_engine_seq     = 8'd0;
        // -------------------------------------------------------------------
        // Q1 LN1 loopback bring-up
        // -------------------------------------------------------------------
        sfp1_loopback #(
            .USE_DRP_LOADER (1'b0)
        ) u_sfp1 (
            .por_n           (por_n),
            .clk             (clk),
            .tx_clk          (tx_word_clk),
            .rx_clk          (rx_word_clk),
            .oob_clk         (oob_clk),
            .oob_disable     (oob_disable),
            .tx_mode         (tx_test_mode),
            .tx_vld_shot     (tx_vld_shot),
            .tx_vld_hold     (tx_vld_hold),
            .cm_life_div     (cm_life_div),
            .tx_pcs_clk      (tx_pcs_clk),
            .rx_pcs_clk      (rx_pcs_clk),
            .pll_lock        (phy_pll_lock),
            .ready           (phy_ready),
            .signal_detect   (rx_signal_detect),
            .cdr_lock        (rx_cdr_lock),
            .k_lock          (rx_k_lock),
            .word_align_link (rx_word_align_link),
            .word_cnt        (sfp1_word_cnt),
            .align_cnt       (sfp1_align_cnt),
            .inc_cnt         (sfp1_inc_cnt),
            .err_cnt         (sfp1_err_cnt),
            .align_slot      (sfp1_align_slot),

            .dbg_drp_index   (sfp1_dbg_drp_index),
            .dbg_drp_done    (sfp1_dbg_drp_done),
            .dbg_ip_ready    (sfp1_dbg_ip_ready),
            .dbg_tx_afull    (sfp1_dbg_tx_afull),
            .dbg_tx_full     (sfp1_dbg_tx_full),
            .dbg_rx_aempty   (sfp1_dbg_rx_aempty),
            .dbg_rx_empty    (sfp1_dbg_rx_empty),
            .dbg_txclk_hb    (sfp1_dbg_txclk_hb),
            .dbg_rxclk_hb    (sfp1_dbg_rxclk_hb),
            .dbg_txwr_hb     (sfp1_dbg_txwr_hb),
            .dbg_rxrd_hb     (sfp1_dbg_rxrd_hb),
            .dbg_tx_wr_cnt   (sfp1_dbg_tx_wr_cnt),
            .dbg_rx_rd_cnt   (sfp1_dbg_rx_rd_cnt),
            .dbg_tx_word     (sfp1_dbg_tx_word),
            .dbg_tx_wrusewd  (sfp1_dbg_tx_wrusewd),

            .dbg_eidle_normal(sfp1_dbg_eidle_normal),
            .dbg_eidle_busy  (sfp1_dbg_eidle_busy),
            .dbg_eidle_probe (sfp1_dbg_eidle_probe),
            .dbg_oob_gap     (sfp1_dbg_oob_gap),
            .dbg_oob_burst   (sfp1_dbg_oob_burst),
            .dbg_oob_class   (sfp1_dbg_oob_class),
            .dbg_eidle_min   (sfp1_dbg_eidle_min),
            .dbg_oob_lasthi  (sfp1_dbg_oob_lasthi),
            .dbg_eidle_lastlat(sfp1_dbg_eidle_lastlat),
            .t2a_trig_low    (t2a_trig_low),
            .t2a_trig_comb   (t2a_trig_comb),
            .t2a_trig_read   (t2a_trig_read),
            .peek_trig       (peek_trig),
            .peek_sel        (eidle_peek_sel[1:0]),
            .peek_wr_trig    (dbg_wr_start),
            .peek_wr_data    (dbg_wr_data),
            .peek_wr_full    (dbg_wr_full),
            .peek_ok_tgl     (sfp1_peek_ok_tgl),
            .t2a_rdata       (sfp1_t2a_rdata),
            .t2a_done        (sfp1_t2a_done),
            .t2a_err         (sfp1_t2a_err),
            .drp_clk         (drp_clk_sfp1)
        );

        assign eidle_csr_normal   = sfp1_dbg_eidle_normal;
        // T2a readback reuses the (otherwise zero) eidle display slot.
        assign eidle_csr_readback = sfp1_t2a_rdata;
        assign rate_busy          = 1'b0;
        assign rate_done          = 1'b0;
        assign rate_error         = 1'b0;
        assign rate_attempt       = 2'b00;
        assign rate_state         = 4'h0;
        assign tx_rate_tier       = 2'b00;
        assign rx_rate_tier       = 2'b00;
        assign tx_clk_alive       = 1'b1;
        assign rx_clk_alive       = 1'b1;
        assign debug_ready        = {sfp1_dbg_txclk_hb, sfp1_dbg_rxclk_hb,
                                     sfp1_dbg_txwr_hb,  sfp1_dbg_rxrd_hb,
                                     sfp1_dbg_tx_full,  sfp1_dbg_tx_afull,
                                     sfp1_dbg_rx_empty, sfp1_dbg_rx_aempty};
        assign debug_drp          = {sfp1_dbg_eidle_normal, sfp1_dbg_eidle_busy,
                                     sfp1_dbg_eidle_probe[6:0]};
        assign debug_rx           = {sfp1_err_cnt, sfp1_inc_cnt,
                                     sfp1_align_cnt, sfp1_word_cnt,
                                     sfp1_align_slot, sfp1_dbg_tx_wrusewd};
        assign debug_sd           = {sfp1_dbg_eidle_normal, sfp1_dbg_tx_wr_cnt,
                                     sfp1_dbg_rx_rd_cnt};
        assign debug_oob          = {10'b0, sfp1_dbg_oob_class,
                                     sfp1_dbg_oob_burst, sfp1_dbg_oob_gap};
        assign debug_sd2          = {sfp1_dbg_eidle_min, sfp1_dbg_eidle_lastlat,
                                     sfp1_mod_det, sfp1_rx_los};
        assign debug_auto         = 96'd0;
        // SFP1 already exposes its TX FIFO monitor through rdy/sdr and the
        // SFP1 eidle fields; provide the same sticky-field view where it
        // exists without inventing SATA-only counters.
        // txm[23:8] carries last RX burst-high width (oob_clk cycles);
        // ol[15:2] carries last UPAR eidle latency (drp_clk_o cycles).
        // txm[2:1] carry T2a err/done stickies; txm[0] toggles per clean
        // E/W peek run (no flip on err/dropped runs).
        assign link_state         = 4'b0000;
        assign debug_evt          = 64'd0;
        assign debug_rxprim       = 32'd0;
        assign debug_cap          = 64'd0;
        assign debug_rok_seq      = 64'd0;
        assign debug_rok_raw      = 32'd0;
        assign debug_rok_meta     = 32'd0;
        assign debug_tx           = {sfp1_dbg_tx_wr_cnt, sfp1_dbg_oob_lasthi,
                                     (|sfp1_dbg_tx_wr_cnt), sfp1_dbg_tx_full,
                                     sfp1_dbg_eidle_normal, sfp1_dbg_txwr_hb,
                                     sfp1_dbg_txclk_hb, sfp1_t2a_err, sfp1_t2a_done,
                                     sfp1_peek_ok_tgl};
        assign sfp_tx_disable_ln1 = 1'b0;   // SFP TX enabled (loopback)
        assign fis_status         = 32'd0;
        assign fis_rx_d0          = 32'd0;
        assign id_model_lo        = 32'd0;
        assign id_model_hi        = 32'd0;
        assign id_serial_lo       = 32'd0;
        assign id_serial_hi       = 32'd0;
        assign id_cap_lo          = 32'd0;
        assign id_cap_hi          = 32'd0;
        assign sig_lo_raw         = 32'd0;
        assign sig_hi_raw         = 32'd0;
        assign sig2_lo_raw        = 32'd0;
        assign sig2_hi_raw        = 32'd0;
        assign rate_seq_tgl       = 1'b0;
        assign oob_comreset_tgl   = 1'b0;
        // Calm the OOB-train flicker on LED0/LED3: ~1 s peak-hold at oob_clk.
        // Telemetry, monitors, and the RX detector keep the raw signals.
        led_hold u_hold_sd (
            .clk   (oob_clk),
            .rst_n (por_n),
            .raw   (rx_signal_detect),
            .held  (led_sd_show)
        );
        led_hold u_hold_cdr (
            .clk   (oob_clk),
            .rst_n (por_n),
            .raw   (rx_cdr_lock),
            .held  (led_cdr_show)
        );
        assign oob_comwake_tgl    = 1'b0;
    end else begin : g_sata
        // -------------------------------------------------------------------
        // SATA physical layer (Q1 LN2/LN3)
        // -------------------------------------------------------------------
        // SATA locks are steady: LEDs show the raw signals (SFP1 branch
        // holds them instead; see g_sfp1).
        assign led_sd_show  = rx_signal_detect;
        assign led_cdr_show = rx_cdr_lock;
        // P2.1 UART-FIS link-domain seam and existing console owner status.
        wire        uart_fis_link_mode;
        wire        uart_fis_link_chg;
        wire        uart_fis_link_tx_valid;
        wire [31:0] uart_fis_link_tx_data;
        wire        uart_fis_link_tx_last;
        wire        uart_fis_link_rx_ready;
        wire        wr_read_busy;
        wire        wr_rx_ready;
        wire rx_cominit;
        wire rx_comwake;
        wire [1:0] rate_attempt_s;

        // Link start: RX enabled in WAIT_ALIGN (HP6), TX at the HP6->HP7
        // transition (ALIGNp), then SYNCP for HP8. 't' remains a probe
        // override inside the link: 1 = standard ALIGNp, 2/3 = the legacy
        // K-last K+3xD10.2 probe.
        wire link_align_locked_oob;
        wire link_rx_enable;
        wire link_tx_enable;
        wire link_hp7_done;
        wire link_hp7_accept;
        wire link_alignp_pulse;
        wire link_sync_valid;
        wire link_hp7_clear;
        wire link_hp6_accept_req;
        wire link_alignp_clean_level;
        wire link_align_clear;
        wire link_rst_busy;
        wire link_rx_elecidle;
        wire link_hp6_accept_flush;
        wire [11:0] link_phase_trace;
        wire [3:0]  link_state_oob;
        wire [31:0] dbg_link_oob;
        wire [63:0] dbg_evt_gray_oob;
        wire [31:0] dbg_rxprim_oob;
        wire [31:0] dbg_seq_oob;
        wire [63:0] dbg_raw_oob;
        wire [7:0]  dbg_raw_flags_oob;
        wire [63:0] dbg_rok_seq_oob;
        wire [31:0] dbg_rok_raw_oob;
        wire [31:0] dbg_rok_meta_oob;
        wire        dbg_rok_p_oob;
        wire        dbg_rok_clear_oob;
        // RX dword capture (sata_link_capture): status Gray bytes and the
        // captured dump-page words, all rx_word_clk domain, 2FF-synced later.
        wire [63:0] dbg_cap_gray_oob;
        wire [31:0] cap_dump0_oob;
        wire [31:0] cap_dump1_oob;
        wire [31:0] cap_dump2_oob;
        wire [31:0] cap_dump3_oob;
        wire [31:0] cap_dump4_oob;
        wire [31:0] cap_dump5_oob;
        // capture page select (console-clock domain; CDC happens inside
        // sata_link_top)
        wire [7:0]  cap_page_mux;
        sata_cdc_pulse u_rok_clear_sync (
            .src_clk   (clk),
            .src_rst_n (por_n),
            .src_pulse (fis_send_req | fis_read_req | fis_read4_req |
                        fis_read_ext_req | fis_read_param_tgl),
            .dst_clk   (oob_clk),
            .dst_rst_n (por_n),
            .dst_pulse (dbg_rok_clear_oob)
        );

        sata_fis_type u_link_rx_type (
            .t           (link_rx_fis_type),
            .is_reg_h2d  (),
            .is_reg_d2h  (),
            .is_dma_act  (),
            .is_dma_setup(),
            .is_data     (),
            .is_bist     (),
            .is_pio_setup(),
            .is_set_dev  (),
            .known       (),
            .known_rx    (link_rx_fis_type_ok),
            .fixed_len   (),
            .fixed       ()
        );

        // Mode0 legacy: new link outputs explicitly tied to unused
        // observation wires; no HBA pre-verdict validator dependency.
        /* verilator lint_off UNUSEDSIGNAL */
        wire        link_rx_val_valid_w;
        wire        link_rx_val_link_good_w;
        wire [3:0]  link_rx_val_fail_cause_w;
        wire [7:0]  link_rx_val_type_w;
        wire [12:0] link_rx_val_len_w;
        wire [31:0] link_rx_val_dw0_w, link_rx_val_dw1_w, link_rx_val_dw2_w;
        wire [31:0] link_rx_val_dw3_w, link_rx_val_dw4_w, link_rx_val_dw5_w;
        wire        link_rx_len_ovf_w, link_rx_len_ovf_crc_good_w;
        wire        link_rx_fail_valid_w;
        wire [3:0]  link_rx_fail_cause_w;
        wire [7:0]  link_rx_fail_type_w;
        wire        link_rx_fail_type_valid_w, link_rx_fail_good_crc_w;
        wire        link_rx_fail_r_err_sent_w;
        wire [12:0] link_rx_fail_len_w;
        wire        link_rx_sync_escape_w, link_tx_sync_escape_w;
        wire        link_rx_in_fis_w, link_tx_in_fis_w;
        wire [7:0]  link_rx_onwire_type_w, link_tx_onwire_type_w;
        wire        link_rx_k283_disparity_w, link_rx_illegal_char_disparity_w;
        wire        link_tx_fail_valid_w;
        wire [3:0]  link_tx_fail_cause_w;
        wire [7:0]  link_tx_fail_type_w;
        /* verilator lint_on UNUSEDSIGNAL */

        sata_link_top #(
            .CAP_TRIG_R_OK(1'b0),
            .CAP_SOF_ARM(1'b1),
            .HBA_RX_VALIDATE_EN(0)
        ) u_link (
            .tx_clk       (tx_word_clk),
            .rx_clk       (rx_word_clk),
            .ctl_clk      (oob_clk),
            .por_n        (por_n),
            .rok_clear    (dbg_rok_clear_oob),
            .rate_done    (rate_done),
            .rate_error   (rate_error),
            .rate_class   (tx_rate_class),
            .link_rx_enable(link_rx_enable),
            .link_tx_enable(link_tx_enable),
            .test_mode    (tx_test_mode),
            .tx_full      (link_tx_full),
            .rx_data      (link_rx_data),
            .rx_valid     (link_rx_valid),
            .tx_fis_valid (fis_tx_valid),
            .tx_fis_data  (fis_tx_data),
            .tx_fis_last  (fis_tx_last),
            .tx_fis_abort (fis_tx_abort),
            .tx_fis_ready (link_tx_fis_ready),
            .tx_fis_done  (link_tx_fis_done),
            .tx_fis_err   (link_tx_fis_err),
            .rx_fis_valid (link_rx_fis_valid),
            .rx_fis_data  (link_rx_fis_data),
            .rx_fis_valid_mask (link_rx_fis_valid_mask),
            .rx_fis_last  (link_rx_fis_last),
            .rx_fis_err   (link_rx_fis_err),
            .rx_fis_ready (link_rx_fis_ready),
            .rx_fis_type  (link_rx_fis_type),
            .rx_fis_type_ok (link_rx_fis_type_ok),
            .tx_data      (link_tx_data),
            .tx_wren      (link_tx_wren),
            .align_locked (link_align_locked_oob),
            .link_hp7_done(link_hp7_done),
            .link_alignp_pulse(link_alignp_pulse),
            .link_hp6_accept_req(link_hp6_accept_req),
            .link_alignp_clean_level(link_alignp_clean_level),
            .link_sync_valid(link_sync_valid),
            .hp7_accept   (link_hp7_accept),
            .hp7_clear    (link_hp7_clear),
            .align_clear  (link_align_clear),
            .link_rst_busy(link_rst_busy),
            .link_rx_elecidle(link_rx_elecidle),
            .link_hp6_accept_flush(link_hp6_accept_flush),
            .link_hp8_ready(),
            .link_state   (link_state_oob),
            .dbg_link     (dbg_link_oob),
            .dbg_evt_gray (dbg_evt_gray_oob),
            .dbg_rxprim   (dbg_rxprim_oob),
            .dbg_seq      (dbg_seq_oob),
            .dbg_raw      (dbg_raw_oob),
            .dbg_raw_flags(dbg_raw_flags_oob),
            .dbg_rok_seq  (dbg_rok_seq_oob),
            .dbg_rok_raw  (dbg_rok_raw_oob),
            .dbg_rok_meta (dbg_rok_meta_oob),
            .dbg_phase_trace(link_phase_trace),
            .dbg_rok_p    (dbg_rok_p_oob),
            .link_falling (link_falling),
            .err_crc_pulse(link_err_crc),
            .err_decode_pulse(link_err_decode),
            .err_disparity_pulse(link_err_disparity),
            .err_unknown_type_pulse(link_err_unknown_type),
            .err_handshake_pulse(link_err_handshake),
            .err_link_seq_pulse(link_err_link_seq),
            .err_internal_pulse(link_err_internal),
            .pio_count_err_pulse(link_pio_count_err),
            .rx_val_valid(link_rx_val_valid_w),
            .rx_val_link_good(link_rx_val_link_good_w),
            .rx_val_fail_cause(link_rx_val_fail_cause_w),
            .rx_val_type(link_rx_val_type_w),
            .rx_val_len(link_rx_val_len_w),
            .rx_val_dw0(link_rx_val_dw0_w),
            .rx_val_dw1(link_rx_val_dw1_w),
            .rx_val_dw2(link_rx_val_dw2_w),
            .rx_val_dw3(link_rx_val_dw3_w),
            .rx_val_dw4(link_rx_val_dw4_w),
            .rx_val_dw5(link_rx_val_dw5_w),
            .rx_len_ovf(link_rx_len_ovf_w),
            .rx_len_ovf_crc_good(link_rx_len_ovf_crc_good_w),
            .rx_fail_valid(link_rx_fail_valid_w),
            .rx_fail_cause(link_rx_fail_cause_w),
            .rx_fail_type(link_rx_fail_type_w),
            .rx_fail_type_valid(link_rx_fail_type_valid_w),
            .rx_fail_good_crc(link_rx_fail_good_crc_w),
            .rx_fail_r_err_sent(link_rx_fail_r_err_sent_w),
            .rx_fail_len(link_rx_fail_len_w),
            .rx_sync_escape_evt(link_rx_sync_escape_w),
            .tx_sync_escape_evt(link_tx_sync_escape_w),
            .rx_in_fis(link_rx_in_fis_w),
            .rx_onwire_type(link_rx_onwire_type_w),
            .tx_in_fis(link_tx_in_fis_w),
            .tx_onwire_type(link_tx_onwire_type_w),
            .rx_k283_disparity_evt(link_rx_k283_disparity_w),
            .rx_illegal_char_disparity_evt(link_rx_illegal_char_disparity_w),
            .tx_fail_valid(link_tx_fail_valid_w),
            .tx_fail_cause(link_tx_fail_cause_w),
            .tx_fail_type(link_tx_fail_type_w),
            .cap_page     (cap_page_mux),
            .cap_req      (cap_req),
            .cap_arm      (fis_send_pulse_rx | fis_read_pulse_rx |
                           fis_read4_pulse_rx | fis_read_ext_pulse_rx |
                           fis_read_generic_pulse_rx),
            .dbg_cap_gray (dbg_cap_gray_oob),
            .cap_dump0    (cap_dump0_oob),
            .cap_dump1    (cap_dump1_oob),
            .cap_dump2    (cap_dump2_oob),
            .cap_dump3    (cap_dump3_oob),
            .cap_dump4    (cap_dump4_oob),
            .cap_dump5    (cap_dump5_oob)
        );

        /* verilator lint_off UNUSEDSIGNAL */
        wire unused_phase2_link = |{link_rx_val_valid_w,
            link_rx_val_link_good_w, link_rx_val_fail_cause_w,
            link_rx_val_type_w, link_rx_val_len_w, link_rx_val_dw0_w,
            link_rx_val_dw1_w, link_rx_val_dw2_w, link_rx_val_dw3_w,
            link_rx_val_dw4_w, link_rx_val_dw5_w, link_rx_len_ovf_w,
            link_rx_len_ovf_crc_good_w, link_rx_fail_valid_w,
            link_rx_fail_cause_w, link_rx_fail_type_w,
            link_rx_fail_type_valid_w, link_rx_fail_good_crc_w,
            link_rx_fail_r_err_sent_w, link_rx_fail_len_w,
            link_rx_sync_escape_w, link_tx_sync_escape_w, link_rx_in_fis_w,
            link_tx_in_fis_w, link_rx_onwire_type_w, link_tx_onwire_type_w,
            link_rx_k283_disparity_w, link_rx_illegal_char_disparity_w,
            link_tx_fail_valid_w, link_tx_fail_cause_w, link_tx_fail_type_w};
        /* verilator lint_on UNUSEDSIGNAL */

        reg [1:0] fis_rst_sync;
        always @(posedge rx_word_clk or negedge por_n) begin
            if (!por_n)
                fis_rst_sync <= 2'b00;
            else
                fis_rst_sync <= {fis_rst_sync[0], 1'b1};
        end
        assign fis_rst_n = fis_rst_sync[1];

        sata_link_rx_fis_dw u_fis_rx_dw (
            .clk     (rx_word_clk),
            .rst_n   (fis_rst_n),
            .s_valid (link_rx_fis_valid),
            .s_data  (link_rx_fis_data),
            .s_mask  (link_rx_fis_valid_mask),
            .s_last  (link_rx_fis_last),
            .s_err   (link_rx_fis_err),
            .s_ready (link_rx_fis_ready),
            .m_valid (fis_rx32_valid),
            .m_data  (fis_rx32_data),
            .m_last  (fis_rx32_last),
            .m_err   (fis_rx32_err),
            .m_ready (fis_rx32_ready)
        );

        wire        rd_tx_valid;
        wire [31:0] rd_tx_data;
        wire        rd_tx_last;
        wire        rd_tx_abort;
        wire [31:0] rd_status;
        wire        read_send = (fis_send_pulse_rx | fis_read_pulse_rx |
                                 fis_read4_pulse_rx | fis_read_ext_pulse_rx |
                                 fis_read_generic_req_rx) & ~uart_fis_link_mode;

        wire [31:0] rd_signature_unused;
        wire [31:0] wr_status_unused;
        wire        wr_owner_unused;
        wire [6:0]  wr_data_addr;
        wire [31:0] wr_data_word;
        wire        wr_armed_host;
        wire        wr_engine_busy;
        wire        wr_engine_done;
        wire        wr_engine_error;
        wire        wr_engine_issued;
        wire        wr_start_pulse_rx;
        wire        wr_flush_pulse_rx;
        wire        wr_begin_pulse_rx;
        wire [3:0]  wr_engine_flags_rx;

        // Shadow/SError cause CDC into rx_word_clk (oob_clk/drp_clk sources).
        wire sh_phyrdy_sync, sh_comwake_sync, sh_cominit_sync;
        wire sh_comreset_tgl_sync;
        reg  sh_phyrdy_prev, sh_comwake_prev, sh_cominit_prev;
        reg  sh_comreset_tgl_prev;
        sata_cdc_level #(.WIDTH(1)) u_sh_phyrdy_cdc (
            .dst_clk   (rx_word_clk),
            .dst_rst_n (fis_rst_n),
            .src_level (phy_ready),
            .dst_level (sh_phyrdy_sync)
        );
        sata_cdc_level #(.WIDTH(1)) u_sh_comwake_cdc (
            .dst_clk   (rx_word_clk),
            .dst_rst_n (fis_rst_n),
            .src_level (rx_comwake),
            .dst_level (sh_comwake_sync)
        );
        sata_cdc_level #(.WIDTH(1)) u_sh_cominit_cdc (
            .dst_clk   (rx_word_clk),
            .dst_rst_n (fis_rst_n),
            .src_level (rx_cominit),
            .dst_level (sh_cominit_sync)
        );
        sata_cdc_level #(.WIDTH(1)) u_sh_comreset_cdc (
            .dst_clk   (rx_word_clk),
            .dst_rst_n (fis_rst_n),
            .src_level (oob_comreset_tgl),
            .dst_level (sh_comreset_tgl_sync)
        );
        always @(posedge rx_word_clk or negedge fis_rst_n) begin
            if (!fis_rst_n) begin
                sh_phyrdy_prev       <= 1'b0;
                sh_comwake_prev      <= 1'b0;
                sh_cominit_prev      <= 1'b0;
                sh_comreset_tgl_prev <= 1'b0;
            end else begin
                sh_phyrdy_prev       <= sh_phyrdy_sync;
                sh_comwake_prev      <= sh_comwake_sync;
                sh_cominit_prev      <= sh_cominit_sync;
                sh_comreset_tgl_prev <= sh_comreset_tgl_sync;
            end
        end
        wire sh_phyrdy_change_pulse = sh_phyrdy_sync ^ sh_phyrdy_prev;
        wire sh_comwake_detect_pulse = sh_comwake_sync & ~sh_comwake_prev;
        wire sh_cominit_detect_pulse = sh_cominit_sync & ~sh_cominit_prev;
        wire sh_comreset_req_pulse = sh_comreset_tgl_sync ^ sh_comreset_tgl_prev;

        sata_write_top u_write_top (
            .clk         (rx_word_clk),
            .rst_n       (fis_rst_n),
            .tx_enable   (fis_tx_enable_rx & ~uart_fis_link_mode),
            .link_abort  (link_falling),
            .tx_ready    (link_tx_fis_ready & ~uart_fis_link_mode),
            .tx_done     (link_tx_fis_done & ~uart_fis_link_mode),
            .tx_err      (link_tx_fis_err & ~uart_fis_link_mode),
            .rx_valid    (fis_rx32_valid & ~uart_fis_link_mode),
            .rx_data     (fis_rx32_data),
            .rx_last     (fis_rx32_last),
            .rx_err      (fis_rx32_err),
            .rx_ready    (wr_rx_ready),
            .tx_valid    (rd_tx_valid),
            .tx_data     (rd_tx_data),
            .tx_last     (rd_tx_last),
            .tx_abort    (rd_tx_abort),
            .read_send   (read_send),
            .cmd_read    (fis_read_pulse_rx & ~uart_fis_link_mode),
            .cmd_read4   (fis_read4_pulse_rx & ~uart_fis_link_mode),
            .cmd_read_ext(fis_read_ext_pulse_rx & ~uart_fis_link_mode),
            .cmd_generic (fis_read_generic_req_rx & ~uart_fis_link_mode),
            .req_lba     (fis_read_lba_q),
            .req_count   (fis_read_count_q),
            .dma_mode    (fis_dma_mode_rx),
            .dump_page   (fis_dump_page_rx),
            .read_status (rd_status),
            .read_rx_d0  (fis_rx_d0_raw),
            .read_signature (rd_signature_unused),
            .model_lo    (id_model_lo_raw),
            .model_hi    (id_model_hi_raw),
            .serial_lo   (id_serial_lo_raw),
            .serial_hi   (id_serial_hi_raw),
            .cap_lo      (id_cap_lo_raw),
            .cap_hi      (id_cap_hi_raw),
            .sig_lo      (sig_lo_raw),
            .sig_hi      (sig_hi_raw),
            .sig2_lo     (sig2_lo_raw),
            .sig2_hi     (sig2_hi_raw),
            .read_busy   (wr_read_busy),
            .dump0       (rd_dump0_raw),
            .dump1       (rd_dump1_raw),
            .dump2       (rd_dump2_raw),
            .dump3       (rd_dump3_raw),
            .dump4       (rd_dump4_raw),
            .dump5       (rd_dump5_raw),
            .armed       (wr_armed_host),
            .start       (wr_start_pulse_rx | wr_flush_pulse_rx),
            .mode_flush  (wr_flush_pulse_rx),
            .begin_clear (wr_begin_pulse_rx & ~wr_engine_busy),
            .data_addr   (wr_data_addr),
            .data_word   (wr_data_word),
            .write_status(wr_status_unused),
            .write_busy  (wr_engine_busy),
            .write_done  (wr_engine_done),
            .write_error (wr_engine_error),
            .write_issued(wr_engine_issued),
            .write_seq   (wr_engine_seq),
            .write_owner (wr_owner_unused),
            .write_start_dropped(),
            .err_crc              (link_err_crc),
            .err_decode           (link_err_decode),
            .err_disparity        (link_err_disparity),
            .err_unknown_type     (link_err_unknown_type),
            .err_handshake        (link_err_handshake),
            .err_link_seq         (link_err_link_seq),
            .err_internal         (link_err_internal),
            .err_protocol         (link_pio_count_err),
            .phyrdy_change        (sh_phyrdy_change_pulse),
            .comwake_detect       (sh_comwake_detect_pulse),
            .cominit_detect       (sh_cominit_detect_pulse),
            .comreset_req         (sh_comreset_req_pulse),
            .serr_w1c             (32'd0),
            .serror               (),
            .shadow_command       (),
            .shadow_features      (),
            .shadow_lba           (),
            .shadow_count         (),
            .shadow_device        (),
            .shadow_control       (),
            .shadow_icc           (),
            .shadow_aux           (),
            .shadow_error         (),
            .shadow_status        (),
            .shadow_irq_pending   (),
            .shadow_state         (),
            .shadow_direction     (),
            .shadow_error_sticky  ()
        );


        sata_write_store u_write_store (
            .clk           (clk),
            .rst_n         (key0 & por_n),
            .begin_up      (wr_host_begin),
            .host_we       (wr_host_we),
            .host_waddr    (wr_host_waddr),
            .host_wdata    (wr_host_wdata),
            .host_raddr    (wr_host_raddr),
            .host_rdata    (wr_host_rdata),
            .host_raddr_ok (wr_host_raddr_ok),
            .arm_req       (wr_host_arm),
            .start_ack     (wr_host_start),
            .armed         (wr_host_armed),
            .token         (wr_host_token),
            .count         (wr_host_count),
            .ready         (wr_host_ready),
            .error         (wr_host_error),
            .status        (wr_host_status),
            .rx_clk        (rx_word_clk),
            .rx_rst_n      (fis_rst_n),
            .engine_addr   (wr_data_addr),
            .engine_data   (wr_data_word),
            .engine_busy   (wr_engine_busy),
            .engine_issued (wr_engine_issued),
            .armed_rx      (wr_armed_host)
        );

        sata_cdc_pulse u_wr_start_cdc (
            .src_clk   (clk),
            .src_rst_n (key0 & por_n),
            .src_pulse (wr_host_start),
            .dst_clk   (rx_word_clk),
            .dst_rst_n (fis_rst_n),
            .dst_pulse (wr_start_pulse_rx)
        );

        sata_cdc_pulse u_wr_begin_cdc (
            .src_clk   (clk),
            .src_rst_n (key0 & por_n),
            .src_pulse (wr_host_begin),
            .dst_clk   (rx_word_clk),
            .dst_rst_n (fis_rst_n),
            .dst_pulse (wr_begin_pulse_rx)
        );

        sata_cdc_pulse u_wr_flush_cdc (
            .src_clk   (clk),
            .src_rst_n (key0 & por_n),
            .src_pulse (wr_host_flush),
            .dst_clk   (rx_word_clk),
            .dst_rst_n (fis_rst_n),
            .dst_pulse (wr_flush_pulse_rx)
        );

        assign wr_engine_flags_rx = {wr_engine_busy, wr_engine_error,
                                     wr_engine_done, wr_engine_issued};
        sata_cdc_level #(.WIDTH(4)) u_wr_engine_flags_cdc (
            .dst_clk   (clk),
            .dst_rst_n (key0 & por_n),
            .src_level (wr_engine_flags_rx),
            .dst_level (wr_engine_status[3:0])
        );
        sata_cdc_level #(.WIDTH(8)) u_wr_engine_seq_cdc (
            .dst_clk   (clk),
            .dst_rst_n (key0 & por_n),
            .src_level (wr_engine_seq),
            .dst_level (wr_engine_status[11:4])
        );
        assign wr_engine_status[31:12] = 20'd0;

        sata_uart_fis u_uart_fis (
            .clk                 (clk),
            .rst_n               (key0 & por_n),
            .uart_rx_byte_i      (uart_raw_rx_byte),
            .uart_rx_valid_i     (uart_raw_rx_valid),
            .uart_tx_byte_o      (uart_fis_tx_byte),
            .uart_tx_valid_o     (uart_fis_tx_valid),
            .uart_tx_ready_i     (uart_fis_tx_ready),
            .raw_mode_o          (uart_fis_raw_mode),
            .console_param_busy_i(uart_fis_console_param_busy),
            .console_rx_block_o  (uart_fis_console_rx_block),
            .link_clk            (rx_word_clk),
            .link_rst_n          (fis_rst_n),
            .link_busy_i         (wr_read_busy | wr_engine_busy),
            .tx_fis_valid_o      (uart_fis_link_tx_valid),
            .tx_fis_data_o       (uart_fis_link_tx_data),
            .tx_fis_last_o       (uart_fis_link_tx_last),
            .tx_fis_ready_i      (link_tx_fis_ready),
            .rx_fis_valid_i      (fis_rx32_valid),
            .rx_fis_data_i       (fis_rx32_data),
            .rx_fis_last_i       (fis_rx32_last),
            .rx_fis_err_i        (fis_rx32_err),
            .rx_fis_ready_o      (uart_fis_link_rx_ready),
            .link_mode_o         (uart_fis_link_mode),
            .link_mode_changed_o (uart_fis_link_chg)
        );

        assign fis_rx32_ready = uart_fis_link_mode ? uart_fis_link_rx_ready
                                                  : wr_rx_ready;
        assign fis_tx_valid  = uart_fis_link_mode ? uart_fis_link_tx_valid
                                                  : rd_tx_valid;
        assign fis_tx_data   = uart_fis_link_mode ? uart_fis_link_tx_data
                                                  : rd_tx_data;
        assign fis_tx_last   = uart_fis_link_mode ? uart_fis_link_tx_last
                                                  : rd_tx_last;
        assign fis_status_raw = rd_status;
        assign fis_tx_abort  = rd_tx_abort | link_falling | uart_fis_link_chg;

        sata_cdc_pulse u_fis_send_cdc (
            .src_clk   (clk),
            .src_rst_n (key0 & por_n),
            .src_pulse (fis_send_req),
            .dst_clk   (rx_word_clk),
            .dst_rst_n (fis_rst_n),
            .dst_pulse (fis_send_pulse_rx)
        );

        sata_cdc_pulse u_fis_read_cdc (
            .src_clk   (clk),
            .src_rst_n (key0 & por_n),
            .src_pulse (fis_read_req),
            .dst_clk   (rx_word_clk),
            .dst_rst_n (fis_rst_n),
            .dst_pulse (fis_read_pulse_rx)
        );

        sata_cdc_pulse u_fis_read4_cdc (
            .src_clk   (clk),
            .src_rst_n (key0 & por_n),
            .src_pulse (fis_read4_req),
            .dst_clk   (rx_word_clk),
            .dst_rst_n (fis_rst_n),
            .dst_pulse (fis_read4_pulse_rx)
        );

        sata_cdc_pulse u_fis_read_ext_cdc (
            .src_clk   (clk),
            .src_rst_n (key0 & por_n),
            .src_pulse (fis_read_ext_req),
            .dst_clk   (rx_word_clk),
            .dst_rst_n (fis_rst_n),
            .dst_pulse (fis_read_ext_pulse_rx)
        );

        sata_cdc_level #(.WIDTH(48)) u_fis_read_lba_cdc (
            .dst_clk   (rx_word_clk),
            .dst_rst_n (fis_rst_n),
            .src_level (fis_read_lba),
            .dst_level (fis_read_lba_rx)
        );
        sata_cdc_level #(.WIDTH(16)) u_fis_read_count_cdc (
            .dst_clk   (rx_word_clk),
            .dst_rst_n (fis_rst_n),
            .src_level (fis_read_count),
            .dst_level (fis_read_count_rx)
        );
        sata_cdc_level #(.WIDTH(8)) u_fis_dump_page_cdc (
            .dst_clk   (rx_word_clk),
            .dst_rst_n (fis_rst_n),
            .src_level (fis_dump_page),
            .dst_level (fis_dump_page_rx)
        );
        sata_cdc_level #(.WIDTH(1)) u_fis_dma_mode_cdc (
            .dst_clk   (rx_word_clk),
            .dst_rst_n (fis_rst_n),
            .src_level (fis_dma_mode),
            .dst_level (fis_dma_mode_rx)
        );
        sata_cdc_pulse u_fis_read_param_cdc (
            .src_clk   (clk),
            .src_rst_n (key0 & por_n),
            .src_pulse (fis_read_param_tgl),
            .dst_clk   (rx_word_clk),
            .dst_rst_n (fis_rst_n),
            .dst_pulse (fis_read_generic_pulse_rx)
        );

        always @(posedge rx_word_clk or negedge fis_rst_n) begin
            if (!fis_rst_n) begin
                fis_read_lba_q       <= 48'd0;
                fis_read_count_q     <= 16'd0;
                fis_read_generic_req_q <= 1'b0;
            end else begin
                fis_read_generic_req_q <= fis_read_generic_pulse_rx;
                if (fis_read_generic_pulse_rx) begin
                    fis_read_lba_q   <= fis_read_lba_rx;
                    fis_read_count_q <= fis_read_count_rx;
                end
            end
        end
        assign fis_read_generic_req_rx = fis_read_generic_req_q;

        sata_cdc_level #(.WIDTH(1)) u_fis_tx_enable_cdc (
            .dst_clk   (rx_word_clk),
            .dst_rst_n (fis_rst_n),
            .src_level (tx_test_mode == 2'd0),
            .dst_level (fis_tx_enable_rx)
        );

        // Console-domain 2FF snapshot (non-coherent word, A4 accepted).
        wire [31:0] dbg_link_clk;
        sata_cdc_level #(.WIDTH(4)) u_link_state_sync (
            .dst_clk   (clk),
            .dst_rst_n (por_n),
            .src_level (link_state_oob),
            .dst_level (link_state)
        );
        sata_cdc_level #(.WIDTH(32)) u_link_dbg_sync (
            .dst_clk   (clk),
            .dst_rst_n (por_n),
            .src_level (dbg_link_oob),
            .dst_level (dbg_link_clk)
        );
        assign debug_tx = dbg_link_clk;

        wire [63:0] dbg_evt_gray_clk;
        sata_cdc_level #(.WIDTH(64)) u_link_evt_sync (
            .dst_clk   (clk),
            .dst_rst_n (por_n),
            .src_level (dbg_evt_gray_oob),
            .dst_level (dbg_evt_gray_clk)
        );
        assign debug_evt = {gray8_to_bin(dbg_evt_gray_clk[63:56]),
                            gray8_to_bin(dbg_evt_gray_clk[55:48]),
                            gray8_to_bin(dbg_evt_gray_clk[47:40]),
                            gray8_to_bin(dbg_evt_gray_clk[39:32]),
                            gray8_to_bin(dbg_evt_gray_clk[31:24]),
                            gray8_to_bin(dbg_evt_gray_clk[23:16]),
                            gray8_to_bin(dbg_evt_gray_clk[15:8]),
                            gray8_to_bin(dbg_evt_gray_clk[7:0])};

        // Device->host RX primitive visibility (event-mon dbg_rxprim_gray):
        // bytes rxrdy/rxok/rxerr/lst for the console 'N' line.
        wire [31:0] dbg_rxprim_gray_clk;
        sata_cdc_level #(.WIDTH(32)) u_link_rxprim_sync (
            .dst_clk   (clk),
            .dst_rst_n (por_n),
            .src_level (dbg_rxprim_oob),
            .dst_level (dbg_rxprim_gray_clk)
        );
        assign debug_rxprim = {gray8_to_bin(dbg_rxprim_gray_clk[31:24]),
                               gray8_to_bin(dbg_rxprim_gray_clk[23:16]),
                               gray8_to_bin(dbg_rxprim_gray_clk[15:8]),
                               gray8_to_bin(dbg_rxprim_gray_clk[7:0])};

        // RX dword capture status + dump page (sata_link_capture):
        // dbg_cap_gray bytes are Gray-coded in rx_word_clk, 2FF-synced into
        // the console clock, then de-Grayed byte-wise (rxprim pattern).
        wire [63:0] dbg_cap_gray_clk;
        sata_cdc_level #(.WIDTH(64)) u_link_cap_sync (
            .dst_clk   (clk),
            .dst_rst_n (por_n),
            .src_level (dbg_cap_gray_oob),
            .dst_level (dbg_cap_gray_clk)
        );
        assign debug_cap = {gray8_to_bin(dbg_cap_gray_clk[63:56]),
                            gray8_to_bin(dbg_cap_gray_clk[55:48]),
                            gray8_to_bin(dbg_cap_gray_clk[47:40]),
                            gray8_to_bin(dbg_cap_gray_clk[39:32]),
                            gray8_to_bin(dbg_cap_gray_clk[31:24]),
                            gray8_to_bin(dbg_cap_gray_clk[23:16]),
                            gray8_to_bin(dbg_cap_gray_clk[15:8]),
                            gray8_to_bin(dbg_cap_gray_clk[7:0])};

        assign cap_page_mux = cap_dump_mode ? fis_dump_page : 8'h00;

        wire [31:0] rd_cap0_clk, rd_cap1_clk, rd_cap2_clk;
        wire [31:0] rd_cap3_clk, rd_cap4_clk, rd_cap5_clk;
        sata_cdc_level #(.WIDTH(32)) u_rd_cap0_cdc (
            .dst_clk (clk), .dst_rst_n (por_n),
            .src_level (cap_dump0_oob), .dst_level (rd_cap0_clk));
        sata_cdc_level #(.WIDTH(32)) u_rd_cap1_cdc (
            .dst_clk (clk), .dst_rst_n (por_n),
            .src_level (cap_dump1_oob), .dst_level (rd_cap1_clk));
        sata_cdc_level #(.WIDTH(32)) u_rd_cap2_cdc (
            .dst_clk (clk), .dst_rst_n (por_n),
            .src_level (cap_dump2_oob), .dst_level (rd_cap2_clk));
        sata_cdc_level #(.WIDTH(32)) u_rd_cap3_cdc (
            .dst_clk (clk), .dst_rst_n (por_n),
            .src_level (cap_dump3_oob), .dst_level (rd_cap3_clk));
        sata_cdc_level #(.WIDTH(32)) u_rd_cap4_cdc (
            .dst_clk (clk), .dst_rst_n (por_n),
            .src_level (cap_dump4_oob), .dst_level (rd_cap4_clk));
        sata_cdc_level #(.WIDTH(32)) u_rd_cap5_cdc (
            .dst_clk (clk), .dst_rst_n (por_n),
            .src_level (cap_dump5_oob), .dst_level (rd_cap5_clk));


        wire dbg_rok_p_clk;
        sata_cdc_pulse u_rok_dbg_pulse (
            .src_clk   (oob_clk),
            .src_rst_n (por_n),
            .src_pulse (dbg_rok_p_oob),
            .dst_clk   (clk),
            .dst_rst_n (por_n),
            .dst_pulse (dbg_rok_p_clk)
        );
        reg [127:0] dbg_rok_hold_clk;
        always @(posedge clk or negedge por_n) begin
            if (!por_n)
                dbg_rok_hold_clk <= 128'd0;
            else if (fis_send_req || fis_read_req || fis_read4_req ||
                     fis_read_ext_req)
                dbg_rok_hold_clk <= 128'd0;
            else if (dbg_rok_p_clk)
                dbg_rok_hold_clk <= {dbg_rok_meta_oob, dbg_rok_raw_oob,
                                     dbg_rok_seq_oob};
        end
        assign debug_rok_seq  = dbg_rok_hold_clk[63:0];
        assign debug_rok_raw  = dbg_rok_hold_clk[95:64];
        assign debug_rok_meta = dbg_rok_hold_clk[127:96];

        wire [31:0] fis_status_clk;
        wire [31:0] fis_rx_d0_clk;
        sata_cdc_level #(.WIDTH(32)) u_fis_status_cdc (
            .dst_clk   (clk),
            .dst_rst_n (por_n),
            .src_level (fis_status_raw),
            .dst_level (fis_status_clk)
        );
        sata_cdc_level #(.WIDTH(32)) u_fis_d0_cdc (
            .dst_clk   (clk),
            .dst_rst_n (por_n),
            .src_level (fis_rx_d0_raw),
            .dst_level (fis_rx_d0_clk)
        );
        assign fis_status = fis_status_clk;
        assign fis_rx_d0  = fis_rx_d0_clk;

        sata_cdc_level #(.WIDTH(32)) u_id_model_lo_cdc (
            .dst_clk (clk), .dst_rst_n (por_n),
            .src_level (id_model_lo_raw), .dst_level (id_model_lo_clk));
        sata_cdc_level #(.WIDTH(32)) u_id_model_hi_cdc (
            .dst_clk (clk), .dst_rst_n (por_n),
            .src_level (id_model_hi_raw), .dst_level (id_model_hi_clk));
        sata_cdc_level #(.WIDTH(32)) u_id_serial_lo_cdc (
            .dst_clk (clk), .dst_rst_n (por_n),
            .src_level (id_serial_lo_raw), .dst_level (id_serial_lo_clk));
        sata_cdc_level #(.WIDTH(32)) u_id_serial_hi_cdc (
            .dst_clk (clk), .dst_rst_n (por_n),
            .src_level (id_serial_hi_raw), .dst_level (id_serial_hi_clk));
        sata_cdc_level #(.WIDTH(32)) u_id_cap_lo_cdc (
            .dst_clk (clk), .dst_rst_n (por_n),
            .src_level (id_cap_lo_raw), .dst_level (id_cap_lo_clk));
        sata_cdc_level #(.WIDTH(32)) u_id_cap_hi_cdc (
            .dst_clk (clk), .dst_rst_n (por_n),
            .src_level (id_cap_hi_raw), .dst_level (id_cap_hi_clk));
        sata_cdc_level #(.WIDTH(32)) u_sig_lo_cdc (
            .dst_clk (clk), .dst_rst_n (por_n),
            .src_level (sig_lo_raw), .dst_level (sig_lo_clk));
        sata_cdc_level #(.WIDTH(32)) u_sig_hi_cdc (
            .dst_clk (clk), .dst_rst_n (por_n),
            .src_level (sig_hi_raw), .dst_level (sig_hi_clk));
        sata_cdc_level #(.WIDTH(32)) u_sig2_lo_cdc (
            .dst_clk (clk), .dst_rst_n (por_n),
            .src_level (sig2_lo_raw), .dst_level (sig2_lo_clk));
        sata_cdc_level #(.WIDTH(32)) u_sig2_hi_cdc (
            .dst_clk (clk), .dst_rst_n (por_n),
            .src_level (sig2_hi_raw), .dst_level (sig2_hi_clk));

        sata_cdc_level #(.WIDTH(32)) u_rd_dump0_cdc (
            .dst_clk (clk), .dst_rst_n (por_n),
            .src_level (rd_dump0_raw), .dst_level (rd_dump0_clk));
        sata_cdc_level #(.WIDTH(32)) u_rd_dump1_cdc (
            .dst_clk (clk), .dst_rst_n (por_n),
            .src_level (rd_dump1_raw), .dst_level (rd_dump1_clk));
        sata_cdc_level #(.WIDTH(32)) u_rd_dump2_cdc (
            .dst_clk (clk), .dst_rst_n (por_n),
            .src_level (rd_dump2_raw), .dst_level (rd_dump2_clk));
        sata_cdc_level #(.WIDTH(32)) u_rd_dump3_cdc (
            .dst_clk (clk), .dst_rst_n (por_n),
            .src_level (rd_dump3_raw), .dst_level (rd_dump3_clk));
        sata_cdc_level #(.WIDTH(32)) u_rd_dump4_cdc (
            .dst_clk (clk), .dst_rst_n (por_n),
            .src_level (rd_dump4_raw), .dst_level (rd_dump4_clk));
        sata_cdc_level #(.WIDTH(32)) u_rd_dump5_cdc (
            .dst_clk (clk), .dst_rst_n (por_n),
            .src_level (rd_dump5_raw), .dst_level (rd_dump5_clk));

        // Display mux only: the read request pulse latches the read selection.
        always @(posedge clk or negedge por_n) begin
            if (!por_n)
                read_display <= 1'b0;
            else if (fis_read_req || fis_read4_req || fis_read_ext_req ||
                     fis_read_param_tgl)
                read_display <= 1'b1;
            else if (fis_send_req || sata_rst_req)
                read_display <= 1'b0;
        end
        assign id_model_lo  = cap_dump_mode ? rd_cap0_clk :
                              fis_dump_sel ? rd_dump0_clk :
                              read_display ? sig_lo_clk : id_model_lo_clk;
        assign id_model_hi  = cap_dump_mode ? rd_cap1_clk :
                              fis_dump_sel ? rd_dump1_clk :
                              read_display ? sig_hi_clk : id_model_hi_clk;
        assign id_serial_lo = cap_dump_mode ? rd_cap2_clk :
                              fis_dump_sel ? rd_dump2_clk :
                              read_display ? sig2_lo_clk : id_serial_lo_clk;
        assign id_serial_hi = cap_dump_mode ? rd_cap3_clk :
                              fis_dump_sel ? rd_dump3_clk :
                              read_display ? sig2_hi_clk : id_serial_hi_clk;
        assign id_cap_lo    = cap_dump_mode ? rd_cap4_clk :
                              fis_dump_sel ? rd_dump4_clk :
                              read_display ? 32'd0 : id_cap_lo_clk;
        assign id_cap_hi    = cap_dump_mode ? rd_cap5_clk :
                              fis_dump_sel ? rd_dump5_clk :
                              read_display ? 32'd0 : id_cap_hi_clk;

        assign rate_attempt = rate_attempt_s;
        assign sfp_tx_disable_ln1 = 1'b1;   // SFP cage unused in SATA build
        assign drp_clk_sfp1       = 1'b0;

        sata_phy_top #(
            .HOST_EXPECTED_TIER(HOST_EXPECTED_TIER),
            .HOST_LOWEST_TIER(HOST_LOWEST_TIER),
            .HOST_BOOT_REPLAY_1P5(HOST_BOOT_REPLAY_1P5),
            .HOST_BOOT_TABLE(HOST_BOOT_TABLE),
            .HOST_TIER6_TABLE(HOST_TIER6_TABLE),
            .HOST_AUTO_LADDER_EN(HOST_AUTO_LADDER_EN),
            .HOST_WIN_US(HOST_WIN_US),
            .HOST_DWELL_US(HOST_DWELL_US),
            .HOST_ALIGN_LOSS_US(HOST_ALIGN_LOSS_US),
            .RELOCK_RELEASE_WORD(RELOCK_RELEASE_WORD),
            .HOST_AUTO_3G_PHASE_TRACE(HOST_AUTO_3G_PHASE_TRACE)
        ) u_phy (
            .por_n             (por_n),
            .clk               (clk),
            .oob_clk           (oob_clk),
            .oob_pll_lock      (oob_pll_lock),
            .tx_pcs_clk        (tx_pcs_clk),
            .rx_pcs_clk        (rx_pcs_clk),
            .tx_word_clk        (tx_word_clk),
            .rx_word_clk        (rx_word_clk),

            .link_tx_data      (link_tx_data),
            .link_tx_wren      (link_tx_wren),
            .tx_test_en        (|tx_test_mode),
            .oob_disable       (oob_disable),
            .tx_fifo_full      (link_tx_full),

            .link_rx_data      (link_rx_data),
            .link_rx_valid     (link_rx_valid),
            .link_align_locked (link_align_locked_oob),
            .link_hp7_done     (link_hp7_done),
            .link_alignp_pulse (link_alignp_pulse),
            .link_hp6_accept_req(link_hp6_accept_req),
            .link_alignp_clean_level(link_alignp_clean_level),
            .link_sync_valid   (link_sync_valid),
            .link_phase_trace  (link_phase_trace),
            .link_rx_enable    (link_rx_enable),
            .link_tx_enable    (link_tx_enable),
            .link_hp7_accept   (link_hp7_accept),
            .link_hp7_clear    (link_hp7_clear),
            .link_align_clear  (link_align_clear),
            .link_rst_busy     (link_rst_busy),
            .link_rx_elecidle  (link_rx_elecidle),
            .link_hp6_accept_flush(link_hp6_accept_flush),
            .eidle_peek_addr   (eidle_peek_addr),
            .dbg_wr_start      (dbg_wr_start),
            .dbg_wr_data       (dbg_wr_data),

            .rx_cominit        (rx_cominit),
            .rx_comwake        (rx_comwake),

            .phy_pll_lock      (phy_pll_lock),
            .phy_ready         (phy_ready),
            .rx_signal_detect  (rx_signal_detect),
            .rx_cdr_lock       (rx_cdr_lock),
            .rx_k_lock         (rx_k_lock),
            .rx_word_align_link(rx_word_align_link),
            .eidle_csr_normal  (eidle_csr_normal),
            .eidle_csr_readback(eidle_csr_readback),
            .rate_busy         (rate_busy),
            .rate_done         (rate_done),
            .rate_error        (rate_error),
            .rate_attempt      (rate_attempt_s),
            .rate_state        (rate_state),
            .tx_rate_tier      (tx_rate_tier),
            .rx_rate_tier      (rx_rate_tier),
            .tx_rate_class     (tx_rate_class),
            .tx_clk_alive      (tx_clk_alive),
            .rx_clk_alive      (rx_clk_alive),
            .debug_ready       (debug_ready),
            .debug_drp         (debug_drp),
            .debug_rx          (debug_rx),
            .debug_sd          (debug_sd),
            .debug_oob         (debug_oob),
            .debug_sd2         (debug_sd2),
            .debug_auto        (debug_auto),
            .rate_seq_tgl      (rate_seq_tgl),
            .oob_comreset_tgl  (oob_comreset_tgl),
            .oob_comwake_tgl   (oob_comwake_tgl),
            .snap_page         (snap_page)
        );
    end
    endgenerate

    // -----------------------------------------------------------------------
    // Indicators
    //
    // led_ctrl owns every board LED. The six on-board USR_LEDs are wired
    // active-low, so led_ctrl inverts them; "lit" below means LED on.
    //
    //   silk  net                  pin  lit when
    //   LED2  led_pll_lock         L20  phy_pll_lock: LN2/LN3 lane PLLs locked
    //   LED3  led_cdr_lock         M25  rx_cdr_lock; once linked, tier MSB
    //                                   (SFP1: ~1 s peak-hold, calm during trains)
    //   LED0  led_signal_detect    J14  rx_signal_detect: energy on RX pair
    //                                   (SFP1: ~1 s peak-hold, calm during trains)
    //   LED1  led_align_link       R26  solid: word-align link or rate done;
    //                                   blinking: rate fallback running;
    //                                   off: idle or rate error
    //   LED4  led_k_lock           N21  rx_k_lock (K28.5); once linked, tier LSB
    //   LED5  led_ready            N23  system_ready & TX/RX clocks alive &
    //                                   no SYS_TWI conflict
    //   led_sys_twi_conflict H14  sys_twi_conflict (PMOD1_IO3)
    //   led_usr_clk          H15  heartbeat, ~1.5 Hz toggle (PMOD1_IO7)
    //
    //   {led_cdr_lock, led_k_lock} once linked (rate_done):
    //       11 = 6G   10 = 3G   01 = 1.5G   00 = no clock
    //
    // In the SFP1 build rate_done stays 0, so LED3/LED4 show the raw
    // CDR/K28.5 locks and LED1 shows the LN1 word-align link.
    //
    // Ready/done pair, also active-low:
    //   ready_led  V11  lit = ms5351_program_done seen (sticky: clock tree up)
    //   done_led   W10  off      = still in reset (por_n low)
    //                   lit      = released but not ready
    //                   breathing = system_ready
    //
    // system_ready is the policy-level "everything configured" term:
    // ms5351_program_done & phy_ready & eidle_csr_normal.
    wire system_ready = ms5351_program_done & phy_ready & eidle_csr_normal;

    led_ctrl u_led_ctrl (
        .clk              (clk),
        .rst_n            (por_n),
        .phy_pll_lock     (phy_pll_lock),
        .rx_signal_detect (led_sd_show),
        .rx_word_align_link(rx_word_align_link),
        .rx_cdr_lock      (led_cdr_show),
        .rx_k_lock        (rx_k_lock),
        .tx_clk_alive     (tx_clk_alive),
        .rx_clk_alive     (rx_clk_alive),
        .rate_busy        (rate_busy),
        .rate_done        (rate_done),
        .rate_error       (rate_error),
        .rate_tier        (rx_rate_tier),
        .ms5351_program_done(ms5351_program_done),
        .system_ready     (system_ready),
        .sys_twi_conflict (sys_twi_conflict),
        .led_pll_lock     (led_pll_lock),
        .led_cdr_lock     (led_cdr_lock),
        .led_signal_detect(led_signal_detect),
        .led_align_link   (led_align_link),
        .led_k_lock       (led_k_lock),
        .led_ready        (led_ready),
        .led_sys_twi_conflict(led_sys_twi_conflict),
        .led_heartbeat    (led_usr_clk),
        .ready_led        (ready_led),
        .done_led         (done_led)
    );

    drp_freq_meter u_drp_freq_meter (
        .clk      (clk),
        .rst_n    (key0),
        .clk_dut  (drp_clk_sfp1),
        .freq_khz (drp_freq_khz)
    );

    // Bidirectional debug console.  The same UART is mirrored to the dock
    // USB-serial bridge (TX=P15, RX=N16) and to the PS UART1 pin header
    // (TX=U22, RX=V22) for an external CH343.  Both RX inputs are idle-high;
    // AND-combine them so either adapter can pull the start bit low.  Use one
    // adapter at a time, otherwise the two TX sources contend.
    wire uart_rx_combined = uart_rxd & uart1_rxd;
    assign uart1_txd = uart_txd;
    // The console runs on key0 only, so it can report the clock-chip and
    // SYS_TWI state even while por_n is still held low by a bring-up fault.
    sata_debug_console #(
        .SFP1_MODE          (USE_SFP1),
        .SNAP_PAGE_EN       (HOST_AUTO_3G_PHASE_TRACE)
    ) u_console (
        .clk                (clk),
        .rst_n              (key0),
        .rxd                (uart_rx_combined),
        .txd                (uart_txd),
        .raw_mode_i         (uart_fis_raw_mode),
        .raw_tx_byte_i      (uart_fis_tx_byte),
        .raw_tx_valid_i     (uart_fis_tx_valid),
        .raw_tx_ready_o     (uart_fis_tx_ready),
        .raw_rx_byte_o      (uart_raw_rx_byte),
        .raw_rx_valid_o     (uart_raw_rx_valid),
        .console_rx_block_i (uart_fis_console_rx_block),
        .param_busy_o       (uart_fis_console_param_busy),
        .phy_pll_lock       (phy_pll_lock),
        .oob_pll_lock       (oob_pll_lock),
        .eidle_csr_normal   (eidle_csr_normal),
        .rx_word_align_link (rx_word_align_link),
        .rx_cdr_lock        (rx_cdr_lock),
        .rx_signal_detect   (rx_signal_detect),
        .rx_k_lock          (rx_k_lock),
        .rate_busy          (rate_busy),
        .rate_done          (rate_done),
        .rate_error         (rate_error),
        .rate_attempt       (rate_attempt),
        .tx_tier            (tx_rate_tier),
        .rx_tier            (rx_rate_tier),
        .rate_state         (rate_state),
        .eidle_readback     (eidle_csr_readback),
        .debug_ready        (debug_ready),
        .debug_drp          (debug_drp),
        .debug_rx           (debug_rx),
        .debug_sd           (debug_sd),
        .debug_oob          (debug_oob),
        .debug_sd2          (debug_sd2),
        .debug_auto         (debug_auto),
        .debug_tx           (debug_tx),
        .debug_evt          (debug_evt),
        .debug_rxprim       (debug_rxprim),
        .debug_cap          (debug_cap),
        .cap_dump_mode      (cap_dump_mode),
        .cap_req            (cap_req),
        .snap_page          (snap_page),
        .debug_rok_seq      (debug_rok_seq),
        .debug_rok_raw      (debug_rok_raw),
        .debug_rok_meta     (debug_rok_meta),
        .fis_status         (fis_status),
        .fis_rx_d0          (fis_rx_d0),
        .id_model_lo        (id_model_lo),
        .id_model_hi        (id_model_hi),
        .id_serial_lo       (id_serial_lo),
        .id_serial_hi       (id_serial_hi),
        .id_cap_lo          (id_cap_lo),
        .id_cap_hi          (id_cap_hi),
        .fis_send_req       (fis_send_req),
        .fis_read_req       (fis_read_req),
        .fis_read4_req      (fis_read4_req),
        .fis_read_ext_req   (fis_read_ext_req),
        .fis_dma_mode       (fis_dma_mode),
        .fis_read_lba       (fis_read_lba),
        .fis_read_count     (fis_read_count),
        .fis_read_param_tgl (fis_read_param_tgl),
        .fis_dump_page      (fis_dump_page),
        .fis_dump_sel       (fis_dump_sel),
        .link_state         (link_state),
        .drp_freq_khz       (drp_freq_khz),
        .cm_life_div        (cm_life_div),
        .eidle_peek_addr    (eidle_peek_addr),
        .eidle_peek_sel     (eidle_peek_sel),
        .sata_rst_req       (sata_rst_req),
        .tx_test_mode       (tx_test_mode),
        .oob_disable        (oob_disable),
        .tx_vld_shot        (tx_vld_shot),
        .tx_vld_hold        (tx_vld_hold),
        .dbg_wr_start       (dbg_wr_start),
        .dbg_wr_data        (dbg_wr_data),
        .dbg_wr_full        (dbg_wr_full),
        .t2a_trig_low       (t2a_trig_low),
        .t2a_trig_comb      (t2a_trig_comb),
        .t2a_trig_read      (t2a_trig_read),
        .peek_trig          (peek_trig),
        .ms5351_program_done(ms5351_program_done),
        .sys_twi_conflict   (sys_twi_conflict),
        .twi_channel_sel    (twi_channel_sel),
        .scl_level          (scl),
        .sda_level          (sda),
        .i2c_scl_released   (i2c_scl_released),
        .i2c_sda_released   (i2c_sda_released),
        .twi_channel_force_en(twi_channel_force_en),
        .twi_channel_force  (twi_channel_force),
        .evt_comreset_tgl   (oob_comreset_tgl),
        .evt_comwake_tgl    (oob_comwake_tgl),
        .evt_seq_tgl        (rate_seq_tgl),
        .wr_status          (wr_host_status),
        .wr_data            (wr_host_rdata),
        .wr_raddr_ok        (wr_host_raddr_ok),
        .wr_token           (wr_host_token),
        .wr_engine_status   (wr_engine_status),
        .wr_buf_start       (wr_host_start),
        .wr_buf_flush       (wr_host_flush),
        .wr_buf_begin       (wr_host_begin),
        .wr_buf_we          (wr_host_we),
        .wr_buf_waddr       (wr_host_waddr),
        .wr_buf_wdata       (wr_host_wdata),
        .wr_buf_raddr       (wr_host_raddr),
        .wr_buf_arm         (wr_host_arm)
    );

endmodule
