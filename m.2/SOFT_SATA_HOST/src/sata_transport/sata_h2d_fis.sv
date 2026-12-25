// Combinational SATA FIS word encoder.
//
// is_dma_setup=1: seven-dword DMA Setup FIS (type 41h) per SATA 3.4/3.5
//            (Figure 336). DW0 = {8'h00, 8'h00, dmas_flags, 41h} where
//            dmas_flags is byte 1: bit7=A, bit6=I, bit5=D,
//            bits[3:0]=PM port; DW1 =
//            buffer id low (aux); DW2 = buffer id high (dmas_cookie); DW3
//            = 0 (reserved); DW4/DW5 (buffer offset, transfer count) come
//            from payload_data at those indices; DW6 = 0 (reserved).
// is_data=1: Data FIS (type 46h) header at index 0, caller-supplied payload
//            dwords at indices 1..data_len_dw; last is asserted at
//            data_len_dw. A legal Data FIS has 1..2048 payload dwords;
//            cfg_error flags 0 or an overlong length.
// is_dma_setup=is_data=0: five-dword Register Host-to-Device FIS (27h).
//
// The caller owns valid/ready, frame start/end, timeout and abort handling;
// this module only maps fields to transmitted dwords.

module sata_h2d_fis #(
    parameter [7:0] REG_H2D_TYPE   = 8'h27,
    parameter [7:0] DMA_SETUP_TYPE = 8'h41,
    parameter [7:0] DATA_TYPE      = 8'h46,
    parameter integer DATA_MAX_DW = 2048
) (
    input  wire        is_data,
    input  wire        is_dma_setup,
    input  wire [7:0]  dmas_flags,
    input  wire [31:0] dmas_cookie,
    input  wire [11:0] idx,
    input  wire [11:0] data_len_dw,
    input  wire [31:0] payload_data,

    input  wire [7:0]  command,
    input  wire [7:0]  c_port,
    input  wire [15:0] features,
    input  wire [47:0] lba,
    input  wire [15:0] count,
    input  wire [7:0]  device,
    input  wire [7:0]  control,
    input  wire [7:0]  icc,
    input  wire [31:0] aux,

    output reg  [31:0] dword,
    output wire        last,
    output wire        cfg_error
);

    wire [31:0] data_len_ext = {20'd0, data_len_dw};

    wire [31:0] h2d_dword;
    wire [31:0] data_dword;
    wire [31:0] dmas_dword;

    assign h2d_dword =
        (idx == 12'd0) ? {features[7:0], command, c_port, REG_H2D_TYPE} :
        (idx == 12'd1) ? {device, lba[23:16], lba[15:8], lba[7:0]} :
        (idx == 12'd2) ? {features[15:8], lba[47:40], lba[39:32], lba[31:24]} :
        (idx == 12'd3) ? {control, icc, count[15:8], count[7:0]} :
        (idx == 12'd4) ? aux :
                         32'd0;

    assign data_dword =
        (idx == 12'd0)            ? {24'd0, DATA_TYPE} :
        (idx <= data_len_dw)      ? payload_data :
                                    32'd0;

    assign dmas_dword =
        (idx == 12'd0) ? {8'h00, 8'h00, dmas_flags, DMA_SETUP_TYPE} :
        (idx == 12'd1) ? aux :
        (idx == 12'd2) ? dmas_cookie :
        (idx == 12'd3) ? 32'd0 :
        (idx == 12'd4) ? payload_data :
        (idx == 12'd5) ? payload_data :
                         32'd0;

    always @* begin
        if (is_dma_setup)
            dword = dmas_dword;
        else if (is_data)
            dword = data_dword;
        else
            dword = h2d_dword;
    end

    assign cfg_error = is_data && ((data_len_dw == 12'd0) ||
                                   (data_len_ext > DATA_MAX_DW));
    assign last = is_dma_setup ? (idx == 12'd6)
                : is_data      ? (!cfg_error && (idx == data_len_dw))
                               : (idx == 12'd4);

endmodule
