// flash_spi_ctrl.v - SPI flash bridge controller for EP2 (Flash B) and
// EP15 (Flash A). 16-byte request header / 12-byte response header; see
// docs/endpoint-protocol.md for opcodes, statuses and frame layouts.
`include "t3_diag_cfg.vh"
module flash_spi_ctrl #(
    parameter [7:0] DIV = 8'd4,

    parameter [28:0] TX_GONE_MAX = 29'd240_000_000,

    parameter [31:0] CLK_KHZ             = 32'd60_000,
    parameter [31:0] WIP_MS_SECTOR_ERASE = 32'd600,
    parameter [31:0] WIP_MS_PAGE_PROGRAM = 32'd10,
    parameter [31:0] WIP_MS_BLOCK_ERASE  = 32'd2500,
    parameter [31:0] WIP_MS_STREAM_PAGE  = 32'd10,

    parameter        T3_DIAG_EN          = 1'b0
)(
    input             clk,
    input             rst,
    input             busreset,

    input             ep_rx_dval,
    input      [7:0]  ep_rx_data,
    output reg        ep_rx_rdy,

    output reg        ep_tx_dval,
    output reg [7:0]  ep_tx_data,

    input             ep_tx_full,

    output reg        flash_csn,
    output wire       flash_clk,
    output wire       flash_mosi,
    input             flash_miso,
    output reg        flash_wpn,
    output reg        flash_holdn
`ifdef T3_DIAG

    ,output wire        o_t3_arm
    ,output wire        o_t3_arm_clear
    ,output wire [3:0]  o_t3_arm_ep
    ,output wire [7:0]  o_t3_arm_wd
    ,output wire        o_t3_read
    ,output wire        o_t3_latch
    ,output wire [3:0]  o_t3_bank
    ,output wire [3:0]  o_t3_word
    ,input      [63:0] i_t3_word

    ,output wire [3:0]  o_dbg_state
    ,output wire        o_dbg_tx_bp_state
    ,output wire [14:0] o_dbg_resp_len
    ,output wire [14:0] o_dbg_xfer_idx
    ,output wire        o_dbg_tx_gone
`ifdef T3_DIAG_V34
`ifdef T3_DIAG_HS

    ,output wire        o_t3d_hs_en
    ,output wire        o_t3d_hs_ctrl_wr
`endif
`endif
`endif
);

    localparam [31:0] WIP_CYC_SECTOR_ERASE = WIP_MS_SECTOR_ERASE * CLK_KHZ;
    localparam [31:0] WIP_CYC_PAGE_PROGRAM = WIP_MS_PAGE_PROGRAM * CLK_KHZ;
    localparam [31:0] WIP_CYC_BLOCK_ERASE  = WIP_MS_BLOCK_ERASE  * CLK_KHZ;
    localparam [31:0] WIP_CYC_STREAM_PAGE  = WIP_MS_STREAM_PAGE  * CLK_KHZ;

    localparam [7:0] OP_GET_ID       = 8'h01;
    localparam [7:0] OP_FLASH_CAPS   = 8'h02;
    localparam [7:0] OP_ERASE_SECTOR = 8'h10;
    localparam [7:0] OP_PAGE_PROGRAM = 8'h11;
    localparam [7:0] OP_WRITE_STREAM = 8'h12;
    localparam [7:0] OP_READ         = 8'h13;
    localparam [7:0] OP_ERASE_BLOCK  = 8'h14;
    localparam [7:0] OP_STATUS       = 8'h20;
    localparam [7:0] OP_COMMIT       = 8'h7F;
`ifdef T3_DIAG
    localparam [7:0] OP_T3_READ      = 8'h70;
    localparam [7:0] OP_T3_ARM       = 8'h71;
`ifdef T3_DIAG_V34
`ifdef T3_DIAG_HS
    localparam [7:0] OP_T3_CTRL      = 8'h72;
