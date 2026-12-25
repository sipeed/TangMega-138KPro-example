// SATA FIS receiver: passive classify/capture plus an optional DMA data path.
//
// Passive layer (always running): tracks frame boundaries on the 32-bit RX
// dword stream, latches d0..d6 of every frame (d1..d6 are zeroed at each
// frame start so stale fields never cross frames), classifies the type
// through the expected-length table, and pulses `fis_valid` at the last
// dword of every frame received while armed. Fixed-length expectations per
// SATA 3.4/3.5: 27h/34h/5Fh = 5, 39h = 1, 41h DMA Setup = 7, 58h BIST = 3,
// A1h Set Device Bits = 2; 46h Data and unknown types are variable.
// A fixed-length type ending with a different dword count, a frame longer
// than 4096 dwords, or an rx_err inside a frame sets the sticky
// `frame_error`. Named Register D2H decode follows the spec layout:
// status = DW0[23:16], error = DW0[31:24] (same bytes the D2H carrier in
// sata_write_cmd uses; E_Status exists only in PIO Setup).
//
// DMA Setup capture (passive, any mode): a structurally valid 7-dword 41h
// latches `dmasup_seen` and `dmasup_flags` = DW0[15:8] (bit5=D, bit6=I,
// bit7=A); DW1/DW2 are the 64-bit DMA buffer identifier, DW4 the buffer
// offset and DW5 the transfer count (raw in fis_d1..d6).
//
// Additional passive field decode (raw capture remains available):
// A1h Set Device Bits latches Error, Status-Hi/Lo, N/I, PM Port and SActive;
// 58h BIST latches Pattern Definition and Data1/Data2; 39h DMA Activate
// latches its PM Port. Each `*_seen` is sticky until `start`/`clear`.
//
// Active DMA layer: when `start` is taken with `dma_mode` high, the
// receiver expects a seven-dword DMA Setup (41h) and then Data (46h) frames
// whose payload streams out on data_we/data/data_addr until
// `data_count == expected_dwords`; completion latches `dma_done`. A
// non-Data frame before completion, a payloadless Data FIS, Data payload
// beyond the expected count, or Data after completion aborts the exchange
// into `frame_error`; a trailing Register D2H (34h) after completion is
// observed passively like any other frame. `stop` disarms everything;
// `start` re-arms and clears captured results: a one-dword frame arriving
// in the arming cycle is honored, the tail of a pre-start multi-dword
// frame is dropped (as in sata_pio_rx). `clear` wipes results while
// keeping frame-boundary tracking; assert it between frames.

