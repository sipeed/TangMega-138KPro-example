/*
 * apb_to_wb_bridge.v
 * ---------------------------------------------------------------------------
 * APB4 slave -> Wishbone master bridge: the ONE protocol conversion in the
 * AE350 SD-control path.
 *
 * Architecture rule: exactly one conversion.  The LiteSDCard glue exposes
 * a native Wishbone CSR slave; this bridge terminates the AE350 Extended APB
 * slave window and issues Wishbone single transfers.  No other ext-parallel-bus
 * converter is instantiated in the SD control path.
 *
 * Clocking: pclk/presetn only.  In the integrated design the glue's
 * hclk/hresetn tie to the same APB clock/reset, so no CDC is introduced.
 *
 * SPI target-select sideband: a local SPI target-select register at offset 0x0500
 * (0xF8000500) is decoded before the Wishbone path. It is inside the 64 KiB
 * window and above the five SD CSR regions (0x000..0x4FF), so it never
 * collides with the glue map. A write updates spi_sel_fb only when spi_cs_n
 * is high (controller CS deasserted); a read returns {31'b0, spi_sel_fb}.
 * Local accesses complete with the registered APB response and issue no
 * Wishbone transaction.
 *
 * Window: the registered request boundary matches
 * req_paddr_hi_q == 16'hF800 -> 64 KiB region at 0xF8000000 (registered
 * request boundary: no live psel/paddr term in the hit/decode cones).
 * Only req_addr[15:0] is
 * forwarded as the glue byte address: m_wb_adr = {16'h0000, req_addr}. An
 * out-of-window access terminates with pready=1/pslverr=1 and issues no
 * Wishbone transaction; an in-window unmapped address is forwarded and the
 * glue terminates it with csr_wb_err -> pslverr=1 (unmapped in-window
 * accesses signal an error instead of returning OKAY zero data; never a hang).
 *
 * PSTRB mapping: write m_wb_sel = (pstrb != 0) ? pstrb : 4'b1111;
 * read m_wb_sel = 4'b1111 (APB4 PSTRB is a write strobe).  PPROT is ignored.
 * The glue's per-region Wishbone2CSR only uses sel != 0 as a read/write gate
 * and stores full CSR words, so this is observationally identical to the
 * pstrb -> transfer-size -> per-region sel composition for every legal access.
 *
 * FSM (single outstanding transfer; APB setup -> registered decode -> access):
 *   ST_IDLE : capture the request descriptor unconditionally on every ST_IDLE
 *             cycle (CE = state==ST_IDLE, so PSEL is not in any descriptor
 *             CE cone). On setup (psel && !penable) enter ST_DEC; the
 *             descriptor is consumed only after the decode stage.
 *   ST_DEC  : registered decode stage (the first APB access cycle,
 *             PREADY low). Every hit/readback/write-enable decode is computed
 *             from the captured request registers, not from the live APB
 *             inputs. The registered local-write qualifiers commit_q,
 *             busy_deny_q and commit_cs_n_q are sampled here (end of ST_DEC) so
 *             the busy PSLVERR and the local commit use the same values. A
 *             !psel aborts. Branch: local (0x0500/0x0504/config/stat/SPI) ->
 *             ST_RESP; in-window Wishbone -> ST_XFER; !hit -> ST_ERR.
 *   ST_XFER : m_wb_cyc/stb asserted, request held.  pready is LOW for the
 *             whole transfer state.  On m_wb_ack|m_wb_err the Wishbone
 *             data/error is captured into wb_rdata_q/wb_err_q (pipeline
 *             flops) and the FSM moves to ST_RESP.  If psel deasserts
 *             mid-access the transfer is aborted and m_wb_cyc/stb drop; the
 *             bridge returns to IDLE (safe recovery).
 *   ST_RESP : response wait phase (PREADY low). Local source values were
 *             captured in ST_DEC; this cycle loads the APB boundary
 *             registers. A stat mailbox read issues its request toggle here
 *             only after the psel abort check. A local write does not commit
 *             in this cycle; the registered qualifiers gate the ST_RESP2
 *             commit. A !psel aborts with no stat request, SPI pulse, or
 *             local commit.
 *   ST_RESP2: completion phase (PREADY=1) and the only local-write commit
 *             edge. The config/status shadows and COMMIT use commit_q &&
 *             !busy_deny_q; the 0x0500 select uses commit_q && req_cs_n_q &&
 *             commit_cs_n_q; the 0x0504 enable/clear uses commit_q; the SPI
 *             local access pulse is already high this cycle. The FSM returns
 *             to IDLE, so a back-to-back transfer's SETUP is always observed
 *             even when PSEL is held high.
 *   ST_ERR  : APB error completion for a non-hit access (no Wishbone). The
 *             error is loaded from the request-register !hit decode at the
 *             end of ST_DEC; PREADY/PSLVERR are registered outputs and the
 *             access completes on the following cycle. A psel deassert returns to IDLE.
 *   ST_STAT : stat mailbox wait; a bounded 16-bit timeout completes OKAY
 *             fail-soft. A !psel aborts (any issued request data is
 *             discarded).
 * Reset at any point returns to ST_IDLE with m_wb_cyc/stb=0, zeroed
 * registered response outputs, and PREADY low. If the APB master is still in
 * access after reset, post_reset_q holds PREADY low until the master aborts
 * or starts a new setup phase, so the reset IDLE response cannot become a
 * stale completion.
 *
 */