`endif
`endif
`endif

    localparam [7:0] ST_OK          = 8'h00;
    localparam [7:0] ST_BAD_CMD     = 8'h01;
    localparam [7:0] ST_BAD_ARG     = 8'h02;
    localparam [7:0] ST_WIP_TIMEOUT = 8'h03;

    localparam [7:0] CAPS_BITS      = 8'h07;
    localparam [7:0] CAPS_VER_MAJOR = 8'h01;
    localparam [7:0] CAPS_VER_MINOR = 8'h00;

    localparam [15:0] STREAM_MAX = 16'd2048;

    localparam [1:0] AFTER_NONE   = 2'd0;
    localparam [1:0] AFTER_RBUF   = 2'd1;
    localparam [1:0] AFTER_WRITE  = 2'd2;
    localparam [1:0] AFTER_STREAM = 2'd3;

    localparam [1:0] SRC_NONE   = 2'd0;
    localparam [1:0] SRC_RBUF   = 2'd1;
    localparam [1:0] SRC_STREAM = 2'd2;

    localparam [3:0] S_HDR     = 4'd0,
                     S_PAYLOAD = 4'd1,
                     S_WREN    = 4'd2,
                     S_CMD     = 4'd3,
                     S_WDATA   = 4'd4,
                     S_RDATA   = 4'd5,
                     S_RESP_H  = 4'd6,
                     S_RESP_D  = 4'd7,
                     S_STREAM  = 4'd8,
                     S_DSEL    = 4'd9,
                     S_WIP     = 4'd10;

    localparam [3:0] DSEL_WAIT = 4'd4;

    wire rst_all = rst | busreset;

    reg [7:0]  hdr [0:15];
    reg [7:0]  pbuf [0:255];
    reg [7:0]  rbuf [0:7];
    reg [3:0]  state;
    reg [3:0]  hdr_idx;
    reg [8:0]  pay_idx;
    reg [3:0]  rcmd_idx;
    reg [3:0]  dsel_cnt;
    reg [2:0]  rbuf_idx;
    reg [3:0]  resp_idx;

    reg [14:0] xfer_len;
    reg [14:0] xfer_idx;
    reg [7:0]  cmd_buf [0:3];
    reg [2:0]  cmd_len;
    reg [1:0]  after_mode;
    reg [1:0]  resp_src;
    reg        frame_bad;
    reg [14:0] resp_len;
    reg [7:0]  op_lat;
    reg [7:0]  err_code;
    reg [15:0] seq_lat;
    reg [31:0] aux_lat;

    reg        dsel_to_wip;

    reg        wren_en;

    reg        wip_wait_en;
    reg [31:0] wip_bound;
    reg [31:0] wip_tcnt;
    reg        wip_cmd;
    reg        wip_sr;

    reg [11:0] stream_rem;
    reg [23:0] stream_addr;

    reg        stream_hold;
    reg [7:0]  stream_data;

    reg [28:0] tx_gone_cnt;
`ifdef T3_DIAG

    reg        t3_arm_r;
    reg        t3_arm_clear_r;
    reg [3:0]  t3_arm_ep_r;
    reg [7:0]  t3_arm_wd_r;
    reg        t3_read_r;
    reg        t3_latch_r;
    reg [3:0]  t3_bank_r;
    reg [3:0]  t3_word_r;
    reg        t3_rbuf_load;

    reg        t3_word64_v;
    reg [63:0] t3_word64;
`ifdef T3_DIAG_V34
`ifdef T3_DIAG_HS

    reg        t3_hs_en_r;
    reg        t3_hs_ctrl_wr_r;
`endif
`endif
`endif

    wire [7:0]  h_op    = hdr[2];
    wire [15:0] h_seq   = {hdr[5], hdr[4]};
    wire [31:0] h_addr  = {hdr[9], hdr[8], hdr[7], hdr[6]};
    wire [15:0] h_len   = {hdr[11], hdr[10]};
    wire [31:0] h_aux   = {hdr[15], hdr[14], hdr[13], hdr[12]};
`ifdef T3_DIAG

    wire [31:0] h_aux_now = {ep_rx_data, hdr[14], hdr[13], hdr[12]};
