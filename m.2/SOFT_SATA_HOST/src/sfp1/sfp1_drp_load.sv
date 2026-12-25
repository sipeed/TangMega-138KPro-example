// sfp1_drp_load: apply the Q1L1 rate table through the group's DRP port.
//
// The merged SerDes IP does not embed a static csr image for the Q1L1 PHY
// group (the IP generator only emits one for the primary group), so the
// fabric has to configure that lane through its DRP interface after the
// quad comes up.  This module waits START_DELAY drp_clk cycles after reset
// and then walks the whole table; sata_drp_ctrl owns the IPUG1024 handshake.
//
// The table contains the Q1L1 reconfiguration values.
module sfp1_drp_load #(
    parameter integer START_DELAY = 65536
) (
    input  wire        clk,          // group DRP clock (quad CM life clock)
    input  wire        rst_n,        // por_n
    output wire [23:0] drp_addr,
    output wire        drp_wren,
    output wire [31:0] drp_wrdata,
    output wire [7:0]  drp_strb,
    output wire        drp_rden,
    input  wire        drp_ready,
    output wire        done,
    output wire [7:0]  index
);

    reg [1:0] rst_sync;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            rst_sync <= 2'b00;
        else
            rst_sync <= {rst_sync[0], 1'b1};
    end
    wire rst_sync_n = rst_sync[1];

    reg [31:0] delay_cnt;
    reg        started;
    reg        finished;
    reg [7:0]  idx;
    reg        req;

    wire [23:0] t_addr;
    wire [31:0] t_data;
    wire [7:0]  t_len;
    wire        t_valid;
    wire        busy;
    wire        drp_done;

    sfp1_drp_table u_tbl (
        .index (idx),
        .addr  (t_addr),
        .data  (t_data),
        .len   (t_len),
        .valid (t_valid)
    );

    sata_drp_ctrl u_drp (
        .clk        (clk),
        .rst_n      (rst_sync_n),
        .req        (req),
        .we         (1'b1),
        .addr       (t_addr),
        .wdata      (t_data),
        .busy       (busy),
        .done       (drp_done),
        .rdata      (),
        .drp_addr   (drp_addr),
        .drp_wren   (drp_wren),
        .drp_wrdata (drp_wrdata),
        .drp_strb   (drp_strb),
        .drp_rden   (drp_rden),
        .drp_ready  (drp_ready),
        .drp_rdvld  (1'b0),
        .drp_rddata (32'h00000000),
        .drp_resp   (1'b0)
    );

    always @(posedge clk or negedge rst_sync_n) begin
        if (!rst_sync_n) begin
            delay_cnt <= 32'd0;
            started   <= 1'b0;
            finished  <= 1'b0;
            idx       <= 8'd0;
            req       <= 1'b0;
        end else if (!started) begin
            if (delay_cnt == START_DELAY-1)
                started <= 1'b1;
            else
                delay_cnt <= delay_cnt + 1'b1;
        end else if (!req && !finished) begin
            if (t_valid)
                req <= 1'b1;
            else
                finished <= 1'b1;
        end else if (req && drp_done) begin
            req <= 1'b0;
            idx <= idx + 8'd1;
        end
    end

    assign done  = finished;
    assign index = idx;

endmodule
