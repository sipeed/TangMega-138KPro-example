// apb_spi_master.v - minimal APB SPI master.

`timescale 1ns/1ps

module apb_spi_master #(
    parameter [31:0] ID_VALUE = 32'h41505350
) (
    input  wire        pclk,
    input  wire        presetn,

    // APB slave
    input  wire        psel,
    input  wire        penable,
    input  wire        pwrite,
    input  wire [11:0] paddr,
    input  wire [31:0] pwdata,
    output wire [31:0] prdata,
    output wire        pready,
    output wire        pslverr,

    // SPI pads / owner feedback
    input  wire        miso_i,
    output wire        sclk_o,
    output wire        mosi_o,
    output wire        cs0_n_o,
    output wire        cs1_n_o,
    output wire        busy_o,
    output wire        owner_req_o,
    input  wire        owner_actual_i
);

    localparam [3:0] REG_ID      = 4'd0;
    localparam [3:0] REG_CONTROL = 4'd1;
    localparam [3:0] REG_CLKDIV  = 4'd2;
    localparam [3:0] REG_TXDATA  = 4'd3;
    localparam [3:0] REG_RXDATA  = 4'd4;
    localparam [3:0] REG_STATUS  = 4'd5;
    localparam [3:0] REG_CS      = 4'd6;
    localparam [3:0] REG_IRQ     = 4'd7;
    localparam [3:0] REG_SCRATCH = 4'd8;

    localparam [1:0] S_IDLE = 2'd0;
    localparam [1:0] S_HIGH = 2'd1;
    localparam [1:0] S_LOW  = 2'd2;

    reg [1:0]  state;
    reg [2:0]  bit_cnt;
    reg [7:0]  tx_shift;
    reg [7:0]  rx_shift;
    reg [7:0]  rx_data;
    reg [15:0] div_cnt;
    reg        sclk_q;
    reg        mosi_q;
    reg        busy_q;

    reg [1:0]  control;      // [0] enable, [1] loopback
    reg [15:0] clkdiv;
    reg [1:0]  cs_n;         // manual chip selects, active low
    reg        owner_req;
    reg        rx_valid;
    reg        done;
    reg        irq_en;
    reg        irq_pending;
    reg [31:0] scratch;

    // 4 KiB window, 32-bit aligned accesses, offsets 0x00..0x3C.
    wire addr_valid = (paddr[11:6] == 6'd0) && (paddr[1:0] == 2'b00);
    wire apb_write = psel && penable && pwrite && addr_valid;
    wire apb_read  = psel && penable && !pwrite && addr_valid;
    wire [3:0] reg_idx = paddr[5:2];
    wire miso_eff = control[1] ? mosi_q : miso_i;

    assign pready  = 1'b1;
    assign pslverr = 1'b0;
    assign sclk_o  = sclk_q;
    assign mosi_o  = mosi_q;
    assign cs0_n_o     = cs_n[0];
    assign cs1_n_o     = cs_n[1];
    assign busy_o      = busy_q;
    assign owner_req_o = owner_req;

    reg [31:0] prdata_mux;
    always @(*) begin
        case (reg_idx)
            REG_ID:      prdata_mux = ID_VALUE;
            REG_CONTROL: prdata_mux = {30'b0, control};
            REG_CLKDIV:  prdata_mux = {16'b0, clkdiv};
            REG_TXDATA:  prdata_mux = {24'b0, tx_shift};
            REG_RXDATA:  prdata_mux = {24'b0, rx_data};
            REG_STATUS:  prdata_mux = {24'b0, irq_pending, cs_n[1], cs_n[0],
                                       owner_actual_i, done, rx_valid,
                                       (control[0] && !busy_q), busy_q};
            REG_CS:      prdata_mux = {29'b0, owner_req, cs_n};
            REG_IRQ:     prdata_mux = {30'b0, irq_pending, irq_en};
            REG_SCRATCH: prdata_mux = scratch;
            default:     prdata_mux = 32'h0000_0000;
        endcase
    end
    assign prdata = addr_valid ? prdata_mux : 32'h0000_0000;

    always @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            state       <= S_IDLE;
            bit_cnt     <= 3'd0;
            tx_shift    <= 8'h00;
            rx_shift    <= 8'h00;
            rx_data     <= 8'h00;
            div_cnt     <= 16'd0;
            sclk_q      <= 1'b0;
            mosi_q      <= 1'b0;
            busy_q      <= 1'b0;
            control     <= 2'b00;
            clkdiv      <= 16'd49;
            cs_n        <= 2'b11;
            owner_req   <= 1'b0;
            rx_valid    <= 1'b0;
            done        <= 1'b0;
            irq_en      <= 1'b0;
            irq_pending <= 1'b0;
            scratch     <= 32'h0000_0000;
        end else begin
            if (apb_write) begin
                case (reg_idx)
                    REG_CONTROL: control <= pwdata[1:0];
                    REG_CLKDIV:  clkdiv  <= pwdata[15:0];
                    REG_CS: begin
                        cs_n      <= pwdata[1:0];
                        owner_req <= pwdata[2];
                    end
                    REG_STATUS: begin
                        if (pwdata[3])
                            done <= 1'b0;
                        if (pwdata[7])
                            irq_pending <= 1'b0;
                    end
                    REG_IRQ: begin
                        irq_en <= pwdata[0];
                        if (pwdata[1])
                            irq_pending <= 1'b0;
                    end
                    REG_SCRATCH: scratch <= pwdata;
                    default: ;
                endcase
            end
            if (apb_read && (reg_idx == REG_RXDATA))
                rx_valid <= 1'b0;

            case (state)
                S_IDLE: begin
                    sclk_q <= 1'b0;
                    mosi_q <= 1'b0;
                    if (apb_write && (reg_idx == REG_TXDATA) &&
                        control[0] && !busy_q) begin
                        tx_shift <= pwdata[7:0];
                        rx_shift <= 8'h00;
                        bit_cnt  <= 3'd7;
                        div_cnt  <= 16'd0;
                        mosi_q   <= pwdata[7];
                        sclk_q   <= 1'b0;
                        busy_q   <= 1'b1;
                        done     <= 1'b0;
                        state    <= S_LOW;
                    end
                end
                S_LOW: begin
                    // SCLK low half-period; MOSI is already valid.
                    if (div_cnt == clkdiv) begin
                        div_cnt <= 16'd0;
                        sclk_q  <= 1'b1;
                        rx_shift[bit_cnt] <= miso_eff;
                        state   <= S_HIGH;
                    end else begin
                        div_cnt <= div_cnt + 1'b1;
                    end
                end
                S_HIGH: begin
                    // SCLK high half-period; the sample was taken on entry.
                    if (div_cnt == clkdiv) begin
                        div_cnt <= 16'd0;
                        sclk_q  <= 1'b0;
                        if (bit_cnt == 3'd0) begin
                            rx_data     <= rx_shift;
                            rx_valid    <= 1'b1;
                            done        <= 1'b1;
                            busy_q      <= 1'b0;
                            mosi_q      <= 1'b0;
                            irq_pending <= irq_en;
                            state       <= S_IDLE;
                        end else begin
                            bit_cnt  <= bit_cnt - 1'b1;
                            tx_shift <= {tx_shift[6:0], 1'b0};
                            mosi_q   <= tx_shift[6];
                            state    <= S_LOW;
                        end
                    end else begin
                        div_cnt <= div_cnt + 1'b1;
                    end
                end
                default: begin
                    state <= S_IDLE;
                end
            endcase
        end
    end

endmodule
