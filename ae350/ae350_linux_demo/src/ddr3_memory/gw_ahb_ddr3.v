// Blocking AHB64 to native DDR3 x32, 1:4 bridge.
//
// Read/write line store: four 64-bit true-dual-port BSRAM arrays (16 DPB
// 16-bit blocks) hold a 256-bit line. Port A (ddr_clk) performs capture/fill
// writes and read/flush reads; port B (HCLK) provides the direct data-phase
// read, enabled only on the address-phase hit. The front-end serialization
// keeps every port-B read off port-A write cycles, satisfying the UG300
// same-address read/write prohibition structurally. The BSRAM arrays are
// depth-2 with the row = tag[0]; a fixed depth-1/constant-address array is
// constant-folded by synthesis and never infers a BSRAM, while the 2-row form
// preserves the 16-block/port/address-collision semantics. The arrays carry
// no reset; every consumer is valid/hit-gated.
//
// The read-line path captures a 32-byte read line in the DDR clock
// domain. A HCLK-side read-line hit returns the registered port-B output
// through the direct data-phase mux; non-hit paths use resp_data_h. The
// flush path issues the port-A read on the first flush cycle and gates
// native_write_en with a registered data-ready qualifier (+1 ddr cycle).
//
// AHB transfers are serialized one beat at a time. The request and response
// mailboxes are held stable while their toggle crosses the clock boundary.
//
// DRAIN_TIMEOUT_LIMIT bounds DDR_READ_DRAIN waiting for a late read or
// calibration recovery before the fail-closed sticky (drain_fail_closed_q) is
// set. While the sticky is 0, late-read/calibration exits keep same-edge
// priority; once the watchdog fires, the bridge stays fail-closed in
// DDR_READ_DRAIN until a dual reset (rst_n AND HRESETN both low) clears it.
// For DDR_WRITE_QUAR the same limit bounds how long the quarantine is reported
// before ddr_recover_event is raised; the write drains with its own payload or
// holds fail-stopped until a calibration bounce, and is never re-armed while
// half-issued. 0 disables the watchdog (negative control; the sticky then
// cannot be set from DDR_READ_DRAIN).
//
// PURGE_TIMEOUT_LIMIT implements bounded WRITE_QUAR controller purge and is
// disabled by default (0). The read-drain path never enters DDR_PURGE: a
// fired watchdog keeps the state fail-closed instead of purging. A purge drops
// DDR3_INIT -> ddr3_init_completed -> ae350_rstn, resetting the CPU and losing
// DDR contents; set nonzero only for the diagnostic escape.
//
// CDC chains use (* syn_preserve = 1, syn_keep = 1 *) on every 2-FF chain
// (the accepted GowinSynthesis 1.9.12.02 construct; no ASYNC_REG support).
// FE_QUAR drives a protocol-correct idle HREADY=1 and a two-cycle ERROR for
// any transfer presented while quarantined. The read-side barrel is written as
// four 8:1 pre-shift copies selected by registered offset controls.
// ---------------------------------------------------------------------------

