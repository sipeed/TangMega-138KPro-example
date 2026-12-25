// usb_sd_flash_bridge_top.v - standalone USB 2.0 soft-PHY SD/Flash bridge.
// Endpoints:
//   EP1  (0x01/0x81) SD card raw-LBA bridge (LiteSDCard core, 1-bit/4-bit)
//   EP2  (0x02/0x82) Flash B SPI bridge
//   EP15 (0x0F/0x8F) Flash A SPI bridge (MSPI pins reused as GPIO)
// See docs/endpoint-protocol.md for the host protocol.
`include "t3_diag_cfg.vh"
module usb_sd_flash_bridge_top #(
    parameter [7:0] SPI_DIV = 8'd0  // sclk = 60 MHz / (2*(SPI_DIV+1))
)(
    input        CLK_IN,
    output [5:0] LED,
    output       led_ready,
    output       led_done,

    inout        usb_dxp_io,
    inout        usb_dxn_io,
    input        usb_rxdp_i,
    input        usb_rxdn_i,
    output       usb_pullup_en_o,
    inout        usb_term_dp_io,
    inout        usb_term_dn_io,

    output       flashb_csn,
    output       flashb_clk,
    output       flashb_mosi,
    input        flashb_miso,
    output       flashb_wpn,
    output       flashb_holdn,

    output       flasha_csn,
    output       flasha_clk,
    output       flasha_mosi,
    input        flasha_miso,
    output       flasha_wpn,
    output       flasha_holdn,

    inout        sd_cmd,
    inout        sd_dat0,
    inout        sd_dat1,
    inout        sd_dat2,
    inout        sd_dat3,
    output       sd_clk,
    input        sd_cd_n
);

    wire [1:0] PHY_XCVRSELECT;
    wire PHY_TERMSELECT;
    wire [1:0]  PHY_OPMODE;
    wire [1:0]  PHY_LINESTATE;
    wire        PHY_TXVALID;
    wire        PHY_TXREADY;
    wire        PHY_RXVALID;
    wire        PHY_RXACTIVE;
    wire        PHY_RXERROR;
    wire [7:0]  PHY_DATAIN;
    wire [7:0]  PHY_DATAOUT;
    wire        PHY_CLKOUT;
    wire        PHY_RESET;

    wire [15:0] DESCROM_RADDR;
    wire [7:0]  DESCROM_RDAT;
    wire [15:0] DESC_DEV_ADDR, DESC_DEV_LEN;
    wire [15:0] DESC_QUAL_ADDR, DESC_QUAL_LEN;
    wire [15:0] DESC_FSCFG_ADDR, DESC_FSCFG_LEN;
    wire [15:0] DESC_HSCFG_ADDR, DESC_HSCFG_LEN;
    wire [15:0] DESC_OSCFG_ADDR;
    wire [15:0] DESC_BOS_ADDR, DESC_BOS_LEN;
    wire [15:0] DESC_STRLANG_ADDR;
    wire [15:0] DESC_STRVENDOR_ADDR, DESC_STRVENDOR_LEN;
    wire [15:0] DESC_STRPRODUCT_ADDR, DESC_STRPRODUCT_LEN;
    wire [15:0] DESC_STRSERIAL_ADDR, DESC_STRSERIAL_LEN;
    wire        DESCROM_HAVE_STRINGS;

    wire CLK48;
    wire fclk_960M;
    wire pll0_locked, pll1_locked, pll_locked;
    wire RESET;

    Gowin_PLL_F u_pll_F(
        .lock    (pll0_locked),
        .clkout0 (CLK48      ),
        .clkin   (CLK_IN     ),
        .init_clk(CLK_IN     ),
        .reset   (1'b0       )
    );

    Gowin_PLL_B u_pll_B(
        .lock    (pll1_locked),
        .clkout0 (fclk_960M  ),
        .clkout1 (PHY_CLKOUT ),
        .clkin   (CLK48      ),
        .init_clk(CLK_IN     ),
        .reset   (1'b0       )
    );

    assign pll_locked = pll0_locked & pll1_locked;
    assign RESET      = ~pll_locked;

    wire        usb_busreset;
    wire        usb_online;
    wire        usb_highspeed;
    wire [7:0]  usb_txdat;
    wire [11:0] usb_txdat_len;
    wire        usb_txcork;
    wire        usb_txpop;
    wire        usb_txact;
    wire        usb_txpktfin;
    wire [7:0]  usb_rxdat;
    wire        usb_rxval;
    wire        usb_rxpktval;
    wire        usb_rxact;
    wire        usb_rxrdy;
    wire [3:0]  endpt_sel;
    wire        setup_active;
    wire        usb_txvalid;

    wire        ep_usb_rxrdy;
    wire        ep_usb_txcork;
    wire [11:0] ep_usb_txlen;
    wire [7:0]  ep_usb_txdat;

    wire        ep1_rx_dval;
    wire [7:0]  ep1_rx_data;
    wire        ep1_rx_rdy;
    wire        ep1_tx_dval;
    wire [7:0]  ep1_tx_data;
    wire        ep1_tx_full;

    wire        ep1_pkt_hiwater;
    wire        ep1_tx_pace;

    wire        ep2_rx_dval;
    wire [7:0]  ep2_rx_data;
    wire        ep2_rx_rdy;
    wire        ep2_tx_dval;
    wire [7:0]  ep2_tx_data;
    wire        ep2_tx_full;

    wire        ep15_rx_dval;
    wire [7:0]  ep15_rx_data;
    wire        ep15_rx_rdy;
    wire        ep15_tx_dval;
    wire [7:0]  ep15_tx_data;
    wire        ep15_tx_full;

`ifdef T3_DIAG

    wire [63:0] t3_word;
    wire        t3_arm;
    wire        t3_arm_clear;
    wire [3:0]  t3_arm_ep;
    wire [7:0]  t3_arm_wd;
    wire        t3_read;
    wire        t3_latch;
    wire [3:0]  t3_bank;
    wire [3:0]  t3_word_sel;
    wire        t3_armed;
    wire        t3_frozen;
    wire [3:0]  t3_trig_cause;

    wire        t3_ep1_pktfin, t3_ep1_pop, t3_ep1_act, t3_ep1_empty;
    wire [14:0] t3_ep1_wrnum, t3_ep1_wp, t3_ep1_pkt_rp, t3_ep1_rp;
    wire        t3_ep2_pktfin, t3_ep2_pop, t3_ep2_act, t3_ep2_empty;
    wire [14:0] t3_ep2_wrnum, t3_ep2_wp, t3_ep2_pkt_rp, t3_ep2_rp;
    wire        t3_ep15_pktfin, t3_ep15_pop, t3_ep15_act, t3_ep15_empty;
    wire [14:0] t3_ep15_wrnum, t3_ep15_wp, t3_ep15_pkt_rp, t3_ep15_rp;

    wire [3:0]  t3_fb2_state, t3_fb15_state;
    wire        t3_fb2_tx_bp, t3_fb15_tx_bp;
    wire [14:0] t3_fb2_resp_len, t3_fb2_xfer_idx;
    wire [14:0] t3_fb15_resp_len, t3_fb15_xfer_idx;
    wire        t3_fb2_tx_gone, t3_fb15_tx_gone;

    wire [7:0]  t3_ad_fail_step;
    wire [15:0] t3_ad_fail_status;
    wire        t3_ad_cap_ovf, t3_ad_rd_data_ev, t3_ad_sticky;

    wire        t3_ad_src_beat, t3_ad_cap_beat, t3_ad_body_mid;
    wire [12:0] t3_ad_cap_wptr;

    wire        t3_ad_body_tx_beat, t3_ad_hdr_tx_beat;
    wire [2:0]  t3_ad_state;
    wire [3:0]  t3_ad_pstep, t3_ad_xsub;
    wire        t3_ad_cap_rdy;
    wire [4:0]  t3_ad_cap_pend;

    wire        t3_ep1_pkt_wr, t3_ep1_rewind_ev;
    wire [14:0] t3_ep1_rewind_amt;
