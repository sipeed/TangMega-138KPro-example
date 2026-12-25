// sata_ready_done: ready/done indicator with active-low board LEDs.
//
//   ready_led = ~activity_seen    (sticky latch, stays on once alive)
//   done_led  = rst_n ? (system_ready ? breath_n : 1'b0) : 1'b1
//               reset -> off(1); released + not ready -> on(0);
//               released + ready -> breathing PWM (breath_n)
//
// Inputs:
//   alive_event  <- ms5351_program_done (clock tree alive)
//   system_ready <- full system ready
//   rst_n        <- por_n
//   clk          <- fabric clk (STEP_CYCLES chooses the breath rate;
//                   default assumes a 50 MHz clock)
module sata_ready_done #(
    parameter STEP_CYCLES = 100_000
) (
    input  wire clk,
    input  wire rst_n,
    input  wire alive_event,
    input  wire system_ready,
    output wire ready_led,
    output wire done_led
);

    // Sticky alive_event latch, 2FF-synced.
    reg act_sync1, act_sync2, activity_seen;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            act_sync1     <= 1'b0;
            act_sync2     <= 1'b0;
            activity_seen <= 1'b0;
        end else begin
            act_sync1 <= alive_event;
            act_sync2 <= act_sync1;
            if (act_sync2)
                activity_seen <= 1'b1;
        end
    end

    assign ready_led = ~activity_seen;
    assign done_led  = rst_n ? (system_ready ? breath_n : 1'b0) : 1'b1;

    // Breathing PWM generator.
    reg [9:0]  breath_duty;
    reg        breath_dir;
    reg [9:0]  pwm_cnt;
    reg [16:0] breath_step_cnt;
    wire       breath_n;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pwm_cnt         <= 10'd0;
            breath_duty     <= 10'd0;
            breath_dir      <= 1'b1;
            breath_step_cnt <= 17'd0;
        end else begin
            pwm_cnt <= (pwm_cnt == 10'd1023) ? 10'd0 : pwm_cnt + 1'b1;
            if (breath_step_cnt == STEP_CYCLES - 1) begin
                breath_step_cnt <= 17'd0;
                if (breath_dir) begin
                    if (breath_duty == 10'd1023)
                        breath_dir <= 1'b0;
                    else
                        breath_duty <= breath_duty + 1'b1;
                end else begin
                    if (breath_duty == 10'd0)
                        breath_dir <= 1'b1;
                    else
                        breath_duty <= breath_duty - 1'b1;
                end
            end else begin
                breath_step_cnt <= breath_step_cnt + 1'b1;
            end
        end
    end

    // Active-low PWM; lit fraction = duty/1024.
    assign breath_n = (pwm_cnt < breath_duty) ? 1'b0 : 1'b1;

endmodule
