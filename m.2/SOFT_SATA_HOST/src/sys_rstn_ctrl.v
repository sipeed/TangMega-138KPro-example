// System reset policy (SLogic sys_rstn_ctrl role).
//
// The design may only leave reset when:
//   key0                 : the board reset key is released
//   ms5351_program_done  : both clock chips are programmed
//   !sys_twi_conflict    : the shared SYS_TWI bus is not held by BL616
//   sata_rst_n           : console-requested SATA-only restart is not active
//
// A short release delay lets the MS5351 outputs settle before the GTR12 CMU
// and the fabric logic leave reset.  Without it a cold power-up can start
// the GTR12 CMU on a still-settling reference and leave the DRP/rate clock
// stopped; a console `r` reset then recovers it.
module sys_rstn_ctrl #(
    parameter integer CLK_HZ    = 50_000_000,
    parameter integer HOLD_MS   = 10
) (
    input  wire clk,
    input  wire key0,
    input  wire ms5351_program_done,
    input  wire sys_twi_conflict,
    input  wire sata_rst_n,
    output wire por_n
);

    localparam integer HOLD_CYCLES = (CLK_HZ / 1000) * HOLD_MS;

    wire release_req = key0 & ms5351_program_done & ~sys_twi_conflict & sata_rst_n;

    reg [19:0] hold_cnt;
    reg        por_n_r;

    always @(posedge clk or negedge release_req) begin
        if (!release_req) begin
            hold_cnt <= 20'd0;
            por_n_r  <= 1'b0;
        end else if (!por_n_r) begin
            if (hold_cnt >= HOLD_CYCLES - 1)
                por_n_r <= 1'b1;
            else
                hold_cnt <= hold_cnt + 20'd1;
        end
    end

    assign por_n = por_n_r;

endmodule
