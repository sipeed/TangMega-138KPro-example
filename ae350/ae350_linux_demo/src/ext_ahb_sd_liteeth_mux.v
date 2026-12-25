// ext_ahb_sd_liteeth_mux — zero-wait req/data FSM for the shared
// Extended-AHB window (LiteEth and SD hard-DMA FIFO endpoints).

`default_nettype none

module ext_ahb_sd_liteeth_mux (
    input  wire        clk,
    input  wire        rst_n,

    input  wire [31:0] s_haddr,
    input  wire [2:0]  s_hburst,
    input  wire [3:0]  s_hprot,
    input  wire        s_hsel,
    input  wire [2:0]  s_hsize,
    input  wire [1:0]  s_htrans,
    input  wire [31:0] s_hwdata,
    input  wire        s_hwrite,
    output wire [31:0] s_hrdata,
    output wire        s_hready,
    output wire        s_hresp,

    output wire [31:0] eth_haddr,
    output wire [2:0]  eth_hburst,
    output wire [3:0]  eth_hprot,
    output wire        eth_hsel,
    output wire [2:0]  eth_hsize,
    output wire [1:0]  eth_htrans,
    output wire [31:0] eth_hwdata,
    output wire        eth_hwrite,
    input  wire [31:0] eth_hrdata,
    input  wire        eth_hready,
    input  wire        eth_hresp,

    output wire [31:0] sd_haddr,
    output wire [2:0]  sd_hburst,
    output wire [3:0]  sd_hprot,
    output wire        sd_hsel,
    output wire [2:0]  sd_hsize,
    output wire [1:0]  sd_htrans,
    output wire [31:0] sd_hwdata,
    output wire        sd_hwrite,
    input  wire [31:0] sd_hrdata,
    input  wire        sd_hready,
    input  wire        sd_hresp
);

    wire block0 = (s_haddr[31:16] == 16'hE800) ||
                  (s_haddr[31:16] == 16'h0000);
    wire sd_sel = block0 &&
                  (s_haddr[15:0] >= 16'h7000) &&
                  (s_haddr[15:0] <  16'h7008);

    reg        req_q;
    reg        data_q;
    reg [31:0] cur_haddr;
    reg [2:0]  cur_hburst;
    reg [3:0]  cur_hprot;
    reg [2:0]  cur_hsize;
    reg        cur_hwrite;
    reg        cur_sd;
    reg [31:0] s_hrdata_q;
    reg        s_hresp_q;
    reg        selected_resp_d;

    wire addr_phase = s_hsel && s_htrans[1];
    wire selected_ready = cur_sd ? sd_hready : eth_hready;
    wire [31:0] selected_rdata = cur_sd ? sd_hrdata : eth_hrdata;
    wire selected_resp = cur_sd ? sd_hresp : eth_hresp;
    wire done_cond = selected_ready ||
                     (selected_resp && !selected_resp_d);
    wire accept = addr_phase && !req_q;
    // Register-only capture enable on the cur_* block; accept remains
    // declared (unused) for reference.
    wire cap_en = ~req_q;
    wire capture = req_q && data_q && done_cond;
    wire drive = req_q || data_q;
    wire is_addr_phase = req_q && !data_q;
    wire is_done = !req_q && data_q;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            req_q <= 1'b0;
            data_q <= 1'b0;
            cur_haddr <= 32'd0;
            cur_hburst <= 3'd0;
            cur_hprot <= 4'd0;
            cur_hsize <= 3'd0;
            cur_hwrite <= 1'b0;
            cur_sd <= 1'b0;
            s_hrdata_q <= 32'd0;
            s_hresp_q  <= 1'b0;
            selected_resp_d <= 1'b0;
        end else begin
            selected_resp_d <= selected_resp;

            req_q <= (~req_q && addr_phase) ||
                     (req_q && !(data_q && done_cond));
            data_q <= req_q;

            if (capture) begin
                s_hrdata_q <= selected_rdata;
                s_hresp_q  <= selected_resp && !selected_resp_d;
            end

            if (cap_en) begin
                cur_haddr  <= s_haddr;
                cur_hburst <= s_hburst;
                cur_hprot  <= s_hprot;
                cur_hsize  <= s_hsize;
                cur_hwrite <= s_hwrite;
                cur_sd     <= sd_sel;
            end
        end
    end

    assign eth_haddr  = cur_haddr;
    assign eth_hburst = cur_hburst;
    assign eth_hprot  = cur_hprot;
    assign eth_hsize  = cur_hsize;
    assign eth_hwrite = cur_hwrite;
    assign eth_hwdata = data_q ? s_hwdata : 32'd0;
    assign eth_hsel   = drive && !cur_sd;
    assign eth_htrans = (is_addr_phase && !cur_sd) ? 2'b10 : 2'b00;

    assign sd_haddr  = cur_haddr;
    assign sd_hburst = cur_hburst;
    assign sd_hprot  = cur_hprot;
    assign sd_hsize  = cur_hsize;
    assign sd_hwrite = cur_hwrite;
    assign sd_hwdata = data_q ? s_hwdata : 32'd0;
    assign sd_hsel   = drive && cur_sd;
    assign sd_htrans = (is_addr_phase && cur_sd) ? 2'b10 : 2'b00;

    assign s_hrdata = is_done ? s_hrdata_q : 32'd0;
    assign s_hready = ~req_q;
    assign s_hresp  = data_q ?
                      (~req_q ? s_hresp_q :
                       (selected_resp && !selected_resp_d)) : 1'b0;

endmodule

`default_nettype wire
