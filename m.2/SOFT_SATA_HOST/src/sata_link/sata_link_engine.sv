module sata_link_engine #(
    parameter integer TX_FIFO_AW = 12,
    parameter integer RX_BUF_AW  = 11,
    parameter integer MAX_FIS_DWORDS = 2049,
    parameter integer T_RRDY = 4096,
    parameter integer T_RDATA = 4096,
    parameter integer T_REND = 4096,
    parameter integer T_RGAP = 4,
    // 0 = standalone engine with its own align bank (unit tests);
    // 1 = top build: decoded dwords come from one shared GTR12 align bank.
    parameter integer SHARED_RX = 0,
    // Backward-compatible link/HBA validator mode.
    parameter integer HBA_RX_VALIDATE_EN = 0
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        enable,

    input  wire        tx_fis_valid,
    input  wire [31:0] tx_fis_data,
    input  wire        tx_fis_last,
    input  wire        tx_fis_abort,
    output wire        tx_fis_ready,
    output reg         tx_fis_done,
    output reg         tx_fis_err,
    output wire        tx_fis_abort_err,

    output reg         rx_fis_valid,
    output reg  [63:0] rx_fis_data,
    output reg  [1:0]  rx_fis_valid_mask,
    output reg         rx_fis_last,
    output reg         rx_fis_err,
    input  wire        rx_fis_ready,
    output wire [7:0]  rx_fis_type,
    input  wire        rx_fis_type_ok,

    /* verilator lint_off UNUSEDSIGNAL */
    input  wire [87:0] rx_data,   // used only when SHARED_RX=0
    input  wire        rx_valid,  // used only when SHARED_RX=0
    /* verilator lint_on UNUSEDSIGNAL */
    input  wire [31:0] rx_d0_s,
    input  wire [31:0] rx_d1_s,
    input  wire [3:0]  rx_k0_s,
    input  wire [3:0]  rx_k1_s,
    input  wire [3:0]  rx_disp0_s,
    input  wire [3:0]  rx_disp1_s,
    input  wire [3:0]  rx_dec0_s,
    input  wire [3:0]  rx_dec1_s,
    input  wire        rx_dword_valid_s,
    input  wire [2:0]  rx_phase_s,
    input  wire        rx_phase_locked_s,
    input  wire        rx_align_hit_s,
    input  wire        tx_full,
    output wire [79:0] tx_data,
    output wire        tx_wren,
    output wire        tx_frame_wren,
    output wire        tx_hold,

    output wire [3:0]  link_state,
    output wire        tx_busy,
    output wire        tx_load_idle,
    output wire [31:0] dbg_link,
    output wire        dbg_d2h_pre,
    // Explicit, non-merged observation-only error cause pulses for the host
    // shadow/SError model (SATA 3.2 14.2.3). They never feed link decisions.
    output reg         err_crc_pulse,
    output reg         err_decode_pulse,
    output reg         err_disparity_pulse,
    output reg         err_unknown_type_pulse,
    output reg         err_handshake_pulse,
    output reg         err_link_seq_pulse,
    output reg         err_internal_pulse,
    output reg         pio_count_err_pulse,

    // Pre-verdict validation sideband (rx_clk domain).
    output wire        rx_val_valid,
    output wire        rx_val_link_good,
    output wire [3:0]  rx_val_fail_cause,
    output wire [7:0]  rx_val_type,
    output wire [12:0] rx_val_len,
    output wire [31:0] rx_val_dw0,
    output wire [31:0] rx_val_dw1,
    output wire [31:0] rx_val_dw2,
    output wire [31:0] rx_val_dw3,
    output wire [31:0] rx_val_dw4,
    output wire [31:0] rx_val_dw5,
    output wire        rx_len_ovf_o,
    output wire        rx_len_ovf_crc_good,
    // Non-verdict RX failure event path.
    output reg         rx_fail_valid,
    output reg  [3:0]  rx_fail_cause,
    output reg  [7:0]  rx_fail_type,
    output reg         rx_fail_type_valid,
    output reg         rx_fail_good_crc,
    output reg         rx_fail_r_err_sent,
    output reg  [12:0] rx_fail_len,
    // Split events and on-wire in-FIS context.
    output reg         rx_sync_escape_evt,
    output reg         tx_sync_escape_evt,
    output wire        rx_in_fis,
    output wire [7:0]  rx_onwire_type,
    output wire        tx_in_fis,
    output wire [7:0]  tx_onwire_type,
    output reg         rx_k283_disparity_evt,
    output reg         rx_illegal_char_disparity_evt,
    // TX failure cause export.
    output reg         tx_fail_valid,
    output reg  [3:0]  tx_fail_cause,
    output reg  [7:0]  tx_fail_type
);

    localparam [4:0] P_NONE  = 5'd0,
                     P_ALIGN = 5'd1,
                     P_CONT  = 5'd2,
                     P_SYNC  = 5'd3,
                     P_R_RDY = 5'd4,
                     P_R_IP  = 5'd5,
                     P_R_OK  = 5'd6,
                     P_R_ERR = 5'd7,
                     P_X_RDY = 5'd8,
                     P_SOF   = 5'd9,
                     P_EOF   = 5'd10,
                     P_WTRM  = 5'd11,
                     P_HOLD  = 5'd12,
                     P_HOLDA = 5'd13,
                     P_DMAT  = 5'd14,
                     P_PMREQ_PP = 5'd15,
                     P_PMREQ_SP = 5'd16,
                     P_PMACK    = 5'd17,
                     P_PMNAK    = 5'd18;

    localparam [31:0] D_ALIGN = 32'h7B4A4ABC,
                      D_CONT  = 32'h9999AA7C,
                      D_SYNC  = 32'hB5B5957C,
                      D_R_RDY = 32'h4A4A957C,
                      D_R_IP  = 32'h5555B57C,
                      D_R_OK  = 32'h3535B57C,
                      D_R_ERR = 32'h5656B57C,
                      D_X_RDY = 32'h5757B57C,
                      D_SOF   = 32'h3737B57C,
                      D_EOF   = 32'hD5D5B57C,
                      D_WTRM  = 32'h5858B57C,
                      D_HOLD  = 32'hD5D5AA7C,
                      D_HOLDA = 32'h9595AA7C;

    localparam [2:0] T_IDLE     = 3'd0,
                     T_XRDY     = 3'd1,
                     T_SOF      = 3'd2,
                     T_DATA     = 3'd3,
                     T_END_EOF  = 3'd4,
                     T_END_WTRM = 3'd5,
                     T_WAIT     = 3'd6;

    localparam [2:0] R_IDLE     = 3'd0,
                     R_WAIT_SOF = 3'd1,
                     R_DATA     = 3'd2,
                     R_VERDICT  = 3'd3,
                     R_END      = 3'd4;


    function automatic [31:0] prim_dword(input [4:0] p);
        begin
            case (p)
                P_ALIGN: prim_dword = D_ALIGN;
                P_CONT:  prim_dword = D_CONT;
                P_SYNC:  prim_dword = D_SYNC;
                P_R_RDY: prim_dword = D_R_RDY;
                P_R_IP:  prim_dword = D_R_IP;
                P_R_OK:  prim_dword = D_R_OK;
                P_R_ERR: prim_dword = D_R_ERR;
                P_X_RDY: prim_dword = D_X_RDY;
                P_SOF:   prim_dword = D_SOF;
                P_EOF:   prim_dword = D_EOF;
                P_WTRM:  prim_dword = D_WTRM;
                P_HOLD:  prim_dword = D_HOLD;
                P_HOLDA: prim_dword = D_HOLDA;
                default: prim_dword = 32'h00000000;
            endcase
        end
    endfunction

    // Parallel CRC-32/MPEG-2 update, polynomial 0x04C11DB7.
    // Bit-identical to the former serial 32-iteration step(); the
    // result rows are XOR reductions of this matrix.
    function automatic [31:0] crc_step(input [31:0] c, input [31:0] d);
        reg [31:0] v;
        reg [31:0] r;
        begin
            v = c ^ d;
            r[ 0] = ^(v & 32'hF7011641);
            r[ 1] = ^(v & 32'h19033AC3);
            r[ 2] = ^(v & 32'hC50763C7);
            r[ 3] = ^(v & 32'h8A0EC78E);
            r[ 4] = ^(v & 32'hE31C995D);
            r[ 5] = ^(v & 32'h313824FB);
            r[ 6] = ^(v & 32'h627049F6);
            r[ 7] = ^(v & 32'h33E185AD);
            r[ 8] = ^(v & 32'h90C21D1B);
            r[ 9] = ^(v & 32'h21843A36);
            r[10] = ^(v & 32'hB409622D);
            r[11] = ^(v & 32'h9F13D21B);
            r[12] = ^(v & 32'hC926B277);
            r[13] = ^(v & 32'h924D64EE);
            r[14] = ^(v & 32'h249AC9DC);
            r[15] = ^(v & 32'h493593B8);
            r[16] = ^(v & 32'h656A3131);
            r[17] = ^(v & 32'hCAD46262);
            r[18] = ^(v & 32'h95A8C4C4);
            r[19] = ^(v & 32'h2B518988);
            r[20] = ^(v & 32'h56A31310);
            r[21] = ^(v & 32'hAD462620);
            r[22] = ^(v & 32'hAD8D5A01);
            r[23] = ^(v & 32'hAC1BA243);
            r[24] = ^(v & 32'h58374486);
            r[25] = ^(v & 32'hB06E890C);
            r[26] = ^(v & 32'h97DC0459);
            r[27] = ^(v & 32'h2FB808B2);
            r[28] = ^(v & 32'h5F701164);
            r[29] = ^(v & 32'hBEE022C8);
            r[30] = ^(v & 32'h7DC04590);
            r[31] = ^(v & 32'hFB808B20);
            crc_step = r;
        end
    endfunction

    reg  [2:0]  tstate;
    reg  [2:0]  rstate;
    reg  [31:0] tx_mem [0:(1<<TX_FIFO_AW)-1];
    reg  [11:0] tx_wptr;
    reg  [11:0] tx_rd;
    reg  [11:0] tx_rd_nxt;
    reg  [31:0] tx_p0_q;
    reg  [31:0] tx_p1_q;
    reg  [11:0] tx_len;
    reg  [11:0] tx_left;
    reg         tx_idle;
    reg         tx_ovf;
    reg         tx_abort_hold;
    reg         tx_abort_consumed;
    reg         tx_abort_q;
    reg         tx_abort_err_q;
    reg         tx_rok_q;
    reg         tx_rerr_q;
    reg  [15:0] tx_to_cnt;
    reg  [2:0]  hold_stretch;

    reg         resp_valid;
    reg  [4:0]  resp_code;
    reg         resp_sent;
    reg         rx_end_seen;
    reg         rx_fis_err_seen;
    reg         rx_pay_release;
    reg         hold_req;

    reg  [31:0] tx_d0_n;
    reg  [31:0] tx_d1_n;
    reg  [3:0]  tx_k0_n;
    reg  [3:0]  tx_k1_n;
    reg         tx_pay0;
    reg         tx_pay1;
    reg         tx_crcw0;
    reg         tx_crcw1;
    reg         tx_want_n;
    reg         tx_filler_n;

    wire [31:0] tx_scr_d0;
    wire [31:0] tx_scr_d1;
    wire [31:0] tx_crc;
    wire        tx_scr_init = (tstate == T_IDLE);
    wire        tx_crc_init = (tstate == T_IDLE);
    wire        tx_accept   = tx_want_n && !tx_full;
    wire        tx_scr_adv0 = tx_accept && (tx_pay0 || tx_crcw0);
    wire        tx_scr_adv1 = tx_accept && tx_pay1;
    wire        tx_crc_adv0 = tx_accept && tx_pay0;
    wire        tx_crc_adv1 = tx_accept && tx_pay1;

    wire [31:0] rx_d0;
    wire [31:0] rx_d1;
    wire [3:0]  rx_k0;
    wire [3:0]  rx_k1;
    wire [3:0]  rx_disp0;
    wire [3:0]  rx_disp1;
    wire [3:0]  rx_dec0;
    wire [3:0]  rx_dec1;
    wire        rx_dword_valid;
    wire        rx_align_hit;
    wire [2:0]  rx_phase;
    wire        rx_phase_locked;
    wire [31:0] rx_clear0;
    wire [31:0] rx_clear1;
    wire [31:0] rx_crc;

    wire [4:0] prim0;
    wire [4:0] prim1;
    wire       prim_valid0;
    wire       prim_valid1;
    wire       prim_err0;
    wire       prim_err1;

    wire rx_sof0 = rx_dword_valid && (prim0 == P_SOF);
    wire rx_sof1 = rx_dword_valid && (prim1 == P_SOF);
    wire rx_eof0 = rx_dword_valid && (prim0 == P_EOF);
    wire rx_eof1 = rx_dword_valid && (prim1 == P_EOF);
    wire rx_hold = rx_dword_valid && ((prim0 == P_HOLD) || (prim1 == P_HOLD));
    wire rx_dmat = rx_dword_valid && ((prim0 == P_DMAT) || (prim1 == P_DMAT));
    wire rx_xrdy = rx_dword_valid && ((prim0 == P_X_RDY) || (prim1 == P_X_RDY));
    wire rx_rrdy = rx_dword_valid && ((prim0 == P_R_RDY) || (prim1 == P_R_RDY));
    wire rx_rok  = rx_dword_valid && ((prim0 == P_R_OK) || (prim1 == P_R_OK));
    wire rx_rerr = rx_dword_valid && ((prim0 == P_R_ERR) || (prim1 == P_R_ERR));
    wire rx_sync = rx_dword_valid && ((prim0 == P_SYNC) || (prim1 == P_SYNC));

    wire rx_data0_ok;
    wire rx_data1_ok;

    reg  rx_cont_active;
    reg  rx_past_prim;
    reg  [4:0] rx_last_prim;
    reg  rx_dmat_pending;
    reg         rx_out_active;
    reg  [11:0] rx_out_left;
    reg  [10:0] rx_out_beat;
    wire d0_real_prim = rx_dword_valid && prim_valid0 && (rx_k0 != 4'b0000);
    wire d1_real_prim = rx_dword_valid && prim_valid1 && (rx_k1 != 4'b0000);
    wire d0_is_cont = d0_real_prim && (prim0 == P_CONT);
    wire d1_is_cont = d1_real_prim && (prim1 == P_CONT);
    wire d0_is_align = d0_real_prim && (prim0 == P_ALIGN);
    wire d1_is_align = d1_real_prim && (prim1 == P_ALIGN);
    wire d0_is_noncont = d0_real_prim && !d0_is_cont && !d0_is_align;
    wire d1_is_noncont = d1_real_prim && !d1_is_cont && !d1_is_align;
    wire d0_has_k = rx_dword_valid && (rx_k0 != 4'b0000);
    wire d1_has_k = rx_dword_valid && (rx_k1 != 4'b0000);
    wire d0_terminates = rx_cont_active && d0_real_prim
                       && !d0_is_cont && !d0_is_align;
    wire rx_cont_after0 = d0_is_cont ? rx_past_prim
                        : (d0_terminates ? 1'b0 : rx_cont_active);
    wire d1_terminates = rx_cont_after0 && d1_real_prim
                       && !d1_is_cont && !d1_is_align;
    wire d0_suppress = rx_cont_active && !d0_terminates;
    wire d1_suppress = rx_cont_after0 && !d1_terminates;
    wire rx_past_after0 = d0_is_cont ? rx_past_prim
                        : (d0_real_prim
                           ? (d0_is_align ? rx_past_prim : 1'b1)
                           : (d0_has_k ? rx_past_prim : 1'b0));
    wire rx_cont_after1 = d1_is_cont ? rx_past_after0
                        : (d1_terminates ? 1'b0 : rx_cont_after0);
    wire rx_past_after1 = d1_is_cont ? rx_past_after0
                        : (d1_real_prim
                           ? (d1_is_align ? rx_past_after0 : 1'b1)
                           : (d1_has_k ? rx_past_after0 : 1'b0));

    wire [4:0] rx_last_prim_after0 = d0_is_noncont ? prim0 : rx_last_prim;
    wire [4:0] rx_last_prim_after1 = d1_is_noncont ? prim1 : rx_last_prim_after0;
    wire rx_cont_hold = (rx_last_prim == P_HOLD)
                     && (rx_cont_active
                         || (d0_is_cont && rx_past_prim)
                         || (d1_is_cont && rx_past_after0));
    wire rx_hold_sustained = rx_hold || rx_cont_hold;
    wire tx_dmat_close = rx_dmat || rx_dmat_pending;
    // SATA 3.2 LR1:3 (p.493) Dword-aware R_WAIT_SOF classification.
    // Valid primitives require valid decode without disparity/decode error.
    wire vprim0 = prim_valid0 && !prim_err0 && (rx_k0 != 4'b0000);
    wire vprim1 = prim_valid1 && !prim_err1 && (rx_k1 != 4'b0000);
    wire xrdy0  = rx_dword_valid && vprim0 && (prim0 == P_X_RDY);
    wire xrdy1  = rx_dword_valid && vprim1 && (prim1 == P_X_RDY);
    wire sofp0  = rx_dword_valid && vprim0 && (prim0 == P_SOF);
    wire sofp1  = rx_dword_valid && vprim1 && (prim1 == P_SOF);
    wire align0 = rx_dword_valid && vprim0 && (prim0 == P_ALIGN);
    wire align1 = rx_dword_valid && vprim1 && (prim1 == P_ALIGN);
    wire cont0  = rx_dword_valid && vprim0 && (prim0 == P_CONT);
    wire cont1  = rx_dword_valid && vprim1 && (prim1 == P_CONT);
    wire cont_xrdy0 = rx_cont_active && (rx_last_prim == P_X_RDY);
    wire cont_xrdy1 = rx_cont_after0 && (rx_last_prim_after0 == P_X_RDY);
    wire cont_ok0 = cont0 && (rx_last_prim == P_X_RDY) && rx_past_prim;
    wire cont_ok1 = cont1 && (rx_last_prim_after0 == P_X_RDY)
                    && rx_past_after0;
    wire ignored0 = cont_xrdy0 && !d0_terminates && !cont0;
    wire ignored1 = cont_xrdy1 && !d1_terminates && !cont1;
    wire d0_wait_ok = xrdy0 || align0 || cont_ok0 || ignored0;
    wire d1_wait_ok = xrdy1 || align1 || cont_ok1 || ignored1;
    wire d0_wait_err = rx_dword_valid && !d0_wait_ok && !sofp0;
    wire d1_wait_err = rx_dword_valid && !d1_wait_ok && !sofp1;
    wire idle_start1 = (rstate == R_IDLE) && rx_dword_valid && xrdy0
                       && sofp1 && !rx_out_active && !d0_wait_err;
    wire rx_start0 = (rstate == R_WAIT_SOF) && sofp0;
    wire rx_start1 = ((rstate == R_WAIT_SOF) && sofp1 && !d0_wait_err)
                     || idle_start1;
    wire rx_start  = rx_start0 || rx_start1;
    wire wait_sof_err = (rstate == R_WAIT_SOF) && rx_dword_valid
                        && (d0_wait_err || (!sofp0 && d1_wait_err));
    wire idle_wait_err = (rstate == R_IDLE) && rx_dword_valid && xrdy0
                         && !rx_out_active && d1_wait_err;
    wire rx_d0_payload = ((rstate == R_DATA) || rx_start0)
                       && rx_data0_ok && !d0_suppress;
    wire rx_d1_payload = ((rstate == R_DATA) || rx_start0) && !rx_sof1
                       && !rx_eof0 && rx_data1_ok && !d1_suppress;
    wire rx_scr_init = (rstate == R_IDLE) || ((rstate == R_WAIT_SOF) && !rx_start);
    wire rx_crc_init = rx_scr_init;
    wire rx_scr_adv0 = rx_dword_valid && rx_d0_payload;
    wire rx_scr_adv1 = rx_dword_valid && rx_d1_payload;
    wire rx_crc_adv0 = rx_scr_adv0;
    wire rx_crc_adv1 = rx_scr_adv1;

    reg  [31:0] rx_pend;
    reg         rx_pend_valid;
    reg  [10:0] rx_wptr;
    reg  [12:0] rx_len;
    reg  [1:0]  rx_inc_q;
    reg         rx_len_ovf;
    reg  [15:0] rx_to_cnt;
    reg  [3:0]  rx_gap_cnt;
    reg         rx_code_err;

    localparam [12:0] RX_LEN_LIMIT = 13'(MAX_FIS_DWORDS);
    localparam [12:0] RX_LEN_SAT   = RX_LEN_LIMIT + 13'd2;
    localparam [11:0] TX_LIMIT     = 12'(MAX_FIS_DWORDS);
    wire [12:0] rx_len_inc = rx_len + {11'd0, rx_inc_q};
    wire [12:0] rx_frame_len_n = rx_len_inc - 13'd1;
    wire        rx_len_ovf_now = (rx_len_inc > (RX_LEN_LIMIT + 13'd1));

    // SATA 3.2 15.4.3.3 PIO transfer-count context. The link boundary sees
    // only link-good PIO Setup fields; transport-level validation stays in
    // the PIO parser. Capture the first five FIS Dwords for DW0 (D bit) and
    // DW4 (Transfer Count) without adding a new memory read port.
    reg  [12:0] pio_cap_idx;
    reg         pio_cap_d_bit;
    reg  [15:0] pio_cap_tc;
    reg         pio_rx_ctx_valid;
    reg  [15:0] pio_rx_expected_bytes;

    wire [12:0] pio_cap_base_w = rx_start ? 13'd0 : pio_cap_idx;
    wire [12:0] pio_cap_idx1_w = pio_cap_base_w + (rx_d0_payload ? 13'd1 : 13'd0);
    wire [12:0] pio_cap_idx_next_w = pio_cap_base_w
                                     + (rx_d0_payload ? 13'd1 : 13'd0)
                                     + (rx_d1_payload ? 13'd1 : 13'd0);
    wire [12:0] pio_data_payload_dw_w = (rx_frame_len_n > 13'd1)
                                        ? (rx_frame_len_n - 13'd1) : 13'd0;
    wire [16:0] pio_data_bytes_w = {2'b00, pio_data_payload_dw_w, 2'b00};
    wire [16:0] pio_expected_ext_w = {1'b0, pio_rx_expected_bytes};
    wire pio_count_match_w = (pio_expected_ext_w[1:0] == 2'b10)
        ? ((pio_data_bytes_w == pio_expected_ext_w)
           || (pio_data_bytes_w == (pio_expected_ext_w + 17'd2)))
        : (pio_data_bytes_w == pio_expected_ext_w);
    wire pio_count_bad_w = pio_rx_ctx_valid && (rx_fis_type == 8'h46)
                           && !pio_count_match_w;
    wire rx_verdict_good_pre_type_w = (rx_crc == 32'd0)
        && (rx_frame_len_n != 13'd0)
        && !rx_len_ovf && !rx_len_ovf_now && !rx_code_err
        && ({19'd0, rx_frame_len_n} <= MAX_FIS_DWORDS);
    wire rx_verdict_base_ok_w = rx_verdict_good_pre_type_w
        && rx_fis_type_ok;
    // Verdict-time fail-cause bitmask (bit0 CRC, bit1 decode,
    // bit2 len_ovf/gap/truncation, bit3 PIO-count mismatch).  rx_val_valid
    // is presented combinationally during R_VERDICT from stable captured
    // fields; mode1 HBA validator returns accept on rx_fis_type_ok.
    wire rx_len_ovf_w = rx_len_ovf || rx_len_ovf_now
        || ({19'd0, rx_frame_len_n} > MAX_FIS_DWORDS);
    wire rx_len_ovf_crc_good_w = (rx_crc == 32'd0) && !rx_code_err
        && rx_len_ovf_w;
    wire [3:0] rx_val_fail_cause_w = {
        pio_count_bad_w,
        (rx_len_ovf_w || (rx_frame_len_n == 13'd0)),
        rx_code_err,
        (rx_crc != 32'd0)
    };
    wire rx_link_good_w = rx_verdict_good_pre_type_w && !pio_count_bad_w;
    reg  [7:0] rx_fis_type_q;
    assign rx_val_valid       = (HBA_RX_VALIDATE_EN != 0)
                                && (rstate == R_VERDICT);
    assign rx_val_link_good   = rx_link_good_w;
    assign rx_val_fail_cause  = rx_val_fail_cause_w;
    assign rx_val_type        = rx_fis_type_q;
    assign rx_val_len         = rx_frame_len_n;
    assign rx_len_ovf_o       = rx_len_ovf_w;
    assign rx_len_ovf_crc_good= rx_len_ovf_crc_good_w;

    reg [31:0] rx_hdr0, rx_hdr1, rx_hdr2, rx_hdr3, rx_hdr4, rx_hdr5;
    reg [12:0] rx_hdr_idx;
    reg        rx_type_seen;
    reg [7:0]  rx_type_latched;
    reg [7:0]  tx_fis_type_q;
    assign rx_val_dw0 = rx_hdr0;
    assign rx_val_dw1 = rx_hdr1;
    assign rx_val_dw2 = rx_hdr2;
    assign rx_val_dw3 = rx_hdr3;
    assign rx_val_dw4 = rx_hdr4;
    assign rx_val_dw5 = rx_hdr5;
    assign rx_in_fis     = (rstate == R_DATA) || (rstate == R_VERDICT);
    assign rx_onwire_type= rx_fis_type_q;
    assign tx_in_fis     = (tstate == T_SOF) || (tstate == T_DATA)
                        || (tstate == T_END_EOF) || (tstate == T_END_WTRM)
                        || (tstate == T_WAIT);
    assign tx_onwire_type= tx_fis_type_q;

    wire [12:0] hdr_idx0_w = rx_start ? 13'd0 : rx_hdr_idx;
    wire [12:0] hdr_idx1_w = hdr_idx0_w + (rx_d0_payload ? 13'd1 : 13'd0);
    wire [12:0] hdr_idx_next_w = hdr_idx0_w
                               + (rx_d0_payload ? 13'd1 : 13'd0)
                               + (rx_d1_payload ? 13'd1 : 13'd0);

    // Per-character K28.3 mask and split disparity/illegal-char detection.
    wire [3:0] k283_mask0 = {
        (rx_k0[3] && (rx_d0[31:24] == 8'h7C)),
        (rx_k0[2] && (rx_d0[23:16] == 8'h7C)),
        (rx_k0[1] && (rx_d0[15:8]  == 8'h7C)),
        (rx_k0[0] && (rx_d0[7:0]   == 8'h7C))
    };
    wire [3:0] k283_mask1 = {
        (rx_k1[3] && (rx_d1[31:24] == 8'h7C)),
        (rx_k1[2] && (rx_d1[23:16] == 8'h7C)),
        (rx_k1[1] && (rx_d1[15:8]  == 8'h7C)),
        (rx_k1[0] && (rx_d1[7:0]   == 8'h7C))
    };
    wire [3:0] disp_other0 = rx_disp0 & ~k283_mask0;
    wire [3:0] disp_other1 = rx_disp1 & ~k283_mask1;
    wire any_k283_disp = (|(rx_disp0 & k283_mask0))
                       || (|(rx_disp1 & k283_mask1));
    wire any_illegal_char = (|disp_other0) || (|disp_other1)
                          || (|rx_dec0) || (|rx_dec1);
    wire tx_sync_now = (HBA_RX_VALIDATE_EN != 0)
                    && rx_dword_valid && rx_sync
                    && ((tstate == T_SOF) || (tstate == T_DATA)
                        || (tstate == T_END_EOF) || (tstate == T_END_WTRM)
                        || (tstate == T_WAIT));
    wire rx_sync_now = (HBA_RX_VALIDATE_EN != 0)
                    && rx_dword_valid && rx_sync
                    && ((rstate == R_DATA) || (rstate == R_WAIT_SOF));
    wire [7:0] tx_cur_type_w = (tx_wptr == 12'd0)
                             ? tx_fis_data[7:0] : tx_fis_type_q;
    wire pio_setup_good_len_tc_w = (rx_fis_type == 8'h5F)
        && (rx_frame_len_n == 13'd5)
        && pio_cap_d_bit
        && (pio_cap_tc != 16'd0)
        && !pio_cap_tc[0];
    reg  [63:0] rx_mem [0:(1<<RX_BUF_AW)-1];

    reg  [31:0] rx_pend_n;
    reg         rx_pend_valid_n;
    reg  [10:0] rx_wptr_n;
    reg  [63:0] rx_wdata_n;
    reg         rx_we_n;
    reg  [3:0]  rx_dcount_n;
    reg         rx_we_done_n;

    wire rx_frame_cycle = rx_start || (rstate == R_DATA);
    wire [10:0] rx_wbase = rx_start ? 11'd0 : rx_wptr;
    wire [31:0] rx_pend_base = rx_start ? 32'd0 : rx_pend;
    wire        rx_pend_base_valid = rx_start ? 1'b0 : rx_pend_valid;

    wire rx_prim0_ok = (prim0 == P_ALIGN) || (prim0 == P_CONT)
                    || (prim0 == P_HOLD) || (prim0 == P_HOLDA)
                    || (prim0 == P_EOF) || (prim0 == P_R_RDY)
                    || (prim0 == P_R_IP) || (prim0 == P_R_OK)
                    || (prim0 == P_R_ERR) || (prim0 == P_X_RDY)
                    || (prim0 == P_DMAT) || (prim0 == P_PMREQ_PP)
                    || (prim0 == P_PMREQ_SP) || (prim0 == P_PMACK)
                    || (prim0 == P_PMNAK);
    wire rx_prim1_ok = (prim1 == P_ALIGN) || (prim1 == P_CONT)
                    || (prim1 == P_HOLD) || (prim1 == P_HOLDA)
                    || (prim1 == P_EOF) || (prim1 == P_R_RDY)
                    || (prim1 == P_R_IP) || (prim1 == P_R_OK)
                    || (prim1 == P_R_ERR) || (prim1 == P_X_RDY)
                    || (prim1 == P_DMAT) || (prim1 == P_PMREQ_PP)
                    || (prim1 == P_PMREQ_SP) || (prim1 == P_PMACK)
                    || (prim1 == P_PMNAK);
    wire rx_bad_prim = rx_dword_valid && !rx_eof0
                    && ((prim_valid0 && !rx_prim0_ok && !d0_suppress)
                        || (prim_valid1 && !rx_prim1_ok && !d1_suppress));
    // SATA 3.2 15.3.2.2: retain 8b/10b decode/disparity errors until the
    // frame closes and then acknowledge with R_ERR, rather than aborting on
    // the error Dword.  Errors in the slot after EOF belong to the next
    // word, not to this frame.
    wire rx_bad_err  = rx_dword_valid
                    && ((prim_err0 && !d0_suppress && !rx_start1)
                        || (prim_err1 && !rx_eof0 && !d1_suppress));

    wire [31:0] tx_p0 = tx_p0_q;
    wire [31:0] tx_p1 = tx_p1_q;
    wire [31:0] tx_crc_after0 = crc_step(tx_crc, tx_p0_q);
    assign tx_wren = tx_accept;
    // The standalone engine still emits HOLDA on tx_wren for unit tests.
    // The top uses tx_frame_wren for the TX FIFO and carries HOLDA on the
    // separate tx_hold control path, so a queued frame cannot delay it.
    assign tx_frame_wren = tx_wren && !tx_filler_n && !hold_req;
    assign tx_hold = hold_req;
    assign tx_fis_ready = tx_idle & enable & !tx_fis_abort & !tx_abort_hold;
    assign tx_load_idle = tx_idle;
    wire tx_completion = ((tstate == T_END_EOF) || (tstate == T_END_WTRM)
                          || (tstate == T_WAIT))
                         && (rx_rok || rx_rerr || tx_rok_q || tx_rerr_q);
    wire tx_abort_active = tx_fis_abort || !enable;
    wire tx_abort_loaded = (tx_wptr != 12'd0) || !tx_idle || tx_ovf
                       || (tstate != T_IDLE);
    wire tx_abort_qual = tx_abort_active && tx_abort_loaded;
    wire tx_abort_evt = tx_abort_qual && !tx_abort_q;
    wire tx_abort_take = tx_abort_evt && !tx_completion;
    assign tx_fis_abort_err = tx_abort_take | tx_abort_err_q;

    wire [31:0] tx_word_d0 = (tx_k0_n == 4'b0001) ? tx_d0_n :
                             (tx_pay0 || tx_crcw0) ? tx_scr_d0 : tx_d0_n;
    wire [31:0] tx_word_d1 = (tx_k1_n == 4'b0001) ? tx_d1_n :
                             (tx_pay1 || tx_crcw1) ? tx_scr_d1 : tx_d1_n;

    /* verilator lint_off PINCONNECTEMPTY */
    generate
        if (SHARED_RX != 0) begin : g_shared_rx
            // R6: decode the primitive metadata combinationally from the
            // incoming aligned word BEFORE the existing one-word register.
            // The raw word and its decoded metadata are captured together, so
            // the engine still sees exactly one word after align; no second
            // metadata register and no extra latency are added.
            wire [4:0] pre_prim0, pre_prim1;
            wire       pre_prim_valid0, pre_prim_valid1;
            wire       pre_prim_err0, pre_prim_err1;
            wire       pre_data0_ok = rx_dword_valid_s
                                   && !pre_prim_valid0 && !pre_prim_err0
                                   && (rx_k0_s == 4'b0000);
            wire       pre_data1_ok = rx_dword_valid_s
                                   && !pre_prim_valid1 && !pre_prim_err1
                                   && (rx_k1_s == 4'b0000);
            sata_link_primitive #(.HBA_RX_VALIDATE_EN(HBA_RX_VALIDATE_EN)) u_prim0_pre (
                .dword       (rx_d0_s),
                .charisk     (rx_k0_s),
                .disperr     (rx_disp0_s),
                .notintable  (rx_dec0_s),
                .prim        (pre_prim0),
                .prim_valid  (pre_prim_valid0),
                .error       (pre_prim_err0),
                .enc_sel     (5'd0),
                .enc_dword   (),
                .enc_charisk (),
                .enc_valid   ()
            );
            sata_link_primitive #(.HBA_RX_VALIDATE_EN(HBA_RX_VALIDATE_EN)) u_prim1_pre (
                .dword       (rx_d1_s),
                .charisk     (rx_k1_s),
                .disperr     (rx_disp1_s),
                .notintable  (rx_dec1_s),
                .prim        (pre_prim1),
                .prim_valid  (pre_prim_valid1),
                .error       (pre_prim_err1),
                .enc_sel     (5'd0),
                .enc_dword   (),
                .enc_charisk (),
                .enc_valid   ()
            );

            reg [31:0] eng_rx_d0, eng_rx_d1;
            reg [3:0]  eng_rx_k0, eng_rx_k1;
            reg [3:0]  eng_rx_disp0, eng_rx_disp1;
            reg [3:0]  eng_rx_dec0, eng_rx_dec1;
            reg [4:0]  eng_prim0, eng_prim1;
            reg        eng_prim_valid0, eng_prim_valid1;
            reg        eng_prim_err0, eng_prim_err1;
            reg        eng_data0_ok, eng_data1_ok;
            reg        eng_rx_dword_valid;
            reg [2:0]  eng_rx_phase;
            reg        eng_rx_phase_locked;
            reg        eng_rx_align_hit;
            always @(posedge clk or negedge rst_n) begin
                if (!rst_n) begin
                    eng_rx_d0          <= 32'b0;
                    eng_rx_d1          <= 32'b0;
                    eng_rx_k0          <= 4'b0;
                    eng_rx_k1          <= 4'b0;
                    eng_rx_disp0       <= 4'b0;
                    eng_rx_disp1       <= 4'b0;
                    eng_rx_dec0        <= 4'b0;
                    eng_rx_dec1        <= 4'b0;
                    eng_prim0          <= 5'b0;
                    eng_prim1          <= 5'b0;
                    eng_prim_valid0    <= 1'b0;
                    eng_prim_valid1    <= 1'b0;
                    eng_prim_err0      <= 1'b0;
                    eng_prim_err1      <= 1'b0;
                    eng_data0_ok       <= 1'b0;
                    eng_data1_ok       <= 1'b0;
                    eng_rx_dword_valid <= 1'b0;
                    eng_rx_phase       <= 3'b0;
                    eng_rx_phase_locked<= 1'b0;
                    eng_rx_align_hit   <= 1'b0;
                end else begin
                    eng_rx_d0          <= rx_d0_s;
                    eng_rx_d1          <= rx_d1_s;
                    eng_rx_k0          <= rx_k0_s;
                    eng_rx_k1          <= rx_k1_s;
                    eng_rx_disp0       <= rx_disp0_s;
                    eng_rx_disp1       <= rx_disp1_s;
                    eng_rx_dec0        <= rx_dec0_s;
                    eng_rx_dec1        <= rx_dec1_s;
                    eng_prim0          <= pre_prim0;
                    eng_prim1          <= pre_prim1;
                    eng_prim_valid0    <= pre_prim_valid0;
                    eng_prim_valid1    <= pre_prim_valid1;
                    eng_prim_err0      <= pre_prim_err0;
                    eng_prim_err1      <= pre_prim_err1;
                    eng_data0_ok       <= pre_data0_ok;
                    eng_data1_ok       <= pre_data1_ok;
                    eng_rx_dword_valid <= rx_dword_valid_s;
                    eng_rx_phase       <= rx_phase_s;
                    eng_rx_phase_locked<= rx_phase_locked_s;
                    eng_rx_align_hit   <= rx_align_hit_s;
                end
            end
            assign rx_d0          = eng_rx_d0;
            assign rx_d1          = eng_rx_d1;
            assign rx_k0          = eng_rx_k0;
            assign rx_k1          = eng_rx_k1;
            assign rx_disp0       = eng_rx_disp0;
            assign rx_disp1       = eng_rx_disp1;
            assign rx_dec0        = eng_rx_dec0;
            assign rx_dec1        = eng_rx_dec1;
            assign prim0          = eng_prim0;
            assign prim1          = eng_prim1;
            assign prim_valid0    = eng_prim_valid0;
            assign prim_valid1    = eng_prim_valid1;
            assign prim_err0      = eng_prim_err0;
            assign prim_err1      = eng_prim_err1;
            assign rx_data0_ok    = eng_data0_ok;
            assign rx_data1_ok    = eng_data1_ok;
            assign rx_dword_valid = eng_rx_dword_valid;
            assign rx_phase       = eng_rx_phase;
            assign rx_phase_locked= eng_rx_phase_locked;
            assign rx_align_hit   = eng_rx_align_hit;
        end else begin : g_local_rx
            sata_link_rx_align #(.HOLD_GAP(1)) u_rx_align (
                .clk          (clk),
                .rst_n        (rst_n),
                .rx_valid     (rx_valid),
                .rx_data      (rx_data),
                .d0           (rx_d0),
                .d1           (rx_d1),
                .k0           (rx_k0),
                .k1           (rx_k1),
                .disp0        (rx_disp0),
                .disp1        (rx_disp1),
                .dec0         (rx_dec0),
                .dec1         (rx_dec1),
                .dword_valid  (rx_dword_valid),
                .phase        (rx_phase),
                .phase_locked (rx_phase_locked),
                .align_hit    (rx_align_hit)
            );
            sata_link_primitive #(.HBA_RX_VALIDATE_EN(HBA_RX_VALIDATE_EN)) u_prim0_local (
                .dword       (rx_d0),
                .charisk     (rx_k0),
                .disperr     (rx_disp0),
                .notintable  (rx_dec0),
                .prim        (prim0),
                .prim_valid  (prim_valid0),
                .error       (prim_err0),
                .enc_sel     (5'd0),
                .enc_dword   (),
                .enc_charisk (),
                .enc_valid   ()
            );
            sata_link_primitive #(.HBA_RX_VALIDATE_EN(HBA_RX_VALIDATE_EN)) u_prim1_local (
                .dword       (rx_d1),
                .charisk     (rx_k1),
                .disperr     (rx_disp1),
                .notintable  (rx_dec1),
                .prim        (prim1),
                .prim_valid  (prim_valid1),
                .error       (prim_err1),
                .enc_sel     (5'd0),
                .enc_dword   (),
                .enc_charisk (),
                .enc_valid   ()
            );
            assign rx_data0_ok = rx_dword_valid
                              && !prim_valid0 && !prim_err0
                              && (rx_k0 == 4'b0000);
            assign rx_data1_ok = rx_dword_valid
                              && !prim_valid1 && !prim_err1
                              && (rx_k1 == 4'b0000);
        end
    endgenerate
    /* verilator lint_on PINCONNECTEMPTY */

    /* verilator lint_off PINCONNECTEMPTY */
    sata_link_scrambler u_scr_tx (
        .clk   (clk),
        .rst_n (rst_n),
        .init  (tx_scr_init),
        .adv0  (tx_scr_adv0),
        .adv1  (tx_scr_adv1),
        .din0  (tx_d0_n),
        .din1  (tx_d1_n),
        .dout0 (tx_scr_d0),
        .dout1 (tx_scr_d1),
        .state (),
        .res   ()
    );

    wire [31:0] crc_din0 = tx_p0_q;
    wire [31:0] crc_din1 = (tstate == T_SOF) ? tx_p0_q : tx_p1_q;

    sata_link_crc32 u_crc_tx (
        .clk   (clk),
        .rst_n (rst_n),
        .init  (tx_crc_init),
        .adv0  (tx_crc_adv0),
        .adv1  (tx_crc_adv1),
        .din0  (crc_din0),
        .din1  (crc_din1),
        .crc   (tx_crc)
    );

    sata_link_scrambler u_scr_rx (
        .clk   (clk),
        .rst_n (rst_n),
        .init  (rx_scr_init),
        .adv0  (rx_scr_adv0),
        .adv1  (rx_scr_adv1),
        .din0  (rx_d0),
        .din1  (rx_d1),
        .dout0 (rx_clear0),
        .dout1 (rx_clear1),
        .state (),
        .res   ()
    );

    sata_link_crc32 u_crc_rx (
        .clk   (clk),
        .rst_n (rst_n),
        .init  (rx_crc_init),
        .adv0  (rx_crc_adv0),
        .adv1  (rx_crc_adv1),
        .din0  (rx_clear0),
        .din1  (rx_clear1),
        .crc   (rx_crc)
    );

    reg  [8:0] tx_cad_cnt;
    reg        tx_cad_pending;
    wire       tx_cad_ins = tx_cad_pending && enable
                         && ((tstate == T_IDLE) || (tstate == T_XRDY)
                             || (tstate == T_DATA) || (tstate == T_END_WTRM)
                             || (tstate == T_WAIT));
    // R4: second word-side register before the cadence compare.  The compare
    // still uses the final (post-scramble/post-CRC) outgoing word, only one
    // cadence cycle later; pre-CRC data is not compared.
    reg [31:0] tx_cad_d0_q, tx_cad_d1_q;
    reg [3:0]  tx_cad_k0_q, tx_cad_k1_q;
    wire       tx_word_align = (tx_cad_d0_q == D_ALIGN)
                            && (tx_cad_d1_q == D_ALIGN)
                            && (tx_cad_k0_q == 4'b0001)
                            && (tx_cad_k1_q == 4'b0001);

    wire resp_final = resp_valid
                   && ((resp_code == P_R_OK) || (resp_code == P_R_ERR));
    wire resp_final_pending = resp_final && !resp_sent;
    wire resp_accept_now = (rstate == R_END) && resp_final && tx_accept
                        && !hold_req && (tstate == T_IDLE) && !tx_cad_ins;
    wire rend_expire = (rstate == R_END)
                       && ({16'd0, rx_to_cnt} >= T_REND);
    wire rend_abort = rend_expire && resp_final_pending && !resp_accept_now;

    always @* begin
        tx_rd_nxt = tx_rd;
        if (tstate == T_SOF) begin
            if (tx_accept && !hold_req)
                tx_rd_nxt = 12'd1;
        end else if (tstate == T_DATA) begin
            if (tx_accept && !hold_req && !tx_cad_ins) begin
                if (tx_left >= 12'd2)
                    tx_rd_nxt = tx_rd + 12'd2;
                else if (tx_left == 12'd1)
                    tx_rd_nxt = tx_rd + 12'd1;
            end
        end
    end

    always @(posedge clk) begin
        tx_p0_q <= tx_mem[tx_rd_nxt[TX_FIFO_AW-1:0]];
        tx_p1_q <= tx_mem[(tx_rd_nxt + 12'd1) & ((1<<TX_FIFO_AW)-1)];
    end

    sata_link_tx_pack u_tx_pack (
        .d0         (tx_word_d0),
        .d1         (tx_word_d1),
        .k0         (tx_k0_n),
        .k1         (tx_k1_n),
        .valid0     (1'b1),
        .valid1     (1'b1),
        .word       (tx_data),
        .word_valid ()
    );
    /* verilator lint_on PINCONNECTEMPTY */

    always @* begin
        tx_d0_n   = D_SYNC;
        tx_d1_n   = D_SYNC;
        tx_k0_n   = 4'b0001;
        tx_k1_n   = 4'b0001;
        tx_pay0   = 1'b0;
        tx_pay1   = 1'b0;
        tx_crcw0  = 1'b0;
        tx_crcw1  = 1'b0;
        tx_want_n = enable;
        tx_filler_n = 1'b0;

        if (enable && tx_cad_ins) begin
            tx_d0_n = D_ALIGN;
            tx_d1_n = D_ALIGN;
        end else if (enable && hold_req) begin
            tx_d0_n = D_HOLDA;
            tx_d1_n = D_HOLDA;
        end else if (enable && (tstate == T_IDLE)) begin
            if (resp_valid && (!resp_final || !resp_sent)) begin
                tx_d0_n = prim_dword(resp_code);
                tx_d1_n = prim_dword(resp_code);
            end else begin
                tx_d0_n = D_SYNC;
                tx_d1_n = D_SYNC;
                tx_filler_n = 1'b1;
            end
        end else if (enable && (tstate == T_XRDY)) begin
            tx_d0_n = D_X_RDY;
            tx_d1_n = D_X_RDY;
            tx_filler_n = 1'b1;
        end else if (enable && (tstate == T_SOF)) begin
            tx_d0_n = D_SOF;
            tx_d1_n = tx_p0;
            tx_k1_n = 4'b0000;
            tx_pay1 = 1'b1;
        end else if (enable && (tstate == T_DATA)) begin
            if (tx_left >= 12'd2) begin
                tx_d0_n = tx_p0;
                tx_d1_n = tx_p1;
                tx_k0_n = 4'b0000;
                tx_k1_n = 4'b0000;
                tx_pay0 = 1'b1;
                tx_pay1 = 1'b1;
            end else if (tx_left == 12'd1) begin
                tx_d0_n = tx_p0;
                tx_d1_n = tx_crc_after0;
                tx_k0_n = 4'b0000;
                tx_k1_n = 4'b0000;
                tx_pay0 = 1'b1;
                tx_crcw1 = 1'b1;
            end else begin
                tx_d0_n = tx_crc;
                tx_d1_n = D_EOF;
                tx_k0_n = 4'b0000;
                tx_k1_n = 4'b0001;
                tx_crcw0 = 1'b1;
            end
        end else if (enable && (tstate == T_END_EOF)) begin
            tx_d0_n = D_EOF;
            tx_d1_n = D_WTRM;
        end else if (enable && ((tstate == T_END_WTRM) || (tstate == T_WAIT))) begin
            tx_d0_n = D_WTRM;
            tx_d1_n = D_WTRM;
        end
    end

    always @* begin
        rx_pend_n       = rx_pend_base;
        rx_pend_valid_n = rx_pend_base_valid;
        rx_wptr_n       = rx_wbase;
        rx_wdata_n      = 64'd0;
        rx_we_n         = 1'b0;
        rx_dcount_n     = 4'd0;
        rx_we_done_n    = 1'b0;

        if (rx_frame_cycle && rx_dword_valid && rx_d0_payload) begin
            rx_dcount_n = rx_dcount_n + 4'd1;
            if (rx_pend_valid_n) begin
                rx_wdata_n      = {rx_clear0, rx_pend_n};
                rx_we_n         = 1'b1;
                rx_we_done_n    = 1'b1;
                rx_pend_valid_n = 1'b0;
            end else begin
                rx_pend_n       = rx_clear0;
                rx_pend_valid_n = 1'b1;
            end
        end

        if (rx_frame_cycle && rx_dword_valid && rx_d1_payload) begin
            rx_dcount_n = rx_dcount_n + 4'd1;
            if (rx_we_done_n) begin
                rx_pend_n       = rx_clear1;
                rx_pend_valid_n = 1'b1;
            end else if (rx_pend_valid_n) begin
                rx_wdata_n      = {rx_clear1, rx_pend_n};
                rx_we_n         = 1'b1;
                rx_we_done_n    = 1'b1;
                rx_pend_valid_n = 1'b0;
            end else begin
                rx_pend_n       = rx_clear1;
                rx_pend_valid_n = 1'b1;
            end
        end

    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_cad_cnt     <= 9'd0;
            tx_cad_pending <= 1'b0;
            tx_cad_d0_q    <= 32'd0;
            tx_cad_d1_q    <= 32'd0;
            tx_cad_k0_q    <= 4'd0;
            tx_cad_k1_q    <= 4'd0;
        end else begin
            tx_cad_d0_q <= tx_word_d0;
            tx_cad_d1_q <= tx_word_d1;
            tx_cad_k0_q <= tx_k0_n;
            tx_cad_k1_q <= tx_k1_n;
            if (!enable) begin
                tx_cad_cnt     <= 9'd0;
                tx_cad_pending <= 1'b0;
            end else if (tx_accept && !hold_req) begin
                if (tx_cad_ins || tx_word_align) begin
                    tx_cad_cnt     <= 9'd0;
                    tx_cad_pending <= 1'b0;
                end else begin
                    if (tx_cad_cnt >= 9'd126)
                        tx_cad_pending <= 1'b1;
                    if (tx_cad_cnt <= 9'd509)
                        tx_cad_cnt <= tx_cad_cnt + 9'd2;
                    else
                        tx_cad_cnt <= 9'd511;
                end
            end
        end
    end

    always @(posedge clk) begin
        if (!rst_n) begin
            tstate        <= T_IDLE;
            rstate        <= R_IDLE;
            tx_wptr       <= 12'd0;
            tx_rd         <= 12'd0;
            tx_len        <= 12'd0;
            tx_left       <= 12'd0;
            tx_idle       <= 1'b1;
            tx_ovf        <= 1'b0;
            tx_abort_hold <= 1'b0;
            tx_abort_consumed <= 1'b0;
            tx_abort_q    <= 1'b0;
            tx_abort_err_q <= 1'b0;
            tx_rok_q      <= 1'b0;
            tx_rerr_q     <= 1'b0;
            tx_to_cnt     <= 16'd0;
            resp_valid    <= 1'b0;
            resp_code     <= P_NONE;
            resp_sent     <= 1'b0;
            rx_end_seen   <= 1'b0;
            rx_fis_err_seen <= 1'b0;
            rx_pay_release <= 1'b0;
            hold_req      <= 1'b0;
            rx_cont_active <= 1'b0;
            rx_past_prim  <= 1'b0;
            rx_last_prim  <= P_NONE;
            rx_dmat_pending <= 1'b0;
            rx_pend       <= 32'd0;
            rx_pend_valid <= 1'b0;
            rx_wptr       <= 11'd0;
            rx_len        <= 13'd0;
            rx_inc_q      <= 2'd0;
            rx_len_ovf    <= 1'b0;
            rx_to_cnt     <= 16'd0;
            rx_gap_cnt    <= 4'd0;
            rx_code_err   <= 1'b0;
            rx_out_active <= 1'b0;
            rx_out_left   <= 12'd0;
            rx_out_beat   <= 11'd0;
            rx_fis_valid  <= 1'b0;
            rx_fis_valid_mask <= 2'b00;
            rx_fis_last   <= 1'b0;
            rx_fis_err    <= 1'b0;
            tx_fis_done   <= 1'b0;
            tx_fis_err    <= 1'b0;
            err_crc_pulse <= 1'b0;
            err_decode_pulse <= 1'b0;
            err_disparity_pulse <= 1'b0;
            err_unknown_type_pulse <= 1'b0;
            err_handshake_pulse <= 1'b0;
            err_link_seq_pulse <= 1'b0;
            err_internal_pulse <= 1'b0;
            pio_count_err_pulse <= 1'b0;
            rx_hdr0 <= 32'd0; rx_hdr1 <= 32'd0; rx_hdr2 <= 32'd0;
            rx_hdr3 <= 32'd0; rx_hdr4 <= 32'd0; rx_hdr5 <= 32'd0;
            rx_hdr_idx <= 13'd0;
            rx_type_seen <= 1'b0;
            rx_type_latched <= 8'd0;
            tx_fis_type_q <= 8'd0;
            rx_fail_valid <= 1'b0;
            rx_fail_cause <= 4'd0;
            rx_fail_type <= 8'd0;
            rx_fail_type_valid <= 1'b0;
            rx_fail_good_crc <= 1'b0;
            rx_fail_r_err_sent <= 1'b0;
            rx_fail_len <= 13'd0;
            rx_sync_escape_evt <= 1'b0;
            tx_sync_escape_evt <= 1'b0;
            rx_k283_disparity_evt <= 1'b0;
            rx_illegal_char_disparity_evt <= 1'b0;
            tx_fail_valid <= 1'b0;
            tx_fail_cause <= 4'd0;
            tx_fail_type <= 8'd0;
            pio_cap_idx   <= 13'd0;
            pio_cap_d_bit <= 1'b0;
            pio_cap_tc    <= 16'd0;
            pio_rx_ctx_valid <= 1'b0;
            pio_rx_expected_bytes <= 16'd0;
        end else begin
            tx_fis_done <= 1'b0;
            tx_fis_err  <= 1'b0;
            rx_fis_err  <= 1'b0;
            err_crc_pulse <= 1'b0;
            err_decode_pulse <= 1'b0;
            err_disparity_pulse <= 1'b0;
            err_unknown_type_pulse <= 1'b0;
            err_handshake_pulse <= 1'b0;
            err_link_seq_pulse <= 1'b0;
            err_internal_pulse <= 1'b0;
            pio_count_err_pulse <= 1'b0;
            rx_fail_valid <= 1'b0;
            rx_sync_escape_evt <= 1'b0;
            tx_sync_escape_evt <= 1'b0;
            rx_k283_disparity_evt <= 1'b0;
            rx_illegal_char_disparity_evt <= 1'b0;
            tx_fail_valid <= 1'b0;

            if (rx_dword_valid && ((|rx_dec0) || (|rx_dec1)))
                err_decode_pulse <= 1'b1;
            if (rx_dword_valid && ((|rx_disp0) || (|rx_disp1)))
                err_disparity_pulse <= 1'b1;
            if (rx_dword_valid && any_k283_disp)
                rx_k283_disparity_evt <= 1'b1;
            if (rx_dword_valid && any_illegal_char)
                rx_illegal_char_disparity_evt <= 1'b1;
            if (rx_sync_now)
                rx_sync_escape_evt <= 1'b1;
            if (tx_sync_now)
                tx_sync_escape_evt <= 1'b1;
            if ((idle_wait_err || wait_sof_err) && !rx_bad_err
                && !rx_sync_now)
                err_link_seq_pulse <= 1'b1;
            if ((rstate == R_DATA) && (rx_bad_prim || rx_sof0 || rx_sof1)
                && !rx_sync_now)
                err_link_seq_pulse <= 1'b1;

            // Capture first six RX FIS Dwords for pre-verdict validation.
            if (rx_start) begin
                rx_hdr0 <= 32'd0; rx_hdr1 <= 32'd0; rx_hdr2 <= 32'd0;
                rx_hdr3 <= 32'd0; rx_hdr4 <= 32'd0; rx_hdr5 <= 32'd0;
                rx_hdr_idx <= 13'd0;
                rx_type_seen <= 1'b0;
            end
            if (rx_frame_cycle) begin
                rx_hdr_idx <= hdr_idx_next_w;
                if (rx_d0_payload && (hdr_idx0_w < 13'd6)) begin
                    case (hdr_idx0_w[2:0])
                        3'd0: begin rx_hdr0 <= rx_clear0;
                                     rx_type_latched <= rx_clear0[7:0];
                                     rx_type_seen <= 1'b1; end
                        3'd1: rx_hdr1 <= rx_clear0;
                        3'd2: rx_hdr2 <= rx_clear0;
                        3'd3: rx_hdr3 <= rx_clear0;
                        3'd4: rx_hdr4 <= rx_clear0;
                        default: rx_hdr5 <= rx_clear0;
                    endcase
                end
                if (rx_d1_payload && (hdr_idx1_w < 13'd6)) begin
                    case (hdr_idx1_w[2:0])
                        3'd0: begin rx_hdr0 <= rx_clear1;
                                     rx_type_latched <= rx_clear1[7:0];
                                     rx_type_seen <= 1'b1; end
                        3'd1: rx_hdr1 <= rx_clear1;
                        3'd2: rx_hdr2 <= rx_clear1;
                        3'd3: rx_hdr3 <= rx_clear1;
                        3'd4: rx_hdr4 <= rx_clear1;
                        default: rx_hdr5 <= rx_clear1;
                    endcase
                end
            end

            if (rx_frame_cycle) begin
                if (rx_d0_payload && (pio_cap_base_w < 13'd5)) begin
                    if (pio_cap_base_w == 13'd0)
                        pio_cap_d_bit <= rx_clear0[13];
                    if (pio_cap_base_w == 13'd4)
                        pio_cap_tc <= rx_clear0[15:0];
                end
                if (rx_d1_payload && (pio_cap_idx1_w < 13'd5)) begin
                    if (pio_cap_idx1_w == 13'd0)
                        pio_cap_d_bit <= rx_clear1[13];
                    if (pio_cap_idx1_w == 13'd4)
                        pio_cap_tc <= rx_clear1[15:0];
                end
                pio_cap_idx <= pio_cap_idx_next_w;
            end

            if (resp_accept_now)
                resp_sent <= 1'b1;
            else if (rstate != R_END)
                resp_sent <= 1'b0;

            if (resp_accept_now && rx_out_active)
                rx_pay_release <= 1'b1;
            else if (!rx_out_active || rend_abort)
                rx_pay_release <= 1'b0;

            if (rstate != R_END)
                rx_end_seen <= 1'b0;

            if (rx_fis_err)
                rx_fis_err_seen <= 1'b1;
            if (rx_start)
                rx_fis_err_seen <= 1'b0;

            if (tx_fis_valid && tx_fis_ready) begin
                if (tx_ovf) begin
                    if (tx_fis_last)
                        tx_ovf <= 1'b0;
                end else if (!tx_fis_last
                             && (tx_wptr + 12'd1 >= TX_LIMIT)) begin
                    tx_ovf     <= 1'b1;
                    tx_fis_err <= 1'b1;
                    err_internal_pulse <= 1'b1;
                    tx_fail_valid <= 1'b1;
                    tx_fail_cause <= 4'd2;
                    tx_fail_type <= tx_cur_type_w;
                    tx_idle    <= 1'b1;
                    tx_wptr    <= 12'd0;
                    tx_len     <= 12'd0;
                end else if (tx_fis_last
                             && (tx_wptr + 12'd1 > TX_LIMIT)) begin
                    tx_fis_err <= 1'b1;
                    err_internal_pulse <= 1'b1;
                    tx_fail_valid <= 1'b1;
                    tx_fail_cause <= 4'd2;
                    tx_fail_type <= tx_cur_type_w;
                    tx_idle    <= 1'b1;
                    tx_wptr    <= 12'd0;
                    tx_len     <= 12'd0;
                end else begin
                    tx_mem[tx_wptr[TX_FIFO_AW-1:0]] <= tx_fis_data;
                    if (tx_wptr == 12'd0)
                        tx_fis_type_q <= tx_fis_data[7:0];
                    if (tx_fis_last) begin
                        tx_idle <= 1'b0;
                        tx_len  <= tx_wptr + 12'd1;
                    end else if (tx_wptr + 12'd1 < (1<<TX_FIFO_AW)) begin
                        tx_wptr <= tx_wptr + 12'd1;
                    end else begin
                        tx_ovf     <= 1'b1;
                        tx_fis_err <= 1'b1;
                        err_internal_pulse <= 1'b1;
                        tx_fail_valid <= 1'b1;
                        tx_fail_cause <= 4'd2;
                        tx_fail_type <= tx_cur_type_w;
                        tx_idle    <= 1'b1;
                        tx_wptr    <= 12'd0;
                        tx_len     <= 12'd0;
                    end
                end
            end

            tx_abort_q <= tx_abort_qual;
            tx_abort_err_q <= tx_abort_take;
            if ((tstate == T_END_EOF) || (tstate == T_END_WTRM)) begin
                if (rx_rok)  tx_rok_q  <= 1'b1;
                if (rx_rerr) tx_rerr_q <= 1'b1;
            end else if ((tstate == T_IDLE) || tx_abort_take) begin
                tx_rok_q  <= 1'b0;
                tx_rerr_q <= 1'b0;
            end
            if (tx_fis_abort && (tx_fis_done
                                 || (tx_fis_err && !tx_abort_err_q)))
                tx_abort_consumed <= 1'b1;
            else if (!tx_fis_abort)
                tx_abort_consumed <= 1'b0;

            if (tx_fis_abort && tx_fis_valid && !tx_abort_consumed
                && !tx_fis_done
                && !(tx_fis_err && !(tx_abort_take | tx_abort_err_q)))
                tx_abort_hold <= 1'b1;
            else if (!tx_fis_valid || tx_fis_done
                     || (tx_fis_err && !tx_abort_err_q))
                tx_abort_hold <= 1'b0;

            if (tx_abort_take) begin
                tstate      <= T_IDLE;
                tx_ovf      <= 1'b0;
                tx_wptr     <= 12'd0;
                tx_len      <= 12'd0;
                tx_idle     <= 1'b1;
                tx_rd       <= 12'd0;
                tx_left     <= 12'd0;
                tx_to_cnt   <= 16'd0;
                tx_fis_err  <= 1'b1;
                tx_fail_valid <= 1'b1;
                tx_fail_cause <= 4'd4;
                tx_fail_type <= tx_fis_type_q;
                pio_rx_ctx_valid <= 1'b0;
                pio_rx_expected_bytes <= 16'd0;
            end
            // Link abort must clear the PIO count context even when the
            // engine is already idle/empty (tx_abort_take requires loaded
            // TX state, but an abort can occur during PIO response wait).
            if (tx_fis_abort) begin
                pio_rx_ctx_valid <= 1'b0;
                pio_rx_expected_bytes <= 16'd0;
            end

            if (!enable) begin
                tstate        <= T_IDLE;
                rstate        <= R_IDLE;
                tx_rd         <= 12'd0;
                tx_left       <= 12'd0;
                tx_to_cnt     <= 16'd0;
                tx_idle       <= 1'b1;
                tx_wptr       <= 12'd0;
                tx_len        <= 12'd0;
                rx_pend_valid <= 1'b0;
                rx_wptr       <= 11'd0;
                rx_len        <= 13'd0;
                rx_inc_q      <= 2'd0;
                rx_len_ovf    <= 1'b0;
                rx_to_cnt     <= 16'd0;
                rx_gap_cnt    <= 4'd0;
                rx_code_err   <= 1'b0;
                rx_out_active <= 1'b0;
                rx_fis_valid  <= 1'b0;
                rx_fis_last   <= 1'b0;
                resp_valid    <= 1'b0;
                resp_sent     <= 1'b0;
                rx_end_seen   <= 1'b0;
                rx_fis_err_seen <= 1'b0;
                rx_pay_release <= 1'b0;
                hold_req      <= 1'b0;
                hold_stretch  <= 3'd0;
                rx_cont_active <= 1'b0;
                rx_past_prim  <= 1'b0;
                rx_last_prim  <= P_NONE;
                rx_dmat_pending <= 1'b0;
                tx_ovf        <= 1'b0;
                rx_hdr0 <= 32'd0; rx_hdr1 <= 32'd0; rx_hdr2 <= 32'd0;
                rx_hdr3 <= 32'd0; rx_hdr4 <= 32'd0; rx_hdr5 <= 32'd0;
                rx_hdr_idx <= 13'd0;
                rx_type_seen <= 1'b0;
                tx_fis_type_q <= 8'd0;
                pio_cap_idx   <= 13'd0;
                pio_cap_d_bit <= 1'b0;
                pio_cap_tc    <= 16'd0;
                pio_rx_ctx_valid <= 1'b0;
                pio_rx_expected_bytes <= 16'd0;
            end else begin
                if (rx_we_n)
                    rx_mem[rx_wptr_n] <= rx_wdata_n;

                if (rx_frame_cycle) begin
                    rx_pend       <= rx_pend_n;
                    rx_pend_valid <= rx_pend_valid_n;
                    rx_wptr       <= rx_wptr_n + (rx_we_n ? 11'd1 : 11'd0);
                    rx_len        <= rx_len_ovf_now ? RX_LEN_SAT : rx_len_inc;
                    rx_inc_q      <= rx_dcount_n[1:0];
                    if (rx_len_ovf_now)
                        rx_len_ovf <= 1'b1;
                end else begin
                    rx_inc_q <= 2'd0;
                end

                if (rx_dword_valid) begin
                    rx_cont_active <= rx_cont_after1;
                    rx_past_prim   <= rx_past_after1;
                    rx_last_prim   <= rx_last_prim_after1;
                end

                if (rx_dmat)
                    rx_dmat_pending <= 1'b1;
                else if (tx_accept && rx_dmat_pending
                         && ((tstate == T_SOF) || (tstate == T_DATA))
                         && !hold_req && !tx_cad_ins)
                    rx_dmat_pending <= 1'b0;
                else if (tstate == T_IDLE)
                    rx_dmat_pending <= 1'b0;

                // Stretch a single HOLDP long enough for the 2FF control
                // CDC into the TX word domain; continuous HOLDP/CONTP
                // re-arms the stretch every cycle.
                if (rx_hold_sustained) begin
                    hold_req     <= 1'b1;
                    hold_stretch <= 3'd2;
                end else if (hold_stretch != 3'd0) begin
                    hold_stretch <= hold_stretch - 3'd1;
                end else begin
                    hold_req <= 1'b0;
                end

                if (tx_sync_now) begin
                    tstate      <= T_IDLE;
                    tx_idle     <= 1'b1;
                    tx_wptr     <= 12'd0;
                    tx_len      <= 12'd0;
                    tx_rd       <= 12'd0;
                    tx_left     <= 12'd0;
                    tx_to_cnt   <= 16'd0;
                    tx_ovf      <= 1'b0;
                    tx_fis_err  <= 1'b1;
                    pio_rx_ctx_valid <= 1'b0;
                    pio_rx_expected_bytes <= 16'd0;
                end else if (!tx_abort_take) begin
                case (tstate)
                    T_IDLE: begin
                        tx_to_cnt <= 16'd0;
                        if (!tx_idle && (rstate == R_IDLE) && !rx_xrdy
                            && !hold_req)
                            tstate <= T_XRDY;
                    end

                    T_XRDY: begin
                        if (tx_to_cnt != 16'hFFFF)
                            tx_to_cnt <= tx_to_cnt + 16'd1;
                        if (!hold_req && rx_rrdy) begin
                            tstate   <= T_SOF;
                            tx_to_cnt <= 16'd0;
                        end else if (!hold_req && rx_xrdy) begin
                            tstate   <= T_IDLE;
                            tx_to_cnt <= 16'd0;
                        end else if ({16'd0, tx_to_cnt} >= T_RRDY) begin
                            tx_fis_err <= 1'b1;
                            tx_fail_valid <= 1'b1;
                            tx_fail_cause <= 4'd3;
                            tx_fail_type <= tx_fis_type_q;
                            tx_idle <= 1'b1;
                            tx_wptr <= 12'd0;
                            tx_len  <= 12'd0;
                            tx_rd   <= 12'd0;
                            tx_left <= 12'd0;
                            tstate  <= T_IDLE;
                            tx_to_cnt <= 16'd0;
                        end
                    end

                    T_SOF: begin
                        if (tx_accept && !hold_req) begin
                            tx_rd   <= tx_rd_nxt;
                            if (tx_dmat_close) begin
                                // DMATP received during SOF: close the
                                // frame after the SOF payload dword with
                                // CRC+EOF, not the remaining FIS.
                                tx_left <= 12'd0;
                            end else begin
                                tx_left <= tx_len - 12'd1;
                            end
                            tstate  <= T_DATA;
                        end
                    end

                    T_DATA: begin
                        if (tx_accept && !hold_req && !tx_cad_ins) begin
                            if (tx_dmat_close) begin
                                // SATA 3.2 9.4.6: close the current frame
                                // by inserting CRC and EOF.  T_DATA with
                                // tx_left=0 emits exactly {CRC, EOF} on the
                                // next accepted word.
                                tx_left <= 12'd0;
                            end else if (tx_left >= 12'd2) begin
                                tx_rd   <= tx_rd_nxt;
                                tx_left <= tx_left - 12'd2;
                            end else if (tx_left == 12'd1) begin
                                tx_rd   <= tx_rd_nxt;
                                tx_left <= 12'd0;
                                tstate  <= T_END_EOF;
                            end else begin
                                tstate  <= T_END_WTRM;
                            end
                        end
                    end

                    T_END_EOF: begin
                        if (tx_accept && !hold_req)
                            tstate <= T_WAIT;
                    end

                    T_END_WTRM: begin
                        if (tx_accept && !hold_req)
                            tstate <= T_WAIT;
                    end

                    T_WAIT: begin
                        if (rx_rok || tx_rok_q) begin
                            tx_fis_done <= 1'b1;
                            tx_idle <= 1'b1;
                            tx_wptr <= 12'd0;
                            tx_len  <= 12'd0;
                            tx_rd   <= 12'd0;
                            tx_left <= 12'd0;
                            tstate  <= T_IDLE;
                            tx_to_cnt <= 16'd0;
                        end else if (rx_rerr || tx_rerr_q) begin
                            tx_fis_err <= 1'b1;
                            err_handshake_pulse <= 1'b1;
                            tx_fail_valid <= 1'b1;
                            tx_fail_cause <= 4'd1;
                            tx_fail_type <= tx_fis_type_q;
                            tx_idle <= 1'b1;
                            tx_wptr <= 12'd0;
                            tx_len  <= 12'd0;
                            tx_rd   <= 12'd0;
                            tx_left <= 12'd0;
                            tstate  <= T_IDLE;
                            tx_to_cnt <= 16'd0;
                        end
                    end

                    default: begin
                        tstate <= T_IDLE;
                        tx_fis_err <= 1'b1;
                        err_link_seq_pulse <= 1'b1;
                        tx_fail_valid <= 1'b1;
                        tx_fail_cause <= 4'd3;
                        tx_fail_type <= tx_fis_type_q;
                    end
                endcase
                end

                case (rstate)
                    R_IDLE: begin
                        resp_valid <= 1'b0;
                        rx_to_cnt  <= 16'd0;
                        rx_gap_cnt <= 4'd0;
                        rx_len     <= 13'd0;
                        rx_len_ovf <= 1'b0;
                        if (rx_xrdy && !rx_out_active) begin
                            if (idle_start1) begin
                                // LR1:1 + LR1:2 within one 80-bit word:
                                // d0 X_RDY -> LR1, d1 SOF -> L_RcvData.
                                resp_valid    <= 1'b1;
                                resp_code     <= P_R_IP;
                                rx_pend_valid <= 1'b0;
                                rx_wptr       <= 11'd0;
                                rx_inc_q      <= 2'd0;
                                rx_to_cnt     <= 16'd0;
                                rx_gap_cnt    <= 4'd0;
                                rx_len_ovf    <= 1'b0;
                                rx_code_err   <= rx_bad_err;
                                rstate        <= R_DATA;
                            end else if (idle_wait_err) begin
                                // d0 X_RDY + illegal d1: LR1:3 terminate.
                                resp_valid     <= 1'b0;
                                resp_code      <= P_NONE;
                                rx_fis_err     <= 1'b1;
                                pio_rx_ctx_valid <= 1'b0;
                                rx_pend_valid  <= 1'b0;
                                rx_to_cnt      <= 16'd0;
                                rx_gap_cnt     <= 4'd0;
                                rx_cont_active <= 1'b0;
                                rx_past_prim   <= 1'b0;
                                rx_last_prim   <= P_NONE;
                                rx_dmat_pending <= 1'b0;
                                hold_req       <= 1'b0;
                                hold_stretch   <= 3'd0;
                            end else begin
                                resp_valid <= 1'b1;
                                resp_code  <= P_R_RDY;
                                rstate     <= R_WAIT_SOF;
                            end
                        end
                    end

                    R_WAIT_SOF: begin
                        if (rx_start) begin
                            resp_valid <= 1'b1;
                            resp_code  <= P_R_IP;
                            rx_to_cnt  <= 16'd0;
                            rx_len_ovf <= 1'b0;
                            rx_code_err <= rx_bad_err;
                            rstate     <= R_DATA;
                        end else if (wait_sof_err) begin
                            // LR1:3: notify Transport, no R_ERR/R_END,
                            // no link timer; return directly to L_IDLE.
                            resp_valid       <= 1'b0;
                            resp_code        <= P_NONE;
                            rx_fis_err       <= 1'b1;
                            rx_fail_valid    <= 1'b1;
                            rx_fail_cause    <= 4'd4; // wait_sof_err
                            rx_fail_type     <= 8'd0;
                            rx_fail_type_valid <= 1'b0;
                            rx_fail_good_crc <= 1'b0;
                            rx_fail_r_err_sent <= 1'b0;
                            rx_fail_len      <= 13'd0;
                            pio_rx_ctx_valid <= 1'b0;
                            rx_pend_valid    <= 1'b0;
                            rx_to_cnt        <= 16'd0;
                            rx_gap_cnt       <= 4'd0;
                            rx_cont_active   <= 1'b0;
                            rx_past_prim     <= 1'b0;
                            rx_last_prim     <= P_NONE;
                            rx_dmat_pending  <= 1'b0;
                            hold_req         <= 1'b0;
                            hold_stretch     <= 3'd0;
                            rstate           <= R_IDLE;
                        end else begin
                            resp_valid <= 1'b1;
                            resp_code  <= P_R_RDY;
                            rx_to_cnt  <= 16'd0;
                        end
                    end

                    R_DATA: begin
                        resp_valid <= 1'b1;
                        resp_code  <= P_R_IP;
                        if (!hold_req) begin
                            if (rx_to_cnt != 16'hFFFF)
                                rx_to_cnt <= rx_to_cnt + 16'd1;
                        end
                        if (rx_dword_valid)
                            rx_gap_cnt <= 4'd0;
                        if (rx_bad_err)
                            rx_code_err <= 1'b1;
                        if (!rx_dword_valid) begin
                            if ({28'd0, rx_gap_cnt} >= T_RGAP) begin
                                rx_fis_err    <= 1'b1;
                                rx_fail_valid <= 1'b1;
                                rx_fail_cause <= 4'd0; // gap_timeout
                                rx_fail_type  <= rx_type_latched;
                                rx_fail_type_valid <= rx_type_seen;
                                rx_fail_good_crc <= 1'b0;
                                rx_fail_r_err_sent <= 1'b1;
                                rx_fail_len   <= rx_frame_len_n;
                                pio_rx_ctx_valid <= 1'b0;
                                resp_valid    <= 1'b1;
                                resp_code     <= P_R_ERR;
                                rstate        <= R_END;
                                rx_pend_valid <= 1'b0;
                                rx_to_cnt     <= 16'd0;
                                rx_gap_cnt    <= 4'd0;
                            end else begin
                                rx_gap_cnt <= rx_gap_cnt + 1'b1;
                            end
                        end else if (rx_bad_prim) begin
                            rx_fis_err    <= 1'b1;
                            if (!rx_sync_now) begin
                                rx_fail_valid <= 1'b1;
                                rx_fail_cause <= 4'd1; // bad_primitive
                                rx_fail_type  <= rx_type_latched;
                                rx_fail_type_valid <= rx_type_seen;
                                rx_fail_good_crc <= 1'b0;
                                rx_fail_r_err_sent <= 1'b1;
                                rx_fail_len   <= rx_frame_len_n;
                            end
                            pio_rx_ctx_valid <= 1'b0;
                            resp_valid    <= 1'b1;
                            resp_code     <= P_R_ERR;
                            rstate        <= R_END;
                            rx_pend_valid <= 1'b0;
                            rx_to_cnt     <= 16'd0;
                            rx_gap_cnt    <= 4'd0;
                        end else if ({16'd0, rx_to_cnt} >= T_RDATA) begin
                            rx_fis_err    <= 1'b1;
                            rx_fail_valid <= 1'b1;
                            rx_fail_cause <= 4'd2; // t_rdata_timeout
                            rx_fail_type  <= rx_type_latched;
                            rx_fail_type_valid <= rx_type_seen;
                            rx_fail_good_crc <= 1'b0;
                            rx_fail_r_err_sent <= 1'b1;
                            rx_fail_len   <= rx_frame_len_n;
                            pio_rx_ctx_valid <= 1'b0;
                            resp_valid    <= 1'b1;
                            resp_code     <= P_R_ERR;
                            rstate        <= R_END;
                            rx_pend_valid <= 1'b0;
                            rx_to_cnt     <= 16'd0;
                        end else if (rx_eof0 || rx_eof1) begin
                            if (rx_pend_valid_n)
                                rx_mem[rx_wptr_n] <= {32'd0, rx_pend_n};
                            rx_pend_valid <= 1'b0;
                            rx_to_cnt     <= 16'd0;
                            rstate        <= R_VERDICT;
                        end else if (rx_sof0 || rx_sof1) begin
                            rx_fis_err    <= 1'b1;
                            rx_fail_valid <= 1'b1;
                            rx_fail_cause <= 4'd3; // unexpected_sof
                            rx_fail_type  <= rx_type_latched;
                            rx_fail_type_valid <= rx_type_seen;
                            rx_fail_good_crc <= 1'b0;
                            rx_fail_r_err_sent <= 1'b1;
                            rx_fail_len   <= rx_frame_len_n;
                            pio_rx_ctx_valid <= 1'b0;
                            resp_valid    <= 1'b1;
                            resp_code     <= P_R_ERR;
                            rstate        <= R_END;
                            rx_pend_valid <= 1'b0;
                            rx_to_cnt     <= 16'd0;
                        end
                    end

                    R_VERDICT: begin
                        resp_valid <= 1'b1;
                        rx_gap_cnt <= 4'd0;
                        if (rx_len_ovf_now)
                            rx_len_ovf <= 1'b1;
                        if (rx_crc != 32'd0)
                            err_crc_pulse <= 1'b1;
                        if ((HBA_RX_VALIDATE_EN == 0)
                            && rx_verdict_good_pre_type_w && !rx_fis_type_ok)
                            err_unknown_type_pulse <= 1'b1;
                        if (rx_verdict_base_ok_w && pio_count_bad_w)
                            pio_count_err_pulse <= 1'b1;
                        if (rx_verdict_base_ok_w && !pio_count_bad_w) begin
                            resp_code     <= P_R_OK;
                            rx_out_left   <= rx_frame_len_n[11:0];
                            rx_out_beat   <= 11'd0;
                            rx_out_active <= 1'b1;
                        end else begin
                            resp_code     <= P_R_ERR;
                            rx_fis_err    <= 1'b1;
                            rx_out_active <= 1'b0;
                        end
                        // PIO context: a link-good D=1 Setup with length 5
                        // and a nonzero even Transfer Count arms; any other
                        // frame (Data, invalid/new Setup, other FIS) clears.
                        if (!tx_abort_take && !tx_fis_abort
                            && rx_verdict_base_ok_w
                            && !pio_count_bad_w
                            && (rx_fis_type == 8'h5F)
                            && pio_setup_good_len_tc_w) begin
                            pio_rx_ctx_valid      <= 1'b1;
                            pio_rx_expected_bytes <= pio_cap_tc;
                        end else begin
                            pio_rx_ctx_valid      <= 1'b0;
                            pio_rx_expected_bytes <= 16'd0;
                        end
                        rstate <= R_END;
                    end

                    R_END: begin
                        resp_valid <= 1'b1;
                        rx_gap_cnt <= 4'd0;
                        if (rx_sync || rx_xrdy)
                            rx_end_seen <= 1'b1;
                        if (resp_sent && (rx_sync || rx_xrdy || rx_end_seen)) begin
                            resp_valid <= 1'b0;
                            rx_to_cnt  <= 16'd0;
                            rstate     <= R_IDLE;
                        end else begin
                            if (rx_to_cnt != 16'hFFFF)
                                rx_to_cnt <= rx_to_cnt + 16'd1;
                            if ({16'd0, rx_to_cnt} >= T_REND) begin
                                resp_valid <= 1'b0;
                                rx_to_cnt  <= 16'd0;
                                rstate     <= R_IDLE;
                            end
                        end
                    end

                    default: begin
                        rstate <= R_IDLE;
                        resp_valid <= 1'b0;
                        rx_fis_err <= 1'b1;
                        err_link_seq_pulse <= 1'b1;
                        pio_rx_ctx_valid <= 1'b0;
                        pio_rx_expected_bytes <= 16'd0;
                    end
                endcase
            end

            if (rx_out_active && rx_pay_release) begin
                if (!rx_fis_valid) begin
                    rx_fis_valid      <= 1'b1;
                    rx_fis_data       <= (rx_out_left >= 12'd2)
                                         ? rx_mem[rx_out_beat]
                                         : {32'd0, rx_mem[rx_out_beat][31:0]};
                    rx_fis_valid_mask <= (rx_out_left >= 12'd2) ? 2'b11 : 2'b01;
                    rx_fis_last       <= (rx_out_left <= 12'd2);
                end else if (rx_fis_ready) begin
                    if (rx_out_left <= 12'd2) begin
                        rx_out_active <= 1'b0;
                        rx_fis_valid  <= 1'b0;
                        rx_fis_last   <= 1'b0;
                    end else begin
                        rx_out_beat       <= rx_out_beat + 11'd1;
                        rx_out_left       <= rx_out_left - 12'd2;
                        rx_fis_data       <= ((rx_out_left - 12'd2) >= 12'd2)
                                             ? rx_mem[rx_out_beat + 11'd1]
                                             : {32'd0,
                                                rx_mem[rx_out_beat + 11'd1][31:0]};
                        rx_fis_valid_mask <= ((rx_out_left - 12'd2) >= 12'd2)
                                             ? 2'b11 : 2'b01;
                        rx_fis_last       <= ((rx_out_left - 12'd2) <= 12'd2);
                    end
                end
            end else begin
                rx_fis_valid <= 1'b0;
                rx_fis_last  <= 1'b0;
            end

            if (rend_abort) begin
                if (!rx_fis_err_seen)
                    rx_fis_err <= 1'b1;
                pio_rx_ctx_valid <= 1'b0;
                rx_out_active  <= 1'b0;
                rx_fis_valid   <= 1'b0;
                rx_fis_last    <= 1'b0;
                rx_out_left    <= 12'd0;
                rx_out_beat    <= 11'd0;
                rx_pay_release <= 1'b0;
            end

        end
    end

    // Pre-verdict FIS witness. The first valid descrambled payload dword
    // after any SOF is the FIS header, even when a primitive separates it
    // from the SOF. Slot 0 may carry that payload in the same word; slot 1
    // always looks at the next word. Only the first payload is examined, so
    // later data cannot false-hit. This sees a D2H even if its CRC/length is
    // later rejected; it never feeds the engine verdict.
    reg dbg_d2h_pre_r;
    reg pre_wait;
    wire pre_imm_payload = rx_start0 && rx_d1_payload;
    wire pre_imm_hit     = pre_imm_payload && (rx_clear1[7:0] == 8'h34);
    wire pre_first0      = rx_data0_ok && !rx_eof0 && !d0_suppress;
    wire pre_first1      = rx_data1_ok && !rx_eof0 && !rx_eof1
                           && !d1_suppress;
    wire pre_next_valid  = pre_wait && rx_dword_valid && !rx_start
                           && (pre_first0 || pre_first1);
    wire pre_next_hit    = pre_next_valid
                           && ((pre_first0 && (rx_clear0[7:0] == 8'h34))
                               || (!pre_first0 && pre_first1
                                   && (rx_clear1[7:0] == 8'h34)));
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            dbg_d2h_pre_r     <= 1'b0;
            pre_wait          <= 1'b0;
        end else begin
            dbg_d2h_pre_r <= pre_imm_hit || pre_next_hit;
            if (rx_start0)
                pre_wait <= ~pre_imm_payload;
            else if (rx_start1)
                pre_wait <= 1'b1;
            else if (pre_next_valid || (rx_eof0 || rx_eof1)
                     || (rstate != R_WAIT_SOF && rstate != R_DATA))
                pre_wait <= 1'b0;
        end
    end

    // First FIS dword type byte, captured by the same pre-verdict witness.
    // This is a register, not a combinational read of rx_mem, so no BRAM
    // read timing is added to the verdict path. It is stable at R_VERDICT.
    wire [7:0] pre_type_byte = pre_imm_payload ? rx_clear1[7:0] :
                               (pre_first0 ? rx_clear0[7:0] : rx_clear1[7:0]);
    wire       pre_type_hit  = pre_imm_payload || pre_next_valid;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            rx_fis_type_q <= 8'd0;
        else if (pre_type_hit)
            rx_fis_type_q <= pre_type_byte;
    end
    assign rx_fis_type = rx_fis_type_q;

    assign dbg_d2h_pre = dbg_d2h_pre_r;

    assign link_state = {rstate[1:0], tstate[1:0]};
    assign tx_busy = (tstate != T_IDLE);
    assign dbg_link = {tstate, rstate, tx_left[7:0], rx_len[7:0],
                       rx_phase, rx_phase_locked, rx_out_active, hold_req,
                       rx_align_hit, tx_fis_done, tx_fis_err, rx_fis_err};

endmodule
