// Clock-domain crossing helpers used by the SATA host.
//
// Both modules are deliberately small and single-purpose so the CDC
// discipline is visible at the instantiation site instead of being spread
// over ad-hoc synchronizer chains:
//
//   sata_cdc_pulse : single-cycle pulse in the source domain -> single-cycle
//                    pulse in the destination domain (toggle handshake).
//   sata_cdc_level : multi-bit quasi-static level -> 2FF synchronized level.
//                    Use only for levels that are stable for many
//                    destination cycles (status, mode, control).
//
// Both resets are asynchronous-assert / synchronous-release by convention;
// tie dst_rst_n to a reset that is already synchronized to dst_clk.

module sata_cdc_pulse (
    input  wire src_clk,
    input  wire src_rst_n,
    input  wire src_pulse,
    input  wire dst_clk,
    input  wire dst_rst_n,
    output wire dst_pulse
);

    reg src_toggle;

    always @(posedge src_clk or negedge src_rst_n) begin
        if (!src_rst_n)
            src_toggle <= 1'b0;
        else if (src_pulse)
            src_toggle <= ~src_toggle;
    end

    // Three stages: two for metastability, the third to edge-detect.
    reg [2:0] dst_sync;

    always @(posedge dst_clk or negedge dst_rst_n) begin
        if (!dst_rst_n)
            dst_sync <= 3'b000;
        else
            dst_sync <= {dst_sync[1:0], src_toggle};
    end

    assign dst_pulse = dst_sync[1] ^ dst_sync[2];

endmodule


module sata_cdc_level #(
    parameter integer WIDTH = 1
) (
    input  wire             dst_clk,
    input  wire             dst_rst_n,
    input  wire [WIDTH-1:0] src_level,
    output wire [WIDTH-1:0] dst_level
);

    reg [WIDTH-1:0] meta;
    reg [WIDTH-1:0] sync;

    always @(posedge dst_clk or negedge dst_rst_n) begin
        if (!dst_rst_n) begin
            meta <= {WIDTH{1'b0}};
            sync <= {WIDTH{1'b0}};
        end else begin
            meta <= src_level;
            sync <= meta;
        end
    end

    assign dst_level = sync;

endmodule
