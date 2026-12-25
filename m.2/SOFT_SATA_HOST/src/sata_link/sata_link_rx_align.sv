module sata_link_rx_align #(
    parameter          HOLD_GAP = 0
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        rx_valid,
    input  wire [87:0] rx_data,
    output reg  [31:0] d0,
    output reg  [31:0] d1,
    output reg  [3:0]  k0,
    output reg  [3:0]  k1,
    output reg  [3:0]  disp0,
    output reg  [3:0]  disp1,
    output reg  [3:0]  dec0,
    output reg  [3:0]  dec1,
    output reg         dword_valid,
    output reg  [2:0]  phase,
    output reg         phase_locked,
    output wire        align_hit
);

    localparam [7:0] CH_K285 = 8'hBC,
                     CH_D102 = 8'h4A,
                     CH_D273 = 8'h7B;

    wire [87:0] win;
    genvar gi;
    generate
        for (gi = 0; gi < 8; gi = gi + 1) begin : g_win
            assign win[11*gi +: 11] = {rx_data[80+gi],
                                       rx_data[10*gi + 9],
                                       rx_data[10*gi + 8],
                                       rx_data[10*gi +: 8]};
        end
    endgenerate

    reg  [87:0] hist;
    wire [164:0] hist_nxt = {win[76:0], hist};

    // Per-symbol classification hoists the byte comparisons out of the eight
    // phase comparators. Only the ranges used by phases 0..7 are declared.
    wire [7:0]   kh;
    wire [9:1]   dh;
    wire [10:3]  th;
    wire [10:0]  eh;
    genvar gs;
    generate
        for (gs = 0; gs < 8; gs = gs + 1) begin : g_kh
            assign kh[gs] =  hist_nxt[11*gs + 8]
                          && (hist_nxt[11*gs + 7 -: 8] == CH_K285);
        end
        for (gs = 1; gs < 10; gs = gs + 1) begin : g_dh
            assign dh[gs] = !hist_nxt[11*gs + 8]
                          && (hist_nxt[11*gs + 7 -: 8] == CH_D102);
        end
        for (gs = 3; gs < 11; gs = gs + 1) begin : g_th
            assign th[gs] = !hist_nxt[11*gs + 8]
                          && (hist_nxt[11*gs + 7 -: 8] == CH_D273);
        end
        for (gs = 0; gs < 11; gs = gs + 1) begin : g_eh
            assign eh[gs] = hist_nxt[11*gs + 10] | hist_nxt[11*gs + 9];
        end
    endgenerate

    wire [7:0] match;
    genvar gp;
    generate
        for (gp = 0; gp < 8; gp = gp + 1) begin : g_match
            assign match[gp] = kh[gp] && dh[gp+1] && dh[gp+2] && th[gp+3]
                             && !(eh[gp] | eh[gp+1] | eh[gp+2] | eh[gp+3]);
        end
    endgenerate

    // Flat balanced first-hit one-hot priority (lowest-numbered match wins).
    wire p01 = match[0] | match[1];
    wire p23 = match[2] | match[3];
    wire p45 = match[4] | match[5];
    wire p03 = p01 | p23;
    wire [7:0] hit_oh;
    assign hit_oh[0] = match[0];
    assign hit_oh[1] = match[1] & ~match[0];
    assign hit_oh[2] = match[2] & ~p01;
    assign hit_oh[3] = match[3] & ~(p01 | match[2]);
    assign hit_oh[4] = match[4] & ~p03;
    assign hit_oh[5] = match[5] & ~(p03 | match[4]);
    assign hit_oh[6] = match[6] & ~(p03 | p45);
    assign hit_oh[7] = match[7] & ~(p03 | p45 | match[6]);
    wire       hit = rx_valid && (|hit_oh);
    wire [2:0] hit_phase = {
        |hit_oh[7:4],
        hit_oh[2] | hit_oh[3] | hit_oh[6] | hit_oh[7],
        hit_oh[1] | hit_oh[3] | hit_oh[5] | hit_oh[7]
    };

    // Phase 0 and 4 are both dword boundaries.  A locked receiver must not
    // shift to the other boundary merely because a lone ALIGN lands in d1;
    // that would drop/reorder the following dword.  Only a true symbol-offset
    // change (or the initial lock) updates the output phase.
    wire same_dword_phase = (hit_phase[1:0] == phase[1:0]);
    wire select_hit_phase = hit && (!phase_locked || !same_dword_phase);
    wire [2:0] out_phase;
    assign out_phase[0] = select_hit_phase ? hit_phase[0] : phase[0];
    assign out_phase[1] = select_hit_phase ? hit_phase[1] : phase[1];
    assign out_phase[2] = select_hit_phase ? hit_phase[2] : phase[2];
    // Truncated three-stage barrel for H[11*phase +: 88], factored into
    // per-bit mux equations. Each history bit drives at most two mux
    // inputs, instead of up to eight taps.
    wire [120:0] win_a;
    wire [98:0]  win_b;
    wire [87:0]  window;
    genvar gb;
    generate
        for (gb = 0; gb < 121; gb = gb + 1) begin : g_wina
            assign win_a[gb] = out_phase[2] ? hist_nxt[44+gb]
                                            : hist_nxt[gb];
        end
        for (gb = 0; gb < 99; gb = gb + 1) begin : g_winb
            assign win_b[gb] = out_phase[1] ? win_a[22+gb] : win_a[gb];
        end
        for (gb = 0; gb < 88; gb = gb + 1) begin : g_window
            assign window[gb] = out_phase[0] ? win_b[11+gb] : win_b[gb];
        end
    endgenerate
    wire [10:0] s0 = window[10:0];
    wire [10:0] s1 = window[21:11];
    wire [10:0] s2 = window[32:22];
    wire [10:0] s3 = window[43:33];
    wire [10:0] s4 = window[54:44];
    wire [10:0] s5 = window[65:55];
    wire [10:0] s6 = window[76:66];
    wire [10:0] s7 = window[87:77];

    assign align_hit = hit;

    always @(posedge clk) begin
        if (!rst_n) begin
            hist         <= 88'b0;
            phase        <= 3'd0;
            phase_locked <= 1'b0;
            d0           <= 32'b0;
            d1           <= 32'b0;
            k0           <= 4'b0;
            k1           <= 4'b0;
            disp0        <= 4'b0;
            disp1        <= 4'b0;
            dec0         <= 4'b0;
            dec1         <= 4'b0;
            dword_valid  <= 1'b0;
        end else if (!rx_valid) begin
            dword_valid <= 1'b0;
            if (!HOLD_GAP) begin
                hist         <= 88'b0;
                phase        <= 3'd0;
                phase_locked <= 1'b0;
            end
        end else begin
            hist <= win;
            if (hit) begin
                if (!phase_locked || !same_dword_phase)
                    phase <= hit_phase;
                phase_locked <= 1'b1;
            end
            d0          <= {s3[7:0], s2[7:0], s1[7:0], s0[7:0]};
            d1          <= {s7[7:0], s6[7:0], s5[7:0], s4[7:0]};
            k0          <= {s3[8], s2[8], s1[8], s0[8]};
            k1          <= {s7[8], s6[8], s5[8], s4[8]};
            disp0       <= {s3[9], s2[9], s1[9], s0[9]};
            disp1       <= {s7[9], s6[9], s5[9], s4[9]};
            dec0        <= {s3[10], s2[10], s1[10], s0[10]};
            dec1        <= {s7[10], s6[10], s5[10], s4[10]};
            dword_valid <= phase_locked || hit;
        end
    end

endmodule
