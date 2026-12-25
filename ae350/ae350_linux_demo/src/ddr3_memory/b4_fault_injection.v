// Fault injection for timeout and calibration-loss characterization
// (injection-only, behavior-neutral when disabled).
//
// The module is a passive tap of the same SoC-to-bridge AHB signals as
// ahb_trace_monitor: a beat is accepted when hready is high and htrans[1] is
// set. The module never drives a bus signal and never stalls the bus.
//
// A store to INJ_CTRL_ADDR opens a bounded decode window (CTRL_WINDOW_CYCLES)
// and uses the first HWDATA word in that window whose upper 24 bits equal
// INJ_MAGIC, so the control word is captured in whichever cycle this master
// presents the write data phase. The low nibble selects one command:
//
//   0x42345000  disable: clear every armed and active injection
//   0x42345001  block the next directed read's native command fire
//   0x42345002  drop the next directed read's response event
//   0x42345003  hold DDR3_RSTN low for HOLD_LIMIT cycles, then release
//
// Any other command nibble is ignored. The block and drop one-shots become
// active when the first read at INJ_DIRECTED_ADDR is accepted after arming,
// and clear when the bridge reports consumption through a toggle
// acknowledgement. Any DDR-side reset epoch clears them as well. The reset
// hold runs its bounded counter and clears; the hold counter is exempt from
// that clear because it drives the reset. Every output is neutral while
// disabled, and every register resets disabled. INJ_CTRL_ADDR must be word
// aligned, because the control word is taken from the low 32 HWDATA bits.

module b4_fault_injection #(
    parameter [31:0] INJ_CTRL_ADDR     = 32'h0400ffc0,
    parameter [31:0] INJ_DIRECTED_ADDR = 32'h04000000,
    parameter [23:0] INJ_MAGIC         = 24'h423450,
    parameter [20:0] INJ_HOLD_CYCLES   = 21'd100_000,
    parameter integer INJ_ENABLE       = 1
)(
    input  wire        clk,
    input  wire        rst_n,
    input  wire        ddr_rst_n,
    input  wire [31:0] haddr,
    input  wire [2:0]  hsize,
    input  wire [1:0]  htrans,
    input  wire        hwrite,
    input  wire        hready,
    input  wire [63:0] hwdata,
    input  wire        block_consume_tgl,
    input  wire        drop_consume_tgl,
    output wire        block_cmd,
    output wire        drop_resp,
    output wire        hold_ddr3_rstn
);
    localparam [3:0]  CMD_OFF   = 4'h0;
    localparam [3:0]  CMD_BLOCK = 4'h1;
    localparam [3:0]  CMD_DROP  = 4'h2;
    localparam [3:0]  CMD_HOLD  = 4'h3;
    localparam [3:0]  CTRL_WINDOW_CYCLES = 4'd8;
    localparam [20:0] HOLD_LIMIT =
        (INJ_HOLD_CYCLES < 21'd2) ? 21'd2 : INJ_HOLD_CYCLES;

    wire accept       = hready && htrans[1];
    wire ctrl_hit     = INJ_ENABLE && accept && hwrite &&
                        (haddr == INJ_CTRL_ADDR) &&
                        ((hsize == 3'd2) || (hsize == 3'd3));
    wire directed_hit = INJ_ENABLE && accept && !hwrite &&
                        (haddr == INJ_DIRECTED_ADDR);
    wire ctrl_word    = (hwdata[31:8] == INJ_MAGIC);

    reg [3:0]  ctrl_window;
    reg        block_armed;
    reg        drop_armed;
    reg        block_active;
    reg        drop_active;
    reg [20:0] hold_count;
    reg        hold_active;
    reg        block_tgl1;
    reg        block_tgl2;
    reg        block_tgl_seen;
    reg        drop_tgl1;
    reg        drop_tgl2;
    reg        drop_tgl_seen;

    assign block_cmd      = INJ_ENABLE && block_active;
    assign drop_resp      = INJ_ENABLE && drop_active;
    assign hold_ddr3_rstn = INJ_ENABLE && hold_active;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ctrl_window    <= 4'd0;
            block_armed    <= 1'b0;
            drop_armed     <= 1'b0;
            block_active   <= 1'b0;
            drop_active    <= 1'b0;
            hold_count     <= 21'd0;
            hold_active    <= 1'b0;
            block_tgl1     <= 1'b0;
            block_tgl2     <= 1'b0;
            block_tgl_seen <= 1'b0;
            drop_tgl1      <= 1'b0;
            drop_tgl2      <= 1'b0;
            drop_tgl_seen  <= 1'b0;
        end else begin
            // A DDR-side reset (including the injected hold itself) clears the
            // block/drop state so no stale gate can outlive the bridge epoch.
            // The hold counter is exempt because it drives that reset.
            if (!ddr_rst_n) begin
                block_armed  <= 1'b0;
                drop_armed   <= 1'b0;
                block_active <= 1'b0;
                drop_active  <= 1'b0;
            end

            // One-shot consumption from the DDR-side bridge.
            block_tgl1 <= block_consume_tgl;
            block_tgl2 <= block_tgl1;
            if (block_tgl2 != block_tgl_seen) begin
                block_tgl_seen <= block_tgl2;
                block_active   <= 1'b0;
            end

            drop_tgl1 <= drop_consume_tgl;
            drop_tgl2 <= drop_tgl1;
            if (drop_tgl2 != drop_tgl_seen) begin
                drop_tgl_seen <= drop_tgl2;
                drop_active   <= 1'b0;
            end

            // The first read of the directed address turns the armed one-shot
            // into the active injection.
            if (directed_hit) begin
                if (block_armed) begin
                    block_active <= 1'b1;
                    block_armed  <= 1'b0;
                end
                if (drop_armed) begin
                    drop_active <= 1'b1;
                    drop_armed  <= 1'b0;
                end
            end

            // Bounded reset hold.
            if (hold_active) begin
                if (hold_count == HOLD_LIMIT - 21'd1)
                    hold_active <= 1'b0;
                else
                    hold_count  <= hold_count + 21'd1;
            end

            // Control store decode window. The first magic word inside the
            // window is one command; it takes priority over a hold that
            // completes in the same cycle.
            if ((ctrl_hit || (ctrl_window != 4'd0)) && ctrl_word) begin
                ctrl_window <= 4'd0;
                case (hwdata[3:0])
                    CMD_BLOCK: begin
                        block_armed <= 1'b1;
                        drop_armed  <= 1'b0;
                    end
                    CMD_DROP: begin
                        drop_armed  <= 1'b1;
                        block_armed <= 1'b0;
                    end
                    CMD_HOLD: begin
                        block_armed <= 1'b0;
                        drop_armed  <= 1'b0;
                        hold_count  <= 21'd0;
                        hold_active <= 1'b1;
                    end
                    CMD_OFF: begin
                        block_armed  <= 1'b0;
                        drop_armed   <= 1'b0;
                        block_active <= 1'b0;
                        drop_active  <= 1'b0;
                        hold_active  <= 1'b0;
                    end
                    default: begin
                    end
                endcase
            end else if (ctrl_hit) begin
                ctrl_window <= CTRL_WINDOW_CYCLES;
            end else if (ctrl_window != 4'd0) begin
                ctrl_window <= ctrl_window - 4'd1;
            end
        end
    end
endmodule
