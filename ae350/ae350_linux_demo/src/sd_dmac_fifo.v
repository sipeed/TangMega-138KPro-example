// sd_dmac_fifo — LiteSD hard-DMAC AHB FIFO endpoint.
//
// Data path:
//   AHB 32-bit word (0xE8007000, write) -> async FIFO -> SD byte stream
//   SD byte stream -> async FIFO -> AHB 32-bit word (0xE8007004, read)
//
// Clocks:
//   sd_clk / sd_rst_n : SD core/APB domain (100 MHz)
//   ahb_clk / ahb_rst_n : Extended AHB / DMAC domain (100 MHz)
//
// The two clocks are same-rate but distinct nets.  Each direction uses a
// classic dual-clock Gray-pointer FIFO; no APB data/control is wired directly
// into an AHB register.
//

`default_nettype none

module async_fifo_32 #(
    parameter integer AW = 4
) (
    input  wire         wclk,
    input  wire         wrst_n,
    input  wire         winc,
    input  wire [31:0]  wdata,
    output wire         wfull,

    input  wire         rclk,
    input  wire         rrst_n,
    input  wire         rinc,
    output wire [31:0]  rdata,
    output wire         rvalid
);

    reg [31:0] mem [0:(1<<AW)-1];
    reg [AW:0] wbin, wgray, rbin, rgray;
    reg [AW:0] wq1_rgray, wq2_rgray;
    reg [AW:0] rq1_wgray, rq2_wgray;

    wire        rempty  = (rgray == rq2_wgray);
    wire [AW:0] wbin_next = wbin + ((winc && !wfull) ? 1'b1 : 1'b0);
    wire [AW:0] rbin_next = rbin + ((rinc && !rempty) ? 1'b1 : 1'b0);
    wire [AW:0] wgray_next = (wbin_next >> 1) ^ wbin_next;
    wire [AW:0] rgray_next = (rbin_next >> 1) ^ rbin_next;

    assign wfull  = (wgray == {~wq2_rgray[AW:AW-1], wq2_rgray[AW-2:0]});
    assign rvalid = !rempty;
    assign rdata  = mem[rbin[AW-1:0]];

    always @(posedge wclk or negedge wrst_n) begin
        if (!wrst_n) begin
            wbin      <= '0;
            wgray     <= '0;
            wq1_rgray <= '0;
            wq2_rgray <= '0;
        end else begin
            wq1_rgray <= rgray;
            wq2_rgray <= wq1_rgray;
            if (winc && !wfull) begin
                mem[wbin[AW-1:0]] <= wdata;
                wbin  <= wbin_next;
                wgray <= wgray_next;
            end
        end
    end

    always @(posedge rclk or negedge rrst_n) begin
        if (!rrst_n) begin
            rbin      <= '0;
            rgray     <= '0;
            rq1_wgray <= '0;
            rq2_wgray <= '0;
        end else begin
            rq1_wgray <= wgray;
            rq2_wgray <= rq1_wgray;
            if (rinc && !rempty) begin
                rbin  <= rbin_next;
                rgray <= rgray_next;
            end
        end
    end

endmodule

module sd_dmac_fifo #(
    parameter [31:0] AHB_TX_ADDR = 32'hE8007000,
    parameter [31:0] AHB_RX_ADDR = 32'hE8007004,
    parameter integer DEPTH_LOG2 = 4
) (
    // SD / APB domain
    input  wire        sd_clk,
    input  wire        sd_rst_n,
    input  wire        hard_dmac,
    input  wire        req_enable,
    input  wire        clear,
    input  wire        err_clear,
    // block_bytes must be nonzero and a multiple of 4 (software contract;
    // not enforced in this unit).
    input  wire [15:0] block_bytes,

    output wire        sd_tx_valid,
    input  wire        sd_tx_ready,
    output wire [7:0]  sd_tx_data,
    output wire        sd_tx_last,

    input  wire        sd_rx_valid,
    output wire        sd_rx_ready,
    input  wire [7:0]  sd_rx_data,
    input  wire        sd_rx_last,

    // AHB / DMAC domain
    input  wire        ahb_clk,
    input  wire        ahb_rst_n,
    input  wire        ahb_hsel,
    input  wire [31:0] ahb_haddr,
    input  wire [2:0]  ahb_hsize,
    input  wire [2:0]  ahb_hburst,
    input  wire [1:0]  ahb_htrans,
    input  wire        ahb_hwrite,
    input  wire [31:0] ahb_hwdata,
    output wire        ahb_hreadyout,
    output wire        ahb_hresp,
    output wire [31:0] ahb_hrdata,

    output wire        tx_req,
    input  wire        tx_ack,
    output wire        rx_req,
    input  wire        rx_ack,
    output wire        err,
    output wire [3:0]  state
);

    // ------------------------------------------------------------------
    // AHB state and FIFO nets (declared before use)
    // ------------------------------------------------------------------
    localparam [2:0] AHB_IDLE = 3'd0;
    localparam [2:0] AHB_WAIT = 3'd1;
    localparam [2:0] AHB_DATA = 3'd2;
    localparam [2:0] AHB_ERR1 = 3'd3;
    localparam [2:0] AHB_ERR2 = 3'd4;

    localparam [31:0] AHB_TX_ADDR_REL = 32'h00007000;
    localparam [31:0] AHB_RX_ADDR_REL = 32'h00007004;

    reg [2:0]  ahb_state;
    reg [31:0] ahb_addr_q;
    reg        ahb_write_q;
    reg [2:0]  ahb_size_q;
    reg [2:0]  ahb_burst_q;
    reg        ahb_err_sticky;
    reg        ahb_abort_q;
    reg        ahb_next_valid;
    reg [31:0] ahb_next_addr_q;
    reg        ahb_next_write_q;
    reg        ahb_next_static_bad_q;
    reg [2:0]  ahb_next_size_q;
    reg [2:0]  ahb_next_burst_q;

    wire tx_wfull, tx_rvalid;
    wire [31:0] tx_rdata;
    wire rx_wfull, rx_rvalid;
    wire [31:0] rx_rdata;
    wire rx_empty;

    wire tx_fifo_rinc;
    wire rx_fifo_winc;
    wire [31:0] rx_fifo_wdata;
    wire tx_winc;
    wire rx_rinc;

    // ------------------------------------------------------------------
    // APB -> AHB control synchronizers (same rate, still separate nets)
    // ------------------------------------------------------------------
    reg hard_dmac_s1, hard_dmac_s2;
    reg req_enable_s1, req_enable_s2;
    reg clear_s1, clear_s2;
    reg err_clear_s1, err_clear_s2;
    reg tx_ack_s1, tx_ack_s2, tx_ack_hold;
    reg rx_ack_s1, rx_ack_s2, rx_ack_hold;
    reg [3:0] flush_ahb, flush_sd;

    always @(posedge ahb_clk or negedge ahb_rst_n) begin
        if (!ahb_rst_n) begin
            hard_dmac_s1 <= 1'b0; hard_dmac_s2 <= 1'b0;
            req_enable_s1 <= 1'b0; req_enable_s2 <= 1'b0;
            clear_s1 <= 1'b0; clear_s2 <= 1'b0;
            err_clear_s1 <= 1'b0; err_clear_s2 <= 1'b0;
            tx_ack_s1 <= 1'b0; tx_ack_s2 <= 1'b0; tx_ack_hold <= 1'b0;
            rx_ack_s1 <= 1'b0; rx_ack_s2 <= 1'b0; rx_ack_hold <= 1'b0;
            flush_ahb <= 4'd0;
        end else begin
            hard_dmac_s1 <= hard_dmac;       hard_dmac_s2 <= hard_dmac_s1;
            req_enable_s1 <= req_enable;     req_enable_s2 <= req_enable_s1;
            clear_s1 <= clear;               clear_s2 <= clear_s1;
            err_clear_s1 <= err_clear;       err_clear_s2 <= err_clear_s1;
            tx_ack_s1 <= tx_ack;             tx_ack_s2 <= tx_ack_s1;
            rx_ack_s1 <= rx_ack;             rx_ack_s2 <= rx_ack_s1;
            tx_ack_hold <= tx_ack_s2;
            rx_ack_hold <= rx_ack_s2;
            flush_ahb <= {flush_ahb[2:0], clear_s2};
        end
    end

    assign rx_empty = !rx_rvalid;

    // ------------------------------------------------------------------
    // FIFOs
    // ------------------------------------------------------------------
    async_fifo_32 #(.AW(DEPTH_LOG2)) u_tx_fifo (
        .wclk   (ahb_clk),
        .wrst_n (ahb_rst_n & ~clear_s2),
        .winc   (tx_winc),
        .wdata  (ahb_hwdata),
        .wfull  (tx_wfull),
        .rclk   (sd_clk),
        .rrst_n (sd_rst_n & ~clear),
        .rinc   (tx_fifo_rinc),
        .rdata  (tx_rdata),
        .rvalid (tx_rvalid)
    );

    async_fifo_32 #(.AW(DEPTH_LOG2)) u_rx_fifo (
        .wclk   (sd_clk),
        .wrst_n (sd_rst_n & ~clear),
        .winc   (rx_fifo_winc),
        .wdata  (rx_fifo_wdata),
        .wfull  (rx_wfull),
        .rclk   (ahb_clk),
        .rrst_n (ahb_rst_n & ~clear_s2),
        .rinc   (rx_rinc),
        .rdata  (rx_rdata),
        .rvalid (rx_rvalid)
    );

    // ------------------------------------------------------------------
    // AHB slave: registered address phase, single data phase, 2-cycle ERROR
    // ------------------------------------------------------------------
    // Current (address-phase captured) beat.
    wire cur_tx = (ahb_addr_q == AHB_TX_ADDR) || (ahb_addr_q == AHB_TX_ADDR_REL);
    wire cur_rx = (ahb_addr_q == AHB_RX_ADDR) || (ahb_addr_q == AHB_RX_ADDR_REL);
    wire cur_static_ok = (cur_tx || cur_rx) &&
                         (ahb_size_q == 3'b010) &&
                         (ahb_burst_q == 3'b000) &&
                         ((cur_tx && ahb_write_q) || (cur_rx && !ahb_write_q));
    wire cur_fifo_ok = ((cur_tx && !tx_wfull) || (cur_rx && !rx_empty)) &&
                       !flush_ahb;

    // Next address phase (captured while HREADY is low).
    wire next_tx = (ahb_haddr == AHB_TX_ADDR) || (ahb_haddr == AHB_TX_ADDR_REL);
    wire next_rx = (ahb_haddr == AHB_RX_ADDR) || (ahb_haddr == AHB_RX_ADDR_REL);
    wire next_static_ok = (next_tx || next_rx) &&
                          (ahb_hsize == 3'b010) &&
                          (ahb_hburst == 3'b000) &&
                          ((next_tx && ahb_hwrite) || (next_rx && !ahb_hwrite));

    always @(posedge ahb_clk or negedge ahb_rst_n) begin
        if (!ahb_rst_n) begin
            ahb_state      <= AHB_IDLE;
            ahb_addr_q     <= 32'd0;
            ahb_write_q    <= 1'b0;
            ahb_size_q     <= 3'd0;
            ahb_burst_q    <= 3'd0;
            ahb_err_sticky <= 1'b0;
            ahb_abort_q    <= 1'b0;
            ahb_next_valid <= 1'b0;
            ahb_next_addr_q <= 32'd0;
            ahb_next_write_q <= 1'b0;
            ahb_next_static_bad_q <= 1'b0;
            ahb_next_size_q <= 3'd0;
            ahb_next_burst_q <= 3'd0;
        end else begin
            // CLEAR has priority if both CLEAR and ERR_CLEAR are asserted.
            // ERR_CLEAR is a W1P pulse synchronized from the CSR clock.  It
            // clears the sticky AHB error without flushing data; use CLEAR
            // for a FIFO flush.
            if (clear_s2 || flush_ahb) begin
                ahb_abort_q    <= 1'b1;
                ahb_next_valid <= 1'b0;
                if ((ahb_state != AHB_IDLE) ||
                    (ahb_hsel && ahb_htrans[1])) begin
                    ahb_err_sticky <= 1'b1;
                    ahb_state      <= AHB_ERR1;
                end
            end else begin
                // A clean IDLE cycle ends an abort sequence.
                if (ahb_state == AHB_IDLE)
                    ahb_abort_q <= 1'b0;
              case (ahb_state)
                AHB_IDLE: begin
                    if (ahb_hsel && ahb_htrans[1]) begin
                        ahb_addr_q  <= ahb_haddr;
                        ahb_write_q <= ahb_hwrite;
                        ahb_size_q  <= ahb_hsize;
                        ahb_burst_q <= ahb_hburst;
                        if (next_static_ok)
                            ahb_state <= AHB_WAIT;
                        else begin
                            ahb_err_sticky <= 1'b1;
                            ahb_state <= AHB_ERR1;
                        end
                    end
                end
                AHB_WAIT: begin
                    // The current beat is checked here, after the previous
                    // beat's DATA commit.  A full/empty boundary therefore
                    // cannot be admitted on stale pre-commit status.  Full or
                    // empty is a two-cycle ERROR (no silent OKAY).
                    if (!cur_static_ok || !cur_fifo_ok) begin
                        ahb_err_sticky <= 1'b1;
                        ahb_next_valid <= 1'b0;
                        ahb_state <= AHB_ERR1;
                    end else begin
                        // HREADY is low, so the master holds the next address
                        // phase. Capture it here; it is accepted when DATA
                        // drives HREADY high at the end of this wait state.
                        if (ahb_hsel && ahb_htrans[1]) begin
                            ahb_next_valid  <= 1'b1;
                            ahb_next_addr_q <= ahb_haddr;
                            ahb_next_write_q <= ahb_hwrite;
                            ahb_next_size_q <= ahb_hsize;
                            ahb_next_burst_q <= ahb_hburst;
                            ahb_next_static_bad_q <= ~next_static_ok;
                        end else begin
                            ahb_next_valid <= 1'b0;
                        end
                        ahb_state <= AHB_DATA;
                    end
                end
                AHB_DATA: begin
                    if (ahb_next_valid) begin
                        ahb_addr_q      <= ahb_next_addr_q;
                        ahb_write_q     <= ahb_next_write_q;
                        ahb_size_q      <= ahb_next_size_q;
                        ahb_burst_q     <= ahb_next_burst_q;
                        ahb_next_valid  <= 1'b0;
                        ahb_err_sticky  <= ahb_err_sticky | ahb_next_static_bad_q;
                        ahb_state       <= ahb_next_static_bad_q ? AHB_ERR1 : AHB_WAIT;
                    end else begin
                        ahb_state <= AHB_IDLE;
                    end
                end
                AHB_ERR1: begin
                    // The erroring beat's address phase completed at the
                    // IDLE/WAIT transition.  While HREADY is low here the
                    // master presents the next address; capture it so the
                    // next beat is not silently lost after ERR2.
                    if (!ahb_abort_q && ahb_hsel && ahb_htrans[1]) begin
                        ahb_next_valid  <= 1'b1;
                        ahb_next_addr_q <= ahb_haddr;
                        ahb_next_write_q <= ahb_hwrite;
                        ahb_next_size_q <= ahb_hsize;
                        ahb_next_burst_q <= ahb_hburst;
                        ahb_next_static_bad_q <= ~next_static_ok;
                    end else begin
                        ahb_next_valid <= 1'b0;
                    end
                    ahb_state <= AHB_ERR2;
                end
                AHB_ERR2: begin
                    if (!ahb_abort_q && ahb_next_valid) begin
                        ahb_addr_q      <= ahb_next_addr_q;
                        ahb_write_q     <= ahb_next_write_q;
                        ahb_size_q      <= ahb_next_size_q;
                        ahb_burst_q     <= ahb_next_burst_q;
                        ahb_next_valid  <= 1'b0;
                        ahb_err_sticky  <= ahb_err_sticky | ahb_next_static_bad_q;
                        ahb_state       <= AHB_WAIT;
                    end else begin
                        ahb_abort_q <= 1'b0;
                        ahb_state   <= AHB_IDLE;
                    end
                end
                default: ahb_state <= AHB_IDLE;
              endcase
              // ERR_CLEAR must not freeze the FSM or gate the commit strobes:
              // a beat in DATA still completes/commits exactly once.  Apply
              // the clear last so a same-cycle error set is cleared.
              if (err_clear_s2)
                  ahb_err_sticky <= 1'b0;
            end
        end
    end

    assign ahb_hreadyout = clear_s2 ? 1'b0 :
                           ((ahb_state == AHB_WAIT) ||
                            (ahb_state == AHB_ERR1)) ? 1'b0 : 1'b1;
    assign ahb_hresp    = (ahb_state == AHB_ERR1) || (ahb_state == AHB_ERR2);
    assign ahb_hrdata   = (ahb_state == AHB_DATA && !ahb_write_q) ? rx_rdata : 32'd0;
    assign err          = ahb_err_sticky;
    assign state        = {1'b0, ahb_state};

    assign tx_winc = (ahb_state == AHB_DATA) && ahb_write_q && cur_tx &&
                     !tx_wfull && !flush_ahb && !clear_s2 && !ahb_abort_q;
    assign rx_rinc = (ahb_state == AHB_DATA) && !ahb_write_q && cur_rx &&
                     !rx_empty && !flush_ahb && !clear_s2 && !ahb_abort_q;

    // ------------------------------------------------------------------
    // TX: AHB word FIFO -> SD byte stream
    // ------------------------------------------------------------------
    reg        tx_loaded;
    reg [31:0] tx_word;
    reg [1:0]  tx_byte_idx;
    reg [15:0] tx_byte_count;
    wire [15:0] block_bytes_eff = (block_bytes == 16'd0) ? 16'd512 : block_bytes;
    wire       tx_last_byte = (tx_byte_count == (block_bytes_eff - 16'd1));
    wire [31:0] tx_shifted = tx_word >> (tx_byte_idx * 8);

    assign tx_fifo_rinc = hard_dmac && !tx_loaded && tx_rvalid &&
                          !clear && !flush_sd;

    always @(posedge sd_clk or negedge sd_rst_n) begin
        if (!sd_rst_n) begin
            tx_loaded     <= 1'b0;
            tx_word       <= 32'd0;
            tx_byte_idx   <= 2'd0;
            tx_byte_count <= 16'd0;
            flush_sd      <= 4'd0;
        end else if (clear) begin
            // CLEAR is a synchronous flush request in this clock domain.
            // Keep it out of the async-reset branch so the tool does not
            // infer an async set on flush_sd.
            tx_loaded     <= 1'b0;
            tx_word       <= 32'd0;
            tx_byte_idx   <= 2'd0;
            tx_byte_count <= 16'd0;
            flush_sd      <= 4'hF;
        end else begin
            flush_sd <= {flush_sd[2:0], 1'b0};
            if (!tx_loaded && tx_rvalid && hard_dmac && !flush_sd) begin
                tx_word   <= tx_rdata;
                tx_loaded <= 1'b1;
            end else if (tx_loaded && sd_tx_ready) begin
                if (tx_byte_idx == 2'd3) begin
                    tx_loaded     <= 1'b0;
                    tx_byte_idx   <= 2'd0;
                    tx_byte_count <= tx_last_byte ? 16'd0 : (tx_byte_count + 16'd1);
                end else begin
                    tx_byte_idx   <= tx_byte_idx + 2'd1;
                    tx_byte_count <= tx_last_byte ? 16'd0 : (tx_byte_count + 16'd1);
                end
            end
        end
    end

    assign sd_tx_valid = tx_loaded && hard_dmac && !flush_sd && !clear;
    assign sd_tx_data  = tx_shifted[7:0];
    assign sd_tx_last  = sd_tx_valid && tx_last_byte;

    // ------------------------------------------------------------------
    // RX: SD byte stream -> AHB word FIFO
    //
    // block_bytes is the authoritative packing boundary.  sd_rx_last is a
    // status qualifier only; a short/aborted block must be followed by a
    // software CLEAR before the next block is packed.
    // ------------------------------------------------------------------
    reg [31:0] rx_word;
    reg [1:0]  rx_byte_idx;
    reg [15:0] rx_byte_count;

    assign sd_rx_ready = !rx_wfull && hard_dmac && !flush_sd && !clear;
    assign rx_fifo_winc = sd_rx_valid && sd_rx_ready && (rx_byte_idx == 2'd3);
    assign rx_fifo_wdata = {sd_rx_data, rx_word[23:0]};

    always @(posedge sd_clk or negedge sd_rst_n) begin
        if (!sd_rst_n) begin
            rx_word       <= 32'd0;
            rx_byte_idx   <= 2'd0;
            rx_byte_count <= 16'd0;
        end else if (clear) begin
            rx_word       <= 32'd0;
            rx_byte_idx   <= 2'd0;
            rx_byte_count <= 16'd0;
        end else if (sd_rx_valid && sd_rx_ready) begin
            if (rx_byte_idx == 2'd3) begin
                rx_word       <= 32'd0;
                rx_byte_idx   <= 2'd0;
                rx_byte_count <= (rx_byte_count == (block_bytes_eff - 16'd1)) ?
                                 16'd0 : (rx_byte_count + 16'd1);
            end else begin
                rx_word       <= rx_word |
                                 ({24'd0, sd_rx_data} << (rx_byte_idx * 8));
                rx_byte_idx   <= rx_byte_idx + 2'd1;
                rx_byte_count <= (rx_byte_count == (block_bytes_eff - 16'd1)) ?
                                 16'd0 : (rx_byte_count + 16'd1);
            end
        end
    end

    // ------------------------------------------------------------------
    // Request / acknowledge
    // ------------------------------------------------------------------
    assign tx_req = hard_dmac_s2 && req_enable_s2 && !tx_wfull &&
                    !tx_ack_s2 && !tx_ack_hold && !clear_s2 && !flush_ahb &&
                    !ahb_err_sticky;
    assign rx_req = hard_dmac_s2 && req_enable_s2 && !rx_empty &&
                    !rx_ack_s2 && !rx_ack_hold && !clear_s2 && !flush_ahb &&
                    !ahb_err_sticky;

endmodule

`default_nettype wire