`endif

    wire [11:0] stream_after = stream_rem - xfer_len[11:0];
    wire [23:0] stream_next  = stream_addr + {15'd0, xfer_len[8:0]};

    wire        tx_bp_state = (state == S_RESP_H) ||
                              (state == S_RESP_D) ||
                              (state == S_STREAM);
    wire        tx_gone     = ep_tx_full && (tx_gone_cnt == TX_GONE_MAX);

    reg        spi_start;
    reg [7:0]  spi_tx;
    wire       spi_busy;
    wire       spi_done;
    wire [7:0] spi_rx;

    spi_master #(.DIV_BITS(8)) u_spi (
        .clk     (clk),
        .rst     (rst_all),
        .start   (spi_start),
        .tx_data (spi_tx),
        .div     (DIV),
        .busy    (spi_busy),
        .done    (spi_done),
        .rx_data (spi_rx),
        .sclk    (flash_clk),
        .mosi    (flash_mosi),
        .miso    (flash_miso)
    );

    integer k;
    always @(posedge clk or posedge rst_all) begin
        if (rst_all) begin
            state       <= S_HDR;
            hdr_idx     <= 4'd0;
            pay_idx     <= 9'd0;
            rcmd_idx    <= 4'd0;
            dsel_cnt    <= 4'd0;
            rbuf_idx    <= 3'd0;
            resp_idx    <= 4'd0;
            xfer_len    <= 15'd0;
            xfer_idx    <= 15'd0;
            cmd_len     <= 3'd0;
            after_mode  <= AFTER_NONE;
            resp_src    <= SRC_NONE;
            frame_bad   <= 1'b0;
            resp_len    <= 15'd0;
            op_lat      <= 8'h00;
            err_code    <= 8'h00;
            seq_lat     <= 16'd0;
            aux_lat     <= 32'd0;
            dsel_to_wip <= 1'b0;
            wren_en     <= 1'b0;
            wip_wait_en <= 1'b0;
            wip_bound   <= WIP_CYC_SECTOR_ERASE;
            wip_tcnt    <= 32'd0;
            wip_cmd     <= 1'b0;
            wip_sr      <= 1'b0;
            stream_rem  <= 12'd0;
            stream_addr <= 24'd0;
            stream_hold <= 1'b0;
            stream_data <= 8'h00;
            ep_rx_rdy   <= 1'b1;
            ep_tx_dval  <= 1'b0;
            ep_tx_data  <= 8'h00;
            flash_csn   <= 1'b1;
            flash_wpn   <= 1'b1;
            flash_holdn <= 1'b1;
            spi_start   <= 1'b0;
            spi_tx      <= 8'h00;
`ifdef T3_DIAG
            t3_arm_r       <= 1'b0;
            t3_arm_clear_r <= 1'b0;
            t3_arm_ep_r    <= 4'd2;
            t3_arm_wd_r    <= 8'd21;
            t3_read_r      <= 1'b0;
            t3_latch_r     <= 1'b0;
            t3_bank_r      <= 4'd0;
            t3_word_r      <= 4'd0;
            t3_rbuf_load   <= 1'b0;
            t3_word64_v    <= 1'b0;
            t3_word64      <= 64'd0;
`ifdef T3_DIAG_V34
`ifdef T3_DIAG_HS
            t3_hs_en_r      <= 1'b1;
            t3_hs_ctrl_wr_r <= 1'b0;
`endif
`endif
`endif
        end else begin
            spi_start  <= 1'b0;
            ep_tx_dval <= 1'b0;
`ifdef T3_DIAG
            t3_arm_r   <= 1'b0;
            t3_read_r  <= 1'b0;
            t3_latch_r <= 1'b0;
`ifdef T3_DIAG_V34
`ifdef T3_DIAG_HS
            t3_hs_ctrl_wr_r <= 1'b0;
`endif
`endif
`endif

            case (state)
            S_HDR: begin
                ep_rx_rdy <= 1'b1;
                if (ep_rx_dval) begin
                    hdr[hdr_idx] <= ep_rx_data;
                    if (hdr_idx == 4'd15) begin
                        hdr_idx    <= 4'd0;
                        op_lat     <= h_op;
                        seq_lat    <= h_seq;

                        aux_lat    <= {ep_rx_data, hdr[14], hdr[13], hdr[12]};
                        xfer_len   <= h_len[14:0];
                        cmd_len    <= 3'd0;
                        after_mode <= AFTER_NONE;
                        resp_src   <= SRC_NONE;
                        resp_len   <= 15'd0;
                        rbuf[7]    <= 8'h00;
                        rbuf[6]    <= 8'h00;
                        rbuf[5]    <= 8'h00;
                        rbuf[4]    <= 8'h00;
                        rbuf[3]    <= 8'h00;
                        rbuf[2]    <= 8'h00;
                        rbuf[1]    <= 8'h00;
                        rbuf[0]    <= 8'h00;
                        dsel_to_wip<= 1'b0;
                        wren_en    <= 1'b0;
                        wip_wait_en<= 1'b0;
                        stream_rem <= 12'd0;
                        ep_rx_rdy  <= 1'b0;
                        err_code   <= 8'h00;
                        frame_bad  <= 1'b0;
`ifdef T3_DIAG
                        t3_rbuf_load <= 1'b0;
