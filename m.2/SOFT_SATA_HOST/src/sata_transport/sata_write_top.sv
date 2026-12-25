// Shared link owner for the read probe and the armed write command.
//
// The read probe remains the default TX/RX owner.  An armed write request is
// accepted only while the read probe is idle; ownership is then held until
// the write engine returns to idle.  RX data is routed to exactly one parser
// so a late D2H or Setup cannot leak between transactions.

module sata_write_top #(
    parameter integer TIMEOUT_BITS = 26
) (
    input  wire        clk,
    input  wire        rst_n,

    input  wire        tx_enable,
    input  wire        link_abort,
    input  wire        tx_ready,
    input  wire        tx_done,
    input  wire        tx_err,

    input  wire        rx_valid,
    input  wire [31:0] rx_data,
    input  wire        rx_last,
    input  wire        rx_err,
    output wire        rx_ready,

    output wire        tx_valid,
    output wire [31:0] tx_data,
    output wire        tx_last,
    output wire        tx_abort,

    input  wire        read_send,
    input  wire        cmd_read,
    input  wire        cmd_read4,
    input  wire        cmd_read_ext,
    input  wire        cmd_generic,
    input  wire [47:0] req_lba,
    input  wire [15:0] req_count,
    input  wire        dma_mode,
    input  wire [7:0]  dump_page,
    output wire [31:0] read_status,
    output wire [31:0] read_rx_d0,
    output wire [31:0] read_signature,
    output wire [31:0] model_lo,
    output wire [31:0] model_hi,
    output wire [31:0] serial_lo,
    output wire [31:0] serial_hi,
    output wire [31:0] cap_lo,
    output wire [31:0] cap_hi,
    output wire [31:0] sig_lo,
    output wire [31:0] sig_hi,
    output wire [31:0] sig2_lo,
    output wire [31:0] sig2_hi,
    output wire        read_busy,
    output wire [31:0] dump0,
    output wire [31:0] dump1,
    output wire [31:0] dump2,
    output wire [31:0] dump3,
    output wire [31:0] dump4,
    output wire [31:0] dump5,

    input  wire        armed,
    input  wire        start,
    input  wire        mode_flush,
    input  wire        begin_clear,
    output wire [6:0]  data_addr,
    input  wire [31:0] data_word,
    output wire [31:0] write_status,
    output wire        write_busy,
    output wire        write_done,
    output wire        write_error,
    output wire        write_issued,
    output wire [7:0]  write_seq,
    output wire        write_owner,
    output wire        write_start_dropped,

    // Host shadow/SError observer inputs (error causes/CDC resolved in top).
    input  wire        err_crc,
    input  wire        err_decode,
    input  wire        err_disparity,
    input  wire        err_unknown_type,
    input  wire        err_handshake,
    input  wire        err_link_seq,
    input  wire        err_internal,
    input  wire        err_protocol,
    input  wire        phyrdy_change,
    input  wire        comwake_detect,
    input  wire        cominit_detect,
    input  wire        comreset_req,
    input  wire [31:0] serr_w1c,
    output wire [31:0] serror,
    output wire [7:0]  shadow_command,
    output wire [15:0] shadow_features,
    output wire [47:0] shadow_lba,
    output wire [15:0] shadow_count,
    output wire [7:0]  shadow_device,
    output wire [7:0]  shadow_control,
    output wire [7:0]  shadow_icc,
    output wire [31:0] shadow_aux,
    output wire [7:0]  shadow_error,
    output wire [7:0]  shadow_status,
    output wire        shadow_irq_pending,
    output wire [3:0]  shadow_state,
    output wire [2:0]  shadow_direction,
    output wire        shadow_error_sticky
);

    wire        rd_rx_ready;
    wire        wr_rx_ready;
    reg         start_q;
    reg  [3:0]  read_quiet;
    wire        start_rise = start && !start_q;
    wire        read_quiet_ok = (read_quiet == 4'hf);
    wire        read_req = read_send | cmd_read | cmd_read4 | cmd_read_ext |
                           cmd_generic;
    wire        rd_tx_valid;
    wire [31:0] rd_tx_data;
    wire        rd_tx_last;
    wire        rd_tx_abort;
    wire        wr_tx_valid;
    wire [31:0] wr_tx_data;
    wire        wr_tx_last;
    wire        wr_tx_abort;

    // Always-on observer of the shared TX/RX FIS streams (C6 Group A R8/R9).
    sata_host_shadow u_host_shadow (
        .clk                 (clk),
        .rst_n               (rst_n),
        .tx_valid            (tx_valid),
        .tx_data             (tx_data),
        .tx_last             (tx_last),
        .tx_ready            (tx_ready),
        .tx_done             (tx_done),
        .tx_err              (tx_err),
        .tx_abort            (tx_abort),
        .rx_valid            (rx_valid),
        .rx_data             (rx_data),
        .rx_last             (rx_last),
        .rx_err              (rx_err),
        .err_crc             (err_crc),
        .err_decode          (err_decode),
        .err_disparity       (err_disparity),
        .err_unknown_type    (err_unknown_type),
        .err_handshake       (err_handshake),
        .err_link_seq        (err_link_seq),
        .err_internal        (err_internal),
        .err_protocol        (err_protocol),
        .phyrdy_change       (phyrdy_change),
        .comwake_detect      (comwake_detect),
        .cominit_detect      (cominit_detect),
        .comreset_req        (comreset_req),
        .serr_w1c            (serr_w1c),
        .serror              (serror),
        .shadow_command      (shadow_command),
        .shadow_features     (shadow_features),
        .shadow_lba          (shadow_lba),
        .shadow_count        (shadow_count),
        .shadow_device       (shadow_device),
        .shadow_control      (shadow_control),
        .shadow_icc          (shadow_icc),
        .shadow_aux          (shadow_aux),
        .shadow_error        (shadow_error),
        .shadow_status       (shadow_status),
        .shadow_irq_pending  (shadow_irq_pending),
        .shadow_state        (shadow_state),
        .shadow_direction    (shadow_direction),
        .shadow_error_sticky (shadow_error_sticky)
    );

    wire        rd_start = read_send && !write_busy && !write_owner;
    sata_identify_probe u_read (
        .clk         (clk),
        .rst_n       (rst_n),
        .tx_enable   (tx_enable),
        .send        (rd_start),
        .cmd_read    (cmd_read && !write_owner),
        .cmd_read4   (cmd_read4 && !write_owner),
        .cmd_read_ext(cmd_read_ext && !write_owner),
        .cmd_generic (cmd_generic && !write_owner),
        .req_lba_in  (req_lba),
        .req_count_in(req_count),
        .dma_mode    (dma_mode),
        .dump_page   (dump_page),
        .tx_valid    (rd_tx_valid),
        .tx_data     (rd_tx_data),
        .tx_last     (rd_tx_last),
        .tx_ready    (tx_ready && !write_owner),
        .tx_done     (tx_done && !write_owner),
        .tx_err      (tx_err && !write_owner),
        .link_abort  (link_abort),
        .tx_abort    (rd_tx_abort),
        .rx_valid    (rx_valid && !write_owner),
        .rx_data     (rx_data),
        .rx_last     (rx_last),
        .rx_err      (rx_err),
        .rx_ready    (rd_rx_ready),
        .status      (read_status),
        .rx_d0       (read_rx_d0),
        .signature   (read_signature),
        .model_lo    (model_lo),
        .model_hi    (model_hi),
        .serial_lo   (serial_lo),
        .serial_hi   (serial_hi),
        .cap_lo      (cap_lo),
        .cap_hi      (cap_hi),
        .sig_lo      (sig_lo),
        .sig_hi      (sig_hi),
        .sig2_lo     (sig2_lo),
        .sig2_hi     (sig2_hi),
        .busy        (read_busy),
        .dump0       (dump0),
        .dump1       (dump1),
        .dump2       (dump2),
        .dump3       (dump3),
        .dump4       (dump4),
        .dump5       (dump5)
    );

    wire        wr_start = start_rise && !read_busy && !read_req &&
                           !write_owner && read_quiet_ok;
    wire        wr_start_dropped = start_rise && !wr_start &&
                                   !write_busy && !write_owner;
    reg         owner_q;

    sata_write_cmd #(
        .TIMEOUT_BITS (TIMEOUT_BITS)
    ) u_write (
        .clk        (clk),
        .rst_n      (rst_n),
        .tx_enable  (tx_enable),
        .armed      (armed),
        .start      (wr_start),
        .clear_status(wr_start_dropped | begin_clear),
        .mode_flush (mode_flush),
        .data_addr  (data_addr),
        .data_word  (data_word),
        .tx_valid   (wr_tx_valid),
        .tx_data    (wr_tx_data),
        .tx_last    (wr_tx_last),
        .tx_ready   (tx_ready && owner_q),
        .tx_done    (tx_done && owner_q),
        .tx_err     (tx_err && owner_q),
        .link_abort (link_abort),
        .tx_abort   (wr_tx_abort),
        .rx_valid   (rx_valid && owner_q),
        .rx_data    (rx_data),
        .rx_last    (rx_last),
        .rx_err     (rx_err),
        .rx_ready   (wr_rx_ready),
        .status     (write_status),
        .busy       (write_busy),
        .done       (write_done),
        .error      (write_error),
        .write_issued(write_issued),
        .start_seq  (write_seq)
    );

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            owner_q <= 1'b0;
            start_q <= 1'b0;
            read_quiet <= 4'd0;
        end else begin
            start_q <= start;
            if (read_busy)
                read_quiet <= 4'd0;
            else if (read_quiet != 4'hf)
                read_quiet <= read_quiet + 1'b1;

            if (wr_start)
                owner_q <= 1'b1;
            else if (owner_q && !write_busy)
                owner_q <= 1'b0;
        end
    end

    assign write_owner = owner_q;
    assign write_start_dropped = wr_start_dropped;

    assign tx_valid = write_owner ? wr_tx_valid : rd_tx_valid;
    assign tx_data  = write_owner ? wr_tx_data  : rd_tx_data;
    assign tx_last  = write_owner ? wr_tx_last  : rd_tx_last;
    assign tx_abort = wr_tx_abort | rd_tx_abort;
    assign rx_ready = write_owner ? wr_rx_ready : rd_rx_ready;

endmodule
