// sata_uart_fis: raw UART-FIS passthrough engine.
//
// Wire protocol:
//   - ASCII-HEX input: 8 hex chars per 32-bit dword, dword 0 first, wire
//     byte order = FIS byte order (e.g. "2780EC00" -> 32'h00EC8027);
//     \n or \r terminates the FIS; spaces/tabs/vtab ignored; invalid
//     characters invalidate subsequent nibble capture on that line.
//   - Device-to-console output: every received FIS dword as 8 uppercase
//     hex chars (wire byte order, high nibble first) followed by \n on the
//     last dword; a link RX error marker prints "EEEEEEEE\n".
//
// Mode selection:
//   - Console mode: ASCII 'F' (0x46) enters UART-FIS mode when the console
//     read/write link engines are idle.
//   - UART-FIS mode: ASCII '!' (0x21, not valid in the wire protocol) exits
//     back to console mode, clearing parser/FIFO state and raising
//     link_mode_changed_o so top can abort a partially loaded TX FIS.
//
// Clocking:
//   - clk: 50 MHz console/UART domain.
//   - link_clk: rx_word_clk link FIS domain (33-bit async FIFOs).
//   TX FIFO: 4096 dwords (clk -> link), RX FIFO: 8192 dwords (link -> clk).

module sata_uart_fis #(
    parameter integer TX_AW = 12,
    parameter integer RX_AW = 13
) (
    // Console/UART clock domain
    input  wire        clk,
    input  wire        rst_n,
    input  wire [7:0]  uart_rx_byte_i,
    input  wire        uart_rx_valid_i,
    output wire [7:0]  uart_tx_byte_o,
    output wire        uart_tx_valid_o,
    input  wire        uart_tx_ready_i,
    output wire        raw_mode_o,
    input  wire        console_param_busy_i,
    output wire        console_rx_block_o,

    // Link FIS clock domain
    input  wire        link_clk,
    input  wire        link_rst_n,
    input  wire        link_busy_i,      // link_clk domain level
    output wire        tx_fis_valid_o,
    output wire [31:0] tx_fis_data_o,
    output wire        tx_fis_last_o,
    input  wire        tx_fis_ready_i,
    input  wire        rx_fis_valid_i,
    input  wire [31:0] rx_fis_data_i,
    input  wire        rx_fis_last_i,
    input  wire        rx_fis_err_i,
    output wire        rx_fis_ready_o,
    output wire        link_mode_o,
    output wire        link_mode_changed_o
);

    localparam [7:0] ENTER_BYTE = 8'h46; // 'F'
    localparam [7:0] EXIT_BYTE  = 8'h21; // '!'

    // -----------------------------------------------------------------------
    // Console-domain mode control and ASCII-HEX RX parser
    // -----------------------------------------------------------------------
    reg        raw_mode;
    reg [2:0]  nib_cnt;
    reg        line_valid;
    reg [31:0] d1_data;
    reg        d1_en;
    reg        d1_end;
    reg        d2_valid;
    reg [31:0] d2_data;
    reg        tx_out_valid;
    reg [31:0] tx_out_data;
    reg        tx_out_last;

    wire link_busy_clk;
    sata_cdc_level #(.WIDTH(1)) u_link_busy_sync (
        .dst_clk   (clk),
        .dst_rst_n (rst_n),
        .src_level (link_busy_i),
        .dst_level (link_busy_clk)
    );

    function is_hex;
        input [7:0] c;
        begin
            is_hex = (c >= 8'h30 && c <= 8'h39) ||
                     (c >= 8'h41 && c <= 8'h46) ||
                     (c >= 8'h61 && c <= 8'h66);
        end
    endfunction

    function [3:0] hex_val;
        input [7:0] c;
        begin
            if (c >= 8'h30 && c <= 8'h39)
                hex_val = c[3:0];
            else
                hex_val = c[3:0] + 4'd9;
        end
    endfunction

    function is_newline;
        input [7:0] c;
        begin
            is_newline = (c == 8'h0D) || (c == 8'h0A);
        end
    endfunction

    function is_space;
        input [7:0] c;
        begin
            is_space = (c == 8'h20) || (c == 8'h09) || (c == 8'h0B);
        end
    endfunction

    assign raw_mode_o = raw_mode;
    // At the top-level console prompt only (not inside U/N/K/#/% hex
    // parameter input), consume 'F' at the console boundary so mode entry
    // does not also trigger the console unknown-command reply (including
    // when a busy link rejects entry).
    assign console_rx_block_o = !raw_mode && uart_rx_valid_i
                              && (uart_rx_byte_i == ENTER_BYTE)
                              && !console_param_busy_i;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            raw_mode     <= 1'b0;
            nib_cnt      <= 3'd0;
            line_valid   <= 1'b1;
            d1_data      <= 32'd0;
            d1_en        <= 1'b0;
            d1_end       <= 1'b0;
            d2_valid     <= 1'b0;
            d2_data      <= 32'd0;
            tx_out_valid <= 1'b0;
            tx_out_data  <= 32'd0;
            tx_out_last  <= 1'b0;
        end else begin
            tx_out_valid <= 1'b0;
            tx_out_last  <= 1'b0;
            d1_en        <= 1'b0;
            d1_end       <= 1'b0;

            if (!raw_mode) begin
                nib_cnt    <= 3'd0;
                line_valid <= 1'b1;
                d1_data    <= 32'd0;
                d2_valid   <= 1'b0;
                d2_data    <= 32'd0;
                if (uart_rx_valid_i && (uart_rx_byte_i == ENTER_BYTE)
                    && !link_busy_clk && !console_param_busy_i) begin
                    raw_mode <= 1'b1;
                end
            end else if (uart_rx_valid_i && (uart_rx_byte_i == EXIT_BYTE)) begin
                raw_mode   <= 1'b0;
                nib_cnt    <= 3'd0;
                line_valid <= 1'b1;
                d1_data    <= 32'd0;
                d2_valid   <= 1'b0;
                d2_data    <= 32'd0;
            end else begin
                if (uart_rx_valid_i) begin
                    if (is_hex(uart_rx_byte_i)) begin
                        nib_cnt <= nib_cnt + 3'd1;
                        if ((nib_cnt == 3'd7) && line_valid)
                            d1_en <= 1'b1;
                        case (nib_cnt)
                            3'd0: d1_data[7:4]   <= hex_val(uart_rx_byte_i);
                            3'd1: d1_data[3:0]   <= hex_val(uart_rx_byte_i);
                            3'd2: d1_data[15:12] <= hex_val(uart_rx_byte_i);
                            3'd3: d1_data[11:8]  <= hex_val(uart_rx_byte_i);
                            3'd4: d1_data[23:20] <= hex_val(uart_rx_byte_i);
                            3'd5: d1_data[19:16] <= hex_val(uart_rx_byte_i);
                            3'd6: d1_data[31:28] <= hex_val(uart_rx_byte_i);
                            default: d1_data[27:24] <= hex_val(uart_rx_byte_i);
                        endcase
                    end else if (is_newline(uart_rx_byte_i)) begin
                        line_valid <= 1'b1;
                        nib_cnt    <= 3'd0;
                        d1_end     <= 1'b1;
                    end else if (!is_space(uart_rx_byte_i)) begin
                        // Invalid characters invalidate subsequent nibble
                        // capture until the next newline.
                        line_valid <= 1'b0;
                    end
                end

                if (d1_en) begin
                    d2_valid     <= 1'b1;
                    d2_data      <= d1_data;
                    tx_out_valid <= d2_valid;
                    tx_out_last  <= 1'b0;
                    tx_out_data  <= d2_data;
                end else if (d1_end) begin
                    d2_valid     <= 1'b0;
                    tx_out_valid <= d2_valid;
                    tx_out_last  <= d2_valid;
                    tx_out_data  <= d2_data;
                end
            end
        end
    end

    // -----------------------------------------------------------------------
    // Console-domain RX FIFO reader / HEX formatter -> shared UART TX bytes
    // -----------------------------------------------------------------------
    localparam [1:0] FMT_IDLE = 2'd0,
                     FMT_DATA = 2'd1,
                     FMT_NL   = 2'd2;

    reg [1:0]  fmt_state;
    reg [31:0] fmt_data;
    reg        fmt_last;
    reg [1:0]  fmt_byte_idx;
    reg        fmt_nib_sel;

    wire [32:0] rx_fifo_dout;
    wire        rx_fifo_empty;
    wire        rx_fifo_ren;

    wire [7:0] fmt_cur_byte = (fmt_byte_idx == 2'd0) ? fmt_data[7:0] :
                              (fmt_byte_idx == 2'd1) ? fmt_data[15:8] :
                              (fmt_byte_idx == 2'd2) ? fmt_data[23:16] :
                                                       fmt_data[31:24];
    wire [3:0] fmt_nibble = fmt_nib_sel ? fmt_cur_byte[3:0]
                                        : fmt_cur_byte[7:4];

    function [7:0] hex_ascii;
        input [3:0] n;
        begin
            if (n < 4'd10)
                hex_ascii = 8'h30 + {4'd0, n};
            else
                hex_ascii = 8'h41 + {4'd0, n} - 8'd10;
        end
    endfunction

    assign uart_tx_valid_o = raw_mode && (fmt_state != FMT_IDLE);
    assign uart_tx_byte_o  = (fmt_state == FMT_NL)
                           ? 8'h0A : hex_ascii(fmt_nibble);

    assign rx_fifo_ren = raw_mode && (fmt_state == FMT_IDLE)
                       && !rx_fifo_empty;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            fmt_state    <= FMT_IDLE;
            fmt_data     <= 32'd0;
            fmt_last     <= 1'b0;
            fmt_byte_idx <= 2'd0;
            fmt_nib_sel  <= 1'b0;
        end else if (!raw_mode) begin
            fmt_state    <= FMT_IDLE;
            fmt_data     <= 32'd0;
            fmt_last     <= 1'b0;
            fmt_byte_idx <= 2'd0;
            fmt_nib_sel  <= 1'b0;
        end else begin
            case (fmt_state)
                FMT_IDLE: begin
                    if (!rx_fifo_empty) begin
                        fmt_data     <= rx_fifo_dout[31:0];
                        fmt_last     <= rx_fifo_dout[32];
                        fmt_byte_idx <= 2'd0;
                        fmt_nib_sel  <= 1'b0;
                        fmt_state    <= FMT_DATA;
                    end
                end
                FMT_DATA: begin
                    if (uart_tx_ready_i) begin
                        if (fmt_nib_sel) begin
                            fmt_nib_sel <= 1'b0;
                            if (fmt_byte_idx == 2'd3) begin
                                if (fmt_last)
                                    fmt_state <= FMT_NL;
                                else
                                    fmt_state <= FMT_IDLE;
                            end else begin
                                fmt_byte_idx <= fmt_byte_idx + 2'd1;
                            end
                        end else begin
                            fmt_nib_sel <= 1'b1;
                        end
                    end
                end
                FMT_NL: begin
                    if (uart_tx_ready_i)
                        fmt_state <= FMT_IDLE;
                end
                default: fmt_state <= FMT_IDLE;
            endcase
        end
    end

    // -----------------------------------------------------------------------
    // Mode CDC into link domain
    // -----------------------------------------------------------------------
    wire link_mode;
    sata_cdc_level #(.WIDTH(1)) u_mode_sync (
        .dst_clk   (link_clk),
        .dst_rst_n (link_rst_n),
        .src_level (raw_mode),
        .dst_level (link_mode)
    );
    assign link_mode_o = link_mode;

    reg link_mode_d;
    always @(posedge link_clk or negedge link_rst_n) begin
        if (!link_rst_n)
            link_mode_d <= 1'b0;
        else
            link_mode_d <= link_mode;
    end
    assign link_mode_changed_o = link_mode ^ link_mode_d;

    // -----------------------------------------------------------------------
    // TX FIFO (clk -> link): parsed console dwords to link TX FIS stream
    // -----------------------------------------------------------------------
    wire        tx_fifo_full;
    wire        tx_fifo_empty;
    wire [32:0] tx_fifo_dout;
    wire        tx_fifo_ren;

    sata_uart_fis_async_fifo #(
        .DW (33),
        .AW (TX_AW)
    ) u_tx_fifo (
        .wclk   (clk),
        .wrst_n (rst_n & raw_mode),
        .wen    (tx_out_valid),
        .din    ({tx_out_last, tx_out_data}),
        .full   (tx_fifo_full),
        .rclk   (link_clk),
        .rrst_n (link_rst_n & link_mode),
        .ren    (tx_fifo_ren),
        .dout   (tx_fifo_dout),
        .empty  (tx_fifo_empty)
    );

    assign tx_fis_valid_o = link_mode && !tx_fifo_empty;
    assign tx_fis_data_o  = tx_fifo_dout[31:0];
    assign tx_fis_last_o  = tx_fifo_dout[32];
    assign tx_fifo_ren    = tx_fis_valid_o && tx_fis_ready_i;

    // -----------------------------------------------------------------------
    // RX FIFO (link -> clk): link RX FIS dwords (or error marker) to console
    // -----------------------------------------------------------------------
    wire        rx_fifo_wen;
    wire        rx_fifo_full;
    wire [32:0] rx_fifo_din;

    assign rx_fis_ready_o = link_mode && !rx_fifo_full;
    assign rx_fifo_wen    = rx_fis_ready_o && (rx_fis_err_i || rx_fis_valid_i);
    assign rx_fifo_din    = { (rx_fis_err_i | rx_fis_last_i),
                              (rx_fis_err_i ? 32'hEEEEEEEE : rx_fis_data_i) };

    sata_uart_fis_async_fifo #(
        .DW (33),
        .AW (RX_AW)
    ) u_rx_fifo (
        .wclk   (link_clk),
        .wrst_n (link_rst_n & link_mode),
        .wen    (rx_fifo_wen),
        .din    (rx_fifo_din),
        .full   (rx_fifo_full),
        .rclk   (clk),
        .rrst_n (rst_n & raw_mode),
        .ren    (rx_fifo_ren),
        .dout   (rx_fifo_dout),
        .empty  (rx_fifo_empty)
    );

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_uart_fis = |{tx_fifo_full};
    /* verilator lint_on UNUSEDSIGNAL */

endmodule
