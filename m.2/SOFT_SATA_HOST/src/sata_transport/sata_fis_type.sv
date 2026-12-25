// SATA FIS type decoder.
//
// Pure combinational classification of the first dword's FIS type byte and
// the fixed dword length for that type. Frame-boundary tracking stays in
// sata_fis_rx; parsers and tests share this one table.

module sata_fis_type (
    input  wire [7:0]  t,
    output wire        is_reg_h2d,    // 27h Register - Host to Device
    output wire        is_reg_d2h,    // 34h Register - Device to Host
    output wire        is_dma_act,    // 39h DMA Activate
    output wire        is_dma_setup,  // 41h DMA Setup
    output wire        is_data,       // 46h Data
    output wire        is_bist,       // 58h BIST
    output wire        is_pio_setup,  // 5Fh PIO Setup
    output wire        is_set_dev,    // A1h Set Device Bits
    output wire        known,
    output wire        known_rx,      // device->host receive accept set
    output wire [12:0] fixed_len,     // 0 = variable length
    output wire        fixed
);

    assign is_reg_h2d   = (t == 8'h27);
    assign is_reg_d2h   = (t == 8'h34);
    assign is_dma_act   = (t == 8'h39);
    assign is_dma_setup = (t == 8'h41);
    assign is_data      = (t == 8'h46);
    assign is_bist      = (t == 8'h58);
    assign is_pio_setup = (t == 8'h5f);
    assign is_set_dev   = (t == 8'ha1);
    assign known = is_reg_h2d | is_reg_d2h | is_dma_act | is_dma_setup
                 | is_data | is_bist | is_pio_setup | is_set_dev;
    // Host receive accept set: device->host types. 27h is H2D-only.
    assign known_rx = is_reg_d2h | is_dma_act | is_dma_setup | is_data
                    | is_bist | is_pio_setup | is_set_dev;

    // SATA 3.4/3.5 fixed lengths; 46h Data and unknown types are variable.
    assign fixed_len = is_reg_h2d   ? 13'd5  :
                       is_reg_d2h   ? 13'd5  :
                       is_dma_act   ? 13'd1  :
                       is_dma_setup ? 13'd7  :
                       is_bist      ? 13'd3  :
                       is_pio_setup ? 13'd5  :
                       is_set_dev   ? 13'd2  : 13'd0;
    assign fixed = (fixed_len != 13'd0);

endmodule
