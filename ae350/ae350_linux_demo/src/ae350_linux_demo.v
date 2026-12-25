// RiscV_AE350_SOC customized demo

module ae350_linux_demo
(
    input CLK,
    input USR_RST,
    inout  [5:0] LED,     // GPIO[5:0];  board LEDs active-low.
    inout  [3:0] KEY,     // GPIO[9:6];  KEY[3] is the former RSTN pad G16.
    inout  [2:0] I2C_SEL, // GPIO[12:10].
    inout  [7:0] pmod_0,  // PMOD0: RXV SDHCI SD bus (3.3 V).
    inout  [7:0] PMOD1,   // GPIO[20:13].
    inout  [7:0] PMOD2,   // GPIO[28:21].
    inout  I2S_PA_EN,     // GPIO[29];  board I2S amplifier enable (default disabled).
    inout  EEPROM_WP,     // GPIO[30];  write-protect.
    // Status LEDs (board-local, active-low).
    output ready_led,
    output done_led,
    // PL-side TX-only debug UART, independent of CPU UART2.
    output PL_UART_TXD,
    // UART2 (console)
    output UART2_TXD,
    input  UART2_RXD,
    // UART1 (demo): hardware UART1 at 0xF0200000, PLIC source 8.
    output UART1_TXD,   // U22
    input  UART1_RXD,   // V22
    input  NSRST,       // U17
    // I2C (ATCIIC100) on the board CMOS/camera connector bus pair.
    inout  I2C_SCL,     // K25 (board cmos_scl)
    inout  I2C_SDA,     // K26 (board cmos_sda)
    output CH1_PWM,     // F25 (board LCD_BL backlight)
    output CH2_PWM,     // T17 (board FAN.PWM, driven by the PL ADT7475)
    inout  SPI_MOSI,    // H16 (board WS2812 data in)
    // SPI Flash Memory
    inout FLASH_SPI_CSN,
    inout FLASH_SPI_MISO,
    inout FLASH_SPI_MOSI,
    inout FLASH_SPI_CLK,
    inout FLASH_SPI_HOLDN,
    inout FLASH_SPI_WPN,
    output SD_CLK,      // D23
    inout  SD_CMD,      // D24
    inout  SD_DAT0,     // H23
    inout  SD_DAT1,     // J23
    inout  SD_DAT2,     // A25
    inout  SD_DAT3,     // B25
    inout  SD_CD_N,     // J15 (nDET); board pull-up; SoC GPIO[31] + observer tap
    inout  ETH_MDIO,
    output ETH_MDC,
    output ETH_PHY_CLK,
    output ETH_PHY_RST_N,
    output ETH_RGMII_TXC,
    output ETH_RGMII_TX_CTL,
    output [3:0] ETH_RGMII_TXD,
    input  ETH_RGMII_RXC,
    input  ETH_RGMII_RX_CTL,
    input  [3:0] ETH_RGMII_RXD,
    output FLASH_B_SPI_CSN,   // L25
    input  FLASH_B_SPI_MISO,  // T22
    output FLASH_B_SPI_MOSI,  // R21
    output FLASH_B_SPI_CLK,   // P20
    output FLASH_B_SPI_HOLDN, // R20
    output FLASH_B_SPI_WPN,   // R22
    inout  usb_dxp_io,       // M21,M22 (differential TX pair; one port)
    inout  usb_term_dp_io,   // T19
    inout  usb_term_dn_io,   // U19
    input  usb_rxdp_i,       // U21,V21 (diff RX pair)
    input  usb_rxdn_i,       // T20,U20 (diff RX pair)
    output usb_pullup_en_o,  // M19, PHY pull-up switch enable
    output [2:0] DDR3_BANK,
    output DDR3_CS_N,
    output DDR3_RAS_N,
    output DDR3_CAS_N,
    output DDR3_WE_N,
    output DDR3_CK,
    output DDR3_CK_N,
    output DDR3_CKE,
    output DDR3_RESET_N,
    output DDR3_ODT,
    output [15:0] DDR3_ADDR,
    output [3:0] DDR3_DM,
    inout [31:0] DDR3_DQ,
    inout [3:0] DDR3_DQS,
    inout [3:0] DDR3_DQS_N,
    // JTAG
    input TCK_IN,
    input TMS_IN,
    input TRST_IN,
    input TDI_IN,
    output TDO_OUT
);


wire RSTN;
assign RSTN = ~USR_RST & NSRST;

wire rxv_sd_cd_n;

