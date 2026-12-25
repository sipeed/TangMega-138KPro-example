module sata_link_scrambler #(
    parameter [15:0] SEED     = 16'hCEF8,
    parameter [31:0] RES_SEED = 32'hC2D2768D
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        init,
    input  wire        adv0,
    input  wire        adv1,
    input  wire [31:0] din0,
    input  wire [31:0] din1,
    output wire [31:0] dout0,
    output wire [31:0] dout1,
    output wire [15:0] state,
    output wire [31:0] res
);

    reg [15:0] st;
    reg [31:0] rs;

    // Parallel 32-step matrix, equivalent to the former serial loop.
    function automatic [47:0] step(input [15:0] s);
        reg [47:0] r;
        begin
            r[ 0] = ^(s & 16'h0E76);
            r[ 1] = ^(s & 16'h129A);
            r[ 2] = ^(s & 16'h2534);
            r[ 3] = ^(s & 16'h441F);
            r[ 4] = ^(s & 16'h883E);
            r[ 5] = ^(s & 16'h107D);
            r[ 6] = ^(s & 16'h20FA);
            r[ 7] = ^(s & 16'h41F4);
            r[ 8] = ^(s & 16'h83E9);
            r[ 9] = ^(s & 16'h07D2);
            r[10] = ^(s & 16'h0FA4);
            r[11] = ^(s & 16'h1F48);
            r[12] = ^(s & 16'h30E7);
            r[13] = ^(s & 16'h61CE);
            r[14] = ^(s & 16'hC39D);
            r[15] = ^(s & 16'h873B);
            r[16] = ^(s & 16'h0001);
            r[17] = ^(s & 16'h0003);
            r[18] = ^(s & 16'h0007);
            r[19] = ^(s & 16'h000E);
            r[20] = ^(s & 16'h001D);
            r[21] = ^(s & 16'h003A);
            r[22] = ^(s & 16'h0074);
            r[23] = ^(s & 16'h00E9);
            r[24] = ^(s & 16'h01D3);
            r[25] = ^(s & 16'h03A7);
            r[26] = ^(s & 16'h074E);
            r[27] = ^(s & 16'h0E9D);
            r[28] = ^(s & 16'h1D3B);
            r[29] = ^(s & 16'h3A76);
            r[30] = ^(s & 16'h74EC);
            r[31] = ^(s & 16'hE9D9);
            r[32] = ^(s & 16'hD3B3);
            r[33] = ^(s & 16'hA766);
            r[34] = ^(s & 16'h4ECC);
            r[35] = ^(s & 16'h9D98);
            r[36] = ^(s & 16'h3B30);
            r[37] = ^(s & 16'h7661);
            r[38] = ^(s & 16'hECC3);
            r[39] = ^(s & 16'hD987);
            r[40] = ^(s & 16'hB30E);
            r[41] = ^(s & 16'h661C);
            r[42] = ^(s & 16'hCC39);
            r[43] = ^(s & 16'h9873);
            r[44] = ^(s & 16'h30E7);
            r[45] = ^(s & 16'h61CE);
            r[46] = ^(s & 16'hC39D);
            r[47] = ^(s & 16'h873B);
            step = r;
        end
    endfunction

    wire [47:0] s0 = step(st);
    wire [47:0] s1 = step(s0[15:0]);

    assign dout0 = din0 ^ rs;
    assign dout1 = din1 ^ (adv0 ? s0[47:16] : rs);
    assign state = st;
    assign res   = rs;

    reg [15:0] st_n;
    reg [31:0] rs_n;
    always @* begin
        st_n = st;
        rs_n = rs;
        if (adv0) begin
            st_n = s0[15:0];
            rs_n = s0[47:16];
        end
        if (adv0 && adv1) begin
            st_n = s1[15:0];
            rs_n = s1[47:16];
        end else if (!adv0 && adv1) begin
            st_n = s0[15:0];
            rs_n = s0[47:16];
        end
    end

    always @(posedge clk) begin
        if (!rst_n) begin
            st <= SEED;
            rs <= RES_SEED;
        end else if (init) begin
            st <= SEED;
            rs <= RES_SEED;
        end else begin
            st <= st_n;
            rs <= rs_n;
        end
    end

endmodule
