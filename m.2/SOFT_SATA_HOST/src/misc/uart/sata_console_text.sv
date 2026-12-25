// Console text and microcode ROM (generated).
// Text blob and console microcode for the debug console.

module sata_console_text (
    input  wire [9:0] text_addr,
    output reg  [7:0] text_byte
);

    always @(*) begin
        case (text_addr)
            10'd0: text_byte = 8'h0d; // '.'
            10'd1: text_byte = 8'h0a; // '.'
            10'd2: text_byte = 8'h73; // 's'
            10'd3: text_byte = 8'h61; // 'a'
            10'd4: text_byte = 8'h74; // 't'
            10'd5: text_byte = 8'h61; // 'a'
            10'd6: text_byte = 8'h20; // ' '
            10'd7: text_byte = 8'h64; // 'd'
            10'd8: text_byte = 8'h62; // 'b'
            10'd9: text_byte = 8'h67; // 'g'
            10'd10: text_byte = 8'h0d; // '.'
            10'd11: text_byte = 8'h0a; // '.'
            10'd12: text_byte = 8'h3f; // '?'
            10'd13: text_byte = 8'h20; // ' '
            10'd14: text_byte = 8'h68; // 'h'
            10'd15: text_byte = 8'h65; // 'e'
            10'd16: text_byte = 8'h6c; // 'l'
            10'd17: text_byte = 8'h70; // 'p'
            10'd18: text_byte = 8'h0d; // '.'
            10'd19: text_byte = 8'h0a; // '.'
            10'd20: text_byte = 8'h0d; // '.'
            10'd21: text_byte = 8'h0a; // '.'
            10'd22: text_byte = 8'h63; // 'c'
            10'd23: text_byte = 8'h6d; // 'm'
            10'd24: text_byte = 8'h64; // 'd'
            10'd25: text_byte = 8'h3a; // ':'
            10'd26: text_byte = 8'h0d; // '.'
            10'd27: text_byte = 8'h0a; // '.'
            10'd28: text_byte = 8'h20; // ' '
            10'd29: text_byte = 8'h73; // 's'
            10'd30: text_byte = 8'h20; // ' '
            10'd31: text_byte = 8'h20; // ' '
            10'd32: text_byte = 8'h73; // 's'
            10'd33: text_byte = 8'h74; // 't'
            10'd34: text_byte = 8'h61; // 'a'
            10'd35: text_byte = 8'h74; // 't'
            10'd36: text_byte = 8'h0d; // '.'
            10'd37: text_byte = 8'h0a; // '.'
            10'd38: text_byte = 8'h20; // ' '
            10'd39: text_byte = 8'h64; // 'd'
            10'd40: text_byte = 8'h20; // ' '
            10'd41: text_byte = 8'h20; // ' '
            10'd42: text_byte = 8'h64; // 'd'
            10'd43: text_byte = 8'h75; // 'u'
            10'd44: text_byte = 8'h6d; // 'm'
            10'd45: text_byte = 8'h70; // 'p'
            10'd46: text_byte = 8'h0d; // '.'
            10'd47: text_byte = 8'h0a; // '.'
            10'd48: text_byte = 8'h20; // ' '
            10'd49: text_byte = 8'h70; // 'p'
            10'd50: text_byte = 8'h2f; // '/'
            10'd51: text_byte = 8'h71; // 'q'
            10'd52: text_byte = 8'h2f; // '/'
            10'd53: text_byte = 8'h69; // 'i'
            10'd54: text_byte = 8'h20; // ' '
            10'd55: text_byte = 8'h69; // 'i'
            10'd56: text_byte = 8'h64; // 'd'
            10'd57: text_byte = 8'h0d; // '.'
            10'd58: text_byte = 8'h0a; // '.'
            10'd59: text_byte = 8'h20; // ' '
            10'd60: text_byte = 8'h52; // 'R'
            10'd61: text_byte = 8'h2f; // '/'
            10'd62: text_byte = 8'h41; // 'A'
            10'd63: text_byte = 8'h2f; // '/'
            10'd64: text_byte = 8'h4b; // 'K'
            10'd65: text_byte = 8'h20; // ' '
            10'd66: text_byte = 8'h72; // 'r'
            10'd67: text_byte = 8'h64; // 'd'
            10'd68: text_byte = 8'h0d; // '.'
            10'd69: text_byte = 8'h0a; // '.'
            10'd70: text_byte = 8'h20; // ' '
            10'd71: text_byte = 8'h51; // 'Q'
            10'd72: text_byte = 8'h20; // ' '
            10'd73: text_byte = 8'h72; // 'r'
            10'd74: text_byte = 8'h65; // 'e'
            10'd75: text_byte = 8'h61; // 'a'
            10'd76: text_byte = 8'h64; // 'd'
            10'd77: text_byte = 8'h34; // '4'
            10'd78: text_byte = 8'h0d; // '.'
            10'd79: text_byte = 8'h0a; // '.'
            10'd80: text_byte = 8'h20; // ' '
            10'd81: text_byte = 8'h72; // 'r'
            10'd82: text_byte = 8'h2f; // '/'
            10'd83: text_byte = 8'h74; // 't'
            10'd84: text_byte = 8'h2f; // '/'
            10'd85: text_byte = 8'h78; // 'x'
            10'd86: text_byte = 8'h2f; // '/'
            10'd87: text_byte = 8'h68; // 'h'
            10'd88: text_byte = 8'h2f; // '/'
            10'd89: text_byte = 8'h48; // 'H'
            10'd90: text_byte = 8'h0d; // '.'
            10'd91: text_byte = 8'h0a; // '.'
            10'd92: text_byte = 8'h20; // ' '
            10'd93: text_byte = 8'h79; // 'y'
            10'd94: text_byte = 8'h2f; // '/'
            10'd95: text_byte = 8'h59; // 'Y'
            10'd96: text_byte = 8'h2f; // '/'
            10'd97: text_byte = 8'h75; // 'u'
            10'd98: text_byte = 8'h2f; // '/'
            10'd99: text_byte = 8'h45; // 'E'
            10'd100: text_byte = 8'h20; // ' '
            10'd101: text_byte = 8'h54; // 'T'
            10'd102: text_byte = 8'h32; // '2'
            10'd103: text_byte = 8'h61; // 'a'
            10'd104: text_byte = 8'h2b; // '+'
            10'd105: text_byte = 8'h0d; // '.'
            10'd106: text_byte = 8'h0a; // '.'
            10'd107: text_byte = 8'h20; // ' '
            10'd108: text_byte = 8'h6e; // 'n'
            10'd109: text_byte = 8'h20; // ' '
            10'd110: text_byte = 8'h20; // ' '
            10'd111: text_byte = 8'h72; // 'r'
            10'd112: text_byte = 8'h78; // 'x'
            10'd113: text_byte = 8'h70; // 'p'
            10'd114: text_byte = 8'h72; // 'r'
            10'd115: text_byte = 8'h69; // 'i'
            10'd116: text_byte = 8'h6d; // 'm'
            10'd117: text_byte = 8'h0d; // '.'
            10'd118: text_byte = 8'h0a; // '.'
            10'd119: text_byte = 8'h20; // ' '
            10'd120: text_byte = 8'h67; // 'g'
            10'd121: text_byte = 8'h20; // ' '
            10'd122: text_byte = 8'h20; // ' '
            10'd123: text_byte = 8'h63; // 'c'
            10'd124: text_byte = 8'h61; // 'a'
            10'd125: text_byte = 8'h70; // 'p'
            10'd126: text_byte = 8'h0d; // '.'
            10'd127: text_byte = 8'h0a; // '.'
            10'd128: text_byte = 8'h20; // ' '
            10'd129: text_byte = 8'h6f; // 'o'
            10'd130: text_byte = 8'h20; // ' '
            10'd131: text_byte = 8'h20; // ' '
            10'd132: text_byte = 8'h63; // 'c'
            10'd133: text_byte = 8'h61; // 'a'
            10'd134: text_byte = 8'h70; // 'p'
            10'd135: text_byte = 8'h64; // 'd'
            10'd136: text_byte = 8'h75; // 'u'
            10'd137: text_byte = 8'h6d; // 'm'
            10'd138: text_byte = 8'h70; // 'p'
            10'd139: text_byte = 8'h0d; // '.'
            10'd140: text_byte = 8'h0a; // '.'
            10'd141: text_byte = 8'h20; // ' '
            10'd142: text_byte = 8'h3f; // '?'
            10'd143: text_byte = 8'h20; // ' '
            10'd144: text_byte = 8'h20; // ' '
            10'd145: text_byte = 8'h68; // 'h'
            10'd146: text_byte = 8'h65; // 'e'
            10'd147: text_byte = 8'h6c; // 'l'
            10'd148: text_byte = 8'h70; // 'p'
            10'd149: text_byte = 8'h0d; // '.'
            10'd150: text_byte = 8'h0a; // '.'
            10'd151: text_byte = 8'h53; // 'S'
            10'd152: text_byte = 8'h20; // ' '
            10'd153: text_byte = 8'h73; // 's'
            10'd154: text_byte = 8'h74; // 't'
            10'd155: text_byte = 8'h3d; // '='
            10'd156: text_byte = 8'h20; // ' '
            10'd157: text_byte = 8'h72; // 'r'
            10'd158: text_byte = 8'h61; // 'a'
            10'd159: text_byte = 8'h74; // 't'
            10'd160: text_byte = 8'h65; // 'e'
            10'd161: text_byte = 8'h3d; // '='
            10'd162: text_byte = 8'h20; // ' '
            10'd163: text_byte = 8'h6c; // 'l'
            10'd164: text_byte = 8'h69; // 'i'
            10'd165: text_byte = 8'h6e; // 'n'
            10'd166: text_byte = 8'h6b; // 'k'
            10'd167: text_byte = 8'h3d; // '='
            10'd168: text_byte = 8'h20; // ' '
            10'd169: text_byte = 8'h74; // 't'
            10'd170: text_byte = 8'h3d; // '='
            10'd171: text_byte = 8'h2f; // '/'
            10'd172: text_byte = 8'h20; // ' '
            10'd173: text_byte = 8'h74; // 't'
            10'd174: text_byte = 8'h72; // 'r'
            10'd175: text_byte = 8'h79; // 'y'
            10'd176: text_byte = 8'h3d; // '='
            10'd177: text_byte = 8'h20; // ' '
            10'd178: text_byte = 8'h66; // 'f'
            10'd179: text_byte = 8'h73; // 's'
            10'd180: text_byte = 8'h6d; // 'm'
            10'd181: text_byte = 8'h3d; // '='
            10'd182: text_byte = 8'h20; // ' '
            10'd183: text_byte = 8'h63; // 'c'
            10'd184: text_byte = 8'h72; // 'r'
            10'd185: text_byte = 8'h3d; // '='
            10'd186: text_byte = 8'h20; // ' '
            10'd187: text_byte = 8'h63; // 'c'
            10'd188: text_byte = 8'h77; // 'w'
            10'd189: text_byte = 8'h3d; // '='
            10'd190: text_byte = 8'h20; // ' '
            10'd191: text_byte = 8'h73; // 's'
            10'd192: text_byte = 8'h77; // 'w'
            10'd193: text_byte = 8'h3d; // '='
            10'd194: text_byte = 8'h20; // ' '
            10'd195: text_byte = 8'h65; // 'e'
            10'd196: text_byte = 8'h72; // 'r'
            10'd197: text_byte = 8'h3d; // '='
            10'd198: text_byte = 8'h20; // ' '
            10'd199: text_byte = 8'h72; // 'r'
            10'd200: text_byte = 8'h78; // 'x'
            10'd201: text_byte = 8'h62; // 'b'
            10'd202: text_byte = 8'h3d; // '='
            10'd203: text_byte = 8'h20; // ' '
            10'd204: text_byte = 8'h75; // 'u'
            10'd205: text_byte = 8'h70; // 'p'
            10'd206: text_byte = 8'h3d; // '='
            10'd207: text_byte = 8'h20; // ' '
            10'd208: text_byte = 8'h63; // 'c'
            10'd209: text_byte = 8'h66; // 'f'
            10'd210: text_byte = 8'h67; // 'g'
            10'd211: text_byte = 8'h3d; // '='
            10'd212: text_byte = 8'h20; // ' '
            10'd213: text_byte = 8'h78; // 'x'
            10'd214: text_byte = 8'h79; // 'y'
            10'd215: text_byte = 8'h3d; // '='
            10'd216: text_byte = 8'h20; // ' '
            10'd217: text_byte = 8'h63; // 'c'
            10'd218: text_byte = 8'h68; // 'h'
            10'd219: text_byte = 8'h3d; // '='
            10'd220: text_byte = 8'h20; // ' '
            10'd221: text_byte = 8'h64; // 'd'
            10'd222: text_byte = 8'h72; // 'r'
            10'd223: text_byte = 8'h76; // 'v'
            10'd224: text_byte = 8'h3d; // '='
            10'd225: text_byte = 8'h20; // ' '
            10'd226: text_byte = 8'h65; // 'e'
            10'd227: text_byte = 8'h3d; // '='
            10'd228: text_byte = 8'h20; // ' '
            10'd229: text_byte = 8'h72; // 'r'
            10'd230: text_byte = 8'h64; // 'd'
            10'd231: text_byte = 8'h79; // 'y'
            10'd232: text_byte = 8'h3d; // '='
            10'd233: text_byte = 8'h20; // ' '
            10'd234: text_byte = 8'h64; // 'd'
            10'd235: text_byte = 8'h72; // 'r'
            10'd236: text_byte = 8'h70; // 'p'
            10'd237: text_byte = 8'h3d; // '='
            10'd238: text_byte = 8'h20; // ' '
            10'd239: text_byte = 8'h73; // 's'
            10'd240: text_byte = 8'h65; // 'e'
            10'd241: text_byte = 8'h6c; // 'l'
            10'd242: text_byte = 8'h3d; // '='
            10'd243: text_byte = 8'h0d; // '.'
            10'd244: text_byte = 8'h0a; // '.'
            10'd245: text_byte = 8'h44; // 'D'
            10'd246: text_byte = 8'h20; // ' '
            10'd247: text_byte = 8'h65; // 'e'
            10'd248: text_byte = 8'h69; // 'i'
            10'd249: text_byte = 8'h64; // 'd'
            10'd250: text_byte = 8'h6c; // 'l'
            10'd251: text_byte = 8'h65; // 'e'
            10'd252: text_byte = 8'h3d; // '='
            10'd253: text_byte = 8'h20; // ' '
            10'd254: text_byte = 8'h6e; // 'n'
            10'd255: text_byte = 8'h6f; // 'o'
            10'd256: text_byte = 8'h72; // 'r'
            10'd257: text_byte = 8'h6d; // 'm'
            10'd258: text_byte = 8'h61; // 'a'
            10'd259: text_byte = 8'h6c; // 'l'
            10'd260: text_byte = 8'h3d; // '='
            10'd261: text_byte = 8'h20; // ' '
            10'd262: text_byte = 8'h70; // 'p'
            10'd263: text_byte = 8'h6c; // 'l'
            10'd264: text_byte = 8'h6c; // 'l'
            10'd265: text_byte = 8'h3d; // '='
            10'd266: text_byte = 8'h20; // ' '
            10'd267: text_byte = 8'h6f; // 'o'
            10'd268: text_byte = 8'h6f; // 'o'
            10'd269: text_byte = 8'h62; // 'b'
            10'd270: text_byte = 8'h3d; // '='
            10'd271: text_byte = 8'h20; // ' '
            10'd272: text_byte = 8'h61; // 'a'
            10'd273: text_byte = 8'h6c; // 'l'
            10'd274: text_byte = 8'h69; // 'i'
            10'd275: text_byte = 8'h67; // 'g'
            10'd276: text_byte = 8'h6e; // 'n'
            10'd277: text_byte = 8'h3d; // '='
            10'd278: text_byte = 8'h20; // ' '
            10'd279: text_byte = 8'h63; // 'c'
            10'd280: text_byte = 8'h64; // 'd'
            10'd281: text_byte = 8'h72; // 'r'
            10'd282: text_byte = 8'h3d; // '='
            10'd283: text_byte = 8'h20; // ' '
            10'd284: text_byte = 8'h73; // 's'
            10'd285: text_byte = 8'h64; // 'd'
            10'd286: text_byte = 8'h3d; // '='
            10'd287: text_byte = 8'h20; // ' '
            10'd288: text_byte = 8'h6b; // 'k'
            10'd289: text_byte = 8'h3d; // '='
            10'd290: text_byte = 8'h20; // ' '
            10'd291: text_byte = 8'h72; // 'r'
            10'd292: text_byte = 8'h78; // 'x'
            10'd293: text_byte = 8'h6b; // 'k'
            10'd294: text_byte = 8'h3d; // '='
            10'd295: text_byte = 8'h20; // ' '
            10'd296: text_byte = 8'h72; // 'r'
            10'd297: text_byte = 8'h78; // 'x'
            10'd298: text_byte = 8'h64; // 'd'
            10'd299: text_byte = 8'h3d; // '='
            10'd300: text_byte = 8'h20; // ' '
            10'd301: text_byte = 8'h72; // 'r'
            10'd302: text_byte = 8'h78; // 'x'
            10'd303: text_byte = 8'h61; // 'a'
            10'd304: text_byte = 8'h3d; // '='
            10'd305: text_byte = 8'h20; // ' '
            10'd306: text_byte = 8'h72; // 'r'
            10'd307: text_byte = 8'h78; // 'x'
            10'd308: text_byte = 8'h65; // 'e'
            10'd309: text_byte = 8'h3d; // '='
            10'd310: text_byte = 8'h20; // ' '
            10'd311: text_byte = 8'h73; // 's'
            10'd312: text_byte = 8'h6c; // 'l'
            10'd313: text_byte = 8'h3d; // '='
            10'd314: text_byte = 8'h20; // ' '
            10'd315: text_byte = 8'h73; // 's'
            10'd316: text_byte = 8'h64; // 'd'
            10'd317: text_byte = 8'h6c; // 'l'
            10'd318: text_byte = 8'h3d; // '='
            10'd319: text_byte = 8'h20; // ' '
            10'd320: text_byte = 8'h73; // 's'
            10'd321: text_byte = 8'h64; // 'd'
            10'd322: text_byte = 8'h72; // 'r'
            10'd323: text_byte = 8'h3d; // '='
            10'd324: text_byte = 8'h20; // ' '
            10'd325: text_byte = 8'h73; // 's'
            10'd326: text_byte = 8'h64; // 'd'
            10'd327: text_byte = 8'h66; // 'f'
            10'd328: text_byte = 8'h3d; // '='
            10'd329: text_byte = 8'h20; // ' '
            10'd330: text_byte = 8'h6f; // 'o'
            10'd331: text_byte = 8'h67; // 'g'
            10'd332: text_byte = 8'h3d; // '='
            10'd333: text_byte = 8'h20; // ' '
            10'd334: text_byte = 8'h6f; // 'o'
            10'd335: text_byte = 8'h62; // 'b'
            10'd336: text_byte = 8'h3d; // '='
            10'd337: text_byte = 8'h20; // ' '
            10'd338: text_byte = 8'h6f; // 'o'
            10'd339: text_byte = 8'h63; // 'c'
            10'd340: text_byte = 8'h3d; // '='
            10'd341: text_byte = 8'h20; // ' '
            10'd342: text_byte = 8'h6f; // 'o'
            10'd343: text_byte = 8'h68; // 'h'
            10'd344: text_byte = 8'h3d; // '='
            10'd345: text_byte = 8'h20; // ' '
            10'd346: text_byte = 8'h6f; // 'o'
            10'd347: text_byte = 8'h6c; // 'l'
            10'd348: text_byte = 8'h3d; // '='
            10'd349: text_byte = 8'h20; // ' '
            10'd350: text_byte = 8'h74; // 't'
            10'd351: text_byte = 8'h78; // 'x'
            10'd352: text_byte = 8'h3d; // '='
            10'd353: text_byte = 8'h20; // ' '
            10'd354: text_byte = 8'h78; // 'x'
            10'd355: text_byte = 8'h6f; // 'o'
            10'd356: text_byte = 8'h3d; // '='
            10'd357: text_byte = 8'h20; // ' '
            10'd358: text_byte = 8'h74; // 't'
            10'd359: text_byte = 8'h77; // 'w'
            10'd360: text_byte = 8'h3d; // '='
            10'd361: text_byte = 8'h20; // ' '
            10'd362: text_byte = 8'h74; // 't'
            10'd363: text_byte = 8'h78; // 'x'
            10'd364: text_byte = 8'h6d; // 'm'
            10'd365: text_byte = 8'h3d; // '='
            10'd366: text_byte = 8'h20; // ' '
            10'd367: text_byte = 8'h61; // 'a'
            10'd368: text_byte = 8'h75; // 'u'
            10'd369: text_byte = 8'h74; // 't'
            10'd370: text_byte = 8'h6f; // 'o'
            10'd371: text_byte = 8'h3d; // '='
            10'd372: text_byte = 8'h20; // ' '
            10'd373: text_byte = 8'h61; // 'a'
            10'd374: text_byte = 8'h75; // 'u'
            10'd375: text_byte = 8'h74; // 't'
            10'd376: text_byte = 8'h6f; // 'o'
            10'd377: text_byte = 8'h32; // '2'
            10'd378: text_byte = 8'h3d; // '='
            10'd379: text_byte = 8'h20; // ' '
            10'd380: text_byte = 8'h61; // 'a'
            10'd381: text_byte = 8'h75; // 'u'
            10'd382: text_byte = 8'h74; // 't'
            10'd383: text_byte = 8'h6f; // 'o'
            10'd384: text_byte = 8'h33; // '3'
            10'd385: text_byte = 8'h3d; // '='
            10'd386: text_byte = 8'h0d; // '.'
            10'd387: text_byte = 8'h0a; // '.'
            10'd388: text_byte = 8'h45; // 'E'
            10'd389: text_byte = 8'h56; // 'V'
            10'd390: text_byte = 8'h54; // 'T'
            10'd391: text_byte = 8'h20; // ' '
            10'd392: text_byte = 8'h63; // 'c'
            10'd393: text_byte = 8'h72; // 'r'
            10'd394: text_byte = 8'h0d; // '.'
            10'd395: text_byte = 8'h0a; // '.'
            10'd396: text_byte = 8'h45; // 'E'
            10'd397: text_byte = 8'h56; // 'V'
            10'd398: text_byte = 8'h54; // 'T'
            10'd399: text_byte = 8'h20; // ' '
            10'd400: text_byte = 8'h63; // 'c'
            10'd401: text_byte = 8'h77; // 'w'
            10'd402: text_byte = 8'h0d; // '.'
            10'd403: text_byte = 8'h0a; // '.'
            10'd404: text_byte = 8'h45; // 'E'
            10'd405: text_byte = 8'h56; // 'V'
            10'd406: text_byte = 8'h54; // 'T'
            10'd407: text_byte = 8'h20; // ' '
            10'd408: text_byte = 8'h73; // 's'
            10'd409: text_byte = 8'h77; // 'w'
            10'd410: text_byte = 8'h0d; // '.'
            10'd411: text_byte = 8'h0a; // '.'
            10'd412: text_byte = 8'h45; // 'E'
            10'd413: text_byte = 8'h56; // 'V'
            10'd414: text_byte = 8'h54; // 'T'
            10'd415: text_byte = 8'h20; // ' '
            10'd416: text_byte = 8'h64; // 'd'
            10'd417: text_byte = 8'h6f; // 'o'
            10'd418: text_byte = 8'h6e; // 'n'
            10'd419: text_byte = 8'h65; // 'e'
            10'd420: text_byte = 8'h0d; // '.'
            10'd421: text_byte = 8'h0a; // '.'
            10'd422: text_byte = 8'h45; // 'E'
            10'd423: text_byte = 8'h56; // 'V'
            10'd424: text_byte = 8'h54; // 'T'
            10'd425: text_byte = 8'h20; // ' '
            10'd426: text_byte = 8'h65; // 'e'
            10'd427: text_byte = 8'h72; // 'r'
            10'd428: text_byte = 8'h72; // 'r'
            10'd429: text_byte = 8'h0d; // '.'
            10'd430: text_byte = 8'h0a; // '.'
            10'd431: text_byte = 8'h76; // 'v'
            10'd432: text_byte = 8'h65; // 'e'
            10'd433: text_byte = 8'h72; // 'r'
            10'd434: text_byte = 8'h62; // 'b'
            10'd435: text_byte = 8'h6f; // 'o'
            10'd436: text_byte = 8'h73; // 's'
            10'd437: text_byte = 8'h65; // 'e'
            10'd438: text_byte = 8'h3d; // '='
            10'd439: text_byte = 8'h31; // '1'
            10'd440: text_byte = 8'h0d; // '.'
            10'd441: text_byte = 8'h0a; // '.'
            10'd442: text_byte = 8'h76; // 'v'
            10'd443: text_byte = 8'h65; // 'e'
            10'd444: text_byte = 8'h72; // 'r'
            10'd445: text_byte = 8'h62; // 'b'
            10'd446: text_byte = 8'h6f; // 'o'
            10'd447: text_byte = 8'h73; // 's'
            10'd448: text_byte = 8'h65; // 'e'
            10'd449: text_byte = 8'h3d; // '='
            10'd450: text_byte = 8'h30; // '0'
            10'd451: text_byte = 8'h0d; // '.'
            10'd452: text_byte = 8'h0a; // '.'
            10'd453: text_byte = 8'h63; // 'c'
            10'd454: text_byte = 8'h6f; // 'o'
            10'd455: text_byte = 8'h75; // 'u'
            10'd456: text_byte = 8'h6e; // 'n'
            10'd457: text_byte = 8'h74; // 't'
            10'd458: text_byte = 8'h65; // 'e'
            10'd459: text_byte = 8'h72; // 'r'
            10'd460: text_byte = 8'h73; // 's'
            10'd461: text_byte = 8'h20; // ' '
            10'd462: text_byte = 8'h63; // 'c'
            10'd463: text_byte = 8'h6c; // 'l'
            10'd464: text_byte = 8'h65; // 'e'
            10'd465: text_byte = 8'h61; // 'a'
            10'd466: text_byte = 8'h72; // 'r'
            10'd467: text_byte = 8'h65; // 'e'
            10'd468: text_byte = 8'h64; // 'd'
            10'd469: text_byte = 8'h0d; // '.'
            10'd470: text_byte = 8'h0a; // '.'
            10'd471: text_byte = 8'h3f; // '?'
            10'd472: text_byte = 8'h20; // ' '
            10'd473: text_byte = 8'h75; // 'u'
            10'd474: text_byte = 8'h6e; // 'n'
            10'd475: text_byte = 8'h6b; // 'k'
            10'd476: text_byte = 8'h6e; // 'n'
            10'd477: text_byte = 8'h6f; // 'o'
            10'd478: text_byte = 8'h77; // 'w'
            10'd479: text_byte = 8'h6e; // 'n'
            10'd480: text_byte = 8'h20; // ' '
            10'd481: text_byte = 8'h63; // 'c'
            10'd482: text_byte = 8'h6f; // 'o'
            10'd483: text_byte = 8'h6d; // 'm'
            10'd484: text_byte = 8'h6d; // 'm'
            10'd485: text_byte = 8'h61; // 'a'
            10'd486: text_byte = 8'h6e; // 'n'
            10'd487: text_byte = 8'h64; // 'd'
            10'd488: text_byte = 8'h0d; // '.'
            10'd489: text_byte = 8'h0a; // '.'
            10'd490: text_byte = 8'h46; // 'F'
            10'd491: text_byte = 8'h28; // '('
            10'd492: text_byte = 8'h30; // '0'
            10'd493: text_byte = 8'h2e; // '.'
            10'd494: text_byte = 8'h31; // '1'
            10'd495: text_byte = 8'h6b; // 'k'
            10'd496: text_byte = 8'h29; // ')'
            10'd497: text_byte = 8'h20; // ' '
            10'd498: text_byte = 8'h3a; // ':'
            10'd499: text_byte = 8'h0d; // '.'
            10'd500: text_byte = 8'h0a; // '.'
            10'd501: text_byte = 8'h46; // 'F'
            10'd502: text_byte = 8'h20; // ' '
            10'd503: text_byte = 8'h73; // 's'
            10'd504: text_byte = 8'h74; // 't'
            10'd505: text_byte = 8'h3d; // '='
            10'd506: text_byte = 8'h20; // ' '
            10'd507: text_byte = 8'h64; // 'd'
            10'd508: text_byte = 8'h30; // '0'
            10'd509: text_byte = 8'h3d; // '='
            10'd510: text_byte = 8'h20; // ' '
            10'd511: text_byte = 8'h6f; // 'o'
            10'd512: text_byte = 8'h6b; // 'k'
            10'd513: text_byte = 8'h3d; // '='
            10'd514: text_byte = 8'h20; // ' '
            10'd515: text_byte = 8'h72; // 'r'
            10'd516: text_byte = 8'h64; // 'd'
            10'd517: text_byte = 8'h3d; // '='
            10'd518: text_byte = 8'h20; // ' '
            10'd519: text_byte = 8'h77; // 'w'
            10'd520: text_byte = 8'h74; // 't'
            10'd521: text_byte = 8'h3d; // '='
            10'd522: text_byte = 8'h20; // ' '
            10'd523: text_byte = 8'h78; // 'x'
            10'd524: text_byte = 8'h72; // 'r'
            10'd525: text_byte = 8'h3d; // '='
            10'd526: text_byte = 8'h20; // ' '
            10'd527: text_byte = 8'h73; // 's'
            10'd528: text_byte = 8'h66; // 'f'
            10'd529: text_byte = 8'h3d; // '='
            10'd530: text_byte = 8'h20; // ' '
            10'd531: text_byte = 8'h64; // 'd'
            10'd532: text_byte = 8'h32; // '2'
            10'd533: text_byte = 8'h3d; // '='
            10'd534: text_byte = 8'h20; // ' '
            10'd535: text_byte = 8'h65; // 'e'
            10'd536: text_byte = 8'h70; // 'p'
            10'd537: text_byte = 8'h3d; // '='
            10'd538: text_byte = 8'h0d; // '.'
            10'd539: text_byte = 8'h0a; // '.'
            10'd540: text_byte = 8'h49; // 'I'
            10'd541: text_byte = 8'h20; // ' '
            10'd542: text_byte = 8'h73; // 's'
            10'd543: text_byte = 8'h74; // 't'
            10'd544: text_byte = 8'h3d; // '='
            10'd545: text_byte = 8'h20; // ' '
            10'd546: text_byte = 8'h6d; // 'm'
            10'd547: text_byte = 8'h3d; // '='
            10'd548: text_byte = 8'h20; // ' '
            10'd549: text_byte = 8'h73; // 's'
            10'd550: text_byte = 8'h3d; // '='
            10'd551: text_byte = 8'h20; // ' '
            10'd552: text_byte = 8'h63; // 'c'
            10'd553: text_byte = 8'h3d; // '='
            10'd554: text_byte = 8'h0d; // '.'
            10'd555: text_byte = 8'h0a; // '.'
            10'd556: text_byte = 8'h0d; // '.'
            10'd557: text_byte = 8'h0a; // '.'
            10'd558: text_byte = 8'h4e; // 'N'
            10'd559: text_byte = 8'h20; // ' '
            10'd560: text_byte = 8'h72; // 'r'
            10'd561: text_byte = 8'h78; // 'x'
            10'd562: text_byte = 8'h72; // 'r'
            10'd563: text_byte = 8'h64; // 'd'
            10'd564: text_byte = 8'h79; // 'y'
            10'd565: text_byte = 8'h3d; // '='
            10'd566: text_byte = 8'h20; // ' '
            10'd567: text_byte = 8'h72; // 'r'
            10'd568: text_byte = 8'h78; // 'x'
            10'd569: text_byte = 8'h6f; // 'o'
            10'd570: text_byte = 8'h6b; // 'k'
            10'd571: text_byte = 8'h3d; // '='
            10'd572: text_byte = 8'h20; // ' '
            10'd573: text_byte = 8'h72; // 'r'
            10'd574: text_byte = 8'h78; // 'x'
            10'd575: text_byte = 8'h65; // 'e'
            10'd576: text_byte = 8'h72; // 'r'
            10'd577: text_byte = 8'h72; // 'r'
            10'd578: text_byte = 8'h3d; // '='
            10'd579: text_byte = 8'h20; // ' '
            10'd580: text_byte = 8'h6c; // 'l'
            10'd581: text_byte = 8'h73; // 's'
            10'd582: text_byte = 8'h74; // 't'
            10'd583: text_byte = 8'h3d; // '='
            10'd584: text_byte = 8'h0d; // '.'
            10'd585: text_byte = 8'h0a; // '.'
            10'd586: text_byte = 8'h0d; // '.'
            10'd587: text_byte = 8'h0a; // '.'
            10'd588: text_byte = 8'h43; // 'C'
            10'd589: text_byte = 8'h20; // ' '
            10'd590: text_byte = 8'h73; // 's'
            10'd591: text_byte = 8'h74; // 't'
            10'd592: text_byte = 8'h3d; // '='
            10'd593: text_byte = 8'h20; // ' '
            10'd594: text_byte = 8'h63; // 'c'
            10'd595: text_byte = 8'h6e; // 'n'
            10'd596: text_byte = 8'h74; // 't'
            10'd597: text_byte = 8'h3d; // '='
            10'd598: text_byte = 8'h20; // ' '
            10'd599: text_byte = 8'h73; // 's'
            10'd600: text_byte = 8'h79; // 'y'
            10'd601: text_byte = 8'h6e; // 'n'
            10'd602: text_byte = 8'h63; // 'c'
            10'd603: text_byte = 8'h3d; // '='
            10'd604: text_byte = 8'h0d; // '.'
            10'd605: text_byte = 8'h0a; // '.'
            default: text_byte = 8'h20;
        endcase
    end

