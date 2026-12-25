// sata_t2a_poke: SFP1/Q1LN1 TX-driver trim writer.
//
// Writes the 0x908304/08/0c presets (low-only or combined) through a
// private sata_drp_ctrl whose DRP port is muxed with the boot eidle path at
// the loopback level. Each entry is write-then-read; the last readback,
// done and error stickies are exposed for the console. Trigger inputs are
// toggle bits (edge-detected here); the loopback converts console pulses.
//
// Does not touch the OOB TX/RX path or any detector threshold.

module sata_t2a_poke (
    input  wire        clk,            // drp_clk_o
    input  wire        rst_n,          // eidle_rst_n
    input  wire        enable,         // eidle_boot_done: never steal boot
    input  wire        trig_low_tgl,   // CDC'd toggle: run low-only triple
    input  wire        trig_comb_tgl,  // CDC'd toggle: run combined triple
    input  wire        trig_read_tgl,  // CDC'd toggle: read-only triple
    output reg         busy,
    output reg         done,           // sticky until next trigger
    output reg         err,            // sticky: drp_resp seen
    output reg  [31:0] last_rdata,     // readback of last entry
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

    // Q1LN1 driver trim registers.
    localparam [23:0] T2A_A0 = 24'h908304;
    localparam [23:0] T2A_A1 = 24'h908308;
    localparam [23:0] T2A_A2 = 24'h90830c;
    // low-only halves.
    localparam [31:0] T2A_L0 = 32'h00000BFF;
    localparam [31:0] T2A_L1 = 32'h000001FF;
    localparam [31:0] T2A_L2 = 32'h00000003;
    // combined halves.
    localparam [31:0] T2A_C0 = 32'h0BFF0BFF;
    localparam [31:0] T2A_C1 = 32'h01FF01FF;
    localparam [31:0] T2A_C2 = 32'h00010003;

    localparam [2:0] ST_IDLE = 3'd0;
    localparam [2:0] ST_WR   = 3'd1;
    localparam [2:0] ST_WRW  = 3'd2;
    localparam [2:0] ST_RD   = 3'd3;
    localparam [2:0] ST_RDW  = 3'd4;
    localparam [2:0] ST_SYNC = 3'd5; // wait rdvld low (IP holds it sticky)

    reg [2:0]  st;
    reg [1:0]  idx;
    reg        sel_comb;
    reg        ctrl_req;
    reg        ctrl_we;
    reg [23:0] ctrl_addr;
    reg [31:0] ctrl_wdata;
    reg        low_d;
    reg        comb_d;
    reg        read_d;
    reg        rd_only;
    reg [15:0] sync_cnt;

    wire       ctrl_done;
    wire [31:0] ctrl_rdata;

    sata_drp_ctrl u_ctrl (
        .clk        (clk),
        .rst_n      (rst_n),
        .req        (ctrl_req),
        .we         (ctrl_we),
        .addr       (ctrl_addr),
        .wdata      (ctrl_wdata),
        .busy       (),
        .done       (ctrl_done),
        .rdata      (ctrl_rdata),
        .drp_addr   (drp_addr),
        .drp_wren   (drp_wren),
        .drp_wrdata (drp_wrdata),
        .drp_strb   (drp_strb),
        .drp_rden   (drp_rden),
        .drp_ready  (drp_ready),
        .drp_rdvld  (drp_rdvld),
        .drp_rddata (drp_rddata),
        .drp_resp   (drp_resp)
    );

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            st         <= ST_IDLE;
            idx        <= 2'd0;
            sel_comb   <= 1'b0;
            ctrl_req   <= 1'b0;
            ctrl_we    <= 1'b0;
            ctrl_addr  <= 24'd0;
            ctrl_wdata <= 32'd0;
            low_d      <= 1'b0;
            comb_d     <= 1'b0;
            read_d     <= 1'b0;
            rd_only    <= 1'b0;
            sync_cnt   <= 16'd0;
            busy       <= 1'b0;
            done       <= 1'b0;
            err        <= 1'b0;
            last_rdata <= 32'd0;
        end else begin
            low_d  <= trig_low_tgl;
            comb_d <= trig_comb_tgl;
            read_d <= trig_read_tgl;
            if (drp_resp && busy)
                err <= 1'b1;

            case (st)
                ST_IDLE: begin
                    ctrl_req <= 1'b0;
                    if (enable && ((trig_low_tgl != low_d) || (trig_comb_tgl != comb_d) ||
                                   (trig_read_tgl != read_d))) begin
                        sel_comb <= (trig_comb_tgl != comb_d);
                        rd_only  <= (trig_read_tgl != read_d) &&
                                    (trig_low_tgl == low_d) &&
                                    (trig_comb_tgl == comb_d);
                        idx      <= 2'd0;
                        busy     <= 1'b1;
                        done     <= 1'b0;
                        err      <= 1'b0;
                        st       <= ST_WR;
                    end
                end

                ST_WR: begin
                    // Latch entry, single-cycle req pulse (holding req
                    // until done re-triggers a duplicate transaction).
                    case (idx)
                        2'd0: begin ctrl_addr <= T2A_A0; ctrl_wdata <= sel_comb ? T2A_C0 : T2A_L0; end
                        2'd1: begin ctrl_addr <= T2A_A1; ctrl_wdata <= sel_comb ? T2A_C1 : T2A_L1; end
                        default: begin ctrl_addr <= T2A_A2; ctrl_wdata <= sel_comb ? T2A_C2 : T2A_L2; end
                    endcase
                    ctrl_we  <= 1'b1;
                    if (rd_only) begin
                        st <= ST_SYNC;
                    end else begin
                        ctrl_req <= 1'b1;
                        st       <= ST_WRW;
                    end
                end

                ST_WRW: begin
                    ctrl_req <= 1'b0;
                    if (ctrl_done)
                        st <= ST_SYNC;
                end

                // Reads are level-sensitive to a sticky rdvld: wait it low
                // first, otherwise the read completes instantly with the
                // previous transaction's data (off-by-one readbacks).
                // Bounded: on timeout abort with err (never wedge the mux).
                ST_SYNC: begin
                    if (!drp_rdvld) begin
                        sync_cnt <= 16'd0;
                        st       <= ST_RD;
                    end else if (sync_cnt == 16'hFFFF) begin
                        sync_cnt <= 16'd0;
                        err      <= 1'b1;
                        busy     <= 1'b0;
                        st       <= ST_IDLE;
                    end else begin
                        sync_cnt <= sync_cnt + 16'd1;
                    end
                end

                ST_RD: begin
                    ctrl_we  <= 1'b0;
                    ctrl_req <= 1'b1;
                    st       <= ST_RDW;
                end

                ST_RDW: begin
                    ctrl_req <= 1'b0;
                    if (ctrl_done) begin
                        last_rdata <= ctrl_rdata;
                        if (idx == 2'd2) begin
                            busy <= 1'b0;
                            done <= 1'b1;
                            st   <= ST_IDLE;
                        end else begin
                            idx <= idx + 2'd1;
                            st  <= ST_WR;
                        end
                    end
                end

                default: st <= ST_IDLE;
            endcase
        end
    end

endmodule
