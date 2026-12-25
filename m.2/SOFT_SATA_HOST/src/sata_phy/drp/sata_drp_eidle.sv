// sata_drp_eidle: TX electrical-idle control through the eidle CSR.
//
//   write 0x1 -> hold TX in electrical idle
//   write 0x7 -> normal operation
//
// On GW5AST-138 the register reads 0 out of reset (TX held in electrical
// idle), so startup must actively write 0x7 before the readback can confirm
// it. The readback then doubles as a DRP/address-map sanity check: only a
// value of 0x7 sets eidle_csr_normal, which gates the OOB bring-up. Probes
// are retried periodically because early reads can land before the SerDes
// is fully up.
module sata_drp_eidle #(
    parameter [17:0] PROBE_PERIOD = 18'h3ffff
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        eidle_req,
    input  wire [23:0] csr_addr,
    output reg         applied,
    output reg         eidle_csr_normal,
    output reg  [7:0]  probe_count,
    output wire [31:0] eidle_reset,
    output wire        busy,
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

    localparam [2:0] ST_BOOT_WRITE = 3'd0;
    localparam [2:0] ST_BOOT_WAIT  = 3'd1;
    localparam [2:0] ST_READ_REQ   = 3'd2;
    localparam [2:0] ST_READ_WAIT  = 3'd3;
    localparam [2:0] ST_RUN        = 3'd4;

    reg [2:0]  st;
    reg        probe_req;
    reg [17:0] probe_cnt;
    reg [31:0] eidle_reset_r;
    reg        wr_target;

    wire        ctrl_req;
    wire        ctrl_we;
    wire [23:0] ctrl_addr;
    wire [31:0] ctrl_wdata;
    wire        drp_done;
    wire [31:0] drp_rdata;

    assign eidle_reset = eidle_reset_r;

    // Boot writes 0x7 once; a probe is a read; a request in ST_RUN is a write.
    assign ctrl_req = (st == ST_BOOT_WRITE) ? 1'b1 :
                      (st == ST_READ_REQ)   ? 1'b1 :
                      (st == ST_RUN)        ? (probe_req ||
                                               (eidle_csr_normal && !busy &&
                                                !drp_done && (eidle_req != applied)))
                                            : 1'b0;
    assign ctrl_we    = (st == ST_BOOT_WRITE) || ((st == ST_RUN) && !probe_req);
    assign ctrl_addr  = csr_addr;
    assign ctrl_wdata = ((st == ST_RUN) && !probe_req) ?
                        (eidle_req ? 32'h0000_0001 : 32'h0000_0007) :
                        32'h0000_0007;

    sata_drp_ctrl u_drp (
        .clk        (clk),
        .rst_n      (rst_n),
        .req        (ctrl_req),
        .we         (ctrl_we),
        .addr       (ctrl_addr),
        .wdata      (ctrl_wdata),
        .busy       (busy),
        .done       (drp_done),
        .rdata      (drp_rdata),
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
            st               <= ST_BOOT_WRITE;
            probe_req        <= 1'b0;
            probe_cnt        <= 18'd0;
            applied          <= 1'b1;
            eidle_csr_normal <= 1'b0;
            eidle_reset_r    <= 32'b0;
            wr_target        <= 1'b0;
            probe_count      <= 8'd0;
        end else begin
            case (st)
                ST_BOOT_WRITE: begin
                    if (busy)
                        st <= ST_BOOT_WAIT;
                end

                ST_BOOT_WAIT: begin
                    if (drp_done) begin
                        applied          <= 1'b0;
                        eidle_reset_r    <= drp_rdata;
                        st               <= ST_READ_REQ;
                    end
                end

                ST_READ_REQ: begin
                    if (ctrl_req)
                        st <= ST_READ_WAIT;
                end

                ST_READ_WAIT: begin
                    if (drp_done) begin
                        eidle_reset_r    <= drp_rdata;
                        eidle_csr_normal <= (drp_rdata == 32'h0000_0007);
                        applied          <= 1'b0;
                        st               <= ST_RUN;
                    end
                end

                ST_RUN: begin
                    if (drp_done) begin
                        if (probe_req) begin
                            probe_req        <= 1'b0;
                            probe_count      <= probe_count + 1'b1;
                            eidle_reset_r    <= drp_rdata;
                            eidle_csr_normal <= (drp_rdata == 32'h0000_0007);
                        end else begin
                            applied <= wr_target;
                        end
                    end

                    if (ctrl_req && !probe_req && !busy)
                        wr_target <= eidle_req;

                    // Retry the readback until it returns the expected value.
                    if (!eidle_csr_normal && !probe_req && !busy && !drp_done) begin
                        if (probe_cnt == PROBE_PERIOD) begin
                            probe_cnt <= 18'd0;
                            probe_req <= 1'b1;
                        end else begin
                            probe_cnt <= probe_cnt + 1'b1;
                        end
                    end else begin
                        probe_cnt <= 18'd0;
                    end
                end

                default: st <= ST_BOOT_WRITE;
            endcase
        end
    end

endmodule
