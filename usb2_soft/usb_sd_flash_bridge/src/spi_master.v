// Mode-0 (CPOL=0, CPHA=0) SPI byte transceiver, MSB first.
// One byte per `start` pulse; `sclk` is half-period (div+1) system clocks.
module spi_master #(
    parameter DIV_BITS = 8
)(
    input                    clk,
    input                    rst,
    input                    start,
    input      [7:0]         tx_data,
    input      [DIV_BITS-1:0] div,
    output reg               busy,
    output reg               done,
    output reg [7:0]         rx_data,
    output reg               sclk,
    output reg               mosi,
    input                    miso
);

    reg [DIV_BITS-1:0] cnt;
    reg [2:0]          bitcnt;
    reg [7:0]          sh_out;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            busy    <= 1'b0;
            done    <= 1'b0;
            rx_data <= 8'h00;
            sclk    <= 1'b0;
            mosi    <= 1'b0;
            cnt     <= {DIV_BITS{1'b0}};
            bitcnt  <= 3'd0;
            sh_out  <= 8'h00;
        end else begin
            done <= 1'b0;

            if (!busy) begin
                sclk <= 1'b0;
                if (start) begin
                    busy   <= 1'b1;
                    sclk   <= 1'b0;
                    sh_out <= tx_data;
                    rx_data <= 8'h00;
                    bitcnt <= 3'd0;
                    cnt    <= div;
                    mosi   <= tx_data[7];
                end
            end else if (cnt != {DIV_BITS{1'b0}}) begin
                cnt <= cnt - 1'b1;
            end else begin
                cnt  <= div;
                sclk <= ~sclk;

                if (!sclk) begin
                    // 0 -> 1 rising edge: sample MISO directly into rx_data
                    // (consumers only sample it on `done`)
                    rx_data <= {rx_data[6:0], miso};
                end else begin
                    // 1 -> 0 falling edge: shift out next bit
                    sh_out <= {sh_out[6:0], 1'b0};
                    mosi   <= sh_out[6];
                    if (bitcnt == 3'd7) begin
                        busy    <= 1'b0;
                        done    <= 1'b1;
                    end else begin
                        bitcnt <= bitcnt + 1'b1;
                    end
                end
            end
        end
    end

endmodule
