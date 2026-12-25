// sata_rx_mon: receive-side visibility for the 8B10B data phase.
//
// The Customized PHY presents decoded characters when 8B10B is enabled:
// per character i (0..7), bits [8*i +: 8] are the decoded byte,
// bit 10*i+8 is the K flag, bit 10*i+9 is the disparity error, and
// rx_data[80+i] is the decoder error.
//
// This module counts what the link layer will need:
//   cnt_k     words containing at least one K28.5 (ALIGN/primitive marker)
//   cnt_d10   words containing at least one D10.2
//   cnt_align words containing a K28.5 + D10.2 + D10.2 + D10.2 run
//             NOTE: that is NOT the SATA ALIGN primitive (which ends in
//             D27.3). This counter is a legacy K-pattern probe; do not use
//             it as ALIGN evidence (the Stage-5 link has its own detector).
//   cnt_err   words with any decoder or disparity error
//   slot      character position of the most recent K28.5
//
// Counters are saturating and Gray-coded so the console clock domain can
// sample them with plain 2FF synchronizers.
module sata_rx_mon (
    input  wire        clk,          // rx_pcs_clk
    input  wire        por_n,
    input  wire [87:0] rx_data,
    input  wire        rx_valid,
    output wire [7:0]  cnt_k_gray,
    output wire [7:0]  cnt_d10_gray,
    output wire [7:0]  cnt_align_gray,
    output wire [7:0]  cnt_err_gray,
    output wire [2:0]  slot_gray
);

    // Reset synchronised into the RX clock domain.
    reg [1:0] rst_sync;
    always @(posedge clk or negedge por_n) begin
        if (!por_n)
            rst_sync <= 2'b00;
        else
            rst_sync <= {rst_sync[0], 1'b1};
    end
    wire rst_n = rst_sync[1];

    reg [7:0] is_k, is_d10, is_k28_5;
    reg [7:0] dec_err;
    reg [4:0] align_hit;
    integer i;

    always @(*) begin
        for (i = 0; i < 8; i = i + 1) begin
            is_k[i]    = rx_data[10*i + 8];
            is_d10[i]  = ~rx_data[10*i + 8] & (rx_data[10*i +: 8] == 8'h4A);
            is_k28_5[i] = rx_data[10*i + 8] & (rx_data[10*i +: 8] == 8'hBC);
            dec_err[i]  = rx_data[80 + i];
        end
        for (i = 0; i < 5; i = i + 1)
            align_hit[i] = is_k28_5[i] & is_d10[i+1] & is_d10[i+2] & is_d10[i+3];
    end

    wire any_k     = |is_k28_5;
    wire any_d10   = |is_d10;
    wire any_align = |align_hit;
    wire any_err   = |dec_err;

    function [7:0] inc_sat(input [7:0] v, input en);
        inc_sat = (en && (v != 8'hff)) ? v + 8'd1 : v;
    endfunction

    reg [7:0] bin_k, bin_d10, bin_align, bin_err;
    reg [2:0] slot;
    reg [2:0] hit_slot;
    // Compute the saturating next value as a single D input instead of
    // feeding the max comparator into all eight counter enables at the monitor clock.
    wire [7:0] align_next = (rx_valid && any_align && (bin_align != 8'hff))
                            ? bin_align + 8'd1 : bin_align;

    integer j;
    always @(*) begin
        hit_slot = 3'd0;
        for (j = 0; j < 8; j = j + 1)
            if (is_k28_5[j])
                hit_slot = j[2:0];
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            bin_k     <= 8'd0;
            bin_d10   <= 8'd0;
            bin_align <= 8'd0;
            bin_err   <= 8'd0;
            slot      <= 3'd0;
        end else begin
            bin_align <= align_next;
            if (rx_valid) begin
                bin_k     <= inc_sat(bin_k,   any_k);
                bin_d10   <= inc_sat(bin_d10, any_d10);
                bin_err   <= inc_sat(bin_err, any_err);
                if (any_k)
                    slot <= hit_slot;
            end
        end
    end

    assign cnt_k_gray     = bin_k     ^ (bin_k     >> 1);
    assign cnt_d10_gray   = bin_d10   ^ (bin_d10   >> 1);
    assign cnt_align_gray = bin_align ^ (bin_align >> 1);
    assign cnt_err_gray   = bin_err   ^ (bin_err   >> 1);
    assign slot_gray      = slot      ^ (slot      >> 1);

endmodule
