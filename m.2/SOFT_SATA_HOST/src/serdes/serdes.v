//Copyright (C)2014-2026 Gowin Semiconductor Corporation.
//All rights reserved.
//File Title: IP file
//Tool Version: V1.9.12.04 (64-bit)
//IP Version: 1.0
//Part Number: GW5AST-LV138FPG676AC1/I0
//Device: GW5AST-138
//Device Version: B
//Created Time: Fri Nov  6 02:03:16 2026

module SerDes_Top (Customized_PHY_Top_q1_ln2_rx_pcs_clkout_o, Customized_PHY_Top_q1_ln2_rx_data_o, Customized_PHY_Top_q1_ln2_rx_fifo_rdusewd_o, Customized_PHY_Top_q1_ln2_rx_fifo_aempty_o, Customized_PHY_Top_q1_ln2_rx_fifo_empty_o, Customized_PHY_Top_q1_ln2_rx_valid_o, Customized_PHY_Top_q1_ln2_tx_pcs_clkout_o, Customized_PHY_Top_q1_ln2_tx_fifo_wrusewd_o, Customized_PHY_Top_q1_ln2_tx_fifo_afull_o, Customized_PHY_Top_q1_ln2_tx_fifo_full_o, Customized_PHY_Top_q1_ln2_refclk_o, Customized_PHY_Top_q1_ln2_signal_detect_o, Customized_PHY_Top_q1_ln2_rx_cdr_lock_o, Customized_PHY_Top_q1_ln2_pll_lock_o, Customized_PHY_Top_q1_ln2_k_lock_o, Customized_PHY_Top_q1_ln2_word_align_link_o, Customized_PHY_Top_q1_ln2_ready_o, Customized_PHY_Top_q1_ln3_rx_pcs_clkout_o, Customized_PHY_Top_q1_ln3_rx_data_o, Customized_PHY_Top_q1_ln3_rx_fifo_rdusewd_o, Customized_PHY_Top_q1_ln3_rx_fifo_aempty_o, Customized_PHY_Top_q1_ln3_rx_fifo_empty_o, Customized_PHY_Top_q1_ln3_rx_valid_o, Customized_PHY_Top_q1_ln3_tx_pcs_clkout_o, Customized_PHY_Top_q1_ln3_tx_fifo_wrusewd_o, Customized_PHY_Top_q1_ln3_tx_fifo_afull_o, Customized_PHY_Top_q1_ln3_tx_fifo_full_o, Customized_PHY_Top_q1_ln3_refclk_o, Customized_PHY_Top_q1_ln3_signal_detect_o, Customized_PHY_Top_q1_ln3_rx_cdr_lock_o, Customized_PHY_Top_q1_ln3_pll_lock_o, Customized_PHY_Top_q1_ln3_k_lock_o, Customized_PHY_Top_q1_ln3_word_align_link_o, Customized_PHY_Top_q1_ln3_ready_o, Customized_PHY_Top_drp_clk_o, Customized_PHY_Top_drp_ready_o, Customized_PHY_Top_drp_rdvld_o, Customized_PHY_Top_drp_rddata_o, Customized_PHY_Top_drp_resp_o, Customized_PHY_Q1L1_q1_ln1_rx_pcs_clkout_o, Customized_PHY_Q1L1_q1_ln1_rx_data_o, Customized_PHY_Q1L1_q1_ln1_rx_fifo_rdusewd_o, Customized_PHY_Q1L1_q1_ln1_rx_fifo_aempty_o, Customized_PHY_Q1L1_q1_ln1_rx_fifo_empty_o, Customized_PHY_Q1L1_q1_ln1_rx_valid_o, Customized_PHY_Q1L1_q1_ln1_tx_pcs_clkout_o, Customized_PHY_Q1L1_q1_ln1_tx_fifo_wrusewd_o, Customized_PHY_Q1L1_q1_ln1_tx_fifo_afull_o, Customized_PHY_Q1L1_q1_ln1_tx_fifo_full_o, Customized_PHY_Q1L1_q1_ln1_refclk_o, Customized_PHY_Q1L1_q1_ln1_signal_detect_o, Customized_PHY_Q1L1_q1_ln1_rx_cdr_lock_o, Customized_PHY_Q1L1_q1_ln1_pll_lock_o, Customized_PHY_Q1L1_q1_ln1_k_lock_o, Customized_PHY_Q1L1_q1_ln1_word_align_link_o, Customized_PHY_Q1L1_q1_ln1_ready_o, Customized_PHY_Q1L1_drp_clk_o, Customized_PHY_Q1L1_drp_ready_o, Customized_PHY_Q1L1_drp_rdvld_o, Customized_PHY_Q1L1_drp_rddata_o, Customized_PHY_Q1L1_drp_resp_o, por_n_i, Customized_PHY_Top_q1_ln2_rx_clk_i, Customized_PHY_Top_q1_ln2_rx_fifo_rden_i, Customized_PHY_Top_q1_ln2_tx_clk_i, Customized_PHY_Top_q1_ln2_tx_data_i, Customized_PHY_Top_q1_ln2_tx_fifo_wren_i, Customized_PHY_Top_q1_ln2_pma_rstn_i, Customized_PHY_Top_q1_ln2_pcs_rx_rst_i, Customized_PHY_Top_q1_ln2_pcs_tx_rst_i, Customized_PHY_Top_q1_ln2_cc_clk_i, Customized_PHY_Top_q1_ln3_rx_clk_i, Customized_PHY_Top_q1_ln3_rx_fifo_rden_i, Customized_PHY_Top_q1_ln3_tx_clk_i, Customized_PHY_Top_q1_ln3_tx_data_i, Customized_PHY_Top_q1_ln3_tx_fifo_wren_i, Customized_PHY_Top_q1_ln3_pma_rstn_i, Customized_PHY_Top_q1_ln3_pcs_rx_rst_i, Customized_PHY_Top_q1_ln3_pcs_tx_rst_i, Customized_PHY_Top_q1_ln3_cc_clk_i, Customized_PHY_Top_drp_addr_i, Customized_PHY_Top_drp_wren_i, Customized_PHY_Top_drp_wrdata_i, Customized_PHY_Top_drp_strb_i, Customized_PHY_Top_drp_rden_i, Customized_PHY_Q1L1_q1_ln1_rx_clk_i, Customized_PHY_Q1L1_q1_ln1_rx_fifo_rden_i, Customized_PHY_Q1L1_q1_ln1_tx_clk_i, Customized_PHY_Q1L1_q1_ln1_tx_data_i, Customized_PHY_Q1L1_q1_ln1_tx_fifo_wren_i, Customized_PHY_Q1L1_q1_ln1_pma_rstn_i, Customized_PHY_Q1L1_q1_ln1_pcs_rx_rst_i, Customized_PHY_Q1L1_q1_ln1_pcs_tx_rst_i, Customized_PHY_Q1L1_q1_ln1_cc_clk_i, Customized_PHY_Q1L1_drp_addr_i, Customized_PHY_Q1L1_drp_wren_i, Customized_PHY_Q1L1_drp_wrdata_i, Customized_PHY_Q1L1_drp_strb_i, Customized_PHY_Q1L1_drp_rden_i, fabric_clk_life_div, fast_eidle_req, fast_eidle_addr, fast_eidle_wdata, fast_eidle_strb, fast_eidle_ready, fast_eidle_busy, fabric_ln1_ctrl_i, upar_clk_fabric_i);

