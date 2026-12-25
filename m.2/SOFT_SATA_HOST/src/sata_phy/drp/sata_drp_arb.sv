// sata_drp_arb: one DRP transaction at a time, three requesters.
//
// Priority is fixed: eidle > debug > seq. Each master holds its request as a
// level and is released only after its own strobe drops, so no master can be
// starved by a level that never clears.
//
// Completion rules follow IPUG1024 3.11:
//   write -> drp_ready pulses when the write is accepted
//   read  -> drp_rdvld pulses when the data is valid; drp_ready is not used
module sata_drp_arb (
    input  wire        clk,
    input  wire        rst_n,

    // eidle master
    input  wire        e_req,
    input  wire [23:0] e_addr,
    input  wire        e_wren,
    input  wire [31:0] e_wrdata,
    input  wire [7:0]  e_strb,
    input  wire        e_rden,
    output wire        e_ready,
    output wire        e_rdvld,
    output wire [31:0] e_rddata,
    output wire        e_resp,

    // debug master (manual CSR poke from the console)
    input  wire        d_req,
    input  wire [23:0] d_addr,
    input  wire        d_wren,
    input  wire [31:0] d_wrdata,
    input  wire [7:0]  d_strb,
    input  wire        d_rden,
    output wire        d_ready,
    output wire        d_rdvld,
    output wire [31:0] d_rddata,
    output wire        d_resp,

    // table-replay master
    input  wire        s_req,
    input  wire [23:0] s_addr,
    input  wire        s_wren,
    input  wire [31:0] s_wrdata,
    input  wire [7:0]  s_strb,
    input  wire        s_rden,
    output wire        s_ready,
    output wire        s_rdvld,
    output wire [31:0] s_rddata,
    output wire        s_resp,

    // PHY DRP port
    output reg  [23:0] drp_addr,
    output reg         drp_wren,
    output reg  [31:0] drp_wrdata,
    output reg  [7:0]  drp_strb,
    output reg         drp_rden,
    input  wire        drp_ready,
    input  wire        drp_rdvld,
    input  wire [31:0] drp_rddata,
    input  wire        drp_resp,

    output wire [2:0]  active_owner,
    output wire        eidle_pending
);

localparam [2:0] OWN_IDLE = 3'd0;
localparam [2:0] OWN_E    = 3'd1;
localparam [2:0] OWN_D    = 3'd2;
localparam [2:0] OWN_S    = 3'd3;
localparam [2:0] OWN_REL  = 3'd4;
localparam [2:0] OWN_Q    = 3'd5;

localparam [1:0] SEL_E = 2'd0;
localparam [1:0] SEL_D = 2'd1;
localparam [1:0] SEL_S = 2'd2;

reg [2:0]  owner;
reg [1:0]  last_sel;
reg        is_read;
reg        ready_seen;
reg        rdvld_seen;
reg        rdvld_sent;
reg        released;
reg [31:0] read_data_q;
reg        read_resp_q;

wire e_pending = e_req & (e_wren | e_rden);
wire d_pending = d_req & (d_wren | d_rden);
wire s_pending = s_req & (s_wren | s_rden);

wire [1:0] grant_sel   = e_pending ? SEL_E : (d_pending ? SEL_D : SEL_S);
wire       any_pending = e_pending | d_pending | s_pending;
wire       last_pending = (last_sel == SEL_E) ? e_pending :
                          (last_sel == SEL_D) ? d_pending : s_pending;

assign active_owner  = owner;
assign eidle_pending = e_pending && (owner != OWN_E);