IOBUF pmod0_cd_iobuf (
    .I   (1'b0),
    .OEN (1'b1),
    .IO  (pmod_0[2]),
    .O   (rxv_sd_cd_n)
);

IOBUF pmod0_spare_iobuf (
    .I   (1'b0),
    .OEN (1'b1),
    .IO  (pmod_0[0]),
    .O   ()
);

wire CORE_CLK;
wire DDR_CLK;
wire AHB_CLK;
wire APB_CLK;
wire PERIPH_CLK;

wire DDR3_MEMORY_CLK;
wire DDR3_CLK_IN;
wire DDR3_LOCK;
wire DDR3_STOP;

wire sd_cd_n_pad_i;


// Gowin_PLL_AE350 instantiation
wire Gowin_PLL_AE350_LOCK;
Gowin_PLL_AE350 u_Gowin_PLL_AE350
(
    .init_clk(CLK   ),
    .clkout0 (DDR_CLK),          // 50MHz
    .clkout1 (CORE_CLK),         // 800MHz
    .clkout2 (AHB_CLK),          // 100MHz
    .clkout3 (APB_CLK),          // 100MHz
    .clkout4 (PERIPH_CLK),       // 10MHz (PERIPH: SMU RTC + PL target)
    .clkin   (CLK    ),
    .enclk0  (1'b1   ),
    .enclk1  (1'b1   ),
    .enclk2  (1'b1   ),
    .enclk3  (1'b1   ),
    .enclk4  (1'b1   ),
    .lock    (Gowin_PLL_AE350_LOCK),
    .reset   (!RSTN  )
);


// Gowin_PLL_DDR3 instantiation
Gowin_PLL_DDR3 u_Gowin_PLL_DDR3
(
    .init_clk(CLK),
    .lock    (DDR3_LOCK),
    .clkout0 (DDR3_CLK_IN),          // 50MHz
    .clkout2 (DDR3_MEMORY_CLK),      // 400MHz
    .clkin   (CLK),
    .reset   (!RSTN),                // Enforce
    .enclk0  (1'b1),
    .enclk2  (DDR3_STOP)
);


    wire ae350_rstn;                    // AE350 power on and hardware reset in
    wire ddr3_rstn;                     // DDR3 memory reset in
    wire ddr3_init_completed;           // DDR3 memory initialized completed

    wire flash_csn_mon;
    reg flash_csn_sync1;
    reg flash_csn_sync2;
    reg flash_activity_seen;

    reg [25:0] heartbeat_count;
    reg        heartbeat;
    reg        jtag_activity_toggle;
    reg        jtag_activity_sync1;
    reg        jtag_activity_sync2;
    reg        jtag_activity_sync_d;
    reg        jtag_activity_seen;
    reg [26:0] jtag_activity_age;

    always @(posedge TCK_IN or negedge RSTN) begin
        if (!RSTN)
            jtag_activity_toggle <= 1'b0;
        else
            jtag_activity_toggle <= ~jtag_activity_toggle;
    end

    always @(posedge CLK or negedge RSTN) begin
        if (!RSTN) begin
            heartbeat_count       <= 26'd0;
            heartbeat             <= 1'b0;
            jtag_activity_sync1   <= 1'b0;
            jtag_activity_sync2   <= 1'b0;
            jtag_activity_sync_d  <= 1'b0;
            jtag_activity_seen    <= 1'b0;
            jtag_activity_age     <= 27'd0;
        end else begin
            if (heartbeat_count == 26'd24_999_999) begin
                heartbeat_count <= 26'd0;
                heartbeat       <= ~heartbeat;
            end else begin
                heartbeat_count <= heartbeat_count + 1'b1;
            end

            jtag_activity_sync1  <= jtag_activity_toggle;
            jtag_activity_sync2  <= jtag_activity_sync1;
            jtag_activity_sync_d <= jtag_activity_sync2;
            if (jtag_activity_sync2 != jtag_activity_sync_d) begin
                jtag_activity_seen <= 1'b1;
                jtag_activity_age  <= 27'd0;
            end else if (jtag_activity_age != 27'd100_000_000) begin
                jtag_activity_age <= jtag_activity_age + 1'b1;
            end else begin
                jtag_activity_seen <= 1'b0;
            end
        end
    end

    // Latch Flash selection only after the AE350 reset path is released.
    always @(posedge CLK or negedge RSTN) begin
        if (!RSTN) begin
            flash_csn_sync1     <= 1'b1;
            flash_csn_sync2     <= 1'b1;
            flash_activity_seen <= 1'b0;
        end else begin
            if (!ae350_rstn) begin
                flash_csn_sync1     <= 1'b1;
                flash_csn_sync2     <= 1'b1;
                flash_activity_seen <= 1'b0;
            end else begin
                flash_csn_sync1 <= flash_csn_mon;
                flash_csn_sync2 <= flash_csn_sync1;
                if (!flash_csn_sync2)
                    flash_activity_seen <= 1'b1;
            end

        end
    end

    assign ready_led = ~flash_activity_seen;
    assign done_led  = ae350_rstn ? (ddr3_init_completed ? breath_n : 1'b0) : 1'b1;

    reg [9:0]  breath_duty;
    reg        breath_dir;
    reg [9:0]  pwm_cnt;
    reg [16:0] breath_step_cnt;
    wire       breath_n;

    always @(posedge CLK or negedge RSTN) begin
        if (!RSTN) begin
            pwm_cnt         <= 10'd0;
            breath_duty     <= 10'd0;
            breath_dir      <= 1'b1;
            breath_step_cnt <= 17'd0;
        end else begin
            pwm_cnt <= (pwm_cnt == 10'd1023) ? 10'd0 : pwm_cnt + 1'b1;
            if (breath_step_cnt == 17'd99_999) begin
                breath_step_cnt <= 17'd0;
                if (breath_dir) begin
                    if (breath_duty == 10'd1023)
                        breath_dir <= 1'b0;
                    else
                        breath_duty <= breath_duty + 1'b1;
                end else begin
                    if (breath_duty == 10'd0)
                        breath_dir <= 1'b1;
                    else
                        breath_duty <= breath_duty - 1'b1;
                end
            end else begin
                breath_step_cnt <= breath_step_cnt + 1'b1;
            end
        end
    end

    assign breath_n = (pwm_cnt < breath_duty) ? 1'b0 : 1'b1;

    wire pl_diag_txd;
    wire pl_monitor_txd;
    wire pl_monitor_owner;

    // Bridge readiness/quarantine telemetry taps into pl_debug_uart.
    wire dbg_ddr_recover_event;
    wire dbg_ddr_ready_h2;
    wire dbg_ddr_blocked_h2;
    wire dbg_fe_quarantine;
    wire dbg_hreset_d2;

    pl_debug_uart u_pl_debug_uart
    (
        .clk         (CLK),
        .rst_n       (RSTN),
        .ae350_rstn  (ae350_rstn),
        .ae350_pll_lock (Gowin_PLL_AE350_LOCK),
        .ddr_pll_lock   (DDR3_LOCK),
        .ddr_calib   (ddr3_init_completed),
        .dbg_ddr_recover_event(dbg_ddr_recover_event),
        .dbg_ddr_ready_h2(dbg_ddr_ready_h2),
        .dbg_ddr_blocked_h2(dbg_ddr_blocked_h2),
        .dbg_fe_quarantine(dbg_fe_quarantine),
        .dbg_hreset_d2(dbg_hreset_d2),
        .trace_hold  (pl_monitor_owner),
        .txd         (pl_diag_txd)
    );

    assign DDR3_ADDR[15] = 1'b0;


key_debounce u_key_debounce_ddr3
(
    .out(ddr3_rstn),
    .in(RSTN),
    .clk(DDR3_CLK_IN),  // release in the controller clock domain
    .rstn(RSTN)
);


key_debounce u_key_debounce_ae350
(
    .out(ae350_rstn),
    .in(ddr3_init_completed),
    .clk(CLK),      // 50MHz
    .rstn(RSTN)
);


wire [63:0] DDR_HRDATA;
wire DDR_HREADY;
wire DDR_HRESP;
wire [31:0] DDR_HADDR;
wire [2:0] DDR_HBURST;
wire [3:0] DDR_HPROT;
wire [2:0] DDR_HSIZE;
wire [1:0] DDR_HTRANS;
wire [63:0] DDR_HWDATA;
wire DDR_HWRITE;
wire DDR_HCLK;
wire DDR_HRSTN;
wire ddr_line_en;
wire ddr_line_hit_tgl;



gw_ahb_ddr3_top u_gw_ahb_ddr3_top
(
    // DDR3 I/F
    .DDR3_MEMORY_CLK(DDR3_MEMORY_CLK),  // Memory clock 400MHz
    .DDR3_CLK_IN(DDR3_CLK_IN),          // Clock input 50MHz
    .DDR3_RSTN(ddr3_rstn),              // Reset input
    .DDR3_LOCK(DDR3_LOCK),              // PLL lock
    .DDR3_STOP(DDR3_STOP),              // PLL stop
    .DDR3_INIT(ddr3_init_completed),    // Initialized
    .DDR3_BANK(DDR3_BANK),
    .DDR3_CS_N(DDR3_CS_N),
    .DDR3_RAS_N(DDR3_RAS_N),
    .DDR3_CAS_N(DDR3_CAS_N),
    .DDR3_WE_N(DDR3_WE_N),
    .DDR3_CK(DDR3_CK),
    .DDR3_CK_N(DDR3_CK_N),
    .DDR3_CKE(DDR3_CKE),
    .DDR3_RESET_N(DDR3_RESET_N),
    .DDR3_ODT(DDR3_ODT),
    .DDR3_ADDR(DDR3_ADDR[14:0]),
    .DDR3_DM(DDR3_DM),
    .DDR3_DQ(DDR3_DQ),
    .DDR3_DQS(DDR3_DQS),
    .DDR3_DQS_N(DDR3_DQS_N),
    // AHB bus I/F
    .HCLK(DDR_HCLK),
    .HRESETN(DDR_HRSTN),
    .HADDR(DDR_HADDR),
    .HSIZE(DDR_HSIZE),
    .HWRITE(DDR_HWRITE),
    .HTRANS(DDR_HTRANS),
    .HBURST(DDR_HBURST),
    .HWDATA(DDR_HWDATA),
    .HREADY_O(DDR_HREADY),
    .HRESP(DDR_HRESP),
    .HRDATA(DDR_HRDATA),
    // Bridge readiness/quarantine telemetry taps.
    .ddr_recover_event(dbg_ddr_recover_event),
    .dbg_ddr_ready_h2  (dbg_ddr_ready_h2),
    .dbg_ddr_blocked_h2(dbg_ddr_blocked_h2),
    .dbg_fe_quarantine (dbg_fe_quarantine),
    .dbg_hreset_d2     (dbg_hreset_d2),
    .rd_line_en        (ddr_line_en),
    .rd_line_hit_tgl   (ddr_line_hit_tgl),
    // Instrumentation taps (observation-only)
    .dbg_fe_state_oh     (dbg_fe_state_oh),
    .dbg_ddr_state_oh    (dbg_ddr_state_oh),
    .dbg_rd_line_valid_h (dbg_rd_line_valid_h),
    .dbg_rd_line_tag_h   (dbg_rd_line_tag_h),
    .dbg_native_cmd_en   (dbg_native_cmd_en),
    .dbg_native_cmd_ready(dbg_native_cmd_ready),
    .dbg_native_write_en (dbg_native_write_en),
    .dbg_native_write_ready (dbg_native_write_ready),
    .dbg_native_read_valid  (dbg_native_read_valid),
    .dbg_ev_word         (dbg_ev_word),
    .dbg_ev_tgl          (dbg_ev_tgl),
    .dbg_ev_drop_tgl     (dbg_ev_drop_tgl),
    .dbg_ev_ack_tgl      (dbg_ev_ack_tgl)
);


// Instrumentation wires (observation-only config/stat/event plumbing).
wire [31:0] cfg_win_lo;
wire [31:0] cfg_win_hi;
wire [3:0]  cfg_ctrl;
wire        cfg_tgl;
wire        cfg_ack_tgl;
wire [4:0]  stat_idx;
wire        stat_req_tgl;
wire [31:0] stat_data;
wire        stat_ack_tgl;
wire [6:0]  dbg_fe_state_oh;
wire [7:0]  dbg_ddr_state_oh;
wire        dbg_rd_line_valid_h;
wire [25:0] dbg_rd_line_tag_h;
wire        dbg_native_cmd_en;
wire        dbg_native_cmd_ready;
wire        dbg_native_write_en;
wire        dbg_native_write_ready;
wire        dbg_native_read_valid;
wire [63:0] dbg_ev_word;
wire        dbg_ev_tgl;
wire        dbg_ev_drop_tgl;
wire        dbg_ev_ack_tgl;

ahb_trace_monitor #(
    .TRACE_DEPTH(1024),
    .BAUD_DIV(434),
    .TRACE_ID(32'h41485431),
    .WIN_LO(32'h04000000),
    .WIN_HI(32'h0400FFFF),
    .STOP_ADDR_EN(0),
    .IDLE_LIMIT_CYCLES(2000000)
) u_ahb_trace_monitor
(
    .clk        (DDR_HCLK),
    .rst_n      (DDR_HRSTN),
    .haddr      (DDR_HADDR),
    .hsize      (DDR_HSIZE),
    .htrans     (DDR_HTRANS),
    .hburst     (DDR_HBURST),
    .hwrite     (DDR_HWRITE),
    .hready     (DDR_HREADY),
    .hresp      (DDR_HRESP),
    .hwdata     (DDR_HWDATA),
    .hrdata     (DDR_HRDATA),
    .txd        (pl_monitor_txd),
    .tx_owner   (pl_monitor_owner),
    // Config/stat mailboxes (APB bridge local CSRs 0x0508..0x055C)
    .cfg_lo_i          (cfg_win_lo),
    .cfg_hi_i          (cfg_win_hi),
    .cfg_ctrl_i        (cfg_ctrl),
    .cfg_tgl_i         (cfg_tgl),
    .cfg_ack_tgl_o     (cfg_ack_tgl),
    .stat_idx_i        (stat_idx),
    .stat_req_tgl_i    (stat_req_tgl),
    .stat_data_o       (stat_data),
    .stat_ack_tgl_o    (stat_ack_tgl),
    // bridge taps
    .tap_fe_state_oh_i   (dbg_fe_state_oh),
    .tap_ddr_state_oh_i  (dbg_ddr_state_oh),
    .tap_rd_line_valid_h_i (dbg_rd_line_valid_h),
    .tap_rd_line_tag_h_i   (dbg_rd_line_tag_h),
    .tap_native_cmd_en_i   (dbg_native_cmd_en),
    .tap_native_cmd_ready_i(dbg_native_cmd_ready),
    .tap_native_write_en_i (dbg_native_write_en),
    .tap_native_write_ready_i(dbg_native_write_ready),
    .tap_native_read_valid_i (dbg_native_read_valid),
    .tap_ev_word_i       (dbg_ev_word),
    .tap_ev_tgl_i        (dbg_ev_tgl),
    .tap_ev_drop_tgl_i   (dbg_ev_drop_tgl),
    .tap_ev_ack_tgl_o    (dbg_ev_ack_tgl)
);

assign PL_UART_TXD = pl_monitor_owner ? pl_monitor_txd : pl_diag_txd;


wire sd_litesdcard_irq;   // glue ext_irq (masked IRQ status), PLIC EXT_INT[8]
wire sd_dmac_err;        // hard-path FIFO error, debug only

wire [31:0] SD_EXTS_HRDATA;
wire        SD_EXTS_HREADYIN;
wire        SD_EXTS_HRESP;
wire [31:0] SD_EXTS_HADDR;
wire [2:0]  SD_EXTS_HBURST;
wire [3:0]  SD_EXTS_HPROT;
wire        SD_EXTS_HSEL;
wire [2:0]  SD_EXTS_HSIZE;
wire [1:0]  SD_EXTS_HTRANS;
wire [31:0] SD_EXTS_HWDATA;
wire        SD_EXTS_HWRITE;
wire        SD_EXTS_HCLK;
wire        SD_EXTS_HRSTN;

// LiteEth is the non-SD owner behind sd_dmac_top_nodma's ext-AHB mux.
wire [31:0] ETH_EXT_HRDATA;
wire        ETH_EXT_HREADY;
wire        ETH_EXT_HRESP;
wire [31:0] ETH_EXT_HADDR;
wire [2:0]  ETH_EXT_HBURST;
wire [3:0]  ETH_EXT_HPROT;
wire        ETH_EXT_HSEL;
wire [2:0]  ETH_EXT_HSIZE;
wire [1:0]  ETH_EXT_HTRANS;
wire [31:0] ETH_EXT_HWDATA;
wire        ETH_EXT_HWRITE;

// ATCDMAC300 request/acknowledge vector for the hard path; 4 (TX), 5 (RX).
wire [7:0] SOC_DMA_REQ;
wire [7:0] SOC_DMA_ACK;
assign SOC_DMA_REQ[3:0] = 4'b0000;
assign SOC_DMA_REQ[7:6] = 2'b00;


wire [31:0] APB_PRDATA;
wire        APB_PREADY;
wire        APB_PSLVERR;

wire [31:0] APB_PRDATA_F;
wire        APB_PREADY_F;
wire        APB_PSLVERR_F;
wire [31:0] APB_PADDR_F;
wire        APB_PENABLE_F;
wire        APB_PSEL_F;
wire [31:0] APB_PWDATA_F;
wire        APB_PWRITE_F;
wire [2:0]  APB_PPROT_F;
wire [3:0]  APB_PSTRB_F;

// RXV SDHCI APB subwindow at 0xF8002000..0xF8002FFF.
wire [31:0] bridge_apb_prdata;
wire        bridge_apb_pready;
wire        bridge_apb_pslverr;
wire [31:0] rxv_apb_prdata;
wire        rxv_apb_pready;
wire        rxv_apb_pslverr;
wire        rxv_apb_hit;
wire        bridge_psel;
wire        bridge_penable;
wire        rxv_penable;
wire        rxv_irq;
wire        rxv_activity;
wire [31:0] APB_PADDR;
wire        APB_PENABLE;
wire        APB_PSEL;
wire [31:0] APB_PWDATA;
wire        APB_PWRITE;
wire [2:0]  APB_PPROT;
wire [3:0]  APB_PSTRB;
wire        APB_PCLK;
wire        APB_PRSTN;

apb_fabric_slice u_apb_fabric_slice
(
    .pclk      (APB_PCLK),
    .presetn   (APB_PRSTN),
    .m_paddr   (APB_PADDR),
    .m_psel    (APB_PSEL),
    .m_penable (APB_PENABLE),
    .m_pwrite  (APB_PWRITE),
    .m_pwdata  (APB_PWDATA),
    .m_pstrb   (APB_PSTRB),
    .m_pprot   (APB_PPROT),
    .m_prdata  (APB_PRDATA),
    .m_pready  (APB_PREADY),
    .m_pslverr (APB_PSLVERR),
    .s_paddr   (APB_PADDR_F),
    .s_psel    (APB_PSEL_F),
    .s_penable (APB_PENABLE_F),
    .s_pwrite  (APB_PWRITE_F),
    .s_pwdata  (APB_PWDATA_F),
    .s_pstrb   (APB_PSTRB_F),
    .s_pprot   (APB_PPROT_F),
    .s_prdata  (APB_PRDATA_F),
    .s_pready  (APB_PREADY_F),
    .s_pslverr (APB_PSLVERR_F)
);

// apb_to_wb_bridge Wishbone master -> sd_litesdcard_glue CSR slave.
wire [31:0] sd_csr_wb_adr;
wire [31:0] sd_csr_wb_dat_w;
wire [3:0]  sd_csr_wb_sel;
wire        sd_csr_wb_cyc;
wire        sd_csr_wb_stb;
wire        sd_csr_wb_we;
wire [31:0] sd_csr_wb_dat_r;
wire        sd_csr_wb_ack;
wire        sd_csr_wb_err;

wire        eth_irq;

sd_dmac_top_nodma u_sd_dmac_top
(
    .csr_wb_adr    (sd_csr_wb_adr),
    .csr_wb_dat_w  (sd_csr_wb_dat_w),
    .csr_wb_sel    (sd_csr_wb_sel),
    .csr_wb_cyc    (sd_csr_wb_cyc),
    .csr_wb_stb    (sd_csr_wb_stb),
    .csr_wb_we     (sd_csr_wb_we),
    .csr_wb_dat_r  (sd_csr_wb_dat_r),
    .csr_wb_ack    (sd_csr_wb_ack),
    .csr_wb_err    (sd_csr_wb_err),
    .ext_irq       (sd_litesdcard_irq),
    .hclk          (APB_PCLK),
    .hresetn       (APB_PRSTN),
    .sd_clk        (SD_CLK),
    .sd_cmd        (SD_CMD),
    .sd_data       ({SD_DAT3, SD_DAT2, SD_DAT1, SD_DAT0}),
    .sd_cd_n       (sd_cd_n_pad_i),
    .exts_clk      (SD_EXTS_HCLK),
    .exts_rst_n    (SD_EXTS_HRSTN),
    .exts_haddr    (SD_EXTS_HADDR),
    .exts_hburst   (SD_EXTS_HBURST),
    .exts_hprot    (SD_EXTS_HPROT),
    .exts_hsel     (SD_EXTS_HSEL),
    .exts_hsize    (SD_EXTS_HSIZE),
    .exts_htrans   (SD_EXTS_HTRANS),
    .exts_hwdata   (SD_EXTS_HWDATA),
    .exts_hwrite   (SD_EXTS_HWRITE),
    .exts_hrdata   (SD_EXTS_HRDATA),
    .exts_hready   (SD_EXTS_HREADYIN),
    .exts_hresp    (SD_EXTS_HRESP),
    .eth_haddr     (ETH_EXT_HADDR),
    .eth_hburst    (ETH_EXT_HBURST),
    .eth_hprot     (ETH_EXT_HPROT),
    .eth_hsel      (ETH_EXT_HSEL),
    .eth_hsize     (ETH_EXT_HSIZE),
    .eth_htrans    (ETH_EXT_HTRANS),
    .eth_hwdata    (ETH_EXT_HWDATA),
    .eth_hwrite    (ETH_EXT_HWRITE),
    .eth_hrdata    (ETH_EXT_HRDATA),
    .eth_hready    (ETH_EXT_HREADY),
    .eth_hresp     (ETH_EXT_HRESP),
    .block_bytes   (16'd512),
    .tx_req        (SOC_DMA_REQ[4]),
    .tx_ack        (SOC_DMA_ACK[4]),
    .rx_req        (SOC_DMA_REQ[5]),
    .rx_ack        (SOC_DMA_ACK[5]),
    .err           (sd_dmac_err)
);

wire spi_csn_out;
wire spi_sel_fb;

apb_to_wb_bridge u_apb_to_wb_bridge
(
    .pclk          (APB_PCLK),
    .presetn       (APB_PRSTN),
    .paddr         (APB_PADDR_F),
    // RXV owns 0xF8002xxx; the bridge must not answer it.
    .psel          (bridge_psel),
    .penable       (bridge_penable),
    .pwrite        (APB_PWRITE_F),
    .pwdata        (APB_PWDATA_F),
    .pstrb         (APB_PSTRB_F),
    .pprot         (APB_PPROT_F),
    .prdata        (bridge_apb_prdata),
    .pready        (bridge_apb_pready),
    .pslverr       (bridge_apb_pslverr),
    .spi_cs_n      (spi_csn_out),
    .spi_sel_fb    (spi_sel_fb),
    .ddr_line_hit_tgl (ddr_line_hit_tgl),
    .ddr_line_en   (ddr_line_en),
    .spi_miso_i        (spi_pl_miso),
    .spi_sclk_o        (spi_pl_sclk),
    .spi_mosi_o        (spi_pl_mosi),
    .spi_cs0_n_o       (spi_pl_cs0_n),
    .spi_cs1_n_o       (spi_pl_cs1_n),
    .spi_busy_o        (spi_pl_busy),
    .spi_owner_req_o   (spi_pl_owner_req),
    .spi_owner_actual_i(spi_pl_owner_actual),
    .m_wb_adr      (sd_csr_wb_adr),
    .m_wb_dat_w    (sd_csr_wb_dat_w),
    .m_wb_sel      (sd_csr_wb_sel),
    .m_wb_cyc      (sd_csr_wb_cyc),
    .m_wb_stb      (sd_csr_wb_stb),
    .m_wb_we       (sd_csr_wb_we),
    .m_wb_dat_r    (sd_csr_wb_dat_r),
    .m_wb_ack      (sd_csr_wb_ack),
    .m_wb_err      (sd_csr_wb_err),
    // Instrumentation CSRs (0x0508..0x055C, local, never forwarded)
    .cfg_win_lo_o    (cfg_win_lo),
    .cfg_win_hi_o    (cfg_win_hi),
    .cfg_ctrl_o      (cfg_ctrl),
    .cfg_tgl_o       (cfg_tgl),
    .cfg_ack_tgl_i   (cfg_ack_tgl),
    .stat_idx_o      (stat_idx),
    .stat_req_tgl_o  (stat_req_tgl),
    .stat_data_i     (stat_data),
    .stat_ack_tgl_i  (stat_ack_tgl)
);

// APB subwindow mux: the bridge owns all other 0xF800 addresses.
rxv_apb_window u_rxv_apb_window (
    .pclk           (APB_PCLK),
    .presetn        (APB_PRSTN),
    .paddr          (APB_PADDR_F),
    .psel           (APB_PSEL_F),
    .penable        (APB_PENABLE_F),
    .bridge_prdata  (bridge_apb_prdata),
    .bridge_pready  (bridge_apb_pready),
    .bridge_pslverr (bridge_apb_pslverr),
    .bridge_psel    (bridge_psel),
    .bridge_penable (bridge_penable),
    .rxv_prdata     (rxv_apb_prdata),
    .rxv_pready     (rxv_apb_pready),
    .rxv_pslverr    (rxv_apb_pslverr),
    .rxv_psel       (rxv_apb_hit),
    .rxv_penable    (rxv_penable),
    .prdata         (APB_PRDATA_F),
    .pready         (APB_PREADY_F),
    .pslverr        (APB_PSLVERR_F),
    .rxv_hit        ()
);

// RXV SDHCI at APB 0xF8002000..0xF8002FFF. PIO only: the SDMA manager is
// terminated in a deterministic null responder; Linux must clear the SDMA
// capability (sdhci-caps-mask bit 22) and use PIO.
rxv_sdio_engine #(
    .TMCLK_DIV     (50),
    .DEBOUNCE_BITS (18)
) u_rxv_sdio_engine (
    .clk           (APB_PCLK),
    .resetn        (APB_PRSTN),
    .core_clk      (DDR_CLK),
    .paddr         (APB_PADDR_F),
    .psel          (rxv_apb_hit),
    .penable       (rxv_penable),
    .pwrite        (APB_PWRITE_F),
    .pwdata        (APB_PWDATA_F),
    .pstrb         (APB_PSTRB_F),
    .pprot         (APB_PPROT_F),
    .prdata        (rxv_apb_prdata),
    .pready        (rxv_apb_pready),
    .pslverr       (rxv_apb_pslverr),
    .irq           (rxv_irq),
    .activity      (rxv_activity),
    .sd_clk        (pmod_0[1]),
    .sd_cmd        (pmod_0[5]),
    .sd_dat        ({pmod_0[7], pmod_0[4], pmod_0[6], pmod_0[3]}),
    .sd_cd_n       (rxv_sd_cd_n)
);

eth_liteeth_glue u_eth_liteeth_glue
(
    .exts_haddr    (ETH_EXT_HADDR),
    .exts_hburst   (ETH_EXT_HBURST),
    .exts_hprot    (ETH_EXT_HPROT),
    .exts_hsel     (ETH_EXT_HSEL),
    .exts_hsize    (ETH_EXT_HSIZE),
    .exts_htrans   (ETH_EXT_HTRANS),
    .exts_hwdata   (ETH_EXT_HWDATA),
    .exts_hwrite   (ETH_EXT_HWRITE),
    .exts_hrdata   (ETH_EXT_HRDATA),
    .exts_hreadyin (ETH_EXT_HREADY),
    .exts_hresp    (ETH_EXT_HRESP),
    .ext_irq       (eth_irq),
    .hclk          (SD_EXTS_HCLK),     // = AHB_CLK (100 MHz)
    .hresetn       (SD_EXTS_HRSTN),    // AE350 extended-AHB reset
    .rgmii_rxc     (ETH_RGMII_RXC),
    .rgmii_txc     (ETH_RGMII_TXC),
    .rgmii_rx_ctl  (ETH_RGMII_RX_CTL),
    .rgmii_tx_ctl  (ETH_RGMII_TX_CTL),
    .rgmii_rxd     (ETH_RGMII_RXD),
    .rgmii_txd     (ETH_RGMII_TXD),
    .mdc           (ETH_MDC),
    .MDIO          (ETH_MDIO),
    .phy_rst_n     (ETH_PHY_RST_N),
    .phy_clk_ref   (ETH_PHY_CLK)
);

// SD_CLK is driven directly by the glue's output pad port (D23).




wire usb_term_dp_pad_i;
wire usb_term_dn_pad_i;

assign usb_dxp_io = 1'bz;
wire usb_dxp_pad_i = usb_dxp_io;

IOBUF usb_term_dp_iobuf (
    .I   (1'b0),
    .OEN (1'b1),
    .IO  (usb_term_dp_io),
    .O   (usb_term_dp_pad_i)
);
IOBUF usb_term_dn_iobuf (
    .I   (1'b0),
    .OEN (1'b1),
    .IO  (usb_term_dn_io),
    .O   (usb_term_dn_pad_i)
);

// Pull-up switch enable (active high) held low: no device attach.
assign usb_pullup_en_o = 1'b0;

(* syn_preserve = 1, syn_keep = 1, keep = 1 *) reg [4:0] usb_pad_trap;
always @(posedge CLK or negedge RSTN) begin
    if (!RSTN)
        usb_pad_trap <= 5'b00000;
    else
        usb_pad_trap <= {usb_dxp_pad_i,    usb_term_dp_pad_i,
                         usb_term_dn_pad_i, usb_rxdp_i,
                         usb_rxdn_i};
end


wire spi_mosi_out;
wire spi_mosi_oe;
wire spi_sclk;
wire spi_miso_out;
wire ws_din;
wire spi_cs0_n;
wire spi_cs1_n;

// spi_sel_fb is declared above, before u_apb_to_wb_bridge.

assign spi_cs0_n = spi_csn_out |  spi_sel_fb;
assign spi_cs1_n = spi_csn_out | ~spi_sel_fb;

wire        spi_pl_sclk;
wire        spi_pl_mosi;
wire        spi_pl_cs0_n;
wire        spi_pl_cs1_n;
wire        spi_pl_busy;
wire        spi_pl_owner_req;
wire        spi_pl_owner_actual;
wire        spi_pl_miso;

spi_mux u_spi_mux
(
    .clk          (APB_CLK),
    .rst_n        (APB_PRSTN),
    .spi_sclk     (spi_sclk),
    .spi_mosi     (spi_mosi_out),
    .spi_mosi_oe  (spi_mosi_oe),
    .spi_miso_in  (FLASH_B_SPI_MISO),
    .spi_csn      (spi_csn_out),
    .spi_sel_fb   (spi_sel_fb),
    .spi_cs0_n    (spi_cs0_n),
    .spi_cs1_n    (spi_cs1_n),
    .pl_sclk      (spi_pl_sclk),
    .pl_mosi      (spi_pl_mosi),
    .pl_cs0_n     (spi_pl_cs0_n),
    .pl_cs1_n     (spi_pl_cs1_n),
    .pl_busy      (spi_pl_busy),
    .pl_owner_req (spi_pl_owner_req),
    .owner_actual (spi_pl_owner_actual),
    .pl_miso_out  (spi_pl_miso),
    .ws_din       (ws_din),
    .fb_clk       (FLASH_B_SPI_CLK),
    .fb_mosi      (FLASH_B_SPI_MOSI),
    .fb_cs_n      (FLASH_B_SPI_CSN),
    .fb_hold_n    (FLASH_B_SPI_HOLDN),
    .fb_wp_n      (FLASH_B_SPI_WPN),
    .spi_miso_out (spi_miso_out)
);

assign SPI_MOSI = ws_din;



wire [31:0] gpio_pad_in;
wire [31:0] gpio_pad_out;
wire [31:0] gpio_pad_oen;
wire [31:0] soc_gpio_out;
wire [31:0] soc_gpio_oe;
wire [31:0] soc_gpio_in;

wire pad_scl_in;
wire pad_sda_in;
wire soc_scl_in;
wire soc_sda_in;
wire pad_scl_low;
wire pad_sda_low;
wire pad_scl_oen;
wire pad_sda_oen;
wire soc_scl_out;
wire soc_sda_out;
wire pl_scl_low;
wire pl_sda_low;
wire [2:0] pl_sel;

wire signed [13:0] adc_temp_q;
wire               adc_temp_valid;
wire               adc_temp_error;
reg                temp_valid_sticky;

wire signed [9:0]  adt_temp_q;
wire               adt_temp_valid;

wire        fan_pwm;
wire [7:0]  fan_status;
wire [7:0]  fan_status1;
wire [7:0]  fan_status2;
wire [7:0]  pl_port_mask_obs;
wire [7:0]  ext_ctrl_obs;

assign adt_temp_q = (adc_temp_q > 14'sd511)  ? 10'sd511  :
                    (adc_temp_q < -14'sd512) ? -10'sd512 :
                    adc_temp_q[9:0];
assign adt_temp_valid = temp_valid_sticky & ~adc_temp_error;

always @(posedge PERIPH_CLK or negedge ae350_rstn) begin
    if (!ae350_rstn)
        temp_valid_sticky <= 1'b0;
    else if (adc_temp_valid)
        temp_valid_sticky <= 1'b1;
end

pl_gowin_adc_temp #(
    .TICK_CYCLES    (1_250_000),
    .TIMEOUT_CYCLES (20_000)
) u_gowin_adc_temp (
    .clk          (PERIPH_CLK),
    .rst_n        (ae350_rstn),
    .shutdown_i   (1'b0),
    .one_shot_i   (1'b0),
    .adcreqi_o    (),
    .temp_o       (adc_temp_q),
    .temp_valid_o (adc_temp_valid),
    .adc_error_o  (adc_temp_error)
);

assign sd_cd_n_pad_i = gpio_pad_in[31];

pl_i2c_top_tap u_pl_i2c_top_tap (
    .soc_scl_out  (soc_scl_out),
    .soc_sda_out  (soc_sda_out),
    .soc_scl_in   (soc_scl_in),
    .soc_sda_in   (soc_sda_in),
    .pl_scl_low   (pl_scl_low),
    .pl_sda_low   (pl_sda_low),
    .pad_scl_in   (pad_scl_in),
    .pad_sda_in   (pad_sda_in),
    .pad_scl_low  (pad_scl_low),
    .pad_sda_low  (pad_sda_low),
    .pad_scl_oen  (pad_scl_oen),
    .pad_sda_oen  (pad_sda_oen),
    .gpio_pad_in  (gpio_pad_in),
    .soc_gpio_out (soc_gpio_out),
    .soc_gpio_oe  (soc_gpio_oe),
    .pl_sel       (pl_sel),
    .gpio_pad_out (gpio_pad_out),
    .gpio_pad_oen (gpio_pad_oen),
    .soc_gpio_in  (soc_gpio_in)
);

pl_i2c_fan_top u_pl_i2c_fan_top (
    .clk            (PERIPH_CLK),
    .rst_n          (ae350_rstn),
    .scl_i          (pad_scl_in),
    .sda_i          (pad_sda_in),
    .sda_low_o      (pl_sda_low),
    .scl_low_o      (pl_scl_low),
    .ext_sel_o      (pl_sel),
    .ext_ctrl_o     (ext_ctrl_obs),
    .pl_port_mask_o (pl_port_mask_obs),
    .temp_q_i       (adt_temp_q),
    .temp_valid_i   (adt_temp_valid),
    .tach_i         (gpio_pad_in[28]),
    .fan_pwm_o      (fan_pwm),
    .fan_status_o   (fan_status),
    .status1_o      (fan_status1),
    .status2_o      (fan_status2),
    .irq_o          ()
);

assign CH2_PWM = fan_pwm;

IOBUF I2C_SCL_iobuf (
    .O   (pad_scl_in),
    .IO  (I2C_SCL),
    .I   (1'b0),
    .OEN (pad_scl_oen)
);
IOBUF I2C_SDA_iobuf (
    .O   (pad_sda_in),
    .IO  (I2C_SDA),
    .I   (1'b0),
    .OEN (pad_sda_oen)
);

// One physical IOBUF per GPIO pad (32). Bits 12:10 are PL-owned by the tap.
IOBUF GPIO_0_iobuf (
    .O   (gpio_pad_in[0]),
    .IO  (LED[0]),
    .I   (gpio_pad_out[0]),
    .OEN (gpio_pad_oen[0])
);
IOBUF GPIO_1_iobuf (
    .O   (gpio_pad_in[1]),
    .IO  (LED[1]),
    .I   (gpio_pad_out[1]),
    .OEN (gpio_pad_oen[1])
);
IOBUF GPIO_2_iobuf (
    .O   (gpio_pad_in[2]),
    .IO  (LED[2]),
    .I   (gpio_pad_out[2]),
    .OEN (gpio_pad_oen[2])
);
IOBUF GPIO_3_iobuf (
    .O   (gpio_pad_in[3]),
    .IO  (LED[3]),
    .I   (gpio_pad_out[3]),
    .OEN (gpio_pad_oen[3])
);
IOBUF GPIO_4_iobuf (
    .O   (gpio_pad_in[4]),
    .IO  (LED[4]),
    .I   (gpio_pad_out[4]),
    .OEN (gpio_pad_oen[4])
);
IOBUF GPIO_5_iobuf (
    .O   (gpio_pad_in[5]),
    .IO  (LED[5]),
    .I   (gpio_pad_out[5]),
    .OEN (gpio_pad_oen[5])
);
IOBUF GPIO_6_iobuf (
    .O   (gpio_pad_in[6]),
    .IO  (KEY[0]),
    .I   (gpio_pad_out[6]),
    .OEN (gpio_pad_oen[6])
);
IOBUF GPIO_7_iobuf (
    .O   (gpio_pad_in[7]),
    .IO  (KEY[1]),
    .I   (gpio_pad_out[7]),
    .OEN (gpio_pad_oen[7])
);
IOBUF GPIO_8_iobuf (
    .O   (gpio_pad_in[8]),
    .IO  (KEY[2]),
    .I   (gpio_pad_out[8]),
    .OEN (gpio_pad_oen[8])
);
IOBUF GPIO_9_iobuf (
    .O   (gpio_pad_in[9]),
    .IO  (KEY[3]),
    .I   (gpio_pad_out[9]),
    .OEN (gpio_pad_oen[9])
);
IOBUF GPIO_10_iobuf (
    .O   (gpio_pad_in[10]),
    .IO  (I2C_SEL[0]),
    .I   (gpio_pad_out[10]),
    .OEN (gpio_pad_oen[10])
);
IOBUF GPIO_11_iobuf (
    .O   (gpio_pad_in[11]),
    .IO  (I2C_SEL[1]),
    .I   (gpio_pad_out[11]),
    .OEN (gpio_pad_oen[11])
);
IOBUF GPIO_12_iobuf (
    .O   (gpio_pad_in[12]),
    .IO  (I2C_SEL[2]),
    .I   (gpio_pad_out[12]),
    .OEN (gpio_pad_oen[12])
);
IOBUF GPIO_13_iobuf (
    .O   (gpio_pad_in[13]),
    .IO  (PMOD1[0]),
    .I   (gpio_pad_out[13]),
    .OEN (gpio_pad_oen[13])
);
IOBUF GPIO_14_iobuf (
    .O   (gpio_pad_in[14]),
    .IO  (PMOD1[1]),
    .I   (gpio_pad_out[14]),
    .OEN (gpio_pad_oen[14])
);
IOBUF GPIO_15_iobuf (
    .O   (gpio_pad_in[15]),
    .IO  (PMOD1[2]),
    .I   (gpio_pad_out[15]),
    .OEN (gpio_pad_oen[15])
);
IOBUF GPIO_16_iobuf (
    .O   (gpio_pad_in[16]),
    .IO  (PMOD1[3]),
    .I   (gpio_pad_out[16]),
    .OEN (gpio_pad_oen[16])
);
IOBUF GPIO_17_iobuf (
    .O   (gpio_pad_in[17]),
    .IO  (PMOD1[4]),
    .I   (gpio_pad_out[17]),
    .OEN (gpio_pad_oen[17])
);
IOBUF GPIO_18_iobuf (
    .O   (gpio_pad_in[18]),
    .IO  (PMOD1[5]),
    .I   (gpio_pad_out[18]),
    .OEN (gpio_pad_oen[18])
);
IOBUF GPIO_19_iobuf (
    .O   (gpio_pad_in[19]),
    .IO  (PMOD1[6]),
    .I   (gpio_pad_out[19]),
    .OEN (gpio_pad_oen[19])
);
IOBUF GPIO_20_iobuf (
    .O   (gpio_pad_in[20]),
    .IO  (PMOD1[7]),
    .I   (gpio_pad_out[20]),
    .OEN (gpio_pad_oen[20])
);
IOBUF GPIO_21_iobuf (
    .O   (gpio_pad_in[21]),
    .IO  (PMOD2[0]),
    .I   (gpio_pad_out[21]),
    .OEN (gpio_pad_oen[21])
);
IOBUF GPIO_22_iobuf (
    .O   (gpio_pad_in[22]),
    .IO  (PMOD2[1]),
    .I   (gpio_pad_out[22]),
    .OEN (gpio_pad_oen[22])
);
IOBUF GPIO_23_iobuf (
    .O   (gpio_pad_in[23]),
    .IO  (PMOD2[2]),
    .I   (gpio_pad_out[23]),
    .OEN (gpio_pad_oen[23])
);
IOBUF GPIO_24_iobuf (
    .O   (gpio_pad_in[24]),
    .IO  (PMOD2[3]),
    .I   (gpio_pad_out[24]),
    .OEN (gpio_pad_oen[24])
);
IOBUF GPIO_25_iobuf (
    .O   (gpio_pad_in[25]),
    .IO  (PMOD2[4]),
    .I   (gpio_pad_out[25]),
    .OEN (gpio_pad_oen[25])
);
IOBUF GPIO_26_iobuf (
    .O   (gpio_pad_in[26]),
    .IO  (PMOD2[5]),
    .I   (gpio_pad_out[26]),
    .OEN (gpio_pad_oen[26])
);
IOBUF GPIO_27_iobuf (
    .O   (gpio_pad_in[27]),
    .IO  (PMOD2[6]),
    .I   (gpio_pad_out[27]),
    .OEN (gpio_pad_oen[27])
);
IOBUF GPIO_28_iobuf (
    .O   (gpio_pad_in[28]),
    .IO  (PMOD2[7]),
    .I   (gpio_pad_out[28]),
    .OEN (gpio_pad_oen[28])
);
IOBUF GPIO_29_iobuf (
    .O   (gpio_pad_in[29]),
    .IO  (I2S_PA_EN),
    .I   (gpio_pad_out[29]),
    .OEN (gpio_pad_oen[29])
);
IOBUF GPIO_30_iobuf (
    .O   (gpio_pad_in[30]),
    .IO  (EEPROM_WP),
    .I   (gpio_pad_out[30]),
    .OEN (gpio_pad_oen[30])
);
IOBUF GPIO_31_iobuf (
    .O   (gpio_pad_in[31]),
    .IO  (SD_CD_N),
    .I   (gpio_pad_out[31]),
    .OEN (gpio_pad_oen[31])
);

// RiscV_AE350_SOC_Top instantiation
RiscV_AE350_SOC_Top u_RiscV_AE350_SOC_Top
(
    .FLASH_SPI_CSN(FLASH_SPI_CSN),
    .FLASH_SPI_MISO(FLASH_SPI_MISO),
    .FLASH_SPI_MOSI(FLASH_SPI_MOSI),
    .FLASH_SPI_CLK(FLASH_SPI_CLK),
    .FLASH_SPI_HOLDN(FLASH_SPI_HOLDN),
    .FLASH_SPI_WPN(FLASH_SPI_WPN),
    .SPI_CSN_IN(1'b0),
    .SPI_CSN_OUT(spi_csn_out),
    .SPI_CSN_OE(),
    .SPI_MOSI_IN(1'b0),
    .SPI_MOSI_OUT(spi_mosi_out),
    .SPI_MOSI_OE(spi_mosi_oe),
    .SPI_MISO_IN(spi_miso_out),
    .SPI_MISO_OUT(),
    .SPI_MISO_OE(),
    .SPI_CLK_IN(spi_sclk),
    .SPI_CLK_OUT(spi_sclk),
    .SPI_CLK_OE(),
    .SPI_HOLDN_IN(1'b1),
    .SPI_HOLDN_OUT(),
    .SPI_HOLDN_OE(),
    .SPI_WPN_IN(1'b1),
    .SPI_WPN_OUT(),
    .SPI_WPN_OE(),
    .I2C_SCL_IN(soc_scl_in),
    .I2C_SDA_IN(soc_sda_in),
    .I2C_SCL_OUT(soc_scl_out),
    .I2C_SDA_OUT(soc_sda_out),
    .CH1_PWM(CH1_PWM),
    .CH1_PWMOE(),
    .CH2_PWM(),
    .CH2_PWMOE(),
    .DDR_HRDATA(DDR_HRDATA),
    .DDR_HREADY(DDR_HREADY),
    .DDR_HRESP(DDR_HRESP),
    .DDR_HADDR(DDR_HADDR),
    .DDR_HBURST(DDR_HBURST),
    .DDR_HPROT(DDR_HPROT),
    .DDR_HSIZE(DDR_HSIZE),
    .DDR_HTRANS(DDR_HTRANS),
    .DDR_HWDATA(DDR_HWDATA),
    .DDR_HWRITE(DDR_HWRITE),
    .DDR_HCLK(DDR_HCLK),
    .DDR_HRSTN(DDR_HRSTN),
    .TCK_IN(TCK_IN),
    .TMS_IN(TMS_IN),
    .TRST_IN(TRST_IN),
    .TDI_IN(TDI_IN),
    .TDO_OUT(TDO_OUT),
    .TDO_OE(),
    .EXT_INT({6'b0, rxv_irq, sd_litesdcard_irq, 7'b0, eth_irq}),
    .APB_PRDATA(APB_PRDATA),
    .APB_PREADY(APB_PREADY),
    .APB_PSLVERR(APB_PSLVERR),
    .APB_PADDR(APB_PADDR),
    .APB_PENABLE(APB_PENABLE),
    .APB_PSEL(APB_PSEL),
    .APB_PWDATA(APB_PWDATA),
    .APB_PWRITE(APB_PWRITE),
    .APB_PPROT(APB_PPROT),
    .APB_PSTRB(APB_PSTRB),
    .APB_PCLK(APB_PCLK),
    .APB_PRSTN(APB_PRSTN),
    .EXTS_HRDATA  (SD_EXTS_HRDATA),
    .EXTS_HREADYIN(SD_EXTS_HREADYIN),
    .EXTS_HRESP   (SD_EXTS_HRESP),
    .EXTS_HADDR   (SD_EXTS_HADDR),
    .EXTS_HBURST  (SD_EXTS_HBURST),
    .EXTS_HPROT   (SD_EXTS_HPROT),
    .EXTS_HSEL    (SD_EXTS_HSEL),
    .EXTS_HSIZE   (SD_EXTS_HSIZE),
    .EXTS_HTRANS  (SD_EXTS_HTRANS),
    .EXTS_HWDATA  (SD_EXTS_HWDATA),
    .EXTS_HWRITE  (SD_EXTS_HWRITE),
    .EXTS_HCLK    (SD_EXTS_HCLK),
    .EXTS_HRSTN   (SD_EXTS_HRSTN),
    .DMA_REQ(SOC_DMA_REQ),
    .DMA_ACK(SOC_DMA_ACK),
    .UART2_TXD(UART2_TXD),
    .UART2_RTSN(),
    .UART2_RXD(UART2_RXD),
    .UART2_CTSN(),
    .UART2_DCDN(),
    .UART2_DSRN(),
    .UART2_RIN(),
    .UART2_DTRN(),
    .UART2_OUT1N(),
    .UART2_OUT2N(),
    .UART1_TXD(UART1_TXD),
    .UART1_RTSN(),
    .UART1_RXD(UART1_RXD),
    .UART1_CTSN(1'b1),
    .UART1_DSRN(1'b1),
    .UART1_DCDN(1'b1),
    .UART1_RIN(1'b1),
    .UART1_DTRN(),
    .UART1_OUT1N(),
    .UART1_OUT2N(),
    .GPIO_IN(gpio_pad_in),
    .GPIO_OE(soc_gpio_oe),
    .GPIO_OUT(soc_gpio_out),
    .CORE0_WFI_MODE(),
    .RTC_WAKEUP(),
    .CORE_CLK(CORE_CLK),
    .DDR_CLK(DDR_CLK),
    .AHB_CLK(AHB_CLK),
    .APB_CLK(APB_CLK),
    .RTC_CLK(PERIPH_CLK),
    .POR_RSTN(ae350_rstn),              // AE350 CPU core power on reset, 0 is reset state
    .HW_RSTN(ae350_rstn),               // AE350 hardware reset, 0 is reset state
    .FLASH_SPI_CSN_MON(flash_csn_mon)
);

endmodule
