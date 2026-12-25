module sata_link_crc32 #(
    parameter [31:0] SEED = 32'h52325032
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        init,
    input  wire        adv0,
    input  wire        adv1,
    input  wire [31:0] din0,
    input  wire [31:0] din1,
    output wire [31:0] crc
);

    reg [31:0] cr;

    // Parallel CRC-32/MPEG-2 update, polynomial 0x04C11DB7.
    // Bit-identical to the former serial 32-iteration step(); the
    // result rows are XOR reductions of this matrix.
    function automatic [31:0] step(input [31:0] c, input [31:0] d);
        reg [31:0] v;
        reg [31:0] r;
        begin
            v = c ^ d;
            r[ 0] = ^(v & 32'hF7011641);
            r[ 1] = ^(v & 32'h19033AC3);
            r[ 2] = ^(v & 32'hC50763C7);
            r[ 3] = ^(v & 32'h8A0EC78E);
            r[ 4] = ^(v & 32'hE31C995D);
            r[ 5] = ^(v & 32'h313824FB);
            r[ 6] = ^(v & 32'h627049F6);
            r[ 7] = ^(v & 32'h33E185AD);
            r[ 8] = ^(v & 32'h90C21D1B);
            r[ 9] = ^(v & 32'h21843A36);
            r[10] = ^(v & 32'hB409622D);
            r[11] = ^(v & 32'h9F13D21B);
            r[12] = ^(v & 32'hC926B277);
            r[13] = ^(v & 32'h924D64EE);
            r[14] = ^(v & 32'h249AC9DC);
            r[15] = ^(v & 32'h493593B8);
            r[16] = ^(v & 32'h656A3131);
            r[17] = ^(v & 32'hCAD46262);
            r[18] = ^(v & 32'h95A8C4C4);
            r[19] = ^(v & 32'h2B518988);
            r[20] = ^(v & 32'h56A31310);
            r[21] = ^(v & 32'hAD462620);
            r[22] = ^(v & 32'hAD8D5A01);
            r[23] = ^(v & 32'hAC1BA243);
            r[24] = ^(v & 32'h58374486);
            r[25] = ^(v & 32'hB06E890C);
            r[26] = ^(v & 32'h97DC0459);
            r[27] = ^(v & 32'h2FB808B2);
            r[28] = ^(v & 32'h5F701164);
            r[29] = ^(v & 32'hBEE022C8);
            r[30] = ^(v & 32'h7DC04590);
            r[31] = ^(v & 32'hFB808B20);
            step = r;
        end
    endfunction

    wire [31:0] c0  = step(cr, din0);
    wire [31:0] c1  = step(c0, din1);
    wire [31:0] c1b = step(cr, din1);

    assign crc = cr;

    reg [31:0] cr_n;
    always @* begin
        cr_n = cr;
        if (adv0 && adv1)
            cr_n = c1;
        else if (adv0)
            cr_n = c0;
        else if (adv1)
            cr_n = c1b;
    end

    always @(posedge clk) begin
        if (!rst_n)
            cr <= SEED;
        else if (init)
            cr <= SEED;
        else
            cr <= cr_n;
    end

endmodule
