// sata_link_tx: SATA link transmitter (TX word clock domain).
//
// Enabled at the HP6 -> HP7 transition. Before hp7_done the TX emits one
// standard ALIGNp dword per accepted cycle:
//   K28.5, D10.2, D10.2, D27.3 (symbols 0..3), repeated at 4..7.
// After hp7_done the TX emits SYNCP:
//   K28.3, D21.4, D21.5, D21.5 (symbols 0..3), repeated at 4..7.
// hp8_ready latches after the first accepted SYNCP word. tx_full holds the
// word; stall_cnt counts those held cycles.
// Console test modes are test-only: mode 1 ALIGNp, modes 2/3 the legacy
// K-last probe.
// word_tgl flips on every accepted write so the control domain can prove the
// link is still handing words to the PHY FIFO.

module sata_link_tx #(
    parameter [9:0] K285 = {1'b0, 1'b1, 8'hBC},
    parameter [9:0] D102 = {1'b0, 1'b0, 8'h4A},
    parameter [9:0] D273 = {1'b0, 1'b0, 8'h7B},
    parameter [9:0] K283 = {1'b0, 1'b1, 8'h7C},
    parameter [9:0] D214 = {1'b0, 1'b0, 8'h95},
    parameter [9:0] D215 = {1'b0, 1'b0, 8'hB5}
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        enable,
    input  wire        hp7_done,
    input  wire        tx_full,
    input  wire [1:0]  test_mode,
    output reg  [79:0] tx_data,
    output reg         tx_wren,
    output wire [1:0]  state,
    output reg  [7:0]  stall_cnt,
    output wire [7:0]  stall_gray,
    output reg         word_tgl,
    output reg         hp8_ready
);

    // Symbol 0 = bits [9:0] (the console's 10-bit form).
    localparam [79:0] ALIGNP = {D273, D102, D102, K285,
                                D273, D102, D102, K285};
    localparam [79:0] SYNCP  = {D215, D215, D214, K283,
                                D215, D215, D214, K283};

    // Legacy console probe: K-last, K28.5 + 3xD10.2 (old tx_align_p).
    localparam [79:0] LEGACY_PROBE = {K285, D102, D102, D102,
                                      K285, D102, D102, D102};

    localparam [1:0] ST_IDLE  = 2'd0,
                     ST_ALIGN = 2'd1,
                     ST_TEST  = 2'd2,
                     ST_SYNC  = 2'd3;

    reg [1:0] st;
    assign state = st;

    wire        test_en = (test_mode != 2'd0);
    wire [79:0] test_word = (test_mode == 2'd1) ? ALIGNP : LEGACY_PROBE;
    wire [79:0] auto_word = hp7_done ? SYNCP : ALIGNP;
    wire        want = test_en ? 1'b1 : (st == ST_ALIGN) || (st == ST_SYNC);
    wire        accept = want & ~tx_full;

    always @(posedge clk) begin
        if (!rst_n) begin
            st        <= ST_IDLE;
            tx_data   <= {80{1'b0}};
            tx_wren   <= 1'b0;
            stall_cnt <= 8'd0;
            word_tgl  <= 1'b0;
            hp8_ready <= 1'b0;
        end else begin
            tx_wren <= accept;

            if (test_en) begin
                st      <= ST_TEST;
                tx_data <= test_word;
            end else begin
                st      <= !enable ? ST_IDLE : (hp7_done ? ST_SYNC : ST_ALIGN);
                tx_data <= auto_word;
            end

            if (accept) begin
                word_tgl <= ~word_tgl;
                if (!test_en && (st == ST_SYNC) && hp7_done)
                    hp8_ready <= 1'b1;
            end

            if (!enable)
                hp8_ready <= 1'b0;

            if ((st == ST_ALIGN || st == ST_SYNC) && tx_full
                && stall_cnt != 8'hFF)
                stall_cnt <= stall_cnt + 8'd1;
        end
    end

    assign stall_gray = stall_cnt ^ (stall_cnt >> 1);

endmodule