endmodule


module sata_console_prog (
    input  wire [7:0] pc,
    output reg  [15:0] op,
    input  wire [4:0] line_id,
    output reg  [7:0] line_start
);

    always @(*) begin
        case (pc)
            8'd0: op = 16'h400c;
            8'd1: op = 16'h40c8;
            8'd2: op = 16'h0000;
            8'd3: op = 16'h4148;
            8'd4: op = 16'h41ca;
            8'd5: op = 16'h426a;
            8'd6: op = 16'h430b;
            8'd7: op = 16'h43bb;
            8'd8: op = 16'h446a;
            8'd9: op = 16'h450c;
            8'd10: op = 16'h45cf;
            8'd11: op = 16'h46bc;
            8'd12: op = 16'h4779;
            8'd13: op = 16'h480d;
            8'd14: op = 16'h48da;
            8'd15: op = 16'h0000;
            8'd16: op = 16'h4975;
            8'd17: op = 16'h8020;
            8'd18: op = 16'h49c6;
            8'd19: op = 16'h8120;
            8'd20: op = 16'h4a26;
            8'd21: op = 16'h9d10;
            8'd22: op = 16'h4a83;
            8'd23: op = 16'h8310;
            8'd24: op = 16'h4ab1;
            8'd25: op = 16'h8410;
            8'd26: op = 16'h4ac5;
            8'd27: op = 16'h8510;
            8'd28: op = 16'h4b15;
            8'd29: op = 16'h8610;
            8'd30: op = 16'h4b64;
            8'd31: op = 16'h8720;
            8'd32: op = 16'h4ba4;
            8'd33: op = 16'h8820;
            8'd34: op = 16'h4be4;
            8'd35: op = 16'h8920;
            8'd36: op = 16'h4c24;
            8'd37: op = 16'h8a20;
            8'd38: op = 16'h4c65;
            8'd39: op = 16'h8b40;
            8'd40: op = 16'h4cb4;
            8'd41: op = 16'h8c80;
            8'd42: op = 16'h4cf5;
            8'd43: op = 16'h9510;
            8'd44: op = 16'h4d44;
            8'd45: op = 16'h9610;
            8'd46: op = 16'h4d84;
            8'd47: op = 16'h9710;
            8'd48: op = 16'h4dc5;
            8'd49: op = 16'h9810;
            8'd50: op = 16'h4e13;
            8'd51: op = 16'h9940;
            8'd52: op = 16'h4e45;
            8'd53: op = 16'h9a20;
            8'd54: op = 16'h4e95;
            8'd55: op = 16'h9b30;
            8'd56: op = 16'h4ee5;
            8'd57: op = 16'h9c10;
            8'd58: op = 16'h4f32;
            8'd59: op = 16'h0000;
            8'd60: op = 16'h4f58;
            8'd61: op = 16'h8d80;
            8'd62: op = 16'h4fd8;
            8'd63: op = 16'h8e10;
            8'd64: op = 16'h5055;
            8'd65: op = 16'h8f10;
            8'd66: op = 16'h50a5;
            8'd67: op = 16'h9010;
            8'd68: op = 16'h50f7;
            8'd69: op = 16'h9110;
            8'd70: op = 16'h5165;
            8'd71: op = 16'h9210;
            8'd72: op = 16'h51b4;
            8'd73: op = 16'h9310;
            8'd74: op = 16'h51f3;
            8'd75: op = 16'h9410;
            8'd76: op = 16'h5225;
            8'd77: op = 16'h9e20;
            8'd78: op = 16'h5275;
            8'd79: op = 16'h9f20;
            8'd80: op = 16'h52c5;
            8'd81: op = 16'ha020;
            8'd82: op = 16'h5315;
            8'd83: op = 16'ha120;
            8'd84: op = 16'h5364;
            8'd85: op = 16'ha210;
            8'd86: op = 16'h53a5;
            8'd87: op = 16'ha310;
            8'd88: op = 16'h53f5;
            8'd89: op = 16'ha420;
            8'd90: op = 16'h5445;
            8'd91: op = 16'ha520;
            8'd92: op = 16'h5494;
            8'd93: op = 16'ha640;
            8'd94: op = 16'h54d4;
            8'd95: op = 16'ha710;
            8'd96: op = 16'h5514;
            8'd97: op = 16'ha810;
            8'd98: op = 16'h5554;
            8'd99: op = 16'ha940;
            8'd100: op = 16'h5594;
            8'd101: op = 16'haa40;
            8'd102: op = 16'h55d4;
            8'd103: op = 16'hab10;
            8'd104: op = 16'h5614;
            8'd105: op = 16'hac10;
            8'd106: op = 16'h5654;
            8'd107: op = 16'haf20;
            8'd108: op = 16'h5695;
            8'd109: op = 16'hb080;
            8'd110: op = 16'h56e6;
            8'd111: op = 16'hc880;
            8'd112: op = 16'h5747;
            8'd113: op = 16'hc980;
            8'd114: op = 16'h57b7;
            8'd115: op = 16'hca80;
            8'd116: op = 16'h5822;
            8'd117: op = 16'h0000;
            8'd118: op = 16'h5848;
            8'd119: op = 16'h0000;
            8'd120: op = 16'h58c8;
            8'd121: op = 16'h0000;
            8'd122: op = 16'h5948;
            8'd123: op = 16'h0000;
            8'd124: op = 16'h59ca;
            8'd125: op = 16'h0000;
            8'd126: op = 16'h5a69;
            8'd127: op = 16'h0000;
            8'd128: op = 16'h5afb;
            8'd129: op = 16'h0000;
            8'd130: op = 16'h5bab;
            8'd131: op = 16'h0000;
            8'd132: op = 16'h5c5f;
            8'd133: op = 16'h5d43;
            8'd134: op = 16'h0000;
            8'd135: op = 16'h5d7f;
            8'd136: op = 16'h5e64;
            8'd137: op = 16'h0000;
            8'd138: op = 16'h5ea8;
            8'd139: op = 16'had80;
            8'd140: op = 16'h5f21;
            8'd141: op = 16'hae10;
            8'd142: op = 16'h5f32;
            8'd143: op = 16'h0000;
            8'd144: op = 16'h5f55;
            8'd145: op = 16'hb180;
            8'd146: op = 16'h5fa4;
            8'd147: op = 16'hb280;
            8'd148: op = 16'h5fe4;
            8'd149: op = 16'hb920;
            8'd150: op = 16'h6024;
            8'd151: op = 16'hba20;
            8'd152: op = 16'h6064;
            8'd153: op = 16'hbb20;
            8'd154: op = 16'h60a4;
            8'd155: op = 16'hbc20;
            8'd156: op = 16'h60e4;
            8'd157: op = 16'hbd20;
            8'd158: op = 16'h6124;
            8'd159: op = 16'hbe20;
            8'd160: op = 16'h6164;
            8'd161: op = 16'hbf40;
            8'd162: op = 16'h61a2;
            8'd163: op = 16'h0000;
            8'd164: op = 16'h61c5;
            8'd165: op = 16'hb180;
            8'd166: op = 16'h6213;
            8'd167: op = 16'hb380;
            8'd168: op = 16'hb480;
            8'd169: op = 16'h6243;
            8'd170: op = 16'hb580;
            8'd171: op = 16'hb680;
            8'd172: op = 16'h6273;
            8'd173: op = 16'hb780;
            8'd174: op = 16'hb880;
            8'd175: op = 16'h62a2;
            8'd176: op = 16'h0000;
            8'd177: op = 16'h62ca;
            8'd178: op = 16'hc020;
            8'd179: op = 16'h6366;
            8'd180: op = 16'hc120;
            8'd181: op = 16'h63c7;
            8'd182: op = 16'hc220;
            8'd183: op = 16'h6435;
            8'd184: op = 16'hc310;
            8'd185: op = 16'h6482;
            8'd186: op = 16'h0000;
            8'd187: op = 16'h64a7;
            8'd188: op = 16'hc420;
            8'd189: op = 16'h6515;
            8'd190: op = 16'hc540;
            8'd191: op = 16'h6566;
            8'd192: op = 16'hc680;
            8'd193: op = 16'h65c2;
            8'd194: op = 16'h0000;
            default: op = 16'h0000;
        endcase
    end

    always @(*) begin
        case (line_id)
            5'd0: line_start = 8'd0;
            5'd1: line_start = 8'd3;
            5'd2: line_start = 8'd16;
            5'd3: line_start = 8'd60;
            5'd4: line_start = 8'd118;
            5'd5: line_start = 8'd120;
            5'd6: line_start = 8'd122;
            5'd7: line_start = 8'd124;
            5'd8: line_start = 8'd126;
            5'd9: line_start = 8'd128;
            5'd10: line_start = 8'd130;
            5'd11: line_start = 8'd132;
            5'd12: line_start = 8'd135;
            5'd13: line_start = 8'd138;
            5'd14: line_start = 8'd144;
            5'd15: line_start = 8'd164;
            5'd16: line_start = 8'd177;
            5'd17: line_start = 8'd187;
            default: line_start = 8'd0;
        endcase
    end

endmodule
