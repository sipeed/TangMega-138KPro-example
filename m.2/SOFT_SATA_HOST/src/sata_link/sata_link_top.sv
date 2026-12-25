// sata_link_top: SATA link wrapper.
//
// Domains:
//   tx_clk  = TX word clock (primitive TX, TX async-FIFO egress)
//   rx_clk  = RX word clock (primitive RX, frame engine)
//   ctl_clk = oob_clk 125 MHz (status / HP7 accept / debug snapshot)
//
// The primitive TX/RX owns HP6/HP7/HP8 acquisition. After HP7 the frame
// engine drives the TX seam through an 80-bit async FIFO; the engine itself
// runs on rx_clk so the native PHY RX stream needs no fabric CDC.
//
// FIS ports are in the engine/RX word clock. top.v drives TX FIS from the
// identify probe and supplies tx_fis_abort from the probe's abort state or
// the link-falling restart pulse.
//
// dbg_link[31:0] (ctl domain):
//   [31:29] engine tstate  [28] sync_seen       [27:20] align_cnt
//   [19:17] engine rstate  [16] engine error    [15:8]  stall_cnt
//   [7]     TX activity    [6:2] rate_class     [1]     hp7_seen
//   [0]     hp8_seen
// link_state remains the primitive RX state (0..4), not the engine state.
//
// TX activity is the engine write toggle after HP7 and the primitive write
// toggle before HP7, 2FF into ctl and edge-stretched.

