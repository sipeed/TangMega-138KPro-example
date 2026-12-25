// PIO command probe: IDENTIFY DEVICE (0xEC), READ SECTORS (0x20) or
// READ SECTORS EXT (0x24); the console keys are p/R/Q/A, plus K for a
// generic READ EXT LBA/count descriptor.
//
// The generic command engine owns the H2D FIS, TX handshake, PIO framing and
// timeout/abort policy. This wrapper selects IDENTIFY, READ count=2 (R),
// READ count=4 (Q), fixed READ EXT (A), or a generic READ EXT descriptor
// (K; LBA/count inputs) and decodes the captured payload. `dump_page`
// selects a 24-byte window of the capture for full-sector host dumps. A trailing Register D2H
// (34h) is optional; a D2H Error/Status.ERR aborts the PIO exchange. Completion
// is the final PIO Setup E_Status.
//
// status[31:0]:
//   [31] busy  [30] tx_done  [29] tx_err  [28] pio_seen
//   [27] data_ok (128 IDENTIFY, 256 R/A, 512 Q, 128*K count)
//   [26] pio_status_ok
//   [25] rx_err  [24:17] completed frames  [16:9] data-count low 8
//   [8] done  [7] LBA3 zero  [6] LBA3 all-5A  [5] LBA3 valid
//   [4] READ EXT command echo  [3] first PIO Setup LBA/count echo OK
//   [2:0] state

