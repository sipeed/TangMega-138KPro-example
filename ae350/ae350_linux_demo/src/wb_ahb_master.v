// wb_ahb_master — classic Wishbone (32-bit) master -> AHB (64-bit data) master.
// Partial-word Wishbone selects are treated as full-word accesses and must not
// be issued (the LiteSDCard DMA drives sel=4'hF for 32-bit words).

`default_nettype none

module wb_ahb_master #(
    parameter integer ADDR_W = 30
) (
    input  wire              clk,
    input  wire              rst_n,

    // Wishbone classic slave-side port (faces the LiteSDCard DMA master).
    input  wire [ADDR_W-1:0] wb_adr,
    input  wire [31:0]       wb_dat_w,
    input  wire [3:0]        wb_sel,
    input  wire              wb_cyc,
    input  wire              wb_stb,
    input  wire              wb_we,
    output reg  [31:0]       wb_dat_r,
    output reg               wb_ack,
    output reg               wb_err,

    // AHB master port (64-bit data bus; 32-bit narrow beats).
    output reg  [31:0]       m_haddr,
    output wire [2:0]        m_hburst,
    output reg  [3:0]        m_hprot,
    output reg  [2:0]        m_hsize,
    output reg  [1:0]        m_htrans,
    output reg  [63:0]       m_hwdata,
    output reg               m_hwrite,
    input  wire [63:0]       m_hrdata,
    input  wire              m_hready,
    input  wire              m_hresp,

    // Arbiter handshake.
    output wire              m_req,
    input  wire              m_grant
);

    localparam [1:0] ST_IDLE = 2'd0;
    localparam [1:0] ST_ADDR = 2'd1;
    localparam [1:0] ST_DATA = 2'd2;
    localparam [1:0] ST_DONE = 2'd3;

    localparam [1:0] AHB_NONSEQ = 2'b10;
    localparam [1:0] AHB_IDLE   = 2'b00;

    reg [1:0]  state;
    reg [31:0] addr_q;      // full byte address (low 2 bits zero)
    reg [31:0] wdata_q;     // registered 32-bit write word
    reg [3:0]  sel_q;       // registered byte select (full word expected)
    reg        we_q;

    assign m_req = (state != ST_IDLE) || (wb_cyc && wb_stb);

    assign m_hburst = 3'b000;              // AHB SINGLE

    always @(*) begin
        m_haddr  = addr_q;
        m_hsize  = 3'b010;                 // 32-bit word on a 64-bit bus
        m_hprot  = 4'b0000;
        m_hwrite = we_q;
        m_htrans = (state == ST_ADDR) ? AHB_NONSEQ : AHB_IDLE;
        m_hwdata = addr_q[2] ? {wdata_q, 32'b0} : {32'b0, wdata_q};
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state    <= ST_IDLE;
            addr_q   <= 32'b0;
            wdata_q  <= 32'b0;
            sel_q    <= 4'hF;
            we_q     <= 1'b0;
            wb_ack   <= 1'b0;
            wb_err   <= 1'b0;
            wb_dat_r <= 32'b0;
        end else begin
            wb_ack <= 1'b0;
            wb_err <= 1'b0;
            case (state)
                ST_IDLE: begin
                    if (wb_cyc && wb_stb) begin
                        addr_q  <= {wb_adr, 2'b00};
                        we_q    <= wb_we;
                        wdata_q <= wb_dat_w;
                        sel_q   <= wb_sel;
                        state   <= ST_ADDR;
                    end
                end

                ST_ADDR: begin
                    if (m_grant && m_hready)
                        state <= ST_DATA;
                end

                ST_DATA: begin
                    if (m_hready) begin
                        if (!we_q)
                            wb_dat_r <= addr_q[2] ? m_hrdata[63:32]
                                                  : m_hrdata[31:0];
                        wb_err   <= m_hresp;
                        wb_ack   <= 1'b1;
                        state    <= ST_DONE;
                    end
                end

                ST_DONE: begin
                    state <= ST_IDLE;
                end

                default: state <= ST_IDLE;
            endcase
        end
    end

endmodule

`default_nettype wire
