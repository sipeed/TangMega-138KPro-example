// SATA receive OOB envelope detector.
//
// Samples the PHY signal_detect (Q1 LNx ASTAT[5]) with a free-running clock.
// The module defaults below are for 150 MHz (6.667 ns/cycle); the 138K SATA
// hardware instantiates it at 125 MHz with the actual cycle parameters.  It
// does NOT use the RX CDR/PCS clock and does not require 8B10B alignment.
//
// Polarity: ASTAT[5] = 1 means "signal present", 0 means RX electrical idle.
//           signal_detect high is treated as an OOB burst, low as the gap.
//           SD_INVERT is provided for boards whose squelch output is inverted.
//
// Filtering: 2FF synchronizer plus a 3-sample all-equal filter (~20 ns at
// 150 MHz).  The filter rejects single-sample glitches while keeping the
// measured gap/burst widths nearly unchanged (both edges get the same delay).
//
// Cycle thresholds at 150 MHz (6.667 ns/cycle, measured on the filtered
// signal):
//   COMWAKE burst/gap  nominal 106.7 ns = 16.0 cycles
//     gap window 12..24 cycles = 80..160 ns
//       must include 101.3..112 ns (15.2..16.8 cycles)
//       must reject <35 ns (<5.25 cycles) and >=175 ns (>=26.25 cycles)
//   COMINIT/COMRESET gap nominal 320 ns = 48.0 cycles
//     gap window 34..68 cycles = 227..453 ns
//       must include 304..336 ns (45.6..50.4 cycles)
//       must reject <175 ns (<26.25 cycles) and >=525 ns (>=78.75 cycles)
//   Burst width: any non-zero high up to 24 cycles (160 ns).  SATA does not
//     require checking burst duration; the upper bound only rejects a DC-high
//     line / normal data.  The lower bound is 2 filtered cycles to reject a
//     single-sample glitch.
// The two gap windows are disjoint so a gap belongs to exactly one class.
//
// Detection is a gated sticky level: MIN_VALID_GAPS (3) consecutive gaps of the
// same class, each preceded by a plausible burst, latch the corresponding
// output.  An invalid gap, a >175 ns COMWAKE idle, a >525 ns COMINIT idle, a
// >160 ns high, `clear`, or `inhibit` drops the latch.  `inhibit` also clears
// the measurement counters, so releasing it never re-asserts a stale event.

module sata_oob_rx #(
    parameter integer BURST_MIN_CYCLES    = 2,
    parameter integer BURST_MAX_CYCLES    = 24,
    parameter integer WAKE_GAP_MIN_CYCLES = 12,
    parameter integer WAKE_GAP_MAX_CYCLES = 24,
    parameter integer INIT_GAP_MIN_CYCLES = 34,
    parameter integer INIT_GAP_MAX_CYCLES = 68,
    parameter integer WAKE_OFF_CYCLES     = 27,
    parameter integer INIT_OFF_CYCLES     = 79,
    parameter integer MIN_VALID_GAPS      = 3,
    parameter         SD_INVERT           = 1'b0
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        signal_detect,
    input  wire        inhibit,
    input  wire        clear,
    input  wire        wake_arm,      // host COMWAKE request pulse
    output wire        cominit_detect,
    output wire        comwake_detect,
    output reg         active,
    output reg  [15:0] gap_cycles,
    output reg  [3:0]  burst_count,
    output reg  [1:0]  gap_class,
    // Last completed gap, for the debug console (updated at every gap end).
    output reg  [15:0] last_gap,
    output reg  [3:0]  last_burst,
    output reg  [1:0]  last_class,
    output wire [15:0] last_hi_dbg,
    // Post-request capture: cleared by wake_arm, preserved across clear.
    output reg  [3:0]  wake_gap_count,
    output reg  [3:0]  wake_det_edges,
    output reg         wake_level_at_arm,
    // Sticky raw-SD diagnostic capture; preserved across wake_arm/clear so a
    // response in any retry is retained for the console.
    output reg  [3:0]  wake_sd_rise_any,
    output reg  [3:0]  wake_sd_fall_any,
    output reg         wake_arm_seen,
    output reg  [3:0]  wake_gap_any
);

