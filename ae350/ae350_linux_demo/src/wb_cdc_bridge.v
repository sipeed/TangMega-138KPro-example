// ---------------------------------------------------------------------------
// wb_cdc_bridge — classic Wishbone clock-domain-crossing bridge, single
// outstanding, data-stable-before-toggle handshake (Cummings CDC technique).
//
// The A-side FSM presents a standard Wishbone slave: exactly one `s_ack` pulse
// per accepted transfer, then a one-cycle re-arm gap to serve the next beat
// while `cyc` remains asserted (held-`cyc`/gapless bursts), and equivalently
// when the master deasserts `cyc` each beat (one-shot bursts). `s_err` is a
// one-cycle response coincident with `s_ack`, and `resp_err_a` is cleared on
// every accepted transaction.
//
// A_CAPTURE reset-alignment guard: A_IDLE accept tests the synchronized
// `b_ready_a`/`b_armed_a` levels, which can stay stale-1 for up to two clk_a
// cycles after `rst_n_b` falls. A request accepted in that window is latched
// in A_CAPTURE exactly on the one-cycle `b_reset_event_a` pulse
// (b_ready_d_a & ~b_ready_a). A_CAPTURE re-checks `b_ready_a` and `b_armed_a`
// and, if either has dropped, abandons the request with the same bounded
// terminal ack+err without toggling `req_tgl_a`, so domain B never
// observes or replays an undeliverable command.
//
// The A-side input stage registers the source command bus into `in_*_q` and
// latches `cmd_*_a` from that stage in A_CAPTURE, so the Wishbone master's
// combinational decode ends at a flip-flop and the capture path is FF->FF.
// Wishbone requires the master to hold the transfer (cyc/stb and payload) until
// ack/err, so the extra clk_a cycle is protocol-invisible: the accept condition
// still tests the live `a_req`, and the stage register always holds the payload
// of the cycle in which the accept was observed.
//
// WHY ONE-CYCLE ACK + ONE-CYCLE RE-ARM GAP
//   The frontend samples a new address on the clock edge that consumes the ack
//   and only then updates its offset, so the very next command is visible one
//   clk_a cycle after the ack.  The A FSM therefore pulses ack in `A_ACK` and
//   unconditionally moves to `A_IDLE` for exactly one cycle before it may latch
//   the next command (matching `wb_ahb_master`, whose ack is a
//   registered one-cycle pulse followed by `ST_DONE` before the next `ST_IDLE`
//   accept).  Latching in `A_ACK` would capture the stale address.
//
// Domain A = source/glue (`clk_a`, EXTS_HCLK).  Domain B = destination/DDR
// (`clk_b`, DDR_HCLK).  Data crosses a bus that is registered in the source
// domain and held stable for the whole handshake; only the single-bit request
// and acknowledge toggles are synchronized (2 flops each).  No multi-bit signal
// is sampled while it can change.
//
// Protocol/invariants (all enforced here):
//   I1. At most one transaction is in flight at a time.  Domain A does not
//       accept a new request until the previous response has crossed back.
//       `s_ack` is exactly one clk_a cycle per transfer and A then re-arms.
//   I2. The command bus (adr/dat_w/sel/we) is registered in A and held from the
//       request toggle until the acknowledge toggle returns; B captures it only
//       after it has observed the synchronized request edge.
//   I3. The response bus (dat_r/err) is registered in B and held until the next
//       request; A samples it only after it has observed the synchronized
//       acknowledge edge.
//   I4. Request/acknowledge are level toggles whose spacing is a full
//       round-trip handshake, so the 2-flop synchronizer can never miss an
//       event (held >= 1 destination period).
//   I5. Domain B will not start a transaction while A is held in reset, and
//       domain A will not issue while B is held in reset, so reset skew between
//       the two domains cannot create or drop a request.
//
// This module contains no AHB logic; it is a pure Wishbone<->Wishbone bridge.
// The 32-bit Wishbone -> 64-bit AHB width/lane conversion stays entirely inside
// the B (DDR) domain in wb_ahb_master, so it is never crossed.
//
// Synchronizer attributes. The two 2-FF chains (and the two reset
// synchronizers) are annotated `(* syn_preserve = 1, syn_keep = 1 *)`.
// GowinSynthesis recognizes syn_preserve / syn_keep / syn_noprune /
// syn_dont_touch and has no ASYNC_REG / syn_async_reg symbol, so an
// Xilinx-style async attribute is ignored. `syn_preserve` stops the tool
// merging/retiming the stages and `syn_keep` stops the nets being absorbed;
// both elaborate with 0 errors and 0 inferred latches.
// ---------------------------------------------------------------------------
`default_nettype none

module wb_cdc_bridge #(
    parameter integer ADDR_W = 30
) (
    // ---- Domain A: glue / Extended-AHB HCLK (source).  Wishbone slave. ----
    input  wire              clk_a,
    input  wire              rst_n_a,
    input  wire [ADDR_W-1:0] s_adr,
    input  wire [31:0]       s_dat_w,
    input  wire [3:0]        s_sel,
    input  wire              s_cyc,
    input  wire              s_stb,
    input  wire              s_we,
    output reg  [31:0]       s_dat_r,
    output wire              s_ack,
    output wire              s_err,

    // ---- Domain B: DDR data memory / DDR_HCLK (destination).  WB master. ----
    input  wire              clk_b,
    input  wire              rst_n_b,
    output reg  [ADDR_W-1:0] m_adr,
    output reg  [31:0]       m_dat_w,
    output reg  [3:0]        m_sel,
    output reg               m_cyc,
    output reg               m_stb,
    output reg               m_we,
    input  wire [31:0]       m_dat_r,
    input  wire              m_ack,
    input  wire              m_err
);

    // ------------------------------------------------------------------
    // Domain A: source command register, request toggle, response capture.
    // ------------------------------------------------------------------
    localparam [1:0] A_IDLE    = 2'd0;
    localparam [1:0] A_WAIT    = 2'd1;
    // A_ACK is a ONE-cycle state: s_ack is high only while a_state==A_ACK.
    localparam [1:0] A_ACK     = 2'd2;
    // A_CAPTURE is a ONE-cycle state: the command latch reads the
    // registered input stage, so the source decode cone ends at `in_*_q`.
    localparam [1:0] A_CAPTURE = 2'd3;

    reg [1:0]        a_state;
    // Input pipeline: registered copy of the source command bus.
    reg [ADDR_W-1:0] in_adr_q;
    reg [31:0]       in_dat_w_q;
    reg [3:0]        in_sel_q;
    reg              in_we_q;
    reg [ADDR_W-1:0] cmd_adr_a;
    reg [31:0]       cmd_dat_a;
    reg [3:0]        cmd_sel_a;
    reg              cmd_we_a;
    reg              req_tgl_a;
    reg              ack_seen_a;
    // Captured error for the current response.  `s_err` is presented ONLY in the
    // one-cycle A_ACK response, never as a held level: the LiteX
    // frontends gate a NEW transfer on their own state and assert stb/cyc while
    // a stale held `err` from a previous transfer is still registered, which
    // would immediately false-trip `wr_bus_stb & wr_bus_err`/`rd_bus_stb &
    // rd_bus_err` and abort the fresh transfer (found by the top-of-30-bit wrap
    // case, which follows the out-of-window error case).  Holding `err` is not
    // standard Wishbone; `err` is a termination response valid with the ack.
    reg              resp_err_a;
    (* syn_preserve = 1, syn_keep = 1 *) reg        ack_sync1_a;
    (* syn_preserve = 1, syn_keep = 1 *) reg        ack_sync2_a;
    (* syn_preserve = 1, syn_keep = 1 *) reg [1:0]  b_ready_sync_a;
    reg              b_ready_d_a;
    // Synchronized B "armed" level. b_armed_b is asserted only after
    // domain B has left reset AND its warm-up has settled req_seen_b; gating A
    // acceptance on this prevents a follow-on request from being absorbed by the
    // post-reset req_seen_b re-baseline at fast-glue:slow-DDR ratios.
    (* syn_preserve = 1, syn_keep = 1 *) reg [1:0]  b_armed_sync_a;

    wire a_req    = s_cyc & s_stb;
    wire b_ready_a = b_ready_sync_a[1];
    wire b_armed_a = b_armed_sync_a[1];
    // Synchronized falling edge of rst_n_b: domain B was reset while a request
    // may still be in flight (bounded-recovery trigger).
    wire b_reset_event_a = b_ready_d_a & ~b_ready_a;

    // Standard Wishbone: s_ack and s_err are responses, valid for exactly the
    // one-cycle A_ACK termination.  s_dat_r is captured on the A_WAIT->A_ACK edge
    // and held, which is harmless (a master samples it only with the ack); s_err
    // is written as `s_ack & resp_err_a`, so it can never be presented without
    // an ack, and resp_err_a is cleared at every transaction start
    // (A_IDLE accept) so a stale previous-transfer error can never be served
    // with a new ack.
    assign s_ack = (a_state == A_ACK);
    assign s_err = s_ack & resp_err_a;

    // Synchronize the B-domain response toggle and B reset into A.
    always @(posedge clk_a or negedge rst_n_a) begin
        if (!rst_n_a) begin
            ack_sync1_a    <= 1'b0;
            ack_sync2_a    <= 1'b0;
            b_ready_sync_a <= 2'b00;
            b_ready_d_a    <= 1'b0;
            b_armed_sync_a <= 2'b00;
        end else begin
            ack_sync1_a    <= ack_tgl_b;
            ack_sync2_a    <= ack_sync1_a;
            b_ready_sync_a <= {b_ready_sync_a[0], rst_n_b};
            b_ready_d_a    <= b_ready_a;
            b_armed_sync_a <= {b_armed_sync_a[0], b_armed_b};
        end
    end

    // Input stage. Every cycle samples the source command bus; the
    // value captured at the accept-observation edge is the payload of the
    // request that was visible in that cycle, so A_CAPTURE always latches the
    // right beat while the glue decode cone terminates here (FF endpoint).
    always @(posedge clk_a or negedge rst_n_a) begin
        if (!rst_n_a) begin
            in_adr_q   <= {ADDR_W{1'b0}};
            in_dat_w_q <= 32'b0;
            in_sel_q   <= 4'b0;
            in_we_q    <= 1'b0;
        end else begin
            in_adr_q   <= s_adr;
            in_dat_w_q <= s_dat_w;
            in_sel_q   <= s_sel;
            in_we_q    <= s_we;
        end
    end

    always @(posedge clk_a or negedge rst_n_a) begin
        if (!rst_n_a) begin
            a_state   <= A_IDLE;
            cmd_adr_a <= {ADDR_W{1'b0}};
            cmd_dat_a <= 32'b0;
            cmd_sel_a <= 4'b0;
            cmd_we_a  <= 1'b0;
            req_tgl_a <= 1'b0;
            ack_seen_a <= 1'b0;
            s_dat_r   <= 32'b0;
            resp_err_a <= 1'b0;
        end else begin
            case (a_state)
                A_IDLE: begin
                    // While idle keep the observed acknowledge value current so
                    // a stale edge can never start a phantom transaction.
                    ack_seen_a <= ack_sync2_a;
                    // Require B to be armed (post-reset warm-up done)
                    // before accepting, so a follow-on request issued right after
                    // a B reset is not absorbed by req_seen_b re-baselining.
                    // A_IDLE is also the one-cycle re-arm gap after A_ACK: by the
                    // time it observes a_req here, the master has consumed the ack
                    // and presented the next beat (held-`cyc` gapless bursts);
                    // A_CAPTURE then reads that beat from in_*_q.
                    if (a_req && b_ready_a && b_armed_a) begin
                        // Accept on the LIVE request but latch the
                        // command one cycle later from the input stage, so the
                        // glue decode cone terminates at in_*_q instead of the
                        // cmd_*_a D pins.
                        a_state <= A_CAPTURE;
                    end
                end

                A_CAPTURE: begin
                    // Reset-alignment guard: the accept in the previous A_IDLE
                    // cycle tested
                    // synchronized b_ready_a/b_armed_a levels that can still
                    // be stale-1 for up to two clk_a cycles after rst_n_b
                    // falls.  If either has dropped by now, this request can
                    // never be delivered (B is in reset and will re-baseline
                    // req_seen_b on warm-up), and toggling req_tgl_a here
                    // would put A_WAIT past the one-cycle b_reset_event_a
                    // pulse with no timeout. Abandon with the bounded terminal
                    // ack+err and do NOT toggle the request.
                    if (!b_ready_a || !b_armed_a) begin
                        s_dat_r    <= 32'b0;
                        resp_err_a <= 1'b1;
                        a_state    <= A_ACK;
                    end else begin
                        // The in_*_q register sampled the accepted
                        // request's payload on the A_IDLE->A_CAPTURE edge (the
                        // master holds cyc/stb and payload until ack/err), so
                        // this is the same command the original logic latched in
                        // A_IDLE.
                        cmd_adr_a <= in_adr_q;
                        cmd_dat_a <= in_dat_w_q;
                        cmd_sel_a <= in_sel_q;
                        cmd_we_a  <= in_we_q;
                        req_tgl_a <= ~req_tgl_a;
                        // Clear the previous response error as this new
                        // transaction starts, so the A_ACK response driven by
                        // `s_ack & resp_err_a` can only report THIS transaction
                        // (A_WAIT overwrites it from resp_err_b before A_ACK).
                        resp_err_a <= 1'b0;
                        a_state   <= A_WAIT;
                    end
                end

                A_WAIT: begin
                    if (b_reset_event_a) begin
                        // Bounded reset-during-operation recovery. Domain B
                        // was reset while this request was in flight; its held
                        // response and its acknowledge toggle are gone, so the
                        // normal edge can never arrive.  Abandon the request
                        // with an explicit error (ack + err) so the source
                        // master is released instead of waiting forever.  The
                        // B-side warm-up logic (below) ensures B does not replay
                        // this abandoned command when it leaves reset.
                        s_dat_r  <= 32'b0;
                        resp_err_a <= 1'b1;
                        a_state  <= A_ACK;
                    end else if (ack_sync2_a != ack_seen_a) begin
                        ack_seen_a <= ack_sync2_a;
                        // B held this word stable since it toggled the ack.
                        s_dat_r    <= resp_dat_b;
                        resp_err_a <= resp_err_b;
                        a_state    <= A_ACK;
                    end
                end

                A_ACK: begin
                    // Exactly one cycle of s_ack. Unconditionally
                    // return to A_IDLE so the next command is sampled only after
                    // the frontend has advanced its address/data index off the
                    // ack edge.  If the master is still requesting (held `cyc`),
                    // A_IDLE re-arms and issues the next beat on the following
                    // cycle; if it has dropped `cyc`, A_IDLE simply waits.
                    a_state <= A_IDLE;
                end

                default: a_state <= A_IDLE;
            endcase
        end
    end

    // ------------------------------------------------------------------
    // Domain B: request-edge detect, held command register, WB master FSM,
    // held response register, acknowledge toggle.
    // ------------------------------------------------------------------
    localparam [1:0] B_IDLE = 2'd0;
    localparam [1:0] B_ACT  = 2'd1;

    reg [1:0]        b_state;
    reg [ADDR_W-1:0] cmd_adr_b;
    reg [31:0]       cmd_dat_b;
    reg [3:0]        cmd_sel_b;
    reg              cmd_we_b;
    (* syn_preserve = 1, syn_keep = 1 *) reg        req_sync1_b;
    (* syn_preserve = 1, syn_keep = 1 *) reg        req_sync2_b;
    reg              req_seen_b;
    reg              ack_tgl_b;
    reg [31:0]       resp_dat_b;
    reg              resp_err_b;
    (* syn_preserve = 1, syn_keep = 1 *) reg [1:0]  a_rst_sync_b;
    reg        [1:0] b_warm_b;

    wire b_req_edge   = (req_sync2_b != req_seen_b);
    // Armed only after the request/reset synchronizers have settled post-reset.
    wire b_edge_armed = (b_warm_b == 2'b11);
    // B-domain armed level, crossed into A. Once b_edge_armed is high
    // it stays high until the next B reset, so it is a stable level that the
    // A-side 2-FF chain can sample safely.
    wire b_armed_b    = b_edge_armed;

    // Synchronize the A-domain request toggle and A reset into B.
    // NOTE: req_seen_b is reset/updated only in the B FSM block below (single
    // driver); it is intentionally not touched here.
    always @(posedge clk_b or negedge rst_n_b) begin
        if (!rst_n_b) begin
            req_sync1_b  <= 1'b0;
            req_sync2_b  <= 1'b0;
            a_rst_sync_b <= 2'b00;
        end else begin
            req_sync1_b  <= req_tgl_a;
            req_sync2_b  <= req_sync1_b;
            a_rst_sync_b <= {a_rst_sync_b[0], rst_n_a};
        end
    end

    // B-domain warm-up counter.  A B-only reset clears req_seen_b while the
    // A-side request toggle may still be at 1; without this guard the first
    // synchronized '1' after reset looks like a fresh edge and B replays the
    // command A abandoned during the reset.  Hold edge detection off until both
    // synchronizers have passed their first two stages, then re-baseline
    // req_seen_b to the settled request level.
    always @(posedge clk_b or negedge rst_n_b) begin
        if (!rst_n_b)
            b_warm_b <= 2'b00;
        else if (!b_edge_armed)
            b_warm_b <= b_warm_b + 1'b1;
    end

    always @(posedge clk_b or negedge rst_n_b) begin
        if (!rst_n_b) begin
            b_state    <= B_IDLE;
            cmd_adr_b  <= {ADDR_W{1'b0}};
            cmd_dat_b  <= 32'b0;
            cmd_sel_b  <= 4'b0;
            cmd_we_b   <= 1'b0;
            ack_tgl_b  <= 1'b0;
            resp_dat_b <= 32'b0;
            resp_err_b <= 1'b0;
            m_adr      <= {ADDR_W{1'b0}};
            m_dat_w    <= 32'b0;
            m_sel      <= 4'b0;
            m_cyc      <= 1'b0;
            m_stb      <= 1'b0;
            m_we       <= 1'b0;
        end else begin
            case (b_state)
                B_IDLE: begin
                    m_cyc <= 1'b0;
                    m_stb <= 1'b0;
                    if (!a_rst_sync_b[1] || !b_edge_armed) begin
                        // A is held in reset, or B has just left reset: track the
                        // request level so no stale/abandoned edge is latched.
                        req_seen_b <= req_sync2_b;
                    end else if (b_req_edge) begin
                        req_seen_b <= req_sync2_b;
                        cmd_adr_b  <= cmd_adr_a;
                        cmd_dat_b  <= cmd_dat_a;
                        cmd_sel_b  <= cmd_sel_a;
                        cmd_we_b   <= cmd_we_a;
                        // Drive the B-domain WB master from the held register.
                        m_adr      <= cmd_adr_a;
                        m_dat_w    <= cmd_dat_a;
                        m_sel      <= cmd_sel_a;
                        m_we       <= cmd_we_a;
                        m_cyc      <= 1'b1;
                        m_stb      <= 1'b1;
                        b_state    <= B_ACT;
                    end
                end

                B_ACT: begin
                    // A one-cycle HRESP=ERROR arrives as a one-cycle m_err pulse
                    // (wb_ahb_master maps m_hresp -> wb_err).  Treat it as a
                    // terminal response exactly like m_ack so a single-cycle
                    // error can never leave this FSM parked in B_ACT waiting for
                    // a second cycle (single-cycle errors cannot deadlock). The
                    // error is captured into the held response register and the
                    // acknowledge toggle is sent immediately, so domain A is
                    // released on the same handshake as a normal completion.
                    if (m_ack || m_err) begin
                        // Capture and hold the response for A to sample.
                        resp_dat_b <= m_dat_r;
                        resp_err_b <= m_err;
                        m_cyc      <= 1'b0;
                        m_stb      <= 1'b0;
                        ack_tgl_b  <= ~ack_tgl_b;
                        b_state    <= B_IDLE;
                    end
                end

                default: b_state <= B_IDLE;
            endcase
        end
    end

endmodule

`default_nettype wire
