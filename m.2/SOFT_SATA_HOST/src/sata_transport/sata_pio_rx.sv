// Reusable PIO-in receiver.
//
// Consumes the 32-bit RX FIS dword stream and separates PIO Setup (5Fh)
// from Data (46h). A PIO Setup is structurally accepted only when it has
// exactly five dwords, has D=1, has valid initial Status/Error, and has a
// valid E_Status. Data is accepted only after a valid Setup, the expected
// byte count and a clean E_Status. The PIO data for one Setup must arrive
// in a single Data FIS (SATA 3.2 10.6.10); a short/split Data FIS is an
// error. Optional trailing Register D2H (34h) and unrelated frames are
// observed; a D2H Error/Status failure is reported as an error.
//
// `sectors` selects the number of 512-byte PIO blocks (1 for IDENTIFY,
// 2 for READ count=2 (`R`), 4 for READ count=4 (`Q`)). Each block needs
// its own valid PIO Setup and one Data FIS; completion is latched only after
// the last block.
//
// The caller supplies a `start` pulse when it begins waiting for the
// response and a `stop` pulse when it abandons the exchange. `start`
// accepts a coincident RX dword or error, so a response arriving in the
// arming cycle is not lost (including an error on a pre-start partial
// frame). `clear` clears the captured result state while retaining
// frame-boundary tracking; assert it between frames, not with a pending
// `data_we`.
//
// After the expected data is complete the parser keeps tracking frame
// starts for `frame_d0`, but suppresses further frame counting. This lets
// optional trailing D2H be observed without changing the completed frame
// count. `data_we` is a one-cycle write strobe; `data_addr` is the dword
// index inside the transfer and `data` is the payload dword.

