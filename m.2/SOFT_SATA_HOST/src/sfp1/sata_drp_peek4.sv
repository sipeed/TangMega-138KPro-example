// sata_drp_peek4: read-only DRP peek + read-modify-write poke for the
// 0x80881c+ln*0x14 block.
//
// READ (trig_tgl): reads one of four addresses selected by sel (clk domain,
// CDC'd as level):
//   sel=0 -> 0x80881c (LN0)   sel=1 -> 0x808830 (LN1/SFP)
//   sel=2 -> 0x808844 (LN2)   sel=3 -> 0x808858 (LN3/M.2 TX)
// WRITE (wr_trig_tgl): write addrs[sel], then read back. wr_full=0:
// read-modify-write of [1:0] with wr_data[1:0] (high bits untouched).
// wr_full=1: full-word wr_data. If the preread sees drp_resp, the run aborts
// without writing (done=1, err=1, display keeps its old value).
// Result, done and error stickies are exposed for the console; the loopback
// shows rdata in the reused eidle display slot while peek_show is set.
// Trigger inputs are toggle bits (edge-detected here); the loopback converts
// the console pulses. Single-cycle req pulse + SYNC-wait: never hold req
// until done, never trust a sticky rdvld.
//
// Recovery is SRAM reprogram (SerDes registers are not covered by fabric
// por_n). Does not touch the OOB TX/RX path.

module sata_drp_peek4 (
    input  wire        clk,            // drp_clk_o
    input  wire        rst_n,          // eidle_rst_n
    input  wire        enable,         // boot && !eidle_busy && !t2a_busy && mode 0
    input  wire        trig_tgl,       // CDC'd toggle: read addrs[sel]
    input  wire        wr_trig_tgl,    // CDC'd toggle: write, then read back
    input  wire [31:0] wr_data,        // CDC'd level, latched at trigger
    input  wire        wr_full,        // CDC'd level: 1 = full-word wr_data
                                       // 0 = RMW [1:0]
    input  wire [1:0]  sel,            // CDC'd level, stable while busy
    output reg         busy,
    output reg         done,           // sticky until next trigger
    output reg         err,            // sticky: drp_resp/timeout seen
    output reg  [31:0] rdata,          // readback of addrs[sel]
    output reg  [1:0]  ridx,           // sel latched at trigger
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

    localparam [2:0] ST_IDLE = 3'd0;
    localparam [2:0] ST_RDO  = 3'd1; // preread for RMW
    localparam [2:0] ST_RDOW = 3'd2;
    localparam [2:0] ST_WR   = 3'd3;
    localparam [2:0] ST_WRW  = 3'd4;
    localparam [2:0] ST_SYNC = 3'd5; // wait rdvld low (IP holds it sticky)
    localparam [2:0] ST_RD   = 3'd6;
    localparam [2:0] ST_RDW  = 3'd7;

    reg [2:0]  st;
    reg        ctrl_req;
    reg        ctrl_we;
    reg [23:0] ctrl_addr;
    reg [31:0] ctrl_wdata;
    reg [31:0] wr_payload;   // RMW result, latched after preread
    reg        trig_d;
    reg        wr_trig_d;
    reg        do_write;
    reg [31:0] wr_data_r;    // wr_data latched at trigger (level may move)
    reg        wr_full_r;     // wr_full latched at trigger (same reason)
    reg        post_wr;       // SYNC return address: 0=RDO, 1=RD
    reg [15:0] sync_cnt;

    wire        ctrl_done;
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
            st        <= ST_IDLE;
            ctrl_req  <= 1'b0;
            ctrl_we   <= 1'b0;
            ctrl_addr <= 24'd0;
            ctrl_wdata <= 32'd0;
            trig_d    <= 1'b0;
            wr_trig_d <= 1'b0;
            do_write  <= 1'b0;
            wr_full_r <= 1'b0;
            wr_payload <= 32'd0;
            wr_data_r <= 32'd0;
            post_wr   <= 1'b0;
            sync_cnt  <= 16'd0;
            busy      <= 1'b0;
            done      <= 1'b0;
            err       <= 1'b0;
            rdata     <= 32'd0;
            ridx      <= 2'd0;
        end else begin
            trig_d <= trig_tgl;
            wr_trig_d <= wr_trig_tgl;
            if (drp_resp && busy)
                err <= 1'b1;

            case (st)
                ST_IDLE: begin
                    ctrl_req <= 1'b0;
                    if (enable && ((trig_tgl != trig_d) ||
                                   (wr_trig_tgl != wr_trig_d))) begin
                        case (sel)
                            2'd0:    ctrl_addr <= 24'h80881c;
                            2'd1:    ctrl_addr <= 24'h808830;
                            2'd2:    ctrl_addr <= 24'h808844;
                            default: ctrl_addr <= 24'h808858;
                        endcase
                        // Write edge wins if both arrive together (UART is
                        // one byte at a time, so this is just determinism).
                        // Latch wr_data NOW: the level may move mid-run.
                        do_write   <= (wr_trig_tgl != wr_trig_d);
                        wr_data_r  <= wr_data;
                        wr_full_r  <= wr_full;
                        ridx <= sel;
                        busy <= 1'b1;
                        done <= 1'b0;
                        err  <= 1'b0;
                        post_wr <= 1'b0;
                        st   <= ST_SYNC;
                    end
                end

                // Preread for the read-modify-write.  we stays 0 here.
                ST_RDO: begin
                    ctrl_we  <= 1'b0;
                    ctrl_req <= 1'b1;
                    st       <= ST_RDOW;
                end

                ST_RDOW: begin
                    ctrl_req <= 1'b0;
                    if (ctrl_done) begin
                        // Resp: abort WITHOUT writing.  done+err tell the
                        // console to retry; the display keeps its old value.
                        // The preread doubles as the read result, so a pure
                        // read finishes here with a single transaction.
                        rdata <= ctrl_rdata;
                        if (err) begin
                            busy <= 1'b0;
                            done <= 1'b1;
                            st   <= ST_IDLE;
                        end else if (do_write) begin
                            wr_payload <= wr_full_r ? wr_data_r :
                                          ((ctrl_rdata & 32'hFFFFFFFC) |
                                           (wr_data_r & 32'h00000003));
                            st <= ST_WR;
                        end else begin
                            busy <= 1'b0;
                            done <= 1'b1;
                            st   <= ST_IDLE;
                        end
                    end
                end

                ST_WR: begin
                    ctrl_we    <= 1'b1;
                    ctrl_wdata <= wr_payload;
                    ctrl_req   <= 1'b1;
                    st         <= ST_WRW;
                end

                ST_WRW: begin
                    ctrl_req <= 1'b0;
                    if (ctrl_done) begin
                        post_wr <= 1'b1;
                        st      <= ST_SYNC;
                    end
                end

                // Reads are level-sensitive to a sticky rdvld: wait it low
                // first, otherwise the read completes instantly with the
                // previous transaction's data (off-by-one readbacks).
                // Bounded: on timeout abort with err (never wedge the mux).
                ST_SYNC: begin
                    if (!drp_rdvld) begin
                        sync_cnt <= 16'd0;
                        st       <= post_wr ? ST_RD : ST_RDO;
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
                        rdata <= ctrl_rdata;
                        busy  <= 1'b0;
                        done  <= 1'b1;
                        st    <= ST_IDLE;
                    end
                end

                default: st <= ST_IDLE;
            endcase
        end
    end

endmodule
