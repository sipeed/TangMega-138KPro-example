// HP11 production-rate settle proxy.
//
// This block does NOT measure line rate and does not prove that a hardware
// SerDes rate switch occurred.  On the board its completion indication must be
// described only as a "settle proxy": the selected replay committed and the TX
// ready/PLL-lock/clock-alive inputs then remained asserted for SETTLE_CYCLES.
module sata_hp11_settle_proxy #(
    parameter integer SETTLE_CYCLES = 125
)(
    input  wire       clk,
    input  wire       rst_n,
    input  wire       enable,
    input  wire       boot,
    input  wire       seq_start,
    input  wire [3:0] seq_table_id,
    input  wire       seq_commit,
    input  wire       seq_error,
    input  wire       tx_ready,
    input  wire       tx_pll_lock,
    input  wire       tx_clk_alive,
    output wire       busy,
    output wire       failed,
    output wire       phy_rate_strobe,
    output wire       phy_rate_valid,
    output wire [1:0] phy_rate_tier,
    output wire [7:0] phy_rate_epoch
);

localparam integer COUNT_WIDTH = (SETTLE_CYCLES > 1)
                               ? $clog2(SETTLE_CYCLES) : 1;
localparam [COUNT_WIDTH-1:0] SETTLE_LAST = COUNT_WIDTH'(SETTLE_CYCLES - 1);

reg                    busy_q;
reg                    failed_q;
reg                    strobe_q;
reg                    commit_seen_q;
reg [1:0]              tier_q;
reg [1:0]              target_tier_q;
reg [7:0]              epoch_q;
reg [COUNT_WIDTH-1:0]  settle_count_q;

reg                    table_known;
reg [1:0]              decoded_tier;
wire                   status_ok = tx_ready && tx_pll_lock && tx_clk_alive;

// A start samples the table and opens exactly one operation.  A commit is
// legal only once, after that start and before its settle completion.
wire start_invalid = seq_start
                   && (busy_q || seq_commit || !table_known);
wire commit_invalid = seq_commit
                    && (!busy_q || commit_seen_q || seq_start);

always @* begin
    table_known  = 1'b1;
    decoded_tier = 2'd0;
    case (seq_table_id)
        4'd2: decoded_tier = 2'd1;
        4'd3: decoded_tier = 2'd1;
        4'd5: decoded_tier = 2'd2;
        4'd6: decoded_tier = 2'd1;
        4'd7: decoded_tier = 2'd3;
        4'd8: decoded_tier = 2'd3;
        4'd9: decoded_tier = 2'd1;
        4'd10: decoded_tier = 2'd1;
        4'd11: decoded_tier = 2'd1;
        4'd12: decoded_tier = 2'd2;
        default: begin
            table_known  = 1'b0;
            decoded_tier = 2'd0;
        end
    endcase
end

// Boot advertises tier 3/epoch 0, but validity always follows the current
// status inputs.  Starting a replay clears valid until its own settle event;
// later status loss also clears valid without inventing another epoch event.
assign busy            = enable ? busy_q : 1'b0;
assign failed          = enable ? failed_q : 1'b0;
assign phy_rate_strobe = enable ? strobe_q : 1'b0;
assign phy_rate_valid  = enable && rst_n && !failed_q && !busy_q && status_ok;
assign phy_rate_tier   = enable ? tier_q : 2'd0;
assign phy_rate_epoch  = enable ? epoch_q : 8'd0;

initial begin
    if (SETTLE_CYCLES < 1)
        $error("sata_hp11_settle_proxy: SETTLE_CYCLES must be positive");
end

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        busy_q         <= 1'b0;
        failed_q       <= 1'b0;
        strobe_q       <= 1'b0;
        commit_seen_q  <= 1'b0;
        tier_q         <= 2'd3;
        target_tier_q  <= 2'd0;
        epoch_q        <= 8'd0;
        settle_count_q <= {COUNT_WIDTH{1'b0}};
    end else begin
        // Clear even while disabled so a masked pulse cannot reappear later.
        strobe_q <= 1'b0;

        // Disable masks every output and freezes an in-progress operation.
        // In particular, disable is not a reset and cannot clear failed_q.
        if (enable && !failed_q && !boot) begin
            if (seq_error || start_invalid || commit_invalid) begin
                // HP11 failures are terminal until reset and can never
                // coincide with a rate strobe or epoch advance.
                busy_q         <= 1'b0;
                failed_q       <= 1'b1;
                commit_seen_q  <= 1'b0;
                settle_count_q <= {COUNT_WIDTH{1'b0}};
            end else if (seq_start) begin
                busy_q         <= 1'b1;
                commit_seen_q  <= 1'b0;
                target_tier_q  <= decoded_tier;
                settle_count_q <= {COUNT_WIDTH{1'b0}};
            end else begin
                if (seq_commit)
                    commit_seen_q <= 1'b1;

                // The commit cycle itself is not a settle cycle.  There is
                // deliberately no periodic/monitor or seq_done completion
                // path: only this post-commit counter can emit a strobe.
                if (busy_q && commit_seen_q) begin
                    if (!status_ok) begin
                        settle_count_q <= {COUNT_WIDTH{1'b0}};
                    end else if (settle_count_q == SETTLE_LAST) begin
                        busy_q         <= 1'b0;
                        commit_seen_q  <= 1'b0;
                        settle_count_q <= {COUNT_WIDTH{1'b0}};
                        tier_q         <= target_tier_q;
                        epoch_q        <= epoch_q + 8'd1;
                        strobe_q       <= 1'b1;
                    end else begin
                        settle_count_q <= settle_count_q + 1'b1;
                    end
                end
            end
        end
    end
end

endmodule