localparam [15:0] BURST_MIN    = BURST_MIN_CYCLES[15:0];
localparam [15:0] BURST_MAX    = BURST_MAX_CYCLES[15:0];
localparam [15:0] WAKE_GAP_MIN = WAKE_GAP_MIN_CYCLES[15:0];
localparam [15:0] WAKE_GAP_MAX = WAKE_GAP_MAX_CYCLES[15:0];
localparam [15:0] INIT_GAP_MIN = INIT_GAP_MIN_CYCLES[15:0];
localparam [15:0] INIT_GAP_MAX = INIT_GAP_MAX_CYCLES[15:0];
localparam [15:0] WAKE_OFF     = WAKE_OFF_CYCLES[15:0];
localparam [15:0] INIT_OFF     = INIT_OFF_CYCLES[15:0];

localparam [3:0]  COUNT_LAST   = MIN_VALID_GAPS[3:0] - 4'd1;

localparam [1:0]  CLASS_NONE   = 2'd0;
localparam [1:0]  CLASS_WAKE   = 2'd1;
localparam [1:0]  CLASS_INIT   = 2'd2;

wire sd_in = signal_detect ^ SD_INVERT;

reg        sd_meta;
reg        sd_sync;
reg        sd_sync_d;
reg  [1:0] filt_hist;
reg        sd_filt;
reg        sd_filt_d;

reg        init_det;
reg        wake_det;
reg        wake_armed;
reg        wake_burst_after_arm;
reg        wake_low_after_arm;
reg        wake_block_initial_high;
reg        comwake_detect_d;
reg  [3:0] init_cnt;
reg  [3:0] wake_cnt;
reg  [15:0] hi_cnt;
reg  [15:0] lo_cnt;
reg  [15:0] raw_lo_cnt;
reg  [15:0] last_hi;

wire [2:0] filt_next = {filt_hist, sd_sync};
wire       gap_is_wake;
wire       gap_is_init;
wire       burst_ok;

assign gap_is_wake = (lo_cnt >= WAKE_GAP_MIN) && (lo_cnt <= WAKE_GAP_MAX);
assign gap_is_init = (lo_cnt >= INIT_GAP_MIN) && (lo_cnt <= INIT_GAP_MAX);
assign burst_ok    = (last_hi >= BURST_MIN) && (last_hi <= BURST_MAX);

