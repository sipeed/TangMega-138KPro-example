// sync_tx_pkt_fifo.v - transmit packet FIFO with packet/rewind pointers.
`timescale 1 ns/ 1 ps
`include "../t3_diag_cfg.vh"

module sync_tx_pkt_fifo
#(
    parameter DSIZE = 8,
    parameter ASIZE = 9
`ifdef T3_DIAG
`ifdef T3_DIAG_DIT

    ,parameter P_DIT_EN = 0
`endif
`endif
)
(
    input        CLK,
    input        RSTn,
    input        write,
    input        pktfin,
    input        txact,
    input        read,
    input  [7:0] iData,

    output [7:0] oData,
    output reg [ASIZE:0] wrnum,
    output       full,
    output       empty
`ifdef T3_DIAG

    ,output [ASIZE:0] o_dbg_wp
    ,output [ASIZE:0] o_dbg_pkt_rp
    ,output [ASIZE:0] o_dbg_rp
`ifdef T3_DIAG_DIT

    ,output             o_dit_mismatch
    ,output [DSIZE-1:0] o_dit_expected
    ,output [DSIZE-1:0] o_dit_actual
    ,output [ASIZE-1:0] o_dit_addr
    ,output             o_dit_wr_full
`endif
`endif
);

reg [ASIZE:0] wp;
reg [ASIZE:0] pkt_rp;
reg [ASIZE:0] rp;
reg [ASIZE:0] rp_next;
reg [DSIZE - 1:0] RAM [0:(1<<ASIZE) - 1];
reg [DSIZE - 1:0] oData_reg;
reg [DSIZE - 1:0] oData_next;
reg  txact_d0;
wire txact_rise;
wire txact_fall;
reg  req_d0;

always @ ( posedge CLK or negedge RSTn )
begin
    if (!RSTn)
    begin
        wp <= 'd0;
    end
    else if ( write & (~full))
    begin
        RAM[wp[ASIZE - 1:0]] <= iData;
        wp <= wp + 1'b1;
    end
end

always @ ( posedge CLK or negedge RSTn )
begin
    if (!RSTn)
    begin
        rp <= 'd0;
        rp_next <= 'd1;
    end

    else if ( txact_fall ) begin
        if ( read & (~empty)  ) begin
            rp <= pkt_rp + 1'b1;
            rp_next <= pkt_rp + 2'd2;
        end
        else begin
            rp <= pkt_rp;
            rp_next <= pkt_rp + 1'b1;
        end
    end
    else if ( read & (~empty)  ) begin
        rp <= rp + 1'b1;
        rp_next <= rp + 2'd2;
    end
end
always @ ( posedge CLK or negedge RSTn )
begin
    if (!RSTn) begin
        req_d0 <= 1'b0;
    end
    else if (txact_fall) begin
        req_d0 <= 1'b0;
    end
    else begin
        req_d0 <= (read & (~empty));
    end
