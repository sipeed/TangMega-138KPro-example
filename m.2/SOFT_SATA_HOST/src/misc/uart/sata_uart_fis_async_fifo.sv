// sata_uart_fis_async_fifo: BRAM-friendly dual-clock FWFT FIFO for
// UART-FIS streams (33-bit {last, dword} beats).
//
// Registered read + FWFT output register: dout shows the next unread word
// while !empty and is consumed by ren; reset pointers must be held together
// while the mode owning this FIFO is inactive.

module sata_uart_fis_async_fifo #(
    parameter integer DW = 33,
    parameter integer AW = 11
) (
    input  wire          wclk,
    input  wire          wrst_n,
    input  wire          wen,
    input  wire [DW-1:0] din,
    output wire          full,

    input  wire          rclk,
    input  wire          rrst_n,
    input  wire          ren,
    output wire [DW-1:0] dout,
    output wire          empty
);

    localparam integer DEPTH = (1 << AW);

    (* ram_style = "block" *)
    reg [DW-1:0] mem [0:DEPTH-1];

    reg [AW:0]   wbin;
    reg [AW:0]   rbin;
    reg [AW-1:0] waddr;
    reg [AW-1:0] raddr;
    reg [DW-1:0] dout_q;
    reg          out_valid;

    reg [AW:0] wgray_s1, wgray_s2;
    reg [AW:0] rgray_s1, rgray_s2;

    function [AW:0] bin2gray;
        input [AW:0] b;
        begin
            bin2gray = b ^ (b >> 1);
        end
    endfunction

    function [AW:0] gray2bin;
        input [AW:0] g;
        integer i;
        begin
            gray2bin[AW] = g[AW];
            for (i = AW - 1; i >= 0; i = i - 1)
                gray2bin[i] = gray2bin[i+1] ^ g[i];
        end
    endfunction

    wire [AW:0] wgray = bin2gray(wbin);
    wire [AW:0] rgray = bin2gray(rbin);
    wire [AW:0] wbin_rs = gray2bin(wgray_s2);

    assign full = (wgray[AW:AW-1] == ~rgray_s2[AW:AW-1]) &&
                  (wgray[AW-2:0] == rgray_s2[AW-2:0]);

    wire have_word = (wbin_rs != rbin);
    wire load      = have_word && (!out_valid || ren);

    assign dout  = dout_q;
    assign empty = !out_valid;

    always @(posedge wclk)
        if (wen && !full)
            mem[waddr] <= din;

    always @(posedge rclk)
        if (load)
            dout_q <= mem[raddr];

    always @(posedge wclk or negedge wrst_n) begin
        if (!wrst_n) begin
            wbin  <= {(AW+1){1'b0}};
            waddr <= {AW{1'b0}};
        end else if (wen && !full) begin
            waddr <= waddr + 1'b1;
            wbin  <= wbin + 1'b1;
        end
    end

    always @(posedge rclk or negedge rrst_n) begin
        if (!rrst_n) begin
            rbin      <= {(AW+1){1'b0}};
            raddr     <= {AW{1'b0}};
            out_valid <= 1'b0;
        end else begin
            if (load) begin
                raddr <= raddr + 1'b1;
                rbin  <= rbin + 1'b1;
            end
            out_valid <= load || (out_valid && !ren);
        end
    end

    always @(posedge wclk or negedge wrst_n) begin
        if (!wrst_n) begin
            rgray_s1 <= {(AW+1){1'b0}};
            rgray_s2 <= {(AW+1){1'b0}};
        end else begin
            rgray_s1 <= rgray;
            rgray_s2 <= rgray_s1;
        end
    end

    always @(posedge rclk or negedge rrst_n) begin
        if (!rrst_n) begin
            wgray_s1 <= {(AW+1){1'b0}};
            wgray_s2 <= {(AW+1){1'b0}};
        end else begin
            wgray_s1 <= wgray;
            wgray_s2 <= wgray_s1;
        end
    end

endmodule
