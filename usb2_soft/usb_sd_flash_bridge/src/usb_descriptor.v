// USB device/configuration/string descriptor ROM.
// One vendor-specific configuration/interface with six bulk endpoints:
//   EP1 OUT 0x01 / EP1 IN 0x81   (SD bridge)
//   EP2 OUT 0x02 / EP2 IN 0x82   (Flash B bridge)
//   EP15 OUT 0x0F / EP15 IN 0x8F (Flash A bridge, MSPI pins reused as GPIO)
// Full speed packets are 64 bytes, high speed packets 512 bytes.
module usb_desc #(
        parameter VENDORID = 16'h359F,
        parameter PRODUCTID = 16'h2011,
        parameter VERSIONBCD = 16'h0100,
        parameter VENDORSTR = "Sipeed",
        parameter VENDORSTR_LEN = 6,
        parameter PRODUCTSTR = "USB2 SPIBridge",
        parameter PRODUCTSTR_LEN = 14,
        parameter SERIALSTR = "SVC00001",
        parameter SERIALSTR_LEN = 8,
        parameter HSSUPPORT = 1,
        parameter SELFPOWERED = 0
)
(
        input         CLK                   ,
        input         RESET                 ,
        input  [15:0] i_pid                 ,
        input  [15:0] i_vid                 ,
        input  [15:0] i_descrom_raddr       ,
        output [ 7:0] o_descrom_rdat        ,
        output [15:0] o_desc_dev_addr       ,
        output [15:0] o_desc_dev_len        ,
        output [15:0] o_desc_qual_addr      ,
        output [15:0] o_desc_qual_len       ,
        output [15:0] o_desc_fscfg_addr     ,
        output [15:0] o_desc_fscfg_len      ,
        output [15:0] o_desc_hscfg_addr     ,
        output [15:0] o_desc_hscfg_len      ,
        output [15:0] o_desc_oscfg_addr     ,
        output [15:0] o_desc_bos_addr       ,
        output [15:0] o_desc_bos_len        ,
        output [15:0] o_desc_strlang_addr   ,
        output [15:0] o_desc_strvendor_addr ,
        output [15:0] o_desc_strvendor_len  ,
        output [15:0] o_desc_strproduct_addr,
        output [15:0] o_desc_strproduct_len ,
        output [15:0] o_desc_strserial_addr ,
        output [15:0] o_desc_strserial_len  ,
        output        o_descrom_have_strings
);

    localparam  DESC_DEV_ADDR         = 0;
    localparam  DESC_DEV_LEN          = 18;
    localparam  DESC_QUAL_ADDR        = 20;
    localparam  DESC_QUAL_LEN         = 10;
    localparam  DESC_FSCFG_ADDR       = 32;
    localparam  DESC_FSCFG_LEN        = 60;   // 9 cfg + 9 iface + 6*7 endpoint
    localparam  DESC_HSCFG_ADDR       = DESC_FSCFG_ADDR + DESC_FSCFG_LEN;
    localparam  DESC_HSCFG_LEN        = 60;
    localparam  DESC_OSCFG_ADDR       = DESC_HSCFG_ADDR + DESC_HSCFG_LEN;
    localparam  DESC_OSCFG_LEN        = 1;
    localparam  DESC_BOS_ADDR         = DESC_OSCFG_ADDR + DESC_OSCFG_LEN;
    localparam  DESC_BOS_LEN          = 33;
    localparam  DESC_STRLANG_ADDR     = DESC_BOS_ADDR + DESC_BOS_LEN;
    localparam  DESC_STRVENDOR_ADDR   = DESC_STRLANG_ADDR + 4;
    localparam  DESC_STRVENDOR_LEN    = 2 + 2*VENDORSTR_LEN;
    localparam  DESC_STRPRODUCT_ADDR  = DESC_STRVENDOR_ADDR + DESC_STRVENDOR_LEN;
    localparam  DESC_STRPRODUCT_LEN   = 2 + 2*PRODUCTSTR_LEN;
    localparam  DESC_STRSERIAL_ADDR   = DESC_STRPRODUCT_ADDR + DESC_STRPRODUCT_LEN;
    localparam  DESC_STRSERIAL_LEN    = 2 + 2*SERIALSTR_LEN;
    localparam  DESC_END_ADDR         = DESC_STRSERIAL_ADDR + DESC_STRSERIAL_LEN;

    assign  o_desc_dev_addr        = DESC_DEV_ADDR        ;
    assign  o_desc_dev_len         = DESC_DEV_LEN         ;
    assign  o_desc_qual_addr       = DESC_QUAL_ADDR       ;
    assign  o_desc_qual_len        = DESC_QUAL_LEN        ;
    assign  o_desc_fscfg_addr      = DESC_FSCFG_ADDR      ;
    assign  o_desc_fscfg_len       = DESC_FSCFG_LEN       ;
    assign  o_desc_hscfg_addr      = DESC_HSCFG_ADDR      ;
    assign  o_desc_hscfg_len       = DESC_HSCFG_LEN       ;
    assign  o_desc_oscfg_addr      = DESC_OSCFG_ADDR      ;
    assign  o_desc_bos_addr        = DESC_BOS_ADDR        ;
    assign  o_desc_bos_len         = DESC_BOS_LEN         ;
    assign  o_desc_strlang_addr    = DESC_STRLANG_ADDR    ;
    assign  o_desc_strvendor_addr  = DESC_STRVENDOR_ADDR  ;
    assign  o_desc_strvendor_len   = DESC_STRVENDOR_LEN   ;
    assign  o_desc_strproduct_addr = DESC_STRPRODUCT_ADDR ;
    assign  o_desc_strproduct_len  = DESC_STRPRODUCT_LEN  ;
    assign  o_desc_strserial_addr  = DESC_STRSERIAL_ADDR  ;
    assign  o_desc_strserial_len   = DESC_STRSERIAL_LEN   ;

    localparam descrom_have_strings = (VENDORSTR_LEN > 0 || PRODUCTSTR_LEN > 0 || SERIALSTR_LEN > 0);
    localparam descrom_len = (HSSUPPORT || descrom_have_strings) ?
        ((descrom_have_strings) ? DESC_END_ADDR : DESC_OSCFG_ADDR + DESC_OSCFG_LEN) :
        DESC_FSCFG_ADDR + DESC_FSCFG_LEN;
    assign o_descrom_have_strings = descrom_have_strings;

    reg [7:0] descrom [0 : descrom_len-1];
    integer i;
    integer z;

    always @(posedge CLK or posedge RESET)
      if (RESET) begin
        // ---- 18-byte device descriptor -------------------------------
        descrom[0]  <= 8'h12;                        // bLength
        descrom[1]  <= 8'h01;                        // device descriptor
        descrom[2]  <= 8'h10;                        // bcdUSB = 2.10 (BOS/WCID)
        descrom[3]  <= (HSSUPPORT)? 8'h02 : 8'h01;
        descrom[4]  <= 8'hFF;                        // bDeviceClass (vendor)
        descrom[5]  <= 8'hFF;
        descrom[6]  <= 8'hFF;
        descrom[7]  <= 8'h40;                        // bMaxPacketSize0 = 64
        descrom[8]  <= VENDORID[7:0];
        descrom[9]  <= VENDORID[15:8];
        descrom[10] <= PRODUCTID[7:0];
        descrom[11] <= PRODUCTID[15:8];
        descrom[12] <= VERSIONBCD[7:0];
        descrom[13] <= VERSIONBCD[15:8];
        descrom[14] <= (VENDORSTR_LEN > 0)?  8'h01 : 8'h00;
        descrom[15] <= (PRODUCTSTR_LEN > 0)? 8'h02 : 8'h00;
        descrom[16] <= (SERIALSTR_LEN > 0)?  8'h03 : 8'h00;
        descrom[17] <= 8'h01;                        // bNumConfigurations
        descrom[18] <= 8'h00;
        descrom[19] <= 8'h00;
        // ---- 10-byte device qualifier --------------------------------
        descrom[20] <= 8'h0a;
        descrom[21] <= 8'h06;
        descrom[22] <= 8'h10;                        // bcdUSB = 2.10
        descrom[23] <= 8'h02;
        descrom[24] <= 8'hFF;                        // bDeviceClass
        descrom[25] <= 8'hFF;
        descrom[26] <= 8'hFF;
        descrom[27] <= 8'h40;
        descrom[28] <= 8'h01;
        descrom[29] <= 8'h00;
        descrom[30] <= 8'h00;
        descrom[31] <= 8'h00;
        // ---- full-speed configuration (60 bytes) ---------------------
        descrom[DESC_FSCFG_ADDR + 0]  <= 8'h09;      // bLength
        descrom[DESC_FSCFG_ADDR + 1]  <= 8'h02;      // configuration descriptor
        descrom[DESC_FSCFG_ADDR + 2]  <= DESC_FSCFG_LEN[7:0];
        descrom[DESC_FSCFG_ADDR + 3]  <= DESC_FSCFG_LEN[15:8];
        descrom[DESC_FSCFG_ADDR + 4]  <= 8'h01;      // bNumInterfaces = 1
        descrom[DESC_FSCFG_ADDR + 5]  <= 8'h01;      // bConfigurationValue = 1
        descrom[DESC_FSCFG_ADDR + 6]  <= 8'h00;      // iConfiguration
        descrom[DESC_FSCFG_ADDR + 7]  <= (SELFPOWERED)? 8'hc0 : 8'h80;
        descrom[DESC_FSCFG_ADDR + 8]  <= 8'hFA;      // bMaxPower = 500 mA
        // interface 0: vendor specific, 6 bulk endpoints
        descrom[DESC_FSCFG_ADDR + 9]  <= 8'h09;
        descrom[DESC_FSCFG_ADDR + 10] <= 8'h04;
        descrom[DESC_FSCFG_ADDR + 11] <= 8'h00;      // bInterfaceNumber = 0
        descrom[DESC_FSCFG_ADDR + 12] <= 8'h00;      // bAlternateSetting = 0
        descrom[DESC_FSCFG_ADDR + 13] <= 8'h06;      // bNumEndpoints = 6
        descrom[DESC_FSCFG_ADDR + 14] <= 8'hFF;      // bInterfaceClass
        descrom[DESC_FSCFG_ADDR + 15] <= 8'hFF;      // bInterfaceSubClass
        descrom[DESC_FSCFG_ADDR + 16] <= 8'hFF;      // bInterfaceProtocol
        descrom[DESC_FSCFG_ADDR + 17] <= 8'h00;      // iInterface
        // EP1 OUT (SD)
        descrom[DESC_FSCFG_ADDR + 18] <= 8'h07;
        descrom[DESC_FSCFG_ADDR + 19] <= 8'h05;
        descrom[DESC_FSCFG_ADDR + 20] <= 8'h01;
        descrom[DESC_FSCFG_ADDR + 21] <= 8'h02;      // bulk
        descrom[DESC_FSCFG_ADDR + 22] <= 8'h40;      // 64 bytes
        descrom[DESC_FSCFG_ADDR + 23] <= 8'h00;
        descrom[DESC_FSCFG_ADDR + 24] <= 8'h00;
        // EP1 IN (SD)
        descrom[DESC_FSCFG_ADDR + 25] <= 8'h07;
        descrom[DESC_FSCFG_ADDR + 26] <= 8'h05;
        descrom[DESC_FSCFG_ADDR + 27] <= 8'h81;
        descrom[DESC_FSCFG_ADDR + 28] <= 8'h02;
        descrom[DESC_FSCFG_ADDR + 29] <= 8'h40;
        descrom[DESC_FSCFG_ADDR + 30] <= 8'h00;
        descrom[DESC_FSCFG_ADDR + 31] <= 8'h00;
        // EP2 OUT (Flash B)
        descrom[DESC_FSCFG_ADDR + 32] <= 8'h07;
        descrom[DESC_FSCFG_ADDR + 33] <= 8'h05;
        descrom[DESC_FSCFG_ADDR + 34] <= 8'h02;
        descrom[DESC_FSCFG_ADDR + 35] <= 8'h02;
        descrom[DESC_FSCFG_ADDR + 36] <= 8'h40;
        descrom[DESC_FSCFG_ADDR + 37] <= 8'h00;
        descrom[DESC_FSCFG_ADDR + 38] <= 8'h00;
        // EP2 IN (Flash B)
        descrom[DESC_FSCFG_ADDR + 39] <= 8'h07;
        descrom[DESC_FSCFG_ADDR + 40] <= 8'h05;
        descrom[DESC_FSCFG_ADDR + 41] <= 8'h82;
        descrom[DESC_FSCFG_ADDR + 42] <= 8'h02;
        descrom[DESC_FSCFG_ADDR + 43] <= 8'h40;
        descrom[DESC_FSCFG_ADDR + 44] <= 8'h00;
        descrom[DESC_FSCFG_ADDR + 45] <= 8'h00;
        // EP15 OUT (Flash A)
        descrom[DESC_FSCFG_ADDR + 46] <= 8'h07;
        descrom[DESC_FSCFG_ADDR + 47] <= 8'h05;
        descrom[DESC_FSCFG_ADDR + 48] <= 8'h0F;
        descrom[DESC_FSCFG_ADDR + 49] <= 8'h02;
        descrom[DESC_FSCFG_ADDR + 50] <= 8'h40;
        descrom[DESC_FSCFG_ADDR + 51] <= 8'h00;
        descrom[DESC_FSCFG_ADDR + 52] <= 8'h00;
        // EP15 IN (Flash A)
        descrom[DESC_FSCFG_ADDR + 53] <= 8'h07;
        descrom[DESC_FSCFG_ADDR + 54] <= 8'h05;
        descrom[DESC_FSCFG_ADDR + 55] <= 8'h8F;
        descrom[DESC_FSCFG_ADDR + 56] <= 8'h02;
        descrom[DESC_FSCFG_ADDR + 57] <= 8'h40;
        descrom[DESC_FSCFG_ADDR + 58] <= 8'h00;
        descrom[DESC_FSCFG_ADDR + 59] <= 8'h00;
        // ---- high-speed configuration (60 bytes) ---------------------
        descrom[DESC_HSCFG_ADDR + 0]  <= 8'h09;
        descrom[DESC_HSCFG_ADDR + 1]  <= 8'h02;
        descrom[DESC_HSCFG_ADDR + 2]  <= DESC_HSCFG_LEN[7:0];
        descrom[DESC_HSCFG_ADDR + 3]  <= DESC_HSCFG_LEN[15:8];
        descrom[DESC_HSCFG_ADDR + 4]  <= 8'h01;
        descrom[DESC_HSCFG_ADDR + 5]  <= 8'h01;
        descrom[DESC_HSCFG_ADDR + 6]  <= 8'h00;
        descrom[DESC_HSCFG_ADDR + 7]  <= (SELFPOWERED)? 8'hc0 : 8'h80;
        descrom[DESC_HSCFG_ADDR + 8]  <= 8'hFA;
        descrom[DESC_HSCFG_ADDR + 9]  <= 8'h09;
        descrom[DESC_HSCFG_ADDR + 10] <= 8'h04;
        descrom[DESC_HSCFG_ADDR + 11] <= 8'h00;
        descrom[DESC_HSCFG_ADDR + 12] <= 8'h00;
        descrom[DESC_HSCFG_ADDR + 13] <= 8'h06;      // bNumEndpoints = 6
        descrom[DESC_HSCFG_ADDR + 14] <= 8'hFF;
        descrom[DESC_HSCFG_ADDR + 15] <= 8'hFF;
        descrom[DESC_HSCFG_ADDR + 16] <= 8'hFF;
        descrom[DESC_HSCFG_ADDR + 17] <= 8'h00;
        // EP1 OUT (SD)
        descrom[DESC_HSCFG_ADDR + 18] <= 8'h07;
        descrom[DESC_HSCFG_ADDR + 19] <= 8'h05;
        descrom[DESC_HSCFG_ADDR + 20] <= 8'h01;
        descrom[DESC_HSCFG_ADDR + 21] <= 8'h02;
        descrom[DESC_HSCFG_ADDR + 22] <= 8'h00;
        descrom[DESC_HSCFG_ADDR + 23] <= 8'h02;      // 512 bytes
        descrom[DESC_HSCFG_ADDR + 24] <= 8'h00;
        // EP1 IN (SD)
        descrom[DESC_HSCFG_ADDR + 25] <= 8'h07;
        descrom[DESC_HSCFG_ADDR + 26] <= 8'h05;
        descrom[DESC_HSCFG_ADDR + 27] <= 8'h81;
        descrom[DESC_HSCFG_ADDR + 28] <= 8'h02;
        descrom[DESC_HSCFG_ADDR + 29] <= 8'h00;
        descrom[DESC_HSCFG_ADDR + 30] <= 8'h02;
        descrom[DESC_HSCFG_ADDR + 31] <= 8'h00;
        // EP2 OUT (Flash B)
        descrom[DESC_HSCFG_ADDR + 32] <= 8'h07;
        descrom[DESC_HSCFG_ADDR + 33] <= 8'h05;
        descrom[DESC_HSCFG_ADDR + 34] <= 8'h02;
        descrom[DESC_HSCFG_ADDR + 35] <= 8'h02;
        descrom[DESC_HSCFG_ADDR + 36] <= 8'h00;
        descrom[DESC_HSCFG_ADDR + 37] <= 8'h02;
        descrom[DESC_HSCFG_ADDR + 38] <= 8'h00;
        // EP2 IN (Flash B)
        descrom[DESC_HSCFG_ADDR + 39] <= 8'h07;
        descrom[DESC_HSCFG_ADDR + 40] <= 8'h05;
        descrom[DESC_HSCFG_ADDR + 41] <= 8'h82;
        descrom[DESC_HSCFG_ADDR + 42] <= 8'h02;
        descrom[DESC_HSCFG_ADDR + 43] <= 8'h00;
        descrom[DESC_HSCFG_ADDR + 44] <= 8'h02;
        descrom[DESC_HSCFG_ADDR + 45] <= 8'h00;
        // EP15 OUT (Flash A)
        descrom[DESC_HSCFG_ADDR + 46] <= 8'h07;
        descrom[DESC_HSCFG_ADDR + 47] <= 8'h05;
        descrom[DESC_HSCFG_ADDR + 48] <= 8'h0F;
        descrom[DESC_HSCFG_ADDR + 49] <= 8'h02;
        descrom[DESC_HSCFG_ADDR + 50] <= 8'h00;
        descrom[DESC_HSCFG_ADDR + 51] <= 8'h02;
        descrom[DESC_HSCFG_ADDR + 52] <= 8'h00;
        // EP15 IN (Flash A)
        descrom[DESC_HSCFG_ADDR + 53] <= 8'h07;
        descrom[DESC_HSCFG_ADDR + 54] <= 8'h05;
        descrom[DESC_HSCFG_ADDR + 55] <= 8'h8F;
        descrom[DESC_HSCFG_ADDR + 56] <= 8'h02;
        descrom[DESC_HSCFG_ADDR + 57] <= 8'h00;
        descrom[DESC_HSCFG_ADDR + 58] <= 8'h02;
        descrom[DESC_HSCFG_ADDR + 59] <= 8'h00;
        // ---- other speed configuration placeholder -------------------
        descrom[DESC_OSCFG_ADDR + 0] <= 8'h07;
        // ---- BOS descriptor (WCID20 platform capability) -------------
        descrom[DESC_BOS_ADDR + 0]  <= 8'h05;   // bLength
        descrom[DESC_BOS_ADDR + 1]  <= 8'h0F;   // BOS
        descrom[DESC_BOS_ADDR + 2]  <= 8'h21;   // wTotalLength = 33
        descrom[DESC_BOS_ADDR + 3]  <= 8'h00;
        descrom[DESC_BOS_ADDR + 4]  <= 8'h01;   // bNumDeviceCaps
        descrom[DESC_BOS_ADDR + 5]  <= 8'h1C;   // capability bLength = 28
        descrom[DESC_BOS_ADDR + 6]  <= 8'h10;   // device capability
        descrom[DESC_BOS_ADDR + 7]  <= 8'h05;   // PLATFORM
        descrom[DESC_BOS_ADDR + 8]  <= 8'h00;   // bReserved
        descrom[DESC_BOS_ADDR + 9]  <= 8'hDF;   // platform capability UUID
        descrom[DESC_BOS_ADDR + 10] <= 8'h60;
        descrom[DESC_BOS_ADDR + 11] <= 8'hDD;
        descrom[DESC_BOS_ADDR + 12] <= 8'hD8;
        descrom[DESC_BOS_ADDR + 13] <= 8'h89;
        descrom[DESC_BOS_ADDR + 14] <= 8'h45;
        descrom[DESC_BOS_ADDR + 15] <= 8'hC7;
        descrom[DESC_BOS_ADDR + 16] <= 8'h4C;
        descrom[DESC_BOS_ADDR + 17] <= 8'h9C;
        descrom[DESC_BOS_ADDR + 18] <= 8'hD2;
        descrom[DESC_BOS_ADDR + 19] <= 8'h65;
        descrom[DESC_BOS_ADDR + 20] <= 8'h9D;
        descrom[DESC_BOS_ADDR + 21] <= 8'h9E;
        descrom[DESC_BOS_ADDR + 22] <= 8'h64;
        descrom[DESC_BOS_ADDR + 23] <= 8'h8A;
        descrom[DESC_BOS_ADDR + 24] <= 8'h9F;
        descrom[DESC_BOS_ADDR + 25] <= 8'h00;   // dwWindowsVersion
        descrom[DESC_BOS_ADDR + 26] <= 8'h00;
        descrom[DESC_BOS_ADDR + 27] <= 8'h03;
        descrom[DESC_BOS_ADDR + 28] <= 8'h06;
        descrom[DESC_BOS_ADDR + 29] <= 8'hA4;   // wDescriptorSetTotalLength = 164
        descrom[DESC_BOS_ADDR + 30] <= 8'h00;
        descrom[DESC_BOS_ADDR + 31] <= 8'h17;   // bVendorCode (MS OS 2.0 set)
        descrom[DESC_BOS_ADDR + 32] <= 8'h00;   // bAltEnumCode
        // ---- strings -------------------------------------------------
        if (descrom_len > DESC_STRLANG_ADDR) begin
            descrom[DESC_STRLANG_ADDR + 0] <= 8'h04;
            descrom[DESC_STRLANG_ADDR + 1] <= 8'h03;
            descrom[DESC_STRLANG_ADDR + 2] <= 8'h09;
            descrom[DESC_STRLANG_ADDR + 3] <= 8'h04;  // English (US)
            descrom[DESC_STRVENDOR_ADDR + 0] <= 2 + 2*VENDORSTR_LEN;
            descrom[DESC_STRVENDOR_ADDR + 1] <= 8'h03;
            for (i = 0; i < VENDORSTR_LEN; i = i + 1) begin
                for (z = 0; z < 8; z = z + 1) begin
                    descrom[DESC_STRVENDOR_ADDR + 2*i + 2][z] <= VENDORSTR[(VENDORSTR_LEN - 1 - i)*8+z];
                end
                descrom[DESC_STRVENDOR_ADDR + 2*i + 3] <= 8'h00;
            end
            descrom[DESC_STRPRODUCT_ADDR + 0] <= 2 + 2*PRODUCTSTR_LEN;
            descrom[DESC_STRPRODUCT_ADDR + 1] <= 8'h03;
            for (i = 0; i < PRODUCTSTR_LEN; i = i + 1) begin
                for (z = 0; z < 8; z = z + 1) begin
                    descrom[DESC_STRPRODUCT_ADDR + 2*i + 2][z] <= PRODUCTSTR[(PRODUCTSTR_LEN - 1 - i)*8+z];
                end
                descrom[DESC_STRPRODUCT_ADDR + 2*i + 3] <= 8'h00;
            end
            descrom[DESC_STRSERIAL_ADDR + 0] <= 2 + 2*SERIALSTR_LEN;
            descrom[DESC_STRSERIAL_ADDR + 1] <= 8'h03;
            for (i = 0; i < SERIALSTR_LEN; i = i + 1) begin
                for (z = 0; z < 8; z = z + 1) begin
                    descrom[DESC_STRSERIAL_ADDR + 2*i + 2][z] <= SERIALSTR[(SERIALSTR_LEN - 1 - i)*8+z];
                end
                descrom[DESC_STRSERIAL_ADDR + 2*i + 3] <= 8'h00;
            end
        end
      end
      else begin
          // descriptor offsets 8..9 = idVendor, 10..11 = idProduct
          descrom[8]  <= ((i_vid != 16'h0000)&&(i_vid != 16'hFFFF)) ? i_vid[7:0]  : VENDORID[7:0];
          descrom[9]  <= ((i_vid != 16'h0000)&&(i_vid != 16'hFFFF)) ? i_vid[15:8] : VENDORID[15:8];
          descrom[10] <= ((i_pid != 16'h0000)&&(i_pid != 16'hFFFF)) ? i_pid[7:0]  : PRODUCTID[7:0];
          descrom[11] <= ((i_pid != 16'h0000)&&(i_pid != 16'hFFFF)) ? i_pid[15:8] : PRODUCTID[15:8];
      end

    assign o_descrom_rdat = descrom[i_descrom_raddr];
endmodule