`endif

                        if (hdr[0] != 8'h53 || hdr[1] != 8'h55) begin

                            frame_bad <= 1'b1;
                            err_code  <= ST_BAD_CMD;
                            if (h_len != 16'd0) begin
                                xfer_len  <= (h_len > 16'd256) ? 15'd256 : h_len[14:0];
                                pay_idx   <= 9'd0;
                                ep_rx_rdy <= 1'b1;
                                state     <= S_PAYLOAD;
                            end else begin
                                state <= S_RESP_H;
                            end
                        end else begin
                            case (h_op)
                            OP_GET_ID: begin
                                cmd_len    <= 3'd1;
                                cmd_buf[0] <= 8'h9F;
                                after_mode <= AFTER_RBUF;
                                xfer_len   <= 15'd3;
                            end
                            OP_FLASH_CAPS: begin

                                resp_src <= SRC_RBUF;
                                resp_len <= 15'd8;
                                rbuf[0]  <= 8'h53;
                                rbuf[1]  <= 8'h55;
                                rbuf[2]  <= 8'h43;
                                rbuf[3]  <= CAPS_VER_MAJOR;
                                rbuf[4]  <= CAPS_VER_MINOR;
                                rbuf[5]  <= CAPS_BITS;
                                rbuf[6]  <= 8'h00;
                                rbuf[7]  <= 8'h00;
                                after_mode <= AFTER_NONE;
                            end
                            OP_STATUS: begin
                                cmd_len    <= 3'd1;
                                cmd_buf[0] <= 8'h05;
                                after_mode <= AFTER_RBUF;
                                xfer_len   <= 15'd1;
                            end
                            OP_ERASE_SECTOR: begin
                                cmd_len    <= 3'd4;
                                cmd_buf[0] <= 8'h20;
                                cmd_buf[1] <= h_addr[23:16];
                                cmd_buf[2] <= h_addr[15:8];
                                cmd_buf[3] <= h_addr[7:0];
                                after_mode <= AFTER_NONE;
                                wren_en     <= 1'b1;
                                wip_wait_en <= 1'b1;
                                wip_bound   <= WIP_CYC_SECTOR_ERASE;
                            end
                            OP_ERASE_BLOCK: begin
                                after_mode <= AFTER_NONE;
                                if (h_addr[15:0] != 16'd0) begin

                                    cmd_len    <= 3'd0;
                                    err_code   <= ST_BAD_ARG;
                                    state      <= S_RESP_H;
                                end else begin
                                    cmd_len    <= 3'd4;
                                    cmd_buf[0] <= 8'hD8;
                                    cmd_buf[1] <= h_addr[23:16];
                                    cmd_buf[2] <= h_addr[15:8];
                                    cmd_buf[3] <= h_addr[7:0];
                                    wren_en     <= 1'b1;
                                    wip_wait_en <= 1'b1;
                                    wip_bound   <= WIP_CYC_BLOCK_ERASE;
                                end
                            end
                            OP_PAGE_PROGRAM: begin

                                if (h_len == 16'd0 || h_len > 16'd256) begin
                                    after_mode <= AFTER_NONE;
                                    err_code   <= ST_BAD_ARG;
                                    state      <= S_RESP_H;
                                end else begin
                                    cmd_len    <= 3'd4;
                                    cmd_buf[0] <= 8'h02;
                                    cmd_buf[1] <= h_addr[23:16];
                                    cmd_buf[2] <= h_addr[15:8];
                                    cmd_buf[3] <= h_addr[7:0];
                                    after_mode <= AFTER_WRITE;
                                    state      <= S_PAYLOAD;
                                    pay_idx    <= 9'd0;
                                    ep_rx_rdy  <= 1'b1;
                                    wren_en     <= 1'b1;
                                    wip_wait_en <= 1'b1;
                                    wip_bound   <= WIP_CYC_PAGE_PROGRAM;
                                end
                            end
                            OP_WRITE_STREAM: begin

                                if (h_len == 16'd0 || h_len > STREAM_MAX) begin
                                    after_mode <= AFTER_NONE;
                                    err_code   <= ST_BAD_ARG;
                                    state      <= S_RESP_H;
                                end else begin
                                    cmd_len     <= 3'd4;
                                    cmd_buf[0]  <= 8'h02;
                                    cmd_buf[1]  <= h_addr[23:16];
                                    cmd_buf[2]  <= h_addr[15:8];
                                    cmd_buf[3]  <= h_addr[7:0];
                                    stream_addr <= h_addr[23:0];
                                    stream_rem  <= h_len[11:0];
                                    xfer_len    <= (h_len > 16'd256)
                                                   ? 15'd256 : h_len[14:0];
                                    after_mode  <= AFTER_WRITE;
                                    state       <= S_PAYLOAD;
                                    pay_idx     <= 9'd0;
                                    ep_rx_rdy   <= 1'b1;
                                    wren_en     <= 1'b1;
                                    wip_wait_en <= 1'b1;
                                    wip_bound   <= WIP_CYC_STREAM_PAGE;
                                end
                            end
                            OP_READ: begin

                                if (h_len == 16'd0 || h_len > 16'd16372) begin
                                    after_mode <= AFTER_NONE;
                                    err_code   <= ST_BAD_ARG;
                                    state      <= S_RESP_H;
                                end else begin
                                    cmd_len    <= 3'd4;
                                    cmd_buf[0] <= 8'h03;
                                    cmd_buf[1] <= h_addr[23:16];
                                    cmd_buf[2] <= h_addr[15:8];
                                    cmd_buf[3] <= h_addr[7:0];
                                    after_mode <= AFTER_STREAM;
                                end
                            end
                            OP_COMMIT: begin

                                after_mode <= AFTER_NONE;
                            end
`ifdef T3_DIAG
                            OP_T3_ARM: begin

                                after_mode <= AFTER_NONE;
                                if (T3_DIAG_EN) begin
                                    t3_arm_r       <= 1'b1;
                                    t3_arm_clear_r <= h_aux_now[31];
                                    t3_arm_ep_r    <= h_aux_now[3:0];
                                    t3_arm_wd_r    <= h_aux_now[15:8];
                                end else begin
                                    err_code <= ST_BAD_CMD;
                                end
                            end
                            OP_T3_READ: begin

                                after_mode <= AFTER_NONE;
                                if (T3_DIAG_EN) begin
                                    resp_src     <= SRC_RBUF;
                                    resp_len     <= 15'd8;
                                    t3_read_r    <= 1'b1;
                                    t3_latch_r   <= h_aux_now[31];
                                    t3_bank_r    <= h_aux_now[7:4];
                                    t3_word_r    <= h_aux_now[3:0];
                                    t3_rbuf_load <= 1'b1;
                                end else begin
                                    err_code <= ST_BAD_CMD;
                                end
                            end