`ifdef T3_DIAG
`ifdef T3_DIAG_DIT

    wire        t3_dit_xwr_acc, t3_dit_xwr_drop;
    wire        t3_dit_pkt_wr_acc, t3_dit_pkt_wr_full;
    wire        t3_dit_mismatch;
    wire [7:0]  t3_dit_expected, t3_dit_actual;
    wire [13:0] t3_dit_addr;
`endif
`endif
`ifdef T3_DIAG_V34

`ifdef T3_DIAG_DBG
    wire        t3d_dbg_rx_nak, t3d_dbg_tx_nak, t3d_dbg_tx_zlp;
    wire        t3d_dbg_rx_failed, t3d_dbg_tx_failed, t3d_dbg_token_failed;
    wire        t3d_dbg_token_valid, t3d_dbg_addr_mismatch, t3d_dbg_endpt_val;
`endif
`ifdef T3_DIAG_HS
    wire        t3d_hs_en, t3d_hs_ctrl_wr;
`endif
`endif
`endif

    wire [7:0]  wcid_dat;
    wire [11:0] wcid_len;
    wire        wcid_send;

    assign usb_rxrdy     = (endpt_sel == 4'd0) ? 1'b1     : ep_usb_rxrdy;
    assign usb_txvalid   = (endpt_sel == 4'd0) ? wcid_send : 1'b0;
    assign usb_txcork    = (endpt_sel == 4'd0) ? 1'b0     : ep_usb_txcork;
    assign usb_txdat     = (endpt_sel == 4'd0) ? wcid_dat : ep_usb_txdat;
    assign usb_txdat_len = (endpt_sel == 4'd0) ? wcid_len : ep_usb_txlen;

    usb_wcid u_usb_wcid (
        .clk            (PHY_CLKOUT  ),
        .rst            (RESET | usb_busreset),
        .setup_active   (setup_active),
        .endpt_sel      (endpt_sel   ),
        .usb_rxval      (usb_rxval   ),
        .usb_rxdat      (usb_rxdat   ),
        .usb_txact      (usb_txact   ),
        .usb_txpop      (usb_txpop   ),
        .endpt0_dat_o   (wcid_dat    ),
        .endpt0_txlen_o (wcid_len    ),
        .endpt0_send_o  (wcid_send   )
    );

    usb_fifo usb_fifo (
        .i_clk          (PHY_CLKOUT   ),
        .i_reset        (usb_busreset ),
        .i_usb_endpt    (endpt_sel    ),
        .i_usb_rxact    (usb_rxact    ),
        .i_usb_rxval    (usb_rxval    ),
        .i_usb_rxpktval (usb_rxpktval ),
        .i_usb_rxdat    (usb_rxdat    ),
        .o_usb_rxrdy    (ep_usb_rxrdy ),
        .i_usb_txact    (usb_txact    ),
        .i_usb_txpop    (usb_txpop    ),
        .i_usb_txpktfin (usb_txpktfin ),
        .o_usb_txcork   (ep_usb_txcork),
        .o_usb_txlen    (ep_usb_txlen ),
        .o_usb_txdat    (ep_usb_txdat ),

        .i_ep1_tx_clk   (PHY_CLKOUT   ),
        .i_ep1_tx_max   (12'd512      ),
        .i_ep1_tx_dval  (ep1_tx_dval  ),
        .i_ep1_tx_data  (ep1_tx_data  ),
        .o_ep1_tx_full  (ep1_tx_full  ),
        .o_ep1_pkt_hiwater (ep1_pkt_hiwater),
        .i_ep1_rx_clk   (PHY_CLKOUT   ),
        .i_ep1_rx_rdy   (ep1_rx_rdy   ),
        .o_ep1_rx_dval  (ep1_rx_dval  ),
        .o_ep1_rx_data  (ep1_rx_data  ),

        .i_ep2_tx_clk   (PHY_CLKOUT   ),
        .i_ep2_tx_max   (12'd512      ),
        .i_ep2_tx_dval  (ep2_tx_dval  ),
        .i_ep2_tx_data  (ep2_tx_data  ),
        .o_ep2_tx_full  (ep2_tx_full  ),
        .i_ep2_rx_clk   (PHY_CLKOUT   ),
        .i_ep2_rx_rdy   (ep2_rx_rdy   ),
        .o_ep2_rx_dval  (ep2_rx_dval  ),
        .o_ep2_rx_data  (ep2_rx_data  ),

        .i_ep15_tx_clk  (PHY_CLKOUT   ),
        .i_ep15_tx_max  (12'd512      ),
        .i_ep15_tx_dval (ep15_tx_dval ),
        .i_ep15_tx_data (ep15_tx_data ),
        .o_ep15_tx_full (ep15_tx_full ),
        .i_ep15_rx_clk  (PHY_CLKOUT   ),
        .i_ep15_rx_rdy  (ep15_rx_rdy  ),
        .o_ep15_rx_dval (ep15_rx_dval ),
        .o_ep15_rx_data (ep15_rx_data )
`ifdef T3_DIAG
        ,.o_dbg_ep1_pktfin (t3_ep1_pktfin )
        ,.o_dbg_ep1_pop    (t3_ep1_pop    )
        ,.o_dbg_ep1_act    (t3_ep1_act    )
        ,.o_dbg_ep1_empty  (t3_ep1_empty  )
        ,.o_dbg_ep1_wrnum  (t3_ep1_wrnum  )
        ,.o_dbg_ep1_wp     (t3_ep1_wp     )
        ,.o_dbg_ep1_pkt_rp (t3_ep1_pkt_rp )
        ,.o_dbg_ep1_rp     (t3_ep1_rp     )
        ,.o_dbg_ep1_pkt_wr    (t3_ep1_pkt_wr   )
        ,.o_dbg_ep1_rewind_ev (t3_ep1_rewind_ev)
        ,.o_dbg_ep1_rewind_amt(t3_ep1_rewind_amt)
