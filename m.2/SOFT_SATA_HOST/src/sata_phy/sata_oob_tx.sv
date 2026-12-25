// SATA host OOB transmitter (leaf block).
//
// Generates spec-shaped COMRESET and COMWAKE burst trains and then keeps a
// continuous D10.2 dial tone for COMWAKE.  All timing is derived from CLK_MHZ
// with integer arithmetic so the same RTL can be used at different clock
// rates:
//
//   burst           106.7 ns    (CLK_MHZ * 1067) / 10000 cycles
//   COMRESET gap    320.0 ns    (CLK_MHZ * 3200) / 10000 cycles
//   COMRESET idle  >=525.0 ns   ceil(CLK_MHZ * 5250 / 10000) cycles
//   COMWAKE gap     106.7 ns    (CLK_MHZ * 1067) / 10000 cycles
//   COMWAKE idle    213.0 ns    (CLK_MHZ * 2130) / 10000 cycles
//
// At 150 MHz this gives 16 / 48 / 79 / 16 / 31 cycles.
//
// tx_wren is gated by tx_word_ce and !tx_full and is only high for OOB bursts
// and for the D10.2 dial tone.  No words are written during gaps or post idle.
//
// The start inputs are 2FF synchronized and rising-edge detected.  A COMWAKE
// request while COMRESET is busy is ignored.  A COMRESET request while the
// COMWAKE D10.2 dial tone is active aborts the dial tone and starts a fresh
// COMRESET train.  `stop` releases the D10.2 dial tone and returns to idle.

module sata_oob_tx #(
    parameter integer CLK_MHZ     = 150,
    parameter integer BURST_COUNT = 6,
    // Test-only trims; zero preserves the SATA timing exactly.  Positive gap
    // values lengthen the electrical-idle request.  Positive burst-shorten
    // values shorten the TX burst/high request for loopback duty calibration.
    // Eidle pre-compensation shifts both eidle edges early by P cycles while
    // keeping state durations unchanged: burst state still lasts BURST_CYCLES
    // and gap state still lasts GAP_CYCLES, only eidle_req toggles P cycles
    // before the state transition.  This compensates the downstream
    // DRP/UPAR+FIFO delay (assert queued behind prior deassert) without
    // changing request duty, unlike BURST_SHORTEN which shortens the burst.
    // Constraint: RESET P < min(BURST_CYCLES, RESET_GAP_CYCLES) and WAKE P <
    // min(BURST_CYCLES, WAKE_GAP_CYCLES), each enforced by its elaboration
    // guard below (e.g. 125 MHz SFP1/SATA instance: RESET 8 < 13, WAKE 4 < 13;
    // default CLK=150 gives MIN=16).  First burst of each train is exempt
    // (full length, no runt).  tx_wren stays state-based, so the early window
    // intentionally overlaps wren=1+eidle=1 (pre-issue) and wren=0+eidle=0.
    parameter integer RESET_GAP_TRIM_CYCLES = 0,
    parameter integer WAKE_GAP_TRIM_CYCLES  = 0,
    parameter integer BURST_SHORTEN_CYCLES  = 0,
    parameter integer EIDLE_PRECOMP_CYCLES  = 0,
    // WAKE-domain pre-comp; defaults to the RESET value so a single-P
    // instantiation behaves identically.
    parameter integer WAKE_PRECOMP_CYCLES   = EIDLE_PRECOMP_CYCLES,
    // RESET-domain extra deassert lead: the gap->burst edge goes P+E early
    // while the burst->gap edge stays P early.  This de-queues the eidle
    // assert behind the deassert in the UPAR path (default 0 = symmetric).
    parameter integer RESET_DEASSERT_EXTRA_CYCLES = 0
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        start_comreset,
    input  wire        start_comwake,
    input  wire        stop,
    input  wire        tx_word_ce,
    input  wire        tx_full,
    // 1 = the link is up and owns the transmitter; 0 = OOB-only, so the
    // line rests in electrical idle between burst trains.
    input  wire        line_active,
    output reg         eidle_req,
    output reg         tx_wren,
    output reg  [79:0] tx_data,
    output reg         busy,
    output reg         done,
    output reg         d10_2,
    output wire [3:0]  state
);

