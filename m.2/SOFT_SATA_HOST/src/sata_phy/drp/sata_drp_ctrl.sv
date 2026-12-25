module sata_drp_ctrl (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        req,
    input  wire        we,
    input  wire [23:0] addr,
    input  wire [31:0] wdata,
    output reg         busy,
    output reg         done,
    output reg  [31:0] rdata,
    output reg  [23:0] drp_addr,
    output reg         drp_wren,
    output reg  [31:0] drp_wrdata,
    output reg  [7:0]  drp_strb,
    output reg         drp_rden,
    input  wire        drp_ready,
    input  wire        drp_rdvld,
    input  wire [31:0] drp_rddata,
    input  wire        drp_resp
);

localparam [1:0] ST_IDLE = 2'd0;
localparam [1:0] ST_REQ  = 2'd1;

// IPUG1024 3.11:
//   write: hold drp_wren until drp_ready, then deassert
//   read : hold drp_rden until drp_rdvld, then deassert
// drp_ready is a write-completion strobe and never asserts for reads.
reg [1:0] st;
reg       we_r;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        st         <= ST_IDLE;
        we_r       <= 1'b0;
        busy       <= 1'b0;
        done       <= 1'b0;
        rdata      <= 32'b0;
        drp_addr   <= 24'b0;
        drp_wren   <= 1'b0;
        drp_wrdata <= 32'b0;
        drp_strb   <= 8'hff;
        drp_rden   <= 1'b0;
    end else begin
        done <= 1'b0;

        case (st)
            ST_IDLE: begin
                if (req) begin
                    drp_addr   <= addr;
                    drp_wrdata <= wdata;
                    drp_strb   <= 8'hff;
                    we_r       <= we;
                    drp_wren   <= we;
                    drp_rden   <= ~we;
                    busy       <= 1'b1;
                    st         <= ST_REQ;
                end
            end

            ST_REQ: begin
                if (we_r) begin
                    if (drp_ready) begin
                        drp_wren <= 1'b0;
                        busy     <= 1'b0;
                        done     <= 1'b1;
                        st       <= ST_IDLE;
                    end
                end else begin
                    if (drp_rdvld) begin
                        rdata    <= drp_rddata;
                        drp_rden <= 1'b0;
                        busy     <= 1'b0;
                        done     <= 1'b1;
                        st       <= ST_IDLE;
                    end
                end
            end

            default: st <= ST_IDLE;
        endcase
    end
end

// Response handling is implemented by the HP11 sequencer, which samples the
// arbitrated response with ready. The legacy controller retains its behavior.
wire _unused_resp = &{1'b0, drp_resp};

endmodule