output Customized_PHY_Top_q1_ln2_rx_pcs_clkout_o;
output [87:0] Customized_PHY_Top_q1_ln2_rx_data_o;
output [4:0] Customized_PHY_Top_q1_ln2_rx_fifo_rdusewd_o;
output Customized_PHY_Top_q1_ln2_rx_fifo_aempty_o;
output Customized_PHY_Top_q1_ln2_rx_fifo_empty_o;
output Customized_PHY_Top_q1_ln2_rx_valid_o;
output Customized_PHY_Top_q1_ln2_tx_pcs_clkout_o;
output [4:0] Customized_PHY_Top_q1_ln2_tx_fifo_wrusewd_o;
output Customized_PHY_Top_q1_ln2_tx_fifo_afull_o;
output Customized_PHY_Top_q1_ln2_tx_fifo_full_o;
output Customized_PHY_Top_q1_ln2_refclk_o;
output Customized_PHY_Top_q1_ln2_signal_detect_o;
output Customized_PHY_Top_q1_ln2_rx_cdr_lock_o;
output Customized_PHY_Top_q1_ln2_pll_lock_o;
output Customized_PHY_Top_q1_ln2_k_lock_o;
output Customized_PHY_Top_q1_ln2_word_align_link_o;
output Customized_PHY_Top_q1_ln2_ready_o;
output Customized_PHY_Top_q1_ln3_rx_pcs_clkout_o;
output [87:0] Customized_PHY_Top_q1_ln3_rx_data_o;
output [4:0] Customized_PHY_Top_q1_ln3_rx_fifo_rdusewd_o;
output Customized_PHY_Top_q1_ln3_rx_fifo_aempty_o;
output Customized_PHY_Top_q1_ln3_rx_fifo_empty_o;
output Customized_PHY_Top_q1_ln3_rx_valid_o;
output Customized_PHY_Top_q1_ln3_tx_pcs_clkout_o;
output [4:0] Customized_PHY_Top_q1_ln3_tx_fifo_wrusewd_o;
output Customized_PHY_Top_q1_ln3_tx_fifo_afull_o;
output Customized_PHY_Top_q1_ln3_tx_fifo_full_o;
output Customized_PHY_Top_q1_ln3_refclk_o;
output Customized_PHY_Top_q1_ln3_signal_detect_o;
output Customized_PHY_Top_q1_ln3_rx_cdr_lock_o;
output Customized_PHY_Top_q1_ln3_pll_lock_o;
output Customized_PHY_Top_q1_ln3_k_lock_o;
output Customized_PHY_Top_q1_ln3_word_align_link_o;
output Customized_PHY_Top_q1_ln3_ready_o;
output Customized_PHY_Top_drp_clk_o;
output Customized_PHY_Top_drp_ready_o;
output Customized_PHY_Top_drp_rdvld_o;
output [31:0] Customized_PHY_Top_drp_rddata_o;
output Customized_PHY_Top_drp_resp_o;
output Customized_PHY_Q1L1_q1_ln1_rx_pcs_clkout_o;
output [87:0] Customized_PHY_Q1L1_q1_ln1_rx_data_o;
output [4:0] Customized_PHY_Q1L1_q1_ln1_rx_fifo_rdusewd_o;
output Customized_PHY_Q1L1_q1_ln1_rx_fifo_aempty_o;
output Customized_PHY_Q1L1_q1_ln1_rx_fifo_empty_o;
output Customized_PHY_Q1L1_q1_ln1_rx_valid_o;
output Customized_PHY_Q1L1_q1_ln1_tx_pcs_clkout_o;
output [4:0] Customized_PHY_Q1L1_q1_ln1_tx_fifo_wrusewd_o;
output Customized_PHY_Q1L1_q1_ln1_tx_fifo_afull_o;
output Customized_PHY_Q1L1_q1_ln1_tx_fifo_full_o;
output Customized_PHY_Q1L1_q1_ln1_refclk_o;
output Customized_PHY_Q1L1_q1_ln1_signal_detect_o;
output Customized_PHY_Q1L1_q1_ln1_rx_cdr_lock_o;
output Customized_PHY_Q1L1_q1_ln1_pll_lock_o;
output Customized_PHY_Q1L1_q1_ln1_k_lock_o;
output Customized_PHY_Q1L1_q1_ln1_word_align_link_o;
output Customized_PHY_Q1L1_q1_ln1_ready_o;
output Customized_PHY_Q1L1_drp_clk_o;
output Customized_PHY_Q1L1_drp_ready_o;
output Customized_PHY_Q1L1_drp_rdvld_o;
output [31:0] Customized_PHY_Q1L1_drp_rddata_o;
output Customized_PHY_Q1L1_drp_resp_o;
input por_n_i;
input Customized_PHY_Top_q1_ln2_rx_clk_i;
input Customized_PHY_Top_q1_ln2_rx_fifo_rden_i;
input Customized_PHY_Top_q1_ln2_tx_clk_i;
input [79:0] Customized_PHY_Top_q1_ln2_tx_data_i;
input Customized_PHY_Top_q1_ln2_tx_fifo_wren_i;
input Customized_PHY_Top_q1_ln2_pma_rstn_i;
input Customized_PHY_Top_q1_ln2_pcs_rx_rst_i;
input Customized_PHY_Top_q1_ln2_pcs_tx_rst_i;
input Customized_PHY_Top_q1_ln2_cc_clk_i;
input Customized_PHY_Top_q1_ln3_rx_clk_i;
input Customized_PHY_Top_q1_ln3_rx_fifo_rden_i;
input Customized_PHY_Top_q1_ln3_tx_clk_i;
input [79:0] Customized_PHY_Top_q1_ln3_tx_data_i;
input Customized_PHY_Top_q1_ln3_tx_fifo_wren_i;
input Customized_PHY_Top_q1_ln3_pma_rstn_i;
input Customized_PHY_Top_q1_ln3_pcs_rx_rst_i;
input Customized_PHY_Top_q1_ln3_pcs_tx_rst_i;
input Customized_PHY_Top_q1_ln3_cc_clk_i;
input [23:0] Customized_PHY_Top_drp_addr_i;
input Customized_PHY_Top_drp_wren_i;
input [31:0] Customized_PHY_Top_drp_wrdata_i;
input [7:0] Customized_PHY_Top_drp_strb_i;
input Customized_PHY_Top_drp_rden_i;
input Customized_PHY_Q1L1_q1_ln1_rx_clk_i;
input Customized_PHY_Q1L1_q1_ln1_rx_fifo_rden_i;
input Customized_PHY_Q1L1_q1_ln1_tx_clk_i;
input [79:0] Customized_PHY_Q1L1_q1_ln1_tx_data_i;
input Customized_PHY_Q1L1_q1_ln1_tx_fifo_wren_i;
input Customized_PHY_Q1L1_q1_ln1_pma_rstn_i;
input Customized_PHY_Q1L1_q1_ln1_pcs_rx_rst_i;
input Customized_PHY_Q1L1_q1_ln1_pcs_tx_rst_i;
input Customized_PHY_Q1L1_q1_ln1_cc_clk_i;
input [23:0] Customized_PHY_Q1L1_drp_addr_i;
input Customized_PHY_Q1L1_drp_wren_i;
input [31:0] Customized_PHY_Q1L1_drp_wrdata_i;
input [7:0] Customized_PHY_Q1L1_drp_strb_i;
input Customized_PHY_Q1L1_drp_rden_i;
input [1:0] fabric_clk_life_div;
input fast_eidle_req;
input [1:0] fabric_ln1_ctrl_i; // CTRL_I eidle: 11 normal, 00 eidle (SFP1 LN1)
input upar_clk_fabric_i; // UPAR clock from fabric (oob_clk 125M)
input [23:0] fast_eidle_addr;
input [31:0] fast_eidle_wdata;
input [7:0] fast_eidle_strb;
output fast_eidle_ready;
output fast_eidle_busy;

wire q1_fabric_ln1_rstn_i;
wire q1_fabric_ln2_rstn_i;
wire q1_fabric_ln3_rstn_i;
wire [79:0] q1_fabric_ln1_txdata_i;
wire [79:0] q1_fabric_ln2_txdata_i;
wire [79:0] q1_fabric_ln3_txdata_i;
wire q1_lane1_pcs_rx_rst;
wire q1_lane2_pcs_rx_rst;
wire q1_lane3_pcs_rx_rst;
wire q1_lane1_chbond_start;
wire q1_lane2_chbond_start;
wire q1_lane3_chbond_start;
wire q1_lane1_pcs_tx_rst;
wire q1_lane2_pcs_tx_rst;
wire q1_lane3_pcs_tx_rst;
wire q1_lane1_fabric_rx_clk;
wire q1_lane2_fabric_rx_clk;
wire q1_lane3_fabric_rx_clk;
wire q1_lane1_fabric_c2i_clk;
wire q1_lane2_fabric_c2i_clk;
wire q1_lane3_fabric_c2i_clk;
wire q1_lane1_fabric_tx_clk;
wire q1_lane2_fabric_tx_clk;
wire q1_lane3_fabric_tx_clk;
wire q1_lane1_rx_if_fifo_rden;
wire q1_lane2_rx_if_fifo_rden;
wire q1_lane3_rx_if_fifo_rden;
wire q1_fabric_ln1_tx_vld_in;
wire q1_fabric_ln2_tx_vld_in;
wire q1_fabric_ln3_tx_vld_in;
wire q1_fabric_cm_life_clk_o;
wire ahb_rstn_o;
wire quad_cfg_test_dec_en;
wire [91:0] q1_inet_q0_q1;
wire [531:0] q1_inet_q_pmac;
wire [227:0] q1_inet_q_test;
wire [420:0] q1_inet_q_upar;
wire q1_ln0_txm_o;
wire q1_ln0_txp_o;
wire q1_ln1_txm_o;
wire q1_ln1_txp_o;
wire q1_ln2_txm_o;
wire q1_ln2_txp_o;
wire q1_ln3_txm_o;
wire q1_ln3_txp_o;
wire q1_fabric_ln0_rxdet_result;
wire q1_fabric_ln1_rxdet_result;
wire q1_fabric_ln2_rxdet_result;
wire q1_fabric_ln3_rxdet_result;
wire q1_fabric_pma_cm0_dr_refclk_det_o;
wire q1_fabric_pma_cm1_dr_refclk_det_o;
wire q1_fabric_cm1_life_clk_o;
wire q1_fabric_cmu1_ck_ref_o;
wire q1_fabric_cmu1_ok_o;
wire q1_fabric_cmu1_refclk_gate_ack_o;
wire q1_fabric_cmu_ck_ref_o;
wire q1_fabric_cmu_ok_o;
wire q1_fabric_cmu_refclk_gate_ack_o;
wire q1_fabric_lane0_cmu_ck_ref_o;
wire q1_fabric_lane1_cmu_ck_ref_o;
wire q1_fabric_lane2_cmu_ck_ref_o;
wire q1_fabric_lane3_cmu_ck_ref_o;
wire [5:0] q1_fabric_ln0_astat_o;
wire q1_fabric_ln0_burn_in_toggle_o;
wire q1_fabric_ln0_pma_rx_lock_o;
wire [87:0] q1_fabric_ln0_rxdata_o;
wire [12:0] q1_fabric_ln0_stat_o;
wire [5:0] q1_fabric_ln1_astat_o;
wire q1_fabric_ln1_burn_in_toggle_o;
wire q1_fabric_ln1_pma_rx_lock_o;
wire [87:0] q1_fabric_ln1_rxdata_o;
wire [12:0] q1_fabric_ln1_stat_o;
wire [5:0] q1_fabric_ln2_astat_o;
wire q1_fabric_ln2_burn_in_toggle_o;
wire q1_fabric_ln2_pma_rx_lock_o;
wire [87:0] q1_fabric_ln2_rxdata_o;
wire [12:0] q1_fabric_ln2_stat_o;
wire [5:0] q1_fabric_ln3_astat_o;
wire q1_fabric_ln3_burn_in_toggle_o;
wire q1_fabric_ln3_pma_rx_lock_o;
wire [87:0] q1_fabric_ln3_rxdata_o;
wire [12:0] q1_fabric_ln3_stat_o;
wire q1_fabric_refclk_gate_ack_o;
wire q1_lane0_align_link;
wire q1_lane1_align_link;
wire q1_lane2_align_link;
wire q1_lane3_align_link;
wire q1_lane0_k_lock;
wire q1_lane1_k_lock;
wire q1_lane2_k_lock;
wire q1_lane3_k_lock;
wire [1:0] q1_lane0_disp_err_o;
wire [1:0] q1_lane1_disp_err_o;
wire [1:0] q1_lane2_disp_err_o;
wire [1:0] q1_lane3_disp_err_o;
wire [1:0] q1_lane0_dec_err_o;
wire [1:0] q1_lane1_dec_err_o;
wire [1:0] q1_lane2_dec_err_o;
wire [1:0] q1_lane3_dec_err_o;
wire [1:0] q1_lane0_cur_disp_o;
wire [1:0] q1_lane1_cur_disp_o;
wire [1:0] q1_lane2_cur_disp_o;
wire [1:0] q1_lane3_cur_disp_o;
wire q1_lane0_pcs_rx_o_fabric_clk;
wire q1_lane1_pcs_rx_o_fabric_clk;
wire q1_lane2_pcs_rx_o_fabric_clk;
wire q1_lane3_pcs_rx_o_fabric_clk;
wire q1_lane0_pcs_tx_o_fabric_clk;
wire q1_lane1_pcs_tx_o_fabric_clk;
wire q1_lane2_pcs_tx_o_fabric_clk;
wire q1_lane3_pcs_tx_o_fabric_clk;
wire q1_fabric_cmu0_clk;
wire q1_fabric_cmu1_clk;
wire q1_fabric_quad_clk_rx;
wire [4:0] q1_lane0_rx_if_fifo_rdusewd;
wire [4:0] q1_lane1_rx_if_fifo_rdusewd;
wire [4:0] q1_lane2_rx_if_fifo_rdusewd;
wire [4:0] q1_lane3_rx_if_fifo_rdusewd;
wire q1_lane0_rx_if_fifo_aempty;
wire q1_lane1_rx_if_fifo_aempty;
wire q1_lane2_rx_if_fifo_aempty;
wire q1_lane3_rx_if_fifo_aempty;
wire q1_lane0_rx_if_fifo_empty;
wire q1_lane1_rx_if_fifo_empty;
wire q1_lane2_rx_if_fifo_empty;
wire q1_lane3_rx_if_fifo_empty;
wire [4:0] q1_lane0_tx_if_fifo_wrusewd;
wire q1_lane0_tx_if_fifo_afull;
wire q1_lane0_tx_if_fifo_full;
wire [4:0] q1_lane1_tx_if_fifo_wrusewd;
wire q1_lane1_tx_if_fifo_afull;
wire q1_lane1_tx_if_fifo_full;
wire [4:0] q1_lane2_tx_if_fifo_wrusewd;
wire q1_lane2_tx_if_fifo_afull;
wire q1_lane2_tx_if_fifo_full;
wire [4:0] q1_lane3_tx_if_fifo_wrusewd;
wire q1_lane3_tx_if_fifo_afull;
wire q1_lane3_tx_if_fifo_full;
wire q1_fabric_clk_mon_o;
wire q1_fabric_gearfifo_err_rpt;
wire q1_fabric_ln0_rx_vld_out;
wire q1_fabric_ln0_rxelecidle_o;
wire q1_fabric_ln0_rxelecidle_o_h;
wire [12:0] q1_fabric_ln0_stat_o_h;
wire q1_fabric_ln1_rx_vld_out;
wire q1_fabric_ln1_rxelecidle_o;
wire q1_fabric_ln1_rxelecidle_o_h;
wire [12:0] q1_fabric_ln1_stat_o_h;
wire q1_fabric_ln2_rx_vld_out;
wire q1_fabric_ln2_rxelecidle_o;
wire q1_fabric_ln2_rxelecidle_o_h;
wire [12:0] q1_fabric_ln2_stat_o_h;
wire q1_fabric_ln3_rx_vld_out;
wire q1_fabric_ln3_rxelecidle_o;
wire q1_fabric_ln3_rxelecidle_o_h;
wire [12:0] q1_fabric_ln3_stat_o_h;
wire q1_fabric_lane0_cmu_ok_o;
wire q1_fabric_lane1_cmu_ok_o;
wire q1_fabric_lane2_cmu_ok_o;
wire q1_fabric_lane3_cmu_ok_o;
wire upar_rst;
wire upar_wren_s;
wire [23:0] upar_addr_s;
wire [31:0] upar_wrdata_s;
wire upar_rden_s;
wire [7:0] upar_strb_s;
wire upar_bus_width_s;
wire arb_upar_wren_s;
wire arb_upar_rden_s;
wire [23:0] arb_upar_addr_s;
wire [31:0] arb_upar_wrdata_s;
wire [7:0] arb_upar_strb_s;
wire arb_upar_ready;
wire [5466:0] inet_upar_pmac;
wire [420:0] inet_upar_q0;
wire [420:0] inet_upar_q1;
wire [1328:0] inet_upar_test;
wire csr_tdo;
wire [31:0] upar_rddata_s;
wire upar_rdvld_s;
wire upar_ready_s;
wire spi_miso;
wire ahb_clk_o;
wire tl_clkp_i;
wire [167:120] upar_arbiter_wrap_SerDes_Top_inst_drp_addr_i;
wire [6:5] upar_arbiter_wrap_SerDes_Top_inst_drp_wren_i;
wire [223:160] upar_arbiter_wrap_SerDes_Top_inst_drp_wrdata_i;
wire [55:40] upar_arbiter_wrap_SerDes_Top_inst_drp_strb_i;
wire [6:5] upar_arbiter_wrap_SerDes_Top_inst_drp_rden_i;
wire [7:0] upar_arbiter_wrap_SerDes_Top_inst_drp_clk_o;
wire [7:0] upar_arbiter_wrap_SerDes_Top_inst_drp_ready_o;
wire [7:0] upar_arbiter_wrap_SerDes_Top_inst_drp_rdvld_o;
wire [255:0] upar_arbiter_wrap_SerDes_Top_inst_drp_rddata_o;
wire [7:0] upar_arbiter_wrap_SerDes_Top_inst_drp_resp_o;
wire gw_vcc;
wire gw_gnd;




