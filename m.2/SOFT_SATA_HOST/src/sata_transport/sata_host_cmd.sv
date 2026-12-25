module sata_host_cmd #(
    parameter integer TIMEOUT_BITS = 26,
    parameter integer MAX_DATA_DWORDS = 2048
) (
    input  wire        clk,
    input  wire        rst_n,

    input  wire        tx_enable,
    input  wire        req,
    input  wire [7:0]  command,
    input  wire [7:0]  c_port,
    input  wire [15:0] features,
    input  wire [47:0] lba,
    input  wire [15:0] count,
    input  wire [7:0]  device,
    input  wire [7:0]  control,
    input  wire [7:0]  icc,
    input  wire [31:0] aux,
    input  wire [15:0] expected_dwords,
    input  wire [7:0]  sectors,
    input  wire        dma_mode,
    input  wire        is_control,

    output reg         tx_valid,
    output wire [31:0] tx_data,
    output wire        tx_last,
    input  wire        tx_ready,
    input  wire        tx_done,
    input  wire        tx_err,
    input  wire        link_abort,
    output wire        tx_abort,

    input  wire        rx_valid,
    input  wire [31:0] rx_data,
    input  wire        rx_last,
    input  wire        rx_err,
    output wire        rx_ready,

    output wire        data_we,
    output wire [15:0] data_addr,
    output wire [31:0] data,
    output wire [15:0] data_count,
    output wire [7:0]  active_sectors,

    output wire [31:0] status,
    output wire [31:0] rx_d0,
    output wire        req_clear,
    output wire        cfg_error,
    output wire        req_drop,
    output wire        busy,
    output wire        active_read_ext,

    // C3-C1 action-event observations. These are host-side events; they do
    // not acknowledge, retry, or complete a command.
    output reg         async_pending,
    output reg  [7:0]  async_status,
    output reg  [7:0]  async_error,
    output reg         async_notify,
    output reg         async_int,
    output reg  [3:0]  async_pmport,
    output reg  [31:0] async_sactive,
    output reg         bist_unsupported,
    output reg         dma_activate_seen,
    output reg  [3:0]  dma_activate_pmport,

    // C3-C2b passive DMA-path / pending-FIS observations.
    output reg         pending_fis_seen,
    output wire [31:0] dma_path_status
);

    localparam [2:0] ST_IDLE      = 3'd0,
                     ST_LOAD      = 3'd1,
                     ST_WAIT_DONE = 3'd2,
                     ST_WAIT_RESP = 3'd3,
                     ST_DONE      = 3'd4,
                     ST_ABORT     = 3'd5;

    localparam [16:0] DWORDS_PER_SECTOR = 17'd128;
    localparam [16:0] MAX_DW = 17'(MAX_DATA_DWORDS);

    reg [2:0]  state;
    reg [2:0]  idx;
    reg [TIMEOUT_BITS-1:0] timer;

    reg        send_pending;
    reg        req_drop_q;
    reg        cfg_error_q;
    reg        tx_done_q;
    reg        tx_err_q;
    reg        done_q;
    reg        rx_err_q;
    reg        capture_en;
    reg        setup_echo_q;
    reg        setup_echo_latched;
    reg [47:0] setup_expected_lba_q;

    reg [7:0]  cmd_q;
    reg [7:0]  c_port_q;
    reg [15:0] features_q;
    reg [47:0] lba_q;
    reg [15:0] count_q;
    reg [7:0]  device_q;
    reg [7:0]  control_q;
    reg [7:0]  icc_q;
    reg [31:0] aux_q;
    reg [15:0] expected_q;
    reg [7:0]  sectors_q;
    reg        dma_mode_q;
    reg        is_control_q;

    reg [7:0]  pend_cmd;
    reg [7:0]  pend_c_port;
    reg [15:0] pend_features;
    reg [47:0] pend_lba;
    reg [15:0] pend_count;
    reg [7:0]  pend_device;
    reg [7:0]  pend_control;
    reg [7:0]  pend_icc;
    reg [31:0] pend_aux;
    reg [15:0] pend_expected;
    reg [7:0]  pend_sectors;
    reg        pend_dma_mode;
    reg        pend_is_control;

    wire        pio_seen_w;
    wire        pio_ok_w;
    wire [31:0] frame_d0_w;
    wire        pio_data_we_w;
    wire [15:0] pio_data_addr_w;
    wire [31:0] pio_data_w;
    wire [15:0] pio_data_count_w;
    wire [7:0]  frame_count_w;
    wire        pio_rx_error_w;
    wire [47:0] pio_setup_lba_w;
    wire [15:0] pio_setup_count_w;
    /* verilator lint_off UNUSEDSIGNAL */
    wire [7:0]  pio_setup_status_w;
    wire [7:0]  pio_setup_error_w;
    wire [15:0] pio_setup_dw3_count_w;
    /* verilator lint_on UNUSEDSIGNAL */
    wire        pio_setup_valid_w;

    wire        pio_clear_w;
    wire        pio_start_w;
    wire        pio_stop_w;

    wire [31:0] fis_dword_w;
    wire        fis_last_w;
    /* verilator lint_off UNUSEDSIGNAL */
    wire        fis_cfg_error_w;
    /* verilator lint_on UNUSEDSIGNAL */
    wire [11:0] fis_idx_w = {9'd0, idx};

    // sata_fis_rx (DMA exchange + passive capture).
    /* verilator lint_off UNUSEDSIGNAL */
    wire        fisrx_valid_w;
    wire [7:0]  fisrx_type_w;
    wire [31:0] fisrx_d1_w;
    wire [31:0] fisrx_d2_w;
    wire [31:0] fisrx_d3_w;
    wire [31:0] fisrx_d4_w;
    wire [31:0] fisrx_d5_w;
    wire [31:0] fisrx_d6_w;
    wire [12:0] fisrx_len_w;
    wire        fisrx_len_ok_w;
    wire [7:0]  fisrx_count_w;
    wire [7:0]  d2h_status_w;
    wire [7:0]  d2h_error_w;
    wire [7:0]  dmasup_flags_w;
    wire        setdev_seen_w;
    wire [7:0]  setdev_error_w;
    wire [2:0]  setdev_status_hi_w;
    wire [2:0]  setdev_status_lo_w;
    wire        setdev_notify_w;
    wire        setdev_int_w;
    wire [3:0]  setdev_pmport_w;
    wire [31:0] setdev_sactive_w;
    wire        bist_seen_w;
    wire [7:0]  bist_pattern_w;
    wire [31:0] bist_data1_w;
    wire [31:0] bist_data2_w;
    wire        dma_act_seen_w;
    wire [3:0]  dma_act_pmport_w;
    /* verilator lint_on UNUSEDSIGNAL */
    wire [31:0] fisrx_d0_w;
    wire        fisrx_error_w;
    wire        dmasup_seen_w;
    wire        fis_data_we_w;
    wire [15:0] fis_data_addr_w;
    wire [31:0] fis_data_w;
    wire [15:0] fis_data_count_w;
    wire        dma_done_w;

    wire        cap_seen_w   = dma_mode_q ? dmasup_seen_w : pio_seen_w;
    wire        cap_ok_w     = dma_mode_q ? dma_done_w : pio_ok_w;
    wire [15:0] cap_count_w  = dma_mode_q ? fis_data_count_w
                                            : pio_data_count_w;
    wire [7:0]  cap_frames_w = dma_mode_q ? fisrx_count_w : frame_count_w;
    wire        cap_error_w  = dma_mode_q ? fisrx_error_w : pio_rx_error_w;

    wire        read_cmd_w = (cmd_q == 8'h20) || (cmd_q == 8'h24);
    wire        setup_echo_window_w = capture_en && (state == ST_WAIT_RESP)
                                      && read_cmd_w;
    // SATA 3.2 10.5.11.1 places the Command Block LBA in the first Setup.
    // Compatibility: an earlier observed drive echoed LBA+1 for count>1;
    // accept either LBA value.
    wire        setup_lba_echo_ok_w =
        (pio_setup_lba_w == setup_expected_lba_q) ||
        ((count_q > 16'd1) &&
         (pio_setup_lba_w == (setup_expected_lba_q + 48'd1)));
    wire        setup_echo_ok_w = setup_lba_echo_ok_w
                                  && (pio_setup_count_w == 16'd512);
    wire        setup_echo_bad_w = pio_setup_valid_w && setup_echo_window_w
                                   && !setup_echo_latched && !setup_echo_ok_w;

    wire [16:0] in_expected_w = {1'b0, expected_dwords};
    wire [16:0] in_sectors_w  = {9'd0, sectors};
    wire        control_cfg_error_w =
        is_control && ((c_port[7] != 1'b0) ||
                       (c_port[6:4] != 3'd0) ||
                       (expected_dwords != 16'd0) ||
                       (sectors != 8'd0) ||
                       dma_mode);
    wire        normal_cfg_error_w =
        (c_port[7] != 1'b1) ||
        control[2] ||
        (in_expected_w == 17'd0) ||
        (in_expected_w > MAX_DW) ||
        (in_sectors_w == 17'd0) ||
        (in_expected_w != (in_sectors_w * DWORDS_PER_SECTOR));
    wire        req_cfg_error_in_w = is_control ? control_cfg_error_w
                                                 : normal_cfg_error_w;

    assign tx_abort   = (state == ST_ABORT);
    assign busy        = (state != ST_IDLE) && (state != ST_DONE);
    assign tx_data    = (state == ST_LOAD) ? fis_dword_w : 32'd0;
    assign tx_last    = (state == ST_LOAD) && fis_last_w;
    assign rx_ready   = 1'b1;
    assign rx_d0      = dma_mode_q ? fisrx_d0_w : frame_d0_w;
    assign data_we   = (dma_mode_q ? fis_data_we_w : pio_data_we_w)
                       && capture_en;
    assign data_addr  = dma_mode_q ? fis_data_addr_w : pio_data_addr_w;
    assign data       = dma_mode_q ? fis_data_w : pio_data_w;
    assign data_count = cap_count_w;
    assign active_sectors = sectors_q;
    assign active_read_ext = (cmd_q == 8'h24);

    assign cfg_error = cfg_error_q;
    assign req_drop  = req_drop_q;

    assign pio_clear_w = req_clear;
    assign pio_start_w = (state == ST_WAIT_DONE) && tx_done && !is_control_q;
    assign pio_stop_w  = (state == ST_ABORT);

    assign status = {
        (state == ST_LOAD) || (state == ST_WAIT_DONE) ||
        (state == ST_WAIT_RESP),
        tx_done_q,
        tx_err_q,
        cap_seen_w,
        (expected_q != 16'd0) && (cap_count_w == expected_q),
        cap_ok_w,
        rx_err_q,
        cap_frames_w,
        cap_count_w[7:0],
        done_q,
        4'b0,
        setup_echo_q,
        state
    };

    wire        act_sdb_valid_w;
    wire [7:0]  act_sdb_error_w;
    wire [2:0]  act_sdb_status_hi_w;
    wire [2:0]  act_sdb_status_lo_w;
    wire        act_sdb_notify_w;
    wire        act_sdb_int_w;
    wire [3:0]  act_sdb_pmport_w;
    wire [31:0] act_sdb_sactive_w;
    wire        act_bist_valid_w;
    wire        act_dma_activate_valid_w;
    wire [3:0]  act_dma_activate_pmport_w;
    wire        act_rx_frame_active_w;

    wire        dma_setup_seen_w;
    wire        dma_setup_field_error_w;
    wire        dma_direction_w;
    wire        dma_auto_w;
    wire        dma_int_w;
    wire        dmamon_act_seen_w;
    wire        dma_data_seen_w;
    wire [15:0] dma_data_dwords_w;
    wire        dma_data_error_w;
    wire        dma_data_phase_w;
    wire        dma_complete_w;
    wire        dma_path_error_w;
    /* verilator lint_off UNUSEDSIGNAL */
    wire [7:0]  dma_flags_w;
    wire [3:0]  dma_pmport_w;
    wire [31:0] dma_offset_w;
    wire [31:0] dma_count_w;
    wire        dmamon_act_error_w;
    wire [3:0]  dmamon_act_pmport_w;
    wire        dma_act_expected_w;
    wire        dma_act_matched_w;
    wire        dma_act_unexpected_w;
    wire [31:0] dma_bytes_w;
    wire [31:0] dma_remaining_w;
    /* verilator lint_on UNUSEDSIGNAL */

    // C3-C2b: process an incoming frame before starting a pending host FIS.
    // This is a pre-start hold; it does not preempt a FIS already in flight.
    assign req_clear = (state == ST_IDLE) && (req || send_pending) &&
                       !link_abort && !act_rx_frame_active_w;

    sata_fis_action u_fis_action (
        .clk                 (clk),
        .rst_n               (rst_n),
        .rx_valid            (rx_valid),
        .rx_data             (rx_data),
        .rx_last             (rx_last),
        .rx_err              (rx_err),
        .sdb_valid           (act_sdb_valid_w),
        .sdb_error           (act_sdb_error_w),
        .sdb_status_hi       (act_sdb_status_hi_w),
        .sdb_status_lo       (act_sdb_status_lo_w),
        .sdb_notify          (act_sdb_notify_w),
        .sdb_int             (act_sdb_int_w),
        .sdb_pmport          (act_sdb_pmport_w),
        .sdb_sactive         (act_sdb_sactive_w),
        .bist_valid          (act_bist_valid_w),
        .dma_activate_valid  (act_dma_activate_valid_w),
        .dma_activate_pmport (act_dma_activate_pmport_w),
        .rx_frame_active     (act_rx_frame_active_w)
    );

    sata_fis_dma_path u_fis_dma_path (
        .clk                (clk),
        .rst_n              (rst_n),
        .clear              (1'b0),
        .rx_valid           (rx_valid),
        .rx_data            (rx_data),
        .rx_last            (rx_last),
        .rx_err             (rx_err),
        .dmasup_seen        (dma_setup_seen_w),
        .dmasup_field_error (dma_setup_field_error_w),
        .dmasup_direction   (dma_direction_w),
        .dmasup_auto        (dma_auto_w),
        .dmasup_int         (dma_int_w),
        .dmasup_flags       (dma_flags_w),
        .dmasup_pmport      (dma_pmport_w),
        .dmasup_offset      (dma_offset_w),
        .dmasup_count       (dma_count_w),
        .dma_act_seen       (dmamon_act_seen_w),
        .dma_act_error      (dmamon_act_error_w),
        .dma_act_pmport     (dmamon_act_pmport_w),
        .dma_act_expected   (dma_act_expected_w),
        .dma_act_matched    (dma_act_matched_w),
        .dma_act_unexpected (dma_act_unexpected_w),
        .data_seen          (dma_data_seen_w),
        .data_dwords        (dma_data_dwords_w),
        .data_error         (dma_data_error_w),
        .dma_data_phase     (dma_data_phase_w),
        .dma_complete       (dma_complete_w),
        .dma_bytes          (dma_bytes_w),
        .dma_remaining      (dma_remaining_w),
        .path_error         (dma_path_error_w)
    );

    assign dma_path_status = {
        dma_data_dwords_w,
        2'b0,
        dma_act_unexpected_w,
        dma_act_matched_w,
        dma_act_expected_w,
        dma_path_error_w,
        dma_complete_w,
        dma_data_phase_w,
        dma_data_error_w,
        dma_data_seen_w,
        dmamon_act_seen_w,
        dma_int_w,
        dma_auto_w,
        dma_direction_w,
        dma_setup_field_error_w,
        dma_setup_seen_w
    };

    sata_pio_rx #(
        .PIO_BYTES (16'd512)
    ) u_pio_rx (
        .clk        (clk),
        .rst_n      (rst_n),
        .clear      (pio_clear_w),
        .start      (pio_start_w),
        .stop       (pio_stop_w),
        .sectors    (sectors_q),
        .rx_valid   (rx_valid),
        .rx_data    (rx_data),
        .rx_last    (rx_last),
        .rx_err     (rx_err),
        .pio_seen   (pio_seen_w),
        .pio_ok     (pio_ok_w),
        .frame_d0   (frame_d0_w),
        .data_we    (pio_data_we_w),
        .data_addr  (pio_data_addr_w),
        .data       (pio_data_w),
        .data_count (pio_data_count_w),
        .frame_count(frame_count_w),
        .rx_error   (pio_rx_error_w),
        .setup_lba  (pio_setup_lba_w),
        .setup_count(pio_setup_count_w),
        .setup_status(pio_setup_status_w),
        .setup_error(pio_setup_error_w),
        .setup_dw3_count(pio_setup_dw3_count_w),
        .setup_valid(pio_setup_valid_w)
    );

    sata_fis_rx u_fis_rx (
        .clk            (clk),
        .rst_n          (rst_n),
        .clear          (pio_clear_w),
        .start          (pio_start_w),
        .stop           (pio_stop_w),
        .dma_mode       (dma_mode_q),
        .expected_dwords(expected_q),
        .rx_valid       (rx_valid),
        .rx_data        (rx_data),
        .rx_last        (rx_last),
        .rx_err         (rx_err),
        .fis_valid      (fisrx_valid_w),
        .fis_type_q     (fisrx_type_w),
        .fis_d0         (fisrx_d0_w),
        .fis_d1         (fisrx_d1_w),
        .fis_d2         (fisrx_d2_w),
        .fis_d3         (fisrx_d3_w),
        .fis_d4         (fisrx_d4_w),
        .fis_d5         (fisrx_d5_w),
        .fis_d6         (fisrx_d6_w),
        .fis_len_q      (fisrx_len_w),
        .fis_len_ok     (fisrx_len_ok_w),
        .frame_count    (fisrx_count_w),
        .frame_error    (fisrx_error_w),
        .d2h_status     (d2h_status_w),
        .d2h_error      (d2h_error_w),
        .dmasup_seen    (dmasup_seen_w),
        .dmasup_flags   (dmasup_flags_w),
        .setdev_seen    (setdev_seen_w),
        .setdev_error   (setdev_error_w),
        .setdev_status_hi(setdev_status_hi_w),
        .setdev_status_lo(setdev_status_lo_w),
        .setdev_notify  (setdev_notify_w),
        .setdev_int     (setdev_int_w),
        .setdev_pmport  (setdev_pmport_w),
        .setdev_sactive (setdev_sactive_w),
        .bist_seen      (bist_seen_w),
        .bist_pattern   (bist_pattern_w),
        .bist_data1     (bist_data1_w),
        .bist_data2     (bist_data2_w),
        .dma_act_seen   (dma_act_seen_w),
        .dma_act_pmport (dma_act_pmport_w),
        .data_we        (fis_data_we_w),
        .data_addr      (fis_data_addr_w),
        .data           (fis_data_w),
        .data_count     (fis_data_count_w),
        .dma_done       (dma_done_w)
    );

    sata_h2d_fis u_fis_tx (
        .is_data     (1'b0),
        .is_dma_setup(1'b0),
        .dmas_flags  (8'h00),
        .dmas_cookie (32'd0),
        .idx         (fis_idx_w),
        .data_len_dw (12'd0),
        .payload_data(32'd0),
        .command     (cmd_q),
        .c_port      (c_port_q),
        .features    (features_q),
        .lba         (lba_q),
        .count       (count_q),
        .device      (device_q),
        .control     (control_q),
        .icc         (icc_q),
        .aux         (aux_q),
        .dword       (fis_dword_w),
        .last        (fis_last_w),
        .cfg_error   (fis_cfg_error_w)
    );

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state        <= ST_IDLE;
            idx          <= 3'd0;
            timer        <= {TIMEOUT_BITS{1'b0}};
            send_pending <= 1'b0;
            req_drop_q   <= 1'b0;
            cfg_error_q  <= 1'b0;
            tx_done_q    <= 1'b0;
            tx_err_q     <= 1'b0;
            done_q       <= 1'b0;
            rx_err_q     <= 1'b0;
            capture_en   <= 1'b0;
            setup_echo_q <= 1'b0;
            setup_echo_latched <= 1'b0;
            setup_expected_lba_q <= 48'd0;
            cmd_q        <= 8'd0;
            c_port_q     <= 8'd0;
            features_q   <= 16'd0;
            lba_q        <= 48'd0;
            count_q      <= 16'd0;
            device_q     <= 8'd0;
            control_q    <= 8'd0;
            icc_q        <= 8'd0;
            aux_q        <= 32'd0;
            expected_q   <= 16'd0;
            sectors_q    <= 8'd0;
            dma_mode_q   <= 1'b0;
            is_control_q <= 1'b0;
            async_pending <= 1'b0;
            async_status  <= 8'd0;
            async_error   <= 8'd0;
            async_notify  <= 1'b0;
            async_int     <= 1'b0;
            async_pmport  <= 4'd0;
            async_sactive <= 32'd0;
            bist_unsupported <= 1'b0;
            dma_activate_seen <= 1'b0;
            dma_activate_pmport <= 4'd0;
            pending_fis_seen <= 1'b0;
            pend_cmd      <= 8'd0;
            pend_c_port   <= 8'd0;
            pend_features <= 16'd0;
            pend_lba      <= 48'd0;
            pend_count    <= 16'd0;
            pend_device   <= 8'd0;
            pend_control  <= 8'd0;
            pend_icc      <= 8'd0;
            pend_aux      <= 32'd0;
            pend_expected <= 16'd0;
            pend_sectors  <= 8'd0;
            pend_dma_mode <= 1'b0;
            pend_is_control <= 1'b0;
            tx_valid     <= 1'b0;
        end else begin
            req_drop_q  <= 1'b0;
            cfg_error_q <= 1'b0;

            // C3-C1: the always-on sata_fis_action observer supplies action
            // events independently of command capture. SDB updates the async
            // view but never completes/aborts a command; BIST is observed as
            // unsupported; DMA Activate is observed only.
            if (act_sdb_valid_w) begin
                async_pending <= 1'b1;
                async_error   <= act_sdb_error_w;
                async_status  <= {1'b0, act_sdb_status_hi_w, 1'b0,
                                  act_sdb_status_lo_w};
                async_notify  <= act_sdb_notify_w;
                async_int     <= act_sdb_int_w;
                async_pmport  <= act_sdb_pmport_w;
                async_sactive <= act_sdb_sactive_w;
            end
            if (act_bist_valid_w)
                bist_unsupported <= 1'b1;
            if (act_dma_activate_valid_w) begin
                dma_activate_seen   <= 1'b1;
                dma_activate_pmport <= act_dma_activate_pmport_w;
            end
            if ((state == ST_IDLE) && (req || send_pending)
                && act_rx_frame_active_w)
                pending_fis_seen <= 1'b1;

            // C3-C2b: a one-cycle request can arrive while an RX frame is
            // active. Latch it so the request is not lost; the normal
            // ST_IDLE path starts it after the frame ends.
            if (req && (state == ST_IDLE) && act_rx_frame_active_w
                && !link_abort) begin
                if (send_pending) begin
                    // The one-deep hold is already occupied.
                    req_drop_q <= 1'b1;
                end else if (req_cfg_error_in_w) begin
                    cfg_error_q <= 1'b1;
                    req_drop_q  <= 1'b1;
                end else begin
                    send_pending  <= 1'b1;
                    pend_cmd      <= command;
                    pend_c_port   <= c_port;
                    pend_features <= features;
                    pend_lba      <= lba;
                    pend_count    <= count;
                    pend_device   <= device;
                    pend_control  <= control;
                    pend_icc      <= icc;
                    pend_aux      <= aux;
                    pend_expected <= expected_dwords;
                    pend_sectors  <= sectors;
                    pend_dma_mode <= dma_mode;
                    pend_is_control <= is_control;
                end
            end

            if (req_clear) begin
                setup_echo_q       <= 1'b0;
                setup_echo_latched <= 1'b0;
            end else if (pio_setup_valid_w && setup_echo_window_w
                         && !setup_echo_latched) begin
                setup_echo_latched <= 1'b1;
                setup_echo_q       <= setup_echo_ok_w;
            end

            if (req && (state != ST_IDLE) && !link_abort) begin
                if (!send_pending) begin
                    if (req_cfg_error_in_w) begin
                        cfg_error_q <= 1'b1;
                        req_drop_q  <= 1'b1;
                    end else begin
                        send_pending  <= 1'b1;
                        pend_cmd      <= command;
                        pend_c_port   <= c_port;
                        pend_features <= features;
                        pend_lba      <= lba;
                        pend_count    <= count;
                        pend_device   <= device;
                        pend_control  <= control;
                        pend_icc      <= icc;
                        pend_aux      <= aux;
                        pend_expected <= expected_dwords;
                        pend_sectors  <= sectors;
                        pend_dma_mode <= dma_mode;
                        pend_is_control <= is_control;
                    end
                end else begin
                    req_drop_q <= 1'b1;
                end
            end

            if (cap_error_w && (capture_en || (state == ST_WAIT_RESP)
                                || (state == ST_DONE))) begin
                rx_err_q <= 1'b1;
                if (state != ST_DONE) begin
                    capture_en <= 1'b0;
                    state      <= ST_ABORT;
                end
            end

            case (state)
                ST_IDLE: begin
                    tx_valid <= 1'b0;
                    if ((req || send_pending) && !link_abort
                        && !act_rx_frame_active_w) begin
                        send_pending <= 1'b0;
                        tx_done_q    <= 1'b0;
                        tx_err_q     <= 1'b0;
                        done_q       <= 1'b0;
                        rx_err_q     <= 1'b0;
                        capture_en   <= 1'b0;
                        timer        <= {TIMEOUT_BITS{1'b0}};
                        if (send_pending) begin
                            if (req)
                                req_drop_q <= 1'b1;
                            if (!tx_enable || !tx_ready) begin
                                tx_err_q <= 1'b1;
                                state    <= ST_ABORT;
                            end else begin
                                cmd_q      <= pend_cmd;
                                c_port_q   <= pend_c_port;
                                features_q <= pend_features;
                                lba_q      <= pend_lba;
                                count_q    <= pend_count;
                                setup_expected_lba_q <= pend_lba;
                                device_q   <= pend_device;
                                control_q  <= pend_control;
                                icc_q      <= pend_icc;
                                aux_q      <= pend_aux;
                                expected_q <= pend_expected;
                                sectors_q  <= pend_sectors;
                                dma_mode_q <= pend_dma_mode;
                                is_control_q <= pend_is_control;
                                idx        <= 3'd0;
                                tx_valid   <= 1'b1;
                                state      <= ST_LOAD;
                            end
                        end else if (req_cfg_error_in_w) begin
                            cfg_error_q <= 1'b1;
                            tx_err_q    <= 1'b1;
                            state       <= ST_ABORT;
                        end else if (!tx_enable || !tx_ready) begin
                            tx_err_q <= 1'b1;
                            state    <= ST_ABORT;
                        end else begin
                            cmd_q      <= command;
                            c_port_q   <= c_port;
                            features_q <= features;
                            lba_q      <= lba;
                            count_q    <= count;
                            setup_expected_lba_q <= lba;
                            device_q   <= device;
                            control_q  <= control;
                            icc_q      <= icc;
                            aux_q      <= aux;
                            expected_q <= expected_dwords;
                            sectors_q  <= sectors;
                            dma_mode_q <= dma_mode;
                            is_control_q <= is_control;
                            idx        <= 3'd0;
                            tx_valid   <= 1'b1;
                            state      <= ST_LOAD;
                        end
                    end
                end

                ST_LOAD: begin
                    tx_valid <= 1'b1;
                    if (!tx_enable || tx_err) begin
                        tx_valid <= 1'b0;
                        tx_err_q <= 1'b1;
                        state    <= ST_ABORT;
                    end else if (tx_ready) begin
                        timer <= {TIMEOUT_BITS{1'b0}};
                        if (idx == 3'd4) begin
                            tx_valid <= 1'b0;
                            state    <= ST_WAIT_DONE;
                        end else begin
                            idx <= idx + 1'b1;
                        end
                    end else if (timer == {TIMEOUT_BITS{1'b1}}) begin
                        tx_valid <= 1'b0;
                        tx_err_q <= 1'b1;
                        state    <= ST_ABORT;
                    end else begin
                        timer <= timer + 1'b1;
                    end
                end

                ST_WAIT_DONE: begin
                    tx_valid <= 1'b0;
                    if (timer == {TIMEOUT_BITS{1'b1}}) begin
                        tx_err_q <= 1'b1;
                        state    <= ST_ABORT;
                    end else begin
                        timer <= timer + 1'b1;
                        if (tx_err) begin
                            tx_err_q <= 1'b1;
                            state    <= ST_ABORT;
                        end else if (tx_done) begin
                            tx_done_q  <= 1'b1;
                            timer      <= {TIMEOUT_BITS{1'b0}};
                            if (is_control_q) begin
                                done_q <= 1'b1;
                                state  <= ST_DONE;
                            end else begin
                                capture_en <= 1'b1;
                                rx_err_q   <= 1'b0;
                                state      <= ST_WAIT_RESP;
                            end
                        end
                    end
                end

                ST_WAIT_RESP: begin
                    if (setup_echo_bad_w) begin
                        rx_err_q   <= 1'b1;
                        capture_en <= 1'b0;
                        state      <= ST_ABORT;
                end else if (cap_seen_w && cap_ok_w
                    && (cap_count_w == expected_q)) begin
                        done_q     <= 1'b1;
                        capture_en <= 1'b0;
                        state      <= ST_DONE;
                    end else if (timer == {TIMEOUT_BITS{1'b1}}) begin
                        rx_err_q <= 1'b1;
                        state    <= ST_ABORT;
                    end else begin
                        timer <= timer + 1'b1;
                    end
                end

                ST_DONE: begin
                    tx_valid <= 1'b0;
                    state    <= ST_IDLE;
                end

                ST_ABORT: begin
                    tx_valid   <= 1'b0;
                    capture_en <= 1'b0;
                    state      <= ST_IDLE;
                end

                default: state <= ST_IDLE;
            endcase

            if (link_abort) begin
                send_pending <= 1'b0;
                if ((state != ST_IDLE) && (state != ST_DONE)) begin
                    tx_valid   <= 1'b0;
                    tx_done_q  <= 1'b0;
                    tx_err_q   <= 1'b1;
                    done_q     <= 1'b0;
                    capture_en <= 1'b0;
                    state      <= ST_ABORT;
                end
            end
        end
    end

endmodule