module sata_link_top #(
    parameter integer STRETCH_BITS = 16,
    parameter integer TX_FIFO_AW   = 6,
    parameter         CAP_TRIG_R_OK = 1'b1,
    parameter         CAP_SOF_ARM   = 1'b0,
    parameter integer HBA_RX_VALIDATE_EN = 0
) (
    input  wire        tx_clk,
    input  wire        rx_clk,
    input  wire        ctl_clk,
    input  wire        por_n,
    input  wire        rok_clear,

    input  wire        rate_done,      // drp
    input  wire        rate_error,     // drp
    input  wire [4:0]  rate_class,     // drp = u_mon_tx.delta[13:9]
    input  wire        link_rx_enable, // drp/ctl: HP6 RX enable
    input  wire        link_tx_enable, // drp/ctl: HP7 TX enable
    input  wire        hp7_accept,     // ctl: HP7 low-seen-qualified
    input  wire        hp7_clear,      // ctl: one-cycle fresh-attempt clear
    input  wire        align_clear,    // ctl: one-cycle link-align clear
    input  wire        link_rst_busy,  // ctl: source-side reset-busy status
    input  wire        link_rx_elecidle, // ctl: source-side electrical idle
    input  wire        link_hp6_accept_flush, // ctl: source-side pending flush
    input  wire [1:0]  test_mode,      // console 50 MHz
    input  wire        tx_full,
    input  wire [87:0] rx_data,
    input  wire        rx_valid,

    input  wire        tx_fis_valid,
    input  wire [31:0] tx_fis_data,
    input  wire        tx_fis_last,
    input  wire        tx_fis_abort,
    output wire        tx_fis_ready,
    output wire        tx_fis_done,
    output wire        tx_fis_err,
    output wire        rx_fis_valid,
    output wire [63:0] rx_fis_data,
    output wire [1:0]  rx_fis_valid_mask,
    output wire        rx_fis_last,
    output wire        rx_fis_err,
    input  wire        rx_fis_ready,
    output wire [7:0]  rx_fis_type,
    input  wire        rx_fis_type_ok,

    output wire [79:0] tx_data,
    output wire        tx_wren,
    output wire        align_locked,   // ctl domain
    output wire        link_hp7_done,  // ctl domain, to PHY
    output wire        link_hp8_ready, // ctl domain, console/debug
    output wire [3:0]  link_state,     // ctl domain
    output wire        link_alignp_pulse,    // ctl domain, one-cycle
    output wire        link_nonalignp_pulse, // ctl domain, one-cycle
    output wire        link_hp6_accept_req,  // ctl domain, pending level
    output wire        link_alignp_clean_level, // ctl domain, clean sighting
    output wire        link_sync_pulse,      // ctl domain, one-cycle
    output wire        link_sync_valid,      // ctl domain level
    output wire [31:0] dbg_link,       // ctl domain
    output wire [63:0] dbg_evt_gray,   // ctl domain, read-only event counters
    output wire [31:0] dbg_rxprim,     // ctl domain, device->host RX primitive
                                       // visibility (see sata_link_event_mon
                                       // dbg_rxprim_gray map)
    output wire [31:0] dbg_seq,        // ctl domain, last 8 event codes
    output wire [63:0] dbg_raw,        // RX-domain capture: {d1,d0} after final R_OK
    output wire [7:0]  dbg_raw_flags,  // bit0 seen, bit1 K, bit2 error, bit3 timeout, bit4 armed
    output wire [63:0] dbg_rok_seq,    // ctl domain, ordered post-R_OK trace
    output wire [31:0] dbg_rok_raw,    // ctl domain, first post-R_OK raw word
    output wire [31:0] dbg_rok_meta,   // ctl domain, trace status/meta
    output wire        dbg_rok_p,      // ctl domain, one-cycle freeze pulse
    output wire        link_falling,   // rx domain, one-cycle restart pulse
    output wire        err_crc_pulse,
    output wire        err_decode_pulse,
    output wire        err_disparity_pulse,
    output wire        err_unknown_type_pulse,
    output wire        err_handshake_pulse,
    output wire        err_link_seq_pulse,
    output wire        err_internal_pulse,
    output wire        pio_count_err_pulse,
    // Pre-verdict validation / non-verdict / event export
    // (rx_clk domain; tied/unused in mode0 top.v).
    output wire        rx_val_valid,
    output wire        rx_val_link_good,
    output wire [3:0]  rx_val_fail_cause,
    output wire [7:0]  rx_val_type,
    output wire [12:0] rx_val_len,
    output wire [31:0] rx_val_dw0,
    output wire [31:0] rx_val_dw1,
    output wire [31:0] rx_val_dw2,
    output wire [31:0] rx_val_dw3,
    output wire [31:0] rx_val_dw4,
    output wire [31:0] rx_val_dw5,
    output wire        rx_len_ovf,
    output wire        rx_len_ovf_crc_good,
    output wire        rx_fail_valid,
    output wire [3:0]  rx_fail_cause,
    output wire [7:0]  rx_fail_type,
    output wire        rx_fail_type_valid,
    output wire        rx_fail_good_crc,
    output wire        rx_fail_r_err_sent,
    output wire [12:0] rx_fail_len,
    output wire        rx_sync_escape_evt,
    output wire        tx_sync_escape_evt,
    output wire        rx_in_fis,
    output wire [7:0]  rx_onwire_type,
    output wire        tx_in_fis,
    output wire [7:0]  tx_onwire_type,
    output wire        rx_k283_disparity_evt,
    output wire        rx_illegal_char_disparity_evt,
    output wire        tx_fail_valid,
    output wire [3:0]  tx_fail_cause,
    output wire [7:0]  tx_fail_type,
    output wire [11:0] dbg_phase_trace, // read-only phase-trace tap (per-bit diagnostics)
    // RX dword capture (sata_link_capture): read-only post-R_OK window
    input  wire [7:0]  cap_page,       // console-clock domain page index
    input  wire        cap_req,        // console-clock domain request toggle
    input  wire        cap_arm,        // rx-domain K-request pulse (P1 trigger)
    output wire [63:0] dbg_cap_gray,   // rx_word_clk domain, Gray-coded bytes
    output wire [31:0] cap_dump0,      // rx_word_clk domain, registered page
    output wire [31:0] cap_dump1,
    output wire [31:0] cap_dump2,
    output wire [31:0] cap_dump3,
    output wire [31:0] cap_dump4,
    output wire [31:0] cap_dump5
);

    localparam [9:0] K283 = {1'b0, 1'b1, 8'h7C};
    localparam [9:0] K285 = {1'b0, 1'b1, 8'hBC};
    localparam [9:0] D214 = {1'b0, 1'b0, 8'h95};
    localparam [9:0] D215 = {1'b0, 1'b0, 8'hB5};
    localparam [9:0] D243 = {1'b0, 1'b0, 8'h57};
    localparam [9:0] D37  = {1'b0, 1'b0, 8'h37};
    localparam [9:0] D58  = {1'b0, 1'b0, 8'h58};
    localparam [9:0] D5D5 = {1'b0, 1'b0, 8'hD5};
    localparam [9:0] D102 = {1'b0, 1'b0, 8'h4A};
    localparam [9:0] D273 = {1'b0, 1'b0, 8'h7B};
    localparam [9:0] D105 = {1'b0, 1'b0, 8'hAA};
    localparam [79:0] X_RDY_WORD = {D243, D243, D215, K283,
                                    D243, D243, D215, K283};
    localparam [79:0] SYNCP_WORD = {D215, D215, D214, K283,
                                    D215, D215, D214, K283};
    localparam [79:0] ALIGN_WORD = {D273, D102, D102, K285,
                                    D273, D102, D102, K285};
    localparam [39:0] SOF_SLOTS  = {D37, D37, D215, K283};
    localparam [39:0] WTRM_SLOTS = {D58, D58, D215, K283};
    localparam [39:0] EOF_SLOTS  = {D5D5, D5D5, D215, K283};
    localparam [79:0] WTRM_WORD  = {WTRM_SLOTS, WTRM_SLOTS};
    localparam [79:0] HOLDA_WORD = {D214, D214, D105, K283,
                                    D214, D214, D105, K283};

    function [7:0] gray2bin8;
        input [7:0] g;
        integer i;
        begin
            gray2bin8[7] = g[7];
            for (i = 6; i >= 0; i = i - 1)
                gray2bin8[i] = gray2bin8[i+1] ^ g[i];
        end
    endfunction

    function [2:0] bin2gray3;
        input [2:0] b;
        begin
            bin2gray3 = b ^ (b >> 1);
        end
    endfunction

    function [2:0] gray2bin3;
        input [2:0] g;
        begin
            gray2bin3[2] = g[2];
            gray2bin3[1] = gray2bin3[2] ^ g[1];
            gray2bin3[0] = gray2bin3[1] ^ g[0];
        end
    endfunction

    // ------------------------------------------------------------------
    // Per-domain resets: async assert, 2FF sync release.
    // The second stage is replicated per consumer group. Every replica
    // samples the same resolved first stage on the same destination edge at
    // RTL, so release latency is identical to the old 2FF; the physical
    // release order depends on synthesis preserving the replicas.
    // ------------------------------------------------------------------
    /* verilator lint_off SYNCASYNCNET */
    reg rst_s1_ctl /* synthesis syn_preserve = 1 */;
    reg rst_s1_tx  /* synthesis syn_preserve = 1 */;
    reg rst_s1_rx  /* synthesis syn_preserve = 1 */;
    reg rst_s2_ctl_cdc /* synthesis syn_preserve = 1 */;
    reg rst_s2_ctl_dbg /* synthesis syn_preserve = 1 */;
    reg rst_s2_rx_align /* synthesis syn_preserve = 1 */;
    reg rst_s2_rx_det   /* synthesis syn_preserve = 1 */;
    reg rst_s2_rx_eng   /* synthesis syn_preserve = 1 */;
    reg rst_s2_rx_fifo  /* synthesis syn_preserve = 1 */;
    reg rst_s2_rx_cdc   /* synthesis syn_preserve = 1 */;
    reg rst_s2_tx_prim  /* synthesis syn_preserve = 1 */;
    reg rst_s2_tx_fifo  /* synthesis syn_preserve = 1 */;
    reg rst_s2_tx_seam  /* synthesis syn_preserve = 1 */;
    reg rst_s2_tx_cdc   /* synthesis syn_preserve = 1 */;
    always @(posedge ctl_clk or negedge por_n) begin
        if (!por_n) begin
            rst_s1_ctl      <= 1'b0;
            rst_s2_ctl_cdc <= 1'b0;
            rst_s2_ctl_dbg <= 1'b0;
        end else begin
            rst_s1_ctl      <= 1'b1;
            rst_s2_ctl_cdc <= rst_s1_ctl;
            rst_s2_ctl_dbg <= rst_s1_ctl;
        end
    end
    always @(posedge tx_clk or negedge por_n) begin
        if (!por_n) begin
            rst_s1_tx      <= 1'b0;
            rst_s2_tx_prim <= 1'b0;
            rst_s2_tx_fifo <= 1'b0;
            rst_s2_tx_seam <= 1'b0;
            rst_s2_tx_cdc  <= 1'b0;
        end else begin
            rst_s1_tx      <= 1'b1;
            rst_s2_tx_prim <= rst_s1_tx;
            rst_s2_tx_fifo <= rst_s1_tx;
            rst_s2_tx_seam <= rst_s1_tx;
            rst_s2_tx_cdc  <= rst_s1_tx;
        end
    end
    always @(posedge rx_clk or negedge por_n) begin
        if (!por_n) begin
            rst_s1_rx      <= 1'b0;
            rst_s2_rx_align <= 1'b0;
            rst_s2_rx_det   <= 1'b0;
            rst_s2_rx_eng   <= 1'b0;
            rst_s2_rx_fifo  <= 1'b0;
            rst_s2_rx_cdc   <= 1'b0;
        end else begin
            rst_s1_rx      <= 1'b1;
            rst_s2_rx_align <= rst_s1_rx;
            rst_s2_rx_det   <= rst_s1_rx;
            rst_s2_rx_eng   <= rst_s1_rx;
            rst_s2_rx_fifo  <= rst_s1_rx;
            rst_s2_rx_cdc   <= rst_s1_rx;
        end
    end
    /* verilator lint_on SYNCASYNCNET */
    wire ctl_rst_cdc /* synthesis syn_keep = 1 */;
    wire ctl_rst_dbg /* synthesis syn_keep = 1 */;
    wire rx_rst_align /* synthesis syn_keep = 1 */;
    wire rx_rst_det   /* synthesis syn_keep = 1 */;
    wire rx_rst_eng   /* synthesis syn_keep = 1 */;
    wire rx_rst_fifo  /* synthesis syn_keep = 1 */;
    wire rx_rst_cdc   /* synthesis syn_keep = 1 */;
    wire tx_rst_prim  /* synthesis syn_keep = 1 */;
    wire tx_rst_fifo  /* synthesis syn_keep = 1 */;
    wire tx_rst_seam  /* synthesis syn_keep = 1 */;
    wire tx_rst_cdc   /* synthesis syn_keep = 1 */;
    assign ctl_rst_cdc = rst_s2_ctl_cdc;
    assign ctl_rst_dbg = rst_s2_ctl_dbg;
    assign rx_rst_align = rst_s2_rx_align;
    assign rx_rst_det   = rst_s2_rx_det;
    assign rx_rst_eng   = rst_s2_rx_eng;
    assign rx_rst_fifo  = rst_s2_rx_fifo;
    assign rx_rst_cdc   = rst_s2_rx_cdc;
    assign tx_rst_prim  = rst_s2_tx_prim;
    assign tx_rst_fifo  = rst_s2_tx_fifo;
    assign tx_rst_seam  = rst_s2_tx_seam;
    assign tx_rst_cdc   = rst_s2_tx_cdc;

    // Registered abort boundary: keep the long write/read abort source out of
    // the engine's combinational abort/error path. One rx word-clock latency
    // is allowed; the engine still sees every abort event.
    reg tx_fis_abort_rx;
    always @(posedge rx_clk or negedge rx_rst_eng) begin
        if (!rx_rst_eng)
            tx_fis_abort_rx <= 1'b0;
        else
            tx_fis_abort_rx <= tx_fis_abort;
    end

    // ------------------------------------------------------------------
    // Control-domain levels
    // ------------------------------------------------------------------
    wire        rate_done_ctl, rate_error_ctl;
    sata_cdc_level #(.WIDTH(2)) u_rate_sync (
        .dst_clk   (ctl_clk),
        .dst_rst_n (ctl_rst_cdc),
        .src_level ({rate_error, rate_done}),
        .dst_level ({rate_error_ctl, rate_done_ctl})
    );
    wire rate_ok_ctl = rate_done_ctl & ~rate_error_ctl;

    wire link_rx_enable_ctl, link_tx_enable_ctl;
    sata_cdc_level #(.WIDTH(2)) u_link_en_sync (
        .dst_clk   (ctl_clk),
        .dst_rst_n (ctl_rst_cdc),
        .src_level ({link_tx_enable, link_rx_enable}),
        .dst_level ({link_tx_enable_ctl, link_rx_enable_ctl})
    );
    wire rx_enable_ctl = (rate_ok_ctl | link_rx_enable_ctl) & ~rate_error_ctl;
    wire tx_enable_ctl = (rate_ok_ctl | link_tx_enable_ctl) & ~rate_error_ctl;

    wire [1:0] test_mode_ctl;
    sata_cdc_level #(.WIDTH(2)) u_test_sync (
        .dst_clk   (ctl_clk),
        .dst_rst_n (ctl_rst_cdc),
        .src_level (test_mode),
        .dst_level (test_mode_ctl)
    );

    wire [4:0] rate_class_ctl;
    sata_cdc_level #(.WIDTH(5)) u_class_sync (
        .dst_clk   (ctl_clk),
        .dst_rst_n (ctl_rst_cdc),
        .src_level (rate_class),
        .dst_level (rate_class_ctl)
    );

    wire locked_raw;
    wire locked_ctl;
    sata_cdc_level #(.WIDTH(1)) u_lock_sync (
        .dst_clk   (ctl_clk),
        .dst_rst_n (ctl_rst_cdc),
        .src_level (locked_raw),
        .dst_level (locked_ctl)
    );

    // ------------------------------------------------------------------
    // Word-domain enables
    // ------------------------------------------------------------------
    wire tx_enable_tx, rx_enable_rx;
    sata_cdc_level #(.WIDTH(1)) u_txen_tx (
        .dst_clk   (tx_clk),
        .dst_rst_n (tx_rst_cdc),
        .src_level (tx_enable_ctl),
        .dst_level (tx_enable_tx)
    );
    sata_cdc_level #(.WIDTH(1)) u_rxen_rx (
        .dst_clk   (rx_clk),
        .dst_rst_n (rx_rst_cdc),
        .src_level (rx_enable_ctl),
        .dst_level (rx_enable_rx)
    );

    wire [1:0] test_mode_tx;
    sata_cdc_level #(.WIDTH(2)) u_test_tx (
        .dst_clk   (tx_clk),
        .dst_rst_n (tx_rst_cdc),
        .src_level (test_mode_ctl),
        .dst_level (test_mode_tx)
    );

    // ------------------------------------------------------------------
    // Primitive TX/RX
    // ------------------------------------------------------------------
    wire [7:0] stall_gray;
    wire       hp7_done_raw, sync_seen_raw, hp8_ready_raw;
    wire       hp7_done_ctl, sync_seen_ctl, hp8_ready_ctl;
    wire       hp7_done_tx;
    wire       alignp_hit_raw, nonalignp_hit_raw, sync_hit_raw, sync_valid_raw;
    wire [79:0] prim_tx_data;
    wire        prim_tx_wren;

    /* verilator lint_off PINCONNECTEMPTY */
    sata_link_tx u_tx (
        .clk       (tx_clk),
        .rst_n     (tx_rst_prim),
        .enable    (tx_enable_tx),
        .hp7_done  (hp7_done_tx),
        .tx_full   (tx_full),
        .test_mode (test_mode_tx),
        .tx_data   (prim_tx_data),
        .tx_wren   (prim_tx_wren),
        .state     (),
        .stall_cnt (),
        .stall_gray(stall_gray),
        .word_tgl  (),
        .hp8_ready (hp8_ready_raw)
    );

    /* verilator lint_on PINCONNECTEMPTY */
    wire [2:0] rx_state;
    wire [7:0] align_gray;

    // One GTR12 RX boundary/align bank feeds both detectors. The engine uses
    // the decoded dwords directly (SHARED_RX=1); the primitive detector
    // receives the same aligned 88-bit word rebuilt from the registered
    // outputs. HOLD_GAP keeps the documented RX-valid gap tolerance: a short
    // valid bubble must not discard the coded word phase or suppress the
    // following SYNCPs.
    // The top build is always shared (SHARED_RX=1); SHARED_RX=0 exists only
    // for the standalone engine test wrapper.
    // R2: one-word register slice on the SerDes word before the align bank
    // (accepted two-word RX latency contract, word 1 of 2).  The align and
    // its history see exactly the same (valid, data) sequence, one word later.
    reg        align_in_valid;
    reg [87:0] align_in_data;
    always @(posedge rx_clk or negedge rx_rst_align) begin
        if (!rx_rst_align) begin
            align_in_valid <= 1'b0;
            align_in_data  <= 88'b0;
        end else begin
            align_in_valid <= rx_valid;
            align_in_data  <= rx_data;
        end
    end

    wire [31:0] a_d0, a_d1;
    wire [3:0]  a_k0, a_k1;
    wire [3:0]  a_disp0, a_disp1;
    wire [3:0]  a_dec0, a_dec1;
    wire        a_dword_valid;
    wire [2:0]  a_phase;
    wire        a_phase_locked;
    wire        a_align_hit;
    sata_link_rx_align #(.HOLD_GAP(1)) u_shared_align (
        .clk          (rx_clk),
        .rst_n        (rx_rst_align),
        .rx_valid     (align_in_valid),
        .rx_data      (align_in_data),
        .d0           (a_d0),
        .d1           (a_d1),
        .k0           (a_k0),
        .k1           (a_k1),
        .disp0        (a_disp0),
        .disp1        (a_disp1),
        .dec0         (a_dec0),
        .dec1         (a_dec1),
        .dword_valid  (a_dword_valid),
        .phase        (a_phase),
        .phase_locked (a_phase_locked),
        .align_hit    (a_align_hit)
    );

    // R3: one-word register slice on ALL align outputs before any consumer
    // (shared_rx_word, u_rx, u_event_mon, u_capture), word 2 of 2.  The engine
    // has an identical parallel slice at its own boundary (sata_link_engine
    // g_shared_rx) fed from the same a_* bus, so it observes the same word at
    // the same time while its flops can be placed with the RX memory/CRC.
    // Never bypass this bus: data and valid/control must move together.
    reg [31:0] shared_d0, shared_d1;
    reg [3:0]  shared_k0, shared_k1;
    reg [3:0]  shared_disp0, shared_disp1;
    reg [3:0]  shared_dec0, shared_dec1;
    reg        shared_dword_valid;
    /* verilator lint_off UNUSEDSIGNAL */
    reg [2:0]  shared_phase;
    reg        shared_phase_locked;
    reg        shared_align_hit;
    /* verilator lint_on UNUSEDSIGNAL */
    always @(posedge rx_clk or negedge rx_rst_align) begin
        if (!rx_rst_align) begin
            shared_d0           <= 32'b0;
            shared_d1           <= 32'b0;
            shared_k0           <= 4'b0;
            shared_k1           <= 4'b0;
            shared_disp0        <= 4'b0;
            shared_disp1        <= 4'b0;
            shared_dec0         <= 4'b0;
            shared_dec1         <= 4'b0;
            shared_dword_valid  <= 1'b0;
            shared_phase        <= 3'b0;
            shared_phase_locked <= 1'b0;
            shared_align_hit    <= 1'b0;
        end else begin
            shared_d0           <= a_d0;
            shared_d1           <= a_d1;
            shared_k0           <= a_k0;
            shared_k1           <= a_k1;
            shared_disp0        <= a_disp0;
            shared_disp1        <= a_disp1;
            shared_dec0         <= a_dec0;
            shared_dec1         <= a_dec1;
            shared_dword_valid  <= a_dword_valid;
            shared_phase        <= a_phase;
            shared_phase_locked <= a_phase_locked;
            shared_align_hit    <= a_align_hit;
        end
    end

    wire [87:0] shared_rx_word;
    genvar gs;
    generate
        for (gs = 0; gs < 4; gs = gs + 1) begin : g_shared_word
            assign shared_rx_word[10*gs +: 10] =
                {shared_disp0[gs], shared_k0[gs], shared_d0[8*gs +: 8]};
            assign shared_rx_word[10*(gs+4) +: 10] =
                {shared_disp1[gs], shared_k1[gs], shared_d1[8*gs +: 8]};
            assign shared_rx_word[80+gs] = shared_dec0[gs];
            assign shared_rx_word[84+gs] = shared_dec1[gs];
        end
    endgenerate
    /* verilator lint_off PINCONNECTEMPTY */
    wire hp7_clear_rx;
    sata_cdc_pulse u_hp7_clear_rx (
        .src_clk   (ctl_clk),
        .src_rst_n (ctl_rst_cdc),
        .src_pulse (hp7_clear),
        .dst_clk   (rx_clk),
        .dst_rst_n (rx_rst_det),
        .dst_pulse (hp7_clear_rx)
    );
    wire align_clear_rx;
    sata_cdc_pulse u_align_clear_rx (
        .src_clk   (ctl_clk),
        .src_rst_n (ctl_rst_cdc),
        .src_pulse (align_clear),
        .dst_clk   (rx_clk),
        .dst_rst_n (rx_rst_det),
        .dst_pulse (align_clear_rx)
    );
    wire rst_busy_rx;
    sata_cdc_level #(.WIDTH(1)) u_rst_busy_rx (
        .dst_clk   (rx_clk),
        .dst_rst_n (rx_rst_det),
        .src_level (link_rst_busy),
        .dst_level (rst_busy_rx)
    );
    wire rx_elecidle_rx;
    sata_cdc_level #(.WIDTH(1)) u_elecidle_rx (
        .dst_clk   (rx_clk),
        .dst_rst_n (rx_rst_det),
        .src_level (link_rx_elecidle),
        .dst_level (rx_elecidle_rx)
    );
    wire hp6_accept_flush_rx;
    sata_cdc_level #(.WIDTH(1)) u_hp6_accept_flush_rx (
        .dst_clk   (rx_clk),
        .dst_rst_n (rx_rst_det),
        .src_level (link_hp6_accept_flush),
        .dst_level (hp6_accept_flush_rx)
    );

    wire [2:0] rx_streak_raw;
    wire hp6_accept_req;

    sata_link_rx #(.HBA_RX_VALIDATE_EN(HBA_RX_VALIDATE_EN)) u_rx (
        .clk         (rx_clk),
        .rst_n       (rx_rst_det),
        .enable      (rx_enable_rx),
        .clear_hp7   (hp7_clear_rx),
        .clear_lock  (align_clear_rx),
        .rst_busy    (rst_busy_rx),
        .rx_elecidle (rx_elecidle_rx),
        .hp6_accept_flush (hp6_accept_flush_rx),
        .rx_data     (shared_rx_word),
        .rx_valid    (shared_dword_valid),
        .locked      (locked_raw),
        .align_cnt   (),
        .unlock_cnt  (),
        .state       (rx_state),
        .align_gray  (align_gray),
        .unlock_gray (),
        .streak_dbg  (rx_streak_raw),
        .hp7_done    (hp7_done_raw),
        .sync_seen   (sync_seen_raw),
        .hp6_accept_req (hp6_accept_req),
        .alignp_hit  (alignp_hit_raw),
        .nonalignp_hit (nonalignp_hit_raw),
        .sync_hit    (sync_hit_raw),
        .sync_valid_live (sync_valid_raw)
    );

    /* verilator lint_on PINCONNECTEMPTY */
    sata_cdc_level #(.WIDTH(1)) u_hp6_accept_cdc (
        .dst_clk   (ctl_clk),
        .dst_rst_n (ctl_rst_cdc),
        .src_level (hp6_accept_req),
        .dst_level (link_hp6_accept_req)
    );
    sata_cdc_level #(.WIDTH(1)) u_alignp_clean_level_cdc (
        .dst_clk   (ctl_clk),
        .dst_rst_n (ctl_rst_cdc),
        .src_level (alignp_hit_raw),
        .dst_level (link_alignp_clean_level)
    );
    sata_cdc_pulse u_alignp_pulse (
        .src_clk   (rx_clk),
        .src_rst_n (rx_rst_det),
        .src_pulse (alignp_hit_raw),
        .dst_clk   (ctl_clk),
        .dst_rst_n (ctl_rst_cdc),
        .dst_pulse (link_alignp_pulse)
    );
    sata_cdc_pulse u_nonalignp_pulse (
        .src_clk   (rx_clk),
        .src_rst_n (rx_rst_det),
        .src_pulse (nonalignp_hit_raw),
        .dst_clk   (ctl_clk),
        .dst_rst_n (ctl_rst_cdc),
        .dst_pulse (link_nonalignp_pulse)
    );
    sata_cdc_pulse u_sync_pulse (
        .src_clk   (rx_clk),
        .src_rst_n (rx_rst_det),
        .src_pulse (sync_hit_raw),
        .dst_clk   (ctl_clk),
        .dst_rst_n (ctl_rst_cdc),
        .dst_pulse (link_sync_pulse)
    );
    sata_cdc_level #(.WIDTH(1)) u_sync_valid_cdc (
        .dst_clk   (ctl_clk),
        .dst_rst_n (ctl_rst_cdc),
        .src_level (sync_valid_raw),
        .dst_level (link_sync_valid)
    );

    sata_cdc_level #(.WIDTH(2)) u_hp7_sync (
        .dst_clk   (ctl_clk),
        .dst_rst_n (ctl_rst_cdc),
        .src_level ({hp7_done_raw, sync_seen_raw}),
        .dst_level ({hp7_done_ctl, sync_seen_ctl})
    );
    sata_cdc_level #(.WIDTH(1)) u_hp7_tx (
        .dst_clk   (tx_clk),
        .dst_rst_n (tx_rst_cdc),
        .src_level (hp7_accept),
        .dst_level (hp7_done_tx)
    );
    sata_cdc_level #(.WIDTH(1)) u_hp8_ctl (
        .dst_clk   (ctl_clk),
        .dst_rst_n (ctl_rst_cdc),
        .src_level (hp8_ready_raw),
        .dst_level (hp8_ready_ctl)
    );

    // ------------------------------------------------------------------
    // Frame engine (native RX clock) and TX async FIFO
    // ------------------------------------------------------------------
    wire hp7_accept_rx;
    sata_cdc_level #(.WIDTH(1)) u_hp7_rx (
        .dst_clk   (rx_clk),
        .dst_rst_n (rx_rst_cdc),
        .src_level (hp7_accept),
        .dst_level (hp7_accept_rx)
    );
    wire link_enable_raw = hp7_accept_rx & rx_enable_rx;
    reg  restart_hold_rx;
    wire engine_enable_rx = link_enable_raw & ~restart_hold_rx;
    wire engine_enable_tx;
    sata_cdc_level #(.WIDTH(1)) u_eng_en_tx (
        .dst_clk   (tx_clk),
        .dst_rst_n (tx_rst_seam),
        .src_level (engine_enable_rx),
        .dst_level (engine_enable_tx)
    );
    reg eng_err_sticky;
    always @(posedge rx_clk or negedge rx_rst_eng) begin
        if (!rx_rst_eng)
            eng_err_sticky <= 1'b0;
        else if (!engine_enable_rx)
            eng_err_sticky <= 1'b0;
        else if (tx_fis_err || rx_fis_err)
            eng_err_sticky <= 1'b1;
    end
    wire engine_tx_fis_ready;
    wire rx_flush_busy;
    wire tx_flush_busy;
    wire [79:0] eng_tx_data;
    wire        eng_tx_frame_wren;
    wire        eng_tx_full;
    reg         tx_fis_abort_hold;
    reg         tx_abort_consumed;
    wire        eng_tx_abort_err;
    reg  [4:0]  tx_abort_evt_cnt;
    wire        tx_abort_evt_hold = (tx_abort_evt_cnt != 5'd0);
    always @(posedge rx_clk or negedge rx_rst_eng) begin
        if (!rx_rst_eng)
            tx_abort_evt_cnt <= 5'd0;
        else if (tx_fis_abort_rx)
            tx_abort_evt_cnt <= 5'd16;
        else if (tx_abort_evt_cnt != 5'd0)
            tx_abort_evt_cnt <= tx_abort_evt_cnt - 5'd1;
    end
    always @(posedge rx_clk or negedge rx_rst_eng) begin
        if (!rx_rst_eng) begin
            tx_fis_abort_hold <= 1'b0;
            tx_abort_consumed <= 1'b0;
        end else begin
            if (tx_fis_abort_rx && (tx_fis_done
                                 || (tx_fis_err && !eng_tx_abort_err)))
                tx_abort_consumed <= 1'b1;
            else if (!tx_fis_abort_rx)
                tx_abort_consumed <= 1'b0;

            if (tx_fis_abort_rx && tx_fis_valid && !tx_abort_consumed
                && !tx_fis_done
                && !(tx_fis_err && !eng_tx_abort_err))
                tx_fis_abort_hold <= 1'b1;
            else if (tx_fis_done || !tx_fis_valid
                     || (tx_fis_err && !eng_tx_abort_err))
                tx_fis_abort_hold <= 1'b0;
        end
    end
    /* verilator lint_off UNUSEDSIGNAL */
    wire [31:0] eng_dbg;
    wire        eng_d2h_pre;
    wire        eng_hold_rx;
    wire        eng_hold_tx;
    /* verilator lint_on UNUSEDSIGNAL */
    wire [79:0] tx_fifo_data;
    wire        tx_fifo_empty;
    wire        tx_fifo_full;
    wire        tx_fifo_rd_en;
    wire        eng_err_crc, eng_err_decode, eng_err_disparity;
    wire        eng_err_unknown_type, eng_err_handshake, eng_err_link_seq;
    wire        eng_err_internal, eng_pio_count_err;
    wire        eng_rx_val_valid, eng_rx_val_link_good;
    wire [3:0]  eng_rx_val_fail_cause;
    wire [7:0]  eng_rx_val_type;
    wire [12:0] eng_rx_val_len;
    wire [31:0] eng_rx_val_dw0, eng_rx_val_dw1, eng_rx_val_dw2;
    wire [31:0] eng_rx_val_dw3, eng_rx_val_dw4, eng_rx_val_dw5;
    wire        eng_rx_len_ovf, eng_rx_len_ovf_crc_good;
    wire        eng_rx_fail_valid;
    wire [3:0]  eng_rx_fail_cause;
    wire [7:0]  eng_rx_fail_type;
    wire        eng_rx_fail_type_valid, eng_rx_fail_good_crc;
    wire        eng_rx_fail_r_err_sent;
    wire [12:0] eng_rx_fail_len;
    wire        eng_rx_sync_escape, eng_tx_sync_escape;
    wire        eng_rx_in_fis, eng_tx_in_fis;
    wire [7:0]  eng_rx_onwire_type, eng_tx_onwire_type;
    wire        eng_rx_k283_disp, eng_rx_illegal_disp;
    wire        eng_tx_fail_valid;
    wire [3:0]  eng_tx_fail_cause;
    wire [7:0]  eng_tx_fail_type;

    /* verilator lint_off PINCONNECTEMPTY */
    sata_link_engine #(
        .TX_FIFO_AW (12),
        .RX_BUF_AW  (11),
        .MAX_FIS_DWORDS (2049),
        .SHARED_RX  (1),
        .HBA_RX_VALIDATE_EN (HBA_RX_VALIDATE_EN)
    ) u_engine (
        .clk        (rx_clk),
        .rst_n      (rx_rst_eng),
        .enable     (engine_enable_rx),
        .tx_fis_valid (tx_fis_valid & ~rx_flush_busy),
        .tx_fis_data  (tx_fis_data),
        .tx_fis_last  (tx_fis_last),
        .tx_fis_abort (tx_fis_abort_rx | tx_fis_abort_hold),
        .tx_fis_ready (engine_tx_fis_ready),
        .tx_fis_done  (tx_fis_done),
        .tx_fis_err   (tx_fis_err),
        .tx_fis_abort_err (eng_tx_abort_err),
        .rx_fis_valid (rx_fis_valid),
        .rx_fis_data  (rx_fis_data),
        .rx_fis_valid_mask (rx_fis_valid_mask),
        .rx_fis_last  (rx_fis_last),
        .rx_fis_err   (rx_fis_err),
        .rx_fis_ready (rx_fis_ready),
        .rx_fis_type  (rx_fis_type),
        .rx_fis_type_ok (rx_fis_type_ok),
        .rx_data      (shared_rx_word),
        .rx_valid     (shared_dword_valid),
        // The engine has its own parallel copy of the one-word RX slice,
        // fed from the same align outputs (a_*).  It must not use the
        // link_top shared_* registers: the engine-side copy is placed with
        // the RX memory/CRC, while shared_* stays at the SerDes edge for
        // u_rx/u_event_mon/u_capture.  Both see the same word, same cycle.
        .rx_d0_s      (a_d0),
        .rx_d1_s      (a_d1),
        .rx_k0_s      (a_k0),
        .rx_k1_s      (a_k1),
        .rx_disp0_s   (a_disp0),
        .rx_disp1_s   (a_disp1),
        .rx_dec0_s    (a_dec0),
        .rx_dec1_s    (a_dec1),
        .rx_dword_valid_s (a_dword_valid),
        .rx_phase_s   (a_phase),
        .rx_phase_locked_s (a_phase_locked),
        .rx_align_hit_s (a_align_hit),
        .tx_full      (eng_tx_full),
        .tx_data      (eng_tx_data),
        .tx_wren      (),
        .tx_frame_wren (eng_tx_frame_wren),
        .tx_hold      (eng_hold_rx),
        .link_state   (),
        .tx_busy      (),
        .tx_load_idle (),
        .dbg_link     (eng_dbg),
        .dbg_d2h_pre  (eng_d2h_pre),
        .err_crc_pulse(eng_err_crc),
        .err_decode_pulse(eng_err_decode),
        .err_disparity_pulse(eng_err_disparity),
        .err_unknown_type_pulse(eng_err_unknown_type),
        .err_handshake_pulse(eng_err_handshake),
        .err_link_seq_pulse(eng_err_link_seq),
        .err_internal_pulse(eng_err_internal),
        .pio_count_err_pulse(eng_pio_count_err),
        .rx_val_valid(eng_rx_val_valid),
        .rx_val_link_good(eng_rx_val_link_good),
        .rx_val_fail_cause(eng_rx_val_fail_cause),
        .rx_val_type(eng_rx_val_type),
        .rx_val_len(eng_rx_val_len),
        .rx_val_dw0(eng_rx_val_dw0),
        .rx_val_dw1(eng_rx_val_dw1),
        .rx_val_dw2(eng_rx_val_dw2),
        .rx_val_dw3(eng_rx_val_dw3),
        .rx_val_dw4(eng_rx_val_dw4),
        .rx_val_dw5(eng_rx_val_dw5),
        .rx_len_ovf_o(eng_rx_len_ovf),
        .rx_len_ovf_crc_good(eng_rx_len_ovf_crc_good),
        .rx_fail_valid(eng_rx_fail_valid),
        .rx_fail_cause(eng_rx_fail_cause),
        .rx_fail_type(eng_rx_fail_type),
        .rx_fail_type_valid(eng_rx_fail_type_valid),
        .rx_fail_good_crc(eng_rx_fail_good_crc),
        .rx_fail_r_err_sent(eng_rx_fail_r_err_sent),
        .rx_fail_len(eng_rx_fail_len),
        .rx_sync_escape_evt(eng_rx_sync_escape),
        .tx_sync_escape_evt(eng_tx_sync_escape),
        .rx_in_fis(eng_rx_in_fis),
        .rx_onwire_type(eng_rx_onwire_type),
        .tx_in_fis(eng_tx_in_fis),
        .tx_onwire_type(eng_tx_onwire_type),
        .rx_k283_disparity_evt(eng_rx_k283_disp),
        .rx_illegal_char_disparity_evt(eng_rx_illegal_disp),
        .tx_fail_valid(eng_tx_fail_valid),
        .tx_fail_cause(eng_tx_fail_cause),
        .tx_fail_type(eng_tx_fail_type)
    );

    /* verilator lint_on PINCONNECTEMPTY */
    // Ordered one-shot TX flush. The RX side raises a level request and holds
    // tx_fis_ready low. The TX side stops reads, holds the read pointer in
    // reset, and acknowledges only after four TX clocks. The RX side then
    // holds the write pointer in reset, and only after that releases the
    // request. Read reset therefore precedes write reset; neither pointer is
    // reset while the other side is still reading the old contents.
    localparam [1:0] F_IDLE = 2'd0, F_WAIT_ACK = 2'd1,
                     F_WR_RESET = 2'd2, F_ACK_LOW = 2'd3;
    reg [1:0] rx_flush_state;
    reg       flush_req_rx;
    reg [2:0] wr_reset_hold;
    reg       link_enable_raw_d;
    reg       restart_pending_rx;
    wire      flush_ack_tx_sync;
    // Every link falling edge quarantines the engine until the FIFO is
    // emptied. This retires both a loaded host FIS and stale peer response
    // words, so re-acquisition cannot pop them into the new link. Because the
    // engine is held disabled, no new peer R_RDY can race the write-pointer
    // reset; a peer that repeats X_RDY after re-acquisition gets a fresh
    // response.
    assign    link_falling = link_enable_raw_d & ~link_enable_raw;
    assign    err_crc_pulse = eng_err_crc;
    assign    err_decode_pulse = eng_err_decode;
    assign    err_disparity_pulse = eng_err_disparity;
    assign    err_unknown_type_pulse = eng_err_unknown_type;
    assign    err_handshake_pulse = eng_err_handshake;
    assign    err_link_seq_pulse = eng_err_link_seq;
    assign    err_internal_pulse = eng_err_internal;
    assign    pio_count_err_pulse = eng_pio_count_err;
    assign rx_val_valid = (HBA_RX_VALIDATE_EN != 0)
                        ? eng_rx_val_valid : 1'b0;
    assign rx_val_link_good = eng_rx_val_link_good;
    assign rx_val_fail_cause = eng_rx_val_fail_cause;
    assign rx_val_type = eng_rx_val_type;
    assign rx_val_len = eng_rx_val_len;
    assign rx_val_dw0 = eng_rx_val_dw0;
    assign rx_val_dw1 = eng_rx_val_dw1;
    assign rx_val_dw2 = eng_rx_val_dw2;
    assign rx_val_dw3 = eng_rx_val_dw3;
    assign rx_val_dw4 = eng_rx_val_dw4;
    assign rx_val_dw5 = eng_rx_val_dw5;
    assign rx_len_ovf = eng_rx_len_ovf;
    assign rx_len_ovf_crc_good = eng_rx_len_ovf_crc_good;
    assign rx_fail_valid = eng_rx_fail_valid;
    assign rx_fail_cause = eng_rx_fail_cause;
    assign rx_fail_type = eng_rx_fail_type;
    assign rx_fail_type_valid = eng_rx_fail_type_valid;
    assign rx_fail_good_crc = eng_rx_fail_good_crc;
    assign rx_fail_r_err_sent = eng_rx_fail_r_err_sent;
    assign rx_fail_len = eng_rx_fail_len;
    assign rx_sync_escape_evt = eng_rx_sync_escape;
    assign tx_sync_escape_evt = eng_tx_sync_escape;
    assign rx_in_fis = eng_rx_in_fis;
    assign rx_onwire_type = eng_rx_onwire_type;
    assign tx_in_fis = eng_tx_in_fis;
    assign tx_onwire_type = eng_tx_onwire_type;
    assign rx_k283_disparity_evt = eng_rx_k283_disp;
    assign rx_illegal_char_disparity_evt = eng_rx_illegal_disp;
    assign tx_fail_valid = eng_tx_fail_valid;
    assign tx_fail_cause = eng_tx_fail_cause;
    assign tx_fail_type = eng_tx_fail_type;
    always @(posedge rx_clk or negedge rx_rst_eng) begin
        if (!rx_rst_eng) begin
            rx_flush_state  <= F_IDLE;
            flush_req_rx    <= 1'b0;
            wr_reset_hold   <= 3'd0;
            link_enable_raw_d <= 1'b0;
            restart_hold_rx <= 1'b0;
            restart_pending_rx <= 1'b0;
        end else begin
            link_enable_raw_d <= link_enable_raw;
            if (link_falling) begin
                restart_hold_rx    <= 1'b1;
                restart_pending_rx <= 1'b1;
            end
            case (rx_flush_state)
                F_IDLE: begin
                    if (tx_fis_err || tx_fis_done || restart_pending_rx) begin
                        flush_req_rx   <= 1'b1;
                        restart_pending_rx <= 1'b0;
                        rx_flush_state <= F_WAIT_ACK;
                    end
                end
                F_WAIT_ACK: begin
                    if (flush_ack_tx_sync) begin
                        wr_reset_hold  <= 3'd4;
                        rx_flush_state <= F_WR_RESET;
                    end
                end
                F_WR_RESET: begin
                    if (wr_reset_hold != 3'd0)
                        wr_reset_hold <= wr_reset_hold - 3'd1;
                    else begin
                        flush_req_rx   <= 1'b0;
                        rx_flush_state <= F_ACK_LOW;
                    end
                end
                F_ACK_LOW: begin
                    if (!flush_ack_tx_sync) begin
                        rx_flush_state  <= F_IDLE;
                        if (!restart_pending_rx && !link_falling)
                            restart_hold_rx <= 1'b0;
                    end
                end
                default: rx_flush_state <= F_IDLE;
            endcase
        end
    end
    assign rx_flush_busy = (rx_flush_state != F_IDLE) | tx_fis_err
                           | tx_fis_done | tx_fis_abort_rx;
    assign tx_fis_ready  = engine_tx_fis_ready & ~rx_flush_busy
                           & ~tx_fis_abort_rx;

    wire flush_req_tx;
    sata_cdc_level #(.WIDTH(1)) u_flush_req (
        .dst_clk   (tx_clk),
        .dst_rst_n (tx_rst_seam),
        .src_level (flush_req_rx),
        .dst_level (flush_req_tx)
    );
    reg [2:0] tx_ack_cnt;
    reg       flush_ack_tx;
    always @(posedge tx_clk or negedge tx_rst_seam) begin
        if (!tx_rst_seam) begin
            tx_ack_cnt   <= 3'd0;
            flush_ack_tx <= 1'b0;
        end else if (flush_req_tx) begin
            if (tx_ack_cnt == 3'd4)
                flush_ack_tx <= 1'b1;
            else
                tx_ack_cnt <= tx_ack_cnt + 3'd1;
        end else begin
            tx_ack_cnt   <= 3'd0;
            flush_ack_tx <= 1'b0;
        end
    end
    assign tx_flush_busy = flush_req_tx;
    wire tx_fis_abort_tx;
    sata_cdc_level #(.WIDTH(1)) u_abort_tx (
        .dst_clk   (tx_clk),
        .dst_rst_n (tx_rst_seam),
        .src_level (tx_fis_abort_rx | tx_fis_abort_hold | tx_abort_evt_hold),
        .dst_level (tx_fis_abort_tx)
    );
    sata_cdc_level #(.WIDTH(1)) u_flush_ack (
        .dst_clk   (rx_clk),
        .dst_rst_n (rx_rst_eng),
        .src_level (flush_ack_tx),
        .dst_level (flush_ack_tx_sync)
    );

    wire [2:0] eng_tstate_gray_rx = bin2gray3(eng_dbg[31:29]);
    wire [2:0] eng_tstate_gray_tx;
    sata_cdc_level #(.WIDTH(3)) u_eng_tstate_tx (
        .dst_clk   (tx_clk),
        .dst_rst_n (tx_rst_seam),
        .src_level (eng_tstate_gray_rx),
        .dst_level (eng_tstate_gray_tx)
    );
    wire [2:0] eng_tstate_tx = gray2bin3(eng_tstate_gray_tx);
    sata_cdc_level #(.WIDTH(1)) u_eng_hold_tx (
        .dst_clk   (tx_clk),
        .dst_rst_n (tx_rst_seam),
        .src_level (eng_hold_rx),
        .dst_level (eng_hold_tx)
    );
    wire eng_xrdy_tx = (eng_tstate_tx == 3'd1);
    wire eng_sof_tx = (eng_tstate_tx == 3'd2);
    wire eng_wr_frame = eng_tx_frame_wren;

    sata_link_async_fifo #(
        .WIDTH (80),
        .AW    (TX_FIFO_AW)
    ) u_tx_fifo (
        .wr_clk   (rx_clk),
        .wr_rst_n (rx_rst_fifo & ~(rx_flush_state == F_WR_RESET)),
        .wr_en    (eng_wr_frame),
        .wr_data  (eng_tx_data),
        .wr_full  (tx_fifo_full),
        .rd_clk   (tx_clk),
        .rd_rst_n (tx_rst_fifo & ~tx_flush_busy),
        .rd_en    (tx_fifo_rd_en),
        .rd_data  (tx_fifo_data),
        .rd_empty (tx_fifo_empty),
        /* verilator lint_off PINCONNECTEMPTY */
        .rd_count ()
        /* verilator lint_on PINCONNECTEMPTY */
    );
    // Do not accept words into a FIFO whose pointers are about to be reset.
    // rx_flush_busy includes the tx_fis_done/tx_fis_err pulse cycle, before
    // the flush FSM leaves F_IDLE, which a state-only term would miss.
    assign eng_tx_full = tx_fifo_full | rx_flush_busy;

    reg        tx_underflow;
    reg        tx_empty_d;
    reg        seam_in_frame;
    reg        seam_wait;
    reg  [7:0] seam_wait_cnt;
    reg  [6:0] wire_cad_cnt;
    wire       seam_quiesce = tx_flush_busy || tx_fis_abort_tx
                               || !engine_enable_tx || !tx_enable_tx;
    wire       wire_hold_cad = eng_hold_tx && !seam_quiesce
                               && tx_enable_tx && (wire_cad_cnt >= 7'd64);
    wire prim_path = (test_mode_tx != 2'd0) || !hp7_done_tx;
    // The frame position is latched from the TX FIFO itself, not from the
    // independently synchronized engine state: an FSM transition and the
    // FIFO pointer are separate CDC paths and can be observed in either
    // order. The FIFO head is ordered with the data it carries.
    wire seam_head_sof = (tx_fifo_data[39:0] == SOF_SLOTS);
    wire seam_head_eof = (tx_fifo_data[39:0] == EOF_SLOTS)
                      || (tx_fifo_data[79:40] == EOF_SLOTS);
    wire seam_wait_align = seam_wait && tx_fifo_empty
                           && (seam_wait_cnt >= 8'd126);
    // X_RDY may repeat only before SOF. Once the FIFO EOF is observed, the
    // seam latches wait and fills a dry FIFO with WTRM (plus ALIGN cadence),
    // never SYNCP. The EOF word itself is FIFO-ordered: odd FIS [EOF,WTRM]
    // and even FIS [CRC,EOF] both arm the same wait state.
    // Branchwise exact ALIGN_WORD match, muxed by prim_path (SYNCP,
    // HOLDA, X_RDY and WTRM constants are all != ALIGN_WORD).
    wire        wire_align = prim_path
                             ? (prim_tx_data == ALIGN_WORD)
                             : seam_quiesce
                               ? 1'b0
                               : eng_hold_tx
                                 ? wire_hold_cad
                                 : !tx_fifo_empty
                                   ? (tx_fifo_data == ALIGN_WORD)
                                   : seam_wait
                                     ? seam_wait_align
                                     : seam_in_frame
                                       ? 1'b1
                                       : (eng_xrdy_tx || eng_sof_tx)
                                         ? 1'b0 : 1'b0;
    wire [79:0] eng_stream_data = seam_quiesce
                                  ? SYNCP_WORD
                                  : eng_hold_tx
                                    ? (wire_hold_cad ? ALIGN_WORD
                                                     : HOLDA_WORD)
                                  : !tx_fifo_empty
                                    ? tx_fifo_data
                                    : seam_wait
                                      ? (seam_wait_align ? ALIGN_WORD
                                                         : WTRM_WORD)
                                      : seam_in_frame
                                        ? ALIGN_WORD
                                        : (eng_xrdy_tx || eng_sof_tx)
                                          ? X_RDY_WORD : SYNCP_WORD;
    wire        eng_stream_valid = tx_enable_tx && !tx_full;

    always @(posedge tx_clk or negedge tx_rst_seam) begin
        if (!tx_rst_seam) begin
            tx_underflow  <= 1'b0;
            tx_empty_d    <= 1'b1;
            seam_in_frame <= 1'b0;
            seam_wait     <= 1'b0;
            seam_wait_cnt <= 8'd0;
        end else if (!engine_enable_tx || !tx_enable_tx || tx_flush_busy
                     || tx_fis_abort_tx) begin
            tx_underflow  <= 1'b0;
            tx_empty_d    <= 1'b1;
            seam_in_frame <= 1'b0;
            seam_wait     <= 1'b0;
            seam_wait_cnt <= 8'd0;
        end else begin
            tx_empty_d <= tx_fifo_empty;
            if (tx_fifo_rd_en && seam_head_sof) begin
                seam_in_frame <= 1'b1;
                seam_wait     <= 1'b0;
                seam_wait_cnt <= 8'd0;
            end else if (tx_fifo_rd_en && seam_head_eof) begin
                seam_in_frame <= 1'b0;
                seam_wait     <= 1'b1;
                seam_wait_cnt <= 8'd0;
            end else if (seam_wait && tx_fifo_empty && eng_stream_valid
                         && !eng_hold_tx) begin
                if (seam_wait_align)
                    seam_wait_cnt <= 8'd0;
                else if (seam_wait_cnt <= 8'd253)
                    seam_wait_cnt <= seam_wait_cnt + 8'd2;
            end
            if (seam_in_frame && tx_fifo_empty && tx_empty_d
                && !tx_full && tx_enable_tx && !eng_hold_tx)
                tx_underflow <= 1'b1;
        end
    end

    always @(posedge tx_clk or negedge tx_rst_seam) begin
        if (!tx_rst_seam)
            wire_cad_cnt <= 7'd0;
        else if (!tx_enable_tx || seam_quiesce)
            wire_cad_cnt <= 7'd0;
        else if (tx_wren) begin
            if (wire_align)
                wire_cad_cnt <= 7'd0;
            else if (wire_cad_cnt <= 7'd126)
                wire_cad_cnt <= wire_cad_cnt + 7'd1;
            else
                wire_cad_cnt <= 7'd127;
        end
    end

    // The engine owns only the frame words; idle SYNCP and X_RDY are emitted
    // by the seam. Never pop while the primitive test path or X_RDY owns it.
    assign tx_fifo_rd_en = !tx_fifo_empty && !prim_path && !tx_full
                           && engine_enable_tx && tx_enable_tx
                           && !tx_flush_busy && !tx_fis_abort_tx
                           && !eng_hold_tx;

    reg eng_hp8_tx;
    always @(posedge tx_clk or negedge tx_rst_seam) begin
        if (!tx_rst_seam)
            eng_hp8_tx <= 1'b0;
        else if (!engine_enable_tx || !tx_enable_tx || !hp7_done_tx
                 || tx_flush_busy || tx_fis_abort_tx)
            eng_hp8_tx <= 1'b0;
        else if (!prim_path && (eng_tstate_tx == 3'd0)
                 && eng_stream_valid && (eng_stream_data == SYNCP_WORD))
            eng_hp8_tx <= 1'b1;
    end

    assign tx_data = prim_path ? prim_tx_data : eng_stream_data;
    assign tx_wren = prim_path ? prim_tx_wren : eng_stream_valid;

    // ------------------------------------------------------------------
    // State/debug CDC into ctl
    // ------------------------------------------------------------------
    // ------------------------------------------------------------------
    // Word-activity detector
    // ------------------------------------------------------------------
    reg seam_word_tgl;
    always @(posedge tx_clk or negedge tx_rst_seam) begin
        if (!tx_rst_seam)
            seam_word_tgl <= 1'b0;
        else if (tx_wren)
            seam_word_tgl <= ~seam_word_tgl;
    end
    wire seam_tgl_ctl;
    sata_cdc_level #(.WIDTH(1)) u_seam_tgl_ctl (
        .dst_clk   (ctl_clk),
        .dst_rst_n (ctl_rst_cdc),
        .src_level (seam_word_tgl),
        .dst_level (seam_tgl_ctl)
    );
    wire word_tgl_ctl = seam_tgl_ctl;

    reg tgl_s0, tgl_s1, tgl_s2;
    always @(posedge ctl_clk or negedge ctl_rst_dbg) begin
        if (!ctl_rst_dbg) begin
            tgl_s0 <= 1'b0;
            tgl_s1 <= 1'b0;
            tgl_s2 <= 1'b0;
        end else begin
            tgl_s0 <= word_tgl_ctl;
            tgl_s1 <= tgl_s0;
            tgl_s2 <= tgl_s1;
        end
    end
    wire word_seen = tgl_s1 ^ tgl_s2;

    reg [STRETCH_BITS-1:0] stretch;
    always @(posedge ctl_clk or negedge ctl_rst_dbg) begin
        if (!ctl_rst_dbg)
            stretch <= {STRETCH_BITS{1'b0}};
        else if (word_seen)
            stretch <= {STRETCH_BITS{1'b1}};
        else if (|stretch)
            stretch <= stretch - 1'b1;
    end
    wire tx_word_active = (|stretch);

    // ------------------------------------------------------------------
    // Debug fields
    // ------------------------------------------------------------------
    wire [2:0] rx_state_ctl;
    sata_cdc_level #(.WIDTH(3)) u_rxstate_sync (
        .dst_clk (ctl_clk), .dst_rst_n (ctl_rst_cdc),
        .src_level (rx_state), .dst_level (rx_state_ctl)
    );

    wire [5:0] eng_state_gray = {
        bin2gray3(eng_dbg[31:29]), bin2gray3(eng_dbg[28:26])
    };
    wire [5:0] eng_state_ctl_gray;
    sata_cdc_level #(.WIDTH(6)) u_eng_state_ctl (
        .dst_clk   (ctl_clk),
        .dst_rst_n (ctl_rst_cdc),
        .src_level (eng_state_gray),
        .dst_level (eng_state_ctl_gray)
    );
    wire [5:0] eng_state_ctl = {
        gray2bin3(eng_state_ctl_gray[5:3]),
        gray2bin3(eng_state_ctl_gray[2:0])
    };
    wire eng_err_ctl;
    sata_cdc_level #(.WIDTH(1)) u_eng_err_ctl (
        .dst_clk   (ctl_clk),
        .dst_rst_n (ctl_rst_cdc),
        .src_level (eng_err_sticky),
        .dst_level (eng_err_ctl)
    );
    wire underflow_ctl;
    sata_cdc_level #(.WIDTH(1)) u_underflow_ctl (
        .dst_clk   (ctl_clk),
        .dst_rst_n (ctl_rst_cdc),
        .src_level (tx_underflow),
        .dst_level (underflow_ctl)
    );

    wire [7:0] align_g_ctl;
    sata_cdc_level #(.WIDTH(8)) u_align_sync (
        .dst_clk (ctl_clk), .dst_rst_n (ctl_rst_cdc),
        .src_level (align_gray), .dst_level (align_g_ctl)
    );
    wire [7:0] stall_g_ctl;
    sata_cdc_level #(.WIDTH(8)) u_stall_sync (
        .dst_clk (ctl_clk), .dst_rst_n (ctl_rst_cdc),
        .src_level (stall_gray), .dst_level (stall_g_ctl)
    );
    wire [7:0] align_bin = gray2bin8(align_g_ctl);
    wire [7:0] stall_bin = gray2bin8(stall_g_ctl);

    assign align_locked   = locked_ctl;
    assign link_hp7_done  = hp7_done_ctl;
    wire eng_hp8_ctl;
    sata_cdc_level #(.WIDTH(1)) u_eng_hp8_ctl (
        .dst_clk   (ctl_clk),
        .dst_rst_n (ctl_rst_cdc),
        .src_level (eng_hp8_tx),
        .dst_level (eng_hp8_ctl)
    );
    assign link_hp8_ready = hp7_done_ctl ? eng_hp8_ctl : hp8_ready_ctl;

    reg [31:0] dbg_r;
    reg [3:0]  link_state_r;
    always @(posedge ctl_clk or negedge ctl_rst_dbg) begin
        if (!ctl_rst_dbg) begin
            dbg_r        <= 32'b0;
            link_state_r <= 4'b0;
        end else begin
            dbg_r <= {eng_state_ctl[5:3], sync_seen_ctl, align_bin,
                      eng_state_ctl[2:0], (eng_err_ctl | underflow_ctl),
                      stall_bin, tx_word_active, rate_class_ctl,
                      hp7_done_ctl, link_hp8_ready};
            link_state_r <= (test_mode_ctl != 2'd0) ? 4'b0100
                                                    : {1'b0, rx_state_ctl};
        end
    end
    assign dbg_link   = dbg_r;
    assign link_state = link_state_r;

    // ------------------------------------------------------------------
    // Read-only event monitor (final TX words + raw RX frame starts).
    // It does not drive any functional link signal; counters are Gray-coded
    // for the console clock snapshot.
    // ------------------------------------------------------------------
    sata_link_event_mon #(.HBA_RX_VALIDATE_EN(HBA_RX_VALIDATE_EN)) u_event_mon (
        .tx_clk         (tx_clk),
        .tx_rst_n       (tx_rst_seam),
        .tx_wren        (tx_wren),
        .tx_data        (tx_data),
        .rx_clk         (rx_clk),
        .rx_rst_n       (rx_rst_eng),
        .rx_dword_valid (shared_dword_valid),
        .rx_d0          (shared_d0),
        .rx_d1          (shared_d1),
        .rx_k0          (shared_k0),
        .rx_k1          (shared_k1),
        .rx_disp0       (shared_disp0),
        .rx_disp1       (shared_disp1),
        .rx_dec0        (shared_dec0),
        .rx_dec1        (shared_dec1),
        .rx_fis_valid   (rx_fis_valid),
        .rx_fis_data    (rx_fis_data),
        .rx_fis_last    (rx_fis_last),
        .rx_fis_err     (rx_fis_err),
        .rx_d2h_pre     (eng_d2h_pre),
        .ctl_clk        (ctl_clk),
        .ctl_rst_n      (ctl_rst_dbg),
        .rok_clear      (rok_clear),
        .dbg_evt_gray   (dbg_evt_gray),
        .dbg_rxprim_gray(dbg_rxprim),
        .dbg_seq        (dbg_seq),
        .dbg_raw        (dbg_raw),
        .dbg_raw_flags  (dbg_raw_flags),
        .dbg_rok_seq    (dbg_rok_seq),
        .dbg_rok_raw    (dbg_rok_raw),
        .dbg_rok_meta   (dbg_rok_meta),
        .dbg_rok_p      (dbg_rok_p)
    );

    // ------------------------------------------------------------------
    // RX dword capture: armed by the engine's frame-closing R_OK strobe;
    // records the raw post-R_OK RX dword stream (SYNC gaps compressed).
    // Reset follows rx_rst_eng (POR chain), so program/link-r clears it.
    // ------------------------------------------------------------------
    wire [7:0] cap_page_rx;
    sata_cdc_level #(.WIDTH(8)) u_cap_page_cdc (
        .dst_clk   (rx_clk),
        .dst_rst_n (rx_rst_eng),
        .src_level (cap_page),
        .dst_level (cap_page_rx)
    );
    wire cap_req_rx;
    sata_cdc_level #(.WIDTH(1)) u_cap_req_cdc (
        .dst_clk   (rx_clk),
        .dst_rst_n (rx_rst_eng),
        .src_level (cap_req),
        .dst_level (cap_req_rx)
    );
    /* verilator lint_off PINCONNECTEMPTY */
    sata_link_capture #(
        .ENTRY_AW (9),
        .TO_AW    (20)
    ) u_capture (
        .clk         (rx_clk),
        .rst_n       (rx_rst_eng),
        .dword_valid (shared_dword_valid),
        .d0          (shared_d0),
        .d1          (shared_d1),
        .k0          (shared_k0),
        .k1          (shared_k1),
        .disp0       (shared_disp0),
        .disp1       (shared_disp1),
        .dec0        (shared_dec0),
        .dec1        (shared_dec1),
        .trig        (CAP_TRIG_R_OK ? tx_fis_done : 1'b0),
        .arm         (CAP_SOF_ARM ? cap_arm : 1'b0),
        .page        (cap_page_rx),
        .req         (cap_req_rx),
        .dump0       (cap_dump0),
        .dump1       (cap_dump1),
        .dump2       (cap_dump2),
        .dump3       (cap_dump3),
        .dump4       (cap_dump4),
        .dump5       (cap_dump5),
        .dbg_cap_gray(dbg_cap_gray)
    );
    /* verilator lint_on PINCONNECTEMPTY */

    // Read-only per-bit phase-trace tap.  These are independent diagnostic
    // levels (not an atomic rx_clk snapshot) and drive no functional logic.
    assign dbg_phase_trace = {
        1'b0,                         // [11] reserved
        sync_valid_raw,               // [10]
        (|shared_dec0) || (|shared_dec1), // [9]
        shared_dword_valid,           // [8]
        locked_raw,                   // [7]
        rx_streak_raw,                // [6:4]
        rx_state,                     // [3:1]
        rx_enable_rx                  // [0]
    };

endmodule
