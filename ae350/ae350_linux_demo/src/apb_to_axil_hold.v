module apb_to_axil_hold #(
    parameter integer AW = 16,
    parameter integer DW = 32
) (
    input  wire             clk,
    input  wire             resetn,
    input  wire             psel,
    input  wire             penable,
    input  wire             pwrite,
    input  wire [AW-1:0]    paddr,
    input  wire [DW-1:0]    pwdata,
    input  wire [DW/8-1:0]  pstrb,
    output reg  [DW-1:0]    prdata,
    output wire             pready,
    output wire             pslverr,
    output reg  [AW-1:0]    m_awaddr,
    output reg              m_awvalid,
    input  wire             m_awready,
    output reg  [DW-1:0]    m_wdata,
    output reg  [DW/8-1:0]  m_wstrb,
    output reg              m_wvalid,
    input  wire             m_wready,
    input  wire [1:0]       m_bresp,
    input  wire             m_bvalid,
    output reg              m_bready,
    output reg  [AW-1:0]    m_araddr,
    output reg              m_arvalid,
    input  wire             m_arready,
    input  wire [DW-1:0]    m_rdata,
    input  wire [1:0]       m_rresp,
    input  wire             m_rvalid,
    output reg              m_rready
);
    localparam [2:0] ST_IDLE       = 3'd0;
    localparam [2:0] ST_WRITE      = 3'd1;
    localparam [2:0] ST_WRITE_RESP = 3'd2;
    localparam [2:0] ST_READ       = 3'd3;
    localparam [2:0] ST_READ_RESP  = 3'd4;
    localparam [2:0] ST_DONE       = 3'd5;

    reg [2:0] state;
    reg       err_q;

    always @(posedge clk or negedge resetn) begin
        if (!resetn) begin
            state      <= ST_IDLE;
            prdata     <= {DW{1'b0}};
            err_q      <= 1'b0;
            m_awaddr   <= {AW{1'b0}};
            m_awvalid  <= 1'b0;
            m_wdata    <= {DW{1'b0}};
            m_wstrb    <= {(DW/8){1'b0}};
            m_wvalid   <= 1'b0;
            m_bready   <= 1'b0;
            m_araddr   <= {AW{1'b0}};
            m_arvalid  <= 1'b0;
            m_rready   <= 1'b0;
        end else begin
            case (state)
                ST_IDLE: begin
                    if (psel && penable) begin
                        if (pwrite) begin
                            m_awaddr  <= paddr;
                            m_awvalid <= 1'b1;
                            m_wdata   <= pwdata;
                            m_wstrb   <= pstrb;
                            m_wvalid  <= 1'b1;
                            state     <= ST_WRITE;
                        end else begin
                            m_araddr  <= paddr;
                            m_arvalid <= 1'b1;
                            state     <= ST_READ;
                        end
                    end
                end

                ST_WRITE: begin
                    if (m_awready && m_wready) begin
                        m_awvalid <= 1'b0;
                        m_wvalid  <= 1'b0;
                        m_bready  <= 1'b1;
                        state     <= ST_WRITE_RESP;
                    end
                end

                ST_WRITE_RESP: begin
                    if (m_bvalid) begin
                        m_bready <= 1'b0;
                        err_q    <= (m_bresp != 2'b00);
                        state    <= ST_DONE;
                    end
                end

                ST_READ: begin
                    if (m_arready) begin
                        m_arvalid <= 1'b0;
                        m_rready  <= 1'b1;
                        state     <= ST_READ_RESP;
                    end
                end

                ST_READ_RESP: begin
                    if (m_rvalid) begin
                        m_rready <= 1'b0;
                        prdata   <= m_rdata;
                        err_q    <= (m_rresp != 2'b00);
                        state    <= ST_DONE;
                    end
                end

                ST_DONE: begin
                    if (!psel) begin
                        state <= ST_IDLE;
                    end
                end

                default: state <= ST_IDLE;
            endcase
        end
    end

    assign pready  = (state == ST_DONE) && psel;
    assign pslverr = (state == ST_DONE) && psel && err_q;
endmodule
