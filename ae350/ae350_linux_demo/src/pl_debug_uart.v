// TX-only PL diagnostic UART.
//
// This is intentionally independent of the CPU UART2 path. It has no RX,
// command, CSR, memory-bus, or reset-control interface. Observation inputs are
// sampled in the 50 MHz top-level clock domain.
module pl_debug_uart #(
    parameter integer BAUD_DIV = 434,
    parameter integer FRAME_GAP_CYCLES = 5_000_000
)(
    input        clk,
    input        rst_n,
    input        ae350_rstn,
    input        ae350_pll_lock,
    input        ddr_pll_lock,
    input        ddr_calib,
    // Bridge readiness/quarantine telemetry taps (levels; 2-FF below).
    input        dbg_ddr_recover_event,
    input        dbg_ddr_ready_h2,
    input        dbg_ddr_blocked_h2,
    input        dbg_fe_quarantine,
    input        dbg_hreset_d2,
    input        trace_hold,
    output reg   txd
);
    localparam integer FRAME_BYTES = 16;
    reg calib_meta;
    reg calib_sync;
    reg ae350_pll_meta;
    reg ae350_pll_sync;
    reg ddr_pll_meta;
    reg ddr_pll_sync;
    reg ae350_rstn_d;
    reg calib_sync_d;
    reg [15:0] reset_release_count;
    reg [15:0] calib_rise_count;
    reg [15:0] calib_loss_count;
    reg [15:0] frame_sequence;
    reg trace_hold_meta;
    reg trace_hold_sync;
    // 2-FF synchronizers for the bridge taps (clk50m observes the async
    // ae350_ddr_clk / ddr3_memory_clk domains).
    reg dbg_rec_meta,  dbg_rec_sync;
    reg dbg_rdy_meta,  dbg_rdy_sync;
    reg dbg_blk_meta,  dbg_blk_sync;
    reg dbg_feq_meta,  dbg_feq_sync;
    reg dbg_hrd2_meta, dbg_hrd2_sync;
    // Sticky "ddr_recover_event since reset" snapshot.
    reg brg_rec_sticky;
    // Encoded live readiness/quarantine state:
    //   0 READY (rdy=1,blk=0,feq=0), 1 REARM (rdy=0,blk=0,feq=0),
    //   2 BLOCKED (rdy=0,blk=1,feq=0), 3 QUAR (rdy=0,blk=1,feq=1).
    reg [1:0] brg_state;

    always @(*) begin
        if (dbg_feq_sync)      brg_state = 2'd3;
        else if (dbg_blk_sync) brg_state = 2'd2;
        else if (dbg_rdy_sync) brg_state = 2'd0;
        else                   brg_state = 2'd1;
    end

    // Status byte shared by frame_mem[5] and the CRC so they cannot disagree.
    // [7]=recover_sticky [6]=hreset_d2 [5:4]=brg_state [3:0]=existing status.
    wire [7:0] status_byte = {brg_rec_sticky, dbg_hrd2_sync, brg_state,
                              calib_sync, ddr_pll_sync, ae350_pll_sync, ae350_rstn};
    reg [31:0] baud_count;
    reg [31:0] gap_count;
    reg [3:0] byte_index;
    reg [3:0] bit_index;
    reg [7:0] tx_byte;
    reg [7:0] frame_mem [0:FRAME_BYTES-1];
    reg busy;

    function [7:0] crc8_payload;
        input [111:0] payload;
        reg [7:0] crc;
        reg [7:0] value;
        integer byte_number;
        integer bit_number;
        begin
            crc = 8'h00;
            for (byte_number = 0; byte_number < 14; byte_number = byte_number + 1) begin
                value = payload[byte_number * 8 +: 8];
                for (bit_number = 0; bit_number < 8; bit_number = bit_number + 1) begin
                    if (crc[7] ^ value[7])
                        crc = {crc[6:0], 1'b0} ^ 8'h07;
                    else
                        crc = {crc[6:0], 1'b0};
                    value = {value[6:0], 1'b0};
                end
            end
            crc8_payload = crc;
        end
    endfunction

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            calib_meta       <= 1'b0;
            calib_sync       <= 1'b0;
            ae350_pll_meta   <= 1'b0;
            ae350_pll_sync   <= 1'b0;
            ddr_pll_meta     <= 1'b0;
            ddr_pll_sync     <= 1'b0;
            ae350_rstn_d     <= 1'b0;
            calib_sync_d     <= 1'b0;
            reset_release_count <= 16'd0;
            calib_rise_count <= 16'd0;
            calib_loss_count <= 16'd0;
            frame_sequence  <= 16'd0;
            trace_hold_meta <= 1'b0;
            trace_hold_sync <= 1'b0;
            dbg_rec_meta   <= 1'b0;
            dbg_rec_sync   <= 1'b0;
            dbg_rdy_meta   <= 1'b0;
            dbg_rdy_sync   <= 1'b0;
            dbg_blk_meta   <= 1'b0;
            dbg_blk_sync   <= 1'b0;
            dbg_feq_meta   <= 1'b0;
            dbg_feq_sync   <= 1'b0;
            dbg_hrd2_meta  <= 1'b0;
            dbg_hrd2_sync  <= 1'b0;
            brg_rec_sticky <= 1'b0;
            baud_count      <= 32'd0;
            gap_count       <= 32'd0;
            byte_index      <= 4'd0;
            bit_index       <= 4'd0;
            tx_byte         <= 8'd0;
            busy            <= 1'b0;
            txd             <= 1'b1;
        end else begin
            calib_meta   <= ddr_calib;
            calib_sync   <= calib_meta;
            ae350_pll_meta <= ae350_pll_lock;
            ae350_pll_sync <= ae350_pll_meta;
            ddr_pll_meta <= ddr_pll_lock;
            ddr_pll_sync <= ddr_pll_meta;
            ae350_rstn_d <= ae350_rstn;
            calib_sync_d <= calib_sync;
            trace_hold_meta <= trace_hold;
            trace_hold_sync <= trace_hold_meta;

            dbg_rec_meta   <= dbg_ddr_recover_event;
            dbg_rec_sync   <= dbg_rec_meta;
            dbg_rdy_meta   <= dbg_ddr_ready_h2;
            dbg_rdy_sync   <= dbg_rdy_meta;
            dbg_blk_meta   <= dbg_ddr_blocked_h2;
            dbg_blk_sync   <= dbg_blk_meta;
            dbg_feq_meta   <= dbg_fe_quarantine;
            dbg_feq_sync   <= dbg_feq_meta;
            dbg_hrd2_meta  <= dbg_hreset_d2;
            dbg_hrd2_sync  <= dbg_hrd2_meta;
            if (dbg_rec_sync)
                brg_rec_sticky <= 1'b1;

            if (!ae350_rstn_d && ae350_rstn && reset_release_count != 16'hffff)
                reset_release_count <= reset_release_count + 1'b1;
            if (!calib_sync_d && calib_sync && calib_rise_count != 16'hffff)
                calib_rise_count <= calib_rise_count + 1'b1;
            if (calib_sync_d && !calib_sync && calib_loss_count != 16'hffff)
                calib_loss_count <= calib_loss_count + 1'b1;

            if (!busy) begin
                txd <= 1'b1;
                if (trace_hold_sync) begin
                    gap_count <= 32'd0;
                end else if (gap_count == FRAME_GAP_CYCLES - 1) begin
                    gap_count <= 32'd0;
                    frame_sequence <= frame_sequence + 1'b1;
                    frame_mem[0] <= 8'h55;
                    frame_mem[1] <= 8'ha5;
                    frame_mem[2] <= 8'h50;
                    frame_mem[3] <= 8'h4c;
                    frame_mem[4] <= 8'h01;
                    frame_mem[5] <= status_byte;
                    frame_mem[6] <= calib_rise_count[7:0];
                    frame_mem[7] <= calib_rise_count[15:8];
                    frame_mem[8] <= calib_loss_count[7:0];
                    frame_mem[9] <= calib_loss_count[15:8];
                    frame_mem[10] <= frame_sequence[7:0];
                    frame_mem[11] <= frame_sequence[15:8];
                    frame_mem[12] <= reset_release_count[7:0];
                    frame_mem[13] <= reset_release_count[15:8];
                    frame_mem[14] <= crc8_payload({
                        reset_release_count[15:8], reset_release_count[7:0],
                        frame_sequence[15:8], frame_sequence[7:0],
                        calib_loss_count[15:8], calib_loss_count[7:0],
                        calib_rise_count[15:8], calib_rise_count[7:0],
                        status_byte,
                        8'h01, 8'h4c, 8'h50, 8'ha5, 8'h55
                    });
                    frame_mem[15] <= 8'ha5;
                    byte_index <= 4'd0;
                    bit_index <= 4'd0;
                    baud_count <= 32'd0;
                    tx_byte <= 8'h55;
                    txd <= 1'b0;
                    busy <= 1'b1;
                end else begin
                    gap_count <= gap_count + 1'b1;
                end
            end else if (trace_hold_sync) begin
                baud_count <= 32'd0;
                bit_index  <= 4'd0;
                byte_index <= 4'd0;
                gap_count  <= 32'd0;
                txd        <= 1'b1;
                busy       <= 1'b0;
            end else if (baud_count == BAUD_DIV - 1) begin
                baud_count <= 32'd0;
                if (bit_index == 4'd0) begin
                    txd <= tx_byte[0];
                    bit_index <= 4'd1;
                end else if (bit_index < 4'd8) begin
                    txd <= tx_byte[bit_index[2:0]];
                    bit_index <= bit_index + 1'b1;
                end else if (bit_index == 4'd8) begin
                    txd <= 1'b1;
                    bit_index <= 4'd9;
                end else if (byte_index == 4'd15) begin
                    txd <= 1'b1;
                    bit_index <= 4'd0;
                    byte_index <= 4'd0;
                    busy <= 1'b0;
                    gap_count <= 32'd0;
                end else begin
                    byte_index <= byte_index + 4'd1;
                    tx_byte <= frame_mem[byte_index + 4'd1];
                    txd <= 1'b0;
                    bit_index <= 4'd0;
                end
            end else begin
                baud_count <= baud_count + 1'b1;
            end
        end
    end
endmodule
