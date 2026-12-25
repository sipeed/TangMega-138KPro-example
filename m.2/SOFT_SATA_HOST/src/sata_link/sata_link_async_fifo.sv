// sata_link_async_fifo: small dual-clock FIFO for the link TX word stream.
//
// The write side runs in the engine/RX word clock; the read side runs in the
// local TX word clock. Only valid 80-bit words are stored; the read side
// supplies its own SYNCP filler when empty, so no valid flag is stored.
//
// Pointers are Gray-coded and synchronized with two flops in the other
// domain. Both resets are asynchronous-assert; the caller must hold the two
// domain resets together while the link is disabled so the pointers start
// from a known empty state. `rd_count` is a read-domain occupancy estimate
// used only for the frame prefill policy.

module sata_link_async_fifo #(
    parameter integer WIDTH = 80,
    parameter integer AW    = 6
) (
    input  wire             wr_clk,
    input  wire             wr_rst_n,
    input  wire             wr_en,
    input  wire [WIDTH-1:0] wr_data,
    output wire             wr_full,

    input  wire             rd_clk,
    input  wire             rd_rst_n,
    input  wire             rd_en,
    output wire [WIDTH-1:0] rd_data,
    output wire             rd_empty,
    output wire [AW:0]      rd_count
);

    localparam integer DEPTH = (1 << AW);

    reg [WIDTH-1:0] mem [0:DEPTH-1];
    reg [AW:0] wr_bin, wr_gray;
    reg [AW:0] rd_bin, rd_gray;
    reg [AW:0] wr_gray_rd1, wr_gray_rd2;
    reg [AW:0] rd_gray_wr1, rd_gray_wr2;
    reg        wr_full_r;

    function [AW:0] gray2bin;
        input [AW:0] g;
        integer i;
        begin
            gray2bin[AW] = g[AW];
            for (i = AW - 1; i >= 0; i = i - 1)
                gray2bin[i] = gray2bin[i+1] ^ g[i];
        end
    endfunction

    function [AW:0] bin2gray;
        input [AW:0] b;
        begin
            bin2gray = b ^ (b >> 1);
        end
    endfunction

    wire [AW:0] wr_inc = {{AW{1'b0}}, (wr_en && !wr_full_r)};
    wire [AW:0] rd_inc = {{AW{1'b0}}, (rd_en && !rd_empty)};
    wire [AW:0] wr_bin_next = wr_bin + wr_inc;
    wire [AW:0] rd_bin_next = rd_bin + rd_inc;
    wire [AW:0] wr_gray_next = bin2gray(wr_bin_next);
    wire [AW:0] rd_gray_next = bin2gray(rd_bin_next);

    wire [AW:0] wr_gray_rd = wr_gray_rd2;
    wire [AW:0] rd_gray_wr = rd_gray_wr2;

    // Full when the write Gray pointer equals the read Gray pointer with the
    // two top bits inverted (standard Gray FIFO comparison). The full flag
    // is registered one step ahead of the pointer update, so the write-side
    // fanout/valid cone starts at a flop instead of the pointer comparator.
    wire wr_full_next = (wr_gray_next == {~rd_gray_wr[AW:AW-1],
                                          rd_gray_wr[AW-2:0]});
    assign wr_full = wr_full_r;
    assign rd_empty = (rd_gray == wr_gray_rd);
    assign rd_data = mem[rd_bin[AW-1:0]];

    wire [AW:0] wr_bin_rd = gray2bin(wr_gray_rd);
    assign rd_count = wr_bin_rd - rd_bin;

    always @(posedge wr_clk or negedge wr_rst_n) begin
        if (!wr_rst_n) begin
            wr_bin    <= {(AW+1){1'b0}};
            wr_gray   <= {(AW+1){1'b0}};
            wr_full_r <= 1'b0;
        end else begin
            wr_bin    <= wr_bin_next;
            wr_gray   <= wr_gray_next;
            wr_full_r <= wr_full_next;
            if (wr_en && !wr_full_r)
                mem[wr_bin[AW-1:0]] <= wr_data;
        end
    end

    always @(posedge rd_clk or negedge rd_rst_n) begin
        if (!rd_rst_n) begin
            rd_bin  <= {(AW+1){1'b0}};
            rd_gray <= {(AW+1){1'b0}};
        end else begin
            rd_bin  <= rd_bin_next;
            rd_gray <= rd_gray_next;
        end
    end

    always @(posedge rd_clk or negedge rd_rst_n) begin
        if (!rd_rst_n) begin
            wr_gray_rd1 <= {(AW+1){1'b0}};
            wr_gray_rd2 <= {(AW+1){1'b0}};
        end else begin
            wr_gray_rd1 <= wr_gray;
            wr_gray_rd2 <= wr_gray_rd1;
        end
    end

    always @(posedge wr_clk or negedge wr_rst_n) begin
        if (!wr_rst_n) begin
            rd_gray_wr1 <= {(AW+1){1'b0}};
            rd_gray_wr2 <= {(AW+1){1'b0}};
        end else begin
            rd_gray_wr1 <= rd_gray;
            rd_gray_wr2 <= rd_gray_wr1;
        end
    end

endmodule