end
always @ ( posedge CLK or negedge RSTn )
begin
    if (!RSTn)
    begin
        oData_reg <= 'd0;
    end

    else if (txact_fall) begin
        oData_reg <= RAM[(read & (~empty)) ? (pkt_rp[ASIZE - 1:0] + 1'b1)
                                           :  pkt_rp[ASIZE - 1:0]];
    end
    else begin
        oData_reg <= RAM[rp[ASIZE - 1:0]];
    end
end
always @ ( posedge CLK or negedge RSTn )
begin
    if (!RSTn)
    begin
        oData_next <= 'd0;
    end
    else if (txact_fall) begin
        oData_next <= RAM[(read & (~empty)) ? (pkt_rp[ASIZE - 1:0] + 2'd2)
                                            : (pkt_rp[ASIZE - 1:0] + 1'b1)];
    end
    else begin
        oData_next <= RAM[rp_next[ASIZE - 1:0]];
    end
end

always @ ( posedge CLK or negedge RSTn ) begin
    if (!RSTn) begin
        txact_d0 <= 'd0;
    end
    else begin
        txact_d0 <= txact;
    end
end
assign txact_rise = txact&(!txact_d0);
assign txact_fall = txact_d0&(!txact);

always @ ( posedge CLK or negedge RSTn ) begin
    if (!RSTn) begin
        pkt_rp <= 'd0;
    end
    else if (pktfin) begin
        pkt_rp <= rp;
    end
end
always @ ( posedge CLK or negedge RSTn ) begin
    if (!RSTn) begin
        wrnum <= 'd0;
    end
    else begin

        if (wp[ASIZE : 0] >= pkt_rp[ASIZE : 0]) begin
            wrnum <= wp[ASIZE : 0] - pkt_rp[ASIZE : 0];
        end
        else begin
            wrnum <= {1'b1,wp[ASIZE - 1 : 0]} - {1'b0,pkt_rp[ASIZE - 1 : 0]};
        end
    end
end
assign full = ( (wp[ASIZE] ^ pkt_rp[ASIZE]) & (wp[ASIZE - 1:0] == pkt_rp[ASIZE - 1:0]) );
assign empty = ( wp == pkt_rp );

assign oData = req_d0 ? oData_next : oData_reg;

`ifdef T3_DIAG
assign o_dbg_wp     = wp;
assign o_dbg_pkt_rp = pkt_rp;
assign o_dbg_rp     = rp;
`endif

`ifdef T3_DIAG
`ifdef T3_DIAG_DIT

generate
if (P_DIT_EN != 0) begin : g_dit
    reg [DSIZE-1:0] dit_shadow [0:(1<<ASIZE)-1];
    reg [ASIZE:0]   dit_swp;
    reg [DSIZE-1:0] dit_sh_reg;
    reg [DSIZE-1:0] dit_sh_next;

    wire dit_rd  = read & (~empty);
    wire [DSIZE-1:0] dit_expected = req_d0 ? dit_sh_next : dit_sh_reg;

    always @ ( posedge CLK or negedge RSTn ) begin
        if (!RSTn) dit_swp <= 'd0;
        else if (write) dit_swp <= dit_swp + 1'b1;
    end

    always @ ( posedge CLK ) begin
        if (write) dit_shadow[dit_swp[ASIZE-1:0]] <= iData;
    end
    always @ ( posedge CLK or negedge RSTn ) begin
        if (!RSTn) dit_sh_reg <= 'd0;
        else if (txact_fall)
            dit_sh_reg <= dit_shadow[(read & (~empty))
                                     ? (pkt_rp[ASIZE-1:0] + 1'b1)
                                     :  pkt_rp[ASIZE-1:0]];
        else
            dit_sh_reg <= dit_shadow[rp[ASIZE-1:0]];
    end
    always @ ( posedge CLK or negedge RSTn ) begin
        if (!RSTn) dit_sh_next <= 'd0;
        else if (txact_fall)
            dit_sh_next <= dit_shadow[(read & (~empty))
                                      ? (pkt_rp[ASIZE-1:0] + 2'd2)
                                      : (pkt_rp[ASIZE-1:0] + 1'b1)];
        else
            dit_sh_next <= dit_shadow[rp_next[ASIZE-1:0]];
    end

    assign o_dit_mismatch = dit_rd & (dit_expected != oData);
    assign o_dit_expected = dit_expected;
    assign o_dit_actual   = oData;
    assign o_dit_addr     = rp[ASIZE-1:0];
    assign o_dit_wr_full  = write & full;
end else begin : g_dit_off
    assign o_dit_mismatch = 1'b0;
    assign o_dit_expected = 'd0;
    assign o_dit_actual   = 'd0;
    assign o_dit_addr     = 'd0;
    assign o_dit_wr_full  = 1'b0;
end
endgenerate
`endif
`endif

endmodule
