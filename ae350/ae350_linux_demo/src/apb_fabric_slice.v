// APB fabric register slice.
// One registered stage on the AE350 Extended APB slave outputs and a
// registered PREADY gate. The gated PREADY prevents the downstream bridge's
// idle setup-phase PREADY from completing the master access before the
// delayed descriptor reaches the fabric.

`default_nettype wire

module apb_fabric_slice (
    input  wire        pclk,
    input  wire        presetn,

    input  wire [31:0] m_paddr,
    input  wire        m_psel,
    input  wire        m_penable,
    input  wire        m_pwrite,
    input  wire [31:0] m_pwdata,
    input  wire [3:0]  m_pstrb,
    input  wire [2:0]  m_pprot,
    output wire [31:0] m_prdata,
    output wire        m_pready,
    output wire        m_pslverr,

    output wire [31:0] s_paddr,
    output wire        s_psel,
    output wire        s_penable,
    output wire        s_pwrite,
    output wire [31:0] s_pwdata,
    output wire [3:0]  s_pstrb,
    output wire [2:0]  s_pprot,
    input  wire [31:0] s_prdata,
    input  wire        s_pready,
    input  wire        s_pslverr
);

    reg [31:0] paddr_q;
    reg        psel_q;
    reg        penable_q;
    reg        pwrite_q;
    reg [31:0] pwdata_q;
    reg [3:0]  pstrb_q;
    reg [2:0]  pprot_q;
    reg        s_done_q;

    always @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            paddr_q   <= 32'h0000_0000;
            psel_q    <= 1'b0;
            penable_q <= 1'b0;
            pwrite_q  <= 1'b0;
            pwdata_q  <= 32'h0000_0000;
            pstrb_q   <= 4'b0000;
            pprot_q   <= 3'b000;
            s_done_q  <= 1'b0;
        end else begin
            paddr_q   <= m_paddr;
            psel_q    <= m_psel;
            penable_q <= m_penable;
            pwrite_q  <= m_pwrite;
            pwdata_q  <= m_pwdata;
            pstrb_q   <= m_pstrb;
            pprot_q   <= m_pprot;
            if (!m_psel || !m_penable)
                s_done_q <= 1'b0;
            else if (s_psel && s_penable && s_pready)
                s_done_q <= 1'b1;
        end
    end

    assign s_paddr   = paddr_q;
    assign s_psel    = psel_q & m_psel & ~s_done_q;
    assign s_penable = penable_q & m_penable & ~s_done_q;
    assign s_pwrite  = pwrite_q;
    assign s_pwdata  = pwdata_q;
    assign s_pstrb   = pstrb_q;
    assign s_pprot   = pprot_q;

    assign m_prdata  = s_prdata;
    assign m_pready  = s_pready & penable_q & m_penable;
    assign m_pslverr = s_pslverr & penable_q & m_penable;

endmodule