`ifdef T3_DIAG_V34
`ifdef T3_DIAG_HS
                            OP_T3_CTRL: begin

                                after_mode <= AFTER_NONE;
                                if (T3_DIAG_EN) begin
                                    t3_hs_en_r      <= h_aux_now[0];
                                    t3_hs_ctrl_wr_r <= 1'b1;
                                end else begin
                                    err_code <= ST_BAD_CMD;
                                end
                            end
`endif
`endif
`endif
                            default: begin
                                after_mode <= AFTER_NONE;
                                err_code   <= ST_BAD_CMD;
                            end
                            endcase

                            if (h_op != OP_PAGE_PROGRAM && h_op != OP_WRITE_STREAM)
                                state <= S_WREN;
                        end
                    end else begin
                        hdr_idx <= hdr_idx + 1'b1;
                    end
                end
            end

            S_PAYLOAD: begin
                ep_rx_rdy <= 1'b1;
                if (ep_rx_dval) begin
                    if (pay_idx < 9'd256) pbuf[pay_idx[7:0]] <= ep_rx_data;
                    pay_idx <= pay_idx + 1'b1;

                    if (pay_idx + 1'b1 >= xfer_len[8:0]) begin
                        ep_rx_rdy <= 1'b0;
                        state     <= frame_bad ? S_RESP_H : S_WREN;
                    end
                end
            end

            S_WREN: begin

                if (wren_en) begin
                    if (!spi_busy && !spi_start) begin
                        flash_csn <= 1'b0;
                        if (rcmd_idx == 4'd0) begin
                            spi_tx    <= 8'h06;
                            spi_start <= 1'b1;
                            rcmd_idx  <= 4'd1;
                        end else begin
                            flash_csn <= 1'b1;
                            rcmd_idx  <= 4'd0;
                            dsel_cnt  <= DSEL_WAIT;
                            state     <= S_DSEL;
                        end
                    end
                end else begin
                    rcmd_idx <= 4'd0;
                    state    <= S_CMD;
                end
            end

            S_DSEL: begin
                flash_csn <= 1'b1;
                if (dsel_cnt == 4'd0) begin
                    if (dsel_to_wip) begin
                        dsel_to_wip <= 1'b0;
                        wip_tcnt    <= 32'd0;
                        wip_cmd     <= 1'b0;
                        wip_sr      <= 1'b0;
                        state       <= S_WIP;
                    end else begin
                        state <= S_CMD;
                    end
                end else begin
                    dsel_cnt <= dsel_cnt - 1'b1;
                end
            end

            S_CMD: begin
                if (!spi_busy && !spi_start) begin
                    if (rcmd_idx < {1'b0, cmd_len}) begin
                        flash_csn <= 1'b0;
                        spi_tx    <= cmd_buf[rcmd_idx[1:0]];
                        spi_start <= 1'b1;
                        rcmd_idx  <= rcmd_idx + 1'b1;
                    end else begin
                        rcmd_idx <= 4'd0;
                        case (after_mode)
                        AFTER_WRITE: begin
                            xfer_idx <= 15'd0;
                            state    <= S_WDATA;
                        end
                        AFTER_RBUF: begin
                            xfer_idx <= 15'd0;
                            rbuf_idx <= 3'd0;
                            state    <= S_RDATA;
                        end
                        AFTER_STREAM: begin

                            resp_len <= xfer_len;
                            resp_src <= SRC_STREAM;
                            resp_idx <= 4'd0;
                            state    <= S_RESP_H;
                        end
                        default: begin
                            flash_csn <= 1'b1;
                            if (wip_wait_en) begin

                                dsel_cnt    <= DSEL_WAIT;
                                dsel_to_wip <= 1'b1;
                                state       <= S_DSEL;
                            end else begin
                                state <= S_RESP_H;
                            end
                        end
                        endcase
                    end
                end
            end

            S_WDATA: begin
                if (!spi_busy && !spi_start) begin
                    if (xfer_idx < xfer_len) begin
                        spi_tx    <= pbuf[xfer_idx[7:0]];
                        spi_start <= 1'b1;
                        xfer_idx  <= xfer_idx + 1'b1;
                    end else begin
                        flash_csn <= 1'b1;
                        if (wip_wait_en) begin

                            dsel_cnt    <= DSEL_WAIT;
                            dsel_to_wip <= 1'b1;
                            state       <= S_DSEL;
                        end else begin
                            state <= S_RESP_H;
                        end
                    end
                end
            end

            S_WIP: begin

                if (wip_tcnt != 32'hFFFF_FFFF)
                    wip_tcnt <= wip_tcnt + 32'd1;

                if (!spi_busy && !spi_start) begin
                    if (!wip_cmd) begin
                        flash_csn <= 1'b0;
                        spi_tx    <= 8'h05;
                        spi_start <= 1'b1;
                        wip_cmd   <= 1'b1;
                        wip_sr    <= 1'b0;
                    end else if (spi_done && wip_sr) begin
                        if (spi_rx[0] == 1'b0) begin
                            flash_csn <= 1'b1;
                            if (op_lat == OP_WRITE_STREAM &&
                                stream_rem > xfer_len[11:0]) begin

                                stream_rem  <= stream_after;
                                stream_addr <= stream_next;
                                xfer_len    <= (stream_after > 12'd256)
                                               ? 15'd256
                                               : {3'd0, stream_after};
                                cmd_buf[1]  <= stream_next[23:16];
                                cmd_buf[2]  <= stream_next[15:8];
                                cmd_buf[3]  <= stream_next[7:0];
                                pay_idx     <= 9'd0;
                                ep_rx_rdy   <= 1'b1;
                                wip_tcnt    <= 32'd0;
                                wip_cmd     <= 1'b0;
                                wip_sr      <= 1'b0;
                                state       <= S_PAYLOAD;
                            end else begin
                                state <= S_RESP_H;
                            end
                        end else if (wip_tcnt >= wip_bound) begin
                            flash_csn <= 1'b1;
                            err_code  <= ST_WIP_TIMEOUT;
                            state     <= S_RESP_H;
                        end else begin
                            spi_tx    <= 8'h00;
                            spi_start <= 1'b1;
                        end
                    end else if (spi_done) begin

                        spi_tx    <= 8'h00;
                        spi_start <= 1'b1;
                        wip_sr    <= 1'b1;
                    end else if (wip_tcnt >= wip_bound) begin

                        flash_csn <= 1'b1;
                        err_code  <= ST_WIP_TIMEOUT;
                        state     <= S_RESP_H;
                    end
                end
            end

            S_RDATA: begin
                if (!spi_busy && !spi_start) begin
                    if (spi_done) begin
                        if (rbuf_idx < 3'd4) rbuf[rbuf_idx[2:0]] <= spi_rx;
                        rbuf_idx <= rbuf_idx + 1'b1;
                        if (xfer_idx + 1'b1 >= xfer_len) begin
                            flash_csn <= 1'b1;
                            resp_src  <= SRC_RBUF;
                            resp_len  <= xfer_len;
                            resp_idx  <= 4'd0;
                            state     <= S_RESP_H;
                        end else begin
                            spi_tx    <= 8'h00;
                            spi_start <= 1'b1;
                        end
                        xfer_idx <= xfer_idx + 1'b1;
                    end else if (xfer_idx == 15'd0) begin

                        spi_tx    <= 8'h00;
                        spi_start <= 1'b1;
                    end
                end
            end

            S_RESP_H: begin
`ifdef T3_DIAG

                if (T3_DIAG_EN && t3_rbuf_load) begin
                    t3_rbuf_load <= 1'b0;
                    t3_word64    <= i_t3_word;
                    t3_word64_v  <= 1'b1;
                end
                if (T3_DIAG_EN && t3_word64_v) begin
                    t3_word64_v <= 1'b0;
                    rbuf[0] <= t3_word64[7:0];
                    rbuf[1] <= t3_word64[15:8];
                    rbuf[2] <= t3_word64[23:16];
                    rbuf[3] <= t3_word64[31:24];
                    rbuf[4] <= t3_word64[39:32];
                    rbuf[5] <= t3_word64[47:40];
                    rbuf[6] <= t3_word64[55:48];
                    rbuf[7] <= t3_word64[63:56];
                end