`ifdef T3_DIAG
`ifdef T3_DIAG_DIT
        ,.o_dit_xwr_acc       (t3_dit_xwr_acc      )
        ,.o_dit_xwr_drop      (t3_dit_xwr_drop     )
        ,.o_dit_pkt_wr_acc    (t3_dit_pkt_wr_acc   )
        ,.o_dit_pkt_wr_full   (t3_dit_pkt_wr_full  )
        ,.o_dit_mismatch      (t3_dit_mismatch     )
        ,.o_dit_expected      (t3_dit_expected     )
        ,.o_dit_actual        (t3_dit_actual       )
        ,.o_dit_addr          (t3_dit_addr         )
`endif
`endif
        ,.o_dbg_ep2_pktfin (t3_ep2_pktfin )
        ,.o_dbg_ep2_pop    (t3_ep2_pop    )
        ,.o_dbg_ep2_act    (t3_ep2_act    )
        ,.o_dbg_ep2_empty  (t3_ep2_empty  )
        ,.o_dbg_ep2_wrnum  (t3_ep2_wrnum  )
        ,.o_dbg_ep2_wp     (t3_ep2_wp     )
        ,.o_dbg_ep2_pkt_rp (t3_ep2_pkt_rp )
        ,.o_dbg_ep2_rp     (t3_ep2_rp     )
        ,.o_dbg_ep15_pktfin(t3_ep15_pktfin)
        ,.o_dbg_ep15_pop   (t3_ep15_pop   )
        ,.o_dbg_ep15_act   (t3_ep15_act   )
        ,.o_dbg_ep15_empty (t3_ep15_empty )
        ,.o_dbg_ep15_wrnum (t3_ep15_wrnum )
        ,.o_dbg_ep15_wp    (t3_ep15_wp    )
        ,.o_dbg_ep15_pkt_rp(t3_ep15_pkt_rp)
        ,.o_dbg_ep15_rp    (t3_ep15_rp    )
