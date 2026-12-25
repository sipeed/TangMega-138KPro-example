// APB4 slave -> Wishbone master bridge for the AE350 SD-control path.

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

    input  wire        spi_cs_n,   // atcspi200 CSN: 1 = deasserted/idle
    output wire        spi_sel_fb, // 0 = WS2812/CS0, 1 = Flash B/CS1

    input  wire        ddr_line_hit_tgl,
    output wire        ddr_line_en,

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
    localparam [15:0] SPI_SEL_ADDR = 16'h0500;
    localparam [15:0] DDR_LINE_ADDR = 16'h0504;
    localparam [15:0] SPI_LOCAL_ADDR = 16'h2000;
    localparam [15:0] SPI_LOCAL_MASK = 16'hFFC0;

    localparam [15:0] CFG_WIN_LO_ADDR  = 16'h0508;
    localparam [15:0] CFG_WIN_HI_ADDR  = 16'h050C;
    localparam [15:0] CFG_CTRL_ADDR    = 16'h0510;
    localparam [15:0] CFG_STATUS_ADDR  = 16'h0514;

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

    reg [31:0] wb_rdata_q;
    reg        wb_err_q;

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
    wire cfg_stat_hit    = hit &&
                           (req_addr[15:8] == 8'h05) &&
                           (req_addr[7:2] >= 6'd6) && (req_addr[7:2] <= 6'd26) &&
                           (req_addr[1:0] == 2'b00);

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
            stat_timer_q    <= 16'd0;
        end else begin
            ddr_line_hit_d1 <= ddr_line_hit_tgl;
            ddr_line_hit_d2 <= ddr_line_hit_d1;
            if (ddr_line_hit_d2 != ddr_line_hit_d3) begin
                ddr_line_hit_d3 <= ddr_line_hit_d2;
                ddr_line_hit_count_q <= ddr_line_hit_count_q + 16'd1;
                ddr_line_hit_sticky_q <= 1'b1;
            end
            cfg_ack_d1 <= cfg_ack_tgl_i;
            cfg_ack_d2 <= cfg_ack_d1;
            if (cfg_ack_d2 != cfg_ack_seen) begin
                cfg_ack_seen <= cfg_ack_d2;
                cfg_busy_q   <= 1'b0;
            end
            if (cfg_busy_q) begin
                if (cfg_timeout_q != 16'hFFFF)
                    cfg_timeout_q <= cfg_timeout_q + 16'd1;
                else begin
                    cfg_busy_q       <= 1'b0;
                    cfg_err_sticky_q <= 1'b1;
                end
            end
            stat_ack_d1 <= stat_ack_tgl_i;
            stat_ack_d2 <= stat_ack_d1;
            if (stat_ack_d2 != stat_ack_seen)
                stat_ack_seen <= stat_ack_d2;
            spi_access_q <= 1'b0;
            if (!psel || !penable) post_reset_q <= 1'b0;
            case (state)
                ST_IDLE: begin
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
                    acc_q         <= psel && penable;
                    busy_deny_q   <= cfg_busy_q;
                    commit_cs_n_q <= spi_cs_n;
                    if (psel && penable) begin
                        state <= ST_CAP;
                    end else begin
                        state <= ST_IDLE;
                    end
                end
                ST_CAP: begin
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
                        wb_rdata_q <= m_wb_dat_r;
                        wb_err_q   <= m_wb_err;
                        state <= ST_RESP;
                    end
                end
                ST_RESP: begin
                    if (!psel) begin
                        state <= ST_IDLE;
                    end else if (spi_hit_q) begin
                        spi_access_q <= 1'b1;
                        state <= ST_RESP2;
                    end else if (sel_hit_q) begin
                        state <= ST_RESP2;
                    end else if (line_hit_q) begin
                        state <= ST_RESP2;
                    end else if (cfg_stat_hit_q) begin
                        stat_req_tgl_q <= ~stat_req_tgl_q;
                        state <= ST_STAT;
                    end else if (cfg_win_hit_q || cfg_ctrl_hit_q ||
                                 cfg_status_hit_q) begin
                        state <= ST_RESP2;
                    end else begin
                        state <= ST_RESP2;
                    end
                end
                ST_RESP2: begin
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
            pready_r <= (post_reset_q && psel && penable)      ? 1'b0 :
                        (state == ST_IDLE && setup)            ? 1'b0 :
                        (state == ST_DEC)                      ? 1'b0 :
                        (state == ST_CAP && hit)               ? 1'b0 :
                        (state == ST_XFER && psel)             ? 1'b0 :
                        (state == ST_RESP && cfg_stat_hit_q)   ? 1'b0 :
                        (state == ST_STAT &&
                         (stat_ack_d2 == stat_ack_seen) &&
                         !(&stat_timer_q))                     ? 1'b0 :
                                                                 1'b1;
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
            pslverr_r <= (state == ST_RESP &&
                          (cfg_win_hit_q || cfg_ctrl_hit_q ||
                           cfg_status_hit_q) && req_we && busy_deny_q) ? 1'b1 :
                         (state == ST_RESP && !spi_hit_q && !sel_hit_q &&
                          !line_hit_q && !cfg_win_hit_q && !cfg_ctrl_hit_q &&
                          !cfg_status_hit_q && !cfg_stat_hit_q) ? wb_err_q :
                         (state == ST_ERR  && psel && !penable)          ? 1'b1 :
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

    wire st_cap_en = (state == ST_CAP);
    (* syn_preserve = 1, syn_keep = 1 *)
    wire st_cap_cap_cfg  = st_cap_en && acc_q;
    (* syn_preserve = 1, syn_keep = 1 *)
    wire st_cap_cap_stat = st_cap_en && acc_q;
    (* syn_preserve = 1, syn_keep = 1 *)
    wire st_cap_cap_hit  = st_cap_en && acc_q;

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
                cfg_rdata_q <= {27'b0, cfg_err_sticky_q, 3'b0, cfg_busy_q};
        end
    end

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
