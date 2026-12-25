// EP0 responder for the Microsoft OS 2.0 descriptor set (WINUSB / WCID20).
//
// Windows issues  bmRequestType=0xC0, bRequest=0x17, wValue=0, wIndex=7,
// wLength=164 (the set length advertised in the BOS platform capability
// descriptor) after seeing that BOS descriptor. A shorter wLength is served
// truncated; wLength=0 is ignored.
// This module streams the descriptor set from usb_msos20_desc as EP0 IN data.
// Control-transfer pattern adapted from the Gowin USB 2.0 device reference.
module usb_wcid (
    input             clk,
    input             rst,
    input             setup_active,
    input      [3:0]  endpt_sel,
    input             usb_rxval,
    input      [7:0]  usb_rxdat,
    input             usb_txact,
    input             usb_txpop,
    output [7:0]      endpt0_dat_o,
    output [11:0]     endpt0_txlen_o,
    output            endpt0_send_o
);

    localparam [7:0] VENDOR_REQ_MSOS20 = 8'h17;
    localparam [3:0] ENDPT_CONTROL     = 4'h0;

    localparam [2:0] MS_CHECK_BMREQ  = 3'd0,
                     MS_CHECK_BREQ   = 3'd1,
                     MS_CHECK_WVALUE = 3'd2,
                     MS_CHECK_WINDEX = 3'd3,
                     MS_CHECK_WLEN   = 3'd4,
                     MS_SEND_DESC    = 3'd5;

    reg [2:0]  stage;
    reg [7:0]  bmRequestType;
    reg [7:0]  bRequest;
    reg [15:0] wValue;
    reg [15:0] wIndex;
    reg [15:0] wLength;

    reg [7:0]  ms_byte;
    reg        ms_valid;
    reg [6:0]  ms_pkt_len;   // <= 64
    reg [3:0]  ms_stage;
    reg [8:0]  ms_addr;      // <= 164
    reg [8:0]  ms_total;     // <= 164
    reg [5:0]  ms_cnt;       // counts 0..63
    reg        ms_sending;

    wire [7:0]  rom_byte;
    wire [15:0] rom_len;
    wire [8:0]  ms_remaining = ms_total - ms_addr;

    usb_msos20_desc u_desc (
        .addr ({7'b0, ms_addr}),
        .rdat (rom_byte),
        .len  (rom_len)
    );

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            stage         <= 3'd0;
            bmRequestType <= 8'd0;
            bRequest      <= 8'd0;
            wValue        <= 16'd0;
            wIndex        <= 16'd0;
            wLength       <= 16'd0;
        end else if (setup_active) begin
            if (usb_rxval && (endpt_sel == ENDPT_CONTROL)) begin
                case (stage)
                3'd0: begin bmRequestType <= usb_rxdat; stage <= 3'd1; end
                3'd1: begin bRequest      <= usb_rxdat; stage <= 3'd2; end
                3'd2: begin wValue[7:0]   <= usb_rxdat; stage <= 3'd3; end
                3'd3: begin wValue[15:8]  <= usb_rxdat; stage <= 3'd4; end
                3'd4: begin wIndex[7:0]   <= usb_rxdat; stage <= 3'd5; end
                3'd5: begin wIndex[15:8]  <= usb_rxdat; stage <= 3'd6; end
                3'd6: begin wLength[7:0]  <= usb_rxdat; stage <= 3'd7; end
                3'd7: begin wLength[15:8] <= usb_rxdat; stage <= 3'd0; end
                default: stage <= 3'd0;
                endcase
            end
        end else begin
            stage <= 3'd0;
        end
    end

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            ms_stage   <= MS_CHECK_BMREQ;
            ms_byte    <= 8'd0;
            ms_valid   <= 1'b0;
            ms_pkt_len <= 7'd0;
            ms_addr    <= 9'd0;
            ms_total   <= 9'd0;
            ms_cnt     <= 6'd0;
            ms_sending <= 1'b0;
        end else begin
            case (ms_stage)
            MS_CHECK_BMREQ: begin
                if ((bmRequestType == 8'hC0) && (stage == 3'd1))
                    ms_stage <= MS_CHECK_BREQ;
                ms_valid   <= 1'b0;
                ms_pkt_len <= 7'd0;
                ms_addr    <= 9'd0;
                ms_cnt     <= 6'd0;
                ms_sending <= 1'b0;
            end
            MS_CHECK_BREQ: begin
                if (stage == 3'd2)
                    ms_stage <= (bRequest == VENDOR_REQ_MSOS20) ? MS_CHECK_WVALUE : MS_CHECK_BMREQ;
            end
            MS_CHECK_WVALUE: begin
                if (stage == 3'd4)
                    ms_stage <= (wValue == 16'd0) ? MS_CHECK_WINDEX : MS_CHECK_BMREQ;
            end
            MS_CHECK_WINDEX: begin
                if (stage == 3'd6)
                    ms_stage <= (wIndex == 16'd7) ? MS_CHECK_WLEN : MS_CHECK_BMREQ;
            end
            MS_CHECK_WLEN: begin
                if (stage == 3'd0) begin
                    if (wLength != 16'd0) begin
                        ms_stage   <= MS_SEND_DESC;
                        ms_byte    <= rom_byte;
                        ms_valid   <= 1'b1;
                        ms_total   <= (wLength >= rom_len) ? rom_len[8:0] : wLength[8:0];
                        ms_pkt_len <= (wLength > 16'd64) ? 7'd64 : wLength[6:0];
                        ms_cnt     <= 6'd0;
                        ms_addr    <= 9'd1;
                        ms_sending <= 1'b1;
                    end else begin
                        ms_stage <= MS_CHECK_BMREQ;
                    end
                end
            end
            MS_SEND_DESC: begin
                if ((endpt_sel == ENDPT_CONTROL) && usb_txact && usb_txpop) begin
                    if (ms_addr >= ms_total) begin
                        ms_stage   <= MS_CHECK_BMREQ;
                        ms_byte    <= 8'd0;
                        ms_valid   <= 1'b0;
                        ms_pkt_len <= 7'd0;
                        ms_addr    <= 9'd0;
                        ms_total   <= 9'd0;
                        ms_cnt     <= 6'd0;
                        ms_sending <= 1'b0;
                    end else begin
                        ms_byte <= rom_byte;
                        ms_addr <= ms_addr + 1'b1;
                        if (ms_cnt == 6'd63) begin
                            ms_valid   <= 1'b0;
                            ms_cnt     <= 6'd0;
                            if (ms_remaining > 9'd64)
                                ms_pkt_len <= 7'd64;
                            else
                                ms_pkt_len <= ms_remaining[6:0];
                        end else begin
                            ms_cnt     <= ms_cnt + 1'b1;
                            ms_valid   <= 1'b1;
                        end
                    end
                end else if ((endpt_sel == ENDPT_CONTROL) && usb_txact) begin
                    ms_valid <= 1'b1;
                end
            end
            default: ms_stage <= MS_CHECK_BMREQ;
            endcase
        end
    end

    // Combinational EP0 output stage, as in the 60K reference: the byte and
    // its valid flag must change together in the same cycle, otherwise the
    // controller can pop the previous byte a second time.
    assign endpt0_dat_o   = ms_byte;
    assign endpt0_txlen_o = {5'b0, ms_pkt_len};
    assign endpt0_send_o  = ms_sending ? ms_valid : 1'b0;

endmodule

// Microsoft OS 2.0 descriptor set: set header + WINUSB compatible ID +
// DeviceInterfaceGUIDs registry property. 164 bytes total (spec-correct
// wPropertyDataLength DWORD; the 60K reference under-counts by 2).
//
module usb_msos20_desc #(
    parameter GUIDs     = "{7E5F1A20-3B4C-4D8E-9A11-5C6B2F0D8E71}",
    parameter GUIDs_LEN = 38
)(
    input      [15:0] addr,
    output reg [7:0]  rdat,
    output     [15:0] len
);

    localparam NAME     = "DeviceInterfaceGUIDs";
    localparam NAME_LEN = 20;
    localparam [15:0] SET_LEN = 16'd164;

    assign len = SET_LEN;

    function [7:0] rom_byte_of;
        input [7:0] a;
        begin
            case (a)
            // set header (10 bytes)
            8'd0: rom_byte_of = 8'h0A;
            8'd1: rom_byte_of = 8'h00;
            8'd2: rom_byte_of = 8'h00;                // wDescriptorType = 0
            8'd3: rom_byte_of = 8'h00;
            8'd4: rom_byte_of = 8'h00;                // dwWindowsVersion = 0x06030000
            8'd5: rom_byte_of = 8'h00;
            8'd6: rom_byte_of = 8'h03;
            8'd7: rom_byte_of = 8'h06;
            8'd8:  rom_byte_of = SET_LEN[7:0];
            8'd9:  rom_byte_of = SET_LEN[15:8];
            // compatible ID feature descriptor (20 bytes)
            8'd10: rom_byte_of = 8'h14;
            8'd11: rom_byte_of = 8'h00;
            8'd12: rom_byte_of = 8'h03;                // wDescriptorType = 3
            8'd13: rom_byte_of = 8'h00;
            8'd14: rom_byte_of = 8'h57;                // 'W'
            8'd15: rom_byte_of = 8'h49;                // 'I'
            8'd16: rom_byte_of = 8'h4E;                // 'N'
            8'd17: rom_byte_of = 8'h55;                // 'U'
            8'd18: rom_byte_of = 8'h53;                // 'S'
            8'd19: rom_byte_of = 8'h42;                // 'B'
            8'd20: rom_byte_of = 8'h00;
            8'd21: rom_byte_of = 8'h00;
            // (pad bytes 22..29 stay 0 -> default)
            // registry property feature descriptor (134 bytes)
            8'd30: rom_byte_of = 8'h86;                // wLength = 134
            8'd31: rom_byte_of = 8'h00;
            8'd32: rom_byte_of = 8'h04;                // wDescriptorType = 4
            8'd33: rom_byte_of = 8'h00;
            8'd34: rom_byte_of = 8'h07;                // wPropertyDataType = REG_MULTI_SZ
            8'd35: rom_byte_of = 8'h00;
            8'd36: rom_byte_of = 8'h2A;                // wPropertyNameLength = 42
            8'd37: rom_byte_of = 8'h00;
            // wPropertyName = "DeviceInterfaceGUIDs" UTF-16LE
            8'd38: rom_byte_of = NAME[(NAME_LEN-1-0)*8 +: 8]; // 'D'
            8'd39: rom_byte_of = 8'h00;
            8'd40: rom_byte_of = NAME[(NAME_LEN-1-1)*8 +: 8]; // 'e'
            8'd41: rom_byte_of = 8'h00;
            8'd42: rom_byte_of = NAME[(NAME_LEN-1-2)*8 +: 8]; // 'v'
            8'd43: rom_byte_of = 8'h00;
            8'd44: rom_byte_of = NAME[(NAME_LEN-1-3)*8 +: 8]; // 'i'
            8'd45: rom_byte_of = 8'h00;
            8'd46: rom_byte_of = NAME[(NAME_LEN-1-4)*8 +: 8]; // 'c'
            8'd47: rom_byte_of = 8'h00;
            8'd48: rom_byte_of = NAME[(NAME_LEN-1-5)*8 +: 8]; // 'e'
            8'd49: rom_byte_of = 8'h00;
            8'd50: rom_byte_of = NAME[(NAME_LEN-1-6)*8 +: 8]; // 'I'
            8'd51: rom_byte_of = 8'h00;
            8'd52: rom_byte_of = NAME[(NAME_LEN-1-7)*8 +: 8]; // 'n'
            8'd53: rom_byte_of = 8'h00;
            8'd54: rom_byte_of = NAME[(NAME_LEN-1-8)*8 +: 8]; // 't'
            8'd55: rom_byte_of = 8'h00;
            8'd56: rom_byte_of = NAME[(NAME_LEN-1-9)*8 +: 8]; // 'e'
            8'd57: rom_byte_of = 8'h00;
            8'd58: rom_byte_of = NAME[(NAME_LEN-1-10)*8 +: 8]; // 'r'
            8'd59: rom_byte_of = 8'h00;
            8'd60: rom_byte_of = NAME[(NAME_LEN-1-11)*8 +: 8]; // 'f'
            8'd61: rom_byte_of = 8'h00;
            8'd62: rom_byte_of = NAME[(NAME_LEN-1-12)*8 +: 8]; // 'a'
            8'd63: rom_byte_of = 8'h00;
            8'd64: rom_byte_of = NAME[(NAME_LEN-1-13)*8 +: 8]; // 'c'
            8'd65: rom_byte_of = 8'h00;
            8'd66: rom_byte_of = NAME[(NAME_LEN-1-14)*8 +: 8]; // 'e'
            8'd67: rom_byte_of = 8'h00;
            8'd68: rom_byte_of = NAME[(NAME_LEN-1-15)*8 +: 8]; // 'G'
            8'd69: rom_byte_of = 8'h00;
            8'd70: rom_byte_of = NAME[(NAME_LEN-1-16)*8 +: 8]; // 'U'
            8'd71: rom_byte_of = 8'h00;
            8'd72: rom_byte_of = NAME[(NAME_LEN-1-17)*8 +: 8]; // 'I'
            8'd73: rom_byte_of = 8'h00;
            8'd74: rom_byte_of = NAME[(NAME_LEN-1-18)*8 +: 8]; // 'D'
            8'd75: rom_byte_of = 8'h00;
            8'd76: rom_byte_of = NAME[(NAME_LEN-1-19)*8 +: 8]; // 's'
            8'd77: rom_byte_of = 8'h00;
            // (pad bytes 78..79 stay 0 -> default)
            8'd80: rom_byte_of = 8'h50;                // wPropertyDataLength DWORD = 80
            8'd81: rom_byte_of = 8'h00;
            8'd82: rom_byte_of = 8'h00;
            8'd83: rom_byte_of = 8'h00;
            // wPropertyData = GUID string UTF-16LE
            8'd84: rom_byte_of = GUIDs[(GUIDs_LEN-1-0)*8 +: 8]; // '{'
            8'd85: rom_byte_of = 8'h00;
            8'd86: rom_byte_of = GUIDs[(GUIDs_LEN-1-1)*8 +: 8]; // '7'
            8'd87: rom_byte_of = 8'h00;
            8'd88: rom_byte_of = GUIDs[(GUIDs_LEN-1-2)*8 +: 8]; // 'E'
            8'd89: rom_byte_of = 8'h00;
            8'd90: rom_byte_of = GUIDs[(GUIDs_LEN-1-3)*8 +: 8]; // '5'
            8'd91: rom_byte_of = 8'h00;
            8'd92: rom_byte_of = GUIDs[(GUIDs_LEN-1-4)*8 +: 8]; // 'F'
            8'd93: rom_byte_of = 8'h00;
            8'd94: rom_byte_of = GUIDs[(GUIDs_LEN-1-5)*8 +: 8]; // '1'
            8'd95: rom_byte_of = 8'h00;
            8'd96: rom_byte_of = GUIDs[(GUIDs_LEN-1-6)*8 +: 8]; // 'A'
            8'd97: rom_byte_of = 8'h00;
            8'd98: rom_byte_of = GUIDs[(GUIDs_LEN-1-7)*8 +: 8]; // '2'
            8'd99: rom_byte_of = 8'h00;
            8'd100: rom_byte_of = GUIDs[(GUIDs_LEN-1-8)*8 +: 8]; // '0'
            8'd101: rom_byte_of = 8'h00;
            8'd102: rom_byte_of = GUIDs[(GUIDs_LEN-1-9)*8 +: 8]; // '-'
            8'd103: rom_byte_of = 8'h00;
            8'd104: rom_byte_of = GUIDs[(GUIDs_LEN-1-10)*8 +: 8]; // '3'
            8'd105: rom_byte_of = 8'h00;
            8'd106: rom_byte_of = GUIDs[(GUIDs_LEN-1-11)*8 +: 8]; // 'B'
            8'd107: rom_byte_of = 8'h00;
            8'd108: rom_byte_of = GUIDs[(GUIDs_LEN-1-12)*8 +: 8]; // '4'
            8'd109: rom_byte_of = 8'h00;
            8'd110: rom_byte_of = GUIDs[(GUIDs_LEN-1-13)*8 +: 8]; // 'C'
            8'd111: rom_byte_of = 8'h00;
            8'd112: rom_byte_of = GUIDs[(GUIDs_LEN-1-14)*8 +: 8]; // '-'
            8'd113: rom_byte_of = 8'h00;
            8'd114: rom_byte_of = GUIDs[(GUIDs_LEN-1-15)*8 +: 8]; // '4'
            8'd115: rom_byte_of = 8'h00;
            8'd116: rom_byte_of = GUIDs[(GUIDs_LEN-1-16)*8 +: 8]; // 'D'
            8'd117: rom_byte_of = 8'h00;
            8'd118: rom_byte_of = GUIDs[(GUIDs_LEN-1-17)*8 +: 8]; // '8'
            8'd119: rom_byte_of = 8'h00;
            8'd120: rom_byte_of = GUIDs[(GUIDs_LEN-1-18)*8 +: 8]; // 'E'
            8'd121: rom_byte_of = 8'h00;
            8'd122: rom_byte_of = GUIDs[(GUIDs_LEN-1-19)*8 +: 8]; // '-'
            8'd123: rom_byte_of = 8'h00;
            8'd124: rom_byte_of = GUIDs[(GUIDs_LEN-1-20)*8 +: 8]; // '9'
            8'd125: rom_byte_of = 8'h00;
            8'd126: rom_byte_of = GUIDs[(GUIDs_LEN-1-21)*8 +: 8]; // 'A'
            8'd127: rom_byte_of = 8'h00;
            8'd128: rom_byte_of = GUIDs[(GUIDs_LEN-1-22)*8 +: 8]; // '1'
            8'd129: rom_byte_of = 8'h00;
            8'd130: rom_byte_of = GUIDs[(GUIDs_LEN-1-23)*8 +: 8]; // '1'
            8'd131: rom_byte_of = 8'h00;
            8'd132: rom_byte_of = GUIDs[(GUIDs_LEN-1-24)*8 +: 8]; // '-'
            8'd133: rom_byte_of = 8'h00;
            8'd134: rom_byte_of = GUIDs[(GUIDs_LEN-1-25)*8 +: 8]; // '5'
            8'd135: rom_byte_of = 8'h00;
            8'd136: rom_byte_of = GUIDs[(GUIDs_LEN-1-26)*8 +: 8]; // 'C'
            8'd137: rom_byte_of = 8'h00;
            8'd138: rom_byte_of = GUIDs[(GUIDs_LEN-1-27)*8 +: 8]; // '6'
            8'd139: rom_byte_of = 8'h00;
            8'd140: rom_byte_of = GUIDs[(GUIDs_LEN-1-28)*8 +: 8]; // 'B'
            8'd141: rom_byte_of = 8'h00;
            8'd142: rom_byte_of = GUIDs[(GUIDs_LEN-1-29)*8 +: 8]; // '2'
            8'd143: rom_byte_of = 8'h00;
            8'd144: rom_byte_of = GUIDs[(GUIDs_LEN-1-30)*8 +: 8]; // 'F'
            8'd145: rom_byte_of = 8'h00;
            8'd146: rom_byte_of = GUIDs[(GUIDs_LEN-1-31)*8 +: 8]; // '0'
            8'd147: rom_byte_of = 8'h00;
            8'd148: rom_byte_of = GUIDs[(GUIDs_LEN-1-32)*8 +: 8]; // 'D'
            8'd149: rom_byte_of = 8'h00;
            8'd150: rom_byte_of = GUIDs[(GUIDs_LEN-1-33)*8 +: 8]; // '8'
            8'd151: rom_byte_of = 8'h00;
            8'd152: rom_byte_of = GUIDs[(GUIDs_LEN-1-34)*8 +: 8]; // 'E'
            8'd153: rom_byte_of = 8'h00;
            8'd154: rom_byte_of = GUIDs[(GUIDs_LEN-1-35)*8 +: 8]; // '7'
            8'd155: rom_byte_of = 8'h00;
            8'd156: rom_byte_of = GUIDs[(GUIDs_LEN-1-36)*8 +: 8]; // '1'
            8'd157: rom_byte_of = 8'h00;
            8'd158: rom_byte_of = GUIDs[(GUIDs_LEN-1-37)*8 +: 8]; // '}'
            8'd159: rom_byte_of = 8'h00;
            // (pad bytes 160..163 stay 0 -> default)
            default: rom_byte_of = 8'h00;
            endcase
        end
    endfunction

    always @(*) begin
        rdat = rom_byte_of(addr[7:0]);
    end

endmodule
