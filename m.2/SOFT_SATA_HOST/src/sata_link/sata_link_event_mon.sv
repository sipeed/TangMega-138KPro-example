// Read-only SATA link event monitor.
//
// Counts the final TX primitive words (after the seam/FIFO) and the raw RX
// primitive/frame starts. It never drives the link, FIFO, or probe. Events
// are detected in their source word clock, transferred with the existing
// toggle handshake, and counted in ctl_clk. The counters are exposed as
// Gray-coded bytes so the console clock can sample them without a binary
// multi-bit CDC.
//
// dbg_evt_gray map (byte):
//   [7:0]   TX R_OK     [15:8]  TX R_RDY   [23:16] TX WTRM
//   [31:24] RX X_RDY    [39:32] RX SOF     [47:40] RX D2H (accepted)
//   [55:48] RX FIS error [63:56] RX D2H header (pre-verdict)
//
// dbg_rxprim_gray map (byte, device->host primitives only, same reset and
// burst rules as dbg_evt_gray):
//   [7:0]   RX R_RDY    [15:8]  RX R_OK    [23:16] RX R_ERR
//   [31:24] {6'b0, lst_last[1:0]}: sticky last device primitive seen,
//   0 none, 1 R_RDY, 2 R_OK, 3 R_ERR (coincidence priority R_ERR>R_OK>R_RDY).
//   This distinguishes prompt device R_ERR (rxerr>=1) from silent T_ROK
//   timeout (rxrdy>=1, rxok=0, rxerr=0).
//
// The TX counters count the first word of a run of the same primitive; a
// held/repeated primitive is one event. R_OK/R_RDY/WTRM are counted on the
// actual post-seam tx_data/tx_wren, not on engine intent.
//
// dbg_raw / dbg_raw_flags: after the final TX R_OK, capture the first RX word
// that is neither ALIGN/SYNC idle nor WTRM, selecting the dword that carries
// the non-idle primitive. Flags: [0] seen, [1] K, [2] decode error,
// [3] timeout, [4] armed. This is read-only evidence for the final
// device X_RDY; it never feeds the engine or probe.

