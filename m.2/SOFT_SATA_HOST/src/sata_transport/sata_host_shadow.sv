// Host Shadow Register Block, transport state/direction shadow and SError
// model. This is an observation-only model: it watches the shared TX/RX FIS
// dword streams plus explicit error-cause events and never drives command,
// link or write behavior.
//
// Normative basis: SATA 3.2 10.5.5.3 (H2D write/BSY and Note 45 access
// control), 10.5.6.4/10.6.7 (Register D2H filing), 10.5.7.4/10.6.8 (Set
// Device Bits filing), 10.5.11.1/10.5.11.6/10.6.10 (PIO Setup filing),
// 10.6.2/10.6.7-10.6.12 (transport state/direction shadow), 13.1.1/13.1.3
// (reset values/DEV/interrupt rules), 14.2.3/15.4 (SError fields/filing).
// Bounded choices:
// - SError simultaneous set + W1C: set has priority;
// - reset values per 13.1.1 (Status 7Fh, other Command Block registers
//   FFh/FFFFh), no PHY device-presence 10ms model and no software read-clear
//   interface; the Device Reset command exception in Note 45 is not modeled.
// Unmapped SError bits stay 0 unless their input event is driven.

module sata_host_shadow (
    input  wire        clk,
    input  wire        rst_n,

    // Shared TX host FIS stream (sata_write_top tx_valid/tx_data/tx_last).
    input  wire        tx_valid,
    input  wire [31:0] tx_data,
    input  wire        tx_last,
    input  wire        tx_ready,
    input  wire        tx_done,
    input  wire        tx_err,
    input  wire        tx_abort,

    // Shared RX FIS dword stream (sata_write_top rx_valid/rx_data/rx_last).
    input  wire        rx_valid,
    input  wire [31:0] rx_data,
    input  wire        rx_last,
    input  wire        rx_err,

    // Explicit non-merged error-cause pulses (synchronous to clk). The
    // integration wrapper supplies synchronized PHY/OOB events and exact
    // link-engine cause pulses; standalone tests drive them directly.
    input  wire        err_crc,
    input  wire        err_decode,
    input  wire        err_disparity,
    input  wire        err_unknown_type,
    input  wire        err_handshake,
    input  wire        err_link_seq,
    input  wire        err_internal,
    input  wire        err_protocol,
    input  wire        phyrdy_change,
    input  wire        comwake_detect,
    input  wire        cominit_detect,
    input  wire        comreset_req,

    // Software SError write-1-to-clear (tied 0 by product top until a host
    // software register interface exists).
    input  wire [31:0] serr_w1c,

    output reg  [31:0] serror,
    output reg  [7:0]  shadow_command,
    output reg  [15:0] shadow_features,
    output reg  [47:0] shadow_lba,
    output reg  [15:0] shadow_count,
    output reg  [7:0]  shadow_device,
    output reg  [7:0]  shadow_control,
    output reg  [7:0]  shadow_icc,
    output reg  [31:0] shadow_aux,
    output reg  [7:0]  shadow_error,
    output reg  [7:0]  shadow_status,
    output reg         shadow_irq_pending,
    output reg  [3:0]  shadow_state,
    output reg  [2:0]  shadow_direction,
    output reg         shadow_error_sticky
);

    localparam [3:0] SS_IDLE          = 4'd0,
                     SS_CMD_TX        = 4'd1,
                     SS_CTRL_TX       = 4'd2,
                     SS_PIO_SETUP     = 4'd3,
                     SS_PIO_WAIT_D2H  = 4'd4,
                     SS_PIO_WAIT_H2D  = 4'd5,
                     SS_DMA_WAIT_D2H  = 4'd7,
                     SS_DMA_WAIT_H2D  = 4'd8,
                     SS_ERROR         = 4'd10;

    localparam [2:0] SD_NONE    = 3'd0,
                     SD_H2D     = 3'd1,
                     SD_D2H     = 3'd2,
                     SD_PIO_IN  = 3'd3,
                     SD_PIO_OUT = 3'd4,
                     SD_DMA_IN  = 3'd5,
                     SD_DMA_OUT = 3'd6;

    // SError bit positions per SATA 3.2 14.2.3 Figures 420-422.
    localparam integer SE_ERR_P  = 10,
                       SE_ERR_E  = 11,
                       SE_DIAG_N = 16,
                       SE_DIAG_W = 18,
                       SE_DIAG_B = 19,
                       SE_DIAG_D = 20,
                       SE_DIAG_C = 21,
                       SE_DIAG_H = 22,
                       SE_DIAG_S = 23,
                       SE_DIAG_T = 24,
                       SE_DIAG_F = 25,
                       SE_DIAG_X = 26;

    // ------------------------------------------------------------------
    // TX frame capture (Register H2D 27h 5 dwords; Data FIS 46h variable)
    // ------------------------------------------------------------------
    reg        tx_in_frame;
    reg [12:0] tx_beat;
    reg [31:0] tx_d0_q, tx_d1_q, tx_d2_q, tx_d3_q, tx_d4_q;

    wire        tx_accept_w  = tx_valid && tx_ready;
    wire        tx_end_1dw_w = tx_accept_w && !tx_abort && !tx_err && !rx_err
                               && !tx_in_frame && tx_last;
    wire        tx_end_nw_w  = tx_accept_w && !tx_abort && !tx_err && !rx_err
                               && tx_in_frame && tx_last;
    wire        tx_end_w     = tx_end_1dw_w | tx_end_nw_w;
    wire [12:0] tx_total_dw_w = tx_in_frame ? (tx_beat + 13'd1) : 13'd1;
    /* verilator lint_off UNUSEDSIGNAL */
    wire [31:0] txf_d0_w = tx_in_frame ? tx_d0_q : tx_data;
    wire [31:0] txf_d1_w = tx_in_frame ? ((tx_beat == 13'd1) ? tx_data : tx_d1_q) : 32'd0;
    wire [31:0] txf_d2_w = tx_in_frame ? ((tx_beat == 13'd2) ? tx_data : tx_d2_q) : 32'd0;
    wire [31:0] txf_d3_w = tx_in_frame ? ((tx_beat == 13'd3) ? tx_data : tx_d3_q) : 32'd0;
    wire [31:0] txf_d4_w = tx_in_frame ? ((tx_beat == 13'd4) ? tx_data : tx_d4_q) : 32'd0;
    wire [12:0] tx_payload_dw_w = (tx_total_dw_w > 13'd1)
                                  ? (tx_total_dw_w - 13'd1) : 13'd0;
    wire [16:0] tx_payload_bytes_w = {2'b00, tx_payload_dw_w, 2'b00};

    // ------------------------------------------------------------------
    // RX frame capture (fixed types up to 7 dwords + Data 46h variable)
    // ------------------------------------------------------------------
    reg        rx_in_frame;
    reg [12:0] rx_beat;
    reg [31:0] rx_d0_q, rx_d1_q, rx_d2_q, rx_d3_q, rx_d4_q;

    wire        rx_end_1dw_w = rx_valid && !rx_err && !rx_in_frame && rx_last;
    wire        rx_end_nw_w  = rx_valid && !rx_err && rx_in_frame && rx_last;
    wire        rx_end_w     = rx_end_1dw_w | rx_end_nw_w;
    wire [12:0] rx_total_dw_w = rx_in_frame ? (rx_beat + 13'd1) : 13'd1;
    wire [31:0] rxf_d0_w = rx_in_frame ? rx_d0_q : rx_data;
    wire [31:0] rxf_d1_w = rx_in_frame ? ((rx_beat == 13'd1) ? rx_data : rx_d1_q) : 32'd0;
    wire [31:0] rxf_d2_w = rx_in_frame ? ((rx_beat == 13'd2) ? rx_data : rx_d2_q) : 32'd0;
    wire [31:0] rxf_d3_w = rx_in_frame ? ((rx_beat == 13'd3) ? rx_data : rx_d3_q) : 32'd0;
    wire [31:0] rxf_d4_w = rx_in_frame ? ((rx_beat == 13'd4) ? rx_data : rx_d4_q) : 32'd0;
    wire [7:0]  rxf_type_w = rxf_d0_w[7:0];
    /* verilator lint_on UNUSEDSIGNAL */
    wire [12:0] rx_payload_dw_w = (rx_total_dw_w > 13'd1)
                                  ? (rx_total_dw_w - 13'd1) : 13'd0;
    wire [16:0] rx_payload_bytes_w = {2'b00, rx_payload_dw_w, 2'b00};

    // TX Data FIS start is useful for nothing except tracking; TX register
    // frame is solely an event at tx_end. RX Data start files PIO D=1
    // initial shadow registers (10.6.10 HTPS5 footnote a).
    wire rx_data_start_w = rx_valid && !rx_err && !rx_in_frame
                           && (rx_data[7:0] == 8'h46);

    // Pending PIO/DMA context for state/direction shadow and D0/D1 filing.
    reg        pending_pio_d1;
    reg [7:0]  pio1_status;
    reg [7:0]  pio1_error;
    reg [7:0]  pio1_e_status;
    reg [7:0]  pio1_device;
    reg [47:0] pio1_lba;
    reg [15:0] pio1_count;
    reg [15:0] pio1_tc;
    reg        pio1_int;

    reg        pending_pio_d0;
    reg [7:0]  pio0_e_status;
    reg [15:0] pio0_tc;

    reg        pending_dma;
    reg        dma_act_expected;
    reg        tx_link_pending;
    reg        tx_link_pio0;
    reg        tx_link_dma;

    reg        int_proto_err_pulse;
    reg        int_state_err_pulse;

    wire state_idle_like_w = (shadow_state == SS_IDLE)
                          || (shadow_state == SS_CMD_TX)
                          || (shadow_state == SS_CTRL_TX);

    // Payload-size check for PIO transfers (exact or one padded Word when
    // the byte count is even but not Dword-aligned).
    function automatic pio_size_ok(input [16:0] actual_bytes,
                                   input [15:0] expected_bytes);
        begin
            if ((expected_bytes != 16'd0) && (expected_bytes[0] == 1'b0)) begin
                if (expected_bytes[1:0] == 2'b10)
                    pio_size_ok = (actual_bytes == {1'b0, expected_bytes})
                                  || (actual_bytes
                                      == ({1'b0, expected_bytes} + 17'd2));
                else
                    pio_size_ok = (actual_bytes == {1'b0, expected_bytes});
            end else begin
                pio_size_ok = 1'b0;
            end
        end
    endfunction

    // ------------------------------------------------------------------
    // Main observer / filing state machine
    // ------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_in_frame <= 1'b0;
            tx_beat <= 13'd0;
            tx_d0_q <= 32'd0; tx_d1_q <= 32'd0; tx_d2_q <= 32'd0;
            tx_d3_q <= 32'd0; tx_d4_q <= 32'd0;
            rx_in_frame <= 1'b0;
            rx_beat <= 13'd0;
            rx_d0_q <= 32'd0; rx_d1_q <= 32'd0; rx_d2_q <= 32'd0;
            rx_d3_q <= 32'd0; rx_d4_q <= 32'd0;
            shadow_command <= 8'hFF;
            shadow_features <= 16'hFFFF;
            shadow_lba <= 48'hFFFF_FFFF_FFFF;
            shadow_count <= 16'hFFFF;
            shadow_device <= 8'hFF;
            shadow_control <= 8'h00;
            shadow_icc <= 8'h00;
            shadow_aux <= 32'd0;
            shadow_error <= 8'hFF;
            shadow_status <= 8'h7F;
            shadow_irq_pending <= 1'b0;
            shadow_state <= SS_IDLE;
            shadow_direction <= SD_NONE;
            shadow_error_sticky <= 1'b0;
            pending_pio_d1 <= 1'b0;
            pending_pio_d0 <= 1'b0;
            pio1_status <= 8'd0; pio1_error <= 8'd0; pio1_e_status <= 8'd0;
            pio1_device <= 8'd0; pio1_lba <= 48'd0; pio1_count <= 16'd0;
            pio1_tc <= 16'd0; pio1_int <= 1'b0;
            pio0_e_status <= 8'd0;
            pio0_tc <= 16'd0;
            pending_dma <= 1'b0;
            dma_act_expected <= 1'b0;
            tx_link_pending <= 1'b0;
            tx_link_pio0 <= 1'b0;
            tx_link_dma <= 1'b0;
            int_proto_err_pulse <= 1'b0;
            int_state_err_pulse <= 1'b0;
        end else begin
            int_proto_err_pulse <= 1'b0;
            int_state_err_pulse <= 1'b0;

            // ---------------- TX frame capture ----------------
            // Capture is qualified by tx_ready: host engines hold tx_valid
            // and tx_data stable across link backpressure stalls.
            if (tx_abort) begin
                if (pending_pio_d1 || pending_pio_d0 || pending_dma
                    || tx_in_frame || rx_in_frame || tx_link_pending
                    || ((shadow_state != SS_IDLE)
                        && (shadow_state != SS_ERROR))) begin
                    shadow_error_sticky <= 1'b1;
                end
                shadow_direction <= SD_NONE;
                shadow_state <= SS_IDLE;
                pending_pio_d1 <= 1'b0;
                pending_pio_d0 <= 1'b0;
                pending_dma <= 1'b0;
                dma_act_expected <= 1'b0;
                tx_link_pending <= 1'b0;
                tx_link_pio0 <= 1'b0;
                tx_link_dma <= 1'b0;
                tx_in_frame <= 1'b0;
                tx_beat <= 13'd0;
                rx_in_frame <= 1'b0;
                rx_beat <= 13'd0;
            end else if (tx_err) begin
                if (pending_pio_d1 || pending_pio_d0 || pending_dma
                    || tx_in_frame || rx_in_frame || tx_link_pending
                    || ((shadow_state != SS_IDLE)
                        && (shadow_state != SS_ERROR))) begin
                    shadow_error_sticky <= 1'b1;
                end
                shadow_direction <= SD_NONE;
                shadow_state <= SS_IDLE;
                pending_pio_d1 <= 1'b0;
                pending_pio_d0 <= 1'b0;
                pending_dma <= 1'b0;
                dma_act_expected <= 1'b0;
                tx_link_pending <= 1'b0;
                tx_link_pio0 <= 1'b0;
                tx_link_dma <= 1'b0;
                tx_in_frame <= 1'b0;
                tx_beat <= 13'd0;
                rx_in_frame <= 1'b0;
                rx_beat <= 13'd0;
            end else if (!rx_err && tx_accept_w) begin
                if (!tx_in_frame) begin
                    tx_d0_q <= tx_data;
                    tx_d1_q <= 32'd0; tx_d2_q <= 32'd0;
                    tx_d3_q <= 32'd0; tx_d4_q <= 32'd0;
                    tx_beat <= 13'd1;
                    tx_in_frame <= !tx_last;
                end else begin
                    case (tx_beat)
                        13'd1: tx_d1_q <= tx_data;
                        13'd2: tx_d2_q <= tx_data;
                        13'd3: tx_d3_q <= tx_data;
                        13'd4: tx_d4_q <= tx_data;
                        default: ;
                    endcase
                    if (tx_beat != 13'h1FFF)
                        tx_beat <= tx_beat + 13'd1;
                    if (tx_last)
                        tx_in_frame <= 1'b0;
                end
            end

            // ---------------- RX frame capture ----------------
            if (tx_abort || tx_err) begin
                rx_in_frame <= 1'b0;
                rx_beat <= 13'd0;
            end else if (rx_err) begin
                rx_in_frame <= 1'b0;
                rx_beat <= 13'd0;
                tx_in_frame <= 1'b0;
                tx_beat <= 13'd0;
                if (pending_pio_d1 || pending_pio_d0 || pending_dma
                    || tx_in_frame || rx_in_frame || tx_link_pending
                    || ((shadow_state != SS_IDLE)
                        && (shadow_state != SS_ERROR))) begin
                    shadow_error_sticky <= 1'b1;
                end
                shadow_direction <= SD_NONE;
                shadow_state <= SS_IDLE;
                pending_pio_d1 <= 1'b0;
                pending_pio_d0 <= 1'b0;
                pending_dma <= 1'b0;
                dma_act_expected <= 1'b0;
                tx_link_pending <= 1'b0;
                tx_link_pio0 <= 1'b0;
                tx_link_dma <= 1'b0;
            end else if (rx_valid) begin
                if (!rx_in_frame) begin
                    rx_d0_q <= rx_data;
                    rx_d1_q <= 32'd0; rx_d2_q <= 32'd0; rx_d3_q <= 32'd0;
                    rx_d4_q <= 32'd0;
                    rx_beat <= 13'd1;
                    rx_in_frame <= !rx_last;
                end else begin
                    case (rx_beat)
                        13'd1: rx_d1_q <= rx_data;
                        13'd2: rx_d2_q <= rx_data;
                        13'd3: rx_d3_q <= rx_data;
                        13'd4: rx_d4_q <= rx_data;
                        default: ;
                    endcase
                    if (rx_beat != 13'h1FFF)
                        rx_beat <= rx_beat + 13'd1;
                    if (rx_last)
                        rx_in_frame <= 1'b0;
                end
            end

            // ---------------- RX Data FIS start: PIO D=1 initial filing ----------------
            if (!tx_abort && !tx_err && rx_data_start_w && pending_pio_d1
                && (shadow_state == SS_PIO_WAIT_D2H)) begin
                // 10.5.11.6 / 10.6.10 HTPS5:1 + footnote a: data available,
                // transfer starting register content into Shadow registers
                // and reflect the Interrupt bit.
                shadow_error <= pio1_error;
                shadow_status <= pio1_status;
                shadow_device <= pio1_device;
                shadow_lba <= pio1_lba;
                shadow_count <= pio1_count;
                shadow_irq_pending <= pio1_int;
                shadow_state <= SS_PIO_WAIT_D2H;
                shadow_direction <= SD_PIO_IN;
            end

            // ---------------- TX frame end processing ----------------
            if (tx_end_w) begin
                if ((txf_d0_w[7:0] == 8'h27) && (tx_total_dw_w == 13'd5)) begin
                    // Register H2D: C=1 command or C=0 Device Control.
                    if (txf_d0_w[15]) begin
                        if (!state_idle_like_w) begin
                            shadow_error_sticky <= 1'b1;
                            int_state_err_pulse <= 1'b1;
                            shadow_direction <= SD_NONE;
                            shadow_state <= SS_IDLE;
                            pending_pio_d1 <= 1'b0;
                            pending_pio_d0 <= 1'b0;
                            pending_dma <= 1'b0;
                            dma_act_expected <= 1'b0;
                            tx_link_pending <= 1'b0;
                            tx_link_pio0 <= 1'b0;
                            tx_link_dma <= 1'b0;
                        end else begin
                            // Note 45: ignore command-block writes while
                            // BSY or DRQ is set (Device Reset exception
                            // is an explicitly documented limitation).
                            pending_pio_d1 <= 1'b0;
                            pending_pio_d0 <= 1'b0;
                            pending_dma <= 1'b0;
                            dma_act_expected <= 1'b0;
                            tx_link_pending <= 1'b0;
                            tx_link_pio0 <= 1'b0;
                            tx_link_dma <= 1'b0;
                            if (!shadow_status[7] && !shadow_status[3]) begin
                                shadow_command <= txf_d0_w[23:16];
                                shadow_features <= {txf_d2_w[31:24],
                                                    txf_d0_w[31:24]};
                                shadow_device <= txf_d1_w[31:24];
                                shadow_lba <= {txf_d2_w[23:0],
                                               txf_d1_w[23:0]};
                                shadow_count <= txf_d3_w[15:0];
                                shadow_control <= txf_d3_w[31:24];
                                shadow_icc <= txf_d3_w[23:16];
                                shadow_aux <= txf_d4_w;
                                // 13.1.3: set BSY only for Device 0
                                // (DEV bit = Device register bit 4).
                                if (!txf_d1_w[28])
                                    shadow_status[7] <= 1'b1;
                                if (!txf_d1_w[28])
                                    shadow_irq_pending <= 1'b0;
                            end
                            shadow_state <= SS_CMD_TX;
                            shadow_direction <= SD_H2D;
                        end
                    end else begin
                        // C=0 Device Control write: update Control; BSY only
                        // on SRST 0->1 (SRST = Device Control bit 2).
                        if ((shadow_state == SS_ERROR)
                            || (!state_idle_like_w && !txf_d3_w[26])) begin
                            shadow_error_sticky <= 1'b1;
                            int_state_err_pulse <= 1'b1;
                            shadow_direction <= SD_NONE;
                            shadow_state <= SS_IDLE;
                            pending_pio_d1 <= 1'b0;
                            pending_pio_d0 <= 1'b0;
                            pending_dma <= 1'b0;
                            dma_act_expected <= 1'b0;
                            tx_link_pending <= 1'b0;
                            tx_link_pio0 <= 1'b0;
                            tx_link_dma <= 1'b0;
                        end else begin
                            if (!shadow_control[2] && txf_d3_w[26])
                                shadow_status[7] <= 1'b1;
                            shadow_control <= txf_d3_w[31:24];
                            if (txf_d3_w[26]) begin
                                shadow_irq_pending <= 1'b0;
                                // SRST asserts a host transport reset;
                                // drop any pending data context/response.
                                pending_pio_d1 <= 1'b0;
                                pending_pio_d0 <= 1'b0;
                                pending_dma <= 1'b0;
                                dma_act_expected <= 1'b0;
                                tx_link_pending <= 1'b0;
                                tx_link_pio0 <= 1'b0;
                                tx_link_dma <= 1'b0;
                            end
                            shadow_state <= SS_CTRL_TX;
                            shadow_direction <= SD_H2D;
                        end
                    end
                end else if (txf_d0_w[7:0] == 8'h46) begin
                    // TX Data FIS: legal only in a host-to-device data wait.
                    if (shadow_state == SS_PIO_WAIT_H2D && pending_pio_d0) begin
                        if (pio_size_ok(tx_payload_bytes_w, pio0_tc)) begin
                            // Link completion (tx_done/tx_err) decides the
                            // final filing; local stream end only arms it.
                            pending_pio_d0 <= 1'b0;
                            tx_link_pending <= 1'b1;
                            tx_link_pio0 <= 1'b1;
                            tx_link_dma <= 1'b0;
                        end else begin
                            shadow_error_sticky <= 1'b1;
                            int_proto_err_pulse <= 1'b1;
                            shadow_direction <= SD_NONE;
                            shadow_state <= SS_IDLE;
                            pending_pio_d0 <= 1'b0;
                            tx_link_pending <= 1'b0;
                            tx_link_pio0 <= 1'b0;
                            tx_link_dma <= 1'b0;
                        end
                    end else if (shadow_state == SS_DMA_WAIT_H2D
                                 && pending_dma && !dma_act_expected) begin
                        pending_dma <= 1'b0;
                        dma_act_expected <= 1'b0;
                        tx_link_pending <= 1'b1;
                        tx_link_pio0 <= 1'b0;
                        tx_link_dma <= 1'b1;
                        shadow_direction <= SD_DMA_OUT;
                    end else begin
                        shadow_error_sticky <= 1'b1;
                        int_state_err_pulse <= 1'b1;
                        shadow_direction <= SD_NONE;
                        shadow_state <= SS_IDLE;
                        pending_pio_d1 <= 1'b0;
                        pending_pio_d0 <= 1'b0;
                        pending_dma <= 1'b0;
                        dma_act_expected <= 1'b0;
                        tx_link_pending <= 1'b0;
                        tx_link_pio0 <= 1'b0;
                        tx_link_dma <= 1'b0;
                    end
                end else begin
                    // Unexpected/malformed TX frame type: protocol error.
                    shadow_error_sticky <= 1'b1;
                    int_proto_err_pulse <= 1'b1;
                    shadow_direction <= SD_NONE;
                    shadow_state <= SS_IDLE;
                    pending_pio_d1 <= 1'b0;
                    pending_pio_d0 <= 1'b0;
                    pending_dma <= 1'b0;
                    dma_act_expected <= 1'b0;
                    tx_link_pending <= 1'b0;
                    tx_link_pio0 <= 1'b0;
                    tx_link_dma <= 1'b0;
                end
            end

            // TX Data link completion. Link tx_done arrives after the
            // local TX dword stream ends; a link tx_err/tx_abort above
            // clears the pending filing without touching shadow_status.
            if (!tx_abort && !tx_err && !rx_err && tx_done && tx_link_pending) begin
                if (tx_link_pio0) begin
                    shadow_status <= pio0_e_status;
                    shadow_direction <= SD_PIO_OUT;
                end else if (tx_link_dma) begin
                    shadow_direction <= SD_DMA_OUT;
                end
                tx_link_pending <= 1'b0;
                tx_link_pio0 <= 1'b0;
                tx_link_dma <= 1'b0;
                shadow_state <= SS_IDLE;
            end

            // ---------------- RX frame end processing ----------------
            if (!tx_abort && !tx_err && rx_end_w) begin
                case (rxf_type_w)
                    8'h34: begin
                        if (rx_total_dw_w != 13'd5) begin
                            shadow_error_sticky <= 1'b1;
                            int_proto_err_pulse <= 1'b1;
                            shadow_direction <= SD_NONE;
                            shadow_state <= SS_IDLE;
                            pending_pio_d1 <= 1'b0;
                            pending_pio_d0 <= 1'b0;
                            pending_dma <= 1'b0;
                            dma_act_expected <= 1'b0;
                            tx_link_pending <= 1'b0;
                            tx_link_pio0 <= 1'b0;
                            tx_link_dma <= 1'b0;
                        end else if (!(state_idle_like_w
                                       || (shadow_state == SS_PIO_WAIT_D2H))) begin
                            shadow_error_sticky <= 1'b1;
                            int_state_err_pulse <= 1'b1;
                            shadow_direction <= SD_NONE;
                            shadow_state <= SS_IDLE;
                            pending_pio_d1 <= 1'b0;
                            pending_pio_d0 <= 1'b0;
                            pending_dma <= 1'b0;
                            dma_act_expected <= 1'b0;
                            tx_link_pending <= 1'b0;
                            tx_link_pio0 <= 1'b0;
                            tx_link_dma <= 1'b0;
                        end else begin
                            // 10.5.6.4 discard when both BSY and DRQ clear.
                            if (shadow_status[7] || shadow_status[3]) begin
                                shadow_error <= rxf_d0_w[31:24];
                                shadow_status <= rxf_d0_w[23:16];
                                shadow_device <= rxf_d1_w[31:24];
                                shadow_lba <= {rxf_d2_w[23:0],
                                               rxf_d1_w[23:0]};
                                shadow_count <= rxf_d3_w[15:0];
                                if (rxf_d0_w[14])
                                    shadow_irq_pending <= 1'b1;
                            end
                            // D2H is terminal/intervening: clear pending
                            // PIO/DMA data context so later Data cannot
                            // reuse an old Setup.
                            pending_pio_d1 <= 1'b0;
                            pending_pio_d0 <= 1'b0;
                            pending_dma <= 1'b0;
                            dma_act_expected <= 1'b0;
                            tx_link_pending <= 1'b0;
                            tx_link_pio0 <= 1'b0;
                            tx_link_dma <= 1'b0;
                            shadow_direction <= SD_D2H;
                            shadow_state <= SS_IDLE;
                        end
                    end
                    8'hA1: begin
                        if (rx_total_dw_w != 13'd2) begin
                            shadow_error_sticky <= 1'b1;
                            int_proto_err_pulse <= 1'b1;
                            shadow_direction <= SD_NONE;
                            shadow_state <= SS_IDLE;
                            pending_pio_d1 <= 1'b0;
                            pending_pio_d0 <= 1'b0;
                            pending_dma <= 1'b0;
                            dma_act_expected <= 1'b0;
                            tx_link_pending <= 1'b0;
                            tx_link_pio0 <= 1'b0;
                            tx_link_dma <= 1'b0;
                        end else if (!state_idle_like_w) begin
                            shadow_error_sticky <= 1'b1;
                            int_state_err_pulse <= 1'b1;
                            shadow_direction <= SD_NONE;
                            shadow_state <= SS_IDLE;
                            pending_pio_d1 <= 1'b0;
                            pending_pio_d0 <= 1'b0;
                            pending_dma <= 1'b0;
                            dma_act_expected <= 1'b0;
                            tx_link_pending <= 1'b0;
                            tx_link_pio0 <= 1'b0;
                            tx_link_dma <= 1'b0;
                        end else begin
                            shadow_error <= rxf_d0_w[31:24];
                            shadow_status[6:4] <= rxf_d0_w[22:20];
                            shadow_status[2:0] <= rxf_d0_w[18:16];
                            if (rxf_d0_w[14]
                                && !shadow_status[7] && !shadow_status[3])
                                shadow_irq_pending <= 1'b1;
                            pending_pio_d1 <= 1'b0;
                            pending_pio_d0 <= 1'b0;
                            pending_dma <= 1'b0;
                            dma_act_expected <= 1'b0;
                            tx_link_pending <= 1'b0;
                            tx_link_pio0 <= 1'b0;
                            tx_link_dma <= 1'b0;
                            shadow_direction <= SD_D2H;
                            shadow_state <= SS_IDLE;
                        end
                    end
                    8'h58: begin
                        if (rx_total_dw_w != 13'd3) begin
                            shadow_error_sticky <= 1'b1;
                            int_proto_err_pulse <= 1'b1;
                            shadow_direction <= SD_NONE;
                            shadow_state <= SS_IDLE;
                            pending_pio_d1 <= 1'b0;
                            pending_pio_d0 <= 1'b0;
                            pending_dma <= 1'b0;
                            dma_act_expected <= 1'b0;
                            tx_link_pending <= 1'b0;
                            tx_link_pio0 <= 1'b0;
                            tx_link_dma <= 1'b0;
                        end else if (!state_idle_like_w) begin
                            shadow_error_sticky <= 1'b1;
                            int_state_err_pulse <= 1'b1;
                            shadow_direction <= SD_NONE;
                            shadow_state <= SS_IDLE;
                            pending_pio_d1 <= 1'b0;
                            pending_pio_d0 <= 1'b0;
                            pending_dma <= 1'b0;
                            dma_act_expected <= 1'b0;
                            tx_link_pending <= 1'b0;
                            tx_link_pio0 <= 1'b0;
                            tx_link_dma <= 1'b0;
                        end else begin
                            pending_pio_d1 <= 1'b0;
                            pending_pio_d0 <= 1'b0;
                            pending_dma <= 1'b0;
                            dma_act_expected <= 1'b0;
                            tx_link_pending <= 1'b0;
                            tx_link_pio0 <= 1'b0;
                            tx_link_dma <= 1'b0;
                            shadow_direction <= SD_D2H;
                            shadow_state <= SS_IDLE;
                        end
                    end
                    8'h5F: begin
                        if (rx_total_dw_w != 13'd5) begin
                            shadow_error_sticky <= 1'b1;
                            int_proto_err_pulse <= 1'b1;
                            shadow_direction <= SD_NONE;
                            shadow_state <= SS_IDLE;
                            pending_pio_d1 <= 1'b0;
                            pending_pio_d0 <= 1'b0;
                            pending_dma <= 1'b0;
                            dma_act_expected <= 1'b0;
                            tx_link_pending <= 1'b0;
                            tx_link_pio0 <= 1'b0;
                            tx_link_dma <= 1'b0;
                        end else if (!((shadow_state == SS_IDLE)
                                       || (shadow_state == SS_CMD_TX))) begin
                            shadow_error_sticky <= 1'b1;
                            int_state_err_pulse <= 1'b1;
                            shadow_direction <= SD_NONE;
                            shadow_state <= SS_IDLE;
                            pending_pio_d1 <= 1'b0;
                            pending_pio_d0 <= 1'b0;
                            pending_dma <= 1'b0;
                            dma_act_expected <= 1'b0;
                            tx_link_pending <= 1'b0;
                            tx_link_pio0 <= 1'b0;
                            tx_link_dma <= 1'b0;
                        end else begin
                            // PIO Setup fields: DW0 Error/Status/I/D/PM,
                            // DW1 Device/LBA[23:0], DW2 LBA[47:24],
                            // DW3 E_Status + Count[15:0], DW4 Transfer Count.
                            pending_pio_d1 <= rxf_d0_w[13];
                            pending_pio_d0 <= ~rxf_d0_w[13];
                            pending_dma <= 1'b0;
                            dma_act_expected <= 1'b0;
                            tx_link_pending <= 1'b0;
                            tx_link_pio0 <= 1'b0;
                            tx_link_dma <= 1'b0;
                            pio1_status <= rxf_d0_w[23:16];
                            pio1_error <= rxf_d0_w[31:24];
                            pio1_device <= rxf_d1_w[31:24];
                            pio1_lba <= {rxf_d2_w[23:0], rxf_d1_w[23:0]};
                            pio1_count <= rxf_d3_w[15:0];
                            pio1_e_status <= rxf_d3_w[31:24];
                            pio1_tc <= rxf_d4_w[15:0];
                            pio1_int <= rxf_d0_w[14];
                            pio0_e_status <= rxf_d3_w[31:24];
                            pio0_tc <= rxf_d4_w[15:0];
                            shadow_state <= SS_PIO_SETUP;
                            shadow_direction <= SD_D2H;
                            if (rxf_d0_w[13]) begin
                                // D=1: wait for device Data; initial filing
                                // occurs at RX Data start.
                                shadow_state <= SS_PIO_WAIT_D2H;
                                shadow_direction <= SD_PIO_IN;
                            end else begin
                                // D=0 HTPS2:1: place initial register content
                                // into shadow registers, load byte count, set
                                // interrupt pending if FIS I bit set.
                                shadow_error <= rxf_d0_w[31:24];
                                shadow_status <= rxf_d0_w[23:16];
                                shadow_device <= rxf_d1_w[31:24];
                                shadow_lba <= {rxf_d2_w[23:0],
                                               rxf_d1_w[23:0]};
                                shadow_count <= rxf_d3_w[15:0];
                                if (rxf_d0_w[14])
                                    shadow_irq_pending <= 1'b1;
                                shadow_state <= SS_PIO_WAIT_H2D;
                                shadow_direction <= SD_PIO_OUT;
                            end
                        end
                    end
                    8'h41: begin
                        if (rx_total_dw_w != 13'd7) begin
                            shadow_error_sticky <= 1'b1;
                            int_proto_err_pulse <= 1'b1;
                            shadow_direction <= SD_NONE;
                            shadow_state <= SS_IDLE;
                            pending_pio_d1 <= 1'b0;
                            pending_pio_d0 <= 1'b0;
                            pending_dma <= 1'b0;
                            dma_act_expected <= 1'b0;
                            tx_link_pending <= 1'b0;
                            tx_link_pio0 <= 1'b0;
                            tx_link_dma <= 1'b0;
                        end else if (!((shadow_state == SS_IDLE)
                                       || (shadow_state == SS_CMD_TX))) begin
                            shadow_error_sticky <= 1'b1;
                            int_state_err_pulse <= 1'b1;
                            shadow_direction <= SD_NONE;
                            shadow_state <= SS_IDLE;
                            pending_pio_d1 <= 1'b0;
                            pending_pio_d0 <= 1'b0;
                            pending_dma <= 1'b0;
                            dma_act_expected <= 1'b0;
                            tx_link_pending <= 1'b0;
                            tx_link_pio0 <= 1'b0;
                            tx_link_dma <= 1'b0;
                        end else begin
                            pending_pio_d1 <= 1'b0;
                            pending_pio_d0 <= 1'b0;
                            pending_dma <= 1'b1;
                            dma_act_expected <= !rxf_d0_w[13] && !rxf_d0_w[15];
                            tx_link_pending <= 1'b0;
                            tx_link_pio0 <= 1'b0;
                            tx_link_dma <= 1'b0;
                            shadow_state <= rxf_d0_w[13]
                                            ? SS_DMA_WAIT_D2H
                                            : SS_DMA_WAIT_H2D;
                            shadow_direction <= rxf_d0_w[13]
                                                ? SD_DMA_IN : SD_DMA_OUT;
                        end
                    end
                    8'h39: begin
                        if (rx_total_dw_w != 13'd1) begin
                            shadow_error_sticky <= 1'b1;
                            int_proto_err_pulse <= 1'b1;
                            shadow_direction <= SD_NONE;
                            shadow_state <= SS_IDLE;
                            pending_pio_d1 <= 1'b0;
                            pending_pio_d0 <= 1'b0;
                            pending_dma <= 1'b0;
                            dma_act_expected <= 1'b0;
                            tx_link_pending <= 1'b0;
                            tx_link_pio0 <= 1'b0;
                            tx_link_dma <= 1'b0;
                        end else if (shadow_state != SS_DMA_WAIT_H2D
                                     || !pending_dma
                                     || !dma_act_expected) begin
                            shadow_error_sticky <= 1'b1;
                            int_state_err_pulse <= 1'b1;
                            shadow_direction <= SD_NONE;
                            shadow_state <= SS_IDLE;
                            pending_pio_d1 <= 1'b0;
                            pending_pio_d0 <= 1'b0;
                            pending_dma <= 1'b0;
                            dma_act_expected <= 1'b0;
                            tx_link_pending <= 1'b0;
                            tx_link_pio0 <= 1'b0;
                            tx_link_dma <= 1'b0;
                        end else begin
                            dma_act_expected <= 1'b0;
                            shadow_direction <= SD_D2H;
                        end
                    end
                    8'h46: begin
                        if (rx_total_dw_w < 13'd2) begin
                            shadow_error_sticky <= 1'b1;
                            int_proto_err_pulse <= 1'b1;
                            shadow_direction <= SD_NONE;
                            shadow_state <= SS_IDLE;
                            pending_pio_d1 <= 1'b0;
                            pending_pio_d0 <= 1'b0;
                            pending_dma <= 1'b0;
                            dma_act_expected <= 1'b0;
                            tx_link_pending <= 1'b0;
                            tx_link_pio0 <= 1'b0;
                            tx_link_dma <= 1'b0;
                        end else if (shadow_state == SS_PIO_WAIT_D2H
                                     && pending_pio_d1) begin
                            if (pio_size_ok(rx_payload_bytes_w, pio1_tc)) begin
                                shadow_status <= pio1_e_status;
                                shadow_direction <= SD_PIO_IN;
                            end else begin
                                shadow_error_sticky <= 1'b1;
                                int_proto_err_pulse <= 1'b1;
                                shadow_direction <= SD_NONE;
                            end
                            pending_pio_d1 <= 1'b0;
                            shadow_state <= SS_IDLE;
                        end else if (shadow_state == SS_DMA_WAIT_D2H
                                     && pending_dma) begin
                            // DMA Data FIS: direction/state shadow only;
                            // DMA controller/count behavior is out of scope.
                            shadow_direction <= SD_DMA_IN;
                            shadow_state <= SS_IDLE;
                            pending_dma <= 1'b0;
                            dma_act_expected <= 1'b0;
                        end else begin
                            shadow_error_sticky <= 1'b1;
                            int_state_err_pulse <= 1'b1;
                            shadow_direction <= SD_NONE;
                            shadow_state <= SS_IDLE;
                            pending_pio_d1 <= 1'b0;
                            pending_pio_d0 <= 1'b0;
                            pending_dma <= 1'b0;
                            dma_act_expected <= 1'b0;
                            tx_link_pending <= 1'b0;
                            tx_link_pio0 <= 1'b0;
                            tx_link_dma <= 1'b0;
                        end
                    end
                    default: begin
                        // Unknown type: protocol error; link cause event
                        // separately files DIAG.F when it is a good-CRC
                        // unrecognized FIS.
                        shadow_error_sticky <= 1'b1;
                        int_proto_err_pulse <= 1'b1;
                        shadow_direction <= SD_NONE;
                        shadow_state <= SS_IDLE;
                        pending_pio_d1 <= 1'b0;
                        pending_pio_d0 <= 1'b0;
                        pending_dma <= 1'b0;
                        dma_act_expected <= 1'b0;
                        tx_link_pending <= 1'b0;
                        tx_link_pio0 <= 1'b0;
                        tx_link_dma <= 1'b0;
                    end
                endcase
            end

            // 13.1.3: a COMRESET request clears the interrupt-pending flag.
            if (comreset_req)
                shadow_irq_pending <= 1'b0;
        end
    end

    // ------------------------------------------------------------------
    // SError register: set-priority over W1C per user decision.
    // ------------------------------------------------------------------
    reg [31:0] serr_set_w;
    always @* begin
        serr_set_w = 32'd0;
        if (err_crc)
            serr_set_w[SE_DIAG_C] = 1'b1;
        if (err_decode)
            serr_set_w[SE_DIAG_B] = 1'b1;
        if (err_disparity)
            serr_set_w[SE_DIAG_D] = 1'b1;
        if (err_unknown_type)
            serr_set_w[SE_DIAG_F] = 1'b1;
        if (err_handshake)
            serr_set_w[SE_DIAG_H] = 1'b1;
        if (err_link_seq)
            serr_set_w[SE_DIAG_S] = 1'b1;
        if (err_internal)
            serr_set_w[SE_ERR_E] = 1'b1;
        if (err_protocol || int_proto_err_pulse)
            serr_set_w[SE_ERR_P] = 1'b1;
        if (int_state_err_pulse)
            serr_set_w[SE_DIAG_T] = 1'b1;
        if (phyrdy_change)
            serr_set_w[SE_DIAG_N] = 1'b1;
        if (comwake_detect)
            serr_set_w[SE_DIAG_W] = 1'b1;
        if (cominit_detect)
            serr_set_w[SE_DIAG_X] = 1'b1;
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            serror <= 32'd0;
        end else begin
            serror <= (serror & ~serr_w1c) | serr_set_w;
        end
    end

endmodule