`endif
    );

    assign ep1_tx_pace = ep1_tx_full | ep1_pkt_hiwater;

    flash_spi_ctrl #(
        .DIV(SPI_DIV)

`ifdef T3_DIAG

       ,.T3_DIAG_EN(1'b0)
`endif
    ) u_flash_b_ctrl (
        .clk        (PHY_CLKOUT ),
        .rst        (RESET      ),
        .busreset   (usb_busreset),
        .ep_rx_dval (ep2_rx_dval),
        .ep_rx_data (ep2_rx_data),
        .ep_rx_rdy  (ep2_rx_rdy ),
        .ep_tx_dval (ep2_tx_dval),
        .ep_tx_data (ep2_tx_data),
        .ep_tx_full (ep2_tx_full),
        .flash_csn  (flashb_csn ),
        .flash_clk  (flashb_clk ),
        .flash_mosi (flashb_mosi),
        .flash_miso (flashb_miso),
        .flash_wpn  (flashb_wpn ),
        .flash_holdn(flashb_holdn)
`ifdef T3_DIAG
       ,.o_t3_arm         ()
       ,.o_t3_arm_clear   ()
       ,.o_t3_arm_ep      ()
       ,.o_t3_arm_wd      ()
       ,.o_t3_read        ()
       ,.o_t3_latch       ()
       ,.o_t3_bank        ()
       ,.o_t3_word        ()
       ,.i_t3_word        (64'd0)
       ,.o_dbg_state      (t3_fb2_state    )
       ,.o_dbg_tx_bp_state(t3_fb2_tx_bp    )
       ,.o_dbg_resp_len   (t3_fb2_resp_len )
       ,.o_dbg_xfer_idx   (t3_fb2_xfer_idx )
       ,.o_dbg_tx_gone    (t3_fb2_tx_gone  )
`endif
    );

    flash_spi_ctrl #(
        .DIV(SPI_DIV)

`ifdef T3_DIAG

       ,.T3_DIAG_EN(1'b1)
`endif
    ) u_flash_a_ctrl (
        .clk        (PHY_CLKOUT ),
        .rst        (RESET      ),
        .busreset   (usb_busreset),
        .ep_rx_dval (ep15_rx_dval),
        .ep_rx_data (ep15_rx_data),
        .ep_rx_rdy  (ep15_rx_rdy ),
        .ep_tx_dval (ep15_tx_dval),
        .ep_tx_data (ep15_tx_data),
        .ep_tx_full (ep15_tx_full),
        .flash_csn  (flasha_csn ),
        .flash_clk  (flasha_clk ),
        .flash_mosi (flasha_mosi),
        .flash_miso (flasha_miso),
        .flash_wpn  (flasha_wpn ),
        .flash_holdn(flasha_holdn)
`ifdef T3_DIAG
       ,.o_t3_arm         (t3_arm      )
       ,.o_t3_arm_clear   (t3_arm_clear)
       ,.o_t3_arm_ep      (t3_arm_ep   )
       ,.o_t3_arm_wd      (t3_arm_wd   )
       ,.o_t3_read        (t3_read     )
       ,.o_t3_latch       (t3_latch    )
       ,.o_t3_bank        (t3_bank     )
       ,.o_t3_word        (t3_word_sel )
       ,.i_t3_word        (t3_word     )
       ,.o_dbg_state      (t3_fb15_state    )
       ,.o_dbg_tx_bp_state(t3_fb15_tx_bp    )
       ,.o_dbg_resp_len   (t3_fb15_resp_len )
       ,.o_dbg_xfer_idx   (t3_fb15_xfer_idx )
       ,.o_dbg_tx_gone    (t3_fb15_tx_gone  )
`ifdef T3_DIAG_V34
`ifdef T3_DIAG_HS
       ,.o_t3d_hs_en      (t3d_hs_en       )
       ,.o_t3d_hs_ctrl_wr (t3d_hs_ctrl_wr  )
`endif
`endif
`endif
    );

`ifdef T3_DIAG

    t3_diag u_t3_diag (
        .clk                  (PHY_CLKOUT    ),
        .rst                  (RESET         ),
        .i_usb_txpktfin       (usb_txpktfin  ),
        .i_usb_txpop          (usb_txpop     ),
        .i_usb_txact          (usb_txact     ),
        .i_usb_txdat_len      (usb_txdat_len ),
        .i_usb_rxact          (usb_rxact     ),
        .i_usb_rxpktval       (usb_rxpktval  ),
        .i_setup_active       (setup_active  ),
        .i_usb_busreset       (usb_busreset  ),
        .i_phy_txvalid        (PHY_TXVALID   ),
        .i_phy_txready        (PHY_TXREADY   ),
        .i_phy_rxvalid        (PHY_RXVALID   ),
        .i_phy_rxactive       (PHY_RXACTIVE  ),
        .i_phy_rxerror        (PHY_RXERROR   ),
        .i_phy_linestate      (PHY_LINESTATE ),
        .i_phy_opmode         (PHY_OPMODE    ),
        .i_phy_xcvrselect     (PHY_XCVRSELECT),
        .i_phy_termselect     (PHY_TERMSELECT),
        .i_ep_pktfin          ({t3_ep15_pktfin, t3_ep2_pktfin, t3_ep1_pktfin}),
        .i_ep_pop             ({t3_ep15_pop,    t3_ep2_pop,    t3_ep1_pop   }),
        .i_ep_act             ({t3_ep15_act,    t3_ep2_act,    t3_ep1_act   }),
        .i_ep_full            ({ep15_tx_full,   ep2_tx_full,   ep1_tx_full  }),
        .i_ep_empty           ({t3_ep15_empty,  t3_ep2_empty,  t3_ep1_empty }),
        .i_ep_wrnum           ({t3_ep15_wrnum,  t3_ep2_wrnum,  t3_ep1_wrnum }),
        .i_ep_wp              ({t3_ep15_wp,     t3_ep2_wp,     t3_ep1_wp    }),
        .i_ep_pkt_rp          ({t3_ep15_pkt_rp, t3_ep2_pkt_rp, t3_ep1_pkt_rp}),
        .i_ep_rp              ({t3_ep15_rp,     t3_ep2_rp,     t3_ep1_rp    }),
        .i_fb2_state          (t3_fb2_state   ),
        .i_fb2_resp_len       (t3_fb2_resp_len),
        .i_fb2_xfer_idx       (t3_fb2_xfer_idx),
        .i_fb2_tx_gone        (t3_fb2_tx_gone ),
        .i_fb2_tx_bp_state    (t3_fb2_tx_bp   ),
        .i_fb15_state         (t3_fb15_state   ),
        .i_fb15_resp_len      (t3_fb15_resp_len),
        .i_fb15_xfer_idx      (t3_fb15_xfer_idx),
        .i_fb15_tx_gone       (t3_fb15_tx_gone ),
        .i_fb15_tx_bp_state   (t3_fb15_tx_bp   ),
        .i_ad_fail_step       (t3_ad_fail_step  ),
        .i_ad_fail_status     (t3_ad_fail_status),
        .i_ad_cap_ovf         (t3_ad_cap_ovf    ),
        .i_ad_rd_data_ev      (t3_ad_rd_data_ev ),
        .i_ad_sticky          (t3_ad_sticky     ),
        .i_ad_src_beat        (t3_ad_src_beat   ),
        .i_ad_cap_beat        (t3_ad_cap_beat   ),
        .i_ad_cap_wptr        (t3_ad_cap_wptr   ),
        .i_ad_body_mid        (t3_ad_body_mid   ),
        .i_ad_body_tx_beat    (t3_ad_body_tx_beat),
        .i_ad_hdr_tx_beat     (t3_ad_hdr_tx_beat ),
        .i_ad_state           (t3_ad_state       ),
        .i_ad_pstep           (t3_ad_pstep       ),
        .i_ad_xsub            (t3_ad_xsub        ),
        .i_ad_cap_rdy         (t3_ad_cap_rdy     ),
        .i_ad_cap_pend        (t3_ad_cap_pend    ),
        .i_ep1_pkt_wr         (t3_ep1_pkt_wr     ),
        .i_ep1_rewind_ev      (t3_ep1_rewind_ev  ),
        .i_ep1_rewind_amt     (t3_ep1_rewind_amt ),
        .i_ep1_pkt_hiwater    (ep1_pkt_hiwater   ),
`ifdef T3_DIAG
`ifdef T3_DIAG_DIT
        .i_dit_xwr_acc        (t3_dit_xwr_acc       ),
        .i_dit_xwr_drop       (t3_dit_xwr_drop      ),
        .i_dit_pkt_wr_acc     (t3_dit_pkt_wr_acc    ),
        .i_dit_pkt_wr_full    (t3_dit_pkt_wr_full   ),
        .i_dit_mismatch       (t3_dit_mismatch      ),
        .i_dit_expected       (t3_dit_expected      ),
        .i_dit_actual         (t3_dit_actual        ),
        .i_dit_addr           (t3_dit_addr          ),
`endif
`endif
        .i_arm                (t3_arm      ),
        .i_arm_clear          (t3_arm_clear),
        .i_arm_ep             (t3_arm_ep   ),
        .i_arm_wd             (t3_arm_wd   ),
        .i_read               (t3_read     ),
        .i_latch              (t3_latch    ),
        .i_bank               (t3_bank     ),
        .i_word               (t3_word_sel ),
        .o_word               (t3_word     ),
        .o_armed              (t3_armed    ),
        .o_frozen             (t3_frozen   ),
        .o_trig_cause         (t3_trig_cause)
`ifdef T3_DIAG_V34
`ifdef T3_DIAG_DBG
       ,.i_t3d_dbg_rx_nak     (t3d_dbg_rx_nak     )
       ,.i_t3d_dbg_tx_nak     (t3d_dbg_tx_nak     )
       ,.i_t3d_dbg_tx_zlp     (t3d_dbg_tx_zlp     )
       ,.i_t3d_dbg_rx_failed  (t3d_dbg_rx_failed  )
       ,.i_t3d_dbg_tx_failed  (t3d_dbg_tx_failed  )
       ,.i_t3d_dbg_token_failed(t3d_dbg_token_failed)
       ,.i_t3d_dbg_token_valid(t3d_dbg_token_valid)
       ,.i_t3d_dbg_addr_mismatch(t3d_dbg_addr_mismatch)
       ,.i_t3d_dbg_endpt_val  (t3d_dbg_endpt_val  )
`endif
`ifdef T3_DIAG_HS
       ,.i_t3d_hs_en          (t3d_hs_en          )
       ,.i_t3d_hs_ctrl_wr     (t3d_hs_ctrl_wr     )
`endif
       ,.i_highspeed          (usb_highspeed      )
`endif
    );
`endif

    wire [13:0] sd_csr_adr;
    wire        sd_csr_we, sd_csr_re;
    wire [31:0] sd_csr_dat_w, sd_csr_dat_r;
    wire        sd_sink_valid, sd_sink_ready;
    wire [7:0]  sd_sink_data;
    wire        sd_source_valid, sd_source_ready;
    wire [7:0]  sd_source_data;

    litesdcard_adapter #(

        .P_TX_GONE_MAX (29'd240_000_000)
    ) u_litesdcard_adapter (
        .clk          (PHY_CLKOUT ),
        .rst          (RESET      ),
        .busreset     (usb_busreset),
        .ep_rx_dval   (ep1_rx_dval),
        .ep_rx_data   (ep1_rx_data),
        .ep_rx_rdy    (ep1_rx_rdy ),
        .ep_tx_dval   (ep1_tx_dval),
        .ep_tx_data   (ep1_tx_data),
        .ep_tx_full   (ep1_tx_pace),
        .sd_cd_n      (sd_cd_n    ),
        .csr_adr      (sd_csr_adr),
        .csr_we       (sd_csr_we  ),
        .csr_re       (sd_csr_re  ),
        .csr_dat_w    (sd_csr_dat_w),
        .csr_dat_r    (sd_csr_dat_r),
        .sink_valid   (sd_sink_valid),
        .sink_data    (sd_sink_data),
        .sink_ready   (sd_sink_ready),
        .source_valid (sd_source_valid),
        .source_data  (sd_source_data),
        .source_ready (sd_source_ready)
`ifdef T3_DIAG
       ,.o_dbg_fail_step   (t3_ad_fail_step  )
       ,.o_dbg_fail_status (t3_ad_fail_status)
       ,.o_dbg_cap_ovf     (t3_ad_cap_ovf    )
       ,.o_dbg_rd_data_ev  (t3_ad_rd_data_ev )
       ,.o_dbg_sticky      (t3_ad_sticky     )
       ,.o_dbg_src_beat    (t3_ad_src_beat   )
       ,.o_dbg_cap_beat    (t3_ad_cap_beat   )
       ,.o_dbg_cap_wptr    (t3_ad_cap_wptr   )
       ,.o_dbg_body_mid    (t3_ad_body_mid   )
       ,.o_dbg_body_tx_beat(t3_ad_body_tx_beat)
       ,.o_dbg_hdr_tx_beat (t3_ad_hdr_tx_beat )
       ,.o_dbg_state       (t3_ad_state       )
       ,.o_dbg_pstep       (t3_ad_pstep       )
       ,.o_dbg_xsub        (t3_ad_xsub        )
       ,.o_dbg_cap_rdy     (t3_ad_cap_rdy     )
       ,.o_dbg_cap_pend    (t3_ad_cap_pend    )
`endif
    );

    litesdcard_standalone u_litesdcard (
        .sys_clk      (PHY_CLKOUT),
        .sys_rst      (RESET | usb_busreset),
        .sd_clk       (sd_clk),
        .sd_cmd       (sd_cmd),
        .sd_data      ({sd_dat3, sd_dat2, sd_dat1, sd_dat0}),
        .sink_valid   (sd_sink_valid),
        .sink_data    (sd_sink_data),
        .sink_ready   (sd_sink_ready),
        .source_valid (sd_source_valid),
        .source_data  (sd_source_data),
        .source_ready (sd_source_ready),
        .csr_adr      (sd_csr_adr),
        .csr_re       (sd_csr_re),
        .csr_we       (sd_csr_we),
        .csr_dat_w    (sd_csr_dat_w),
        .csr_dat_r    (sd_csr_dat_r)
    );

    wire [7:0] inf_alter_i;
    assign inf_alter_i = 8'd0;

    usb_desc #(
        .SERIALSTR      ("SVC00001"      ),
        .SERIALSTR_LEN  (8               ),
        .VENDORSTR      ("Sipeed"        ),
        .VENDORSTR_LEN  (6               ),
        .PRODUCTSTR     ("USB2 SPIBridge"),
        .PRODUCTSTR_LEN (14              ),
        .VENDORID       (16'h359F        ),
        .PRODUCTID      (16'h2011        ),
        .VERSIONBCD     (16'h0100        ),
        .HSSUPPORT      (1               ),
        .SELFPOWERED    (0               )
    ) u_usb_desc (
        .CLK                    (PHY_CLKOUT          ),
        .RESET                  (RESET               ),
        .i_pid                  (16'd0               ),
        .i_vid                  (16'd0               ),
        .i_descrom_raddr        (DESCROM_RADDR       ),
        .o_descrom_rdat         (DESCROM_RDAT        ),
        .o_desc_dev_addr        (DESC_DEV_ADDR       ),
        .o_desc_dev_len         (DESC_DEV_LEN        ),
        .o_desc_qual_addr       (DESC_QUAL_ADDR      ),
        .o_desc_qual_len        (DESC_QUAL_LEN       ),
        .o_desc_fscfg_addr      (DESC_FSCFG_ADDR     ),
        .o_desc_fscfg_len       (DESC_FSCFG_LEN      ),
        .o_desc_hscfg_addr      (DESC_HSCFG_ADDR     ),
        .o_desc_hscfg_len       (DESC_HSCFG_LEN      ),
        .o_desc_oscfg_addr      (DESC_OSCFG_ADDR     ),
        .o_desc_bos_addr        (DESC_BOS_ADDR       ),
        .o_desc_bos_len         (DESC_BOS_LEN        ),
        .o_desc_strlang_addr    (DESC_STRLANG_ADDR   ),
        .o_desc_strvendor_addr  (DESC_STRVENDOR_ADDR ),
        .o_desc_strvendor_len   (DESC_STRVENDOR_LEN  ),
        .o_desc_strproduct_addr (DESC_STRPRODUCT_ADDR),
        .o_desc_strproduct_len  (DESC_STRPRODUCT_LEN ),
        .o_desc_strserial_addr  (DESC_STRSERIAL_ADDR ),
        .o_desc_strserial_len   (DESC_STRSERIAL_LEN  ),
        .o_descrom_have_strings (DESCROM_HAVE_STRINGS)
    );

    USB_Device_Controller_Top u_usb_device_controller_top (
        .clk_i                 (PHY_CLKOUT          ),
        .reset_i               (RESET               ),
        .usbrst_o              (usb_busreset        ),
        .highspeed_o           (usb_highspeed       ),
        .online_o              (usb_online          ),
        .txdat_i               (usb_txdat           ),
        .txval_i               (usb_txvalid         ),
        .txdat_len_i           (usb_txdat_len       ),
        .txcork_i              (usb_txcork          ),
        .txiso_pid_i           (4'b0011             ),
        .txpop_o               (usb_txpop           ),
        .txact_o               (usb_txact           ),
        .txpktfin_o            (usb_txpktfin        ),
        .rxdat_o               (usb_rxdat           ),
        .rxval_o               (usb_rxval           ),
        .rxact_o               (usb_rxact           ),
        .rxrdy_i               (usb_rxrdy           ),
        .rxpktval_o            (usb_rxpktval        ),
        .setup_o               (setup_active        ),
        .endpt_o               (endpt_sel           ),
        .inf_alter_i           (inf_alter_i         ),
        .descrom_rdata_i       (DESCROM_RDAT        ),
        .descrom_raddr_o       (DESCROM_RADDR       ),
        .desc_dev_addr_i       (DESC_DEV_ADDR       ),
        .desc_dev_len_i        (DESC_DEV_LEN        ),
        .desc_qual_addr_i      (DESC_QUAL_ADDR      ),
        .desc_qual_len_i       (DESC_QUAL_LEN       ),
        .desc_fscfg_addr_i     (DESC_FSCFG_ADDR     ),
        .desc_fscfg_len_i      (DESC_FSCFG_LEN      ),
        .desc_hscfg_addr_i     (DESC_HSCFG_ADDR     ),
        .desc_hscfg_len_i      (DESC_HSCFG_LEN      ),
        .desc_oscfg_addr_i     (DESC_OSCFG_ADDR     ),
        .desc_bos_addr_i       (DESC_BOS_ADDR       ),
        .desc_bos_len_i        (DESC_BOS_LEN        ),
        .desc_hidrpt_addr_i    (16'd0               ),
        .desc_hidrpt_len_i     (16'd0               ),
        .desc_strlang_addr_i   (DESC_STRLANG_ADDR   ),
        .desc_strvendor_addr_i (DESC_STRVENDOR_ADDR ),
        .desc_strvendor_len_i  (DESC_STRVENDOR_LEN  ),
        .desc_strproduct_addr_i(DESC_STRPRODUCT_ADDR),
        .desc_strproduct_len_i (DESC_STRPRODUCT_LEN ),
        .desc_strserial_addr_i (DESC_STRSERIAL_ADDR ),
        .desc_strserial_len_i  (DESC_STRSERIAL_LEN  ),
        .desc_have_strings_i   (DESCROM_HAVE_STRINGS),
        .utmi_dataout_o        (PHY_DATAOUT         ),
        .utmi_txvalid_o        (PHY_TXVALID         ),
        .utmi_txready_i        (PHY_TXREADY         ),
        .utmi_datain_i         (PHY_DATAIN          ),
        .utmi_rxactive_i       (PHY_RXACTIVE        ),
        .utmi_rxvalid_i        (PHY_RXVALID         ),
        .utmi_rxerror_i        (PHY_RXERROR         ),
        .utmi_linestate_i      (PHY_LINESTATE       ),
        .utmi_opmode_o         (PHY_OPMODE          ),
        .utmi_xcvrselect_o     (PHY_XCVRSELECT      ),
        .utmi_termselect_o     (PHY_TERMSELECT      ),
        .utmi_reset_o          (PHY_RESET           )
`ifdef T3_DIAG
`ifdef T3_DIAG_V34
`ifdef T3_DIAG_DBG
       ,.dbg_rx_nak_o          (t3d_dbg_rx_nak  )
       ,.dbg_tx_nak_o          (t3d_dbg_tx_nak  )
       ,.dbg_tx_zlp_o          (t3d_dbg_tx_zlp  )
       ,.dbg_rx_failed_o       (t3d_dbg_rx_failed)
       ,.dbg_tx_failed_o       (t3d_dbg_tx_failed)
       ,.dbg_token_failed_o    (t3d_dbg_token_failed)
       ,.dbg_token_valid_o     (t3d_dbg_token_valid )
       ,.dbg_addr_mismatch_o   (t3d_dbg_addr_mismatch)
       ,.dbg_endpt_val_o       (t3d_dbg_endpt_val)
`endif
`ifdef T3_DIAG_HS
       ,.highspeed_en_i        (t3d_hs_en       )
`endif
`endif
`endif
    );

    USB2_0_SoftPHY_Top u_USB_SoftPHY_Top (
        .clk_i            (PHY_CLKOUT     ),
        .rst_i            (PHY_RESET      ),
        .fclk_i           (fclk_960M      ),
        .pll_locked_i     (pll_locked     ),
        .utmi_data_out_i  (PHY_DATAOUT    ),
        .utmi_txvalid_i   (PHY_TXVALID    ),
        .utmi_op_mode_i   (PHY_OPMODE     ),
        .utmi_xcvrselect_i(PHY_XCVRSELECT ),
        .utmi_termselect_i(PHY_TERMSELECT ),
        .utmi_data_in_o   (PHY_DATAIN     ),
        .utmi_txready_o   (PHY_TXREADY    ),
        .utmi_rxvalid_o   (PHY_RXVALID    ),
        .utmi_rxactive_o  (PHY_RXACTIVE   ),
        .utmi_rxerror_o   (PHY_RXERROR    ),
        .utmi_linestate_o (PHY_LINESTATE  ),
        .usb_dxp_io       (usb_dxp_io     ),
        .usb_dxn_io       (usb_dxn_io     ),
        .usb_rxdp_i       (usb_rxdp_i     ),
        .usb_rxdn_i       (usb_rxdn_i     ),
        .usb_pullup_en_o  (usb_pullup_en_o),
        .usb_term_dp_io   (usb_term_dp_io ),
        .usb_term_dn_io   (usb_term_dn_io )
    );

    assign LED[0] = ~pll_locked;
    assign LED[1] = ~usb_highspeed;
    assign LED[2] = ~usb_online;

    reg [22:0] act1, act2, act15;
    always @(posedge PHY_CLKOUT or posedge RESET) begin
        if (RESET) begin
            act1  <= 23'd0;
            act2  <= 23'd0;
            act15 <= 23'd0;
        end else begin
            act1  <= (ep1_rx_dval  | ep1_tx_dval ) ? 23'h7FFFFF :
                     (act1  != 23'd0 ? act1  - 1'b1 : 23'd0);
            act2  <= (ep2_rx_dval  | ep2_tx_dval ) ? 23'h7FFFFF :
                     (act2  != 23'd0 ? act2  - 1'b1 : 23'd0);
            act15 <= (ep15_rx_dval | ep15_tx_dval) ? 23'h7FFFFF :
                     (act15 != 23'd0 ? act15 - 1'b1 : 23'd0);
        end
    end
    assign LED[3] = ~(act1  != 23'd0);
    assign LED[4] = ~(act2  != 23'd0);
    assign LED[5] = ~(act15 != 23'd0);

    assign led_ready = 1'b0;
    reg [24:0] blink_cnt;
    always @(posedge PHY_CLKOUT or posedge RESET) begin
        if (RESET) blink_cnt <= 25'd0;
        else       blink_cnt <= blink_cnt + 1'b1;
    end
    assign led_done = blink_cnt[24];

endmodule
