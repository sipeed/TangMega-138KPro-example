// sata_sd_mon: raw squelch (signal detect) activity for the RX pair.
//
// The OOB receiver classifies OOB from the PHY signal_detect level, so a
// stuck or mis-polarised squelch silently poisons the whole handshake. This
// monitor runs in the OOB clock domain (the same one that samples SD) and
// counts both edges; the console can then tell "no signal at all" from
// "signal but wrong polarity/pattern".
//
// The edge counters are saturating and Gray-coded for a plain 2FF transfer
// into the console clock domain. `high_frac` is binary (not Gray) and may
// tear at a window boundary; it is a debug fraction, read twice if needed.
// `high_frac` is the SD-high fraction in the last
// 2**WINDOW_SHIFT cycles (default 2**17 = 1.05 ms at 125 MHz), 0..255:
// a point sample of the raw level aliases a 1.5G OOB train (~2.3 MHz), so
// the console must read the windowed fraction instead.
module sata_sd_mon #(
    parameter integer WINDOW_SHIFT = 17   // 8..17; 17 = 1.05 ms at 125 MHz
)(
    input  wire       clk,          // oob_clk
    input  wire       por_n,
    input  wire       signal_detect,
    output wire       level,        // synchronised SD level
    output wire [7:0] rise_gray,
    output wire [7:0] fall_gray,
    output reg  [7:0] high_frac,    // SD-high fraction, last window (0..255)
    output reg  [15:0] last_high,   // width of the last high (burst)
    output reg  [15:0] last_low     // width of the last low (gap)
);

    initial begin
        if (WINDOW_SHIFT < 8 || WINDOW_SHIFT > 17)
            $error("WINDOW_SHIFT must be 8..17");
    end

    reg [1:0] sd_sync;
    always @(posedge clk or negedge por_n) begin
        if (!por_n)
            sd_sync <= 2'b00;
        else
            sd_sync <= {sd_sync[0], signal_detect};
    end

    wire sd  = sd_sync[1];
    reg  sd_d;

    always @(posedge clk or negedge por_n) begin
        if (!por_n)
            sd_d <= 1'b0;
        else
            sd_d <= sd;
    end

    wire rise = sd & ~sd_d;
    wire fall = ~sd & sd_d;

    function [7:0] inc_sat(input [7:0] v, input en);
        inc_sat = (en && (v != 8'hff)) ? v + 8'd1 : v;
    endfunction

    reg [7:0] bin_rise, bin_fall;
    reg [15:0] hi_cnt, lo_cnt;
    reg [17:0] win_cnt;      // 0 .. 2**WINDOW_SHIFT-1
    reg [17:0] win_high;     // SD-high cycles in the current window
    localparam integer FRAC_SHIFT = WINDOW_SHIFT - 8;
    localparam [17:0] WIN_MAX = (18'd1 << WINDOW_SHIFT) - 18'd1;
    wire [17:0] win_sum = win_high + (sd ? 18'd1 : 18'd0);
    wire [8:0]  frac9   = win_sum >> FRAC_SHIFT;

    always @(posedge clk or negedge por_n) begin
        if (!por_n) begin
            bin_rise  <= 8'd0;
            bin_fall  <= 8'd0;
            hi_cnt    <= 16'd0;
            lo_cnt    <= 16'd0;
            last_high <= 16'd0;
            last_low  <= 16'd0;
            win_cnt   <= 18'd0;
            win_high  <= 18'd0;
            high_frac <= 8'd0;
        end else begin
            bin_rise <= inc_sat(bin_rise, rise);
            bin_fall <= inc_sat(bin_fall, fall);

            if (sd) begin
                hi_cnt <= (hi_cnt == 16'hffff) ? hi_cnt : hi_cnt + 16'd1;
                lo_cnt <= 16'd0;
            end else begin
                lo_cnt <= (lo_cnt == 16'hffff) ? lo_cnt : lo_cnt + 16'd1;
                hi_cnt <= 16'd0;
            end

            if (rise)
                last_low  <= lo_cnt;
            if (fall)
                last_high <= hi_cnt;

            // Windowed SD-high fraction. The current cycle is included in
            // the window that is closing; the next window starts at zero.
            if (win_cnt == WIN_MAX) begin
                win_cnt   <= 18'd0;
                win_high  <= 18'd0;
                high_frac <= (frac9 > 9'd255) ? 8'hff : frac9[7:0];
            end else begin
                win_cnt  <= win_cnt + 18'd1;
                win_high <= win_high + (sd ? 18'd1 : 18'd0);
            end
        end
    end

    assign level     = sd;
    assign rise_gray = bin_rise ^ (bin_rise >> 1);
    assign fall_gray = bin_fall ^ (bin_fall >> 1);

endmodule
