// litesdcard_adapter.v - EP1 host bridge for the LiteSDCard standalone core.
// 16-byte request header / 12-byte response header; see
// docs/endpoint-protocol.md for opcodes, status codes and fail_step codes.
`include "t3_diag_cfg.vh"

module litesdcard_adapter #(

    parameter [28:0] P_TX_GONE_MAX = 29'd60_000_000
) (
    input             clk,
    input             rst,
    input             busreset,

    input             ep_rx_dval,
    input      [7:0]  ep_rx_data,
    output reg        ep_rx_rdy,

    output reg        ep_tx_dval,
    output reg [7:0]  ep_tx_data,
    input             ep_tx_full,

    input             sd_cd_n,

    output reg [13:0] csr_adr,
    output reg        csr_we,
    output reg        csr_re,
    output reg [31:0] csr_dat_w,
    input      [31:0] csr_dat_r,

    output reg        sink_valid,
    output reg [7:0]  sink_data ,
    input             sink_ready,
    input             source_valid,
    input      [7:0]  source_data,
    output reg        source_ready
`ifdef T3_DIAG
    ,

    output wire [7:0]  o_dbg_fail_step,
    output wire [15:0] o_dbg_fail_status,
    output wire        o_dbg_cap_ovf,
    output wire        o_dbg_rd_data_ev,
    output wire        o_dbg_sticky,

    output wire        o_dbg_src_beat,
    output wire        o_dbg_cap_beat,
    output wire [12:0] o_dbg_cap_wptr,
    output wire        o_dbg_body_mid,

    output wire        o_dbg_body_tx_beat,
    output wire        o_dbg_hdr_tx_beat,
    output wire [2:0]  o_dbg_state,
    output wire [3:0]  o_dbg_pstep,
    output wire [3:0]  o_dbg_xsub,
    output wire        o_dbg_cap_rdy,
    output wire [4:0]  o_dbg_cap_pend