`endif
                if (tx_gone) begin

                    flash_csn   <= 1'b1;
                    stream_hold <= 1'b0;
                    resp_idx    <= 4'd0;
                    xfer_idx    <= 15'd0;
                    state       <= S_HDR;
                end else if (!ep_tx_dval && !ep_tx_full) begin
                    if (resp_idx < 4'd12) begin
                        case (resp_idx)
                        4'd0: ep_tx_data <= 8'h53;
                        4'd1: ep_tx_data <= 8'h55;
                        4'd2: ep_tx_data <= op_lat;
                        4'd3: ep_tx_data <= err_code;
                        4'd4: ep_tx_data <= seq_lat[7:0];
                        4'd5: ep_tx_data <= seq_lat[15:8];
                        4'd6: ep_tx_data <= resp_len[7:0];

                        4'd7: ep_tx_data <= {1'b0, resp_len[14:8]};
                        4'd8: ep_tx_data <= aux_lat[7:0];
                        4'd9: ep_tx_data <= aux_lat[15:8];
                        4'd10:ep_tx_data <= aux_lat[23:16];
                        4'd11:ep_tx_data <= aux_lat[31:24];
                        default: ep_tx_data <= 8'h00;
                        endcase
                        ep_tx_dval <= 1'b1;
                        resp_idx   <= resp_idx + 1'b1;
                    end else begin
                        resp_idx <= 4'd0;
                        if (resp_src == SRC_RBUF && resp_len != 15'd0) begin
                            xfer_idx <= 15'd0;
                            state    <= S_RESP_D;
                        end else if (resp_src == SRC_STREAM && resp_len != 15'd0) begin
                            xfer_idx    <= 15'd0;
                            stream_hold <= 1'b0;
                            state       <= S_STREAM;
                        end else begin
                            state <= S_HDR;
                        end
                    end
                end
            end

            S_RESP_D: begin
                if (tx_gone) begin

                    flash_csn <= 1'b1;
                    xfer_idx  <= 15'd0;
                    state     <= S_HDR;
                end else if (!ep_tx_dval && !ep_tx_full) begin
                    if (xfer_idx < resp_len) begin
                        ep_tx_data <= rbuf[xfer_idx[2:0]];
                        ep_tx_dval <= 1'b1;
                        xfer_idx   <= xfer_idx + 1'b1;
                    end else begin
                        state <= S_HDR;
                    end
                end
            end

            S_STREAM: begin
                if (tx_gone) begin

                    flash_csn   <= 1'b1;
                    stream_hold <= 1'b0;
                    xfer_idx    <= 15'd0;
                    state       <= S_HDR;
                end else if (!spi_busy && !spi_start) begin
                    if (stream_hold) begin

                        if (!ep_tx_full) begin
                            ep_tx_data  <= stream_data;
                            ep_tx_dval  <= 1'b1;
                            stream_hold <= 1'b0;
                            if (xfer_idx + 1'b1 >= resp_len) begin
                                flash_csn <= 1'b1;
                                state     <= S_HDR;
                            end else begin
                                spi_tx    <= 8'h00;
                                spi_start <= 1'b1;
                            end
                            xfer_idx <= xfer_idx + 1'b1;
                        end
                    end else if (spi_done) begin
                        if (!ep_tx_full) begin
                            ep_tx_data <= spi_rx;
                            ep_tx_dval <= 1'b1;
                            if (xfer_idx + 1'b1 >= resp_len) begin
                                flash_csn <= 1'b1;
                                state     <= S_HDR;
                            end else begin
                                spi_tx    <= 8'h00;
                                spi_start <= 1'b1;
                            end
                            xfer_idx <= xfer_idx + 1'b1;
                        end else begin

                            stream_hold <= 1'b1;
                            stream_data <= spi_rx;
                        end
                    end else if (xfer_idx == 15'd0 && !ep_tx_full) begin

                        spi_tx    <= 8'h00;
                        spi_start <= 1'b1;
                    end
                end
            end

            default: state <= S_HDR;
            endcase
        end
    end

    always @(posedge clk or posedge rst_all) begin
        if (rst_all) begin
            tx_gone_cnt <= 29'd0;
        end else if (ep_tx_full && tx_bp_state) begin
            if (tx_gone_cnt != TX_GONE_MAX)
                tx_gone_cnt <= tx_gone_cnt + 1'b1;
        end else begin
            tx_gone_cnt <= 29'd0;
        end
    end

`ifdef T3_DIAG

    assign o_t3_arm       = t3_arm_r;
    assign o_t3_arm_clear = t3_arm_clear_r;
    assign o_t3_arm_ep    = t3_arm_ep_r;
    assign o_t3_arm_wd    = t3_arm_wd_r;
    assign o_t3_read      = t3_read_r;
    assign o_t3_latch     = t3_latch_r;
    assign o_t3_bank      = t3_bank_r;
    assign o_t3_word      = t3_word_r;

    assign o_dbg_state       = state;
    assign o_dbg_tx_bp_state = tx_bp_state;
    assign o_dbg_resp_len    = resp_len;
    assign o_dbg_xfer_idx    = xfer_idx;
    assign o_dbg_tx_gone     = tx_gone;
`ifdef T3_DIAG_V34
`ifdef T3_DIAG_HS

    assign o_t3d_hs_en      = t3_hs_en_r;
    assign o_t3d_hs_ctrl_wr = t3_hs_ctrl_wr_r;
`endif
`endif
`endif

endmodule
