// RX dword capture for the Step C follow-up question: what does the device
// actually send after the R_OK that closes one of our frames? The window is
// where a DMA Setup FIS must appear. Read-only: it never drives the link,
// engine, or probe.
//
// Trigger: single-shot on the engine tx_fis_done strobe (rx_word_clk, engine
// T_WAIT rx_rok = device R_OK closing OUR frame) OR on an SOF primitive in
// the current input word after the P1 arm (console K-request pulse). The SOF
// trigger waits for the response start; idle before it is not stored. The RX
// word is registered once; the word concurrent with the trigger is processed
// by the first capture cycle and becomes entry 0 when it is not all-SYNC (if
// it is all-SYNC it is compressed into the first entry's gap, +2). From then on,
// every 2-dword RX word whose dwords are not both P_SYNC becomes one entry
// (one entry per clock, keeps up with the line rate); SYNC-only words are
// compressed into a per-entry gap counter (saturating 16-bit, dword units)
// and a global sync total (saturating 32-bit).
//
// Entry i (3 parallel arrays, 512 entries):
//   A[i] = {k1[3:0], k0[3:0], sync_gap[15:0]}
//   B[i] = d0 raw (wire dword)
//   C[i] = d1 raw (wire dword)
// A burst is captured word-for-word; the idle gaps between bursts are the
// gap fields. Storage is decoder-independent raw wire data (revision 2):
// the reading descrambles an SOF-anchored frame payload offline with the
// standard SATA scrambler model. The word concurrent with the trigger
// sampling edge is stored as entry 0 (gap 0) when non-SYNC, otherwise
// gap +2; acquisition continues with the following word. Freeze is sticky on depth (512) or capture timeout
// (2^20 word-clock cycles from the trigger), cleared only by the link-domain
// reset (por/program/link r).
//
// Status: 8 Gray-coded bytes dbg_cap_gray[63:0]:
//   [7:0]   0 (reserved)
//   [15:8]  flags {3'b0, depth, timeout, done, capturing, waiting}
//   [23:16] entry count [7:0]
//   [31:24] entry count [15:8]
//   [63:32] sync total, dwords (saturating)
// Page readback: page p -> 6 registered words = entries 2p, 2p+1 in order
// A,B,C,A,B,C.