assign cominit_detect = inhibit ? 1'b0 : init_det;
assign comwake_detect = inhibit ? 1'b0 : wake_det;
assign last_hi_dbg = last_hi;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        sd_meta   <= 1'b0;
        sd_sync   <= 1'b0;
        sd_sync_d <= 1'b0;
        filt_hist <= 2'b00;
        sd_filt   <= 1'b0;
        sd_filt_d <= 1'b0;
    end else begin
        sd_meta   <= sd_in;
        sd_sync   <= sd_meta;
        sd_sync_d <= sd_sync;
        filt_hist <= filt_next[1:0];
        sd_filt_d <= sd_filt;

        if (filt_next == 3'b111)
            sd_filt <= 1'b1;
        else if (filt_next == 3'b000)
            sd_filt <= 1'b0;
    end
end

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        init_det   <= 1'b0;
        wake_det   <= 1'b0;
        init_cnt   <= 4'd0;
        wake_cnt   <= 4'd0;
        hi_cnt     <= 16'd0;
        lo_cnt     <= 16'd0;
        raw_lo_cnt <= 16'd0;
        last_hi    <= 16'd0;
        active     <= 1'b0;
        gap_cycles <= 16'd0;
        burst_count<= 4'd0;
        gap_class  <= CLASS_NONE;
        last_gap   <= 16'd0;
        last_burst <= 4'd0;
        last_class <= CLASS_NONE;
        wake_armed <= 1'b0;
        wake_burst_after_arm <= 1'b0;
        wake_low_after_arm <= 1'b0;
        wake_block_initial_high <= 1'b0;
        comwake_detect_d <= 1'b0;
        wake_gap_count <= 4'd0;
        wake_det_edges <= 4'd0;
        wake_level_at_arm <= 1'b0;
        wake_sd_rise_any <= 4'd0;
        wake_sd_fall_any <= 4'd0;
        wake_arm_seen <= 1'b0;
        wake_gap_any <= 4'd0;
    end else if (clear) begin
        comwake_detect_d <= comwake_detect;
        wake_burst_after_arm <= 1'b0;
        wake_low_after_arm <= 1'b0;
        init_det   <= 1'b0;
        wake_det   <= 1'b0;
        init_cnt   <= 4'd0;
        wake_cnt   <= 4'd0;
        hi_cnt     <= 16'd0;
        lo_cnt     <= 16'd0;
        raw_lo_cnt <= 16'd0;
        last_hi    <= 16'd0;
        active     <= 1'b0;
        gap_cycles <= 16'd0;
        burst_count<= 4'd0;
        gap_class  <= CLASS_NONE;
        // last_* are debug latches: keep the most recent classified gap so
        // the console can still see it after a stop/clear pulse.
    end else if (inhibit) begin
        comwake_detect_d <= comwake_detect;
        wake_burst_after_arm <= 1'b0;
        wake_low_after_arm <= 1'b0;
        init_det   <= 1'b0;
        wake_det   <= 1'b0;
        init_cnt   <= 4'd0;
        wake_cnt   <= 4'd0;
        hi_cnt     <= 16'd0;
        lo_cnt     <= 16'd0;
        raw_lo_cnt <= 16'd0;
        last_hi    <= 16'd0;
        active     <= 1'b0;
        gap_cycles <= 16'd0;
        burst_count<= 4'd0;
        gap_class  <= CLASS_NONE;
    end else begin
        comwake_detect_d <= comwake_detect;

        if (!comwake_detect)
            wake_block_initial_high <= 1'b0;

        if (wake_arm) begin
            // NOTE: clear/inhibit have priority above, but they cannot
            // coincide with wake_arm: in SATA inhibit is tied 0 and
            // clear(stop_p)/arm(comwake_p) come from different rate-FSM
            // states (ST_*_STOP vs ST_COMWAKE), so the edges never share an
            // oob cycle; in SFP1 wake_arm itself is tied 0.  No latch needed.
            wake_armed       <= 1'b1;
            wake_arm_seen    <= 1'b1;
            wake_burst_after_arm <= 1'b0;
            wake_low_after_arm <= 1'b0;
            wake_gap_count   <= 4'd0;
            wake_det_edges   <= 4'd0;
            wake_level_at_arm<= wake_det;
            // Block only the level that was already high at arm time.  Once
            // it falls, a later COMWAKE train may count a fresh edge.
            wake_block_initial_high <= wake_det;
        end else if (wake_armed && !wake_block_initial_high
                     && comwake_detect && !comwake_detect_d) begin
            if (wake_det_edges != 4'hF)
                wake_det_edges <= wake_det_edges + 4'd1;
        end

        // Raw synchronized-SD activity after the first arm.  These are sticky
        // across wake_arm so a late response in any retry is not lost.  Use
        // the pre-filter synchronizer so narrow pulses are still visible.
        if (wake_armed) begin
            if (sd_sync && !sd_sync_d) begin
                wake_burst_after_arm <= 1'b1;
                if (wake_sd_rise_any != 4'hF)
                    wake_sd_rise_any <= wake_sd_rise_any + 4'd1;
            end else if (!sd_sync && sd_sync_d) begin
                wake_low_after_arm <= 1'b1;
                if (wake_sd_fall_any != 4'hF)
                    wake_sd_fall_any <= wake_sd_fall_any + 4'd1;
            end
        end

        if (sd_filt) begin
            if (hi_cnt != 16'hFFFF)
                hi_cnt <= hi_cnt + 1'b1;
            lo_cnt <= 16'd0;
        end else begin
            if (lo_cnt != 16'hFFFF)
                lo_cnt <= lo_cnt + 1'b1;
            hi_cnt <= 16'd0;
        end

        if (sd_sync) begin
            raw_lo_cnt <= 16'd0;
        end else if (raw_lo_cnt != 16'hFFFF) begin
            raw_lo_cnt <= raw_lo_cnt + 1'b1;
        end

        if (sd_filt_d && !sd_filt)
            last_hi <= hi_cnt;

        // A high longer than a legal OOB burst is normal data / a stuck line.
        // Drop the train and invalidate both latched detections.
        if (sd_filt && (hi_cnt > BURST_MAX)) begin
            init_det    <= 1'b0;
            wake_det    <= 1'b0;
            init_cnt    <= 4'd0;
            wake_cnt    <= 4'd0;
            active      <= 1'b0;
            burst_count <= 4'd0;
            gap_class   <= CLASS_NONE;
        end

        // An idle longer than the class off threshold invalidates that class.
        if (!sd_sync && (raw_lo_cnt >= WAKE_OFF)) begin
            wake_det <= 1'b0;
            wake_cnt <= 4'd0;
            if (gap_class == CLASS_WAKE) begin
                active      <= 1'b0;
                burst_count <= 4'd0;
                gap_class   <= CLASS_NONE;
            end
        end
        if (!sd_sync && (raw_lo_cnt >= INIT_OFF)) begin
            init_det <= 1'b0;
            init_cnt <= 4'd0;
            if (gap_class == CLASS_INIT) begin
                active      <= 1'b0;
                burst_count <= 4'd0;
                gap_class   <= CLASS_NONE;
            end
        end

        if (!sd_filt_d && sd_filt) begin
            gap_cycles <= lo_cnt;
            // Raw last gap, for diagnostics even when it is outside both
            // windows.  last_class/last_burst below are valid-only.
            last_gap <= lo_cnt;

            // Count wake-width gaps even when the classifier rejects the
            // train, but only when both the high and the low began after arm.
            if (!wake_arm && wake_armed && wake_burst_after_arm &&
                wake_low_after_arm &&
                (lo_cnt >= WAKE_GAP_MIN) && (lo_cnt <= WAKE_GAP_MAX) &&
                (wake_gap_any != 4'hF))
                wake_gap_any <= wake_gap_any + 4'd1;

            if (burst_ok && gap_is_wake) begin
                gap_class  <= CLASS_WAKE;
                init_cnt   <= 4'd0;
                init_det   <= 1'b0;
                active     <= 1'b1;
                if (wake_cnt != 4'hF)
                    wake_cnt <= wake_cnt + 1'b1;
                burst_count <= (wake_cnt == 4'hF) ? wake_cnt : (wake_cnt + 1'b1);
                last_gap    <= lo_cnt;
                last_burst  <= (wake_cnt == 4'hF) ? wake_cnt : (wake_cnt + 1'b1);
                last_class  <= CLASS_WAKE;
                if (!wake_arm && wake_armed && wake_gap_count != 4'hF)
                    wake_gap_count <= wake_gap_count + 4'd1;
                if (wake_cnt >= COUNT_LAST)
                    wake_det <= 1'b1;
            end else if (burst_ok && gap_is_init) begin
                gap_class  <= CLASS_INIT;
                wake_cnt   <= 4'd0;
                wake_det   <= 1'b0;
                active     <= 1'b1;
                if (init_cnt != 4'hF)
                    init_cnt <= init_cnt + 1'b1;
                burst_count <= (init_cnt == 4'hF) ? init_cnt : (init_cnt + 1'b1);
                last_gap    <= lo_cnt;
                last_burst  <= (init_cnt == 4'hF) ? init_cnt : (init_cnt + 1'b1);
                last_class  <= CLASS_INIT;
                if (init_cnt >= COUNT_LAST)
                    init_det <= 1'b1;
            end else begin
                // Keep last_burst/last_class as the most recent *valid*
                // classified gap.  The post-idle gap at the end of a train is
                // outside both windows and must not overwrite the evidence
                // the console reports.  last_gap remains the raw width.
                gap_class   <= CLASS_NONE;
                init_cnt    <= 4'd0;
                wake_cnt    <= 4'd0;
                active      <= 1'b0;
                burst_count <= 4'd0;
                init_det    <= 1'b0;
                wake_det    <= 1'b0;
            end
        end
    end
end

endmodule
