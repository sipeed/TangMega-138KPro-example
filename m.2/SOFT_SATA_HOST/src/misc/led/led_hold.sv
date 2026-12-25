// led_hold: display-only peak-hold for board LEDs.
//
// Passes raw through immediately on rise; on fall, holds the output high
// for ~2^27 clock cycles (~1 s at 125 MHz) before releasing.  Used in the
// SFP1 build so OOB trains (bursts/gaps at ms scale) show as a calm solid
// LED instead of a frightening tens-of-Hz flicker.  The held output still
// drops when energy really stops, just 1 s later.
//
// Display-only: never feed a detector, monitor, or telemetry input from
// the held output — those keep the raw signal.

module led_hold (
    input  wire clk,
    input  wire rst_n,
    input  wire raw,
    output reg  held
);

    reg [26:0] cnt;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            held <= 1'b0;
            cnt  <= 27'd0;
        end else if (raw) begin
            held <= 1'b1;
            cnt  <= 27'd0;
        end else if (cnt == 27'h7FFFFFF) begin
            held <= 1'b0;
        end else begin
            cnt <= cnt + 27'd1;
        end
    end

endmodule
