// MS5351 clock configuration over the shared SYS_TWI bus.
//
// SYS_TWI has two masters: this design and the dock's BL616. Both sit
// upstream of the 74HC4051 channel mux, so the bus is arbitrated by
// observation only (open-drain, no request lines). Two independent fault
// detectors therefore exist, and both latch into `sys_twi_conflict`:
//
//   scl_stuck_detected : SCL reads low for ~1 ms. The line is shorted, or
//                        a slave holds it far beyond any legal stretch.
//   scl_held (in-line) : we released SCL (pad hi-z) but it still reads low
//                        for ~82 us. The other master owns the bus.
//
// `sys_twi_conflict` is sticky; only rst_n clears it. It gates por_n so the
// design never starts while it does not own the bus.
//
// Two MS5351 devices are programmed in sequence, each behind its own mux
// channel (shared with the HDMI DDC pins of the same channel):
//   U2 = PLL1, 125 MHz differential + 16 MHz single-ended (usr_clk)
//   U1 = PLL0, 100 MHz differential
module ms5351_ctrl(
    input  clk,
    input  rst_n,
    inout  sda,
    inout  scl,
    output [2:0] twi_channel_sel,
    output ms5351_program_done,
    output sys_twi_conflict,
    output i2c_scl_released,
    output i2c_sda_released,
    input  wire        twi_channel_force_en,
    input  wire [2:0]  twi_channel_force
);

// 74HC4051 channel select for the two MS5351 devices (see dock schematic).
localparam [2:0] TWI_CH_MS5351_U1 = 3'b011;  // with DVI_A_DDC, U1/PLL0
localparam [2:0] TWI_CH_MS5351_U2 = 3'b100;  // with DVI_B_DDC, U2/PLL1

// Stuck-low threshold: SCL low for 0xC300 cycles = ~1 ms at 50 MHz.
localparam [15:0] SCL_STUCK_LEVEL = 16'hC300;
// Conflict window: released SCL held low for 0xFFF cycles = ~82 us at 50 MHz.
localparam [11:0] SCL_HELD_LIM    = 12'hFFF;

// Power-on settle: wait 0x3FF_0000 cycles (~1.3 s at 50 MHz) and a confirmed
// idle bus before touching the bus.
localparam [9:0]  POWER_ON_LEVEL  = 10'h3FF;
localparam [7:0]  TWI_IDLE_LEVEL  = 8'hFF;   // upper 8 bits of twi_idle_cycles

reg [25:0] power_on_cycles;
reg [9:0]  twi_idle_cycles;
reg        twi_idle_confirmed;
reg        power_on_settled;
reg [15:0] scl_stuck_cycles;
reg [11:0] scl_held_cycles;
reg        sys_twi_conflict_r;

wire twi_bus_idle      = sda & scl;
wire power_on_elapsed  = (power_on_cycles[25:16] == POWER_ON_LEVEL);
wire twi_idle_settled  = (twi_idle_cycles[9:2] == TWI_IDLE_LEVEL);
wire scl_stuck_detected = (scl_stuck_cycles[15:8] == SCL_STUCK_LEVEL[15:8]);