module sata_link_capture #(
    parameter ENTRY_AW = 9,          // 512 entries
    parameter TO_AW    = 20          // capture timeout, word-clock cycles
) (
    input  wire        clk,          // rx_word_clk
    input  wire        rst_n,

    input  wire        dword_valid,
    input  wire [31:0] d0,
    input  wire [31:0] d1,
    input  wire [3:0]  k0,
    input  wire [3:0]  k1,
    input  wire [3:0]  disp0,
    input  wire [3:0]  disp1,
    input  wire [3:0]  dec0,
    input  wire [3:0]  dec1,

    input  wire        trig,         // engine tx_fis_done strobe
    input  wire        arm,          // P1: K-request pulse; enables SOF trigger

    input  wire [7:0]  page,         // dump page (rx_word_clk domain, CDC'd)
    input  wire        req,          // request toggle (re-read even same page)
    output reg  [31:0] dump0,
    output reg  [31:0] dump1,
    output reg  [31:0] dump2,
    output reg  [31:0] dump3,
    output reg  [31:0] dump4,
    output reg  [31:0] dump5,

    output wire [63:0] dbg_cap_gray
);

    localparam [2:0] S_WAIT = 3'd0,   // armed, waiting for trigger
                     S_CAP  = 3'd1,   // capturing
                     S_DONE = 3'd2;   // frozen

    localparam [7:0] FLAG_WAIT  = 8'h01,
                     FLAG_CAP   = 8'h02,
                     FLAG_DONE  = 8'h04,
                     FLAG_TO    = 8'h08,
                     FLAG_DEPTH = 8'h10;

    function [7:0] bin2gray8;
        input [7:0] b;
        begin
            bin2gray8 = b ^ (b >> 1);
        end
    endfunction

    // ------------------------------------------------------------------
    // Input pipeline: register the RX word once. The primitive decoders
    // and the entry RAM write work from flops, not from the align-bank
    // output directly (the direct path degraded the whole rx_pcs_clk
    // domain in PnR). The trigger word is loaded on the trigger edge and
    // processed by the first S_CAP cycle, so it is entry 0.
    // ------------------------------------------------------------------
    reg        p_valid;
    reg [31:0] p_d0, p_d1;
    reg [3:0]  p_k0, p_k1, p_disp0, p_disp1, p_dec0, p_dec1;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            p_valid <= 1'b0;
            p_d0    <= 32'd0;
            p_d1    <= 32'd0;
            p_k0    <= 4'd0;
            p_k1    <= 4'd0;
            p_disp0 <= 4'd0;
            p_disp1 <= 4'd0;
            p_dec0  <= 4'd0;
            p_dec1  <= 4'd0;
        end else begin
            p_valid <= dword_valid;
            p_d0    <= d0;
            p_d1    <= d1;
            p_k0    <= k0;
            p_k1    <= k1;
            p_disp0 <= disp0;
            p_disp1 <= disp1;
            p_dec0  <= dec0;
            p_dec1  <= dec1;
        end
    end

    // ------------------------------------------------------------------
    // direct SYNC predicate of both registered dwords (exact match of the
    // primitive decoder's clean {4'b0001, 32'hB5B5957C} case)
    // ------------------------------------------------------------------
    wire p_clean0  = ~(|(p_disp0 | p_dec0));
    wire p_clean1  = ~(|(p_disp1 | p_dec1));
    wire p_is_sync0 = p_clean0 && (p_k0 == 4'b0001) && (p_d0 == 32'hB5B5957C);
    wire p_is_sync1 = p_clean1 && (p_k1 == 4'b0001) && (p_d1 == 32'hB5B5957C);

    // ------------------------------------------------------------------
    // capture core
    // ------------------------------------------------------------------
    localparam [9:0] ENTRIES = 1 << ENTRY_AW;   // 512

    reg [2:0]  state;
    reg        armed;
    reg [15:0] sync_gap;      // pending SYNC gap, dwords, saturating
    reg [31:0] sync_total;    // all SYNC dwords since trigger, saturating
    reg [9:0]  widx;          // next entry index (0..512; 512 = full)
    reg [TO_AW-1:0] toc;      // capture timeout counter

    wire all_sync = p_valid && p_is_sync0 && p_is_sync1;
    wire word_evt = p_valid && !(p_is_sync0 && p_is_sync1);
    // P1 response-start trigger: a clean SOF primitive in the current input
    // word, only after the K-request arm. Use the raw input (not p_*) so the
    // trigger word is the one loaded into the pipeline on the trigger edge.
    wire clean0 = ~(|disp0) & ~(|dec0);
    wire clean1 = ~(|disp1) & ~(|dec1);
    wire sof_in = dword_valid &&
                  (((k0 == 4'b0001) && clean0 && (d0 == 32'h3737B57C)) ||
                   ((k1 == 4'b0001) && clean1 && (d1 == 32'h3737B57C)));
    wire cap_start = trig | (armed && sof_in);
    /* verilator lint_off CMPCONST */
    wire entry_full = (widx >= ENTRIES);
    /* verilator lint_on CMPCONST */

    function [31:0] sat32_add2;
        input [31:0] v;
        begin
            sat32_add2 = (v > 32'hfffffffd) ? 32'hffffffff : v + 32'd2;
        end
    endfunction
    function [15:0] sat16_add2;
        input [15:0] v;
        begin
            sat16_add2 = (v[15:1] == 15'h7fff) ? 16'hffff : v + 16'd2;
        end
    endfunction

    // 512x32 arrays infer as distributed RAM (SSRAM) on this device; the
    // input pipeline keeps the RAM write data/address on flops.
    reg [31:0] mem_a [0:ENTRIES-1];
    reg [31:0] mem_b [0:ENTRIES-1];
    reg [31:0] mem_c [0:ENTRIES-1];

    wire wr = (state == S_CAP) && word_evt && !entry_full;

    // R5: local capture write pipeline stage.  The RAM write port is driven
    // from flops only (wq_*), never from the decode/state/sync_gap cone.
    // Entry order and the per-entry gap value are unchanged; only the RAM
    // write happens one cycle after the entry is accepted.
    reg        wq_valid;
    reg [8:0]  wq_addr;
    reg [31:0] wq_a, wq_b, wq_c;

    always @(posedge clk) begin
        if (wq_valid) begin
            mem_a[wq_addr] <= wq_a;
            mem_b[wq_addr] <= wq_b;
            mem_c[wq_addr] <= wq_c;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wq_valid <= 1'b0;
            wq_addr  <= 9'd0;
            wq_a     <= 32'd0;
            wq_b     <= 32'd0;
            wq_c     <= 32'd0;
        end else begin
            wq_valid <= wr;
            // R8: capture the address unconditionally.  The RAM write is
            // gated by the registered wq_valid, so when a write happens the
            // address still corresponds to the accepted entry.  This removes
            // the deep wr/p_d0 decode from the replicated wq_addr CE.
            wq_addr <= widx[8:0];
            if (wr) begin
                wq_a    <= {8'b0, p_k1, p_k0, sync_gap};
                wq_b    <= p_d0;
                wq_c    <= p_d1;
            end
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state      <= S_WAIT;
            armed      <= 1'b0;
            sync_gap   <= 16'd0;
            sync_total <= 32'd0;
            widx       <= 10'd0;
            toc        <= {TO_AW{1'b0}};
        end else begin
            if (arm)
                armed <= 1'b1;
            case (state)
                S_WAIT: begin
                    if (cap_start) begin
                        state      <= S_CAP;
                        sync_gap   <= 16'd0;
                        sync_total <= 32'd0;
                        widx       <= 10'd0;
                        toc        <= {TO_AW{1'b0}};
                    end
                end
                S_CAP: begin
                    // hold toc at its max on the freeze cycle so the DONE|TO
                    // status arm survives the wrap
                    if (toc == {TO_AW{1'b1}}) begin
                        state <= S_DONE;
                    end else begin
                        toc <= toc + 1'b1;
                        if (entry_full)
                            state <= S_DONE;
                    end
                    if (all_sync) begin
                        sync_gap   <= sat16_add2(sync_gap);
                        sync_total <= sat32_add2(sync_total);
                    end else if (wr) begin
                        sync_gap    <= 16'd0;
                        widx        <= widx + 1'b1;
                    end
                end
                default: state <= state;
            endcase
        end
    end

    // ------------------------------------------------------------------
    // status snapshot (Gray-coded bytes)
    // ------------------------------------------------------------------
    wire [7:0] flags_now =
        (state == S_WAIT) ? FLAG_WAIT :
        (state == S_CAP)  ? FLAG_CAP  :
        (toc == {TO_AW{1'b1}}) ? (FLAG_DONE | FLAG_TO) :
        entry_full ? (FLAG_DONE | FLAG_DEPTH) : FLAG_DONE;

    reg [7:0]  flags_q;
    reg [15:0] cnt_q;
    reg [31:0] sync_q;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            flags_q <= FLAG_WAIT;
            cnt_q   <= 16'd0;
            sync_q  <= 32'd0;
        end else begin
            flags_q <= flags_now;
            cnt_q   <= {6'b0, widx};
            sync_q  <= sync_total;
        end
    end

    assign dbg_cap_gray = {bin2gray8(sync_q[31:24]), bin2gray8(sync_q[23:16]),
                           bin2gray8(sync_q[15:8]),  bin2gray8(sync_q[7:0]),
                           bin2gray8(cnt_q[15:8]),   bin2gray8(cnt_q[7:0]),
                           bin2gray8(flags_q),       8'h00};

    // ------------------------------------------------------------------
    // dump page readback: page p -> entries 2p, 2p+1 as A,B,C,A,B,C
    // ------------------------------------------------------------------
    reg [7:0] page_prev;
    reg       req_prev;
    reg [8:0] rd_eidx;
    reg [2:0] rd_fill;      // 1..6 read phases, 0 idle

    wire rd_go = (page != page_prev) || (req != req_prev);
    wire [8:0] rd_base = {page[7:0], 1'b0};   // entry 2p (256 pages)

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            page_prev <= 8'hff;   // sentinel: first page-0 request must read
            req_prev  <= 1'b0;
            rd_eidx   <= 9'd0;
            rd_fill   <= 3'd0;
            // dump0..dump5 have no reset (the page_prev sentinel below
            // triggers a full page read right after reset, so they are
            // loaded before any i-line can display them; fabric FFs power
            // up zero). This keeps the read path a plain registered RAM
            // read for inference.
        end else if (rd_go) begin
            page_prev <= page;
            req_prev  <= req;
            rd_eidx   <= rd_base;
            rd_fill   <= 3'd1;
        end else if (rd_fill != 3'd0) begin
            case (rd_fill)
                3'd1: begin dump0 <= mem_a[rd_eidx]; rd_fill <= 3'd2; end
                3'd2: begin dump1 <= mem_b[rd_eidx]; rd_fill <= 3'd3; end
                3'd3: begin dump2 <= mem_c[rd_eidx]; rd_eidx <= rd_eidx + 1'b1; rd_fill <= 3'd4; end
                3'd4: begin dump3 <= mem_a[rd_eidx]; rd_fill <= 3'd5; end
                3'd5: begin dump4 <= mem_b[rd_eidx]; rd_fill <= 3'd6; end
                default: begin dump5 <= mem_c[rd_eidx]; rd_fill <= 3'd0; end
            endcase
        end
    end

endmodule
