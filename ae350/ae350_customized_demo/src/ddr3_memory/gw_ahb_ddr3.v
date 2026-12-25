// Blocking AHB64 to native DDR3 x32, 1:4 bridge.
//
// The DDR3 controller presents one 256-bit data word and a 32-bit mask.
// AHB transfers are serialized one beat at a time. The request and response
// mailboxes are held stable while their toggle crosses the clock boundary.

module gw_ahb_ddr3_top
(
    input   wire            DDR3_MEMORY_CLK,
    input   wire            DDR3_CLK_IN,
    input   wire            DDR3_RSTN,
    input   wire            DDR3_LOCK,
    output  wire            DDR3_STOP,
    output  wire            DDR3_INIT,
    output  wire    [2:0]   DDR3_BANK,
    output  wire            DDR3_CS_N,
    output  wire            DDR3_RAS_N,
    output  wire            DDR3_CAS_N,
    output  wire            DDR3_WE_N,
    output  wire            DDR3_CK,
    output  wire            DDR3_CK_N,
    output  wire            DDR3_CKE,
    output  wire            DDR3_RESET_N,
    output  wire            DDR3_ODT,
    output  wire    [14:0]  DDR3_ADDR,
    output  wire    [3:0]   DDR3_DM,
    inout   wire    [31:0]  DDR3_DQ,
    inout   wire    [3:0]   DDR3_DQS,
    inout   wire    [3:0]   DDR3_DQS_N,
    input   wire            HCLK,
    input   wire            HRESETN,
    input   wire    [31:0]  HADDR,
    input   wire    [2:0]   HSIZE,
    input   wire            HWRITE,
    input   wire    [1:0]   HTRANS,
    input   wire    [2:0]   HBURST,
    input   wire    [63:0]  HWDATA,
    output  wire            HREADY_O,
    output  wire            HRESP,
    output  wire    [63:0]  HRDATA
);

    gw_ahb_ddr3 u_gw_ahb_ddr3
    (
        .memory_clk          (DDR3_MEMORY_CLK),
        .pll_lock            (DDR3_LOCK),
        .pll_stop            (DDR3_STOP),
        .rst_n               (DDR3_RSTN),
        .ddr_clk_in          (DDR3_CLK_IN),
        .init_calib_complete (DDR3_INIT),
        .ddr_addr            (DDR3_ADDR),
        .ddr_ba              (DDR3_BANK),
        .ddr_cs_n            (DDR3_CS_N),
        .ddr_ras_n           (DDR3_RAS_N),
        .ddr_cas_n           (DDR3_CAS_N),
        .ddr_we_n            (DDR3_WE_N),
        .ddr_ck              (DDR3_CK),
        .ddr_ck_n            (DDR3_CK_N),
        .ddr_cke             (DDR3_CKE),
        .ddr_dm              (DDR3_DM),
        .ddr_dq              (DDR3_DQ),
        .ddr_dqs             (DDR3_DQS),
        .ddr_dqs_n           (DDR3_DQS_N),
        .ddr_reset_n         (DDR3_RESET_N),
        .ddr_odt             (DDR3_ODT),
        .HCLK                (HCLK),
        .HRESETN             (HRESETN),
        .HREADY              (1'b1),
        .HSEL                (1'b1),
        .HADDR               (HADDR),
        .HSIZE               (HSIZE),
        .HWRITE              (HWRITE),
        .HTRANS              (HTRANS),
        .HBURST              (HBURST),
        .HWDATA              (HWDATA),
        .HREADY_O            (HREADY_O),
        .HRESP               (HRESP),
        .HRDATA              (HRDATA)
    );
endmodule


module gw_ahb_ddr3
(
    input                       memory_clk,
    input                       pll_lock,
    output                      pll_stop,
    input                       rst_n,
    input                       ddr_clk_in,
    output                      init_calib_complete,
    output             [2:0]    ddr_ba,
    output                      ddr_cs_n,
    output                      ddr_ras_n,
    output                      ddr_cas_n,
    output                      ddr_we_n,
    output                      ddr_ck,
    output                      ddr_ck_n,
    output                      ddr_cke,
    output                      ddr_odt,
    output                      ddr_reset_n,
    output             [14:0]   ddr_addr,
    output             [3:0]    ddr_dm,
    inout              [31:0]   ddr_dq,
    inout              [3:0]    ddr_dqs,
    inout              [3:0]    ddr_dqs_n,
    input                       HCLK,
    input                       HRESETN,
    input                       HREADY,
    input                       HSEL,
    input              [31:0]   HADDR,
    input               [2:0]   HSIZE,
    input                       HWRITE,
    input               [1:0]   HTRANS,
    input               [2:0]   HBURST,
    input              [63:0]   HWDATA,
    output                      HREADY_O,
    output                      HRESP,
    output             [63:0]   HRDATA
);

    localparam [2:0] FE_READY       = 3'd0;
    localparam [2:0] FE_WRITE_DATA  = 3'd1;
    localparam [2:0] FE_WAIT_READY  = 3'd2;
    localparam [2:0] FE_WAIT_RESP   = 3'd3;
    localparam [2:0] FE_ERROR_FIRST = 3'd4;
    localparam [2:0] FE_ERROR_LAST  = 3'd5;
    localparam [2:0] FE_QUAR        = 3'd6;

    localparam [23:0] FE_TIMEOUT_LIMIT = 24'hffffff;

    // Populated DDR window on this board: two 512 MiB devices, 1 GiB total,
    // based at 0x0000_0000 (vendor BSP DDRMEM_BASE). The generated 29-bit
    // command address in 4-byte units can represent 2 GiB, so byte addresses
    // outside this window would otherwise alias into populated DDR. This is a
    // transport guard, not a DDR capacity claim.
    localparam [31:0] DDR_WINDOW_BYTES = 32'h4000_0000;

    localparam [2:0] DDR_REARM      = 3'd0;
    localparam [2:0] DDR_IDLE       = 3'd1;
    localparam [2:0] DDR_WRITE_WAIT = 3'd2;
    localparam [2:0] DDR_READ_CMD   = 3'd3;
    localparam [2:0] DDR_READ_WAIT  = 3'd4;
    localparam [2:0] DDR_READ_DRAIN = 3'd5;
    localparam [2:0] DDR_WRITE_QUAR = 3'd6;

    reg [2:0]  fe_state;
    reg        req_toggle_h;
    reg [31:0] req_addr_h;
    reg [2:0]  req_size_h;
    reg        req_write_h;
    reg [63:0] req_wdata_h;
    reg [23:0] fe_timeout_count;
    reg        fe_quarantine;
    reg        abort_toggle_h;
    reg        abort_ack_h1;
    reg        abort_ack_h2;
    reg        fe_abort_wait_ack;
    reg        abort_ack_d;

    reg        resp_toggle_d;
    reg [63:0] resp_data_d;
    reg        resp_error_d;
    reg        resp_toggle_h1;
    reg        resp_toggle_h2;
    reg        resp_toggle_seen_h;
    reg [63:0] resp_data_h;
    reg        ddr_ready_h1;
    reg        ddr_ready_h2;
    reg        ddr_ready_ever_h;
    reg        ddr_ready_d;
    reg        ddr_blocked_h1;
    reg        ddr_blocked_h2;
    reg        ddr_blocked_d;

    wire ahb_transfer = HSEL && HREADY && HTRANS[1];
    wire [5:0] ahb_transfer_bytes =
        (HSIZE <= 3'd3) ? (6'd1 << HSIZE) : 6'd0;
    wire [31:0] ahb_alignment_mask =
        (HSIZE <= 3'd3) ? ((32'd1 << HSIZE) - 32'd1) : 32'hffff_ffff;
    wire ahb_size_ok = HSIZE <= 3'd3;
    wire ahb_alignment_ok = (HADDR & ahb_alignment_mask) == 32'b0;
    wire ahb_lane_ok =
        ({3'b0, HADDR[2:0]} + ahb_transfer_bytes) <= 6'd8;
    wire ahb_native_word_ok =
        ({1'b0, HADDR[4:0]} + ahb_transfer_bytes) <= 6'd32;
    wire ahb_addr_in_window = HADDR < DDR_WINDOW_BYTES;
    wire ahb_request_ok = ahb_size_ok && ahb_alignment_ok &&
                          ahb_lane_ok && ahb_native_word_ok &&
                          ahb_addr_in_window;
    wire resp_event_h = resp_toggle_h2 != resp_toggle_seen_h;

    assign HREADY_O = (fe_state == FE_READY) ||
                      (fe_state == FE_ERROR_LAST);
    assign HRESP    = (fe_state == FE_ERROR_FIRST) ||
                      (fe_state == FE_ERROR_LAST);
    assign HRDATA   = resp_data_h;

    // The write address/control phase is accepted first. HWDATA is captured
    // in the following phase, then the complete request crosses to DDR.
    always @(posedge HCLK or negedge HRESETN) begin
        if (!HRESETN) begin
            fe_state           <= FE_READY;
            req_toggle_h       <= 1'b0;
            req_addr_h         <= 32'b0;
            req_size_h         <= 3'b0;
            req_write_h        <= 1'b0;
            req_wdata_h        <= 64'b0;
            fe_timeout_count   <= 24'b0;
            fe_quarantine      <= 1'b0;
            abort_toggle_h     <= 1'b0;
            abort_ack_h1       <= 1'b0;
            abort_ack_h2       <= 1'b0;
            fe_abort_wait_ack   <= 1'b0;
            resp_toggle_h1     <= 1'b0;
            resp_toggle_h2     <= 1'b0;
            resp_toggle_seen_h <= 1'b0;
            resp_data_h        <= 64'b0;
            ddr_ready_h1       <= 1'b0;
            ddr_ready_h2       <= 1'b0;
            ddr_ready_ever_h   <= 1'b0;
            ddr_blocked_h1     <= 1'b0;
            ddr_blocked_h2     <= 1'b0;
        end
        else begin
            resp_toggle_h1 <= resp_toggle_d;
            resp_toggle_h2 <= resp_toggle_h1;
            abort_ack_h1   <= abort_ack_d;
            abort_ack_h2   <= abort_ack_h1;
            ddr_ready_h1   <= ddr_ready_d;
            ddr_ready_h2   <= ddr_ready_h1;
            ddr_blocked_h1 <= ddr_blocked_d;
            ddr_blocked_h2 <= ddr_blocked_h1;

            if (ddr_ready_h2)
                ddr_ready_ever_h <= 1'b1;

            if (fe_state != FE_WAIT_READY && fe_state != FE_WAIT_RESP)
                fe_timeout_count <= 24'b0;

            if (resp_event_h && fe_state != FE_WAIT_RESP)
                resp_toggle_seen_h <= resp_toggle_h2;

            case (fe_state)
                FE_READY: begin
                    if (ahb_transfer) begin
                        req_addr_h  <= HADDR;
                        req_size_h  <= HSIZE;
                        req_write_h <= HWRITE;
                        resp_data_h <= 64'b0;
                        if (HWRITE)
                            fe_state <= FE_WRITE_DATA;
                        else if (!ahb_request_ok)
                            begin
                            fe_state <= FE_ERROR_FIRST;
                            fe_quarantine <= 1'b0;
                            end
                        else if (ddr_ready_h2) begin
                            req_toggle_h <= ~req_toggle_h;
                            fe_timeout_count <= 24'b0;
                            fe_state     <= FE_WAIT_RESP;
                        end
                        else if (ddr_ready_ever_h || ddr_blocked_h2)
                            begin
                            fe_state <= FE_ERROR_FIRST;
                            fe_quarantine <= 1'b0;
                            end
                        else
                            begin
                            fe_timeout_count <= 24'b0;
                            fe_state <= FE_WAIT_READY;
                            end
                    end
                end

                FE_WRITE_DATA: begin
                    if (HREADY) begin
                        req_wdata_h <= HWDATA >> (req_addr_h[2:0] * 8);
                        if (!((req_size_h <= 3'd3) &&
                              ((req_addr_h & ((32'd1 << req_size_h) - 32'd1)) == 0) &&
                              (({3'b0, req_addr_h[2:0]} + (6'd1 << req_size_h)) <= 6'd8) &&
                              (({1'b0, req_addr_h[4:0]} + (6'd1 << req_size_h)) <= 6'd32) &&
                              (req_addr_h < DDR_WINDOW_BYTES))) begin
                            fe_state <= FE_ERROR_FIRST;
                            fe_quarantine <= 1'b0;
                        end
                        else if (ddr_ready_h2) begin
                            req_toggle_h <= ~req_toggle_h;
                            fe_timeout_count <= 24'b0;
                            fe_state     <= FE_WAIT_RESP;
                        end
                        else if (ddr_ready_ever_h || ddr_blocked_h2)
                            begin
                            fe_state <= FE_ERROR_FIRST;
                            fe_quarantine <= 1'b0;
                            end
                        else
                            begin
                            fe_timeout_count <= 24'b0;
                            fe_state <= FE_WAIT_READY;
                            end
                    end
                end

                FE_WAIT_READY: begin
                    if (ddr_ready_h2) begin
                        req_toggle_h <= ~req_toggle_h;
                        fe_timeout_count <= 24'b0;
                        fe_state     <= FE_WAIT_RESP;
                    end
                    else if (ddr_ready_ever_h || ddr_blocked_h2)
                        begin
                        fe_state <= FE_ERROR_FIRST;
                        fe_quarantine <= 1'b0;
                        end
                    else if (fe_timeout_count == FE_TIMEOUT_LIMIT) begin
                        fe_state <= FE_ERROR_FIRST;
                        fe_quarantine <= 1'b0;
                    end
                    else begin
                        fe_timeout_count <= fe_timeout_count + 1'b1;
                    end
                end

                FE_WAIT_RESP: begin
                    if (!ddr_ready_h2 &&
                        (ddr_ready_ever_h || ddr_blocked_h2)) begin
                        fe_state <= FE_ERROR_FIRST;
                        fe_quarantine <= 1'b1;
                    end
                    else if (resp_event_h) begin
                        resp_toggle_seen_h <= resp_toggle_h2;
                        if (resp_error_d)
                            begin
                            fe_state <= FE_ERROR_FIRST;
                            fe_quarantine <= !ddr_ready_h2 || ddr_blocked_h2;
                            end
                        else begin
                            resp_data_h <= resp_data_d << (req_addr_h[2:0] * 8);
                            fe_state    <= FE_READY;
                        end
                    end
                    else if (fe_timeout_count == FE_TIMEOUT_LIMIT) begin
                        abort_toggle_h <= ~abort_toggle_h;
                        fe_quarantine <= 1'b1;
                        fe_abort_wait_ack <= 1'b1;
                        fe_state <= FE_ERROR_FIRST;
                    end
                    else begin
                        fe_timeout_count <= fe_timeout_count + 1'b1;
                    end
                end

                FE_ERROR_FIRST:
                    fe_state <= FE_ERROR_LAST;

                FE_ERROR_LAST:
                    if (fe_quarantine)
                        fe_state <= FE_QUAR;
                    else
                        fe_state <= FE_READY;

                FE_QUAR: begin
                    if ((!fe_abort_wait_ack || abort_ack_h2 == abort_toggle_h) &&
                        ddr_ready_h2 && !ddr_blocked_h2) begin
                        fe_quarantine <= 1'b0;
                        fe_abort_wait_ack <= 1'b0;
                        fe_state <= FE_READY;
                    end
                    else if (ahb_transfer) begin
                        fe_state <= FE_ERROR_FIRST;
                    end
                end

                default: begin
                    fe_state <= FE_READY;
                end
            endcase
        end
    end

    reg        req_toggle_d1;
    reg        req_toggle_d2;
    reg        req_toggle_seen_d;
    reg        abort_toggle_d1;
    reg        abort_toggle_d2;
    reg        abort_toggle_seen_d;
    reg [2:0]  ddr_state;
    reg [31:0] req_addr_d;
    reg [2:0]  req_size_d;
    reg        req_write_d;
    reg [63:0] req_wdata_d;
    reg [23:0] timeout_count;
    reg        command_accepted_d;
    reg        write_data_accepted_d;
    reg        hreset_d1;
    reg        hreset_d2;
    reg [2:0]  rearm_count_d;
    reg        recovery_calib_low_d;

    wire [5:0] transfer_bytes = 6'd1 << req_size_d;
    wire transfer_size_ok = (req_size_d <= 3'd3);
    wire [31:0] transfer_alignment_mask =
        (req_size_d <= 3'd3) ? ((32'd1 << req_size_d) - 32'd1) :
                               32'hffff_ffff;
    wire transfer_alignment_ok =
        (req_addr_d & transfer_alignment_mask) == 32'b0;
    wire transfer_ahb_lane_ok =
        ({3'b0, req_addr_d[2:0]} + transfer_bytes) <= 6'd8;
    wire transfer_lane_ok =
        ({1'b0, req_addr_d[4:0]} + transfer_bytes) <= 6'd32;
    wire transfer_addr_in_window = req_addr_d < DDR_WINDOW_BYTES;
    wire request_valid = transfer_size_ok && transfer_alignment_ok &&
                         transfer_ahb_lane_ok && transfer_lane_ok &&
                         transfer_addr_in_window;

    // The generated x32, 1:4 UI uses one DDR address unit per DQ transfer
    // (IPUG281 section 4.4.5), so with a 32-bit DQ bus one unit is 4 bytes and
    // one BL8 burst -- the 256-bit native word -- occupies 8 consecutive
    // units. Align the burst base to the 32-byte native word; requests outside
    // DDR_WINDOW_BYTES are rejected above, so this truncation is unreachable.
    wire [28:0] native_addr = {req_addr_d[30:5], 3'b000};
    // The byte offset inside the native word is applied only through the write
    // data mask below and the read data shift: both use the unmodified address
    // bits, so the controller sees exactly one 32-byte word per access.
    wire [4:0] write_byte_offset = req_addr_d[4:0];
    wire [31:0] write_enable_mask =
        ((32'h0000_0001 << transfer_bytes) - 32'h0000_0001)
        << write_byte_offset;
    wire [31:0] native_write_mask = ~write_enable_mask;
    wire [255:0] native_write_data =
        ({192'b0, req_wdata_d} << (write_byte_offset * 8));

    wire [255:0] native_read_data_full;
    wire [255:0] native_read_data_shifted_full =
        native_read_data_full >> (req_addr_d[4:0] * 8);
    wire [63:0] native_read_data_shifted =
        native_read_data_shifted_full[63:0];
    wire [63:0] native_read_data_mask =
        64'hffff_ffff_ffff_ffff >> ((6'd8 - transfer_bytes) * 8);
    wire [63:0] native_read_data =
        native_read_data_shifted & native_read_data_mask;
    wire native_cmd_ready;
    wire native_write_ready;
    wire native_read_valid;
    wire native_read_end;
    wire ddr_clk;
    wire native_cmd_en = request_valid && init_calib_complete && hreset_d2 &&
                         (((ddr_state == DDR_WRITE_WAIT) &&
                           !command_accepted_d) ||
                          (ddr_state == DDR_READ_CMD));
    wire [2:0] native_cmd = req_write_d ? 3'b000 : 3'b001;
    wire native_write_en = (ddr_state == DDR_WRITE_WAIT) && request_valid &&
                           init_calib_complete && hreset_d2 &&
                           !write_data_accepted_d;
    wire native_write_end = native_write_en;
    wire native_cmd_fire = native_cmd_en && native_cmd_ready;
    wire native_write_fire = native_write_en && native_write_ready;
    wire write_command_done = command_accepted_d || native_cmd_fire;
    wire write_data_done = write_data_accepted_d || native_write_fire;

    // Asynchronous assertion guarantees that even a short HRESETN pulse is
    // stretched until the DDR clock domain has observed it.
    always @(posedge ddr_clk or negedge rst_n or negedge HRESETN) begin
        if (!rst_n || !HRESETN) begin
            hreset_d1 <= 1'b0;
            hreset_d2 <= 1'b0;
        end
        else begin
            hreset_d1 <= 1'b1;
            hreset_d2 <= hreset_d1;
        end
    end

    always @(posedge ddr_clk or negedge rst_n) begin
        if (!rst_n) begin
            req_toggle_d1     <= 1'b0;
            req_toggle_d2     <= 1'b0;
            req_toggle_seen_d <= 1'b0;
            abort_toggle_d1   <= 1'b0;
            abort_toggle_d2   <= 1'b0;
            abort_toggle_seen_d <= 1'b0;
            abort_ack_d       <= 1'b0;
            ddr_state         <= DDR_REARM;
            req_addr_d        <= 32'b0;
            req_size_d        <= 3'b0;
            req_write_d       <= 1'b0;
            req_wdata_d       <= 64'b0;
            timeout_count     <= 24'b0;
            command_accepted_d <= 1'b0;
            write_data_accepted_d <= 1'b0;
            ddr_ready_d       <= 1'b0;
            ddr_blocked_d     <= 1'b0;
            rearm_count_d     <= 3'b0;
            recovery_calib_low_d <= 1'b0;
            resp_toggle_d     <= 1'b0;
            resp_data_d       <= 64'b0;
            resp_error_d      <= 1'b0;
        end
        else begin
            req_toggle_d1 <= req_toggle_h;
            req_toggle_d2 <= req_toggle_d1;
            abort_toggle_d1 <= abort_toggle_h;
            abort_toggle_d2 <= abort_toggle_d1;

            if (!init_calib_complete)
                recovery_calib_low_d <= 1'b1;

            if (!hreset_d2 && ddr_state != DDR_REARM) begin
                ddr_ready_d <= 1'b0;
                timeout_count <= 24'b0;
                if (ddr_state == DDR_READ_WAIT)
                    ddr_state <= DDR_READ_DRAIN;
                else if ((ddr_state == DDR_WRITE_WAIT) &&
                         (command_accepted_d ^ write_data_accepted_d))
                    ddr_state <= DDR_WRITE_QUAR;
                else if ((ddr_state == DDR_READ_DRAIN) ||
                         (ddr_state == DDR_WRITE_QUAR))
                    ddr_state <= ddr_state;
                else begin
                    ddr_state <= DDR_REARM;
                    rearm_count_d <= 3'b0;
                end
            end
            else begin

            if (abort_toggle_d2 != abort_toggle_seen_d) begin
                abort_toggle_seen_d <= abort_toggle_d2;
                abort_ack_d <= abort_toggle_d2;
                ddr_ready_d <= 1'b0;
                ddr_blocked_d <= 1'b1;
                timeout_count <= 24'b0;
                if (ddr_state == DDR_READ_WAIT || ddr_state == DDR_READ_CMD)
                    ddr_state <= DDR_READ_DRAIN;
                else if (ddr_state == DDR_WRITE_WAIT)
                    ddr_state <= DDR_WRITE_QUAR;
                else
                    ddr_state <= DDR_WRITE_QUAR;
            end
            else begin

            case (ddr_state)
                DDR_REARM: begin
                    ddr_ready_d <= 1'b0;
                    ddr_blocked_d <= 1'b0;
                    timeout_count <= 24'b0;
                    command_accepted_d <= 1'b0;
                    write_data_accepted_d <= 1'b0;
                    if (hreset_d2 && init_calib_complete) begin
                        if (rearm_count_d == 3'd4) begin
                            req_toggle_seen_d <= req_toggle_d2;
                            ddr_ready_d <= 1'b1;
                            ddr_blocked_d <= 1'b0;
                            recovery_calib_low_d <= 1'b0;
                            ddr_state <= DDR_IDLE;
                        end
                        else
                            rearm_count_d <= rearm_count_d + 1'b1;
                    end
                    else
                        rearm_count_d <= 3'b0;
                end

                DDR_IDLE: begin
                    ddr_blocked_d <= 1'b0;
                    timeout_count <= 24'b0;
                    command_accepted_d <= 1'b0;
                    write_data_accepted_d <= 1'b0;
                    if (!init_calib_complete) begin
                        ddr_ready_d <= 1'b0;
                        rearm_count_d <= 3'b0;
                        ddr_state <= DDR_REARM;
                    end
                    else if (req_toggle_d2 != req_toggle_seen_d) begin
                        req_toggle_seen_d <= req_toggle_d2;
                        req_addr_d        <= req_addr_h;
                        req_size_d        <= req_size_h;
                        req_write_d       <= req_write_h;
                        req_wdata_d       <= req_wdata_h;
                        timeout_count     <= 24'b0;
                        if (req_write_h)
                            ddr_state <= DDR_WRITE_WAIT;
                        else
                            ddr_state <= DDR_READ_CMD;
                    end
                end

                DDR_WRITE_WAIT: begin
                    if (!request_valid) begin
                        resp_data_d   <= 64'b0;
                        resp_error_d  <= 1'b1;
                        resp_toggle_d <= ~resp_toggle_d;
                        ddr_state      <= DDR_IDLE;
                    end
                    else if (!init_calib_complete) begin
                        resp_data_d <= 64'b0;
                        resp_error_d <= 1'b1;
                        resp_toggle_d <= ~resp_toggle_d;
                        ddr_ready_d <= 1'b0;
                        if (command_accepted_d ^ write_data_accepted_d)
                            ddr_state <= DDR_WRITE_QUAR;
                        else begin
                            rearm_count_d <= 3'b0;
                            ddr_state <= DDR_REARM;
                        end
                    end
                    else if (write_command_done && write_data_done) begin
                        command_accepted_d <= write_command_done;
                        write_data_accepted_d <= write_data_done;
                        resp_data_d   <= 64'b0;
                        resp_error_d  <= 1'b0;
                        resp_toggle_d <= ~resp_toggle_d;
                        ddr_state      <= DDR_IDLE;
                        timeout_count <= 24'b0;
                    end
                    else if (&timeout_count) begin
                        resp_data_d   <= 64'b0;
                        resp_error_d  <= 1'b1;
                        resp_toggle_d <= ~resp_toggle_d;
                        if (write_command_done ^ write_data_done) begin
                            command_accepted_d <= write_command_done;
                            write_data_accepted_d <= write_data_done;
                            ddr_ready_d <= 1'b0;
                            ddr_state <= DDR_WRITE_QUAR;
                        end
                        else
                            ddr_state <= DDR_IDLE;
                    end
                    else begin
                        if (native_cmd_fire)
                            command_accepted_d <= 1'b1;
                        if (native_write_fire)
                            write_data_accepted_d <= 1'b1;
                        timeout_count <= timeout_count + 1'b1;
                    end
                end

                DDR_READ_CMD: begin
                    if (!request_valid) begin
                        resp_data_d <= 64'b0;
                        resp_error_d <= 1'b1;
                        resp_toggle_d <= ~resp_toggle_d;
                        ddr_state <= DDR_IDLE;
                    end
                    else if (!init_calib_complete) begin
                        resp_data_d <= 64'b0;
                        resp_error_d <= 1'b1;
                        resp_toggle_d <= ~resp_toggle_d;
                        ddr_ready_d <= 1'b0;
                        rearm_count_d <= 3'b0;
                        ddr_state <= DDR_REARM;
                    end
                    else if (native_cmd_fire) begin
                        timeout_count <= 24'b0;
                        ddr_state <= DDR_READ_WAIT;
                    end
                    else if (&timeout_count) begin
                        resp_data_d <= 64'b0;
                        resp_error_d <= 1'b1;
                        resp_toggle_d <= ~resp_toggle_d;
                        ddr_state <= DDR_IDLE;
                    end
                    else
                        timeout_count <= timeout_count + 1'b1;
                end

                DDR_READ_WAIT: begin
                    if (!init_calib_complete) begin
                        resp_data_d <= 64'b0;
                        resp_error_d <= 1'b1;
                        resp_toggle_d <= ~resp_toggle_d;
                        ddr_ready_d <= 1'b0;
                        ddr_state <= DDR_READ_DRAIN;
                    end
                    else if (native_read_valid && native_read_end) begin
                        resp_data_d   <= native_read_data;
                        resp_error_d  <= 1'b0;
                        resp_toggle_d <= ~resp_toggle_d;
                        ddr_state      <= DDR_IDLE;
                        timeout_count  <= 24'b0;
                    end
                    else if (&timeout_count) begin
                        resp_data_d   <= 64'b0;
                        resp_error_d  <= 1'b1;
                        resp_toggle_d <= ~resp_toggle_d;
                        ddr_ready_d    <= 1'b0;
                        recovery_calib_low_d <= 1'b0;
                        ddr_state      <= DDR_READ_DRAIN;
                    end
                    else begin
                        timeout_count <= timeout_count + 1'b1;
                    end
                end

                DDR_READ_DRAIN: begin
                    ddr_ready_d <= 1'b0;
                    ddr_blocked_d <= 1'b1;
                    timeout_count <= 24'b0;
                    if ((native_read_valid && native_read_end) ||
                        (recovery_calib_low_d && init_calib_complete)) begin
                        rearm_count_d <= 3'b0;
                        ddr_state <= DDR_REARM;
                    end
                end

                DDR_WRITE_QUAR: begin
                    ddr_ready_d <= 1'b0;
                    ddr_blocked_d <= 1'b1;
                    timeout_count <= 24'b0;
                    if (recovery_calib_low_d && init_calib_complete) begin
                        rearm_count_d <= 3'b0;
                        ddr_state <= DDR_REARM;
                    end
                end

                default: begin
                    ddr_ready_d <= 1'b0;
                    ddr_blocked_d <= 1'b0;
                    rearm_count_d <= 3'b0;
                    ddr_state <= DDR_REARM;
                end
            endcase
            end
            end
        end
    end

    DDR3_Memory_Interface_Top u_DDR3_Memory_Interface_Top
    (
        .clk                 (ddr_clk_in),
        .pll_stop            (pll_stop),
        .memory_clk          (memory_clk),
        .pll_lock            (pll_lock),
        .rst_n               (rst_n),
        .cmd_ready           (native_cmd_ready),
        .cmd                 (native_cmd),
        .cmd_en              (native_cmd_en),
        .addr                (native_addr),
        .wr_data_rdy         (native_write_ready),
        .wr_data             (native_write_data),
        .wr_data_en          (native_write_en),
        .wr_data_end         (native_write_end),
        .wr_data_mask        (native_write_mask),
        .rd_data             (native_read_data_full),
        .rd_data_valid       (native_read_valid),
        .rd_data_end         (native_read_end),
        .sr_req              (1'b0),
        .ref_req             (1'b0),
        .sr_ack              (),
        .ref_ack             (),
        .init_calib_complete (init_calib_complete),
        .clk_out             (ddr_clk),
        .ddr_rst             (),
        .burst               (1'b1),
        .O_ddr_addr          (ddr_addr),
        .O_ddr_ba            (ddr_ba),
        .O_ddr_cs_n          (ddr_cs_n),
        .O_ddr_ras_n         (ddr_ras_n),
        .O_ddr_cas_n         (ddr_cas_n),
        .O_ddr_we_n          (ddr_we_n),
        .O_ddr_clk           (ddr_ck),
        .O_ddr_clk_n         (ddr_ck_n),
        .O_ddr_cke           (ddr_cke),
        .O_ddr_odt           (ddr_odt),
        .O_ddr_reset_n       (ddr_reset_n),
        .O_ddr_dqm           (ddr_dm),
        .IO_ddr_dq           (ddr_dq),
        .IO_ddr_dqs          (ddr_dqs),
        .IO_ddr_dqs_n        (ddr_dqs_n)
    );

endmodule