// Simple I2C master (see simple_iic); scl_o = 1 means "released / hi-z".
wire scl_o;
wire sda_o;
wire sda_i;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        power_on_cycles   <= 26'd0;
        twi_idle_cycles   <= 10'd0;
        twi_idle_confirmed <= 1'b0;
        power_on_settled  <= 1'b0;
        scl_stuck_cycles  <= 16'd0;
        scl_held_cycles   <= 12'd0;
        sys_twi_conflict_r <= 1'b0;
    end else begin
        power_on_cycles <= power_on_cycles + 1'b1;

        if (twi_bus_idle) begin
            if (twi_idle_cycles != 10'h3FF)
                twi_idle_cycles <= twi_idle_cycles + 1'b1;
            if (twi_idle_settled)
                twi_idle_confirmed <= 1'b1;
        end else begin
            twi_idle_cycles    <= 10'd0;
            twi_idle_confirmed <= 1'b0;
        end

        if (power_on_elapsed && twi_idle_confirmed)
            power_on_settled <= 1'b1;

        if (power_on_settled && !ms5351_program_done) begin
            // scl_stuck: the line never comes back up.
            if (scl == 1'b0) begin
                scl_stuck_cycles <= scl_stuck_cycles + 1'b1;
                if (scl_stuck_detected)
                    sys_twi_conflict_r <= 1'b1;
            end else begin
                scl_stuck_cycles <= 16'd0;
            end

            // scl_held: we let go, the other master keeps it low.
            if (!scl && scl_o) begin
                if (scl_held_cycles == SCL_HELD_LIM)
                    sys_twi_conflict_r <= 1'b1;
                else
                    scl_held_cycles <= scl_held_cycles + 1'b1;
            end else begin
                scl_held_cycles <= 12'd0;
            end
        end
    end
end

assign sys_twi_conflict = sys_twi_conflict_r;

// ---------------------------------------------------------------------------
// Sequential programming: U2 first, then U1, each behind its mux channel.
// ---------------------------------------------------------------------------
wire u2_program_done;
wire u1_program_done;
wire u2_prog_rst;
wire u1_prog_rst;

assign u2_prog_rst = rst_n & power_on_settled;
assign u1_prog_rst = rst_n & u2_program_done;
assign ms5351_program_done = u2_program_done & u1_program_done;

assign twi_channel_sel = twi_channel_force_en ? twi_channel_force :
                         !power_on_settled    ? TWI_CH_MS5351_U2 :
                         (u2_program_done     ? TWI_CH_MS5351_U1 : TWI_CH_MS5351_U2);

assign sda = sda_o ? 1'bz : 1'b0;
assign sda_i = sda;
assign scl = scl_o ? 1'bz : 1'b0;

// 1 = this design is not driving the line (pad released).
assign i2c_scl_released = scl_o;
assign i2c_sda_released = sda_o;

// ---------------------------------------------------------------------------
// Programmer bus: the two v5351 instances are mutually exclusive, so their
// requests are OR-muxed onto the single simple_iic master.
// ---------------------------------------------------------------------------
wire u2_wr_req;
wire [7:0] u2_wr_addr;
wire [7:0] u2_wr_data;
wire u2_wr_fin;
wire u2_wr_ack;

wire u2_rd_req;
wire [7:0] u2_rd_addr;
wire [7:0] u2_rd_data;
wire u2_rd_fin;
wire u2_rd_ack;

wire u1_wr_req;
wire [7:0] u1_wr_addr;
wire [7:0] u1_wr_data;
wire u1_wr_fin;
wire u1_wr_ack;

wire u1_rd_req;
wire [7:0] u1_rd_addr;
wire [7:0] u1_rd_data;
wire u1_rd_fin;
wire u1_rd_ack;

wire iic_wr_req;
wire [7:0] iic_wr_addr;
wire [7:0] iic_wr_data;
wire iic_wr_fin;
wire iic_wr_ack;

wire iic_rd_req;
wire [7:0] iic_rd_addr;
wire [7:0] iic_rd_data;
wire iic_rd_fin;
wire iic_rd_ack;

assign iic_wr_req  = u2_wr_req | u1_wr_req;
assign iic_wr_addr = u2_wr_req ? u2_wr_addr : u1_wr_addr;
assign iic_wr_data = u2_wr_req ? u2_wr_data : u1_wr_data;

assign iic_rd_req  = u2_rd_req | u1_rd_req;
assign iic_rd_addr = u2_rd_req ? u2_rd_addr : u1_rd_addr;

assign u2_wr_fin = iic_wr_fin;
assign u2_wr_ack = iic_wr_ack;
assign u1_wr_fin = iic_wr_fin;
assign u1_wr_ack = iic_wr_ack;

assign u2_rd_data = iic_rd_data;
assign u2_rd_fin  = iic_rd_fin;
assign u2_rd_ack  = iic_rd_ack;
assign u1_rd_data = iic_rd_data;
assign u1_rd_fin  = iic_rd_fin;
assign u1_rd_ack  = iic_rd_ack;

v5351_ssc #(
    .dif_out_en(1'b1),
    .sie_out_en(1'b1),
    .dif_freq(125_000_000),
    .sie_freq(16_000_000),
    // U2 spread-spectrum clock disabled for a clean 125 MHz Q1_REFCLK0.
    .ssc_en(1'b0)
) u5351_u2 (
    .clk(clk),
    .reset_n(u2_prog_rst),
    .program_done(u2_program_done),
    .wr_req(u2_wr_req),
    .wr_addr(u2_wr_addr),
    .wr_data(u2_wr_data),
    .wr_fin(u2_wr_fin),
    .wr_ack(u2_wr_ack),
    .rd_req(u2_rd_req),
    .rd_addr(u2_rd_addr),
    .rd_data(u2_rd_data),
    .rd_fin(u2_rd_fin),
    .rd_ack(u2_rd_ack)
);

v5351_ssc #(
    .dif_out_en(1'b1),
    .sie_out_en(1'b0),
    .dif_freq(100_000_000),
    .sie_freq(16_000_000),
    .ssc_en(1'b0)
) u5351_u1 (
    .clk(clk),
    .reset_n(u1_prog_rst),
    .program_done(u1_program_done),
    .wr_req(u1_wr_req),
    .wr_addr(u1_wr_addr),
    .wr_data(u1_wr_data),
    .wr_fin(u1_wr_fin),
    .wr_ack(u1_wr_ack),
    .rd_req(u1_rd_req),
    .rd_addr(u1_rd_addr),
    .rd_data(u1_rd_data),
    .rd_fin(u1_rd_fin),
    .rd_ack(u1_rd_ack)
);

simple_iic #(
    .clk_freq(50_000_000),
    .iic_freq(200_000)
) u_iic (
    .clk(clk),
    .reset_n(rst_n),
    .dev_addr(7'h60),
    .scl(scl_o),
    .sda(sda_o),
    .sda_in(sda_i),
    .wr_req(iic_wr_req),
    .wr_addr(iic_wr_addr),
    .wr_data(iic_wr_data),
    .wr_fin(iic_wr_fin),
    .wr_ack(iic_wr_ack),
    .rd_req(iic_rd_req),
    .rd_addr(iic_rd_addr),
    .rd_data(iic_rd_data),
    .rd_fin(iic_rd_fin),
    .rd_ack(iic_rd_ack)
);

endmodule