module sata_fis_rx (
    input  wire        clk,
    input  wire        rst_n,

    input  wire        clear,
    input  wire        start,
    input  wire        stop,
    input  wire        dma_mode,
    input  wire [15:0] expected_dwords,

    input  wire        rx_valid,
    input  wire [31:0] rx_data,
    input  wire        rx_last,
    input  wire        rx_err,

    output reg         fis_valid,
    output reg  [7:0]  fis_type_q,
    output reg  [31:0] fis_d0,
    output reg  [31:0] fis_d1,
    output reg  [31:0] fis_d2,
    output reg  [31:0] fis_d3,
    output reg  [31:0] fis_d4,
    output reg  [31:0] fis_d5,
    output reg  [31:0] fis_d6,
    output reg  [12:0] fis_len_q,
    output reg         fis_len_ok,
    output reg  [7:0]  frame_count,
    output reg         frame_error,

    output reg  [7:0]  d2h_status,
    output reg  [7:0]  d2h_error,

    output reg         dmasup_seen,
    output reg  [7:0]  dmasup_flags,

    output reg         setdev_seen,
    output reg  [7:0]  setdev_error,
    output reg  [2:0]  setdev_status_hi,
    output reg  [2:0]  setdev_status_lo,
    output reg         setdev_notify,
    output reg         setdev_int,
    output reg  [3:0]  setdev_pmport,
    output reg  [31:0] setdev_sactive,
    output reg         bist_seen,
    output reg  [7:0]  bist_pattern,
    output reg  [31:0] bist_data1,
    output reg  [31:0] bist_data2,
    output reg         dma_act_seen,
    output reg  [3:0]  dma_act_pmport,

    output reg         data_we,
    output reg  [15:0] data_addr,
    output reg  [31:0] data,
    output reg  [15:0] data_count,
    output reg         dma_done
);

    localparam [12:0] BEAT_LIMIT = 13'd4096;

    reg        armed;
    reg        in_frame;
    reg        ignore_frame;
    reg [12:0] beat;

    // Active DMA exchange state.
    reg        dma_active;
    reg        dma_data_stage;
    reg        dma_completed;

    wire [12:0] beat_next_w = beat + 13'd1;
    // Type/count of the frame being ended this cycle: for a multi-dword
    // frame the latched header, for a one-dword frame the dword arriving
    // now.
    wire [31:0] cur_d0_w    = in_frame ? fis_d0 : rx_data;
    wire [7:0]  cur_type_w  = cur_d0_w[7:0];
    wire [31:0] cur_d1_w    = in_frame
                              ? ((beat_next_w == 13'd2) ? rx_data : fis_d1)
                              : 32'd0;
    wire [31:0] cur_d2_w    = in_frame
                              ? ((beat_next_w == 13'd3) ? rx_data : fis_d2)
                              : 32'd0;
    wire [12:0] total_dw_w  = in_frame ? beat_next_w : 13'd1;

    wire        is_reg_d2h_w, is_dma_act_w, is_dma_setup_w;
    wire        is_data_w, is_bist_w, is_set_dev_w;
    wire [12:0] fixed_len_w;
    wire        fixed_type_w;
    /* verilator lint_off PINCONNECTEMPTY */
    sata_fis_type u_cur_type (
        .t           (cur_type_w),
        .is_reg_h2d  (),
        .is_reg_d2h  (is_reg_d2h_w),
        .is_dma_act  (is_dma_act_w),
        .is_dma_setup(is_dma_setup_w),
        .is_data     (is_data_w),
        .is_bist     (is_bist_w),
        .is_pio_setup(),
        .is_set_dev  (is_set_dev_w),
        .known       (),
        .known_rx    (),
        .fixed_len   (fixed_len_w),
        .fixed       (fixed_type_w)
    );
    /* verilator lint_on PINCONNECTEMPTY */

    wire len_ok_w = !fixed_type_w || (fixed_len_w == total_dw_w);

    wire [17:0] count_after_w = {2'd0, data_count}
                                 + (data_write_w ? 18'd1 : 18'd0);
    wire        count_expect_w = (count_after_w
                                 == {2'd0, expected_dwords});

    wire data_write_w = in_frame && armed && dma_active && dma_data_stage
                        && !dma_completed && (is_data_w)
                        && ({2'd0, data_count} < {2'd0, expected_dwords});
    // Payload dword in an active Data frame that the exchange cannot
    // accept (count already satisfied).
    wire dma_over_w   = in_frame && armed && dma_active && dma_data_stage
                        && !dma_completed && (is_data_w)
                        && !data_write_w;

    // Frame-end conditions: a one-dword frame ends in its start cycle; a
    // multi-dword frame ends at its last dword.
    wire end_1dw_w = rx_valid && !rx_err && !in_frame && !ignore_frame
                     && rx_last;
    wire end_nw_w  = rx_valid && !rx_err && !start && in_frame
                     && !ignore_frame
                     && (beat_next_w <= BEAT_LIMIT) && rx_last;
    wire over_w    = rx_valid && in_frame && !ignore_frame
                     && (beat_next_w > BEAT_LIMIT);
    wire end_now_w = end_1dw_w | end_nw_w;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            armed          <= 1'b0;
            in_frame       <= 1'b0;
            ignore_frame   <= 1'b0;
            beat           <= 13'd0;
            fis_valid      <= 1'b0;
            fis_type_q     <= 8'd0;
            fis_d0         <= 32'd0;
            fis_d1         <= 32'd0;
            fis_d2         <= 32'd0;
            fis_d3         <= 32'd0;
            fis_d4         <= 32'd0;
            fis_d5         <= 32'd0;
            fis_d6         <= 32'd0;
            fis_len_q      <= 13'd0;
            fis_len_ok     <= 1'b0;
            frame_count    <= 8'd0;
            frame_error    <= 1'b0;
            d2h_status     <= 8'd0;
            d2h_error      <= 8'd0;
            dmasup_seen    <= 1'b0;
            dmasup_flags   <= 8'd0;
            setdev_seen    <= 1'b0;
            setdev_error   <= 8'd0;
            setdev_status_hi <= 3'd0;
            setdev_status_lo <= 3'd0;
            setdev_notify  <= 1'b0;
            setdev_int     <= 1'b0;
            setdev_pmport  <= 4'd0;
            setdev_sactive <= 32'd0;
            bist_seen      <= 1'b0;
            bist_pattern   <= 8'd0;
            bist_data1     <= 32'd0;
            bist_data2     <= 32'd0;
            dma_act_seen   <= 1'b0;
            dma_act_pmport <= 4'd0;
            data_we        <= 1'b0;
            data_addr      <= 16'd0;
            data           <= 32'd0;
            data_count     <= 16'd0;
            dma_done       <= 1'b0;
            dma_active     <= 1'b0;
            dma_data_stage <= 1'b0;
            dma_completed  <= 1'b0;
        end else begin
            fis_valid <= 1'b0;
            data_we   <= 1'b0;

            if (clear) begin
                fis_type_q   <= 8'd0;
                fis_len_q    <= 13'd0;
                fis_len_ok   <= 1'b0;
                frame_count  <= 8'd0;
                frame_error  <= 1'b0;
                d2h_status   <= 8'd0;
                d2h_error    <= 8'd0;
                dmasup_seen  <= 1'b0;
                dmasup_flags <= 8'd0;
                setdev_seen  <= 1'b0;
                setdev_error <= 8'd0;
                setdev_status_hi <= 3'd0;
                setdev_status_lo <= 3'd0;
                setdev_notify <= 1'b0;
                setdev_int    <= 1'b0;
                setdev_pmport <= 4'd0;
                setdev_sactive <= 32'd0;
                bist_seen    <= 1'b0;
                bist_pattern <= 8'd0;
                bist_data1   <= 32'd0;
                bist_data2   <= 32'd0;
                dma_act_seen <= 1'b0;
                dma_act_pmport <= 4'd0;
                data_count   <= 16'd0;
                dma_done     <= 1'b0;
            end else if (start) begin
                armed          <= 1'b1;
                frame_count    <= 8'd0;
                frame_error    <= 1'b0;
                fis_type_q     <= 8'd0;
                fis_len_q      <= 13'd0;
                fis_len_ok     <= 1'b0;
                d2h_status     <= 8'd0;
                d2h_error      <= 8'd0;
                dmasup_seen    <= 1'b0;
                dmasup_flags   <= 8'd0;
                setdev_seen    <= 1'b0;
                setdev_error   <= 8'd0;
                setdev_status_hi <= 3'd0;
                setdev_status_lo <= 3'd0;
                setdev_notify  <= 1'b0;
                setdev_int     <= 1'b0;
                setdev_pmport  <= 4'd0;
                setdev_sactive <= 32'd0;
                bist_seen      <= 1'b0;
                bist_pattern   <= 8'd0;
                bist_data1     <= 32'd0;
                bist_data2     <= 32'd0;
                dma_act_seen   <= 1'b0;
                dma_act_pmport <= 4'd0;
                data_count     <= 16'd0;
                dma_done       <= 1'b0;
                dma_active     <= dma_mode;
                dma_data_stage <= 1'b0;
                dma_completed  <= 1'b0;

                if (rx_err) begin
                    in_frame     <= 1'b0;
                    ignore_frame <= 1'b0;
                    frame_error  <= 1'b1;
                end else if (rx_valid) begin
                    if (in_frame) begin
                        // Drop the remainder of a frame that was already in
                        // progress before capture started.
                        ignore_frame <= !rx_last;
                        in_frame     <= 1'b0;
                    end else begin
                        beat       <= 13'd1;
                        fis_d0     <= rx_data;
                        fis_d1     <= 32'd0;
                        fis_d2     <= 32'd0;
                        fis_d3     <= 32'd0;
                        fis_d4     <= 32'd0;
                        fis_d5     <= 32'd0;
                        fis_d6     <= 32'd0;
                        in_frame   <= !rx_last;
                    end
                end else if (in_frame) begin
                    ignore_frame <= 1'b1;
                    in_frame     <= 1'b0;
                end else begin
                    ignore_frame <= 1'b0;
                end
            end else if (stop) begin
                armed        <= 1'b0;
                in_frame     <= 1'b0;
                ignore_frame <= 1'b0;
                dma_active   <= 1'b0;
            end else if (rx_err) begin
                if (armed)
                    frame_error <= 1'b1;
                dma_active   <= 1'b0;
                in_frame     <= 1'b0;
                ignore_frame <= 1'b0;
            end else if (over_w) begin
                // Frame longer than the 4096-dword limit.
                if (armed)
                    frame_error <= 1'b1;
                dma_active   <= 1'b0;
                in_frame     <= 1'b0;
                ignore_frame <= !rx_last;
            end else if (rx_valid) begin
                if (ignore_frame) begin
                    if (rx_last)
                        ignore_frame <= 1'b0;
                    in_frame <= 1'b0;
                end else begin
                    if (!in_frame) begin
                        // Frame start. d1..d6 are zeroed so stale fields
                        // never cross frames.
                        beat       <= 13'd1;
                        fis_d0     <= rx_data;
                        fis_d1     <= 32'd0;
                        fis_d2     <= 32'd0;
                        fis_d3     <= 32'd0;
                        fis_d4     <= 32'd0;
                        fis_d5     <= 32'd0;
                        fis_d6     <= 32'd0;
                        in_frame   <= !rx_last;
                    end else begin
                        beat <= beat_next_w;
                        // Latch payload dwords 2..5 of the frame.
                        case (beat_next_w)
                            13'd2: fis_d1 <= rx_data;
                            13'd3: fis_d2 <= rx_data;
                            13'd4: fis_d3 <= rx_data;
                            13'd5: fis_d4 <= rx_data;
                            13'd6: fis_d5 <= rx_data;
                            13'd7: fis_d6 <= rx_data;
                            default: ;
                        endcase

                        if (data_write_w) begin
                            data_we    <= 1'b1;
                            data_addr  <= data_count;
                            data       <= rx_data;
                            data_count <= data_count + 1'b1;
                        end else if (dma_over_w) begin
                            frame_error <= 1'b1;
                            dma_active  <= 1'b0;
                        end

                        if (rx_last)
                            in_frame <= 1'b0;
                    end

                end
            end

            // Shared frame-end processing: a one-dword frame ends in its
            // start cycle (including one coincident with `start`), a
            // multi-dword frame ends at its last dword. Placed after the
            // branch chain so an errored, dropped or oversized cycle never
            // reaches it.
            if (end_now_w) begin
                // `start` counts as armed: a one-dword frame coincident
                // with the arming edge is honored (the arming register
                // itself is only set by this same edge).
                if (armed || start) begin
                    fis_valid  <= 1'b1;
                    if (frame_count != 8'hff)
                        frame_count <= frame_count + 1'b1;
                    fis_type_q <= cur_type_w;
                    fis_len_q  <= total_dw_w;
                    fis_len_ok <= len_ok_w;
                    if (!len_ok_w)
                        frame_error <= 1'b1;

                    if (is_reg_d2h_w && len_ok_w) begin
                        d2h_status <= cur_d0_w[23:16];
                        d2h_error  <= cur_d0_w[31:24];
                    end

                    // A structurally valid DMA Setup is captured passively
                    // (any mode); the active layer below owns stage
                    // transitions and errors.
                    if (is_dma_setup_w && len_ok_w
                        && (total_dw_w == 13'd7)) begin
                        dmasup_seen  <= 1'b1;
                        dmasup_flags <= cur_d0_w[15:8];
                    end

                    // SATA 3.4/3.5 Set Device Bits: type[7:0], PM Port
                    // [11:8], I [14], N [15], Status-Lo [18:16],
                    // Status-Hi [22:20], Error [31:24]; DW1 = SActive.
                    if (is_set_dev_w && len_ok_w
                        && (total_dw_w == 13'd2)) begin
                        setdev_seen      <= 1'b1;
                        setdev_error     <= cur_d0_w[31:24];
                        setdev_status_hi <= cur_d0_w[22:20];
                        setdev_status_lo <= cur_d0_w[18:16];
                        setdev_notify    <= cur_d0_w[15];
                        setdev_int       <= cur_d0_w[14];
                        setdev_pmport    <= cur_d0_w[11:8];
                        setdev_sactive   <= cur_d1_w;
                    end

                    // BIST Activate: type[7:0], Pattern Definition [23:16];
                    // DW1/DW2 are Data1/Data2.
                    if (is_bist_w && len_ok_w && (total_dw_w == 13'd3)) begin
                        bist_seen    <= 1'b1;
                        bist_pattern <= cur_d0_w[23:16];
                        bist_data1   <= cur_d1_w;
                        bist_data2   <= cur_d2_w;
                    end

                    // DMA Activate carries only its one-dword PM Port.
                    if (is_dma_act_w && len_ok_w
                        && (total_dw_w == 13'd1)) begin
                        dma_act_seen   <= 1'b1;
                        dma_act_pmport <= cur_d0_w[11:8];
                    end

                    if (dma_active) begin
                        if (!dma_data_stage) begin
                            if ((is_dma_setup_w)
                                && (total_dw_w == 13'd7)) begin
                                dma_data_stage <= 1'b1;
                            end else begin
                                frame_error <= 1'b1;
                                dma_active  <= 1'b0;
                            end
                        end else if (is_data_w) begin
                            if (dma_completed) begin
                                // Data FIS after completion.
                                frame_error <= 1'b1;
                                dma_active  <= 1'b0;
                            end else if (total_dw_w == 13'd1) begin
                                // Data FIS with no payload dword.
                                frame_error <= 1'b1;
                                dma_active  <= 1'b0;
                            end else if (count_expect_w && !dma_over_w) begin
                                dma_completed <= 1'b1;
                                dma_done      <= 1'b1;
                            end
                        end else if (!dma_completed) begin
                            frame_error <= 1'b1;
                            dma_active  <= 1'b0;
                        end
                    end
                end
            end
        end
    end

endmodule
