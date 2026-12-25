// sd_dma_ctrl — SD_DMA_CTRL register for the hard-DMAC noDMA path.

`default_nettype none

module sd_dma_ctrl #(
    parameter [15:0] CSR_ADDR = 16'h040C
) (
    input  wire        clk,
    input  wire        rst_n,

    input  wire [31:0] csr_adr,
    input  wire [31:0] csr_dat_w,
    input  wire [3:0]  csr_sel,
    input  wire        csr_cyc,
    input  wire        csr_stb,
    input  wire        csr_we,
    output wire [31:0] csr_dat_r,
    output wire        csr_ack,
    output wire        csr_err,

    input  wire        err_in,
    input  wire [3:0]  state_in,

    output reg         hard_dmac,
    output reg         req_enable,
    output wire        clear,
    output wire        err_clear
);

    wire csr_hit = (csr_adr[15:0] == CSR_ADDR) ||
                   (csr_adr == {16'hF800, CSR_ADDR});
    wire csr_req = csr_cyc && csr_stb && csr_hit;

    reg        ack_q;
    reg [31:0] dat_r_q;
    reg        err_s1, err_s2;
    reg [3:0]  state_s1, state_s2;
    reg [1:0]  clear_hold, err_clear_hold;

    assign csr_dat_r = dat_r_q;
    assign clear     = |clear_hold;
    assign err_clear = |err_clear_hold;
    assign csr_ack   = ack_q;
    assign csr_err   = 1'b0;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ack_q       <= 1'b0;
            dat_r_q     <= 32'd0;
            err_s1      <= 1'b0;
            err_s2      <= 1'b0;
            state_s1    <= 4'd0;
            state_s2    <= 4'd0;
            hard_dmac      <= 1'b0;
            req_enable     <= 1'b0;
            clear_hold     <= 2'd0;
            err_clear_hold <= 2'd0;
        end else begin
            err_s1   <= err_in;
            err_s2   <= err_s1;
            state_s1 <= state_in;
            state_s2 <= state_s1;

            ack_q <= 1'b0;
            if (clear_hold != 2'd0)
                clear_hold <= clear_hold - 2'd1;
            if (err_clear_hold != 2'd0)
                err_clear_hold <= err_clear_hold - 2'd1;

            if (csr_req && !ack_q) begin
                ack_q <= 1'b1;
                if (csr_we) begin
                    if (csr_sel == 4'hF) begin
                        hard_dmac  <= csr_dat_w[0];
                        req_enable <= csr_dat_w[1];
                        if (csr_dat_w[2]) clear_hold <= 2'd2;
                        if (csr_dat_w[3]) err_clear_hold <= 2'd2;
                    end
                end else begin
                    dat_r_q <= {24'd0, state_s2, err_s2, 1'b0,
                                req_enable, hard_dmac};
                end
            end
        end
    end

endmodule

`default_nettype wire
