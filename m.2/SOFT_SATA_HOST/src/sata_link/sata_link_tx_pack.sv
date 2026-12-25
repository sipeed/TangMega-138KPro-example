module sata_link_tx_pack (
    input  wire [31:0] d0,
    input  wire [31:0] d1,
    input  wire [3:0]  k0,
    input  wire [3:0]  k1,
    input  wire        valid0,
    input  wire        valid1,
    output wire [79:0] word,
    output wire        word_valid
);

    genvar i;
    generate
        for (i = 0; i < 4; i = i + 1) begin : g_symbols
            assign word[10*i +: 10]     = {1'b0, k0[i], d0[8*i +: 8]};
            assign word[10*(i+4) +: 10] = {1'b0, k1[i], d1[8*i +: 8]};
        end
    endgenerate

    assign word_valid = valid0 & valid1;

endmodule