localparam [3:0] ST_IDLE        = 4'd0;
localparam [3:0] ST_RESET_BURST = 4'd1;
localparam [3:0] ST_RESET_GAP   = 4'd2;
localparam [3:0] ST_RESET_POST  = 4'd3;
localparam [3:0] ST_WAKE_BURST  = 4'd4;
localparam [3:0] ST_WAKE_GAP    = 4'd5;
localparam [3:0] ST_WAKE_POST   = 4'd6;
localparam [3:0] ST_WAKE_D10    = 4'd7;

localparam [79:0] PATTERN_D24_3 = {8{10'h078}};
localparam [79:0] PATTERN_D10_2 = {8{10'h04A}};

localparam integer BURST_BASE_CYCLES = (CLK_MHZ * 1067) / 10000;
localparam integer BURST_CYCLES      = (BURST_BASE_CYCLES > BURST_SHORTEN_CYCLES)
                                       ? (BURST_BASE_CYCLES - BURST_SHORTEN_CYCLES)
                                       : 1;
localparam integer RESET_GAP_CYCLES  = (CLK_MHZ * 3200) / 10000
                                       + RESET_GAP_TRIM_CYCLES;
localparam integer RESET_POST_CYCLES = (CLK_MHZ * 5250 + 9999) / 10000;
localparam integer WAKE_GAP_CYCLES   = (CLK_MHZ * 1067) / 10000
                                       + WAKE_GAP_TRIM_CYCLES;
localparam integer WAKE_POST_CYCLES  = (CLK_MHZ * 2130) / 10000;

localparam [15:0] BURST_LAST      = (BURST_CYCLES > 1) ? (BURST_CYCLES[15:0] - 16'd1) : 16'd0;
localparam [15:0] RESET_GAP_LAST  = (RESET_GAP_CYCLES > 1) ? (RESET_GAP_CYCLES[15:0] - 16'd1) : 16'd0;
localparam [15:0] RESET_POST_LAST = (RESET_POST_CYCLES > 1) ? (RESET_POST_CYCLES[15:0] - 16'd1) : 16'd0;
localparam [15:0] WAKE_GAP_LAST   = (WAKE_GAP_CYCLES > 1) ? (WAKE_GAP_CYCLES[15:0] - 16'd1) : 16'd0;
localparam [15:0] WAKE_POST_LAST  = (WAKE_POST_CYCLES > 1) ? (WAKE_POST_CYCLES[15:0] - 16'd1) : 16'd0;
localparam [7:0]  COUNT_LAST      = (BURST_COUNT > 1) ? (BURST_COUNT[7:0] - 8'd1) : 8'd0;

// Elaboration guard: P must be below all three state lengths, else the
// clamp below silently mis-phases (burst deleted / bursts merged).  The taken
// branch instantiates a nonexistent module so elaboration fails loudly
// (Verilator %Error-MODMISSING); the untaken branch is empty and safe.
localparam integer RESET_PRECOMP_MIN = (BURST_CYCLES < RESET_GAP_CYCLES)
                                       ? BURST_CYCLES : RESET_GAP_CYCLES;
localparam integer WAKE_PRECOMP_MIN  = (BURST_CYCLES < WAKE_GAP_CYCLES)
                                       ? BURST_CYCLES : WAKE_GAP_CYCLES;
localparam integer RESET_DEASSERT_SUM = EIDLE_PRECOMP_CYCLES
                                        + RESET_DEASSERT_EXTRA_CYCLES;
generate
    if (EIDLE_PRECOMP_CYCLES >= RESET_PRECOMP_MIN) begin : gen_precomp_bad
        eidle_precomp_p_must_be_less_than_min_cycles no_such_module();
    end
    if (RESET_DEASSERT_SUM >= RESET_GAP_CYCLES) begin : gen_deassert_bad
        deassert_sum_must_be_less_than_reset_gap_cycles no_such_module();
    end
    if (WAKE_PRECOMP_CYCLES >= WAKE_PRECOMP_MIN) begin : gen_wake_precomp_bad
        wake_precomp_p_must_be_less_than_min_cycles no_such_module();
    end
endgenerate
// Pre-comp thresholds: eidle toggles P cycles before the state transition.
// P=0 gives threshold == CYCLES (never reached), preserving legacy behavior
// where eidle flips exactly at the transition.
localparam integer RESET_BURST_EARLY_AT = (BURST_CYCLES > EIDLE_PRECOMP_CYCLES)
                                       ? (BURST_CYCLES - EIDLE_PRECOMP_CYCLES) : 0;
localparam integer WAKE_BURST_EARLY_AT  = (BURST_CYCLES > WAKE_PRECOMP_CYCLES)
                                       ? (BURST_CYCLES - WAKE_PRECOMP_CYCLES) : 0;
localparam integer RESET_GAP_EARLY_AT = (RESET_GAP_CYCLES > RESET_DEASSERT_SUM)
                                       ? (RESET_GAP_CYCLES - RESET_DEASSERT_SUM) : 0;
localparam integer WAKE_GAP_EARLY_AT  = (WAKE_GAP_CYCLES > WAKE_PRECOMP_CYCLES)
                                       ? (WAKE_GAP_CYCLES - WAKE_PRECOMP_CYCLES) : 0;

reg [3:0]  st;
reg [15:0] cyc;
reg [7:0]  burst_cnt;

reg start_cr_meta;
reg start_cr_sync;
reg start_cr_prev;
reg start_cw_meta;
reg start_cw_sync;
reg start_cw_prev;

wire start_cr_edge;
wire start_cw_edge;

assign state = st;

assign start_cr_edge = start_cr_sync & ~start_cr_prev;
assign start_cw_edge = start_cw_sync & ~start_cw_prev;

// 2FF synchronize both start inputs, then delay once more for edge detection.
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        start_cr_meta <= 1'b0;
        start_cr_sync <= 1'b0;
        start_cr_prev <= 1'b0;
        start_cw_meta <= 1'b0;
        start_cw_sync <= 1'b0;
        start_cw_prev <= 1'b0;
    end else begin
        start_cr_meta <= start_comreset;
        start_cr_sync <= start_cr_meta;
        start_cr_prev <= start_cr_sync;

        start_cw_meta <= start_comwake;
        start_cw_sync <= start_cw_meta;
        start_cw_prev <= start_cw_sync;
    end
end

// Data selection is purely state based.  Gaps and post-idle hold D24.3 but
// tx_wren is low there, so nothing is written.
always @* begin
    if (st == ST_WAKE_D10) begin
        tx_data = PATTERN_D10_2;
    end else begin
        tx_data = PATTERN_D24_3;
    end
end

// One 80-bit word per enabled TX word clock, only during bursts or D10.2.
always @* begin
    if (((st == ST_RESET_BURST) || (st == ST_WAKE_BURST) ||
         (st == ST_WAKE_D10)) && tx_word_ce && !tx_full) begin
        tx_wren = 1'b1;
    end else begin
        tx_wren = 1'b0;
    end
end

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        st        <= ST_IDLE;
        cyc       <= 16'd0;
        burst_cnt <= 8'd0;
        eidle_req <= 1'b1;
        busy      <= 1'b0;
        done      <= 1'b0;
        d10_2     <= 1'b0;
    end else if (stop && (st != ST_IDLE)) begin
        st        <= ST_IDLE;
        cyc       <= 16'd0;
        burst_cnt <= 8'd0;
        eidle_req <= ~line_active;
        d10_2     <= 1'b0;
        busy      <= 1'b0;
        done      <= 1'b0;
    end else begin
        done <= 1'b0;

        case (st)
            ST_IDLE: begin
                eidle_req <= ~line_active;
                d10_2     <= 1'b0;
                busy      <= 1'b0;

                if (stop) begin
                    st <= ST_IDLE;
                end else if (start_cr_edge) begin
                    st        <= ST_RESET_BURST;
                    cyc       <= 16'd0;
                    burst_cnt <= 8'd0;
                    eidle_req <= 1'b0;
                    busy      <= 1'b1;
                    d10_2     <= 1'b0;
                end else if (start_cw_edge) begin
                    st        <= ST_WAKE_BURST;
                    cyc       <= 16'd0;
                    burst_cnt <= 8'd0;
                    eidle_req <= 1'b0;
                    busy      <= 1'b1;
                    d10_2     <= 1'b0;
                end
            end

            ST_RESET_BURST: begin
                // First burst of each train keeps full length (no predecessor
                // gap tail to splice with); steady-state bursts pre-comp.
                eidle_req <= (burst_cnt == 8'd0) ? 1'b0 :
                             ((cyc >= RESET_BURST_EARLY_AT[15:0]) ? 1'b1 : 1'b0);
                d10_2     <= 1'b0;
                busy      <= 1'b1;

                if (cyc == BURST_LAST) begin
                    cyc       <= 16'd0;
                    eidle_req <= 1'b1;
                    if (burst_cnt == COUNT_LAST) begin
                        st <= ST_RESET_POST;
                    end else begin
                        st <= ST_RESET_GAP;
                    end
                end else begin
                    cyc <= cyc + 16'd1;
                end
            end

            ST_RESET_GAP: begin
                eidle_req <= (cyc >= RESET_GAP_EARLY_AT[15:0]) ? 1'b0 : 1'b1;
                d10_2     <= 1'b0;
                busy      <= 1'b1;

                if (cyc == RESET_GAP_LAST) begin
                    cyc       <= 16'd0;
                    burst_cnt <= burst_cnt + 8'd1;
                    eidle_req <= 1'b0;
                    st        <= ST_RESET_BURST;
                end else begin
                    cyc <= cyc + 16'd1;
                end
            end

            ST_RESET_POST: begin
                eidle_req <= 1'b1;
                d10_2     <= 1'b0;
                busy      <= 1'b1;

                if (cyc == RESET_POST_LAST) begin
                    cyc       <= 16'd0;
                    eidle_req <= ~line_active;
                    busy      <= 1'b0;
                    done      <= 1'b1;
                    st        <= ST_IDLE;
                end else begin
                    cyc <= cyc + 16'd1;
                end
            end

            ST_WAKE_BURST: begin
                // Same first-burst exception as RESET_BURST (WAKE domain P).
                eidle_req <= (burst_cnt == 8'd0) ? 1'b0 :
                             ((cyc >= WAKE_BURST_EARLY_AT[15:0]) ? 1'b1 : 1'b0);
                d10_2     <= 1'b0;
                busy      <= 1'b1;

                if (cyc == BURST_LAST) begin
                    cyc       <= 16'd0;
                    eidle_req <= 1'b1;
                    if (burst_cnt == COUNT_LAST) begin
                        st <= ST_WAKE_POST;
                    end else begin
                        st <= ST_WAKE_GAP;
                    end
                end else begin
                    cyc <= cyc + 16'd1;
                end
            end

            ST_WAKE_GAP: begin
                eidle_req <= (cyc >= WAKE_GAP_EARLY_AT[15:0]) ? 1'b0 : 1'b1;
                d10_2     <= 1'b0;
                busy      <= 1'b1;

                if (cyc == WAKE_GAP_LAST) begin
                    cyc       <= 16'd0;
                    burst_cnt <= burst_cnt + 8'd1;
                    eidle_req <= 1'b0;
                    st        <= ST_WAKE_BURST;
                end else begin
                    cyc <= cyc + 16'd1;
                end
            end

            ST_WAKE_POST: begin
                eidle_req <= 1'b1;
                d10_2     <= 1'b0;
                busy      <= 1'b1;

                if (cyc == WAKE_POST_LAST) begin
                    cyc       <= 16'd0;
                    eidle_req <= 1'b0;
                    d10_2     <= 1'b1;
                    busy      <= 1'b1;
                    done      <= 1'b1;
                    st        <= ST_WAKE_D10;
                end else begin
                    cyc <= cyc + 16'd1;
                end
            end

            ST_WAKE_D10: begin
                eidle_req <= 1'b0;
                d10_2     <= 1'b1;
                busy      <= 1'b1;

                if (start_cr_edge) begin
                    st        <= ST_RESET_BURST;
                    cyc       <= 16'd0;
                    burst_cnt <= 8'd0;
                    eidle_req <= 1'b0;
                    d10_2     <= 1'b0;
                    busy      <= 1'b1;
                end else if (stop) begin
                    st        <= ST_IDLE;
                    cyc       <= 16'd0;
                    burst_cnt <= 8'd0;
                    eidle_req <= ~line_active;
                    d10_2     <= 1'b0;
                    busy      <= 1'b0;
                end
            end

            default: begin
                st        <= ST_IDLE;
                cyc       <= 16'd0;
                burst_cnt <= 8'd0;
                eidle_req <= 1'b0;
                d10_2     <= 1'b0;
                busy      <= 1'b0;
            end
        endcase

    end
end

endmodule
