// Passive first-party DMA FIS/path validator (C3-C2a).
//
// This block observes DMA Setup (41h), DMA Activate (39h) and Data (46h)
// frames on the receive dword stream. It does not program or own a DMA
// controller, does not move data, and does not touch the parked
// sata_host_cmd DMA mode or sata_fis_rx active-DMA completion.
//
// Validation is limited to fields the spec defines:
// - DMA Setup: seven Dwords; DMA Buffer Offset[1:0] = 0; DMA Transfer
//   Count[0] = 0. Reserved fields are not checked (SATA 3.2 4.2.3.9).
// - DMA Activate: one Dword.
// - A read DMA Setup (D=1) opens a data phase; received Data payload bytes
//   are accumulated against DMA Transfer Count. Data outside a read phase,
//   an empty Data FIS, or data after count exhaustion is an error.
// A write DMA Setup (D=0) does not open a receive data phase; host Data is
// transmitted, not received. No pending-FIS hold or host-FSM integration is
// claimed here.

module sata_fis_dma_path (
    input  wire        clk,
    input  wire        rst_n,

    input  wire        clear,
    input  wire        rx_valid,
    input  wire [31:0] rx_data,
    input  wire        rx_last,
    input  wire        rx_err,

    output reg         dmasup_seen,
    output reg         dmasup_field_error,
    output reg         dmasup_direction,
    output reg         dmasup_auto,
    output reg         dmasup_int,
    output reg  [7:0]  dmasup_flags,
    output reg  [3:0]  dmasup_pmport,
    output reg  [31:0] dmasup_offset,
    output reg  [31:0] dmasup_count,

    output reg         dma_act_seen,
    output reg         dma_act_error,
    output reg  [3:0]  dma_act_pmport,
    output reg         dma_act_expected,
    output reg         dma_act_matched,
    output reg         dma_act_unexpected,

    output reg         data_seen,
    output reg  [15:0] data_dwords,
    output reg         data_error,

    output reg         dma_data_phase,
    output reg         dma_complete,
    output reg  [31:0] dma_bytes,
    output reg  [31:0] dma_remaining,
    output reg         path_error
);

    reg        in_frame;
    reg [12:0] beat;
    reg [15:0] d0;
    reg [31:0] d4;
    reg [31:0] d5;

    wire [12:0] beat_next_w = beat + 13'd1;
    wire [15:0] cur_d0_w = in_frame ? d0 : rx_data[15:0];
    wire [7:0]  cur_type_w = cur_d0_w[7:0];
    wire [12:0] total_dw_w = in_frame ? beat_next_w : 13'd1;

    wire [31:0] cur_d4_w = in_frame ? ((beat_next_w == 13'd5) ? rx_data : d4) : 32'd0;
    wire [31:0] cur_d5_w = in_frame ? ((beat_next_w == 13'd6) ? rx_data : d5) : 32'd0;

    wire        end_1dw_w = rx_valid && !rx_err && !in_frame && rx_last;
    wire        end_nw_w  = rx_valid && !rx_err && in_frame && rx_last;
    wire        end_now_w = end_1dw_w | end_nw_w;

    wire [15:0] payload_dw_w = (total_dw_w > 13'd1)
                               ? ({3'd0, total_dw_w} - 16'd1) : 16'd0;
    wire [31:0] payload_bytes_w = {14'd0, payload_dw_w} << 2;
    wire [31:0] remaining_after_w = dma_remaining - payload_bytes_w;
    wire        final_exact_w = (payload_bytes_w == dma_remaining);
    // A final Data FIS may carry one padded Word when the byte count is even
    // but not Dword-aligned (SATA 3.2 10.5.12.3).
    wire        final_padded_w = (payload_bytes_w == (dma_remaining + 32'd2));
    wire        overrun_w = (payload_bytes_w > dma_remaining)
                            && !final_padded_w;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            in_frame <= 1'b0;
            beat     <= 13'd0;
            d0 <= 16'd0;
            d4 <= 32'd0;
            d5 <= 32'd0;
            dmasup_seen <= 1'b0;
            dmasup_field_error <= 1'b0;
            dmasup_direction <= 1'b0;
            dmasup_auto <= 1'b0;
            dmasup_int <= 1'b0;
            dmasup_flags <= 8'd0;
            dmasup_pmport <= 4'd0;
            dmasup_offset <= 32'd0;
            dmasup_count <= 32'd0;
            dma_act_seen <= 1'b0;
            dma_act_error <= 1'b0;
            dma_act_pmport <= 4'd0;
            dma_act_expected <= 1'b0;
            dma_act_matched <= 1'b0;
            dma_act_unexpected <= 1'b0;
            data_seen <= 1'b0;
            data_dwords <= 16'd0;
            data_error <= 1'b0;
            dma_data_phase <= 1'b0;
            dma_complete <= 1'b0;
            dma_bytes <= 32'd0;
            dma_remaining <= 32'd0;
            path_error <= 1'b0;
        end else begin
            if (clear) begin
                dmasup_seen <= 1'b0;
                dmasup_field_error <= 1'b0;
                dmasup_direction <= 1'b0;
                dmasup_auto <= 1'b0;
                dmasup_int <= 1'b0;
                dmasup_flags <= 8'd0;
                dmasup_pmport <= 4'd0;
                dmasup_offset <= 32'd0;
                dmasup_count <= 32'd0;
                dma_act_seen <= 1'b0;
                dma_act_error <= 1'b0;
                dma_act_pmport <= 4'd0;
                dma_act_expected <= 1'b0;
                dma_act_matched <= 1'b0;
                dma_act_unexpected <= 1'b0;
                data_seen <= 1'b0;
                data_dwords <= 16'd0;
                data_error <= 1'b0;
                dma_data_phase <= 1'b0;
                dma_complete <= 1'b0;
                dma_bytes <= 32'd0;
                dma_remaining <= 32'd0;
                path_error <= 1'b0;
            end else if (rx_err) begin
                in_frame <= 1'b0;
                beat     <= 13'd0;
                path_error <= 1'b1;
            end else if (rx_valid) begin
                if (!in_frame) begin
                    beat <= 13'd1;
                    d0 <= rx_data[15:0];
                    d4 <= 32'd0;
                    d5 <= 32'd0;
                    in_frame <= !rx_last;
                end else begin
                    beat <= beat_next_w;
                    case (beat_next_w)
                        13'd5: d4 <= rx_data;
                        13'd6: d5 <= rx_data;
                        default: ;
                    endcase
                    if (rx_last)
                        in_frame <= 1'b0;
                end
            end

            if (end_now_w) begin
                case (cur_type_w)
                    8'h41: begin
                        if (total_dw_w != 13'd7) begin
                            dmasup_field_error <= 1'b1;
                            path_error <= 1'b1;
                        end else if (cur_d4_w[1:0] != 2'b00
                                     || cur_d5_w[0] != 1'b0) begin
                            dmasup_field_error <= 1'b1;
                            path_error <= 1'b1;
                        end else begin
                            dmasup_seen <= 1'b1;
                            dmasup_direction <= cur_d0_w[13];
                            dmasup_auto <= cur_d0_w[15];
                            dmasup_int <= cur_d0_w[14];
                            dmasup_flags <= cur_d0_w[15:8];
                            dmasup_pmport <= cur_d0_w[11:8];
                            dmasup_offset <= cur_d4_w;
                            dmasup_count <= cur_d5_w;
                            dma_bytes <= 32'd0;
                            dma_remaining <= cur_d5_w;
                            dma_complete <= 1'b0;
                            dma_act_matched <= 1'b0;
                            dma_act_unexpected <= 1'b0;
                            dma_act_expected <= !cur_d0_w[13] && !cur_d0_w[15];
                            if (cur_d0_w[13]) begin
                                dma_data_phase <= 1'b1;
                                if (cur_d5_w == 32'd0)
                                    dma_complete <= 1'b1;
                            end else begin
                                dma_data_phase <= 1'b0;
                            end
                        end
                    end

                    8'h39: begin
                        if (total_dw_w != 13'd1) begin
                            dma_act_error <= 1'b1;
                            path_error <= 1'b1;
                        end else begin
                            dma_act_seen <= 1'b1;
                            dma_act_pmport <= cur_d0_w[11:8];
                            if (dma_act_expected) begin
                                dma_act_expected <= 1'b0;
                                dma_act_matched <= 1'b1;
                            end else begin
                                dma_act_unexpected <= 1'b1;
                                path_error <= 1'b1;
                            end
                        end
                    end

                    8'h46: begin
                        data_seen <= 1'b1;
                        data_dwords <= payload_dw_w;
                        if (total_dw_w == 13'd1) begin
                            data_error <= 1'b1;
                            path_error <= 1'b1;
                        end else if (!dma_data_phase || dma_complete) begin
                            data_error <= 1'b1;
                            path_error <= 1'b1;
                        end else if (overrun_w) begin
                            data_error <= 1'b1;
                            path_error <= 1'b1;
                            dma_data_phase <= 1'b0;
                        end else if (final_exact_w || final_padded_w) begin
                            dma_bytes <= dmasup_count;
                            dma_remaining <= 32'd0;
                            dma_data_phase <= 1'b0;
                            dma_complete <= 1'b1;
                        end else begin
                            dma_bytes <= dma_bytes + payload_bytes_w;
                            dma_remaining <= remaining_after_w;
                        end
                    end

                    default: ;
                endcase
            end
        end
    end

endmodule