assign gw_vcc = 1'b1;
assign gw_gnd = 1'b0;

GTR12_QUAD gtr12_quad_inst1 (
    .LN0_TXM_O(q1_ln0_txm_o),
    .LN0_TXP_O(q1_ln0_txp_o),
    .LN1_TXM_O(q1_ln1_txm_o),
    .LN1_TXP_O(q1_ln1_txp_o),
    .LN2_TXM_O(q1_ln2_txm_o),
    .LN2_TXP_O(q1_ln2_txp_o),
    .LN3_TXM_O(q1_ln3_txm_o),
    .LN3_TXP_O(q1_ln3_txp_o),
    .FABRIC_LN0_RXDET_RESULT(q1_fabric_ln0_rxdet_result),
    .FABRIC_LN1_RXDET_RESULT(q1_fabric_ln1_rxdet_result),
    .FABRIC_LN2_RXDET_RESULT(q1_fabric_ln2_rxdet_result),
    .FABRIC_LN3_RXDET_RESULT(q1_fabric_ln3_rxdet_result),
    .FABRIC_PMA_CM0_DR_REFCLK_DET_O(q1_fabric_pma_cm0_dr_refclk_det_o),
    .FABRIC_PMA_CM1_DR_REFCLK_DET_O(q1_fabric_pma_cm1_dr_refclk_det_o),
    .FABRIC_CM1_LIFE_CLK_O(q1_fabric_cm1_life_clk_o),
    .FABRIC_CM_LIFE_CLK_O(q1_fabric_cm_life_clk_o),
    .FABRIC_CMU1_CK_REF_O(q1_fabric_cmu1_ck_ref_o),
    .FABRIC_CMU1_OK_O(q1_fabric_cmu1_ok_o),
    .FABRIC_CMU1_REFCLK_GATE_ACK_O(q1_fabric_cmu1_refclk_gate_ack_o),
    .FABRIC_CMU_CK_REF_O(q1_fabric_cmu_ck_ref_o),
    .FABRIC_CMU_OK_O(q1_fabric_cmu_ok_o),
    .FABRIC_CMU_REFCLK_GATE_ACK_O(q1_fabric_cmu_refclk_gate_ack_o),
    .FABRIC_LANE0_CMU_CK_REF_O(q1_fabric_lane0_cmu_ck_ref_o),
    .FABRIC_LANE1_CMU_CK_REF_O(q1_fabric_lane1_cmu_ck_ref_o),
    .FABRIC_LANE2_CMU_CK_REF_O(q1_fabric_lane2_cmu_ck_ref_o),
    .FABRIC_LANE3_CMU_CK_REF_O(q1_fabric_lane3_cmu_ck_ref_o),
    .FABRIC_LN0_ASTAT_O(q1_fabric_ln0_astat_o),
    .FABRIC_LN0_BURN_IN_TOGGLE_O(q1_fabric_ln0_burn_in_toggle_o),
    .FABRIC_LN0_PMA_RX_LOCK_O(q1_fabric_ln0_pma_rx_lock_o),
    .FABRIC_LN0_RXDATA_O(q1_fabric_ln0_rxdata_o),
    .FABRIC_LN0_STAT_O(q1_fabric_ln0_stat_o),
    .FABRIC_LN1_ASTAT_O(q1_fabric_ln1_astat_o),
    .FABRIC_LN1_BURN_IN_TOGGLE_O(q1_fabric_ln1_burn_in_toggle_o),
    .FABRIC_LN1_PMA_RX_LOCK_O(q1_fabric_ln1_pma_rx_lock_o),
    .FABRIC_LN1_RXDATA_O(q1_fabric_ln1_rxdata_o),
    .FABRIC_LN1_STAT_O(q1_fabric_ln1_stat_o),
    .FABRIC_LN2_ASTAT_O(q1_fabric_ln2_astat_o),
    .FABRIC_LN2_BURN_IN_TOGGLE_O(q1_fabric_ln2_burn_in_toggle_o),
    .FABRIC_LN2_PMA_RX_LOCK_O(q1_fabric_ln2_pma_rx_lock_o),
    .FABRIC_LN2_RXDATA_O(q1_fabric_ln2_rxdata_o),
    .FABRIC_LN2_STAT_O(q1_fabric_ln2_stat_o),
    .FABRIC_LN3_ASTAT_O(q1_fabric_ln3_astat_o),
    .FABRIC_LN3_BURN_IN_TOGGLE_O(q1_fabric_ln3_burn_in_toggle_o),
    .FABRIC_LN3_PMA_RX_LOCK_O(q1_fabric_ln3_pma_rx_lock_o),
    .FABRIC_LN3_RXDATA_O(q1_fabric_ln3_rxdata_o),
    .FABRIC_LN3_STAT_O(q1_fabric_ln3_stat_o),
    .FABRIC_REFCLK_GATE_ACK_O(q1_fabric_refclk_gate_ack_o),
    .LANE0_ALIGN_LINK(q1_lane0_align_link),
    .LANE1_ALIGN_LINK(q1_lane1_align_link),
    .LANE2_ALIGN_LINK(q1_lane2_align_link),
    .LANE3_ALIGN_LINK(q1_lane3_align_link),
    .LANE0_K_LOCK(q1_lane0_k_lock),
    .LANE1_K_LOCK(q1_lane1_k_lock),
    .LANE2_K_LOCK(q1_lane2_k_lock),
    .LANE3_K_LOCK(q1_lane3_k_lock),
    .LANE0_DISP_ERR_O(q1_lane0_disp_err_o),
    .LANE1_DISP_ERR_O(q1_lane1_disp_err_o),
    .LANE2_DISP_ERR_O(q1_lane2_disp_err_o),
    .LANE3_DISP_ERR_O(q1_lane3_disp_err_o),
    .LANE0_DEC_ERR_O(q1_lane0_dec_err_o),
    .LANE1_DEC_ERR_O(q1_lane1_dec_err_o),
    .LANE2_DEC_ERR_O(q1_lane2_dec_err_o),
    .LANE3_DEC_ERR_O(q1_lane3_dec_err_o),
    .LANE0_CUR_DISP_O(q1_lane0_cur_disp_o),
    .LANE1_CUR_DISP_O(q1_lane1_cur_disp_o),
    .LANE2_CUR_DISP_O(q1_lane2_cur_disp_o),
    .LANE3_CUR_DISP_O(q1_lane3_cur_disp_o),
    .LANE0_PCS_RX_O_FABRIC_CLK(q1_lane0_pcs_rx_o_fabric_clk),
    .LANE1_PCS_RX_O_FABRIC_CLK(q1_lane1_pcs_rx_o_fabric_clk),
    .LANE2_PCS_RX_O_FABRIC_CLK(q1_lane2_pcs_rx_o_fabric_clk),
    .LANE3_PCS_RX_O_FABRIC_CLK(q1_lane3_pcs_rx_o_fabric_clk),
    .LANE0_PCS_TX_O_FABRIC_CLK(q1_lane0_pcs_tx_o_fabric_clk),
    .LANE1_PCS_TX_O_FABRIC_CLK(q1_lane1_pcs_tx_o_fabric_clk),
    .LANE2_PCS_TX_O_FABRIC_CLK(q1_lane2_pcs_tx_o_fabric_clk),
    .LANE3_PCS_TX_O_FABRIC_CLK(q1_lane3_pcs_tx_o_fabric_clk),
    .FABRIC_CMU0_CLK(q1_fabric_cmu0_clk),
    .FABRIC_CMU1_CLK(q1_fabric_cmu1_clk),
    .FABRIC_QUAD_CLK_RX(q1_fabric_quad_clk_rx),
    .LANE0_RX_IF_FIFO_RDUSEWD(q1_lane0_rx_if_fifo_rdusewd),
    .LANE1_RX_IF_FIFO_RDUSEWD(q1_lane1_rx_if_fifo_rdusewd),
    .LANE2_RX_IF_FIFO_RDUSEWD(q1_lane2_rx_if_fifo_rdusewd),
    .LANE3_RX_IF_FIFO_RDUSEWD(q1_lane3_rx_if_fifo_rdusewd),
    .LANE0_RX_IF_FIFO_AEMPTY(q1_lane0_rx_if_fifo_aempty),
    .LANE1_RX_IF_FIFO_AEMPTY(q1_lane1_rx_if_fifo_aempty),
    .LANE2_RX_IF_FIFO_AEMPTY(q1_lane2_rx_if_fifo_aempty),
    .LANE3_RX_IF_FIFO_AEMPTY(q1_lane3_rx_if_fifo_aempty),
    .LANE0_RX_IF_FIFO_EMPTY(q1_lane0_rx_if_fifo_empty),
    .LANE1_RX_IF_FIFO_EMPTY(q1_lane1_rx_if_fifo_empty),
    .LANE2_RX_IF_FIFO_EMPTY(q1_lane2_rx_if_fifo_empty),
    .LANE3_RX_IF_FIFO_EMPTY(q1_lane3_rx_if_fifo_empty),
    .LANE0_TX_IF_FIFO_WRUSEWD(q1_lane0_tx_if_fifo_wrusewd),
    .LANE0_TX_IF_FIFO_AFULL(q1_lane0_tx_if_fifo_afull),
    .LANE0_TX_IF_FIFO_FULL(q1_lane0_tx_if_fifo_full),
    .LANE1_TX_IF_FIFO_WRUSEWD(q1_lane1_tx_if_fifo_wrusewd),
    .LANE1_TX_IF_FIFO_AFULL(q1_lane1_tx_if_fifo_afull),
    .LANE1_TX_IF_FIFO_FULL(q1_lane1_tx_if_fifo_full),
    .LANE2_TX_IF_FIFO_WRUSEWD(q1_lane2_tx_if_fifo_wrusewd),
    .LANE2_TX_IF_FIFO_AFULL(q1_lane2_tx_if_fifo_afull),
    .LANE2_TX_IF_FIFO_FULL(q1_lane2_tx_if_fifo_full),
    .LANE3_TX_IF_FIFO_WRUSEWD(q1_lane3_tx_if_fifo_wrusewd),
    .LANE3_TX_IF_FIFO_AFULL(q1_lane3_tx_if_fifo_afull),
    .LANE3_TX_IF_FIFO_FULL(q1_lane3_tx_if_fifo_full),
    .FABRIC_CLK_MON_O(q1_fabric_clk_mon_o),
    .FABRIC_GEARFIFO_ERR_RPT(q1_fabric_gearfifo_err_rpt),
    .FABRIC_LN0_RX_VLD_OUT(q1_fabric_ln0_rx_vld_out),
    .FABRIC_LN0_RXELECIDLE_O(q1_fabric_ln0_rxelecidle_o),
    .FABRIC_LN0_RXELECIDLE_O_H(q1_fabric_ln0_rxelecidle_o_h),
    .FABRIC_LN0_STAT_O_H(q1_fabric_ln0_stat_o_h),
    .FABRIC_LN1_RX_VLD_OUT(q1_fabric_ln1_rx_vld_out),
    .FABRIC_LN1_RXELECIDLE_O(q1_fabric_ln1_rxelecidle_o),
    .FABRIC_LN1_RXELECIDLE_O_H(q1_fabric_ln1_rxelecidle_o_h),
    .FABRIC_LN1_STAT_O_H(q1_fabric_ln1_stat_o_h),
    .FABRIC_LN2_RX_VLD_OUT(q1_fabric_ln2_rx_vld_out),
    .FABRIC_LN2_RXELECIDLE_O(q1_fabric_ln2_rxelecidle_o),
    .FABRIC_LN2_RXELECIDLE_O_H(q1_fabric_ln2_rxelecidle_o_h),
    .FABRIC_LN2_STAT_O_H(q1_fabric_ln2_stat_o_h),
    .FABRIC_LN3_RX_VLD_OUT(q1_fabric_ln3_rx_vld_out),
    .FABRIC_LN3_RXELECIDLE_O(q1_fabric_ln3_rxelecidle_o),
    .FABRIC_LN3_RXELECIDLE_O_H(q1_fabric_ln3_rxelecidle_o_h),
    .FABRIC_LN3_STAT_O_H(q1_fabric_ln3_stat_o_h),
    .FABRIC_LANE0_CMU_OK_O(q1_fabric_lane0_cmu_ok_o),
    .FABRIC_LANE1_CMU_OK_O(q1_fabric_lane1_cmu_ok_o),
    .FABRIC_LANE2_CMU_OK_O(q1_fabric_lane2_cmu_ok_o),
    .FABRIC_LANE3_CMU_OK_O(q1_fabric_lane3_cmu_ok_o),
    .INET_Q0_Q1(q1_inet_q0_q1),
    .INET_Q_PMAC(q1_inet_q_pmac),
    .INET_Q_TEST(q1_inet_q_test),
    .INET_Q_UPAR(q1_inet_q_upar),
    .LN0_RXM_I(gw_gnd),
    .LN0_RXP_I(gw_gnd),
    .LN1_RXM_I(gw_gnd),
    .LN1_RXP_I(gw_gnd),
    .LN2_RXM_I(gw_gnd),
    .LN2_RXP_I(gw_gnd),
    .LN3_RXM_I(gw_gnd),
    .LN3_RXP_I(gw_gnd),
    .FABRIC_CLK_LIFE_DIV_I(fabric_clk_life_div),
    .FABRIC_CM0_RXCLK_OE_L_I(gw_gnd),
    .FABRIC_CM0_RXCLK_OE_R_I(gw_gnd),
    .FABRIC_PMA_PD_REFHCLK_I(gw_gnd),
    .FABRIC_REFCLK1_INPUT_SEL_I({gw_gnd,gw_gnd,gw_gnd}),
    .FABRIC_REFCLK_INPUT_SEL_I({gw_gnd,gw_gnd,gw_gnd}),
    .FABRIC_REFCLK_OE_L_I(gw_gnd),
    .FABRIC_REFCLK_OE_R_I(gw_gnd),
    .FABRIC_REFCLK_OUTPUT_SEL_I({gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd}),
    .REFCLKM0_I(gw_gnd),
    .REFCLKM1_I(gw_gnd),
    .REFCLKP0_I(gw_gnd),
    .REFCLKP1_I(gw_gnd),
    .FABRIC_BURN_IN_I(gw_gnd),
    .FABRIC_CK_SOC_DIV_I({gw_gnd,gw_gnd}),
    .FABRIC_CLK_REF_CORE_I(gw_gnd),
    .FABRIC_CMU1_REFCLK_GATE_I(gw_gnd),
    .FABRIC_CMU_REFCLK_GATE_I(gw_gnd),
    .FABRIC_GLUE_MAC_INIT_INFO_I(gw_gnd),
    .FABRIC_LN0_CTRL_I({gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd}),
    .FABRIC_LN1_CTRL_I({gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,fabric_ln1_ctrl_i[1],fabric_ln1_ctrl_i[0]}),
    .FABRIC_LN2_CTRL_I({gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd}),
    .FABRIC_LN3_CTRL_I({gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd}),
    .FABRIC_LN0_IDDQ_I(gw_gnd),
    .FABRIC_LN1_IDDQ_I(gw_gnd),
    .FABRIC_LN2_IDDQ_I(gw_gnd),
    .FABRIC_LN3_IDDQ_I(gw_gnd),
    .FABRIC_LN0_PD_I({gw_gnd,gw_gnd,gw_gnd}),
    .FABRIC_LN1_PD_I({gw_gnd,gw_gnd,gw_gnd}),
    .FABRIC_LN2_PD_I({gw_gnd,gw_gnd,gw_gnd}),
    .FABRIC_LN3_PD_I({gw_gnd,gw_gnd,gw_gnd}),
    .FABRIC_LN0_RATE_I({gw_gnd,gw_gnd}),
    .FABRIC_LN1_RATE_I({gw_gnd,gw_gnd}),
    .FABRIC_LN2_RATE_I({gw_gnd,gw_gnd}),
    .FABRIC_LN3_RATE_I({gw_gnd,gw_gnd}),
    .FABRIC_LN0_RSTN_I(gw_gnd),
    .FABRIC_LN1_RSTN_I(q1_fabric_ln1_rstn_i),
    .FABRIC_LN2_RSTN_I(q1_fabric_ln2_rstn_i),
    .FABRIC_LN3_RSTN_I(q1_fabric_ln3_rstn_i),
    .FABRIC_LN0_TXDATA_I({gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd}),
    .FABRIC_LN1_TXDATA_I(q1_fabric_ln1_txdata_i),
    .FABRIC_LN2_TXDATA_I(q1_fabric_ln2_txdata_i),
    .FABRIC_LN3_TXDATA_I(q1_fabric_ln3_txdata_i),
    .FABRIC_REFCLK_GATE_I(gw_gnd),
    .LANE0_PCS_RX_RST(gw_gnd),
    .LANE1_PCS_RX_RST(q1_lane1_pcs_rx_rst),
    .LANE2_PCS_RX_RST(q1_lane2_pcs_rx_rst),
    .LANE3_PCS_RX_RST(q1_lane3_pcs_rx_rst),
    .LANE0_ALIGN_TRIGGER(gw_gnd),
    .LANE1_ALIGN_TRIGGER(gw_gnd),
    .LANE2_ALIGN_TRIGGER(gw_gnd),
    .LANE3_ALIGN_TRIGGER(gw_gnd),
    .LANE0_CHBOND_START(gw_gnd),
    .LANE1_CHBOND_START(q1_lane1_chbond_start),
    .LANE2_CHBOND_START(q1_lane2_chbond_start),
    .LANE3_CHBOND_START(q1_lane3_chbond_start),
    .LANE0_PCS_TX_RST(gw_gnd),
    .LANE1_PCS_TX_RST(q1_lane1_pcs_tx_rst),
    .LANE2_PCS_TX_RST(q1_lane2_pcs_tx_rst),
    .LANE3_PCS_TX_RST(q1_lane3_pcs_tx_rst),
    .LANE0_FABRIC_RX_CLK(gw_gnd),
    .LANE1_FABRIC_RX_CLK(q1_lane1_fabric_rx_clk),
    .LANE2_FABRIC_RX_CLK(q1_lane2_fabric_rx_clk),
    .LANE3_FABRIC_RX_CLK(q1_lane3_fabric_rx_clk),
    .LANE0_FABRIC_C2I_CLK(gw_gnd),
    .LANE1_FABRIC_C2I_CLK(q1_lane1_fabric_c2i_clk),
    .LANE2_FABRIC_C2I_CLK(q1_lane2_fabric_c2i_clk),
    .LANE3_FABRIC_C2I_CLK(q1_lane3_fabric_c2i_clk),
    .LANE0_FABRIC_TX_CLK(gw_gnd),
    .LANE1_FABRIC_TX_CLK(q1_lane1_fabric_tx_clk),
    .LANE2_FABRIC_TX_CLK(q1_lane2_fabric_tx_clk),
    .LANE3_FABRIC_TX_CLK(q1_lane3_fabric_tx_clk),
    .LANE0_RX_IF_FIFO_RDEN(gw_gnd),
    .LANE1_RX_IF_FIFO_RDEN(q1_lane1_rx_if_fifo_rden),
    .LANE2_RX_IF_FIFO_RDEN(q1_lane2_rx_if_fifo_rden),
    .LANE3_RX_IF_FIFO_RDEN(q1_lane3_rx_if_fifo_rden),
    .FABRIC_CMU0_RESETN_I(por_n_i),
    .FABRIC_CMU0_PD_I(gw_gnd),
    .FABRIC_CMU0_IDDQ_I(gw_gnd),
    .FABRIC_CMU1_RESETN_I(por_n_i),
    .FABRIC_CMU1_PD_I(gw_gnd),
    .FABRIC_CMU1_IDDQ_I(gw_gnd),
    .FABRIC_PLL_CDN_I(gw_gnd),
    .FABRIC_LN0_CPLL_RESETN_I(por_n_i),
    .FABRIC_LN0_CPLL_PD_I(gw_gnd),
    .FABRIC_LN0_CPLL_IDDQ_I(gw_gnd),
    .FABRIC_LN1_CPLL_RESETN_I(por_n_i),
    .FABRIC_LN1_CPLL_PD_I(gw_gnd),
    .FABRIC_LN1_CPLL_IDDQ_I(gw_gnd),
    .FABRIC_LN2_CPLL_RESETN_I(por_n_i),
    .FABRIC_LN2_CPLL_PD_I(gw_gnd),
    .FABRIC_LN2_CPLL_IDDQ_I(gw_gnd),
    .FABRIC_LN3_CPLL_RESETN_I(por_n_i),
    .FABRIC_LN3_CPLL_PD_I(gw_gnd),
    .FABRIC_LN3_CPLL_IDDQ_I(gw_gnd),
    .FABRIC_CM1_PD_REFCLK_DET_I(gw_gnd),
    .FABRIC_CM0_PD_REFCLK_DET_I(gw_gnd),
    .FABRIC_LN0_CTRL_I_H({gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd}),
    .FABRIC_LN0_PD_I_H({gw_gnd,gw_gnd,gw_gnd}),
    .FABRIC_LN0_RATE_I_H({gw_gnd,gw_gnd}),
    .FABRIC_LN0_TX_VLD_IN(gw_gnd),
    .FABRIC_LN1_CTRL_I_H({gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd}),
    .FABRIC_LN1_PD_I_H({gw_gnd,gw_gnd,gw_gnd}),
    .FABRIC_LN1_RATE_I_H({gw_gnd,gw_gnd}),
    .FABRIC_LN1_TX_VLD_IN(q1_fabric_ln1_tx_vld_in),
    .FABRIC_LN2_CTRL_I_H({gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd}),
    .FABRIC_LN2_PD_I_H({gw_gnd,gw_gnd,gw_gnd}),
    .FABRIC_LN2_RATE_I_H({gw_gnd,gw_gnd}),
    .FABRIC_LN2_TX_VLD_IN(q1_fabric_ln2_tx_vld_in),
    .FABRIC_LN3_CTRL_I_H({gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd}),
    .FABRIC_LN3_PD_I_H({gw_gnd,gw_gnd,gw_gnd}),
    .FABRIC_LN3_RATE_I_H({gw_gnd,gw_gnd}),
    .FABRIC_LN3_TX_VLD_IN(q1_fabric_ln3_tx_vld_in),
    .FABRIC_POR_N_I(por_n_i),
    .FABRIC_QUAD_MCU_REQ_I(gw_gnd),
    .CK_AHB_I(upar_clk_fabric_i),
    .AHB_RSTN(ahb_rstn_o),
    .TEST_DEC_EN(quad_cfg_test_dec_en),
    .QUAD_PCIE_CLK(gw_gnd),
    .PCIE_DIV2_REG(gw_gnd),
    .PCIE_DIV4_REG(gw_gnd),
    .PMAC_LN_RSTN(gw_gnd)
);