assign e_ready  = (owner == OWN_E) ? (drp_ready & ~ready_seen) : 1'b0;
assign e_rdvld  = (owner == OWN_E && is_read) ? (rdvld_seen & ~rdvld_sent) : 1'b0;
assign e_rddata = (owner == OWN_E && is_read) ? read_data_q : 32'b0;
assign e_resp   = (owner == OWN_E) ?
                  (is_read ? (e_rdvld ? read_resp_q : 1'b0) : drp_resp) : 1'b0;

assign d_ready  = (owner == OWN_D) ? (drp_ready & ~ready_seen) : 1'b0;
assign d_rdvld  = (owner == OWN_D && is_read) ? (rdvld_seen & ~rdvld_sent) : 1'b0;
assign d_rddata = (owner == OWN_D && is_read) ? read_data_q : 32'b0;
assign d_resp   = (owner == OWN_D) ?
                  (is_read ? (d_rdvld ? read_resp_q : 1'b0) : drp_resp) : 1'b0;

assign s_ready  = (owner == OWN_S) ? (drp_ready & ~ready_seen) : 1'b0;
assign s_rdvld  = (owner == OWN_S && is_read) ? (rdvld_seen & ~rdvld_sent) : 1'b0;
assign s_rddata = (owner == OWN_S && is_read) ? read_data_q : 32'b0;
assign s_resp   = (owner == OWN_S) ?
                  (is_read ? (s_rdvld ? read_resp_q : 1'b0) : drp_resp) : 1'b0;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        owner       <= OWN_IDLE;
        last_sel    <= SEL_E;
        is_read     <= 1'b0;
        ready_seen  <= 1'b0;
        rdvld_seen  <= 1'b0;
        rdvld_sent  <= 1'b0;
        released    <= 1'b0;
        read_resp_q <= 1'b0;
        drp_addr    <= 24'b0;
        drp_wren    <= 1'b0;
        drp_wrdata  <= 32'b0;
        drp_strb    <= 8'hff;
        drp_rden    <= 1'b0;
    end else begin
        case (owner)
            OWN_IDLE: begin
                if (!drp_ready && !drp_rdvld && any_pending) begin
                    case (grant_sel)
                        SEL_E: begin
                            drp_addr   <= e_addr;
                            drp_wren   <= e_wren;
                            drp_wrdata <= e_wrdata;
                            drp_strb   <= e_strb;
                            drp_rden   <= e_rden;
                            is_read    <= e_rden;
                        end
                        SEL_D: begin
                            drp_addr   <= d_addr;
                            drp_wren   <= d_wren;
                            drp_wrdata <= d_wrdata;
                            drp_strb   <= d_strb;
                            drp_rden   <= d_rden;
                            is_read    <= d_rden;
                        end
                        default: begin
                            drp_addr   <= s_addr;
                            drp_wren   <= s_wren;
                            drp_wrdata <= s_wrdata;
                            drp_strb   <= s_strb;
                            drp_rden   <= s_rden;
                            is_read    <= s_rden;
                        end
                    endcase
                    owner       <= {1'b0, grant_sel} + OWN_E;
                    last_sel    <= grant_sel;
                    ready_seen  <= 1'b0;
                    rdvld_seen  <= 1'b0;
                    rdvld_sent  <= 1'b0;
                    released    <= 1'b0;
                    read_resp_q <= 1'b0;
                end
            end

            OWN_E, OWN_D, OWN_S: begin
                if (!last_pending)
                    released <= 1'b1;

                // A requester may cancel before completion (for example an
                // HP11 replay timeout).  Withdraw the latched PHY request and
                // release ownership instead of leaving the arbiter wedged.
                // Quarantine until reset: without transaction IDs a late old
                // response cannot be distinguished after a regrant, so reuse
                // is fail-closed. Normal masters hold request until completion
                // and never take this path.
                if (!last_pending && !ready_seen && !rdvld_seen) begin
                    drp_wren <= 1'b0;
                    drp_rden <= 1'b0;
                    owner    <= OWN_Q;
                    released <= 1'b1;
                end else begin

                // drp_ready only completes writes; reads complete on rdvld.
                if (!is_read && drp_ready && !ready_seen) begin
                    ready_seen <= 1'b1;
                    drp_wren   <= 1'b0;
                end

                if (is_read) begin
                    if (drp_rdvld && !rdvld_seen) begin
                        rdvld_seen  <= 1'b1;
                        read_resp_q <= drp_resp;
                        drp_rden    <= 1'b0;
                    end

                    if (rdvld_seen && !rdvld_sent) begin
                        rdvld_sent <= 1'b1;
                    end else if (rdvld_sent) begin
                        rdvld_sent <= 1'b0;
                        owner      <= OWN_REL;
                    end
                end else begin
                    if (ready_seen) begin
                        owner <= OWN_REL;
                    end
                end
                end
            end

            OWN_REL: begin
                if (released || !last_pending)
                    owner <= OWN_IDLE;
            end

            OWN_Q: begin
                // A cancelled transaction has ambiguous late-completion
                // ownership. Stay idle-but-quarantined until reset.
                drp_wren <= 1'b0;
                drp_rden <= 1'b0;
                owner    <= OWN_Q;
            end

            default: begin
                owner      <= OWN_IDLE;
                drp_wren   <= 1'b0;
                drp_rden   <= 1'b0;
                drp_addr   <= 24'b0;
                drp_wrdata <= 32'b0;
                drp_strb   <= 8'hff;
            end
        endcase
    end
end

// read_data_q uses a synchronous reset so the DRP reset-release recovery path
// does not terminate at an asynchronous CLEAR pin.  Ownership/visibility is
// otherwise unchanged.
/* verilator lint_off SYNCASYNCNET */
always @(posedge clk) begin
    if (!rst_n)
        read_data_q <= 32'b0;
    else if (owner == OWN_IDLE && !drp_ready && !drp_rdvld && any_pending)
        read_data_q <= 32'b0;
    else if ((owner == OWN_E || owner == OWN_D || owner == OWN_S)
             && is_read && drp_rdvld && !rdvld_seen)
        read_data_q <= drp_rddata;
end
/* verilator lint_on SYNCASYNCNET */

endmodule
