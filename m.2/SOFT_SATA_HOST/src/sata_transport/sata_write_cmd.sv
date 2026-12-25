// Armed 48-bit WRITE SECTORS EXT / FLUSH CACHE engine.
//
// One transaction, fixed target LBA/count, no host LBA input and no LBA28
// path.  Data is withheld until the device PIO Setup matches direction,
// status, Error, full 48-bit LBA, count and Transfer Count.  Completion is a
// fresh Register D2H with Status/Error checked.  Aborts pulse `tx_abort` for
// the shared TX owner.

module sata_write_cmd #(
    parameter integer TIMEOUT_BITS = 26,
    parameter [47:0] TARGET_LBA = 48'h0000_3A38_6007,
    parameter [15:0] TARGET_COUNT = 16'd1
) (
    input  wire        clk,
    input  wire        rst_n,

    input  wire        tx_enable,
    input  wire        armed,
    input  wire        start,
    input  wire        clear_status,
    input  wire        mode_flush,

    output wire [6:0]  data_addr,
    input  wire [31:0] data_word,

    output reg         tx_valid,
    output wire [31:0] tx_data,
    output wire        tx_last,
    input  wire        tx_ready,
    input  wire        tx_done,
    input  wire        tx_err,
    input  wire        link_abort,
    output wire        tx_abort,

    input  wire        rx_valid,
    input  wire [31:0] rx_data,
    input  wire        rx_last,
    input  wire        rx_err,
    output wire        rx_ready,

    output wire [31:0] status,
    output wire        busy,
    output wire        done,
    output wire        error,
    output wire        write_issued,
    output wire [7:0]  start_seq
);

    localparam [7:0] PIO_SETUP = 8'h5f,
                     D2H       = 8'h34;
    localparam [7:0] WRITE_EXT = 8'h34,
                     FLUSH_CMD = 8'hE7;

    localparam [2:0] ST_IDLE       = 3'd0,
                     ST_REG_LOAD   = 3'd1,
                     ST_REG_WAIT   = 3'd2,
                     ST_SETUP_WAIT = 3'd3,
                     ST_DATA_LOAD  = 3'd4,
                     ST_DATA_WAIT  = 3'd5,
                     ST_D2H_WAIT   = 3'd6,
                     ST_FLUSH_WAIT = 3'd7;

    reg [2:0]  state;
    reg [7:0]  idx;
    reg [31:0] payload_q;
    reg        flush_q;
    reg        write_issued_q;
    reg        done_q;
    reg        error_q;
    reg        tx_err_q;
    reg        rx_err_q;
    reg        timeout_q;
    reg        abort_q;
    reg        start_q;
    reg [7:0]  start_seq_q;
    reg [TIMEOUT_BITS-1:0] timer;

    reg        in_frame;
    reg [7:0]  frame_type;
    reg [7:0]  frame_beats;
    /* verilator lint_off UNUSEDSIGNAL */
    reg [31:0] setup_d0;
    reg [23:0] setup_d1;
    reg [23:0] setup_d2;
    reg [7:0]  setup_estatus_q;
    reg [15:0] setup_count_q;
    reg [31:0] d2h_d0;
    /* verilator lint_on UNUSEDSIGNAL */
    reg        setup_valid_q;
    reg        setup_ok_q;
    reg        d2h_valid_q;
    reg        d2h_ok_q;

    wire [31:0] fis_dword_w;
    /* verilator lint_off UNUSEDSIGNAL */
    wire        fis_last_w;
    wire        fis_cfg_error_w;
    /* verilator lint_on UNUSEDSIGNAL */

    wire [7:0]  h2d_command = flush_q ? FLUSH_CMD : WRITE_EXT;
    wire [7:0]  h2d_device  = flush_q ? 8'h40 : 8'hE0;
    wire [15:0] h2d_count   = flush_q ? 16'd0 : TARGET_COUNT;
    wire [47:0] h2d_lba     = flush_q ? 48'd0 : TARGET_LBA;

    // Prefetch contract for the synchronous payload capture below:
    // data_addr is the address of the word that will be sampled at the edge
    // that advances idx (idx itself, not idx - 1).  payload_q therefore holds
    // mem[idx - 1] on every ST_DATA_LOAD cycle with idx in 1..128 of the Data
    // FIS; idx == 0 is the header and does not use payload_data.  Capture is
    // disabled on terminals and at idx == 128 so a stalled final word holds.
    assign data_addr = idx[6:0];

    wire payload_capture = (state == ST_DATA_LOAD) && tx_enable && !tx_err &&
                           !link_abort && tx_ready && (idx != 8'd128);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            payload_q <= 32'd0;
        else if (payload_capture)
            payload_q <= data_word;
    end

    assign tx_data  = (state == ST_REG_LOAD)  ? fis_dword_w :
                      (state == ST_DATA_LOAD) ? fis_dword_w : 32'd0;
    assign tx_last  = ((state == ST_REG_LOAD) && (idx == 8'd4)) ||
                      ((state == ST_DATA_LOAD) && (idx == 8'd128));
    assign tx_abort = abort_q;

    assign rx_ready = 1'b1;

    wire [7:0] setup_status = setup_d0[23:16];
    wire [7:0] setup_error  = setup_d0[31:24];
    wire setup_d            = setup_d0[13];
    wire [47:0] setup_lba   = {setup_d2[23:0], setup_d1[23:0]};
    wire [15:0] setup_count = setup_count_q;
    wire [7:0]  setup_estatus = setup_estatus_q;

    wire setup_last_ok =
        (setup_d == 1'b0) &&
        ((setup_status & 8'hC9) == 8'h48) &&
        (setup_error == 8'h00) &&
        (setup_lba == TARGET_LBA) &&
        (setup_count == TARGET_COUNT) &&
        (rx_data[15:0] == 16'd512) &&
        ((setup_estatus & 8'h09) == 8'h00);

    wire parser_reset = (start && !start_q) || link_abort || clear_status;
    wire setup_accept_window =
        (state == ST_SETUP_WAIT) ||
        (state == ST_REG_WAIT && tx_done && !flush_q);
    wire d2h_accept_window =
        (state == ST_D2H_WAIT) || (state == ST_FLUSH_WAIT) ||
        (tx_done && ((state == ST_DATA_WAIT) ||
                     (state == ST_REG_WAIT && flush_q)));
    wire [7:0] d2h_status = d2h_d0[23:16];
    wire [7:0] d2h_error  = d2h_d0[31:24];

    sata_h2d_fis u_fis (
        .is_data      (state == ST_DATA_LOAD),
        .is_dma_setup (1'b0),
        .dmas_flags   (8'h00),
        .dmas_cookie  (32'd0),
        .idx          ({4'd0, idx[7:0]}),
        .data_len_dw  (12'd128),
        .payload_data (payload_q),
        .command      (h2d_command),
        .c_port       (8'h80),
        .features     (16'h0000),
        .lba          (h2d_lba),
        .count        (h2d_count),
        .device       (h2d_device),
        .control      (8'h00),
        .icc          (8'h00),
        .aux          (32'd0),
        .dword        (fis_dword_w),
        .last         (fis_last_w),
        .cfg_error    (fis_cfg_error_w)
    );

    // RX parser.  Pending flags are sticky until the next `start`; this
    // preserves a Setup/D2H that completes coincident with tx_done.
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            in_frame     <= 1'b0;
            frame_type   <= 8'd0;
            frame_beats  <= 8'd0;
            setup_d0     <= 32'd0;
            setup_d1     <= 24'd0;
            setup_d2     <= 24'd0;
            setup_estatus_q <= 8'd0;
            setup_count_q   <= 16'd0;
            d2h_d0       <= 32'd0;
            setup_valid_q <= 1'b0;
            setup_ok_q   <= 1'b0;
            d2h_valid_q  <= 1'b0;
            d2h_ok_q     <= 1'b0;
            rx_err_q     <= 1'b0;
        end else begin
            if (parser_reset) begin
                in_frame      <= 1'b0;
                frame_type    <= 8'd0;
                frame_beats   <= 8'd0;
                setup_valid_q <= 1'b0;
                setup_ok_q    <= 1'b0;
                d2h_valid_q   <= 1'b0;
                d2h_ok_q      <= 1'b0;
                rx_err_q      <= 1'b0;
            end else if (rx_err) begin
                in_frame <= 1'b0;
                rx_err_q <= 1'b1;
            end else if (rx_valid) begin
                if (!in_frame) begin
                    in_frame    <= !rx_last;
                    frame_type  <= rx_data[7:0];
                    frame_beats <= 8'd1;
                    if (rx_data[7:0] == PIO_SETUP)
                        setup_d0 <= rx_data;
                    if (rx_data[7:0] == D2H)
                        d2h_d0 <= rx_data;
                end else begin
                    if (frame_beats != 8'hff)
                        frame_beats <= frame_beats + 1'b1;
                    if (frame_type == PIO_SETUP) begin
                        case (frame_beats)
                            8'd1: setup_d1 <= rx_data[23:0];
                            8'd2: setup_d2 <= rx_data[23:0];
                            8'd3: begin
                                setup_estatus_q <= rx_data[31:24];
                                setup_count_q   <= rx_data[15:0];
                            end
                            default: ;
                        endcase
                    end
                    if (rx_last) begin
                        in_frame <= 1'b0;
                        if ((frame_type == PIO_SETUP) && setup_accept_window) begin
                            setup_valid_q <= 1'b1;
                            setup_ok_q <= (frame_beats == 8'd4) &&
                                          setup_last_ok;
                        end else if ((frame_type == D2H) && d2h_accept_window) begin
                            d2h_valid_q <= 1'b1;
                            d2h_ok_q <= (frame_beats == 8'd4) &&
                                        ((d2h_status & 8'hC9) == 8'h40) &&
                                        (d2h_error == 8'h00);
                        end
                    end
                end
            end
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state          <= ST_IDLE;
            idx            <= 8'd0;
            flush_q        <= 1'b0;
            write_issued_q <= 1'b0;
            done_q         <= 1'b0;
            error_q        <= 1'b0;
            tx_err_q       <= 1'b0;
            timeout_q      <= 1'b0;
            abort_q        <= 1'b0;
            start_q        <= 1'b0;
            start_seq_q    <= 8'd0;
            timer          <= {TIMEOUT_BITS{1'b0}};
            tx_valid       <= 1'b0;
        end else begin
            abort_q <= 1'b0;
            start_q <= start;
            if (clear_status) begin
                done_q         <= 1'b0;
                error_q        <= 1'b0;
                write_issued_q <= 1'b0;
                tx_err_q       <= 1'b0;
                timeout_q      <= 1'b0;
                abort_q        <= 1'b0;
            end

            case (state)
                ST_IDLE: begin
                    tx_valid <= 1'b0;
                    timer    <= {TIMEOUT_BITS{1'b0}};
                    if (start && !start_q) begin
                        start_seq_q <= start_seq_q + 1'b1;
                        // WRITE requires the armed payload.  FLUSH is a
                        // separate, token-gated command and does not consume
                        // the buffer, so it is allowed after a restore upload
                        // has cleared the arm.
                        if ((!armed && !mode_flush) || !tx_enable) begin
                            error_q <= 1'b1;
                            done_q <= 1'b0;
                            write_issued_q <= 1'b0;
                        end else begin
                            flush_q   <= mode_flush;
                            idx       <= 8'd0;
                            done_q    <= 1'b0;
                            error_q   <= 1'b0;
                            tx_err_q  <= 1'b0;
                            timeout_q <= 1'b0;
                            abort_q   <= 1'b0;
                            write_issued_q <= 1'b0;
                            tx_valid  <= 1'b1;
                            state     <= ST_REG_LOAD;
                        end
                    end
                end

                ST_REG_LOAD: begin
                    if (!tx_enable || tx_err || link_abort) begin
                        tx_valid <= 1'b0;
                        tx_err_q <= 1'b1;
                        abort_q  <= 1'b1;
                        state    <= ST_IDLE;
                    end else if (tx_ready) begin
                        timer <= {TIMEOUT_BITS{1'b0}};
                        if (idx == 8'd4) begin
                            tx_valid <= 1'b0;
                            state    <= ST_REG_WAIT;
                        end else begin
                            idx <= idx + 1'b1;
                        end
                    end else if (timer == {TIMEOUT_BITS{1'b1}}) begin
                        tx_valid  <= 1'b0;
                        timeout_q <= 1'b1;
                        abort_q   <= 1'b1;
                        state     <= ST_IDLE;
                    end else begin
                        timer <= timer + 1'b1;
                    end
                end

                ST_REG_WAIT: begin
                    if (tx_err || link_abort) begin
                        tx_err_q <= 1'b1;
                        abort_q  <= 1'b1;
                        state    <= ST_IDLE;
                    end else if (tx_done) begin
                        timer <= {TIMEOUT_BITS{1'b0}};
                        if (flush_q) begin
                            state <= ST_FLUSH_WAIT;
                        end else begin
                            state <= ST_SETUP_WAIT;
                        end
                    end else if (timer == {TIMEOUT_BITS{1'b1}}) begin
                        timeout_q <= 1'b1;
                        abort_q   <= 1'b1;
                        state     <= ST_IDLE;
                    end else begin
                        timer <= timer + 1'b1;
                    end
                end

                ST_SETUP_WAIT: begin
                    if (rx_err_q || link_abort) begin
                        error_q  <= 1'b1;
                        abort_q  <= 1'b1;
                        state    <= ST_IDLE;
                    end else if (setup_valid_q) begin
                        if (!setup_ok_q) begin
                            error_q <= 1'b1;
                            abort_q <= 1'b1;
                            state   <= ST_IDLE;
                        end else begin
                            idx   <= 8'd0;
                            timer <= {TIMEOUT_BITS{1'b0}};
                            write_issued_q <= 1'b1;
                            tx_valid <= 1'b1;
                            state <= ST_DATA_LOAD;
                        end
                    end else if (timer == {TIMEOUT_BITS{1'b1}}) begin
                        timeout_q <= 1'b1;
                        abort_q   <= 1'b1;
                        state     <= ST_IDLE;
                    end else begin
                        timer <= timer + 1'b1;
                    end
                end

                ST_DATA_LOAD: begin
                    if (!tx_enable || tx_err || link_abort) begin
                        tx_valid <= 1'b0;
                        tx_err_q <= 1'b1;
                        abort_q  <= 1'b1;
                        state    <= ST_IDLE;
                    end else if (tx_ready) begin
                        timer <= {TIMEOUT_BITS{1'b0}};
                        if (idx == 8'd128) begin
                            tx_valid <= 1'b0;
                            state    <= ST_DATA_WAIT;
                        end else begin
                            idx <= idx + 1'b1;
                        end
                    end else if (timer == {TIMEOUT_BITS{1'b1}}) begin
                        tx_valid  <= 1'b0;
                        timeout_q <= 1'b1;
                        abort_q   <= 1'b1;
                        state     <= ST_IDLE;
                    end else begin
                        timer <= timer + 1'b1;
                    end
                end

                ST_DATA_WAIT: begin
                    if (tx_err || link_abort) begin
                        tx_err_q <= 1'b1;
                        abort_q  <= 1'b1;
                        state    <= ST_IDLE;
                    end else if (tx_done) begin
                        timer <= {TIMEOUT_BITS{1'b0}};
                        state <= ST_D2H_WAIT;
                    end else if (timer == {TIMEOUT_BITS{1'b1}}) begin
                        timeout_q <= 1'b1;
                        abort_q   <= 1'b1;
                        state     <= ST_IDLE;
                    end else begin
                        timer <= timer + 1'b1;
                    end
                end

                ST_D2H_WAIT, ST_FLUSH_WAIT: begin
                    if (rx_err_q || link_abort) begin
                        error_q  <= 1'b1;
                        abort_q  <= 1'b1;
                        state    <= ST_IDLE;
                    end else if (d2h_valid_q) begin
                        if (d2h_ok_q) begin
                            done_q <= 1'b1;
                            state  <= ST_IDLE;
                        end else begin
                            error_q <= 1'b1;
                            abort_q <= 1'b1;
                            state   <= ST_IDLE;
                        end
                    end else if (timer == {TIMEOUT_BITS{1'b1}}) begin
                        timeout_q <= 1'b1;
                        abort_q   <= 1'b1;
                        state     <= ST_IDLE;
                    end else begin
                        timer <= timer + 1'b1;
                    end
                end

                default: begin
                    tx_valid <= 1'b0;
                    abort_q  <= 1'b1;
                    state    <= ST_IDLE;
                end
            endcase
        end
    end

    assign busy = (state != ST_IDLE);
    assign done = done_q;
    assign error = error_q || tx_err_q || rx_err_q || timeout_q;
    assign write_issued = write_issued_q;
    assign start_seq = start_seq_q;

    assign status = {
        write_issued_q, done_q, error,
        setup_valid_q, setup_ok_q, d2h_valid_q, d2h_ok_q,
        frame_type, idx,
        tx_err_q, rx_err_q, timeout_q, flush_q,
        2'b00, state
    };

endmodule