defparam gtr12_quad_inst1.POSITION = "Q1";

    // Fast eidle bypass: drive the GTR12_UPAR port directly when the Gowin
    // arbiter is idle.  This removes the arbiter's request/response latency
    // from the SATA eidle 1/7 toggle path.  The arbiter remains the owner of
    // all other UPAR traffic (debug reads/writes, rate-table replay).
    wire arb_upar_busy = arb_upar_wren_s | arb_upar_rden_s;
    reg  fast_eidle_busy;
    reg  fast_eidle_wait_drop;
    reg  fast_eidle_ready_r;
    reg  fast_eidle_fault;
    reg  [15:0] fast_eidle_watchdog;
    reg  [23:0] fast_eidle_addr_l;
    reg  [31:0] fast_eidle_wdata_l;
    reg  [7:0]  fast_eidle_strb_l;

    // The fast path owns the UPAR bus for one transaction.  Payload is
    // latched so a reset or CSR-normal deassert cannot change WRDATA while
    // WREN is high.  The watchdog makes a stuck transaction fatal to the
    // fast path (clear only by por_n) instead of retrying into a late ready.
    // After ready, wait for the source request to drop before accepting a new
    // transaction. This prevents the source's one-cycle registered deassert
    // from creating a duplicate same-value write. fast_eidle_busy is exported
    // so HP11 replay start can wait for the actual UPAR transaction to drain.
    always @(posedge upar_clk_fabric_i or negedge por_n_i) begin
        if (!por_n_i) begin
            fast_eidle_busy    <= 1'b0;
            fast_eidle_wait_drop <= 1'b0;
            fast_eidle_ready_r <= 1'b0;
            fast_eidle_fault   <= 1'b0;
            fast_eidle_watchdog<= 16'd0;
            fast_eidle_addr_l  <= 24'd0;
            fast_eidle_wdata_l <= 32'd0;
            fast_eidle_strb_l  <= 8'd0;
        end else begin
            fast_eidle_ready_r <= 1'b0;

            if (fast_eidle_fault) begin
                fast_eidle_busy <= 1'b0;
                fast_eidle_wait_drop <= 1'b0;
            end else if (fast_eidle_busy) begin
                if (fast_eidle_watchdog != 16'hffff)
                    fast_eidle_watchdog <= fast_eidle_watchdog + 16'd1;

                if (upar_ready_s) begin
                    fast_eidle_busy    <= 1'b0;
                    fast_eidle_wait_drop <= 1'b1;
                    fast_eidle_ready_r <= 1'b1;
                    fast_eidle_watchdog<= 16'd0;
                end else if (fast_eidle_watchdog == 16'hffff) begin
                    fast_eidle_busy    <= 1'b0;
                    fast_eidle_wait_drop <= 1'b0;
                    fast_eidle_fault   <= 1'b1;
                    fast_eidle_watchdog<= 16'd0;
                end
            end else if (fast_eidle_wait_drop) begin
                fast_eidle_watchdog <= 16'd0;
                if (!fast_eidle_req)
                    fast_eidle_wait_drop <= 1'b0;
            end else begin
                fast_eidle_watchdog <= 16'd0;
                if (fast_eidle_req && !arb_upar_busy && !upar_ready_s) begin
                    fast_eidle_busy    <= 1'b1;
                    fast_eidle_addr_l  <= fast_eidle_addr;
                    fast_eidle_wdata_l <= fast_eidle_wdata;
                    fast_eidle_strb_l  <= fast_eidle_strb;
                end
            end
        end
    end

    assign fast_eidle_ready = fast_eidle_ready_r;
    assign upar_wren_s      = fast_eidle_busy ? 1'b1         : arb_upar_wren_s;
    assign upar_rden_s      = fast_eidle_busy ? 1'b0         : arb_upar_rden_s;
    assign upar_addr_s      = fast_eidle_busy ? fast_eidle_addr_l  : arb_upar_addr_s;
    assign upar_wrdata_s    = fast_eidle_busy ? fast_eidle_wdata_l : arb_upar_wrdata_s;
    assign upar_strb_s      = fast_eidle_busy ? fast_eidle_strb_l  : arb_upar_strb_s;
    assign arb_upar_ready   = (fast_eidle_busy | fast_eidle_fault) ? 1'b0
                                                                  : upar_ready_s;

GTR12_UPAR gtr12_upar_inst (
    .CSR_TDO(csr_tdo),
    .UPAR_RDDATA_S(upar_rddata_s),
    .UPAR_RDVLD_S(upar_rdvld_s),
    .UPAR_READY_S(upar_ready_s),
    .SPI_MISO(spi_miso),
    .AHB_CLK_O(ahb_clk_o),
    .QUAD_CFG_TEST_DEC_EN(quad_cfg_test_dec_en),
    .AHB_RSTN_O(ahb_rstn_o),
    .TL_CLKP_I(tl_clkp_i),
    .INET_UPAR_PMAC(inet_upar_pmac),
    .INET_UPAR_Q0(inet_upar_q0),
    .INET_UPAR_Q1(inet_upar_q1),
    .INET_UPAR_TEST(inet_upar_test),
    .CSR_TCK(gw_gnd),
    .CSR_TMS(gw_gnd),
    .CSR_TDI(gw_gnd),
    .UPAR_CLK(upar_clk_fabric_i),
    .UPAR_RST(upar_rst),
    .SPI_CLK(gw_gnd),
    .UPAR_WREN_S(upar_wren_s),
    .UPAR_ADDR_S(upar_addr_s),
    .UPAR_WRDATA_S(upar_wrdata_s),
    .UPAR_RDEN_S(upar_rden_s),
    .UPAR_STRB_S(upar_strb_s),
    .UPAR_BUS_WIDTH_S(upar_bus_width_s),
    .SPI_MOSI(gw_gnd),
    .SPI_SS(gw_gnd),
    .CSR_MODE({gw_vcc,gw_gnd,gw_vcc,gw_gnd,gw_gnd}),
    .FABRIC_DFT_EDT_UPDATE(gw_gnd),
    .FABRIC_DFT_IJTAG_CE(gw_gnd),
    .FABRIC_DFT_IJTAG_RESET(gw_gnd),
    .FABRIC_DFT_IJTAG_SE(gw_gnd),
    .FABRIC_DFT_IJTAG_SEL(gw_gnd),
    .FABRIC_DFT_IJTAG_SI(gw_gnd),
    .FABRIC_DFT_IJTAG_TCK(gw_gnd),
    .FABRIC_DFT_IJTAG_UE(gw_gnd),
    .FABRIC_DFT_PLL_BYPASS_CLK(gw_gnd),
    .FABRIC_DFT_PLL_BYPASS_MODE(gw_gnd),
    .FABRIC_DFT_SCAN_CLK(gw_gnd),
    .FABRIC_DFT_SCAN_EN(gw_gnd),
    .FABRIC_DFT_SCAN_IN0(gw_gnd),
    .FABRIC_DFT_SCAN_IN1(gw_gnd),
    .FABRIC_DFT_SCAN_IN2(gw_gnd),
    .FABRIC_DFT_SCAN_IN3(gw_gnd),
    .FABRIC_DFT_SCAN_IN4(gw_gnd),
    .FABRIC_DFT_SCAN_IN5(gw_gnd),
    .FABRIC_DFT_SCAN_IN6(gw_gnd),
    .FABRIC_DFT_SCAN_RSTN(gw_gnd),
    .FABRIC_DFT_SHIFT_SCAN_EN(gw_gnd)
);

\~upar_arbiter_wrap.SerDes_Top upar_arbiter_wrap_SerDes_Top_inst (
    .drp_clk_o({upar_arbiter_wrap_SerDes_Top_inst_drp_clk_o[7],upar_arbiter_wrap_SerDes_Top_inst_drp_clk_o[6],upar_arbiter_wrap_SerDes_Top_inst_drp_clk_o[5],upar_arbiter_wrap_SerDes_Top_inst_drp_clk_o[4],upar_arbiter_wrap_SerDes_Top_inst_drp_clk_o[3],upar_arbiter_wrap_SerDes_Top_inst_drp_clk_o[2],upar_arbiter_wrap_SerDes_Top_inst_drp_clk_o[1],upar_arbiter_wrap_SerDes_Top_inst_drp_clk_o[0]}),
    .drp_ready_o({upar_arbiter_wrap_SerDes_Top_inst_drp_ready_o[7],upar_arbiter_wrap_SerDes_Top_inst_drp_ready_o[6],upar_arbiter_wrap_SerDes_Top_inst_drp_ready_o[5],upar_arbiter_wrap_SerDes_Top_inst_drp_ready_o[4],upar_arbiter_wrap_SerDes_Top_inst_drp_ready_o[3],upar_arbiter_wrap_SerDes_Top_inst_drp_ready_o[2],upar_arbiter_wrap_SerDes_Top_inst_drp_ready_o[1],upar_arbiter_wrap_SerDes_Top_inst_drp_ready_o[0]}),
    .drp_rdvld_o({upar_arbiter_wrap_SerDes_Top_inst_drp_rdvld_o[7],upar_arbiter_wrap_SerDes_Top_inst_drp_rdvld_o[6],upar_arbiter_wrap_SerDes_Top_inst_drp_rdvld_o[5],upar_arbiter_wrap_SerDes_Top_inst_drp_rdvld_o[4],upar_arbiter_wrap_SerDes_Top_inst_drp_rdvld_o[3],upar_arbiter_wrap_SerDes_Top_inst_drp_rdvld_o[2],upar_arbiter_wrap_SerDes_Top_inst_drp_rdvld_o[1],upar_arbiter_wrap_SerDes_Top_inst_drp_rdvld_o[0]}),
    .drp_rddata_o({upar_arbiter_wrap_SerDes_Top_inst_drp_rddata_o[255:224],upar_arbiter_wrap_SerDes_Top_inst_drp_rddata_o[223:192],upar_arbiter_wrap_SerDes_Top_inst_drp_rddata_o[191:160],upar_arbiter_wrap_SerDes_Top_inst_drp_rddata_o[159:128],upar_arbiter_wrap_SerDes_Top_inst_drp_rddata_o[127:96],upar_arbiter_wrap_SerDes_Top_inst_drp_rddata_o[95:64],upar_arbiter_wrap_SerDes_Top_inst_drp_rddata_o[63:32],upar_arbiter_wrap_SerDes_Top_inst_drp_rddata_o[31:0]}),
    .drp_resp_o({upar_arbiter_wrap_SerDes_Top_inst_drp_resp_o[7],upar_arbiter_wrap_SerDes_Top_inst_drp_resp_o[6],upar_arbiter_wrap_SerDes_Top_inst_drp_resp_o[5],upar_arbiter_wrap_SerDes_Top_inst_drp_resp_o[4],upar_arbiter_wrap_SerDes_Top_inst_drp_resp_o[3],upar_arbiter_wrap_SerDes_Top_inst_drp_resp_o[2],upar_arbiter_wrap_SerDes_Top_inst_drp_resp_o[1],upar_arbiter_wrap_SerDes_Top_inst_drp_resp_o[0]}),
    .upar_rst_o(upar_rst),
    .upar_addr_o(arb_upar_addr_s),
    .upar_wren_o(arb_upar_wren_s),
    .upar_wrdata_o(arb_upar_wrdata_s),
    .upar_strb_o(arb_upar_strb_s),
    .upar_rden_o(arb_upar_rden_s),
    .upar_bus_width_o(upar_bus_width_s),
    .drp_addr_i({gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,upar_arbiter_wrap_SerDes_Top_inst_drp_addr_i[167:144],upar_arbiter_wrap_SerDes_Top_inst_drp_addr_i[143:120],gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd}),
    .drp_wren_i({gw_gnd,upar_arbiter_wrap_SerDes_Top_inst_drp_wren_i[6],upar_arbiter_wrap_SerDes_Top_inst_drp_wren_i[5],gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd}),
    .drp_wrdata_i({gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,upar_arbiter_wrap_SerDes_Top_inst_drp_wrdata_i[223:192],upar_arbiter_wrap_SerDes_Top_inst_drp_wrdata_i[191:160],gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd}),
    .drp_strb_i({gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,upar_arbiter_wrap_SerDes_Top_inst_drp_strb_i[55:48],upar_arbiter_wrap_SerDes_Top_inst_drp_strb_i[47:40],gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd}),
    .drp_rden_i({gw_gnd,upar_arbiter_wrap_SerDes_Top_inst_drp_rden_i[6],upar_arbiter_wrap_SerDes_Top_inst_drp_rden_i[5],gw_gnd,gw_gnd,gw_gnd,gw_gnd,gw_gnd}),
    .upar_clk_i(upar_clk_fabric_i),
    .upar_ready_i(arb_upar_ready),
    .upar_rdvld_i(upar_rdvld_s),
    .upar_rddata_i(upar_rddata_s)
);

Customized_PHY_Top Customized_PHY_Top_inst (
    .q1_ln2_rx_pcs_clkout_o(Customized_PHY_Top_q1_ln2_rx_pcs_clkout_o),
    .q1_ln2_rx_data_o(Customized_PHY_Top_q1_ln2_rx_data_o[87:0]),
    .q1_ln2_rx_fifo_rdusewd_o(Customized_PHY_Top_q1_ln2_rx_fifo_rdusewd_o[4:0]),
    .q1_ln2_rx_fifo_aempty_o(Customized_PHY_Top_q1_ln2_rx_fifo_aempty_o),
    .q1_ln2_rx_fifo_empty_o(Customized_PHY_Top_q1_ln2_rx_fifo_empty_o),
    .q1_ln2_rx_valid_o(Customized_PHY_Top_q1_ln2_rx_valid_o),
    .q1_ln2_tx_pcs_clkout_o(Customized_PHY_Top_q1_ln2_tx_pcs_clkout_o),
    .q1_ln2_tx_fifo_wrusewd_o(Customized_PHY_Top_q1_ln2_tx_fifo_wrusewd_o[4:0]),
    .q1_ln2_tx_fifo_afull_o(Customized_PHY_Top_q1_ln2_tx_fifo_afull_o),
    .q1_ln2_tx_fifo_full_o(Customized_PHY_Top_q1_ln2_tx_fifo_full_o),
    .q1_ln2_refclk_o(Customized_PHY_Top_q1_ln2_refclk_o),
    .q1_ln2_signal_detect_o(Customized_PHY_Top_q1_ln2_signal_detect_o),
    .q1_ln2_rx_cdr_lock_o(Customized_PHY_Top_q1_ln2_rx_cdr_lock_o),
    .q1_ln2_pll_lock_o(Customized_PHY_Top_q1_ln2_pll_lock_o),
    .q1_ln2_k_lock_o(Customized_PHY_Top_q1_ln2_k_lock_o),
    .q1_ln2_word_align_link_o(Customized_PHY_Top_q1_ln2_word_align_link_o),
    .q1_ln2_ready_o(Customized_PHY_Top_q1_ln2_ready_o),
    .Q1_LANE2_FABRIC_RX_CLK(q1_lane2_fabric_rx_clk),
    .Q1_LANE2_RX_IF_FIFO_RDEN(q1_lane2_rx_if_fifo_rden),
    .Q1_LANE2_FABRIC_TX_CLK(q1_lane2_fabric_tx_clk),
    .Q1_FABRIC_LN2_TXDATA_I(q1_fabric_ln2_txdata_i[79:0]),
    .Q1_FABRIC_LN2_TX_VLD_IN(q1_fabric_ln2_tx_vld_in),
    .Q1_LANE2_FABRIC_C2I_CLK(q1_lane2_fabric_c2i_clk),
    .Q1_LANE2_CHBOND_START(q1_lane2_chbond_start),
    .Q1_FABRIC_LN2_RSTN_I(q1_fabric_ln2_rstn_i),
    .Q1_LANE2_PCS_RX_RST(q1_lane2_pcs_rx_rst),
    .Q1_LANE2_PCS_TX_RST(q1_lane2_pcs_tx_rst),
    .q1_ln3_rx_pcs_clkout_o(Customized_PHY_Top_q1_ln3_rx_pcs_clkout_o),
    .q1_ln3_rx_data_o(Customized_PHY_Top_q1_ln3_rx_data_o[87:0]),
    .q1_ln3_rx_fifo_rdusewd_o(Customized_PHY_Top_q1_ln3_rx_fifo_rdusewd_o[4:0]),
    .q1_ln3_rx_fifo_aempty_o(Customized_PHY_Top_q1_ln3_rx_fifo_aempty_o),
    .q1_ln3_rx_fifo_empty_o(Customized_PHY_Top_q1_ln3_rx_fifo_empty_o),
    .q1_ln3_rx_valid_o(Customized_PHY_Top_q1_ln3_rx_valid_o),
    .q1_ln3_tx_pcs_clkout_o(Customized_PHY_Top_q1_ln3_tx_pcs_clkout_o),
    .q1_ln3_tx_fifo_wrusewd_o(Customized_PHY_Top_q1_ln3_tx_fifo_wrusewd_o[4:0]),
    .q1_ln3_tx_fifo_afull_o(Customized_PHY_Top_q1_ln3_tx_fifo_afull_o),
    .q1_ln3_tx_fifo_full_o(Customized_PHY_Top_q1_ln3_tx_fifo_full_o),
    .q1_ln3_refclk_o(Customized_PHY_Top_q1_ln3_refclk_o),
    .q1_ln3_signal_detect_o(Customized_PHY_Top_q1_ln3_signal_detect_o),
    .q1_ln3_rx_cdr_lock_o(Customized_PHY_Top_q1_ln3_rx_cdr_lock_o),
    .q1_ln3_pll_lock_o(Customized_PHY_Top_q1_ln3_pll_lock_o),
    .q1_ln3_k_lock_o(Customized_PHY_Top_q1_ln3_k_lock_o),
    .q1_ln3_word_align_link_o(Customized_PHY_Top_q1_ln3_word_align_link_o),
    .q1_ln3_ready_o(Customized_PHY_Top_q1_ln3_ready_o),
    .Q1_LANE3_FABRIC_RX_CLK(q1_lane3_fabric_rx_clk),
    .Q1_LANE3_RX_IF_FIFO_RDEN(q1_lane3_rx_if_fifo_rden),
    .Q1_LANE3_FABRIC_TX_CLK(q1_lane3_fabric_tx_clk),
    .Q1_FABRIC_LN3_TXDATA_I(q1_fabric_ln3_txdata_i[79:0]),
    .Q1_FABRIC_LN3_TX_VLD_IN(q1_fabric_ln3_tx_vld_in),
    .Q1_LANE3_FABRIC_C2I_CLK(q1_lane3_fabric_c2i_clk),
    .Q1_LANE3_CHBOND_START(q1_lane3_chbond_start),
    .Q1_FABRIC_LN3_RSTN_I(q1_fabric_ln3_rstn_i),
    .Q1_LANE3_PCS_RX_RST(q1_lane3_pcs_rx_rst),
    .Q1_LANE3_PCS_TX_RST(q1_lane3_pcs_tx_rst),
    .drp_addr_o(upar_arbiter_wrap_SerDes_Top_inst_drp_addr_i[167:144]),
    .drp_wren_o(upar_arbiter_wrap_SerDes_Top_inst_drp_wren_i[6]),
    .drp_wrdata_o(upar_arbiter_wrap_SerDes_Top_inst_drp_wrdata_i[223:192]),
    .drp_strb_o(upar_arbiter_wrap_SerDes_Top_inst_drp_strb_i[55:48]),
    .drp_rden_o(upar_arbiter_wrap_SerDes_Top_inst_drp_rden_i[6]),
    .drp_clk_o(Customized_PHY_Top_drp_clk_o),
    .drp_ready_o(Customized_PHY_Top_drp_ready_o),
    .drp_rdvld_o(Customized_PHY_Top_drp_rdvld_o),
    .drp_rddata_o(Customized_PHY_Top_drp_rddata_o[31:0]),
    .drp_resp_o(Customized_PHY_Top_drp_resp_o),
    .q1_ln2_rx_clk_i(Customized_PHY_Top_q1_ln2_rx_clk_i),
    .q1_ln2_rx_fifo_rden_i(Customized_PHY_Top_q1_ln2_rx_fifo_rden_i),
    .q1_ln2_tx_clk_i(Customized_PHY_Top_q1_ln2_tx_clk_i),
    .q1_ln2_tx_data_i(Customized_PHY_Top_q1_ln2_tx_data_i[79:0]),
    .q1_ln2_tx_fifo_wren_i(Customized_PHY_Top_q1_ln2_tx_fifo_wren_i),
    .q1_ln2_pma_rstn_i(Customized_PHY_Top_q1_ln2_pma_rstn_i),
    .q1_ln2_pcs_rx_rst_i(Customized_PHY_Top_q1_ln2_pcs_rx_rst_i),
    .q1_ln2_pcs_tx_rst_i(Customized_PHY_Top_q1_ln2_pcs_tx_rst_i),
    .q1_ln2_cc_clk_i(Customized_PHY_Top_q1_ln2_cc_clk_i),
    .Q1_LANE2_PCS_RX_O_FABRIC_CLK(q1_lane2_pcs_rx_o_fabric_clk),
    .Q1_FABRIC_LN2_RXDATA_O(q1_fabric_ln2_rxdata_o[87:0]),
    .Q1_LANE2_RX_IF_FIFO_RDUSEWD(q1_lane2_rx_if_fifo_rdusewd[4:0]),
    .Q1_LANE2_RX_IF_FIFO_AEMPTY(q1_lane2_rx_if_fifo_aempty),
    .Q1_LANE2_RX_IF_FIFO_EMPTY(q1_lane2_rx_if_fifo_empty),
    .Q1_FABRIC_LN2_RX_VLD_OUT(q1_fabric_ln2_rx_vld_out),
    .Q1_LANE2_PCS_TX_O_FABRIC_CLK(q1_lane2_pcs_tx_o_fabric_clk),
    .Q1_LANE2_TX_IF_FIFO_WRUSEWD(q1_lane2_tx_if_fifo_wrusewd[4:0]),
    .Q1_LANE2_TX_IF_FIFO_AFULL(q1_lane2_tx_if_fifo_afull),
    .Q1_LANE2_TX_IF_FIFO_FULL(q1_lane2_tx_if_fifo_full),
    .Q1_FABRIC_LANE2_CMU_CK_REF_O(q1_fabric_lane2_cmu_ck_ref_o),
    .Q1_FABRIC_LN2_ASTAT_O(q1_fabric_ln2_astat_o[5:0]),
    .Q1_FABRIC_LN2_PMA_RX_LOCK_O(q1_fabric_ln2_pma_rx_lock_o),
    .Q1_LANE2_ALIGN_LINK(q1_lane2_align_link),
    .Q1_LANE2_K_LOCK(q1_lane2_k_lock),
    .Q1_FABRIC_LANE2_CMU_OK_O(q1_fabric_lane2_cmu_ok_o),
    .Q1_FABRIC_LN2_STAT_O(q1_fabric_ln2_stat_o[12:0]),
    .Q1_FABRIC_CMU_CK_REF_O(q1_fabric_cmu_ck_ref_o),
    .Q1_FABRIC_CMU1_CK_REF_O(q1_fabric_cmu1_ck_ref_o),
    .Q1_FABRIC_CMU1_OK_O(q1_fabric_cmu1_ok_o),
    .Q1_FABRIC_CMU_OK_O(q1_fabric_cmu_ok_o),
    .q1_ln3_rx_clk_i(Customized_PHY_Top_q1_ln3_rx_clk_i),
    .q1_ln3_rx_fifo_rden_i(Customized_PHY_Top_q1_ln3_rx_fifo_rden_i),
    .q1_ln3_tx_clk_i(Customized_PHY_Top_q1_ln3_tx_clk_i),
    .q1_ln3_tx_data_i(Customized_PHY_Top_q1_ln3_tx_data_i[79:0]),
    .q1_ln3_tx_fifo_wren_i(Customized_PHY_Top_q1_ln3_tx_fifo_wren_i),
    .q1_ln3_pma_rstn_i(Customized_PHY_Top_q1_ln3_pma_rstn_i),
    .q1_ln3_pcs_rx_rst_i(Customized_PHY_Top_q1_ln3_pcs_rx_rst_i),
    .q1_ln3_pcs_tx_rst_i(Customized_PHY_Top_q1_ln3_pcs_tx_rst_i),
    .q1_ln3_cc_clk_i(Customized_PHY_Top_q1_ln3_cc_clk_i),
    .Q1_LANE3_PCS_RX_O_FABRIC_CLK(q1_lane3_pcs_rx_o_fabric_clk),
    .Q1_FABRIC_LN3_RXDATA_O(q1_fabric_ln3_rxdata_o[87:0]),
    .Q1_LANE3_RX_IF_FIFO_RDUSEWD(q1_lane3_rx_if_fifo_rdusewd[4:0]),
    .Q1_LANE3_RX_IF_FIFO_AEMPTY(q1_lane3_rx_if_fifo_aempty),
    .Q1_LANE3_RX_IF_FIFO_EMPTY(q1_lane3_rx_if_fifo_empty),
    .Q1_FABRIC_LN3_RX_VLD_OUT(q1_fabric_ln3_rx_vld_out),
    .Q1_LANE3_PCS_TX_O_FABRIC_CLK(q1_lane3_pcs_tx_o_fabric_clk),
    .Q1_LANE3_TX_IF_FIFO_WRUSEWD(q1_lane3_tx_if_fifo_wrusewd[4:0]),
    .Q1_LANE3_TX_IF_FIFO_AFULL(q1_lane3_tx_if_fifo_afull),
    .Q1_LANE3_TX_IF_FIFO_FULL(q1_lane3_tx_if_fifo_full),
    .Q1_FABRIC_LANE3_CMU_CK_REF_O(q1_fabric_lane3_cmu_ck_ref_o),
    .Q1_FABRIC_LN3_ASTAT_O(q1_fabric_ln3_astat_o[5:0]),
    .Q1_FABRIC_LN3_PMA_RX_LOCK_O(q1_fabric_ln3_pma_rx_lock_o),
    .Q1_LANE3_ALIGN_LINK(q1_lane3_align_link),
    .Q1_LANE3_K_LOCK(q1_lane3_k_lock),
    .Q1_FABRIC_LANE3_CMU_OK_O(q1_fabric_lane3_cmu_ok_o),
    .Q1_FABRIC_LN3_STAT_O(q1_fabric_ln3_stat_o[12:0]),
    .drp_clk_i(upar_arbiter_wrap_SerDes_Top_inst_drp_clk_o[6]),
    .drp_ready_i(upar_arbiter_wrap_SerDes_Top_inst_drp_ready_o[6]),
    .drp_rdvld_i(upar_arbiter_wrap_SerDes_Top_inst_drp_rdvld_o[6]),
    .drp_rddata_i(upar_arbiter_wrap_SerDes_Top_inst_drp_rddata_o[223:192]),
    .drp_resp_i(upar_arbiter_wrap_SerDes_Top_inst_drp_resp_o[6]),
    .drp_addr_i(Customized_PHY_Top_drp_addr_i[23:0]),
    .drp_wren_i(Customized_PHY_Top_drp_wren_i),
    .drp_wrdata_i(Customized_PHY_Top_drp_wrdata_i[31:0]),
    .drp_strb_i(Customized_PHY_Top_drp_strb_i[7:0]),
    .drp_rden_i(Customized_PHY_Top_drp_rden_i)
);

Customized_PHY_Q1L1 Customized_PHY_Q1L1_inst (
    .q1_ln1_rx_pcs_clkout_o(Customized_PHY_Q1L1_q1_ln1_rx_pcs_clkout_o),
    .q1_ln1_rx_data_o(Customized_PHY_Q1L1_q1_ln1_rx_data_o[87:0]),
    .q1_ln1_rx_fifo_rdusewd_o(Customized_PHY_Q1L1_q1_ln1_rx_fifo_rdusewd_o[4:0]),
    .q1_ln1_rx_fifo_aempty_o(Customized_PHY_Q1L1_q1_ln1_rx_fifo_aempty_o),
    .q1_ln1_rx_fifo_empty_o(Customized_PHY_Q1L1_q1_ln1_rx_fifo_empty_o),
    .q1_ln1_rx_valid_o(Customized_PHY_Q1L1_q1_ln1_rx_valid_o),
    .q1_ln1_tx_pcs_clkout_o(Customized_PHY_Q1L1_q1_ln1_tx_pcs_clkout_o),
    .q1_ln1_tx_fifo_wrusewd_o(Customized_PHY_Q1L1_q1_ln1_tx_fifo_wrusewd_o[4:0]),
    .q1_ln1_tx_fifo_afull_o(Customized_PHY_Q1L1_q1_ln1_tx_fifo_afull_o),
    .q1_ln1_tx_fifo_full_o(Customized_PHY_Q1L1_q1_ln1_tx_fifo_full_o),
    .q1_ln1_refclk_o(Customized_PHY_Q1L1_q1_ln1_refclk_o),
    .q1_ln1_signal_detect_o(Customized_PHY_Q1L1_q1_ln1_signal_detect_o),
    .q1_ln1_rx_cdr_lock_o(Customized_PHY_Q1L1_q1_ln1_rx_cdr_lock_o),
    .q1_ln1_pll_lock_o(Customized_PHY_Q1L1_q1_ln1_pll_lock_o),
    .q1_ln1_k_lock_o(Customized_PHY_Q1L1_q1_ln1_k_lock_o),
    .q1_ln1_word_align_link_o(Customized_PHY_Q1L1_q1_ln1_word_align_link_o),
    .q1_ln1_ready_o(Customized_PHY_Q1L1_q1_ln1_ready_o),
    .Q1_LANE1_FABRIC_RX_CLK(q1_lane1_fabric_rx_clk),
    .Q1_LANE1_RX_IF_FIFO_RDEN(q1_lane1_rx_if_fifo_rden),
    .Q1_LANE1_FABRIC_TX_CLK(q1_lane1_fabric_tx_clk),
    .Q1_FABRIC_LN1_TXDATA_I(q1_fabric_ln1_txdata_i[79:0]),
    .Q1_FABRIC_LN1_TX_VLD_IN(q1_fabric_ln1_tx_vld_in),
    .Q1_LANE1_FABRIC_C2I_CLK(q1_lane1_fabric_c2i_clk),
    .Q1_LANE1_CHBOND_START(q1_lane1_chbond_start),
    .Q1_FABRIC_LN1_RSTN_I(q1_fabric_ln1_rstn_i),
    .Q1_LANE1_PCS_RX_RST(q1_lane1_pcs_rx_rst),
    .Q1_LANE1_PCS_TX_RST(q1_lane1_pcs_tx_rst),
    .drp_addr_o(upar_arbiter_wrap_SerDes_Top_inst_drp_addr_i[143:120]),
    .drp_wren_o(upar_arbiter_wrap_SerDes_Top_inst_drp_wren_i[5]),
    .drp_wrdata_o(upar_arbiter_wrap_SerDes_Top_inst_drp_wrdata_i[191:160]),
    .drp_strb_o(upar_arbiter_wrap_SerDes_Top_inst_drp_strb_i[47:40]),
    .drp_rden_o(upar_arbiter_wrap_SerDes_Top_inst_drp_rden_i[5]),
    .drp_clk_o(Customized_PHY_Q1L1_drp_clk_o),
    .drp_ready_o(Customized_PHY_Q1L1_drp_ready_o),
    .drp_rdvld_o(Customized_PHY_Q1L1_drp_rdvld_o),
    .drp_rddata_o(Customized_PHY_Q1L1_drp_rddata_o[31:0]),
    .drp_resp_o(Customized_PHY_Q1L1_drp_resp_o),
    .q1_ln1_rx_clk_i(Customized_PHY_Q1L1_q1_ln1_rx_clk_i),
    .q1_ln1_rx_fifo_rden_i(Customized_PHY_Q1L1_q1_ln1_rx_fifo_rden_i),
    .q1_ln1_tx_clk_i(Customized_PHY_Q1L1_q1_ln1_tx_clk_i),
    .q1_ln1_tx_data_i(Customized_PHY_Q1L1_q1_ln1_tx_data_i[79:0]),
    .q1_ln1_tx_fifo_wren_i(Customized_PHY_Q1L1_q1_ln1_tx_fifo_wren_i),
    .q1_ln1_pma_rstn_i(Customized_PHY_Q1L1_q1_ln1_pma_rstn_i),
    .q1_ln1_pcs_rx_rst_i(Customized_PHY_Q1L1_q1_ln1_pcs_rx_rst_i),
    .q1_ln1_pcs_tx_rst_i(Customized_PHY_Q1L1_q1_ln1_pcs_tx_rst_i),
    .q1_ln1_cc_clk_i(Customized_PHY_Q1L1_q1_ln1_cc_clk_i),
    .Q1_LANE1_PCS_RX_O_FABRIC_CLK(q1_lane1_pcs_rx_o_fabric_clk),
    .Q1_FABRIC_LN1_RXDATA_O(q1_fabric_ln1_rxdata_o[87:0]),
    .Q1_LANE1_RX_IF_FIFO_RDUSEWD(q1_lane1_rx_if_fifo_rdusewd[4:0]),
    .Q1_LANE1_RX_IF_FIFO_AEMPTY(q1_lane1_rx_if_fifo_aempty),
    .Q1_LANE1_RX_IF_FIFO_EMPTY(q1_lane1_rx_if_fifo_empty),
    .Q1_FABRIC_LN1_RX_VLD_OUT(q1_fabric_ln1_rx_vld_out),
    .Q1_LANE1_PCS_TX_O_FABRIC_CLK(q1_lane1_pcs_tx_o_fabric_clk),
    .Q1_LANE1_TX_IF_FIFO_WRUSEWD(q1_lane1_tx_if_fifo_wrusewd[4:0]),
    .Q1_LANE1_TX_IF_FIFO_AFULL(q1_lane1_tx_if_fifo_afull),
    .Q1_LANE1_TX_IF_FIFO_FULL(q1_lane1_tx_if_fifo_full),
    .Q1_FABRIC_LANE1_CMU_CK_REF_O(q1_fabric_lane1_cmu_ck_ref_o),
    .Q1_FABRIC_LN1_ASTAT_O(q1_fabric_ln1_astat_o[5:0]),
    .Q1_FABRIC_LN1_PMA_RX_LOCK_O(q1_fabric_ln1_pma_rx_lock_o),
    .Q1_LANE1_ALIGN_LINK(q1_lane1_align_link),
    .Q1_LANE1_K_LOCK(q1_lane1_k_lock),
    .Q1_FABRIC_LANE1_CMU_OK_O(q1_fabric_lane1_cmu_ok_o),
    .Q1_FABRIC_LN1_STAT_O(q1_fabric_ln1_stat_o[12:0]),
    .Q1_FABRIC_CMU_CK_REF_O(q1_fabric_cmu_ck_ref_o),
    .Q1_FABRIC_CMU1_CK_REF_O(q1_fabric_cmu1_ck_ref_o),
    .Q1_FABRIC_CMU1_OK_O(q1_fabric_cmu1_ok_o),
    .Q1_FABRIC_CMU_OK_O(q1_fabric_cmu_ok_o),
    .drp_clk_i(upar_arbiter_wrap_SerDes_Top_inst_drp_clk_o[5]),
    .drp_ready_i(upar_arbiter_wrap_SerDes_Top_inst_drp_ready_o[5]),
    .drp_rdvld_i(upar_arbiter_wrap_SerDes_Top_inst_drp_rdvld_o[5]),
    .drp_rddata_i(upar_arbiter_wrap_SerDes_Top_inst_drp_rddata_o[191:160]),
    .drp_resp_i(upar_arbiter_wrap_SerDes_Top_inst_drp_resp_o[5]),
    .drp_addr_i(Customized_PHY_Q1L1_drp_addr_i[23:0]),
    .drp_wren_i(Customized_PHY_Q1L1_drp_wren_i),
    .drp_wrdata_i(Customized_PHY_Q1L1_drp_wrdata_i[31:0]),
    .drp_strb_i(Customized_PHY_Q1L1_drp_strb_i[7:0]),
    .drp_rden_i(Customized_PHY_Q1L1_drp_rden_i)
);

endmodule //SerDes_Top