`timescale 1ns/1ps

module apb_to_wb_bridge (
    // APB4 slave (AE350 Extended APB port)
    input  wire        pclk,
    input  wire        presetn,
    input  wire [31:0] paddr,
    input  wire        psel,
    input  wire        penable,
    input  wire        pwrite,
    input  wire [31:0] pwdata,
    input  wire [3:0]  pstrb,
    input  wire [2:0]  pprot,      // ignored
    output wire [31:0] prdata,
    output wire        pready,
    output wire        pslverr,

    // Fabric SPI target-select sideband. The atcspi200 has one native
    // chip select; the SPI MUX needs a target bit (0 = WS2812/CS0, 1 = Flash
    // B/CS1). This bridge owns a local, non-Wishbone register at APB offset
    // 0x0500 (0xF8000500, inside the 64 KiB window, just above the five SD CSR
    // regions 0x000..0x4FF). A write updates the bit only while spi_cs_n is
    // high (controller CS deasserted), so the target cannot change during a
    // transfer. A read returns {31'b0, spi_sel_fb}. The access completes with
    // the registered APB response (one wait state) and issues no Wishbone
    // transaction.
    input  wire        spi_cs_n,   // atcspi200 CSN: 1 = deasserted/idle
    output wire        spi_sel_fb, // 0 = WS2812/CS0, 1 = Flash B/CS1

    // DDR read-line control/status at APB offset 0x0504. Write bit0 = enable,
    // bit1 = clear hit status. Read = {hit_count[15:0], 14'b0, hit_sticky,
    // enable}. The DDR-domain hit toggle is synchronized here.
    input  wire        ddr_line_hit_tgl,
    output wire        ddr_line_en,

    // PL SPI local register file at 0xF8002000 (inside this bridge's
    // 64 KiB window, above the five SD CSR regions 0x000..0x4FF, and never
    // forwarded to Wishbone). The controller is the project-local
    // apb_spi_master instance below; its pads are shared with the atcspi200
    // through the top-level spi_mux owner MUX. Note: in the current top the
    // RXV SDHCI window occupies 0xF8002000..0xF8002FFF first, so this register
    // window is shadowed/unreachable there.
    input  wire        spi_miso_i,
    output wire        spi_sclk_o,
    output wire        spi_mosi_o,
    output wire        spi_cs0_n_o,
    output wire        spi_cs1_n_o,
    output wire        spi_busy_o,
    output wire        spi_owner_req_o,
    input  wire        spi_owner_actual_i,

    // Wishbone master (single slave: the WB LiteSDCard CSR glue)
    output wire [31:0] m_wb_adr,
    output wire [31:0] m_wb_dat_w,
    output wire [3:0]  m_wb_sel,
    output wire        m_wb_cyc,
    output wire        m_wb_stb,
    output wire        m_wb_we,
    input  wire [31:0] m_wb_dat_r,
    input  wire        m_wb_ack,
    input  wire        m_wb_err,

    // Instrumentation CSRs (observation-only control plane). The config
    // outbound is an atomic single-toggle mailbox: all three words are
    // latched into shadows, ONE toggle ships them, and re-programming is
    // blocked until the DDR-side consume-ack returns. Counter reads use a
    // per-read stat mailbox round trip. Fail-closed: shadows reset to the
    // disabled window (EN=0); a busy program completes with pslverr and
    // leaves the shadows unchanged.
    output wire [31:0] cfg_win_lo_o,
    output wire [31:0] cfg_win_hi_o,
    output wire [3:0]  cfg_ctrl_o,
    output wire        cfg_tgl_o,
    input  wire        cfg_ack_tgl_i,
    output wire [4:0]  stat_idx_o,
    output wire        stat_req_tgl_o,
    input  wire [31:0] stat_data_i,
    input  wire        stat_ack_tgl_i
);

    localparam [15:0] APB_WIN_HI = 16'hF800;
    // Fabric SPI target-select register: 0xF8000500, inside the 64 KiB
    // window and just above the five SD CSR regions (0x000..0x4FF). It is
    // handled locally and is never forwarded to the Wishbone glue.
    localparam [15:0] SPI_SEL_ADDR = 16'h0500;
    localparam [15:0] DDR_LINE_ADDR = 16'h0504;
    // PL SPI register window: 0xF8002000..0xF800203F (64 bytes). This is a
    // local, non-Wishbone register file, like the 0x0500 select register.
    // (Shadowed by the RXV SDHCI window in the current top.)
    localparam [15:0] SPI_LOCAL_ADDR = 16'h2000;
    localparam [15:0] SPI_LOCAL_MASK = 16'hFFC0;

    // Instrumentation CSR window: 0x0508/0x050C/0x0510 config (shadow
    // readback), 0x0514 STATUS (APB-side cfg state), 0x0518..0x055C stat
    // mailbox reads (idx = (addr-0x0518)>>2: 0..11 STATE, 12..14 NAT,
    // 15 COLL, 16 EVSTAT, 17 MONSTAT, 18..20 applied window state; window
    // 0x0518..0x0568). Contiguous word-aligned mapping. A WRITE to the stat
    // window is treated as a read (no side effect).
    localparam [15:0] CFG_WIN_LO_ADDR  = 16'h0508;
    localparam [15:0] CFG_WIN_HI_ADDR  = 16'h050C;
    localparam [15:0] CFG_CTRL_ADDR    = 16'h0510;
    localparam [15:0] CFG_STATUS_ADDR  = 16'h0514;
    // stat window 0x0518..0x0568 (idx 0..17 counters + 18/19/20 applied
    // window state) is decoded by the nibble-window decode below

    localparam [2:0] ST_IDLE = 3'd0,
                     ST_XFER = 3'd1,
                     ST_RESP = 3'd2,
                     ST_ERR  = 3'd3,
                     ST_RESP2 = 3'd4,
                     ST_STAT  = 3'd5,
                     ST_DEC   = 3'd6,
                     ST_CAP   = 3'd7;

    reg [2:0]  state;
    reg [15:0] req_addr;
    reg [15:0] req_paddr_hi_q;
    reg [31:0] req_wdata;
    reg [3:0]  req_sel;
    reg        req_we;
    reg        req_cs_n_q;
    reg        acc_q;         // DEC-edge access sample (psel&&penable)
    reg        busy_deny_q;   // registered cfg busy decision (ST_DEC)
    reg        commit_cs_n_q; // registered spi_cs_n at the decode edge
    reg        post_reset_q;  // block stale completion until a new setup
    reg        pready_r;      // registered APB boundary ready
    reg [31:0] prdata_r;      // registered APB boundary read data
    reg        pslverr_r;     // registered APB boundary error
    reg        sel_fb_q;      // SPI target select (0=WS2812, 1=Flash B)

    // PL SPI local access state.
    reg        spi_hit_q;
    reg [5:0]  spi_addr_q;
    reg        spi_write_q;
    reg [31:0] spi_wdata_q;
    reg        spi_access_q;   // registered local-SPI access pulse (ST_RESP2)
    wire       spi_access = spi_access_q;

    // Registered 0x0500 select decode and pre-access read value.
    // The decode and read capture happen in ST_DEC from the request
    // registers, so the select path never drives prdata_r from the live
    // PSEL/PADDR mux.
    reg        sel_hit_q;
    reg [31:0] sel_rdata_q;

    // DDR read-line control/status. hit toggle is DDR-domain.
    reg        ddr_line_en_q;
    reg [15:0] ddr_line_hit_count_q;
    reg        ddr_line_hit_sticky_q;
    (* syn_preserve = 1, syn_keep = 1 *) reg ddr_line_hit_d1;
    (* syn_preserve = 1, syn_keep = 1 *) reg ddr_line_hit_d2;
    (* syn_preserve = 1, syn_keep = 1 *) reg ddr_line_hit_d3;
    reg        line_hit_q;
    reg [31:0] line_rdata_q;
    assign ddr_line_en = ddr_line_en_q;

    // Instrumentation CSR state (APB domain).
    reg [31:0] win_lo_sh;
    reg [31:0] win_hi_sh;
    reg [3:0]  ctrl_sh;
    reg        cfg_busy_q;
    reg        cfg_err_sticky_q;
    reg [15:0] cfg_timeout_q;
    reg        cfg_tgl_q;
    (* syn_preserve = 1, syn_keep = 1 *) reg cfg_ack_d1;
    (* syn_preserve = 1, syn_keep = 1 *) reg cfg_ack_d2;
    reg        cfg_ack_seen;
    reg        stat_req_tgl_q;
    (* syn_preserve = 1, syn_keep = 1 *) reg stat_ack_d1;
    (* syn_preserve = 1, syn_keep = 1 *) reg stat_ack_d2;
    reg        stat_ack_seen;
    reg [4:0]  stat_idx_q;
    reg        cfg_win_hit_q;
    reg        cfg_ctrl_hit_q;
    reg        cfg_status_hit_q;
    reg        cfg_stat_hit_q;
    reg        cfg_win_lo_hit_q;
    reg [31:0] cfg_rdata_q;
    reg [15:0] stat_timer_q;

    // APB read pipeline. The Wishbone response is captured into these flops
    // on the ST_XFER->ST_RESP edge, then loaded into prdata_r/pslverr_r on
    // the ST_RESP->ST_RESP2 edge. This removes the live APB_PSEL term from the
    // prdata_r D cone at the cost of one extra APB wait state. prdata/pslverr
    // remain the registered APB boundary outputs.
    reg [31:0] wb_rdata_q;
    reg        wb_err_q;

    // Registered request-boundary decode: every hit below is
    // computed from the ST_IDLE-captured request registers, so the live APB
    // inputs are not in any hit/readback/write-enable CE or D cone. `psel`
    // and `penable` are used only for the SETUP trigger, the abort checks,
    // and the request/qualifier capture.
    wire setup = psel && !penable;
    wire hit   = (req_paddr_hi_q == APB_WIN_HI);
    wire sel_hit = hit && (req_addr == SPI_SEL_ADDR);
    wire spi_hit = hit && ((req_addr & SPI_LOCAL_MASK) == SPI_LOCAL_ADDR);
    wire line_hit = hit && (req_addr == DDR_LINE_ADDR);
    // Instrumentation CSR decodes (local, never forwarded to Wishbone)
    wire cfg_win_lo_hit  = hit && (req_addr == CFG_WIN_LO_ADDR);
    wire cfg_win_hi_hit  = hit && (req_addr == CFG_WIN_HI_ADDR);
    wire cfg_ctrl_hit    = hit && (req_addr == CFG_CTRL_ADDR);
    wire cfg_status_hit  = hit && (req_addr == CFG_STATUS_ADDR);
    // Nibble-window decode: the 16-bit range compare would sit in the
    // APB_PSEL decode cone that also arms the 0x0504 counters and the FSM;
    // 0x0518..0x0568 = req_addr[15:8]==05 && req_addr[7:2] in 6..26 &&
    // word-aligned). The req_addr[7:2] window 6..26 is the exact
    // 0x0518..0x0568 range and excludes both config words.
    wire cfg_stat_hit    = hit &&
                           (req_addr[15:8] == 8'h05) &&
                           (req_addr[7:2] >= 6'd6) && (req_addr[7:2] <= 6'd26) &&
                           (req_addr[1:0] == 2'b00);

    // APB read data from the local SPI register file. The SPI master address
    // is driven only by the latched descriptor: the read value is
    // captured in ST_RESP from spi_addr_q and the access is issued in
    // ST_RESP2 from the same latched address, so no live PADDR/PSEL decode
    // remains in the SPI-master cone.
    wire [5:0] spi_reg_addr = spi_addr_q;
    wire [31:0] spi_prdata;
    wire        spi_pready;
    wire        spi_pslverr;

    apb_spi_master u_apb_spi_master
    (
        .pclk       (pclk),
        .presetn    (presetn),
        .psel       (spi_access),
        .penable    (spi_access),
        .pwrite     (spi_write_q),
        .paddr      ({6'b000000, spi_reg_addr}),
        .pwdata     (spi_wdata_q),
        .prdata     (spi_prdata),
        .pready     (spi_pready),
        .pslverr    (spi_pslverr),
        .miso_i     (spi_miso_i),
        .sclk_o     (spi_sclk_o),
        .mosi_o     (spi_mosi_o),
        .cs0_n_o    (spi_cs0_n_o),
        .cs1_n_o    (spi_cs1_n_o),
        .busy_o     (spi_busy_o),
        .owner_req_o(spi_owner_req_o),
        .owner_actual_i(spi_owner_actual_i)
    );

    always @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            state        <= ST_IDLE;
            req_addr     <= 16'h0000;
            req_paddr_hi_q <= 16'h0000;
            req_wdata    <= 32'h0000_0000;
            req_sel      <= 4'b1111;
            req_we       <= 1'b0;
            req_cs_n_q   <= 1'b0;
            acc_q        <= 1'b0;
            busy_deny_q  <= 1'b0;
            commit_cs_n_q <= 1'b0;
            post_reset_q <= 1'b1;
            pready_r     <= 1'b0;
            prdata_r     <= 32'h0000_0000;
            pslverr_r    <= 1'b0;
            sel_fb_q     <= 1'b0;
            spi_access_q <= 1'b0;
            ddr_line_en_q <= 1'b0;
            ddr_line_hit_count_q <= 16'd0;
            ddr_line_hit_sticky_q <= 1'b0;
            ddr_line_hit_d1 <= 1'b0;
            ddr_line_hit_d2 <= 1'b0;
            ddr_line_hit_d3 <= 1'b0;
            wb_rdata_q   <= 32'h0000_0000;
            wb_err_q     <= 1'b0;
            // Fail-closed defaults: disabled window, no busy, no stickies
            win_lo_sh       <= 32'h0400_0000;
            win_hi_sh       <= 32'h0400_FFFF;
            ctrl_sh         <= 4'h0;
            cfg_busy_q      <= 1'b0;
            cfg_err_sticky_q<= 1'b0;
            cfg_timeout_q   <= 16'd0;
            cfg_tgl_q       <= 1'b0;
            cfg_ack_d1      <= 1'b0;
            cfg_ack_d2      <= 1'b0;
            cfg_ack_seen    <= 1'b0;
            stat_req_tgl_q  <= 1'b0;
            stat_ack_d1     <= 1'b0;
            stat_ack_d2     <= 1'b0;
            stat_ack_seen   <= 1'b0;
            // stat_timer_q resets here and is driven only from this main
            // always block (ST_DEC clear + ST_STAT increment); the other
            // ST_DEC-only registers live in the blocks below, each with its
            // own reset.
            stat_timer_q    <= 16'd0;
        end else begin
            // The DDR-domain hit toggle is synchronized into pclk; each
            // observed edge increments the status counter/sticky bit.
            ddr_line_hit_d1 <= ddr_line_hit_tgl;
            ddr_line_hit_d2 <= ddr_line_hit_d1;
            if (ddr_line_hit_d2 != ddr_line_hit_d3) begin
                ddr_line_hit_d3 <= ddr_line_hit_d2;
                ddr_line_hit_count_q <= ddr_line_hit_count_q + 16'd1;
                ddr_line_hit_sticky_q <= 1'b1;
            end
            // Config consume-ack sync (monitor -> APB) and the bounded
            // busy window. On ack edge cfg_busy clears; a 16-bit timeout
            // fails closed (busy released, cfg_err_sticky set).
            cfg_ack_d1 <= cfg_ack_tgl_i;
            cfg_ack_d2 <= cfg_ack_d1;
            if (cfg_ack_d2 != cfg_ack_seen) begin
                cfg_ack_seen <= cfg_ack_d2;
                cfg_busy_q   <= 1'b0;
            end
            // timeout counts while busy regardless of the ack transit
            // cycle (limit 65535 cycles, far above any real round trip);
            // the ack edge clears busy separately above
            if (cfg_busy_q) begin
                if (cfg_timeout_q != 16'hFFFF)
                    cfg_timeout_q <= cfg_timeout_q + 16'd1;
                else begin
                    cfg_busy_q       <= 1'b0;
                    cfg_err_sticky_q <= 1'b1;
                end
            end
            // Stat ack sync (monitor -> APB), edge consumed every
            // cycle (a late ack after a timeout cannot desynchronize seen)
            stat_ack_d1 <= stat_ack_tgl_i;
            stat_ack_d2 <= stat_ack_d1;
            if (stat_ack_d2 != stat_ack_seen)
                stat_ack_seen <= stat_ack_d2;
            // The local-SPI access pulse is a one-cycle register. It is
            // loaded only in ST_RESP and cleared on every other edge.
            spi_access_q <= 1'b0;
            // A block reset while the APB master is still in access must not
            // turn the reset IDLE PREADY into a stale completion. Hold the
            // boundary response low until the master aborts or starts a new
            // setup phase.
            if (!psel || !penable) post_reset_q <= 1'b0;
            case (state)
                ST_IDLE: begin
                    // Capture every request descriptor
                    // unconditionally in ST_IDLE (CE = state == ST_IDLE), so
                    // PSEL is not in any descriptor CE cone. The decode and
                    // all hit/readback/write-enable cones use these registers
                    // in ST_DEC. `setup` drives only the next-state decision.
                    req_addr    <= paddr[15:0];
                    req_paddr_hi_q <= paddr[31:16];
                    req_wdata   <= pwdata;
                    req_we      <= pwrite;
                    req_sel     <= pwrite ?
                                   ((pstrb != 4'b0000) ? pstrb : 4'b1111) :
                                   4'b1111;
                    req_cs_n_q  <= spi_cs_n;
                    if (setup)
                        state <= ST_DEC;
                end
                ST_DEC: begin
                    // The decode stage samples the access
                    // qualifier ONCE into acc_q; every capture, commit and
                    // branch below keys on the registered acc_q, so no live
                    // PSEL/PENABLE remains in the multi-fanout cones. The
                    // decode nets (hit/line/spi/sel/cfg) are combinational
                    // over the IDLE-captured request registers and remain
                    // valid through CAP.
                    acc_q         <= psel && penable;
                    busy_deny_q   <= cfg_busy_q;
                    commit_cs_n_q <= spi_cs_n;
                    if (psel && penable) begin
                        state <= ST_CAP;
                    end else begin
                        // DEC abort: same one-cycle latency as before, no
                        // capture/commit/stat request/SPI pulse; a SETUP in
                        // the immediately following cycle is captured.
                        state <= ST_IDLE;
                    end
                end
                ST_CAP: begin
                    // Capture stage: every ST_DEC capture moved here,
                    // qualified by the registered acc_q.
                    if (acc_q) begin
                        if (cfg_stat_hit)
                            stat_timer_q <= 16'd0;
                        if (line_hit || cfg_win_lo_hit || cfg_win_hi_hit ||
                            cfg_ctrl_hit || cfg_status_hit || cfg_stat_hit ||
                            sel_hit || spi_hit) begin
                            state <= ST_RESP;
                        end else begin
                            state <= hit ? ST_XFER : ST_ERR;
                        end
                    end else begin
                        state <= ST_IDLE;   // defensive (DEC already aborts)
                    end
                end
                ST_XFER: begin
                    if (!psel) begin
                        state <= ST_IDLE;              // abort mid-access
                    end else if (m_wb_ack || m_wb_err) begin
                        // Capture the Wishbone response into the read
                        // pipeline flop. The APB boundary registers are loaded
                        // from this flop in ST_RESP, so the live APB_PSEL
                        // term is not in the prdata_r D cone. PREADY stays
                        // LOW through ST_RESP and completes in ST_RESP2.
                        wb_rdata_q <= m_wb_dat_r;
                        wb_err_q   <= m_wb_err;
                        state <= ST_RESP;
                    end
                end
                ST_RESP: begin
                    // All in-window paths stay in this wait cycle (PREADY is
                    // LOW here). The WB and local responses are loaded into
                    // the APB boundary registers on this edge, then presented
                    // with pready=1 in ST_RESP2. A !psel aborts before any
                    // stat request, SPI pulse, or local commit.
                    if (!psel) begin
                        state <= ST_IDLE;
                    end else if (spi_hit_q) begin
                        // PL SPI local access: issue the registered access pulse
                        // in ST_RESP2; no pulse on an aborted access.
                        spi_access_q <= 1'b1;
                        state <= ST_RESP2;
                    end else if (sel_hit_q) begin
                        state <= ST_RESP2;
                    end else if (line_hit_q) begin
                        state <= ST_RESP2;
                    end else if (cfg_stat_hit_q) begin
                        // stat mailbox read: idx latched in ST_DEC; request
                        // issued at this edge only after the psel abort check.
                        stat_req_tgl_q <= ~stat_req_tgl_q;
                        state <= ST_STAT;
                    end else if (cfg_win_hit_q || cfg_ctrl_hit_q ||
                                 cfg_status_hit_q) begin
                        // Config write side-effects moved to ST_RESP2 and
                        // gated by the registered commit/busy qualifiers.
                        state <= ST_RESP2;
                    end else begin
                        // WB response pipeline stage. prdata_r/pslverr_r
                        // are loaded from the captured WB response on this
                        // edge; PREADY stays LOW here and goes HIGH in
                        // ST_RESP2 with valid registered data.
                        state <= ST_RESP2;
                    end
                end
                ST_RESP2: begin
                    // Completion cycle. Local write side effects commit only
                    // via the ST_DEC-sampled qualifiers: commit_q for the
                    // line/select/SPI paths, and commit_q && !busy_deny_q for
                    // the config/status shadows and COMMIT. The 0x0500
                    // select additionally requires spi_cs_n high at both the
                    // request boundary (req_cs_n_q) and the decode edge
                    // (commit_cs_n_q). The SPI access pulse is already high
                    // this cycle. Return to IDLE for the next SETUP.
                    if (acc_q) begin
                        if (line_hit_q) begin
                            if (req_we) begin
                                ddr_line_en_q <= req_wdata[0];
                                if (req_wdata[1]) begin
                                    ddr_line_hit_count_q <= 16'd0;
                                    ddr_line_hit_sticky_q <= 1'b0;
                                end
                            end
                        end else if (sel_hit_q) begin
                            if (req_we && req_cs_n_q && commit_cs_n_q)
                                sel_fb_q <= req_wdata[0];
                        end else if (cfg_win_hit_q || cfg_ctrl_hit_q ||
                                     cfg_status_hit_q) begin
                            if (req_we && !busy_deny_q) begin
                                if (cfg_win_hit_q && !cfg_ctrl_hit_q) begin
                                    if (cfg_win_lo_hit_q)
                                        win_lo_sh <= req_wdata;
                                    else
                                        win_hi_sh <= req_wdata;
                                end else if (cfg_ctrl_hit_q) begin
                                    ctrl_sh <= req_wdata[3:0];
                                    if (req_wdata[1]) begin
                                        // COMMIT ships the 3-word shadow set
                                        // atomically (already stable)
                                        cfg_tgl_q     <= ~cfg_tgl_q;
                                        cfg_busy_q    <= 1'b1;
                                        cfg_timeout_q <= 16'd0;
                                    end
                                end else begin
                                    // STATUS write: bit0 clears the sticky
                                    if (req_wdata[0])
                                        cfg_err_sticky_q <= 1'b0;
                                end
                            end
                        end
                    end
                    state <= ST_IDLE;
                end
                ST_STAT: begin
                    // Stat mailbox round trip: request issued in ST_RESP;
                    // wait for the monitor's ack edge, complete in ST_RESP2.
                    // A bounded 16-bit timeout completes OKAY fail-soft.
                    // A !psel aborts the wait (the request may already have
                    // been issued; its data is discarded).
                    if (!psel) begin
                        state <= ST_IDLE;
                    end else begin
                        stat_timer_q <= stat_timer_q + 16'd1;
                        if (stat_ack_d2 != stat_ack_seen)
                            state <= ST_RESP2;
                        else if (&stat_timer_q)
                            state <= ST_RESP2;
                    end
                end
                ST_ERR: begin
                    // Complete the error only on the APB access phase
                    // (psel && penable); pready and pslverr are the registered
                    // boundary outputs, and
                    // release to IDLE at the end of that same phase.  This
                    // guarantees the next transfer's SETUP cycle is observed
                    // even when PSEL is held high back-to-back, so a following
                    // hit access still issues its Wishbone transfer.  A psel
                    // deassert (aborted access) also returns to IDLE.
                    if (!psel) begin
                        state <= ST_IDLE;
                    end else if (psel && penable) begin
                        state <= ST_IDLE;
                    end
                end
                default: begin
                    state <= ST_IDLE;
                end
            endcase
            // Load the next cycle's response-boundary values so all three
            // APB outputs are flops, not a combinational input-to-output
            // route.  The loads are cycle-equivalent to the previous
            // combinational muxes for every normal cycle with PENABLE=1 and
            // for XFER aborts. The intentional exceptions are (state==ST_ERR
            // && !PENABLE), where PREADY is not sampled by a compliant master,
            // and the post-reset hold that prevents a stale completion while
            // the master remains in access.
            // Every in-window access (WB, select, local SPI) starts with the
            // ST_RESP wait cycle; PREADY is high in ST_RESP2 for the WB, select
            // and SPI paths. This makes every in-window access take one wait
            // state and removes the old live sel_hit arm. PREADY stays low
            // through ST_RESP even when the Wishbone response has already
            // arrived, so prdata_r/pslverr_r can be loaded from the captured
            // wb_rdata_q/wb_err_q flops one cycle before the APB master samples
            // them.
            pready_r <= (post_reset_q && psel && penable)      ? 1'b0 :
                        // Every SETUP enters one low-PREADY
                        // decode cycle; the decode state loads the second cycle low
                        // for in-window (local/WB) accesses, while the
                        // out-of-window !hit case defaults high for the
                        // error completion.
                        (state == ST_IDLE && setup)            ? 1'b0 :
                        // Hold PREADY low through the DEC sample cycle
                        // and the CAP capture cycle (every access); the
                        // out-of-window path stays low in CAP and completes
                        // high in ERR via the default arm.
                        (state == ST_DEC)                      ? 1'b0 :
                        (state == ST_CAP && hit)               ? 1'b0 :
                        (state == ST_XFER && psel)             ? 1'b0 :
                        (state == ST_RESP && cfg_stat_hit_q)   ? 1'b0 :
                        // hold pready low while ST_STAT waits for the ack,
                        // then raise it on the ack edge so pready/stat_data
                        // are both valid together in ST_RESP2 (the master
                        // samples at the end of that cycle)
                        // Hold low while ST_STAT waits for the ack; on the
                        // 16-bit timeout the arm releases so the OKAY
                        // completion (and the captured stat data) is
                        // presented in ST_RESP2 at timeout+1.
                        (state == ST_STAT &&
                         (stat_ack_d2 == stat_ack_seen) &&
                         !(&stat_timer_q))                     ? 1'b0 :
                                                                 1'b1;
            // The WB read data comes from the capture flop, not from the
            // live PSEL/ACK cone. Local select/SPI responses keep their
            // capture arms unchanged.
            prdata_r <= (state == ST_STAT)
                        ? stat_data_i :
                        (state == ST_RESP && !spi_hit_q && !sel_hit_q &&
                         !line_hit_q && !cfg_win_hit_q && !cfg_ctrl_hit_q &&
                         !cfg_status_hit_q && !cfg_stat_hit_q)
                        ? wb_rdata_q :
                        (state == ST_RESP && spi_hit_q && !spi_write_q)
                        ? spi_prdata :
                        (state == ST_RESP && sel_hit_q)
                        ? sel_rdata_q :
                        (state == ST_RESP && line_hit_q)
                        ? line_rdata_q :
                        (state == ST_RESP &&
                         (cfg_win_hit_q || cfg_ctrl_hit_q || cfg_status_hit_q))
                        ? cfg_rdata_q : 32'h0000_0000;
            // Hold pslverr=1 only while the FSM stays in ST_ERR (next-state
            // keep-arm); load 0 on any ST_ERR exit so no stale error is
            // presented in the following IDLE cycle. The WB error is loaded
            // from the capture flop together with the read data.
            // no stat-timeout pslverr arm: a timed-out stat read completes
            // OKAY fail-soft (uniform, documented); a poisoning arm that
            // would flag the NEXT read is not armed
            pslverr_r <= (state == ST_RESP &&
                          (cfg_win_hit_q || cfg_ctrl_hit_q ||
                           cfg_status_hit_q) && req_we && busy_deny_q) ? 1'b1 :
                         (state == ST_RESP && !spi_hit_q && !sel_hit_q &&
                          !line_hit_q && !cfg_win_hit_q && !cfg_ctrl_hit_q &&
                          !cfg_status_hit_q && !cfg_stat_hit_q) ? wb_err_q :
                         (state == ST_ERR  && psel && !penable)          ? 1'b1 :
                         // The out-of-window error completes on the next cycle
                         // (PREADY high from the default arm) and is loaded
                         // from the request-register !hit decode in ST_DEC.
                         // The out-of-window error is loaded at the
                         // CAP edge and completes in ERR (registered form).
                         (state == ST_CAP && !hit && acc_q)              ? 1'b1 : 1'b0;
        end
    end

    assign m_wb_adr   = {16'h0000, req_addr};
    assign m_wb_dat_w = req_wdata;
    assign m_wb_sel   = req_sel;
    assign m_wb_we    = req_we;
    assign m_wb_cyc   = (state == ST_XFER);
    assign m_wb_stb   = (state == ST_XFER);

    assign pready  = pready_r;
    assign prdata  = prdata_r;
    assign pslverr = pslverr_r;
    assign spi_sel_fb = sel_fb_q;

    // Instrumentation CSR outputs
    assign cfg_win_lo_o = win_lo_sh;
    assign cfg_win_hi_o = win_hi_sh;
    assign cfg_ctrl_o   = ctrl_sh;
    assign cfg_tgl_o    = cfg_tgl_q;
    assign stat_idx_o   = stat_idx_q;
    assign stat_req_tgl_o = stat_req_tgl_q;

    // ------------------------------------------------------------------
    // Replicated ST_DEC capture qualifiers.
    //
    // The (state == ST_DEC) && psel qualifier net fans out to many capture
    // CEs; the captures are moved out of the ST_DEC case arm into separate
    // always blocks, with the qualifier replicated as three syn_keep copies
    // by destination group so synthesis places each copy near its own
    // cluster. Cycle behavior is unchanged: same clock, same reset, the same
    // (state == ST_DEC) && psel condition per destination, and the same
    // source expressions.
    // ------------------------------------------------------------------
    wire st_cap_en = (state == ST_CAP);
    (* syn_preserve = 1, syn_keep = 1 *)
    wire st_cap_cap_cfg  = st_cap_en && acc_q;
    (* syn_preserve = 1, syn_keep = 1 *)
    wire st_cap_cap_stat = st_cap_en && acc_q;
    (* syn_preserve = 1, syn_keep = 1 *)
    wire st_cap_cap_hit  = st_cap_en && acc_q;

    // Group A: the local readback captures and cfg_rdata_q (the largest
    // CE cluster).
    always @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            cfg_rdata_q <= 32'd0;
        end else if (st_cap_cap_cfg) begin
            if (cfg_win_lo_hit)
                cfg_rdata_q <= win_lo_sh;
            else if (cfg_win_hi_hit)
                cfg_rdata_q <= win_hi_sh;
            else if (cfg_ctrl_hit)
                cfg_rdata_q <= {28'b0, ctrl_sh};
            else if (cfg_status_hit)
                // STATUS = APB-side cfg state only; the applied window
                // state is exposed through the stat mailbox (idx 18
                // win_en_r / 19 win_valid_r / 20 win_reject_sticky).
                cfg_rdata_q <= {27'b0, cfg_err_sticky_q, 3'b0, cfg_busy_q};
        end
    end

    // Group B: the stat mailbox idx capture (stat_timer_q stays in the
    // main block: it is also incremented in ST_STAT).
    always @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            stat_idx_q       <= 5'd0;
        end else if (st_cap_cap_stat) begin
            if (cfg_stat_hit)
                stat_idx_q   <= req_addr[7:2] - 5'h6;
        end
    end

    // Group C: the remaining ST_DEC hit/readback captures.
    always @(posedge pclk or negedge presetn) begin
        if (!presetn) begin
            spi_hit_q       <= 1'b0;
            spi_addr_q      <= 6'd0;
            spi_write_q     <= 1'b0;
            spi_wdata_q     <= 32'd0;
            sel_hit_q       <= 1'b0;
            sel_rdata_q     <= 32'd0;
            line_hit_q      <= 1'b0;
            line_rdata_q    <= 32'd0;
            cfg_win_hit_q   <= 1'b0;
            cfg_ctrl_hit_q  <= 1'b0;
            cfg_status_hit_q<= 1'b0;
            cfg_stat_hit_q  <= 1'b0;
            cfg_win_lo_hit_q<= 1'b0;
        end else if (st_cap_cap_hit) begin
            spi_hit_q   <= spi_hit;
            spi_addr_q  <= req_addr[5:0];
            spi_write_q <= req_we;
            spi_wdata_q <= req_wdata;
            sel_hit_q   <= sel_hit;
            sel_rdata_q <= {31'b0, sel_fb_q};
            line_hit_q  <= line_hit;
            line_rdata_q <= {ddr_line_hit_count_q, 14'b0,
                             ddr_line_hit_sticky_q, ddr_line_en_q};
            cfg_win_hit_q  <= cfg_win_lo_hit || cfg_win_hi_hit;
            cfg_ctrl_hit_q <= cfg_ctrl_hit;
            cfg_status_hit_q <= cfg_status_hit;
            cfg_stat_hit_q <= cfg_stat_hit;
            cfg_win_lo_hit_q <= cfg_win_lo_hit;
        end
    end

endmodule