module gw_ahb_ddr3_top #(
    parameter [20:0] INJ_HOLD_CYCLES = 21'd100_000,
    parameter [23:0] DRAIN_TIMEOUT_LIMIT = 24'h00ffff,
    // Bounded WRITE_QUAR purge is implemented below but disabled by default:
    // 0 means it never fires, so the first telemetry boot observes the true
    // bridge state without purging the controller. A purge would drop
    // DDR3_INIT -> ddr3_init_completed -> ae350_rstn, resetting the CPU and
    // losing DDR contents. Set nonzero (e.g. 24'hffffff) to enable the escape
    // only for diagnostic use.
    parameter [23:0] PURGE_TIMEOUT_LIMIT = 24'h000000,
    parameter [7:0]  PURGE_RESET_CYCLES  = 8'd64
)
(
    input   wire            DDR3_MEMORY_CLK,
    input   wire            DDR3_CLK_IN,
    input   wire            DDR3_RSTN,
    input   wire            DDR3_LOCK,
    output  wire            DDR3_STOP,
    output  wire            DDR3_INIT,
    output  wire    [2:0]   DDR3_BANK,
    output  wire            DDR3_CS_N,
    output  wire            DDR3_RAS_N,
    output  wire            DDR3_CAS_N,
    output  wire            DDR3_WE_N,
    output  wire            DDR3_CK,
    output  wire            DDR3_CK_N,
    output  wire            DDR3_CKE,
    output  wire            DDR3_RESET_N,
    output  wire            DDR3_ODT,
    output  wire    [14:0]  DDR3_ADDR,
    output  wire    [3:0]   DDR3_DM,
    inout   wire    [31:0]  DDR3_DQ,
    inout   wire    [3:0]   DDR3_DQS,
    inout   wire    [3:0]   DDR3_DQS_N,
    input   wire            HCLK,
    input   wire            HRESETN,
    input   wire    [31:0]  HADDR,
    input   wire    [2:0]   HSIZE,
    input   wire            HWRITE,
    input   wire    [1:0]   HTRANS,
    input   wire    [2:0]   HBURST,
    input   wire    [63:0]  HWDATA,
    output  wire            HREADY_O,
    output  wire            HRESP,
    output  wire    [63:0]  HRDATA,
    // Recovery telemetry: HCLK-domain level, high from the first bounded
    // DRAIN/QUAR escape until reset. Leave unconnected, or route it to a
    // status register/GPIO, in the integrator's top.
    input   wire            rd_line_en,
    output  wire            rd_line_hit_tgl,
    output  wire            ddr_recover_event,
    // Readiness/quarantine telemetry taps (new). ddr_ready_h2/ddr_blocked_h2/
    // fe_quarantine are HCLK-domain levels; hreset_d2 is the ddr_clk-domain
    // reset synchronizer. The observer applies its own 2-FF.
    output  wire            dbg_ddr_ready_h2,
    output  wire            dbg_ddr_blocked_h2,
    output  wire            dbg_fe_quarantine,
    output  wire            dbg_hreset_d2,
    // Instrumentation taps (observation-only).
    // fe/rd_line/native outputs are pre-synchronized HCLK-domain levels;
    // ev_* is the ddr_clk-domain 1-deep mailbox (word stable until ack).
    output  wire [6:0]      dbg_fe_state_oh,
    output  wire [7:0]      dbg_ddr_state_oh,
    output  wire            dbg_rd_line_valid_h,
    output  wire [25:0]     dbg_rd_line_tag_h,
    output  wire            dbg_native_cmd_en,
    output  wire            dbg_native_cmd_ready,
    output  wire            dbg_native_write_en,
    output  wire            dbg_native_write_ready,
    output  wire            dbg_native_read_valid,
    output  wire [63:0]     dbg_ev_word,
    output  wire            dbg_ev_tgl,
    output  wire            dbg_ev_drop_tgl,
    input   wire            dbg_ev_ack_tgl
);

    // Fault-injection tap and reset hold. All logic is in the HCLK domain;
    // the module is passive and its outputs are neutral while it is disabled,
    // so the wrapper interface and bridge equations are unchanged when no
    // injection is armed.
    wire inj_block_cmd;
    wire inj_drop_resp;
    wire inj_hold_ddr3_rstn;
    wire inj_block_consume_tgl;
    wire inj_drop_consume_tgl;
    wire ddr3_rstn_gated = DDR3_RSTN & ~inj_hold_ddr3_rstn;

    b4_fault_injection #(
        .INJ_HOLD_CYCLES (INJ_HOLD_CYCLES)
    ) u_b4_fault_injection
    (
        .clk                (HCLK),
        .rst_n              (HRESETN),
        .ddr_rst_n          (ddr3_rstn_gated),
        .haddr              (HADDR),
        .hsize              (HSIZE),
        .htrans             (HTRANS),
        .hwrite             (HWRITE),
        .hready             (HREADY_O),
        .hwdata             (HWDATA),
        .block_consume_tgl  (inj_block_consume_tgl),
        .drop_consume_tgl   (inj_drop_consume_tgl),
        .block_cmd          (inj_block_cmd),
        .drop_resp          (inj_drop_resp),
        .hold_ddr3_rstn     (inj_hold_ddr3_rstn)
    );

    gw_ahb_ddr3 #(
        .DRAIN_TIMEOUT_LIMIT (DRAIN_TIMEOUT_LIMIT),
        .PURGE_TIMEOUT_LIMIT (PURGE_TIMEOUT_LIMIT),
        .PURGE_RESET_CYCLES  (PURGE_RESET_CYCLES)
    ) u_gw_ahb_ddr3
    (
        .memory_clk          (DDR3_MEMORY_CLK),
        .pll_lock            (DDR3_LOCK),
        .pll_stop            (DDR3_STOP),
        .rst_n               (ddr3_rstn_gated),
        .ddr_clk_in          (DDR3_CLK_IN),
        .init_calib_complete (DDR3_INIT),
        .ddr_addr            (DDR3_ADDR),
        .ddr_ba              (DDR3_BANK),
        .ddr_cs_n            (DDR3_CS_N),
        .ddr_ras_n           (DDR3_RAS_N),
        .ddr_cas_n           (DDR3_CAS_N),
        .ddr_we_n            (DDR3_WE_N),
        .ddr_ck              (DDR3_CK),
        .ddr_ck_n            (DDR3_CK_N),
        .ddr_cke             (DDR3_CKE),
        .ddr_dm              (DDR3_DM),
        .ddr_dq              (DDR3_DQ),
        .ddr_dqs             (DDR3_DQS),
        .ddr_dqs_n           (DDR3_DQS_N),
        .ddr_reset_n         (DDR3_RESET_N),
        .ddr_odt             (DDR3_ODT),
        .HCLK                (HCLK),
        .HRESETN             (HRESETN),
        .HREADY              (1'b1),
        .HSEL                (1'b1),
        .HADDR               (HADDR),
        .HSIZE               (HSIZE),
        .HWRITE              (HWRITE),
        .HTRANS              (HTRANS),
        .HBURST              (HBURST),
        .HWDATA              (HWDATA),
        .HREADY_O            (HREADY_O),
        .HRESP               (HRESP),
        .HRDATA              (HRDATA),
        .inj_block_cmd       (inj_block_cmd),
        .inj_drop_resp       (inj_drop_resp),
        .inj_block_consume_tgl (inj_block_consume_tgl),
        .inj_drop_consume_tgl  (inj_drop_consume_tgl),
        .rd_line_en          (rd_line_en),
        .rd_line_hit_tgl     (rd_line_hit_tgl),
        .ddr_recover_event   (ddr_recover_event),
        .dbg_ddr_ready_h2    (dbg_ddr_ready_h2),
        .dbg_ddr_blocked_h2  (dbg_ddr_blocked_h2),
        .dbg_fe_quarantine   (dbg_fe_quarantine),
        .dbg_hreset_d2       (dbg_hreset_d2),
        .dbg_fe_state_oh     (dbg_fe_state_oh),
        .dbg_ddr_state_oh    (dbg_ddr_state_oh),
        .dbg_rd_line_valid_h (dbg_rd_line_valid_h),
        .dbg_rd_line_tag_h   (dbg_rd_line_tag_h),
        .dbg_native_cmd_en   (dbg_native_cmd_en),
        .dbg_native_cmd_ready (dbg_native_cmd_ready),
        .dbg_native_write_en (dbg_native_write_en),
        .dbg_native_write_ready (dbg_native_write_ready),
        .dbg_native_read_valid (dbg_native_read_valid),
        .dbg_ev_word         (dbg_ev_word),
        .dbg_ev_tgl          (dbg_ev_tgl),
        .dbg_ev_drop_tgl     (dbg_ev_drop_tgl),
        .dbg_ev_ack_tgl      (dbg_ev_ack_tgl)
    );
endmodule


module gw_ahb_ddr3 #(
    // Number of ddr_clk cycles DDR_READ_DRAIN may wait for a late read or
    // calibration recovery before the fail-closed sticky (drain_fail_closed_q)
    // is set. While the sticky is 0, late-read/calibration exits keep same-edge
    // priority; once the watchdog fires, the bridge stays fail-closed in
    // DDR_READ_DRAIN until a dual reset (rst_n AND HRESETN both low) clears
    // the sticky. For DDR_WRITE_QUAR the same limit bounds how long the
    // quarantine is reported before ddr_recover_event is raised; the write is
    // still drained with its own payload or held fail-stopped until a
    // calibration bounce, and is never re-armed while half-issued. 0 disables
    // the watchdog (negative control; the sticky can then never be set from
    // DDR_READ_DRAIN).
    parameter [23:0] DRAIN_TIMEOUT_LIMIT = 24'h00ffff,
    // Bounded WRITE_QUAR purge remains disabled by default: 0 means it never
    // fires. The read-drain path never enters DDR_PURGE (a fired watchdog keeps
    // the state fail-closed instead of purging), so a nonzero value would only
    // affect the write-quarantine path; keep this parameter 0 for normal use.
    parameter [23:0] PURGE_TIMEOUT_LIMIT = 24'h000000,
    parameter [7:0]  PURGE_RESET_CYCLES  = 8'd64,
    // Write-assembly control: 0 = normal local write completion,
    // 1 = closing/flush-triggering write beats wait for the line backend ack
    // (response-serialized control mode; same storage/handoff/FIFO).
    parameter integer C_A_RESPONSE_SERIALIZED = 0
)
(
    input                       memory_clk,
    input                       pll_lock,
    output                      pll_stop,
    input                       rst_n,
    input                       ddr_clk_in,
    output                      init_calib_complete,
    output             [2:0]    ddr_ba,
    output                      ddr_cs_n,
    output                      ddr_ras_n,
    output                      ddr_cas_n,
    output                      ddr_we_n,
    output                      ddr_ck,
    output                      ddr_ck_n,
    output                      ddr_cke,
    output                      ddr_odt,
    output                      ddr_reset_n,
    output             [14:0]   ddr_addr,
    output             [3:0]    ddr_dm,
    inout              [31:0]   ddr_dq,
    inout              [3:0]    ddr_dqs,
    inout              [3:0]    ddr_dqs_n,
    input                       HCLK,
    input                       HRESETN,
    input                       HREADY,
    input                       HSEL,
    input              [31:0]   HADDR,
    input               [2:0]   HSIZE,
    input                       HWRITE,
    input               [1:0]   HTRANS,
    input               [2:0]   HBURST,
    input              [63:0]   HWDATA,
    output                      HREADY_O,
    output                      HRESP,
    output             [63:0]   HRDATA,
    input                       inj_block_cmd,
    input                       inj_drop_resp,
    output                      inj_block_consume_tgl,
    output                      inj_drop_consume_tgl,
    input                       rd_line_en,
    output                      rd_line_hit_tgl,
    // Recovery telemetry: sticky HCLK-domain level, set by any bounded DRAIN/QUAR
    // escape. See the header banner.
    output wire                 ddr_recover_event,
    // Readiness/quarantine telemetry taps (new). HCLK domain except
    // dbg_hreset_d2 (ddr_clk domain).
    output wire                 dbg_ddr_ready_h2,
    output wire                 dbg_ddr_blocked_h2,
    output wire                 dbg_fe_quarantine,
    output wire                 dbg_hreset_d2,
    // Instrumentation taps (observation-only). Level taps are
    // pre-synchronized into HCLK here (2-FF per bit); the event mailbox is
    // ddr_clk-domain with a consume-ack back-channel.
    output wire [6:0]           dbg_fe_state_oh,
    output wire [7:0]           dbg_ddr_state_oh,
    output wire                 dbg_rd_line_valid_h,
    output wire [25:0]          dbg_rd_line_tag_h,
    output wire                 dbg_native_cmd_en,
    output wire                 dbg_native_cmd_ready,
    output wire                 dbg_native_write_en,
    output wire                 dbg_native_write_ready,
    output wire                 dbg_native_read_valid,
    output wire [63:0]          dbg_ev_word,
    output wire                 dbg_ev_tgl,
    output wire                 dbg_ev_drop_tgl,
    input  wire                 dbg_ev_ack_tgl
);

    localparam [2:0] FE_READY       = 3'd0;
    localparam [2:0] FE_WRITE_DATA  = 3'd1;
    localparam [2:0] FE_WAIT_READY  = 3'd2;
    localparam [2:0] FE_WAIT_RESP   = 3'd3;
    localparam [2:0] FE_ERROR_FIRST = 3'd4;
    localparam [2:0] FE_ERROR_LAST  = 3'd5;
    localparam [2:0] FE_QUAR        = 3'd6;
    localparam [2:0] FE_READ_HOLD   = 3'd7;

    localparam [23:0] FE_TIMEOUT_LIMIT = 24'hffffff;
    localparam [23:0] LINE_TIMEOUT_LIMIT = 24'h0000ff;

    // HCLK write-assembly slot / handoff state.
    localparam [1:0] CA_SLOT_FREE     = 2'd0;
    localparam [1:0] CA_SLOT_OPEN     = 2'd1;
    localparam [1:0] CA_SLOT_CLOSED   = 2'd2;
    localparam [1:0] CA_SLOT_INFLIGHT = 2'd3;
    localparam [1:0] CA_SEND_IDLE     = 2'd0;
    localparam [1:0] CA_SEND_SETUP    = 2'd1;
    localparam [1:0] CA_SEND_WAITACK  = 2'd2;
    localparam [2:0] CA_WR_IDLE       = 3'd0;
    localparam [2:0] CA_WR_CMD        = 3'd1;
    localparam [2:0] CA_WR_DATA       = 3'd2;
    localparam [2:0] CA_WR_QUAR       = 3'd3;

    // Populated DDR window on this board: two 512 MiB devices, 1 GiB total,
    // based at 0x0000_0000 (vendor BSP DDRMEM_BASE). The generated 29-bit
    // command address in 4-byte units can represent 2 GiB, so byte addresses
    // outside this window would otherwise alias into populated DDR. This is a
    // transport guard, not a DDR capacity claim.
    localparam [31:0] DDR_WINDOW_BYTES = 32'h4000_0000;

    localparam [2:0] DDR_REARM      = 3'd0;
    localparam [2:0] DDR_IDLE       = 3'd1;
    localparam [2:0] DDR_WRITE_WAIT = 3'd2;
    localparam [2:0] DDR_READ_CMD   = 3'd3;
    localparam [2:0] DDR_READ_WAIT  = 3'd4;
    localparam [2:0] DDR_READ_DRAIN = 3'd5;
    localparam [2:0] DDR_WRITE_QUAR = 3'd6;
    localparam [2:0] DDR_PURGE      = 3'd7;

    reg [2:0]  fe_state;
    reg        req_toggle_h;
    reg [31:0] req_addr_h;
    reg [2:0]  req_size_h;
    reg        req_write_h;
    reg [63:0] req_wdata_h;
    reg [23:0] fe_timeout_count;
    reg        fe_quarantine;
    reg        abort_toggle_h;
    (* syn_preserve = 1, syn_keep = 1 *) reg abort_ack_h1;
    (* syn_preserve = 1, syn_keep = 1 *) reg abort_ack_h2;
    reg        fe_abort_wait_ack;
    reg        abort_ack_d = 1'b0;

    reg        resp_toggle_d = 1'b0;
    reg [63:0] resp_data_d = 64'd0;
    // The line-hit response flag. The DDR side delivers the raw quarter
    // word; the HCLK side applies the lane mask (byte-exact equivalence).
    reg        resp_line_d = 1'b0;
    reg        resp_error_d = 1'b0;
    (* syn_preserve = 1, syn_keep = 1 *) reg resp_toggle_h1;
    (* syn_preserve = 1, syn_keep = 1 *) reg resp_toggle_h2;
    reg        resp_toggle_seen_h;
    reg [63:0] resp_data_h;
    // Read-hit data-phase controls (registered from the address phase).
    reg        m1_hit_q;
    reg [1:0]  m1_word_q;
    reg [2:0]  m1_off_q;
    reg [2:0]  m1_size_q;
    // HCLK-side quasi-static read-line mirror. The 256-bit data stays in
    // the DDR-domain read-line registers; this only mirrors the tag/valid so
    // a HCLK hit can return without a request/response CDC round trip.
    (* syn_preserve = 1, syn_keep = 1 *) reg rd_line_en_h1;
    (* syn_preserve = 1, syn_keep = 1 *) reg rd_line_en_h2;
    reg [25:0] rd_line_tag_h;
    reg        rd_line_valid_h;
    (* syn_preserve = 1, syn_keep = 1 *) reg init_calib_h1;
    (* syn_preserve = 1, syn_keep = 1 *) reg init_calib_h2;
    (* syn_preserve = 1, syn_keep = 1 *) reg rd_line_valid_d_h1;
    (* syn_preserve = 1, syn_keep = 1 *) reg rd_line_valid_d_h2;
    reg        dq_recover_h_seen;
    (* syn_preserve = 1, syn_keep = 1 *) reg ddr_ready_h1;
    (* syn_preserve = 1, syn_keep = 1 *) reg ddr_ready_h2;
    reg        ddr_ready_ever_h;
    reg        ddr_ready_d = 1'b0;
    (* syn_preserve = 1, syn_keep = 1 *) reg ddr_blocked_h1;
    (* syn_preserve = 1, syn_keep = 1 *) reg ddr_blocked_h2;
    reg        ddr_blocked_d = 1'b0;
    // Recovery-event crossing into HCLK (2 FF, attributes applied).
    (* syn_preserve = 1, syn_keep = 1 *) reg dq_recover_h1;
    (* syn_preserve = 1, syn_keep = 1 *) reg dq_recover_h2;

    wire ahb_transfer = HSEL && HREADY && HTRANS[1];
    wire [5:0] ahb_transfer_bytes =
        (HSIZE <= 3'd3) ? (6'd1 << HSIZE) : 6'd0;
    wire [31:0] ahb_alignment_mask =
        (HSIZE <= 3'd3) ? ((32'd1 << HSIZE) - 32'd1) : 32'hffff_ffff;
    wire ahb_size_ok = HSIZE <= 3'd3;
    wire ahb_alignment_ok = (HADDR & ahb_alignment_mask) == 32'b0;
    wire ahb_lane_ok =
        ({3'b0, HADDR[2:0]} + ahb_transfer_bytes) <= 6'd8;
    wire ahb_native_word_ok =
        ({1'b0, HADDR[4:0]} + ahb_transfer_bytes) <= 6'd32;
    wire ahb_addr_in_window = HADDR < DDR_WINDOW_BYTES;
    wire ahb_request_ok = ahb_size_ok && ahb_alignment_ok &&
                          ahb_lane_ok && ahb_native_word_ok &&
                          ahb_addr_in_window;

    // The line-hit lane-aligned transfer mask (HCLK side; the DDR side
    // delivers the raw quarter word). Equivalent to ((W>>a)&M)<<a.
    wire [63:0] line_read_mask_h =
        (64'hffff_ffff_ffff_ffff >> ((6'd8 - (6'd1 << req_size_h)) * 8))
        << (req_addr_h[2:0] * 8);

    wire resp_event_h = resp_toggle_h2 != resp_toggle_seen_h;

    // While FE_QUAR has no transfer presented it must return the
    // protocol-correct idle response HREADY=1 / HRESP=0 (the original held
    // HREADY=0, so a master that only advances when HREADY=1 could never
    // present the transfer that clears quarantine). A transfer presented in
    // FE_QUAR is answered with the FIRST beat of a two-cycle AHB ERROR
    // (HRESP=1, HREADY=0) in the same cycle, then FE_ERROR_LAST completes it;
    // it therefore cannot complete as a false OK with stale HRDATA.
    wire fe_quar_transfer = (fe_state == FE_QUAR) && ahb_transfer;

    assign HREADY_O = (fe_state == FE_READY) ||
                      (fe_state == FE_ERROR_LAST) ||
                      ((fe_state == FE_QUAR) && !ahb_transfer) ||
                      ca_wr_hready_comb;
    assign HRESP    = (fe_state == FE_ERROR_FIRST) ||
                      (fe_state == FE_ERROR_LAST) ||
                      fe_quar_transfer;
    // The line-hit path returns the registered port-B BSRAM output through the
    // direct data-phase mux; every other path keeps resp_data_h.
    assign HRDATA   = m1_hit_q ? m1_read_data : resp_data_h;

    // Recovery report: sticky level in the HCLK domain (2 FF from dq_recover_d).
    assign ddr_recover_event = dq_recover_h2;

    // Readiness/quarantine telemetry taps (new).
    assign dbg_ddr_ready_h2   = ddr_ready_h2;
    assign dbg_ddr_blocked_h2 = ddr_blocked_h2;
    assign dbg_fe_quarantine  = fe_quarantine;

    // The write address/control phase is accepted first. HWDATA is captured
    // in the following phase, then the complete request crosses to DDR.
    always @(posedge HCLK or negedge HRESETN) begin
        if (!HRESETN) begin
            fe_state           <= FE_READY;
            req_toggle_h       <= 1'b0;
            req_addr_h         <= 32'b0;
            req_size_h         <= 3'b0;
            req_write_h        <= 1'b0;
            req_wdata_h        <= 64'b0;
            fe_timeout_count   <= 24'b0;
            fe_quarantine      <= 1'b0;
            abort_toggle_h     <= 1'b0;
            abort_ack_h1       <= 1'b0;
            abort_ack_h2       <= 1'b0;
            fe_abort_wait_ack   <= 1'b0;
            resp_toggle_h1     <= 1'b0;
            resp_toggle_h2     <= 1'b0;
            resp_toggle_seen_h <= 1'b0;
            resp_data_h        <= 64'b0;
            m1_hit_q           <= 1'b0;
            m1_word_q          <= 2'b0;
            m1_off_q           <= 3'b0;
            m1_size_q          <= 3'b0;
            rd_line_en_h1      <= 1'b0;
            rd_line_en_h2      <= 1'b0;
            rd_line_tag_h      <= 26'b0;
            rd_line_valid_h    <= 1'b0;
            init_calib_h1      <= 1'b0;
            init_calib_h2      <= 1'b0;
            rd_line_valid_d_h1 <= 1'b0;
            rd_line_valid_d_h2 <= 1'b0;
            dq_recover_h_seen  <= 1'b0;
            ddr_ready_h1       <= 1'b0;
            ddr_ready_h2       <= 1'b0;
            ddr_ready_ever_h   <= 1'b0;
            ddr_blocked_h1     <= 1'b0;
            ddr_blocked_h2     <= 1'b0;
            dq_recover_h1      <= 1'b0;
            dq_recover_h2      <= 1'b0;
            ca_wr_held_q       <= 1'b0;
            ca_wr_hold_mask_q  <= 2'b00;
        end
        else begin
            rd_line_en_h1 <= rd_line_en;
            rd_line_en_h2 <= rd_line_en_h1;
            init_calib_h1 <= init_calib_complete;
            init_calib_h2 <= init_calib_h1;
            rd_line_valid_d_h1 <= rd_line_valid_d;
            rd_line_valid_d_h2 <= rd_line_valid_d_h1;
            // Disable, DDR reset/calibration loss, FE error/quarantine, or a
            // recovery event invalidates the HCLK mirror. A one-shot edge is
            // used for the sticky recovery level so later fills can re-arm it.
            if (!rd_line_en_h2 || !init_calib_h2 ||
                (fe_state == FE_ERROR_FIRST) || (fe_state == FE_ERROR_LAST) ||
                (fe_state == FE_QUAR) || fe_quarantine ||
                (dq_recover_h2 && !dq_recover_h_seen))
                rd_line_valid_h <= 1'b0;
            dq_recover_h_seen <= dq_recover_h2;
            resp_toggle_h1 <= resp_toggle_d;
            resp_toggle_h2 <= resp_toggle_h1;
            abort_ack_h1   <= abort_ack_d;
            abort_ack_h2   <= abort_ack_h1;
            ddr_ready_h1   <= ddr_ready_d;
            ddr_ready_h2   <= ddr_ready_h1;
            ddr_blocked_h1 <= ddr_blocked_d;
            ddr_blocked_h2 <= ddr_blocked_h1;
            dq_recover_h1  <= dq_recover_d;
            dq_recover_h2  <= dq_recover_h1;

            if (ddr_ready_h2)
                ddr_ready_ever_h <= 1'b1;

            if (fe_state != FE_WAIT_READY && fe_state != FE_WAIT_RESP &&
                fe_state != FE_WRITE_DATA && fe_state != FE_READ_HOLD)
                fe_timeout_count <= 24'b0;

            if (resp_event_h && fe_state != FE_WAIT_RESP)
                resp_toggle_seen_h <= resp_toggle_h2;

            case (fe_state)
                FE_READY: begin
                    if (ahb_transfer) begin
                        req_addr_h  <= HADDR;
                        req_size_h  <= HSIZE;
                        req_write_h <= HWRITE;
                        resp_data_h <= 64'b0;
                        // Read-hit data-phase controls: registered from the
                        // address phase; the port-B BSRAM read is issued on
                        // this same edge when hclk_read_line_hit is true.
                        m1_word_q <= HADDR[4:3];
                        m1_off_q  <= HADDR[2:0];
                        m1_size_q <= HSIZE;
                        m1_hit_q  <= hclk_read_line_hit && !ca_any_writes_pending;
                        if (HWRITE) begin
                            rd_line_valid_h <= 1'b0;
                            fe_timeout_count <= 24'b0;
                            ca_wr_held_q <= 1'b0;
                            ca_wr_hold_mask_q <= 2'b00;
                            fe_state <= FE_WRITE_DATA;
                        end
                        else if (!ahb_request_ok) begin
                            fe_state <= FE_ERROR_FIRST;
                            fe_quarantine <= 1'b0;
                        end
                        else if (ca_any_writes_pending) begin
                            // Order the read behind all older write lines.
                            fe_timeout_count <= 24'b0;
                            fe_state <= FE_READ_HOLD;
                        end
                        else if (hclk_read_line_hit) begin
                            // No resp_data_h load; the BSRAM port-B
                            // output plus the registered controls above feed
                            // the direct data-phase HRDATA mux.
                            fe_timeout_count <= 24'b0;
                        end
                        else if (ddr_ready_h2) begin
                            req_toggle_h <= ~req_toggle_h;
                            fe_timeout_count <= 24'b0;
                            fe_state     <= FE_WAIT_RESP;
                        end
                        else if (ddr_ready_ever_h || ddr_blocked_h2) begin
                            fe_state <= FE_ERROR_FIRST;
                            fe_quarantine <= 1'b0;
                        end
                        else begin
                            fe_timeout_count <= 24'b0;
                            fe_state <= FE_WAIT_READY;
                        end
                    end
                end

                FE_WRITE_DATA: begin
                    if (HREADY) begin
                        fe_state <= fe_state;
                        if (!ca_req_valid) begin
                            fe_state <= FE_ERROR_FIRST;
                            fe_quarantine <= 1'b0;
                            ca_wr_held_q <= 1'b0;
                            ca_wr_hold_mask_q <= 2'b00;
                            fe_timeout_count <= 24'b0;
                        end
                        else if (ca_wr_held_q) begin
                            if (ca_wr_hold_done && ca_wr_cond_ok) begin
                                ca_wr_held_q <= 1'b0;
                                ca_wr_hold_mask_q <= 2'b00;
                                fe_timeout_count <= 24'b0;
                                if (ahb_transfer) begin
                                    req_addr_h <= HADDR;
                                    req_size_h <= HSIZE;
                                    req_write_h <= HWRITE;
                                    resp_data_h <= 64'b0;
                                    m1_word_q <= HADDR[4:3];
                                    m1_off_q  <= HADDR[2:0];
                                    m1_size_q <= HSIZE;
                                    m1_hit_q  <= 1'b0;
                                    if (HWRITE) begin
                                        rd_line_valid_h <= 1'b0;
                                        fe_state <= FE_WRITE_DATA;
                                    end
                                    else if (!ahb_request_ok) begin
                                        fe_state <= FE_ERROR_FIRST;
                                        fe_quarantine <= 1'b0;
                                    end
                                    else begin
                                        fe_state <= FE_READ_HOLD;
                                    end
                                end
                                else begin
                                    fe_state <= FE_READY;
                                end
                            end
                            else if ((!ca_wr_cond_ok &&
                                      (ddr_ready_ever_h || ddr_blocked_h2)) ||
                                     (fe_timeout_count == FE_TIMEOUT_LIMIT)) begin
                                fe_state <= FE_ERROR_FIRST;
                                fe_quarantine <= 1'b1;
                                ca_wr_held_q <= 1'b0;
                                ca_wr_hold_mask_q <= 2'b00;
                                fe_timeout_count <= 24'b0;
                            end
                            else begin
                                if (!(ca_wr_hold_done && ca_wr_cond_ok))
                                    fe_timeout_count <= fe_timeout_count + 1'b1;
                            end
                        end
                        else if (!ca_wr_cond_ok) begin
                            if (ddr_ready_ever_h || ddr_blocked_h2) begin
                                fe_state <= FE_ERROR_FIRST;
                                fe_quarantine <= 1'b1;
                                fe_timeout_count <= 24'b0;
                            end
                            else if (fe_timeout_count == FE_TIMEOUT_LIMIT) begin
                                fe_state <= FE_ERROR_FIRST;
                                fe_quarantine <= 1'b1;
                                fe_timeout_count <= 24'b0;
                            end
                            else begin
                                fe_timeout_count <= fe_timeout_count + 1'b1;
                            end
                        end
                        else if (!ca_can_capture) begin
                            if (fe_timeout_count == FE_TIMEOUT_LIMIT) begin
                                fe_state <= FE_ERROR_FIRST;
                                fe_quarantine <= 1'b1;
                                fe_timeout_count <= 24'b0;
                            end
                            else begin
                                fe_timeout_count <= fe_timeout_count + 1'b1;
                            end
                        end
                        else begin
                            // ca_wr_capture_fire is true this edge.
                            if ((C_A_RESPONSE_SERIALIZED != 0) && ca_flush_trigger) begin
                                ca_wr_held_q <= 1'b1;
                                ca_wr_hold_mask_q <= ca_close_mask_now;
                                fe_timeout_count <= 24'b0;
                            end
                            else begin
                                fe_timeout_count <= 24'b0;
                                ca_wr_held_q <= 1'b0;
                                ca_wr_hold_mask_q <= 2'b00;
                                if (ahb_transfer) begin
                                    req_addr_h <= HADDR;
                                    req_size_h <= HSIZE;
                                    req_write_h <= HWRITE;
                                    resp_data_h <= 64'b0;
                                    m1_word_q <= HADDR[4:3];
                                    m1_off_q  <= HADDR[2:0];
                                    m1_size_q <= HSIZE;
                                    m1_hit_q  <= 1'b0;
                                    if (HWRITE) begin
                                        rd_line_valid_h <= 1'b0;
                                        fe_state <= FE_WRITE_DATA;
                                    end
                                    else if (!ahb_request_ok) begin
                                        fe_state <= FE_ERROR_FIRST;
                                        fe_quarantine <= 1'b0;
                                    end
                                    else begin
                                        fe_state <= FE_READ_HOLD;
                                    end
                                end
                                else begin
                                    fe_state <= FE_READY;
                                end
                            end
                        end
                    end
                end

                FE_READ_HOLD: begin
                    if (!ddr_ready_h2) begin
                        if (ddr_ready_ever_h || ddr_blocked_h2) begin
                            fe_state <= FE_ERROR_FIRST;
                            fe_quarantine <= 1'b1;
                            fe_timeout_count <= 24'b0;
                        end
                        else if (fe_timeout_count == FE_TIMEOUT_LIMIT) begin
                            fe_state <= FE_ERROR_FIRST;
                            fe_quarantine <= 1'b1;
                            fe_timeout_count <= 24'b0;
                        end
                        else begin
                            fe_timeout_count <= fe_timeout_count + 1'b1;
                        end
                    end
                    else if (!ca_any_writes_pending) begin
                        req_toggle_h <= ~req_toggle_h;
                        fe_timeout_count <= 24'b0;
                        fe_state <= FE_WAIT_RESP;
                    end
                    else if (fe_timeout_count == FE_TIMEOUT_LIMIT) begin
                        fe_state <= FE_ERROR_FIRST;
                        fe_quarantine <= 1'b1;
                        fe_timeout_count <= 24'b0;
                    end
                    else begin
                        fe_timeout_count <= fe_timeout_count + 1'b1;
                    end
                end

                FE_WAIT_READY: begin
                    if (ddr_ready_h2) begin
                        req_toggle_h <= ~req_toggle_h;
                        fe_timeout_count <= 24'b0;
                        fe_state     <= FE_WAIT_RESP;
                    end
                    else if (ddr_ready_ever_h || ddr_blocked_h2)
                        begin
                        fe_state <= FE_ERROR_FIRST;
                        fe_quarantine <= 1'b0;
                        end
                    else if (fe_timeout_count == FE_TIMEOUT_LIMIT) begin
                        fe_state <= FE_ERROR_FIRST;
                        fe_quarantine <= 1'b0;
                    end
                    else begin
                        fe_timeout_count <= fe_timeout_count + 1'b1;
                    end
                end

                FE_WAIT_RESP: begin
                    if (!ddr_ready_h2 &&
                        (ddr_ready_ever_h || ddr_blocked_h2)) begin
                        fe_state <= FE_ERROR_FIRST;
                        fe_quarantine <= 1'b1;
                    end
                    else if (resp_event_h) begin
                        resp_toggle_seen_h <= resp_toggle_h2;
                        if (resp_error_d)
                            begin
                            fe_state <= FE_ERROR_FIRST;
                            fe_quarantine <= !ddr_ready_h2 || ddr_blocked_h2;
                            end
                        else begin
                            // The line-hit response applies the lane
                            // mask (the raw quarter is captured DDR-side);
                            // the native path keeps the lane-0 shift.
                            resp_data_h <= resp_line_d ?
                                (resp_data_d & line_read_mask_h) :
                                (resp_data_d << (req_addr_h[2:0] * 8));
                            if (!req_write_h && rd_line_en_h2 &&
                                init_calib_h2 && rd_line_valid_d_h2) begin
                                rd_line_tag_h   <= req_addr_h[30:5];
                                rd_line_valid_h <= 1'b1;
                            end
                            fe_state    <= FE_READY;
                        end
                    end
                    else if (fe_timeout_count == FE_TIMEOUT_LIMIT) begin
                        abort_toggle_h <= ~abort_toggle_h;
                        fe_quarantine <= 1'b1;
                        fe_abort_wait_ack <= 1'b1;
                        fe_state <= FE_ERROR_FIRST;
                    end
                    else begin
                        fe_timeout_count <= fe_timeout_count + 1'b1;
                    end
                end

                FE_ERROR_FIRST:
                    fe_state <= FE_ERROR_LAST;

                FE_ERROR_LAST:
                    if (fe_quarantine)
                        fe_state <= FE_QUAR;
                    else
                        fe_state <= FE_READY;

                FE_QUAR: begin
                    // A transfer presented while quarantined already drove
                    // the first ERROR beat combinationally (HRESP=1,HREADY=0);
                    // complete it in FE_ERROR_LAST and stay quarantined. Only
                    // an idle cycle may clear the quarantine.
                    if (ahb_transfer) begin
                        fe_state <= FE_ERROR_LAST;
                    end
                    else if ((!fe_abort_wait_ack ||
                              abort_ack_h2 == abort_toggle_h) &&
                             ddr_ready_h2 && !ddr_blocked_h2) begin
                        fe_quarantine <= 1'b0;
                        fe_abort_wait_ack <= 1'b0;
                        fe_state <= FE_READY;
                    end
                end

                default: begin
                    fe_state <= FE_READY;
                end
            endcase
        end
    end

    // HCLK descriptor / FIFO next state and sequential update.
    reg [1:0]  ca_n_state0, ca_n_state1;
    reg [25:0] ca_n_tag0, ca_n_tag1;
    reg [31:0] ca_n_mask0, ca_n_mask1;
    reg        ca_n_open_valid, ca_n_open_slot;
    reg        ca_n_q_v0, ca_n_q_v1, ca_n_q_id0, ca_n_q_id1;

    always @* begin
        ca_n_state0 = ca_slot_state0;
        ca_n_state1 = ca_slot_state1;
        ca_n_tag0 = ca_slot_tag0;
        ca_n_tag1 = ca_slot_tag1;
        ca_n_mask0 = ca_slot_mask0;
        ca_n_mask1 = ca_slot_mask1;
        ca_n_open_valid = ca_open_valid;
        ca_n_open_slot = ca_open_slot;
        ca_n_q_v0 = ca_q_v0;
        ca_n_q_v1 = ca_q_v1;
        ca_n_q_id0 = ca_q_id0;
        ca_n_q_id1 = ca_q_id1;

        if (ca_desc_freeze) begin
            if (ca_open_valid) begin
                if (ca_open_slot) ca_n_state1 = CA_SLOT_CLOSED;
                else              ca_n_state0 = CA_SLOT_CLOSED;
                ca_n_open_valid = 1'b0;
            end
            if (ca_n_state0 == CA_SLOT_INFLIGHT) ca_n_state0 = CA_SLOT_CLOSED;
            if (ca_n_state1 == CA_SLOT_INFLIGHT) ca_n_state1 = CA_SLOT_CLOSED;
            if (ca_push0_en) begin
                if (!ca_n_q_v0) begin
                    ca_n_q_v0 = 1'b1; ca_n_q_id0 = ca_push0_id;
                end else if (!ca_n_q_v1) begin
                    ca_n_q_v1 = 1'b1; ca_n_q_id1 = ca_push0_id;
                end
            end
        end
        else begin
            if (ca_ack_now) begin
                if (ca_n_q_v0) begin
                    if (ca_n_q_id0) ca_n_state1 = CA_SLOT_FREE;
                    else            ca_n_state0 = CA_SLOT_FREE;
                    ca_n_q_v0 = ca_n_q_v1;
                    ca_n_q_id0 = ca_n_q_id1;
                    ca_n_q_v1 = 1'b0;
                    ca_n_q_id1 = 1'b0;
                end
            end

            if (ca_wr_capture_fire) begin
                if (ca_open_valid && ca_beat_matches_open) begin
                    if (ca_open_slot) begin
                        ca_n_mask1 = ca_open_mask | ca_beat_mask;
                        if (ca_close_own_line) ca_n_state1 = CA_SLOT_CLOSED;
                    end else begin
                        ca_n_mask0 = ca_open_mask | ca_beat_mask;
                        if (ca_close_own_line) ca_n_state0 = CA_SLOT_CLOSED;
                    end
                    if (ca_close_own_line) ca_n_open_valid = 1'b0;
                end else if (ca_open_valid && !ca_beat_matches_open) begin
                    if (ca_open_slot) ca_n_state1 = CA_SLOT_CLOSED;
                    else              ca_n_state0 = CA_SLOT_CLOSED;
                    if (ca_beat_slot) begin
                        ca_n_tag1 = ca_beat_tag;
                        ca_n_mask1 = ca_beat_mask;
                        ca_n_state1 = ca_close_own_line ? CA_SLOT_CLOSED : CA_SLOT_OPEN;
                    end else begin
                        ca_n_tag0 = ca_beat_tag;
                        ca_n_mask0 = ca_beat_mask;
                        ca_n_state0 = ca_close_own_line ? CA_SLOT_CLOSED : CA_SLOT_OPEN;
                    end
                    if (ca_close_own_line) begin
                        ca_n_open_valid = 1'b0;
                    end else begin
                        ca_n_open_valid = 1'b1;
                        ca_n_open_slot = ca_beat_slot;
                    end
                end else if (!ca_open_valid) begin
                    if (ca_beat_slot) begin
                        ca_n_tag1 = ca_beat_tag;
                        ca_n_mask1 = ca_beat_mask;
                        ca_n_state1 = ca_close_own_line ? CA_SLOT_CLOSED : CA_SLOT_OPEN;
                    end else begin
                        ca_n_tag0 = ca_beat_tag;
                        ca_n_mask0 = ca_beat_mask;
                        ca_n_state0 = ca_close_own_line ? CA_SLOT_CLOSED : CA_SLOT_OPEN;
                    end
                    if (ca_close_own_line) begin
                        ca_n_open_valid = 1'b0;
                    end else begin
                        ca_n_open_valid = 1'b1;
                        ca_n_open_slot = ca_beat_slot;
                    end
                end
            end else if (ca_close_open_other_req && ca_open_valid) begin
                if (ca_open_slot) ca_n_state1 = CA_SLOT_CLOSED;
                else              ca_n_state0 = CA_SLOT_CLOSED;
                ca_n_open_valid = 1'b0;
            end

            if (ca_push0_en) begin
                if (!ca_n_q_v0) begin
                    ca_n_q_v0 = 1'b1; ca_n_q_id0 = ca_push0_id;
                end else if (!ca_n_q_v1) begin
                    ca_n_q_v1 = 1'b1; ca_n_q_id1 = ca_push0_id;
                end
            end
            if (ca_push1_en) begin
                if (!ca_n_q_v0) begin
                    ca_n_q_v0 = 1'b1; ca_n_q_id0 = ca_push1_id;
                end else if (!ca_n_q_v1) begin
                    ca_n_q_v1 = 1'b1; ca_n_q_id1 = ca_push1_id;
                end
            end

            if (ca_send_start_now) begin
                if (ca_n_q_id0) ca_n_state1 = CA_SLOT_INFLIGHT;
                else            ca_n_state0 = CA_SLOT_INFLIGHT;
            end
        end
    end

    always @(posedge HCLK or negedge ca_sticky_rst_n) begin
        if (!ca_sticky_rst_n) begin
            ca_slot_state0 <= CA_SLOT_FREE;
            ca_slot_state1 <= CA_SLOT_FREE;
            ca_slot_tag0 <= 26'd0;
            ca_slot_tag1 <= 26'd0;
            ca_slot_mask0 <= 32'd0;
            ca_slot_mask1 <= 32'd0;
            ca_open_valid <= 1'b0;
            ca_open_slot <= 1'b0;
            ca_q_v0 <= 1'b0;
            ca_q_v1 <= 1'b0;
            ca_q_id0 <= 1'b0;
            ca_q_id1 <= 1'b0;
            ca_open_timeout_h <= 8'd0;
        end
        else begin
            ca_slot_state0 <= ca_n_state0;
            ca_slot_state1 <= ca_n_state1;
            ca_slot_tag0 <= ca_n_tag0;
            ca_slot_tag1 <= ca_n_tag1;
            ca_slot_mask0 <= ca_n_mask0;
            ca_slot_mask1 <= ca_n_mask1;
            ca_open_valid <= ca_n_open_valid;
            ca_open_slot <= ca_n_open_slot;
            ca_q_v0 <= ca_n_q_v0;
            ca_q_v1 <= ca_n_q_v1;
            ca_q_id0 <= ca_n_q_id0;
            ca_q_id1 <= ca_n_q_id1;
            if (ca_desc_freeze || !ca_open_valid || ca_wr_capture_fire ||
                ca_close_open_other_req)
                ca_open_timeout_h <= 8'd0;
            else if (ca_open_timeout_h < 8'hff)
                ca_open_timeout_h <= ca_open_timeout_h + 1'b1;
        end
    end

    // HCLK handoff sender (control only; rebuilds from FIFO).
    always @(posedge HCLK or negedge ca_rst_all_n) begin
        if (!ca_rst_all_n) begin
            ca_send_state <= CA_SEND_IDLE;
            ca_wr_req_toggle_h <= 1'b0;
            ca_wr_meta_tag_h <= 26'd0;
            ca_wr_meta_mask_h <= 32'd0;
            ca_wr_meta_slot_h <= 1'b0;
            ca_wr_ack_d1 <= 1'b0;
            ca_wr_ack_d2 <= 1'b0;
        end
        else if (!init_calib_h2) begin
            ca_send_state <= CA_SEND_IDLE;
            ca_wr_req_toggle_h <= 1'b0;
            ca_wr_meta_tag_h <= 26'd0;
            ca_wr_meta_mask_h <= 32'd0;
            ca_wr_meta_slot_h <= 1'b0;
            ca_wr_ack_d1 <= 1'b0;
            ca_wr_ack_d2 <= 1'b0;
        end
        else begin
            ca_wr_ack_d1 <= ca_wr_ack_toggle_d;
            ca_wr_ack_d2 <= ca_wr_ack_d1;
            case (ca_send_state)
                CA_SEND_IDLE: begin
                    if (ca_send_start_now) begin
                        ca_wr_meta_slot_h <= ca_q_id0;
                        ca_wr_meta_tag_h <= ca_q_id0 ? ca_slot_tag1 : ca_slot_tag0;
                        ca_wr_meta_mask_h <= ca_q_id0 ? ca_slot_mask1 : ca_slot_mask0;
                        ca_send_state <= CA_SEND_SETUP;
                    end
                end
                CA_SEND_SETUP: begin
                    ca_wr_req_toggle_h <= ~ca_wr_req_toggle_h;
                    ca_send_state <= CA_SEND_WAITACK;
                end
                CA_SEND_WAITACK: begin
                    if (ca_ack_now)
                        ca_send_state <= CA_SEND_IDLE;
                end
                default: ca_send_state <= CA_SEND_IDLE;
            endcase
        end
    end

    (* syn_preserve = 1, syn_keep = 1 *) reg req_toggle_d1 = 1'b0;
    (* syn_preserve = 1, syn_keep = 1 *) reg req_toggle_d2 = 1'b0;
    reg        req_toggle_seen_d = 1'b0;
    (* syn_preserve = 1, syn_keep = 1 *) reg abort_toggle_d1 = 1'b0;
    (* syn_preserve = 1, syn_keep = 1 *) reg abort_toggle_d2 = 1'b0;
    reg        abort_toggle_seen_d = 1'b0;
    reg [2:0]  ddr_state = 3'd0;
    reg [31:0] req_addr_d = 32'd0;
    // Private registered copies of the byte-offset
    // address bits for the two wide barrel consumers. The shared
    // req_addr_d[4:0] net drove 396 post-PnR loads (write-data barrel + write
    // mask + read shift) and its Q-to-first-LUT hop alone cost up to 4.9 ns on
    // the ddr3_sysclk critical paths. Each copy is captured on the same edge
    // (and reset with) req_addr_d, so its value is cycle-identical; the
    // documented SUG550-2.4 §5.5 syn_dont_touch attribute preserves these
    // equivalent registers instead of letting synthesis merge them back.
    // Read-side barrel: the last ddr3_sysclk setup
    // miss (-0.013 ns, req_addr_dr_0 -> resp_data_d_8_s0). The single
    // don't-touch req_addr_dr copy still drove 244 shifter mux loads and its
    // 3.775 ns Q-to-first-LUT net plus the 32:1 shifter depth overran the
    // 10 ns budget. The shift is now written as four 8:1 pre-shifts selected
    // by req_addr_dr[4:3]; each pre-shift owns its own 3-bit don't-touch copy
    // of req_addr_dr[2:0], so no copy drives another copy's cone.
    // 8*dr == 64*dr[4:3] + 8*dr[2:0], so the value is bit-identical to the
    // previous single shift, captured on the same edge and reset with it.
    reg [2:0]  req_addr_dr_lo0 = 3'd0 /*synthesis syn_dont_touch = 1*/;
    reg [2:0]  req_addr_dr_lo1 = 3'd0 /*synthesis syn_dont_touch = 1*/;
    reg [2:0]  req_addr_dr_lo2 = 3'd0 /*synthesis syn_dont_touch = 1*/;
    reg [2:0]  req_addr_dr_lo3 = 3'd0 /*synthesis syn_dont_touch = 1*/;
    reg [1:0]  req_addr_dr_hi = 2'd0 /*synthesis syn_dont_touch = 1*/;
    reg [2:0]  req_size_d = 3'd0;
    reg        req_write_d = 1'b0;
    reg [23:0] timeout_count = 24'd0;
    // Registered run enable for the dirty-line background flush
    // timer.  It removes the live ddr_state decode from the timeout_count
    // increment/compare cone.  The timer starts one ddr_clk later than the
    // previous combinational line_dirty_d enable; LINE_TIMEOUT_LIMIT itself
    // is unchanged.
    reg        timeout_run_d = 1'b0;
    // Independent watchdog for the two no-escape wait states.
    reg [23:0] drain_timeout_count = 24'd0;
    // Bounded controller-purge reset counter (ddr_clk domain).
    reg [7:0]  purge_count_d = 8'd0;
    reg        dq_recover_d = 1'b0;
    reg        command_accepted_d = 1'b0;
    reg        write_data_accepted_d = 1'b0;
    (* syn_preserve = 1, syn_keep = 1 *) reg hreset_d1 = 1'b0;
    (* syn_preserve = 1, syn_keep = 1 *) reg hreset_d2 = 1'b0;
    assign dbg_hreset_d2 = hreset_d2;
    reg [2:0]  rearm_count_d = 3'd0;
    reg        recovery_calib_low_d = 1'b0;
    reg        request_valid_d = 1'b1;

    // Read-line capture: one 32-byte read line, captured in the DDR clock domain.
    reg [25:0]  rd_line_tag_d = 26'd0;
    (* syn_preserve = 1, syn_keep = 1 *) reg rd_line_en_d1 = 1'b0;
    (* syn_preserve = 1, syn_keep = 1 *) reg rd_line_en_d2 = 1'b0;
    reg         rd_line_hit_tgl_r = 1'b0;
    reg         rd_line_hit_q = 1'b0;
    reg         line_tag_match_q = 1'b0;
    // 256-bit line store: 4 x 64-bit true-dual-port BSRAM arrays
    // (16 DPB 16-bit blocks). Depth 2 with the row = the line tag LSB; a
    // constant address would be folded to registers and never infer a RAM.
    // The line store is the explicit Gowin DPB
    // primitive (16 x 16-bit true-dual-port blocks: 4 arrays x 4 lanes),
    // WRITE_MODE0 = 2'b00 by parameter (the supported normal mode). The
    // inferred forms hit the unsupported WRITE_MODE0 = 2'b10 in PnR;
    // the write-through form did not transfer (the synthesizer eliminated
    // the unobservable assignment, keeping 2'b10).
    // The DPB DOA/DOB are the synchronous read outputs (the former read
    // registers); the port-A read is one operation per ddr cycle (the
    // address mux: the read row while a read is issued, the write row
    // otherwise) and the port-B read is the line-hit address-phase read. The
    // array initial zero blocks are the DPB INIT_RAM defaults (zero); the
    // tag/valid gating proves the first use is after a
    // write.
    wire [63:0] line_a_rd0;
    wire [63:0] line_a_rd1;
    wire [63:0] line_a_rd2;
    wire [63:0] line_a_rd3;
    wire [63:0] line_b_rd0;
    wire [63:0] line_b_rd1;
    wire [63:0] line_b_rd2;
    wire [63:0] line_b_rd3;
    reg         rd_line_valid_d = 1'b0;
    reg [31:0]  line_mask_d = 32'd0;
    reg         line_dirty_d = 1'b0;
    reg         dec_valid_d = 1'b0;

    // =====================================================================
    // HCLK-side write-line assembly into a dedicated 16-DPB
    // true-dual-port store (2 slots), control-only 59-bit handoff, and DDR
    // line drain. Descriptor/FIFO state is retained across single resets; it
    // clears only when both rst_n and HRESETN are low (ca_sticky_rst_n).
    // =====================================================================
    wire ca_sticky_rst_n = rst_n | HRESETN;
    wire ca_rst_all_n    = rst_n & HRESETN;

    // HCLK slot descriptors + FIFO (FIFO holds CLOSED/INFLIGHT slot ids in
    // closure order; head may be INFLIGHT while the handoff is outstanding).
    reg [1:0]  ca_slot_state0 = CA_SLOT_FREE;
    reg [1:0]  ca_slot_state1 = CA_SLOT_FREE;
    reg [25:0] ca_slot_tag0 = 26'd0;
    reg [25:0] ca_slot_tag1 = 26'd0;
    reg [31:0] ca_slot_mask0 = 32'd0;
    reg [31:0] ca_slot_mask1 = 32'd0;
    reg        ca_open_valid = 1'b0;
    reg        ca_open_slot = 1'b0;
    reg        ca_q_v0 = 1'b0;
    reg        ca_q_v1 = 1'b0;
    reg        ca_q_id0 = 1'b0;
    reg        ca_q_id1 = 1'b0;
    reg [7:0]  ca_open_timeout_h = 8'd0;

    // HCLK handoff sender control (reset by either reset / calibration loss;
    // rebuilds from retained descriptors/FIFO after recovery).
    reg [1:0]  ca_send_state = CA_SEND_IDLE;
    reg        ca_wr_req_toggle_h = 1'b0;
    reg [25:0] ca_wr_meta_tag_h = 26'd0;
    reg [31:0] ca_wr_meta_mask_h = 32'd0;
    reg        ca_wr_meta_slot_h = 1'b0;
    (* syn_preserve = 1, syn_keep = 1 *) reg ca_wr_ack_d1 = 1'b0;
    (* syn_preserve = 1, syn_keep = 1 *) reg ca_wr_ack_d2 = 1'b0;

    // HCLK frontend control-wait state for response-serialized closing beats.
    reg        ca_wr_held_q = 1'b0;
    reg [1:0]  ca_wr_hold_mask_q = 2'b00;

    // DDR-domain write drain FSM + metadata capture + handshake sync.
    reg [2:0]  ca_wr_state_d = CA_WR_IDLE;
    (* syn_preserve = 1, syn_keep = 1 *) reg ca_wr_req_d1 = 1'b0;
    (* syn_preserve = 1, syn_keep = 1 *) reg ca_wr_req_d2 = 1'b0;
    reg        ca_wr_req_seen_d = 1'b0;
    reg        ca_wr_ack_toggle_d = 1'b0;
    reg [25:0] ca_wr_cur_tag_d = 26'd0;
    reg [31:0] ca_wr_cur_mask_d = 32'd0;
    reg        ca_wr_cmd_done_d = 1'b0;
    reg        ca_wr_data_done_d = 1'b0;
    reg [23:0] ca_wr_timeout_count_d = 24'd0;
    reg        ca_wr_to_event_d = 1'b0;
    reg        ca_wr_quar_seen_d = 1'b0;
    // Backend write-drain quarantine (ddr_clk CA_WR_QUAR) synchronized as a
    // single-bit level into HCLK so the open-line close path can freeze/close
    // an OPEN partial line on backend quarantine.
    wire       ca_wr_quar_level_d = (ca_wr_state_d == CA_WR_QUAR);
    (* syn_preserve = 1, syn_keep = 1 *) reg ca_wr_quar_h1 = 1'b0;
    (* syn_preserve = 1, syn_keep = 1 *) reg ca_wr_quar_h2 = 1'b0;

    // Write-assembly DPB arrays (4 x 64-bit words, 2 rows = slots).
    wire [63:0] ca_wa_rd0;
    wire [63:0] ca_wa_rd1;
    wire [63:0] ca_wa_rd2;
    wire [63:0] ca_wa_rd3;

    // Beat fields from the latched AHB address/size in FE_WRITE_DATA.
    wire [5:0]  ca_req_bytes = (req_size_h <= 3'd3) ? (6'd1 << req_size_h) : 6'd0;
    wire        ca_req_size_ok = (req_size_h <= 3'd3);
    wire [31:0] ca_req_align_mask = (req_size_h <= 3'd3) ?
        ((32'd1 << req_size_h) - 32'd1) : 32'hffff_ffff;
    wire        ca_req_align_ok = (req_addr_h & ca_req_align_mask) == 32'b0;
    wire        ca_req_lane_ok =
        ({3'b0, req_addr_h[2:0]} + ca_req_bytes) <= 6'd8;
    wire        ca_req_word_ok =
        ({1'b0, req_addr_h[4:0]} + ca_req_bytes) <= 6'd32;
    wire        ca_req_window_ok = req_addr_h < DDR_WINDOW_BYTES;
    wire        ca_req_valid = ca_req_size_ok && ca_req_align_ok &&
                               ca_req_lane_ok && ca_req_word_ok &&
                               ca_req_window_ok;
    wire [25:0] ca_beat_tag = req_addr_h[30:5];
    wire [31:0] ca_beat_mask =
        ((32'h0000_0001 << ca_req_bytes) - 32'h0000_0001)
        << req_addr_h[4:0];
    wire [31:0] ca_quarter_mask = 32'h0000_00ff << (req_addr_h[4:3] * 8);
    wire [63:0] ca_line_beat_data =
        (HWDATA >> (req_addr_h[2:0] * 8)) << (req_addr_h[2:0] * 8);
    wire [31:0] ca_open_mask = ca_open_slot ? ca_slot_mask1 : ca_slot_mask0;
    wire [25:0] ca_open_tag  = ca_open_slot ? ca_slot_tag1  : ca_slot_tag0;
    wire ca_open_tag_match = ca_open_valid && (ca_open_tag == ca_beat_tag);
    wire ca_open_qconflict = ca_open_valid && (|(ca_open_mask & ca_quarter_mask));
    wire ca_beat_matches_open = ca_open_tag_match && !ca_open_qconflict;
    wire ca_close_own_line = ca_open_valid ?
        (ca_beat_matches_open ? ((ca_open_mask | ca_beat_mask) == 32'hffff_ffff)
                              : (ca_beat_mask == 32'hffff_ffff))
        : (ca_beat_mask == 32'hffff_ffff);
    wire ca_flush_trigger = (ca_open_valid && !ca_beat_matches_open) ||
                            ca_close_own_line;
    wire ca_other_slot_free = ca_open_slot ?
        (ca_slot_state0 == CA_SLOT_FREE) : (ca_slot_state1 == CA_SLOT_FREE);
    wire ca_any_free = (ca_slot_state0 == CA_SLOT_FREE) ||
                       (ca_slot_state1 == CA_SLOT_FREE);
    wire ca_choose_free_slot = (ca_slot_state0 == CA_SLOT_FREE) ? 1'b0 : 1'b1;
    wire ca_can_capture = ca_open_valid ?
        (ca_beat_matches_open ? 1'b1 : ca_other_slot_free) : ca_any_free;
    wire ca_beat_slot = ca_open_valid ?
        (ca_beat_matches_open ? ca_open_slot : ~ca_open_slot) : ca_choose_free_slot;
    wire [1:0] ca_close_mask_now =
        !ca_open_valid ? (ca_close_own_line ? (ca_beat_slot ? 2'b10 : 2'b01) : 2'b00) :
        ca_beat_matches_open ?
            (ca_close_own_line ? (ca_open_slot ? 2'b10 : 2'b01) : 2'b00) :
            ((ca_open_slot ? 2'b01 : 2'b10) |
             (ca_close_own_line ? (ca_beat_slot ? 2'b10 : 2'b01) : 2'b00));

    wire ca_wr_cond_ok = ddr_ready_h2 && !ddr_blocked_h2 && init_calib_h2;
    wire ca_wr_capture_fire = (fe_state == FE_WRITE_DATA) && HREADY &&
        ca_req_valid && ca_wr_cond_ok && !ca_wr_held_q && ca_can_capture;
    wire ca_hold_slot0_free_ok = !ca_wr_hold_mask_q[0] ||
        (ca_slot_state0 == CA_SLOT_FREE);
    wire ca_hold_slot1_free_ok = !ca_wr_hold_mask_q[1] ||
        (ca_slot_state1 == CA_SLOT_FREE);
    wire ca_wr_hold_done = ca_hold_slot0_free_ok && ca_hold_slot1_free_ok;
    wire ca_wr_hready_comb = (fe_state == FE_WRITE_DATA) && HREADY &&
        ca_req_valid && ca_wr_cond_ok &&
        ((!ca_wr_held_q && ca_can_capture &&
          ((C_A_RESPONSE_SERIALIZED == 0) || !ca_flush_trigger)) ||
         (ca_wr_held_q && ca_wr_hold_done));

    wire ca_any_slot_busy = (ca_slot_state0 != CA_SLOT_FREE) ||
                            (ca_slot_state1 != CA_SLOT_FREE);
    wire ca_any_writes_pending = ca_open_valid || ca_any_slot_busy ||
        ca_q_v0 || ca_q_v1 || (ca_send_state != CA_SEND_IDLE);
    wire ca_desc_freeze = (!HRESETN) || (!init_calib_h2);
    wire ca_open_timeout_close = ca_open_valid &&
        (ca_open_timeout_h >= LINE_TIMEOUT_LIMIT[7:0]) &&
        !ca_desc_freeze && !ca_wr_capture_fire;
    // Close/flush an OPEN partial line on FE error/quarantine or on the
    // synchronized backend write-drain quarantine (CA_WR_QUAR) so the
    // quarantine path itself freezes and enqueues the retained partial line.
    wire ca_fe_quar_close = (fe_state == FE_ERROR_FIRST) ||
        (fe_state == FE_ERROR_LAST) || (fe_state == FE_QUAR) || fe_quarantine ||
        ca_wr_quar_h2;
    wire ca_close_open_other_req = !ca_desc_freeze && !ca_wr_capture_fire &&
        ((fe_state == FE_READ_HOLD) || ca_fe_quar_close ||
         ca_open_timeout_close);

    // Queue push events (up to two entries on a conflict+full-close capture).
    reg ca_push0_en;
    reg ca_push0_id;
    reg ca_push1_en;
    reg ca_push1_id;
    always @* begin
        ca_push0_en = 1'b0;
        ca_push0_id = 1'b0;
        ca_push1_en = 1'b0;
        ca_push1_id = 1'b0;
        if (ca_desc_freeze) begin
            if (ca_open_valid) begin
                ca_push0_en = 1'b1;
                ca_push0_id = ca_open_slot;
            end
        end else if (ca_wr_capture_fire) begin
            if (ca_open_valid && !ca_beat_matches_open) begin
                ca_push0_en = 1'b1;
                ca_push0_id = ca_open_slot;
                if (ca_beat_mask == 32'hffff_ffff) begin
                    ca_push1_en = 1'b1;
                    ca_push1_id = ca_beat_slot;
                end
            end else if (ca_close_own_line) begin
                ca_push0_en = 1'b1;
                ca_push0_id = ca_beat_slot;
            end
        end else if (ca_close_open_other_req && ca_open_valid) begin
            ca_push0_en = 1'b1;
            ca_push0_id = ca_open_slot;
        end
    end

    wire ca_head_known = ca_q_v0;
    wire ca_head_is_closed = ca_head_known &&
        (((ca_q_id0 ? ca_slot_state1 : ca_slot_state0) == CA_SLOT_CLOSED));
    wire ca_ca_ready_for_send = ddr_ready_h2 && !ddr_blocked_h2 &&
        init_calib_h2 && !ca_desc_freeze;
    wire ca_ack_now = (ca_send_state == CA_SEND_WAITACK) &&
        (ca_wr_ack_d2 == ca_wr_req_toggle_h) && !ca_desc_freeze;
    wire ca_send_start_now = (ca_send_state == CA_SEND_IDLE) &&
        ca_ca_ready_for_send && ca_head_is_closed &&
        !ca_push0_en && !ca_push1_en && !ca_ack_now;

    wire [255:0] ca_wr_dpb_rd_data = {
        ca_wa_rd3, ca_wa_rd2, ca_wa_rd1, ca_wa_rd0
    };
    wire ca_wr_is_active = (ca_wr_state_d == CA_WR_CMD) ||
        (ca_wr_state_d == CA_WR_DATA) || (ca_wr_state_d == CA_WR_QUAR);
    wire ca_wr_offer_ok = init_calib_complete && hreset_d2 &&
        (ddr_state == DDR_IDLE) && ca_wr_is_active;
    wire ca_wr_cmd_need = ((ca_wr_state_d == CA_WR_CMD) ||
        (ca_wr_state_d == CA_WR_QUAR)) && !ca_wr_cmd_done_d;
    wire ca_wr_data_need = ((ca_wr_state_d == CA_WR_DATA) ||
        ((ca_wr_state_d == CA_WR_QUAR) && ca_wr_cmd_done_d)) &&
        !ca_wr_data_done_d;
    wire ca_wr_detect = (ca_wr_state_d == CA_WR_IDLE) &&
        (ca_wr_req_d2 != ca_wr_req_seen_d) && init_calib_complete &&
        hreset_d2 && (ddr_state == DDR_IDLE) && !drain_fail_closed_q;
    wire ca_wr_dpb_rd_issue = ca_wr_detect;
    wire ca_wr_dpb_rd_row = ca_wr_meta_slot_h;
    wire ca_wr_invalidate_d = ca_wr_detect;

    wire [5:0] transfer_bytes = 6'd1 << req_size_d;
    wire rd_line_en_sync = rd_line_en_d2;
    assign rd_line_hit_tgl = rd_line_hit_tgl_r;

    // Request validity is evaluated on the mailbox values at capture time and
    // registered with req_addr_d/req_size_d. Keeping the
    // check out of the FSM control cone removes the req_size_d decode/carry
    // chain from the ddr3_sysclk critical paths without changing any cycle:
    // the same equations were previously combinational on req_*_d, which only
    // change on the capture edge and reset.
    wire [5:0] transfer_bytes_h = 6'd1 << req_size_h;
    wire transfer_size_ok_h = (req_size_h <= 3'd3);
    wire [31:0] transfer_alignment_mask_h =
        (req_size_h <= 3'd3) ? ((32'd1 << req_size_h) - 32'd1) :
                               32'hffff_ffff;
    wire transfer_alignment_ok_h =
        (req_addr_h & transfer_alignment_mask_h) == 32'b0;
    wire transfer_ahb_lane_ok_h =
        ({3'b0, req_addr_h[2:0]} + transfer_bytes_h) <= 6'd8;
    wire transfer_lane_ok_h =
        ({1'b0, req_addr_h[4:0]} + transfer_bytes_h) <= 6'd32;
    wire transfer_addr_in_window_h = req_addr_h < DDR_WINDOW_BYTES;
    wire request_valid_src =
        transfer_size_ok_h && transfer_alignment_ok_h &&
        transfer_ahb_lane_ok_h && transfer_lane_ok_h &&
        transfer_addr_in_window_h;
    wire request_valid = request_valid_d;

    // The generated x32, 1:4 UI uses one DDR address unit per DQ transfer
    // (IPUG281 section 4.4.5), so with a 32-bit DQ bus one unit is 4 bytes and
    // one BL8 burst -- the 256-bit native word -- occupies 8 consecutive
    // units. Align the burst base to the 32-byte native word; requests outside
    // DDR_WINDOW_BYTES are rejected above, so this truncation is unreachable.
    wire [28:0] native_addr_req = {req_addr_d[30:5], 3'b000};
    wire [31:0] line_capture_mask =
        ((32'h0000_0001 << transfer_bytes_h) - 32'h0000_0001)
        << req_addr_h[4:0];
    wire [31:0] line_quarter_mask = 32'h0000_00ff << (req_addr_h[4:3] * 8);
    wire [63:0] line_beat_data = req_wdata_h << (req_addr_h[2:0] * 8);
    // The tag compare is registered in the DDR domain; the FSM uses the
    // registered result (the compare inputs settle >=3 ddr cycles before a
    // decision).
    wire line_tag_match = (req_addr_h[30:5] == rd_line_tag_d);
    wire line_same_line = line_tag_match_q;
    wire line_quarter_conflict = |(line_mask_d & line_quarter_mask);
    wire line_capture_ok = !line_dirty_d ||
                           (line_same_line && !line_quarter_conflict);
    wire [31:0] line_mask_with_beat =
        (line_dirty_d && line_same_line) ? (line_mask_d | line_capture_mask)
                                         : line_capture_mask;
    wire line_full = (line_mask_with_beat == 32'hffff_ffff);
    // The legacy DDR-domain write capture is bypassed; writes
    // are assembled in HCLK and drained by the new handoff/drain path.
    wire line_capture_fire = 1'b0;
    // The registered Stage-2 commit enable. This is the only wire
    // feeding the 256-bit data CE and mirrors the FSM Stage-2 conditions.
    wire dec_commit_fire = (ddr_state == DDR_IDLE) && dec_valid_d &&
        init_calib_complete && hreset_d2 &&
        (abort_toggle_d2 == abort_toggle_seen_d);
    wire line_flush_active = line_dirty_d &&
        ((ddr_state == DDR_WRITE_WAIT) || (ddr_state == DDR_WRITE_QUAR));
    wire [28:0] native_addr = ca_wr_is_active ? {ca_wr_cur_tag_d, 3'b000} :
        (line_flush_active ? {rd_line_tag_d, 3'b000} : native_addr_req);
    // The flush payload is the port-A BSRAM read output (valid after
    // the flush read's +1 cycle; native_write_en is gated by the registered
    // data-ready qualifier). The mask is unchanged. The write-drain
    // path selects the write-assembly DPB port-A output and its own mask.
    wire [31:0] native_write_mask = ca_wr_is_active ? ~ca_wr_cur_mask_d
                                                    : ~line_mask_d;
    wire [255:0] native_write_data = ca_wr_is_active ? ca_wr_dpb_rd_data : {
        line_a_rd3, line_a_rd2, line_a_rd1, line_a_rd0
    };

    wire [255:0] native_read_data_full;
    wire [255:0] native_read_data_shift_q0 =
        native_read_data_full >> (req_addr_dr_lo0 * 8);
    wire [255:0] native_read_data_shift_q1 =
        native_read_data_full >> (64 + (req_addr_dr_lo1 * 8));
    wire [255:0] native_read_data_shift_q2 =
        native_read_data_full >> (128 + (req_addr_dr_lo2 * 8));
    wire [255:0] native_read_data_shift_q3 =
        native_read_data_full >> (192 + (req_addr_dr_lo3 * 8));
    wire [63:0] native_read_data_shifted =
        (req_addr_dr_hi == 2'd0) ? native_read_data_shift_q0[63:0] :
        (req_addr_dr_hi == 2'd1) ? native_read_data_shift_q1[63:0] :
        (req_addr_dr_hi == 2'd2) ? native_read_data_shift_q2[63:0] :
                                   native_read_data_shift_q3[63:0];
    wire [63:0] native_read_data_mask =
        64'hffff_ffff_ffff_ffff >> ((6'd8 - transfer_bytes) * 8);
    wire [63:0] native_read_data =
        native_read_data_shifted & native_read_data_mask;

    // Read-line hit path. The line is already in the DDR domain, so
    // a hit returns through the existing response mailbox without a DDR
    // command.  This does not widen the CDC crossing or add a clock.
    wire read_line_hit = rd_line_hit_q;
    wire read_line_hit_src = rd_line_en_sync && rd_line_valid_d &&
                             !line_dirty_d && line_tag_match_q &&
                             !ca_wr_is_active &&
                             (ca_wr_req_d2 == ca_wr_req_seen_d);
    // The BSRAM port-A read is issued in the IDLE read-
    // decision cycle (line_phase1a_rd below); its output is word-selected
    // here in the DDR_READ_CMD cycle (no extra cycles).
    wire [63:0] rd_line_word =
        (req_addr_d[4:3] == 2'd0) ? line_a_rd0 :
        (req_addr_d[4:3] == 2'd1) ? line_a_rd1 :
        (req_addr_d[4:3] == 2'd2) ? line_a_rd2 :
                                    line_a_rd3;
    wire line_phase1a_rd = (ddr_state == DDR_IDLE) &&
        (req_toggle_d2 != req_toggle_seen_d) && !req_write_h &&
        read_line_hit_src;

    // Direct data-phase read: the BSRAM port-B output (registered
    // in the address phase) is selected by the registered address-phase
    // controls. The data is a quasi-static DDR->HCLK read (async data path).
    wire [63:0] m1_line_word =
        (m1_word_q == 2'd0) ? line_b_rd0 :
        (m1_word_q == 2'd1) ? line_b_rd1 :
        (m1_word_q == 2'd2) ? line_b_rd2 :
                              line_b_rd3;
    wire [63:0] m1_line_mask =
        (m1_size_q <= 3'd3) ?
        (64'hffff_ffff_ffff_ffff >> ((6'd8 - (6'd1 << m1_size_q)) * 8)) :
        64'b0;
    wire [63:0] m1_read_data =
        ((m1_line_word >> (m1_off_q * 8)) & m1_line_mask)
        << (m1_off_q * 8);
    wire hclk_read_line_hit =
        ahb_transfer && !HWRITE && ahb_request_ok && rd_line_en_h2 &&
        init_calib_h2 && !fe_quarantine && rd_line_valid_h &&
        ddr_ready_h2 && !ddr_blocked_h2 &&
        (HADDR[30:5] == rd_line_tag_h);
    wire native_cmd_ready;
    wire native_write_ready;
    wire native_read_valid;
    wire native_read_end;
    wire ddr_clk;
    // The generated controller keeps a private reset so the bridge FSM can
    // flush an abandoned native transaction without resetting the bridge
    // (and without clearing the ddr_recover_event telemetry). With
    // PURGE_TIMEOUT_LIMIT==0 this is always rst_n.
    wire ctrl_rst_n = rst_n & (ddr_state != DDR_PURGE);

    // Fail-closed read-drain sticky.
    // drain_fail_closed_q sets once on a DDR_READ_DRAIN watchdog timeout and
    // then keeps the bridge fail-closed in DDR_READ_DRAIN: no late read,
    // calibration bounce, timeout re-fire, or abort can exit the state or
    // raise ddr_ready_d until a dual reset (rst_n AND HRESETN both low)
    // clears it. The clear below is the single authoritative clear mechanism;
    // it synthesizes to one DFF whose async clear term is !(rst_n | HRESETN)
    // (true only when BOTH resets are low), so any single reset preserves the
    // sticky. The set term is the qualified watchdog term: it requires
    // hreset_d2 == 1 (excluded on a reset-active edge; a coincident
    // reset+timeout edge never sets the sticky — reset behavior is governed
    // by the FSM's per-reset async entry into DDR_REARM), requires
    // ddr_state == DDR_READ_DRAIN with !drain_fail_closed_q, and excludes the
    // same-edge late-read/calibration exit that wins the FSM if-chain.
    // Synthesis form note: GowinSynthesis
    // rejects an AND of two sensitivity-list signals in the if-condition
    // (`if (!rst_n && !HRESETN)` with both negedges listed). The combined OR
    // wire expresses exactly the same hardware semantics: the async clear
    // fires on the negedge of the SECOND reset to fall (when both are low —
    // the true only when both resets are low clear term
    // `!(rst_n | HRESETN)`), and any single reset preserves the sticky.
    wire       sticky_rst_n = rst_n | HRESETN;

    // Documented-style two-sensitivity resets (SUG949 3.2 rule 5).
    // S group: any async reset clears the S registers through one net.
    wire rst_all_n = rst_n & HRESETN;
    // L group: the read-line state clears on rst_n, or on a frontend-only
    // HRESETN reset while the line is not dirty (line retention).
    wire line_clr_n = rst_n & (HRESETN | line_dirty_d);
    reg        drain_fail_closed_q;
    wire       drain_timeout_set =
        (hreset_d2 == 1'b1) &&
        (ddr_state == DDR_READ_DRAIN) &&
        !drain_fail_closed_q &&
        !((native_read_valid && native_read_end) ||
          (recovery_calib_low_d && init_calib_complete)) &&
        ((DRAIN_TIMEOUT_LIMIT != 24'b0) &&
         (drain_timeout_count == DRAIN_TIMEOUT_LIMIT));
    always @(posedge ddr_clk or negedge sticky_rst_n) begin
        if (!sticky_rst_n)
            drain_fail_closed_q <= 1'b0;
        else if (drain_timeout_set)
            drain_fail_closed_q <= 1'b1;
    end

    // Controller-reset witness. rstn_witness_q == 1 means "the DDR
    // controller (ctrl_rst_n = rst_n) has been reset more recently than any
    // frontend-only HRESETN assertion", so DDR_REARM may complete only while
    // no frontend-only reset is outstanding. The stale mark keys on an
    // HRESETN ASSERTION (falling edge) while rst_n has been high — NOT on
    // the HRESETN level. Rationale: the real hardware reset order is
    // rst_n (ddr3_rstn = key_debounce of RSTN, ae350_linux_demo.v
    // :378-384) rising FIRST, and HRESETN (DDR_HRSTN = the AE350_SOC
    // DDR_RSTN output, gated by POR_RSTN/HW_RSTN = ae350_rstn = key_debounce
    // of ddr3_init_completed, :387-394/:1506-1507, decrypted SoC port
    // DDR_RSTN output) rising LAST, so every boot/release tail runs
    // rst_n==1 && HRESETN==0 for the whole PHY-calibration + 20 ms window. A
    // level-keyed witness would mark the stale bit throughout that tail and
    // park the bridge permanently after HRESETN finally rises (boot-fatal).
    // With the edge-keyed form the boot tail cannot mark the witness stale:
    // hresetn_d1 is async-cleared to 0 by rst_n and holds 0 through any
    // rst_n-low window (no ddr_clk edges while the PLL is held in reset by
    // rst_n), so the HRESETN assertions that are part of a dual reset (which
    // always overlap rst_n low, including the ~20 ms-skewed runtime NSRST
    // where DDR_HRSTN falls after ddr3_init_completed drops) never mark the
    // witness; a genuine runtime frontend-only assertion (HRESETN falls
    // while rst_n has been high, hresetn_d1 == 1) marks it within one
    // ddr_clk, which is always before any DDR_REARM completion opportunity
    // (the FSM per-reset async entry into DDR_REARM has already cleared
    // ddr_ready_d, and completion needs 4 REARM cycles with hreset_d2 &&
    // init_calib_complete). Any rst_n-containing reset clears the stale bit
    // asynchronously, so rule 5's post-dual-reset readiness is reachable on
    // real hardware. Both the stale flop and hresetn_d1 map to one DFFC each
    // (single async clear, clocked data) — no dual-async-term DFF.
    reg        ctrl_reset_stale_q;
    reg        hresetn_d1;
    wire       rstn_witness_q = !ctrl_reset_stale_q;
    wire       hresetn_fall = !HRESETN && hresetn_d1;
    always @(posedge ddr_clk or negedge rst_n) begin
        if (!rst_n)
            hresetn_d1 <= 1'b0;
        else
            hresetn_d1 <= HRESETN;
    end
    always @(posedge ddr_clk or negedge rst_n) begin
        if (!rst_n)
            ctrl_reset_stale_q <= 1'b0;
        else if (hresetn_fall)
            ctrl_reset_stale_q <= 1'b1;
    end

    // Fault-injection hooks. The block input is synchronized into the DDR
    // clock domain and folded into the native command enable, so a blocked
    // command is never presented to the controller; the drop input gates the
    // response crossing at read completion. Both inputs are 0 unless the
    // b4_fault_injection tap has armed and consumed a directed read, so with
    // both at 0 every equation below reduces to the normal ones. Consumption
    // is reported back to the tap as a toggle.
    (* syn_preserve = 1, syn_keep = 1 *) reg  inj_block_cmd_d1 = 1'b0;
    (* syn_preserve = 1, syn_keep = 1 *) reg  inj_block_cmd_d2 = 1'b0;
    (* syn_preserve = 1, syn_keep = 1 *) reg  inj_drop_resp_d1 = 1'b0;
    (* syn_preserve = 1, syn_keep = 1 *) reg  inj_drop_resp_d2 = 1'b0;
    reg  inj_drop_consumed_d = 1'b0;
    reg  inj_block_consume_tgl_r = 1'b0;
    reg  inj_drop_consume_tgl_r = 1'b0;

    wire inj_block_cmd_sync = inj_block_cmd_d2;
    wire inj_drop_resp_sync = inj_drop_resp_d2;

    assign inj_block_consume_tgl = inj_block_consume_tgl_r;
    assign inj_drop_consume_tgl  = inj_drop_consume_tgl_r;

    // Write-side escape safety: in DDR_WRITE_QUAR the engine must not
    // abandon a half-issued write. It therefore keeps offering the MISSING half
    // of the still-latched dirty line (native_addr/native_write_data are
    // selected from line state while line_flush_active) until both halves are
    // accepted, i.e. the write is terminated with its own payload. A late or
    // slow controller then consumes the original command/data pair and cannot
    // pair a later write's data with the abandoned command.
    wire native_cmd_request = init_calib_complete && hreset_d2 &&
                              ((ca_wr_offer_ok && ca_wr_cmd_need) ||
                               (line_flush_active && !command_accepted_d) ||
                               (request_valid && (ddr_state == DDR_READ_CMD) &&
                                !read_line_hit));
    wire native_cmd_en = native_cmd_request && !inj_block_cmd_sync;
    wire [2:0] native_cmd = ca_wr_is_active ? 3'b000 :
                            (line_flush_active ? 3'b000 :
                             (req_write_d ? 3'b000 : 3'b001));
    // Flush data-ready (+1 ddr cycle): the port-A read is issued on
    // the first active flush cycle; the registered qualifier forbids the
    // write-data offer until the BSRAM output is valid. The command half is
    // unchanged (independent controller cmd/data accept).
    reg  flush_rd_done_q;
    wire line_flush_rd_issue = line_flush_active && !flush_rd_done_q;
    always @(posedge ddr_clk or negedge rst_all_n) begin
        if (!rst_all_n)
            flush_rd_done_q <= 1'b0;
        else if (!line_flush_active)
            flush_rd_done_q <= 1'b0;
        else if (line_flush_rd_issue)
            flush_rd_done_q <= 1'b1;
    end
    wire native_write_en = ca_wr_is_active ?
                           (ca_wr_offer_ok && ca_wr_data_need && ca_wr_cmd_done_d) :
                           (line_flush_active && flush_rd_done_q &&
                            init_calib_complete && hreset_d2 &&
                            !write_data_accepted_d);
    wire native_write_end = native_write_en;
    wire native_cmd_fire = native_cmd_en && native_cmd_ready;
    wire native_write_fire = native_write_en && native_write_ready;
    wire write_command_done = command_accepted_d || native_cmd_fire;
    wire write_data_done = write_data_accepted_d || native_write_fire;

    // =====================================================================
    // Instrumentation taps (observation-only).
    // Every identifier below is either an assign RHS of a dbg_* port or a
    // reg in this debug block; nothing here feeds functional logic. The SIM
    // equivalence check must show bit-identical AHB-visible
    // behavior with the taps tied off.
    //
    // HCLK-domain level taps: fe_state one-hot is same-domain (no sync);
    // rd_line_valid_h/rd_line_tag_h are HCLK regs exported directly.
    // ddr_clk-domain level taps (ddr_state, native_*) are 2-FF synchronized
    // per bit into HCLK (sampled level). The event mailbox is
    // a ddr_clk 1-deep consume-ack mailbox (word stable until ack).
    assign dbg_fe_state_oh     = 7'b1 << fe_state;
    assign dbg_rd_line_valid_h = rd_line_valid_h;
    assign dbg_rd_line_tag_h   = rd_line_tag_h;

    reg [7:0] ddr_state_oh_s1 = 8'h00, ddr_state_oh_s2 = 8'h00;
    reg       native_cmd_en_s1 = 1'b0, native_cmd_en_s2 = 1'b0;
    reg       native_cmd_ready_s1 = 1'b0, native_cmd_ready_s2 = 1'b0;
    reg       native_write_en_s1 = 1'b0, native_write_en_s2 = 1'b0;
    reg       native_write_ready_s1 = 1'b0, native_write_ready_s2 = 1'b0;
    reg       native_read_valid_s1 = 1'b0, native_read_valid_s2 = 1'b0;
    always @(posedge HCLK or negedge rst_all_n) begin
        if (!rst_all_n) begin
            ddr_state_oh_s1       <= 8'h00;
            ddr_state_oh_s2       <= 8'h00;
            native_cmd_en_s1      <= 1'b0;
            native_cmd_en_s2      <= 1'b0;
            native_cmd_ready_s1   <= 1'b0;
            native_cmd_ready_s2   <= 1'b0;
            native_write_en_s1    <= 1'b0;
            native_write_en_s2    <= 1'b0;
            native_write_ready_s1 <= 1'b0;
            native_write_ready_s2 <= 1'b0;
            native_read_valid_s1  <= 1'b0;
            native_read_valid_s2  <= 1'b0;
        end else begin
            // sample the ddr_clk-domain levels into HCLK (2-FF per bit)
            ddr_state_oh_s1       <= 8'b1 << ddr_state;
            ddr_state_oh_s2       <= ddr_state_oh_s1;
            native_cmd_en_s1      <= native_cmd_en;
            native_cmd_en_s2      <= native_cmd_en_s1;
            native_cmd_ready_s1   <= native_cmd_ready;
            native_cmd_ready_s2   <= native_cmd_ready_s1;
            native_write_en_s1    <= native_write_en;
            native_write_en_s2    <= native_write_en_s1;
            native_write_ready_s1 <= native_write_ready;
            native_write_ready_s2 <= native_write_ready_s1;
            native_read_valid_s1  <= native_read_valid;
            native_read_valid_s2  <= native_read_valid_s1;
        end
    end
    assign dbg_ddr_state_oh       = ddr_state_oh_s2;
    assign dbg_native_cmd_en      = native_cmd_en_s2;
    assign dbg_native_cmd_ready   = native_cmd_ready_s2;
    assign dbg_native_write_en    = native_write_en_s2;
    assign dbg_native_write_ready = native_write_ready_s2;
    assign dbg_native_read_valid  = native_read_valid_s2;

    // Event mailbox: one native_cmd_fire event per handshake; word =
    // {24'b0, addr21[39:19], cmd3[18:16], cyc16[15:0]} (monitor decode side).
    reg [15:0] dbg_ddr_cyc_ctr = 16'd0;
    reg [63:0] dbg_tap_q = 64'd0;
    reg [63:0] dbg_ev_word_r = 64'd0;
    reg        dbg_fire_q = 1'b0;
    reg        dbg_ev_pending = 1'b0;
    reg        dbg_ev_tgl_q = 1'b0;
    reg        dbg_ev_drop_tgl_q = 1'b0;
    reg        dbg_ev_ack_s1 = 1'b0, dbg_ev_ack_s2 = 1'b0, dbg_ev_ack_seen = 1'b0;

    always @(posedge ddr_clk or negedge rst_all_n) begin
        if (!rst_all_n) begin
            dbg_ddr_cyc_ctr   <= 16'd0;
            dbg_tap_q         <= 64'd0;
            dbg_ev_word_r     <= 64'd0;
            dbg_fire_q        <= 1'b0;
            dbg_ev_pending    <= 1'b0;
            dbg_ev_tgl_q      <= 1'b0;
            dbg_ev_drop_tgl_q <= 1'b0;
            dbg_ev_ack_s1     <= 1'b0;
            dbg_ev_ack_s2     <= 1'b0;
            dbg_ev_ack_seen   <= 1'b0;
        end else begin
            dbg_ddr_cyc_ctr <= dbg_ddr_cyc_ctr + 16'd1;
            // capture the fire-cycle word (pre-increment cycle counter)
            dbg_tap_q  <= {24'b0, native_addr[28:8], native_cmd,
                           dbg_ddr_cyc_ctr};
            dbg_fire_q <= native_cmd_fire;
            dbg_ev_ack_s1 <= dbg_ev_ack_tgl;
            dbg_ev_ack_s2 <= dbg_ev_ack_s1;
            if (dbg_ev_ack_s2 != dbg_ev_ack_seen) begin
                dbg_ev_ack_seen <= dbg_ev_ack_s2;
                dbg_ev_pending  <= 1'b0;
            end
            if (dbg_fire_q && !dbg_ev_pending) begin
                dbg_ev_word_r   <= dbg_tap_q;
                dbg_ev_tgl_q    <= ~dbg_ev_tgl_q;
                dbg_ev_pending  <= 1'b1;
            end else if (dbg_fire_q && dbg_ev_pending) begin
                dbg_ev_drop_tgl_q <= ~dbg_ev_drop_tgl_q;
            end
        end
    end
    assign dbg_ev_word     = dbg_ev_word_r;
    assign dbg_ev_tgl      = dbg_ev_tgl_q;
    assign dbg_ev_drop_tgl = dbg_ev_drop_tgl_q;

    // DDR_WRITE_QUAR drain-watchdog timing. The increment must not be enabled
    // by the combinational native_cmd_fire/native_write_fire completion terms:
    // those pull the `req_size_d -> transfer_bytes` carry chain ->
    // request_valid -> native_cmd_en -> n5428 cone into
    // `drain_timeout_count_* / CE` (11 logic levels, ~10.0 ns at 100 MHz).
    // The registered accepts
    // (command_accepted_d / write_data_accepted_d) are sufficient, because
    // whenever the combinational completion condition is additionally true the
    // FSM leaves DDR_WRITE_QUAR on that same clock edge, so the counter's
    // one-cycle divergence is synchronously cleared before any timeout
    // comparison can observe it.
    wire drain_count_quar_ce =
        !(command_accepted_d && write_data_accepted_d) &&
        !(recovery_calib_low_d && init_calib_complete) &&
        !((PURGE_TIMEOUT_LIMIT != 24'b0) &&
          (drain_timeout_count == PURGE_TIMEOUT_LIMIT)) &&
        (drain_timeout_count <
         ((PURGE_TIMEOUT_LIMIT != 24'b0)
          ? PURGE_TIMEOUT_LIMIT : DRAIN_TIMEOUT_LIMIT));

    // Asynchronous assertion guarantees that even a short HRESETN pulse is
    // stretched until the DDR clock domain has observed it.
    always @(posedge ddr_clk or negedge rst_all_n) begin
        if (!rst_all_n) begin
            hreset_d1 <= 1'b0;
            hreset_d2 <= 1'b0;
        end
        else begin
            hreset_d1 <= 1'b1;
            hreset_d2 <= hreset_d1;
        end
    end

    // BSRAM line store. Port A (ddr_clk): the capture zero-fill/word
    // write and the native-read fill write; the read-line and flush reads.
    // The FSM states make the port-A read and write mutually exclusive, and
    // the OLD HCLK data-register reset/retention semantics are replaced by
    // the valid-gated BSRAM (the arrays initialize to 0; a reset never
    // clears the data, which is never consumed without its tag/valid).
    // The fill data write shares the l_read_done gate
    // (init_calib_complete + hreset_d2), so the data and the tag/valid
    // install cannot diverge during a calibration-loss / reset edge.
    wire line_fill_fire = native_read_valid && native_read_end &&
                          rd_line_en_sync && !line_dirty_d &&
                          init_calib_complete && hreset_d2 &&
                          (ddr_state == DDR_READ_WAIT);
    wire line_cap_zero = !line_dirty_d;
    wire line_wr_en0 = (dec_commit_fire &&
                        (line_cap_zero || (req_addr_h[4:3] == 2'd0))) ||
                       line_fill_fire;
    wire line_wr_en1 = (dec_commit_fire &&
                        (line_cap_zero || (req_addr_h[4:3] == 2'd1))) ||
                       line_fill_fire;
    wire line_wr_en2 = (dec_commit_fire &&
                        (line_cap_zero || (req_addr_h[4:3] == 2'd2))) ||
                       line_fill_fire;
    wire line_wr_en3 = (dec_commit_fire &&
                        (line_cap_zero || (req_addr_h[4:3] == 2'd3))) ||
                       line_fill_fire;
    wire [63:0] line_wr_data0 =
        line_fill_fire ? native_read_data_full[63:0] :
        (req_addr_h[4:3] == 2'd0) ? line_beat_data : 64'b0;
    wire [63:0] line_wr_data1 =
        line_fill_fire ? native_read_data_full[127:64] :
        (req_addr_h[4:3] == 2'd1) ? line_beat_data : 64'b0;
    wire [63:0] line_wr_data2 =
        line_fill_fire ? native_read_data_full[191:128] :
        (req_addr_h[4:3] == 2'd2) ? line_beat_data : 64'b0;
    wire [63:0] line_wr_data3 =
        line_fill_fire ? native_read_data_full[255:192] :
        (req_addr_h[4:3] == 2'd3) ? line_beat_data : 64'b0;
    // The true-DP port structure: ONE address per port, the ddr side one
    // true-DP port (the port-A is time-multiplexed over the four ddr-side
    // operations) and the HCLK side the other port. The FSM makes the
    // port-A read and write mutually exclusive, so the shared address is
    // exact. The port-A storage form itself is the per-array normal-mode
    // single-always if/else (the inference template RAM Template 3.1), not
    // the two-always form (which does not infer the intended RAM).
    wire line_a_row_w = line_fill_fire ? req_addr_d[5] :
                        dec_commit_fire ? req_addr_h[5] : 1'b0;
    wire line_a_row_r = rd_line_tag_d[0];
    wire line_a_rd_en = line_phase1a_rd || line_flush_rd_issue;
    wire line_a_wr_any = line_wr_en0 | line_wr_en1 | line_wr_en2 | line_wr_en3;
    // The port-A read issue and the write enables are structurally exclusive;
    // the guard term is removed and the
    // address select is write-priority (a write can never be redirected to
    // the read row). The SIM monitors the exclusivity.
    wire [0:0] line_a_addr = line_a_wr_any ? line_a_row_w : line_a_row_r;
    // Port B: the read enable is the address-phase hit gated by
    // fe_state == FE_READY (HREADY is tied high in the wrapper, so the
    // raw ahb_transfer term can still be asserted while the FE waits).
    wire line_b_rd_en = hclk_read_line_hit && (fe_state == FE_READY);
    // The 16 DPB instances (4 arrays x 4 lanes). The AD map is:
    // AD[13:5]=0, AD[4]=the row (the array index / tag LSB), AD[3:2]=0,
    // AD[1:0]=VCC (the byte enables). Port A: CLKA=ddr_clk,
    // CEA=line_a_rd_en|line_wr_enX (the operation enable: the read
    // capture or the write; on a write WRITE_MODE0=00 holds the DOA, on
    // neither the CE=0 holds it — exactly the former read-register
    // semantics; the flush payload cannot be overwritten by an idle
    // address change), WREA=line_wr_enX, ADA=the write-priority address
    // mux (the rd/wr exclusivity is structural); port B:
    // CLKB=HCLK, CEB=line_b_rd_en,
    // ADB=rd_line_tag_h[0]. DOA/DOB are the synchronous outputs. WRITE_MODE0
    // = 2'b00 (normal), WRITE_MODE1 = 2'b00.
    DPB u_line_mem0_lane0 (
        .DOA(line_a_rd0[15:0]),
        .DOB(line_b_rd0[15:0]),
        .CLKA(ddr_clk),
        .CEA(line_a_rd_en | line_wr_en0),
        .CLKB(HCLK),
        .CEB(line_b_rd_en),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(line_wr_en0),
        .WREB(1'b0),
        .ADA({9'b0, line_a_addr[0], 2'b00, 2'b11}),
        .ADB({9'b0, rd_line_tag_h[0], 2'b00, 2'b11}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(line_wr_data0[15:0]),
        .DIB(16'b0)
    );
    defparam u_line_mem0_lane0.BIT_WIDTH_0 = 16;
    defparam u_line_mem0_lane0.BIT_WIDTH_1 = 16;
    defparam u_line_mem0_lane0.READ_MODE0 = 1'b0;
    defparam u_line_mem0_lane0.READ_MODE1 = 1'b0;
    defparam u_line_mem0_lane0.RESET_MODE = "SYNC";
    defparam u_line_mem0_lane0.WRITE_MODE0 = 2'b00;
    defparam u_line_mem0_lane0.WRITE_MODE1 = 2'b00;
    defparam u_line_mem0_lane0.BLK_SEL_0 = 3'b000;
    defparam u_line_mem0_lane0.BLK_SEL_1 = 3'b000;
    DPB u_line_mem0_lane1 (
        .DOA(line_a_rd0[31:16]),
        .DOB(line_b_rd0[31:16]),
        .CLKA(ddr_clk),
        .CEA(line_a_rd_en | line_wr_en0),
        .CLKB(HCLK),
        .CEB(line_b_rd_en),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(line_wr_en0),
        .WREB(1'b0),
        .ADA({9'b0, line_a_addr[0], 2'b00, 2'b11}),
        .ADB({9'b0, rd_line_tag_h[0], 2'b00, 2'b11}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(line_wr_data0[31:16]),
        .DIB(16'b0)
    );
    defparam u_line_mem0_lane1.BIT_WIDTH_0 = 16;
    defparam u_line_mem0_lane1.BIT_WIDTH_1 = 16;
    defparam u_line_mem0_lane1.READ_MODE0 = 1'b0;
    defparam u_line_mem0_lane1.READ_MODE1 = 1'b0;
    defparam u_line_mem0_lane1.RESET_MODE = "SYNC";
    defparam u_line_mem0_lane1.WRITE_MODE0 = 2'b00;
    defparam u_line_mem0_lane1.WRITE_MODE1 = 2'b00;
    defparam u_line_mem0_lane1.BLK_SEL_0 = 3'b000;
    defparam u_line_mem0_lane1.BLK_SEL_1 = 3'b000;
    DPB u_line_mem0_lane2 (
        .DOA(line_a_rd0[47:32]),
        .DOB(line_b_rd0[47:32]),
        .CLKA(ddr_clk),
        .CEA(line_a_rd_en | line_wr_en0),
        .CLKB(HCLK),
        .CEB(line_b_rd_en),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(line_wr_en0),
        .WREB(1'b0),
        .ADA({9'b0, line_a_addr[0], 2'b00, 2'b11}),
        .ADB({9'b0, rd_line_tag_h[0], 2'b00, 2'b11}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(line_wr_data0[47:32]),
        .DIB(16'b0)
    );
    defparam u_line_mem0_lane2.BIT_WIDTH_0 = 16;
    defparam u_line_mem0_lane2.BIT_WIDTH_1 = 16;
    defparam u_line_mem0_lane2.READ_MODE0 = 1'b0;
    defparam u_line_mem0_lane2.READ_MODE1 = 1'b0;
    defparam u_line_mem0_lane2.RESET_MODE = "SYNC";
    defparam u_line_mem0_lane2.WRITE_MODE0 = 2'b00;
    defparam u_line_mem0_lane2.WRITE_MODE1 = 2'b00;
    defparam u_line_mem0_lane2.BLK_SEL_0 = 3'b000;
    defparam u_line_mem0_lane2.BLK_SEL_1 = 3'b000;
    DPB u_line_mem0_lane3 (
        .DOA(line_a_rd0[63:48]),
        .DOB(line_b_rd0[63:48]),
        .CLKA(ddr_clk),
        .CEA(line_a_rd_en | line_wr_en0),
        .CLKB(HCLK),
        .CEB(line_b_rd_en),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(line_wr_en0),
        .WREB(1'b0),
        .ADA({9'b0, line_a_addr[0], 2'b00, 2'b11}),
        .ADB({9'b0, rd_line_tag_h[0], 2'b00, 2'b11}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(line_wr_data0[63:48]),
        .DIB(16'b0)
    );
    defparam u_line_mem0_lane3.BIT_WIDTH_0 = 16;
    defparam u_line_mem0_lane3.BIT_WIDTH_1 = 16;
    defparam u_line_mem0_lane3.READ_MODE0 = 1'b0;
    defparam u_line_mem0_lane3.READ_MODE1 = 1'b0;
    defparam u_line_mem0_lane3.RESET_MODE = "SYNC";
    defparam u_line_mem0_lane3.WRITE_MODE0 = 2'b00;
    defparam u_line_mem0_lane3.WRITE_MODE1 = 2'b00;
    defparam u_line_mem0_lane3.BLK_SEL_0 = 3'b000;
    defparam u_line_mem0_lane3.BLK_SEL_1 = 3'b000;
    DPB u_line_mem1_lane0 (
        .DOA(line_a_rd1[15:0]),
        .DOB(line_b_rd1[15:0]),
        .CLKA(ddr_clk),
        .CEA(line_a_rd_en | line_wr_en1),
        .CLKB(HCLK),
        .CEB(line_b_rd_en),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(line_wr_en1),
        .WREB(1'b0),
        .ADA({9'b0, line_a_addr[0], 2'b00, 2'b11}),
        .ADB({9'b0, rd_line_tag_h[0], 2'b00, 2'b11}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(line_wr_data1[15:0]),
        .DIB(16'b0)
    );
    defparam u_line_mem1_lane0.BIT_WIDTH_0 = 16;
    defparam u_line_mem1_lane0.BIT_WIDTH_1 = 16;
    defparam u_line_mem1_lane0.READ_MODE0 = 1'b0;
    defparam u_line_mem1_lane0.READ_MODE1 = 1'b0;
    defparam u_line_mem1_lane0.RESET_MODE = "SYNC";
    defparam u_line_mem1_lane0.WRITE_MODE0 = 2'b00;
    defparam u_line_mem1_lane0.WRITE_MODE1 = 2'b00;
    defparam u_line_mem1_lane0.BLK_SEL_0 = 3'b000;
    defparam u_line_mem1_lane0.BLK_SEL_1 = 3'b000;
    DPB u_line_mem1_lane1 (
        .DOA(line_a_rd1[31:16]),
        .DOB(line_b_rd1[31:16]),
        .CLKA(ddr_clk),
        .CEA(line_a_rd_en | line_wr_en1),
        .CLKB(HCLK),
        .CEB(line_b_rd_en),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(line_wr_en1),
        .WREB(1'b0),
        .ADA({9'b0, line_a_addr[0], 2'b00, 2'b11}),
        .ADB({9'b0, rd_line_tag_h[0], 2'b00, 2'b11}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(line_wr_data1[31:16]),
        .DIB(16'b0)
    );
    defparam u_line_mem1_lane1.BIT_WIDTH_0 = 16;
    defparam u_line_mem1_lane1.BIT_WIDTH_1 = 16;
    defparam u_line_mem1_lane1.READ_MODE0 = 1'b0;
    defparam u_line_mem1_lane1.READ_MODE1 = 1'b0;
    defparam u_line_mem1_lane1.RESET_MODE = "SYNC";
    defparam u_line_mem1_lane1.WRITE_MODE0 = 2'b00;
    defparam u_line_mem1_lane1.WRITE_MODE1 = 2'b00;
    defparam u_line_mem1_lane1.BLK_SEL_0 = 3'b000;
    defparam u_line_mem1_lane1.BLK_SEL_1 = 3'b000;
    DPB u_line_mem1_lane2 (
        .DOA(line_a_rd1[47:32]),
        .DOB(line_b_rd1[47:32]),
        .CLKA(ddr_clk),
        .CEA(line_a_rd_en | line_wr_en1),
        .CLKB(HCLK),
        .CEB(line_b_rd_en),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(line_wr_en1),
        .WREB(1'b0),
        .ADA({9'b0, line_a_addr[0], 2'b00, 2'b11}),
        .ADB({9'b0, rd_line_tag_h[0], 2'b00, 2'b11}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(line_wr_data1[47:32]),
        .DIB(16'b0)
    );
    defparam u_line_mem1_lane2.BIT_WIDTH_0 = 16;
    defparam u_line_mem1_lane2.BIT_WIDTH_1 = 16;
    defparam u_line_mem1_lane2.READ_MODE0 = 1'b0;
    defparam u_line_mem1_lane2.READ_MODE1 = 1'b0;
    defparam u_line_mem1_lane2.RESET_MODE = "SYNC";
    defparam u_line_mem1_lane2.WRITE_MODE0 = 2'b00;
    defparam u_line_mem1_lane2.WRITE_MODE1 = 2'b00;
    defparam u_line_mem1_lane2.BLK_SEL_0 = 3'b000;
    defparam u_line_mem1_lane2.BLK_SEL_1 = 3'b000;
    DPB u_line_mem1_lane3 (
        .DOA(line_a_rd1[63:48]),
        .DOB(line_b_rd1[63:48]),
        .CLKA(ddr_clk),
        .CEA(line_a_rd_en | line_wr_en1),
        .CLKB(HCLK),
        .CEB(line_b_rd_en),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(line_wr_en1),
        .WREB(1'b0),
        .ADA({9'b0, line_a_addr[0], 2'b00, 2'b11}),
        .ADB({9'b0, rd_line_tag_h[0], 2'b00, 2'b11}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(line_wr_data1[63:48]),
        .DIB(16'b0)
    );
    defparam u_line_mem1_lane3.BIT_WIDTH_0 = 16;
    defparam u_line_mem1_lane3.BIT_WIDTH_1 = 16;
    defparam u_line_mem1_lane3.READ_MODE0 = 1'b0;
    defparam u_line_mem1_lane3.READ_MODE1 = 1'b0;
    defparam u_line_mem1_lane3.RESET_MODE = "SYNC";
    defparam u_line_mem1_lane3.WRITE_MODE0 = 2'b00;
    defparam u_line_mem1_lane3.WRITE_MODE1 = 2'b00;
    defparam u_line_mem1_lane3.BLK_SEL_0 = 3'b000;
    defparam u_line_mem1_lane3.BLK_SEL_1 = 3'b000;
    DPB u_line_mem2_lane0 (
        .DOA(line_a_rd2[15:0]),
        .DOB(line_b_rd2[15:0]),
        .CLKA(ddr_clk),
        .CEA(line_a_rd_en | line_wr_en2),
        .CLKB(HCLK),
        .CEB(line_b_rd_en),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(line_wr_en2),
        .WREB(1'b0),
        .ADA({9'b0, line_a_addr[0], 2'b00, 2'b11}),
        .ADB({9'b0, rd_line_tag_h[0], 2'b00, 2'b11}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(line_wr_data2[15:0]),
        .DIB(16'b0)
    );
    defparam u_line_mem2_lane0.BIT_WIDTH_0 = 16;
    defparam u_line_mem2_lane0.BIT_WIDTH_1 = 16;
    defparam u_line_mem2_lane0.READ_MODE0 = 1'b0;
    defparam u_line_mem2_lane0.READ_MODE1 = 1'b0;
    defparam u_line_mem2_lane0.RESET_MODE = "SYNC";
    defparam u_line_mem2_lane0.WRITE_MODE0 = 2'b00;
    defparam u_line_mem2_lane0.WRITE_MODE1 = 2'b00;
    defparam u_line_mem2_lane0.BLK_SEL_0 = 3'b000;
    defparam u_line_mem2_lane0.BLK_SEL_1 = 3'b000;
    DPB u_line_mem2_lane1 (
        .DOA(line_a_rd2[31:16]),
        .DOB(line_b_rd2[31:16]),
        .CLKA(ddr_clk),
        .CEA(line_a_rd_en | line_wr_en2),
        .CLKB(HCLK),
        .CEB(line_b_rd_en),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(line_wr_en2),
        .WREB(1'b0),
        .ADA({9'b0, line_a_addr[0], 2'b00, 2'b11}),
        .ADB({9'b0, rd_line_tag_h[0], 2'b00, 2'b11}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(line_wr_data2[31:16]),
        .DIB(16'b0)
    );
    defparam u_line_mem2_lane1.BIT_WIDTH_0 = 16;
    defparam u_line_mem2_lane1.BIT_WIDTH_1 = 16;
    defparam u_line_mem2_lane1.READ_MODE0 = 1'b0;
    defparam u_line_mem2_lane1.READ_MODE1 = 1'b0;
    defparam u_line_mem2_lane1.RESET_MODE = "SYNC";
    defparam u_line_mem2_lane1.WRITE_MODE0 = 2'b00;
    defparam u_line_mem2_lane1.WRITE_MODE1 = 2'b00;
    defparam u_line_mem2_lane1.BLK_SEL_0 = 3'b000;
    defparam u_line_mem2_lane1.BLK_SEL_1 = 3'b000;
    DPB u_line_mem2_lane2 (
        .DOA(line_a_rd2[47:32]),
        .DOB(line_b_rd2[47:32]),
        .CLKA(ddr_clk),
        .CEA(line_a_rd_en | line_wr_en2),
        .CLKB(HCLK),
        .CEB(line_b_rd_en),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(line_wr_en2),
        .WREB(1'b0),
        .ADA({9'b0, line_a_addr[0], 2'b00, 2'b11}),
        .ADB({9'b0, rd_line_tag_h[0], 2'b00, 2'b11}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(line_wr_data2[47:32]),
        .DIB(16'b0)
    );
    defparam u_line_mem2_lane2.BIT_WIDTH_0 = 16;
    defparam u_line_mem2_lane2.BIT_WIDTH_1 = 16;
    defparam u_line_mem2_lane2.READ_MODE0 = 1'b0;
    defparam u_line_mem2_lane2.READ_MODE1 = 1'b0;
    defparam u_line_mem2_lane2.RESET_MODE = "SYNC";
    defparam u_line_mem2_lane2.WRITE_MODE0 = 2'b00;
    defparam u_line_mem2_lane2.WRITE_MODE1 = 2'b00;
    defparam u_line_mem2_lane2.BLK_SEL_0 = 3'b000;
    defparam u_line_mem2_lane2.BLK_SEL_1 = 3'b000;
    DPB u_line_mem2_lane3 (
        .DOA(line_a_rd2[63:48]),
        .DOB(line_b_rd2[63:48]),
        .CLKA(ddr_clk),
        .CEA(line_a_rd_en | line_wr_en2),
        .CLKB(HCLK),
        .CEB(line_b_rd_en),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(line_wr_en2),
        .WREB(1'b0),
        .ADA({9'b0, line_a_addr[0], 2'b00, 2'b11}),
        .ADB({9'b0, rd_line_tag_h[0], 2'b00, 2'b11}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(line_wr_data2[63:48]),
        .DIB(16'b0)
    );
    defparam u_line_mem2_lane3.BIT_WIDTH_0 = 16;
    defparam u_line_mem2_lane3.BIT_WIDTH_1 = 16;
    defparam u_line_mem2_lane3.READ_MODE0 = 1'b0;
    defparam u_line_mem2_lane3.READ_MODE1 = 1'b0;
    defparam u_line_mem2_lane3.RESET_MODE = "SYNC";
    defparam u_line_mem2_lane3.WRITE_MODE0 = 2'b00;
    defparam u_line_mem2_lane3.WRITE_MODE1 = 2'b00;
    defparam u_line_mem2_lane3.BLK_SEL_0 = 3'b000;
    defparam u_line_mem2_lane3.BLK_SEL_1 = 3'b000;
    DPB u_line_mem3_lane0 (
        .DOA(line_a_rd3[15:0]),
        .DOB(line_b_rd3[15:0]),
        .CLKA(ddr_clk),
        .CEA(line_a_rd_en | line_wr_en3),
        .CLKB(HCLK),
        .CEB(line_b_rd_en),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(line_wr_en3),
        .WREB(1'b0),
        .ADA({9'b0, line_a_addr[0], 2'b00, 2'b11}),
        .ADB({9'b0, rd_line_tag_h[0], 2'b00, 2'b11}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(line_wr_data3[15:0]),
        .DIB(16'b0)
    );
    defparam u_line_mem3_lane0.BIT_WIDTH_0 = 16;
    defparam u_line_mem3_lane0.BIT_WIDTH_1 = 16;
    defparam u_line_mem3_lane0.READ_MODE0 = 1'b0;
    defparam u_line_mem3_lane0.READ_MODE1 = 1'b0;
    defparam u_line_mem3_lane0.RESET_MODE = "SYNC";
    defparam u_line_mem3_lane0.WRITE_MODE0 = 2'b00;
    defparam u_line_mem3_lane0.WRITE_MODE1 = 2'b00;
    defparam u_line_mem3_lane0.BLK_SEL_0 = 3'b000;
    defparam u_line_mem3_lane0.BLK_SEL_1 = 3'b000;
    DPB u_line_mem3_lane1 (
        .DOA(line_a_rd3[31:16]),
        .DOB(line_b_rd3[31:16]),
        .CLKA(ddr_clk),
        .CEA(line_a_rd_en | line_wr_en3),
        .CLKB(HCLK),
        .CEB(line_b_rd_en),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(line_wr_en3),
        .WREB(1'b0),
        .ADA({9'b0, line_a_addr[0], 2'b00, 2'b11}),
        .ADB({9'b0, rd_line_tag_h[0], 2'b00, 2'b11}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(line_wr_data3[31:16]),
        .DIB(16'b0)
    );
    defparam u_line_mem3_lane1.BIT_WIDTH_0 = 16;
    defparam u_line_mem3_lane1.BIT_WIDTH_1 = 16;
    defparam u_line_mem3_lane1.READ_MODE0 = 1'b0;
    defparam u_line_mem3_lane1.READ_MODE1 = 1'b0;
    defparam u_line_mem3_lane1.RESET_MODE = "SYNC";
    defparam u_line_mem3_lane1.WRITE_MODE0 = 2'b00;
    defparam u_line_mem3_lane1.WRITE_MODE1 = 2'b00;
    defparam u_line_mem3_lane1.BLK_SEL_0 = 3'b000;
    defparam u_line_mem3_lane1.BLK_SEL_1 = 3'b000;
    DPB u_line_mem3_lane2 (
        .DOA(line_a_rd3[47:32]),
        .DOB(line_b_rd3[47:32]),
        .CLKA(ddr_clk),
        .CEA(line_a_rd_en | line_wr_en3),
        .CLKB(HCLK),
        .CEB(line_b_rd_en),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(line_wr_en3),
        .WREB(1'b0),
        .ADA({9'b0, line_a_addr[0], 2'b00, 2'b11}),
        .ADB({9'b0, rd_line_tag_h[0], 2'b00, 2'b11}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(line_wr_data3[47:32]),
        .DIB(16'b0)
    );
    defparam u_line_mem3_lane2.BIT_WIDTH_0 = 16;
    defparam u_line_mem3_lane2.BIT_WIDTH_1 = 16;
    defparam u_line_mem3_lane2.READ_MODE0 = 1'b0;
    defparam u_line_mem3_lane2.READ_MODE1 = 1'b0;
    defparam u_line_mem3_lane2.RESET_MODE = "SYNC";
    defparam u_line_mem3_lane2.WRITE_MODE0 = 2'b00;
    defparam u_line_mem3_lane2.WRITE_MODE1 = 2'b00;
    defparam u_line_mem3_lane2.BLK_SEL_0 = 3'b000;
    defparam u_line_mem3_lane2.BLK_SEL_1 = 3'b000;
    DPB u_line_mem3_lane3 (
        .DOA(line_a_rd3[63:48]),
        .DOB(line_b_rd3[63:48]),
        .CLKA(ddr_clk),
        .CEA(line_a_rd_en | line_wr_en3),
        .CLKB(HCLK),
        .CEB(line_b_rd_en),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(line_wr_en3),
        .WREB(1'b0),
        .ADA({9'b0, line_a_addr[0], 2'b00, 2'b11}),
        .ADB({9'b0, rd_line_tag_h[0], 2'b00, 2'b11}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(line_wr_data3[63:48]),
        .DIB(16'b0)
    );
    defparam u_line_mem3_lane3.BIT_WIDTH_0 = 16;
    defparam u_line_mem3_lane3.BIT_WIDTH_1 = 16;
    defparam u_line_mem3_lane3.READ_MODE0 = 1'b0;
    defparam u_line_mem3_lane3.READ_MODE1 = 1'b0;
    defparam u_line_mem3_lane3.RESET_MODE = "SYNC";
    defparam u_line_mem3_lane3.WRITE_MODE0 = 2'b00;
    defparam u_line_mem3_lane3.WRITE_MODE1 = 2'b00;
    defparam u_line_mem3_lane3.BLK_SEL_0 = 3'b000;
    defparam u_line_mem3_lane3.BLK_SEL_1 = 3'b000;

    // Write-assembly store: 16 DPB blocks = 4 x 64-bit arrays
    // x 4 x 16-bit lanes x 2 rows (slots). Port A (ddr_clk) is read-only
    // for the native line drain; port B (HCLK) writes beat data with
    // per-DPB byte enables (ADA/ADB[1:0]) for partial/unaligned masks.
    wire [1:0] ca_be_w0l0 = {ca_beat_mask[1], ca_beat_mask[0]};
    wire [15:0] ca_dib_w0l0 = ca_line_beat_data[15:0];
    wire ca_we_w0l0 = ca_wr_capture_fire && (req_addr_h[4:3] == 2'd0) && (|ca_be_w0l0);
    wire [15:0] ca_dob_w0l0;
    wire [1:0] ca_be_w0l1 = {ca_beat_mask[3], ca_beat_mask[2]};
    wire [15:0] ca_dib_w0l1 = ca_line_beat_data[31:16];
    wire ca_we_w0l1 = ca_wr_capture_fire && (req_addr_h[4:3] == 2'd0) && (|ca_be_w0l1);
    wire [15:0] ca_dob_w0l1;
    wire [1:0] ca_be_w0l2 = {ca_beat_mask[5], ca_beat_mask[4]};
    wire [15:0] ca_dib_w0l2 = ca_line_beat_data[47:32];
    wire ca_we_w0l2 = ca_wr_capture_fire && (req_addr_h[4:3] == 2'd0) && (|ca_be_w0l2);
    wire [15:0] ca_dob_w0l2;
    wire [1:0] ca_be_w0l3 = {ca_beat_mask[7], ca_beat_mask[6]};
    wire [15:0] ca_dib_w0l3 = ca_line_beat_data[63:48];
    wire ca_we_w0l3 = ca_wr_capture_fire && (req_addr_h[4:3] == 2'd0) && (|ca_be_w0l3);
    wire [15:0] ca_dob_w0l3;
    wire [1:0] ca_be_w1l0 = {ca_beat_mask[9], ca_beat_mask[8]};
    wire [15:0] ca_dib_w1l0 = ca_line_beat_data[15:0];
    wire ca_we_w1l0 = ca_wr_capture_fire && (req_addr_h[4:3] == 2'd1) && (|ca_be_w1l0);
    wire [15:0] ca_dob_w1l0;
    wire [1:0] ca_be_w1l1 = {ca_beat_mask[11], ca_beat_mask[10]};
    wire [15:0] ca_dib_w1l1 = ca_line_beat_data[31:16];
    wire ca_we_w1l1 = ca_wr_capture_fire && (req_addr_h[4:3] == 2'd1) && (|ca_be_w1l1);
    wire [15:0] ca_dob_w1l1;
    wire [1:0] ca_be_w1l2 = {ca_beat_mask[13], ca_beat_mask[12]};
    wire [15:0] ca_dib_w1l2 = ca_line_beat_data[47:32];
    wire ca_we_w1l2 = ca_wr_capture_fire && (req_addr_h[4:3] == 2'd1) && (|ca_be_w1l2);
    wire [15:0] ca_dob_w1l2;
    wire [1:0] ca_be_w1l3 = {ca_beat_mask[15], ca_beat_mask[14]};
    wire [15:0] ca_dib_w1l3 = ca_line_beat_data[63:48];
    wire ca_we_w1l3 = ca_wr_capture_fire && (req_addr_h[4:3] == 2'd1) && (|ca_be_w1l3);
    wire [15:0] ca_dob_w1l3;
    wire [1:0] ca_be_w2l0 = {ca_beat_mask[17], ca_beat_mask[16]};
    wire [15:0] ca_dib_w2l0 = ca_line_beat_data[15:0];
    wire ca_we_w2l0 = ca_wr_capture_fire && (req_addr_h[4:3] == 2'd2) && (|ca_be_w2l0);
    wire [15:0] ca_dob_w2l0;
    wire [1:0] ca_be_w2l1 = {ca_beat_mask[19], ca_beat_mask[18]};
    wire [15:0] ca_dib_w2l1 = ca_line_beat_data[31:16];
    wire ca_we_w2l1 = ca_wr_capture_fire && (req_addr_h[4:3] == 2'd2) && (|ca_be_w2l1);
    wire [15:0] ca_dob_w2l1;
    wire [1:0] ca_be_w2l2 = {ca_beat_mask[21], ca_beat_mask[20]};
    wire [15:0] ca_dib_w2l2 = ca_line_beat_data[47:32];
    wire ca_we_w2l2 = ca_wr_capture_fire && (req_addr_h[4:3] == 2'd2) && (|ca_be_w2l2);
    wire [15:0] ca_dob_w2l2;
    wire [1:0] ca_be_w2l3 = {ca_beat_mask[23], ca_beat_mask[22]};
    wire [15:0] ca_dib_w2l3 = ca_line_beat_data[63:48];
    wire ca_we_w2l3 = ca_wr_capture_fire && (req_addr_h[4:3] == 2'd2) && (|ca_be_w2l3);
    wire [15:0] ca_dob_w2l3;
    wire [1:0] ca_be_w3l0 = {ca_beat_mask[25], ca_beat_mask[24]};
    wire [15:0] ca_dib_w3l0 = ca_line_beat_data[15:0];
    wire ca_we_w3l0 = ca_wr_capture_fire && (req_addr_h[4:3] == 2'd3) && (|ca_be_w3l0);
    wire [15:0] ca_dob_w3l0;
    wire [1:0] ca_be_w3l1 = {ca_beat_mask[27], ca_beat_mask[26]};
    wire [15:0] ca_dib_w3l1 = ca_line_beat_data[31:16];
    wire ca_we_w3l1 = ca_wr_capture_fire && (req_addr_h[4:3] == 2'd3) && (|ca_be_w3l1);
    wire [15:0] ca_dob_w3l1;
    wire [1:0] ca_be_w3l2 = {ca_beat_mask[29], ca_beat_mask[28]};
    wire [15:0] ca_dib_w3l2 = ca_line_beat_data[47:32];
    wire ca_we_w3l2 = ca_wr_capture_fire && (req_addr_h[4:3] == 2'd3) && (|ca_be_w3l2);
    wire [15:0] ca_dob_w3l2;
    wire [1:0] ca_be_w3l3 = {ca_beat_mask[31], ca_beat_mask[30]};
    wire [15:0] ca_dib_w3l3 = ca_line_beat_data[63:48];
    wire ca_we_w3l3 = ca_wr_capture_fire && (req_addr_h[4:3] == 2'd3) && (|ca_be_w3l3);
    wire [15:0] ca_dob_w3l3;
    DPB u_wa_mem0_lane0 (
        .DOA(ca_wa_rd0[15:0]),
        .DOB(ca_dob_w0l0),
        .CLKA(ddr_clk),
        .CEA(ca_wr_dpb_rd_issue),
        .CLKB(HCLK),
        .CEB(ca_we_w0l0),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(1'b0),
        .WREB(ca_we_w0l0),
        .ADA({9'b0, ca_wr_dpb_rd_row, 2'b00, 2'b11}),
        .ADB({9'b0, ca_beat_slot, 2'b00, ca_be_w0l0}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(16'b0),
        .DIB(ca_dib_w0l0)
    );
    defparam u_wa_mem0_lane0.BIT_WIDTH_0 = 16;
    defparam u_wa_mem0_lane0.BIT_WIDTH_1 = 16;
    defparam u_wa_mem0_lane0.READ_MODE0 = 1'b0;
    defparam u_wa_mem0_lane0.READ_MODE1 = 1'b0;
    defparam u_wa_mem0_lane0.RESET_MODE = "SYNC";
    defparam u_wa_mem0_lane0.WRITE_MODE0 = 2'b00;
    defparam u_wa_mem0_lane0.WRITE_MODE1 = 2'b00;
    defparam u_wa_mem0_lane0.BLK_SEL_0 = 3'b000;
    defparam u_wa_mem0_lane0.BLK_SEL_1 = 3'b000;
    DPB u_wa_mem0_lane1 (
        .DOA(ca_wa_rd0[31:16]),
        .DOB(ca_dob_w0l1),
        .CLKA(ddr_clk),
        .CEA(ca_wr_dpb_rd_issue),
        .CLKB(HCLK),
        .CEB(ca_we_w0l1),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(1'b0),
        .WREB(ca_we_w0l1),
        .ADA({9'b0, ca_wr_dpb_rd_row, 2'b00, 2'b11}),
        .ADB({9'b0, ca_beat_slot, 2'b00, ca_be_w0l1}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(16'b0),
        .DIB(ca_dib_w0l1)
    );
    defparam u_wa_mem0_lane1.BIT_WIDTH_0 = 16;
    defparam u_wa_mem0_lane1.BIT_WIDTH_1 = 16;
    defparam u_wa_mem0_lane1.READ_MODE0 = 1'b0;
    defparam u_wa_mem0_lane1.READ_MODE1 = 1'b0;
    defparam u_wa_mem0_lane1.RESET_MODE = "SYNC";
    defparam u_wa_mem0_lane1.WRITE_MODE0 = 2'b00;
    defparam u_wa_mem0_lane1.WRITE_MODE1 = 2'b00;
    defparam u_wa_mem0_lane1.BLK_SEL_0 = 3'b000;
    defparam u_wa_mem0_lane1.BLK_SEL_1 = 3'b000;
    DPB u_wa_mem0_lane2 (
        .DOA(ca_wa_rd0[47:32]),
        .DOB(ca_dob_w0l2),
        .CLKA(ddr_clk),
        .CEA(ca_wr_dpb_rd_issue),
        .CLKB(HCLK),
        .CEB(ca_we_w0l2),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(1'b0),
        .WREB(ca_we_w0l2),
        .ADA({9'b0, ca_wr_dpb_rd_row, 2'b00, 2'b11}),
        .ADB({9'b0, ca_beat_slot, 2'b00, ca_be_w0l2}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(16'b0),
        .DIB(ca_dib_w0l2)
    );
    defparam u_wa_mem0_lane2.BIT_WIDTH_0 = 16;
    defparam u_wa_mem0_lane2.BIT_WIDTH_1 = 16;
    defparam u_wa_mem0_lane2.READ_MODE0 = 1'b0;
    defparam u_wa_mem0_lane2.READ_MODE1 = 1'b0;
    defparam u_wa_mem0_lane2.RESET_MODE = "SYNC";
    defparam u_wa_mem0_lane2.WRITE_MODE0 = 2'b00;
    defparam u_wa_mem0_lane2.WRITE_MODE1 = 2'b00;
    defparam u_wa_mem0_lane2.BLK_SEL_0 = 3'b000;
    defparam u_wa_mem0_lane2.BLK_SEL_1 = 3'b000;
    DPB u_wa_mem0_lane3 (
        .DOA(ca_wa_rd0[63:48]),
        .DOB(ca_dob_w0l3),
        .CLKA(ddr_clk),
        .CEA(ca_wr_dpb_rd_issue),
        .CLKB(HCLK),
        .CEB(ca_we_w0l3),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(1'b0),
        .WREB(ca_we_w0l3),
        .ADA({9'b0, ca_wr_dpb_rd_row, 2'b00, 2'b11}),
        .ADB({9'b0, ca_beat_slot, 2'b00, ca_be_w0l3}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(16'b0),
        .DIB(ca_dib_w0l3)
    );
    defparam u_wa_mem0_lane3.BIT_WIDTH_0 = 16;
    defparam u_wa_mem0_lane3.BIT_WIDTH_1 = 16;
    defparam u_wa_mem0_lane3.READ_MODE0 = 1'b0;
    defparam u_wa_mem0_lane3.READ_MODE1 = 1'b0;
    defparam u_wa_mem0_lane3.RESET_MODE = "SYNC";
    defparam u_wa_mem0_lane3.WRITE_MODE0 = 2'b00;
    defparam u_wa_mem0_lane3.WRITE_MODE1 = 2'b00;
    defparam u_wa_mem0_lane3.BLK_SEL_0 = 3'b000;
    defparam u_wa_mem0_lane3.BLK_SEL_1 = 3'b000;
    DPB u_wa_mem1_lane0 (
        .DOA(ca_wa_rd1[15:0]),
        .DOB(ca_dob_w1l0),
        .CLKA(ddr_clk),
        .CEA(ca_wr_dpb_rd_issue),
        .CLKB(HCLK),
        .CEB(ca_we_w1l0),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(1'b0),
        .WREB(ca_we_w1l0),
        .ADA({9'b0, ca_wr_dpb_rd_row, 2'b00, 2'b11}),
        .ADB({9'b0, ca_beat_slot, 2'b00, ca_be_w1l0}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(16'b0),
        .DIB(ca_dib_w1l0)
    );
    defparam u_wa_mem1_lane0.BIT_WIDTH_0 = 16;
    defparam u_wa_mem1_lane0.BIT_WIDTH_1 = 16;
    defparam u_wa_mem1_lane0.READ_MODE0 = 1'b0;
    defparam u_wa_mem1_lane0.READ_MODE1 = 1'b0;
    defparam u_wa_mem1_lane0.RESET_MODE = "SYNC";
    defparam u_wa_mem1_lane0.WRITE_MODE0 = 2'b00;
    defparam u_wa_mem1_lane0.WRITE_MODE1 = 2'b00;
    defparam u_wa_mem1_lane0.BLK_SEL_0 = 3'b000;
    defparam u_wa_mem1_lane0.BLK_SEL_1 = 3'b000;
    DPB u_wa_mem1_lane1 (
        .DOA(ca_wa_rd1[31:16]),
        .DOB(ca_dob_w1l1),
        .CLKA(ddr_clk),
        .CEA(ca_wr_dpb_rd_issue),
        .CLKB(HCLK),
        .CEB(ca_we_w1l1),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(1'b0),
        .WREB(ca_we_w1l1),
        .ADA({9'b0, ca_wr_dpb_rd_row, 2'b00, 2'b11}),
        .ADB({9'b0, ca_beat_slot, 2'b00, ca_be_w1l1}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(16'b0),
        .DIB(ca_dib_w1l1)
    );
    defparam u_wa_mem1_lane1.BIT_WIDTH_0 = 16;
    defparam u_wa_mem1_lane1.BIT_WIDTH_1 = 16;
    defparam u_wa_mem1_lane1.READ_MODE0 = 1'b0;
    defparam u_wa_mem1_lane1.READ_MODE1 = 1'b0;
    defparam u_wa_mem1_lane1.RESET_MODE = "SYNC";
    defparam u_wa_mem1_lane1.WRITE_MODE0 = 2'b00;
    defparam u_wa_mem1_lane1.WRITE_MODE1 = 2'b00;
    defparam u_wa_mem1_lane1.BLK_SEL_0 = 3'b000;
    defparam u_wa_mem1_lane1.BLK_SEL_1 = 3'b000;
    DPB u_wa_mem1_lane2 (
        .DOA(ca_wa_rd1[47:32]),
        .DOB(ca_dob_w1l2),
        .CLKA(ddr_clk),
        .CEA(ca_wr_dpb_rd_issue),
        .CLKB(HCLK),
        .CEB(ca_we_w1l2),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(1'b0),
        .WREB(ca_we_w1l2),
        .ADA({9'b0, ca_wr_dpb_rd_row, 2'b00, 2'b11}),
        .ADB({9'b0, ca_beat_slot, 2'b00, ca_be_w1l2}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(16'b0),
        .DIB(ca_dib_w1l2)
    );
    defparam u_wa_mem1_lane2.BIT_WIDTH_0 = 16;
    defparam u_wa_mem1_lane2.BIT_WIDTH_1 = 16;
    defparam u_wa_mem1_lane2.READ_MODE0 = 1'b0;
    defparam u_wa_mem1_lane2.READ_MODE1 = 1'b0;
    defparam u_wa_mem1_lane2.RESET_MODE = "SYNC";
    defparam u_wa_mem1_lane2.WRITE_MODE0 = 2'b00;
    defparam u_wa_mem1_lane2.WRITE_MODE1 = 2'b00;
    defparam u_wa_mem1_lane2.BLK_SEL_0 = 3'b000;
    defparam u_wa_mem1_lane2.BLK_SEL_1 = 3'b000;
    DPB u_wa_mem1_lane3 (
        .DOA(ca_wa_rd1[63:48]),
        .DOB(ca_dob_w1l3),
        .CLKA(ddr_clk),
        .CEA(ca_wr_dpb_rd_issue),
        .CLKB(HCLK),
        .CEB(ca_we_w1l3),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(1'b0),
        .WREB(ca_we_w1l3),
        .ADA({9'b0, ca_wr_dpb_rd_row, 2'b00, 2'b11}),
        .ADB({9'b0, ca_beat_slot, 2'b00, ca_be_w1l3}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(16'b0),
        .DIB(ca_dib_w1l3)
    );
    defparam u_wa_mem1_lane3.BIT_WIDTH_0 = 16;
    defparam u_wa_mem1_lane3.BIT_WIDTH_1 = 16;
    defparam u_wa_mem1_lane3.READ_MODE0 = 1'b0;
    defparam u_wa_mem1_lane3.READ_MODE1 = 1'b0;
    defparam u_wa_mem1_lane3.RESET_MODE = "SYNC";
    defparam u_wa_mem1_lane3.WRITE_MODE0 = 2'b00;
    defparam u_wa_mem1_lane3.WRITE_MODE1 = 2'b00;
    defparam u_wa_mem1_lane3.BLK_SEL_0 = 3'b000;
    defparam u_wa_mem1_lane3.BLK_SEL_1 = 3'b000;
    DPB u_wa_mem2_lane0 (
        .DOA(ca_wa_rd2[15:0]),
        .DOB(ca_dob_w2l0),
        .CLKA(ddr_clk),
        .CEA(ca_wr_dpb_rd_issue),
        .CLKB(HCLK),
        .CEB(ca_we_w2l0),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(1'b0),
        .WREB(ca_we_w2l0),
        .ADA({9'b0, ca_wr_dpb_rd_row, 2'b00, 2'b11}),
        .ADB({9'b0, ca_beat_slot, 2'b00, ca_be_w2l0}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(16'b0),
        .DIB(ca_dib_w2l0)
    );
    defparam u_wa_mem2_lane0.BIT_WIDTH_0 = 16;
    defparam u_wa_mem2_lane0.BIT_WIDTH_1 = 16;
    defparam u_wa_mem2_lane0.READ_MODE0 = 1'b0;
    defparam u_wa_mem2_lane0.READ_MODE1 = 1'b0;
    defparam u_wa_mem2_lane0.RESET_MODE = "SYNC";
    defparam u_wa_mem2_lane0.WRITE_MODE0 = 2'b00;
    defparam u_wa_mem2_lane0.WRITE_MODE1 = 2'b00;
    defparam u_wa_mem2_lane0.BLK_SEL_0 = 3'b000;
    defparam u_wa_mem2_lane0.BLK_SEL_1 = 3'b000;
    DPB u_wa_mem2_lane1 (
        .DOA(ca_wa_rd2[31:16]),
        .DOB(ca_dob_w2l1),
        .CLKA(ddr_clk),
        .CEA(ca_wr_dpb_rd_issue),
        .CLKB(HCLK),
        .CEB(ca_we_w2l1),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(1'b0),
        .WREB(ca_we_w2l1),
        .ADA({9'b0, ca_wr_dpb_rd_row, 2'b00, 2'b11}),
        .ADB({9'b0, ca_beat_slot, 2'b00, ca_be_w2l1}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(16'b0),
        .DIB(ca_dib_w2l1)
    );
    defparam u_wa_mem2_lane1.BIT_WIDTH_0 = 16;
    defparam u_wa_mem2_lane1.BIT_WIDTH_1 = 16;
    defparam u_wa_mem2_lane1.READ_MODE0 = 1'b0;
    defparam u_wa_mem2_lane1.READ_MODE1 = 1'b0;
    defparam u_wa_mem2_lane1.RESET_MODE = "SYNC";
    defparam u_wa_mem2_lane1.WRITE_MODE0 = 2'b00;
    defparam u_wa_mem2_lane1.WRITE_MODE1 = 2'b00;
    defparam u_wa_mem2_lane1.BLK_SEL_0 = 3'b000;
    defparam u_wa_mem2_lane1.BLK_SEL_1 = 3'b000;
    DPB u_wa_mem2_lane2 (
        .DOA(ca_wa_rd2[47:32]),
        .DOB(ca_dob_w2l2),
        .CLKA(ddr_clk),
        .CEA(ca_wr_dpb_rd_issue),
        .CLKB(HCLK),
        .CEB(ca_we_w2l2),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(1'b0),
        .WREB(ca_we_w2l2),
        .ADA({9'b0, ca_wr_dpb_rd_row, 2'b00, 2'b11}),
        .ADB({9'b0, ca_beat_slot, 2'b00, ca_be_w2l2}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(16'b0),
        .DIB(ca_dib_w2l2)
    );
    defparam u_wa_mem2_lane2.BIT_WIDTH_0 = 16;
    defparam u_wa_mem2_lane2.BIT_WIDTH_1 = 16;
    defparam u_wa_mem2_lane2.READ_MODE0 = 1'b0;
    defparam u_wa_mem2_lane2.READ_MODE1 = 1'b0;
    defparam u_wa_mem2_lane2.RESET_MODE = "SYNC";
    defparam u_wa_mem2_lane2.WRITE_MODE0 = 2'b00;
    defparam u_wa_mem2_lane2.WRITE_MODE1 = 2'b00;
    defparam u_wa_mem2_lane2.BLK_SEL_0 = 3'b000;
    defparam u_wa_mem2_lane2.BLK_SEL_1 = 3'b000;
    DPB u_wa_mem2_lane3 (
        .DOA(ca_wa_rd2[63:48]),
        .DOB(ca_dob_w2l3),
        .CLKA(ddr_clk),
        .CEA(ca_wr_dpb_rd_issue),
        .CLKB(HCLK),
        .CEB(ca_we_w2l3),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(1'b0),
        .WREB(ca_we_w2l3),
        .ADA({9'b0, ca_wr_dpb_rd_row, 2'b00, 2'b11}),
        .ADB({9'b0, ca_beat_slot, 2'b00, ca_be_w2l3}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(16'b0),
        .DIB(ca_dib_w2l3)
    );
    defparam u_wa_mem2_lane3.BIT_WIDTH_0 = 16;
    defparam u_wa_mem2_lane3.BIT_WIDTH_1 = 16;
    defparam u_wa_mem2_lane3.READ_MODE0 = 1'b0;
    defparam u_wa_mem2_lane3.READ_MODE1 = 1'b0;
    defparam u_wa_mem2_lane3.RESET_MODE = "SYNC";
    defparam u_wa_mem2_lane3.WRITE_MODE0 = 2'b00;
    defparam u_wa_mem2_lane3.WRITE_MODE1 = 2'b00;
    defparam u_wa_mem2_lane3.BLK_SEL_0 = 3'b000;
    defparam u_wa_mem2_lane3.BLK_SEL_1 = 3'b000;
    DPB u_wa_mem3_lane0 (
        .DOA(ca_wa_rd3[15:0]),
        .DOB(ca_dob_w3l0),
        .CLKA(ddr_clk),
        .CEA(ca_wr_dpb_rd_issue),
        .CLKB(HCLK),
        .CEB(ca_we_w3l0),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(1'b0),
        .WREB(ca_we_w3l0),
        .ADA({9'b0, ca_wr_dpb_rd_row, 2'b00, 2'b11}),
        .ADB({9'b0, ca_beat_slot, 2'b00, ca_be_w3l0}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(16'b0),
        .DIB(ca_dib_w3l0)
    );
    defparam u_wa_mem3_lane0.BIT_WIDTH_0 = 16;
    defparam u_wa_mem3_lane0.BIT_WIDTH_1 = 16;
    defparam u_wa_mem3_lane0.READ_MODE0 = 1'b0;
    defparam u_wa_mem3_lane0.READ_MODE1 = 1'b0;
    defparam u_wa_mem3_lane0.RESET_MODE = "SYNC";
    defparam u_wa_mem3_lane0.WRITE_MODE0 = 2'b00;
    defparam u_wa_mem3_lane0.WRITE_MODE1 = 2'b00;
    defparam u_wa_mem3_lane0.BLK_SEL_0 = 3'b000;
    defparam u_wa_mem3_lane0.BLK_SEL_1 = 3'b000;
    DPB u_wa_mem3_lane1 (
        .DOA(ca_wa_rd3[31:16]),
        .DOB(ca_dob_w3l1),
        .CLKA(ddr_clk),
        .CEA(ca_wr_dpb_rd_issue),
        .CLKB(HCLK),
        .CEB(ca_we_w3l1),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(1'b0),
        .WREB(ca_we_w3l1),
        .ADA({9'b0, ca_wr_dpb_rd_row, 2'b00, 2'b11}),
        .ADB({9'b0, ca_beat_slot, 2'b00, ca_be_w3l1}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(16'b0),
        .DIB(ca_dib_w3l1)
    );
    defparam u_wa_mem3_lane1.BIT_WIDTH_0 = 16;
    defparam u_wa_mem3_lane1.BIT_WIDTH_1 = 16;
    defparam u_wa_mem3_lane1.READ_MODE0 = 1'b0;
    defparam u_wa_mem3_lane1.READ_MODE1 = 1'b0;
    defparam u_wa_mem3_lane1.RESET_MODE = "SYNC";
    defparam u_wa_mem3_lane1.WRITE_MODE0 = 2'b00;
    defparam u_wa_mem3_lane1.WRITE_MODE1 = 2'b00;
    defparam u_wa_mem3_lane1.BLK_SEL_0 = 3'b000;
    defparam u_wa_mem3_lane1.BLK_SEL_1 = 3'b000;
    DPB u_wa_mem3_lane2 (
        .DOA(ca_wa_rd3[47:32]),
        .DOB(ca_dob_w3l2),
        .CLKA(ddr_clk),
        .CEA(ca_wr_dpb_rd_issue),
        .CLKB(HCLK),
        .CEB(ca_we_w3l2),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(1'b0),
        .WREB(ca_we_w3l2),
        .ADA({9'b0, ca_wr_dpb_rd_row, 2'b00, 2'b11}),
        .ADB({9'b0, ca_beat_slot, 2'b00, ca_be_w3l2}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(16'b0),
        .DIB(ca_dib_w3l2)
    );
    defparam u_wa_mem3_lane2.BIT_WIDTH_0 = 16;
    defparam u_wa_mem3_lane2.BIT_WIDTH_1 = 16;
    defparam u_wa_mem3_lane2.READ_MODE0 = 1'b0;
    defparam u_wa_mem3_lane2.READ_MODE1 = 1'b0;
    defparam u_wa_mem3_lane2.RESET_MODE = "SYNC";
    defparam u_wa_mem3_lane2.WRITE_MODE0 = 2'b00;
    defparam u_wa_mem3_lane2.WRITE_MODE1 = 2'b00;
    defparam u_wa_mem3_lane2.BLK_SEL_0 = 3'b000;
    defparam u_wa_mem3_lane2.BLK_SEL_1 = 3'b000;
    DPB u_wa_mem3_lane3 (
        .DOA(ca_wa_rd3[63:48]),
        .DOB(ca_dob_w3l3),
        .CLKA(ddr_clk),
        .CEA(ca_wr_dpb_rd_issue),
        .CLKB(HCLK),
        .CEB(ca_we_w3l3),
        .OCEA(1'b0),
        .OCEB(1'b0),
        .RESETA(1'b0),
        .RESETB(1'b0),
        .WREA(1'b0),
        .WREB(ca_we_w3l3),
        .ADA({9'b0, ca_wr_dpb_rd_row, 2'b00, 2'b11}),
        .ADB({9'b0, ca_beat_slot, 2'b00, ca_be_w3l3}),
        .BLKSELA(3'b000),
        .BLKSELB(3'b000),
        .DIA(16'b0),
        .DIB(ca_dib_w3l3)
    );
    defparam u_wa_mem3_lane3.BIT_WIDTH_0 = 16;
    defparam u_wa_mem3_lane3.BIT_WIDTH_1 = 16;
    defparam u_wa_mem3_lane3.READ_MODE0 = 1'b0;
    defparam u_wa_mem3_lane3.READ_MODE1 = 1'b0;
    defparam u_wa_mem3_lane3.RESET_MODE = "SYNC";
    defparam u_wa_mem3_lane3.WRITE_MODE0 = 2'b00;
    defparam u_wa_mem3_lane3.WRITE_MODE1 = 2'b00;
    defparam u_wa_mem3_lane3.BLK_SEL_0 = 3'b000;
    defparam u_wa_mem3_lane3.BLK_SEL_1 = 3'b000;

    // The injection hooks are sampled in the DDR clock domain. The consume
    // flags and toggles are owned by the command FSM block below.
    // HRESETN is OR-ed into the reset so an SoC DDR reset also clears the
    // DDR-domain engine state (otherwise a sticky block survives it).
    always @(posedge ddr_clk or negedge rst_all_n) begin
        if (!rst_all_n) begin
            inj_block_cmd_d1 <= 1'b0;
            inj_block_cmd_d2 <= 1'b0;
            inj_drop_resp_d1 <= 1'b0;
            inj_drop_resp_d2 <= 1'b0;
        end
        else begin
            inj_block_cmd_d1 <= inj_block_cmd;
            inj_block_cmd_d2 <= inj_block_cmd_d1;
            inj_drop_resp_d1 <= inj_drop_resp;
            inj_drop_resp_d2 <= inj_drop_resp_d1;
        end
    end

    // HRESETN is OR-ed into the reset so an SoC DDR reset also clears the
    // DDR-domain engine state (otherwise a sticky block survives it).
    // Single async clear (SUG949 3.2 rule 5): rst_n, or a
    // frontend-only HRESETN reset while the line is not dirty). The normal
    // updates reproduce the FSM's actual last-assignment order:
    //   case updates (only outside the hreset/abort branches)
    //   > !rd_line_en_sync / !init_calib_complete clears (also during
    //     hreset/abort, since they precede the if-chain)
    //   > hold.
    wire l_case_active = (hreset_d2 || (ddr_state == DDR_REARM)) &&
                         (abort_toggle_d2 == abort_toggle_seen_d);
    wire l_capture    = l_case_active && (ddr_state == DDR_IDLE) &&
                        init_calib_complete && dec_valid_d;
    wire l_write_done = l_case_active && (ddr_state == DDR_WRITE_WAIT) &&
                        line_dirty_d && init_calib_complete &&
                        write_command_done && write_data_done;
    wire l_read_done  = l_case_active && (ddr_state == DDR_READ_WAIT) &&
                        init_calib_complete && native_read_valid && native_read_end;
    wire l_read_timeout = l_case_active && (ddr_state == DDR_READ_WAIT) &&
                          init_calib_complete &&
                          !(native_read_valid && native_read_end) && (&timeout_count);
    wire l_quar_done  = l_case_active && (ddr_state == DDR_WRITE_QUAR) &&
                        write_command_done && write_data_done;
    wire l_valid_pre_clear = (!rd_line_en_sync) || (!init_calib_complete);
    wire l_read_install = l_read_done && rd_line_en_sync && !line_dirty_d;

    wire [25:0] l_tag_next   = l_capture ? req_addr_h[30:5] :
                               l_read_install ? req_addr_d[30:5] :
                               rd_line_tag_d;
    wire        l_valid_next = ca_wr_invalidate_d ? 1'b0 :
                               l_capture ? 1'b0 :
                               l_write_done ? 1'b0 :
                               l_read_done ? (rd_line_en_sync && !line_dirty_d) :
                               l_read_timeout ? 1'b0 :
                               l_quar_done ? 1'b0 :
                               l_valid_pre_clear ? 1'b0 :
                               rd_line_valid_d;
    wire [31:0] l_mask_next  = l_capture ? line_mask_with_beat :
                               (l_write_done || l_quar_done) ? 32'b0 :
                               line_mask_d;
    wire        l_dirty_next = l_capture ? 1'b1 :
                               (l_write_done || l_quar_done) ? 1'b0 :
                               line_dirty_d;

    always @(posedge ddr_clk or negedge line_clr_n) begin
        if (!line_clr_n) begin
            rd_line_tag_d   <= 26'b0;
            rd_line_valid_d <= 1'b0;
            line_mask_d     <= 32'b0;
            line_dirty_d    <= 1'b0;
        end
        else if (HRESETN) begin
            rd_line_tag_d   <= l_tag_next;
            rd_line_valid_d <= l_valid_next;
            line_mask_d     <= l_mask_next;
            line_dirty_d    <= l_dirty_next;
        end
    end

    always @(posedge ddr_clk or negedge rst_all_n) begin
        if (!rst_all_n) begin
            req_toggle_d1     <= 1'b0;
            req_toggle_d2     <= 1'b0;
            req_toggle_seen_d <= 1'b0;
            abort_toggle_d1   <= 1'b0;
            abort_toggle_d2   <= 1'b0;
            abort_toggle_seen_d <= 1'b0;
            abort_ack_d       <= 1'b0;
            ddr_state         <= DDR_REARM;
            req_addr_d        <= 32'b0;
            req_addr_dr_lo0   <= 3'b0;
            req_addr_dr_lo1   <= 3'b0;
            req_addr_dr_lo2   <= 3'b0;
            req_addr_dr_lo3   <= 3'b0;
            req_addr_dr_hi    <= 2'b0;
            req_size_d        <= 3'b0;
            req_write_d       <= 1'b0;
            timeout_count     <= 24'b0;
            timeout_run_d     <= 1'b0;
            drain_timeout_count <= 24'b0;
            purge_count_d     <= 8'b0;
            dq_recover_d      <= 1'b0;
            command_accepted_d <= 1'b0;
            write_data_accepted_d <= 1'b0;
            ddr_ready_d       <= 1'b0;
            ddr_blocked_d     <= 1'b0;
            rearm_count_d     <= 3'b0;
            recovery_calib_low_d <= 1'b0;
            request_valid_d   <= 1'b1;
            rd_line_en_d1     <= 1'b0;
            rd_line_en_d2     <= 1'b0;
            rd_line_hit_tgl_r <= 1'b0;
            rd_line_hit_q     <= 1'b0;
            line_tag_match_q  <= 1'b0;
            dec_valid_d      <= 1'b0;
            resp_toggle_d     <= 1'b0;
            resp_data_d       <= 64'b0;
            resp_line_d       <= 1'b0;
            resp_error_d      <= 1'b0;
            inj_drop_consumed_d     <= 1'b0;
            inj_block_consume_tgl_r <= 1'b0;
            inj_drop_consume_tgl_r  <= 1'b0;
            ca_wr_quar_seen_d <= 1'b0;
        end
        else begin
            rd_line_en_d1 <= rd_line_en;
            rd_line_en_d2 <= rd_line_en_d1;
            line_tag_match_q <= line_tag_match;
            if (!rd_line_en_sync) begin
                rd_line_hit_q   <= 1'b0;
            end
            req_toggle_d1 <= req_toggle_h;
            req_toggle_d2 <= req_toggle_d1;
            abort_toggle_d1 <= abort_toggle_h;
            abort_toggle_d2 <= abort_toggle_d1;

            // The drain/quarantine watchdog counts only while parked there.
            if ((ddr_state != DDR_READ_DRAIN) &&
                (ddr_state != DDR_WRITE_QUAR))
                drain_timeout_count <= 24'b0;

            // The purge counter runs only while the controller is held reset.
            if (ddr_state != DDR_PURGE)
                purge_count_d <= 8'b0;

            if (!init_calib_complete) begin
                recovery_calib_low_d <= 1'b1;
            end

            // The drop one-shot stays latched until the tap releases the
            // level, so a re-read inside the acknowledgement window cannot be
            // withheld twice. Owned here with the set point below.
            if (!inj_drop_resp_sync)
                inj_drop_consumed_d <= 1'b0;

            // Update the registered timeout-run enable every
            // non-reset ddr_clk, including the hreset/abort branches (the
            // value is unused there; those branches clear timeout_count).
            // It is high only after a full IDLE+dirty cycle, and drops on
            // the first non-IDLE or clean cycle.
            timeout_run_d <= (ddr_state == DDR_IDLE) && line_dirty_d;

            // The write-drain watchdog event also raises the
            // sticky recover event (same telemetry as the legacy QUAR path).
            if (ca_wr_to_event_d)
                dq_recover_d <= 1'b1;

            if (!hreset_d2 && ddr_state != DDR_REARM) begin
                ddr_ready_d <= 1'b0;
                timeout_count <= 24'b0;
                // A frontend-only reset during a pending decision cancels
                // the dec without an OK response; the retained line stays.
                dec_valid_d <= 1'b0;
                // The fail-closed sticky overrides every other
                // reset-branch disposition; a single reset can never move the
                // bridge out of the blocked read path.
                if (drain_fail_closed_q)
                    ddr_state <= DDR_READ_DRAIN;
                else if (ddr_state == DDR_READ_WAIT)
                    ddr_state <= DDR_READ_DRAIN;
                else if ((ddr_state == DDR_WRITE_WAIT) &&
                         (command_accepted_d ^ write_data_accepted_d))
                    ddr_state <= DDR_WRITE_QUAR;
                else if ((ddr_state == DDR_READ_DRAIN) ||
                         (ddr_state == DDR_WRITE_QUAR) ||
                         (ddr_state == DDR_PURGE))
                    ddr_state <= ddr_state;
                else begin
                    ddr_state <= DDR_REARM;
                    rearm_count_d <= 3'b0;
                end
            end
            else begin

            if (abort_toggle_d2 != abort_toggle_seen_d) begin
                abort_toggle_seen_d <= abort_toggle_d2;
                abort_ack_d <= abort_toggle_d2;
                ddr_ready_d <= 1'b0;
                ddr_blocked_d <= 1'b1;
                timeout_count <= 24'b0;
                // An abort during a pending decision cancels the dec
                // without an OK response; the line follows the QUAR/drain path.
                dec_valid_d <= 1'b0;
                // An abort landing on the read path,
                // on DDR_READ_DRAIN itself, or with the sticky set never maps
                // to DDR_WRITE_QUAR (which has runtime exits); it stays on
                // the fail-closed read-drain path.
                if (ddr_state == DDR_READ_WAIT || ddr_state == DDR_READ_CMD ||
                    ddr_state == DDR_READ_DRAIN || drain_fail_closed_q)
                    ddr_state <= DDR_READ_DRAIN;
                else if (ddr_state == DDR_WRITE_WAIT)
                    ddr_state <= DDR_WRITE_QUAR;
                else
                    ddr_state <= DDR_WRITE_QUAR;
            end
            else begin

            case (ddr_state)
                DDR_REARM: begin
                    ddr_ready_d <= 1'b0;
                    ddr_blocked_d <= 1'b0;
                    timeout_count <= 24'b0;
                    command_accepted_d <= 1'b0;
                    write_data_accepted_d <= 1'b0;
                    // With the sticky set (e.g. immediately
                    // after a single-reset release, which always re-enters
                    // DDR_REARM through the FSM per-reset async reset), the
                    // bridge returns to the fail-closed read drain without
                    // waiting for or entering DDR_IDLE.
                    if (drain_fail_closed_q) begin
                        ddr_blocked_d <= 1'b1;
                        rearm_count_d <= 3'b0;
                        ddr_state <= DDR_READ_DRAIN;
                    end
                    else if (hreset_d2 && init_calib_complete) begin
                        // Completion additionally requires the
                        // controller-reset witness. With a frontend-only
                        // reset outstanding (rstn_witness_q == 0) the count
                        // wraps harmlessly and the bridge stays parked with
                        // ddr_ready_d == 0 and no native command until a
                        // rst_n-containing reset resets the controller.
                        if ((rearm_count_d == 3'd4) && rstn_witness_q) begin
                            req_toggle_seen_d <= req_toggle_d2;
                            ddr_ready_d <= 1'b1;
                            ddr_blocked_d <= 1'b0;
                            recovery_calib_low_d <= 1'b0;
                            ddr_state <= DDR_IDLE;
                        end
                        else
                            rearm_count_d <= rearm_count_d + 1'b1;
                    end
                    else
                        rearm_count_d <= 3'b0;
                end

                DDR_IDLE: begin
                    ddr_blocked_d <= 1'b0;
                    command_accepted_d <= 1'b0;
                    write_data_accepted_d <= 1'b0;
                    if (!init_calib_complete) begin
                        dec_valid_d <= 1'b0;
                        ddr_ready_d <= 1'b0;
                        rearm_count_d <= 3'b0;
                        ddr_state <= DDR_REARM;
                    end
                    else if (ca_wr_state_d == CA_WR_QUAR) begin
                        // Write-drain quarantine: block new frontend work
                        // while the retained line keeps offering its missing
                        // native half with its own payload.
                        ddr_ready_d <= 1'b0;
                        ddr_blocked_d <= 1'b1;
                        timeout_count <= 24'b0;
                        ca_wr_quar_seen_d <= 1'b1;
                    end
                    else if (ca_wr_quar_seen_d) begin
                        // Exited write quarantine cleanly: fresh rearm epoch.
                        ca_wr_quar_seen_d <= 1'b0;
                        ddr_ready_d <= 1'b0;
                        ddr_blocked_d <= 1'b0;
                        rearm_count_d <= 3'b0;
                        ddr_state <= DDR_REARM;
                    end
                    else if (ca_wr_is_active) begin
                        // One line handoff/drain in flight; read service is
                        // ordered behind all writes by the HCLK frontend.
                        ddr_blocked_d <= 1'b0;
                        timeout_count <= 24'b0;
                    end
                    else if (dec_valid_d) begin
                        // Stage-2: commit the armed decision from the
                        // registered flag. The live frontend-held sources
                        // (req_addr_h/req_size_h/req_wdata_h/req_write_h/
                        // req_toggle_d2) are stable across the one-cycle
                        // decision. The reset/abort/calibration cancels are
                        // priority branches and clear the flag without an OK;
                        // no line-state snapshot compare is needed.
                        dec_valid_d <= 1'b0;
                        timeout_count <= 24'b0;
                        req_toggle_seen_d <= req_toggle_d2;
                        req_addr_d        <= req_addr_h;
                        req_addr_dr_lo0   <= req_addr_h[2:0];
                        req_addr_dr_lo1   <= req_addr_h[2:0];
                        req_addr_dr_lo2   <= req_addr_h[2:0];
                        req_addr_dr_lo3   <= req_addr_h[2:0];
                        req_addr_dr_hi    <= req_addr_h[4:3];
                        req_size_d        <= req_size_h;
                        req_write_d       <= 1'b1;
                        request_valid_d   <= request_valid_src;
                        rd_line_hit_q     <= 1'b0;
                        if (line_full)
                            ddr_state <= DDR_WRITE_WAIT;
                        else
                            ddr_state <= DDR_IDLE;
                        resp_data_d   <= 64'b0;
                        resp_line_d   <= 1'b0;
                        resp_error_d  <= 1'b0;
                        resp_toggle_d <= ~resp_toggle_d;
                    end
                    else if (req_toggle_d2 != req_toggle_seen_d) begin
                        // A dirty line is drained before a read, a different
                        // line, or a same-quarter write is captured. The new
                        // request remains pending in the HCLK frontend and is
                        // re-evaluated after the drain.
                        if (line_capture_fire) begin
                            // Stage-1: arm the registered capture flag
                            // from the line-capture equations; the commit happens
                            // on the next ddr cycle. The request stays
                            // pending (req_toggle_seen_d not advanced).
                            dec_valid_d <= 1'b1;
                            timeout_count <= 24'b0;
                            ddr_state <= DDR_IDLE;
                        end
                        else if (!req_write_h && !line_dirty_d) begin
                            req_toggle_seen_d <= req_toggle_d2;
                            req_addr_d        <= req_addr_h;
                            req_addr_dr_lo0   <= req_addr_h[2:0];
                            req_addr_dr_lo1   <= req_addr_h[2:0];
                            req_addr_dr_lo2   <= req_addr_h[2:0];
                            req_addr_dr_lo3   <= req_addr_h[2:0];
                            req_addr_dr_hi    <= req_addr_h[4:3];
                            req_size_d        <= req_size_h;
                            req_write_d       <= 1'b0;
                            request_valid_d   <= request_valid_src;
                            rd_line_hit_q     <= read_line_hit_src;
                            timeout_count     <= 24'b0;
                            ddr_state <= DDR_READ_CMD;
                        end
                        else begin
                            // preserve the pending request; drain the dirty line
                            timeout_count <= 24'b0;
                            ddr_state <= DDR_WRITE_WAIT;
                        end
                    end
                    else if (timeout_run_d && line_dirty_d &&
                             (timeout_count == LINE_TIMEOUT_LIMIT)) begin
                        timeout_count <= 24'b0;
                        ddr_state <= DDR_WRITE_WAIT;
                    end
                    else if (timeout_run_d && line_dirty_d) begin
                        timeout_count <= timeout_count + 1'b1;
                    end
                    else begin
                        timeout_count <= 24'b0;
                    end
                end

                DDR_WRITE_WAIT: begin
                    if (!line_dirty_d) begin
                        ddr_state <= DDR_IDLE;
                    end
                    else if (!init_calib_complete) begin
                        ddr_ready_d <= 1'b0;
                        timeout_count <= 24'b0;
                        ddr_state <= DDR_WRITE_QUAR;
                    end
                    else if (write_command_done && write_data_done) begin
                        command_accepted_d <= write_command_done;
                        write_data_accepted_d <= write_data_done;
                        timeout_count <= 24'b0;
                        ddr_state <= DDR_IDLE;
                    end
                    else if (&timeout_count) begin
                        // A WRITE_WAIT entry is always the background line
                        // flush; the AHB beats were acknowledged at capture,
                        // so there is no pending response to produce here. The
                        // write fails closed into the QUAR with the line
                        // retained for the drain; the watchdog / bounce / purge
                        // govern the exit.
                        command_accepted_d <= write_command_done;
                        write_data_accepted_d <= write_data_done;
                        ddr_ready_d <= 1'b0;
                        timeout_count <= 24'b0;
                        ddr_state <= DDR_WRITE_QUAR;
                    end
                    else begin
                        if (native_cmd_fire)
                            command_accepted_d <= 1'b1;
                        if (native_write_fire)
                            write_data_accepted_d <= 1'b1;
                        timeout_count <= timeout_count + 1'b1;
                    end
                end

                DDR_READ_CMD: begin
                    if (!request_valid) begin
                        resp_data_d <= 64'b0;
                        resp_line_d <= 1'b0;
                        resp_error_d <= 1'b1;
                        resp_toggle_d <= ~resp_toggle_d;
                        ddr_state <= DDR_IDLE;
                        if (inj_block_cmd_sync)
                            inj_block_consume_tgl_r <= ~inj_block_consume_tgl_r;
                    end
                    else if (!init_calib_complete) begin
                        resp_data_d <= 64'b0;
                        resp_line_d <= 1'b0;
                        resp_error_d <= 1'b1;
                        resp_toggle_d <= ~resp_toggle_d;
                        ddr_ready_d <= 1'b0;
                        rearm_count_d <= 3'b0;
                        ddr_state <= DDR_REARM;
                        if (inj_block_cmd_sync)
                            inj_block_consume_tgl_r <= ~inj_block_consume_tgl_r;
                    end
                    else if (read_line_hit) begin
                        // 32-byte line hit: no native command, same response
                        // mailbox and identical AHB data/mask semantics.
                        rd_line_hit_tgl_r <= ~rd_line_hit_tgl_r;
                        // The raw quarter word; the HCLK side applies the
                        // lane mask (the DDR-side barrel is removed).
                        resp_data_d   <= rd_line_word;
                        resp_line_d   <= 1'b1;
                        resp_error_d  <= 1'b0;
                        resp_toggle_d <= ~resp_toggle_d;
                        timeout_count <= 24'b0;
                        ddr_state     <= DDR_IDLE;
                    end
                    else if (native_cmd_fire) begin
                        timeout_count <= 24'b0;
                        ddr_state <= DDR_READ_WAIT;
                    end
                    else if (&timeout_count) begin
                        resp_data_d <= 64'b0;
                        resp_line_d <= 1'b0;
                        resp_error_d <= 1'b1;
                        resp_toggle_d <= ~resp_toggle_d;
                        ddr_state <= DDR_IDLE;
                        if (inj_block_cmd_sync)
                            inj_block_consume_tgl_r <= ~inj_block_consume_tgl_r;
                    end
                    else
                        timeout_count <= timeout_count + 1'b1;
                end

                DDR_READ_WAIT: begin
                    if (!init_calib_complete) begin
                        resp_data_d <= 64'b0;
                        resp_line_d <= 1'b0;
                        resp_error_d <= 1'b1;
                        resp_toggle_d <= ~resp_toggle_d;
                        ddr_ready_d <= 1'b0;
                        ddr_state <= DDR_READ_DRAIN;
                    end
                    else if (native_read_valid && native_read_end) begin
                        if (!inj_drop_resp_sync || inj_drop_consumed_d) begin
                            resp_data_d   <= native_read_data;
                            resp_line_d   <= 1'b0;
                            resp_error_d  <= 1'b0;
                            resp_toggle_d <= ~resp_toggle_d;
                        end
                        else begin
                            inj_drop_consumed_d    <= 1'b1;
                            inj_drop_consume_tgl_r <= ~inj_drop_consume_tgl_r;
                        end
                        ddr_state      <= DDR_IDLE;
                        timeout_count  <= 24'b0;
                    end
                    else if (&timeout_count) begin
                        resp_data_d   <= 64'b0;
                        resp_line_d   <= 1'b0;
                        resp_error_d  <= 1'b1;
                        resp_toggle_d <= ~resp_toggle_d;
                        ddr_ready_d    <= 1'b0;
                        recovery_calib_low_d <= 1'b0;
                        ddr_state      <= DDR_READ_DRAIN;
                    end
                    else begin
                        timeout_count <= timeout_count + 1'b1;
                    end
                end

                DDR_READ_DRAIN: begin
                    ddr_ready_d <= 1'b0;
                    ddr_blocked_d <= 1'b1;
                    timeout_count <= 24'b0;
                    // While drain_fail_closed_q == 0 the
                    // pre-timeout exits keep same-edge priority: a late read
                    // or a calibration low->high recovery re-arms. Once the
                    // watchdog fires, the sticky is set by
                    // its single-authority block on this same edge (qualified
                    // set term; the same-edge exit conditions above are
                    // excluded there) and the state never leaves
                    // DDR_READ_DRAIN: no late read, calibration bounce,
                    // timeout re-fire, abort, or single reset can exit, issue
                    // a native request, install a read line tag, or raise
                    // ddr_ready_d. Only a dual reset (both rst_n and HRESETN
                    // low) clears the sticky and re-arms through DDR_REARM.
                    // The read-drain path never enters DDR_PURGE.
                    if (!drain_fail_closed_q &&
                        ((native_read_valid && native_read_end) ||
                         (recovery_calib_low_d && init_calib_complete))) begin
                        rearm_count_d <= 3'b0;
                        ddr_state <= DDR_REARM;
                    end
                    else if (!drain_fail_closed_q &&
                             (DRAIN_TIMEOUT_LIMIT != 24'b0) &&
                             (drain_timeout_count == DRAIN_TIMEOUT_LIMIT)) begin
                        dq_recover_d <= 1'b1;
                        rearm_count_d <= 3'b0;
                        // drain_fail_closed_q <= 1 is set by its own
                        // single-authority block on this same edge;
                        // ddr_state stays DDR_READ_DRAIN.
                    end
                    else if (!drain_fail_closed_q)
                        drain_timeout_count <= drain_timeout_count + 1'b1;
                end

                DDR_WRITE_QUAR: begin
                    ddr_ready_d <= 1'b0;
                    ddr_blocked_d <= 1'b1;
                    timeout_count <= 24'b0;
                    // Latch the accepted halves here too,
                    // so a command accepted alone on the first QUAR cycle
                    // (the +1 data-ready gate makes that deterministic on a
                    // direct QUAR entry) is not re-offered with the data.
                    if (native_cmd_fire)
                        command_accepted_d <= 1'b1;
                    if (native_write_fire)
                        write_data_accepted_d <= 1'b1;
                    // The watchdog update is governed only by the
                    // registered-only enable above, deliberately placed outside
                    // the exit-condition else-chain below (which no longer
                    // assigns drain_timeout_count). This keeps the counter CE
                    // off the req_size_d/native_cmd_en combinational cone.
                    if (drain_count_quar_ce)
                        drain_timeout_count <= drain_timeout_count + 1'b1;
                    // The half-issued write is drained to completion
                    // with its OWN payload (native_addr/native_write_data are
                    // still line state; native_cmd_en and native_write_en above
                    // keep offering the missing half).
                    // Once the controller has accepted both halves the write is
                    // terminated cleanly and it is safe to re-arm. No new AHB
                    // request can have been loaded meanwhile: the frontend stays
                    // in FE_QUAR until ddr_ready rises after DDR_REARM.
                    if (write_command_done && write_data_done) begin
                        rearm_count_d <= 3'b0;
                        ddr_state <= DDR_REARM;
                    end
                    // Original live exit: a calibration low->high bounce is a
                    // controller state reset. Still honoured; a retained dirty
                    // line is drained after re-arm.
                    else if (recovery_calib_low_d && init_calib_complete) begin
                        rearm_count_d <= 3'b0;
                        ddr_state <= DDR_REARM;
                    end
                    // Report at DRAIN_TIMEOUT_LIMIT, keep draining with the
                    // retained payload, and only if the missing half still has
                    // not arrived at PURGE_TIMEOUT_LIMIT (purge enabled) enter
                    // DDR_PURGE. With purge disabled (PURGE_TIMEOUT_LIMIT==0) this
                    // is the original report-only fail-stop. The purge resets the
                    // controller so a half-issued native transaction cannot pair
                    // with a later request.
                    else begin
                        if ((DRAIN_TIMEOUT_LIMIT != 24'b0) &&
                            (drain_timeout_count == DRAIN_TIMEOUT_LIMIT))
                            dq_recover_d <= 1'b1;
                        if ((PURGE_TIMEOUT_LIMIT != 24'b0) &&
                            (drain_timeout_count == PURGE_TIMEOUT_LIMIT)) begin
                            dq_recover_d <= 1'b1;
                            rearm_count_d <= 3'b0;
                            ddr_state <= DDR_PURGE;
                        end
                    end
                end

                DDR_PURGE: begin
                    // Bounded controller purge (unreachable while
                    // PURGE_TIMEOUT_LIMIT==0). ctrl_rst_n is held low; the engine
                    // then waits for a fresh calibration epoch in DDR_REARM. No
                    // new request reaches the controller until that completes, so
                    // a pre-purge half-issued transaction cannot pair with a
                    // post-purge one.
                    ddr_ready_d <= 1'b0;
                    ddr_blocked_d <= 1'b1;
                    timeout_count <= 24'b0;
                    command_accepted_d <= 1'b0;
                    write_data_accepted_d <= 1'b0;
                    if ((purge_count_d == PURGE_RESET_CYCLES) &&
                        !init_calib_complete) begin
                        rearm_count_d <= 3'b0;
                        ddr_state <= DDR_REARM;
                    end
                    else
                        purge_count_d <= purge_count_d + 1'b1;
                end

                default: begin
                    ddr_ready_d <= 1'b0;
                    ddr_blocked_d <= 1'b0;
                    rearm_count_d <= 3'b0;
                    ddr_state <= DDR_REARM;
                end
            endcase
            end
            end
            // Write-drain contract: the first write
            // handoff/drain unconditionally clears the DDR read-line hit flag
            // before any subsequent read can use the old line store.
            if (ca_wr_detect)
                rd_line_hit_q <= 1'b0;
        end
    end

    // Synchronize the DDR-domain backend write-quarantine level to HCLK
    // (2-FF level crossing; same style as ddr_ready/blocked).
    always @(posedge HCLK or negedge ca_rst_all_n) begin
        if (!ca_rst_all_n) begin
            ca_wr_quar_h1 <= 1'b0;
            ca_wr_quar_h2 <= 1'b0;
        end
        else begin
            ca_wr_quar_h1 <= ca_wr_quar_level_d;
            ca_wr_quar_h2 <= ca_wr_quar_h1;
        end
    end

    // DDR-domain write-drain FSM. One line handoff in flight;
    // native command and write-data are issued sequentially (cmd then data)
    // with separate accepted flags; the own-payload QUAR path keeps offering
    // only the missing half. Reset/calibration loss returns to IDLE with the
    // handshake idle; the HCLK descriptors/FIFO re-offer retained lines.
    always @(posedge ddr_clk or negedge ca_rst_all_n) begin
        if (!ca_rst_all_n) begin
            ca_wr_state_d <= CA_WR_IDLE;
            ca_wr_req_d1 <= 1'b0;
            ca_wr_req_d2 <= 1'b0;
            ca_wr_req_seen_d <= 1'b0;
            ca_wr_ack_toggle_d <= 1'b0;
            ca_wr_cur_tag_d <= 26'd0;
            ca_wr_cur_mask_d <= 32'd0;
            ca_wr_cmd_done_d <= 1'b0;
            ca_wr_data_done_d <= 1'b0;
            ca_wr_timeout_count_d <= 24'd0;
            ca_wr_to_event_d <= 1'b0;
        end
        else if (!init_calib_complete) begin
            ca_wr_state_d <= CA_WR_IDLE;
            ca_wr_req_d1 <= 1'b0;
            ca_wr_req_d2 <= 1'b0;
            ca_wr_req_seen_d <= 1'b0;
            ca_wr_ack_toggle_d <= 1'b0;
            ca_wr_cur_tag_d <= 26'd0;
            ca_wr_cur_mask_d <= 32'd0;
            ca_wr_cmd_done_d <= 1'b0;
            ca_wr_data_done_d <= 1'b0;
            ca_wr_timeout_count_d <= 24'd0;
            ca_wr_to_event_d <= 1'b0;
        end
        else begin
            ca_wr_req_d1 <= ca_wr_req_toggle_h;
            ca_wr_req_d2 <= ca_wr_req_d1;
            case (ca_wr_state_d)
                CA_WR_IDLE: begin
                    ca_wr_cmd_done_d <= 1'b0;
                    ca_wr_data_done_d <= 1'b0;
                    ca_wr_timeout_count_d <= 24'd0;
                    if (ca_wr_detect) begin
                        ca_wr_req_seen_d <= ca_wr_req_d2;
                        ca_wr_cur_tag_d <= ca_wr_meta_tag_h;
                        ca_wr_cur_mask_d <= ca_wr_meta_mask_h;
                        ca_wr_state_d <= CA_WR_CMD;
                    end
                end
                CA_WR_CMD: begin
                    if (native_cmd_fire) begin
                        ca_wr_cmd_done_d <= 1'b1;
                        ca_wr_state_d <= CA_WR_DATA;
                        ca_wr_timeout_count_d <= 24'd0;
                    end
                    else if ((DRAIN_TIMEOUT_LIMIT != 24'b0) &&
                             (ca_wr_timeout_count_d == DRAIN_TIMEOUT_LIMIT)) begin
                        ca_wr_state_d <= CA_WR_QUAR;
                        ca_wr_to_event_d <= 1'b1;
                    end
                    else if (ca_wr_timeout_count_d < 24'hffffff) begin
                        ca_wr_timeout_count_d <= ca_wr_timeout_count_d + 1'b1;
                    end
                end
                CA_WR_DATA: begin
                    if (native_write_fire) begin
                        ca_wr_data_done_d <= 1'b1;
                        ca_wr_ack_toggle_d <= ~ca_wr_ack_toggle_d;
                        ca_wr_state_d <= CA_WR_IDLE;
                        ca_wr_timeout_count_d <= 24'd0;
                    end
                    else if ((DRAIN_TIMEOUT_LIMIT != 24'b0) &&
                             (ca_wr_timeout_count_d == DRAIN_TIMEOUT_LIMIT)) begin
                        ca_wr_state_d <= CA_WR_QUAR;
                        ca_wr_to_event_d <= 1'b1;
                    end
                    else if (ca_wr_timeout_count_d < 24'hffffff) begin
                        ca_wr_timeout_count_d <= ca_wr_timeout_count_d + 1'b1;
                    end
                end
                CA_WR_QUAR: begin
                    if ((ca_wr_cmd_done_d ||
                         (native_cmd_fire && ca_wr_cmd_need)) &&
                        (ca_wr_data_done_d ||
                         (native_write_fire && ca_wr_data_need))) begin
                        ca_wr_cmd_done_d <= 1'b1;
                        ca_wr_data_done_d <= 1'b1;
                        ca_wr_ack_toggle_d <= ~ca_wr_ack_toggle_d;
                        ca_wr_state_d <= CA_WR_IDLE;
                        ca_wr_timeout_count_d <= 24'd0;
                    end
                    else begin
                        if (native_cmd_fire && ca_wr_cmd_need)
                            ca_wr_cmd_done_d <= 1'b1;
                        if (native_write_fire && ca_wr_data_need)
                            ca_wr_data_done_d <= 1'b1;
                        if ((DRAIN_TIMEOUT_LIMIT != 24'b0) &&
                            (ca_wr_timeout_count_d == DRAIN_TIMEOUT_LIMIT))
                            ca_wr_to_event_d <= 1'b1;
                        if (ca_wr_timeout_count_d < 24'hffffff)
                            ca_wr_timeout_count_d <= ca_wr_timeout_count_d + 1'b1;
                    end
                end
                default: ca_wr_state_d <= CA_WR_IDLE;
            endcase
        end
    end

    DDR3_Memory_Interface_Top u_DDR3_Memory_Interface_Top
    (
        .clk                 (ddr_clk_in),
        .pll_stop            (pll_stop),
        .memory_clk          (memory_clk),
        .pll_lock            (pll_lock),
        .rst_n               (ctrl_rst_n),
        .cmd_ready           (native_cmd_ready),
        .cmd                 (native_cmd),
        .cmd_en              (native_cmd_en),
        .addr                (native_addr),
        .wr_data_rdy         (native_write_ready),
        .wr_data             (native_write_data),
        .wr_data_en          (native_write_en),
        .wr_data_end         (native_write_end),
        .wr_data_mask        (native_write_mask),
        .rd_data             (native_read_data_full),
        .rd_data_valid       (native_read_valid),
        .rd_data_end         (native_read_end),
        .sr_req              (1'b0),
        .ref_req             (1'b0),
        .sr_ack              (),
        .ref_ack             (),
        .init_calib_complete (init_calib_complete),
        .clk_out             (ddr_clk),
        .ddr_rst             (),
        .burst               (1'b1),
        .O_ddr_addr          (ddr_addr),
        .O_ddr_ba            (ddr_ba),
        .O_ddr_cs_n          (ddr_cs_n),
        .O_ddr_ras_n         (ddr_ras_n),
        .O_ddr_cas_n         (ddr_cas_n),
        .O_ddr_we_n          (ddr_we_n),
        .O_ddr_clk           (ddr_ck),
        .O_ddr_clk_n         (ddr_ck_n),
        .O_ddr_cke           (ddr_cke),
        .O_ddr_odt           (ddr_odt),
        .O_ddr_reset_n       (ddr_reset_n),
        .O_ddr_dqm           (ddr_dm),
        .IO_ddr_dq           (ddr_dq),
        .IO_ddr_dqs          (ddr_dqs),
        .IO_ddr_dqs_n        (ddr_dqs_n)
    );

endmodule
