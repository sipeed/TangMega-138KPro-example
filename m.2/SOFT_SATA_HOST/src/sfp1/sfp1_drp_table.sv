// Q1L1 reconfiguration table (3 writes).
module sfp1_drp_table (
    input  wire [7:0]  index,
    output reg  [23:0] addr,
    output reg  [31:0] data,
    output reg  [7:0]  len,
    output reg         valid
);

always @* begin
    addr  = 24'h000000;
    data  = 32'h00000000;
    len   = 8'd3;
    valid = 1'b0;
    case (index)
        8'd0: begin addr = 24'h90a20c; data = 32'h100c0108; valid = 1'b1; end
        8'd1: begin addr = 24'h900458; data = 32'h00000080; valid = 1'b1; end
        8'd2: begin addr = 24'h9083b8; data = 32'h00000020; valid = 1'b1; end
        default: valid = 1'b0;
    endcase
end

endmodule
