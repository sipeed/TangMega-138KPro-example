// SATA rate monitor: measures a rate-dependent clock against a stable
// reference clock and classifies it into 6G / 3G / 1.5G tiers.
//
// The tiers differ by powers of two, so classification uses MSB position
// only (no full-width comparators):
//   delta[HI_BIT]  -> 6G
//   delta[MID_BIT] -> 3G
//   delta[LO_BIT]  -> 1.5G
//   otherwise      -> unknown
//
// Clock crossing: the tx-domain counter is Gray-coded, synchronized with
// 2FF into the ref domain, then converted back to binary. A measurement
// window of 2^WINDOW_BITS ref cycles separates consecutive samples.
//
// Default tuning (125 MHz ref, 2^14 window = 131.072 us):
//   6G  (75 MHz tx)    -> delta ~9830 -> bit 13
//   3G  (37.5 MHz tx)  -> delta ~4915 -> bit 12
//   1.5G (18.75 MHz tx)-> delta ~2458 -> bit 11

module sata_rate_mon #(
    parameter integer WINDOW_BITS = 14,
    parameter integer HI_BIT      = 13,
    parameter integer MID_BIT     = 12,
    parameter integer LO_BIT      = 11,
    parameter integer CNT_W       = 16
) (
    input  wire                 tx_clk,
    input  wire                 ref_clk,
    input  wire                 rst_n,
    output reg  [1:0]           tier,
    output reg                  valid,
    output reg                  sample_stb,   // one ref_clk pulse per completed window
    output wire                 alive,
    output reg  [CNT_W-1:0]     delta
);

localparam [WINDOW_BITS-1:0] WINDOW_LAST = {WINDOW_BITS{1'b1}};

reg [CNT_W-1:0] tx_bin;
reg [CNT_W-1:0] tx_gray_r;
reg [CNT_W-1:0] gray_sync0;
reg [CNT_W-1:0] gray_sync1;
reg [CNT_W-1:0] bin_prev;
reg [CNT_W-1:0] bin_now;
reg [WINDOW_BITS-1:0] wcnt;

// A clock is alive only after a completed window with a nonzero tier.
// (valid alone would also assert for a dead clock.)
assign alive = valid & (|tier);

// Free-running counter in the measured clock domain. Gray is registered
// in the source domain so the ref-domain 2FF never samples a LUT transient.
always @(posedge tx_clk or negedge rst_n) begin
    if (!rst_n) begin
        tx_bin    <= {CNT_W{1'b0}};
        tx_gray_r <= {CNT_W{1'b0}};
    end else begin
        tx_bin    <= tx_bin + 1'b1;
        tx_gray_r <= tx_bin ^ (tx_bin >> 1);
    end
end

// Gray -> binary (MSB down).
function [CNT_W-1:0] gray2bin;
    input [CNT_W-1:0] g;
    integer i;
    begin
        gray2bin[CNT_W-1] = g[CNT_W-1];
        for (i = CNT_W-2; i >= 0; i = i - 1)
            gray2bin[i] = gray2bin[i+1] ^ g[i];
    end
endfunction

always @(posedge ref_clk or negedge rst_n) begin
    if (!rst_n) begin
        gray_sync0 <= {CNT_W{1'b0}};
        gray_sync1 <= {CNT_W{1'b0}};
        bin_prev   <= {CNT_W{1'b0}};
        bin_now    <= {CNT_W{1'b0}};
        wcnt       <= {WINDOW_BITS{1'b0}};
        tier       <= 2'd0;
        valid      <= 1'b0;
        sample_stb <= 1'b0;
        delta      <= {CNT_W{1'b0}};
    end else begin
        gray_sync0 <= tx_gray_r;
        gray_sync1 <= gray_sync0;
        bin_now    <= gray2bin(gray_sync1);

        if (wcnt == WINDOW_LAST) begin
            wcnt  <= {WINDOW_BITS{1'b0}};
            delta <= bin_now - bin_prev;
            bin_prev <= bin_now;
            valid <= 1'b1;
            sample_stb <= 1'b1;

            // MSB-only tier classification.
            if (bin_now == bin_prev)
                tier <= 2'd0;
            else if ((bin_now - bin_prev) >> HI_BIT)
                tier <= 2'd3;
            else if ((bin_now - bin_prev) >> MID_BIT)
                tier <= 2'd2;
            else if ((bin_now - bin_prev) >> LO_BIT)
                tier <= 2'd1;
            else
                tier <= 2'd0;
        end else begin
            wcnt <= wcnt + 1'b1;
            sample_stb <= 1'b0;
        end
    end
end

endmodule