module sata_identify_probe #(
    parameter integer TIMEOUT_BITS = 26
) (
    input  wire        clk,
    input  wire        rst_n,

    input  wire        tx_enable,
    input  wire        send,
    input  wire        cmd_read,
    input  wire        cmd_read4,
    input  wire        cmd_read_ext,
    input  wire        cmd_generic,
    input  wire [47:0] req_lba_in,
    input  wire [15:0] req_count_in,
    input  wire        dma_mode,
    input  wire [7:0]  dump_page,

    output wire        tx_valid,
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
    output wire [31:0] rx_d0,
    output wire [31:0] signature,
    output reg  [31:0] model_lo,
    output reg  [31:0] model_hi,
    output reg  [31:0] serial_lo,
    output reg  [31:0] serial_hi,
    output reg  [31:0] cap_lo,
    output reg  [31:0] cap_hi,
    output wire [31:0] sig_lo,
    output wire [31:0] sig_hi,
    output wire [31:0] sig2_lo,
    output wire [31:0] sig2_hi,
    output wire        busy,
    output wire [31:0] dump0,
    output wire [31:0] dump1,
    output wire [31:0] dump2,
    output wire [31:0] dump3,
    output wire [31:0] dump4,
    output wire [31:0] dump5
);

    wire        read_mode   = cmd_read || cmd_read4 || cmd_read_ext ||
                              cmd_generic;
    wire        dma_mode_active_w = dma_mode && (cmd_generic ||
                                                  cmd_read_ext);
    wire [7:0]  req_command = (cmd_read_ext || cmd_generic) ?
                              (dma_mode ? 8'h25 : 8'h24) :
                              read_mode ? 8'h20 : 8'hEC;
    wire [7:0]  req_c_port  = 8'h80;
    wire [15:0] req_features = 16'h0000;
    wire [47:0] req_lba      = cmd_generic ? req_lba_in : 48'd0;
    wire [15:0] req_count    = cmd_generic ? req_count_in :
                               cmd_read_ext ? 16'd2 :
                               cmd_read4    ? 16'd4 :
                               read_mode    ? 16'd2 : 16'd0;
    wire [7:0]  req_device   = read_mode ? 8'hE0 : 8'h40;
    wire [7:0]  req_control  = 8'd0;
    wire [7:0]  req_icc      = 8'd0;
    wire [31:0] req_aux      = 32'd0;
    wire        generic_count_bad = cmd_generic && (req_count_in == 16'd0 ||
                                                    req_count_in > 16'd8);
    wire [15:0] req_expected = cmd_generic ? (generic_count_bad ? 16'd0 :
                                               (req_count_in << 7)) :
                               cmd_read_ext ? 16'd256 :
                               cmd_read4    ? 16'd512 :
                               read_mode    ? 16'd256 : 16'd128;
    wire [7:0]  req_sectors  = cmd_generic ? (generic_count_bad ? 8'd0 :
                                               req_count_in[7:0]) :
                               cmd_read_ext ? 8'd2 :
                               cmd_read4    ? 8'd4 :
                               read_mode    ? 8'd2 : 8'd1;

    wire        data_we_w;
    wire [15:0] data_addr_w;
    wire [31:0] data_w;
    wire        req_clear_w;
    /* verilator lint_off UNUSEDSIGNAL */
    wire [31:0] status_cmd_w;
    /* verilator lint_on UNUSEDSIGNAL */
    /* verilator lint_off UNUSEDSIGNAL */
    wire [15:0] data_count_w;
    wire        cfg_error_w;
    wire        req_drop_w;
    /* verilator lint_on UNUSEDSIGNAL */

    (* syn_ramstyle = "block_ram" *) reg [31:0] data_mem [0:1023];
    reg [31:0] dump_rd_q;
    reg [15:0] d13_hi_q;
    reg [15:0] d14_hi_q;
    reg [7:0]  s3_count;
    reg        s3_zero_q;
    reg        s3_pat_q;
    wire       active_ext_w;

    wire        s3_seen_w  = (s3_count == 8'd128);
    wire        s3_zero_w  = s3_seen_w && s3_zero_q;
    wire        s3_pat_w   = s3_seen_w && s3_pat_q;
    wire        s3_addr_ok_w =
        (data_addr_w == (16'd384 + {8'd0, s3_count}));

    assign status = {status_cmd_w[31:9], status_cmd_w[8],
                     s3_zero_w, s3_pat_w, s3_seen_w,
                     active_ext_w, status_cmd_w[3], status_cmd_w[2:0]};

    wire [7:0] active_sectors_w;
    wire [9:0] dump_base = {dump_page, 2'b00} + {dump_page, 1'b0};

    reg [31:0] sig0_q, sig127_q, sig128_q, sig255_q, sig384_q, sig511_q;
    reg [9:0]  dump_rd_addr;
    reg [3:0]  dump_idx;
    reg [31:0] dump0_q, dump1_q, dump2_q, dump3_q, dump4_q, dump5_q;

    assign signature = sig0_q;
    assign sig_lo    = sig0_q;
    assign sig_hi    = sig127_q;
    assign sig2_lo   = (active_sectors_w == 8'd4) ? sig384_q : sig128_q;
    assign sig2_hi   = (active_sectors_w == 8'd4) ? sig511_q : sig255_q;

    wire [10:0] dump_a0 = {1'b0, dump_base};
    wire [10:0] dump_a1 = {1'b0, dump_base} + 11'd1;
    wire [10:0] dump_a2 = {1'b0, dump_base} + 11'd2;
    wire [10:0] dump_a3 = {1'b0, dump_base} + 11'd3;
    wire [10:0] dump_a4 = {1'b0, dump_base} + 11'd4;
    wire [10:0] dump_a5 = {1'b0, dump_base} + 11'd5;
    assign dump0 = ({{5{1'b0}}, dump_a0} < data_count_w) ? dump0_q : 32'd0;
    assign dump1 = ({{5{1'b0}}, dump_a1} < data_count_w) ? dump1_q : 32'd0;
    assign dump2 = ({{5{1'b0}}, dump_a2} < data_count_w) ? dump2_q : 32'd0;
    assign dump3 = ({{5{1'b0}}, dump_a3} < data_count_w) ? dump3_q : 32'd0;
    assign dump4 = ({{5{1'b0}}, dump_a4} < data_count_w) ? dump4_q : 32'd0;
    assign dump5 = ({{5{1'b0}}, dump_a5} < data_count_w) ? dump5_q : 32'd0;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            dump_idx     <= 4'd0;
            dump_rd_addr <= 10'd0;
            dump_rd_q     <= 32'd0;
            dump0_q      <= 32'd0;
            dump1_q      <= 32'd0;
            dump2_q      <= 32'd0;
            dump3_q      <= 32'd0;
            dump4_q      <= 32'd0;
            dump5_q      <= 32'd0;
        end else begin
            case (dump_idx)
                4'd0: begin
                    dump_rd_addr <= dump_base;
                    dump_idx     <= 4'd1;
                end
                4'd1: begin
                    dump_rd_q <= data_mem[dump_rd_addr];
                    dump_idx  <= 4'd2;
                end
                4'd2: begin
                    dump0_q      <= dump_rd_q;
                    dump_rd_addr <= dump_base + 10'd1;
                    dump_idx     <= 4'd3;
                end
                4'd3: begin
                    dump_rd_q <= data_mem[dump_rd_addr];
                    dump_idx  <= 4'd4;
                end
                4'd4: begin
                    dump1_q      <= dump_rd_q;
                    dump_rd_addr <= dump_base + 10'd2;
                    dump_idx     <= 4'd5;
                end
                4'd5: begin
                    dump_rd_q <= data_mem[dump_rd_addr];
                    dump_idx  <= 4'd6;
                end
                4'd6: begin
                    dump2_q      <= dump_rd_q;
                    dump_rd_addr <= dump_base + 10'd3;
                    dump_idx     <= 4'd7;
                end
                4'd7: begin
                    dump_rd_q <= data_mem[dump_rd_addr];
                    dump_idx  <= 4'd8;
                end
                4'd8: begin
                    dump3_q      <= dump_rd_q;
                    dump_rd_addr <= dump_base + 10'd4;
                    dump_idx     <= 4'd9;
                end
                4'd9: begin
                    dump_rd_q <= data_mem[dump_rd_addr];
                    dump_idx  <= 4'd10;
                end
                4'd10: begin
                    dump4_q      <= dump_rd_q;
                    dump_rd_addr <= dump_base + 10'd5;
                    dump_idx     <= 4'd11;
                end
                4'd11: begin
                    dump_rd_q <= data_mem[dump_rd_addr];
                    dump_idx  <= 4'd12;
                end
                4'd12: begin
                    dump5_q      <= dump_rd_q;
                    dump_rd_addr <= dump_base;
                    dump_idx     <= 4'd0;
                end
                default: begin
                    dump_rd_addr <= dump_base;
                    dump_idx     <= 4'd1;
                end
            endcase
        end
    end

    function [31:0] byte_order(input [31:0] v);
        byte_order = {v[7:0], v[15:8], v[23:16], v[31:24]};
    endfunction

    // C3-C1 action-event outputs are not consumed by this IDENTIFY/READ
    // probe; explicit empty named connections keep the unused ports visible
    // to a future host interface without a broad PINMISSING waiver.
    sata_host_cmd #(
        .TIMEOUT_BITS (TIMEOUT_BITS),
        .MAX_DATA_DWORDS (1024)
    ) u_cmd (
        .clk             (clk),
        .rst_n           (rst_n),
        .tx_enable       (tx_enable),
        .req             (send),
        .command         (req_command),
        .c_port          (req_c_port),
        .features        (req_features),
        .lba             (req_lba),
        .count           (req_count),
        .device          (req_device),
        .control         (req_control),
        .icc             (req_icc),
        .aux             (req_aux),
        .expected_dwords (req_expected),
        .sectors         (req_sectors),
        .dma_mode        (dma_mode_active_w),
        .is_control      (1'b0),
        .tx_valid        (tx_valid),
        .tx_data         (tx_data),
        .tx_last         (tx_last),
        .tx_ready        (tx_ready),
        .tx_done         (tx_done),
        .tx_err          (tx_err),
        .link_abort      (link_abort),
        .tx_abort        (tx_abort),
        .rx_valid        (rx_valid),
        .rx_data         (rx_data),
        .rx_last         (rx_last),
        .rx_err          (rx_err),
        .rx_ready        (rx_ready),
        .data_we         (data_we_w),
        .data_addr       (data_addr_w),
        .data            (data_w),
        .data_count      (data_count_w),
        .active_sectors  (active_sectors_w),
        .status          (status_cmd_w),
        .rx_d0           (rx_d0),
        .req_clear       (req_clear_w),
        .cfg_error       (cfg_error_w),
        .req_drop        (req_drop_w),
        .busy            (busy),
        .active_read_ext (active_ext_w),
        /* verilator lint_off PINCONNECTEMPTY */
        .async_pending   (),
        .async_status    (),
        .async_error     (),
        .async_notify    (),
        .async_int       (),
        .async_pmport    (),
        .async_sactive   (),
        .bist_unsupported(),
        .dma_activate_seen(),
        .dma_activate_pmport(),
        .pending_fis_seen(),
        .dma_path_status()
        /* verilator lint_on PINCONNECTEMPTY */
    );

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            model_lo  <= 32'd0;
            model_hi  <= 32'd0;
            serial_lo <= 32'd0;
            serial_hi <= 32'd0;
            cap_lo    <= 32'd0;
            cap_hi    <= 32'd0;
            d13_hi_q  <= 16'd0;
            d14_hi_q  <= 16'd0;
            s3_count  <= 8'd0;
            s3_zero_q <= 1'b1;
            s3_pat_q  <= 1'b1;
            sig0_q   <= 32'd0;
            sig127_q <= 32'd0;
            sig128_q <= 32'd0;
            sig255_q <= 32'd0;
            sig384_q <= 32'd0;
            sig511_q <= 32'd0;
        end else begin
            if (req_clear_w) begin
                model_lo  <= 32'd0;
                model_hi  <= 32'd0;
                serial_lo <= 32'd0;
                serial_hi <= 32'd0;
                cap_lo    <= 32'd0;
                cap_hi    <= 32'd0;
                d13_hi_q  <= 16'd0;
                d14_hi_q  <= 16'd0;
                s3_count  <= 8'd0;
                s3_zero_q <= 1'b1;
                s3_pat_q  <= 1'b1;
                sig0_q   <= 32'd0;
                sig127_q <= 32'd0;
                sig128_q <= 32'd0;
                sig255_q <= 32'd0;
                sig384_q <= 32'd0;
                sig511_q <= 32'd0;
                end else if (tx_abort) begin
                s3_count  <= 8'd0;
                s3_zero_q <= 1'b1;
                s3_pat_q  <= 1'b1;
                sig0_q   <= 32'd0;
                sig127_q <= 32'd0;
                sig128_q <= 32'd0;
                sig255_q <= 32'd0;
                sig384_q <= 32'd0;
                sig511_q <= 32'd0;
                end else if (data_we_w) begin
                data_mem[data_addr_w[9:0]] <= data_w;
                if (data_addr_w == 16'd0)   sig0_q   <= data_w;
                if (data_addr_w == 16'd127) sig127_q <= data_w;
                if (data_addr_w == 16'd128) sig128_q <= data_w;
                if (data_addr_w == 16'd255) sig255_q <= data_w;
                if (data_addr_w == 16'd384) sig384_q <= data_w;
                if (data_addr_w == 16'd511) sig511_q <= data_w;
                if (data_addr_w >= 16'd384) begin
                    s3_count  <= (s3_count == 8'hff) ? s3_count
                                                     : s3_count + 1'b1;
                    s3_zero_q <= s3_zero_q && s3_addr_ok_w &&
                                 (data_w == 32'd0);
                    s3_pat_q  <= s3_pat_q && s3_addr_ok_w &&
                                 (data_w == 32'h5A5A5A5A);
                end
                if (data_addr_w == 16'd5)
                    serial_lo <= byte_order(data_w);
                if (data_addr_w == 16'd6)
                    serial_hi <= byte_order(data_w);
                if (data_addr_w == 16'd13)
                    d13_hi_q <= data_w[31:16];
                if (data_addr_w == 16'd14) begin
                    model_lo <= {d13_hi_q[7:0], d13_hi_q[15:8],
                                 data_w[7:0], data_w[15:8]};
                    d14_hi_q <= data_w[31:16];
                end
                if (data_addr_w == 16'd15)
                    model_hi <= {d14_hi_q[7:0], d14_hi_q[15:8],
                                 data_w[7:0], data_w[15:8]};
                if (data_addr_w == 16'd30)
                    cap_lo <= data_w;
                if (data_addr_w == 16'd50)
                    cap_hi <= data_w;
            end
        end
    end

endmodule