`endif
);

    localparam [13:0] CSR_ARG       = 14'd0,
                      CSR_CMD       = 14'd1,
                      CSR_SEND      = 14'd2,
                      CSR_RESP3     = 14'd3,
                      CSR_RESP2     = 14'd4,
                      CSR_RESP1     = 14'd5,
                      CSR_RESP0     = 14'd6,
                      CSR_CMD_EVENT = 14'd7,
                      CSR_DATA_EVENT= 14'd8,
                      CSR_BLK_LEN   = 14'd9,
                      CSR_BLK_CNT   = 14'd10,
                      CSR_CARD_DET  = 14'd11,
                      CSR_SETTINGS  = 14'd12,
                      CSR_INITIALIZE= 14'd13,
                      CSR_DIVIDER   = 14'd14,
                      CSR_TMO_CMDR  = 14'd15,
                      CSR_TMO_DATAR = 14'd16;

    localparam [7:0] OP_SD_INIT     = 8'h01,
                     OP_READ_BLOCK  = 8'h30,
                     OP_READ_BLOCKS = 8'h31,
                     OP_WRITE_BLOCK = 8'h40,
                     OP_WRITE_BLOCKS= 8'h41,
                     OP_SET_BLKLEN  = 8'h50,
                     OP_SET_WIDTH   = 8'h51,
                     OP_STATUS      = 8'h60,
                     OP_DIAG_BUSY   = 8'h61,
                     OP_COMMIT      = 8'h7F;

    localparam [7:0] ST_OK      = 8'h00,
                     ST_BAD_CMD = 8'h01,
                     ST_BAD_ARG = 8'h02,
                     ST_DEV_ERR = 8'h03;

    localparam [31:0] CW_CMD0   = 32'h0000_0000,
                      CW_CMD8   = 32'h0000_0801,
                      CW_CMD55  = 32'h0000_3701,
                      CW_ACMD41 = 32'h0000_2901,
                      CW_CMD2   = 32'h0000_0202,
                      CW_CMD3   = 32'h0000_0301,
                      CW_CMD7   = 32'h0000_0703,
                      CW_CMD16  = 32'h0000_1001,
                      CW_ACMD6  = 32'h0000_0601,
                      CW_CMD17  = 32'h0000_1121,
                      CW_CMD18  = 32'h0000_1221,
                      CW_CMD24  = 32'h0000_1841,
                      CW_CMD25  = 32'h0000_1941,
                      CW_CMD12  = 32'h0000_0C03;

    localparam [31:0] CMD0_ARG   = 32'd0,
                      CMD8_ARG   = 32'h0000_01AA,
                      ACMD41_ARG = 32'h40FF_8000,
                      CMD16_ARG  = 32'd512,
                      DIV_INIT   = 32'd149,
                      DIV_DATA   = 32'd3;

    localparam [7:0] L_SETTINGS = 8'd0, L_DIV149   = 8'd1, L_BLKLEN  = 8'd2,
                     L_BLKCNT   = 8'd3, L_INIT     = 8'd4, L_INIT_WAIT=8'd5,
                     L_CMD0     = 8'd6, L_CMD0_GAP = 8'd7, L_CMD8    = 8'd8,
                     L_CMD55    = 8'd9, L_ACMD41   = 8'd10,L_CMD2    = 8'd11,
                     L_CMD3     = 8'd12,L_DIV3     = 8'd13,L_DIV_WAIT= 8'd14,
                     L_CMD7     = 8'd15,L_CMD16    = 8'd16,L_DONE    = 8'd17,
                     L_A41_WAIT = 8'd18;

    localparam [15:0] WAIT_INIT_CYCLES = 16'd16000,
                      WAIT_CMD0_GAP    = 16'd24000,
                      WAIT_DIV_GAP     = 16'd64,
                      WAIT_A41_GAP     = 16'd60000;

    localparam [7:0]  A41_MAX = 8'd127;

    localparam [25:0] CMD_POLL_MAX = 26'd2_000_000;

    localparam [25:0] SINK_POLL_MAX = 26'd60_000_000;

    localparam [25:0] STOP_POLL_MAX = 26'd60_000_000;

    localparam [28:0] TX_GONE_MAX = P_TX_GONE_MAX;
    localparam [9:0]  BLK_WORDS    = 10'd512;

    localparam [7:0] RD_GATE      = 8'h80,
                     RD_CMD_TO    = 8'h81,
                     RD_CMD_EV    = 8'h82,
                     RD_DATA_WAIT = 8'h83,
                     RD_DATA_TO   = 8'h84,
                     RD_DATA_EV   = 8'h85,
                     WR_GATE      = 8'h90,
                     WR_CMD55     = 8'h91,
                     WR_ACMD6     = 8'h92,
                     WR_BADW      = 8'h93,
                     SB_BAD_ARG   = 8'hA0,
                     WB_GATE      = 8'hA1,
                     WB_BADLEN    = 8'hA2,
                     WB_CMD_TO    = 8'hA3,
                     WB_CMD_EV    = 8'hA4,
                     WB_SINK_TO   = 8'hA5,
                     WB_DATA_TO   = 8'hA6,
                     WB_DATA_EV   = 8'hA7,

                     WB_SINK_STUCK = 8'hA8,

                     RD_MB_BADARG = 8'h86,
                     RD_MB_STOP   = 8'h87,
                     WB_MB_BADARG = 8'hA9,
                     WB_MB_STOP   = 8'hAA,

                     TX_STALL     = 8'h8C;

    localparam [2:0] PK_SET = 3'd0, PK_WIDTH = 3'd1, PK_READ = 3'd2,
                     PK_WRITE = 3'd3, PK_RMB = 3'd4, PK_WMB = 3'd5;
    localparam [3:0] P_S_WR = 4'd0, P_S_DONE = 4'd1;

    localparam [3:0] P_W_CMD55 = 4'd0, P_W_ACMD6 = 4'd1, P_W_APPLY = 4'd2,
                     P_W_DONE = 4'd3;
    localparam [3:0] P_R_CNT = 4'd0, P_R_CMD17 = 4'd1, P_R_DATA = 4'd2,
                     P_R_EV  = 4'd3, P_R_DONE  = 4'd4;
    localparam [3:0] P_WR_CNT = 4'd0, P_WR_CMD24 = 4'd1, P_WR_DATA = 4'd2,
                     P_WR_EV  = 4'd3, P_WR_DONE  = 4'd4;

    localparam [3:0] P_RM_CNT = 4'd0, P_RM_TMO = 4'd1, P_RM_CMD18 = 4'd2,
                     P_RM_CAP = 4'd3, P_RM_BODY = 4'd4, P_RM_STOP = 4'd5,
                     P_RM_DONE = 4'd6, P_RM_DRAIN = 4'd7;

    localparam [3:0] P_WM_CNT = 4'd0, P_WM_CMD25 = 4'd1, P_WM_STREAM = 4'd2,
                     P_WM_EV  = 4'd3, P_WM_TMO = 4'd4, P_WM_STOP = 4'd5,
                     P_WM_TMOR = 4'd6, P_WM_DONE = 4'd7;

    localparam [2:0] S_HDR    = 3'd0,
                     S_DRAIN  = 3'd1,
                     S_INIT   = 3'd2,
                     S_RESP_H = 3'd3,
                     S_RESP_D = 3'd4,
                     S_EXEC   = 3'd5,
                     S_RXBODY = 3'd6;

    reg [2:0]  state;

    reg        tx_stuck;

    reg [3:0]  hdr_idx;
    reg [7:0]  op_lat;
    reg [15:0] seq_lat;
    reg [31:0] aux_lat;
    reg [15:0] len_lat;
    reg        hdr_bad;
    reg [7:0]  err_code;

    reg [16:0] resp_len;
    reg [3:0]  resp_idx;
    reg [16:0] body_idx;

    reg [16:0] drain_len;
    reg [16:0] drain_idx;
    reg [9:0]  drain_quiet;
    reg [28:0] tx_gone_cnt;
    reg        body_buf;
    reg        cd_lat;

    reg [3:0]  xsub;
    reg [3:0]  pstep;

    reg [2:0]  pkind;
    reg        poll_data_ev;
    reg [31:0] lba_l;

    reg        width_sel;
    reg [7:0]  rbuf512 [0:511];
    reg [9:0]  cap_idx;
    reg [7:0]  wbuf512 [0:511];

    reg [7:0]  mb_buf [0:8191];
    reg [12:0] cap_wptr;
    reg [12:0] cap_rptr;
    reg [4:0]  cap_pend;
    reg [9:0]  wr_idx;
    reg [9:0]  wr_acc;

    reg [7:0]  wbuf_q;
    reg        wr_gap;

    reg [7:0]  mb_rx_carry;
    reg        mb_rx_carry_v;
    reg        mb_rx_pend;

    wire [8:0] wr_pref_stall = (wr_acc >= BLK_WORDS - 10'd1)
                             ? 9'd511 : (wr_acc[8:0] + 9'd1);
    wire [8:0] wr_pref_acc   = (wr_acc >= BLK_WORDS - 10'd2)
                             ? 9'd511 : (wr_acc[8:0] + 9'd2);
    wire       wr_accept     = (state == S_EXEC)
                             && ((pstep == P_WR_DATA) || (pstep == P_WM_STREAM))
                             && (wr_acc != BLK_WORDS) && sink_valid && sink_ready;
    wire [8:0] wr_raddr      = ((state == S_EXEC)
                             && (pkind == PK_WRITE || pkind == PK_WMB)
                             && (xsub == 4'd12))
                             ? 9'd0
                             : wr_accept ? wr_pref_acc : wr_pref_stall;

    reg [7:0]  istep;
    reg [7:0]  a41_tries;
    reg [3:0]  isub;
    reg [15:0] wait_cnt;
    reg [25:0] poll_cnt;
    reg [31:0] cur_arg;
    reg [31:0] cur_cmd;
    reg [1:0]  want_rsp;
    reg [3:0]  cur_ev;
    reg [31:0] rd0_l;
    reg [31:0] rca;

    reg        sink_stuck;

    reg        mb_stuck;

    reg [7:0]  mb_blocks;
    reg [7:0]  mb_idx;
    reg        mb_read;
    reg        mb_hdr_sent;
    reg        mb_late_fail;
    reg [15:0] mb_settle;

    reg        cap_act;
    reg        cap_rdy;
    reg        cap_ovf;
    reg        rd_body_act;
    reg        source_ready_d1;
    reg        source_ready_d2;
    wire       cap_pop  = source_valid && source_ready_d2;

    wire       wbuf_cap   = (state == S_RXBODY) && ep_rx_dval && ep_rx_rdy;
    wire       wbuf_carry = (state == S_EXEC) && (xsub == 4'd0)
                         && (pkind == PK_WMB) && (pstep == P_WM_STREAM)
                         && (wr_acc == BLK_WORDS)
                         && ((mb_idx + 8'd1) < mb_blocks) && mb_rx_carry_v;
    wire       wbuf_we    = wbuf_cap | wbuf_carry;
    wire [9:0] wbuf_wa    = wbuf_carry ? 10'd0 : wr_idx;
    wire [7:0] wbuf_wd    = wbuf_carry ? mb_rx_carry : ep_rx_data;

    reg [7:0]  last_r1;
    reg [15:0] card_ocr;
    reg        card_hc;
    reg        init_done;
    reg [7:0]  fail_step_l;
    reg [15:0] fail_status_l;
    reg [7:0]  last_err;
    reg [31:0] csr_wr_cnt;

    wire        diag_body = (op_lat == OP_DIAG_BUSY);

    wire [7:0] x_fail_step =
          (pkind == PK_RMB && pstep == P_RM_STOP) ? RD_MB_STOP
        : (pkind == PK_WMB && pstep == P_WM_STOP) ? WB_MB_STOP
        : poll_data_ev ? (((pkind == PK_WRITE) || (pkind == PK_WMB))
                          ? WB_DATA_TO : RD_DATA_TO)
        : ((pkind == PK_WRITE) || (pkind == PK_WMB)) ? WB_CMD_TO
        : (pkind == PK_WIDTH) ? ((pstep == P_W_CMD55) ? WR_CMD55 : WR_ACMD6)
        : RD_CMD_TO;

    always @(posedge clk) begin
        if (rst | busreset) begin
            state        <= S_HDR;
            ep_rx_rdy    <= 1'b1;
            ep_tx_dval   <= 1'b0;
            ep_tx_data   <= 8'h00;
            hdr_idx      <= 4'd0;
            hdr_bad      <= 1'b0;
            len_lat      <= 16'd0;
            cd_lat       <= 1'b0;
            resp_idx     <= 4'd0;
            body_idx     <= 10'd0;
            csr_adr      <= CSR_CMD_EVENT;
            csr_we       <= 1'b0;
            csr_re       <= 1'b0;
            csr_dat_w    <= 32'd0;
            sink_valid   <= 1'b0;
            sink_data    <= 8'd0;
            source_ready <= 1'b0;
            err_code     <= ST_OK;
            resp_len     <= 10'd0;
            tx_stuck     <= 1'b0;
            tx_gone_cnt  <= 29'd0;
            istep        <= 8'd0;
            a41_tries    <= 8'd0;
            isub         <= 4'd0;
            wait_cnt     <= 16'd0;
            poll_cnt     <= 26'd0;
            init_done    <= 1'b0;
            card_hc      <= 1'b0;
            last_r1      <= 8'h00;
            card_ocr     <= 16'd0;
            fail_step_l  <= 8'd0;
            fail_status_l<= 16'd0;
            last_err     <= ST_OK;
            csr_wr_cnt   <= 32'd0;
            rca          <= 32'd0;
            body_buf     <= 1'b0;
            xsub         <= 4'd0;
            pstep        <= 4'd0;
            pkind        <= 3'd0;
            poll_data_ev <= 1'b0;
            lba_l        <= 32'd0;
            width_sel    <= 1'b0;
            cap_idx      <= 10'd0;
            wr_idx       <= 10'd0;
            wr_acc       <= 10'd0;
            wbuf_q       <= 8'd0;
            wr_gap       <= 1'b0;
            mb_rx_carry   <= 8'd0;
            mb_rx_carry_v <= 1'b0;
            mb_rx_pend    <= 1'b0;
            sink_stuck   <= 1'b0;
            mb_stuck     <= 1'b0;
            mb_blocks    <= 8'd0;
            mb_idx       <= 8'd0;
            mb_read      <= 1'b0;
            mb_hdr_sent  <= 1'b0;
            mb_late_fail <= 1'b0;
            mb_settle    <= 16'd0;
            cap_act      <= 1'b0;
            cap_rdy      <= 1'b0;
            cap_ovf      <= 1'b0;
            rd_body_act  <= 1'b0;
            cap_wptr     <= 13'd0;
            cap_rptr     <= 13'd0;
            cap_pend     <= 5'd0;
            source_ready_d1 <= 1'b0;
            source_ready_d2 <= 1'b0;
            drain_quiet  <= 10'd0;
        end else begin
            csr_we <= 1'b0;
            csr_re <= 1'b0;

            source_ready_d1 <= source_ready;
            source_ready_d2 <= source_ready_d1;

            if (mb_rx_pend) begin
                mb_rx_pend <= 1'b0;
                if (ep_rx_dval) begin
                    mb_rx_carry   <= ep_rx_data;
                    mb_rx_carry_v <= 1'b1;
                end
            end

            if (wbuf_we) wbuf512[wbuf_wa] <= wbuf_wd;

            if (state != S_RXBODY) wbuf_q <= wbuf512[wr_raddr];

            if (cap_act) begin
                if (cap_pop && !cap_ovf) begin
                    if (cap_pend == 5'd16) begin
                        $display("ADAPTER_RDMB_CAP_BUSY blk=%0d cap=%0d",
                                 mb_idx, cap_idx);
                        cap_ovf <= 1'b1;
                    end else begin
                        mb_buf[cap_wptr] <= source_data;
                        cap_wptr <= cap_wptr + 1'b1;
                        if (cap_idx == (BLK_WORDS - 10'd1)) begin
                            cap_idx <= 10'd0;
                            cap_rdy <= 1'b1;
                            cap_pend <= cap_pend + 1'b1;
                        end else begin
                            cap_idx <= cap_idx + 1'b1;
                        end
                    end
                end

                source_ready <= cap_ovf ? 1'b0 : 1'b1;
            end

            case (state)

            S_HDR: begin
                ep_rx_rdy <= !ep_tx_full;
                if (ep_rx_dval && ep_rx_rdy) begin

                    case (hdr_idx)
                    4'd0:  hdr_bad <= (ep_rx_data != 8'h53);
                    4'd1:  hdr_bad <= hdr_bad | (ep_rx_data != 8'h55);
                    4'd2:  op_lat  <= ep_rx_data;
                    4'd4:  seq_lat[7:0]   <= ep_rx_data;
                    4'd5:  seq_lat[15:8]  <= ep_rx_data;
                    4'd6:  lba_l[7:0]     <= ep_rx_data;
                    4'd7:  lba_l[15:8]    <= ep_rx_data;
                    4'd8:  lba_l[23:16]   <= ep_rx_data;
                    4'd9:  lba_l[31:24]   <= ep_rx_data;
                    4'd10: len_lat[7:0]   <= ep_rx_data;
                    4'd11: len_lat[15:8]  <= ep_rx_data;
                    4'd12: aux_lat[7:0]   <= ep_rx_data;
                    4'd13: aux_lat[15:8]  <= ep_rx_data;
                    4'd14: aux_lat[23:16] <= ep_rx_data;
                    4'd15: aux_lat[31:24] <= ep_rx_data;
                    default: ;
                    endcase
                    if (hdr_idx == 4'd15) begin
                        hdr_idx <= 4'd0;
                        ep_rx_rdy <= 1'b0;
                        err_code <= ST_OK;
                        resp_len <= 17'd0;
                        resp_idx <= 4'd0;
                        body_idx <= 17'd0;
                        body_buf <= 1'b0;
                        mb_read  <= 1'b0;

                        mb_rx_carry_v <= 1'b0;
                        if (hdr_bad) begin
                            err_code <= ST_BAD_CMD;
                            last_err <= ST_BAD_CMD;
                            if (len_lat != 16'd0) begin
                                drain_len <= {1'b0, len_lat};
                                drain_idx <= 17'd0;
                                ep_rx_rdy <= 1'b1;
                                state <= S_DRAIN;
                            end else begin
                                state <= S_RESP_H;
                            end
                        end else if ((sink_stuck || mb_stuck || tx_stuck) &&
                                     ((op_lat == OP_SD_INIT) ||
                                      (op_lat == OP_READ_BLOCK) ||
                                      (op_lat == OP_READ_BLOCKS) ||
                                      (op_lat == OP_WRITE_BLOCK) ||
                                      (op_lat == OP_WRITE_BLOCKS) ||
                                      (op_lat == OP_SET_BLKLEN) ||
                                      (op_lat == OP_SET_WIDTH))) begin

                            err_code      <= ST_DEV_ERR;
                            last_err      <= ST_DEV_ERR;
                            if (sink_stuck) begin
                                $display("ADAPTER_SINK_STUCK_REFUSE op=%02x acc=%0d",
                                         op_lat, wr_acc);
                                fail_step_l   <= WB_SINK_STUCK;
                                fail_status_l <= {6'b0, wr_acc};
                            end else if (mb_stuck) begin
                                $display("ADAPTER_MB_STUCK_REFUSE op=%02x step=%02x st=%04x",
                                         op_lat, fail_step_l, fail_status_l);
                            end else begin

                                $display("ADAPTER_TX_STUCK_REFUSE op=%02x step=%02x st=%04x",
                                         op_lat, fail_step_l, fail_status_l);
                            end
                            if (len_lat != 16'd0) begin
                                drain_len <= {1'b0, len_lat};
                                drain_idx <= 17'd0;
                                ep_rx_rdy <= 1'b1;
                                state     <= S_DRAIN;
                            end else begin
                                state <= S_RESP_H;
                            end
                        end else begin
                            case (op_lat)
                            OP_SD_INIT: begin
                                istep    <= L_SETTINGS;
                                a41_tries<= 8'd0;
                                isub     <= 4'd0;
                                init_done<= 1'b0;
                                width_sel<= 1'b0;
                                state    <= S_INIT;
                            end
                            OP_STATUS, OP_COMMIT: begin
                                cd_lat   <= sd_cd_n;
                                resp_len <= 10'd4;
                                state    <= S_RESP_H;
                            end
                            OP_DIAG_BUSY: begin
                                cd_lat   <= sd_cd_n;
                                resp_len <= 10'd20;
                                state    <= S_RESP_H;
                            end
                            OP_READ_BLOCK: begin
                                if (!init_done) begin
                                    err_code      <= ST_DEV_ERR;
                                    last_err      <= ST_DEV_ERR;
                                    fail_step_l   <= RD_GATE;
                                    fail_status_l <= 16'h0000;
                                    if (len_lat != 16'd0) begin
                                        drain_len <= {1'b0, len_lat};
                                        drain_idx <= 17'd0;
                                        ep_rx_rdy <= 1'b1;
                                        state     <= S_DRAIN;
                                    end else begin
                                        state <= S_RESP_H;
                                    end
                                end else begin
                                    cap_idx <= 10'd0;
                                    poll_data_ev <= 1'b0;
                                    pkind   <= PK_READ;
                                    pstep   <= P_R_CNT;
                                    xsub    <= 4'd0;
                                    state   <= S_EXEC;
                                end
                            end
                            OP_READ_BLOCKS: begin

                                if (!init_done) begin
                                    err_code      <= ST_DEV_ERR;
                                    last_err      <= ST_DEV_ERR;
                                    fail_step_l   <= RD_GATE;
                                    fail_status_l <= 16'h0000;
                                    if (len_lat != 16'd0) begin
                                        drain_len <= {1'b0, len_lat};
                                        drain_idx <= 17'd0;
                                        ep_rx_rdy <= 1'b1;
                                        state     <= S_DRAIN;
                                    end else begin
                                        state <= S_RESP_H;
                                    end
                                end else if (len_lat[8:0] != 9'd0 ||
                                             len_lat[15:9] == 7'd0 ||
                                             ({1'b0, lba_l} + {25'b0, len_lat[15:9]}
                                              > 33'h1_0000_0000)) begin
                                    err_code      <= ST_BAD_ARG;
                                    last_err      <= ST_BAD_ARG;
                                    fail_step_l   <= RD_MB_BADARG;
                                    fail_status_l <= len_lat;
                                    if (len_lat != 16'd0) begin
                                        drain_len <= {1'b0, len_lat};
                                        drain_idx <= 17'd0;
                                        ep_rx_rdy <= 1'b1;
                                        state     <= S_DRAIN;
                                    end else begin
                                        state <= S_RESP_H;
                                    end
                                end else begin
                                    mb_blocks    <= {1'b0, len_lat[15:9]};
                                    mb_idx       <= 8'd0;
                                    mb_read      <= 1'b1;
                                    mb_hdr_sent  <= 1'b0;
                                    mb_late_fail <= 1'b0;
                                    cap_idx      <= 10'd0;
                                    cap_act      <= 1'b0;
                                    cap_rdy      <= 1'b0;
                                    cap_ovf      <= 1'b0;
                                    cap_wptr     <= 13'd0;
                                    cap_rptr     <= 13'd0;
                                    cap_pend     <= 5'd0;
                                    poll_data_ev <= 1'b0;
                                    pkind   <= PK_RMB;
                                    pstep   <= P_RM_CNT;
                                    xsub    <= 4'd0;
                                    state   <= S_EXEC;
                                end
                            end
                            OP_WRITE_BLOCKS: begin
                                if (!init_done) begin
                                    err_code      <= ST_DEV_ERR;
                                    last_err      <= ST_DEV_ERR;
                                    fail_step_l   <= WB_GATE;
                                    fail_status_l <= 16'h0000;
                                    if (len_lat != 16'd0) begin
                                        drain_len <= {1'b0, len_lat};
                                        drain_idx <= 17'd0;
                                        ep_rx_rdy <= 1'b1;
                                        state     <= S_DRAIN;
                                    end else begin
                                        state <= S_RESP_H;
                                    end
                                end else if (len_lat[8:0] != 9'd0 ||
                                             len_lat[15:9] == 7'd0 ||
                                             ({1'b0, lba_l} + {25'b0, len_lat[15:9]}
                                              > 33'h1_0000_0000)) begin
                                    err_code      <= ST_BAD_ARG;
                                    last_err      <= ST_BAD_ARG;
                                    fail_step_l   <= WB_MB_BADARG;
                                    fail_status_l <= len_lat;
                                    if (len_lat != 16'd0) begin
                                        drain_len <= {1'b0, len_lat};
                                        drain_idx <= 17'd0;
                                        ep_rx_rdy <= 1'b1;
                                        state     <= S_DRAIN;
                                    end else begin
                                        state <= S_RESP_H;
                                    end
                                end else begin
                                    mb_blocks    <= {1'b0, len_lat[15:9]};
                                    mb_idx       <= 8'd0;
                                    mb_read      <= 1'b0;
                                    mb_late_fail <= 1'b0;
                                    wr_idx <= 10'd0;
                                    wr_acc <= 10'd0;
                                    wr_gap <= 1'b0;
                                    state  <= S_RXBODY;
                                end
                            end
                            OP_WRITE_BLOCK: begin

                                if (!init_done) begin
                                    err_code      <= ST_DEV_ERR;
                                    last_err      <= ST_DEV_ERR;
                                    fail_step_l   <= WB_GATE;
                                    fail_status_l <= 16'h0000;
                                    if (len_lat != 16'd0) begin
                                        drain_len <= {1'b0, len_lat};
                                        drain_idx <= 17'd0;
                                        ep_rx_rdy <= 1'b1;
                                        state     <= S_DRAIN;
                                    end else begin
                                        state <= S_RESP_H;
                                    end
                                end else if (len_lat != 16'd512) begin
                                    err_code      <= ST_BAD_ARG;
                                    last_err      <= ST_BAD_ARG;
                                    fail_step_l   <= WB_BADLEN;
                                    fail_status_l <= len_lat;
                                    if (len_lat != 16'd0) begin
                                        drain_len <= {1'b0, len_lat};
                                        drain_idx <= 17'd0;
                                        ep_rx_rdy <= 1'b1;
                                        state     <= S_DRAIN;
                                    end else begin
                                        state <= S_RESP_H;
                                    end
                                end else begin
                                    wr_idx <= 10'd0;
                                    wr_acc <= 10'd0;
                                    wr_gap <= 1'b0;
                                    state  <= S_RXBODY;
                                end
                            end
                            OP_SET_BLKLEN: begin

                                if (len_lat != 16'd0 && len_lat != 16'd512) begin
                                    err_code      <= ST_BAD_ARG;
                                    last_err      <= ST_BAD_ARG;
                                    fail_step_l   <= SB_BAD_ARG;
                                    fail_status_l <= 16'h0009;
                                    drain_len <= {1'b0, len_lat};
                                    drain_idx <= 17'd0;
                                    ep_rx_rdy <= 1'b1;
                                    state     <= S_DRAIN;
                                end else begin
                                    poll_data_ev <= 1'b0;
                                    pkind <= PK_SET;
                                    pstep <= P_S_WR;
                                    xsub  <= 4'd0;
                                    state <= S_EXEC;
                                end
                            end
                            OP_SET_WIDTH: begin

                                if (lba_l[1:0] != 2'd0 && lba_l[1:0] != 2'd2) begin
                                    err_code      <= ST_BAD_ARG;
                                    last_err      <= ST_BAD_ARG;
                                    fail_step_l   <= WR_BADW;
                                    fail_status_l <= {14'b0, lba_l[1:0]};
                                    if (len_lat != 16'd0) begin
                                        drain_len <= {1'b0, len_lat};
                                        drain_idx <= 17'd0;
                                        ep_rx_rdy <= 1'b1;
                                        state     <= S_DRAIN;
                                    end else begin
                                        state <= S_RESP_H;
                                    end
                                end else if (!init_done) begin
                                    err_code      <= ST_DEV_ERR;
                                    last_err      <= ST_DEV_ERR;
                                    fail_step_l   <= WR_GATE;
                                    fail_status_l <= 16'h0000;
                                    if (len_lat != 16'd0) begin
                                        drain_len <= {1'b0, len_lat};
                                        drain_idx <= 17'd0;
                                        ep_rx_rdy <= 1'b1;
                                        state     <= S_DRAIN;
                                    end else begin
                                        state <= S_RESP_H;
                                    end
                                end else begin
                                    width_sel    <= (lba_l[1:0] == 2'd2);
                                    poll_data_ev <= 1'b0;
                                    pkind <= PK_WIDTH;
                                    pstep <= P_W_CMD55;
                                    xsub  <= 4'd0;
                                    state <= S_EXEC;
                                end
                            end
                            default: begin

                                err_code <= ST_BAD_CMD;
                                last_err <= ST_BAD_CMD;
                                if (len_lat != 16'd0) begin
                                    drain_len <= {1'b0, len_lat};
                                    drain_idx <= 17'd0;
                                    ep_rx_rdy <= 1'b1;
                                    state <= S_DRAIN;
                                end else begin
                                    state <= S_RESP_H;
                                end
                            end
                            endcase
                        end
                    end else begin
                        hdr_idx <= hdr_idx + 1'b1;
                    end
                end
            end

            S_DRAIN: begin
                ep_rx_rdy <= 1'b1;
                if (ep_rx_dval && ep_rx_rdy) begin
                    drain_idx <= drain_idx + 1'b1;
                    if (drain_idx + 1'b1 >= drain_len) begin
                        ep_rx_rdy <= 1'b0;
                        state    <= S_RESP_H;
                    end
                end
            end

            S_INIT: begin
                ep_rx_rdy <= 1'b0;
                case (isub)

                4'd0: begin
                    case (istep)
                    L_SETTINGS: begin
                        csr_adr   <= CSR_SETTINGS;
                        csr_dat_w <= 32'd0;
                        csr_we    <= 1'b1;
                        csr_wr_cnt<= csr_wr_cnt + 1'b1;
                        isub      <= 4'd1;
                    end
                    L_DIV149: begin
                        csr_adr   <= CSR_DIVIDER;
                        csr_dat_w <= DIV_INIT;
                        csr_we    <= 1'b1;
                        csr_wr_cnt<= csr_wr_cnt + 1'b1;
                        isub      <= 4'd1;
                    end
                    L_BLKLEN: begin
                        csr_adr   <= CSR_BLK_LEN;
                        csr_dat_w <= 32'd512;
                        csr_we    <= 1'b1;
                        csr_wr_cnt<= csr_wr_cnt + 1'b1;
                        isub      <= 4'd1;
                    end
                    L_BLKCNT: begin
                        csr_adr   <= CSR_BLK_CNT;
                        csr_dat_w <= 32'd1;
                        csr_we    <= 1'b1;
                        csr_wr_cnt<= csr_wr_cnt + 1'b1;
                        isub      <= 4'd1;
                    end
                    L_INIT: begin
                        csr_adr   <= CSR_INITIALIZE;
                        csr_dat_w <= 32'd1;
                        csr_we    <= 1'b1;
                        csr_wr_cnt<= csr_wr_cnt + 1'b1;
                        wait_cnt  <= WAIT_INIT_CYCLES;
                        isub      <= 4'd1;
                    end
                    L_INIT_WAIT: begin
                        if (wait_cnt == 16'd0) begin
                            isub <= 4'd0;
                            istep<= istep + 1'b1;
                        end else begin
                            wait_cnt <= wait_cnt - 1'b1;
                        end
                    end
                    L_CMD0: begin
                        cur_arg  <= CMD0_ARG;
                        cur_cmd  <= CW_CMD0;
                        want_rsp <= 2'd0;
                        isub     <= 4'd3;
                    end
                    L_CMD0_GAP: begin
                        wait_cnt <= WAIT_CMD0_GAP;
                        isub     <= 4'd2;
                    end
                    L_CMD8: begin
                        cur_arg  <= CMD8_ARG;
                        cur_cmd  <= CW_CMD8;
                        want_rsp <= 2'd2;
                        isub     <= 4'd3;
                    end
                    L_CMD55: begin
                        cur_arg  <= 32'd0;
                        cur_cmd  <= CW_CMD55;
                        want_rsp <= 2'd1;
                        isub     <= 4'd3;
                    end
                    L_ACMD41: begin
                        cur_arg  <= ACMD41_ARG;
                        cur_cmd  <= CW_ACMD41;
                        want_rsp <= 2'd2;
                        isub     <= 4'd3;
                    end
                    L_CMD2: begin
                        cur_arg  <= 32'd0;
                        cur_cmd  <= CW_CMD2;
                        want_rsp <= 2'd0;
                        isub     <= 4'd3;
                    end
                    L_CMD3: begin
                        cur_arg  <= 32'd0;
                        cur_cmd  <= CW_CMD3;
                        want_rsp <= 2'd2;
                        isub     <= 4'd3;
                    end
                    L_DIV3: begin
                        csr_adr   <= CSR_DIVIDER;
                        csr_dat_w <= DIV_DATA;
                        csr_we    <= 1'b1;
                        csr_wr_cnt<= csr_wr_cnt + 1'b1;
                        isub      <= 4'd1;
                    end
                    L_DIV_WAIT: begin
                        wait_cnt <= WAIT_DIV_GAP;
                        isub     <= 4'd2;
                    end
                    L_CMD7: begin
                        cur_arg  <= {rca[15:0], 16'h0000};
                        cur_cmd  <= CW_CMD7;
                        want_rsp <= 2'd1;
                        isub     <= 4'd3;
                    end
                    L_CMD16: begin
                        cur_arg  <= CMD16_ARG;
                        cur_cmd  <= CW_CMD16;
                        want_rsp <= 2'd1;
                        isub     <= 4'd3;
                    end
                    L_A41_WAIT: begin

                        if (wait_cnt == 16'd0) begin
                            isub  <= 4'd0;
                            istep <= L_CMD55;
                        end else begin
                            wait_cnt <= wait_cnt - 1'b1;
                        end
                    end
                    L_DONE: begin
                        init_done <= 1'b1;
                        last_err  <= ST_OK;
                        err_code  <= ST_OK;
                        fail_step_l   <= 8'h00;
                        fail_status_l <= 16'h0000;
                        cd_lat    <= sd_cd_n;
                        resp_len  <= 10'd4;
                        resp_idx  <= 4'd0;
                        state     <= S_RESP_H;
                    end
                    default: begin
                        err_code <= ST_DEV_ERR;
                        state    <= S_RESP_H;
                    end
                    endcase
                end

                4'd1: begin
                    csr_we <= 1'b0;
                    isub   <= 4'd0;
                    istep  <= istep + 1'b1;
                end

                4'd2: begin
                    if (wait_cnt == 16'd0) begin
                        isub <= 4'd0;
                        istep<= istep + 1'b1;
                    end else begin
                        wait_cnt <= wait_cnt - 1'b1;
                    end
                end

                4'd3: begin
                    csr_adr   <= CSR_ARG;
                    csr_dat_w <= cur_arg;
                    csr_we    <= 1'b1;
                    isub      <= 4'd4;
                end
                4'd4: begin
                    isub <= 4'd5;
                end
                4'd5: begin
                    csr_adr   <= CSR_CMD;
                    csr_dat_w <= cur_cmd;
                    csr_we    <= 1'b1;
                    isub      <= 4'd6;
                end
                4'd6: begin
                    isub <= 4'd7;
                end
                4'd7: begin
                    csr_adr   <= CSR_SEND;
                    csr_dat_w <= 32'd1;
                    csr_we    <= 1'b1;
                    poll_cnt  <= CMD_POLL_MAX;
                    isub      <= 4'd8;
                end
                4'd8: begin
                    csr_adr <= CSR_CMD_EVENT;
                    isub    <= 4'd9;
                end
                4'd9: begin
                    isub <= 4'd10;
                end
                4'd10: begin
                    if (csr_dat_r[0] == 1'b0) begin
                        poll_cnt <= CMD_POLL_MAX;
                        isub     <= 4'd11;
                    end else if (poll_cnt == 26'd0) begin
                        $display("ADAPTER_CMD_TIMEOUT step=%0d ev=%x", istep, csr_dat_r[3:0]);
                        fail_step_l   <= istep;
                        fail_status_l <= {12'b0, csr_dat_r[3:0]};
                        last_err      <= ST_DEV_ERR;
                        err_code      <= ST_DEV_ERR;
                        state         <= S_RESP_H;
                    end else begin
                        poll_cnt <= poll_cnt - 1'b1;
                    end
                end
                4'd11: begin
                    if (csr_dat_r[0] == 1'b1) begin
                        cur_ev <= csr_dat_r[3:0];
                        if (csr_dat_r[2] || csr_dat_r[1]) begin
                            $display("ADAPTER_CMD_EVFAIL step=%0d ev=%x", istep, csr_dat_r[3:0]);
                            fail_step_l   <= istep;
                            fail_status_l <= {12'b0, csr_dat_r[3:0]};
                            last_err      <= ST_DEV_ERR;
                            err_code      <= ST_DEV_ERR;
                            state         <= S_RESP_H;
                        end else begin
                            $display("ADAPTER_CMD_OK step=%0d ev=%x", istep, csr_dat_r[3:0]);
                            if (want_rsp == 2'd0) begin
                                isub  <= 4'd0;
                                istep <= istep + 1'b1;
                            end else begin
                                csr_adr <= (want_rsp == 2'd2) ? CSR_RESP0
                                                              : CSR_RESP1;
                                isub    <= 4'd12;
                            end
                        end
                    end else if (poll_cnt == 26'd0) begin
                        $display("ADAPTER_CMD_TIMEOUT step=%0d ev=%x", istep, csr_dat_r[3:0]);
                        fail_step_l   <= istep;
                        fail_status_l <= {12'b0, csr_dat_r[3:0]};
                        last_err      <= ST_DEV_ERR;
                        err_code      <= ST_DEV_ERR;
                        state         <= S_RESP_H;
                    end else begin
                        poll_cnt <= poll_cnt - 1'b1;
                    end
                end
                4'd12: begin
                    isub <= 4'd13;
                end
                4'd13: begin
                    rd0_l <= csr_dat_r;
                    if (want_rsp == 2'd2) begin
                        csr_adr <= CSR_RESP1;
                        isub    <= 4'd14;
                    end else begin
                        last_r1 <= csr_dat_r[7:0];
                        isub    <= 4'd0;
                        istep   <= istep + 1'b1;
                    end
                end
                4'd14: begin
                    isub <= 4'd15;
                end
                4'd15: begin
                    if (istep == L_CMD8) begin

                        $display("ADAPTER_R7=%02x_%08x", csr_dat_r[7:0], rd0_l);
                        if ({csr_dat_r[7:0], rd0_l} != 40'h08_0000_01AA) begin
                            fail_step_l   <= L_CMD8;
                            fail_status_l <= 16'h0002;
                            last_err      <= ST_DEV_ERR;
                            err_code      <= ST_DEV_ERR;
                            state         <= S_RESP_H;
                            isub          <= 4'd0;
                        end else begin
                            last_r1 <= csr_dat_r[7:0];
                            isub    <= 4'd0;
                            istep   <= istep + 1'b1;
                        end
                    end else if (istep == L_ACMD41) begin
                        card_ocr <= rd0_l[15:0];
                        card_hc  <= rd0_l[30];
                        last_r1  <= csr_dat_r[7:0];
                        if (rd0_l[31]) begin

                            isub  <= 4'd0;
                            istep <= istep + 1'b1;
                        end else if (a41_tries == A41_MAX) begin

                            $display("ADAPTER_ACMD41_NEVER_READY tries=%0d ocr=%08x",
                                     a41_tries, rd0_l);
                            fail_step_l   <= L_ACMD41;
                            fail_status_l <= {8'b0, a41_tries};
                            last_err      <= ST_DEV_ERR;
                            err_code      <= ST_DEV_ERR;
                            isub          <= 4'd0;
                            state         <= S_RESP_H;
                        end else begin

                            $display("ADAPTER_ACMD41_BUSY tries=%0d ocr=%08x",
                                     a41_tries, rd0_l);
                            a41_tries <= a41_tries + 1'b1;
                            wait_cnt  <= WAIT_A41_GAP;
                            isub      <= 4'd0;
                            istep     <= L_A41_WAIT;
                        end
                    end else if (istep == L_CMD3) begin
                        rca     <= {16'b0, rd0_l[31:16]};
                        last_r1 <= csr_dat_r[7:0];
                        isub    <= 4'd0;
                        istep   <= istep + 1'b1;
                    end else begin
                        last_r1 <= csr_dat_r[7:0];
                        isub    <= 4'd0;
                        istep   <= istep + 1'b1;
                    end
                end
                default: begin
                    isub <= 4'd0;
                end
                endcase
            end

            S_EXEC: begin
                ep_rx_rdy <= 1'b0;
                case (xsub)

                4'd0: begin
                    case (pkind)
                    PK_SET: begin
                        case (pstep)
                        P_S_WR: begin
                            csr_adr    <= CSR_BLK_LEN;
                            csr_dat_w  <= 32'd512;
                            csr_we     <= 1'b1;
                            csr_wr_cnt <= csr_wr_cnt + 1'b1;
                            xsub       <= 4'd1;
                        end
                        default: begin
                            err_code <= ST_OK;
                            cd_lat   <= sd_cd_n;
                            resp_len <= 10'd4;
                            state    <= S_RESP_H;
                        end
                        endcase
                    end
                    PK_WIDTH: begin
                        case (pstep)
                        P_W_CMD55: begin

                            cur_arg  <= {rca[15:0], 16'h0000};
                            cur_cmd  <= CW_CMD55;
                            want_rsp <= 2'd1;
                            xsub     <= 4'd3;
                        end
                        P_W_ACMD6: begin
                            cur_arg  <= width_sel ? 32'd2 : 32'd0;
                            cur_cmd  <= CW_ACMD6;
                            want_rsp <= 2'd1;
                            xsub     <= 4'd3;
                        end
                        P_W_APPLY: begin

                            csr_adr    <= CSR_SETTINGS;
                            csr_dat_w  <= width_sel ? 32'd1 : 32'd0;
                            csr_we     <= 1'b1;
                            csr_wr_cnt <= csr_wr_cnt + 1'b1;
                            xsub       <= 4'd1;
                        end
                        default: begin
                            err_code <= ST_OK;
                            cd_lat   <= sd_cd_n;
                            resp_len <= 10'd4;
                            state    <= S_RESP_H;
                        end
                        endcase
                    end
                    PK_READ: begin
                        case (pstep)
                        P_R_CNT: begin
                            csr_adr    <= CSR_BLK_CNT;
                            csr_dat_w  <= 32'd1;
                            csr_we     <= 1'b1;
                            csr_wr_cnt <= csr_wr_cnt + 1'b1;
                            xsub       <= 4'd1;
                        end
                        P_R_CMD17: begin
                            cur_arg  <= lba_l;
                            cur_cmd  <= CW_CMD17;
                            want_rsp <= 2'd1;
                            xsub     <= 4'd3;
                        end
                        P_R_DATA: begin

                            if (cap_idx == BLK_WORDS) begin
                                source_ready <= 1'b0;
                                poll_data_ev <= 1'b1;
                                poll_cnt     <= CMD_POLL_MAX;
                                csr_adr      <= CSR_DATA_EVENT;
                                pstep        <= P_R_EV;
                                xsub         <= 4'd9;
                            end else begin
                                source_ready <= 1'b1;
                                if (source_valid) begin
                                    rbuf512[cap_idx] <= source_data;
                                    cap_idx          <= cap_idx + 1'b1;
                                    poll_cnt         <= CMD_POLL_MAX;
                                end else if (poll_cnt == 26'd0) begin
                                    $display("ADAPTER_RD_DATA_TIMEOUT cap=%0d",
                                             cap_idx);
                                    fail_step_l   <= RD_DATA_WAIT;
                                    fail_status_l <= 16'h0000;
                                    last_err      <= ST_DEV_ERR;
                                    err_code      <= ST_DEV_ERR;
                                    source_ready  <= 1'b0;
                                    state         <= S_RESP_H;
                                end else begin
                                    poll_cnt <= poll_cnt - 1'b1;
                                end
                            end
                        end
                        P_R_EV: begin

                        end
                        default: begin
                            err_code      <= ST_OK;
                            last_err      <= ST_OK;
                            body_buf      <= 1'b1;
                            body_idx      <= 10'd0;
                            resp_len      <= BLK_WORDS;
                            fail_step_l   <= 8'h00;
                            fail_status_l <= {12'b0, cur_ev};

                            aux_lat       <= {8'h00, 8'h00, 12'b0, cur_ev};
                            state         <= S_RESP_H;
                        end
                        endcase
                    end
                    PK_WRITE: begin
                        case (pstep)
                        P_WR_CNT: begin
                            csr_adr    <= CSR_BLK_CNT;
                            csr_dat_w  <= 32'd1;
                            csr_we     <= 1'b1;
                            csr_wr_cnt <= csr_wr_cnt + 1'b1;
                            xsub       <= 4'd1;
                        end
                        P_WR_CMD24: begin
                            cur_arg  <= lba_l;
                            cur_cmd  <= CW_CMD24;
                            want_rsp <= 2'd1;
                            xsub     <= 4'd3;
                        end
                        P_WR_DATA: begin

                            if (wr_acc == BLK_WORDS) begin
                                sink_valid   <= 1'b0;
                                poll_data_ev <= 1'b1;
                                poll_cnt     <= CMD_POLL_MAX;
                                csr_adr      <= CSR_DATA_EVENT;
                                pstep        <= P_WR_EV;
                                xsub         <= 4'd9;
                            end else if (wr_gap) begin

                                wr_gap     <= 1'b0;
                                sink_valid <= 1'b1;
                            end else begin
                                sink_valid <= 1'b1;
                                if (sink_valid && sink_ready) begin
                                    wr_acc   <= wr_acc + 1'b1;

                                    poll_cnt <= SINK_POLL_MAX;
                                    sink_data <= wbuf_q;
                                    sink_valid <= 1'b0;
                                    wr_gap     <= 1'b1;
                                end else begin
                                    if (poll_cnt == 26'd0) begin

                                        $display("ADAPTER_WR_SINK_TIMEOUT acc=%0d hold_valid sticky",
                                                 wr_acc);
                                        fail_step_l   <= WB_SINK_TO;
                                        fail_status_l <= {6'b0, wr_acc};
                                        last_err      <= ST_DEV_ERR;
                                        err_code      <= ST_DEV_ERR;
                                        sink_stuck    <= 1'b1;
                                        state         <= S_RESP_H;
                                    end else begin
                                        poll_cnt <= poll_cnt - 1'b1;
                                    end
                                end
                            end
                        end
                        P_WR_EV: begin

                        end
                        default: begin
                            err_code      <= ST_OK;
                            last_err      <= ST_OK;
                            cd_lat        <= sd_cd_n;
                            resp_len      <= 17'd4;
                            fail_step_l   <= 8'h00;
                            fail_status_l <= {12'b0, cur_ev};
                            aux_lat       <= {8'h00, 8'h00, 12'b0, cur_ev};
                            state         <= S_RESP_H;
                        end
                        endcase
                    end

                    PK_RMB: begin
                        case (pstep)
                        P_RM_CNT: begin
                            csr_adr    <= CSR_BLK_CNT;
                            csr_dat_w  <= {24'b0, mb_blocks};
                            csr_we     <= 1'b1;
                            csr_wr_cnt <= csr_wr_cnt + 1'b1;
                            xsub       <= 4'd1;
                        end
                        P_RM_TMO: begin

                            csr_adr    <= CSR_TMO_DATAR;
                            csr_dat_w  <= 32'hFFFF_FFFF;
                            csr_we     <= 1'b1;
                            csr_wr_cnt <= csr_wr_cnt + 1'b1;
                            xsub       <= 4'd1;
                        end
                        P_RM_CMD18: begin
                            cur_arg  <= lba_l;
                            cur_cmd  <= CW_CMD18;
                            want_rsp <= 2'd1;
                            xsub     <= 4'd3;
                        end
                        P_RM_CAP: begin

                            if (cap_ovf) begin
                                $display("ADAPTER_RDMB_OVERFLOW blk=%0d cap=%0d",
                                         mb_idx, cap_idx);
                                source_ready  <= 1'b0;
                                cap_act       <= 1'b0;
                                rd_body_act   <= 1'b0;
                                mb_stuck      <= 1'b1;
                                last_err      <= ST_DEV_ERR;
                                fail_step_l   <= RD_DATA_EV;
                                fail_status_l <= 16'h0010;
                                err_code      <= ST_DEV_ERR;
                                if (mb_hdr_sent) mb_late_fail <= 1'b1;
                                pstep <= P_RM_STOP;
                                xsub  <= 4'd0;
                            end else if (cap_rdy) begin

                                cap_rdy     <= (cap_pend != 5'd1);
                                cap_pend    <= cap_pend - 1'b1;
                                rd_body_act <= 1'b1;
                                mb_settle <= 16'd256;
                                poll_cnt  <= CMD_POLL_MAX;
                                xsub      <= 4'd14;
                            end else if (poll_cnt == 26'd0) begin
                                $display("ADAPTER_RDMB_BLK_TIMEOUT blk=%0d cap=%0d",
                                         mb_idx, cap_idx);
                                last_err      <= ST_DEV_ERR;
                                fail_step_l   <= RD_DATA_WAIT;
                                fail_status_l <= {8'b0, mb_idx};
                                source_ready  <= 1'b0;
                                cap_act       <= 1'b0;
                                rd_body_act   <= 1'b0;
                                mb_stuck      <= 1'b1;
                                err_code      <= ST_DEV_ERR;
                                if (mb_hdr_sent) mb_late_fail <= 1'b1;
                                pstep <= P_RM_STOP;
                                xsub  <= 4'd0;
                            end else begin
                                poll_cnt <= poll_cnt - 1'b1;
                            end
                        end
                        P_RM_BODY: begin
                            body_buf <= 1'b1;
                            body_idx <= 17'd0;
                            if (!mb_hdr_sent) begin

                                mb_hdr_sent   <= 1'b1;
                                err_code      <= ST_OK;
                                last_err      <= ST_OK;
                                resp_len      <= {mb_blocks, 9'd0};
                                fail_step_l   <= 8'h00;
                                fail_status_l <= {12'b0, cur_ev};
                                aux_lat       <= {8'h00, 8'h00, mb_blocks,
                                                  4'b0001, 4'b0000};
                                cd_lat        <= sd_cd_n;
                                $display("ADAPTER_RDMB_HDR n=%0d ev=%x",
                                         mb_blocks, cur_ev);
                                state         <= S_RESP_H;
                            end else begin
                                state <= S_RESP_D;
                            end
                        end
                        P_RM_STOP: begin
                            cur_arg  <= 32'd0;
                            cur_cmd  <= CW_CMD12;
                            want_rsp <= 2'd1;
                            xsub     <= 4'd3;
                        end
                        default: begin
                            if (!mb_hdr_sent) begin

                                resp_len <= 17'd0;
                                state    <= S_RESP_H;
                            end else if (mb_late_fail) begin

                                $display("ADAPTER_RDMB_ABORT blk=%0d step=%02x",
                                         mb_idx, fail_step_l);
                                source_ready <= 1'b1;
                                poll_cnt     <= CMD_POLL_MAX;
                                drain_quiet  <= 10'd0;
                                csr_adr      <= CSR_DATA_EVENT;
                                xsub         <= 4'd9;
                                pstep        <= P_RM_DRAIN;
                            end else if (tx_stuck) begin

                                state <= S_HDR;
                            end else begin
                                err_code <= ST_OK;
                                last_err <= ST_OK;
                                state    <= S_HDR;
                            end
                        end
                        endcase
                    end

                    PK_WMB: begin
                        case (pstep)
                        P_WM_CNT: begin
                            csr_adr    <= CSR_BLK_CNT;
                            csr_dat_w  <= {24'b0, mb_blocks};
                            csr_we     <= 1'b1;
                            csr_wr_cnt <= csr_wr_cnt + 1'b1;
                            xsub       <= 4'd1;
                        end
                        P_WM_CMD25: begin
                            cur_arg  <= lba_l;
                            cur_cmd  <= CW_CMD25;
                            want_rsp <= 2'd1;
                            xsub     <= 4'd3;
                        end
                        P_WM_STREAM: begin
                            if (wr_acc == 0 && !sink_valid && !wr_gap)
                                $display("ADAPTER_WRMB_STREAM_START blk=%0d", mb_idx);
                            if (wr_acc == BLK_WORDS) begin
                                sink_valid <= 1'b0;
                                $display("ADAPTER_WRMB_BLK_DONE blk=%0d", mb_idx);
                                if ((mb_idx + 8'd1) < mb_blocks) begin

                                    mb_idx <= mb_idx + 1'b1;
                                    if (mb_rx_carry_v) begin
                                        mb_rx_carry_v <= 1'b0;
                                        wr_idx        <= 10'd1;
                                    end else begin
                                        wr_idx        <= 10'd0;
                                    end
                                    wr_acc <= 10'd0;
                                    wr_gap <= 1'b0;
                                    state  <= S_RXBODY;
                                end else begin
                                    poll_data_ev <= 1'b1;
                                    poll_cnt     <= CMD_POLL_MAX;
                                    csr_adr      <= CSR_DATA_EVENT;
                                    pstep        <= P_WM_EV;
                                    xsub         <= 4'd9;
                                end
                            end else if (wr_gap) begin
                                wr_gap     <= 1'b0;
                                sink_valid <= 1'b1;
                            end else begin
                                sink_valid <= 1'b1;
                                if (sink_valid && sink_ready) begin
                                    wr_acc   <= wr_acc + 1'b1;
                                    poll_cnt <= SINK_POLL_MAX;
                                    sink_data <= wbuf_q;
                                    sink_valid <= 1'b0;
                                    wr_gap     <= 1'b1;
                                end else begin
                                    if (poll_cnt == 26'd0) begin
                                        $display("ADAPTER_WRMB_SINK_TIMEOUT blk=%0d acc=%0d hold_valid sticky",
                                                 mb_idx, wr_acc);
                                        fail_step_l   <= WB_SINK_TO;
                                        fail_status_l <= {6'b0, wr_acc};
                                        last_err      <= ST_DEV_ERR;
                                        err_code      <= ST_DEV_ERR;
                                        sink_stuck    <= 1'b1;
                                        state         <= S_RESP_H;
                                    end else begin
                                        poll_cnt <= poll_cnt - 1'b1;
                                    end
                                end
                            end
                        end
                        P_WM_EV: begin

                        end
                        P_WM_TMO: begin

                            csr_adr    <= CSR_TMO_CMDR;
                            csr_dat_w  <= {6'b0, STOP_POLL_MAX};
                            csr_we     <= 1'b1;
                            csr_wr_cnt <= csr_wr_cnt + 1'b1;
                            xsub       <= 4'd1;
                        end
                        P_WM_STOP: begin
                            cur_arg  <= 32'd0;
                            cur_cmd  <= CW_CMD12;
                            want_rsp <= 2'd1;
                            xsub     <= 4'd3;
                        end
                        P_WM_TMOR: begin

                            csr_adr    <= CSR_TMO_CMDR;
                            csr_dat_w  <= 32'd600000;
                            csr_we     <= 1'b1;
                            csr_wr_cnt <= csr_wr_cnt + 1'b1;
                            xsub       <= 4'd1;
                        end
                        default: begin
                            err_code      <= ST_OK;
                            last_err      <= ST_OK;
                            cd_lat        <= sd_cd_n;
                            resp_len      <= 17'd4;
                            fail_step_l   <= 8'h00;
                            fail_status_l <= {12'b0, cur_ev};
                            aux_lat       <= {8'h00, 8'h00, mb_blocks,
                                              cur_ev[3:0], 4'b0000};
                            $display("ADAPTER_WRMB_DONE n=%0d ev=%x",
                                     mb_blocks, cur_ev);
                            state         <= S_RESP_H;
                        end
                        endcase
                    end
                    default: state <= S_RESP_H;
                    endcase
                end

                4'd1: begin
                    csr_we <= 1'b0;
                    xsub   <= 4'd0;
                    pstep  <= pstep + 1'b1;
                end

                4'd3: begin
                    csr_adr    <= CSR_ARG;
                    csr_dat_w  <= cur_arg;
                    csr_we     <= 1'b1;
                    csr_wr_cnt <= csr_wr_cnt + 1'b1;
                    xsub       <= 4'd4;
                end
                4'd4: begin
                    xsub <= 4'd5;
                end
                4'd5: begin
                    csr_adr    <= CSR_CMD;
                    csr_dat_w  <= cur_cmd;
                    csr_we     <= 1'b1;
                    csr_wr_cnt <= csr_wr_cnt + 1'b1;
                    xsub       <= 4'd6;
                end
                4'd6: begin
                    xsub <= 4'd7;
                end
                4'd7: begin
                    csr_adr    <= CSR_SEND;
                    csr_dat_w  <= 32'd1;
                    csr_we     <= 1'b1;
                    csr_wr_cnt <= csr_wr_cnt + 1'b1;

                    poll_cnt   <= ((pkind == PK_WMB) && (pstep == P_WM_STOP))
                                  ? STOP_POLL_MAX : CMD_POLL_MAX;
                    xsub       <= 4'd8;
                end
                4'd8: begin
                    csr_adr <= poll_data_ev ? CSR_DATA_EVENT : CSR_CMD_EVENT;
                    xsub    <= 4'd9;
                end
                4'd9: begin
                    xsub <= 4'd10;
                end
                4'd10: begin
                    if (pkind == PK_RMB && pstep == P_RM_DRAIN) begin

                        source_ready <= 1'b1;
                        if (source_valid)
                            drain_quiet <= 10'd0;
                        else if (drain_quiet != 10'd511)
                            drain_quiet <= drain_quiet + 1'b1;
                        if (poll_cnt == 26'd0 ||
                            (drain_quiet == 10'd511 && !source_valid)) begin
                            source_ready <= 1'b0;
                            resp_len     <= 17'd0;
                            err_code     <= ST_DEV_ERR;
                            state        <= S_RESP_H;
                        end else begin
                            poll_cnt <= poll_cnt - 1'b1;
                        end
                    end else if (poll_data_ev &&
                                 (pkind == PK_WRITE || pkind == PK_WMB)) begin

                        xsub <= 4'd11;
                    end else if (csr_dat_r[0] == 1'b0) begin

                        poll_cnt <= ((pkind == PK_WMB) && (pstep == P_WM_STOP))
                                      ? STOP_POLL_MAX : CMD_POLL_MAX;
                        xsub     <= 4'd11;
                    end else if (poll_cnt == 26'd0) begin
                        $display("ADAPTER_X_TIMEOUT kind=%0d step=%0d ev=%x",
                                 pkind, pstep, csr_dat_r[3:0]);
                        if (!((mb_stuck || tx_stuck) &&
                              ((pkind == PK_RMB) || (pkind == PK_WMB)))) begin
                            fail_step_l   <= x_fail_step;
                            fail_status_l <= {12'b0, csr_dat_r[3:0]};
                        end
                        if (((pkind == PK_RMB) || (pkind == PK_WMB)) &&
                            !tx_stuck)
                            mb_stuck <= 1'b1;
                        resp_len      <= 17'd0;
                        last_err      <= ST_DEV_ERR;
                        err_code      <= ST_DEV_ERR;
                        state         <= S_RESP_H;
                    end else begin
                        poll_cnt <= poll_cnt - 1'b1;
                    end
                end
                4'd11: begin
                    if (csr_dat_r[0] == 1'b1) begin
                        cur_ev <= csr_dat_r[3:0];
                        if (csr_dat_r[2] || csr_dat_r[1] ||
                            (poll_data_ev && csr_dat_r[3])) begin
                            $display("ADAPTER_X_EVFAIL kind=%0d step=%0d ev=%x",
                                     pkind, pstep, csr_dat_r[3:0]);
                            if ((mb_stuck || tx_stuck) &&
                                ((pkind == PK_RMB) || (pkind == PK_WMB))) begin

                            end else if ((pkind == PK_RMB && pstep == P_RM_STOP) ||
                                         (pkind == PK_WMB && pstep == P_WM_STOP)) begin

                                fail_step_l   <= x_fail_step;
                                fail_status_l <= {12'b0, csr_dat_r[3:0]};
                            end else begin
                                fail_step_l   <= poll_data_ev ?
                                                  (((pkind == PK_WRITE) ||
                                                    (pkind == PK_WMB)) ? WB_DATA_EV
                                                                       : RD_DATA_EV)
                                                : ((pkind == PK_WRITE) ||
                                                   (pkind == PK_WMB)) ? WB_CMD_EV
                                                : (pkind == PK_WIDTH) ?
                                                  ((pstep == P_W_CMD55) ? WR_CMD55
                                                                        : WR_ACMD6)
                                                : RD_CMD_EV;
                                fail_status_l <= {12'b0, csr_dat_r[3:0]};
                            end
                            if (((pkind == PK_RMB) || (pkind == PK_WMB)) &&
                                !tx_stuck)
                                mb_stuck <= 1'b1;
                            resp_len      <= 17'd0;
                            last_err      <= ST_DEV_ERR;
                            err_code      <= ST_DEV_ERR;
                            state         <= S_RESP_H;
                        end else if (poll_data_ev) begin
                            $display("ADAPTER_X_DATA_OK kind=%0d ev=%x cap=%0d",
                                     pkind, csr_dat_r[3:0], cap_idx);
                            poll_data_ev <= 1'b0;
                            xsub         <= 4'd0;
                            pstep        <= (pkind == PK_WRITE) ? P_WR_DONE
                                          : (pkind == PK_WMB)   ? P_WM_TMO
                                                                : P_R_DONE;
                        end else if (want_rsp == 2'd0) begin
                            $display("ADAPTER_X_CMD_OK kind=%0d step=%0d ev=%x",
                                     pkind, pstep, csr_dat_r[3:0]);
                            xsub  <= 4'd0;
                            pstep <= pstep + 1'b1;
                        end else begin
                            $display("ADAPTER_X_CMD_OK kind=%0d step=%0d ev=%x",
                                     pkind, pstep, csr_dat_r[3:0]);
                            csr_adr <= CSR_RESP1;
                            xsub    <= 4'd12;
                        end
                    end else if (poll_cnt == 26'd0) begin
                        $display("ADAPTER_X_TIMEOUT kind=%0d step=%0d ev=%x",
                                 pkind, pstep, csr_dat_r[3:0]);
                        if (!((mb_stuck || tx_stuck) &&
                              ((pkind == PK_RMB) || (pkind == PK_WMB)))) begin
                            fail_step_l   <= x_fail_step;
                            fail_status_l <= {12'b0, csr_dat_r[3:0]};
                        end
                        if (((pkind == PK_RMB) || (pkind == PK_WMB)) &&
                            !tx_stuck)
                            mb_stuck <= 1'b1;
                        resp_len      <= 17'd0;
                        last_err      <= ST_DEV_ERR;
                        err_code      <= ST_DEV_ERR;
                        state         <= S_RESP_H;
                    end else begin
                        poll_cnt <= poll_cnt - 1'b1;
                    end
                end
                4'd12: begin
                    xsub <= 4'd13;
                end
                4'd13: begin
                    last_r1 <= csr_dat_r[7:0];
                    xsub    <= 4'd0;
                    if (pkind == PK_READ) begin
                        pstep    <= P_R_DATA;
                        poll_cnt <= CMD_POLL_MAX;
                    end else if (pkind == PK_WRITE) begin
                        pstep    <= P_WR_DATA;

                        poll_cnt <= SINK_POLL_MAX;

                        sink_data <= wbuf_q;
                    end else if (pkind == PK_RMB) begin

                        pstep <= (pstep == P_RM_CMD18) ? P_RM_CAP
                                                       : P_RM_DONE;
                        if (pstep == P_RM_CMD18) begin

                            cap_act  <= 1'b1;
                            cap_rdy  <= 1'b0;
                            cap_ovf  <= 1'b0;
                            cap_idx  <= 10'd0;
                            poll_cnt <= CMD_POLL_MAX;
                        end
                    end else if (pkind == PK_WMB) begin

                        pstep <= (pstep == P_WM_CMD25) ? P_WM_STREAM
                               : (pstep == P_WM_STOP) ? P_WM_TMOR
                                                      : P_WM_DONE;
                        if (pstep == P_WM_CMD25) begin
                            poll_cnt  <= SINK_POLL_MAX;
                            sink_data <= wbuf_q;
                        end
                    end else begin
                        pstep <= pstep + 1'b1;
                    end
                end

                4'd14: begin
                    if (mb_settle > 16'd1) begin
                        mb_settle <= mb_settle - 1'b1;
                    end else if (mb_settle == 16'd1) begin
                        csr_adr   <= CSR_DATA_EVENT;
                        mb_settle <= 16'd0;
                    end else begin
                        xsub <= 4'd15;
                    end
                end
                4'd15: begin
                    cur_ev <= csr_dat_r[3:0];
                    if (csr_dat_r[3] || csr_dat_r[2] || csr_dat_r[1]) begin

                        $display("ADAPTER_RDMB_BLK_FAULT blk=%0d ev=%x",
                                 mb_idx, csr_dat_r[3:0]);
                        last_err      <= ST_DEV_ERR;
                        fail_step_l   <= RD_DATA_EV;
                        fail_status_l <= {12'b0, csr_dat_r[3:0]};
                        source_ready  <= 1'b0;
                        cap_act       <= 1'b0;
                        rd_body_act   <= 1'b0;
                        mb_stuck      <= 1'b1;
                        err_code      <= ST_DEV_ERR;
                        if (mb_hdr_sent) mb_late_fail <= 1'b1;
                        pstep <= P_RM_STOP;
                        xsub  <= 4'd0;
                    end else if (mb_idx == (mb_blocks - 8'd1)) begin
                        if (csr_dat_r[0]) begin
                            pstep <= P_RM_BODY;
                            xsub  <= 4'd0;
                        end else if (poll_cnt == 26'd0) begin
                            $display("ADAPTER_RDMB_DONE_TIMEOUT blk=%0d ev=%x",
                                     mb_idx, csr_dat_r[3:0]);
                            last_err      <= ST_DEV_ERR;
                            fail_step_l   <= RD_DATA_TO;
                            fail_status_l <= {12'b0, csr_dat_r[3:0]};
                            source_ready  <= 1'b0;
                            cap_act       <= 1'b0;
                            rd_body_act   <= 1'b0;
                            mb_stuck      <= 1'b1;
                            err_code      <= ST_DEV_ERR;
                            if (mb_hdr_sent) mb_late_fail <= 1'b1;
                            pstep <= P_RM_STOP;
                            xsub  <= 4'd0;
                        end else begin
                            poll_cnt <= poll_cnt - 1'b1;
                        end
                    end else if (csr_dat_r[0] &&
                                 ((mb_idx + cap_pend) != (mb_blocks - 8'd1))) begin

                        $display("ADAPTER_RDMB_EARLY_DONE blk=%0d n=%0d pend=%0d",
                                 mb_idx, mb_blocks, cap_pend);
                        last_err      <= ST_DEV_ERR;
                        fail_step_l   <= RD_DATA_EV;
                        fail_status_l <= {12'b0, csr_dat_r[3:0]};
                        source_ready  <= 1'b0;
                        cap_act       <= 1'b0;
                        rd_body_act   <= 1'b0;
                        mb_stuck      <= 1'b1;
                        err_code      <= ST_DEV_ERR;
                        if (mb_hdr_sent) mb_late_fail <= 1'b1;
                        pstep <= P_RM_STOP;
                        xsub  <= 4'd0;
                    end else begin

                        pstep <= P_RM_BODY;
                        xsub  <= 4'd0;
                    end
                end
                default: xsub <= 4'd0;
                endcase
            end

            S_RXBODY: begin
                ep_rx_rdy <= 1'b1;
                if (ep_rx_dval && ep_rx_rdy) begin

                    if (wr_idx == BLK_WORDS - 1'b1) begin
                        ep_rx_rdy <= 1'b0;
                        if (op_lat == OP_WRITE_BLOCKS) begin

                            mb_rx_pend <= 1'b1;
                            pkind <= PK_WMB;

                            if (mb_idx == 8'd0) begin
                                pstep <= P_WM_CNT;
                                xsub  <= 4'd0;
                            end else begin
                                pstep <= P_WM_CMD25;
                                xsub  <= 4'd12;
                            end
                        end else begin
                            pkind <= PK_WRITE;
                            pstep <= P_WR_CNT;
                            xsub  <= 4'd0;
                        end
                        state <= S_EXEC;
                    end else begin
                        wr_idx <= wr_idx + 1'b1;
                    end
                end
            end

            S_RESP_H: begin
                ep_rx_rdy <= 1'b0;
                if (ep_tx_full) begin
                    if (tx_gone_cnt == TX_GONE_MAX) begin

                        tx_stuck      <= 1'b1;
                        tx_gone_cnt   <= 29'd0;
                        ep_tx_dval    <= 1'b0;
                        last_err      <= ST_DEV_ERR;
                        fail_step_l   <= TX_STALL;
                        fail_status_l <= {12'd0, resp_idx};
                        $display("ADAPTER_TX_STALL state=RESP_H idx=%0d len=%0d seq=%04x op=%02x",
                                 resp_idx, resp_len, seq_lat, op_lat);
                        resp_idx      <= 4'd0;
                        if (mb_read) begin

                            cap_act      <= 1'b0;
                            rd_body_act  <= 1'b0;
                            source_ready <= 1'b0;
                            pkind <= PK_RMB;
                            pstep <= P_RM_STOP;
                            xsub  <= 4'd0;
                            state <= S_EXEC;
                        end else begin
                            state         <= S_HDR;
                            ep_rx_rdy     <= 1'b1;
                        end
                    end else begin

                        tx_gone_cnt <= tx_gone_cnt + 1'b1;
                        ep_tx_dval  <= 1'b0;
                    end
                end else begin
                    tx_gone_cnt <= 29'd0;
                    ep_tx_dval   <= 1'b1;
                    case (resp_idx)
                    4'd0: ep_tx_data <= 8'h53;
                    4'd1: ep_tx_data <= 8'h55;
                    4'd2: ep_tx_data <= op_lat;
                    4'd3: ep_tx_data <= err_code;
                    4'd4: ep_tx_data <= seq_lat[7:0];
                    4'd5: ep_tx_data <= seq_lat[15:8];
                    4'd6: ep_tx_data <= resp_len[7:0];
                    4'd7: ep_tx_data <= resp_len[15:8];
                    4'd8: ep_tx_data <= (err_code != ST_OK) ? fail_status_l[7:0]
                                                            : aux_lat[7:0];
                    4'd9: ep_tx_data <= (err_code != ST_OK) ? fail_status_l[15:8]
                                                            : aux_lat[15:8];
                    4'd10:ep_tx_data <= (err_code != ST_OK) ? fail_step_l
                                                            : aux_lat[23:16];
                    4'd11:ep_tx_data <= (err_code != ST_OK) ? 8'h00
                                                            : aux_lat[31:24];
                    default: ep_tx_data <= 8'h00;
                    endcase
                    resp_idx <= resp_idx + 1'b1;
                    if (resp_idx == 4'd12) begin

                        resp_idx   <= 4'd0;
                        ep_tx_dval <= 1'b0;
                        if (resp_len != 17'd0) begin
                            body_idx <= 17'd0;
                            state    <= S_RESP_D;
                        end else begin
                            state      <= S_HDR;
                            ep_rx_rdy  <= 1'b1;
                        end
                    end
                end
            end

            S_RESP_D: begin
                ep_rx_rdy <= 1'b0;
                if (ep_tx_full) begin

                    if (tx_gone_cnt == TX_GONE_MAX) begin
                        tx_stuck      <= 1'b1;
                        tx_gone_cnt   <= 29'd0;
                        ep_tx_dval    <= 1'b0;
                        last_err      <= ST_DEV_ERR;
                        fail_step_l   <= TX_STALL;
                        fail_status_l <= body_idx[15:0];
                        if (mb_read) begin
                            cap_act      <= 1'b0;
                            rd_body_act  <= 1'b0;
                            source_ready <= 1'b0;

                            pkind <= PK_RMB;
                            pstep <= P_RM_STOP;
                            xsub  <= 4'd0;
                            state <= S_EXEC;
                        end else begin
                            state         <= S_HDR;
                            ep_rx_rdy     <= 1'b1;
                        end
                        $display("ADAPTER_TX_STALL state=RESP_D idx=%0d len=%0d seq=%04x op=%02x",
                                 body_idx, resp_len, seq_lat, op_lat);
                    end else begin

                        tx_gone_cnt <= tx_gone_cnt + 1'b1;
                        ep_tx_dval  <= 1'b0;
                    end
                end else begin
                    tx_gone_cnt <= 29'd0;

                    if (body_idx < (mb_read ? 17'd512 : resp_len)) begin
                        ep_tx_dval <= 1'b1;
                        ep_tx_data <= body_buf ?
                            (mb_read ? mb_buf[cap_rptr + body_idx[8:0]]
                                     : rbuf512[body_idx[8:0]])
                            : body_byte;
                        body_idx   <= body_idx + 1'b1;
                    end else begin
                        ep_tx_dval <= 1'b0;
                        if (op_lat == OP_READ_BLOCKS) begin
                            cap_rptr <= cap_rptr + 13'd512;
                            if (mb_idx != (mb_blocks - 8'd1)) begin
                                rd_body_act <= 1'b0;
                                mb_idx    <= mb_idx + 1'b1;
                                poll_cnt  <= CMD_POLL_MAX;
                                pkind     <= PK_RMB;
                                pstep     <= P_RM_CAP;
                                xsub      <= 4'd0;
                                state     <= S_EXEC;
                            end else begin

                                rd_body_act  <= 1'b0;
                                cap_act      <= 1'b0;
                                source_ready <= 1'b0;
                                pkind        <= PK_RMB;
                                pstep        <= P_RM_STOP;
                                xsub         <= 4'd0;
                                state        <= S_EXEC;
                            end
                        end else begin
                            state      <= S_HDR;
                            ep_rx_rdy  <= 1'b1;
                        end
                    end
                end
            end

            default: state <= S_HDR;
            endcase
        end
    end

    reg [7:0] body_byte;
    always @* begin
        case (body_idx[4:0])
        5'd0:  body_byte = diag_body ? 8'hA5 : last_r1;

        5'd1:  body_byte = diag_body ? {4'b0, (sink_stuck | mb_stuck | tx_stuck), cd_lat, card_hc, init_done}
                                     : {cd_lat, 2'b0, 1'b0, 3'b0, card_hc};
        5'd2:  body_byte = diag_body ? csr_wr_cnt[7:0]  : card_ocr[15:8];
        5'd3:  body_byte = diag_body ? csr_wr_cnt[15:8] : card_ocr[7:0];
        5'd4:  body_byte = csr_wr_cnt[23:16];
        5'd5:  body_byte = csr_wr_cnt[31:24];
        5'd6:  body_byte = fail_step_l;
        5'd7:  body_byte = last_err;
        5'd8:  body_byte = last_r1;
        5'd9:  body_byte = {7'b0, cd_lat};
        default: body_byte = 8'h00;
        endcase
    end

`ifdef T3_DIAG

    assign o_dbg_fail_step   = fail_step_l;
    assign o_dbg_fail_status = fail_status_l;
    assign o_dbg_cap_ovf     = cap_ovf;
    assign o_dbg_rd_data_ev  = (fail_step_l == RD_DATA_EV);
    assign o_dbg_sticky      = sink_stuck | mb_stuck | tx_stuck;

    assign o_dbg_src_beat    = source_valid & source_ready;
    assign o_dbg_cap_beat    = cap_act & cap_pop & ~cap_ovf &
                               (cap_pend != 5'd16);
    assign o_dbg_cap_wptr    = cap_wptr;
    assign o_dbg_body_mid    = (state == S_RESP_D) &&
                               (body_idx < (mb_read ? 17'd512 : resp_len));

    assign o_dbg_body_tx_beat = (state == S_RESP_D) && !ep_tx_full &&
                                (body_idx < (mb_read ? 17'd512 : resp_len));
    assign o_dbg_hdr_tx_beat  = (state == S_RESP_H) && !ep_tx_full &&
                                (resp_idx < 4'd12);
    assign o_dbg_state        = state;
    assign o_dbg_pstep        = pstep;
    assign o_dbg_xsub         = xsub;
    assign o_dbg_cap_rdy      = cap_rdy;
    assign o_dbg_cap_pend     = cap_pend;
`endif

endmodule
