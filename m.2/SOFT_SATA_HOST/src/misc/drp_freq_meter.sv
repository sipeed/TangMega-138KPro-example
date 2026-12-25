module drp_freq_meter #(
    parameter integer CLK_HZ  = 50_000_000,
    parameter integer GATE_MS = 10
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        clk_dut,
    output reg  [31:0] freq_khz
);

    localparam integer GATE = (CLK_HZ / 1000) * GATE_MS;

    reg [1:0] rst_sync;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) rst_sync <= 2'b00;
        else        rst_sync <= {rst_sync[0], 1'b1};
    end
    wire rst_clk = rst_sync[1];

    reg [1:0] rst_dut_sync;
    always @(posedge clk_dut or negedge rst_n) begin
        if (!rst_n) rst_dut_sync <= 2'b00;
        else        rst_dut_sync <= {rst_dut_sync[0], 1'b1};
    end
    wire rst_dut = rst_dut_sync[1];

    reg [31:0] gate_cnt;
    reg        gate_tgl;
    always @(posedge clk or negedge rst_clk) begin
        if (!rst_clk) begin
            gate_cnt <= 32'd0;
            gate_tgl <= 1'b0;
        end else if (gate_cnt >= GATE - 1) begin
            gate_cnt <= 32'd0;
            gate_tgl <= ~gate_tgl;
        end else begin
            gate_cnt <= gate_cnt + 1'b1;
        end
    end

    reg [2:0] gate_sync;
    always @(posedge clk_dut or negedge rst_dut) begin
        if (!rst_dut) gate_sync <= 3'b000;
        else          gate_sync <= {gate_sync[1:0], gate_tgl};
    end
    wire gate_edge = gate_sync[1] ^ gate_sync[2];

    reg [31:0] dut_cnt;
    reg [31:0] dut_lat;
    reg        ack_tgl;
    always @(posedge clk_dut or negedge rst_dut) begin
        if (!rst_dut) begin
            dut_cnt <= 32'd0;
            dut_lat <= 32'd0;
            ack_tgl <= 1'b0;
        end else if (gate_edge) begin
            dut_lat <= dut_cnt;
            dut_cnt <= 32'd0;
            ack_tgl <= ~ack_tgl;
        end else begin
            dut_cnt <= dut_cnt + 1'b1;
        end
    end

    reg [2:0] ack_sync;
    always @(posedge clk or negedge rst_clk) begin
        if (!rst_clk) ack_sync <= 3'b000;
        else          ack_sync <= {ack_sync[1:0], ack_tgl};
    end
    wire ack_edge = ack_sync[1] ^ ack_sync[2];

    always @(posedge clk or negedge rst_clk) begin
        if (!rst_clk)
            freq_khz <= 32'd0;
        else if (ack_edge)
            freq_khz <= dut_lat;
    end

endmodule
