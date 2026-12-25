// sata_debug_console: bidirectional debug console for the SATA host.
//
// Serial engine: uart_tx/uart_rx at 115200 baud from the 50 MHz clock.
//
// Telemetry:
//   - banner on reset release
//   - a status line every second (every 100 ms with verbose mode on)
//   - immediate event lines for COMRESET, COMWAKE, rate-table switch,
//     rate done and rate error
//
// Commands (single character, no line terminator required):
//   ?  help
//   s  status line now
//   d  dump PHY state
//   v  toggle verbose telemetry
//   c  clear event counters
//   q  IDENTIFY/FIS status plus read-only event counters
//   Q  READ SECTORS LBA0 count=4
//   A  READ SECTORS EXT LBA0 count=2
//   K<12 hex LBA><4 hex count> generic READ EXT (read-only)
//   J  advance the read-only dump page for 'i'
//   i  IDENTIFY status/model/serial/capacity
//   F  enter raw UART-FIS mode; '!' leaves it

module sata_debug_console #(
    parameter integer PRESCALE = 54,            // clk_hz / (baud * 8), 115200
    parameter integer CLK_HZ   = 50_000_000,
    parameter         SFP1_MODE = 1'b0,
    // Enable the optional witness snapshot page readout ('z').
    parameter         SNAP_PAGE_EN = 1'b0
) (
    input  wire        clk,
    input  wire        rst_n,

    // Serial
    input  wire        rxd,
    output wire        txd,

    // Raw UART-FIS front-end interface (shared byte UART; normal console
    // mode has raw_mode_i=0). console_rx_block_i suppresses a mode-control
    // byte at the top-level command prompt; param_busy_o exposes
    // parameter-entry context so the FIS engine does not consume valid hex
    // digits inside console hex-parameter input.
    input  wire        raw_mode_i,
    input  wire [7:0]  raw_tx_byte_i,
    input  wire        raw_tx_valid_i,
    output wire        raw_tx_ready_o,
    output wire [7:0]  raw_rx_byte_o,
    output wire        raw_rx_valid_o,
    input  wire        console_rx_block_i,
    output wire        param_busy_o,

    // Status inputs (already synchronized to clk)
    input  wire        phy_pll_lock,
    input  wire        oob_pll_lock,
    input  wire        eidle_csr_normal,
    input  wire        rx_word_align_link,
    input  wire [3:0]  link_state,
    input  wire        rx_cdr_lock,
    input  wire        rx_signal_detect,
    input  wire        rx_k_lock,
    input  wire        rate_busy,
    input  wire        rate_done,
    input  wire        rate_error,
    input  wire [1:0]  rate_attempt,
    input  wire [1:0]  tx_tier,
    input  wire [1:0]  rx_tier,
    input  wire [3:0]  rate_state,
    input  wire [31:0] eidle_readback,
    input  wire [7:0]  debug_ready,
    input  wire [8:0]  debug_drp,
    input  wire [39:0] debug_rx,
    input  wire [16:0] debug_sd,
    input  wire [31:0] debug_oob,
    input  wire [31:0] debug_sd2,
    input  wire [95:0] debug_auto,
    input  wire [31:0] debug_tx,
    input  wire [63:0] debug_evt,
    input  wire [31:0] debug_rxprim,
    input  wire [63:0] debug_cap,       // capture status, de-Grayed bytes
    output reg         cap_dump_mode,   // 1: fields 51-56 show capture pages
    output reg         cap_req,         // toggled per J press in capture mode
    output reg  [1:0]  snap_page,       // witness snapshot page (SNAP_PAGE_EN)
    input  wire [63:0] debug_rok_seq,
    input  wire [31:0] debug_rok_raw,
    input  wire [31:0] debug_rok_meta,
    input  wire [31:0] drp_freq_khz,
    input  wire [31:0] fis_status,
    input  wire [31:0] fis_rx_d0,
    input  wire [31:0] id_model_lo,
    input  wire [31:0] id_model_hi,
    input  wire [31:0] id_serial_lo,
    input  wire [31:0] id_serial_hi,
    input  wire [31:0] id_cap_lo,
    input  wire [31:0] id_cap_hi,

    // Clock-chip / SYS_TWI state (for bring-up debugging)
    input  wire        ms5351_program_done,
    input  wire        sys_twi_conflict,
    input  wire [2:0]  twi_channel_sel,
    input  wire        scl_level,
    input  wire        sda_level,
    input  wire        i2c_scl_released,
    input  wire        i2c_sda_released,

    // Debug mux override ('m' cycles the channel, 'M' restores auto)
    output reg         twi_channel_force_en,
    output reg  [2:0]  twi_channel_force,

    // Debug: eidle CSR address under test ('a' cycles the candidate list)
    output reg  [23:0] eidle_peek_addr,
    output reg  [2:0]  eidle_peek_sel,
    output reg         dbg_wr_start,
    output reg  [31:0] dbg_wr_data,
    // SFP1 mode writes the full-word value (FFFFFFFC) instead of the SATA
    // probe value 7; w stays RMW.
    output reg         dbg_wr_full,

    // SFP1 optional trim/peek controls ('y','Y','u','E').
    output reg         t2a_trig_low,
    output reg         t2a_trig_comb,
    output reg         t2a_trig_read,
    output reg         peek_trig,
    output reg         fis_send_req,
    output reg         fis_read_req,
    output reg         fis_read4_req,
    output reg         fis_read_ext_req,
    output reg         fis_dma_mode,
    output reg  [47:0] fis_read_lba,
    output reg  [15:0] fis_read_count,
    output reg         fis_read_param_tgl,
    output reg  [7:0]  fis_dump_page,
    output reg         fis_dump_sel,

    // 'r': restart the SATA logic (hold por_n low for 10 ms)
    output reg         sata_rst_req,

    // 't': cycle TX data-test mode (0 off, 1/2 ALIGN order, 3 ALIGNp)
    output reg  [1:0]  tx_test_mode,

    // 'x': hold the rate controller off (TX silent, RX still monitored)
    output reg         oob_disable,

    output reg         tx_vld_shot,
    output reg         tx_vld_hold,

    output reg  [1:0]  cm_life_div,

    // Event toggles from the drp domain
    input  wire        evt_comreset_tgl,
    input  wire        evt_comwake_tgl,
    input  wire        evt_seq_tgl,

    // Write/upload mailbox (SATA build)
    input  wire [31:0] wr_status,
    input  wire [31:0] wr_data,
    input  wire        wr_raddr_ok,
    input  wire [31:0] wr_token,
    input  wire [31:0] wr_engine_status,
    output reg         wr_buf_begin,
    output reg         wr_buf_we,
    output reg  [15:0] wr_buf_waddr,
    output reg  [31:0] wr_buf_wdata,
    output reg  [15:0] wr_buf_raddr,
    output reg         wr_buf_arm,
    output reg         wr_buf_start,
    output reg         wr_buf_flush
);

    // -----------------------------------------------------------------------
    // Serial engine
    // -----------------------------------------------------------------------
    wire [7:0] rx_byte;
    wire       uart_rx_valid;
    wire       rx_valid;
    wire       rx_frame_error;
    wire       tx_ready;
    reg  [7:0] out_byte;
    reg        out_valid;
    wire [7:0] tx_byte  = out_byte;
    wire       tx_valid = out_valid;

    // P2.1 raw-mode mux around the shared byte UART.  Console RX decode is
    // gated off in raw mode while raw_rx_* always exposes the received bytes;
    // console TX byte handshakes still complete (bytes discarded) so its line
    // engine stays live, and raw_tx_* drives the shared UART instead.
    wire [7:0] uart_tx_byte  = raw_mode_i ? raw_tx_byte_i : tx_byte;
    wire       uart_tx_valid = raw_mode_i ? raw_tx_valid_i : tx_valid;
    assign rx_valid       = uart_rx_valid & ~raw_mode_i & ~console_rx_block_i;
    assign raw_rx_byte_o  = rx_byte;
    assign raw_rx_valid_o = uart_rx_valid;
    assign raw_tx_ready_o = tx_ready;
    assign param_busy_o   = param_active | param_done;

    // Vendored alexforencich/verilog-uart (MIT): AXI4-Stream on both sides,
    // 8x oversampling, prescale = clk_hz / (baud * 8).
    uart #(.DATA_WIDTH(8)) u_uart (
        .clk            (clk),
        .rst            (~rst_n),
        .s_axis_tdata   (uart_tx_byte),
        .s_axis_tvalid  (uart_tx_valid),
        .s_axis_tready  (tx_ready),
        .m_axis_tdata   (rx_byte),
        .m_axis_tvalid  (uart_rx_valid),
        .m_axis_tready  (1'b1),
        .rxd            (rxd),
        .txd            (txd),
        .tx_busy        (),
        .rx_busy        (),
        .rx_overrun_error(),
        .rx_frame_error (rx_frame_error),
        .prescale       (PRESCALE)
    );

    // -----------------------------------------------------------------------
    // Event synchronization and counters
    // -----------------------------------------------------------------------
    reg [2:0] cr_sync, cw_sync, sw_sync;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cr_sync <= 3'b000;
            cw_sync <= 3'b000;
            sw_sync <= 3'b000;
        end else begin
            cr_sync <= {cr_sync[1:0], evt_comreset_tgl};
            cw_sync <= {cw_sync[1:0], evt_comwake_tgl};
            sw_sync <= {sw_sync[1:0], evt_seq_tgl};
        end
    end

    wire cr_evt = cr_sync[1] ^ cr_sync[2];
    wire cw_evt = cw_sync[1] ^ cw_sync[2];
    wire sw_evt = sw_sync[1] ^ sw_sync[2];

    reg [1:0] done_sync, err_sync;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            done_sync <= 2'b00;
            err_sync  <= 2'b00;
        end else begin
            done_sync <= {done_sync[0], rate_done};
            err_sync  <= {err_sync[0], rate_error};
        end
    end

    wire done_evt = done_sync[0] & ~done_sync[1];
    wire err_evt  = err_sync[0]  & ~err_sync[1];

    reg [7:0]  cnt_cr, cnt_cw, cnt_sw, cnt_err;
    reg [15:0] cnt_rx;
    reg        clear_pulse;

    function [7:0] sat_inc8(input [7:0] v);
        sat_inc8 = (v == 8'hff) ? v : v + 1'b1;
    endfunction

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt_cr  <= 8'd0;
            cnt_cw  <= 8'd0;
            cnt_sw  <= 8'd0;
            cnt_err <= 8'd0;
            cnt_rx  <= 16'd0;
        end else if (clear_pulse) begin
            cnt_cr  <= 8'd0;
            cnt_cw  <= 8'd0;
            cnt_sw  <= 8'd0;
            cnt_err <= 8'd0;
            cnt_rx  <= 16'd0;
        end else begin
            if (cr_evt)   cnt_cr  <= sat_inc8(cnt_cr);
            if (cw_evt)   cnt_cw  <= sat_inc8(cnt_cw);
            if (sw_evt)   cnt_sw  <= sat_inc8(cnt_sw);
            if (err_evt)  cnt_err <= sat_inc8(cnt_err);
            if (rx_valid && (cnt_rx != 16'hffff)) cnt_rx <= cnt_rx + 1'b1;
        end
    end

    // -----------------------------------------------------------------------
    // SYS_TWI line activity (any edges at all means another master is alive)
    // -----------------------------------------------------------------------
    reg [1:0] scl_sync, sda_sync;
    reg [7:0] scl_edges, sda_edges;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            scl_sync  <= 2'b00;
            sda_sync  <= 2'b00;
            scl_edges <= 8'd0;
            sda_edges <= 8'd0;
        end else begin
            scl_sync <= {scl_sync[0], scl_level};
            sda_sync <= {sda_sync[0], sda_level};
            if (scl_sync[1] ^ scl_sync[0]) scl_edges <= sat_inc8(scl_edges);
            if (sda_sync[1] ^ sda_sync[0]) sda_edges <= sat_inc8(sda_edges);
        end
    end

    // -----------------------------------------------------------------------
    // Uptime and periodic tick
    // -----------------------------------------------------------------------
    reg [31:0] sec_cnt;
    reg [31:0] sub_cnt;
    reg [31:0] uptime;
    reg        one_sec;
    reg        verbose;
    reg [31:0] period_cnt;
    reg        period_tick;

    wire [31:0] period_limit = verbose ? (CLK_HZ / 10) : CLK_HZ;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sec_cnt    <= 32'd0;
            sub_cnt    <= 32'd0;
            uptime     <= 32'd0;
            one_sec    <= 1'b0;
            period_cnt <= 32'd0;
            period_tick<= 1'b0;
        end else begin
            one_sec    <= 1'b0;
            period_tick<= 1'b0;

            if (sub_cnt == CLK_HZ - 1) begin
                sub_cnt <= 32'd0;
                one_sec <= 1'b1;
                uptime  <= uptime + 1'b1;
            end else begin
                sub_cnt <= sub_cnt + 1'b1;
            end

            if (period_cnt >= period_limit - 1) begin
                period_cnt  <= 32'd0;
                period_tick <= 1'b1;
            end else begin
                period_cnt <= period_cnt + 1'b1;
            end
        end
    end

    // -----------------------------------------------------------------------
    // Command decoding
    // -----------------------------------------------------------------------
    localparam [4:0] L_BOOT     = 5'd0,
                     L_HELP     = 5'd1,
                     L_STATUS   = 5'd2,
                     L_DUMP     = 5'd3,
                     L_EVT_CR   = 5'd4,
                     L_EVT_CW   = 5'd5,
                     L_EVT_SEQ  = 5'd6,
                     L_EVT_DONE = 5'd7,
                     L_EVT_ERR  = 5'd8,
                     L_VERB_ON  = 5'd9,
                     L_VERB_OFF = 5'd10,
                     L_CLEARED  = 5'd11,
                     L_UNKNOWN  = 5'd12,
                     L_DRPF     = 5'd13,
                     L_FIS      = 5'd14,
                     L_IDENT    = 5'd15,
                     L_RXPRIM   = 5'd16,
                     L_CAPSTAT  = 5'd17;

    reg        boot_pending;
    reg        cmd_pending;
    reg [4:0]  cmd_line;
    reg        evt_pending;
    reg [4:0]  evt_line;
    reg        period_pending;
    reg        line_ack;
    reg        q_pending;
    reg        trace_pending;
    reg        param_active;
    reg        param_done;
    reg        param_ready;
    reg [3:0]  param_nib;
    reg [63:0] param_shift;
    reg [31:0] param_token;
    reg [3:0]  param_settle;
    localparam [2:0] PARAM_K = 3'd0,
                     PARAM_U = 3'd1,
                     PARAM_N = 3'd2,
                     PARAM_START = 3'd3,
                     PARAM_FLUSH = 3'd4;
    reg [2:0]  param_kind;
    reg        st2c_line;
    reg [11:0] st2c_marker;
    reg [31:0] st2c_value;
    reg [3:0]  st2c_sel;
    reg        st2c_live;
    reg [7:0]  st2c_seq;
    reg [3:0]  st2c_settle;
    reg [7:0]  p_st2c_seq;
    reg        p_st2c_line;
    reg [11:0] p_st2c_marker;
    reg [31:0] p_st2c_value;
    reg [3:0]  p_st2c_sel;
    reg        trace_line_q;
    reg [31:0] trace_meta_q;
    reg [31:0] trace_raw_q;
    reg [63:0] trace_seq_q;

    // One event line at a time is not enough: a rate-controller retry loop
    // can produce COMRESET events every millisecond, which would starve the
    // status line and swallow commands. Cap event lines at 4/s; the counters
    // stay exact.
    localparam integer EVT_HOLD = CLK_HZ / 4;
    reg [31:0] evt_hold;
    wire       evt_any = cr_evt | cw_evt | sw_evt | done_evt | err_evt;
    wire [3:0] hex_nib = (rx_byte >= 8'h30 && rx_byte <= 8'h39) ?
                         (rx_byte[3:0]) :
                         (rx_byte >= 8'h41 && rx_byte <= 8'h46) ?
                         (rx_byte[3:0] + 4'd9) : 4'hf;
    wire [63:0] param_next = {param_shift[59:0], hex_nib};

    // -----------------------------------------------------------------------
    // Optional witness snapshot page readout controlled by SNAP_PAGE_EN.
    // -----------------------------------------------------------------------
    generate
    if (SNAP_PAGE_EN) begin : g_page_en

        always @(posedge clk or negedge rst_n) begin
            if (!rst_n) begin
                boot_pending   <= 1'b1;
                cmd_pending    <= 1'b0;
                cmd_line       <= L_STATUS;
                evt_pending    <= 1'b0;
                evt_line       <= L_STATUS;
                period_pending <= 1'b0;
                q_pending      <= 1'b0;
                trace_pending  <= 1'b0;
                verbose        <= 1'b0;
                clear_pulse    <= 1'b0;
                twi_channel_force_en  <= 1'b0;
                twi_channel_force     <= 3'd0;
                eidle_peek_addr       <= 24'h90_09a4;
                eidle_peek_sel        <= 3'd0;
                dbg_wr_start          <= 1'b0;
                dbg_wr_data           <= 32'h0;
                dbg_wr_full           <= 1'b0;
                t2a_trig_low          <= 1'b0;
                t2a_trig_comb         <= 1'b0;
                t2a_trig_read         <= 1'b0;
                peek_trig             <= 1'b0;
                fis_send_req          <= 1'b0;
                fis_read_req          <= 1'b0;
                fis_read4_req         <= 1'b0;
                fis_read_ext_req      <= 1'b0;
                fis_read_lba          <= 48'd0;
                fis_read_count        <= 16'd0;
                fis_read_param_tgl    <= 1'b0;
                fis_dump_page         <= 8'd0;
                fis_dump_sel          <= 1'b0;
                cap_dump_mode         <= 1'b0;
                cap_req               <= 1'b0;
                snap_page             <= 2'b0;
                param_active          <= 1'b0;
                param_done            <= 1'b0;
                param_ready           <= 1'b0;
                param_nib             <= 4'd0;
                param_shift           <= 64'd0;
                param_settle          <= 4'd0;
                param_kind            <= PARAM_K;
                param_token           <= 32'd0;
                st2c_line             <= 1'b0;
                st2c_seq              <= 8'd0;
                st2c_settle           <= 4'd0;
                st2c_marker           <= 12'd0;
                st2c_value            <= 32'd0;
                st2c_sel              <= 4'd0;
                st2c_live             <= 1'b0;
                wr_buf_begin          <= 1'b0;
                wr_buf_we             <= 1'b0;
                wr_buf_waddr          <= 16'd0;
                wr_buf_wdata          <= 32'd0;
                wr_buf_raddr          <= 16'd0;
                wr_buf_arm            <= 1'b0;
                wr_buf_start          <= 1'b0;
                wr_buf_flush          <= 1'b0;
                sata_rst_req          <= 1'b0;
                tx_test_mode          <= 2'd0;
                oob_disable           <= 1'b0;
                fis_dma_mode          <= 1'b0;
                tx_vld_shot           <= 1'b0;
                tx_vld_hold           <= 1'b0;
                cm_life_div           <= 2'd0;
                evt_hold              <= 32'd0;
            end else begin
                clear_pulse  <= 1'b0;
                dbg_wr_start <= 1'b0;
                sata_rst_req <= 1'b0;
                t2a_trig_low  <= 1'b0;
                t2a_trig_comb <= 1'b0;
                t2a_trig_read <= 1'b0;
                peek_trig     <= 1'b0;
                fis_send_req  <= 1'b0;
                fis_read_req  <= 1'b0;
                fis_read4_req <= 1'b0;
                fis_read_ext_req <= 1'b0;
                fis_read_param_tgl <= 1'b0;
                wr_buf_begin <= 1'b0;
                wr_buf_we    <= 1'b0;
                wr_buf_arm   <= 1'b0;
                wr_buf_start <= 1'b0;
                wr_buf_flush <= 1'b0;

                if (evt_hold != 32'd0)
                    evt_hold <= evt_hold - 1'b1;

                if (line_ack) begin
                    case (src_q)
                        2'd0: boot_pending   <= 1'b0;
                        2'd1: cmd_pending    <= 1'b0;
                        2'd2: evt_pending    <= 1'b0;
                        default: period_pending <= 1'b0;
                    endcase
                    if (st2c_line && src_q == 2'd1 &&
                        st2c_seq == p_st2c_seq)
                        st2c_line <= 1'b0;
                    if (q_pending && src_q == 2'd1) begin
                        q_pending     <= 1'b0;
                        trace_pending <= 1'b0;
                        cmd_line      <= L_FIS;
                        cmd_pending   <= 1'b1;
                    end
                    trace_pending <= 1'b0;
                end else begin
                    if (param_settle != 4'd0) begin
                        param_settle <= param_settle - 1'b1;
                        if (param_settle == 4'd1)
                            fis_read_param_tgl <= 1'b1;
                    end
                    if (st2c_settle != 4'd0)
                        st2c_settle <= st2c_settle - 1'b1;

                    if (rx_valid) begin
                        if (param_done) begin
                            if (rx_byte == 8'h0d || rx_byte == 8'h0a) begin
                                if (param_ready) begin
                                    if (param_kind == PARAM_U) begin
                                        wr_buf_we    <= 1'b1;
                                        st2c_line    <= 1'b1;
                                        st2c_seq     <= st2c_seq + 1'b1;
                                        st2c_live    <= 1'b0;
                                        st2c_marker  <= 12'h580 | {5'd0, wr_buf_waddr[6:0]};
                                        st2c_value   <= wr_buf_wdata;
                                        st2c_sel     <= {1'b0, 1'b0,
                                                         (|wr_buf_waddr[15:7]) |
                                                         wr_status[11] |
                                                         wr_status[12] |
                                                         wr_status[14] |
                                                         wr_status[15],
                                                         ~((|wr_buf_waddr[15:7]) |
                                                           wr_status[11] |
                                                           wr_status[12] |
                                                           wr_status[14] |
                                                           wr_status[15])};
                                        cmd_line     <= L_STATUS;
                                        cmd_pending  <= 1'b1;
                                    end else if (param_kind == PARAM_N) begin
                                        st2c_line    <= 1'b1;
                                        st2c_seq     <= st2c_seq + 1'b1;
                                        st2c_live    <= 1'b0;
                                        st2c_marker  <= 12'h500 | {5'd0, wr_buf_raddr[6:0]};
                                        st2c_value   <= wr_data;
                                        st2c_sel     <= {1'b0, 1'b0,
                                                         wr_status[11] | ~wr_raddr_ok,
                                                         ~(wr_status[11] | ~wr_raddr_ok)};
                                        cmd_line     <= L_STATUS;
                                        cmd_pending  <= 1'b1;
                                    end else if (param_kind == PARAM_START) begin
                                        st2c_line    <= 1'b1;
                                        st2c_seq     <= st2c_seq + 1'b1;
                                        st2c_marker  <= 12'h630;
                                        st2c_live    <= 1'b0;
                                        st2c_value   <= wr_status;
                                        st2c_sel     <= ((param_token == wr_token) &&
                                                         wr_status[14] && wr_status[13] &&
                                                         !wr_status[12] && !wr_status[11]) ?
                                                        {wr_status[13], wr_status[12],
                                                         wr_status[11], 1'b1} : 4'b0010;
                                        if ((param_token == wr_token) &&
                                            wr_status[14] && wr_status[13] &&
                                            !wr_status[12] && !wr_status[11])
                                            wr_buf_start <= 1'b1;
                                        cmd_line     <= L_STATUS;
                                        cmd_pending  <= 1'b1;
                                        st2c_settle  <= 4'd8;
                                    end else if (param_kind == PARAM_FLUSH) begin
                                        st2c_line    <= 1'b1;
                                        st2c_seq     <= st2c_seq + 1'b1;
                                        st2c_marker  <= 12'h640;
                                        st2c_live    <= 1'b0;
                                        st2c_value   <= wr_status;
                                        st2c_sel     <= ((param_token == wr_token) &&
                                                         !wr_status[12] && !wr_status[11]) ?
                                                        {wr_status[13], wr_status[12],
                                                         wr_status[11], 1'b1} : 4'b0010;
                                        if ((param_token == wr_token) &&
                                            !wr_status[12] && !wr_status[11])
                                            wr_buf_flush <= 1'b1;
                                        cmd_line     <= L_STATUS;
                                        cmd_pending  <= 1'b1;
                                        st2c_settle  <= 4'd8;
                                    end else begin
                                        fis_dump_page <= 8'd0;
                                        fis_dump_sel  <= 1'b1;
                                        param_settle  <= 4'd8;
                                    end
                                end
                                param_done   <= 1'b0;
                                param_active <= 1'b0;
                                param_ready  <= 1'b0;
                            end
                        end else if (param_active) begin
                            if (rx_byte == 8'h0d || rx_byte == 8'h0a) begin
                                param_active <= 1'b0;
                                param_done   <= 1'b0;
                                param_ready  <= 1'b0;
                            end else begin
                                if (rx_byte >= 8'h30 && rx_byte <= 8'h39)
                                    ;
                                else if (rx_byte < 8'h41 || rx_byte > 8'h46)
                                    param_done <= 1'b1;
                                if (!param_done && ((rx_byte >= 8'h30 && rx_byte <= 8'h39) ||
                                                    (rx_byte >= 8'h41 && rx_byte <= 8'h46))) begin
                                    param_shift <= param_next;
                                    if ((param_kind == PARAM_U && param_nib == 4'd11) ||
                                        (param_kind == PARAM_N && param_nib == 4'd3) ||
                                        (param_kind == PARAM_K && param_nib == 4'd15) ||
                                        ((param_kind == PARAM_START ||
                                          param_kind == PARAM_FLUSH) &&
                                         param_nib == 4'd7)) begin
                                        if (param_kind == PARAM_U) begin
                                            wr_buf_waddr <= param_next[47:32];
                                            wr_buf_wdata <= param_next[31:0];
                                        end else if (param_kind == PARAM_N) begin
                                            wr_buf_raddr <= param_next[15:0];
                                        end else if (param_kind == PARAM_K) begin
                                            fis_read_lba   <= param_next[63:16];
                                            fis_read_count <= param_next[15:0];
                                        end else begin
                                            param_token <= param_next[31:0];
                                        end
                                        param_active   <= 1'b0;
                                        param_done     <= 1'b1;
                                        param_ready    <= 1'b1;
                                    end else begin
                                        param_nib <= param_nib + 1'b1;
                                    end
                                end
                            end
                        end else case (rx_byte)
                            8'h3f: begin cmd_line <= L_HELP;   cmd_pending <= 1'b1; end // ?
                            8'h72: begin                                            // r
                                sata_rst_req <= 1'b1;
                                cmd_line     <= L_STATUS;
                                cmd_pending  <= 1'b1;
                            end
                            8'h78: begin                                            // x
                                oob_disable <= ~oob_disable;
                                cmd_line    <= L_STATUS;
                                cmd_pending <= 1'b1;
                            end
                            8'h6b: begin                                            // k
                                if (!SFP1_MODE) begin
                                    fis_dma_mode <= ~fis_dma_mode;
                                    cmd_line     <= L_STATUS;
                                    cmd_pending  <= 1'b1;
                                end else begin
                                    cmd_line    <= L_UNKNOWN;
                                    cmd_pending <= 1'b1;
                                end
                            end
                            8'h74: begin                                            // t
                                tx_test_mode <= (tx_test_mode == 2'd3) ? 2'd0
                                                                         : tx_test_mode + 1'b1;
                                cmd_line     <= L_STATUS;
                                cmd_pending  <= 1'b1;
                            end
                            8'h73, 8'h53: begin cmd_line <= L_STATUS; cmd_pending <= 1'b1; end // s
                            8'h64, 8'h44: begin cmd_line <= L_DUMP;   cmd_pending <= 1'b1; end // d
                            8'h76, 8'h56: begin                                             // v
                                verbose     <= ~verbose;
                                cmd_line    <= verbose ? L_VERB_OFF : L_VERB_ON;
                                cmd_pending <= 1'b1;
                            end
                            8'h7a: begin                                            // z
                                // Witness snapshot page cycle 0->1->2->0
                                // (read-only display select; SNAP_PAGE_EN only).
                                // Disabled: identical unknown-key behavior.
                                if (SNAP_PAGE_EN) begin
                                    snap_page   <= (snap_page == 2'd2)
                                                   ? 2'd0
                                                   : snap_page + 2'd1;
                                    cmd_line    <= L_STATUS;
                                    cmd_pending <= 1'b1;
                                end else begin
                                    cmd_line    <= L_UNKNOWN;
                                    cmd_pending <= 1'b1;
                                end
                            end
                            8'h63, 8'h43: begin                                             // c
                                clear_pulse <= 1'b1;
                                cmd_line    <= L_CLEARED;
                                cmd_pending <= 1'b1;
                            end
                            8'h6d: begin                                            // m
                                twi_channel_force_en <= 1'b1;
                                twi_channel_force    <= twi_channel_force + 1'b1;
                                cmd_line <= L_STATUS;
                                cmd_pending <= 1'b1;
                            end
                            8'h4d: begin                                            // M
                                twi_channel_force_en <= 1'b0;
                                cmd_line <= L_STATUS;
                                cmd_pending <= 1'b1;
                            end
                            8'h66: begin
                                cmd_line    <= L_DRPF;
                                cmd_pending <= 1'b1;
                            end
                            8'h6c: begin
                                cm_life_div <= cm_life_div + 1'b1;
                                cmd_line    <= L_DRPF;
                                cmd_pending <= 1'b1;
                            end
                            8'h4c: begin
                                cm_life_div <= 2'd0;
                                if (SNAP_PAGE_EN)
                                    snap_page <= 2'd0;
                                cmd_line    <= L_DRPF;
                                cmd_pending <= 1'b1;
                            end
                            8'h68: begin
                                tx_vld_shot <= ~tx_vld_shot;
                                cmd_line    <= L_STATUS;
                                cmd_pending <= 1'b1;
                            end
                            8'h48: begin
                                tx_vld_hold <= ~tx_vld_hold;
                                cmd_line    <= L_STATUS;
                                cmd_pending <= 1'b1;
                            end
                            8'h61: begin                                            // a: +4
                                eidle_peek_addr <= {eidle_peek_addr[23:8],
                                                    eidle_peek_addr[7:0] + 8'h04};
                                eidle_peek_sel  <= eidle_peek_sel + 1'b1;
                                cmd_line    <= L_STATUS;
                                cmd_pending <= 1'b1;
                            end
                            8'h77: begin                                            // w: write 1
                                dbg_wr_data  <= 32'h0000_0001;
                                dbg_wr_full  <= 1'b0;
                                dbg_wr_start <= 1'b1;
                                cmd_line    <= L_STATUS;
                                cmd_pending <= 1'b1;
                            end
                            8'h57: begin                                            // W: write 7 / FC
                                dbg_wr_data  <= SFP1_MODE ? 32'hFFFF_FFFC : 32'h0000_0007;
                                dbg_wr_full  <= SFP1_MODE;
                                dbg_wr_start <= 1'b1;
                                cmd_line    <= L_STATUS;
                                cmd_pending <= 1'b1;
                            end
                            8'h62: begin                                            // b: next page
                                eidle_peek_addr <= {eidle_peek_addr[23:16],
                                                    eidle_peek_addr[15:8] + 8'h01,
                                                    8'h00};
                                cmd_line    <= L_STATUS;
                                cmd_pending <= 1'b1;
                            end
                            8'h79: begin                                            // y: T2a low-only
                                t2a_trig_low <= 1'b1;
                                cmd_line    <= L_STATUS;
                                cmd_pending <= 1'b1;
                            end
                            8'h59: begin                                            // Y: T2a combined
                                t2a_trig_comb <= 1'b1;
                                cmd_line    <= L_STATUS;
                                cmd_pending <= 1'b1;
                            end
                            8'h75: begin                                            // u: T2a read-only
                                t2a_trig_read <= 1'b1;
                                cmd_line    <= L_STATUS;
                                cmd_pending <= 1'b1;
                            end
                            8'h45: begin                                            // E: peek 8088[sel]
                                peek_trig   <= 1'b1;
                                cmd_line    <= L_STATUS;
                                cmd_pending <= 1'b1;
                            end
                            8'h70: begin                                            // p: IDENTIFY
                                fis_dump_page <= 8'd0;
                                fis_dump_sel  <= 1'b0;
                                if (!SFP1_MODE) begin
                                    fis_send_req <= 1'b1;
                                    cmd_line     <= L_FIS;
                                end else begin
                                    cmd_line     <= L_UNKNOWN;
                                end
                                cmd_pending <= 1'b1;
                            end
                            8'h52: begin                                            // R: READ LBA0
                                fis_dump_page <= 8'd0;
                                fis_dump_sel  <= 1'b0;
                                if (!SFP1_MODE) begin
                                    fis_read_req <= 1'b1;
                                    cmd_line     <= L_FIS;
                                end else begin
                                    cmd_line     <= L_UNKNOWN;
                                end
                                cmd_pending <= 1'b1;
                            end
                            8'h51: begin                                            // Q: READ4 LBA0
                                fis_dump_page <= 8'd0;
                                fis_dump_sel  <= 1'b0;
                                if (!SFP1_MODE) begin
                                    fis_read4_req <= 1'b1;
                                    cmd_line      <= L_FIS;
                                end else begin
                                    cmd_line     <= L_UNKNOWN;
                                end
                                cmd_pending <= 1'b1;
                            end
                            8'h41: begin                                            // A: READ EXT LBA0
                                fis_dump_page <= 8'd0;
                                fis_dump_sel  <= 1'b0;
                                if (!SFP1_MODE) begin
                                    fis_read_ext_req <= 1'b1;
                                    cmd_line         <= L_FIS;
                                end else begin
                                    cmd_line <= L_UNKNOWN;
                                end
                                cmd_pending <= 1'b1;
                            end
                            8'h69: begin                                            // i: IDENTIFY info
                                if (!SFP1_MODE) begin
                                    cmd_line <= L_IDENT;
                                end else begin
                                    cmd_line <= L_UNKNOWN;
                                end
                                cmd_pending <= 1'b1;
                            end
                            8'h6a: begin                                            // j: ordered post-R_OK trace
                                if (!SFP1_MODE) begin
                                    trace_pending <= 1'b1;
                                    cmd_line      <= L_FIS;
                                end else begin
                                    cmd_line <= L_UNKNOWN;
                                end
                                cmd_pending <= 1'b1;
                            end
                            8'h6e: begin                                            // n: device->host RX primitive counters
                                if (!SFP1_MODE) begin
                                    cmd_line    <= L_RXPRIM;
                                end else begin
                                    cmd_line    <= L_UNKNOWN;
                                end
                                cmd_pending <= 1'b1;
                            end
                            8'h67: begin                                            // g: capture status
                                if (!SFP1_MODE) begin
                                    cmd_line    <= L_CAPSTAT;
                                end else begin
                                    cmd_line    <= L_UNKNOWN;
                                end
                                cmd_pending <= 1'b1;
                            end
                            8'h6f: begin                                            // o: capture dump mode toggle
                                if (!SFP1_MODE) begin
                                    cap_dump_mode <= ~cap_dump_mode;
                                    if (~cap_dump_mode) begin
                                        // turning ON: rewind to page 0 and force
                                        // a re-read; the reset-time page-0 read
                                        // happened before the capture window
                                        fis_dump_page <= 8'd0;
                                        fis_dump_sel  <= 1'b1;
                                        cap_req       <= ~cap_req;
                                    end else begin
                                        // turning OFF: no capture page state may
                                        // leak into the IDENTIFY/FIS walk
                                        fis_dump_page <= 8'd0;
                                        fis_dump_sel  <= 1'b0;
                                    end
                                    cmd_line      <= L_CAPSTAT;
                                end else begin
                                    cmd_line    <= L_UNKNOWN;
                                end
                                cmd_pending <= 1'b1;
                            end
                            8'h71: begin                                            // q: FIS status
                                if (!SFP1_MODE) begin
                                    if (cmd_pending) begin
                                        q_pending <= 1'b1;
                                    end else begin
                                        cmd_line    <= L_FIS;
                                        cmd_pending <= 1'b1;
                                    end
                                end else begin
                                    cmd_line    <= L_UNKNOWN;
                                    cmd_pending <= 1'b1;
                                end
                            end
                            8'h20, 8'h0d, 8'h0a: ;
                            8'h4b: begin                                            // K: generic READ EXT
                                if (!SFP1_MODE) begin
                                    param_active <= 1'b1;
                                    param_done   <= 1'b0;
                                    param_nib    <= 4'd0;
                                    param_shift  <= 64'd0;
                                    param_kind   <= PARAM_K;
                                end else begin
                                    cmd_line    <= L_UNKNOWN;
                                    cmd_pending <= 1'b1;
                                end
                            end
                            8'h4a: begin                                            // J: next dump page
                                if (!SFP1_MODE) begin
                                    if (cap_dump_mode) begin
                                        cap_req <= ~cap_req;
                                        // a p/R/etc. may have cleared the dump
                                        // view while capture mode stayed on
                                        if (!fis_dump_sel)
                                            fis_dump_sel <= 1'b1;
                                        if (fis_dump_page < 8'd255) begin
                                            fis_dump_page <= fis_dump_page + 1'b1;
                                        end
                                    end else if (!fis_dump_sel) begin
                                        fis_dump_sel  <= 1'b1;
                                        fis_dump_page <= 8'd0;
                                    end else if (fis_dump_page < 8'd170) begin
                                        fis_dump_page <= fis_dump_page + 1'b1;
                                    end
                                end
                            end
                            8'h55: begin                                            // U: upload dword
                                if (!SFP1_MODE) begin
                                    param_active <= 1'b1;
                                    param_done   <= 1'b0;
                                    param_ready  <= 1'b0;
                                    param_nib    <= 4'd0;
                                    param_shift  <= 64'd0;
                                    param_kind   <= PARAM_U;
                                end else begin
                                    cmd_line    <= L_UNKNOWN;
                                    cmd_pending <= 1'b1;
                                end
                            end
                            8'h4e: begin                                            // N: read dword
                                if (!SFP1_MODE) begin
                                    param_active <= 1'b1;
                                    param_done   <= 1'b0;
                                    param_ready  <= 1'b0;
                                    param_nib    <= 4'd0;
                                    param_shift  <= 64'd0;
                                    param_kind   <= PARAM_N;
                                end else begin
                                    cmd_line    <= L_UNKNOWN;
                                    cmd_pending <= 1'b1;
                                end
                            end
                            8'h42: begin                                            // B: begin upload
                                if (!SFP1_MODE) begin
                                    wr_buf_begin <= 1'b1;
                                    st2c_line    <= 1'b1;
                                        st2c_seq     <= st2c_seq + 1'b1;
                                    st2c_live    <= 1'b1;
                                    st2c_marker  <= 12'h600;
                                    st2c_value   <= wr_status;
                                    st2c_sel     <= {wr_status[13], wr_status[12],
                                                     wr_status[11], wr_status[14]};
                                    cmd_line     <= L_STATUS;
                                    st2c_settle  <= 4'd8;
                                end else begin
                                    cmd_line    <= L_UNKNOWN;
                                    cmd_pending <= 1'b1;
                                end
                            end
                            8'h47: begin                                            // G: arm
                                if (!SFP1_MODE) begin
                                    wr_buf_arm   <= 1'b1;
                                    st2c_line    <= 1'b1;
                                        st2c_seq     <= st2c_seq + 1'b1;
                                    st2c_live    <= 1'b1;
                                    st2c_marker  <= 12'h610;
                                    st2c_value   <= wr_status;
                                    st2c_sel     <= {wr_status[13], wr_status[12],
                                                     wr_status[11], wr_status[14]};
                                    cmd_line     <= L_STATUS;
                                    st2c_settle  <= 4'd8;
                                end else begin
                                    cmd_line    <= L_UNKNOWN;
                                    cmd_pending <= 1'b1;
                                end
                            end
                            8'h23: begin                                            // #: armed write start (token)
                                if (!SFP1_MODE) begin
                                    param_active <= 1'b1;
                                    param_done   <= 1'b0;
                                    param_ready  <= 1'b0;
                                    param_nib    <= 4'd0;
                                    param_shift  <= 64'd0;
                                    param_kind   <= PARAM_START;
                                end else begin
                                    cmd_line    <= L_UNKNOWN;
                                    cmd_pending <= 1'b1;
                                end
                            end
                            8'h25: begin                                            // %: FLUSH CACHE (token)
                                if (!SFP1_MODE) begin
                                    param_active <= 1'b1;
                                    param_done   <= 1'b0;
                                    param_ready  <= 1'b0;
                                    param_nib    <= 4'd0;
                                    param_shift  <= 64'd0;
                                    param_kind   <= PARAM_FLUSH;
                                end else begin
                                    cmd_line    <= L_UNKNOWN;
                                    cmd_pending <= 1'b1;
                                end
                            end
                            8'h54: begin                                            // T: write-engine status
                                if (!SFP1_MODE) begin
                                    st2c_line    <= 1'b1;
                                    st2c_seq     <= st2c_seq + 1'b1;
                                    st2c_marker  <= 12'h650;
                                    st2c_live    <= 1'b0;
                                    st2c_value   <= {20'd0, wr_engine_status[11:4],
                                                     wr_engine_status[3:0]};
                                    st2c_sel     <= wr_engine_status[3:0];
                                    cmd_line     <= L_STATUS;
                                    cmd_pending  <= 1'b1;
                                end else begin
                                    cmd_line    <= L_UNKNOWN;
                                    cmd_pending <= 1'b1;
                                end
                            end
                            8'h4f: begin                                            // O: upload status
                                if (!SFP1_MODE) begin
                                    st2c_line    <= 1'b1;
                                        st2c_seq     <= st2c_seq + 1'b1;
                                    st2c_live    <= 1'b1;
                                    st2c_marker  <= 12'h620;
                                    st2c_value   <= wr_status;
                                    st2c_sel     <= {wr_status[13], wr_status[12],
                                                     wr_status[11], wr_status[14]};
                                    cmd_line     <= L_STATUS;
                                    cmd_pending  <= 1'b1;
                                end else begin
                                    cmd_line    <= L_UNKNOWN;
                                    cmd_pending <= 1'b1;
                                end
                            end
                            default: begin cmd_line <= L_UNKNOWN; cmd_pending <= 1'b1; end
                        endcase
                        end

                    if (period_tick) begin
                        period_pending <= 1'b1;
                    end

                    if (evt_hold == 32'd0 && evt_any) begin
                        if (cr_evt)        evt_line <= L_EVT_CR;
                        else if (cw_evt)   evt_line <= L_EVT_CW;
                        else if (sw_evt)   evt_line <= L_EVT_SEQ;
                        else if (done_evt) evt_line <= L_EVT_DONE;
                        else               evt_line <= L_EVT_ERR;
                        evt_pending <= 1'b1;
                        evt_hold    <= EVT_HOLD;
                    end
                    if (st2c_settle == 4'd1)
                        cmd_pending <= 1'b1;
                end
            end
        end
    end else begin : g_page_dis

        always @(posedge clk or negedge rst_n) begin
            if (!rst_n) begin
                boot_pending   <= 1'b1;
                cmd_pending    <= 1'b0;
                cmd_line       <= L_STATUS;
                evt_pending    <= 1'b0;
                evt_line       <= L_STATUS;
                period_pending <= 1'b0;
                q_pending      <= 1'b0;
                trace_pending  <= 1'b0;
                verbose        <= 1'b0;
                clear_pulse    <= 1'b0;
                twi_channel_force_en  <= 1'b0;
                twi_channel_force     <= 3'd0;
                eidle_peek_addr       <= 24'h90_09a4;
                eidle_peek_sel        <= 3'd0;
                dbg_wr_start          <= 1'b0;
                dbg_wr_data           <= 32'h0;
                dbg_wr_full           <= 1'b0;
                t2a_trig_low          <= 1'b0;
                t2a_trig_comb         <= 1'b0;
                t2a_trig_read         <= 1'b0;
                peek_trig             <= 1'b0;
                fis_send_req          <= 1'b0;
                fis_read_req          <= 1'b0;
                fis_read4_req         <= 1'b0;
                fis_read_ext_req      <= 1'b0;
                fis_read_lba          <= 48'd0;
                fis_read_count        <= 16'd0;
                fis_read_param_tgl    <= 1'b0;
                fis_dump_page         <= 8'd0;
                fis_dump_sel          <= 1'b0;
                cap_dump_mode         <= 1'b0;
                cap_req               <= 1'b0;
                param_active          <= 1'b0;
                param_done            <= 1'b0;
                param_ready           <= 1'b0;
                param_nib             <= 4'd0;
                param_shift           <= 64'd0;
                param_settle          <= 4'd0;
                param_kind            <= PARAM_K;
                param_token           <= 32'd0;
                st2c_line             <= 1'b0;
                st2c_seq              <= 8'd0;
                st2c_settle           <= 4'd0;
                st2c_marker           <= 12'd0;
                st2c_value            <= 32'd0;
                st2c_sel              <= 4'd0;
                st2c_live             <= 1'b0;
                wr_buf_begin          <= 1'b0;
                wr_buf_we             <= 1'b0;
                wr_buf_waddr          <= 16'd0;
                wr_buf_wdata          <= 32'd0;
                wr_buf_raddr          <= 16'd0;
                wr_buf_arm            <= 1'b0;
                wr_buf_start          <= 1'b0;
                wr_buf_flush          <= 1'b0;
                sata_rst_req          <= 1'b0;
                tx_test_mode          <= 2'd0;
                oob_disable           <= 1'b0;
                fis_dma_mode          <= 1'b0;
                tx_vld_shot           <= 1'b0;
                tx_vld_hold           <= 1'b0;
                cm_life_div           <= 2'd0;
                evt_hold              <= 32'd0;
            end else begin
                clear_pulse  <= 1'b0;
                dbg_wr_start <= 1'b0;
                sata_rst_req <= 1'b0;
                t2a_trig_low  <= 1'b0;
                t2a_trig_comb <= 1'b0;
                t2a_trig_read <= 1'b0;
                peek_trig     <= 1'b0;
                fis_send_req  <= 1'b0;
                fis_read_req  <= 1'b0;
                fis_read4_req <= 1'b0;
                fis_read_ext_req <= 1'b0;
                fis_read_param_tgl <= 1'b0;
                wr_buf_begin <= 1'b0;
                wr_buf_we    <= 1'b0;
                wr_buf_arm   <= 1'b0;
                wr_buf_start <= 1'b0;
                wr_buf_flush <= 1'b0;

                if (evt_hold != 32'd0)
                    evt_hold <= evt_hold - 1'b1;

                if (line_ack) begin
                    case (src_q)
                        2'd0: boot_pending   <= 1'b0;
                        2'd1: cmd_pending    <= 1'b0;
                        2'd2: evt_pending    <= 1'b0;
                        default: period_pending <= 1'b0;
                    endcase
                    if (st2c_line && src_q == 2'd1 &&
                        st2c_seq == p_st2c_seq)
                        st2c_line <= 1'b0;
                    if (q_pending && src_q == 2'd1) begin
                        q_pending     <= 1'b0;
                        trace_pending <= 1'b0;
                        cmd_line      <= L_FIS;
                        cmd_pending   <= 1'b1;
                    end
                    trace_pending <= 1'b0;
                end else begin
                    if (param_settle != 4'd0) begin
                        param_settle <= param_settle - 1'b1;
                        if (param_settle == 4'd1)
                            fis_read_param_tgl <= 1'b1;
                    end
                    if (st2c_settle != 4'd0)
                        st2c_settle <= st2c_settle - 1'b1;

                    if (rx_valid) begin
                        if (param_done) begin
                            if (rx_byte == 8'h0d || rx_byte == 8'h0a) begin
                                if (param_ready) begin
                                    if (param_kind == PARAM_U) begin
                                        wr_buf_we    <= 1'b1;
                                        st2c_line    <= 1'b1;
                                        st2c_seq     <= st2c_seq + 1'b1;
                                        st2c_live    <= 1'b0;
                                        st2c_marker  <= 12'h580 | {5'd0, wr_buf_waddr[6:0]};
                                        st2c_value   <= wr_buf_wdata;
                                        st2c_sel     <= {1'b0, 1'b0,
                                                         (|wr_buf_waddr[15:7]) |
                                                         wr_status[11] |
                                                         wr_status[12] |
                                                         wr_status[14] |
                                                         wr_status[15],
                                                         ~((|wr_buf_waddr[15:7]) |
                                                           wr_status[11] |
                                                           wr_status[12] |
                                                           wr_status[14] |
                                                           wr_status[15])};
                                        cmd_line     <= L_STATUS;
                                        cmd_pending  <= 1'b1;
                                    end else if (param_kind == PARAM_N) begin
                                        st2c_line    <= 1'b1;
                                        st2c_seq     <= st2c_seq + 1'b1;
                                        st2c_live    <= 1'b0;
                                        st2c_marker  <= 12'h500 | {5'd0, wr_buf_raddr[6:0]};
                                        st2c_value   <= wr_data;
                                        st2c_sel     <= {1'b0, 1'b0,
                                                         wr_status[11] | ~wr_raddr_ok,
                                                         ~(wr_status[11] | ~wr_raddr_ok)};
                                        cmd_line     <= L_STATUS;
                                        cmd_pending  <= 1'b1;
                                    end else if (param_kind == PARAM_START) begin
                                        st2c_line    <= 1'b1;
                                        st2c_seq     <= st2c_seq + 1'b1;
                                        st2c_marker  <= 12'h630;
                                        st2c_live    <= 1'b0;
                                        st2c_value   <= wr_status;
                                        st2c_sel     <= ((param_token == wr_token) &&
                                                         wr_status[14] && wr_status[13] &&
                                                         !wr_status[12] && !wr_status[11]) ?
                                                        {wr_status[13], wr_status[12],
                                                         wr_status[11], 1'b1} : 4'b0010;
                                        if ((param_token == wr_token) &&
                                            wr_status[14] && wr_status[13] &&
                                            !wr_status[12] && !wr_status[11])
                                            wr_buf_start <= 1'b1;
                                        cmd_line     <= L_STATUS;
                                        cmd_pending  <= 1'b1;
                                        st2c_settle  <= 4'd8;
                                    end else if (param_kind == PARAM_FLUSH) begin
                                        st2c_line    <= 1'b1;
                                        st2c_seq     <= st2c_seq + 1'b1;
                                        st2c_marker  <= 12'h640;
                                        st2c_live    <= 1'b0;
                                        st2c_value   <= wr_status;
                                        st2c_sel     <= ((param_token == wr_token) &&
                                                         !wr_status[12] && !wr_status[11]) ?
                                                        {wr_status[13], wr_status[12],
                                                         wr_status[11], 1'b1} : 4'b0010;
                                        if ((param_token == wr_token) &&
                                            !wr_status[12] && !wr_status[11])
                                            wr_buf_flush <= 1'b1;
                                        cmd_line     <= L_STATUS;
                                        cmd_pending  <= 1'b1;
                                        st2c_settle  <= 4'd8;
                                    end else begin
                                        fis_dump_page <= 8'd0;
                                        fis_dump_sel  <= 1'b1;
                                        param_settle  <= 4'd8;
                                    end
                                end
                                param_done   <= 1'b0;
                                param_active <= 1'b0;
                                param_ready  <= 1'b0;
                            end
                        end else if (param_active) begin
                            if (rx_byte == 8'h0d || rx_byte == 8'h0a) begin
                                param_active <= 1'b0;
                                param_done   <= 1'b0;
                                param_ready  <= 1'b0;
                            end else begin
                                if (rx_byte >= 8'h30 && rx_byte <= 8'h39)
                                    ;
                                else if (rx_byte < 8'h41 || rx_byte > 8'h46)
                                    param_done <= 1'b1;
                                if (!param_done && ((rx_byte >= 8'h30 && rx_byte <= 8'h39) ||
                                                    (rx_byte >= 8'h41 && rx_byte <= 8'h46))) begin
                                    param_shift <= param_next;
                                    if ((param_kind == PARAM_U && param_nib == 4'd11) ||
                                        (param_kind == PARAM_N && param_nib == 4'd3) ||
                                        (param_kind == PARAM_K && param_nib == 4'd15) ||
                                        ((param_kind == PARAM_START ||
                                          param_kind == PARAM_FLUSH) &&
                                         param_nib == 4'd7)) begin
                                        if (param_kind == PARAM_U) begin
                                            wr_buf_waddr <= param_next[47:32];
                                            wr_buf_wdata <= param_next[31:0];
                                        end else if (param_kind == PARAM_N) begin
                                            wr_buf_raddr <= param_next[15:0];
                                        end else if (param_kind == PARAM_K) begin
                                            fis_read_lba   <= param_next[63:16];
                                            fis_read_count <= param_next[15:0];
                                        end else begin
                                            param_token <= param_next[31:0];
                                        end
                                        param_active   <= 1'b0;
                                        param_done     <= 1'b1;
                                        param_ready    <= 1'b1;
                                    end else begin
                                        param_nib <= param_nib + 1'b1;
                                    end
                                end
                            end
                        end else case (rx_byte)
                            8'h3f: begin cmd_line <= L_HELP;   cmd_pending <= 1'b1; end // ?
                            8'h72: begin                                            // r
                                sata_rst_req <= 1'b1;
                                cmd_line     <= L_STATUS;
                                cmd_pending  <= 1'b1;
                            end
                            8'h78: begin                                            // x
                                oob_disable <= ~oob_disable;
                                cmd_line    <= L_STATUS;
                                cmd_pending <= 1'b1;
                            end
                            8'h6b: begin                                            // k
                                if (!SFP1_MODE) begin
                                    fis_dma_mode <= ~fis_dma_mode;
                                    cmd_line     <= L_STATUS;
                                    cmd_pending  <= 1'b1;
                                end else begin
                                    cmd_line    <= L_UNKNOWN;
                                    cmd_pending <= 1'b1;
                                end
                            end
                            8'h74: begin                                            // t
                                tx_test_mode <= (tx_test_mode == 2'd3) ? 2'd0
                                                                         : tx_test_mode + 1'b1;
                                cmd_line     <= L_STATUS;
                                cmd_pending  <= 1'b1;
                            end
                            8'h73, 8'h53: begin cmd_line <= L_STATUS; cmd_pending <= 1'b1; end // s
                            8'h64, 8'h44: begin cmd_line <= L_DUMP;   cmd_pending <= 1'b1; end // d
                            8'h76, 8'h56: begin                                             // v
                                verbose     <= ~verbose;
                                cmd_line    <= verbose ? L_VERB_OFF : L_VERB_ON;
                                cmd_pending <= 1'b1;
                            end
                            8'h63, 8'h43: begin                                             // c
                                clear_pulse <= 1'b1;
                                cmd_line    <= L_CLEARED;
                                cmd_pending <= 1'b1;
                            end
                            8'h6d: begin                                            // m
                                twi_channel_force_en <= 1'b1;
                                twi_channel_force    <= twi_channel_force + 1'b1;
                                cmd_line <= L_STATUS;
                                cmd_pending <= 1'b1;
                            end
                            8'h4d: begin                                            // M
                                twi_channel_force_en <= 1'b0;
                                cmd_line <= L_STATUS;
                                cmd_pending <= 1'b1;
                            end
                            8'h66: begin
                                cmd_line    <= L_DRPF;
                                cmd_pending <= 1'b1;
                            end
                            8'h6c: begin
                                cm_life_div <= cm_life_div + 1'b1;
                                cmd_line    <= L_DRPF;
                                cmd_pending <= 1'b1;
                            end
                            8'h4c: begin
                                cm_life_div <= 2'd0;
                                cmd_line    <= L_DRPF;
                                cmd_pending <= 1'b1;
                            end
                            8'h68: begin
                                tx_vld_shot <= ~tx_vld_shot;
                                cmd_line    <= L_STATUS;
                                cmd_pending <= 1'b1;
                            end
                            8'h48: begin
                                tx_vld_hold <= ~tx_vld_hold;
                                cmd_line    <= L_STATUS;
                                cmd_pending <= 1'b1;
                            end
                            8'h61: begin                                            // a: +4
                                eidle_peek_addr <= {eidle_peek_addr[23:8],
                                                    eidle_peek_addr[7:0] + 8'h04};
                                eidle_peek_sel  <= eidle_peek_sel + 1'b1;
                                cmd_line    <= L_STATUS;
                                cmd_pending <= 1'b1;
                            end
                            8'h77: begin                                            // w: write 1
                                dbg_wr_data  <= 32'h0000_0001;
                                dbg_wr_full  <= 1'b0;
                                dbg_wr_start <= 1'b1;
                                cmd_line    <= L_STATUS;
                                cmd_pending <= 1'b1;
                            end
                            8'h57: begin                                            // W: write 7 / FC
                                dbg_wr_data  <= SFP1_MODE ? 32'hFFFF_FFFC : 32'h0000_0007;
                                dbg_wr_full  <= SFP1_MODE;
                                dbg_wr_start <= 1'b1;
                                cmd_line    <= L_STATUS;
                                cmd_pending <= 1'b1;
                            end
                            8'h62: begin                                            // b: next page
                                eidle_peek_addr <= {eidle_peek_addr[23:16],
                                                    eidle_peek_addr[15:8] + 8'h01,
                                                    8'h00};
                                cmd_line    <= L_STATUS;
                                cmd_pending <= 1'b1;
                            end
                            8'h79: begin                                            // y: T2a low-only
                                t2a_trig_low <= 1'b1;
                                cmd_line    <= L_STATUS;
                                cmd_pending <= 1'b1;
                            end
                            8'h59: begin                                            // Y: T2a combined
                                t2a_trig_comb <= 1'b1;
                                cmd_line    <= L_STATUS;
                                cmd_pending <= 1'b1;
                            end
                            8'h75: begin                                            // u: T2a read-only
                                t2a_trig_read <= 1'b1;
                                cmd_line    <= L_STATUS;
                                cmd_pending <= 1'b1;
                            end
                            8'h45: begin                                            // E: peek 8088[sel]
                                peek_trig   <= 1'b1;
                                cmd_line    <= L_STATUS;
                                cmd_pending <= 1'b1;
                            end
                            8'h70: begin                                            // p: IDENTIFY
                                fis_dump_page <= 8'd0;
                                fis_dump_sel  <= 1'b0;
                                if (!SFP1_MODE) begin
                                    fis_send_req <= 1'b1;
                                    cmd_line     <= L_FIS;
                                end else begin
                                    cmd_line     <= L_UNKNOWN;
                                end
                                cmd_pending <= 1'b1;
                            end
                            8'h52: begin                                            // R: READ LBA0
                                fis_dump_page <= 8'd0;
                                fis_dump_sel  <= 1'b0;
                                if (!SFP1_MODE) begin
                                    fis_read_req <= 1'b1;
                                    cmd_line     <= L_FIS;
                                end else begin
                                    cmd_line     <= L_UNKNOWN;
                                end
                                cmd_pending <= 1'b1;
                            end
                            8'h51: begin                                            // Q: READ4 LBA0
                                fis_dump_page <= 8'd0;
                                fis_dump_sel  <= 1'b0;
                                if (!SFP1_MODE) begin
                                    fis_read4_req <= 1'b1;
                                    cmd_line      <= L_FIS;
                                end else begin
                                    cmd_line     <= L_UNKNOWN;
                                end
                                cmd_pending <= 1'b1;
                            end
                            8'h41: begin                                            // A: READ EXT LBA0
                                fis_dump_page <= 8'd0;
                                fis_dump_sel  <= 1'b0;
                                if (!SFP1_MODE) begin
                                    fis_read_ext_req <= 1'b1;
                                    cmd_line         <= L_FIS;
                                end else begin
                                    cmd_line <= L_UNKNOWN;
                                end
                                cmd_pending <= 1'b1;
                            end
                            8'h69: begin                                            // i: IDENTIFY info
                                if (!SFP1_MODE) begin
                                    cmd_line <= L_IDENT;
                                end else begin
                                    cmd_line <= L_UNKNOWN;
                                end
                                cmd_pending <= 1'b1;
                            end
                            8'h6a: begin                                            // j: ordered post-R_OK trace
                                if (!SFP1_MODE) begin
                                    trace_pending <= 1'b1;
                                    cmd_line      <= L_FIS;
                                end else begin
                                    cmd_line <= L_UNKNOWN;
                                end
                                cmd_pending <= 1'b1;
                            end
                            8'h6e: begin                                            // n: device->host RX primitive counters
                                if (!SFP1_MODE) begin
                                    cmd_line    <= L_RXPRIM;
                                end else begin
                                    cmd_line    <= L_UNKNOWN;
                                end
                                cmd_pending <= 1'b1;
                            end
                            8'h67: begin                                            // g: capture status
                                if (!SFP1_MODE) begin
                                    cmd_line    <= L_CAPSTAT;
                                end else begin
                                    cmd_line    <= L_UNKNOWN;
                                end
                                cmd_pending <= 1'b1;
                            end
                            8'h6f: begin                                            // o: capture dump mode toggle
                                if (!SFP1_MODE) begin
                                    cap_dump_mode <= ~cap_dump_mode;
                                    if (~cap_dump_mode) begin
                                        // turning ON: rewind to page 0 and force
                                        // a re-read; the reset-time page-0 read
                                        // happened before the capture window
                                        fis_dump_page <= 8'd0;
                                        fis_dump_sel  <= 1'b1;
                                        cap_req       <= ~cap_req;
                                    end else begin
                                        // turning OFF: no capture page state may
                                        // leak into the IDENTIFY/FIS walk
                                        fis_dump_page <= 8'd0;
                                        fis_dump_sel  <= 1'b0;
                                    end
                                    cmd_line      <= L_CAPSTAT;
                                end else begin
                                    cmd_line    <= L_UNKNOWN;
                                end
                                cmd_pending <= 1'b1;
                            end
                            8'h71: begin                                            // q: FIS status
                                if (!SFP1_MODE) begin
                                    if (cmd_pending) begin
                                        q_pending <= 1'b1;
                                    end else begin
                                        cmd_line    <= L_FIS;
                                        cmd_pending <= 1'b1;
                                    end
                                end else begin
                                    cmd_line    <= L_UNKNOWN;
                                    cmd_pending <= 1'b1;
                                end
                            end
                            8'h20, 8'h0d, 8'h0a: ;
                            8'h4b: begin                                            // K: generic READ EXT
                                if (!SFP1_MODE) begin
                                    param_active <= 1'b1;
                                    param_done   <= 1'b0;
                                    param_nib    <= 4'd0;
                                    param_shift  <= 64'd0;
                                    param_kind   <= PARAM_K;
                                end else begin
                                    cmd_line    <= L_UNKNOWN;
                                    cmd_pending <= 1'b1;
                                end
                            end
                            8'h4a: begin                                            // J: next dump page
                                if (!SFP1_MODE) begin
                                    if (cap_dump_mode) begin
                                        cap_req <= ~cap_req;
                                        // a p/R/etc. may have cleared the dump
                                        // view while capture mode stayed on
                                        if (!fis_dump_sel)
                                            fis_dump_sel <= 1'b1;
                                        if (fis_dump_page < 8'd255) begin
                                            fis_dump_page <= fis_dump_page + 1'b1;
                                        end
                                    end else if (!fis_dump_sel) begin
                                        fis_dump_sel  <= 1'b1;
                                        fis_dump_page <= 8'd0;
                                    end else if (fis_dump_page < 8'd170) begin
                                        fis_dump_page <= fis_dump_page + 1'b1;
                                    end
                                end
                            end
                            8'h55: begin                                            // U: upload dword
                                if (!SFP1_MODE) begin
                                    param_active <= 1'b1;
                                    param_done   <= 1'b0;
                                    param_ready  <= 1'b0;
                                    param_nib    <= 4'd0;
                                    param_shift  <= 64'd0;
                                    param_kind   <= PARAM_U;
                                end else begin
                                    cmd_line    <= L_UNKNOWN;
                                    cmd_pending <= 1'b1;
                                end
                            end
                            8'h4e: begin                                            // N: read dword
                                if (!SFP1_MODE) begin
                                    param_active <= 1'b1;
                                    param_done   <= 1'b0;
                                    param_ready  <= 1'b0;
                                    param_nib    <= 4'd0;
                                    param_shift  <= 64'd0;
                                    param_kind   <= PARAM_N;
                                end else begin
                                    cmd_line    <= L_UNKNOWN;
                                    cmd_pending <= 1'b1;
                                end
                            end
                            8'h42: begin                                            // B: begin upload
                                if (!SFP1_MODE) begin
                                    wr_buf_begin <= 1'b1;
                                    st2c_line    <= 1'b1;
                                        st2c_seq     <= st2c_seq + 1'b1;
                                    st2c_live    <= 1'b1;
                                    st2c_marker  <= 12'h600;
                                    st2c_value   <= wr_status;
                                    st2c_sel     <= {wr_status[13], wr_status[12],
                                                     wr_status[11], wr_status[14]};
                                    cmd_line     <= L_STATUS;
                                    st2c_settle  <= 4'd8;
                                end else begin
                                    cmd_line    <= L_UNKNOWN;
                                    cmd_pending <= 1'b1;
                                end
                            end
                            8'h47: begin                                            // G: arm
                                if (!SFP1_MODE) begin
                                    wr_buf_arm   <= 1'b1;
                                    st2c_line    <= 1'b1;
                                        st2c_seq     <= st2c_seq + 1'b1;
                                    st2c_live    <= 1'b1;
                                    st2c_marker  <= 12'h610;
                                    st2c_value   <= wr_status;
                                    st2c_sel     <= {wr_status[13], wr_status[12],
                                                     wr_status[11], wr_status[14]};
                                    cmd_line     <= L_STATUS;
                                    st2c_settle  <= 4'd8;
                                end else begin
                                    cmd_line    <= L_UNKNOWN;
                                    cmd_pending <= 1'b1;
                                end
                            end
                            8'h23: begin                                            // #: armed write start (token)
                                if (!SFP1_MODE) begin
                                    param_active <= 1'b1;
                                    param_done   <= 1'b0;
                                    param_ready  <= 1'b0;
                                    param_nib    <= 4'd0;
                                    param_shift  <= 64'd0;
                                    param_kind   <= PARAM_START;
                                end else begin
                                    cmd_line    <= L_UNKNOWN;
                                    cmd_pending <= 1'b1;
                                end
                            end
                            8'h25: begin                                            // %: FLUSH CACHE (token)
                                if (!SFP1_MODE) begin
                                    param_active <= 1'b1;
                                    param_done   <= 1'b0;
                                    param_ready  <= 1'b0;
                                    param_nib    <= 4'd0;
                                    param_shift  <= 64'd0;
                                    param_kind   <= PARAM_FLUSH;
                                end else begin
                                    cmd_line    <= L_UNKNOWN;
                                    cmd_pending <= 1'b1;
                                end
                            end
                            8'h54: begin                                            // T: write-engine status
                                if (!SFP1_MODE) begin
                                    st2c_line    <= 1'b1;
                                    st2c_seq     <= st2c_seq + 1'b1;
                                    st2c_marker  <= 12'h650;
                                    st2c_live    <= 1'b0;
                                    st2c_value   <= {20'd0, wr_engine_status[11:4],
                                                     wr_engine_status[3:0]};
                                    st2c_sel     <= wr_engine_status[3:0];
                                    cmd_line     <= L_STATUS;
                                    cmd_pending  <= 1'b1;
                                end else begin
                                    cmd_line    <= L_UNKNOWN;
                                    cmd_pending <= 1'b1;
                                end
                            end
                            8'h4f: begin                                            // O: upload status
                                if (!SFP1_MODE) begin
                                    st2c_line    <= 1'b1;
                                        st2c_seq     <= st2c_seq + 1'b1;
                                    st2c_live    <= 1'b1;
                                    st2c_marker  <= 12'h620;
                                    st2c_value   <= wr_status;
                                    st2c_sel     <= {wr_status[13], wr_status[12],
                                                     wr_status[11], wr_status[14]};
                                    cmd_line     <= L_STATUS;
                                    cmd_pending  <= 1'b1;
                                end else begin
                                    cmd_line    <= L_UNKNOWN;
                                    cmd_pending <= 1'b1;
                                end
                            end
                            default: begin cmd_line <= L_UNKNOWN; cmd_pending <= 1'b1; end
                        endcase
                        end

                    if (period_tick) begin
                        period_pending <= 1'b1;
                    end

                    if (evt_hold == 32'd0 && evt_any) begin
                        if (cr_evt)        evt_line <= L_EVT_CR;
                        else if (cw_evt)   evt_line <= L_EVT_CW;
                        else if (sw_evt)   evt_line <= L_EVT_SEQ;
                        else if (done_evt) evt_line <= L_EVT_DONE;
                        else               evt_line <= L_EVT_ERR;
                        evt_pending <= 1'b1;
                        evt_hold    <= EVT_HOLD;
                    end
                    if (st2c_settle == 4'd1)
                        cmd_pending <= 1'b1;
                end
            end
        end
    end
    endgenerate

    // -----------------------------------------------------------------------
    // Printer: executes the generated microcode for one line at a time
    // -----------------------------------------------------------------------
    localparam [1:0] P_IDLE = 2'd0,
                     P_EXEC = 2'd1,
                     P_STR  = 2'd2,
                     P_HEX  = 2'd3;

    reg [1:0]  pst;
    reg [1:0]  src_q;
    reg [7:0]  pc;
    reg [7:0]  str_left;
    reg [9:0]  str_ptr;
    reg [3:0]  nib_left;
    reg [31:0] hex_val;
    reg [5:0]  hex_shift;
    wire [15:0] op;
    wire [7:0]  line_start;
    wire [7:0]  text_byte;

    wire [1:0] line_src = cmd_pending  ? 2'd1 :
                          evt_pending  ? 2'd2 :
                          boot_pending ? 2'd0 : 2'd3;

    sata_console_prog u_prog (
        .pc         (pc),
        .op         (op),
        .line_id    (line_src == 2'd1 ? cmd_line :
                     line_src == 2'd2 ? evt_line :
                     line_src == 2'd0 ? L_BOOT   : L_STATUS),
        .line_start (line_start)
    );

    sata_console_text u_text (
        .text_addr (str_ptr),
        .text_byte (text_byte)
    );

    // Field mux for the generated hex entries. op[14] selects the appended
    // field page (fields 64+); all original microcode has op[14]=0.
    reg [31:0] field_val;
    always @(*) begin
        if (op[14]) begin
            case (op[13:8])
                6'd0: field_val = {24'b0, debug_rxprim[7:0]};
                6'd1: field_val = {24'b0, debug_rxprim[15:8]};
                6'd2: field_val = {24'b0, debug_rxprim[23:16]};
                6'd3: field_val = {24'b0, debug_rxprim[31:24]};
                6'd4: field_val = {24'b0, debug_cap[15:8]};   // flags byte
                6'd5: field_val = {16'b0, debug_cap[31:16]};  // entry count
                6'd6: field_val = debug_cap[63:32];           // sync total
                6'd7: field_val = {24'b0, debug_cap[7:0]};    // reserved
                6'd8: field_val = debug_auto[31:0];
                6'd9: field_val = debug_auto[63:32];
                6'd10: field_val = debug_auto[95:64];
                default: field_val = 32'd0;
            endcase
        end else begin
        case (op[13:8])
            6'd0:  field_val = {24'b0, {oob_pll_lock, phy_pll_lock, eidle_csr_normal,
                                        rx_word_align_link, rx_cdr_lock, rx_signal_detect,
                                        rate_done, rate_error}};
            6'd1:  field_val = {24'b0, tx_tier, rx_tier, rate_attempt, rate_busy, 1'b0};
            6'd2:  field_val = {28'b0, rate_state};
            6'd3:  field_val = {30'b0, tx_tier};
            6'd4:  field_val = {30'b0, rx_tier};
            6'd5:  field_val = {30'b0, rate_attempt};
            6'd6:  field_val = {28'b0, rate_state};
            6'd7:  field_val = {24'b0, cnt_cr};
            6'd8:  field_val = {24'b0, cnt_cw};
            6'd9:  field_val = {24'b0, cnt_sw};
            6'd10: field_val = {24'b0, cnt_err};
            6'd11: field_val = {16'b0, cnt_rx};
            6'd12: field_val = p_st2c_line ? p_st2c_value : uptime;
            6'd13: field_val = eidle_readback;
            6'd14: field_val = {31'b0, eidle_csr_normal};
            6'd15: field_val = {31'b0, phy_pll_lock};
            6'd16: field_val = {31'b0, oob_pll_lock};
            6'd17: field_val = {31'b0, rx_word_align_link};
            6'd18: field_val = {31'b0, rx_cdr_lock};
            6'd19: field_val = {31'b0, rx_signal_detect};
            6'd20: field_val = {31'b0, rx_k_lock};
            6'd21: field_val = {30'b0, ms5351_program_done, sys_twi_conflict};
            6'd22: field_val = {30'b0, scl_level, sda_level};
            6'd23: field_val = {29'b0, twi_channel_sel};
            6'd24: field_val = {30'b0, i2c_scl_released, i2c_sda_released};
            6'd25: field_val = {16'b0, scl_edges, sda_edges};
            6'd26: field_val = {24'b0, debug_ready};
            // In dump mode, expose a mandatory page echo as 0x400|page.
            6'd27: field_val = p_st2c_line ? {20'b0, p_st2c_marker}
                                           : fis_dump_sel ? {20'b0, 4'h4, fis_dump_page}
                                           : {23'b0, debug_drp};
            6'd28: field_val = p_st2c_line ? {28'b0, p_st2c_sel}
                                           : {29'b0, eidle_peek_sel};
            6'd29: field_val = SFP1_MODE
                               ? {28'b0, rx_word_align_link, rx_cdr_lock,
                                  rx_signal_detect, rx_k_lock}
                               : {28'b0, link_state};
            6'd30: field_val = {24'b0, debug_rx[15:8]};
            6'd31: field_val = {24'b0, debug_rx[23:16]};
            6'd32: field_val = {24'b0, debug_rx[31:24]};
            6'd33: field_val = {24'b0, debug_rx[39:32]};
            6'd34: field_val = {29'b0, debug_rx[7:5]};
            6'd35: field_val = {31'b0, debug_sd[16]};
            6'd36: field_val = {24'b0, debug_sd[15:8]};
            6'd37: field_val = {24'b0, debug_sd[7:0]};
            6'd38: field_val = {16'b0, debug_oob[15:0]};
            6'd39: field_val = {28'b0, debug_oob[19:16]};
            6'd40: field_val = {30'b0, debug_oob[21:20]};
            6'd41: field_val = {16'b0, debug_sd2[31:16]};
            6'd42: field_val = {16'b0, debug_sd2[15:0]};
            6'd43: field_val = {30'b0, tx_test_mode};
            6'd44: field_val = {31'b0, oob_disable};
            6'd45: field_val = drp_freq_khz;
            6'd46: field_val = {30'b0, cm_life_div};
            6'd47: field_val = {27'b0, debug_rx[4:0]};
            6'd48: field_val = debug_tx;
            6'd49: field_val = trace_line_q ? trace_meta_q : fis_status;
            6'd50: field_val = trace_line_q ? trace_raw_q : fis_rx_d0;
            6'd51: field_val = id_model_lo;
            6'd52: field_val = id_model_hi;
            6'd53: field_val = id_serial_lo;
            6'd54: field_val = id_serial_hi;
            6'd55: field_val = id_cap_lo;
            6'd56: field_val = id_cap_hi;
            6'd57: field_val = trace_line_q ? {24'b0, trace_seq_q[7:0]}
                                           : {24'b0, debug_evt[7:0]};
            6'd58: field_val = trace_line_q ? {24'b0, trace_seq_q[15:8]}
                                           : {24'b0, debug_evt[15:8]};
            6'd59: field_val = trace_line_q ? {24'b0, trace_seq_q[23:16]}
                                           : {24'b0, debug_evt[23:16]};
            6'd60: field_val = trace_line_q ? {24'b0, trace_seq_q[31:24]}
                                           : {24'b0, debug_evt[31:24]};
            6'd61: field_val = trace_line_q ? {24'b0, trace_seq_q[39:32]}
                                           : {24'b0, debug_evt[39:32]};
            6'd62: field_val = trace_line_q ? {24'b0, trace_seq_q[47:40]}
                                           : {24'b0, debug_evt[47:40]};
            6'd63: field_val = trace_line_q ? {16'b0, trace_seq_q[63:48]}
                                           : {16'b0, debug_evt[63:56],
                                              debug_evt[55:48]};
            default: field_val = 32'd0;
        endcase
        end
    end

    wire [3:0] nib = hex_val[hex_shift +: 4];
    wire [7:0] nib_ascii = (nib < 4'd10) ? ({4'h3, nib}) : (8'h37 + {4'h0, nib});

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pst       <= P_IDLE;
            pc        <= 8'd0;
            str_left  <= 8'd0;
            str_ptr   <= 10'd0;
            nib_left  <= 4'd0;
            hex_val   <= 32'd0;
            hex_shift <= 6'd0;
            out_valid <= 1'b0;
            out_byte  <= 8'd0;
            line_ack  <= 1'b0;
            src_q     <= 2'd3;
            trace_line_q <= 1'b0;
            trace_meta_q <= 32'd0;
            trace_raw_q  <= 32'd0;
            trace_seq_q  <= 64'd0;
            p_st2c_seq    <= 8'd0;
            p_st2c_line   <= 1'b0;
            p_st2c_marker <= 12'd0;
            p_st2c_value  <= 32'd0;
            p_st2c_sel    <= 4'd0;
        end else begin
            line_ack <= 1'b0;

            case (pst)
                P_IDLE: begin
                    out_valid <= 1'b0;
                    if (!line_ack && (boot_pending || cmd_pending ||
                                      evt_pending || period_pending)) begin
                        trace_line_q <= (line_src == 2'd1) &&
                                        (cmd_line == L_FIS) &&
                                        trace_pending;
                        if ((line_src == 2'd1) && (cmd_line == L_FIS) &&
                            trace_pending) begin
                            trace_meta_q <= debug_rok_meta;
                            trace_raw_q  <= debug_rok_raw;
                            trace_seq_q  <= debug_rok_seq;
                        end
                        p_st2c_line   <= st2c_line;
                        p_st2c_marker <= st2c_marker;
                        p_st2c_seq    <= st2c_seq;
                        if (st2c_live) begin
                            p_st2c_value <= wr_status;
                            p_st2c_sel   <= {wr_status[13], wr_status[12],
                                             wr_status[11], wr_status[14]};
                        end else begin
                            p_st2c_value <= st2c_value;
                            p_st2c_sel   <= st2c_sel;
                        end
                        pc    <= line_start;
                        src_q <= line_src;
                        pst   <= P_EXEC;
                    end
                end

                P_EXEC: begin
                    case (op[15:14])
                        2'd0: begin               // end of line
                            line_ack <= 1'b1;
                            pst      <= P_IDLE;
                        end
                        2'd1: begin               // string
                            str_ptr  <= op[13:4];
                            str_left <= op[3:0];
                            pst      <= P_STR;
                        end
                        default: begin            // hex field
                            hex_val   <= field_val;
                            nib_left  <= op[7:4];
                            hex_shift <= ({2'b00, op[7:4]} - 6'd1) << 2;
                            pst       <= P_HEX;
                        end
                    endcase
                end

                P_STR: begin
                    if (!out_valid) begin
                        out_byte  <= text_byte;
                        out_valid <= 1'b1;
                    end else if (tx_ready) begin
                        out_valid <= 1'b0;
                        if (str_left == 8'd1) begin
                            pc  <= pc + 1'b1;
                            pst <= P_EXEC;
                        end else begin
                            str_ptr  <= str_ptr + 1'b1;
                            str_left <= str_left - 1'b1;
                        end
                    end
                end

                P_HEX: begin
                    if (!out_valid) begin
                        out_byte  <= nib_ascii;
                        out_valid <= 1'b1;
                    end else if (tx_ready) begin
                        out_valid <= 1'b0;
                        if (nib_left == 4'd1) begin
                            pc  <= pc + 1'b1;
                            pst <= P_EXEC;
                        end else begin
                            nib_left  <= nib_left - 1'b1;
                            hex_shift <= hex_shift - 6'd4;
                        end
                    end
                end
            endcase
        end
    end

endmodule
