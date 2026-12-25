// sata_drp_eidle_fast: write-only TX eidle controller for the fast UPAR path.
//
// The normal sata_drp_eidle path waits for readback, local arbitration and the
// Gowin UPAR arbiter on every 1/7 toggle.  At 61.4 MHz that cannot reach the
// 106.7 ns COMWAKE gap.  This controller is intentionally minimal: it only
// issues the two eidle CSR writes after the boot/readback path has confirmed
// the CSR is normal.  The direct UPAR bypass in SerDes_Top removes the Gowin
// arbiter from the path; this FSM removes the runtime readback/apply latency.
module sata_drp_eidle_fast #(
    parameter [23:0] CSR_ADDR = 24'h9009A4
) (
    input  wire        clk,
    input  wire        rst_n,

    // Level from the OOB engine: 1 = hold TX in electrical idle.
    input  wire        eidle_req,
    // Set only after the boot write/readback has confirmed CSR == 7.
    input  wire        eidle_csr_normal,
    // Prevent new direct writes while an HP11 replay owns the normal path.
    // An already-active fast write is allowed to finish; replay start is held
    // off by the controller until fast_req is low and applied matches request.
    input  wire        holdoff,

    // Direct UPAR request to SerDes_Top.
    output reg         fast_req,
    output wire [23:0] fast_addr,
    output wire [31:0] fast_wdata,
    output wire [7:0]  fast_strb,
    input  wire        fast_ready,

    // Last value accepted by the PHY (0 = normal, 1 = idle).
    output reg         applied,

    // Debug: completed-write interval in drp_clk cycles.
    output reg  [15:0] min_interval,
    output reg  [15:0] last_interval,
    // Debug: request-assert to fast_ready latency.
    output reg  [15:0] last_latency
);

    reg [15:0] cycle;
    reg [15:0] last_ready_cycle;
    reg [15:0] req_cycle;
    reg        fast_value;

    assign fast_addr  = CSR_ADDR;
    assign fast_wdata = fast_value ? 32'h0000_0001 : 32'h0000_0007;
    assign fast_strb  = 8'hff;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cycle            <= 16'd0;
            last_ready_cycle <= 16'd0;
            req_cycle        <= 16'd0;
            fast_req         <= 1'b0;
            fast_value       <= 1'b0;
            applied          <= 1'b0;
            min_interval     <= 16'hffff;
            last_interval    <= 16'd0;
            last_latency     <= 16'd0;
        end else begin
            cycle <= cycle + 16'd1;

            if (!eidle_csr_normal) begin
                fast_req   <= 1'b0;
                fast_value <= 1'b0;
                applied    <= 1'b0;
            end else if (fast_req) begin
                if (fast_ready) begin
                    fast_req      <= 1'b0;
                    applied       <= fast_value;
                    last_interval <= cycle - last_ready_cycle;
                    last_latency  <= cycle - req_cycle;

                    if ((last_ready_cycle != 16'd0) &&
                        ((cycle - last_ready_cycle) < min_interval))
                        min_interval <= cycle - last_ready_cycle;

                    last_ready_cycle <= cycle;
                end
            end else begin
                if (!holdoff && (eidle_req != applied)) begin
                    fast_req   <= 1'b1;
                    fast_value <= eidle_req;
                    req_cycle  <= cycle;
                end
            end
        end
    end

endmodule