module sata_pio_rx #(
    parameter [15:0] PIO_BYTES = 16'd512
) (
    input  wire        clk,
    input  wire        rst_n,

    input  wire        clear,
    input  wire        start,
    input  wire        stop,
    input  wire [7:0]  sectors,

    input  wire        rx_valid,
    input  wire [31:0] rx_data,
    input  wire        rx_last,
    input  wire        rx_err,

    output reg         pio_seen,
    output reg         pio_ok,
    output reg  [31:0] frame_d0,
    output reg         data_we,
    output reg  [15:0] data_addr,
    output reg  [31:0] data,
    output reg  [15:0] data_count,
    output reg  [7:0]  frame_count,
    output reg         rx_error,

    // PIO Setup echo fields. `setup_valid` is a one-cycle pulse at the last
    // dword of every structurally complete five-dword Setup; the caller
    // latches only the first Setup of a command.
    output reg  [47:0] setup_lba,
    output reg  [15:0] setup_count,
    output reg  [7:0]  setup_status,
    output reg  [7:0]  setup_error,
    output reg  [15:0] setup_dw3_count,
    output reg         setup_valid
);

    localparam [7:0] PIO_SETUP = 8'h5f,
                     DATA_FIS  = 8'h46;

    localparam [15:0] DATA_DWORDS = {2'b00, PIO_BYTES[15:2]};

    wire [7:0] expected_blocks = (sectors == 8'd0) ? 8'd1 : sectors;
    wire data_write_w = active && pio_ok && frame_is_data && !completed
                        && (block_data_count < DATA_DWORDS)
                        && (data_count < (DATA_DWORDS * expected_blocks));
    // SATA 3.2 11.8: a device-to-host PIO Setup starts with BSY=0 and
    // DRQ=1. The D bit is checked separately; Error must be clear.
    wire pio_initial_ok = pio_d && (setup_error == 8'h00)
                          && ((setup_status & 8'h89) == 8'h08);

    reg        active;
    reg        completed;
    reg        in_frame;
    reg        ignore_frame;
    reg        frame_is_data;
    reg [7:0]  frame_type;
    reg [7:0]  frame_beats;
    reg [7:0]  pio_e_status;
    reg        pio_d;
    reg [15:0] block_data_count;
    reg [7:0]  blocks_done;
    reg        block_complete;
    reg        block_setup_seen;
    reg [47:0] first_setup_lba_q;
    reg        first_setup_latched_q;

    // Compatibility policy: later PIO Setup LBA may stay at the first accepted
    // LBA (register snapshot behavior) or progress by one per completed block;
    // all other jumps are protocol errors.
    wire [47:0] first_lba_plus_block_w =
        first_setup_lba_q + {40'd0, blocks_done};
    wire setup_lba_ok_w = !first_setup_latched_q
                          || (setup_lba == first_setup_lba_q)
                          || (setup_lba == first_lba_plus_block_w);
    wire pio_setup_fields_ok_w =
        pio_initial_ok && (rx_data[15:0] == PIO_BYTES)
        && ((pio_e_status & 8'h09) == 8'h00)
        && (((blocks_done + 1'b1) < expected_blocks)
            ? pio_e_status[7] : !pio_e_status[7]);

    function [7:0] sat_inc8(input [7:0] v);
        sat_inc8 = (v == 8'hff) ? v : v + 1'b1;
    endfunction

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            active           <= 1'b0;
            completed        <= 1'b0;
            in_frame         <= 1'b0;
            ignore_frame     <= 1'b0;
            frame_is_data    <= 1'b0;
            frame_type       <= 8'd0;
            frame_beats      <= 8'd0;
            pio_seen         <= 1'b0;
            pio_ok           <= 1'b0;
            pio_e_status     <= 8'd0;
            pio_d            <= 1'b0;
            frame_d0         <= 32'd0;
            data_we          <= 1'b0;
            data_addr        <= 16'd0;
            data             <= 32'd0;
            data_count       <= 16'd0;
            frame_count      <= 8'd0;
            rx_error         <= 1'b0;
            block_data_count <= 16'd0;
            blocks_done      <= 8'd0;
            block_complete   <= 1'b0;
            block_setup_seen <= 1'b0;
            first_setup_lba_q <= 48'd0;
            first_setup_latched_q <= 1'b0;
            setup_lba        <= 48'd0;
            setup_count      <= 16'd0;
            setup_status     <= 8'd0;
            setup_error      <= 8'd0;
            setup_dw3_count  <= 16'd0;
            setup_valid      <= 1'b0;
        end else begin
            data_we     <= 1'b0;
            setup_valid <= 1'b0;

            if (clear) begin
                completed        <= 1'b0;
                pio_seen         <= 1'b0;
                pio_ok           <= 1'b0;
                pio_e_status     <= 8'd0;
                pio_d            <= 1'b0;
                frame_d0         <= 32'd0;
                data_count       <= 16'd0;
                frame_count      <= 8'd0;
                rx_error         <= 1'b0;
                block_data_count <= 16'd0;
                blocks_done      <= 8'd0;
                block_complete   <= 1'b0;
                block_setup_seen <= 1'b0;
                first_setup_lba_q <= 48'd0;
                first_setup_latched_q <= 1'b0;
                setup_lba        <= 48'd0;
                setup_count      <= 16'd0;
                setup_status     <= 8'd0;
                setup_error      <= 8'd0;
                setup_dw3_count  <= 16'd0;
            end else if (start) begin
                active           <= 1'b1;
                completed        <= 1'b0;
                pio_seen         <= 1'b0;
                pio_ok           <= 1'b0;
                pio_e_status     <= 8'd0;
                pio_d            <= 1'b0;
                frame_d0         <= 32'd0;
                data_count       <= 16'd0;
                frame_count      <= 8'd0;
                rx_error         <= 1'b0;
                frame_type       <= 8'd0;
                frame_beats      <= 8'd0;
                frame_is_data    <= 1'b0;
                block_data_count <= 16'd0;
                blocks_done      <= 8'd0;
                block_complete   <= 1'b0;
                block_setup_seen <= 1'b0;
                first_setup_lba_q <= 48'd0;
                first_setup_latched_q <= 1'b0;
                setup_lba        <= 48'd0;
                setup_count      <= 16'd0;
                setup_status     <= 8'd0;
                setup_error      <= 8'd0;
                setup_dw3_count  <= 16'd0;

                if (rx_err) begin
                    in_frame     <= 1'b0;
                    ignore_frame <= 1'b0;
                    rx_error     <= 1'b1;
                end else if (rx_valid) begin
                    if (in_frame) begin
                        // Drop the remainder of a frame that was already in
                        // progress before capture started.
                        ignore_frame <= !rx_last;
                        in_frame     <= 1'b0;
                        frame_is_data <= 1'b0;
                    end else begin
                        frame_type  <= rx_data[7:0];
                        frame_beats <= 8'd1;
                        frame_d0    <= rx_data;
                        if (rx_data[7:0] == PIO_SETUP) begin
                            pio_d        <= rx_data[13];
                            setup_status <= rx_data[23:16];
                            setup_error  <= rx_data[31:24];
                            setup_dw3_count <= 16'd0;
                            block_setup_seen <= 1'b1;
                            data_count   <= 16'd0;
                        end
                        if (rx_data[7:0] == 8'h34) begin
                            if ((rx_data[31:24] != 8'h00) || rx_data[16]) begin
                                rx_error <= 1'b1;
                                active   <= 1'b0;
                            end
                        end
                        if (active && block_setup_seen
                            && (rx_data[7:0] == DATA_FIS) && rx_last) begin
                            rx_error <= 1'b1;
                            active   <= 1'b0;
                        end
                        if (!rx_last) begin
                            in_frame      <= 1'b1;
                            frame_is_data <= (rx_data[7:0] == DATA_FIS);
                        end
                    end
                end else if (in_frame) begin
                    ignore_frame <= 1'b1;
                    in_frame     <= 1'b0;
                    frame_is_data <= 1'b0;
                end else begin
                    ignore_frame <= 1'b0;
                end
            end else if (stop) begin
                active        <= 1'b0;
                in_frame      <= 1'b0;
                ignore_frame  <= 1'b0;
                frame_is_data <= 1'b0;
            end else if (rx_err) begin
                if (active && !ignore_frame)
                    rx_error <= 1'b1;
                in_frame      <= 1'b0;
                ignore_frame  <= 1'b0;
                frame_is_data <= 1'b0;
            end else if (rx_valid) begin
                if (ignore_frame) begin
                    if (rx_last) begin
                        ignore_frame  <= 1'b0;
                        in_frame      <= 1'b0;
                        frame_is_data <= 1'b0;
                    end
                end else if (!in_frame) begin
                    frame_type  <= rx_data[7:0];
                    frame_beats <= 8'd1;
                    frame_d0    <= rx_data;
                    if (active && block_complete
                        && (rx_data[7:0] == DATA_FIS)) begin
                        rx_error <= 1'b1;
                        active   <= 1'b0;
                    end else if (completed && (rx_data[7:0] == PIO_SETUP)) begin
                        // A late Setup cannot re-open a completed transfer.
                        // Keep observing dwords for frame_d0 only.
                        if (!rx_last)
                            ignore_frame <= 1'b1;
                        in_frame      <= 1'b0;
                        frame_is_data <= 1'b0;
                    end else begin
                        if (active && (rx_data[7:0] == 8'h34)) begin
                            if ((rx_data[31:24] != 8'h00) || rx_data[16]) begin
                                rx_error <= 1'b1;
                                active   <= 1'b0;
                            end
                        end
                        if (active && (rx_data[7:0] == PIO_SETUP)) begin
                            if ((expected_blocks > 8'd1)
                                && !block_complete
                                && (block_setup_seen
                                    || (data_count != (blocks_done * DATA_DWORDS)))) begin
                                // A multi-sector block must finish its Data
                                // FIS before the next Setup.  Abort instead
                                // of letting a short block be hidden.
                                rx_error <= 1'b1;
                                active   <= 1'b0;
                            end else begin
                                pio_seen     <= 1'b0;
                                pio_ok       <= 1'b0;
                                pio_e_status <= 8'd0;
                                pio_d        <= rx_data[13];
                                setup_status <= rx_data[23:16];
                                setup_error  <= rx_data[31:24];
                                setup_dw3_count <= 16'd0;
                                block_data_count <= 16'd0;
                                block_complete   <= 1'b0;
                                block_setup_seen <= 1'b1;
                                data_count  <= blocks_done * DATA_DWORDS;
                            end
                        end
                        if (active && block_setup_seen
                            && (rx_data[7:0] == DATA_FIS) && rx_last) begin
                            rx_error <= 1'b1;
                            active   <= 1'b0;
                        end
                        if (rx_last) begin
                            if (active && !completed)
                                frame_count <= sat_inc8(frame_count);
                            in_frame      <= 1'b0;
                            frame_is_data <= 1'b0;
                        end else begin
                            in_frame      <= 1'b1;
                            frame_is_data <= (rx_data[7:0] == DATA_FIS);
                        end
                    end
                end else begin
                    if (frame_beats != 8'hff)
                        frame_beats <= frame_beats + 1'b1;

                    // PIO Setup layout: DW1 = LBA[23:0]/device,
                    // DW2 = LBA[47:24]/reserved, DW3 = sector count +
                    // E_Status, DW4 = 16-bit transfer byte count.
                    if (active && (frame_type == PIO_SETUP)
                        && (frame_beats == 8'd1))
                        setup_lba[23:0] <= rx_data[23:0];
                    if (active && (frame_type == PIO_SETUP)
                        && (frame_beats == 8'd2))
                        setup_lba[47:24] <= rx_data[23:0];
                    if (active && (frame_type == PIO_SETUP)
                        && (frame_beats == 8'd3)) begin
                        pio_e_status    <= rx_data[31:24];
                        setup_dw3_count <= rx_data[15:0];
                    end
                    if (active && (frame_type == PIO_SETUP)
                        && (frame_beats == 8'd4) && rx_last) begin
                        setup_count <= rx_data[15:0];
                        if (!first_setup_latched_q) begin
                            if (pio_setup_fields_ok_w) begin
                                first_setup_lba_q <= setup_lba;
                                first_setup_latched_q <= 1'b1;
                            end
                        end else if (!setup_lba_ok_w) begin
                            rx_error <= 1'b1;
                            active   <= 1'b0;
                        end
                        setup_valid <= setup_lba_ok_w;
                    end

                    if (active && frame_is_data
                        && (block_complete
                            || (block_data_count == DATA_DWORDS))) begin
                        rx_error <= 1'b1;
                        active   <= 1'b0;
                    end else if (data_write_w) begin
                        data_we          <= 1'b1;
                        data_addr        <= data_count;
                        data             <= rx_data;
                        data_count       <= data_count + 1'b1;
                        block_data_count <= block_data_count + 1'b1;
                    end

                    if (rx_last) begin
                        if (active && !completed)
                            frame_count <= sat_inc8(frame_count);
                        if (active && (frame_type == PIO_SETUP)
                            && (frame_beats == 8'd4)) begin
                            pio_seen <= 1'b1;
                            // SATA E_Status: DRQ=0/ERR=0 on every block;
                            // BSY=1 when more blocks remain and BSY=0 on
                            // the final block.
                            if (setup_lba_ok_w && pio_setup_fields_ok_w)
                                pio_ok <= 1'b1;
                        end
                        if (data_write_w
                            && (block_data_count == (DATA_DWORDS - 16'd1))) begin
                            blocks_done    <= blocks_done + 1'b1;
                            block_complete <= 1'b1;
                            if ((blocks_done + 1'b1) >= expected_blocks)
                                completed <= 1'b1;
                        end else if (active && block_setup_seen
                                     && frame_is_data
                                     && (block_data_count != (DATA_DWORDS - 16'd1))) begin
                            // SATA 3.2 10.6.10: one PIO Setup is followed by
                            // exactly one Data FIS. A short Data FIS cannot be
                            // continued by another Data FIS without a new Setup.
                            rx_error <= 1'b1;
                            active   <= 1'b0;
                        end
                        in_frame      <= 1'b0;
                        frame_is_data <= 1'b0;
                    end
                end
            end
        end
    end

endmodule
