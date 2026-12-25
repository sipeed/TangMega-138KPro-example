// sata_drp_subsystem: single owner of the PHY DRP port.
//
// The GTR12 SerDes exposes one DRP/UPAR master port, but three independent
// init-time tasks need it:
//
//   eidle  : drive TX electrical idle through CSR 0x90_09a4 (level request)
//   seq    : replay a rate-table CSR sequence (one-shot per rate change)
//   debug  : single manual CSR write from the bring-up console
//
// This module is the only place that knows about arbitration. Everything
// above it (top / host PHY-init / OOB TX) just states intent:
// "hold TX in eidle" and "load table N", and observes the handshakes.
//
// Layering:
//   top ............... board pins, clock domains, CDC bridges
//   sata_drp_subsystem  arbitration + task ownership   <-- this file
//   sata_drp_arb        per-transaction grant, no preemption
//   sata_drp_eidle      eidle readback / apply task
//   sata_hp11_drp_seq   table replay task
//   sata_drp_ctrl       one DRP transaction
//
// Both tasks run in the DRP clock domain and hold their request as a level,
// so no pulse stretching is required here.
module sata_drp_subsystem #(
    parameter integer HP11_TIMEOUT_CYCLES = 6750,
    parameter [31:0] RELOCK_RELEASE_WORD = 32'h000A2213
) (
    input  wire        clk,
    input  wire        rst_n,

    // Eidle task (level: 1 = hold TX in electrical idle)
    input  wire        eidle_req,
    input  wire [23:0] eidle_csr_addr,
    output wire        eidle_applied,
    output wire        eidle_csr_normal,
    output wire [7:0]  eidle_probe_count,
    output wire        eidle_busy,
    output wire [31:0] eidle_reset,

    // Debug write task (1-cycle start, busy until the write is accepted)
    input  wire        dbg_wr_start,
    input  wire [23:0] dbg_addr,
    input  wire [31:0] dbg_wrdata,
    output wire        dbg_busy,

    // Debug read task (one-shot; ignored while a write is pending)
    input  wire        dbg_rd_start,
    input  wire [23:0] dbg_rd_addr,
    output wire        dbg_rd_busy,
    output wire        dbg_rd_done,
    output wire [31:0] dbg_rd_data,

    // Table replay task (one-shot start, completed by done/error)
    input  wire        seq_start,
    input  wire        seq_enable,
    input  wire        seq_cancel,
    input  wire [3:0]  seq_table_id,
    output wire        seq_busy,
    output wire        seq_done,
    output wire        seq_error,
    output wire        seq_commit,
    output wire        seq_commit_t12,

    // PHY DRP port (arbitrated, exactly one master drives it)
    output wire [23:0] drp_addr,
    output wire        drp_wren,
    output wire [31:0] drp_wrdata,
    output wire [7:0]  drp_strb,
    output wire        drp_rden,
    input  wire        drp_ready,
    input  wire        drp_rdvld,
    input  wire [31:0] drp_rddata,
    input  wire        drp_resp
);

    // ---- eidle master <-> arbiter
    wire [23:0] e_addr;
    wire        e_wren;
    wire [31:0] e_wrdata;
    wire [7:0]  e_strb;
    wire        e_rden;
    wire        e_ready;
    wire        e_rdvld;
    wire [31:0] e_rddata;
    wire        e_resp;

    // ---- table-replay master <-> arbiter
    wire [23:0] s_addr;
    wire        s_wren;
    wire [31:0] s_wrdata;
    wire [7:0]  s_strb;
    wire        s_rden;
    wire        s_ready;
    wire        s_rdvld;
    wire [31:0] s_rddata;
    wire        s_resp;

    // The active host table sequencer owns the arbitrated sequence port.
    wire [23:0] h_addr;
    wire        h_wren;
    wire [31:0] h_wrdata;
    wire [7:0]  h_strb;
    wire        h_rden;
    wire        h_busy, h_done, h_error;
    wire        h_timeout;
    wire        h_commit;
    wire        h_commit_t12;
    wire [8:0]  h_index;
    wire [2:0]  arb_owner;
    wire        arb_eidle_pending;

    assign s_addr   = h_addr;
    assign s_wren   = h_wren;
    assign s_wrdata = h_wrdata;
    assign s_strb   = h_strb;
    assign s_rden   = h_rden;
    assign seq_busy = h_busy;
    assign seq_done = h_done;
    assign seq_error = h_error;
    assign seq_commit = h_commit;
    assign seq_commit_t12 = h_commit_t12;

    // ---- debug master <-> arbiter
    // One transaction at a time.  The read FSM and the console write share
    // this master; a start is accepted only while both are idle.
    reg  [23:0] dbg_addr_q;
    reg  [31:0] dbg_data_q;
    reg         dbg_wren_q;
    reg         dbg_rden_q;
    reg  [23:0] dbg_rd_addr_q;
    reg  [31:0] dbg_rddata_q;
    reg         dbg_rd_done_q;
    wire        dbg_ready;
    wire        dbg_rdvld;
    wire [31:0] dbg_rddata;
    wire        dbg_resp;

    wire d_req = dbg_wren_q | dbg_rden_q;
    wire d_rden = dbg_rden_q;
    wire [23:0] d_addr = dbg_rden_q ? dbg_rd_addr_q : dbg_addr_q;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            dbg_wren_q    <= 1'b0;
            dbg_addr_q    <= 24'b0;
            dbg_data_q    <= 32'b0;
            dbg_rden_q    <= 1'b0;
            dbg_rd_addr_q <= 24'b0;
            dbg_rddata_q  <= 32'b0;
            dbg_rd_done_q <= 1'b0;
        end else begin
            dbg_rd_done_q <= 1'b0;
            if (dbg_wr_start && !dbg_wren_q && !dbg_rden_q) begin
                dbg_wren_q <= 1'b1;
                dbg_addr_q <= dbg_addr;
                dbg_data_q <= dbg_wrdata;
            end else if (dbg_ready) begin
                dbg_wren_q <= 1'b0;
            end
            if (dbg_rd_start && !dbg_wr_start && !dbg_wren_q && !dbg_rden_q) begin
                dbg_rden_q    <= 1'b1;
                dbg_rd_addr_q <= dbg_rd_addr;
            end else if (dbg_rden_q && dbg_rdvld) begin
                dbg_rden_q    <= 1'b0;
                dbg_rddata_q  <= dbg_rddata;
                dbg_rd_done_q <= 1'b1;
            end
        end
    end

    assign dbg_busy    = dbg_wren_q;
    assign dbg_rd_busy = dbg_rden_q;
    assign dbg_rd_done = dbg_rd_done_q;
    assign dbg_rd_data = dbg_rddata_q;

    // A transaction is requested by either a write strobe or a read strobe.
    wire e_req = e_wren | e_rden;
    wire s_req = s_wren | s_rden;

    sata_drp_eidle u_eidle (
        .clk         (clk),
        .rst_n       (rst_n),
        .eidle_req   (eidle_req),
        .csr_addr    (eidle_csr_addr),
        .applied     (eidle_applied),
        .eidle_csr_normal      (eidle_csr_normal),
        .eidle_reset (eidle_reset),
        .probe_count(eidle_probe_count),
        .busy        (eidle_busy),
        .drp_addr    (e_addr),
        .drp_wren    (e_wren),
        .drp_wrdata  (e_wrdata),
        .drp_strb    (e_strb),
        .drp_rden    (e_rden),
        .drp_ready   (e_ready),
        .drp_rdvld   (e_rdvld),
        .drp_rddata  (e_rddata),
        .drp_resp    (e_resp)
    );

    sata_hp11_drp_seq #(
        .TIMEOUT_CYCLES(HP11_TIMEOUT_CYCLES),
        .RELOCK_RELEASE_WORD(RELOCK_RELEASE_WORD)
    ) u_hp11_seq (
        .clk         (clk),
        .rst_n       (rst_n),
        .start       (seq_start),
        .cancel      (seq_cancel),
        .enable      (seq_enable),
        .table_id    (seq_table_id),
        .busy        (h_busy),
        .done        (h_done),
        .error       (h_error),
        .timeout     (h_timeout),
        .seq_commit  (h_commit),
        .commit_t12  (h_commit_t12),
        .index       (h_index),
        .drp_addr    (h_addr),
        .drp_wren    (h_wren),
        .drp_wrdata  (h_wrdata),
        .drp_strb    (h_strb),
        .drp_rden    (h_rden),
        .drp_ready   (s_ready),
        .drp_rdvld   (s_rdvld),
        .drp_rddata  (s_rddata),
        .drp_resp    (s_resp)
    );

    sata_drp_arb u_arb (
        .clk          (clk),
        .rst_n        (rst_n),
        .e_req        (e_req),
        .e_addr       (e_addr),
        .e_wren       (e_wren),
        .e_wrdata     (e_wrdata),
        .e_strb       (e_strb),
        .e_rden       (e_rden),
        .e_ready      (e_ready),
        .e_rdvld      (e_rdvld),
        .e_rddata     (e_rddata),
        .e_resp       (e_resp),
        .d_req        (d_req),
        .d_addr       (d_addr),
        .d_wren       (dbg_wren_q),
        .d_wrdata     (dbg_data_q),
        .d_strb       (8'hff),
        .d_rden       (d_rden),
        .d_ready      (dbg_ready),
        .d_rdvld      (dbg_rdvld),
        .d_rddata     (dbg_rddata),
        .d_resp       (dbg_resp),
        .s_req        (s_req),
        .s_addr       (s_addr),
        .s_wren       (s_wren),
        .s_wrdata     (s_wrdata),
        .s_strb       (s_strb),
        .s_rden       (s_rden),
        .s_ready      (s_ready),
        .s_rdvld      (s_rdvld),
        .s_rddata     (s_rddata),
        .s_resp       (s_resp),
        .drp_addr     (drp_addr),
        .drp_wren     (drp_wren),
        .drp_wrdata   (drp_wrdata),
        .drp_strb     (drp_strb),
        .drp_rden     (drp_rden),
        .drp_ready    (drp_ready),
        .drp_rdvld    (drp_rdvld),
        .drp_rddata   (drp_rddata),
        .drp_resp     (drp_resp),
        .active_owner (arb_owner),
        .eidle_pending(arb_eidle_pending)
    );

    wire _unused_hp11_status = &{1'b0, h_timeout, h_index,
                                  arb_owner, arb_eidle_pending, dbg_resp};

endmodule
