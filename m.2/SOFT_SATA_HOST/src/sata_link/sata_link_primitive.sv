module sata_link_primitive #(
    parameter integer HBA_RX_VALIDATE_EN = 0
) (
    input  wire [31:0] dword,
    input  wire [3:0]  charisk,
    input  wire [3:0]  disperr,
    input  wire [3:0]  notintable,
    output reg  [4:0]  prim,
    output wire        prim_valid,
    output wire        error,
    input  wire [4:0]  enc_sel,
    output reg  [31:0] enc_dword,
    output reg  [3:0]  enc_charisk,
    output reg         enc_valid
);

    localparam [4:0] P_NONE      = 5'd0,
                     P_ALIGN     = 5'd1,
                     P_CONT      = 5'd2,
                     P_SYNC      = 5'd3,
                     P_R_RDY     = 5'd4,
                     P_R_IP      = 5'd5,
                     P_R_OK      = 5'd6,
                     P_R_ERR     = 5'd7,
                     P_X_RDY     = 5'd8,
                     P_SOF       = 5'd9,
                     P_EOF       = 5'd10,
                     P_WTRM      = 5'd11,
                     P_HOLD      = 5'd12,
                     P_HOLDA     = 5'd13,
                     P_DMAT      = 5'd14,
                     P_PMREQ_PP  = 5'd15,
                     P_PMREQ_SP  = 5'd16,
                     P_PMACK     = 5'd17,
                     P_PMNAK     = 5'd18;

    localparam [31:0] D_ALIGN     = 32'h7B4A4ABC,
                      D_CONT      = 32'h9999AA7C,
                      D_SYNC      = 32'hB5B5957C,
                      D_R_RDY     = 32'h4A4A957C,
                      D_R_IP      = 32'h5555B57C,
                      D_R_OK      = 32'h3535B57C,
                      D_R_ERR     = 32'h5656B57C,
                      D_X_RDY     = 32'h5757B57C,
                      D_SOF       = 32'h3737B57C,
                      D_EOF       = 32'hD5D5B57C,
                      D_WTRM      = 32'h5858B57C,
                      D_HOLD      = 32'hD5D5AA7C,
                      D_HOLDA     = 32'h9595AA7C,
                      D_DMAT      = 32'h3636B57C,
                      D_PMREQ_PP  = 32'h1717B57C,
                      D_PMREQ_SP  = 32'h7575957C,
                      D_PMACK     = 32'h9595957C,
                      D_PMNAK     = 32'hF5F5957C;

    // Mode1 (HBA_RX_VALIDATE_EN=1): ignore K28.3 character disparity in
    // fabric decode/detection so SYNCP/CONT and good-CRC frames are not
    // suppressed.  Illegal characters (notintable) and non-K28.3 disparity
    // remain errors.  Mode0 keeps the legacy raw behavior unchanged.
    wire [3:0] k283_lane = {
        (charisk[3] && (dword[31:24] == 8'h7C)),
        (charisk[2] && (dword[23:16] == 8'h7C)),
        (charisk[1] && (dword[15:8]  == 8'h7C)),
        (charisk[0] && (dword[7:0]   == 8'h7C))
    };
    wire [3:0] disp_masked = (HBA_RX_VALIDATE_EN != 0)
                           ? (disperr & ~k283_lane) : disperr;
    wire [3:0] errs  = disp_masked | notintable;
    wire       clean = ~(|errs);

    always @* begin
        prim = P_NONE;
        if (clean) begin
            case ({charisk, dword})
                {4'b0001, D_ALIGN}:    prim = P_ALIGN;
                {4'b0001, D_CONT}:     prim = P_CONT;
                {4'b0001, D_SYNC}:     prim = P_SYNC;
                {4'b0001, D_R_RDY}:    prim = P_R_RDY;
                {4'b0001, D_R_IP}:     prim = P_R_IP;
                {4'b0001, D_R_OK}:     prim = P_R_OK;
                {4'b0001, D_R_ERR}:    prim = P_R_ERR;
                {4'b0001, D_X_RDY}:    prim = P_X_RDY;
                {4'b0001, D_SOF}:      prim = P_SOF;
                {4'b0001, D_EOF}:      prim = P_EOF;
                {4'b0001, D_WTRM}:     prim = P_WTRM;
                {4'b0001, D_HOLD}:     prim = P_HOLD;
                {4'b0001, D_HOLDA}:    prim = P_HOLDA;
                {4'b0001, D_DMAT}:     prim = P_DMAT;
                {4'b0001, D_PMREQ_PP}: prim = P_PMREQ_PP;
                {4'b0001, D_PMREQ_SP}: prim = P_PMREQ_SP;
                {4'b0001, D_PMACK}:    prim = P_PMACK;
                {4'b0001, D_PMNAK}:    prim = P_PMNAK;
                default:               prim = P_NONE;
            endcase
        end
    end

    always @* begin
        enc_dword   = 32'h00000000;
        enc_charisk = 4'b0000;
        enc_valid   = 1'b1;
        case (enc_sel)
            P_ALIGN:     begin enc_dword = D_ALIGN;    enc_charisk = 4'b0001; end
            P_CONT:      begin enc_dword = D_CONT;     enc_charisk = 4'b0001; end
            P_SYNC:      begin enc_dword = D_SYNC;     enc_charisk = 4'b0001; end
            P_R_RDY:     begin enc_dword = D_R_RDY;    enc_charisk = 4'b0001; end
            P_R_IP:      begin enc_dword = D_R_IP;     enc_charisk = 4'b0001; end
            P_R_OK:      begin enc_dword = D_R_OK;     enc_charisk = 4'b0001; end
            P_R_ERR:     begin enc_dword = D_R_ERR;    enc_charisk = 4'b0001; end
            P_X_RDY:     begin enc_dword = D_X_RDY;    enc_charisk = 4'b0001; end
            P_SOF:       begin enc_dword = D_SOF;      enc_charisk = 4'b0001; end
            P_EOF:       begin enc_dword = D_EOF;      enc_charisk = 4'b0001; end
            P_WTRM:      begin enc_dword = D_WTRM;     enc_charisk = 4'b0001; end
            P_HOLD:      begin enc_dword = D_HOLD;     enc_charisk = 4'b0001; end
            P_HOLDA:     begin enc_dword = D_HOLDA;    enc_charisk = 4'b0001; end
            P_DMAT:      begin enc_dword = D_DMAT;     enc_charisk = 4'b0001; end
            P_PMREQ_PP:  begin enc_dword = D_PMREQ_PP; enc_charisk = 4'b0001; end
            P_PMREQ_SP:  begin enc_dword = D_PMREQ_SP; enc_charisk = 4'b0001; end
            P_PMACK:     begin enc_dword = D_PMACK;    enc_charisk = 4'b0001; end
            P_PMNAK:     begin enc_dword = D_PMNAK;    enc_charisk = 4'b0001; end
            default:     begin enc_valid = 1'b0; end
        endcase
    end

    assign prim_valid = (prim != P_NONE);
    assign error      = (|errs);

endmodule
