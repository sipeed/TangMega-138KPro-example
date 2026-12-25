// Always-on passive action-FIS observer (C3-C1).
//
// This module tracks the RX dword/frame boundary independently of the
// command capture path so device-initiated Set Device Bits, BIST Activate and
// DMA Activate frames are visible even before the first command. It emits
// one-cycle event pulses and decoded fields only; it does not complete,
// abort, acknowledge, retry or start DMA. Fixed SATA 3.2 lengths:
// A1h Set Device Bits = 2, 58h BIST Activate = 3, 39h DMA Activate = 1.
// Reserved fields are ignored per SATA 3.2 4.2.3.9; fixed lengths are checked.

module sata_fis_action (
    input  wire        clk,
    input  wire        rst_n,

    input  wire        rx_valid,
    input  wire [31:0] rx_data,
    input  wire        rx_last,
    input  wire        rx_err,

    output reg         sdb_valid,
    output reg  [7:0]  sdb_error,
    output reg  [2:0]  sdb_status_hi,
    output reg  [2:0]  sdb_status_lo,
    output reg         sdb_notify,
    output reg         sdb_int,
    output reg  [3:0]  sdb_pmport,
    output reg  [31:0] sdb_sactive,

    output reg         bist_valid,
    output reg         dma_activate_valid,
    output reg  [3:0]  dma_activate_pmport,
    output wire        rx_frame_active
);

    reg        in_frame;
    reg [12:0] beat;
    /* verilator lint_off UNUSEDSIGNAL */
    reg [31:0] d0;
    /* verilator lint_on UNUSEDSIGNAL */
    reg [31:0] d1;

    wire [12:0] beat_next_w = beat + 13'd1;
    wire [31:0] cur_d1_w = (beat_next_w == 13'd2) ? rx_data : d1;
    wire [7:0]  cur_type_w = in_frame ? d0[7:0] : rx_data[7:0];
    wire [12:0] total_dw_w = in_frame ? beat_next_w : 13'd1;
    wire        end_1dw_w = rx_valid && !rx_err && !in_frame && rx_last;
    wire        end_nw_w  = rx_valid && !rx_err && in_frame && rx_last;
    wire        end_now_w = end_1dw_w | end_nw_w;

    assign rx_frame_active = in_frame || (rx_valid && !rx_err);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            in_frame <= 1'b0;
            beat     <= 13'd0;
            d0       <= 32'd0;
            d1       <= 32'd0;
            sdb_valid <= 1'b0;
            sdb_error <= 8'd0;
            sdb_status_hi <= 3'd0;
            sdb_status_lo <= 3'd0;
            sdb_notify <= 1'b0;
            sdb_int <= 1'b0;
            sdb_pmport <= 4'd0;
            sdb_sactive <= 32'd0;
            bist_valid <= 1'b0;
            dma_activate_valid <= 1'b0;
            dma_activate_pmport <= 4'd0;
        end else begin
            sdb_valid <= 1'b0;
            bist_valid <= 1'b0;
            dma_activate_valid <= 1'b0;

            if (rx_err) begin
                in_frame <= 1'b0;
                beat     <= 13'd0;
            end else if (rx_valid) begin
                if (!in_frame) begin
                    beat <= 13'd1;
                    d0   <= rx_data;
                    d1   <= 32'd0;
                    in_frame <= !rx_last;
                end else begin
                    beat <= beat_next_w;
                    case (beat_next_w)
                        13'd2: d1 <= rx_data;
                        default: ;
                    endcase
                    if (rx_last)
                        in_frame <= 1'b0;
                end
            end

            if (end_now_w) begin
                case (cur_type_w)
                    8'hA1: if (total_dw_w == 13'd2) begin
                        sdb_valid      <= 1'b1;
                        sdb_error      <= d0[31:24];
                        sdb_status_hi  <= d0[22:20];
                        sdb_status_lo  <= d0[18:16];
                        sdb_notify     <= d0[15];
                        sdb_int        <= d0[14];
                        sdb_pmport     <= d0[11:8];
                        sdb_sactive    <= cur_d1_w;
                    end
                    8'h58: if (total_dw_w == 13'd3) begin
                        bist_valid <= 1'b1;
                    end
                    8'h39: if (total_dw_w == 13'd1) begin
                        dma_activate_valid   <= 1'b1;
                        dma_activate_pmport  <= (in_frame ? d0[11:8]
                                                         : rx_data[11:8]);
                    end
                    default: ;
                endcase
            end
        end
    end

endmodule
