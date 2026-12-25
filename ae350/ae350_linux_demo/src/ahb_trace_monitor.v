// Passive AHB trace monitor for the AE350 DDR port.
//
// Read-only tap of the SoC-to-bridge AHB signals (`DDR_*`). The monitor never
// drives any bus signal and never stalls the bus. It captures one 192-bit
// record per completed AHB beat into a block-RAM array, then streams the
// capture as ASCII lines over its own 115200 baud UART.
//
// Sharing the PL_UART_TXD pin with pl_debug_uart is done with an owner
// handshake: the monitor raises tx_owner, waits GUARD_CYCLES so the diagnostic
// UART can freeze, streams BEGIN..END, and holds tx_owner until well after its
// last stop bit. Both transmitters idle high when deselected, so the pin mux
// never truncates an active byte.
//
// Capture rules follow the bridge's own acceptance semantics at the tap:
//   accept   = hready & htrans[1]                 (address phase acceptance)
//   complete = hready & pipe_valid                (data phase completion)
// Write data is latched one cycle after acceptance, which is exactly the cycle
// the bridge latches HWDATA in FE_WRITE_DATA. Read data is sampled at the
// completion edge, which is exactly when the bridge presents resp_data_h.
//
// Runtime capture window: WIN_LO/WIN_HI/WIN_EN are programmed through the
// CSR mailbox (cfg_* ports, single-toggle atomic program with consume-ack);
// with WIN_EN=0 the monitor never arms (fail-closed). BAUD_DIV=434 gives
// 115200 baud at 50 MHz.
//
// Record layout (192 bit, completion cycle added in the [191:140] pad):
//   [63:0] data    [95:64] addr   [127:96] cycle(accept)
//   [171:140] completion cycle   [191:172] zero pad
//   [130:128] hsize   [133:131] hburst   [135:134] htrans
//   [137:136] next_htrans   [138] hwrite   [139] err
//
// Event frame (native_cmd_fire cadence, drained after END, CRC-8 covered):
//   EVBEG <ver2> <id8> <seq4> <count4> <flags2> <drops8>
//   E <idx4> <cyc4> <cmd1> <addr6>
//   EVEND <seq4> <count4> <flags2> <crc2>
// The EV frame drains the bank frozen at the capture-stop edge; events
// arriving during the record drain accumulate in the fresh active bank.
// Event word layout: {24'b0, addr21[39:19], cmd3[18:16], cyc16[15:0]}.
//
// Record stream (one ASCII line per record, CRC-8 covered):
//   BEGIN <ver2> <id8> <seq4> <count4> <flags2> <base8>
//   B <idx4> <addr8> <cyc8> <sz1> <wr1> <brst1> <t1> <nt1> <err1> <data16> <ccyc8>
//   OVERFLOW <seq4> <drops4>                    (only when beats were dropped)
//   END <seq4> <count4> <flags2> <crc2>
// (ccyc is the LAST B field; the BEGIN version field is 0x01.)
// flags: bit0 truncated, bit1 overflow, bit2 stop address hit.
module ahb_trace_monitor #(
    parameter integer TRACE_DEPTH = 1024,
    parameter integer BAUD_DIV = 434,
    parameter [31:0]  TRACE_ID = 32'h41485431,
    parameter [31:0]  WIN_LO = 32'h04000000,
    parameter [31:0]  WIN_HI = 32'h0400FFFF,
    parameter [31:0]  STOP_ADDR = 32'h00000000,
    parameter integer STOP_ADDR_EN = 0,
    parameter integer IDLE_LIMIT_CYCLES = 2000000,
    parameter integer GUARD_CYCLES = 20000,
    parameter integer POST_HOLD_CYCLES = 12000
)(
    input  wire        clk,
    input  wire        rst_n,
    input  wire [31:0] haddr,
    input  wire [2:0]  hsize,
    input  wire [1:0]  htrans,
    input  wire [2:0]  hburst,
    input  wire        hwrite,
    input  wire        hready,
    input  wire        hresp,
    input  wire [63:0] hwdata,
    input  wire [63:0] hrdata,
    output wire        txd,
    output wire        tx_owner,
    // Config mailbox (APB -> DDR_HCLK, atomic single-toggle program)
    input  wire [31:0] cfg_lo_i,
    input  wire [31:0] cfg_hi_i,
    input  wire [3:0]  cfg_ctrl_i,
    input  wire        cfg_tgl_i,
    output wire        cfg_ack_tgl_o,
    // Counter/stat readout mailbox (APB <-> DDR_HCLK, per-read ack)
    input  wire [4:0]  stat_idx_i,
    input  wire        stat_req_tgl_i,
    output wire [31:0] stat_data_o,
    output wire        stat_ack_tgl_o,
    // bridge taps (fe_* same DDR_HCLK domain; ddr/native pre-synchronized)
    input  wire [6:0]  tap_fe_state_oh_i,
    input  wire [7:0]  tap_ddr_state_oh_i,
    input  wire        tap_rd_line_valid_h_i,
    input  wire [25:0] tap_rd_line_tag_h_i,
    input  wire        tap_native_cmd_en_i,
    input  wire        tap_native_cmd_ready_i,
    input  wire        tap_native_write_en_i,
    input  wire        tap_native_write_ready_i,
    input  wire        tap_native_read_valid_i,
    input  wire [63:0] tap_ev_word_i,
    input  wire        tap_ev_tgl_i,
    input  wire        tap_ev_drop_tgl_i,
    output wire        tap_ev_ack_tgl_o
);
    localparam [1:0] CAP_IDLE  = 2'd0;
    localparam [1:0] CAP_ARMED = 2'd1;
    localparam [1:0] CAP_DRAIN = 2'd2;

    localparam [3:0] D_RELEASE  = 4'd0;
    localparam [3:0] D_GUARD    = 4'd1;
    localparam [3:0] D_BEGIN    = 4'd2;
    localparam [3:0] D_REC_LOAD = 4'd3;
    localparam [3:0] D_REC_WAIT = 4'd4;
    localparam [3:0] D_REC_EMIT = 4'd5;
    localparam [3:0] D_OVF      = 4'd6;
    localparam [3:0] D_END      = 4'd7;
    localparam [3:0] D_HOLD     = 4'd8;
    localparam [3:0] D_REC_LATCH = 4'd9;
    localparam [3:0] D_EV_BEGIN = 4'd10;
    localparam [3:0] D_EV_LOAD  = 4'd11;
    localparam [3:0] D_EV_WAIT  = 4'd12;
    localparam [3:0] D_EV_LATCH = 4'd13;
    localparam [3:0] D_EV_EMIT   = 4'd14;
    localparam [3:0] D_EV_END   = 4'd15;

    localparam [2:0] MK_BEGIN   = 3'd0;
    localparam [2:0] MK_REC     = 3'd1;
    localparam [2:0] MK_OVF     = 3'd2;
    localparam [2:0] MK_END     = 3'd3;
    localparam [2:0] MK_EVBEGIN = 3'd4;
    localparam [2:0] MK_EVENT   = 3'd5;
    localparam [2:0] MK_EVEND   = 3'd6;

    localparam [1:0] PH_PREFIX = 2'd0;
    localparam [1:0] PH_FIELD  = 2'd1;
    localparam [1:0] PH_SEP    = 2'd2;

    // ------------------------------------------------------------ capture side
    reg [31:0] cycle_ctr;
    reg [1:0]  cap_state;
    reg [31:0] base_cycle;
    reg [10:0] rec_count;
    reg [15:0] drop_count;
    reg        flag_truncated;
    reg        flag_overflow;
    reg        flag_stop_hit;
    reg [15:0] trace_seq;
    reg [31:0] idle_count;
    reg        stop_pending;

    reg        pipe_valid;
    reg [31:0] p_addr;
    reg [31:0] p_cycle;
    reg [2:0]  p_hsize;
    reg [2:0]  p_hburst;
    reg [1:0]  p_htrans;
    reg        p_hwrite;
    reg [63:0] p_wdata;
    reg        p_wpending;

    reg [191:0] rec_mem [0:TRACE_DEPTH-1];
    reg [191:0] rd_data;
    reg [31:0]  rd_addr;

    wire accept    = hready && htrans[1];
    wire complete  = hready && pipe_valid;
    wire full_now  = (rec_count == TRACE_DEPTH);
    wire full_after = complete && !full_now && (rec_count == TRACE_DEPTH - 1);
    wire idle_stop = !accept && (idle_count == IDLE_LIMIT_CYCLES - 1);
    wire stop_edge = (complete && stop_pending) || full_after || idle_stop;

    wire [63:0] beat_data = p_hwrite ? (p_wpending ? hwdata : p_wdata) : hrdata;

    // --------------------------------------------- runtime window (CSR)
    reg [31:0] win_lo_r;
    reg [31:0] win_hi_r;
    reg        win_en_r;
    reg        win_valid_r;
    reg        win_reject_sticky;
    wire in_window = win_en_r && (haddr >= win_lo_r) && (haddr <= win_hi_r);

    // completion cycle at the record capture edge
    wire [31:0] comp_cycle = cycle_ctr;

    // Record layout:
    //   [63:0] data    [95:64] addr   [127:96] cycle(accept)
    //   [171:140] completion cycle   [191:172] zero pad
    //   [130:128] hsize   [133:131] hburst   [135:134] htrans
    //   [137:136] next_htrans   [138] hwrite   [139] err
    wire [191:0] rec_in = {20'b0, comp_cycle, hresp, p_hwrite, htrans,
                           p_htrans, p_hburst, p_hsize, p_cycle, p_addr,
                           beat_data};

    // ------------------------------------------------------------ drain side
    reg [3:0]  d_state;
    reg [31:0] guard_count;
    reg [31:0] hold_count;
    reg [10:0] drain_idx;
    reg        msg_launch;
    reg [2:0]  msg_kind;
    reg [7:0]  wait_num;

    reg [31:0] r_cycle;
    reg [31:0] r_addr;
    reg [63:0] r_data;
    reg [2:0]  r_hsize;
    reg [2:0]  r_hburst;
    reg [1:0]  r_htrans;
    reg [1:0]  r_next;
    reg        r_hwrite;
    reg        r_err;
    reg [15:0] r_index;
    reg [31:0] r_ccycle;

    // event-frame latched fields (word = {24'b0, addr21[39:19], cmd3[18:16],
    // cyc16[15:0]})
    reg [15:0] r_ev_cyc;
    reg [2:0]  r_ev_cmd;
    reg [23:0] r_ev_addr;

    reg        tx_owner_r;

    // --------------------------------------------- counters + event RAM
    reg [31:0] cnt_q [0:15];
    reg [63:0] ev_mem0 [0:255];
    reg [63:0] ev_mem1 [0:255];
    reg        bank_active;
    reg [7:0]  ev_wp;
    reg [8:0]  ev_count;
    reg        ev_overflow;
    reg [15:0] ev_drop_cnt;
    reg [8:0]  ev_count_snap;
    reg [15:0] ev_drop_snap;
    reg        ev_overflow_snap;
    reg        cfg_tgl_d1, cfg_tgl_d2, cfg_tgl_d3, cfg_ack_r;
    reg        ev_clr_pulse_r, cnt_clr_pulse_r;
    reg        stat_req_d1, stat_req_d2, stat_req_seen;
    reg [31:0] stat_data_r;
    reg        stat_ack_r;
    reg        ev_tgl_d1, ev_tgl_d2, ev_tgl_seen, ev_ack_r;
    reg        ev_drop_d1, ev_drop_d2, ev_drop_seen;

    // ------------------------------------------------------------ emitter side
    reg        emit_active;
    reg [1:0]  emit_phase;
    reg [7:0]  prefix_idx;
    reg [4:0]  msg_field;
    reg [3:0]  nib_left;
    reg [31:0] sv;
    reg        crlf_state;
    reg [7:0]  msg_count;
    reg [7:0]  crc_r;

    // -------------------------------------------------------------- UART side
    reg [9:0]  tx_shift;
    reg [3:0]  tx_bits;
    reg [31:0] tx_baud;
    reg        tx_busy;
    reg        txd_r;

    wire [63:0] d_data   = rd_data[63:0];
    wire [31:0] d_addr   = rd_data[95:64];
    wire [31:0] d_cycle  = rd_data[127:96];
    wire [2:0]  d_hsize  = rd_data[130:128];
    wire [2:0]  d_hburst = rd_data[133:131];
    wire [1:0]  d_htrans = rd_data[135:134];
    wire [1:0]  d_next   = rd_data[137:136];
    wire        d_hwrite = rd_data[138];
    wire        d_err    = rd_data[139];
    wire [31:0] d_ccycle = rd_data[171:140];
    wire [20:0] d_ev_addr = rd_data[39:19];
    wire [2:0]  d_ev_cmd  = rd_data[18:16];
    wire [15:0] d_ev_cyc  = rd_data[15:0];

    wire [7:0] d_flags = {5'b0, flag_stop_hit, flag_overflow, flag_truncated};

    wire hold_done = (hold_count >= POST_HOLD_CYCLES - 1) && !tx_busy;
    wire drain_complete_w = (d_state == D_HOLD) && hold_done;

    function [7:0] hex_of;
        input [3:0] v;
        begin
            hex_of = (v < 4'd10) ? (8'h30 + {4'b0, v}) :
                                   (8'h41 + {4'b0, v} - 8'd10);
        end
    endfunction

    function [7:0] crc_next;
        input [7:0] crc;
        input [7:0] value;
        integer i;
        reg [7:0] c;
        begin
            c = crc;
            for (i = 0; i < 8; i = i + 1) begin
                if (c[7] ^ value[7])
                    c = {c[6:0], 1'b0} ^ 8'h07;
                else
                    c = {c[6:0], 1'b0};
                value = {value[6:0], 1'b0};
            end
            crc_next = c;
        end
    endfunction

    function [5:0] prefix_len;
        input [2:0] kind;
        begin
            case (kind)
                MK_BEGIN:   prefix_len = 6'd6;
                MK_REC:     prefix_len = 6'd2;
                MK_OVF:     prefix_len = 6'd9;
                MK_EVBEGIN: prefix_len = 6'd6;
                MK_EVENT:   prefix_len = 6'd2;
                MK_EVEND:   prefix_len = 6'd6;
                default:    prefix_len = 6'd4;
            endcase
        end
    endfunction

    function [7:0] prefix_char;
        input [2:0] kind;
        input [5:0] idx;
        reg [7:0] c;
        begin
            c = 8'h20;
            case (kind)
                MK_BEGIN: case (idx)
                    0: c = "B"; 1: c = "E"; 2: c = "G"; 3: c = "I";
                    4: c = "N";
                endcase
                MK_REC: c = (idx == 6'd0) ? "B" : " ";
                MK_OVF: case (idx)
                    0: c = "O"; 1: c = "V"; 2: c = "E"; 3: c = "R";
                    4: c = "F"; 5: c = "L"; 6: c = "O"; 7: c = "W";
                endcase
                MK_EVBEGIN: case (idx)
                    0: c = "E"; 1: c = "V"; 2: c = "B"; 3: c = "E";
                    4: c = "G";
                endcase
                MK_EVENT: c = (idx == 6'd0) ? "E" : " ";
                MK_EVEND: case (idx)
                    0: c = "E"; 1: c = "V"; 2: c = "E"; 3: c = "N";
                    4: c = "D";
                endcase
                default: case (idx)
                    0: c = "E"; 1: c = "N"; 2: c = "D";
                endcase
            endcase
            prefix_char = c;
        end
    endfunction

    function [4:0] field_count;
        input [2:0] kind;
        begin
            case (kind)
                MK_BEGIN:   field_count = 5'd6;
                MK_REC:     field_count = 5'd12;
                MK_OVF:     field_count = 5'd2;
                MK_EVBEGIN: field_count = 5'd6;
                MK_EVENT:   field_count = 5'd4;
                MK_EVEND:   field_count = 5'd4;
                default:    field_count = 5'd4;
            endcase
        end
    endfunction

    function [3:0] field_width;
        input [2:0] kind;
        input [4:0] f;
        begin
            field_width = 4'd1;
            case (kind)
                MK_BEGIN: case (f)
                    0, 4: field_width = 4'd2;
                    1, 5: field_width = 4'd8;
                    default: field_width = 4'd4;
                endcase
                MK_REC: case (f)
                    1, 2, 9, 10, 11: field_width = 4'd8;
                    0: field_width = 4'd4;
                    default: field_width = 4'd1;
                endcase
                MK_OVF: field_width = 4'd4;
                MK_EVBEGIN: case (f)
                    0, 4: field_width = 4'd2;
                    1, 5: field_width = 4'd8;
                    default: field_width = 4'd4;
                endcase
                MK_EVENT: case (f)
                    0, 1: field_width = 4'd4;
                    3: field_width = 4'd6;
                    default: field_width = 4'd1;
                endcase
                MK_EVEND: case (f)
                    0, 1: field_width = 4'd4;
                    default: field_width = 4'd2;
                endcase
                default: case (f)
                    0, 1: field_width = 4'd4;
                    default: field_width = 4'd2;
                endcase
            endcase
        end
    endfunction

    function [31:0] field_value;
        input [2:0] kind;
        input [4:0] f;
        reg [31:0] v;
        begin
            v = 32'd0;
            case (kind)
                MK_BEGIN: case (f)
                    0: v = {8'd1, 24'b0};
                    1: v = TRACE_ID;
                    2: v = {trace_seq, 16'b0};
                    3: v = {5'b0, rec_count, 16'b0};
                    4: v = {d_flags, 24'b0};
                    5: v = base_cycle;
                endcase
                MK_REC: case (f)
                    0:  v = {r_index, 16'b0};
                    1:  v = r_addr;
                    2:  v = r_cycle;
                    3:  v = {1'b0, r_hsize, 28'b0};
                    4:  v = {3'b0, r_hwrite, 28'b0};
                    5:  v = {1'b0, r_hburst, 28'b0};
                    6:  v = {2'b0, r_htrans, 28'b0};
                    7:  v = {2'b0, r_next, 28'b0};
                    8:  v = {3'b0, r_err, 28'b0};
                    9:  v = r_data[63:32];
                    10: v = r_data[31:0];
                    11: v = r_ccycle;
                endcase
                MK_OVF: case (f)
                    0: v = {trace_seq, 16'b0};
                    default: v = {drop_count, 16'b0};
                endcase
                MK_EVBEGIN: case (f)
                    0: v = {8'd1, 24'b0};
                    1: v = TRACE_ID;
                    2: v = {trace_seq, 16'b0};
                    3: v = {7'b0, ev_count_snap, 16'b0};
                    4: v = {{6'b0, ev_overflow_snap, 1'b0}, 24'b0};
                    5: v = {ev_drop_snap, 16'b0};
                endcase
                MK_EVENT: case (f)
                    // field_value is printed TOP-DOWN with field_width nibbles,
                    // so every value must be left-justified to its width. The
                    // 8-bit event index (the bank holds up to 256 events) is
                    // zero-extended into the 4-hex field like the B line's
                    // 16-bit index; the fill goes to the RIGHT of the value
                    // so idx=1 prints 0001 (not 0100).
                    0: v = {8'b0, drain_idx[7:0], 16'b0};
                    1: v = {r_ev_cyc, 16'b0};
                    2: v = {1'b0, r_ev_cmd, 28'b0};
                    3: v = {r_ev_addr, 8'b0};
                endcase
                MK_EVEND: case (f)
                    0: v = {trace_seq, 16'b0};
                    1: v = {7'b0, ev_count_snap, 16'b0};
                    2: v = {{6'b0, ev_overflow_snap, 1'b0}, 24'b0};
                    default: v = {crc_r, 24'b0};
                endcase
                default: case (f)
                    0: v = {trace_seq, 16'b0};
                    1: v = {5'b0, rec_count, 16'b0};
                    2: v = {d_flags, 24'b0};
                    default: v = {crc_r, 24'b0};
                endcase
            endcase
            field_value = v;
        end
    endfunction

    reg [7:0] nchar;
    reg       nsend;
    reg       ncover;

    always @(*) begin
        nchar  = 8'h20;
        nsend  = 1'b0;
        ncover = 1'b0;
        if (emit_active) begin
            ncover = 1'b1;
            case (emit_phase)
                PH_PREFIX: begin
                    nchar = prefix_char(msg_kind, prefix_idx[5:0]);
                    nsend = 1'b1;
                end
                PH_FIELD: begin
                    nchar = hex_of(sv[31:28]);
                    nsend = 1'b1;
                end
                default: begin
                    nchar = (msg_field != field_count(msg_kind) - 5'd1) ?
                            8'h20 : (crlf_state ? 8'h0a : 8'h0d);
                    nsend = 1'b1;
                end
            endcase
            if (((msg_kind == MK_END) || (msg_kind == MK_EVEND)) &&
                (emit_phase == PH_FIELD) && (msg_field == 5'd3))
                ncover = 1'b0;
        end
    end

    wire tx_start = emit_active && !tx_busy && nsend;

    // ------------------------------------------------------------ capture FSM
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cycle_ctr      <= 32'd0;
            cap_state      <= CAP_IDLE;
            base_cycle     <= 32'd0;
            rec_count      <= 11'd0;
            drop_count     <= 16'd0;
            flag_truncated <= 1'b0;
            flag_overflow  <= 1'b0;
            flag_stop_hit  <= 1'b0;
            trace_seq      <= 16'd0;
            idle_count     <= 32'd0;
            stop_pending   <= 1'b0;
            pipe_valid     <= 1'b0;
            p_addr         <= 32'd0;
            p_cycle        <= 32'd0;
            p_hsize        <= 3'd0;
            p_hburst       <= 3'd0;
            p_htrans       <= 2'd0;
            p_hwrite       <= 1'b0;
            p_wdata        <= 64'd0;
            p_wpending     <= 1'b0;
        end else begin
            cycle_ctr <= cycle_ctr + 32'd1;

            if (p_wpending) begin
                p_wdata    <= hwdata;
                p_wpending <= 1'b0;
            end

            if (cap_state == CAP_IDLE) begin
                if (accept && in_window) begin
                    cap_state      <= CAP_ARMED;
                    base_cycle     <= cycle_ctr;
                    rec_count      <= 11'd0;
                    drop_count     <= 16'd0;
                    flag_truncated <= 1'b0;
                    flag_overflow  <= 1'b0;
                    flag_stop_hit  <= 1'b0;
                    idle_count     <= 32'd0;
                    stop_pending   <= STOP_ADDR_EN && (haddr == STOP_ADDR);
                    if (STOP_ADDR_EN && (haddr == STOP_ADDR))
                        flag_stop_hit <= 1'b1;
                    pipe_valid     <= 1'b1;
                    p_addr         <= haddr;
                    p_cycle        <= cycle_ctr;
                    p_hsize        <= hsize;
                    p_hburst       <= hburst;
                    p_htrans       <= htrans;
                    p_hwrite       <= hwrite;
                    p_wpending     <= hwrite;
                end
            end else if (cap_state == CAP_ARMED) begin
                if (complete) begin
                    if (!full_now) begin
                        rec_mem[rec_count] <= rec_in;
                        rec_count <= rec_count + 11'd1;
                    end else begin
                        drop_count    <= drop_count + 16'd1;
                        flag_overflow <= 1'b1;
                    end
                end

                if (accept) begin
                    idle_count <= 32'd0;
                    pipe_valid <= 1'b1;
                    p_addr     <= haddr;
                    p_cycle    <= cycle_ctr;
                    p_hsize    <= hsize;
                    p_hburst   <= hburst;
                    p_htrans   <= htrans;
                    p_hwrite   <= hwrite;
                    p_wpending <= hwrite;
                    if (STOP_ADDR_EN && (haddr == STOP_ADDR)) begin
                        stop_pending  <= 1'b1;
                        flag_stop_hit <= 1'b1;
                    end
                end else begin
                    if (hready)
                        pipe_valid <= 1'b0;
                    if (idle_count != IDLE_LIMIT_CYCLES)
                        idle_count <= idle_count + 32'd1;
                end

                if (complete && stop_pending)
                    stop_pending <= 1'b0;

                if (full_after) begin
                    flag_truncated <= 1'b1;
                    if (accept) begin
                        drop_count    <= drop_count + 16'd1;
                        flag_overflow <= 1'b1;
                    end
                end

                if (stop_edge)
                    cap_state <= CAP_DRAIN;
            end else begin
                if (drain_complete_w) begin
                    cap_state      <= CAP_IDLE;
                    trace_seq      <= trace_seq + 16'd1;
                    rec_count      <= 11'd0;
                    drop_count     <= 16'd0;
                    flag_truncated <= 1'b0;
                    flag_overflow  <= 1'b0;
                    flag_stop_hit  <= 1'b0;
                    pipe_valid     <= 1'b0;
                    p_wpending     <= 1'b0;
                end
            end
        end
    end

    // ---------------------------------------------------------------- drain FSM
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            d_state     <= D_RELEASE;
            guard_count <= 32'd0;
            drain_idx   <= 11'd0;
            rd_addr     <= 32'd0;
            rd_data     <= 192'd0;
            msg_launch  <= 1'b0;
            msg_kind    <= MK_BEGIN;
            wait_num    <= 8'd0;
            tx_owner_r  <= 1'b0;
            r_cycle     <= 32'd0;
            r_addr      <= 32'd0;
            r_data      <= 64'd0;
            r_hsize     <= 3'd0;
            r_hburst    <= 3'd0;
            r_htrans    <= 2'd0;
            r_next      <= 2'd0;
            r_hwrite    <= 1'b0;
            r_err       <= 1'b0;
            r_index     <= 16'd0;
            r_ccycle    <= 32'd0;
            r_ev_cyc    <= 16'd0;
            r_ev_cmd    <= 3'd0;
            r_ev_addr   <= 24'd0;
        end else begin
            msg_launch <= 1'b0;
            // State-qualified read mux: EV states read the frozen bank
            // (bank_active points at the fresh bank after the swap)
            rd_data    <= (d_state == D_EV_WAIT) ?
                          {128'd0, bank_active ? ev_mem0[rd_addr] :
                                                ev_mem1[rd_addr]} :
                          rec_mem[rd_addr];

            case (d_state)
                D_RELEASE: begin
                    tx_owner_r <= 1'b0;
                    if (cap_state == CAP_DRAIN) begin
                        tx_owner_r  <= 1'b1;
                        guard_count <= 32'd0;
                        d_state     <= D_GUARD;
                    end
                end

                D_GUARD: begin
                    tx_owner_r <= 1'b1;
                    if (guard_count == GUARD_CYCLES - 1) begin
                        msg_kind   <= MK_BEGIN;
                        msg_launch <= 1'b1;
                        wait_num   <= msg_count;
                        d_state    <= D_BEGIN;
                    end else begin
                        guard_count <= guard_count + 32'd1;
                    end
                end

                D_BEGIN: begin
                    if (msg_count != wait_num) begin
                        drain_idx <= 11'd0;
                        d_state   <= D_REC_LOAD;
                    end
                end

                D_REC_LOAD: begin
                    if (drain_idx >= rec_count) begin
                        if (drop_count != 16'd0) begin
                            msg_kind   <= MK_OVF;
                            msg_launch <= 1'b1;
                            wait_num   <= msg_count;
                            d_state    <= D_OVF;
                        end else begin
                            msg_kind   <= MK_END;
                            msg_launch <= 1'b1;
                            wait_num   <= msg_count;
                            d_state    <= D_END;
                        end
                    end else begin
                        rd_addr <= {21'b0, drain_idx};
                        d_state <= D_REC_WAIT;
                    end
                end

                D_REC_WAIT: begin
                    d_state <= D_REC_LATCH;
                end

                D_REC_LATCH: begin
                    r_data   <= d_data;
                    r_addr   <= d_addr;
                    r_cycle  <= d_cycle;
                    r_ccycle <= d_ccycle;
                    r_hsize  <= d_hsize;
                    r_hburst <= d_hburst;
                    r_htrans <= d_htrans;
                    r_next   <= d_next;
                    r_hwrite <= d_hwrite;
                    r_err    <= d_err;
                    r_index  <= {5'b0, drain_idx};
                    msg_kind   <= MK_REC;
                    msg_launch <= 1'b1;
                    wait_num   <= msg_count;
                    d_state    <= D_REC_EMIT;
                end

                D_REC_EMIT: begin
                    if (msg_count != wait_num) begin
                        drain_idx <= drain_idx + 11'd1;
                        d_state   <= D_REC_LOAD;
                    end
                end

                D_OVF: begin
                    if (msg_count != wait_num) begin
                        msg_kind   <= MK_END;
                        msg_launch <= 1'b1;
                        wait_num   <= msg_count;
                        d_state    <= D_END;
                    end
                end

                D_END: begin
                    if (msg_count != wait_num) begin
                        msg_kind   <= MK_EVBEGIN;
                        msg_launch <= 1'b1;
                        wait_num   <= msg_count;
                        drain_idx  <= 11'd0;
                        d_state    <= D_EV_BEGIN;
                    end
                end

                D_EV_BEGIN: begin
                    if (msg_count != wait_num) begin
                        d_state <= D_EV_LOAD;
                    end
                end

                D_EV_LOAD: begin
                    if (drain_idx >= {2'b0, ev_count_snap}) begin
                        msg_kind   <= MK_EVEND;
                        msg_launch <= 1'b1;
                        wait_num   <= msg_count;
                        d_state    <= D_EV_END;
                    end else begin
                        rd_addr <= {21'b0, drain_idx};
                        d_state <= D_EV_WAIT;
                    end
                end

                D_EV_WAIT: begin
                    d_state <= D_EV_LATCH;
                end

                D_EV_LATCH: begin
                    r_ev_cyc   <= d_ev_cyc;
                    r_ev_cmd   <= d_ev_cmd;
                    r_ev_addr  <= {3'b0, d_ev_addr};
                    msg_kind   <= MK_EVENT;
                    msg_launch <= 1'b1;
                    wait_num   <= msg_count;
                    d_state    <= D_EV_EMIT;
                end

                D_EV_EMIT: begin
                    if (msg_count != wait_num) begin
                        drain_idx <= drain_idx + 11'd1;
                        d_state   <= D_EV_LOAD;
                    end
                end

                D_EV_END: begin
                    if (msg_count != wait_num) begin
                        hold_count <= 32'd0;
                        d_state    <= D_HOLD;
                    end
                end

                default: begin
                    tx_owner_r <= 1'b1;
                    if (hold_done) begin
                        tx_owner_r <= 1'b0;
                        d_state    <= D_RELEASE;
                        hold_count <= 32'd0;
                    end else if (hold_count != POST_HOLD_CYCLES - 1) begin
                        hold_count <= hold_count + 32'd1;
                    end
                end
            endcase
        end
    end

    // ---------------------------------------------------------- emitter engine
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            emit_active <= 1'b0;
            emit_phase  <= PH_PREFIX;
            prefix_idx  <= 8'd0;
            msg_field   <= 5'd0;
            nib_left    <= 4'd0;
            sv          <= 32'd0;
            crlf_state  <= 1'b0;
            msg_count   <= 8'd0;
            crc_r       <= 8'd0;
        end else begin
            if (!emit_active) begin
                if (msg_launch) begin
                    emit_active <= 1'b1;
                    emit_phase  <= PH_PREFIX;
                    prefix_idx  <= 8'd0;
                    msg_field   <= 5'd0;
                    nib_left    <= 4'd0;
                    sv          <= 32'd0;
                    crlf_state  <= 1'b0;
                    if ((msg_kind == MK_BEGIN) || (msg_kind == MK_EVBEGIN))
                        crc_r <= 8'd0;
                end
            end else if (tx_start) begin
                if (ncover)
                    crc_r <= crc_next(crc_r, nchar);

                case (emit_phase)
                    PH_PREFIX: begin
                        if ({2'b0, prefix_idx} + 9'd1 < {3'b0, prefix_len(msg_kind)}) begin
                            prefix_idx <= prefix_idx + 8'd1;
                        end else begin
                            emit_phase <= PH_FIELD;
                            msg_field  <= 5'd0;
                            sv         <= field_value(msg_kind, 5'd0);
                            nib_left   <= field_width(msg_kind, 5'd0) - 4'd1;
                        end
                    end

                    PH_FIELD: begin
                        if (nib_left != 4'd0) begin
                            sv       <= {sv[27:0], 4'b0};
                            nib_left <= nib_left - 4'd1;
                        end else if ((msg_kind == MK_REC) &&
                                     (msg_field == 5'd9)) begin
                            msg_field <= 5'd10;
                            sv        <= field_value(MK_REC, 5'd10);
                            nib_left  <= 4'd7;
                        end else begin
                            emit_phase <= PH_SEP;
                            crlf_state <= 1'b0;
                        end
                    end

                    default: begin
                        if (msg_field != field_count(msg_kind) - 5'd1) begin
                            msg_field  <= msg_field + 5'd1;
                            if (((msg_kind == MK_END) || (msg_kind == MK_EVEND)) &&
                                (msg_field == 5'd2))
                                sv <= {crc_next(crc_r, nchar), 24'b0};
                            else
                                sv <= field_value(msg_kind, msg_field + 5'd1);
                            nib_left   <= field_width(msg_kind, msg_field + 5'd1) - 4'd1;
                            emit_phase <= PH_FIELD;
                        end else if (!crlf_state) begin
                            crlf_state <= 1'b1;
                        end else begin
                            emit_active <= 1'b0;
                            msg_count   <= msg_count + 8'd1;
                        end
                    end
                endcase
            end
        end
    end

    // ------------------------------------------------------------- UART engine
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_shift <= 10'h3ff;
            tx_bits  <= 4'd0;
            tx_baud  <= 32'd0;
            tx_busy  <= 1'b0;
            txd_r    <= 1'b1;
        end else begin
            if (!tx_busy) begin
                txd_r <= 1'b1;
                if (tx_start) begin
                    tx_shift <= {1'b1, nchar, 1'b0};
                    tx_bits  <= 4'd0;
                    tx_baud  <= 32'd0;
                    tx_busy  <= 1'b1;
                    txd_r    <= 1'b0;
                end
            end else if (tx_baud == BAUD_DIV - 1) begin
                tx_baud <= 32'd0;
                if (tx_bits == 4'd9) begin
                    tx_busy <= 1'b0;
                    txd_r   <= 1'b1;
                end else begin
                    tx_bits  <= tx_bits + 4'd1;
                    tx_shift <= {1'b1, tx_shift[9:1]};
                    txd_r    <= tx_shift[1];
                end
            end else begin
                tx_baud <= tx_baud + 32'd1;
            end
        end
    end

    // ------------------------------------------------ window config CDC
    // APB -> DDR_HCLK: 2-FF toggle sync + edge; 3-word payload held stable by
    // the APB side across the handshake (atomic single-toggle program).
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cfg_tgl_d1        <= 1'b0;
            cfg_tgl_d2        <= 1'b0;
            cfg_tgl_d3        <= 1'b0;
            cfg_ack_r         <= 1'b0;
            ev_clr_pulse_r    <= 1'b0;
            cnt_clr_pulse_r   <= 1'b0;
            win_lo_r          <= WIN_LO;
            win_hi_r          <= WIN_HI;
            win_en_r          <= 1'b0;
            win_valid_r       <= 1'b0;
            win_reject_sticky <= 1'b0;
        end else begin
            cfg_tgl_d1      <= cfg_tgl_i;
            cfg_tgl_d2      <= cfg_tgl_d1;
            ev_clr_pulse_r  <= 1'b0;
            cnt_clr_pulse_r <= 1'b0;
            if (cfg_tgl_d2 != cfg_tgl_d3) begin
                cfg_tgl_d3 <= cfg_tgl_d2;
                // three-way: EN=0 disable / EN=1 & LO>HI keep + sticky / else
                // accept
                if (!cfg_ctrl_i[0]) begin
                    win_en_r    <= 1'b0;
                    win_valid_r <= 1'b0;
                end else if (cfg_lo_i > cfg_hi_i) begin
                    win_reject_sticky <= 1'b1;
                end else begin
                    win_lo_r    <= cfg_lo_i;
                    win_hi_r    <= cfg_hi_i;
                    win_en_r    <= 1'b1;
                    win_valid_r <= 1'b1;
                    // an accepted program clears the invalid-range sticky
                    win_reject_sticky <= 1'b0;
                end
                if (cfg_ctrl_i[2])
                    ev_clr_pulse_r <= 1'b1;
                if (cfg_ctrl_i[3])
                    cnt_clr_pulse_r <= 1'b1;
                cfg_ack_r <= ~cfg_ack_r;
            end
        end
    end

    // --------------------------------------------- counter block (16 x 32)
    // FE counters are exact DDR_HCLK cycles (same domain). DDR/native taps are
    // 2-FF pre-synchronized levels (HCLK-sampled); the exact
    // per-command metric is the event RAM.
    wire        cnt_cmd_stall   = tap_native_cmd_en_i && !tap_native_cmd_ready_i;
    wire        cnt_write_stall = tap_native_write_en_i && !tap_native_write_ready_i;
    wire        collision_pulse = accept && hwrite && tap_fe_state_oh_i[0] &&
                                  tap_rd_line_valid_h_i &&
                                  (haddr[30:5] == tap_rd_line_tag_h_i);
    integer ci;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (ci = 0; ci < 16; ci = ci + 1)
                cnt_q[ci] <= 32'd0;
        end else if (cnt_clr_pulse_r) begin
            for (ci = 0; ci < 16; ci = ci + 1)
                cnt_q[ci] <= 32'd0;
        end else begin
            if (tap_fe_state_oh_i[0] && (cnt_q[0]  != 32'hFFFFFFFF)) cnt_q[0]  <= cnt_q[0]  + 32'd1;
            if (tap_fe_state_oh_i[1] && (cnt_q[1]  != 32'hFFFFFFFF)) cnt_q[1]  <= cnt_q[1]  + 32'd1;
            if (tap_fe_state_oh_i[2] && (cnt_q[2]  != 32'hFFFFFFFF)) cnt_q[2]  <= cnt_q[2]  + 32'd1;
            if (tap_fe_state_oh_i[3] && (cnt_q[3]  != 32'hFFFFFFFF)) cnt_q[3]  <= cnt_q[3]  + 32'd1;
            if (tap_fe_state_oh_i[4] && (cnt_q[4]  != 32'hFFFFFFFF)) cnt_q[4]  <= cnt_q[4]  + 32'd1;
            if (tap_fe_state_oh_i[5] && (cnt_q[5]  != 32'hFFFFFFFF)) cnt_q[5]  <= cnt_q[5]  + 32'd1;
            if (tap_fe_state_oh_i[6] && (cnt_q[6]  != 32'hFFFFFFFF)) cnt_q[6]  <= cnt_q[6]  + 32'd1;
            // DDR one-hot bits: WRITE_WAIT=2, READ_CMD=3, READ_WAIT=4,
            // READ_DRAIN=5, WRITE_QUAR=6 (state encodings 3'd2..3'd6)
            if (tap_ddr_state_oh_i[2] && (cnt_q[7]  != 32'hFFFFFFFF)) cnt_q[7]  <= cnt_q[7]  + 32'd1;
            if (tap_ddr_state_oh_i[3] && (cnt_q[8]  != 32'hFFFFFFFF)) cnt_q[8]  <= cnt_q[8]  + 32'd1;
            if (tap_ddr_state_oh_i[4] && (cnt_q[9]  != 32'hFFFFFFFF)) cnt_q[9]  <= cnt_q[9]  + 32'd1;
            if (tap_ddr_state_oh_i[5] && (cnt_q[10] != 32'hFFFFFFFF)) cnt_q[10] <= cnt_q[10] + 32'd1;
            if (tap_ddr_state_oh_i[6] && (cnt_q[11] != 32'hFFFFFFFF)) cnt_q[11] <= cnt_q[11] + 32'd1;
            if (cnt_cmd_stall     && (cnt_q[12] != 32'hFFFFFFFF)) cnt_q[12] <= cnt_q[12] + 32'd1;
            if (cnt_write_stall   && (cnt_q[13] != 32'hFFFFFFFF)) cnt_q[13] <= cnt_q[13] + 32'd1;
            if (tap_native_read_valid_i && (cnt_q[14] != 32'hFFFFFFFF)) cnt_q[14] <= cnt_q[14] + 32'd1;
            if (collision_pulse   && (cnt_q[15] != 32'hFFFFFFFF)) cnt_q[15] <= cnt_q[15] + 32'd1;
        end
    end

    // ------------------------------------------- stat readout mailbox
    function [31:0] stat_value;
        input [4:0] idx;
        begin
            case (idx)
                5'd16: stat_value = {6'b0, ev_drop_snap, ev_overflow_snap,
                                     ev_count_snap};
                5'd17: stat_value = {flag_stop_hit, flag_overflow,
                                     flag_truncated, 2'b0, drop_count,
                                     rec_count};
                5'd18: stat_value = {31'b0, win_en_r};
                5'd19: stat_value = {31'b0, win_valid_r};
                5'd20: stat_value = {31'b0, win_reject_sticky};
                default: stat_value = cnt_q[idx[3:0]];
            endcase
        end
    endfunction

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            stat_req_d1   <= 1'b0;
            stat_req_d2   <= 1'b0;
            stat_req_seen <= 1'b0;
            stat_data_r   <= 32'd0;
            stat_ack_r    <= 1'b0;
        end else begin
            stat_req_d1 <= stat_req_tgl_i;
            stat_req_d2 <= stat_req_d1;
            if (stat_req_d2 != stat_req_seen) begin
                stat_req_seen <= stat_req_d2;
                stat_data_r   <= stat_value(stat_idx_i);
                stat_ack_r    <= ~stat_ack_r;
            end
        end
    end

    // ---------------------------------------------- event capture block
    // Double-bank event RAM: the capture FSM's stop_edge freezes and
    // swaps; this block owns ALL ev_* regs. Native events arriving during the
    // record drain accumulate in the fresh active bank. The event word is
    // re-packed to {pad25, addr21, cmd3, cyc16} = 64 bit.
    wire        ev_edge    = (ev_tgl_d2 != ev_tgl_seen);
    wire [20:0] ev_addr21  = tap_ev_word_i[39:19];
    wire        ev_in_win  = win_en_r &&
                            (ev_addr21 >= win_lo_r[30:10]) &&
                            (ev_addr21 <= win_hi_r[30:10]);
    wire        ev_swap    = stop_edge && (cap_state == CAP_ARMED);
    wire        ev_store   = ev_edge && win_en_r && ev_in_win &&
                            (ev_count != 9'd256) && !ev_clr_pulse_r;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ev_tgl_d1        <= 1'b0;
            ev_tgl_d2        <= 1'b0;
            ev_tgl_seen      <= 1'b0;
            ev_ack_r         <= 1'b0;
            ev_drop_d1       <= 1'b0;
            ev_drop_d2       <= 1'b0;
            ev_drop_seen     <= 1'b0;
            bank_active      <= 1'b0;
            ev_wp            <= 8'd0;
            ev_count         <= 9'd0;
            ev_overflow      <= 1'b0;
            ev_drop_cnt      <= 16'd0;
            ev_count_snap    <= 9'd0;
            ev_drop_snap     <= 16'd0;
            ev_overflow_snap <= 1'b0;
        end else begin
            ev_tgl_d1  <= tap_ev_tgl_i;
            ev_tgl_d2  <= ev_tgl_d1;
            ev_drop_d1 <= tap_ev_drop_tgl_i;
            ev_drop_d2 <= ev_drop_d1;
            if (ev_swap) begin
                // freeze + snapshot + reset fresh bank; this block owns
                // all ev_* regs
                ev_count_snap    <= ev_count;
                ev_drop_snap     <= ev_drop_cnt;
                ev_overflow_snap <= ev_overflow;
                bank_active      <= ~bank_active;
                ev_wp            <= 8'd0;
                ev_count         <= 9'd0;
                ev_overflow      <= 1'b0;
            end else if (ev_clr_pulse_r) begin
                ev_wp       <= 8'd0;
                ev_count    <= 9'd0;
                ev_overflow <= 1'b0;
                ev_drop_cnt <= 16'd0;
            end else begin
                if (ev_edge) begin
                    ev_tgl_seen <= ev_tgl_d2;
                    ev_ack_r    <= ~ev_ack_r;
                    if (ev_store) begin
                        // tap_ev_word_i is held stable by the bridge until
                        // ack, so sampling it directly at the edge is safe
                        if (bank_active)
                            ev_mem1[ev_wp] <= tap_ev_word_i;
                        else
                            ev_mem0[ev_wp] <= tap_ev_word_i;
                        ev_wp    <= ev_wp + 8'd1;
                        ev_count <= ev_count + 9'd1;
                    end else if (win_en_r && ev_in_win &&
                                 (ev_count == 9'd256)) begin
                        ev_overflow <= 1'b1;
                    end
                end
                if (ev_drop_d2 != ev_drop_seen) begin
                    ev_drop_seen <= ev_drop_d2;
                    if (!ev_clr_pulse_r && (ev_drop_cnt != 16'hFFFF))
                        ev_drop_cnt <= ev_drop_cnt + 16'd1;
                end
            end
        end
    end

    assign cfg_ack_tgl_o    = cfg_ack_r;
    assign stat_data_o      = stat_data_r;
    assign stat_ack_tgl_o   = stat_ack_r;
    assign tap_ev_ack_tgl_o = ev_ack_r;

    assign txd      = txd_r;
    assign tx_owner = tx_owner_r;
endmodule