module sata_link_event_mon #(
    parameter integer HBA_RX_VALIDATE_EN = 0
) (
    input  wire        tx_clk,
    input  wire        tx_rst_n,
    input  wire        tx_wren,
    /* verilator lint_off UNUSEDSIGNAL */
    input  wire [79:0] tx_data,

    input  wire        rx_clk,
    input  wire        rx_rst_n,
    input  wire        rx_dword_valid,
    input  wire [31:0] rx_d0,
    input  wire [31:0] rx_d1,
    input  wire [3:0]  rx_k0,
    input  wire [3:0]  rx_k1,
    input  wire [3:0]  rx_disp0,
    input  wire [3:0]  rx_disp1,
    input  wire [3:0]  rx_dec0,
    input  wire [3:0]  rx_dec1,
    input  wire        rx_fis_valid,
    input  wire [63:0] rx_fis_data,
    /* verilator lint_on UNUSEDSIGNAL */
    input  wire        rx_fis_last,
    input  wire        rx_fis_err,
    input  wire        rx_d2h_pre,

    input  wire        ctl_clk,
    input  wire        ctl_rst_n,
    input  wire        rok_clear,
    output wire [63:0] dbg_evt_gray,
    output wire [31:0] dbg_rxprim_gray,
    output wire [31:0] dbg_seq,
    output wire [63:0] dbg_raw,
    output wire [7:0]  dbg_raw_flags,
    output wire [63:0] dbg_rok_seq,
    output wire [31:0] dbg_rok_raw,
    output wire [31:0] dbg_rok_meta,
    output wire        dbg_rok_p
);

    localparam [4:0] P_SOF   = 5'd9,
                     P_X_RDY = 5'd8,
                     P_R_RDY = 5'd4,
                     P_R_OK  = 5'd6,
                     P_R_ERR = 5'd7;

    localparam [39:0] SLOT_R_RDY = {2'b00, 8'h4A, 2'b00, 8'h4A,
                                    2'b00, 8'h95, 2'b01, 8'h7C};
    localparam [39:0] SLOT_R_OK  = {2'b00, 8'h35, 2'b00, 8'h35,
                                    2'b00, 8'hB5, 2'b01, 8'h7C};
    localparam [39:0] SLOT_WTRM  = {2'b00, 8'h58, 2'b00, 8'h58,
                                    2'b00, 8'hB5, 2'b01, 8'h7C};

    function [7:0] bin2gray8;
        input [7:0] b;
        begin
            bin2gray8 = b ^ (b >> 1);
        end
    endfunction

    function [7:0] sat_inc8;
        input [7:0] v;
        begin
            sat_inc8 = (v == 8'hff) ? v : v + 1'b1;
        end
    endfunction

    // ------------------------------------------------------------------
    // TX final-word events
    // ------------------------------------------------------------------
    wire tx_rrdy_word = tx_wren && (tx_data[39:0] == SLOT_R_RDY);
    wire tx_rok_word  = tx_wren && (tx_data[39:0] == SLOT_R_OK);
    wire tx_wtrm_word = tx_wren && (tx_data[39:0] == SLOT_WTRM);

    reg        tx_wren_q;
    reg [39:0] tx_slot_q;
    always @(posedge tx_clk or negedge tx_rst_n) begin
        if (!tx_rst_n) begin
            tx_wren_q <= 1'b0;
            tx_slot_q <= 40'd0;
        end else if (tx_wren) begin
            tx_wren_q <= 1'b1;
            tx_slot_q <= tx_data[39:0];
        end else begin
            tx_wren_q <= 1'b0;
        end
    end

    wire tx_rrdy_evt = tx_rrdy_word && (!tx_wren_q || (tx_slot_q != SLOT_R_RDY));
    wire tx_rok_evt  = tx_rok_word  && (!tx_wren_q || (tx_slot_q != SLOT_R_OK));
    wire tx_wtrm_evt = tx_wtrm_word && (!tx_wren_q || (tx_slot_q != SLOT_WTRM));

    // ------------------------------------------------------------------
    // RX primitive events (raw, independent of the engine verdict)
    // ------------------------------------------------------------------
    wire [4:0] prim0, prim1;
    /* verilator lint_off PINCONNECTEMPTY */
    sata_link_primitive #(.HBA_RX_VALIDATE_EN(HBA_RX_VALIDATE_EN)) u_prim0 (
        .dword       (rx_d0),
        .charisk     (rx_k0),
        .disperr     (rx_disp0),
        .notintable  (rx_dec0),
        .prim        (prim0),
        .prim_valid  (),
        .error       (),
        .enc_sel     (5'd0),
        .enc_dword   (),
        .enc_charisk (),
        .enc_valid   ()
    );
    sata_link_primitive #(.HBA_RX_VALIDATE_EN(HBA_RX_VALIDATE_EN)) u_prim1 (
        .dword       (rx_d1),
        .charisk     (rx_k1),
        .disperr     (rx_disp1),
        .notintable  (rx_dec1),
        .prim        (prim1),
        .prim_valid  (),
        .error       (),
        .enc_sel     (5'd0),
        .enc_dword   (),
        .enc_charisk (),
        .enc_valid   ()
    );
    /* verilator lint_on PINCONNECTEMPTY */

    wire rx_xrdy_word = rx_dword_valid && ((prim0 == P_X_RDY) || (prim1 == P_X_RDY));
    wire rx_sof_word  = rx_dword_valid && ((prim0 == P_SOF) || (prim1 == P_SOF));

    // Device->host primitive visibility (raw RX words, independent of the
    // engine verdicts). Same run-first-word burst rule as the X_RDY counter.
    wire rx_rrdy_word = rx_dword_valid && ((prim0 == P_R_RDY) || (prim1 == P_R_RDY));
    wire rx_rok_word  = rx_dword_valid && ((prim0 == P_R_OK)  || (prim1 == P_R_OK));
    wire rx_rerr_word = rx_dword_valid && ((prim0 == P_R_ERR) || (prim1 == P_R_ERR));

    // D2H is counted from the descrambled, CRC-accepted FIS output. A bad
    // D2H appears in the FIS-error counter instead of this one.
    reg        rx_fis_active;
    reg [7:0]  rx_fis_type;
    wire       rx_fis_first = rx_fis_valid && !rx_fis_active;
    wire [7:0] rx_fis_cur_type = rx_fis_first ? rx_fis_data[7:0] : rx_fis_type;
    wire       rx_d2h_hit = rx_fis_last && (rx_fis_active || rx_fis_first)
                             && (rx_fis_cur_type == 8'h34);
    reg        rx_d2h_q;
    wire       rx_d2h_evt = rx_d2h_hit && !rx_d2h_q;

    always @(posedge rx_clk or negedge rx_rst_n) begin
        if (!rx_rst_n) begin
            rx_fis_active <= 1'b0;
            rx_fis_type   <= 8'd0;
            rx_d2h_q      <= 1'b0;
        end else begin
            rx_d2h_q <= rx_d2h_hit;
            if (rx_fis_valid && !rx_fis_active) begin
                rx_fis_active <= 1'b1;
                rx_fis_type   <= rx_fis_data[7:0];
            end
            // An aborted FIS drops valid without asserting last (engine
            // disable/reset); do not let that wedge the type latch.
            if (rx_fis_last || !rx_fis_valid)
                rx_fis_active <= 1'b0;
        end
    end

    reg rx_xrdy_q;
    always @(posedge rx_clk or negedge rx_rst_n) begin
        if (!rx_rst_n)
            rx_xrdy_q <= 1'b0;
        else
            rx_xrdy_q <= rx_xrdy_word;
    end

    reg rx_rrdy_q, rx_rok_q, rx_rerr_q;
    always @(posedge rx_clk or negedge rx_rst_n) begin
        if (!rx_rst_n) begin
            rx_rrdy_q <= 1'b0;
            rx_rok_q  <= 1'b0;
            rx_rerr_q <= 1'b0;
        end else begin
            rx_rrdy_q <= rx_rrdy_word;
            rx_rok_q  <= rx_rok_word;
            rx_rerr_q <= rx_rerr_word;
        end
    end

    wire rx_xrdy_evt  = rx_xrdy_word && !rx_xrdy_q;
    wire rx_sof_evt   = rx_sof_word;
    wire rx_err_evt   = rx_fis_err;
    wire rx_rrdy_evt  = rx_rrdy_word && !rx_rrdy_q;
    wire rx_rok_evt   = rx_rok_word && !rx_rok_q;
    wire rx_rerr_evt  = rx_rerr_word && !rx_rerr_q;

    // ------------------------------------------------------------------
    // First non-idle RX word after the final TX R_OK. This is read-only and
    // answers the missing discriminator: did the device put any non-idle
    // word on the wire after host R_OK? R_OK is a TX event, so the arm is
    // pulse-synchronized into the RX word clock. Idle ALIGN/SYNC and WTRM
    // frame terminators do not count; the captured word is the first
    // X_RDY/SOF/other non-idle response after the host's R_OK.
    // ------------------------------------------------------------------
    wire tx_rok_rx_p;
    sata_cdc_pulse u_cdc_rok_rx (
        .src_clk(tx_clk), .src_rst_n(tx_rst_n), .src_pulse(tx_rok_evt),
        .dst_clk(rx_clk), .dst_rst_n(rx_rst_n), .dst_pulse(tx_rok_rx_p));

    localparam [4:0] P_ALIGN = 5'd1,
                     P_SYNC  = 5'd3,
                     P_WTRM  = 5'd11;
    localparam [31:0] D102_FILL = 32'h4A4A4A4A;
    wire rx_idle0 = (prim0 == P_ALIGN) || (prim0 == P_SYNC);
    wire rx_idle1 = (prim1 == P_ALIGN) || (prim1 == P_SYNC);
    // An idle ALIGN/SYNCP word can carry four D10.2 filler bytes in its
    // neighbouring dword.  Those bytes are not FIS payload; do not report
    // them as post-R_OK data just because a K-less value looks like data.
    wire rx_fill0 = (rx_k0 == 4'b0000) && (rx_d0 == D102_FILL);
    wire rx_fill1 = (rx_k1 == 4'b0000) && (rx_d1 == D102_FILL);
    wire rx_prim0 = (prim0 != 5'd0) && !rx_idle0 && (prim0 != P_WTRM);
    wire rx_prim1 = (prim1 != 5'd0) && !rx_idle1 && (prim1 != P_WTRM);
    wire rx_wtrm_word = (prim0 == P_WTRM) || (prim1 == P_WTRM);
    wire rx_nonidle_word = rx_dword_valid
                           && !(rx_idle0 || rx_idle1) && !rx_wtrm_word;
    // Expose the dword that carries a non-idle primitive. A primitive in the
    // high dword must win even when the low dword is ordinary payload data.
    wire rx_raw_side = rx_prim1 && !rx_prim0;
    wire [31:0] rx_raw_word = rx_raw_side ? rx_d1 : rx_d0;
    wire [3:0]  rx_raw_kv = rx_raw_side ? rx_k1 : rx_k0;
    wire [3:0]  rx_raw_decv = rx_raw_side ? rx_dec1 : rx_dec0;
    wire [3:0]  rx_raw_dispv = rx_raw_side ? rx_disp1 : rx_disp0;
    wire rx_raw_error = |(rx_raw_decv | rx_raw_dispv);
    wire rx_raw_k = |rx_raw_kv;

    reg        raw_armed;
    reg        raw_seen;
    reg [15:0] raw_timer;
    reg [31:0] raw_d0_q, raw_d1_q;
    reg [7:0]  raw_flags_q;
    wire raw_timeout = raw_armed && !raw_seen && (raw_timer == 16'hffff);

    always @(posedge rx_clk or negedge rx_rst_n) begin
        if (!rx_rst_n) begin
            raw_armed   <= 1'b0;
            raw_seen    <= 1'b0;
            raw_timer   <= 16'd0;
            raw_d0_q    <= 32'd0;
            raw_d1_q    <= 32'd0;
            raw_flags_q <= 8'd0;
        end else if (tx_rok_rx_p) begin
            raw_armed   <= 1'b1;
            raw_seen    <= 1'b0;
            raw_timer   <= 16'd0;
            raw_d0_q    <= 32'd0;
            raw_d1_q    <= 32'd0;
            raw_flags_q <= 8'h10;  // armed
        end else if (raw_armed && !raw_seen) begin
            if (rx_nonidle_word) begin
                raw_seen    <= 1'b1;
                raw_d0_q    <= rx_raw_word;
                raw_d1_q    <= 32'd0;
                raw_flags_q <= {3'b000, 1'b0, 1'b0,
                                rx_raw_error, rx_raw_k, 1'b1};
            end else if (raw_timeout) begin
                raw_armed   <= 1'b0;
                raw_flags_q <= 8'h08;  // timeout
            end else begin
                raw_timer <= raw_timer + 16'd1;
            end
        end
    end

    wire raw_evt = raw_armed && !raw_seen && rx_nonidle_word;
    assign dbg_raw = {raw_d1_q, raw_d0_q};
    assign dbg_raw_flags = raw_flags_q;

    // ------------------------------------------------------------------
    // Ordered post-R_OK RX trace.
    //
    // The ctl-domain evt_seq is a pulse counter and collapses coincident
    // events to code 9. This trace runs in rx_clk, captures the actual RX
    // word order after the synchronized final host R_OK, and freezes a
    // coherent snapshot before it crosses to ctl_clk.
    //
    // Codes: 1 X_RDY, 2 SOF, 3 data, 4 WTRM, 5 unknown primitive,
    // 7 decode error. ALIGN/SYNC are skipped. Newest entry is [3:0].
    // ------------------------------------------------------------------
    localparam integer ROK_TIMEOUT_BITS = 16;
    localparam [ROK_TIMEOUT_BITS-1:0] ROK_TIMEOUT_MAX =
        {ROK_TIMEOUT_BITS{1'b1}};

    function [3:0] rok_slot_code;
        input [4:0] prim;
        input [3:0] k;
        input [3:0] disp;
        input [3:0] dec;
        begin
            if (|dec || |disp)
                rok_slot_code = 4'd7;
            else if ((prim == P_ALIGN) || (prim == P_SYNC) ||
                     (prim == P_WTRM))
                rok_slot_code = 4'd0;
            else if (prim == P_X_RDY)
                rok_slot_code = 4'd1;
            else if (prim == P_SOF)
                rok_slot_code = 4'd2;
            else if (prim != 5'd0)
                rok_slot_code = 4'd5;
            else if (|k)
                rok_slot_code = 4'd5;
            else
                rok_slot_code = 4'd3;
        end
    endfunction

    wire [3:0] rok_code0 = rok_slot_code(prim0, rx_k0, rx_disp0, rx_dec0);
    wire [3:0] rok_code1 = rok_slot_code(prim1, rx_k1, rx_disp1, rx_dec1);
    // ALIGN/SYNC and WTRM are dword-granular. Do not drop a real
    // X_RDY/SOF/data dword just because its neighbour is idle. Unknown K /
    // decode noise immediately adjacent to idle is suppressed as idle
    // framing (the old raw path skipped the whole word here).
    wire rok_idle0 = rx_idle0 || (prim0 == P_WTRM)
                   || (rx_idle1 && rx_fill0);
    wire rok_idle1 = rx_idle1 || (prim1 == P_WTRM)
                   || (rx_idle0 && rx_fill1);
    wire rok_err0 = |(rx_disp0 | rx_dec0);
    wire rok_err1 = |(rx_disp1 | rx_dec1);
    // Idle neighbours suppress unknown framing, but a real decode/disparity
    // error must still enter the ordered trace.
    wire rok_ev0 = rx_dword_valid && (!rok_idle0 || rok_err0)
                   && (rok_code0 != 4'd0)
                   && !(rx_idle1 && (rok_code0 == 4'd5));
    wire rok_ev1 = rx_dword_valid && (!rok_idle1 || rok_err1)
                   && (rok_code1 != 4'd0)
                   && !(rx_idle0 && (rok_code1 == 4'd5));
    wire rok_code_ev0 = rok_ev0 && (rok_code0 != 4'd3);
    wire rok_code_ev1 = rok_ev1 && (rok_code1 != 4'd3);
    wire [4:0] rok_word_n =
        {3'b000, rok_code_ev0} + {3'b000, rok_code_ev1};
    wire rok_word_any = |rok_word_n;

    wire rok_word_xrdy = (rok_ev0 && (rok_code0 == 4'd1)) ||
                         (rok_ev1 && (rok_code1 == 4'd1));
    wire rok_word_sof  = (rok_ev0 && (rok_code0 == 4'd2)) ||
                         (rok_ev1 && (rok_code1 == 4'd2));
    wire rok_word_data = (rok_ev0 && (rok_code0 == 4'd3)) ||
                         (rok_ev1 && (rok_code1 == 4'd3));
    wire rok_word_wtrm_word = rx_dword_valid &&
                              ((prim0 == P_WTRM) || (prim1 == P_WTRM));
    wire rok_word_other = (rok_ev0 &&
                           ((rok_code0 == 4'd5) || (rok_code0 == 4'd7))) ||
                          (rok_ev1 &&
                           ((rok_code1 == 4'd5) || (rok_code1 == 4'd7)));

    reg [63:0] rok_seq_q;
    reg [7:0]  rok_epoch_q;
    reg [3:0]  rok_count_q;
    reg [15:0] rok_timer_q;
    reg        rok_armed_q;
    reg        rok_valid_q;
    reg        rok_timeout_q;
    reg        rok_overflow_q;
    reg        rok_done_q;
    reg        rok_saw_xrdy_q;
    reg        rok_saw_sof_q;
    reg        rok_saw_data_q;
    reg        rok_data_after_sof_q;
    reg        rok_other_q;
    reg        rok_arm_collision_q;
    reg        rok_rearm_q;
    reg        rok_valid_d;

    // Telemetry-only trace pipeline registers (declared before combinational
    // next-state equations that consume them).
    reg [3:0] rok_pipe_code0, rok_pipe_code1;
    reg       rok_pipe_code_ev0, rok_pipe_code_ev1;
    reg       rok_pipe_any;
    reg [4:0] rok_pipe_word_n;
    reg       rok_pipe_xrdy, rok_pipe_sof, rok_pipe_data, rok_pipe_other;
    reg       rok_pipe_wtrm;
    reg       rok_arm_rx_q;

    wire [4:0] rok_next_count = {1'b0, rok_count_q} + rok_pipe_word_n;
    wire rok_overflow_now = rok_pipe_any && (rok_next_count > 5'd15);
    wire rok_next_xrdy = rok_saw_xrdy_q | rok_pipe_xrdy;
    wire rok_next_sof  = rok_saw_sof_q  | rok_pipe_sof;
    wire rok_next_data_after_sof = rok_data_after_sof_q |
        (rok_pipe_data && (rok_saw_sof_q || rok_pipe_sof));
    wire rok_decisive_now =
        (rok_next_xrdy && rok_next_sof && rok_next_data_after_sof) ||
        (!rok_next_xrdy && rok_next_sof);

    wire rok_clear_rx_p;
    sata_cdc_pulse u_cdc_rok_clear_rx (
        .src_clk   (ctl_clk),
        .src_rst_n (ctl_rst_n),
        .src_pulse (rok_clear),
        .dst_clk   (rx_clk),
        .dst_rst_n (rx_rst_n),
        .dst_pulse (rok_clear_rx_p)
    );

    // Telemetry-only trace pipeline. The shared_align RX dword feeds the
    // primitive decoders and the ordered-trace FSM; registering the classified
    // trace word here keeps that long path out of the read-only trace cone.
    // Raw/event counters keep the direct word and are not delayed. The arm
    // strobe is delayed with the trace word, so the arm branch naturally drops
    // the arm-cycle word and the FSM sees the same sequence one rx word later.
    always @(posedge rx_clk or negedge rx_rst_n) begin
        if (!rx_rst_n) begin
            rok_pipe_code0    <= 4'd0;
            rok_pipe_code1    <= 4'd0;
            rok_pipe_code_ev0 <= 1'b0;
            rok_pipe_code_ev1 <= 1'b0;
            rok_pipe_any      <= 1'b0;
            rok_pipe_word_n   <= 5'd0;
            rok_pipe_xrdy     <= 1'b0;
            rok_pipe_sof      <= 1'b0;
            rok_pipe_data     <= 1'b0;
            rok_pipe_other    <= 1'b0;
            rok_pipe_wtrm     <= 1'b0;
            rok_arm_rx_q      <= 1'b0;
        end else if (rok_clear_rx_p) begin
            rok_pipe_code0    <= 4'd0;
            rok_pipe_code1    <= 4'd0;
            rok_pipe_code_ev0 <= 1'b0;
            rok_pipe_code_ev1 <= 1'b0;
            rok_pipe_any      <= 1'b0;
            rok_pipe_word_n   <= 5'd0;
            rok_pipe_xrdy     <= 1'b0;
            rok_pipe_sof      <= 1'b0;
            rok_pipe_data     <= 1'b0;
            rok_pipe_other    <= 1'b0;
            rok_pipe_wtrm     <= 1'b0;
            rok_arm_rx_q      <= 1'b0;
        end else begin
            rok_pipe_code0    <= rok_code0;
            rok_pipe_code1    <= rok_code1;
            rok_pipe_code_ev0 <= rok_code_ev0;
            rok_pipe_code_ev1 <= rok_code_ev1;
            rok_pipe_any      <= rok_word_any;
            rok_pipe_word_n   <= rok_word_n;
            rok_pipe_xrdy     <= rok_word_xrdy;
            rok_pipe_sof      <= rok_word_sof;
            rok_pipe_data     <= rok_word_data;
            rok_pipe_other    <= rok_word_other;
            rok_pipe_wtrm     <= rok_word_wtrm_word;
            rok_arm_rx_q      <= tx_rok_rx_p;
        end
    end

    always @(posedge rx_clk or negedge rx_rst_n) begin
        if (!rx_rst_n) begin
            rok_seq_q          <= 64'd0;
            rok_epoch_q        <= 8'd0;
            rok_count_q        <= 4'd0;
            rok_timer_q        <= 16'd0;
            rok_armed_q        <= 1'b0;
            rok_valid_q        <= 1'b0;
            rok_timeout_q      <= 1'b0;
            rok_overflow_q     <= 1'b0;
            rok_done_q         <= 1'b0;
            rok_saw_xrdy_q     <= 1'b0;
            rok_saw_sof_q      <= 1'b0;
            rok_saw_data_q     <= 1'b0;
            rok_data_after_sof_q <= 1'b0;
            rok_other_q        <= 1'b0;
            rok_arm_collision_q<= 1'b0;
            rok_rearm_q        <= 1'b0;
        end else if (rok_clear_rx_p) begin
            rok_seq_q          <= 64'd0;
            rok_count_q        <= 4'd0;
            rok_timer_q        <= 16'd0;
            rok_armed_q        <= 1'b0;
            rok_valid_q        <= 1'b0;
            rok_timeout_q      <= 1'b0;
            rok_overflow_q     <= 1'b0;
            rok_done_q         <= 1'b0;
            rok_saw_xrdy_q     <= 1'b0;
            rok_saw_sof_q      <= 1'b0;
            rok_saw_data_q     <= 1'b0;
            rok_data_after_sof_q <= 1'b0;
            rok_other_q        <= 1'b0;
            rok_arm_collision_q<= 1'b0;
            rok_rearm_q        <= 1'b0;
        end else if (rok_arm_rx_q && (!rok_armed_q || rok_valid_q)) begin
            rok_rearm_q        <= 1'b0;
            rok_epoch_q        <= rok_epoch_q + 8'd1;
            rok_seq_q          <= 64'd0;
            rok_count_q        <= 4'd0;
            rok_timer_q        <= 16'd0;
            rok_armed_q        <= 1'b1;
            rok_valid_q        <= 1'b0;
            rok_timeout_q      <= 1'b0;
            rok_overflow_q     <= 1'b0;
            rok_done_q         <= 1'b0;
            rok_saw_xrdy_q     <= 1'b0;
            rok_saw_sof_q      <= 1'b0;
            rok_saw_data_q     <= 1'b0;
            rok_data_after_sof_q <= 1'b0;
            rok_other_q        <= 1'b0;
            rok_arm_collision_q<= rok_pipe_xrdy | rok_pipe_sof |
                                  rok_pipe_wtrm | rok_pipe_other;
        end else if (rok_armed_q && !rok_valid_q) begin
            if (rok_arm_rx_q)
                rok_rearm_q <= 1'b1;
            if (rok_pipe_data) begin
                rok_saw_data_q <= 1'b1;
                if (rok_saw_sof_q || rok_pipe_sof)
                    rok_data_after_sof_q <= 1'b1;
            end

            if (rok_pipe_any && rok_overflow_now) begin
                rok_overflow_q <= 1'b1;
                rok_valid_q    <= 1'b1;
                rok_armed_q    <= 1'b0;
                rok_other_q    <= rok_other_q | rok_pipe_other;
            end else if (rok_pipe_any) begin
                if (rok_pipe_code_ev0 && rok_pipe_code_ev1)
                    rok_seq_q <= {rok_seq_q[55:0],
                                  rok_pipe_code0, rok_pipe_code1};
                else if (rok_pipe_code_ev1)
                    rok_seq_q <= {rok_seq_q[59:0], rok_pipe_code1};
                else if (rok_pipe_code_ev0)
                    rok_seq_q <= {rok_seq_q[59:0], rok_pipe_code0};

                rok_count_q    <= rok_next_count[3:0];
                rok_saw_xrdy_q <= rok_next_xrdy;
                rok_saw_sof_q  <= rok_next_sof;
                rok_other_q    <= rok_other_q | rok_pipe_other;
                rok_timer_q    <= 16'd0;

                if (rok_decisive_now) begin
                    rok_valid_q <= 1'b1;
                    rok_done_q  <= 1'b1;
                    rok_armed_q <= 1'b0;
                end
            end else if (rok_timer_q == ROK_TIMEOUT_MAX) begin
                rok_timeout_q <= 1'b1;
                rok_valid_q   <= 1'b1;
                rok_armed_q   <= 1'b0;
            end else begin
                rok_timer_q <= rok_timer_q + 16'd1;
            end
        end
    end

    always @(posedge rx_clk or negedge rx_rst_n) begin
        if (!rx_rst_n)
            rok_valid_d <= 1'b0;
        else
            rok_valid_d <= rok_valid_q;
    end

    wire [7:0] rok_flags_w = {rok_arm_collision_q, rok_rearm_q,
                              rok_other_q, raw_flags_q[4:0]};
    wire [31:0] rok_meta_w = {4'hA, rok_valid_q, rok_timeout_q,
                              rok_overflow_q, rok_done_q,
                              rok_count_q, rok_epoch_q, rok_flags_w,
                              rok_saw_xrdy_q, rok_saw_sof_q,
                              rok_saw_data_q, rok_data_after_sof_q};

    wire [127:0] rok_snap_rx = {rok_meta_w, raw_d0_q, rok_seq_q};
    wire         rok_valid_rise = rok_valid_q && !rok_valid_d;
    reg  [127:0] rok_frozen_rx;
    always @(posedge rx_clk or negedge rx_rst_n) begin
        if (!rx_rst_n)
            rok_frozen_rx <= 128'd0;
        else if (rok_valid_rise)
            rok_frozen_rx <= rok_snap_rx;
    end

    wire rok_snap_p;
    sata_cdc_pulse u_cdc_rok_snap (
        .src_clk   (rx_clk),
        .src_rst_n (rx_rst_n),
        .src_pulse (rok_valid_rise),
        .dst_clk   (ctl_clk),
        .dst_rst_n (ctl_rst_n),
        .dst_pulse (rok_snap_p)
    );

    reg [127:0] rok_hold_q;
    reg [3:0]   rok_clear_hold;
    always @(posedge ctl_clk or negedge ctl_rst_n) begin
        if (!ctl_rst_n) begin
            rok_hold_q     <= 128'd0;
            rok_clear_hold <= 4'd0;
        end else if (rok_clear) begin
            rok_hold_q     <= 128'd0;
            rok_clear_hold <= 4'hf;
        end else if (rok_clear_hold != 4'd0) begin
            rok_clear_hold <= rok_clear_hold - 4'd1;
            if (rok_snap_p)
                rok_hold_q <= 128'd0;
        end else if (rok_snap_p) begin
            rok_hold_q <= rok_frozen_rx;
        end
    end

    assign dbg_rok_seq  = rok_hold_q[63:0];
    assign dbg_rok_raw  = rok_hold_q[95:64];
    assign dbg_rok_meta = rok_hold_q[127:96];
    assign dbg_rok_p    = rok_snap_p;

    // ------------------------------------------------------------------
    // Event CDC and ctl-domain saturating counters
    // ------------------------------------------------------------------
    wire tx_rrdy_p, tx_rok_p, tx_wtrm_p;
    wire rx_xrdy_p, rx_sof_p, rx_d2h_p, rx_err_p, rx_pre_p, rx_raw_p;
    wire rx_rrdy_p, rx_rok_p, rx_rerr_p;

    sata_cdc_pulse u_cdc_rrdy (
        .src_clk(tx_clk), .src_rst_n(tx_rst_n), .src_pulse(tx_rrdy_evt),
        .dst_clk(ctl_clk), .dst_rst_n(ctl_rst_n), .dst_pulse(tx_rrdy_p));
    sata_cdc_pulse u_cdc_rok (
        .src_clk(tx_clk), .src_rst_n(tx_rst_n), .src_pulse(tx_rok_evt),
        .dst_clk(ctl_clk), .dst_rst_n(ctl_rst_n), .dst_pulse(tx_rok_p));
    sata_cdc_pulse u_cdc_wtrm (
        .src_clk(tx_clk), .src_rst_n(tx_rst_n), .src_pulse(tx_wtrm_evt),
        .dst_clk(ctl_clk), .dst_rst_n(ctl_rst_n), .dst_pulse(tx_wtrm_p));
    sata_cdc_pulse u_cdc_xrdy (
        .src_clk(rx_clk), .src_rst_n(rx_rst_n), .src_pulse(rx_xrdy_evt),
        .dst_clk(ctl_clk), .dst_rst_n(ctl_rst_n), .dst_pulse(rx_xrdy_p));
    sata_cdc_pulse u_cdc_rx_rrdy (
        .src_clk(rx_clk), .src_rst_n(rx_rst_n), .src_pulse(rx_rrdy_evt),
        .dst_clk(ctl_clk), .dst_rst_n(ctl_rst_n), .dst_pulse(rx_rrdy_p));
    sata_cdc_pulse u_cdc_rx_rok (
        .src_clk(rx_clk), .src_rst_n(rx_rst_n), .src_pulse(rx_rok_evt),
        .dst_clk(ctl_clk), .dst_rst_n(ctl_rst_n), .dst_pulse(rx_rok_p));
    sata_cdc_pulse u_cdc_rx_rerr (
        .src_clk(rx_clk), .src_rst_n(rx_rst_n), .src_pulse(rx_rerr_evt),
        .dst_clk(ctl_clk), .dst_rst_n(ctl_rst_n), .dst_pulse(rx_rerr_p));
    sata_cdc_pulse u_cdc_sof (
        .src_clk(rx_clk), .src_rst_n(rx_rst_n), .src_pulse(rx_sof_evt),
        .dst_clk(ctl_clk), .dst_rst_n(ctl_rst_n), .dst_pulse(rx_sof_p));
    sata_cdc_pulse u_cdc_d2h (
        .src_clk(rx_clk), .src_rst_n(rx_rst_n), .src_pulse(rx_d2h_evt),
        .dst_clk(ctl_clk), .dst_rst_n(ctl_rst_n), .dst_pulse(rx_d2h_p));
    sata_cdc_pulse u_cdc_err (
        .src_clk(rx_clk), .src_rst_n(rx_rst_n), .src_pulse(rx_err_evt),
        .dst_clk(ctl_clk), .dst_rst_n(ctl_rst_n), .dst_pulse(rx_err_p));
    sata_cdc_pulse u_cdc_pre (
        .src_clk(rx_clk), .src_rst_n(rx_rst_n), .src_pulse(rx_d2h_pre),
        .dst_clk(ctl_clk), .dst_rst_n(ctl_rst_n), .dst_pulse(rx_pre_p));
    sata_cdc_pulse u_cdc_raw (
        .src_clk(rx_clk), .src_rst_n(rx_rst_n), .src_pulse(raw_evt),
        .dst_clk(ctl_clk), .dst_rst_n(ctl_rst_n), .dst_pulse(rx_raw_p));

    reg [7:0] cnt_rok, cnt_rrdy, cnt_wtrm;
    reg [7:0] cnt_xrdy, cnt_sof, cnt_d2h, cnt_err, cnt_pre;
    reg [7:0] cnt_rx_rrdy, cnt_rx_rok, cnt_rx_rerr;
    reg [1:0] lst_last;

    always @(posedge ctl_clk or negedge ctl_rst_n) begin
        if (!ctl_rst_n) begin
            cnt_rok  <= 8'd0;
            cnt_rrdy <= 8'd0;
            cnt_wtrm <= 8'd0;
            cnt_xrdy <= 8'd0;
            cnt_sof  <= 8'd0;
            cnt_d2h  <= 8'd0;
            cnt_err  <= 8'd0;
            cnt_pre  <= 8'd0;
            cnt_rx_rrdy <= 8'd0;
            cnt_rx_rok  <= 8'd0;
            cnt_rx_rerr <= 8'd0;
            lst_last <= 2'd0;
        end else begin
            if (tx_rok_p)  cnt_rok  <= sat_inc8(cnt_rok);
            if (tx_rrdy_p) cnt_rrdy <= sat_inc8(cnt_rrdy);
            if (tx_wtrm_p) cnt_wtrm <= sat_inc8(cnt_wtrm);
            if (rx_xrdy_p) cnt_xrdy <= sat_inc8(cnt_xrdy);
            if (rx_sof_p)  cnt_sof  <= sat_inc8(cnt_sof);
            if (rx_d2h_p)  cnt_d2h  <= sat_inc8(cnt_d2h);
            if (rx_err_p)  cnt_err  <= sat_inc8(cnt_err);
            if (rx_pre_p)  cnt_pre  <= sat_inc8(cnt_pre);
            if (rx_rrdy_p) cnt_rx_rrdy <= sat_inc8(cnt_rx_rrdy);
            if (rx_rok_p)  cnt_rx_rok  <= sat_inc8(cnt_rx_rok);
            if (rx_rerr_p) cnt_rx_rerr <= sat_inc8(cnt_rx_rerr);
            // Sticky last device primitive; per-`r`/POR reset only.
            if (rx_rerr_p)
                lst_last <= 2'd3;
            else if (rx_rok_p)
                lst_last <= 2'd2;
            else if (rx_rrdy_p)
                lst_last <= 2'd1;
        end
    end

    reg [31:0] evt_seq;
    wire [3:0] evt_n =
        {3'b000, rx_err_p} + {3'b000, rx_pre_p} +
        {3'b000, rx_d2h_p} + {3'b000, tx_wtrm_p} +
        {3'b000, tx_rok_p} + {3'b000, tx_rrdy_p} +
        {3'b000, rx_sof_p} + {3'b000, rx_xrdy_p} +
        {3'b000, rx_raw_p};
    wire [3:0] evt_code =
        (evt_n > 4'd1) ? 4'd9 :
        rx_err_p  ? 4'd8 :
        rx_pre_p  ? 4'd7 :
        rx_d2h_p  ? 4'd6 :
        tx_wtrm_p ? 4'd5 :
        tx_rok_p  ? 4'd4 :
        tx_rrdy_p ? 4'd3 :
        rx_sof_p  ? 4'd2 :
        rx_xrdy_p ? 4'd1 :
        rx_raw_p  ? 4'd10 : 4'd0;
    wire evt_any = (evt_n != 4'd0);

    always @(posedge ctl_clk or negedge ctl_rst_n) begin
        if (!ctl_rst_n)
            evt_seq <= 32'd0;
        else if (evt_any)
            evt_seq <= {evt_seq[27:0], evt_code};
    end

    assign dbg_seq = evt_seq;

    assign dbg_evt_gray = {bin2gray8(cnt_pre),  bin2gray8(cnt_err),
                           bin2gray8(cnt_d2h),  bin2gray8(cnt_sof),
                           bin2gray8(cnt_xrdy), bin2gray8(cnt_wtrm),
                           bin2gray8(cnt_rrdy), bin2gray8(cnt_rok)};

    assign dbg_rxprim_gray = {bin2gray8({6'b0, lst_last}),
                              bin2gray8(cnt_rx_rerr),
                              bin2gray8(cnt_rx_rok),
                              bin2gray8(cnt_rx_rrdy)};

endmodule
