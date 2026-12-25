/* Machine-generated using Migen */
module eth_liteeth_glue(
	input [31:0] exts_haddr,
	input [2:0] exts_hburst,
	input [3:0] exts_hprot,
	input exts_hsel,
	input [2:0] exts_hsize,
	input [1:0] exts_htrans,
	input [31:0] exts_hwdata,
	input exts_hwrite,
	output [31:0] exts_hrdata,
	output exts_hreadyin,
	output exts_hresp,
	output ext_irq,
	input hclk,
	input hresetn,
	input rgmii_rxc,
	output rgmii_txc,
	input rgmii_rx_ctl,
	output rgmii_tx_ctl,
	input [3:0] rgmii_rxd,
	output [3:0] rgmii_txd,
	output mdc,
	inout MDIO,
	output phy_rst_n,
	output phy_clk_ref
);

wire sys_clk;
wire sys_rst;
reg [1:0] div = 2'd0;
wire tx_clk_125;
wire pll_lock;
wire pll_lock_status_status;
wire pll_lock_status_we;
reg pll_lock_status_re = 1'd0;
wire clock_pads_rx;
wire clock_pads_tx;
wire pads_tx_ctl;
wire [3:0] pads_tx_data;
wire pads_rx_ctl;
wire [3:0] pads_rx_data;
wire pads_mdc;
wire pads_rst_n;
reg crg_reset_storage = 1'd0;
reg crg_reset_re = 1'd0;
wire eth_rx_rst;
wire rx_cdc_flush;
wire eth_tx_clk;
wire eth_tx_rst;
reg [7:0] crg_txdelay_taps_storage = 8'd0;
wire crg_specials;
wire crg_reset0;
wire crg_reset1;
reg [8:0] crg_counter = 9'd0;
wire crg_counter_done;
wire crg_counter_ce;
wire tx_sink_valid;
wire tx_sink_ready;
wire tx_sink_first;
wire tx_sink_last;
wire [7:0] tx_sink_payload_data;
wire tx_sink_payload_last_be;
wire tx_sink_payload_error;
wire tx_tx_ctl_oddrx1f;
wire [3:0] tx_tx_data_oddrx1f;
wire tx_specials0;
wire tx_specials1;
wire tx_specials2;
wire tx_specials3;
wire tx_specials4;
reg liteethphyrgmiirx_source_valid = 1'd0;
wire liteethphyrgmiirx_source_ready;
reg liteethphyrgmiirx_source_first = 1'd0;
wire liteethphyrgmiirx_source_last;
reg [7:0] liteethphyrgmiirx_source_payload_data = 8'd0;
reg liteethphyrgmiirx_source_payload_last_be = 1'd0;
reg liteethphyrgmiirx_source_payload_error = 1'd0;
wire liteethphyrgmiirx_rx_ctl_delayf;
wire liteethphyrgmiirx_rx_ctl;
wire [3:0] liteethphyrgmiirx_rx_data_delayf;
wire [7:0] liteethphyrgmiirx_rx_data;
wire liteethphyrgmiirx0;
wire liteethphyrgmiirx_specials;
wire liteethphyrgmiirx1;
wire liteethphyrgmiirx2;
wire liteethphyrgmiirx3;
wire liteethphyrgmiirx4;
reg liteethphyrgmiirx_rx_ctl_d = 1'd0;
wire liteethphyrgmiirx_last;
wire mdc1;
wire _w_oe;
wire _w_w;
reg [2:0] _w_storage = 3'd0;
reg _w_re = 1'd0;
reg _r_r = 1'd0;
reg _r_status;
wire _r_we;
reg _r_re = 1'd0;
wire data_w;
wire data_oe;
wire data_r;
wire core_sink_valid;
wire core_sink_ready;
wire core_sink_first;
wire core_sink_last;
wire [31:0] core_sink_payload_data;
wire [3:0] core_sink_payload_last_be;
wire [3:0] core_sink_payload_error;
wire core_source_valid;
wire core_source_ready;
wire core_source_first;
wire core_source_last;
wire [31:0] core_source_payload_data;
wire [3:0] core_source_payload_last_be;
wire [3:0] core_source_payload_error;
reg core_status = 1'd1;
wire core_we;
reg core_re = 1'd0;
wire core_tx_cdc_sink_sink_valid;
wire core_tx_cdc_sink_sink_ready;
wire core_tx_cdc_sink_sink_first;
wire core_tx_cdc_sink_sink_last;
wire [31:0] core_tx_cdc_sink_sink_payload_data;
wire [3:0] core_tx_cdc_sink_sink_payload_last_be;
wire [3:0] core_tx_cdc_sink_sink_payload_error;
wire core_tx_cdc_source_source_valid;
wire core_tx_cdc_source_source_ready;
wire core_tx_cdc_source_source_first;
wire core_tx_cdc_source_source_last;
wire [31:0] core_tx_cdc_source_source_payload_data;
wire [3:0] core_tx_cdc_source_source_payload_last_be;
wire [3:0] core_tx_cdc_source_source_payload_error;
wire core_tx_cdc_cdc_sink_valid;
wire core_tx_cdc_cdc_sink_ready;
wire core_tx_cdc_cdc_sink_first;
wire core_tx_cdc_cdc_sink_last;
wire [31:0] core_tx_cdc_cdc_sink_payload_data;
wire [3:0] core_tx_cdc_cdc_sink_payload_last_be;
wire [3:0] core_tx_cdc_cdc_sink_payload_error;
wire core_tx_cdc_cdc_source_valid;
wire core_tx_cdc_cdc_source_ready;
wire core_tx_cdc_cdc_source_first;
wire core_tx_cdc_cdc_source_last;
wire [31:0] core_tx_cdc_cdc_source_payload_data;
wire [3:0] core_tx_cdc_cdc_source_payload_last_be;
wire [3:0] core_tx_cdc_cdc_source_payload_error;
wire core_tx_cdc_cdc_depth_bits_we;
wire core_tx_cdc_cdc_depth_bits_writable;
wire core_tx_cdc_cdc_depth_bits_re;
wire core_tx_cdc_cdc_depth_bits_readable;
wire [41:0] core_tx_cdc_cdc_depth_bits_din;
wire [41:0] core_tx_cdc_cdc_depth_bits_dout;
wire core_tx_cdc_cdc_produce_ce;
(* no_retiming = "true" *) reg [5:0] core_tx_cdc_cdc_produce_q = 6'd0;
wire [5:0] core_tx_cdc_cdc_produce_q_next;
reg [5:0] core_tx_cdc_cdc_produce_q_binary = 6'd0;
reg [5:0] core_tx_cdc_cdc_produce_q_next_binary;
wire core_tx_cdc_cdc_consume_ce;
(* no_retiming = "true" *) reg [5:0] core_tx_cdc_cdc_consume_q = 6'd0;
wire [5:0] core_tx_cdc_cdc_consume_q_next;
reg [5:0] core_tx_cdc_cdc_consume_q_binary = 6'd0;
reg [5:0] core_tx_cdc_cdc_consume_q_next_binary;
wire [5:0] core_tx_cdc_cdc_produce_rdomain;
wire [5:0] core_tx_cdc_cdc_consume_wdomain;
wire [4:0] core_tx_cdc_cdc_wrport_adr;
wire [41:0] core_tx_cdc_cdc_wrport_dat_r;
wire core_tx_cdc_cdc_wrport_we;
wire [41:0] core_tx_cdc_cdc_wrport_dat_w;
wire [4:0] core_tx_cdc_cdc_rdport_adr;
wire [41:0] core_tx_cdc_cdc_rdport_dat_r;
wire [31:0] core_tx_cdc_cdc_fifo_in_payload_data;
wire [3:0] core_tx_cdc_cdc_fifo_in_payload_last_be;
wire [3:0] core_tx_cdc_cdc_fifo_in_payload_error;
wire core_tx_cdc_cdc_fifo_in_first;
wire core_tx_cdc_cdc_fifo_in_last;
wire [31:0] core_tx_cdc_cdc_fifo_out_payload_data;
wire [3:0] core_tx_cdc_cdc_fifo_out_payload_last_be;
wire [3:0] core_tx_cdc_cdc_fifo_out_payload_error;
wire core_tx_cdc_cdc_fifo_out_first;
wire core_tx_cdc_cdc_fifo_out_last;
wire core_tx_converter_sink_valid;
wire core_tx_converter_sink_ready;
wire core_tx_converter_sink_first;
wire core_tx_converter_sink_last;
wire [31:0] core_tx_converter_sink_payload_data;
wire [3:0] core_tx_converter_sink_payload_last_be;
wire [3:0] core_tx_converter_sink_payload_error;
wire core_tx_converter_source_valid;
wire core_tx_converter_source_ready;
wire core_tx_converter_source_first;
wire core_tx_converter_source_last;
wire [7:0] core_tx_converter_source_payload_data;
wire core_tx_converter_source_payload_last_be;
wire core_tx_converter_source_payload_error;
wire core_tx_converter_converter_sink_valid;
wire core_tx_converter_converter_sink_ready;
wire core_tx_converter_converter_sink_first;
wire core_tx_converter_converter_sink_last;
reg [39:0] core_tx_converter_converter_sink_payload_data;
wire core_tx_converter_converter_source_valid;
wire core_tx_converter_converter_source_ready;
wire core_tx_converter_converter_source_first;
wire core_tx_converter_converter_source_last;
reg [9:0] core_tx_converter_converter_source_payload_data;
wire core_tx_converter_converter_source_payload_valid_token_count;
reg [1:0] core_tx_converter_converter_mux = 2'd0;
wire core_tx_converter_converter_first;
wire core_tx_converter_converter_last;
wire core_tx_converter_source_source_valid;
wire core_tx_converter_source_source_ready;
wire core_tx_converter_source_source_first;
wire core_tx_converter_source_source_last;
wire [9:0] core_tx_converter_source_source_payload_data;
wire core_tx_last_be_sink_sink_valid;
wire core_tx_last_be_sink_sink_ready;
wire core_tx_last_be_sink_sink_first;
wire core_tx_last_be_sink_sink_last;
wire [7:0] core_tx_last_be_sink_sink_payload_data;
wire core_tx_last_be_sink_sink_payload_last_be;
wire core_tx_last_be_sink_sink_payload_error;
wire core_tx_last_be_source_source_valid;
wire core_tx_last_be_source_source_ready;
wire core_tx_last_be_source_source_first;
wire core_tx_last_be_source_source_last;
wire [7:0] core_tx_last_be_source_source_payload_data;
wire core_tx_last_be_source_source_payload_last_be;
wire core_tx_last_be_source_source_payload_error;
wire core_tx_last_be_last_handler_sink_valid;
reg core_tx_last_be_last_handler_sink_ready;
wire core_tx_last_be_last_handler_sink_first;
wire core_tx_last_be_last_handler_sink_last;
wire [7:0] core_tx_last_be_last_handler_sink_payload_data;
wire core_tx_last_be_last_handler_sink_payload_last_be;
wire core_tx_last_be_last_handler_sink_payload_error;
reg core_tx_last_be_last_handler_source_valid;
wire core_tx_last_be_last_handler_source_ready;
reg core_tx_last_be_last_handler_source_first;
reg core_tx_last_be_last_handler_source_last;
reg [7:0] core_tx_last_be_last_handler_source_payload_data;
reg core_tx_last_be_last_handler_source_payload_last_be;
reg core_tx_last_be_last_handler_source_payload_error;
wire core_tx_padding_sink_valid;
reg core_tx_padding_sink_ready;
wire core_tx_padding_sink_first;
wire core_tx_padding_sink_last;
wire [7:0] core_tx_padding_sink_payload_data;
wire core_tx_padding_sink_payload_last_be;
wire core_tx_padding_sink_payload_error;
reg core_tx_padding_source_valid;
wire core_tx_padding_source_ready;
reg core_tx_padding_source_first;
reg core_tx_padding_source_last;
reg [7:0] core_tx_padding_source_payload_data;
reg core_tx_padding_source_payload_last_be;
reg core_tx_padding_source_payload_error;
reg [15:0] core_tx_padding_counter = 16'd0;
wire core_tx_padding_counter_done;
wire core_tx_crc_sink_valid;
reg core_tx_crc_sink_ready;
wire core_tx_crc_sink_first;
wire core_tx_crc_sink_last;
wire [7:0] core_tx_crc_sink_payload_data;
wire core_tx_crc_sink_payload_last_be;
wire core_tx_crc_sink_payload_error;
reg core_tx_crc_source_valid;
wire core_tx_crc_source_ready;
reg core_tx_crc_source_first;
reg core_tx_crc_source_last;
reg [7:0] core_tx_crc_source_payload_data;
reg core_tx_crc_source_payload_last_be;
reg core_tx_crc_source_payload_error;
reg [31:0] core_tx_crc_crc_packet = 32'd0;
reg core_tx_crc_last_be = 1'd0;
wire [7:0] core_tx_crc_data0;
wire core_tx_crc_be;
reg [31:0] core_tx_crc_value;
reg core_tx_crc_error;
wire [7:0] core_tx_crc_data1;
wire [31:0] core_tx_crc_crc_prev;
reg [31:0] core_tx_crc_crc_next;
reg [31:0] core_tx_crc_reg = 32'd4294967295;
reg core_tx_crc_ce;
reg core_tx_crc_reset;
reg [1:0] core_tx_crc_cnt = 2'd3;
wire core_tx_crc_cnt_done;
reg core_tx_crc_fsm_is_ongoing;
reg core_tx_crc_sync_is_ongoing;
wire core_tx_crc_sink_sink_valid;
wire core_tx_crc_sink_sink_ready;
wire core_tx_crc_sink_sink_first;
wire core_tx_crc_sink_sink_last;
wire [7:0] core_tx_crc_sink_sink_payload_data;
wire core_tx_crc_sink_sink_payload_last_be;
wire core_tx_crc_sink_sink_payload_error;
wire core_tx_crc_source_source_valid;
wire core_tx_crc_source_source_ready;
wire core_tx_crc_source_source_first;
wire core_tx_crc_source_source_last;
wire [7:0] core_tx_crc_source_source_payload_data;
wire core_tx_crc_source_source_payload_last_be;
wire core_tx_crc_source_source_payload_error;
wire core_tx_crc_pipe_valid_sink_valid;
wire core_tx_crc_pipe_valid_sink_ready;
wire core_tx_crc_pipe_valid_sink_first;
wire core_tx_crc_pipe_valid_sink_last;
wire [7:0] core_tx_crc_pipe_valid_sink_payload_data;
wire core_tx_crc_pipe_valid_sink_payload_last_be;
wire core_tx_crc_pipe_valid_sink_payload_error;
reg core_tx_crc_pipe_valid_source_valid = 1'd0;
wire core_tx_crc_pipe_valid_source_ready;
reg core_tx_crc_pipe_valid_source_first = 1'd0;
reg core_tx_crc_pipe_valid_source_last = 1'd0;
reg [7:0] core_tx_crc_pipe_valid_source_payload_data = 8'd0;
reg core_tx_crc_pipe_valid_source_payload_last_be = 1'd0;
reg core_tx_crc_pipe_valid_source_payload_error = 1'd0;
wire core_tx_preamble_sink_valid;
reg core_tx_preamble_sink_ready;
wire core_tx_preamble_sink_first;
wire core_tx_preamble_sink_last;
wire [7:0] core_tx_preamble_sink_payload_data;
wire core_tx_preamble_sink_payload_last_be;
wire core_tx_preamble_sink_payload_error;
reg core_tx_preamble_source_valid;
wire core_tx_preamble_source_ready;
reg core_tx_preamble_source_first;
reg core_tx_preamble_source_last;
reg [7:0] core_tx_preamble_source_payload_data;
wire core_tx_preamble_source_payload_last_be;
reg core_tx_preamble_source_payload_error;
reg [63:0] core_tx_preamble_preamble = 64'd15372286728091293013;
reg [2:0] core_tx_preamble_count = 3'd0;
wire core_tx_gap_sink_valid;
reg core_tx_gap_sink_ready;
wire core_tx_gap_sink_first;
wire core_tx_gap_sink_last;
wire [7:0] core_tx_gap_sink_payload_data;
wire core_tx_gap_sink_payload_last_be;
wire core_tx_gap_sink_payload_error;
reg core_tx_gap_source_valid;
wire core_tx_gap_source_ready;
reg core_tx_gap_source_first;
reg core_tx_gap_source_last;
reg [7:0] core_tx_gap_source_payload_data;
reg core_tx_gap_source_payload_last_be;
reg core_tx_gap_source_payload_error;
reg [3:0] core_tx_gap_counter = 4'd0;
reg [31:0] core_preamble_errors_status = 32'd0;
wire core_preamble_errors_we;
reg core_preamble_errors_re = 1'd0;
reg [31:0] core_crc_errors_status = 32'd0;
wire core_crc_errors_we;
reg core_crc_errors_re = 1'd0;
wire core_rx_preamble_sink_valid;
reg core_rx_preamble_sink_ready;
wire core_rx_preamble_sink_first;
wire core_rx_preamble_sink_last;
wire [7:0] core_rx_preamble_sink_payload_data;
wire core_rx_preamble_sink_payload_last_be;
wire core_rx_preamble_sink_payload_error;
reg core_rx_preamble_source_valid;
wire core_rx_preamble_source_ready;
reg core_rx_preamble_source_first;
reg core_rx_preamble_source_last;
wire [7:0] core_rx_preamble_source_payload_data;
wire core_rx_preamble_source_payload_last_be;
reg core_rx_preamble_source_payload_error;
reg core_rx_preamble_error;
reg [63:0] core_rx_preamble_preamble = 64'd15372286728091293013;
wire core_pulsesynchronizer0_i;
wire core_pulsesynchronizer0_o;
reg core_pulsesynchronizer0_toggle_i = 1'd0;
wire core_pulsesynchronizer0_toggle_o;
reg core_pulsesynchronizer0_toggle_o_r = 1'd0;
wire core_liteethmaccrc32checker_sink_sink_valid;
reg core_liteethmaccrc32checker_sink_sink_ready;
wire core_liteethmaccrc32checker_sink_sink_first;
wire core_liteethmaccrc32checker_sink_sink_last;
wire [7:0] core_liteethmaccrc32checker_sink_sink_payload_data;
wire core_liteethmaccrc32checker_sink_sink_payload_last_be;
wire core_liteethmaccrc32checker_sink_sink_payload_error;
reg core_liteethmaccrc32checker_source_source_valid;
wire core_liteethmaccrc32checker_source_source_ready;
wire core_liteethmaccrc32checker_source_source_first;
reg core_liteethmaccrc32checker_source_source_last;
wire [7:0] core_liteethmaccrc32checker_source_source_payload_data;
reg core_liteethmaccrc32checker_source_source_payload_last_be;
reg core_liteethmaccrc32checker_source_source_payload_error;
reg core_liteethmaccrc32checker_error;
wire [7:0] core_liteethmaccrc32checker_crc_data0;
wire core_liteethmaccrc32checker_crc_be;
reg [31:0] core_liteethmaccrc32checker_crc_value;
reg core_liteethmaccrc32checker_crc_error0;
wire [7:0] core_liteethmaccrc32checker_crc_data1;
wire [31:0] core_liteethmaccrc32checker_crc_crc_prev;
reg [31:0] core_liteethmaccrc32checker_crc_crc_next;
reg [31:0] core_liteethmaccrc32checker_crc_reg = 32'd4294967295;
reg core_liteethmaccrc32checker_crc_ce;
reg core_liteethmaccrc32checker_crc_reset;
reg core_liteethmaccrc32checker_fifo_sink_valid;
wire core_liteethmaccrc32checker_fifo_sink_ready;
wire core_liteethmaccrc32checker_fifo_sink_first;
wire core_liteethmaccrc32checker_fifo_sink_last;
wire [7:0] core_liteethmaccrc32checker_fifo_sink_payload_data;
wire core_liteethmaccrc32checker_fifo_sink_payload_last_be;
wire core_liteethmaccrc32checker_fifo_sink_payload_error;
wire core_liteethmaccrc32checker_fifo_source_valid;
reg core_liteethmaccrc32checker_fifo_source_ready;
wire core_liteethmaccrc32checker_fifo_source_first;
wire core_liteethmaccrc32checker_fifo_source_last;
wire [7:0] core_liteethmaccrc32checker_fifo_source_payload_data;
wire core_liteethmaccrc32checker_fifo_source_payload_last_be;
wire core_liteethmaccrc32checker_fifo_source_payload_error;
wire core_liteethmaccrc32checker_fifo_level_we;
wire core_liteethmaccrc32checker_fifo_level_writable;
wire core_liteethmaccrc32checker_fifo_level_re;
wire core_liteethmaccrc32checker_fifo_level_readable;
wire [11:0] core_liteethmaccrc32checker_fifo_level_din;
wire [11:0] core_liteethmaccrc32checker_fifo_level_dout;
reg [2:0] core_liteethmaccrc32checker_fifo_level = 3'd0;
reg core_liteethmaccrc32checker_fifo_replace = 1'd0;
reg [2:0] core_liteethmaccrc32checker_fifo_produce = 3'd0;
reg [2:0] core_liteethmaccrc32checker_fifo_consume = 3'd0;
reg [2:0] core_liteethmaccrc32checker_fifo_wrport_adr;
wire [11:0] core_liteethmaccrc32checker_fifo_wrport_dat_r;
wire core_liteethmaccrc32checker_fifo_wrport_we;
wire [11:0] core_liteethmaccrc32checker_fifo_wrport_dat_w;
wire core_liteethmaccrc32checker_fifo_do_read;
wire [2:0] core_liteethmaccrc32checker_fifo_rdport_adr;
wire [11:0] core_liteethmaccrc32checker_fifo_rdport_dat_r;
wire [7:0] core_liteethmaccrc32checker_fifo_fifo_in_payload_data;
wire core_liteethmaccrc32checker_fifo_fifo_in_payload_last_be;
wire core_liteethmaccrc32checker_fifo_fifo_in_payload_error;
wire core_liteethmaccrc32checker_fifo_fifo_in_first;
wire core_liteethmaccrc32checker_fifo_fifo_in_last;
wire [7:0] core_liteethmaccrc32checker_fifo_fifo_out_payload_data;
wire core_liteethmaccrc32checker_fifo_fifo_out_payload_last_be;
wire core_liteethmaccrc32checker_fifo_fifo_out_payload_error;
wire core_liteethmaccrc32checker_fifo_fifo_out_first;
wire core_liteethmaccrc32checker_fifo_fifo_out_last;
reg core_liteethmaccrc32checker_fifo_reset;
wire core_liteethmaccrc32checker_fifo_in;
wire core_liteethmaccrc32checker_fifo_out;
wire core_liteethmaccrc32checker_fifo_full;
reg core_liteethmaccrc32checker_last_be = 1'd0;
reg core_liteethmaccrc32checker_crc_error1 = 1'd0;
wire core_bufferizeendpoints_sink_sink_valid;
wire core_bufferizeendpoints_sink_sink_ready;
wire core_bufferizeendpoints_sink_sink_first;
wire core_bufferizeendpoints_sink_sink_last;
wire [7:0] core_bufferizeendpoints_sink_sink_payload_data;
wire core_bufferizeendpoints_sink_sink_payload_last_be;
wire core_bufferizeendpoints_sink_sink_payload_error;
wire core_bufferizeendpoints_source_source_valid;
wire core_bufferizeendpoints_source_source_ready;
wire core_bufferizeendpoints_source_source_first;
wire core_bufferizeendpoints_source_source_last;
wire [7:0] core_bufferizeendpoints_source_source_payload_data;
wire core_bufferizeendpoints_source_source_payload_last_be;
wire core_bufferizeendpoints_source_source_payload_error;
wire core_bufferizeendpoints_pipe_valid_sink_valid;
wire core_bufferizeendpoints_pipe_valid_sink_ready;
wire core_bufferizeendpoints_pipe_valid_sink_first;
wire core_bufferizeendpoints_pipe_valid_sink_last;
wire [7:0] core_bufferizeendpoints_pipe_valid_sink_payload_data;
wire core_bufferizeendpoints_pipe_valid_sink_payload_last_be;
wire core_bufferizeendpoints_pipe_valid_sink_payload_error;
reg core_bufferizeendpoints_pipe_valid_source_valid = 1'd0;
wire core_bufferizeendpoints_pipe_valid_source_ready;
reg core_bufferizeendpoints_pipe_valid_source_first = 1'd0;
reg core_bufferizeendpoints_pipe_valid_source_last = 1'd0;
reg [7:0] core_bufferizeendpoints_pipe_valid_source_payload_data = 8'd0;
reg core_bufferizeendpoints_pipe_valid_source_payload_last_be = 1'd0;
reg core_bufferizeendpoints_pipe_valid_source_payload_error = 1'd0;
wire core_pulsesynchronizer1_i;
wire core_pulsesynchronizer1_o;
reg core_pulsesynchronizer1_toggle_i = 1'd0;
wire core_pulsesynchronizer1_toggle_o;
reg core_pulsesynchronizer1_toggle_o_r = 1'd0;
wire core_rx_padding_sink_valid;
wire core_rx_padding_sink_ready;
wire core_rx_padding_sink_first;
wire core_rx_padding_sink_last;
wire [7:0] core_rx_padding_sink_payload_data;
wire core_rx_padding_sink_payload_last_be;
wire core_rx_padding_sink_payload_error;
wire core_rx_padding_source_valid;
wire core_rx_padding_source_ready;
wire core_rx_padding_source_first;
wire core_rx_padding_source_last;
wire [7:0] core_rx_padding_source_payload_data;
wire core_rx_padding_source_payload_last_be;
wire core_rx_padding_source_payload_error;
wire core_rx_last_be_sink_valid;
wire core_rx_last_be_sink_ready;
wire core_rx_last_be_sink_first;
wire core_rx_last_be_sink_last;
wire [7:0] core_rx_last_be_sink_payload_data;
wire core_rx_last_be_sink_payload_last_be;
wire core_rx_last_be_sink_payload_error;
wire core_rx_last_be_source_valid;
wire core_rx_last_be_source_ready;
wire core_rx_last_be_source_first;
wire core_rx_last_be_source_last;
wire [7:0] core_rx_last_be_source_payload_data;
reg core_rx_last_be_source_payload_last_be;
wire core_rx_last_be_source_payload_error;
wire core_rx_converter_sink_valid;
wire core_rx_converter_sink_ready;
wire core_rx_converter_sink_first;
wire core_rx_converter_sink_last;
wire [7:0] core_rx_converter_sink_payload_data;
wire core_rx_converter_sink_payload_last_be;
wire core_rx_converter_sink_payload_error;
wire core_rx_converter_source_valid;
wire core_rx_converter_source_ready;
wire core_rx_converter_source_first;
wire core_rx_converter_source_last;
reg [31:0] core_rx_converter_source_payload_data;
reg [3:0] core_rx_converter_source_payload_last_be;
reg [3:0] core_rx_converter_source_payload_error;
wire core_rx_converter_converter_sink_valid;
wire core_rx_converter_converter_sink_ready;
wire core_rx_converter_converter_sink_first;
wire core_rx_converter_converter_sink_last;
wire [9:0] core_rx_converter_converter_sink_payload_data;
wire core_rx_converter_converter_source_valid;
wire core_rx_converter_converter_source_ready;
reg core_rx_converter_converter_source_first = 1'd0;
reg core_rx_converter_converter_source_last = 1'd0;
reg [39:0] core_rx_converter_converter_source_payload_data = 40'd0;
reg [2:0] core_rx_converter_converter_source_payload_valid_token_count = 3'd0;
reg [1:0] core_rx_converter_converter_demux = 2'd0;
wire core_rx_converter_converter_load_part;
reg core_rx_converter_converter_strobe_all = 1'd0;
wire core_rx_converter_source_source_valid;
wire core_rx_converter_source_source_ready;
wire core_rx_converter_source_source_first;
wire core_rx_converter_source_source_last;
wire [39:0] core_rx_converter_source_source_payload_data;
wire core_rx_cdc_sink_sink_valid;
wire core_rx_cdc_sink_sink_ready;
wire core_rx_cdc_sink_sink_first;
wire core_rx_cdc_sink_sink_last;
wire [31:0] core_rx_cdc_sink_sink_payload_data;
wire [3:0] core_rx_cdc_sink_sink_payload_last_be;
wire [3:0] core_rx_cdc_sink_sink_payload_error;
wire core_rx_cdc_source_source_valid;
wire core_rx_cdc_source_source_ready;
wire core_rx_cdc_source_source_first;
wire core_rx_cdc_source_source_last;
wire [31:0] core_rx_cdc_source_source_payload_data;
wire [3:0] core_rx_cdc_source_source_payload_last_be;
wire [3:0] core_rx_cdc_source_source_payload_error;
wire core_rx_cdc_cdc_sink_valid;
wire core_rx_cdc_cdc_sink_ready;
wire core_rx_cdc_cdc_sink_first;
wire core_rx_cdc_cdc_sink_last;
wire [31:0] core_rx_cdc_cdc_sink_payload_data;
wire [3:0] core_rx_cdc_cdc_sink_payload_last_be;
wire [3:0] core_rx_cdc_cdc_sink_payload_error;
wire core_rx_cdc_cdc_source_valid;
wire core_rx_cdc_cdc_source_ready;
wire core_rx_cdc_cdc_source_first;
wire core_rx_cdc_cdc_source_last;
wire [31:0] core_rx_cdc_cdc_source_payload_data;
wire [3:0] core_rx_cdc_cdc_source_payload_last_be;
wire [3:0] core_rx_cdc_cdc_source_payload_error;
wire core_rx_cdc_cdc_depth_bits_we;
wire core_rx_cdc_cdc_depth_bits_writable;
wire core_rx_cdc_cdc_depth_bits_re;
wire core_rx_cdc_cdc_depth_bits_readable;
wire [41:0] core_rx_cdc_cdc_depth_bits_din;
wire [41:0] core_rx_cdc_cdc_depth_bits_dout;
wire core_rx_cdc_cdc_produce_ce;
(* no_retiming = "true" *) reg [5:0] core_rx_cdc_cdc_produce_q = 6'd0;
wire [5:0] core_rx_cdc_cdc_produce_q_next;
reg [5:0] core_rx_cdc_cdc_produce_q_binary = 6'd0;
reg [5:0] core_rx_cdc_cdc_produce_q_next_binary;
wire core_rx_cdc_cdc_consume_ce;
(* no_retiming = "true" *) reg [5:0] core_rx_cdc_cdc_consume_q = 6'd0;
wire [5:0] core_rx_cdc_cdc_consume_q_next;
reg [5:0] core_rx_cdc_cdc_consume_q_binary = 6'd0;
reg [5:0] core_rx_cdc_cdc_consume_q_next_binary;
wire [5:0] core_rx_cdc_cdc_produce_rdomain;
wire [5:0] core_rx_cdc_cdc_consume_wdomain;
wire [4:0] core_rx_cdc_cdc_wrport_adr;
wire [41:0] core_rx_cdc_cdc_wrport_dat_r;
wire core_rx_cdc_cdc_wrport_we;
wire [41:0] core_rx_cdc_cdc_wrport_dat_w;
wire [4:0] core_rx_cdc_cdc_rdport_adr;
wire [41:0] core_rx_cdc_cdc_rdport_dat_r;
wire [31:0] core_rx_cdc_cdc_fifo_in_payload_data;
wire [3:0] core_rx_cdc_cdc_fifo_in_payload_last_be;
wire [3:0] core_rx_cdc_cdc_fifo_in_payload_error;
wire core_rx_cdc_cdc_fifo_in_first;
wire core_rx_cdc_cdc_fifo_in_last;
wire [31:0] core_rx_cdc_cdc_fifo_out_payload_data;
wire [3:0] core_rx_cdc_cdc_fifo_out_payload_last_be;
wire [3:0] core_rx_cdc_cdc_fifo_out_payload_error;
wire core_rx_cdc_cdc_fifo_out_first;
wire core_rx_cdc_cdc_fifo_out_last;
wire wishbone_interface_sink_valid;
wire wishbone_interface_sink_ready;
wire wishbone_interface_sink_first;
wire wishbone_interface_sink_last;
wire [31:0] wishbone_interface_sink_payload_data;
wire [3:0] wishbone_interface_sink_payload_last_be;
wire [3:0] wishbone_interface_sink_payload_error;
wire wishbone_interface_source_valid;
wire wishbone_interface_source_ready;
wire wishbone_interface_source_first;
wire wishbone_interface_source_last;
wire [31:0] wishbone_interface_source_payload_data;
wire [3:0] wishbone_interface_source_payload_last_be;
wire [3:0] wishbone_interface_source_payload_error;
wire [29:0] wishbone_interface_bus_rx_adr;
wire [31:0] wishbone_interface_bus_rx_dat_w;
wire [31:0] wishbone_interface_bus_rx_dat_r;
wire [3:0] wishbone_interface_bus_rx_sel;
wire wishbone_interface_bus_rx_cyc;
wire wishbone_interface_bus_rx_stb;
wire wishbone_interface_bus_rx_ack;
wire wishbone_interface_bus_rx_we;
wire [2:0] wishbone_interface_bus_rx_cti;
wire [1:0] wishbone_interface_bus_rx_bte;
wire wishbone_interface_bus_rx_err;
wire [29:0] wishbone_interface_bus_tx_adr;
wire [31:0] wishbone_interface_bus_tx_dat_w;
wire [31:0] wishbone_interface_bus_tx_dat_r;
wire [3:0] wishbone_interface_bus_tx_sel;
wire wishbone_interface_bus_tx_cyc;
wire wishbone_interface_bus_tx_stb;
wire wishbone_interface_bus_tx_ack;
wire wishbone_interface_bus_tx_we;
wire [2:0] wishbone_interface_bus_tx_cti;
wire [1:0] wishbone_interface_bus_tx_bte;
wire wishbone_interface_bus_tx_err;
wire wishbone_interface_writer_sink_sink_valid;
reg wishbone_interface_writer_sink_sink_ready = 1'd1;
wire wishbone_interface_writer_sink_sink_first;
wire wishbone_interface_writer_sink_sink_last;
wire [31:0] wishbone_interface_writer_sink_sink_payload_data;
wire [3:0] wishbone_interface_writer_sink_sink_payload_last_be;
wire [3:0] wishbone_interface_writer_sink_sink_payload_error;
wire [2:0] wishbone_interface_writer_slot_status;
wire wishbone_interface_writer_slot_we;
reg wishbone_interface_writer_slot_re = 1'd0;
wire [10:0] wishbone_interface_writer_length_status;
wire wishbone_interface_writer_length_we;
reg wishbone_interface_writer_length_re = 1'd0;
reg [31:0] wishbone_interface_writer_errors_status = 32'd0;
wire wishbone_interface_writer_errors_we;
reg wishbone_interface_writer_errors_re = 1'd0;
wire wishbone_interface_writer_irq;
wire wishbone_interface_writer_available_status;
wire wishbone_interface_writer_available_pending;
wire wishbone_interface_writer_available_trigger;
reg wishbone_interface_writer_available_clear;
wire wishbone_interface_writer_write_status_available;
wire wishbone_interface_writer_write_status_status;
wire wishbone_interface_writer_write_status_we;
reg wishbone_interface_writer_write_status_re = 1'd0;
wire wishbone_interface_writer_write_pending_available;
wire wishbone_interface_writer_write_pending_status;
wire wishbone_interface_writer_write_pending_we;
reg wishbone_interface_writer_write_pending_re = 1'd0;
reg wishbone_interface_writer_write_pending_r = 1'd0;
wire wishbone_interface_writer_write_enable_available;
reg wishbone_interface_writer_write_enable_storage = 1'd0;
reg wishbone_interface_writer_write_enable_re = 1'd0;
reg wishbone_interface_writer_write;
reg [2:0] wishbone_interface_writer_slot = 3'd0;
reg [10:0] wishbone_interface_writer_length = 11'd0;
reg [3:0] wishbone_interface_writer_length_inc;
reg wishbone_interface_writer_stat_fifo_sink_valid;
wire wishbone_interface_writer_stat_fifo_sink_ready;
reg wishbone_interface_writer_stat_fifo_sink_first = 1'd0;
reg wishbone_interface_writer_stat_fifo_sink_last = 1'd0;
reg [2:0] wishbone_interface_writer_stat_fifo_sink_payload_slot;
reg [10:0] wishbone_interface_writer_stat_fifo_sink_payload_length;
wire wishbone_interface_writer_stat_fifo_source_valid;
wire wishbone_interface_writer_stat_fifo_source_ready;
wire wishbone_interface_writer_stat_fifo_source_first;
wire wishbone_interface_writer_stat_fifo_source_last;
wire [2:0] wishbone_interface_writer_stat_fifo_source_payload_slot;
wire [10:0] wishbone_interface_writer_stat_fifo_source_payload_length;
wire wishbone_interface_writer_stat_fifo_level_we;
wire wishbone_interface_writer_stat_fifo_level_writable;
wire wishbone_interface_writer_stat_fifo_level_re;
wire wishbone_interface_writer_stat_fifo_level_readable;
wire [15:0] wishbone_interface_writer_stat_fifo_level_din;
wire [15:0] wishbone_interface_writer_stat_fifo_level_dout;
reg [3:0] wishbone_interface_writer_stat_fifo_level = 4'd0;
reg wishbone_interface_writer_stat_fifo_replace = 1'd0;
reg [2:0] wishbone_interface_writer_stat_fifo_produce = 3'd0;
reg [2:0] wishbone_interface_writer_stat_fifo_consume = 3'd0;
reg [2:0] wishbone_interface_writer_stat_fifo_wrport_adr;
wire [15:0] wishbone_interface_writer_stat_fifo_wrport_dat_r;
wire wishbone_interface_writer_stat_fifo_wrport_we;
wire [15:0] wishbone_interface_writer_stat_fifo_wrport_dat_w;
wire wishbone_interface_writer_stat_fifo_do_read;
wire [2:0] wishbone_interface_writer_stat_fifo_rdport_adr;
wire [15:0] wishbone_interface_writer_stat_fifo_rdport_dat_r;
wire [2:0] wishbone_interface_writer_stat_fifo_fifo_in_payload_slot;
wire [10:0] wishbone_interface_writer_stat_fifo_fifo_in_payload_length;
wire wishbone_interface_writer_stat_fifo_fifo_in_first;
wire wishbone_interface_writer_stat_fifo_fifo_in_last;
wire [2:0] wishbone_interface_writer_stat_fifo_fifo_out_payload_slot;
wire [10:0] wishbone_interface_writer_stat_fifo_fifo_out_payload_length;
wire wishbone_interface_writer_stat_fifo_fifo_out_first;
wire wishbone_interface_writer_stat_fifo_fifo_out_last;
wire [31:0] wishbone_interface_writer_wr_data;
reg [8:0] wishbone_interface_writer_memory0_adr;
wire [31:0] wishbone_interface_writer_memory0_dat_r;
reg wishbone_interface_writer_memory0_we;
reg [31:0] wishbone_interface_writer_memory0_dat_w;
reg [8:0] wishbone_interface_writer_memory1_adr;
wire [31:0] wishbone_interface_writer_memory1_dat_r;
reg wishbone_interface_writer_memory1_we;
reg [31:0] wishbone_interface_writer_memory1_dat_w;
reg [8:0] wishbone_interface_writer_memory2_adr;
wire [31:0] wishbone_interface_writer_memory2_dat_r;
reg wishbone_interface_writer_memory2_we;
reg [31:0] wishbone_interface_writer_memory2_dat_w;
reg [8:0] wishbone_interface_writer_memory3_adr;
wire [31:0] wishbone_interface_writer_memory3_dat_r;
reg wishbone_interface_writer_memory3_we;
reg [31:0] wishbone_interface_writer_memory3_dat_w;
reg [8:0] wishbone_interface_writer_memory4_adr;
wire [31:0] wishbone_interface_writer_memory4_dat_r;
reg wishbone_interface_writer_memory4_we;
reg [31:0] wishbone_interface_writer_memory4_dat_w;
reg [8:0] wishbone_interface_writer_memory5_adr;
wire [31:0] wishbone_interface_writer_memory5_dat_r;
reg wishbone_interface_writer_memory5_we;
reg [31:0] wishbone_interface_writer_memory5_dat_w;
reg [8:0] wishbone_interface_writer_memory6_adr;
wire [31:0] wishbone_interface_writer_memory6_dat_r;
reg wishbone_interface_writer_memory6_we;
reg [31:0] wishbone_interface_writer_memory6_dat_w;
reg [8:0] wishbone_interface_writer_memory7_adr;
wire [31:0] wishbone_interface_writer_memory7_dat_r;
reg wishbone_interface_writer_memory7_we;
reg [31:0] wishbone_interface_writer_memory7_dat_w;
reg wishbone_interface_reader_source_source_valid;
wire wishbone_interface_reader_source_source_ready;
reg wishbone_interface_reader_source_source_first = 1'd0;
reg wishbone_interface_reader_source_source_last;
wire [31:0] wishbone_interface_reader_source_source_payload_data;
reg [3:0] wishbone_interface_reader_source_source_payload_last_be;
reg [3:0] wishbone_interface_reader_source_source_payload_error = 4'd0;
reg wishbone_interface_reader_start_re;
wire wishbone_interface_reader_start_r;
reg wishbone_interface_reader_start_we;
reg wishbone_interface_reader_start_w = 1'd0;
wire wishbone_interface_reader_ready_status;
wire wishbone_interface_reader_ready_we;
reg wishbone_interface_reader_ready_re = 1'd0;
wire [1:0] wishbone_interface_reader_level_status;
wire wishbone_interface_reader_level_we;
reg wishbone_interface_reader_level_re = 1'd0;
reg wishbone_interface_reader_slot_storage = 1'd0;
reg wishbone_interface_reader_slot_re = 1'd0;
reg [10:0] wishbone_interface_reader_length_storage = 11'd0;
reg wishbone_interface_reader_length_re = 1'd0;
wire wishbone_interface_reader_irq;
wire wishbone_interface_reader_done_status;
reg wishbone_interface_reader_done_pending = 1'd0;
reg wishbone_interface_reader_done_trigger;
reg wishbone_interface_reader_done_clear;
wire wishbone_interface_reader_read_status_done;
wire wishbone_interface_reader_read_status_status;
wire wishbone_interface_reader_read_status_we;
reg wishbone_interface_reader_read_status_re = 1'd0;
wire wishbone_interface_reader_read_pending_done;
wire wishbone_interface_reader_read_pending_status;
wire wishbone_interface_reader_read_pending_we;
reg wishbone_interface_reader_read_pending_re = 1'd0;
reg wishbone_interface_reader_read_pending_r = 1'd0;
wire wishbone_interface_reader_read_enable_done;
reg wishbone_interface_reader_read_enable_storage = 1'd0;
reg wishbone_interface_reader_read_enable_re = 1'd0;
reg wishbone_interface_reader_read;
reg [10:0] wishbone_interface_reader_length = 11'd0;
wire wishbone_interface_reader_cmd_fifo_sink_valid;
wire wishbone_interface_reader_cmd_fifo_sink_ready;
reg wishbone_interface_reader_cmd_fifo_sink_first = 1'd0;
reg wishbone_interface_reader_cmd_fifo_sink_last = 1'd0;
wire wishbone_interface_reader_cmd_fifo_sink_payload_slot;
wire [10:0] wishbone_interface_reader_cmd_fifo_sink_payload_length;
wire wishbone_interface_reader_cmd_fifo_source_valid;
reg wishbone_interface_reader_cmd_fifo_source_ready;
wire wishbone_interface_reader_cmd_fifo_source_first;
wire wishbone_interface_reader_cmd_fifo_source_last;
wire wishbone_interface_reader_cmd_fifo_source_payload_slot;
wire [10:0] wishbone_interface_reader_cmd_fifo_source_payload_length;
wire wishbone_interface_reader_cmd_fifo_level_we;
wire wishbone_interface_reader_cmd_fifo_level_writable;
wire wishbone_interface_reader_cmd_fifo_level_re;
wire wishbone_interface_reader_cmd_fifo_level_readable;
wire [13:0] wishbone_interface_reader_cmd_fifo_level_din;
wire [13:0] wishbone_interface_reader_cmd_fifo_level_dout;
reg [1:0] wishbone_interface_reader_cmd_fifo_level = 2'd0;
reg wishbone_interface_reader_cmd_fifo_replace = 1'd0;
reg wishbone_interface_reader_cmd_fifo_produce = 1'd0;
reg wishbone_interface_reader_cmd_fifo_consume = 1'd0;
reg wishbone_interface_reader_cmd_fifo_wrport_adr;
wire [13:0] wishbone_interface_reader_cmd_fifo_wrport_dat_r;
wire wishbone_interface_reader_cmd_fifo_wrport_we;
wire [13:0] wishbone_interface_reader_cmd_fifo_wrport_dat_w;
wire wishbone_interface_reader_cmd_fifo_do_read;
wire wishbone_interface_reader_cmd_fifo_rdport_adr;
wire [13:0] wishbone_interface_reader_cmd_fifo_rdport_dat_r;
wire wishbone_interface_reader_cmd_fifo_fifo_in_payload_slot;
wire [10:0] wishbone_interface_reader_cmd_fifo_fifo_in_payload_length;
wire wishbone_interface_reader_cmd_fifo_fifo_in_first;
wire wishbone_interface_reader_cmd_fifo_fifo_in_last;
wire wishbone_interface_reader_cmd_fifo_fifo_out_payload_slot;
wire [10:0] wishbone_interface_reader_cmd_fifo_fifo_out_payload_length;
wire wishbone_interface_reader_cmd_fifo_fifo_out_first;
wire wishbone_interface_reader_cmd_fifo_fifo_out_last;
reg [31:0] wishbone_interface_reader_rd_data;
wire [8:0] wishbone_interface_reader_memory0_adr;
wire [31:0] wishbone_interface_reader_memory0_dat_r;
wire wishbone_interface_reader_memory0_re;
wire [8:0] wishbone_interface_reader_memory1_adr;
wire [31:0] wishbone_interface_reader_memory1_dat_r;
wire wishbone_interface_reader_memory1_re;
wire wishbone_interface_ev_irq;
wire [29:0] wishbone_interface_interface0_wb_slaves_adr;
wire [31:0] wishbone_interface_interface0_wb_slaves_dat_w;
wire [31:0] wishbone_interface_interface0_wb_slaves_dat_r;
wire [3:0] wishbone_interface_interface0_wb_slaves_sel;
wire wishbone_interface_interface0_wb_slaves_cyc;
wire wishbone_interface_interface0_wb_slaves_stb;
reg wishbone_interface_interface0_wb_slaves_ack = 1'd0;
wire wishbone_interface_interface0_wb_slaves_we;
wire [2:0] wishbone_interface_interface0_wb_slaves_cti;
wire [1:0] wishbone_interface_interface0_wb_slaves_bte;
reg wishbone_interface_interface0_wb_slaves_err = 1'd0;
reg wishbone_interface_sram0_adr_burst = 1'd0;
wire [8:0] wishbone_interface_sram0_adr;
wire [31:0] wishbone_interface_sram0_dat_r;
wire [29:0] wishbone_interface_interface1_wb_slaves_adr;
wire [31:0] wishbone_interface_interface1_wb_slaves_dat_w;
wire [31:0] wishbone_interface_interface1_wb_slaves_dat_r;
wire [3:0] wishbone_interface_interface1_wb_slaves_sel;
wire wishbone_interface_interface1_wb_slaves_cyc;
wire wishbone_interface_interface1_wb_slaves_stb;
reg wishbone_interface_interface1_wb_slaves_ack = 1'd0;
wire wishbone_interface_interface1_wb_slaves_we;
wire [2:0] wishbone_interface_interface1_wb_slaves_cti;
wire [1:0] wishbone_interface_interface1_wb_slaves_bte;
reg wishbone_interface_interface1_wb_slaves_err = 1'd0;
reg wishbone_interface_sram1_adr_burst = 1'd0;
wire [8:0] wishbone_interface_sram1_adr;
wire [31:0] wishbone_interface_sram1_dat_r;
wire [29:0] wishbone_interface_interface2_wb_slaves_adr;
wire [31:0] wishbone_interface_interface2_wb_slaves_dat_w;
wire [31:0] wishbone_interface_interface2_wb_slaves_dat_r;
wire [3:0] wishbone_interface_interface2_wb_slaves_sel;
wire wishbone_interface_interface2_wb_slaves_cyc;
wire wishbone_interface_interface2_wb_slaves_stb;
reg wishbone_interface_interface2_wb_slaves_ack = 1'd0;
wire wishbone_interface_interface2_wb_slaves_we;
wire [2:0] wishbone_interface_interface2_wb_slaves_cti;
wire [1:0] wishbone_interface_interface2_wb_slaves_bte;
reg wishbone_interface_interface2_wb_slaves_err = 1'd0;
reg wishbone_interface_sram2_adr_burst = 1'd0;
wire [8:0] wishbone_interface_sram2_adr;
wire [31:0] wishbone_interface_sram2_dat_r;
wire [29:0] wishbone_interface_interface3_wb_slaves_adr;
wire [31:0] wishbone_interface_interface3_wb_slaves_dat_w;
wire [31:0] wishbone_interface_interface3_wb_slaves_dat_r;
wire [3:0] wishbone_interface_interface3_wb_slaves_sel;
wire wishbone_interface_interface3_wb_slaves_cyc;
wire wishbone_interface_interface3_wb_slaves_stb;
reg wishbone_interface_interface3_wb_slaves_ack = 1'd0;
wire wishbone_interface_interface3_wb_slaves_we;
wire [2:0] wishbone_interface_interface3_wb_slaves_cti;
wire [1:0] wishbone_interface_interface3_wb_slaves_bte;
reg wishbone_interface_interface3_wb_slaves_err = 1'd0;
reg wishbone_interface_sram3_adr_burst = 1'd0;
wire [8:0] wishbone_interface_sram3_adr;
wire [31:0] wishbone_interface_sram3_dat_r;
wire [29:0] wishbone_interface_interface4_wb_slaves_adr;
wire [31:0] wishbone_interface_interface4_wb_slaves_dat_w;
wire [31:0] wishbone_interface_interface4_wb_slaves_dat_r;
wire [3:0] wishbone_interface_interface4_wb_slaves_sel;
wire wishbone_interface_interface4_wb_slaves_cyc;
wire wishbone_interface_interface4_wb_slaves_stb;
reg wishbone_interface_interface4_wb_slaves_ack = 1'd0;
wire wishbone_interface_interface4_wb_slaves_we;
wire [2:0] wishbone_interface_interface4_wb_slaves_cti;
wire [1:0] wishbone_interface_interface4_wb_slaves_bte;
reg wishbone_interface_interface4_wb_slaves_err = 1'd0;
reg wishbone_interface_sram4_adr_burst = 1'd0;
wire [8:0] wishbone_interface_sram4_adr;
wire [31:0] wishbone_interface_sram4_dat_r;
wire [29:0] wishbone_interface_interface5_wb_slaves_adr;
wire [31:0] wishbone_interface_interface5_wb_slaves_dat_w;
wire [31:0] wishbone_interface_interface5_wb_slaves_dat_r;
wire [3:0] wishbone_interface_interface5_wb_slaves_sel;
wire wishbone_interface_interface5_wb_slaves_cyc;
wire wishbone_interface_interface5_wb_slaves_stb;
reg wishbone_interface_interface5_wb_slaves_ack = 1'd0;
wire wishbone_interface_interface5_wb_slaves_we;
wire [2:0] wishbone_interface_interface5_wb_slaves_cti;
wire [1:0] wishbone_interface_interface5_wb_slaves_bte;
reg wishbone_interface_interface5_wb_slaves_err = 1'd0;
reg wishbone_interface_sram5_adr_burst = 1'd0;
wire [8:0] wishbone_interface_sram5_adr;
wire [31:0] wishbone_interface_sram5_dat_r;
wire [29:0] wishbone_interface_interface6_wb_slaves_adr;
wire [31:0] wishbone_interface_interface6_wb_slaves_dat_w;
wire [31:0] wishbone_interface_interface6_wb_slaves_dat_r;
wire [3:0] wishbone_interface_interface6_wb_slaves_sel;
wire wishbone_interface_interface6_wb_slaves_cyc;
wire wishbone_interface_interface6_wb_slaves_stb;
reg wishbone_interface_interface6_wb_slaves_ack = 1'd0;
wire wishbone_interface_interface6_wb_slaves_we;
wire [2:0] wishbone_interface_interface6_wb_slaves_cti;
wire [1:0] wishbone_interface_interface6_wb_slaves_bte;
reg wishbone_interface_interface6_wb_slaves_err = 1'd0;
reg wishbone_interface_sram6_adr_burst = 1'd0;
wire [8:0] wishbone_interface_sram6_adr;
wire [31:0] wishbone_interface_sram6_dat_r;
wire [29:0] wishbone_interface_interface7_wb_slaves_adr;
wire [31:0] wishbone_interface_interface7_wb_slaves_dat_w;
wire [31:0] wishbone_interface_interface7_wb_slaves_dat_r;
wire [3:0] wishbone_interface_interface7_wb_slaves_sel;
wire wishbone_interface_interface7_wb_slaves_cyc;
wire wishbone_interface_interface7_wb_slaves_stb;
reg wishbone_interface_interface7_wb_slaves_ack = 1'd0;
wire wishbone_interface_interface7_wb_slaves_we;
wire [2:0] wishbone_interface_interface7_wb_slaves_cti;
wire [1:0] wishbone_interface_interface7_wb_slaves_bte;
reg wishbone_interface_interface7_wb_slaves_err = 1'd0;
reg wishbone_interface_sram7_adr_burst = 1'd0;
wire [8:0] wishbone_interface_sram7_adr;
wire [31:0] wishbone_interface_sram7_dat_r;
reg [7:0] wishbone_interface_decoder0_slave_sel;
reg [7:0] wishbone_interface_decoder0_slave_sel_r = 8'd0;
wire [29:0] wishbone_interface_interface8_wb_slaves_adr;
wire [31:0] wishbone_interface_interface8_wb_slaves_dat_w;
wire [31:0] wishbone_interface_interface8_wb_slaves_dat_r;
wire [3:0] wishbone_interface_interface8_wb_slaves_sel;
wire wishbone_interface_interface8_wb_slaves_cyc;
wire wishbone_interface_interface8_wb_slaves_stb;
reg wishbone_interface_interface8_wb_slaves_ack = 1'd0;
wire wishbone_interface_interface8_wb_slaves_we;
wire [2:0] wishbone_interface_interface8_wb_slaves_cti;
wire [1:0] wishbone_interface_interface8_wb_slaves_bte;
reg wishbone_interface_interface8_wb_slaves_err = 1'd0;
reg wishbone_interface_sram8_adr_burst = 1'd0;
wire [8:0] wishbone_interface_sram8_adr;
wire [31:0] wishbone_interface_sram8_dat_r;
reg [3:0] wishbone_interface_sram8_we;
wire [31:0] wishbone_interface_sram8_dat_w;
wire [29:0] wishbone_interface_interface9_wb_slaves_adr;
wire [31:0] wishbone_interface_interface9_wb_slaves_dat_w;
wire [31:0] wishbone_interface_interface9_wb_slaves_dat_r;
wire [3:0] wishbone_interface_interface9_wb_slaves_sel;
wire wishbone_interface_interface9_wb_slaves_cyc;
wire wishbone_interface_interface9_wb_slaves_stb;
reg wishbone_interface_interface9_wb_slaves_ack = 1'd0;
wire wishbone_interface_interface9_wb_slaves_we;
wire [2:0] wishbone_interface_interface9_wb_slaves_cti;
wire [1:0] wishbone_interface_interface9_wb_slaves_bte;
reg wishbone_interface_interface9_wb_slaves_err = 1'd0;
reg wishbone_interface_sram9_adr_burst = 1'd0;
wire [8:0] wishbone_interface_sram9_adr;
wire [31:0] wishbone_interface_sram9_dat_r;
reg [3:0] wishbone_interface_sram9_we;
wire [31:0] wishbone_interface_sram9_dat_w;
reg [1:0] wishbone_interface_decoder1_slave_sel;
reg [1:0] wishbone_interface_decoder1_slave_sel_r = 2'd0;
reg [1:0] rx_wdog_ctrl_storage = 2'd0;
reg rx_wdog_ctrl_re = 1'd0;
reg [31:0] rx_clk_edges_status = 32'd0;
wire rx_clk_edges_we;
reg rx_clk_edges_re = 1'd0;
reg [31:0] rx_frames_status = 32'd0;
wire rx_frames_we;
reg rx_frames_re = 1'd0;
reg [31:0] rx_wdog_fires_status = 32'd0;
wire rx_wdog_fires_we;
reg rx_wdog_fires_re = 1'd0;
reg [31:0] rx_lat0_hdr_status = 32'd0;
wire rx_lat0_hdr_we;
reg rx_lat0_hdr_re = 1'd0;
reg [31:0] rx_lat0_wr_status = 32'd0;
wire rx_lat0_wr_we;
reg rx_lat0_wr_re = 1'd0;
reg [31:0] rx_lat0_ptr_status = 32'd0;
wire rx_lat0_ptr_we;
reg rx_lat0_ptr_re = 1'd0;
reg [31:0] rx_lat0_err_status = 32'd0;
wire rx_lat0_err_we;
reg rx_lat0_err_re = 1'd0;
reg [31:0] rx_lat1_hdr_status = 32'd0;
wire rx_lat1_hdr_we;
reg rx_lat1_hdr_re = 1'd0;
reg [31:0] rx_lat1_wr_status = 32'd0;
wire rx_lat1_wr_we;
reg rx_lat1_wr_re = 1'd0;
reg [31:0] rx_lat1_ptr_status = 32'd0;
wire rx_lat1_ptr_we;
reg rx_lat1_ptr_re = 1'd0;
reg [31:0] rx_lat1_err_status = 32'd0;
wire rx_lat1_err_we;
reg rx_lat1_err_re = 1'd0;
reg [7:0] src_busy_status = 8'd0;
wire src_busy_we;
reg src_busy_re = 1'd0;
reg [7:0] src_release_storage = 8'd0;
reg src_release_re = 1'd0;
reg [31:0] src_magic_status = 32'd0;
wire src_magic_we;
reg src_magic_re = 1'd0;
reg src_ctrl_storage = 1'd0;
reg src_ctrl_re = 1'd0;
reg [9:0] rx_wdog_clk_div = 10'd0;
reg rx_wdog_clk_toggle = 1'd0;
reg rx_wdog_frame_toggle = 1'd0;
reg rx_wdog_clk_s1 = 1'd0;
reg rx_wdog_clk_s2 = 1'd0;
reg rx_wdog_frame_s1 = 1'd0;
reg rx_wdog_frame_s2 = 1'd0;
reg [5:0] rx_wdog_mask_tail = 6'd0;
wire rx_wdog_mask;
wire rx_wdog_clk_edge;
wire rx_wdog_frame_edge;
wire rx_wdog_armed;
wire rx_wdog_escalate;
reg rx_wdog_arm_d = 1'd0;
reg rx_wdog_seen = 1'd0;
reg rx_wdog_quiet = 1'd0;
reg [2:0] rx_wdog_consec = 3'd0;
reg [28:0] rx_wdog_idle_ctr = 29'd0;
reg [28:0] rx_wdog_rxc_ctr = 29'd0;
wire rx_wdog_rxc_silent;
reg rx_wdog_kill = 1'd0;
reg [8:0] rx_wdog_kill_ctr = 9'd0;
reg rx_wdog_phy = 1'd0;
reg [20:0] rx_wdog_phy_ctr = 21'd0;
wire rx_wdog_arm_rise;
wire rx_wdog_fire;
wire rx_wdog_fire_s1;
wire rx_wdog_fire_s1b;
wire rx_wdog_fire_s2;
wire rx_wdog_kill_start;
wire rx_wdog_phy_start;
reg [31:0] int_haddr = 32'd0;
reg [2:0] int_hburst = 3'd0;
reg [3:0] int_hprot = 4'd0;
reg int_hsel = 1'd0;
reg [2:0] int_hsize = 3'd0;
reg [1:0] int_htrans = 2'd0;
reg [31:0] int_hwdata = 32'd0;
reg int_hwrite = 1'd0;
wire [31:0] int_hrdata;
wire int_hreadyin;
wire int_hresp;
wire mac_hit;
wire [31:0] ahbinterface0_child_addr;
wire [2:0] ahbinterface0_child_burst;
wire ahbinterface0_child_mastlock;
wire [3:0] ahbinterface0_child_prot;
wire [2:0] ahbinterface0_child_size;
wire [1:0] ahbinterface0_child_trans;
wire [31:0] ahbinterface0_child_wdata;
wire ahbinterface0_child_write;
wire ahbinterface0_child_sel;
reg [31:0] ahbinterface0_child_rdata = 32'd0;
reg ahbinterface0_child_readyout;
reg ahbinterface0_child_resp;
wire mdio_hit;
wire [31:0] ahbinterface1_child_addr;
wire [2:0] ahbinterface1_child_burst;
wire ahbinterface1_child_mastlock;
wire [3:0] ahbinterface1_child_prot;
wire [2:0] ahbinterface1_child_size;
wire [1:0] ahbinterface1_child_trans;
wire [31:0] ahbinterface1_child_wdata;
wire ahbinterface1_child_write;
wire ahbinterface1_child_sel;
reg [31:0] ahbinterface1_child_rdata = 32'd0;
reg ahbinterface1_child_readyout;
reg ahbinterface1_child_resp;
wire buf_hit;
wire [31:0] ahbinterface2_child_addr;
wire [2:0] ahbinterface2_child_burst;
wire ahbinterface2_child_mastlock;
wire [3:0] ahbinterface2_child_prot;
wire [2:0] ahbinterface2_child_size;
wire [1:0] ahbinterface2_child_trans;
wire [31:0] ahbinterface2_child_wdata;
wire ahbinterface2_child_write;
wire ahbinterface2_child_sel;
reg [31:0] ahbinterface2_child_rdata = 32'd0;
reg ahbinterface2_child_readyout;
reg ahbinterface2_child_resp;
reg [13:0] csr_mac_adr = 14'd0;
reg csr_mac_re = 1'd0;
reg csr_mac_we = 1'd0;
reg [31:0] csr_mac_dat_w = 32'd0;
reg [31:0] csr_mac_dat_r = 32'd0;
reg csr_bank_mac_sel_sram_writer_slot_re;
wire [2:0] csr_bank_mac_sel_sram_writer_slot_r;
reg csr_bank_mac_sel_sram_writer_slot_we;
wire [2:0] csr_bank_mac_sel_sram_writer_slot_w;
reg csr_bank_mac_sel_sram_writer_length_re;
wire [10:0] csr_bank_mac_sel_sram_writer_length_r;
reg csr_bank_mac_sel_sram_writer_length_we;
wire [10:0] csr_bank_mac_sel_sram_writer_length_w;
reg csr_bank_mac_sel_sram_writer_errors_re;
wire [31:0] csr_bank_mac_sel_sram_writer_errors_r;
reg csr_bank_mac_sel_sram_writer_errors_we;
wire [31:0] csr_bank_mac_sel_sram_writer_errors_w;
reg csr_bank_mac_sel_sram_writer_ev_status_re;
wire csr_bank_mac_sel_sram_writer_ev_status_r;
reg csr_bank_mac_sel_sram_writer_ev_status_we;
wire csr_bank_mac_sel_sram_writer_ev_status_w;
reg csr_bank_mac_sel_sram_writer_ev_pending_re;
wire csr_bank_mac_sel_sram_writer_ev_pending_r;
reg csr_bank_mac_sel_sram_writer_ev_pending_we;
wire csr_bank_mac_sel_sram_writer_ev_pending_w;
reg csr_bank_mac_sel_sram_writer_ev_enable0_re;
wire csr_bank_mac_sel_sram_writer_ev_enable0_r;
reg csr_bank_mac_sel_sram_writer_ev_enable0_we;
wire csr_bank_mac_sel_sram_writer_ev_enable0_w;
reg csr_bank_mac_sel_sram_reader_ready_re;
wire csr_bank_mac_sel_sram_reader_ready_r;
reg csr_bank_mac_sel_sram_reader_ready_we;
wire csr_bank_mac_sel_sram_reader_ready_w;
reg csr_bank_mac_sel_sram_reader_level_re;
wire [1:0] csr_bank_mac_sel_sram_reader_level_r;
reg csr_bank_mac_sel_sram_reader_level_we;
wire [1:0] csr_bank_mac_sel_sram_reader_level_w;
reg csr_bank_mac_sel_sram_reader_slot0_re;
wire csr_bank_mac_sel_sram_reader_slot0_r;
reg csr_bank_mac_sel_sram_reader_slot0_we;
wire csr_bank_mac_sel_sram_reader_slot0_w;
reg csr_bank_mac_sel_sram_reader_length0_re;
wire [10:0] csr_bank_mac_sel_sram_reader_length0_r;
reg csr_bank_mac_sel_sram_reader_length0_we;
wire [10:0] csr_bank_mac_sel_sram_reader_length0_w;
reg csr_bank_mac_sel_sram_reader_ev_status_re;
wire csr_bank_mac_sel_sram_reader_ev_status_r;
reg csr_bank_mac_sel_sram_reader_ev_status_we;
wire csr_bank_mac_sel_sram_reader_ev_status_w;
reg csr_bank_mac_sel_sram_reader_ev_pending_re;
wire csr_bank_mac_sel_sram_reader_ev_pending_r;
reg csr_bank_mac_sel_sram_reader_ev_pending_we;
wire csr_bank_mac_sel_sram_reader_ev_pending_w;
reg csr_bank_mac_sel_sram_reader_ev_enable0_re;
wire csr_bank_mac_sel_sram_reader_ev_enable0_r;
reg csr_bank_mac_sel_sram_reader_ev_enable0_we;
wire csr_bank_mac_sel_sram_reader_ev_enable0_w;
reg csr_bank_mac_sel_preamble_crc_re;
wire csr_bank_mac_sel_preamble_crc_r;
reg csr_bank_mac_sel_preamble_crc_we;
wire csr_bank_mac_sel_preamble_crc_w;
reg csr_bank_mac_sel_rx_datapath_preamble_errors_re;
wire [31:0] csr_bank_mac_sel_rx_datapath_preamble_errors_r;
reg csr_bank_mac_sel_rx_datapath_preamble_errors_we;
wire [31:0] csr_bank_mac_sel_rx_datapath_preamble_errors_w;
reg csr_bank_mac_sel_rx_datapath_crc_errors_re;
wire [31:0] csr_bank_mac_sel_rx_datapath_crc_errors_r;
reg csr_bank_mac_sel_rx_datapath_crc_errors_we;
wire [31:0] csr_bank_mac_sel_rx_datapath_crc_errors_w;
reg csr_bank_mac_sel_src_busy_re;
wire [7:0] csr_bank_mac_sel_src_busy_r;
reg csr_bank_mac_sel_src_busy_we;
wire [7:0] csr_bank_mac_sel_src_busy_w;
reg csr_bank_mac_sel_src_release0_re;
wire [7:0] csr_bank_mac_sel_src_release0_r;
reg csr_bank_mac_sel_src_release0_we;
wire [7:0] csr_bank_mac_sel_src_release0_w;
reg csr_bank_mac_sel_src_magic_re;
wire [31:0] csr_bank_mac_sel_src_magic_r;
reg csr_bank_mac_sel_src_magic_we;
wire [31:0] csr_bank_mac_sel_src_magic_w;
reg csr_bank_mac_sel_src_ctrl0_re;
wire csr_bank_mac_sel_src_ctrl0_r;
reg csr_bank_mac_sel_src_ctrl0_we;
wire csr_bank_mac_sel_src_ctrl0_w;
wire csr_bank_mac_sel;
reg [29:0] wb_mac_adr = 30'd0;
reg [31:0] wb_mac_dat_w;
reg [31:0] wb_mac_dat_r;
reg [3:0] wb_mac_sel = 4'd0;
reg wb_mac_cyc;
reg wb_mac_stb;
reg wb_mac_ack;
reg wb_mac_we = 1'd0;
reg wb_mac_err = 1'd0;
reg [3:0] wishbone_sel0;
reg [13:0] csr_mdio_adr = 14'd0;
reg csr_mdio_re = 1'd0;
reg csr_mdio_we = 1'd0;
reg [31:0] csr_mdio_dat_w = 32'd0;
reg [31:0] csr_mdio_dat_r = 32'd0;
reg csr_bank_mdio_sel_reset0_re;
wire csr_bank_mdio_sel_reset0_r;
reg csr_bank_mdio_sel_reset0_we;
wire csr_bank_mdio_sel_reset0_w;
reg csr_bank_mdio_sel_w0_re;
wire [2:0] csr_bank_mdio_sel_w0_r;
reg csr_bank_mdio_sel_w0_we;
wire [2:0] csr_bank_mdio_sel_w0_w;
reg csr_bank_mdio_sel_r_re;
wire csr_bank_mdio_sel_r_r;
reg csr_bank_mdio_sel_r_we;
wire csr_bank_mdio_sel_r_w;
reg csr_bank_mdio_sel_pll_lock_re;
wire csr_bank_mdio_sel_pll_lock_r;
reg csr_bank_mdio_sel_pll_lock_we;
wire csr_bank_mdio_sel_pll_lock_w;
reg csr_bank_mdio_sel_rx_wdog_ctrl0_re;
wire [1:0] csr_bank_mdio_sel_rx_wdog_ctrl0_r;
reg csr_bank_mdio_sel_rx_wdog_ctrl0_we;
wire [1:0] csr_bank_mdio_sel_rx_wdog_ctrl0_w;
reg csr_bank_mdio_sel_rx_clk_edges_re;
wire [31:0] csr_bank_mdio_sel_rx_clk_edges_r;
reg csr_bank_mdio_sel_rx_clk_edges_we;
wire [31:0] csr_bank_mdio_sel_rx_clk_edges_w;
reg csr_bank_mdio_sel_rx_frames_re;
wire [31:0] csr_bank_mdio_sel_rx_frames_r;
reg csr_bank_mdio_sel_rx_frames_we;
wire [31:0] csr_bank_mdio_sel_rx_frames_w;
reg csr_bank_mdio_sel_rx_wdog_fires_re;
wire [31:0] csr_bank_mdio_sel_rx_wdog_fires_r;
reg csr_bank_mdio_sel_rx_wdog_fires_we;
wire [31:0] csr_bank_mdio_sel_rx_wdog_fires_w;
reg csr_bank_mdio_sel_rx_lat0_hdr_re;
wire [31:0] csr_bank_mdio_sel_rx_lat0_hdr_r;
reg csr_bank_mdio_sel_rx_lat0_hdr_we;
wire [31:0] csr_bank_mdio_sel_rx_lat0_hdr_w;
reg csr_bank_mdio_sel_rx_lat0_wr_re;
wire [31:0] csr_bank_mdio_sel_rx_lat0_wr_r;
reg csr_bank_mdio_sel_rx_lat0_wr_we;
wire [31:0] csr_bank_mdio_sel_rx_lat0_wr_w;
reg csr_bank_mdio_sel_rx_lat0_ptr_re;
wire [31:0] csr_bank_mdio_sel_rx_lat0_ptr_r;
reg csr_bank_mdio_sel_rx_lat0_ptr_we;
wire [31:0] csr_bank_mdio_sel_rx_lat0_ptr_w;
reg csr_bank_mdio_sel_rx_lat0_err_re;
wire [31:0] csr_bank_mdio_sel_rx_lat0_err_r;
reg csr_bank_mdio_sel_rx_lat0_err_we;
wire [31:0] csr_bank_mdio_sel_rx_lat0_err_w;
reg csr_bank_mdio_sel_rx_lat1_hdr_re;
wire [31:0] csr_bank_mdio_sel_rx_lat1_hdr_r;
reg csr_bank_mdio_sel_rx_lat1_hdr_we;
wire [31:0] csr_bank_mdio_sel_rx_lat1_hdr_w;
reg csr_bank_mdio_sel_rx_lat1_wr_re;
wire [31:0] csr_bank_mdio_sel_rx_lat1_wr_r;
reg csr_bank_mdio_sel_rx_lat1_wr_we;
wire [31:0] csr_bank_mdio_sel_rx_lat1_wr_w;
reg csr_bank_mdio_sel_rx_lat1_ptr_re;
wire [31:0] csr_bank_mdio_sel_rx_lat1_ptr_r;
reg csr_bank_mdio_sel_rx_lat1_ptr_we;
wire [31:0] csr_bank_mdio_sel_rx_lat1_ptr_w;
reg csr_bank_mdio_sel_rx_lat1_err_re;
wire [31:0] csr_bank_mdio_sel_rx_lat1_err_r;
reg csr_bank_mdio_sel_rx_lat1_err_we;
wire [31:0] csr_bank_mdio_sel_rx_lat1_err_w;
wire csr_bank_mdio_sel;
reg [29:0] wb_mdio_adr = 30'd0;
reg [31:0] wb_mdio_dat_w;
reg [31:0] wb_mdio_dat_r;
reg [3:0] wb_mdio_sel = 4'd0;
reg wb_mdio_cyc;
reg wb_mdio_stb;
reg wb_mdio_ack;
reg wb_mdio_we = 1'd0;
reg wb_mdio_err = 1'd0;
reg [3:0] wishbone_sel1;
reg [29:0] wb_buf_adr = 30'd0;
reg [31:0] wb_buf_dat_w;
wire [31:0] wb_buf_dat_r;
reg [3:0] wb_buf_sel = 4'd0;
reg wb_buf_cyc;
reg wb_buf_stb;
wire wb_buf_ack;
reg wb_buf_we = 1'd0;
reg [2:0] wb_buf_cti = 3'd0;
reg [1:0] wb_buf_bte = 2'd0;
wire wb_buf_err;
reg [3:0] wishbone_sel2;
reg [1:0] slave_sel;
wire [1:0] slave_sel_r;
reg [1:0] r_state = 2'd0;
reg r_hready = 1'd1;
reg [31:0] r_hrdata = 32'd0;
reg r_hresp = 1'd0;
wire int_start;
reg txdatapath_liteethmactxlastbe_state = 1'd0;
reg txdatapath_liteethmactxlastbe_next_state;
reg txdatapath_liteethmacpaddinginserter_state = 1'd0;
reg txdatapath_liteethmacpaddinginserter_next_state;
reg [15:0] core_tx_padding_counter_liteethmac_clockdomainsrenamer0_next_value;
reg core_tx_padding_counter_liteethmac_clockdomainsrenamer0_next_value_ce;
reg [1:0] txdatapath_bufferizeendpoints_state = 2'd0;
reg [1:0] txdatapath_bufferizeendpoints_next_state;
reg [31:0] core_tx_crc_crc_packet_liteethmac_clockdomainsrenamer1_next_value0;
reg core_tx_crc_crc_packet_liteethmac_clockdomainsrenamer1_next_value_ce0;
reg core_tx_crc_last_be_liteethmac_clockdomainsrenamer1_next_value1;
reg core_tx_crc_last_be_liteethmac_clockdomainsrenamer1_next_value_ce1;
reg [1:0] txdatapath_liteethmacpreambleinserter_state = 2'd0;
reg [1:0] txdatapath_liteethmacpreambleinserter_next_state;
reg [2:0] core_tx_preamble_count_liteethmac_clockdomainsrenamer2_next_value;
reg core_tx_preamble_count_liteethmac_clockdomainsrenamer2_next_value_ce;
reg txdatapath_liteethmacgap_state = 1'd0;
reg txdatapath_liteethmacgap_next_state;
reg [3:0] core_tx_gap_counter_liteethmac_clockdomainsrenamer3_next_value;
reg core_tx_gap_counter_liteethmac_clockdomainsrenamer3_next_value_ce;
reg rxdatapath_liteethmacpreamblechecker_state = 1'd0;
reg rxdatapath_liteethmacpreamblechecker_next_state;
reg [1:0] rxdatapath_bufferizeendpoints_state = 2'd0;
reg [1:0] rxdatapath_bufferizeendpoints_next_state;
reg core_liteethmaccrc32checker_last_be_liteethmac_next_value0;
reg core_liteethmaccrc32checker_last_be_liteethmac_next_value_ce0;
reg core_liteethmaccrc32checker_crc_error1_liteethmac_next_value1;
reg core_liteethmaccrc32checker_crc_error1_liteethmac_next_value_ce1;
reg [2:0] liteethmacsramwriter_state = 3'd0;
reg [2:0] liteethmacsramwriter_next_state;
reg [10:0] wishbone_interface_writer_length_liteethmac_liteethmacsramwriter_t_next_value;
reg wishbone_interface_writer_length_liteethmac_liteethmacsramwriter_t_next_value_ce;
reg [31:0] wishbone_interface_writer_errors_status_liteethmac_liteethmacsramwriter_f_next_value;
reg wishbone_interface_writer_errors_status_liteethmac_liteethmacsramwriter_f_next_value_ce;
reg [2:0] wishbone_interface_writer_slot_liteethmac_liteethmacsramwriter_next_value;
reg wishbone_interface_writer_slot_liteethmac_liteethmacsramwriter_next_value_ce;
reg [1:0] liteethmacsramreader_state = 2'd0;
reg [1:0] liteethmacsramreader_next_state;
reg [10:0] wishbone_interface_reader_length_liteethmac_liteethmacsramreader_next_value;
reg wishbone_interface_reader_length_liteethmac_liteethmacsramreader_next_value_ce;
reg [1:0] wishbone2csr0_state = 2'd0;
reg [1:0] wishbone2csr0_next_state;
reg [31:0] csr_mac_dat_w_wishbone2csr0_next_value0;
reg csr_mac_dat_w_wishbone2csr0_next_value_ce0;
reg [13:0] csr_mac_adr_wishbone2csr0_next_value1;
reg csr_mac_adr_wishbone2csr0_next_value_ce1;
reg csr_mac_re_wishbone2csr0_next_value2;
reg csr_mac_re_wishbone2csr0_next_value_ce2;
reg csr_mac_we_wishbone2csr0_next_value3;
reg csr_mac_we_wishbone2csr0_next_value_ce3;
reg ahb2wishbone0_state = 1'd0;
reg ahb2wishbone0_next_state;
reg [29:0] wb_mac_adr_ahb2wishbone0_next_value0;
reg wb_mac_adr_ahb2wishbone0_next_value_ce0;
reg wb_mac_we_ahb2wishbone0_next_value1;
reg wb_mac_we_ahb2wishbone0_next_value_ce1;
reg [3:0] wb_mac_sel_ahb2wishbone0_next_value2;
reg wb_mac_sel_ahb2wishbone0_next_value_ce2;
reg [31:0] ahbinterface0_child_rdata_ahb2wishbone0_next_value3;
reg ahbinterface0_child_rdata_ahb2wishbone0_next_value_ce3;
reg [1:0] wishbone2csr1_state = 2'd0;
reg [1:0] wishbone2csr1_next_state;
reg [31:0] csr_mdio_dat_w_wishbone2csr1_next_value0;
reg csr_mdio_dat_w_wishbone2csr1_next_value_ce0;
reg [13:0] csr_mdio_adr_wishbone2csr1_next_value1;
reg csr_mdio_adr_wishbone2csr1_next_value_ce1;
reg csr_mdio_re_wishbone2csr1_next_value2;
reg csr_mdio_re_wishbone2csr1_next_value_ce2;
reg csr_mdio_we_wishbone2csr1_next_value3;
reg csr_mdio_we_wishbone2csr1_next_value_ce3;
reg ahb2wishbone1_state = 1'd0;
reg ahb2wishbone1_next_state;
reg [29:0] wb_mdio_adr_ahb2wishbone1_next_value0;
reg wb_mdio_adr_ahb2wishbone1_next_value_ce0;
reg wb_mdio_we_ahb2wishbone1_next_value1;
reg wb_mdio_we_ahb2wishbone1_next_value_ce1;
reg [3:0] wb_mdio_sel_ahb2wishbone1_next_value2;
reg wb_mdio_sel_ahb2wishbone1_next_value_ce2;
reg [31:0] ahbinterface1_child_rdata_ahb2wishbone1_next_value3;
reg ahbinterface1_child_rdata_ahb2wishbone1_next_value_ce3;
reg ahb2wishbone2_state = 1'd0;
reg ahb2wishbone2_next_state;
reg [29:0] wb_buf_adr_ahb2wishbone2_next_value0;
reg wb_buf_adr_ahb2wishbone2_next_value_ce0;
reg wb_buf_we_ahb2wishbone2_next_value1;
reg wb_buf_we_ahb2wishbone2_next_value_ce1;
reg [3:0] wb_buf_sel_ahb2wishbone2_next_value2;
reg wb_buf_sel_ahb2wishbone2_next_value_ce2;
reg [31:0] ahbinterface2_child_rdata_ahb2wishbone2_next_value3;
reg ahbinterface2_child_rdata_ahb2wishbone2_next_value_ce3;
wire [39:0] slice_proxy;
wire rst10;
wire rst11;
wire specials1;
wire specials2;
wire specials3;
wire specials4;
wire specials5;
(* no_retiming = "true" *) reg multiregimpl0_i0 = 1'd0;
(* no_retiming = "true" *) reg multiregimpl0_i1 = 1'd0;
(* no_retiming = "true" *) reg [5:0] multiregimpl1_i0 = 6'd0;
(* no_retiming = "true" *) reg [5:0] multiregimpl1_i1 = 6'd0;
(* no_retiming = "true" *) reg [5:0] multiregimpl2_i0 = 6'd0;
(* no_retiming = "true" *) reg [5:0] multiregimpl2_i1 = 6'd0;
(* no_retiming = "true" *) reg multiregimpl3_i0 = 1'd0;
(* no_retiming = "true" *) reg multiregimpl3_i1 = 1'd0;
(* no_retiming = "true" *) reg multiregimpl4_i0 = 1'd0;
(* no_retiming = "true" *) reg multiregimpl4_i1 = 1'd0;
(* no_retiming = "true" *) reg [5:0] multiregimpl5_i0 = 6'd0;
(* no_retiming = "true" *) reg [5:0] multiregimpl5_i1 = 6'd0;
(* no_retiming = "true" *) reg [5:0] multiregimpl6_i0 = 6'd0;
(* no_retiming = "true" *) reg [5:0] multiregimpl6_i1 = 6'd0;

// synthesis translate_off
reg dummy_s;
initial dummy_s <= 1'd0;
// synthesis translate_on

assign sys_clk = hclk;
assign sys_rst = (~hresetn);
assign phy_clk_ref = div[1];
assign pll_lock_status_status = pll_lock;
assign clock_pads_rx = rgmii_rxc;
assign rgmii_txc = clock_pads_tx;
assign pads_rx_ctl = rgmii_rx_ctl;
assign pads_rx_data = rgmii_rxd;
assign rgmii_tx_ctl = pads_tx_ctl;
assign rgmii_txd = pads_tx_data;
assign mdc = pads_mdc;
assign phy_rst_n = pads_rst_n;
assign ext_irq = wishbone_interface_ev_irq;
assign rx_wdog_clk_edge = (rx_wdog_clk_s1 ^ rx_wdog_clk_s2);
assign rx_wdog_frame_edge = (rx_wdog_frame_s1 ^ rx_wdog_frame_s2);
assign rx_wdog_armed = rx_wdog_ctrl_storage[0];
assign rx_wdog_escalate = rx_wdog_ctrl_storage[1];
assign rx_wdog_arm_rise = (rx_wdog_armed & (~rx_wdog_arm_d));
wire rx_cdc_flush_req;
wire rx_cdc_produce_clean;
reg rx_cdc_release_pending = 1'd0;
assign rx_cdc_flush_req = (rx_wdog_mask | crg_reset_storage);
assign rx_cdc_produce_clean = (core_rx_cdc_cdc_produce_rdomain == 6'd0);
always @(posedge sys_clk) begin
	if (sys_rst) begin
		rx_cdc_release_pending <= 1'd0;
	end else if (rx_cdc_flush_req) begin
		rx_cdc_release_pending <= (~rx_cdc_produce_clean);
	end else if (rx_cdc_release_pending & rx_cdc_produce_clean) begin
		rx_cdc_release_pending <= 1'd0;
	end
end
assign rx_wdog_mask = (((rx_wdog_kill | rx_wdog_phy) | (rx_wdog_mask_tail != 1'd0)) | rx_cdc_release_pending);
assign rx_cdc_flush = (rx_cdc_flush_req | rx_cdc_release_pending);
assign rx_wdog_fire = (((rx_wdog_armed & rx_wdog_seen) & (~rx_wdog_quiet)) & (rx_wdog_idle_ctr == 1'd0));
wire rx_wdog_fire_l0 /*synthesis syn_dont_touch = 1*/;
wire rx_wdog_fire_l1 /*synthesis syn_dont_touch = 1*/;
wire rx_wdog_fire_l2 /*synthesis syn_dont_touch = 1*/;
wire rx_wdog_fire_l3 /*synthesis syn_dont_touch = 1*/;
wire rx_wdog_fire_l4 /*synthesis syn_dont_touch = 1*/;
wire rx_wdog_fire_l5 /*synthesis syn_dont_touch = 1*/;
wire rx_wdog_fire_l6 /*synthesis syn_dont_touch = 1*/;
wire rx_wdog_fire_l7 /*synthesis syn_dont_touch = 1*/;
wire rx_wdog_fire_l8 /*synthesis syn_dont_touch = 1*/;
wire rx_wdog_fire_l9 /*synthesis syn_dont_touch = 1*/;
assign rx_wdog_fire_l0 = rx_wdog_fire;
assign rx_wdog_fire_l1 = rx_wdog_fire;
assign rx_wdog_fire_l2 = rx_wdog_fire;
assign rx_wdog_fire_l3 = rx_wdog_fire;
assign rx_wdog_fire_l4 = rx_wdog_fire;
assign rx_wdog_fire_l5 = rx_wdog_fire;
assign rx_wdog_fire_l6 = rx_wdog_fire;
assign rx_wdog_fire_l7 = rx_wdog_fire;
assign rx_wdog_fire_l8 = rx_wdog_fire;
assign rx_wdog_fire_l9 = rx_wdog_fire;
assign rx_wdog_fire_s1 = (rx_wdog_fire & (rx_wdog_consec == 1'd0));
assign rx_wdog_fire_s1b = ((rx_wdog_fire & (rx_wdog_consec != 1'd0)) & (~rx_wdog_escalate));
assign rx_wdog_fire_s2 = ((((rx_wdog_fire & (rx_wdog_consec != 1'd0)) & rx_wdog_escalate) & (rx_wdog_consec < 2'd2)) & rx_wdog_rxc_silent);
assign rx_wdog_kill_start = ((rx_wdog_fire_s1 | rx_wdog_fire_s1b) & (~rx_wdog_kill));
assign rx_wdog_phy_start = (rx_wdog_fire_s2 & (~rx_wdog_phy));
assign rx_wdog_rxc_silent = (rx_wdog_rxc_ctr == 1'd0);
assign mac_hit = (((int_hsel & (int_haddr[26:16] == 11'd0)) & (int_haddr[15:0] >= 1'd0)) & (int_haddr[15:0] < 12'd2048));
assign ahbinterface0_child_addr = (int_haddr[15:0] - 1'd0);
assign ahbinterface0_child_burst = int_hburst;
assign ahbinterface0_child_mastlock = 1'd0;
assign ahbinterface0_child_prot = int_hprot;
assign ahbinterface0_child_size = int_hsize;
assign ahbinterface0_child_trans = int_htrans;
assign ahbinterface0_child_wdata = int_hwdata;
assign ahbinterface0_child_write = int_hwrite;
assign ahbinterface0_child_sel = (int_hsel & mac_hit);
assign mdio_hit = (((int_hsel & (int_haddr[26:16] == 11'd0)) & (int_haddr[15:0] >= 12'd2048)) & (int_haddr[15:0] < 13'd4096));
assign ahbinterface1_child_addr = (int_haddr[15:0] - 12'd2048);
assign ahbinterface1_child_burst = int_hburst;
assign ahbinterface1_child_mastlock = 1'd0;
assign ahbinterface1_child_prot = int_hprot;
assign ahbinterface1_child_size = int_hsize;
assign ahbinterface1_child_trans = int_htrans;
assign ahbinterface1_child_wdata = int_hwdata;
assign ahbinterface1_child_write = int_hwrite;
assign ahbinterface1_child_sel = (int_hsel & mdio_hit);
assign buf_hit = (((int_hsel & (int_haddr[26:16] == 11'd0)) & (int_haddr[15:0] >= 13'd4096)) & (int_haddr[15:0] < 15'd24576));
assign ahbinterface2_child_addr = (int_haddr[15:0] - 13'd4096);
assign ahbinterface2_child_burst = int_hburst;
assign ahbinterface2_child_mastlock = 1'd0;
assign ahbinterface2_child_prot = int_hprot;
assign ahbinterface2_child_size = int_hsize;
assign ahbinterface2_child_trans = int_htrans;
assign ahbinterface2_child_wdata = int_hwdata;
assign ahbinterface2_child_write = int_hwrite;
assign ahbinterface2_child_sel = (int_hsel & buf_hit);
assign int_hrdata = (mac_hit ? ahbinterface0_child_rdata : (mdio_hit ? ahbinterface1_child_rdata : ahbinterface2_child_rdata));
assign int_hreadyin = (mac_hit ? ahbinterface0_child_readyout : (mdio_hit ? ahbinterface1_child_readyout : ahbinterface2_child_readyout));
assign int_hresp = (mac_hit ? ahbinterface0_child_resp : (mdio_hit ? ahbinterface1_child_resp : ahbinterface2_child_resp));
assign int_start = ((exts_hsel & exts_htrans[1]) & (r_state == 1'd0));
assign exts_hrdata = r_hrdata;
assign exts_hreadyin = r_hready;
assign exts_hresp = r_hresp;
assign csr_bank_mdio_sel_pll_lock_w = pll_lock_status_status;
assign pll_lock_status_we = csr_bank_mdio_sel_pll_lock_we;
assign eth_tx_clk = tx_clk_125;
assign crg_reset0 = (crg_reset_storage | crg_reset1 | rx_wdog_phy);
assign pads_rst_n = (~crg_reset0);
assign crg_counter_done = (crg_counter == 9'd256);
assign crg_counter_ce = (~crg_counter_done);
assign crg_reset1 = (~crg_counter_done);
assign tx_sink_ready = 1'd1;
assign liteethphyrgmiirx_last = ((~liteethphyrgmiirx_rx_ctl) & liteethphyrgmiirx_rx_ctl_d);
assign liteethphyrgmiirx_source_last = liteethphyrgmiirx_last;
assign pads_mdc = _w_storage[0];
assign data_oe = _w_storage[1];
assign data_w = _w_storage[2];
assign core_sink_valid = wishbone_interface_source_valid;
assign wishbone_interface_source_ready = core_sink_ready;
assign core_sink_first = wishbone_interface_source_first;
assign core_sink_last = wishbone_interface_source_last;
assign core_sink_payload_data = wishbone_interface_source_payload_data;
assign core_sink_payload_last_be = wishbone_interface_source_payload_last_be;
assign core_sink_payload_error = wishbone_interface_source_payload_error;
assign wishbone_interface_sink_valid = (core_source_valid & (~rx_cdc_flush));
assign core_source_ready = wishbone_interface_sink_ready;
assign wishbone_interface_sink_first = core_source_first;
assign wishbone_interface_sink_last = core_source_last;
assign wishbone_interface_sink_payload_data = core_source_payload_data;
assign wishbone_interface_sink_payload_last_be = core_source_payload_last_be;
assign wishbone_interface_sink_payload_error = core_source_payload_error;
assign core_tx_cdc_cdc_sink_valid = core_tx_cdc_sink_sink_valid;
assign core_tx_cdc_sink_sink_ready = core_tx_cdc_cdc_sink_ready;
assign core_tx_cdc_cdc_sink_first = core_tx_cdc_sink_sink_first;
assign core_tx_cdc_cdc_sink_last = core_tx_cdc_sink_sink_last;
assign core_tx_cdc_cdc_sink_payload_data = core_tx_cdc_sink_sink_payload_data;
assign core_tx_cdc_cdc_sink_payload_last_be = core_tx_cdc_sink_sink_payload_last_be;
assign core_tx_cdc_cdc_sink_payload_error = core_tx_cdc_sink_sink_payload_error;
assign core_tx_cdc_source_source_valid = core_tx_cdc_cdc_source_valid;
assign core_tx_cdc_cdc_source_ready = core_tx_cdc_source_source_ready;
assign core_tx_cdc_source_source_first = core_tx_cdc_cdc_source_first;
assign core_tx_cdc_source_source_last = core_tx_cdc_cdc_source_last;
assign core_tx_cdc_source_source_payload_data = core_tx_cdc_cdc_source_payload_data;
assign core_tx_cdc_source_source_payload_last_be = core_tx_cdc_cdc_source_payload_last_be;
assign core_tx_cdc_source_source_payload_error = core_tx_cdc_cdc_source_payload_error;
assign core_tx_cdc_cdc_depth_bits_din = {core_tx_cdc_cdc_fifo_in_last, core_tx_cdc_cdc_fifo_in_first, core_tx_cdc_cdc_fifo_in_payload_error, core_tx_cdc_cdc_fifo_in_payload_last_be, core_tx_cdc_cdc_fifo_in_payload_data};
assign {core_tx_cdc_cdc_fifo_out_last, core_tx_cdc_cdc_fifo_out_first, core_tx_cdc_cdc_fifo_out_payload_error, core_tx_cdc_cdc_fifo_out_payload_last_be, core_tx_cdc_cdc_fifo_out_payload_data} = core_tx_cdc_cdc_depth_bits_dout;
assign core_tx_cdc_cdc_sink_ready = core_tx_cdc_cdc_depth_bits_writable;
assign core_tx_cdc_cdc_depth_bits_we = core_tx_cdc_cdc_sink_valid;
assign core_tx_cdc_cdc_fifo_in_first = core_tx_cdc_cdc_sink_first;
assign core_tx_cdc_cdc_fifo_in_last = core_tx_cdc_cdc_sink_last;
assign core_tx_cdc_cdc_fifo_in_payload_data = core_tx_cdc_cdc_sink_payload_data;
assign core_tx_cdc_cdc_fifo_in_payload_last_be = core_tx_cdc_cdc_sink_payload_last_be;
assign core_tx_cdc_cdc_fifo_in_payload_error = core_tx_cdc_cdc_sink_payload_error;
assign core_tx_cdc_cdc_source_valid = core_tx_cdc_cdc_depth_bits_readable;
assign core_tx_cdc_cdc_source_first = core_tx_cdc_cdc_fifo_out_first;
assign core_tx_cdc_cdc_source_last = core_tx_cdc_cdc_fifo_out_last;
assign core_tx_cdc_cdc_source_payload_data = core_tx_cdc_cdc_fifo_out_payload_data;
assign core_tx_cdc_cdc_source_payload_last_be = core_tx_cdc_cdc_fifo_out_payload_last_be;
assign core_tx_cdc_cdc_source_payload_error = core_tx_cdc_cdc_fifo_out_payload_error;
assign core_tx_cdc_cdc_depth_bits_re = core_tx_cdc_cdc_source_ready;
assign core_tx_cdc_cdc_produce_ce = (core_tx_cdc_cdc_depth_bits_writable & core_tx_cdc_cdc_depth_bits_we);
assign core_tx_cdc_cdc_consume_ce = (core_tx_cdc_cdc_depth_bits_readable & core_tx_cdc_cdc_depth_bits_re);
assign core_tx_cdc_cdc_depth_bits_writable = (((core_tx_cdc_cdc_produce_q[5] == core_tx_cdc_cdc_consume_wdomain[5]) | (core_tx_cdc_cdc_produce_q[4] == core_tx_cdc_cdc_consume_wdomain[4])) | (core_tx_cdc_cdc_produce_q[3:0] != core_tx_cdc_cdc_consume_wdomain[3:0]));
assign core_tx_cdc_cdc_depth_bits_readable = (core_tx_cdc_cdc_consume_q != core_tx_cdc_cdc_produce_rdomain);
assign core_tx_cdc_cdc_wrport_adr = core_tx_cdc_cdc_produce_q_binary[4:0];
assign core_tx_cdc_cdc_wrport_dat_w = core_tx_cdc_cdc_depth_bits_din;
assign core_tx_cdc_cdc_wrport_we = core_tx_cdc_cdc_produce_ce;
assign core_tx_cdc_cdc_rdport_adr = core_tx_cdc_cdc_consume_q_next_binary[4:0];
assign core_tx_cdc_cdc_depth_bits_dout = core_tx_cdc_cdc_rdport_dat_r;

// synthesis translate_off
reg dummy_d;
// synthesis translate_on
always @(*) begin
	core_tx_cdc_cdc_produce_q_next_binary <= 6'd0;
	if (core_tx_cdc_cdc_produce_ce) begin
		core_tx_cdc_cdc_produce_q_next_binary <= (core_tx_cdc_cdc_produce_q_binary + 1'd1);
	end else begin
		core_tx_cdc_cdc_produce_q_next_binary <= core_tx_cdc_cdc_produce_q_binary;
	end
// synthesis translate_off
	dummy_d <= dummy_s;
// synthesis translate_on
end
assign core_tx_cdc_cdc_produce_q_next = (core_tx_cdc_cdc_produce_q_next_binary ^ core_tx_cdc_cdc_produce_q_next_binary[5:1]);

// synthesis translate_off
reg dummy_d_1;
// synthesis translate_on
always @(*) begin
	core_tx_cdc_cdc_consume_q_next_binary <= 6'd0;
	if (core_tx_cdc_cdc_consume_ce) begin
		core_tx_cdc_cdc_consume_q_next_binary <= (core_tx_cdc_cdc_consume_q_binary + 1'd1);
	end else begin
		core_tx_cdc_cdc_consume_q_next_binary <= core_tx_cdc_cdc_consume_q_binary;
	end
// synthesis translate_off
	dummy_d_1 <= dummy_s;
// synthesis translate_on
end
assign core_tx_cdc_cdc_consume_q_next = (core_tx_cdc_cdc_consume_q_next_binary ^ core_tx_cdc_cdc_consume_q_next_binary[5:1]);
assign core_tx_converter_converter_sink_valid = core_tx_converter_sink_valid;
assign core_tx_converter_converter_sink_first = core_tx_converter_sink_first;
assign core_tx_converter_converter_sink_last = core_tx_converter_sink_last;
assign core_tx_converter_sink_ready = core_tx_converter_converter_sink_ready;

// synthesis translate_off
reg dummy_d_2;
// synthesis translate_on
always @(*) begin
	core_tx_converter_converter_sink_payload_data <= 40'd0;
	core_tx_converter_converter_sink_payload_data[7:0] <= core_tx_converter_sink_payload_data[7:0];
	core_tx_converter_converter_sink_payload_data[8] <= core_tx_converter_sink_payload_last_be[0];
	core_tx_converter_converter_sink_payload_data[9] <= core_tx_converter_sink_payload_error[0];
	core_tx_converter_converter_sink_payload_data[17:10] <= core_tx_converter_sink_payload_data[15:8];
	core_tx_converter_converter_sink_payload_data[18] <= core_tx_converter_sink_payload_last_be[1];
	core_tx_converter_converter_sink_payload_data[19] <= core_tx_converter_sink_payload_error[1];
	core_tx_converter_converter_sink_payload_data[27:20] <= core_tx_converter_sink_payload_data[23:16];
	core_tx_converter_converter_sink_payload_data[28] <= core_tx_converter_sink_payload_last_be[2];
	core_tx_converter_converter_sink_payload_data[29] <= core_tx_converter_sink_payload_error[2];
	core_tx_converter_converter_sink_payload_data[37:30] <= core_tx_converter_sink_payload_data[31:24];
	core_tx_converter_converter_sink_payload_data[38] <= core_tx_converter_sink_payload_last_be[3];
	core_tx_converter_converter_sink_payload_data[39] <= core_tx_converter_sink_payload_error[3];
// synthesis translate_off
	dummy_d_2 <= dummy_s;
// synthesis translate_on
end
assign core_tx_converter_source_valid = core_tx_converter_source_source_valid;
assign core_tx_converter_source_first = core_tx_converter_source_source_first;
assign core_tx_converter_source_last = core_tx_converter_source_source_last;
assign core_tx_converter_source_source_ready = core_tx_converter_source_ready;
assign {core_tx_converter_source_payload_error, core_tx_converter_source_payload_last_be, core_tx_converter_source_payload_data} = core_tx_converter_source_source_payload_data;
assign core_tx_converter_source_source_valid = core_tx_converter_converter_source_valid;
assign core_tx_converter_converter_source_ready = core_tx_converter_source_source_ready;
assign core_tx_converter_source_source_first = core_tx_converter_converter_source_first;
assign core_tx_converter_source_source_last = core_tx_converter_converter_source_last;
assign core_tx_converter_source_source_payload_data = core_tx_converter_converter_source_payload_data;
assign core_tx_converter_converter_first = (core_tx_converter_converter_mux == 1'd0);
assign core_tx_converter_converter_last = (core_tx_converter_converter_mux == 2'd3);
assign core_tx_converter_converter_source_valid = core_tx_converter_converter_sink_valid;
assign core_tx_converter_converter_source_first = (core_tx_converter_converter_sink_first & core_tx_converter_converter_first);
assign core_tx_converter_converter_source_last = (core_tx_converter_converter_sink_last & core_tx_converter_converter_last);
assign core_tx_converter_converter_sink_ready = (core_tx_converter_converter_last & core_tx_converter_converter_source_ready);

// synthesis translate_off
reg dummy_d_3;
// synthesis translate_on
always @(*) begin
	core_tx_converter_converter_source_payload_data <= 10'd0;
	case (core_tx_converter_converter_mux)
		1'd0: begin
			core_tx_converter_converter_source_payload_data <= core_tx_converter_converter_sink_payload_data[9:0];
		end
		1'd1: begin
			core_tx_converter_converter_source_payload_data <= core_tx_converter_converter_sink_payload_data[19:10];
		end
		2'd2: begin
			core_tx_converter_converter_source_payload_data <= core_tx_converter_converter_sink_payload_data[29:20];
		end
		default: begin
			core_tx_converter_converter_source_payload_data <= core_tx_converter_converter_sink_payload_data[39:30];
		end
	endcase
// synthesis translate_off
	dummy_d_3 <= dummy_s;
// synthesis translate_on
end
assign core_tx_converter_converter_source_payload_valid_token_count = core_tx_converter_converter_last;
assign core_tx_last_be_last_handler_sink_valid = core_tx_last_be_sink_sink_valid;
assign core_tx_last_be_sink_sink_ready = core_tx_last_be_last_handler_sink_ready;
assign core_tx_last_be_last_handler_sink_first = core_tx_last_be_sink_sink_first;
assign core_tx_last_be_last_handler_sink_last = core_tx_last_be_sink_sink_last;
assign core_tx_last_be_last_handler_sink_payload_data = core_tx_last_be_sink_sink_payload_data;
assign core_tx_last_be_last_handler_sink_payload_last_be = core_tx_last_be_sink_sink_payload_last_be;
assign core_tx_last_be_last_handler_sink_payload_error = core_tx_last_be_sink_sink_payload_error;
assign core_tx_last_be_source_source_valid = core_tx_last_be_last_handler_source_valid;
assign core_tx_last_be_last_handler_source_ready = core_tx_last_be_source_source_ready;
assign core_tx_last_be_source_source_first = core_tx_last_be_last_handler_source_first;
assign core_tx_last_be_source_source_last = core_tx_last_be_last_handler_source_last;
assign core_tx_last_be_source_source_payload_data = core_tx_last_be_last_handler_source_payload_data;
assign core_tx_last_be_source_source_payload_last_be = core_tx_last_be_last_handler_source_payload_last_be;
assign core_tx_last_be_source_source_payload_error = core_tx_last_be_last_handler_source_payload_error;

// synthesis translate_off
reg dummy_d_4;
// synthesis translate_on
always @(*) begin
	core_tx_last_be_last_handler_sink_ready <= 1'd0;
	core_tx_last_be_last_handler_source_valid <= 1'd0;
	core_tx_last_be_last_handler_source_first <= 1'd0;
	core_tx_last_be_last_handler_source_last <= 1'd0;
	core_tx_last_be_last_handler_source_payload_data <= 8'd0;
	core_tx_last_be_last_handler_source_payload_last_be <= 1'd0;
	core_tx_last_be_last_handler_source_payload_error <= 1'd0;
	txdatapath_liteethmactxlastbe_next_state <= 1'd0;
	txdatapath_liteethmactxlastbe_next_state <= txdatapath_liteethmactxlastbe_state;
	case (txdatapath_liteethmactxlastbe_state)
		1'd1: begin
			core_tx_last_be_last_handler_sink_ready <= 1'd1;
			if ((core_tx_last_be_last_handler_sink_valid & core_tx_last_be_last_handler_sink_last)) begin
				txdatapath_liteethmactxlastbe_next_state <= 1'd0;
			end
		end
		default: begin
			core_tx_last_be_last_handler_source_valid <= core_tx_last_be_last_handler_sink_valid;
			core_tx_last_be_last_handler_sink_ready <= core_tx_last_be_last_handler_source_ready;
			core_tx_last_be_last_handler_source_first <= core_tx_last_be_last_handler_sink_first;
			core_tx_last_be_last_handler_source_last <= core_tx_last_be_last_handler_sink_last;
			core_tx_last_be_last_handler_source_payload_data <= core_tx_last_be_last_handler_sink_payload_data;
			core_tx_last_be_last_handler_source_payload_last_be <= core_tx_last_be_last_handler_sink_payload_last_be;
			core_tx_last_be_last_handler_source_payload_error <= core_tx_last_be_last_handler_sink_payload_error;
			core_tx_last_be_last_handler_source_last <= (core_tx_last_be_last_handler_sink_payload_last_be != 1'd0);
			if ((core_tx_last_be_last_handler_sink_valid & core_tx_last_be_last_handler_sink_ready)) begin
				if ((core_tx_last_be_last_handler_source_last & (~core_tx_last_be_last_handler_sink_last))) begin
					txdatapath_liteethmactxlastbe_next_state <= 1'd1;
				end
			end
		end
	endcase
// synthesis translate_off
	dummy_d_4 <= dummy_s;
// synthesis translate_on
end
assign core_tx_padding_counter_done = (core_tx_padding_counter >= 6'd59);

// synthesis translate_off
reg dummy_d_5;
// synthesis translate_on
always @(*) begin
	core_tx_padding_sink_ready <= 1'd0;
	core_tx_padding_source_valid <= 1'd0;
	core_tx_padding_source_first <= 1'd0;
	core_tx_padding_source_last <= 1'd0;
	core_tx_padding_source_payload_data <= 8'd0;
	core_tx_padding_source_payload_last_be <= 1'd0;
	core_tx_padding_source_payload_error <= 1'd0;
	txdatapath_liteethmacpaddinginserter_next_state <= 1'd0;
	core_tx_padding_counter_liteethmac_clockdomainsrenamer0_next_value <= 16'd0;
	core_tx_padding_counter_liteethmac_clockdomainsrenamer0_next_value_ce <= 1'd0;
	txdatapath_liteethmacpaddinginserter_next_state <= txdatapath_liteethmacpaddinginserter_state;
	case (txdatapath_liteethmacpaddinginserter_state)
		1'd1: begin
			core_tx_padding_source_valid <= 1'd1;
			if (core_tx_padding_counter_done) begin
				core_tx_padding_source_payload_last_be <= 1'd1;
				core_tx_padding_source_last <= 1'd1;
			end
			core_tx_padding_source_payload_data <= 1'd0;
			if ((core_tx_padding_source_valid & core_tx_padding_source_ready)) begin
				core_tx_padding_counter_liteethmac_clockdomainsrenamer0_next_value <= (core_tx_padding_counter + 1'd1);
				core_tx_padding_counter_liteethmac_clockdomainsrenamer0_next_value_ce <= 1'd1;
				if (core_tx_padding_counter_done) begin
					core_tx_padding_counter_liteethmac_clockdomainsrenamer0_next_value <= 1'd0;
					core_tx_padding_counter_liteethmac_clockdomainsrenamer0_next_value_ce <= 1'd1;
					txdatapath_liteethmacpaddinginserter_next_state <= 1'd0;
				end
			end
		end
		default: begin
			core_tx_padding_source_valid <= core_tx_padding_sink_valid;
			core_tx_padding_sink_ready <= core_tx_padding_source_ready;
			core_tx_padding_source_first <= core_tx_padding_sink_first;
			core_tx_padding_source_last <= core_tx_padding_sink_last;
			core_tx_padding_source_payload_data <= core_tx_padding_sink_payload_data;
			core_tx_padding_source_payload_last_be <= core_tx_padding_sink_payload_last_be;
			core_tx_padding_source_payload_error <= core_tx_padding_sink_payload_error;
			if ((core_tx_padding_source_valid & core_tx_padding_source_ready)) begin
				core_tx_padding_counter_liteethmac_clockdomainsrenamer0_next_value <= (core_tx_padding_counter + 1'd1);
				core_tx_padding_counter_liteethmac_clockdomainsrenamer0_next_value_ce <= 1'd1;
				if (core_tx_padding_sink_last) begin
					if ((~core_tx_padding_counter_done)) begin
						core_tx_padding_source_last <= 1'd0;
						core_tx_padding_source_payload_last_be <= 1'd0;
						txdatapath_liteethmacpaddinginserter_next_state <= 1'd1;
					end else begin
						if (((core_tx_padding_counter == 6'd59) & (core_tx_padding_sink_payload_last_be < 1'd1))) begin
							core_tx_padding_source_payload_last_be <= 1'd1;
						end else begin
							core_tx_padding_counter_liteethmac_clockdomainsrenamer0_next_value <= 1'd0;
							core_tx_padding_counter_liteethmac_clockdomainsrenamer0_next_value_ce <= 1'd1;
						end
					end
				end
			end
		end
	endcase
// synthesis translate_off
	dummy_d_5 <= dummy_s;
// synthesis translate_on
end
assign core_tx_crc_data0 = core_tx_crc_sink_payload_data;
assign core_tx_crc_be = core_tx_crc_sink_payload_last_be;
assign core_tx_crc_cnt_done = (core_tx_crc_cnt == 1'd0);
assign core_tx_crc_sink_valid = core_tx_crc_source_source_valid;
assign core_tx_crc_source_source_ready = core_tx_crc_sink_ready;
assign core_tx_crc_sink_first = core_tx_crc_source_source_first;
assign core_tx_crc_sink_last = core_tx_crc_source_source_last;
assign core_tx_crc_sink_payload_data = core_tx_crc_source_source_payload_data;
assign core_tx_crc_sink_payload_last_be = core_tx_crc_source_source_payload_last_be;
assign core_tx_crc_sink_payload_error = core_tx_crc_source_source_payload_error;
assign core_tx_crc_data1 = core_tx_crc_data0;
assign core_tx_crc_crc_prev = core_tx_crc_reg;

// synthesis translate_off
reg dummy_d_6;
// synthesis translate_on
always @(*) begin
	core_tx_crc_value <= 32'd0;
	core_tx_crc_error <= 1'd0;
	if (core_tx_crc_be) begin
		core_tx_crc_value <= ({core_tx_crc_crc_next[0], core_tx_crc_crc_next[1], core_tx_crc_crc_next[2], core_tx_crc_crc_next[3], core_tx_crc_crc_next[4], core_tx_crc_crc_next[5], core_tx_crc_crc_next[6], core_tx_crc_crc_next[7], core_tx_crc_crc_next[8], core_tx_crc_crc_next[9], core_tx_crc_crc_next[10], core_tx_crc_crc_next[11], core_tx_crc_crc_next[12], core_tx_crc_crc_next[13], core_tx_crc_crc_next[14], core_tx_crc_crc_next[15], core_tx_crc_crc_next[16], core_tx_crc_crc_next[17], core_tx_crc_crc_next[18], core_tx_crc_crc_next[19], core_tx_crc_crc_next[20], core_tx_crc_crc_next[21], core_tx_crc_crc_next[22], core_tx_crc_crc_next[23], core_tx_crc_crc_next[24], core_tx_crc_crc_next[25], core_tx_crc_crc_next[26], core_tx_crc_crc_next[27], core_tx_crc_crc_next[28], core_tx_crc_crc_next[29], core_tx_crc_crc_next[30], core_tx_crc_crc_next[31]} ^ 32'd4294967295);
		core_tx_crc_error <= (core_tx_crc_crc_next != 32'd3338984827);
	end
// synthesis translate_off
	dummy_d_6 <= dummy_s;
// synthesis translate_on
end

// synthesis translate_off
reg dummy_d_7;
// synthesis translate_on
always @(*) begin
	core_tx_crc_crc_next <= 32'd0;
	core_tx_crc_crc_next[0] <= (((core_tx_crc_crc_prev[24] ^ core_tx_crc_crc_prev[30]) ^ core_tx_crc_data1[1]) ^ core_tx_crc_data1[7]);
	core_tx_crc_crc_next[1] <= (((((((core_tx_crc_crc_prev[25] ^ core_tx_crc_crc_prev[31]) ^ core_tx_crc_data1[0]) ^ core_tx_crc_data1[6]) ^ core_tx_crc_crc_prev[24]) ^ core_tx_crc_crc_prev[30]) ^ core_tx_crc_data1[1]) ^ core_tx_crc_data1[7]);
	core_tx_crc_crc_next[2] <= (((((((((core_tx_crc_crc_prev[26] ^ core_tx_crc_data1[5]) ^ core_tx_crc_crc_prev[25]) ^ core_tx_crc_crc_prev[31]) ^ core_tx_crc_data1[0]) ^ core_tx_crc_data1[6]) ^ core_tx_crc_crc_prev[24]) ^ core_tx_crc_crc_prev[30]) ^ core_tx_crc_data1[1]) ^ core_tx_crc_data1[7]);
	core_tx_crc_crc_next[3] <= (((((((core_tx_crc_crc_prev[27] ^ core_tx_crc_data1[4]) ^ core_tx_crc_crc_prev[26]) ^ core_tx_crc_data1[5]) ^ core_tx_crc_crc_prev[25]) ^ core_tx_crc_crc_prev[31]) ^ core_tx_crc_data1[0]) ^ core_tx_crc_data1[6]);
	core_tx_crc_crc_next[4] <= (((((((((core_tx_crc_crc_prev[28] ^ core_tx_crc_data1[3]) ^ core_tx_crc_crc_prev[27]) ^ core_tx_crc_data1[4]) ^ core_tx_crc_crc_prev[26]) ^ core_tx_crc_data1[5]) ^ core_tx_crc_crc_prev[24]) ^ core_tx_crc_crc_prev[30]) ^ core_tx_crc_data1[1]) ^ core_tx_crc_data1[7]);
	core_tx_crc_crc_next[5] <= (((((((((((((core_tx_crc_crc_prev[29] ^ core_tx_crc_data1[2]) ^ core_tx_crc_crc_prev[28]) ^ core_tx_crc_data1[3]) ^ core_tx_crc_crc_prev[27]) ^ core_tx_crc_data1[4]) ^ core_tx_crc_crc_prev[25]) ^ core_tx_crc_crc_prev[31]) ^ core_tx_crc_data1[0]) ^ core_tx_crc_data1[6]) ^ core_tx_crc_crc_prev[24]) ^ core_tx_crc_crc_prev[30]) ^ core_tx_crc_data1[1]) ^ core_tx_crc_data1[7]);
	core_tx_crc_crc_next[6] <= (((((((((((core_tx_crc_crc_prev[30] ^ core_tx_crc_data1[1]) ^ core_tx_crc_crc_prev[29]) ^ core_tx_crc_data1[2]) ^ core_tx_crc_crc_prev[28]) ^ core_tx_crc_data1[3]) ^ core_tx_crc_crc_prev[26]) ^ core_tx_crc_data1[5]) ^ core_tx_crc_crc_prev[25]) ^ core_tx_crc_crc_prev[31]) ^ core_tx_crc_data1[0]) ^ core_tx_crc_data1[6]);
	core_tx_crc_crc_next[7] <= (((((((((core_tx_crc_crc_prev[31] ^ core_tx_crc_data1[0]) ^ core_tx_crc_crc_prev[29]) ^ core_tx_crc_data1[2]) ^ core_tx_crc_crc_prev[27]) ^ core_tx_crc_data1[4]) ^ core_tx_crc_crc_prev[26]) ^ core_tx_crc_data1[5]) ^ core_tx_crc_crc_prev[24]) ^ core_tx_crc_data1[7]);
	core_tx_crc_crc_next[8] <= ((((((((core_tx_crc_crc_prev[0] ^ core_tx_crc_crc_prev[28]) ^ core_tx_crc_data1[3]) ^ core_tx_crc_crc_prev[27]) ^ core_tx_crc_data1[4]) ^ core_tx_crc_crc_prev[25]) ^ core_tx_crc_data1[6]) ^ core_tx_crc_crc_prev[24]) ^ core_tx_crc_data1[7]);
	core_tx_crc_crc_next[9] <= ((((((((core_tx_crc_crc_prev[1] ^ core_tx_crc_crc_prev[29]) ^ core_tx_crc_data1[2]) ^ core_tx_crc_crc_prev[28]) ^ core_tx_crc_data1[3]) ^ core_tx_crc_crc_prev[26]) ^ core_tx_crc_data1[5]) ^ core_tx_crc_crc_prev[25]) ^ core_tx_crc_data1[6]);
	core_tx_crc_crc_next[10] <= ((((((((core_tx_crc_crc_prev[2] ^ core_tx_crc_crc_prev[29]) ^ core_tx_crc_data1[2]) ^ core_tx_crc_crc_prev[27]) ^ core_tx_crc_data1[4]) ^ core_tx_crc_crc_prev[26]) ^ core_tx_crc_data1[5]) ^ core_tx_crc_crc_prev[24]) ^ core_tx_crc_data1[7]);
	core_tx_crc_crc_next[11] <= ((((((((core_tx_crc_crc_prev[3] ^ core_tx_crc_crc_prev[28]) ^ core_tx_crc_data1[3]) ^ core_tx_crc_crc_prev[27]) ^ core_tx_crc_data1[4]) ^ core_tx_crc_crc_prev[25]) ^ core_tx_crc_data1[6]) ^ core_tx_crc_crc_prev[24]) ^ core_tx_crc_data1[7]);
	core_tx_crc_crc_next[12] <= ((((((((((((core_tx_crc_crc_prev[4] ^ core_tx_crc_crc_prev[29]) ^ core_tx_crc_data1[2]) ^ core_tx_crc_crc_prev[28]) ^ core_tx_crc_data1[3]) ^ core_tx_crc_crc_prev[26]) ^ core_tx_crc_data1[5]) ^ core_tx_crc_crc_prev[25]) ^ core_tx_crc_data1[6]) ^ core_tx_crc_crc_prev[24]) ^ core_tx_crc_crc_prev[30]) ^ core_tx_crc_data1[1]) ^ core_tx_crc_data1[7]);
	core_tx_crc_crc_next[13] <= ((((((((((((core_tx_crc_crc_prev[5] ^ core_tx_crc_crc_prev[30]) ^ core_tx_crc_data1[1]) ^ core_tx_crc_crc_prev[29]) ^ core_tx_crc_data1[2]) ^ core_tx_crc_crc_prev[27]) ^ core_tx_crc_data1[4]) ^ core_tx_crc_crc_prev[26]) ^ core_tx_crc_data1[5]) ^ core_tx_crc_crc_prev[25]) ^ core_tx_crc_crc_prev[31]) ^ core_tx_crc_data1[0]) ^ core_tx_crc_data1[6]);
	core_tx_crc_crc_next[14] <= ((((((((((core_tx_crc_crc_prev[6] ^ core_tx_crc_crc_prev[31]) ^ core_tx_crc_data1[0]) ^ core_tx_crc_crc_prev[30]) ^ core_tx_crc_data1[1]) ^ core_tx_crc_crc_prev[28]) ^ core_tx_crc_data1[3]) ^ core_tx_crc_crc_prev[27]) ^ core_tx_crc_data1[4]) ^ core_tx_crc_crc_prev[26]) ^ core_tx_crc_data1[5]);
	core_tx_crc_crc_next[15] <= ((((((((core_tx_crc_crc_prev[7] ^ core_tx_crc_crc_prev[31]) ^ core_tx_crc_data1[0]) ^ core_tx_crc_crc_prev[29]) ^ core_tx_crc_data1[2]) ^ core_tx_crc_crc_prev[28]) ^ core_tx_crc_data1[3]) ^ core_tx_crc_crc_prev[27]) ^ core_tx_crc_data1[4]);
	core_tx_crc_crc_next[16] <= ((((((core_tx_crc_crc_prev[8] ^ core_tx_crc_crc_prev[29]) ^ core_tx_crc_data1[2]) ^ core_tx_crc_crc_prev[28]) ^ core_tx_crc_data1[3]) ^ core_tx_crc_crc_prev[24]) ^ core_tx_crc_data1[7]);
	core_tx_crc_crc_next[17] <= ((((((core_tx_crc_crc_prev[9] ^ core_tx_crc_crc_prev[30]) ^ core_tx_crc_data1[1]) ^ core_tx_crc_crc_prev[29]) ^ core_tx_crc_data1[2]) ^ core_tx_crc_crc_prev[25]) ^ core_tx_crc_data1[6]);
	core_tx_crc_crc_next[18] <= ((((((core_tx_crc_crc_prev[10] ^ core_tx_crc_crc_prev[31]) ^ core_tx_crc_data1[0]) ^ core_tx_crc_crc_prev[30]) ^ core_tx_crc_data1[1]) ^ core_tx_crc_crc_prev[26]) ^ core_tx_crc_data1[5]);
	core_tx_crc_crc_next[19] <= ((((core_tx_crc_crc_prev[11] ^ core_tx_crc_crc_prev[31]) ^ core_tx_crc_data1[0]) ^ core_tx_crc_crc_prev[27]) ^ core_tx_crc_data1[4]);
	core_tx_crc_crc_next[20] <= ((core_tx_crc_crc_prev[12] ^ core_tx_crc_crc_prev[28]) ^ core_tx_crc_data1[3]);
	core_tx_crc_crc_next[21] <= ((core_tx_crc_crc_prev[13] ^ core_tx_crc_crc_prev[29]) ^ core_tx_crc_data1[2]);
	core_tx_crc_crc_next[22] <= ((core_tx_crc_crc_prev[14] ^ core_tx_crc_crc_prev[24]) ^ core_tx_crc_data1[7]);
	core_tx_crc_crc_next[23] <= ((((((core_tx_crc_crc_prev[15] ^ core_tx_crc_crc_prev[25]) ^ core_tx_crc_data1[6]) ^ core_tx_crc_crc_prev[24]) ^ core_tx_crc_crc_prev[30]) ^ core_tx_crc_data1[1]) ^ core_tx_crc_data1[7]);
	core_tx_crc_crc_next[24] <= ((((((core_tx_crc_crc_prev[16] ^ core_tx_crc_crc_prev[26]) ^ core_tx_crc_data1[5]) ^ core_tx_crc_crc_prev[25]) ^ core_tx_crc_crc_prev[31]) ^ core_tx_crc_data1[0]) ^ core_tx_crc_data1[6]);
	core_tx_crc_crc_next[25] <= ((((core_tx_crc_crc_prev[17] ^ core_tx_crc_crc_prev[27]) ^ core_tx_crc_data1[4]) ^ core_tx_crc_crc_prev[26]) ^ core_tx_crc_data1[5]);
	core_tx_crc_crc_next[26] <= ((((((((core_tx_crc_crc_prev[18] ^ core_tx_crc_crc_prev[28]) ^ core_tx_crc_data1[3]) ^ core_tx_crc_crc_prev[27]) ^ core_tx_crc_data1[4]) ^ core_tx_crc_crc_prev[24]) ^ core_tx_crc_crc_prev[30]) ^ core_tx_crc_data1[1]) ^ core_tx_crc_data1[7]);
	core_tx_crc_crc_next[27] <= ((((((((core_tx_crc_crc_prev[19] ^ core_tx_crc_crc_prev[29]) ^ core_tx_crc_data1[2]) ^ core_tx_crc_crc_prev[28]) ^ core_tx_crc_data1[3]) ^ core_tx_crc_crc_prev[25]) ^ core_tx_crc_crc_prev[31]) ^ core_tx_crc_data1[0]) ^ core_tx_crc_data1[6]);
	core_tx_crc_crc_next[28] <= ((((((core_tx_crc_crc_prev[20] ^ core_tx_crc_crc_prev[30]) ^ core_tx_crc_data1[1]) ^ core_tx_crc_crc_prev[29]) ^ core_tx_crc_data1[2]) ^ core_tx_crc_crc_prev[26]) ^ core_tx_crc_data1[5]);
	core_tx_crc_crc_next[29] <= ((((((core_tx_crc_crc_prev[21] ^ core_tx_crc_crc_prev[31]) ^ core_tx_crc_data1[0]) ^ core_tx_crc_crc_prev[30]) ^ core_tx_crc_data1[1]) ^ core_tx_crc_crc_prev[27]) ^ core_tx_crc_data1[4]);
	core_tx_crc_crc_next[30] <= ((((core_tx_crc_crc_prev[22] ^ core_tx_crc_crc_prev[31]) ^ core_tx_crc_data1[0]) ^ core_tx_crc_crc_prev[28]) ^ core_tx_crc_data1[3]);
	core_tx_crc_crc_next[31] <= ((core_tx_crc_crc_prev[23] ^ core_tx_crc_crc_prev[29]) ^ core_tx_crc_data1[2]);
// synthesis translate_off
	dummy_d_7 <= dummy_s;
// synthesis translate_on
end

// synthesis translate_off
reg dummy_d_8;
// synthesis translate_on
always @(*) begin
	core_tx_crc_sink_ready <= 1'd0;
	core_tx_crc_source_valid <= 1'd0;
	core_tx_crc_source_first <= 1'd0;
	core_tx_crc_source_last <= 1'd0;
	core_tx_crc_source_payload_data <= 8'd0;
	core_tx_crc_source_payload_last_be <= 1'd0;
	core_tx_crc_source_payload_error <= 1'd0;
	core_tx_crc_ce <= 1'd0;
	core_tx_crc_reset <= 1'd0;
	core_tx_crc_fsm_is_ongoing <= 1'd0;
	core_tx_crc_sync_is_ongoing <= 1'd0;
	txdatapath_bufferizeendpoints_next_state <= 2'd0;
	core_tx_crc_crc_packet_liteethmac_clockdomainsrenamer1_next_value0 <= 32'd0;
	core_tx_crc_crc_packet_liteethmac_clockdomainsrenamer1_next_value_ce0 <= 1'd0;
	core_tx_crc_last_be_liteethmac_clockdomainsrenamer1_next_value1 <= 1'd0;
	core_tx_crc_last_be_liteethmac_clockdomainsrenamer1_next_value_ce1 <= 1'd0;
	txdatapath_bufferizeendpoints_next_state <= txdatapath_bufferizeendpoints_state;
	case (txdatapath_bufferizeendpoints_state)
		1'd1: begin
			core_tx_crc_ce <= (core_tx_crc_sink_valid & core_tx_crc_source_ready);
			core_tx_crc_source_valid <= core_tx_crc_sink_valid;
			core_tx_crc_sink_ready <= core_tx_crc_source_ready;
			core_tx_crc_source_first <= core_tx_crc_sink_first;
			core_tx_crc_source_last <= core_tx_crc_sink_last;
			core_tx_crc_source_payload_data <= core_tx_crc_sink_payload_data;
			core_tx_crc_source_payload_last_be <= core_tx_crc_sink_payload_last_be;
			core_tx_crc_source_payload_error <= core_tx_crc_sink_payload_error;
			core_tx_crc_source_last <= 1'd0;
			core_tx_crc_source_payload_last_be <= 1'd0;
			if (core_tx_crc_sink_last) begin
				if (core_tx_crc_sink_payload_last_be) begin
					core_tx_crc_source_payload_data <= slice_proxy[7:0];
				end
				if ((1'd0 & (core_tx_crc_sink_payload_last_be <= 4'd15))) begin
					core_tx_crc_source_last <= 1'd1;
					core_tx_crc_source_payload_last_be <= (core_tx_crc_sink_payload_last_be <<< 3'sd5);
				end
			end
			if (((core_tx_crc_sink_valid & core_tx_crc_sink_last) & core_tx_crc_source_ready)) begin
				if ((1'd0 & (core_tx_crc_sink_payload_last_be <= 4'd15))) begin
					txdatapath_bufferizeendpoints_next_state <= 1'd0;
				end else begin
					core_tx_crc_crc_packet_liteethmac_clockdomainsrenamer1_next_value0 <= core_tx_crc_value;
					core_tx_crc_crc_packet_liteethmac_clockdomainsrenamer1_next_value_ce0 <= 1'd1;
					if (1'd0) begin
						core_tx_crc_last_be_liteethmac_clockdomainsrenamer1_next_value1 <= (core_tx_crc_sink_payload_last_be >>> 3'd4);
						core_tx_crc_last_be_liteethmac_clockdomainsrenamer1_next_value_ce1 <= 1'd1;
					end else begin
						core_tx_crc_last_be_liteethmac_clockdomainsrenamer1_next_value1 <= core_tx_crc_sink_payload_last_be;
						core_tx_crc_last_be_liteethmac_clockdomainsrenamer1_next_value_ce1 <= 1'd1;
					end
					txdatapath_bufferizeendpoints_next_state <= 2'd2;
				end
			end
		end
		2'd2: begin
			core_tx_crc_source_valid <= 1'd1;
			case (core_tx_crc_cnt)
				1'd0: begin
					core_tx_crc_source_payload_data <= core_tx_crc_crc_packet[31:24];
				end
				1'd1: begin
					core_tx_crc_source_payload_data <= core_tx_crc_crc_packet[23:16];
				end
				2'd2: begin
					core_tx_crc_source_payload_data <= core_tx_crc_crc_packet[15:8];
				end
				default: begin
					core_tx_crc_source_payload_data <= core_tx_crc_crc_packet[7:0];
				end
			endcase
			if (core_tx_crc_cnt_done) begin
				core_tx_crc_source_last <= 1'd1;
				if (core_tx_crc_source_ready) begin
					txdatapath_bufferizeendpoints_next_state <= 1'd0;
				end
			end
			core_tx_crc_sync_is_ongoing <= 1'd1;
		end
		default: begin
			core_tx_crc_reset <= 1'd1;
			core_tx_crc_sink_ready <= 1'd1;
			if (core_tx_crc_sink_valid) begin
				core_tx_crc_sink_ready <= 1'd0;
				txdatapath_bufferizeendpoints_next_state <= 1'd1;
			end
			core_tx_crc_fsm_is_ongoing <= 1'd1;
		end
	endcase
// synthesis translate_off
	dummy_d_8 <= dummy_s;
// synthesis translate_on
end
assign core_tx_crc_pipe_valid_sink_ready = ((~core_tx_crc_pipe_valid_source_valid) | core_tx_crc_pipe_valid_source_ready);
assign core_tx_crc_pipe_valid_sink_valid = core_tx_crc_sink_sink_valid;
assign core_tx_crc_sink_sink_ready = core_tx_crc_pipe_valid_sink_ready;
assign core_tx_crc_pipe_valid_sink_first = core_tx_crc_sink_sink_first;
assign core_tx_crc_pipe_valid_sink_last = core_tx_crc_sink_sink_last;
assign core_tx_crc_pipe_valid_sink_payload_data = core_tx_crc_sink_sink_payload_data;
assign core_tx_crc_pipe_valid_sink_payload_last_be = core_tx_crc_sink_sink_payload_last_be;
assign core_tx_crc_pipe_valid_sink_payload_error = core_tx_crc_sink_sink_payload_error;
assign core_tx_crc_source_source_valid = core_tx_crc_pipe_valid_source_valid;
assign core_tx_crc_pipe_valid_source_ready = core_tx_crc_source_source_ready;
assign core_tx_crc_source_source_first = core_tx_crc_pipe_valid_source_first;
assign core_tx_crc_source_source_last = core_tx_crc_pipe_valid_source_last;
assign core_tx_crc_source_source_payload_data = core_tx_crc_pipe_valid_source_payload_data;
assign core_tx_crc_source_source_payload_last_be = core_tx_crc_pipe_valid_source_payload_last_be;
assign core_tx_crc_source_source_payload_error = core_tx_crc_pipe_valid_source_payload_error;
assign core_tx_preamble_source_payload_last_be = core_tx_preamble_sink_payload_last_be;

// synthesis translate_off
reg dummy_d_9;
// synthesis translate_on
always @(*) begin
	core_tx_preamble_sink_ready <= 1'd0;
	core_tx_preamble_source_valid <= 1'd0;
	core_tx_preamble_source_first <= 1'd0;
	core_tx_preamble_source_last <= 1'd0;
	core_tx_preamble_source_payload_data <= 8'd0;
	core_tx_preamble_source_payload_error <= 1'd0;
	txdatapath_liteethmacpreambleinserter_next_state <= 2'd0;
	core_tx_preamble_count_liteethmac_clockdomainsrenamer2_next_value <= 3'd0;
	core_tx_preamble_count_liteethmac_clockdomainsrenamer2_next_value_ce <= 1'd0;
	core_tx_preamble_source_payload_data <= core_tx_preamble_sink_payload_data;
	txdatapath_liteethmacpreambleinserter_next_state <= txdatapath_liteethmacpreambleinserter_state;
	case (txdatapath_liteethmacpreambleinserter_state)
		1'd1: begin
			core_tx_preamble_source_valid <= 1'd1;
			case (core_tx_preamble_count)
				1'd0: begin
					core_tx_preamble_source_payload_data <= core_tx_preamble_preamble[7:0];
				end
				1'd1: begin
					core_tx_preamble_source_payload_data <= core_tx_preamble_preamble[15:8];
				end
				2'd2: begin
					core_tx_preamble_source_payload_data <= core_tx_preamble_preamble[23:16];
				end
				2'd3: begin
					core_tx_preamble_source_payload_data <= core_tx_preamble_preamble[31:24];
				end
				3'd4: begin
					core_tx_preamble_source_payload_data <= core_tx_preamble_preamble[39:32];
				end
				3'd5: begin
					core_tx_preamble_source_payload_data <= core_tx_preamble_preamble[47:40];
				end
				3'd6: begin
					core_tx_preamble_source_payload_data <= core_tx_preamble_preamble[55:48];
				end
				default: begin
					core_tx_preamble_source_payload_data <= core_tx_preamble_preamble[63:56];
				end
			endcase
			if (core_tx_preamble_source_ready) begin
				if ((core_tx_preamble_count == 3'd7)) begin
					txdatapath_liteethmacpreambleinserter_next_state <= 2'd2;
				end else begin
					core_tx_preamble_count_liteethmac_clockdomainsrenamer2_next_value <= (core_tx_preamble_count + 1'd1);
					core_tx_preamble_count_liteethmac_clockdomainsrenamer2_next_value_ce <= 1'd1;
				end
			end
		end
		2'd2: begin
			core_tx_preamble_source_valid <= core_tx_preamble_sink_valid;
			core_tx_preamble_sink_ready <= core_tx_preamble_source_ready;
			core_tx_preamble_source_first <= core_tx_preamble_sink_first;
			core_tx_preamble_source_last <= core_tx_preamble_sink_last;
			core_tx_preamble_source_payload_error <= core_tx_preamble_sink_payload_error;
			if (((core_tx_preamble_sink_valid & core_tx_preamble_sink_last) & core_tx_preamble_source_ready)) begin
				txdatapath_liteethmacpreambleinserter_next_state <= 1'd0;
			end
		end
		default: begin
			core_tx_preamble_sink_ready <= 1'd1;
			core_tx_preamble_count_liteethmac_clockdomainsrenamer2_next_value <= 1'd0;
			core_tx_preamble_count_liteethmac_clockdomainsrenamer2_next_value_ce <= 1'd1;
			if (core_tx_preamble_sink_valid) begin
				core_tx_preamble_sink_ready <= 1'd0;
				txdatapath_liteethmacpreambleinserter_next_state <= 1'd1;
			end
		end
	endcase
// synthesis translate_off
	dummy_d_9 <= dummy_s;
// synthesis translate_on
end

// synthesis translate_off
reg dummy_d_10;
// synthesis translate_on
always @(*) begin
	core_tx_gap_sink_ready <= 1'd0;
	core_tx_gap_source_valid <= 1'd0;
	core_tx_gap_source_first <= 1'd0;
	core_tx_gap_source_last <= 1'd0;
	core_tx_gap_source_payload_data <= 8'd0;
	core_tx_gap_source_payload_last_be <= 1'd0;
	core_tx_gap_source_payload_error <= 1'd0;
	txdatapath_liteethmacgap_next_state <= 1'd0;
	core_tx_gap_counter_liteethmac_clockdomainsrenamer3_next_value <= 4'd0;
	core_tx_gap_counter_liteethmac_clockdomainsrenamer3_next_value_ce <= 1'd0;
	txdatapath_liteethmacgap_next_state <= txdatapath_liteethmacgap_state;
	case (txdatapath_liteethmacgap_state)
		1'd1: begin
			core_tx_gap_counter_liteethmac_clockdomainsrenamer3_next_value <= (core_tx_gap_counter + 1'd1);
			core_tx_gap_counter_liteethmac_clockdomainsrenamer3_next_value_ce <= 1'd1;
			if ((core_tx_gap_counter == 4'd11)) begin
				txdatapath_liteethmacgap_next_state <= 1'd0;
			end
		end
		default: begin
			core_tx_gap_counter_liteethmac_clockdomainsrenamer3_next_value <= 1'd0;
			core_tx_gap_counter_liteethmac_clockdomainsrenamer3_next_value_ce <= 1'd1;
			core_tx_gap_source_valid <= core_tx_gap_sink_valid;
			core_tx_gap_sink_ready <= core_tx_gap_source_ready;
			core_tx_gap_source_first <= core_tx_gap_sink_first;
			core_tx_gap_source_last <= core_tx_gap_sink_last;
			core_tx_gap_source_payload_data <= core_tx_gap_sink_payload_data;
			core_tx_gap_source_payload_last_be <= core_tx_gap_sink_payload_last_be;
			core_tx_gap_source_payload_error <= core_tx_gap_sink_payload_error;
			if (((core_tx_gap_sink_valid & core_tx_gap_sink_last) & core_tx_gap_sink_ready)) begin
				txdatapath_liteethmacgap_next_state <= 1'd1;
			end
		end
	endcase
// synthesis translate_off
	dummy_d_10 <= dummy_s;
// synthesis translate_on
end
assign core_tx_cdc_sink_sink_valid = core_sink_valid;
assign core_sink_ready = core_tx_cdc_sink_sink_ready;
assign core_tx_cdc_sink_sink_first = core_sink_first;
assign core_tx_cdc_sink_sink_last = core_sink_last;
assign core_tx_cdc_sink_sink_payload_data = core_sink_payload_data;
assign core_tx_cdc_sink_sink_payload_last_be = core_sink_payload_last_be;
assign core_tx_cdc_sink_sink_payload_error = core_sink_payload_error;
assign core_tx_converter_sink_valid = core_tx_cdc_source_source_valid;
assign core_tx_cdc_source_source_ready = core_tx_converter_sink_ready;
assign core_tx_converter_sink_first = core_tx_cdc_source_source_first;
assign core_tx_converter_sink_last = core_tx_cdc_source_source_last;
assign core_tx_converter_sink_payload_data = core_tx_cdc_source_source_payload_data;
assign core_tx_converter_sink_payload_last_be = core_tx_cdc_source_source_payload_last_be;
assign core_tx_converter_sink_payload_error = core_tx_cdc_source_source_payload_error;
assign core_tx_last_be_sink_sink_valid = core_tx_converter_source_valid;
assign core_tx_converter_source_ready = core_tx_last_be_sink_sink_ready;
assign core_tx_last_be_sink_sink_first = core_tx_converter_source_first;
assign core_tx_last_be_sink_sink_last = core_tx_converter_source_last;
assign core_tx_last_be_sink_sink_payload_data = core_tx_converter_source_payload_data;
assign core_tx_last_be_sink_sink_payload_last_be = core_tx_converter_source_payload_last_be;
assign core_tx_last_be_sink_sink_payload_error = core_tx_converter_source_payload_error;
assign core_tx_padding_sink_valid = core_tx_last_be_source_source_valid;
assign core_tx_last_be_source_source_ready = core_tx_padding_sink_ready;
assign core_tx_padding_sink_first = core_tx_last_be_source_source_first;
assign core_tx_padding_sink_last = core_tx_last_be_source_source_last;
assign core_tx_padding_sink_payload_data = core_tx_last_be_source_source_payload_data;
assign core_tx_padding_sink_payload_last_be = core_tx_last_be_source_source_payload_last_be;
assign core_tx_padding_sink_payload_error = core_tx_last_be_source_source_payload_error;
assign core_tx_crc_sink_sink_valid = core_tx_padding_source_valid;
assign core_tx_padding_source_ready = core_tx_crc_sink_sink_ready;
assign core_tx_crc_sink_sink_first = core_tx_padding_source_first;
assign core_tx_crc_sink_sink_last = core_tx_padding_source_last;
assign core_tx_crc_sink_sink_payload_data = core_tx_padding_source_payload_data;
assign core_tx_crc_sink_sink_payload_last_be = core_tx_padding_source_payload_last_be;
assign core_tx_crc_sink_sink_payload_error = core_tx_padding_source_payload_error;
assign core_tx_preamble_sink_valid = core_tx_crc_source_valid;
assign core_tx_crc_source_ready = core_tx_preamble_sink_ready;
assign core_tx_preamble_sink_first = core_tx_crc_source_first;
assign core_tx_preamble_sink_last = core_tx_crc_source_last;
assign core_tx_preamble_sink_payload_data = core_tx_crc_source_payload_data;
assign core_tx_preamble_sink_payload_last_be = core_tx_crc_source_payload_last_be;
assign core_tx_preamble_sink_payload_error = core_tx_crc_source_payload_error;
assign core_tx_gap_sink_valid = core_tx_preamble_source_valid;
assign core_tx_preamble_source_ready = core_tx_gap_sink_ready;
assign core_tx_gap_sink_first = core_tx_preamble_source_first;
assign core_tx_gap_sink_last = core_tx_preamble_source_last;
assign core_tx_gap_sink_payload_data = core_tx_preamble_source_payload_data;
assign core_tx_gap_sink_payload_last_be = core_tx_preamble_source_payload_last_be;
assign core_tx_gap_sink_payload_error = core_tx_preamble_source_payload_error;
assign tx_sink_valid = core_tx_gap_source_valid;
assign core_tx_gap_source_ready = tx_sink_ready;
assign tx_sink_first = core_tx_gap_source_first;
assign tx_sink_last = core_tx_gap_source_last;
assign tx_sink_payload_data = core_tx_gap_source_payload_data;
assign tx_sink_payload_last_be = core_tx_gap_source_payload_last_be;
assign tx_sink_payload_error = core_tx_gap_source_payload_error;
assign core_pulsesynchronizer0_i = core_rx_preamble_error;
assign core_pulsesynchronizer1_i = core_liteethmaccrc32checker_error;
assign core_rx_preamble_source_payload_data = core_rx_preamble_sink_payload_data;
assign core_rx_preamble_source_payload_last_be = core_rx_preamble_sink_payload_last_be;

// synthesis translate_off
reg dummy_d_11;
// synthesis translate_on
always @(*) begin
	core_rx_preamble_sink_ready <= 1'd0;
	core_rx_preamble_source_valid <= 1'd0;
	core_rx_preamble_source_first <= 1'd0;
	core_rx_preamble_source_last <= 1'd0;
	core_rx_preamble_source_payload_error <= 1'd0;
	core_rx_preamble_error <= 1'd0;
	rxdatapath_liteethmacpreamblechecker_next_state <= 1'd0;
	rxdatapath_liteethmacpreamblechecker_next_state <= rxdatapath_liteethmacpreamblechecker_state;
	case (rxdatapath_liteethmacpreamblechecker_state)
		1'd1: begin
			core_rx_preamble_source_valid <= core_rx_preamble_sink_valid;
			core_rx_preamble_sink_ready <= core_rx_preamble_source_ready;
			core_rx_preamble_source_first <= core_rx_preamble_sink_first;
			core_rx_preamble_source_last <= core_rx_preamble_sink_last;
			core_rx_preamble_source_payload_error <= core_rx_preamble_sink_payload_error;
			if (((core_rx_preamble_source_valid & core_rx_preamble_source_last) & core_rx_preamble_source_ready)) begin
				rxdatapath_liteethmacpreamblechecker_next_state <= 1'd0;
			end
		end
		default: begin
			core_rx_preamble_sink_ready <= 1'd1;
			if (((core_rx_preamble_sink_valid & (~core_rx_preamble_sink_last)) & (core_rx_preamble_sink_payload_data == core_rx_preamble_preamble[63:56]))) begin
				rxdatapath_liteethmacpreamblechecker_next_state <= 1'd1;
			end
			if ((core_rx_preamble_sink_valid & core_rx_preamble_sink_last)) begin
				core_rx_preamble_error <= 1'd1;
			end
		end
	endcase
// synthesis translate_off
	dummy_d_11 <= dummy_s;
// synthesis translate_on
end
assign core_pulsesynchronizer0_o = (core_pulsesynchronizer0_toggle_o ^ core_pulsesynchronizer0_toggle_o_r);
assign core_liteethmaccrc32checker_fifo_full = (core_liteethmaccrc32checker_fifo_level == 3'd4);
assign core_liteethmaccrc32checker_fifo_in = (core_liteethmaccrc32checker_sink_sink_valid & ((~core_liteethmaccrc32checker_fifo_full) | core_liteethmaccrc32checker_fifo_out));
assign core_liteethmaccrc32checker_fifo_out = (core_liteethmaccrc32checker_source_source_valid & core_liteethmaccrc32checker_source_source_ready);
assign core_liteethmaccrc32checker_fifo_sink_first = core_liteethmaccrc32checker_sink_sink_first;
assign core_liteethmaccrc32checker_fifo_sink_last = core_liteethmaccrc32checker_sink_sink_last;
assign core_liteethmaccrc32checker_fifo_sink_payload_data = core_liteethmaccrc32checker_sink_sink_payload_data;
assign core_liteethmaccrc32checker_fifo_sink_payload_last_be = core_liteethmaccrc32checker_sink_sink_payload_last_be;
assign core_liteethmaccrc32checker_fifo_sink_payload_error = core_liteethmaccrc32checker_sink_sink_payload_error;

// synthesis translate_off
reg dummy_d_12;
// synthesis translate_on
always @(*) begin
	core_liteethmaccrc32checker_fifo_sink_valid <= 1'd0;
	core_liteethmaccrc32checker_fifo_sink_valid <= core_liteethmaccrc32checker_sink_sink_valid;
	core_liteethmaccrc32checker_fifo_sink_valid <= core_liteethmaccrc32checker_fifo_in;
// synthesis translate_off
	dummy_d_12 <= dummy_s;
// synthesis translate_on
end

// synthesis translate_off
reg dummy_d_13;
// synthesis translate_on
always @(*) begin
	core_liteethmaccrc32checker_sink_sink_ready <= 1'd0;
	core_liteethmaccrc32checker_sink_sink_ready <= core_liteethmaccrc32checker_fifo_sink_ready;
	core_liteethmaccrc32checker_sink_sink_ready <= core_liteethmaccrc32checker_fifo_in;
// synthesis translate_off
	dummy_d_13 <= dummy_s;
// synthesis translate_on
end
assign core_liteethmaccrc32checker_crc_data0 = core_liteethmaccrc32checker_sink_sink_payload_data;
assign core_liteethmaccrc32checker_crc_be = core_liteethmaccrc32checker_sink_sink_payload_last_be;
assign core_liteethmaccrc32checker_source_source_first = core_liteethmaccrc32checker_fifo_source_first;
assign core_liteethmaccrc32checker_source_source_payload_data = core_liteethmaccrc32checker_fifo_source_payload_data;
assign core_liteethmaccrc32checker_sink_sink_valid = core_bufferizeendpoints_source_source_valid;
assign core_bufferizeendpoints_source_source_ready = core_liteethmaccrc32checker_sink_sink_ready;
assign core_liteethmaccrc32checker_sink_sink_first = core_bufferizeendpoints_source_source_first;
assign core_liteethmaccrc32checker_sink_sink_last = core_bufferizeendpoints_source_source_last;
assign core_liteethmaccrc32checker_sink_sink_payload_data = core_bufferizeendpoints_source_source_payload_data;
assign core_liteethmaccrc32checker_sink_sink_payload_last_be = core_bufferizeendpoints_source_source_payload_last_be;
assign core_liteethmaccrc32checker_sink_sink_payload_error = core_bufferizeendpoints_source_source_payload_error;
assign core_liteethmaccrc32checker_crc_data1 = core_liteethmaccrc32checker_crc_data0;
assign core_liteethmaccrc32checker_crc_crc_prev = core_liteethmaccrc32checker_crc_reg;

// synthesis translate_off
reg dummy_d_14;
// synthesis translate_on
always @(*) begin
	core_liteethmaccrc32checker_crc_value <= 32'd0;
	core_liteethmaccrc32checker_crc_error0 <= 1'd0;
	if (core_liteethmaccrc32checker_crc_be) begin
		core_liteethmaccrc32checker_crc_value <= ({core_liteethmaccrc32checker_crc_crc_next[0], core_liteethmaccrc32checker_crc_crc_next[1], core_liteethmaccrc32checker_crc_crc_next[2], core_liteethmaccrc32checker_crc_crc_next[3], core_liteethmaccrc32checker_crc_crc_next[4], core_liteethmaccrc32checker_crc_crc_next[5], core_liteethmaccrc32checker_crc_crc_next[6], core_liteethmaccrc32checker_crc_crc_next[7], core_liteethmaccrc32checker_crc_crc_next[8], core_liteethmaccrc32checker_crc_crc_next[9], core_liteethmaccrc32checker_crc_crc_next[10], core_liteethmaccrc32checker_crc_crc_next[11], core_liteethmaccrc32checker_crc_crc_next[12], core_liteethmaccrc32checker_crc_crc_next[13], core_liteethmaccrc32checker_crc_crc_next[14], core_liteethmaccrc32checker_crc_crc_next[15], core_liteethmaccrc32checker_crc_crc_next[16], core_liteethmaccrc32checker_crc_crc_next[17], core_liteethmaccrc32checker_crc_crc_next[18], core_liteethmaccrc32checker_crc_crc_next[19], core_liteethmaccrc32checker_crc_crc_next[20], core_liteethmaccrc32checker_crc_crc_next[21], core_liteethmaccrc32checker_crc_crc_next[22], core_liteethmaccrc32checker_crc_crc_next[23], core_liteethmaccrc32checker_crc_crc_next[24], core_liteethmaccrc32checker_crc_crc_next[25], core_liteethmaccrc32checker_crc_crc_next[26], core_liteethmaccrc32checker_crc_crc_next[27], core_liteethmaccrc32checker_crc_crc_next[28], core_liteethmaccrc32checker_crc_crc_next[29], core_liteethmaccrc32checker_crc_crc_next[30], core_liteethmaccrc32checker_crc_crc_next[31]} ^ 32'd4294967295);
		core_liteethmaccrc32checker_crc_error0 <= (core_liteethmaccrc32checker_crc_crc_next != 32'd3338984827);
	end
// synthesis translate_off
	dummy_d_14 <= dummy_s;
// synthesis translate_on
end

// synthesis translate_off
reg dummy_d_15;
// synthesis translate_on
always @(*) begin
	core_liteethmaccrc32checker_crc_crc_next <= 32'd0;
	core_liteethmaccrc32checker_crc_crc_next[0] <= (((core_liteethmaccrc32checker_crc_crc_prev[24] ^ core_liteethmaccrc32checker_crc_crc_prev[30]) ^ core_liteethmaccrc32checker_crc_data1[1]) ^ core_liteethmaccrc32checker_crc_data1[7]);
	core_liteethmaccrc32checker_crc_crc_next[1] <= (((((((core_liteethmaccrc32checker_crc_crc_prev[25] ^ core_liteethmaccrc32checker_crc_crc_prev[31]) ^ core_liteethmaccrc32checker_crc_data1[0]) ^ core_liteethmaccrc32checker_crc_data1[6]) ^ core_liteethmaccrc32checker_crc_crc_prev[24]) ^ core_liteethmaccrc32checker_crc_crc_prev[30]) ^ core_liteethmaccrc32checker_crc_data1[1]) ^ core_liteethmaccrc32checker_crc_data1[7]);
	core_liteethmaccrc32checker_crc_crc_next[2] <= (((((((((core_liteethmaccrc32checker_crc_crc_prev[26] ^ core_liteethmaccrc32checker_crc_data1[5]) ^ core_liteethmaccrc32checker_crc_crc_prev[25]) ^ core_liteethmaccrc32checker_crc_crc_prev[31]) ^ core_liteethmaccrc32checker_crc_data1[0]) ^ core_liteethmaccrc32checker_crc_data1[6]) ^ core_liteethmaccrc32checker_crc_crc_prev[24]) ^ core_liteethmaccrc32checker_crc_crc_prev[30]) ^ core_liteethmaccrc32checker_crc_data1[1]) ^ core_liteethmaccrc32checker_crc_data1[7]);
	core_liteethmaccrc32checker_crc_crc_next[3] <= (((((((core_liteethmaccrc32checker_crc_crc_prev[27] ^ core_liteethmaccrc32checker_crc_data1[4]) ^ core_liteethmaccrc32checker_crc_crc_prev[26]) ^ core_liteethmaccrc32checker_crc_data1[5]) ^ core_liteethmaccrc32checker_crc_crc_prev[25]) ^ core_liteethmaccrc32checker_crc_crc_prev[31]) ^ core_liteethmaccrc32checker_crc_data1[0]) ^ core_liteethmaccrc32checker_crc_data1[6]);
	core_liteethmaccrc32checker_crc_crc_next[4] <= (((((((((core_liteethmaccrc32checker_crc_crc_prev[28] ^ core_liteethmaccrc32checker_crc_data1[3]) ^ core_liteethmaccrc32checker_crc_crc_prev[27]) ^ core_liteethmaccrc32checker_crc_data1[4]) ^ core_liteethmaccrc32checker_crc_crc_prev[26]) ^ core_liteethmaccrc32checker_crc_data1[5]) ^ core_liteethmaccrc32checker_crc_crc_prev[24]) ^ core_liteethmaccrc32checker_crc_crc_prev[30]) ^ core_liteethmaccrc32checker_crc_data1[1]) ^ core_liteethmaccrc32checker_crc_data1[7]);
	core_liteethmaccrc32checker_crc_crc_next[5] <= (((((((((((((core_liteethmaccrc32checker_crc_crc_prev[29] ^ core_liteethmaccrc32checker_crc_data1[2]) ^ core_liteethmaccrc32checker_crc_crc_prev[28]) ^ core_liteethmaccrc32checker_crc_data1[3]) ^ core_liteethmaccrc32checker_crc_crc_prev[27]) ^ core_liteethmaccrc32checker_crc_data1[4]) ^ core_liteethmaccrc32checker_crc_crc_prev[25]) ^ core_liteethmaccrc32checker_crc_crc_prev[31]) ^ core_liteethmaccrc32checker_crc_data1[0]) ^ core_liteethmaccrc32checker_crc_data1[6]) ^ core_liteethmaccrc32checker_crc_crc_prev[24]) ^ core_liteethmaccrc32checker_crc_crc_prev[30]) ^ core_liteethmaccrc32checker_crc_data1[1]) ^ core_liteethmaccrc32checker_crc_data1[7]);
	core_liteethmaccrc32checker_crc_crc_next[6] <= (((((((((((core_liteethmaccrc32checker_crc_crc_prev[30] ^ core_liteethmaccrc32checker_crc_data1[1]) ^ core_liteethmaccrc32checker_crc_crc_prev[29]) ^ core_liteethmaccrc32checker_crc_data1[2]) ^ core_liteethmaccrc32checker_crc_crc_prev[28]) ^ core_liteethmaccrc32checker_crc_data1[3]) ^ core_liteethmaccrc32checker_crc_crc_prev[26]) ^ core_liteethmaccrc32checker_crc_data1[5]) ^ core_liteethmaccrc32checker_crc_crc_prev[25]) ^ core_liteethmaccrc32checker_crc_crc_prev[31]) ^ core_liteethmaccrc32checker_crc_data1[0]) ^ core_liteethmaccrc32checker_crc_data1[6]);
	core_liteethmaccrc32checker_crc_crc_next[7] <= (((((((((core_liteethmaccrc32checker_crc_crc_prev[31] ^ core_liteethmaccrc32checker_crc_data1[0]) ^ core_liteethmaccrc32checker_crc_crc_prev[29]) ^ core_liteethmaccrc32checker_crc_data1[2]) ^ core_liteethmaccrc32checker_crc_crc_prev[27]) ^ core_liteethmaccrc32checker_crc_data1[4]) ^ core_liteethmaccrc32checker_crc_crc_prev[26]) ^ core_liteethmaccrc32checker_crc_data1[5]) ^ core_liteethmaccrc32checker_crc_crc_prev[24]) ^ core_liteethmaccrc32checker_crc_data1[7]);
	core_liteethmaccrc32checker_crc_crc_next[8] <= ((((((((core_liteethmaccrc32checker_crc_crc_prev[0] ^ core_liteethmaccrc32checker_crc_crc_prev[28]) ^ core_liteethmaccrc32checker_crc_data1[3]) ^ core_liteethmaccrc32checker_crc_crc_prev[27]) ^ core_liteethmaccrc32checker_crc_data1[4]) ^ core_liteethmaccrc32checker_crc_crc_prev[25]) ^ core_liteethmaccrc32checker_crc_data1[6]) ^ core_liteethmaccrc32checker_crc_crc_prev[24]) ^ core_liteethmaccrc32checker_crc_data1[7]);
	core_liteethmaccrc32checker_crc_crc_next[9] <= ((((((((core_liteethmaccrc32checker_crc_crc_prev[1] ^ core_liteethmaccrc32checker_crc_crc_prev[29]) ^ core_liteethmaccrc32checker_crc_data1[2]) ^ core_liteethmaccrc32checker_crc_crc_prev[28]) ^ core_liteethmaccrc32checker_crc_data1[3]) ^ core_liteethmaccrc32checker_crc_crc_prev[26]) ^ core_liteethmaccrc32checker_crc_data1[5]) ^ core_liteethmaccrc32checker_crc_crc_prev[25]) ^ core_liteethmaccrc32checker_crc_data1[6]);
	core_liteethmaccrc32checker_crc_crc_next[10] <= ((((((((core_liteethmaccrc32checker_crc_crc_prev[2] ^ core_liteethmaccrc32checker_crc_crc_prev[29]) ^ core_liteethmaccrc32checker_crc_data1[2]) ^ core_liteethmaccrc32checker_crc_crc_prev[27]) ^ core_liteethmaccrc32checker_crc_data1[4]) ^ core_liteethmaccrc32checker_crc_crc_prev[26]) ^ core_liteethmaccrc32checker_crc_data1[5]) ^ core_liteethmaccrc32checker_crc_crc_prev[24]) ^ core_liteethmaccrc32checker_crc_data1[7]);
	core_liteethmaccrc32checker_crc_crc_next[11] <= ((((((((core_liteethmaccrc32checker_crc_crc_prev[3] ^ core_liteethmaccrc32checker_crc_crc_prev[28]) ^ core_liteethmaccrc32checker_crc_data1[3]) ^ core_liteethmaccrc32checker_crc_crc_prev[27]) ^ core_liteethmaccrc32checker_crc_data1[4]) ^ core_liteethmaccrc32checker_crc_crc_prev[25]) ^ core_liteethmaccrc32checker_crc_data1[6]) ^ core_liteethmaccrc32checker_crc_crc_prev[24]) ^ core_liteethmaccrc32checker_crc_data1[7]);
	core_liteethmaccrc32checker_crc_crc_next[12] <= ((((((((((((core_liteethmaccrc32checker_crc_crc_prev[4] ^ core_liteethmaccrc32checker_crc_crc_prev[29]) ^ core_liteethmaccrc32checker_crc_data1[2]) ^ core_liteethmaccrc32checker_crc_crc_prev[28]) ^ core_liteethmaccrc32checker_crc_data1[3]) ^ core_liteethmaccrc32checker_crc_crc_prev[26]) ^ core_liteethmaccrc32checker_crc_data1[5]) ^ core_liteethmaccrc32checker_crc_crc_prev[25]) ^ core_liteethmaccrc32checker_crc_data1[6]) ^ core_liteethmaccrc32checker_crc_crc_prev[24]) ^ core_liteethmaccrc32checker_crc_crc_prev[30]) ^ core_liteethmaccrc32checker_crc_data1[1]) ^ core_liteethmaccrc32checker_crc_data1[7]);
	core_liteethmaccrc32checker_crc_crc_next[13] <= ((((((((((((core_liteethmaccrc32checker_crc_crc_prev[5] ^ core_liteethmaccrc32checker_crc_crc_prev[30]) ^ core_liteethmaccrc32checker_crc_data1[1]) ^ core_liteethmaccrc32checker_crc_crc_prev[29]) ^ core_liteethmaccrc32checker_crc_data1[2]) ^ core_liteethmaccrc32checker_crc_crc_prev[27]) ^ core_liteethmaccrc32checker_crc_data1[4]) ^ core_liteethmaccrc32checker_crc_crc_prev[26]) ^ core_liteethmaccrc32checker_crc_data1[5]) ^ core_liteethmaccrc32checker_crc_crc_prev[25]) ^ core_liteethmaccrc32checker_crc_crc_prev[31]) ^ core_liteethmaccrc32checker_crc_data1[0]) ^ core_liteethmaccrc32checker_crc_data1[6]);
	core_liteethmaccrc32checker_crc_crc_next[14] <= ((((((((((core_liteethmaccrc32checker_crc_crc_prev[6] ^ core_liteethmaccrc32checker_crc_crc_prev[31]) ^ core_liteethmaccrc32checker_crc_data1[0]) ^ core_liteethmaccrc32checker_crc_crc_prev[30]) ^ core_liteethmaccrc32checker_crc_data1[1]) ^ core_liteethmaccrc32checker_crc_crc_prev[28]) ^ core_liteethmaccrc32checker_crc_data1[3]) ^ core_liteethmaccrc32checker_crc_crc_prev[27]) ^ core_liteethmaccrc32checker_crc_data1[4]) ^ core_liteethmaccrc32checker_crc_crc_prev[26]) ^ core_liteethmaccrc32checker_crc_data1[5]);
	core_liteethmaccrc32checker_crc_crc_next[15] <= ((((((((core_liteethmaccrc32checker_crc_crc_prev[7] ^ core_liteethmaccrc32checker_crc_crc_prev[31]) ^ core_liteethmaccrc32checker_crc_data1[0]) ^ core_liteethmaccrc32checker_crc_crc_prev[29]) ^ core_liteethmaccrc32checker_crc_data1[2]) ^ core_liteethmaccrc32checker_crc_crc_prev[28]) ^ core_liteethmaccrc32checker_crc_data1[3]) ^ core_liteethmaccrc32checker_crc_crc_prev[27]) ^ core_liteethmaccrc32checker_crc_data1[4]);
	core_liteethmaccrc32checker_crc_crc_next[16] <= ((((((core_liteethmaccrc32checker_crc_crc_prev[8] ^ core_liteethmaccrc32checker_crc_crc_prev[29]) ^ core_liteethmaccrc32checker_crc_data1[2]) ^ core_liteethmaccrc32checker_crc_crc_prev[28]) ^ core_liteethmaccrc32checker_crc_data1[3]) ^ core_liteethmaccrc32checker_crc_crc_prev[24]) ^ core_liteethmaccrc32checker_crc_data1[7]);
	core_liteethmaccrc32checker_crc_crc_next[17] <= ((((((core_liteethmaccrc32checker_crc_crc_prev[9] ^ core_liteethmaccrc32checker_crc_crc_prev[30]) ^ core_liteethmaccrc32checker_crc_data1[1]) ^ core_liteethmaccrc32checker_crc_crc_prev[29]) ^ core_liteethmaccrc32checker_crc_data1[2]) ^ core_liteethmaccrc32checker_crc_crc_prev[25]) ^ core_liteethmaccrc32checker_crc_data1[6]);
	core_liteethmaccrc32checker_crc_crc_next[18] <= ((((((core_liteethmaccrc32checker_crc_crc_prev[10] ^ core_liteethmaccrc32checker_crc_crc_prev[31]) ^ core_liteethmaccrc32checker_crc_data1[0]) ^ core_liteethmaccrc32checker_crc_crc_prev[30]) ^ core_liteethmaccrc32checker_crc_data1[1]) ^ core_liteethmaccrc32checker_crc_crc_prev[26]) ^ core_liteethmaccrc32checker_crc_data1[5]);
	core_liteethmaccrc32checker_crc_crc_next[19] <= ((((core_liteethmaccrc32checker_crc_crc_prev[11] ^ core_liteethmaccrc32checker_crc_crc_prev[31]) ^ core_liteethmaccrc32checker_crc_data1[0]) ^ core_liteethmaccrc32checker_crc_crc_prev[27]) ^ core_liteethmaccrc32checker_crc_data1[4]);
	core_liteethmaccrc32checker_crc_crc_next[20] <= ((core_liteethmaccrc32checker_crc_crc_prev[12] ^ core_liteethmaccrc32checker_crc_crc_prev[28]) ^ core_liteethmaccrc32checker_crc_data1[3]);
	core_liteethmaccrc32checker_crc_crc_next[21] <= ((core_liteethmaccrc32checker_crc_crc_prev[13] ^ core_liteethmaccrc32checker_crc_crc_prev[29]) ^ core_liteethmaccrc32checker_crc_data1[2]);
	core_liteethmaccrc32checker_crc_crc_next[22] <= ((core_liteethmaccrc32checker_crc_crc_prev[14] ^ core_liteethmaccrc32checker_crc_crc_prev[24]) ^ core_liteethmaccrc32checker_crc_data1[7]);
	core_liteethmaccrc32checker_crc_crc_next[23] <= ((((((core_liteethmaccrc32checker_crc_crc_prev[15] ^ core_liteethmaccrc32checker_crc_crc_prev[25]) ^ core_liteethmaccrc32checker_crc_data1[6]) ^ core_liteethmaccrc32checker_crc_crc_prev[24]) ^ core_liteethmaccrc32checker_crc_crc_prev[30]) ^ core_liteethmaccrc32checker_crc_data1[1]) ^ core_liteethmaccrc32checker_crc_data1[7]);
	core_liteethmaccrc32checker_crc_crc_next[24] <= ((((((core_liteethmaccrc32checker_crc_crc_prev[16] ^ core_liteethmaccrc32checker_crc_crc_prev[26]) ^ core_liteethmaccrc32checker_crc_data1[5]) ^ core_liteethmaccrc32checker_crc_crc_prev[25]) ^ core_liteethmaccrc32checker_crc_crc_prev[31]) ^ core_liteethmaccrc32checker_crc_data1[0]) ^ core_liteethmaccrc32checker_crc_data1[6]);
	core_liteethmaccrc32checker_crc_crc_next[25] <= ((((core_liteethmaccrc32checker_crc_crc_prev[17] ^ core_liteethmaccrc32checker_crc_crc_prev[27]) ^ core_liteethmaccrc32checker_crc_data1[4]) ^ core_liteethmaccrc32checker_crc_crc_prev[26]) ^ core_liteethmaccrc32checker_crc_data1[5]);
	core_liteethmaccrc32checker_crc_crc_next[26] <= ((((((((core_liteethmaccrc32checker_crc_crc_prev[18] ^ core_liteethmaccrc32checker_crc_crc_prev[28]) ^ core_liteethmaccrc32checker_crc_data1[3]) ^ core_liteethmaccrc32checker_crc_crc_prev[27]) ^ core_liteethmaccrc32checker_crc_data1[4]) ^ core_liteethmaccrc32checker_crc_crc_prev[24]) ^ core_liteethmaccrc32checker_crc_crc_prev[30]) ^ core_liteethmaccrc32checker_crc_data1[1]) ^ core_liteethmaccrc32checker_crc_data1[7]);
	core_liteethmaccrc32checker_crc_crc_next[27] <= ((((((((core_liteethmaccrc32checker_crc_crc_prev[19] ^ core_liteethmaccrc32checker_crc_crc_prev[29]) ^ core_liteethmaccrc32checker_crc_data1[2]) ^ core_liteethmaccrc32checker_crc_crc_prev[28]) ^ core_liteethmaccrc32checker_crc_data1[3]) ^ core_liteethmaccrc32checker_crc_crc_prev[25]) ^ core_liteethmaccrc32checker_crc_crc_prev[31]) ^ core_liteethmaccrc32checker_crc_data1[0]) ^ core_liteethmaccrc32checker_crc_data1[6]);
	core_liteethmaccrc32checker_crc_crc_next[28] <= ((((((core_liteethmaccrc32checker_crc_crc_prev[20] ^ core_liteethmaccrc32checker_crc_crc_prev[30]) ^ core_liteethmaccrc32checker_crc_data1[1]) ^ core_liteethmaccrc32checker_crc_crc_prev[29]) ^ core_liteethmaccrc32checker_crc_data1[2]) ^ core_liteethmaccrc32checker_crc_crc_prev[26]) ^ core_liteethmaccrc32checker_crc_data1[5]);
	core_liteethmaccrc32checker_crc_crc_next[29] <= ((((((core_liteethmaccrc32checker_crc_crc_prev[21] ^ core_liteethmaccrc32checker_crc_crc_prev[31]) ^ core_liteethmaccrc32checker_crc_data1[0]) ^ core_liteethmaccrc32checker_crc_crc_prev[30]) ^ core_liteethmaccrc32checker_crc_data1[1]) ^ core_liteethmaccrc32checker_crc_crc_prev[27]) ^ core_liteethmaccrc32checker_crc_data1[4]);
	core_liteethmaccrc32checker_crc_crc_next[30] <= ((((core_liteethmaccrc32checker_crc_crc_prev[22] ^ core_liteethmaccrc32checker_crc_crc_prev[31]) ^ core_liteethmaccrc32checker_crc_data1[0]) ^ core_liteethmaccrc32checker_crc_crc_prev[28]) ^ core_liteethmaccrc32checker_crc_data1[3]);
	core_liteethmaccrc32checker_crc_crc_next[31] <= ((core_liteethmaccrc32checker_crc_crc_prev[23] ^ core_liteethmaccrc32checker_crc_crc_prev[29]) ^ core_liteethmaccrc32checker_crc_data1[2]);
// synthesis translate_off
	dummy_d_15 <= dummy_s;
// synthesis translate_on
end
assign core_liteethmaccrc32checker_fifo_level_din = {core_liteethmaccrc32checker_fifo_fifo_in_last, core_liteethmaccrc32checker_fifo_fifo_in_first, core_liteethmaccrc32checker_fifo_fifo_in_payload_error, core_liteethmaccrc32checker_fifo_fifo_in_payload_last_be, core_liteethmaccrc32checker_fifo_fifo_in_payload_data};
assign {core_liteethmaccrc32checker_fifo_fifo_out_last, core_liteethmaccrc32checker_fifo_fifo_out_first, core_liteethmaccrc32checker_fifo_fifo_out_payload_error, core_liteethmaccrc32checker_fifo_fifo_out_payload_last_be, core_liteethmaccrc32checker_fifo_fifo_out_payload_data} = core_liteethmaccrc32checker_fifo_level_dout;
assign core_liteethmaccrc32checker_fifo_sink_ready = core_liteethmaccrc32checker_fifo_level_writable;
assign core_liteethmaccrc32checker_fifo_level_we = core_liteethmaccrc32checker_fifo_sink_valid;
assign core_liteethmaccrc32checker_fifo_fifo_in_first = core_liteethmaccrc32checker_fifo_sink_first;
assign core_liteethmaccrc32checker_fifo_fifo_in_last = core_liteethmaccrc32checker_fifo_sink_last;
assign core_liteethmaccrc32checker_fifo_fifo_in_payload_data = core_liteethmaccrc32checker_fifo_sink_payload_data;
assign core_liteethmaccrc32checker_fifo_fifo_in_payload_last_be = core_liteethmaccrc32checker_fifo_sink_payload_last_be;
assign core_liteethmaccrc32checker_fifo_fifo_in_payload_error = core_liteethmaccrc32checker_fifo_sink_payload_error;
assign core_liteethmaccrc32checker_fifo_source_valid = core_liteethmaccrc32checker_fifo_level_readable;
assign core_liteethmaccrc32checker_fifo_source_first = core_liteethmaccrc32checker_fifo_fifo_out_first;
assign core_liteethmaccrc32checker_fifo_source_last = core_liteethmaccrc32checker_fifo_fifo_out_last;
assign core_liteethmaccrc32checker_fifo_source_payload_data = core_liteethmaccrc32checker_fifo_fifo_out_payload_data;
assign core_liteethmaccrc32checker_fifo_source_payload_last_be = core_liteethmaccrc32checker_fifo_fifo_out_payload_last_be;
assign core_liteethmaccrc32checker_fifo_source_payload_error = core_liteethmaccrc32checker_fifo_fifo_out_payload_error;
assign core_liteethmaccrc32checker_fifo_level_re = core_liteethmaccrc32checker_fifo_source_ready;

// synthesis translate_off
reg dummy_d_16;
// synthesis translate_on
always @(*) begin
	core_liteethmaccrc32checker_fifo_wrport_adr <= 3'd0;
	if (core_liteethmaccrc32checker_fifo_replace) begin
		core_liteethmaccrc32checker_fifo_wrport_adr <= (core_liteethmaccrc32checker_fifo_produce - 1'd1);
	end else begin
		core_liteethmaccrc32checker_fifo_wrport_adr <= core_liteethmaccrc32checker_fifo_produce;
	end
// synthesis translate_off
	dummy_d_16 <= dummy_s;
// synthesis translate_on
end
assign core_liteethmaccrc32checker_fifo_wrport_dat_w = core_liteethmaccrc32checker_fifo_level_din;
assign core_liteethmaccrc32checker_fifo_wrport_we = (core_liteethmaccrc32checker_fifo_level_we & (core_liteethmaccrc32checker_fifo_level_writable | core_liteethmaccrc32checker_fifo_replace));
assign core_liteethmaccrc32checker_fifo_do_read = (core_liteethmaccrc32checker_fifo_level_readable & core_liteethmaccrc32checker_fifo_level_re);
assign core_liteethmaccrc32checker_fifo_rdport_adr = core_liteethmaccrc32checker_fifo_consume;
assign core_liteethmaccrc32checker_fifo_level_dout = core_liteethmaccrc32checker_fifo_rdport_dat_r;
assign core_liteethmaccrc32checker_fifo_level_writable = (core_liteethmaccrc32checker_fifo_level != 3'd5);
assign core_liteethmaccrc32checker_fifo_level_readable = (core_liteethmaccrc32checker_fifo_level != 1'd0);

// synthesis translate_off
reg dummy_d_17;
// synthesis translate_on
always @(*) begin
	core_liteethmaccrc32checker_source_source_valid <= 1'd0;
	core_liteethmaccrc32checker_source_source_last <= 1'd0;
	core_liteethmaccrc32checker_source_source_payload_last_be <= 1'd0;
	core_liteethmaccrc32checker_source_source_payload_error <= 1'd0;
	core_liteethmaccrc32checker_error <= 1'd0;
	core_liteethmaccrc32checker_crc_ce <= 1'd0;
	core_liteethmaccrc32checker_crc_reset <= 1'd0;
	core_liteethmaccrc32checker_fifo_source_ready <= 1'd0;
	core_liteethmaccrc32checker_fifo_reset <= 1'd0;
	rxdatapath_bufferizeendpoints_next_state <= 2'd0;
	core_liteethmaccrc32checker_last_be_liteethmac_next_value0 <= 1'd0;
	core_liteethmaccrc32checker_last_be_liteethmac_next_value_ce0 <= 1'd0;
	core_liteethmaccrc32checker_crc_error1_liteethmac_next_value1 <= 1'd0;
	core_liteethmaccrc32checker_crc_error1_liteethmac_next_value_ce1 <= 1'd0;
	core_liteethmaccrc32checker_source_source_payload_error <= core_liteethmaccrc32checker_fifo_source_payload_error;
	rxdatapath_bufferizeendpoints_next_state <= rxdatapath_bufferizeendpoints_state;
	case (rxdatapath_bufferizeendpoints_state)
		1'd1: begin
			if ((core_liteethmaccrc32checker_sink_sink_valid & core_liteethmaccrc32checker_sink_sink_ready)) begin
				core_liteethmaccrc32checker_crc_ce <= 1'd1;
				rxdatapath_bufferizeendpoints_next_state <= 2'd2;
			end
		end
		2'd2: begin
			core_liteethmaccrc32checker_fifo_source_ready <= core_liteethmaccrc32checker_fifo_out;
			core_liteethmaccrc32checker_source_source_valid <= (core_liteethmaccrc32checker_sink_sink_valid & core_liteethmaccrc32checker_fifo_full);
			if (1'd1) begin
				core_liteethmaccrc32checker_source_source_last <= core_liteethmaccrc32checker_sink_sink_last;
				core_liteethmaccrc32checker_source_source_payload_last_be <= core_liteethmaccrc32checker_sink_sink_payload_last_be;
			end else begin
				if ((core_liteethmaccrc32checker_sink_sink_payload_last_be & 4'd15)) begin
					core_liteethmaccrc32checker_source_source_last <= core_liteethmaccrc32checker_sink_sink_last;
					core_liteethmaccrc32checker_source_source_payload_last_be <= (core_liteethmaccrc32checker_sink_sink_payload_last_be <<< 3'sd5);
				end else begin
					core_liteethmaccrc32checker_last_be_liteethmac_next_value0 <= (core_liteethmaccrc32checker_sink_sink_payload_last_be >>> 3'd4);
					core_liteethmaccrc32checker_last_be_liteethmac_next_value_ce0 <= 1'd1;
					core_liteethmaccrc32checker_crc_error1_liteethmac_next_value1 <= core_liteethmaccrc32checker_crc_error0;
					core_liteethmaccrc32checker_crc_error1_liteethmac_next_value_ce1 <= 1'd1;
				end
			end
			core_liteethmaccrc32checker_source_source_payload_error <= (core_liteethmaccrc32checker_sink_sink_payload_error | {1{(core_liteethmaccrc32checker_crc_error0 & core_liteethmaccrc32checker_sink_sink_last)}});
			core_liteethmaccrc32checker_error <= ((core_liteethmaccrc32checker_sink_sink_valid & core_liteethmaccrc32checker_sink_sink_last) & core_liteethmaccrc32checker_crc_error0);
			if ((core_liteethmaccrc32checker_sink_sink_valid & core_liteethmaccrc32checker_sink_sink_ready)) begin
				core_liteethmaccrc32checker_crc_ce <= 1'd1;
				if ((core_liteethmaccrc32checker_sink_sink_last & (core_liteethmaccrc32checker_sink_sink_payload_last_be > 4'd15))) begin
					rxdatapath_bufferizeendpoints_next_state <= 2'd3;
				end else begin
					if (core_liteethmaccrc32checker_sink_sink_last) begin
						rxdatapath_bufferizeendpoints_next_state <= 1'd0;
					end
				end
			end
		end
		2'd3: begin
			core_liteethmaccrc32checker_source_source_valid <= core_liteethmaccrc32checker_fifo_source_valid;
			core_liteethmaccrc32checker_fifo_source_ready <= core_liteethmaccrc32checker_source_source_ready;
			core_liteethmaccrc32checker_source_source_last <= core_liteethmaccrc32checker_fifo_source_last;
			core_liteethmaccrc32checker_source_source_payload_error <= (core_liteethmaccrc32checker_fifo_source_payload_error | {1{core_liteethmaccrc32checker_crc_error1}});
			core_liteethmaccrc32checker_source_source_payload_last_be <= core_liteethmaccrc32checker_last_be;
			if ((core_liteethmaccrc32checker_source_source_valid & core_liteethmaccrc32checker_source_source_ready)) begin
				rxdatapath_bufferizeendpoints_next_state <= 1'd0;
			end
		end
		default: begin
			core_liteethmaccrc32checker_crc_reset <= 1'd1;
			core_liteethmaccrc32checker_fifo_reset <= 1'd1;
			rxdatapath_bufferizeendpoints_next_state <= 1'd1;
		end
	endcase
// synthesis translate_off
	dummy_d_17 <= dummy_s;
// synthesis translate_on
end
assign core_bufferizeendpoints_pipe_valid_sink_ready = ((~core_bufferizeendpoints_pipe_valid_source_valid) | core_bufferizeendpoints_pipe_valid_source_ready);
assign core_bufferizeendpoints_pipe_valid_sink_valid = core_bufferizeendpoints_sink_sink_valid;
assign core_bufferizeendpoints_sink_sink_ready = core_bufferizeendpoints_pipe_valid_sink_ready;
assign core_bufferizeendpoints_pipe_valid_sink_first = core_bufferizeendpoints_sink_sink_first;
assign core_bufferizeendpoints_pipe_valid_sink_last = core_bufferizeendpoints_sink_sink_last;
assign core_bufferizeendpoints_pipe_valid_sink_payload_data = core_bufferizeendpoints_sink_sink_payload_data;
assign core_bufferizeendpoints_pipe_valid_sink_payload_last_be = core_bufferizeendpoints_sink_sink_payload_last_be;
assign core_bufferizeendpoints_pipe_valid_sink_payload_error = core_bufferizeendpoints_sink_sink_payload_error;
assign core_bufferizeendpoints_source_source_valid = core_bufferizeendpoints_pipe_valid_source_valid;
assign core_bufferizeendpoints_pipe_valid_source_ready = core_bufferizeendpoints_source_source_ready;
assign core_bufferizeendpoints_source_source_first = core_bufferizeendpoints_pipe_valid_source_first;
assign core_bufferizeendpoints_source_source_last = core_bufferizeendpoints_pipe_valid_source_last;
assign core_bufferizeendpoints_source_source_payload_data = core_bufferizeendpoints_pipe_valid_source_payload_data;
assign core_bufferizeendpoints_source_source_payload_last_be = core_bufferizeendpoints_pipe_valid_source_payload_last_be;
assign core_bufferizeendpoints_source_source_payload_error = core_bufferizeendpoints_pipe_valid_source_payload_error;
assign core_pulsesynchronizer1_o = (core_pulsesynchronizer1_toggle_o ^ core_pulsesynchronizer1_toggle_o_r);
assign core_rx_padding_source_valid = core_rx_padding_sink_valid;
assign core_rx_padding_sink_ready = core_rx_padding_source_ready;
assign core_rx_padding_source_first = core_rx_padding_sink_first;
assign core_rx_padding_source_last = core_rx_padding_sink_last;
assign core_rx_padding_source_payload_data = core_rx_padding_sink_payload_data;
assign core_rx_padding_source_payload_last_be = core_rx_padding_sink_payload_last_be;
assign core_rx_padding_source_payload_error = core_rx_padding_sink_payload_error;
assign core_rx_last_be_source_valid = core_rx_last_be_sink_valid;
assign core_rx_last_be_sink_ready = core_rx_last_be_source_ready;
assign core_rx_last_be_source_first = core_rx_last_be_sink_first;
assign core_rx_last_be_source_last = core_rx_last_be_sink_last;
assign core_rx_last_be_source_payload_data = core_rx_last_be_sink_payload_data;
assign core_rx_last_be_source_payload_error = core_rx_last_be_sink_payload_error;

// synthesis translate_off
reg dummy_d_18;
// synthesis translate_on
always @(*) begin
	core_rx_last_be_source_payload_last_be <= 1'd0;
	core_rx_last_be_source_payload_last_be <= core_rx_last_be_sink_payload_last_be;
	if (1'd1) begin
		core_rx_last_be_source_payload_last_be <= core_rx_last_be_sink_last;
	end
// synthesis translate_off
	dummy_d_18 <= dummy_s;
// synthesis translate_on
end
assign core_rx_converter_converter_sink_valid = core_rx_converter_sink_valid;
assign core_rx_converter_converter_sink_first = core_rx_converter_sink_first;
assign core_rx_converter_converter_sink_last = core_rx_converter_sink_last;
assign core_rx_converter_sink_ready = core_rx_converter_converter_sink_ready;
assign core_rx_converter_converter_sink_payload_data = {core_rx_converter_sink_payload_error, core_rx_converter_sink_payload_last_be, core_rx_converter_sink_payload_data};
assign core_rx_converter_source_valid = core_rx_converter_source_source_valid;
assign core_rx_converter_source_first = core_rx_converter_source_source_first;
assign core_rx_converter_source_last = core_rx_converter_source_source_last;
assign core_rx_converter_source_source_ready = core_rx_converter_source_ready;

// synthesis translate_off
reg dummy_d_19;
// synthesis translate_on
always @(*) begin
	core_rx_converter_source_payload_data <= 32'd0;
	core_rx_converter_source_payload_data[7:0] <= core_rx_converter_source_source_payload_data[7:0];
	core_rx_converter_source_payload_data[15:8] <= core_rx_converter_source_source_payload_data[17:10];
	core_rx_converter_source_payload_data[23:16] <= core_rx_converter_source_source_payload_data[27:20];
	core_rx_converter_source_payload_data[31:24] <= core_rx_converter_source_source_payload_data[37:30];
// synthesis translate_off
	dummy_d_19 <= dummy_s;
// synthesis translate_on
end

// synthesis translate_off
reg dummy_d_20;
// synthesis translate_on
always @(*) begin
	core_rx_converter_source_payload_last_be <= 4'd0;
	core_rx_converter_source_payload_last_be[0] <= core_rx_converter_source_source_payload_data[8];
	core_rx_converter_source_payload_last_be[1] <= core_rx_converter_source_source_payload_data[18];
	core_rx_converter_source_payload_last_be[2] <= core_rx_converter_source_source_payload_data[28];
	core_rx_converter_source_payload_last_be[3] <= core_rx_converter_source_source_payload_data[38];
// synthesis translate_off
	dummy_d_20 <= dummy_s;
// synthesis translate_on
end

// synthesis translate_off
reg dummy_d_21;
// synthesis translate_on
always @(*) begin
	core_rx_converter_source_payload_error <= 4'd0;
	core_rx_converter_source_payload_error[0] <= core_rx_converter_source_source_payload_data[9];
	core_rx_converter_source_payload_error[1] <= core_rx_converter_source_source_payload_data[19];
	core_rx_converter_source_payload_error[2] <= core_rx_converter_source_source_payload_data[29];
	core_rx_converter_source_payload_error[3] <= core_rx_converter_source_source_payload_data[39];
// synthesis translate_off
	dummy_d_21 <= dummy_s;
// synthesis translate_on
end
assign core_rx_converter_source_source_valid = core_rx_converter_converter_source_valid;
assign core_rx_converter_converter_source_ready = core_rx_converter_source_source_ready;
assign core_rx_converter_source_source_first = core_rx_converter_converter_source_first;
assign core_rx_converter_source_source_last = core_rx_converter_converter_source_last;
assign core_rx_converter_source_source_payload_data = core_rx_converter_converter_source_payload_data;
assign core_rx_converter_converter_sink_ready = ((~core_rx_converter_converter_strobe_all) | core_rx_converter_converter_source_ready);
assign core_rx_converter_converter_source_valid = core_rx_converter_converter_strobe_all;
assign core_rx_converter_converter_load_part = (core_rx_converter_converter_sink_valid & core_rx_converter_converter_sink_ready);
assign core_rx_cdc_cdc_sink_valid = core_rx_cdc_sink_sink_valid;
assign core_rx_cdc_sink_sink_ready = core_rx_cdc_cdc_sink_ready;
assign core_rx_cdc_cdc_sink_first = core_rx_cdc_sink_sink_first;
assign core_rx_cdc_cdc_sink_last = core_rx_cdc_sink_sink_last;
assign core_rx_cdc_cdc_sink_payload_data = core_rx_cdc_sink_sink_payload_data;
assign core_rx_cdc_cdc_sink_payload_last_be = core_rx_cdc_sink_sink_payload_last_be;
assign core_rx_cdc_cdc_sink_payload_error = core_rx_cdc_sink_sink_payload_error;
assign core_rx_cdc_source_source_valid = core_rx_cdc_cdc_source_valid;
assign core_rx_cdc_cdc_source_ready = core_rx_cdc_source_source_ready;
assign core_rx_cdc_source_source_first = core_rx_cdc_cdc_source_first;
assign core_rx_cdc_source_source_last = core_rx_cdc_cdc_source_last;
assign core_rx_cdc_source_source_payload_data = core_rx_cdc_cdc_source_payload_data;
assign core_rx_cdc_source_source_payload_last_be = core_rx_cdc_cdc_source_payload_last_be;
assign core_rx_cdc_source_source_payload_error = core_rx_cdc_cdc_source_payload_error;
assign core_rx_cdc_cdc_depth_bits_din = {core_rx_cdc_cdc_fifo_in_last, core_rx_cdc_cdc_fifo_in_first, core_rx_cdc_cdc_fifo_in_payload_error, core_rx_cdc_cdc_fifo_in_payload_last_be, core_rx_cdc_cdc_fifo_in_payload_data};
assign {core_rx_cdc_cdc_fifo_out_last, core_rx_cdc_cdc_fifo_out_first, core_rx_cdc_cdc_fifo_out_payload_error, core_rx_cdc_cdc_fifo_out_payload_last_be, core_rx_cdc_cdc_fifo_out_payload_data} = core_rx_cdc_cdc_depth_bits_dout;
assign core_rx_cdc_cdc_sink_ready = core_rx_cdc_cdc_depth_bits_writable;
assign core_rx_cdc_cdc_depth_bits_we = core_rx_cdc_cdc_sink_valid;
assign core_rx_cdc_cdc_fifo_in_first = core_rx_cdc_cdc_sink_first;
assign core_rx_cdc_cdc_fifo_in_last = core_rx_cdc_cdc_sink_last;
assign core_rx_cdc_cdc_fifo_in_payload_data = core_rx_cdc_cdc_sink_payload_data;
assign core_rx_cdc_cdc_fifo_in_payload_last_be = core_rx_cdc_cdc_sink_payload_last_be;
assign core_rx_cdc_cdc_fifo_in_payload_error = core_rx_cdc_cdc_sink_payload_error;
assign core_rx_cdc_cdc_source_valid = core_rx_cdc_cdc_depth_bits_readable;
assign core_rx_cdc_cdc_source_first = core_rx_cdc_cdc_fifo_out_first;
assign core_rx_cdc_cdc_source_last = core_rx_cdc_cdc_fifo_out_last;
assign core_rx_cdc_cdc_source_payload_data = core_rx_cdc_cdc_fifo_out_payload_data;
assign core_rx_cdc_cdc_source_payload_last_be = core_rx_cdc_cdc_fifo_out_payload_last_be;
assign core_rx_cdc_cdc_source_payload_error = core_rx_cdc_cdc_fifo_out_payload_error;
assign core_rx_cdc_cdc_depth_bits_re = (core_rx_cdc_cdc_source_ready & (~rx_cdc_flush));
assign core_rx_cdc_cdc_produce_ce = (core_rx_cdc_cdc_depth_bits_writable & core_rx_cdc_cdc_depth_bits_we);
assign core_rx_cdc_cdc_consume_ce = (core_rx_cdc_cdc_depth_bits_readable & core_rx_cdc_cdc_depth_bits_re);
assign core_rx_cdc_cdc_depth_bits_writable = (((core_rx_cdc_cdc_produce_q[5] == core_rx_cdc_cdc_consume_wdomain[5]) | (core_rx_cdc_cdc_produce_q[4] == core_rx_cdc_cdc_consume_wdomain[4])) | (core_rx_cdc_cdc_produce_q[3:0] != core_rx_cdc_cdc_consume_wdomain[3:0]));
assign core_rx_cdc_cdc_depth_bits_readable = (core_rx_cdc_cdc_consume_q != core_rx_cdc_cdc_produce_rdomain);
assign core_rx_cdc_cdc_wrport_adr = core_rx_cdc_cdc_produce_q_binary[4:0];
assign core_rx_cdc_cdc_wrport_dat_w = core_rx_cdc_cdc_depth_bits_din;
assign core_rx_cdc_cdc_wrport_we = core_rx_cdc_cdc_produce_ce;
assign core_rx_cdc_cdc_rdport_adr = core_rx_cdc_cdc_consume_q_next_binary[4:0];
assign core_rx_cdc_cdc_depth_bits_dout = core_rx_cdc_cdc_rdport_dat_r;

// synthesis translate_off
reg dummy_d_22;
// synthesis translate_on
always @(*) begin
	core_rx_cdc_cdc_produce_q_next_binary <= 6'd0;
	if (core_rx_cdc_cdc_produce_ce) begin
		core_rx_cdc_cdc_produce_q_next_binary <= (core_rx_cdc_cdc_produce_q_binary + 1'd1);
	end else begin
		core_rx_cdc_cdc_produce_q_next_binary <= core_rx_cdc_cdc_produce_q_binary;
	end
// synthesis translate_off
	dummy_d_22 <= dummy_s;
// synthesis translate_on
end
assign core_rx_cdc_cdc_produce_q_next = (core_rx_cdc_cdc_produce_q_next_binary ^ core_rx_cdc_cdc_produce_q_next_binary[5:1]);

// synthesis translate_off
reg dummy_d_23;
// synthesis translate_on
always @(*) begin
	core_rx_cdc_cdc_consume_q_next_binary <= 6'd0;
	if (core_rx_cdc_cdc_consume_ce) begin
		core_rx_cdc_cdc_consume_q_next_binary <= (core_rx_cdc_cdc_consume_q_binary + 1'd1);
	end else begin
		core_rx_cdc_cdc_consume_q_next_binary <= core_rx_cdc_cdc_consume_q_binary;
	end
// synthesis translate_off
	dummy_d_23 <= dummy_s;
// synthesis translate_on
end
assign core_rx_cdc_cdc_consume_q_next = (core_rx_cdc_cdc_consume_q_next_binary ^ core_rx_cdc_cdc_consume_q_next_binary[5:1]);
assign core_rx_preamble_sink_valid = liteethphyrgmiirx_source_valid;
assign liteethphyrgmiirx_source_ready = core_rx_preamble_sink_ready;
assign core_rx_preamble_sink_first = liteethphyrgmiirx_source_first;
assign core_rx_preamble_sink_last = liteethphyrgmiirx_source_last;
assign core_rx_preamble_sink_payload_data = liteethphyrgmiirx_source_payload_data;
assign core_rx_preamble_sink_payload_last_be = liteethphyrgmiirx_source_payload_last_be;
assign core_rx_preamble_sink_payload_error = liteethphyrgmiirx_source_payload_error;
assign core_bufferizeendpoints_sink_sink_valid = core_rx_preamble_source_valid;
assign core_rx_preamble_source_ready = core_bufferizeendpoints_sink_sink_ready;
assign core_bufferizeendpoints_sink_sink_first = core_rx_preamble_source_first;
assign core_bufferizeendpoints_sink_sink_last = core_rx_preamble_source_last;
assign core_bufferizeendpoints_sink_sink_payload_data = core_rx_preamble_source_payload_data;
assign core_bufferizeendpoints_sink_sink_payload_last_be = core_rx_preamble_source_payload_last_be;
assign core_bufferizeendpoints_sink_sink_payload_error = core_rx_preamble_source_payload_error;
assign core_rx_padding_sink_valid = core_liteethmaccrc32checker_source_source_valid;
assign core_liteethmaccrc32checker_source_source_ready = core_rx_padding_sink_ready;
assign core_rx_padding_sink_first = core_liteethmaccrc32checker_source_source_first;
assign core_rx_padding_sink_last = core_liteethmaccrc32checker_source_source_last;
assign core_rx_padding_sink_payload_data = core_liteethmaccrc32checker_source_source_payload_data;
assign core_rx_padding_sink_payload_last_be = core_liteethmaccrc32checker_source_source_payload_last_be;
assign core_rx_padding_sink_payload_error = core_liteethmaccrc32checker_source_source_payload_error;
assign core_rx_last_be_sink_valid = core_rx_padding_source_valid;
assign core_rx_padding_source_ready = core_rx_last_be_sink_ready;
assign core_rx_last_be_sink_first = core_rx_padding_source_first;
assign core_rx_last_be_sink_last = core_rx_padding_source_last;
assign core_rx_last_be_sink_payload_data = core_rx_padding_source_payload_data;
assign core_rx_last_be_sink_payload_last_be = core_rx_padding_source_payload_last_be;
assign core_rx_last_be_sink_payload_error = core_rx_padding_source_payload_error;
assign core_rx_converter_sink_valid = core_rx_last_be_source_valid;
assign core_rx_last_be_source_ready = core_rx_converter_sink_ready;
assign core_rx_converter_sink_first = core_rx_last_be_source_first;
assign core_rx_converter_sink_last = core_rx_last_be_source_last;
assign core_rx_converter_sink_payload_data = core_rx_last_be_source_payload_data;
assign core_rx_converter_sink_payload_last_be = core_rx_last_be_source_payload_last_be;
assign core_rx_converter_sink_payload_error = core_rx_last_be_source_payload_error;
assign core_rx_cdc_sink_sink_valid = core_rx_converter_source_valid;
assign core_rx_converter_source_ready = core_rx_cdc_sink_sink_ready;
assign core_rx_cdc_sink_sink_first = core_rx_converter_source_first;
assign core_rx_cdc_sink_sink_last = core_rx_converter_source_last;
assign core_rx_cdc_sink_sink_payload_data = core_rx_converter_source_payload_data;
assign core_rx_cdc_sink_sink_payload_last_be = core_rx_converter_source_payload_last_be;
assign core_rx_cdc_sink_sink_payload_error = core_rx_converter_source_payload_error;
assign core_source_valid = core_rx_cdc_source_source_valid;
assign core_rx_cdc_source_source_ready = core_source_ready;
assign core_source_first = core_rx_cdc_source_source_first;
assign core_source_last = core_rx_cdc_source_source_last;
assign core_source_payload_data = core_rx_cdc_source_source_payload_data;
assign core_source_payload_last_be = core_rx_cdc_source_source_payload_last_be;
assign core_source_payload_error = core_rx_cdc_source_source_payload_error;
assign wishbone_interface_writer_sink_sink_valid = wishbone_interface_sink_valid;
assign wishbone_interface_sink_ready = wishbone_interface_writer_sink_sink_ready;
reg [7:0] src_busy = 8'd0;
wire [7:0] src_busy_push;
wire [7:0] src_release_now;
wire [7:0] src_release_eff;
reg [7:0] src_pending = 8'd0;
wire [7:0] src_status_pop;
wire src_ctrl_now;
wire src_slot_busy;
assign src_busy_push = (wishbone_interface_writer_stat_fifo_sink_valid & wishbone_interface_writer_stat_fifo_sink_ready) ? (8'd1 << wishbone_interface_writer_slot) : 8'd0;
assign src_release_now = csr_bank_mac_sel_src_release0_re ? csr_bank_mac_sel_src_release0_r : 8'd0;
assign src_status_pop = (wishbone_interface_writer_stat_fifo_source_valid & wishbone_interface_writer_stat_fifo_source_ready) ? (8'd1 << wishbone_interface_writer_stat_fifo_source_payload_slot) : 8'd0;
assign src_release_eff = src_release_now & ~src_pending;
assign src_ctrl_now = csr_bank_mac_sel_src_ctrl0_re ? csr_bank_mac_sel_src_ctrl0_r : src_ctrl_storage;
assign wishbone_interface_writer_sink_sink_first = wishbone_interface_sink_first;
assign wishbone_interface_writer_sink_sink_last = wishbone_interface_sink_last;
assign wishbone_interface_writer_sink_sink_payload_data = wishbone_interface_sink_payload_data;
assign wishbone_interface_writer_sink_sink_payload_last_be = wishbone_interface_sink_payload_last_be;
assign wishbone_interface_writer_sink_sink_payload_error = wishbone_interface_sink_payload_error;
assign wishbone_interface_source_valid = wishbone_interface_reader_source_source_valid;
assign wishbone_interface_reader_source_source_ready = wishbone_interface_source_ready;
assign wishbone_interface_source_first = wishbone_interface_reader_source_source_first;
assign wishbone_interface_source_last = wishbone_interface_reader_source_source_last;
assign wishbone_interface_source_payload_data = wishbone_interface_reader_source_source_payload_data;
assign wishbone_interface_source_payload_last_be = wishbone_interface_reader_source_source_payload_last_be;
assign wishbone_interface_source_payload_error = wishbone_interface_reader_source_source_payload_error;

// synthesis translate_off
reg dummy_d_24;
// synthesis translate_on
always @(*) begin
	wishbone_interface_writer_length_inc <= 4'd0;
	case (wishbone_interface_writer_sink_sink_payload_last_be)
		1'd1: begin
			wishbone_interface_writer_length_inc <= 1'd1;
		end
		2'd2: begin
			wishbone_interface_writer_length_inc <= 2'd2;
		end
		3'd4: begin
			wishbone_interface_writer_length_inc <= 2'd3;
		end
		4'd8: begin
			wishbone_interface_writer_length_inc <= 3'd4;
		end
		5'd16: begin
			wishbone_interface_writer_length_inc <= 3'd5;
		end
		6'd32: begin
			wishbone_interface_writer_length_inc <= 3'd6;
		end
		7'd64: begin
			wishbone_interface_writer_length_inc <= 3'd7;
		end
		default: begin
			wishbone_interface_writer_length_inc <= 3'd4;
		end
	endcase
// synthesis translate_off
	dummy_d_24 <= dummy_s;
// synthesis translate_on
end
assign wishbone_interface_writer_stat_fifo_source_ready = wishbone_interface_writer_available_clear;
assign wishbone_interface_writer_available_trigger = wishbone_interface_writer_stat_fifo_source_valid;
assign wishbone_interface_writer_slot_status = wishbone_interface_writer_stat_fifo_source_payload_slot;
assign wishbone_interface_writer_length_status = wishbone_interface_writer_stat_fifo_source_payload_length;
assign wishbone_interface_writer_wr_data = wishbone_interface_writer_sink_sink_payload_data;

// synthesis translate_off
reg dummy_d_25;
// synthesis translate_on
always @(*) begin
	wishbone_interface_writer_memory0_adr <= 9'd0;
	wishbone_interface_writer_memory0_we <= 1'd0;
	wishbone_interface_writer_memory0_dat_w <= 32'd0;
	wishbone_interface_writer_memory1_adr <= 9'd0;
	wishbone_interface_writer_memory1_we <= 1'd0;
	wishbone_interface_writer_memory1_dat_w <= 32'd0;
	wishbone_interface_writer_memory2_adr <= 9'd0;
	wishbone_interface_writer_memory2_we <= 1'd0;
	wishbone_interface_writer_memory2_dat_w <= 32'd0;
	wishbone_interface_writer_memory3_adr <= 9'd0;
	wishbone_interface_writer_memory3_we <= 1'd0;
	wishbone_interface_writer_memory3_dat_w <= 32'd0;
	wishbone_interface_writer_memory4_adr <= 9'd0;
	wishbone_interface_writer_memory4_we <= 1'd0;
	wishbone_interface_writer_memory4_dat_w <= 32'd0;
	wishbone_interface_writer_memory5_adr <= 9'd0;
	wishbone_interface_writer_memory5_we <= 1'd0;
	wishbone_interface_writer_memory5_dat_w <= 32'd0;
	wishbone_interface_writer_memory6_adr <= 9'd0;
	wishbone_interface_writer_memory6_we <= 1'd0;
	wishbone_interface_writer_memory6_dat_w <= 32'd0;
	wishbone_interface_writer_memory7_adr <= 9'd0;
	wishbone_interface_writer_memory7_we <= 1'd0;
	wishbone_interface_writer_memory7_dat_w <= 32'd0;
	case (wishbone_interface_writer_slot)
		1'd0: begin
			wishbone_interface_writer_memory0_adr <= wishbone_interface_writer_length[10:2];
			wishbone_interface_writer_memory0_dat_w <= wishbone_interface_writer_wr_data;
			if ((wishbone_interface_writer_sink_sink_valid & wishbone_interface_writer_write)) begin
				wishbone_interface_writer_memory0_we <= 1'd1;
			end
		end
		1'd1: begin
			wishbone_interface_writer_memory1_adr <= wishbone_interface_writer_length[10:2];
			wishbone_interface_writer_memory1_dat_w <= wishbone_interface_writer_wr_data;
			if ((wishbone_interface_writer_sink_sink_valid & wishbone_interface_writer_write)) begin
				wishbone_interface_writer_memory1_we <= 1'd1;
			end
		end
		2'd2: begin
			wishbone_interface_writer_memory2_adr <= wishbone_interface_writer_length[10:2];
			wishbone_interface_writer_memory2_dat_w <= wishbone_interface_writer_wr_data;
			if ((wishbone_interface_writer_sink_sink_valid & wishbone_interface_writer_write)) begin
				wishbone_interface_writer_memory2_we <= 1'd1;
			end
		end
		2'd3: begin
			wishbone_interface_writer_memory3_adr <= wishbone_interface_writer_length[10:2];
			wishbone_interface_writer_memory3_dat_w <= wishbone_interface_writer_wr_data;
			if ((wishbone_interface_writer_sink_sink_valid & wishbone_interface_writer_write)) begin
				wishbone_interface_writer_memory3_we <= 1'd1;
			end
		end
		3'd4: begin
			wishbone_interface_writer_memory4_adr <= wishbone_interface_writer_length[10:2];
			wishbone_interface_writer_memory4_dat_w <= wishbone_interface_writer_wr_data;
			if ((wishbone_interface_writer_sink_sink_valid & wishbone_interface_writer_write)) begin
				wishbone_interface_writer_memory4_we <= 1'd1;
			end
		end
		3'd5: begin
			wishbone_interface_writer_memory5_adr <= wishbone_interface_writer_length[10:2];
			wishbone_interface_writer_memory5_dat_w <= wishbone_interface_writer_wr_data;
			if ((wishbone_interface_writer_sink_sink_valid & wishbone_interface_writer_write)) begin
				wishbone_interface_writer_memory5_we <= 1'd1;
			end
		end
		3'd6: begin
			wishbone_interface_writer_memory6_adr <= wishbone_interface_writer_length[10:2];
			wishbone_interface_writer_memory6_dat_w <= wishbone_interface_writer_wr_data;
			if ((wishbone_interface_writer_sink_sink_valid & wishbone_interface_writer_write)) begin
				wishbone_interface_writer_memory6_we <= 1'd1;
			end
		end
		3'd7: begin
			wishbone_interface_writer_memory7_adr <= wishbone_interface_writer_length[10:2];
			wishbone_interface_writer_memory7_dat_w <= wishbone_interface_writer_wr_data;
			if ((wishbone_interface_writer_sink_sink_valid & wishbone_interface_writer_write)) begin
				wishbone_interface_writer_memory7_we <= 1'd1;
			end
		end
	endcase
// synthesis translate_off
	dummy_d_25 <= dummy_s;
// synthesis translate_on
end
assign wishbone_interface_writer_write_status_available = wishbone_interface_writer_available_status;
assign wishbone_interface_writer_write_pending_available = wishbone_interface_writer_available_pending;

// synthesis translate_off
reg dummy_d_26;
// synthesis translate_on
always @(*) begin
	wishbone_interface_writer_available_clear <= 1'd0;
	if ((wishbone_interface_writer_write_pending_re & wishbone_interface_writer_write_pending_r)) begin
		wishbone_interface_writer_available_clear <= 1'd1;
	end
// synthesis translate_off
	dummy_d_26 <= dummy_s;
// synthesis translate_on
end
assign wishbone_interface_writer_irq = (wishbone_interface_writer_write_pending_status & wishbone_interface_writer_write_enable_storage);
assign wishbone_interface_writer_available_status = wishbone_interface_writer_available_trigger;
assign wishbone_interface_writer_available_pending = wishbone_interface_writer_available_trigger;
assign wishbone_interface_writer_stat_fifo_level_din = {wishbone_interface_writer_stat_fifo_fifo_in_last, wishbone_interface_writer_stat_fifo_fifo_in_first, wishbone_interface_writer_stat_fifo_fifo_in_payload_length, wishbone_interface_writer_stat_fifo_fifo_in_payload_slot};
assign {wishbone_interface_writer_stat_fifo_fifo_out_last, wishbone_interface_writer_stat_fifo_fifo_out_first, wishbone_interface_writer_stat_fifo_fifo_out_payload_length, wishbone_interface_writer_stat_fifo_fifo_out_payload_slot} = wishbone_interface_writer_stat_fifo_level_dout;
assign src_slot_busy = src_ctrl_now & (src_busy[wishbone_interface_writer_slot] & ~src_release_eff[wishbone_interface_writer_slot]);
assign wishbone_interface_writer_stat_fifo_sink_ready = wishbone_interface_writer_stat_fifo_level_writable & ~src_slot_busy;
assign wishbone_interface_writer_stat_fifo_level_we = wishbone_interface_writer_stat_fifo_sink_valid;
assign wishbone_interface_writer_stat_fifo_fifo_in_first = wishbone_interface_writer_stat_fifo_sink_first;
assign wishbone_interface_writer_stat_fifo_fifo_in_last = wishbone_interface_writer_stat_fifo_sink_last;
assign wishbone_interface_writer_stat_fifo_fifo_in_payload_slot = wishbone_interface_writer_stat_fifo_sink_payload_slot;
assign wishbone_interface_writer_stat_fifo_fifo_in_payload_length = wishbone_interface_writer_stat_fifo_sink_payload_length;
assign wishbone_interface_writer_stat_fifo_source_valid = wishbone_interface_writer_stat_fifo_level_readable;
assign wishbone_interface_writer_stat_fifo_source_first = wishbone_interface_writer_stat_fifo_fifo_out_first;
assign wishbone_interface_writer_stat_fifo_source_last = wishbone_interface_writer_stat_fifo_fifo_out_last;
assign wishbone_interface_writer_stat_fifo_source_payload_slot = wishbone_interface_writer_stat_fifo_fifo_out_payload_slot;
assign wishbone_interface_writer_stat_fifo_source_payload_length = wishbone_interface_writer_stat_fifo_fifo_out_payload_length;
assign wishbone_interface_writer_stat_fifo_level_re = wishbone_interface_writer_stat_fifo_source_ready;

// synthesis translate_off
reg dummy_d_27;
// synthesis translate_on
always @(*) begin
	wishbone_interface_writer_stat_fifo_wrport_adr <= 3'd0;
	if (wishbone_interface_writer_stat_fifo_replace) begin
		wishbone_interface_writer_stat_fifo_wrport_adr <= (wishbone_interface_writer_stat_fifo_produce - 1'd1);
	end else begin
		wishbone_interface_writer_stat_fifo_wrport_adr <= wishbone_interface_writer_stat_fifo_produce;
	end
// synthesis translate_off
	dummy_d_27 <= dummy_s;
// synthesis translate_on
end
assign wishbone_interface_writer_stat_fifo_wrport_dat_w = wishbone_interface_writer_stat_fifo_level_din;
assign wishbone_interface_writer_stat_fifo_wrport_we = (wishbone_interface_writer_stat_fifo_level_we & (wishbone_interface_writer_stat_fifo_level_writable | wishbone_interface_writer_stat_fifo_replace));
assign wishbone_interface_writer_stat_fifo_do_read = (wishbone_interface_writer_stat_fifo_level_readable & wishbone_interface_writer_stat_fifo_level_re);
assign wishbone_interface_writer_stat_fifo_rdport_adr = wishbone_interface_writer_stat_fifo_consume;
assign wishbone_interface_writer_stat_fifo_level_dout = wishbone_interface_writer_stat_fifo_rdport_dat_r;
assign wishbone_interface_writer_stat_fifo_level_writable = (wishbone_interface_writer_stat_fifo_level != 4'd8);
assign wishbone_interface_writer_stat_fifo_level_readable = (wishbone_interface_writer_stat_fifo_level != 1'd0);

// synthesis translate_off
reg dummy_d_28;
// synthesis translate_on
always @(*) begin
	wishbone_interface_writer_write <= 1'd0;
	wishbone_interface_writer_stat_fifo_sink_valid <= 1'd0;
	wishbone_interface_writer_stat_fifo_sink_payload_slot <= 3'd0;
	wishbone_interface_writer_stat_fifo_sink_payload_length <= 11'd0;
	liteethmacsramwriter_next_state <= 3'd0;
	wishbone_interface_writer_length_liteethmac_liteethmacsramwriter_t_next_value <= 11'd0;
	wishbone_interface_writer_length_liteethmac_liteethmacsramwriter_t_next_value_ce <= 1'd0;
	wishbone_interface_writer_errors_status_liteethmac_liteethmacsramwriter_f_next_value <= 32'd0;
	wishbone_interface_writer_errors_status_liteethmac_liteethmacsramwriter_f_next_value_ce <= 1'd0;
	wishbone_interface_writer_slot_liteethmac_liteethmacsramwriter_next_value <= 3'd0;
	wishbone_interface_writer_slot_liteethmac_liteethmacsramwriter_next_value_ce <= 1'd0;
	liteethmacsramwriter_next_state <= liteethmacsramwriter_state;
	case (liteethmacsramwriter_state)
		1'd1: begin
			if ((wishbone_interface_writer_sink_sink_valid & wishbone_interface_writer_sink_sink_last)) begin
				if (((wishbone_interface_writer_sink_sink_payload_error & wishbone_interface_writer_sink_sink_payload_last_be) != 1'd0)) begin
					liteethmacsramwriter_next_state <= 2'd3;
				end else begin
					liteethmacsramwriter_next_state <= 3'd4;
				end
			end
		end
		2'd2: begin
			if ((wishbone_interface_writer_sink_sink_valid & wishbone_interface_writer_sink_sink_last)) begin
				if ((wishbone_interface_writer_sink_sink_payload_last_be != 1'd0)) begin
					liteethmacsramwriter_next_state <= 2'd3;
				end else begin
					wishbone_interface_writer_length_liteethmac_liteethmacsramwriter_t_next_value <= 1'd0;
					wishbone_interface_writer_length_liteethmac_liteethmacsramwriter_t_next_value_ce <= 1'd1;
					liteethmacsramwriter_next_state <= 1'd0;
				end
			end
		end
		2'd3: begin
			wishbone_interface_writer_length_liteethmac_liteethmacsramwriter_t_next_value <= 1'd0;
			wishbone_interface_writer_length_liteethmac_liteethmacsramwriter_t_next_value_ce <= 1'd1;
			liteethmacsramwriter_next_state <= 1'd0;
		end
		3'd4: begin
			wishbone_interface_writer_stat_fifo_sink_valid <= 1'd1;
			wishbone_interface_writer_stat_fifo_sink_payload_slot <= wishbone_interface_writer_slot;
			wishbone_interface_writer_stat_fifo_sink_payload_length <= wishbone_interface_writer_length;
			wishbone_interface_writer_length_liteethmac_liteethmacsramwriter_t_next_value <= 1'd0;
			wishbone_interface_writer_length_liteethmac_liteethmacsramwriter_t_next_value_ce <= 1'd1;
			wishbone_interface_writer_slot_liteethmac_liteethmacsramwriter_next_value <= (wishbone_interface_writer_slot + 1'd1);
			wishbone_interface_writer_slot_liteethmac_liteethmacsramwriter_next_value_ce <= 1'd1;
			liteethmacsramwriter_next_state <= 1'd0;
		end
		default: begin
			if (wishbone_interface_writer_sink_sink_valid) begin
				if (wishbone_interface_writer_stat_fifo_sink_ready) begin
					wishbone_interface_writer_write <= 1'd1;
					wishbone_interface_writer_length_liteethmac_liteethmacsramwriter_t_next_value <= (wishbone_interface_writer_length + wishbone_interface_writer_length_inc);
					wishbone_interface_writer_length_liteethmac_liteethmacsramwriter_t_next_value_ce <= 1'd1;
					if ((wishbone_interface_writer_length >= 11'd1530)) begin
						liteethmacsramwriter_next_state <= 1'd1;
					end
					if (wishbone_interface_writer_sink_sink_last) begin
						if (((wishbone_interface_writer_sink_sink_payload_error & wishbone_interface_writer_sink_sink_payload_last_be) != 1'd0)) begin
							liteethmacsramwriter_next_state <= 2'd3;
						end else begin
							liteethmacsramwriter_next_state <= 3'd4;
						end
					end
				end else begin
					wishbone_interface_writer_errors_status_liteethmac_liteethmacsramwriter_f_next_value <= (wishbone_interface_writer_errors_status + 1'd1);
					wishbone_interface_writer_errors_status_liteethmac_liteethmacsramwriter_f_next_value_ce <= 1'd1;
					liteethmacsramwriter_next_state <= 2'd2;
				end
			end
		end
	endcase
// synthesis translate_off
	dummy_d_28 <= dummy_s;
// synthesis translate_on
end
assign wishbone_interface_reader_cmd_fifo_sink_valid = wishbone_interface_reader_start_re;
assign wishbone_interface_reader_cmd_fifo_sink_payload_slot = wishbone_interface_reader_slot_storage;
assign wishbone_interface_reader_cmd_fifo_sink_payload_length = wishbone_interface_reader_length_storage;
assign wishbone_interface_reader_ready_status = wishbone_interface_reader_cmd_fifo_sink_ready;
assign wishbone_interface_reader_level_status = wishbone_interface_reader_cmd_fifo_level;

// synthesis translate_off
reg dummy_d_29;
// synthesis translate_on
always @(*) begin
	wishbone_interface_reader_source_source_payload_last_be <= 4'd0;
	if (wishbone_interface_reader_source_source_last) begin
		case (wishbone_interface_reader_cmd_fifo_source_payload_length[1:0])
			1'd1: begin
				wishbone_interface_reader_source_source_payload_last_be <= 1'd1;
			end
			2'd2: begin
				wishbone_interface_reader_source_source_payload_last_be <= 2'd2;
			end
			2'd3: begin
				wishbone_interface_reader_source_source_payload_last_be <= 3'd4;
			end
			3'd4: begin
				wishbone_interface_reader_source_source_payload_last_be <= 4'd8;
			end
			3'd5: begin
				wishbone_interface_reader_source_source_payload_last_be <= 5'd16;
			end
			3'd6: begin
				wishbone_interface_reader_source_source_payload_last_be <= 6'd32;
			end
			3'd7: begin
				wishbone_interface_reader_source_source_payload_last_be <= 7'd64;
			end
			default: begin
				wishbone_interface_reader_source_source_payload_last_be <= 4'd8;
			end
		endcase
	end
// synthesis translate_off
	dummy_d_29 <= dummy_s;
// synthesis translate_on
end
assign wishbone_interface_reader_memory0_re = wishbone_interface_reader_read;
assign wishbone_interface_reader_memory0_adr = wishbone_interface_reader_length[10:2];
assign wishbone_interface_reader_memory1_re = wishbone_interface_reader_read;
assign wishbone_interface_reader_memory1_adr = wishbone_interface_reader_length[10:2];

// synthesis translate_off
reg dummy_d_30;
// synthesis translate_on
always @(*) begin
	wishbone_interface_reader_rd_data <= 32'd0;
	case (wishbone_interface_reader_cmd_fifo_source_payload_slot)
		1'd0: begin
			wishbone_interface_reader_rd_data <= wishbone_interface_reader_memory0_dat_r;
		end
		1'd1: begin
			wishbone_interface_reader_rd_data <= wishbone_interface_reader_memory1_dat_r;
		end
	endcase
// synthesis translate_off
	dummy_d_30 <= dummy_s;
// synthesis translate_on
end
assign wishbone_interface_reader_source_source_payload_data = wishbone_interface_reader_rd_data;
assign wishbone_interface_reader_read_status_done = wishbone_interface_reader_done_status;
assign wishbone_interface_reader_read_pending_done = wishbone_interface_reader_done_pending;

// synthesis translate_off
reg dummy_d_31;
// synthesis translate_on
always @(*) begin
	wishbone_interface_reader_done_clear <= 1'd0;
	if ((wishbone_interface_reader_read_pending_re & wishbone_interface_reader_read_pending_r)) begin
		wishbone_interface_reader_done_clear <= 1'd1;
	end
// synthesis translate_off
	dummy_d_31 <= dummy_s;
// synthesis translate_on
end
assign wishbone_interface_reader_irq = (wishbone_interface_reader_read_pending_status & wishbone_interface_reader_read_enable_storage);
assign wishbone_interface_reader_done_status = 1'd0;
assign wishbone_interface_reader_cmd_fifo_level_din = {wishbone_interface_reader_cmd_fifo_fifo_in_last, wishbone_interface_reader_cmd_fifo_fifo_in_first, wishbone_interface_reader_cmd_fifo_fifo_in_payload_length, wishbone_interface_reader_cmd_fifo_fifo_in_payload_slot};
assign {wishbone_interface_reader_cmd_fifo_fifo_out_last, wishbone_interface_reader_cmd_fifo_fifo_out_first, wishbone_interface_reader_cmd_fifo_fifo_out_payload_length, wishbone_interface_reader_cmd_fifo_fifo_out_payload_slot} = wishbone_interface_reader_cmd_fifo_level_dout;
assign wishbone_interface_reader_cmd_fifo_sink_ready = wishbone_interface_reader_cmd_fifo_level_writable;
assign wishbone_interface_reader_cmd_fifo_level_we = wishbone_interface_reader_cmd_fifo_sink_valid;
assign wishbone_interface_reader_cmd_fifo_fifo_in_first = wishbone_interface_reader_cmd_fifo_sink_first;
assign wishbone_interface_reader_cmd_fifo_fifo_in_last = wishbone_interface_reader_cmd_fifo_sink_last;
assign wishbone_interface_reader_cmd_fifo_fifo_in_payload_slot = wishbone_interface_reader_cmd_fifo_sink_payload_slot;
assign wishbone_interface_reader_cmd_fifo_fifo_in_payload_length = wishbone_interface_reader_cmd_fifo_sink_payload_length;
assign wishbone_interface_reader_cmd_fifo_source_valid = wishbone_interface_reader_cmd_fifo_level_readable;
assign wishbone_interface_reader_cmd_fifo_source_first = wishbone_interface_reader_cmd_fifo_fifo_out_first;
assign wishbone_interface_reader_cmd_fifo_source_last = wishbone_interface_reader_cmd_fifo_fifo_out_last;
assign wishbone_interface_reader_cmd_fifo_source_payload_slot = wishbone_interface_reader_cmd_fifo_fifo_out_payload_slot;
assign wishbone_interface_reader_cmd_fifo_source_payload_length = wishbone_interface_reader_cmd_fifo_fifo_out_payload_length;
assign wishbone_interface_reader_cmd_fifo_level_re = wishbone_interface_reader_cmd_fifo_source_ready;

// synthesis translate_off
reg dummy_d_32;
// synthesis translate_on
always @(*) begin
	wishbone_interface_reader_cmd_fifo_wrport_adr <= 1'd0;
	if (wishbone_interface_reader_cmd_fifo_replace) begin
		wishbone_interface_reader_cmd_fifo_wrport_adr <= (wishbone_interface_reader_cmd_fifo_produce - 1'd1);
	end else begin
		wishbone_interface_reader_cmd_fifo_wrport_adr <= wishbone_interface_reader_cmd_fifo_produce;
	end
// synthesis translate_off
	dummy_d_32 <= dummy_s;
// synthesis translate_on
end
assign wishbone_interface_reader_cmd_fifo_wrport_dat_w = wishbone_interface_reader_cmd_fifo_level_din;
assign wishbone_interface_reader_cmd_fifo_wrport_we = (wishbone_interface_reader_cmd_fifo_level_we & (wishbone_interface_reader_cmd_fifo_level_writable | wishbone_interface_reader_cmd_fifo_replace));
assign wishbone_interface_reader_cmd_fifo_do_read = (wishbone_interface_reader_cmd_fifo_level_readable & wishbone_interface_reader_cmd_fifo_level_re);
assign wishbone_interface_reader_cmd_fifo_rdport_adr = wishbone_interface_reader_cmd_fifo_consume;
assign wishbone_interface_reader_cmd_fifo_level_dout = wishbone_interface_reader_cmd_fifo_rdport_dat_r;
assign wishbone_interface_reader_cmd_fifo_level_writable = (wishbone_interface_reader_cmd_fifo_level != 2'd2);
assign wishbone_interface_reader_cmd_fifo_level_readable = (wishbone_interface_reader_cmd_fifo_level != 1'd0);

// synthesis translate_off
reg dummy_d_33;
// synthesis translate_on
always @(*) begin
	wishbone_interface_reader_source_source_valid <= 1'd0;
	wishbone_interface_reader_source_source_last <= 1'd0;
	wishbone_interface_reader_done_trigger <= 1'd0;
	wishbone_interface_reader_read <= 1'd0;
	wishbone_interface_reader_cmd_fifo_source_ready <= 1'd0;
	liteethmacsramreader_next_state <= 2'd0;
	wishbone_interface_reader_length_liteethmac_liteethmacsramreader_next_value <= 11'd0;
	wishbone_interface_reader_length_liteethmac_liteethmacsramreader_next_value_ce <= 1'd0;
	liteethmacsramreader_next_state <= liteethmacsramreader_state;
	case (liteethmacsramreader_state)
		1'd1: begin
			wishbone_interface_reader_source_source_valid <= 1'd1;
			wishbone_interface_reader_source_source_last <= (wishbone_interface_reader_length >= wishbone_interface_reader_cmd_fifo_source_payload_length);
			if (wishbone_interface_reader_source_source_ready) begin
				wishbone_interface_reader_read <= 1'd1;
				wishbone_interface_reader_length_liteethmac_liteethmacsramreader_next_value <= (wishbone_interface_reader_length + 3'd4);
				wishbone_interface_reader_length_liteethmac_liteethmacsramreader_next_value_ce <= 1'd1;
				if (wishbone_interface_reader_source_source_last) begin
					liteethmacsramreader_next_state <= 2'd2;
				end
			end
		end
		2'd2: begin
			wishbone_interface_reader_length_liteethmac_liteethmacsramreader_next_value <= 1'd0;
			wishbone_interface_reader_length_liteethmac_liteethmacsramreader_next_value_ce <= 1'd1;
			wishbone_interface_reader_done_trigger <= 1'd1;
			wishbone_interface_reader_cmd_fifo_source_ready <= 1'd1;
			liteethmacsramreader_next_state <= 1'd0;
		end
		default: begin
			if (wishbone_interface_reader_cmd_fifo_source_valid) begin
				wishbone_interface_reader_read <= 1'd1;
				wishbone_interface_reader_length_liteethmac_liteethmacsramreader_next_value <= 3'd4;
				wishbone_interface_reader_length_liteethmac_liteethmacsramreader_next_value_ce <= 1'd1;
				liteethmacsramreader_next_state <= 1'd1;
			end
		end
	endcase
// synthesis translate_off
	dummy_d_33 <= dummy_s;
// synthesis translate_on
end
assign wishbone_interface_ev_irq = (wishbone_interface_writer_irq | wishbone_interface_reader_irq);
assign wishbone_interface_sram0_adr = wishbone_interface_interface0_wb_slaves_adr[8:0];
assign wishbone_interface_interface0_wb_slaves_dat_r = wishbone_interface_sram0_dat_r;
assign wishbone_interface_sram1_adr = wishbone_interface_interface1_wb_slaves_adr[8:0];
assign wishbone_interface_interface1_wb_slaves_dat_r = wishbone_interface_sram1_dat_r;
assign wishbone_interface_sram2_adr = wishbone_interface_interface2_wb_slaves_adr[8:0];
assign wishbone_interface_interface2_wb_slaves_dat_r = wishbone_interface_sram2_dat_r;
assign wishbone_interface_sram3_adr = wishbone_interface_interface3_wb_slaves_adr[8:0];
assign wishbone_interface_interface3_wb_slaves_dat_r = wishbone_interface_sram3_dat_r;
assign wishbone_interface_sram4_adr = wishbone_interface_interface4_wb_slaves_adr[8:0];
assign wishbone_interface_interface4_wb_slaves_dat_r = wishbone_interface_sram4_dat_r;
assign wishbone_interface_sram5_adr = wishbone_interface_interface5_wb_slaves_adr[8:0];
assign wishbone_interface_interface5_wb_slaves_dat_r = wishbone_interface_sram5_dat_r;
assign wishbone_interface_sram6_adr = wishbone_interface_interface6_wb_slaves_adr[8:0];
assign wishbone_interface_interface6_wb_slaves_dat_r = wishbone_interface_sram6_dat_r;
assign wishbone_interface_sram7_adr = wishbone_interface_interface7_wb_slaves_adr[8:0];
assign wishbone_interface_interface7_wb_slaves_dat_r = wishbone_interface_sram7_dat_r;

// synthesis translate_off
reg dummy_d_34;
// synthesis translate_on
always @(*) begin
	wishbone_interface_decoder0_slave_sel <= 8'd0;
	wishbone_interface_decoder0_slave_sel[0] <= (wishbone_interface_bus_rx_adr[11:9] == 1'd0);
	wishbone_interface_decoder0_slave_sel[1] <= (wishbone_interface_bus_rx_adr[11:9] == 1'd1);
	wishbone_interface_decoder0_slave_sel[2] <= (wishbone_interface_bus_rx_adr[11:9] == 2'd2);
	wishbone_interface_decoder0_slave_sel[3] <= (wishbone_interface_bus_rx_adr[11:9] == 2'd3);
	wishbone_interface_decoder0_slave_sel[4] <= (wishbone_interface_bus_rx_adr[11:9] == 3'd4);
	wishbone_interface_decoder0_slave_sel[5] <= (wishbone_interface_bus_rx_adr[11:9] == 3'd5);
	wishbone_interface_decoder0_slave_sel[6] <= (wishbone_interface_bus_rx_adr[11:9] == 3'd6);
	wishbone_interface_decoder0_slave_sel[7] <= (wishbone_interface_bus_rx_adr[11:9] == 3'd7);
// synthesis translate_off
	dummy_d_34 <= dummy_s;
// synthesis translate_on
end
assign wishbone_interface_interface0_wb_slaves_adr = wishbone_interface_bus_rx_adr;
assign wishbone_interface_interface0_wb_slaves_dat_w = wishbone_interface_bus_rx_dat_w;
assign wishbone_interface_interface0_wb_slaves_sel = wishbone_interface_bus_rx_sel;
assign wishbone_interface_interface0_wb_slaves_stb = wishbone_interface_bus_rx_stb;
assign wishbone_interface_interface0_wb_slaves_we = wishbone_interface_bus_rx_we;
assign wishbone_interface_interface0_wb_slaves_cti = wishbone_interface_bus_rx_cti;
assign wishbone_interface_interface0_wb_slaves_bte = wishbone_interface_bus_rx_bte;
assign wishbone_interface_interface1_wb_slaves_adr = wishbone_interface_bus_rx_adr;
assign wishbone_interface_interface1_wb_slaves_dat_w = wishbone_interface_bus_rx_dat_w;
assign wishbone_interface_interface1_wb_slaves_sel = wishbone_interface_bus_rx_sel;
assign wishbone_interface_interface1_wb_slaves_stb = wishbone_interface_bus_rx_stb;
assign wishbone_interface_interface1_wb_slaves_we = wishbone_interface_bus_rx_we;
assign wishbone_interface_interface1_wb_slaves_cti = wishbone_interface_bus_rx_cti;
assign wishbone_interface_interface1_wb_slaves_bte = wishbone_interface_bus_rx_bte;
assign wishbone_interface_interface2_wb_slaves_adr = wishbone_interface_bus_rx_adr;
assign wishbone_interface_interface2_wb_slaves_dat_w = wishbone_interface_bus_rx_dat_w;
assign wishbone_interface_interface2_wb_slaves_sel = wishbone_interface_bus_rx_sel;
assign wishbone_interface_interface2_wb_slaves_stb = wishbone_interface_bus_rx_stb;
assign wishbone_interface_interface2_wb_slaves_we = wishbone_interface_bus_rx_we;
assign wishbone_interface_interface2_wb_slaves_cti = wishbone_interface_bus_rx_cti;
assign wishbone_interface_interface2_wb_slaves_bte = wishbone_interface_bus_rx_bte;
assign wishbone_interface_interface3_wb_slaves_adr = wishbone_interface_bus_rx_adr;
assign wishbone_interface_interface3_wb_slaves_dat_w = wishbone_interface_bus_rx_dat_w;
assign wishbone_interface_interface3_wb_slaves_sel = wishbone_interface_bus_rx_sel;
assign wishbone_interface_interface3_wb_slaves_stb = wishbone_interface_bus_rx_stb;
assign wishbone_interface_interface3_wb_slaves_we = wishbone_interface_bus_rx_we;
assign wishbone_interface_interface3_wb_slaves_cti = wishbone_interface_bus_rx_cti;
assign wishbone_interface_interface3_wb_slaves_bte = wishbone_interface_bus_rx_bte;
assign wishbone_interface_interface4_wb_slaves_adr = wishbone_interface_bus_rx_adr;
assign wishbone_interface_interface4_wb_slaves_dat_w = wishbone_interface_bus_rx_dat_w;
assign wishbone_interface_interface4_wb_slaves_sel = wishbone_interface_bus_rx_sel;
assign wishbone_interface_interface4_wb_slaves_stb = wishbone_interface_bus_rx_stb;
assign wishbone_interface_interface4_wb_slaves_we = wishbone_interface_bus_rx_we;
assign wishbone_interface_interface4_wb_slaves_cti = wishbone_interface_bus_rx_cti;
assign wishbone_interface_interface4_wb_slaves_bte = wishbone_interface_bus_rx_bte;
assign wishbone_interface_interface5_wb_slaves_adr = wishbone_interface_bus_rx_adr;
assign wishbone_interface_interface5_wb_slaves_dat_w = wishbone_interface_bus_rx_dat_w;
assign wishbone_interface_interface5_wb_slaves_sel = wishbone_interface_bus_rx_sel;
assign wishbone_interface_interface5_wb_slaves_stb = wishbone_interface_bus_rx_stb;
assign wishbone_interface_interface5_wb_slaves_we = wishbone_interface_bus_rx_we;
assign wishbone_interface_interface5_wb_slaves_cti = wishbone_interface_bus_rx_cti;
assign wishbone_interface_interface5_wb_slaves_bte = wishbone_interface_bus_rx_bte;
assign wishbone_interface_interface6_wb_slaves_adr = wishbone_interface_bus_rx_adr;
assign wishbone_interface_interface6_wb_slaves_dat_w = wishbone_interface_bus_rx_dat_w;
assign wishbone_interface_interface6_wb_slaves_sel = wishbone_interface_bus_rx_sel;
assign wishbone_interface_interface6_wb_slaves_stb = wishbone_interface_bus_rx_stb;
assign wishbone_interface_interface6_wb_slaves_we = wishbone_interface_bus_rx_we;
assign wishbone_interface_interface6_wb_slaves_cti = wishbone_interface_bus_rx_cti;
assign wishbone_interface_interface6_wb_slaves_bte = wishbone_interface_bus_rx_bte;
assign wishbone_interface_interface7_wb_slaves_adr = wishbone_interface_bus_rx_adr;
assign wishbone_interface_interface7_wb_slaves_dat_w = wishbone_interface_bus_rx_dat_w;
assign wishbone_interface_interface7_wb_slaves_sel = wishbone_interface_bus_rx_sel;
assign wishbone_interface_interface7_wb_slaves_stb = wishbone_interface_bus_rx_stb;
assign wishbone_interface_interface7_wb_slaves_we = wishbone_interface_bus_rx_we;
assign wishbone_interface_interface7_wb_slaves_cti = wishbone_interface_bus_rx_cti;
assign wishbone_interface_interface7_wb_slaves_bte = wishbone_interface_bus_rx_bte;
assign wishbone_interface_interface0_wb_slaves_cyc = (wishbone_interface_bus_rx_cyc & wishbone_interface_decoder0_slave_sel[0]);
assign wishbone_interface_interface1_wb_slaves_cyc = (wishbone_interface_bus_rx_cyc & wishbone_interface_decoder0_slave_sel[1]);
assign wishbone_interface_interface2_wb_slaves_cyc = (wishbone_interface_bus_rx_cyc & wishbone_interface_decoder0_slave_sel[2]);
assign wishbone_interface_interface3_wb_slaves_cyc = (wishbone_interface_bus_rx_cyc & wishbone_interface_decoder0_slave_sel[3]);
assign wishbone_interface_interface4_wb_slaves_cyc = (wishbone_interface_bus_rx_cyc & wishbone_interface_decoder0_slave_sel[4]);
assign wishbone_interface_interface5_wb_slaves_cyc = (wishbone_interface_bus_rx_cyc & wishbone_interface_decoder0_slave_sel[5]);
assign wishbone_interface_interface6_wb_slaves_cyc = (wishbone_interface_bus_rx_cyc & wishbone_interface_decoder0_slave_sel[6]);
assign wishbone_interface_interface7_wb_slaves_cyc = (wishbone_interface_bus_rx_cyc & wishbone_interface_decoder0_slave_sel[7]);
assign wishbone_interface_bus_rx_ack = (((((((wishbone_interface_interface0_wb_slaves_ack | wishbone_interface_interface1_wb_slaves_ack) | wishbone_interface_interface2_wb_slaves_ack) | wishbone_interface_interface3_wb_slaves_ack) | wishbone_interface_interface4_wb_slaves_ack) | wishbone_interface_interface5_wb_slaves_ack) | wishbone_interface_interface6_wb_slaves_ack) | wishbone_interface_interface7_wb_slaves_ack);
assign wishbone_interface_bus_rx_err = (((((((wishbone_interface_interface0_wb_slaves_err | wishbone_interface_interface1_wb_slaves_err) | wishbone_interface_interface2_wb_slaves_err) | wishbone_interface_interface3_wb_slaves_err) | wishbone_interface_interface4_wb_slaves_err) | wishbone_interface_interface5_wb_slaves_err) | wishbone_interface_interface6_wb_slaves_err) | wishbone_interface_interface7_wb_slaves_err);
assign wishbone_interface_bus_rx_dat_r = (((((((({32{wishbone_interface_decoder0_slave_sel_r[0]}} & wishbone_interface_interface0_wb_slaves_dat_r) | ({32{wishbone_interface_decoder0_slave_sel_r[1]}} & wishbone_interface_interface1_wb_slaves_dat_r)) | ({32{wishbone_interface_decoder0_slave_sel_r[2]}} & wishbone_interface_interface2_wb_slaves_dat_r)) | ({32{wishbone_interface_decoder0_slave_sel_r[3]}} & wishbone_interface_interface3_wb_slaves_dat_r)) | ({32{wishbone_interface_decoder0_slave_sel_r[4]}} & wishbone_interface_interface4_wb_slaves_dat_r)) | ({32{wishbone_interface_decoder0_slave_sel_r[5]}} & wishbone_interface_interface5_wb_slaves_dat_r)) | ({32{wishbone_interface_decoder0_slave_sel_r[6]}} & wishbone_interface_interface6_wb_slaves_dat_r)) | ({32{wishbone_interface_decoder0_slave_sel_r[7]}} & wishbone_interface_interface7_wb_slaves_dat_r));

// synthesis translate_off
reg dummy_d_35;
// synthesis translate_on
always @(*) begin
	wishbone_interface_sram8_we <= 4'd0;
	wishbone_interface_sram8_we[0] <= (((wishbone_interface_interface8_wb_slaves_cyc & wishbone_interface_interface8_wb_slaves_stb) & wishbone_interface_interface8_wb_slaves_we) & wishbone_interface_interface8_wb_slaves_sel[0]);
	wishbone_interface_sram8_we[1] <= (((wishbone_interface_interface8_wb_slaves_cyc & wishbone_interface_interface8_wb_slaves_stb) & wishbone_interface_interface8_wb_slaves_we) & wishbone_interface_interface8_wb_slaves_sel[1]);
	wishbone_interface_sram8_we[2] <= (((wishbone_interface_interface8_wb_slaves_cyc & wishbone_interface_interface8_wb_slaves_stb) & wishbone_interface_interface8_wb_slaves_we) & wishbone_interface_interface8_wb_slaves_sel[2]);
	wishbone_interface_sram8_we[3] <= (((wishbone_interface_interface8_wb_slaves_cyc & wishbone_interface_interface8_wb_slaves_stb) & wishbone_interface_interface8_wb_slaves_we) & wishbone_interface_interface8_wb_slaves_sel[3]);
// synthesis translate_off
	dummy_d_35 <= dummy_s;
// synthesis translate_on
end
assign wishbone_interface_sram8_adr = wishbone_interface_interface8_wb_slaves_adr[8:0];
assign wishbone_interface_interface8_wb_slaves_dat_r = wishbone_interface_sram8_dat_r;
assign wishbone_interface_sram8_dat_w = wishbone_interface_interface8_wb_slaves_dat_w;

// synthesis translate_off
reg dummy_d_36;
// synthesis translate_on
always @(*) begin
	wishbone_interface_sram9_we <= 4'd0;
	wishbone_interface_sram9_we[0] <= (((wishbone_interface_interface9_wb_slaves_cyc & wishbone_interface_interface9_wb_slaves_stb) & wishbone_interface_interface9_wb_slaves_we) & wishbone_interface_interface9_wb_slaves_sel[0]);
	wishbone_interface_sram9_we[1] <= (((wishbone_interface_interface9_wb_slaves_cyc & wishbone_interface_interface9_wb_slaves_stb) & wishbone_interface_interface9_wb_slaves_we) & wishbone_interface_interface9_wb_slaves_sel[1]);
	wishbone_interface_sram9_we[2] <= (((wishbone_interface_interface9_wb_slaves_cyc & wishbone_interface_interface9_wb_slaves_stb) & wishbone_interface_interface9_wb_slaves_we) & wishbone_interface_interface9_wb_slaves_sel[2]);
	wishbone_interface_sram9_we[3] <= (((wishbone_interface_interface9_wb_slaves_cyc & wishbone_interface_interface9_wb_slaves_stb) & wishbone_interface_interface9_wb_slaves_we) & wishbone_interface_interface9_wb_slaves_sel[3]);
// synthesis translate_off
	dummy_d_36 <= dummy_s;
// synthesis translate_on
end
assign wishbone_interface_sram9_adr = wishbone_interface_interface9_wb_slaves_adr[8:0];
assign wishbone_interface_interface9_wb_slaves_dat_r = wishbone_interface_sram9_dat_r;
assign wishbone_interface_sram9_dat_w = wishbone_interface_interface9_wb_slaves_dat_w;

// synthesis translate_off
reg dummy_d_37;
// synthesis translate_on
always @(*) begin
	wishbone_interface_decoder1_slave_sel <= 2'd0;
	wishbone_interface_decoder1_slave_sel[0] <= (wishbone_interface_bus_tx_adr[9] == 1'd0);
	wishbone_interface_decoder1_slave_sel[1] <= (wishbone_interface_bus_tx_adr[9] == 1'd1);
// synthesis translate_off
	dummy_d_37 <= dummy_s;
// synthesis translate_on
end
assign wishbone_interface_interface8_wb_slaves_adr = wishbone_interface_bus_tx_adr;
assign wishbone_interface_interface8_wb_slaves_dat_w = wishbone_interface_bus_tx_dat_w;
assign wishbone_interface_interface8_wb_slaves_sel = wishbone_interface_bus_tx_sel;
assign wishbone_interface_interface8_wb_slaves_stb = wishbone_interface_bus_tx_stb;
assign wishbone_interface_interface8_wb_slaves_we = wishbone_interface_bus_tx_we;
assign wishbone_interface_interface8_wb_slaves_cti = wishbone_interface_bus_tx_cti;
assign wishbone_interface_interface8_wb_slaves_bte = wishbone_interface_bus_tx_bte;
assign wishbone_interface_interface9_wb_slaves_adr = wishbone_interface_bus_tx_adr;
assign wishbone_interface_interface9_wb_slaves_dat_w = wishbone_interface_bus_tx_dat_w;
assign wishbone_interface_interface9_wb_slaves_sel = wishbone_interface_bus_tx_sel;
assign wishbone_interface_interface9_wb_slaves_stb = wishbone_interface_bus_tx_stb;
assign wishbone_interface_interface9_wb_slaves_we = wishbone_interface_bus_tx_we;
assign wishbone_interface_interface9_wb_slaves_cti = wishbone_interface_bus_tx_cti;
assign wishbone_interface_interface9_wb_slaves_bte = wishbone_interface_bus_tx_bte;
assign wishbone_interface_interface8_wb_slaves_cyc = (wishbone_interface_bus_tx_cyc & wishbone_interface_decoder1_slave_sel[0]);
assign wishbone_interface_interface9_wb_slaves_cyc = (wishbone_interface_bus_tx_cyc & wishbone_interface_decoder1_slave_sel[1]);
assign wishbone_interface_bus_tx_ack = (wishbone_interface_interface8_wb_slaves_ack | wishbone_interface_interface9_wb_slaves_ack);
assign wishbone_interface_bus_tx_err = (wishbone_interface_interface8_wb_slaves_err | wishbone_interface_interface9_wb_slaves_err);
assign wishbone_interface_bus_tx_dat_r = (({32{wishbone_interface_decoder1_slave_sel_r[0]}} & wishbone_interface_interface8_wb_slaves_dat_r) | ({32{wishbone_interface_decoder1_slave_sel_r[1]}} & wishbone_interface_interface9_wb_slaves_dat_r));
assign csr_bank_mac_sel = (csr_mac_adr[13:9] == 1'd0);
assign csr_bank_mac_sel_sram_writer_slot_r = csr_mac_dat_w[2:0];

// synthesis translate_off
reg dummy_d_38;
// synthesis translate_on
always @(*) begin
	csr_bank_mac_sel_sram_writer_slot_re <= 1'd0;
	csr_bank_mac_sel_sram_writer_slot_we <= 1'd0;
	if ((csr_bank_mac_sel & (csr_mac_adr[8:0] == 1'd0))) begin
		csr_bank_mac_sel_sram_writer_slot_re <= csr_mac_we;
		csr_bank_mac_sel_sram_writer_slot_we <= csr_mac_re;
	end
// synthesis translate_off
	dummy_d_38 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mac_sel_sram_writer_length_r = csr_mac_dat_w[10:0];

// synthesis translate_off
reg dummy_d_39;
// synthesis translate_on
always @(*) begin
	csr_bank_mac_sel_sram_writer_length_re <= 1'd0;
	csr_bank_mac_sel_sram_writer_length_we <= 1'd0;
	if ((csr_bank_mac_sel & (csr_mac_adr[8:0] == 1'd1))) begin
		csr_bank_mac_sel_sram_writer_length_re <= csr_mac_we;
		csr_bank_mac_sel_sram_writer_length_we <= csr_mac_re;
	end
// synthesis translate_off
	dummy_d_39 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mac_sel_sram_writer_errors_r = csr_mac_dat_w[31:0];

// synthesis translate_off
reg dummy_d_40;
// synthesis translate_on
always @(*) begin
	csr_bank_mac_sel_sram_writer_errors_re <= 1'd0;
	csr_bank_mac_sel_sram_writer_errors_we <= 1'd0;
	if ((csr_bank_mac_sel & (csr_mac_adr[8:0] == 2'd2))) begin
		csr_bank_mac_sel_sram_writer_errors_re <= csr_mac_we;
		csr_bank_mac_sel_sram_writer_errors_we <= csr_mac_re;
	end
// synthesis translate_off
	dummy_d_40 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mac_sel_sram_writer_ev_status_r = csr_mac_dat_w[0];

// synthesis translate_off
reg dummy_d_41;
// synthesis translate_on
always @(*) begin
	csr_bank_mac_sel_sram_writer_ev_status_re <= 1'd0;
	csr_bank_mac_sel_sram_writer_ev_status_we <= 1'd0;
	if ((csr_bank_mac_sel & (csr_mac_adr[8:0] == 2'd3))) begin
		csr_bank_mac_sel_sram_writer_ev_status_re <= csr_mac_we;
		csr_bank_mac_sel_sram_writer_ev_status_we <= csr_mac_re;
	end
// synthesis translate_off
	dummy_d_41 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mac_sel_sram_writer_ev_pending_r = csr_mac_dat_w[0];

// synthesis translate_off
reg dummy_d_42;
// synthesis translate_on
always @(*) begin
	csr_bank_mac_sel_sram_writer_ev_pending_re <= 1'd0;
	csr_bank_mac_sel_sram_writer_ev_pending_we <= 1'd0;
	if ((csr_bank_mac_sel & (csr_mac_adr[8:0] == 3'd4))) begin
		csr_bank_mac_sel_sram_writer_ev_pending_re <= csr_mac_we;
		csr_bank_mac_sel_sram_writer_ev_pending_we <= csr_mac_re;
	end
// synthesis translate_off
	dummy_d_42 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mac_sel_sram_writer_ev_enable0_r = csr_mac_dat_w[0];

// synthesis translate_off
reg dummy_d_43;
// synthesis translate_on
always @(*) begin
	csr_bank_mac_sel_sram_writer_ev_enable0_re <= 1'd0;
	csr_bank_mac_sel_sram_writer_ev_enable0_we <= 1'd0;
	if ((csr_bank_mac_sel & (csr_mac_adr[8:0] == 3'd5))) begin
		csr_bank_mac_sel_sram_writer_ev_enable0_re <= csr_mac_we;
		csr_bank_mac_sel_sram_writer_ev_enable0_we <= csr_mac_re;
	end
// synthesis translate_off
	dummy_d_43 <= dummy_s;
// synthesis translate_on
end
assign wishbone_interface_reader_start_r = csr_mac_dat_w[0];

// synthesis translate_off
reg dummy_d_44;
// synthesis translate_on
always @(*) begin
	wishbone_interface_reader_start_re <= 1'd0;
	wishbone_interface_reader_start_we <= 1'd0;
	if ((csr_bank_mac_sel & (csr_mac_adr[8:0] == 3'd6))) begin
		wishbone_interface_reader_start_re <= csr_mac_we;
		wishbone_interface_reader_start_we <= csr_mac_re;
	end
// synthesis translate_off
	dummy_d_44 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mac_sel_sram_reader_ready_r = csr_mac_dat_w[0];

// synthesis translate_off
reg dummy_d_45;
// synthesis translate_on
always @(*) begin
	csr_bank_mac_sel_sram_reader_ready_re <= 1'd0;
	csr_bank_mac_sel_sram_reader_ready_we <= 1'd0;
	if ((csr_bank_mac_sel & (csr_mac_adr[8:0] == 3'd7))) begin
		csr_bank_mac_sel_sram_reader_ready_re <= csr_mac_we;
		csr_bank_mac_sel_sram_reader_ready_we <= csr_mac_re;
	end
// synthesis translate_off
	dummy_d_45 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mac_sel_sram_reader_level_r = csr_mac_dat_w[1:0];

// synthesis translate_off
reg dummy_d_46;
// synthesis translate_on
always @(*) begin
	csr_bank_mac_sel_sram_reader_level_re <= 1'd0;
	csr_bank_mac_sel_sram_reader_level_we <= 1'd0;
	if ((csr_bank_mac_sel & (csr_mac_adr[8:0] == 4'd8))) begin
		csr_bank_mac_sel_sram_reader_level_re <= csr_mac_we;
		csr_bank_mac_sel_sram_reader_level_we <= csr_mac_re;
	end
// synthesis translate_off
	dummy_d_46 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mac_sel_sram_reader_slot0_r = csr_mac_dat_w[0];

// synthesis translate_off
reg dummy_d_47;
// synthesis translate_on
always @(*) begin
	csr_bank_mac_sel_sram_reader_slot0_re <= 1'd0;
	csr_bank_mac_sel_sram_reader_slot0_we <= 1'd0;
	if ((csr_bank_mac_sel & (csr_mac_adr[8:0] == 4'd9))) begin
		csr_bank_mac_sel_sram_reader_slot0_re <= csr_mac_we;
		csr_bank_mac_sel_sram_reader_slot0_we <= csr_mac_re;
	end
// synthesis translate_off
	dummy_d_47 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mac_sel_sram_reader_length0_r = csr_mac_dat_w[10:0];

// synthesis translate_off
reg dummy_d_48;
// synthesis translate_on
always @(*) begin
	csr_bank_mac_sel_sram_reader_length0_re <= 1'd0;
	csr_bank_mac_sel_sram_reader_length0_we <= 1'd0;
	if ((csr_bank_mac_sel & (csr_mac_adr[8:0] == 4'd10))) begin
		csr_bank_mac_sel_sram_reader_length0_re <= csr_mac_we;
		csr_bank_mac_sel_sram_reader_length0_we <= csr_mac_re;
	end
// synthesis translate_off
	dummy_d_48 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mac_sel_sram_reader_ev_status_r = csr_mac_dat_w[0];

// synthesis translate_off
reg dummy_d_49;
// synthesis translate_on
always @(*) begin
	csr_bank_mac_sel_sram_reader_ev_status_re <= 1'd0;
	csr_bank_mac_sel_sram_reader_ev_status_we <= 1'd0;
	if ((csr_bank_mac_sel & (csr_mac_adr[8:0] == 4'd11))) begin
		csr_bank_mac_sel_sram_reader_ev_status_re <= csr_mac_we;
		csr_bank_mac_sel_sram_reader_ev_status_we <= csr_mac_re;
	end
// synthesis translate_off
	dummy_d_49 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mac_sel_sram_reader_ev_pending_r = csr_mac_dat_w[0];

// synthesis translate_off
reg dummy_d_50;
// synthesis translate_on
always @(*) begin
	csr_bank_mac_sel_sram_reader_ev_pending_re <= 1'd0;
	csr_bank_mac_sel_sram_reader_ev_pending_we <= 1'd0;
	if ((csr_bank_mac_sel & (csr_mac_adr[8:0] == 4'd12))) begin
		csr_bank_mac_sel_sram_reader_ev_pending_re <= csr_mac_we;
		csr_bank_mac_sel_sram_reader_ev_pending_we <= csr_mac_re;
	end
// synthesis translate_off
	dummy_d_50 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mac_sel_sram_reader_ev_enable0_r = csr_mac_dat_w[0];

// synthesis translate_off
reg dummy_d_51;
// synthesis translate_on
always @(*) begin
	csr_bank_mac_sel_sram_reader_ev_enable0_re <= 1'd0;
	csr_bank_mac_sel_sram_reader_ev_enable0_we <= 1'd0;
	if ((csr_bank_mac_sel & (csr_mac_adr[8:0] == 4'd13))) begin
		csr_bank_mac_sel_sram_reader_ev_enable0_re <= csr_mac_we;
		csr_bank_mac_sel_sram_reader_ev_enable0_we <= csr_mac_re;
	end
// synthesis translate_off
	dummy_d_51 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mac_sel_preamble_crc_r = csr_mac_dat_w[0];

// synthesis translate_off
reg dummy_d_52;
// synthesis translate_on
always @(*) begin
	csr_bank_mac_sel_preamble_crc_re <= 1'd0;
	csr_bank_mac_sel_preamble_crc_we <= 1'd0;
	if ((csr_bank_mac_sel & (csr_mac_adr[8:0] == 4'd14))) begin
		csr_bank_mac_sel_preamble_crc_re <= csr_mac_we;
		csr_bank_mac_sel_preamble_crc_we <= csr_mac_re;
	end
// synthesis translate_off
	dummy_d_52 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mac_sel_rx_datapath_preamble_errors_r = csr_mac_dat_w[31:0];

// synthesis translate_off
reg dummy_d_53;
// synthesis translate_on
always @(*) begin
	csr_bank_mac_sel_rx_datapath_preamble_errors_re <= 1'd0;
	csr_bank_mac_sel_rx_datapath_preamble_errors_we <= 1'd0;
	if ((csr_bank_mac_sel & (csr_mac_adr[8:0] == 4'd15))) begin
		csr_bank_mac_sel_rx_datapath_preamble_errors_re <= csr_mac_we;
		csr_bank_mac_sel_rx_datapath_preamble_errors_we <= csr_mac_re;
	end
// synthesis translate_off
	dummy_d_53 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mac_sel_rx_datapath_crc_errors_r = csr_mac_dat_w[31:0];

// synthesis translate_off
reg dummy_d_54;
// synthesis translate_on
always @(*) begin
	csr_bank_mac_sel_rx_datapath_crc_errors_re <= 1'd0;
	csr_bank_mac_sel_rx_datapath_crc_errors_we <= 1'd0;
	if ((csr_bank_mac_sel & (csr_mac_adr[8:0] == 5'd16))) begin
		csr_bank_mac_sel_rx_datapath_crc_errors_re <= csr_mac_we;
		csr_bank_mac_sel_rx_datapath_crc_errors_we <= csr_mac_re;
	end
// synthesis translate_off
	dummy_d_54 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mac_sel_src_busy_r = csr_mac_dat_w[7:0];

// synthesis translate_off
reg dummy_d_55;
// synthesis translate_on
always @(*) begin
	csr_bank_mac_sel_src_busy_re <= 1'd0;
	csr_bank_mac_sel_src_busy_we <= 1'd0;
	if ((csr_bank_mac_sel & (csr_mac_adr[8:0] == 5'd17))) begin
		csr_bank_mac_sel_src_busy_re <= csr_mac_we;
		csr_bank_mac_sel_src_busy_we <= csr_mac_re;
	end
// synthesis translate_off
	dummy_d_55 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mac_sel_src_release0_r = csr_mac_dat_w[7:0];

// synthesis translate_off
reg dummy_d_56;
// synthesis translate_on
always @(*) begin
	csr_bank_mac_sel_src_release0_re <= 1'd0;
	csr_bank_mac_sel_src_release0_we <= 1'd0;
	if ((csr_bank_mac_sel & (csr_mac_adr[8:0] == 5'd18))) begin
		csr_bank_mac_sel_src_release0_re <= csr_mac_we;
		csr_bank_mac_sel_src_release0_we <= csr_mac_re;
	end
// synthesis translate_off
	dummy_d_56 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mac_sel_src_magic_r = csr_mac_dat_w[31:0];

// synthesis translate_off
reg dummy_d_57;
// synthesis translate_on
always @(*) begin
	csr_bank_mac_sel_src_magic_re <= 1'd0;
	csr_bank_mac_sel_src_magic_we <= 1'd0;
	if ((csr_bank_mac_sel & (csr_mac_adr[8:0] == 5'd19))) begin
		csr_bank_mac_sel_src_magic_re <= csr_mac_we;
		csr_bank_mac_sel_src_magic_we <= csr_mac_re;
	end
// synthesis translate_off
	dummy_d_57 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mac_sel_src_ctrl0_r = csr_mac_dat_w[0];

// synthesis translate_off
reg dummy_d_58;
// synthesis translate_on
always @(*) begin
	csr_bank_mac_sel_src_ctrl0_re <= 1'd0;
	csr_bank_mac_sel_src_ctrl0_we <= 1'd0;
	if ((csr_bank_mac_sel & (csr_mac_adr[8:0] == 5'd20))) begin
		csr_bank_mac_sel_src_ctrl0_re <= csr_mac_we;
		csr_bank_mac_sel_src_ctrl0_we <= csr_mac_re;
	end
// synthesis translate_off
	dummy_d_58 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mac_sel_sram_writer_slot_w = wishbone_interface_writer_slot_status[2:0];
assign wishbone_interface_writer_slot_we = csr_bank_mac_sel_sram_writer_slot_we;
assign csr_bank_mac_sel_sram_writer_length_w = wishbone_interface_writer_length_status[10:0];
assign wishbone_interface_writer_length_we = csr_bank_mac_sel_sram_writer_length_we;
assign csr_bank_mac_sel_sram_writer_errors_w = wishbone_interface_writer_errors_status[31:0];
assign wishbone_interface_writer_errors_we = csr_bank_mac_sel_sram_writer_errors_we;
assign wishbone_interface_writer_write_status_status = wishbone_interface_writer_write_status_available;
assign csr_bank_mac_sel_sram_writer_ev_status_w = wishbone_interface_writer_write_status_status;
assign wishbone_interface_writer_write_status_we = csr_bank_mac_sel_sram_writer_ev_status_we;
assign wishbone_interface_writer_write_pending_status = wishbone_interface_writer_write_pending_available;
assign csr_bank_mac_sel_sram_writer_ev_pending_w = wishbone_interface_writer_write_pending_status;
assign wishbone_interface_writer_write_pending_we = csr_bank_mac_sel_sram_writer_ev_pending_we;
assign wishbone_interface_writer_write_enable_available = wishbone_interface_writer_write_enable_storage;
assign csr_bank_mac_sel_sram_writer_ev_enable0_w = wishbone_interface_writer_write_enable_storage;
assign csr_bank_mac_sel_sram_reader_ready_w = wishbone_interface_reader_ready_status;
assign wishbone_interface_reader_ready_we = csr_bank_mac_sel_sram_reader_ready_we;
assign csr_bank_mac_sel_sram_reader_level_w = wishbone_interface_reader_level_status[1:0];
assign wishbone_interface_reader_level_we = csr_bank_mac_sel_sram_reader_level_we;
assign csr_bank_mac_sel_sram_reader_slot0_w = wishbone_interface_reader_slot_storage;
assign csr_bank_mac_sel_sram_reader_length0_w = wishbone_interface_reader_length_storage[10:0];
assign wishbone_interface_reader_read_status_status = wishbone_interface_reader_read_status_done;
assign csr_bank_mac_sel_sram_reader_ev_status_w = wishbone_interface_reader_read_status_status;
assign wishbone_interface_reader_read_status_we = csr_bank_mac_sel_sram_reader_ev_status_we;
assign wishbone_interface_reader_read_pending_status = wishbone_interface_reader_read_pending_done;
assign csr_bank_mac_sel_sram_reader_ev_pending_w = wishbone_interface_reader_read_pending_status;
assign wishbone_interface_reader_read_pending_we = csr_bank_mac_sel_sram_reader_ev_pending_we;
assign wishbone_interface_reader_read_enable_done = wishbone_interface_reader_read_enable_storage;
assign csr_bank_mac_sel_sram_reader_ev_enable0_w = wishbone_interface_reader_read_enable_storage;
assign csr_bank_mac_sel_preamble_crc_w = core_status;
assign core_we = csr_bank_mac_sel_preamble_crc_we;
assign csr_bank_mac_sel_rx_datapath_preamble_errors_w = core_preamble_errors_status[31:0];
assign core_preamble_errors_we = csr_bank_mac_sel_rx_datapath_preamble_errors_we;
assign csr_bank_mac_sel_rx_datapath_crc_errors_w = core_crc_errors_status[31:0];
assign core_crc_errors_we = csr_bank_mac_sel_rx_datapath_crc_errors_we;
assign csr_bank_mac_sel_src_busy_w = {24'd0, src_busy};
assign src_busy_we = csr_bank_mac_sel_src_busy_we;
assign csr_bank_mac_sel_src_release0_w = 8'd0;
assign csr_bank_mac_sel_src_magic_w = 32'h51345031;
assign src_magic_we = csr_bank_mac_sel_src_magic_we;
assign csr_bank_mac_sel_src_ctrl0_w = src_ctrl_storage;

// synthesis translate_off
reg dummy_d_59;
// synthesis translate_on
always @(*) begin
	wb_mac_dat_r <= 32'd0;
	wb_mac_ack <= 1'd0;
	wishbone2csr0_next_state <= 2'd0;
	csr_mac_dat_w_wishbone2csr0_next_value0 <= 32'd0;
	csr_mac_dat_w_wishbone2csr0_next_value_ce0 <= 1'd0;
	csr_mac_adr_wishbone2csr0_next_value1 <= 14'd0;
	csr_mac_adr_wishbone2csr0_next_value_ce1 <= 1'd0;
	csr_mac_re_wishbone2csr0_next_value2 <= 1'd0;
	csr_mac_re_wishbone2csr0_next_value_ce2 <= 1'd0;
	csr_mac_we_wishbone2csr0_next_value3 <= 1'd0;
	csr_mac_we_wishbone2csr0_next_value_ce3 <= 1'd0;
	wishbone2csr0_next_state <= wishbone2csr0_state;
	case (wishbone2csr0_state)
		1'd1: begin
			csr_mac_adr_wishbone2csr0_next_value1 <= 1'd0;
			csr_mac_adr_wishbone2csr0_next_value_ce1 <= 1'd1;
			csr_mac_re_wishbone2csr0_next_value2 <= 1'd0;
			csr_mac_re_wishbone2csr0_next_value_ce2 <= 1'd1;
			csr_mac_we_wishbone2csr0_next_value3 <= 1'd0;
			csr_mac_we_wishbone2csr0_next_value_ce3 <= 1'd1;
			wishbone2csr0_next_state <= 2'd2;
		end
		2'd2: begin
			wb_mac_ack <= 1'd1;
			wb_mac_dat_r <= csr_mac_dat_r;
			wishbone2csr0_next_state <= 1'd0;
		end
		default: begin
			csr_mac_dat_w_wishbone2csr0_next_value0 <= wb_mac_dat_w;
			csr_mac_dat_w_wishbone2csr0_next_value_ce0 <= 1'd1;
			if ((wb_mac_cyc & wb_mac_stb)) begin
				csr_mac_adr_wishbone2csr0_next_value1 <= wb_mac_adr[29:0];
				csr_mac_adr_wishbone2csr0_next_value_ce1 <= 1'd1;
				csr_mac_re_wishbone2csr0_next_value2 <= ((~wb_mac_we) & (wb_mac_sel != 1'd0));
				csr_mac_re_wishbone2csr0_next_value_ce2 <= 1'd1;
				csr_mac_we_wishbone2csr0_next_value3 <= (wb_mac_we & (wb_mac_sel != 1'd0));
				csr_mac_we_wishbone2csr0_next_value_ce3 <= 1'd1;
				wishbone2csr0_next_state <= 1'd1;
			end
		end
	endcase
// synthesis translate_off
	dummy_d_59 <= dummy_s;
// synthesis translate_on
end

// synthesis translate_off
reg dummy_d_60;
// synthesis translate_on
always @(*) begin
	wishbone_sel0 <= 4'd0;
	case (ahbinterface0_child_size)
		1'd0: begin
			case (ahbinterface0_child_addr[1:0])
				1'd0: begin
					wishbone_sel0 <= 1'd1;
				end
				1'd1: begin
					wishbone_sel0 <= 2'd2;
				end
				2'd2: begin
					wishbone_sel0 <= 3'd4;
				end
				2'd3: begin
					wishbone_sel0 <= 4'd8;
				end
			endcase
		end
		1'd1: begin
			case (ahbinterface0_child_addr[1])
				1'd0: begin
					wishbone_sel0 <= 2'd3;
				end
				1'd1: begin
					wishbone_sel0 <= 4'd12;
				end
			endcase
		end
		2'd2: begin
			wishbone_sel0 <= 4'd15;
		end
		2'd3: begin
			wishbone_sel0 <= 4'd15;
		end
	endcase
// synthesis translate_off
	dummy_d_60 <= dummy_s;
// synthesis translate_on
end

// synthesis translate_off
reg dummy_d_61;
// synthesis translate_on
always @(*) begin
	ahbinterface0_child_readyout <= 1'd0;
	ahbinterface0_child_resp <= 1'd0;
	wb_mac_dat_w <= 32'd0;
	wb_mac_cyc <= 1'd0;
	wb_mac_stb <= 1'd0;
	ahb2wishbone0_next_state <= 1'd0;
	wb_mac_adr_ahb2wishbone0_next_value0 <= 30'd0;
	wb_mac_adr_ahb2wishbone0_next_value_ce0 <= 1'd0;
	wb_mac_we_ahb2wishbone0_next_value1 <= 1'd0;
	wb_mac_we_ahb2wishbone0_next_value_ce1 <= 1'd0;
	wb_mac_sel_ahb2wishbone0_next_value2 <= 4'd0;
	wb_mac_sel_ahb2wishbone0_next_value_ce2 <= 1'd0;
	ahbinterface0_child_rdata_ahb2wishbone0_next_value3 <= 32'd0;
	ahbinterface0_child_rdata_ahb2wishbone0_next_value_ce3 <= 1'd0;
	ahb2wishbone0_next_state <= ahb2wishbone0_state;
	case (ahb2wishbone0_state)
		1'd1: begin
			wb_mac_stb <= 1'd1;
			wb_mac_cyc <= 1'd1;
			wb_mac_dat_w <= ahbinterface0_child_wdata;
			ahbinterface0_child_resp <= wb_mac_err;
			if (wb_mac_ack) begin
				ahbinterface0_child_rdata_ahb2wishbone0_next_value3 <= wb_mac_dat_r;
				ahbinterface0_child_rdata_ahb2wishbone0_next_value_ce3 <= 1'd1;
				ahb2wishbone0_next_state <= 1'd0;
			end
		end
		default: begin
			ahbinterface0_child_readyout <= 1'd1;
			if (((ahbinterface0_child_sel & (ahbinterface0_child_size <= 2'd2)) & (ahbinterface0_child_trans == 2'd2))) begin
				wb_mac_adr_ahb2wishbone0_next_value0 <= ahbinterface0_child_addr[31:2];
				wb_mac_adr_ahb2wishbone0_next_value_ce0 <= 1'd1;
				wb_mac_we_ahb2wishbone0_next_value1 <= ahbinterface0_child_write;
				wb_mac_we_ahb2wishbone0_next_value_ce1 <= 1'd1;
				wb_mac_sel_ahb2wishbone0_next_value2 <= wishbone_sel0;
				wb_mac_sel_ahb2wishbone0_next_value_ce2 <= 1'd1;
				ahb2wishbone0_next_state <= 1'd1;
			end
		end
	endcase
// synthesis translate_off
	dummy_d_61 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mdio_sel = (csr_mdio_adr[13:9] == 1'd0);
assign csr_bank_mdio_sel_reset0_r = csr_mdio_dat_w[0];

// synthesis translate_off
reg dummy_d_62;
// synthesis translate_on
always @(*) begin
	csr_bank_mdio_sel_reset0_re <= 1'd0;
	csr_bank_mdio_sel_reset0_we <= 1'd0;
	if ((csr_bank_mdio_sel & (csr_mdio_adr[8:0] == 1'd0))) begin
		csr_bank_mdio_sel_reset0_re <= csr_mdio_we;
		csr_bank_mdio_sel_reset0_we <= csr_mdio_re;
	end
// synthesis translate_off
	dummy_d_62 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mdio_sel_w0_r = csr_mdio_dat_w[2:0];

// synthesis translate_off
reg dummy_d_63;
// synthesis translate_on
always @(*) begin
	csr_bank_mdio_sel_w0_re <= 1'd0;
	csr_bank_mdio_sel_w0_we <= 1'd0;
	if ((csr_bank_mdio_sel & (csr_mdio_adr[8:0] == 1'd1))) begin
		csr_bank_mdio_sel_w0_re <= csr_mdio_we;
		csr_bank_mdio_sel_w0_we <= csr_mdio_re;
	end
// synthesis translate_off
	dummy_d_63 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mdio_sel_r_r = csr_mdio_dat_w[0];

// synthesis translate_off
reg dummy_d_64;
// synthesis translate_on
always @(*) begin
	csr_bank_mdio_sel_r_re <= 1'd0;
	csr_bank_mdio_sel_r_we <= 1'd0;
	if ((csr_bank_mdio_sel & (csr_mdio_adr[8:0] == 2'd2))) begin
		csr_bank_mdio_sel_r_re <= csr_mdio_we;
		csr_bank_mdio_sel_r_we <= csr_mdio_re;
	end
// synthesis translate_off
	dummy_d_64 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mdio_sel_pll_lock_r = csr_mdio_dat_w[0];

// synthesis translate_off
reg dummy_d_65;
// synthesis translate_on
always @(*) begin
	csr_bank_mdio_sel_pll_lock_re <= 1'd0;
	csr_bank_mdio_sel_pll_lock_we <= 1'd0;
	if ((csr_bank_mdio_sel & (csr_mdio_adr[8:0] == 2'd3))) begin
		csr_bank_mdio_sel_pll_lock_re <= csr_mdio_we;
		csr_bank_mdio_sel_pll_lock_we <= csr_mdio_re;
	end
// synthesis translate_off
	dummy_d_65 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mdio_sel_rx_wdog_ctrl0_r = csr_mdio_dat_w[1:0];

// synthesis translate_off
reg dummy_d_66;
// synthesis translate_on
always @(*) begin
	csr_bank_mdio_sel_rx_wdog_ctrl0_re <= 1'd0;
	csr_bank_mdio_sel_rx_wdog_ctrl0_we <= 1'd0;
	if ((csr_bank_mdio_sel & (csr_mdio_adr[8:0] == 3'd4))) begin
		csr_bank_mdio_sel_rx_wdog_ctrl0_re <= csr_mdio_we;
		csr_bank_mdio_sel_rx_wdog_ctrl0_we <= csr_mdio_re;
	end
// synthesis translate_off
	dummy_d_66 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mdio_sel_rx_clk_edges_r = csr_mdio_dat_w[31:0];

// synthesis translate_off
reg dummy_d_67;
// synthesis translate_on
always @(*) begin
	csr_bank_mdio_sel_rx_clk_edges_re <= 1'd0;
	csr_bank_mdio_sel_rx_clk_edges_we <= 1'd0;
	if ((csr_bank_mdio_sel & (csr_mdio_adr[8:0] == 3'd5))) begin
		csr_bank_mdio_sel_rx_clk_edges_re <= csr_mdio_we;
		csr_bank_mdio_sel_rx_clk_edges_we <= csr_mdio_re;
	end
// synthesis translate_off
	dummy_d_67 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mdio_sel_rx_frames_r = csr_mdio_dat_w[31:0];

// synthesis translate_off
reg dummy_d_68;
// synthesis translate_on
always @(*) begin
	csr_bank_mdio_sel_rx_frames_re <= 1'd0;
	csr_bank_mdio_sel_rx_frames_we <= 1'd0;
	if ((csr_bank_mdio_sel & (csr_mdio_adr[8:0] == 3'd6))) begin
		csr_bank_mdio_sel_rx_frames_re <= csr_mdio_we;
		csr_bank_mdio_sel_rx_frames_we <= csr_mdio_re;
	end
// synthesis translate_off
	dummy_d_68 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mdio_sel_rx_wdog_fires_r = csr_mdio_dat_w[31:0];

// synthesis translate_off
reg dummy_d_69;
// synthesis translate_on
always @(*) begin
	csr_bank_mdio_sel_rx_wdog_fires_re <= 1'd0;
	csr_bank_mdio_sel_rx_wdog_fires_we <= 1'd0;
	if ((csr_bank_mdio_sel & (csr_mdio_adr[8:0] == 3'd7))) begin
		csr_bank_mdio_sel_rx_wdog_fires_re <= csr_mdio_we;
		csr_bank_mdio_sel_rx_wdog_fires_we <= csr_mdio_re;
	end
// synthesis translate_off
	dummy_d_69 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mdio_sel_rx_lat0_hdr_r = csr_mdio_dat_w[31:0];

// synthesis translate_off
reg dummy_d_70;
// synthesis translate_on
always @(*) begin
	csr_bank_mdio_sel_rx_lat0_hdr_re <= 1'd0;
	csr_bank_mdio_sel_rx_lat0_hdr_we <= 1'd0;
	if ((csr_bank_mdio_sel & (csr_mdio_adr[8:0] == 4'd8))) begin
		csr_bank_mdio_sel_rx_lat0_hdr_re <= csr_mdio_we;
		csr_bank_mdio_sel_rx_lat0_hdr_we <= csr_mdio_re;
	end
// synthesis translate_off
	dummy_d_70 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mdio_sel_rx_lat0_wr_r = csr_mdio_dat_w[31:0];

// synthesis translate_off
reg dummy_d_71;
// synthesis translate_on
always @(*) begin
	csr_bank_mdio_sel_rx_lat0_wr_re <= 1'd0;
	csr_bank_mdio_sel_rx_lat0_wr_we <= 1'd0;
	if ((csr_bank_mdio_sel & (csr_mdio_adr[8:0] == 4'd9))) begin
		csr_bank_mdio_sel_rx_lat0_wr_re <= csr_mdio_we;
		csr_bank_mdio_sel_rx_lat0_wr_we <= csr_mdio_re;
	end
// synthesis translate_off
	dummy_d_71 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mdio_sel_rx_lat0_ptr_r = csr_mdio_dat_w[31:0];

// synthesis translate_off
reg dummy_d_72;
// synthesis translate_on
always @(*) begin
	csr_bank_mdio_sel_rx_lat0_ptr_re <= 1'd0;
	csr_bank_mdio_sel_rx_lat0_ptr_we <= 1'd0;
	if ((csr_bank_mdio_sel & (csr_mdio_adr[8:0] == 4'd10))) begin
		csr_bank_mdio_sel_rx_lat0_ptr_re <= csr_mdio_we;
		csr_bank_mdio_sel_rx_lat0_ptr_we <= csr_mdio_re;
	end
// synthesis translate_off
	dummy_d_72 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mdio_sel_rx_lat0_err_r = csr_mdio_dat_w[31:0];

// synthesis translate_off
reg dummy_d_73;
// synthesis translate_on
always @(*) begin
	csr_bank_mdio_sel_rx_lat0_err_re <= 1'd0;
	csr_bank_mdio_sel_rx_lat0_err_we <= 1'd0;
	if ((csr_bank_mdio_sel & (csr_mdio_adr[8:0] == 4'd11))) begin
		csr_bank_mdio_sel_rx_lat0_err_re <= csr_mdio_we;
		csr_bank_mdio_sel_rx_lat0_err_we <= csr_mdio_re;
	end
// synthesis translate_off
	dummy_d_73 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mdio_sel_rx_lat1_hdr_r = csr_mdio_dat_w[31:0];

// synthesis translate_off
reg dummy_d_74;
// synthesis translate_on
always @(*) begin
	csr_bank_mdio_sel_rx_lat1_hdr_re <= 1'd0;
	csr_bank_mdio_sel_rx_lat1_hdr_we <= 1'd0;
	if ((csr_bank_mdio_sel & (csr_mdio_adr[8:0] == 4'd12))) begin
		csr_bank_mdio_sel_rx_lat1_hdr_re <= csr_mdio_we;
		csr_bank_mdio_sel_rx_lat1_hdr_we <= csr_mdio_re;
	end
// synthesis translate_off
	dummy_d_74 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mdio_sel_rx_lat1_wr_r = csr_mdio_dat_w[31:0];

// synthesis translate_off
reg dummy_d_75;
// synthesis translate_on
always @(*) begin
	csr_bank_mdio_sel_rx_lat1_wr_re <= 1'd0;
	csr_bank_mdio_sel_rx_lat1_wr_we <= 1'd0;
	if ((csr_bank_mdio_sel & (csr_mdio_adr[8:0] == 4'd13))) begin
		csr_bank_mdio_sel_rx_lat1_wr_re <= csr_mdio_we;
		csr_bank_mdio_sel_rx_lat1_wr_we <= csr_mdio_re;
	end
// synthesis translate_off
	dummy_d_75 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mdio_sel_rx_lat1_ptr_r = csr_mdio_dat_w[31:0];

// synthesis translate_off
reg dummy_d_76;
// synthesis translate_on
always @(*) begin
	csr_bank_mdio_sel_rx_lat1_ptr_re <= 1'd0;
	csr_bank_mdio_sel_rx_lat1_ptr_we <= 1'd0;
	if ((csr_bank_mdio_sel & (csr_mdio_adr[8:0] == 4'd14))) begin
		csr_bank_mdio_sel_rx_lat1_ptr_re <= csr_mdio_we;
		csr_bank_mdio_sel_rx_lat1_ptr_we <= csr_mdio_re;
	end
// synthesis translate_off
	dummy_d_76 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mdio_sel_rx_lat1_err_r = csr_mdio_dat_w[31:0];

// synthesis translate_off
reg dummy_d_77;
// synthesis translate_on
always @(*) begin
	csr_bank_mdio_sel_rx_lat1_err_re <= 1'd0;
	csr_bank_mdio_sel_rx_lat1_err_we <= 1'd0;
	if ((csr_bank_mdio_sel & (csr_mdio_adr[8:0] == 4'd15))) begin
		csr_bank_mdio_sel_rx_lat1_err_re <= csr_mdio_we;
		csr_bank_mdio_sel_rx_lat1_err_we <= csr_mdio_re;
	end
// synthesis translate_off
	dummy_d_77 <= dummy_s;
// synthesis translate_on
end
assign csr_bank_mdio_sel_reset0_w = crg_reset_storage;
assign mdc1 = _w_storage[0];
assign _w_oe = _w_storage[1];
assign _w_w = _w_storage[2];
assign csr_bank_mdio_sel_w0_w = _w_storage[2:0];
assign csr_bank_mdio_sel_r_w = _r_status;
assign _r_we = csr_bank_mdio_sel_r_we;
assign csr_bank_mdio_sel_rx_wdog_ctrl0_w = rx_wdog_ctrl_storage[1:0];
assign csr_bank_mdio_sel_rx_clk_edges_w = rx_clk_edges_status[31:0];
assign rx_clk_edges_we = csr_bank_mdio_sel_rx_clk_edges_we;
assign csr_bank_mdio_sel_rx_frames_w = rx_frames_status[31:0];
assign rx_frames_we = csr_bank_mdio_sel_rx_frames_we;
assign csr_bank_mdio_sel_rx_wdog_fires_w = rx_wdog_fires_status[31:0];
assign rx_wdog_fires_we = csr_bank_mdio_sel_rx_wdog_fires_we;
assign csr_bank_mdio_sel_rx_lat0_hdr_w = rx_lat0_hdr_q;
assign rx_lat0_hdr_we = csr_bank_mdio_sel_rx_lat0_hdr_we;
assign csr_bank_mdio_sel_rx_lat0_wr_w = rx_lat0_wr_q;
assign rx_lat0_wr_we = csr_bank_mdio_sel_rx_lat0_wr_we;
assign csr_bank_mdio_sel_rx_lat0_ptr_w = rx_lat0_ptr_q;
assign rx_lat0_ptr_we = csr_bank_mdio_sel_rx_lat0_ptr_we;
assign csr_bank_mdio_sel_rx_lat0_err_w = rx_lat0_err_q;
assign rx_lat0_err_we = csr_bank_mdio_sel_rx_lat0_err_we;
assign csr_bank_mdio_sel_rx_lat1_hdr_w = rx_lat1_hdr_q;
assign rx_lat1_hdr_we = csr_bank_mdio_sel_rx_lat1_hdr_we;
assign csr_bank_mdio_sel_rx_lat1_wr_w = rx_lat1_wr_q;
assign rx_lat1_wr_we = csr_bank_mdio_sel_rx_lat1_wr_we;
assign csr_bank_mdio_sel_rx_lat1_ptr_w = rx_lat1_ptr_q;
assign rx_lat1_ptr_we = csr_bank_mdio_sel_rx_lat1_ptr_we;
assign csr_bank_mdio_sel_rx_lat1_err_w = rx_lat1_err_q;
assign rx_lat1_err_we = csr_bank_mdio_sel_rx_lat1_err_we;

// synthesis translate_off
reg dummy_d_78;
// synthesis translate_on
always @(*) begin
	wb_mdio_dat_r <= 32'd0;
	wb_mdio_ack <= 1'd0;
	wishbone2csr1_next_state <= 2'd0;
	csr_mdio_dat_w_wishbone2csr1_next_value0 <= 32'd0;
	csr_mdio_dat_w_wishbone2csr1_next_value_ce0 <= 1'd0;
	csr_mdio_adr_wishbone2csr1_next_value1 <= 14'd0;
	csr_mdio_adr_wishbone2csr1_next_value_ce1 <= 1'd0;
	csr_mdio_re_wishbone2csr1_next_value2 <= 1'd0;
	csr_mdio_re_wishbone2csr1_next_value_ce2 <= 1'd0;
	csr_mdio_we_wishbone2csr1_next_value3 <= 1'd0;
	csr_mdio_we_wishbone2csr1_next_value_ce3 <= 1'd0;
	wishbone2csr1_next_state <= wishbone2csr1_state;
	case (wishbone2csr1_state)
		1'd1: begin
			csr_mdio_adr_wishbone2csr1_next_value1 <= 1'd0;
			csr_mdio_adr_wishbone2csr1_next_value_ce1 <= 1'd1;
			csr_mdio_re_wishbone2csr1_next_value2 <= 1'd0;
			csr_mdio_re_wishbone2csr1_next_value_ce2 <= 1'd1;
			csr_mdio_we_wishbone2csr1_next_value3 <= 1'd0;
			csr_mdio_we_wishbone2csr1_next_value_ce3 <= 1'd1;
			wishbone2csr1_next_state <= 2'd2;
		end
		2'd2: begin
			wb_mdio_ack <= 1'd1;
			wb_mdio_dat_r <= csr_mdio_dat_r;
			wishbone2csr1_next_state <= 1'd0;
		end
		default: begin
			csr_mdio_dat_w_wishbone2csr1_next_value0 <= wb_mdio_dat_w;
			csr_mdio_dat_w_wishbone2csr1_next_value_ce0 <= 1'd1;
			if ((wb_mdio_cyc & wb_mdio_stb)) begin
				csr_mdio_adr_wishbone2csr1_next_value1 <= wb_mdio_adr[29:0];
				csr_mdio_adr_wishbone2csr1_next_value_ce1 <= 1'd1;
				csr_mdio_re_wishbone2csr1_next_value2 <= ((~wb_mdio_we) & (wb_mdio_sel != 1'd0));
				csr_mdio_re_wishbone2csr1_next_value_ce2 <= 1'd1;
				csr_mdio_we_wishbone2csr1_next_value3 <= (wb_mdio_we & (wb_mdio_sel != 1'd0));
				csr_mdio_we_wishbone2csr1_next_value_ce3 <= 1'd1;
				wishbone2csr1_next_state <= 1'd1;
			end
		end
	endcase
// synthesis translate_off
	dummy_d_78 <= dummy_s;
// synthesis translate_on
end

// synthesis translate_off
reg dummy_d_79;
// synthesis translate_on
always @(*) begin
	wishbone_sel1 <= 4'd0;
	case (ahbinterface1_child_size)
		1'd0: begin
			case (ahbinterface1_child_addr[1:0])
				1'd0: begin
					wishbone_sel1 <= 1'd1;
				end
				1'd1: begin
					wishbone_sel1 <= 2'd2;
				end
				2'd2: begin
					wishbone_sel1 <= 3'd4;
				end
				2'd3: begin
					wishbone_sel1 <= 4'd8;
				end
			endcase
		end
		1'd1: begin
			case (ahbinterface1_child_addr[1])
				1'd0: begin
					wishbone_sel1 <= 2'd3;
				end
				1'd1: begin
					wishbone_sel1 <= 4'd12;
				end
			endcase
		end
		2'd2: begin
			wishbone_sel1 <= 4'd15;
		end
		2'd3: begin
			wishbone_sel1 <= 4'd15;
		end
	endcase
// synthesis translate_off
	dummy_d_79 <= dummy_s;
// synthesis translate_on
end

// synthesis translate_off
reg dummy_d_80;
// synthesis translate_on
always @(*) begin
	ahbinterface1_child_readyout <= 1'd0;
	ahbinterface1_child_resp <= 1'd0;
	wb_mdio_dat_w <= 32'd0;
	wb_mdio_cyc <= 1'd0;
	wb_mdio_stb <= 1'd0;
	ahb2wishbone1_next_state <= 1'd0;
	wb_mdio_adr_ahb2wishbone1_next_value0 <= 30'd0;
	wb_mdio_adr_ahb2wishbone1_next_value_ce0 <= 1'd0;
	wb_mdio_we_ahb2wishbone1_next_value1 <= 1'd0;
	wb_mdio_we_ahb2wishbone1_next_value_ce1 <= 1'd0;
	wb_mdio_sel_ahb2wishbone1_next_value2 <= 4'd0;
	wb_mdio_sel_ahb2wishbone1_next_value_ce2 <= 1'd0;
	ahbinterface1_child_rdata_ahb2wishbone1_next_value3 <= 32'd0;
	ahbinterface1_child_rdata_ahb2wishbone1_next_value_ce3 <= 1'd0;
	ahb2wishbone1_next_state <= ahb2wishbone1_state;
	case (ahb2wishbone1_state)
		1'd1: begin
			wb_mdio_stb <= 1'd1;
			wb_mdio_cyc <= 1'd1;
			wb_mdio_dat_w <= ahbinterface1_child_wdata;
			ahbinterface1_child_resp <= wb_mdio_err;
			if (wb_mdio_ack) begin
				ahbinterface1_child_rdata_ahb2wishbone1_next_value3 <= wb_mdio_dat_r;
				ahbinterface1_child_rdata_ahb2wishbone1_next_value_ce3 <= 1'd1;
				ahb2wishbone1_next_state <= 1'd0;
			end
		end
		default: begin
			ahbinterface1_child_readyout <= 1'd1;
			if (((ahbinterface1_child_sel & (ahbinterface1_child_size <= 2'd2)) & (ahbinterface1_child_trans == 2'd2))) begin
				wb_mdio_adr_ahb2wishbone1_next_value0 <= ahbinterface1_child_addr[31:2];
				wb_mdio_adr_ahb2wishbone1_next_value_ce0 <= 1'd1;
				wb_mdio_we_ahb2wishbone1_next_value1 <= ahbinterface1_child_write;
				wb_mdio_we_ahb2wishbone1_next_value_ce1 <= 1'd1;
				wb_mdio_sel_ahb2wishbone1_next_value2 <= wishbone_sel1;
				wb_mdio_sel_ahb2wishbone1_next_value_ce2 <= 1'd1;
				ahb2wishbone1_next_state <= 1'd1;
			end
		end
	endcase
// synthesis translate_off
	dummy_d_80 <= dummy_s;
// synthesis translate_on
end

// synthesis translate_off
reg dummy_d_81;
// synthesis translate_on
always @(*) begin
	wishbone_sel2 <= 4'd0;
	case (ahbinterface2_child_size)
		1'd0: begin
			case (ahbinterface2_child_addr[1:0])
				1'd0: begin
					wishbone_sel2 <= 1'd1;
				end
				1'd1: begin
					wishbone_sel2 <= 2'd2;
				end
				2'd2: begin
					wishbone_sel2 <= 3'd4;
				end
				2'd3: begin
					wishbone_sel2 <= 4'd8;
				end
			endcase
		end
		1'd1: begin
			case (ahbinterface2_child_addr[1])
				1'd0: begin
					wishbone_sel2 <= 2'd3;
				end
				1'd1: begin
					wishbone_sel2 <= 4'd12;
				end
			endcase
		end
		2'd2: begin
			wishbone_sel2 <= 4'd15;
		end
		2'd3: begin
			wishbone_sel2 <= 4'd15;
		end
	endcase
// synthesis translate_off
	dummy_d_81 <= dummy_s;
// synthesis translate_on
end

// synthesis translate_off
reg dummy_d_82;
// synthesis translate_on
always @(*) begin
	ahbinterface2_child_readyout <= 1'd0;
	ahbinterface2_child_resp <= 1'd0;
	wb_buf_dat_w <= 32'd0;
	wb_buf_cyc <= 1'd0;
	wb_buf_stb <= 1'd0;
	ahb2wishbone2_next_state <= 1'd0;
	wb_buf_adr_ahb2wishbone2_next_value0 <= 30'd0;
	wb_buf_adr_ahb2wishbone2_next_value_ce0 <= 1'd0;
	wb_buf_we_ahb2wishbone2_next_value1 <= 1'd0;
	wb_buf_we_ahb2wishbone2_next_value_ce1 <= 1'd0;
	wb_buf_sel_ahb2wishbone2_next_value2 <= 4'd0;
	wb_buf_sel_ahb2wishbone2_next_value_ce2 <= 1'd0;
	ahbinterface2_child_rdata_ahb2wishbone2_next_value3 <= 32'd0;
	ahbinterface2_child_rdata_ahb2wishbone2_next_value_ce3 <= 1'd0;
	ahb2wishbone2_next_state <= ahb2wishbone2_state;
	case (ahb2wishbone2_state)
		1'd1: begin
			wb_buf_stb <= 1'd1;
			wb_buf_cyc <= 1'd1;
			wb_buf_dat_w <= ahbinterface2_child_wdata;
			ahbinterface2_child_resp <= wb_buf_err;
			if (wb_buf_ack) begin
				ahbinterface2_child_rdata_ahb2wishbone2_next_value3 <= wb_buf_dat_r;
				ahbinterface2_child_rdata_ahb2wishbone2_next_value_ce3 <= 1'd1;
				ahb2wishbone2_next_state <= 1'd0;
			end
		end
		default: begin
			ahbinterface2_child_readyout <= 1'd1;
			if (((ahbinterface2_child_sel & (ahbinterface2_child_size <= 2'd2)) & (ahbinterface2_child_trans == 2'd2))) begin
				wb_buf_adr_ahb2wishbone2_next_value0 <= ahbinterface2_child_addr[31:2];
				wb_buf_adr_ahb2wishbone2_next_value_ce0 <= 1'd1;
				wb_buf_we_ahb2wishbone2_next_value1 <= ahbinterface2_child_write;
				wb_buf_we_ahb2wishbone2_next_value_ce1 <= 1'd1;
				wb_buf_sel_ahb2wishbone2_next_value2 <= wishbone_sel2;
				wb_buf_sel_ahb2wishbone2_next_value_ce2 <= 1'd1;
				ahb2wishbone2_next_state <= 1'd1;
			end
		end
	endcase
// synthesis translate_off
	dummy_d_82 <= dummy_s;
// synthesis translate_on
end

// synthesis translate_off
reg dummy_d_83;
// synthesis translate_on
always @(*) begin
	slave_sel <= 2'd0;
	slave_sel[0] <= (wb_buf_adr[12] == 1'd0);
	slave_sel[1] <= (wb_buf_adr[12] == 1'd1);
// synthesis translate_off
	dummy_d_83 <= dummy_s;
// synthesis translate_on
end
assign slave_sel_r = slave_sel;
assign wishbone_interface_bus_rx_adr = wb_buf_adr;
assign wishbone_interface_bus_rx_dat_w = wb_buf_dat_w;
assign wishbone_interface_bus_rx_sel = wb_buf_sel;
assign wishbone_interface_bus_rx_stb = wb_buf_stb;
assign wishbone_interface_bus_rx_we = wb_buf_we;
assign wishbone_interface_bus_rx_cti = wb_buf_cti;
assign wishbone_interface_bus_rx_bte = wb_buf_bte;
assign wishbone_interface_bus_tx_adr = wb_buf_adr;
assign wishbone_interface_bus_tx_dat_w = wb_buf_dat_w;
assign wishbone_interface_bus_tx_sel = wb_buf_sel;
assign wishbone_interface_bus_tx_stb = wb_buf_stb;
assign wishbone_interface_bus_tx_we = wb_buf_we;
assign wishbone_interface_bus_tx_cti = wb_buf_cti;
assign wishbone_interface_bus_tx_bte = wb_buf_bte;
assign wishbone_interface_bus_rx_cyc = (wb_buf_cyc & slave_sel[0]);
assign wishbone_interface_bus_tx_cyc = (wb_buf_cyc & slave_sel[1]);
assign wb_buf_ack = (wishbone_interface_bus_rx_ack | wishbone_interface_bus_tx_ack);
assign wb_buf_err = (wishbone_interface_bus_rx_err | wishbone_interface_bus_tx_err);
assign wb_buf_dat_r = (({32{slave_sel_r[0]}} & wishbone_interface_bus_rx_dat_r) | ({32{slave_sel_r[1]}} & wishbone_interface_bus_tx_dat_r));
assign slice_proxy = {core_tx_crc_value, core_tx_crc_sink_payload_data[7:0]};

// synthesis translate_off
reg dummy_d_84;
// synthesis translate_on
always @(*) begin
	_r_status <= 1'd0;
	_r_status <= _r_r;
	_r_status <= multiregimpl0_i1;
// synthesis translate_off
	dummy_d_84 <= dummy_s;
// synthesis translate_on
end
assign core_tx_cdc_cdc_produce_rdomain = multiregimpl1_i1;
assign core_tx_cdc_cdc_consume_wdomain = multiregimpl2_i1;
assign core_pulsesynchronizer0_toggle_o = multiregimpl3_i1;
assign core_pulsesynchronizer1_toggle_o = multiregimpl4_i1;
assign core_rx_cdc_cdc_produce_rdomain = multiregimpl5_i1;
assign core_rx_cdc_cdc_consume_wdomain = multiregimpl6_i1;

always @(posedge clock_pads_rx) begin
	if ((rx_wdog_clk_div == 10'd1023)) begin
		rx_wdog_clk_div <= 1'd0;
		rx_wdog_clk_toggle <= (~rx_wdog_clk_toggle);
	end else begin
		rx_wdog_clk_div <= (rx_wdog_clk_div + 1'd1);
	end
	if ((liteethphyrgmiirx_source_valid & liteethphyrgmiirx_source_last)) begin
		rx_wdog_frame_toggle <= (~rx_wdog_frame_toggle);
	end
	liteethphyrgmiirx_rx_ctl_d <= liteethphyrgmiirx_rx_ctl;
	liteethphyrgmiirx_source_valid <= liteethphyrgmiirx_rx_ctl;
	liteethphyrgmiirx_source_payload_data <= liteethphyrgmiirx_rx_data;
	rxdatapath_liteethmacpreamblechecker_state <= rxdatapath_liteethmacpreamblechecker_next_state;
	if (core_pulsesynchronizer0_i) begin
		core_pulsesynchronizer0_toggle_i <= (~core_pulsesynchronizer0_toggle_i);
	end
	if (core_liteethmaccrc32checker_crc_ce) begin
		core_liteethmaccrc32checker_crc_reg <= core_liteethmaccrc32checker_crc_crc_next;
	end
	if (core_liteethmaccrc32checker_crc_reset) begin
		core_liteethmaccrc32checker_crc_reg <= 32'd4294967295;
	end
	if (((core_liteethmaccrc32checker_fifo_level_we & core_liteethmaccrc32checker_fifo_level_writable) & (~core_liteethmaccrc32checker_fifo_replace))) begin
		if ((core_liteethmaccrc32checker_fifo_produce == 3'd4)) begin
			core_liteethmaccrc32checker_fifo_produce <= 1'd0;
		end else begin
			core_liteethmaccrc32checker_fifo_produce <= (core_liteethmaccrc32checker_fifo_produce + 1'd1);
		end
	end
	if (core_liteethmaccrc32checker_fifo_do_read) begin
		if ((core_liteethmaccrc32checker_fifo_consume == 3'd4)) begin
			core_liteethmaccrc32checker_fifo_consume <= 1'd0;
		end else begin
			core_liteethmaccrc32checker_fifo_consume <= (core_liteethmaccrc32checker_fifo_consume + 1'd1);
		end
	end
	if (((core_liteethmaccrc32checker_fifo_level_we & core_liteethmaccrc32checker_fifo_level_writable) & (~core_liteethmaccrc32checker_fifo_replace))) begin
		if ((~core_liteethmaccrc32checker_fifo_do_read)) begin
			core_liteethmaccrc32checker_fifo_level <= (core_liteethmaccrc32checker_fifo_level + 1'd1);
		end
	end else begin
		if (core_liteethmaccrc32checker_fifo_do_read) begin
			core_liteethmaccrc32checker_fifo_level <= (core_liteethmaccrc32checker_fifo_level - 1'd1);
		end
	end
	if (core_liteethmaccrc32checker_fifo_reset) begin
		core_liteethmaccrc32checker_fifo_level <= 3'd0;
		core_liteethmaccrc32checker_fifo_produce <= 3'd0;
		core_liteethmaccrc32checker_fifo_consume <= 3'd0;
	end
	rxdatapath_bufferizeendpoints_state <= rxdatapath_bufferizeendpoints_next_state;
	if (core_liteethmaccrc32checker_last_be_liteethmac_next_value_ce0) begin
		core_liteethmaccrc32checker_last_be <= core_liteethmaccrc32checker_last_be_liteethmac_next_value0;
	end
	if (core_liteethmaccrc32checker_crc_error1_liteethmac_next_value_ce1) begin
		core_liteethmaccrc32checker_crc_error1 <= core_liteethmaccrc32checker_crc_error1_liteethmac_next_value1;
	end
	if (((~core_bufferizeendpoints_pipe_valid_source_valid) | core_bufferizeendpoints_pipe_valid_source_ready)) begin
		core_bufferizeendpoints_pipe_valid_source_valid <= core_bufferizeendpoints_pipe_valid_sink_valid;
		core_bufferizeendpoints_pipe_valid_source_first <= core_bufferizeendpoints_pipe_valid_sink_first;
		core_bufferizeendpoints_pipe_valid_source_last <= core_bufferizeendpoints_pipe_valid_sink_last;
		core_bufferizeendpoints_pipe_valid_source_payload_data <= core_bufferizeendpoints_pipe_valid_sink_payload_data;
		core_bufferizeendpoints_pipe_valid_source_payload_last_be <= core_bufferizeendpoints_pipe_valid_sink_payload_last_be;
		core_bufferizeendpoints_pipe_valid_source_payload_error <= core_bufferizeendpoints_pipe_valid_sink_payload_error;
	end
	if (core_pulsesynchronizer1_i) begin
		core_pulsesynchronizer1_toggle_i <= (~core_pulsesynchronizer1_toggle_i);
	end
	if (core_rx_converter_converter_source_ready) begin
		core_rx_converter_converter_strobe_all <= 1'd0;
	end
	if (core_rx_converter_converter_load_part) begin
		if (((core_rx_converter_converter_demux == 2'd3) | core_rx_converter_converter_sink_last)) begin
			core_rx_converter_converter_demux <= 1'd0;
			core_rx_converter_converter_strobe_all <= 1'd1;
		end else begin
			core_rx_converter_converter_demux <= (core_rx_converter_converter_demux + 1'd1);
		end
	end
	if ((core_rx_converter_converter_source_valid & core_rx_converter_converter_source_ready)) begin
		if ((core_rx_converter_converter_sink_valid & core_rx_converter_converter_sink_ready)) begin
			core_rx_converter_converter_source_first <= core_rx_converter_converter_sink_first;
			core_rx_converter_converter_source_last <= core_rx_converter_converter_sink_last;
		end else begin
			core_rx_converter_converter_source_first <= 1'd0;
			core_rx_converter_converter_source_last <= 1'd0;
		end
	end else begin
		if ((core_rx_converter_converter_sink_valid & core_rx_converter_converter_sink_ready)) begin
			core_rx_converter_converter_source_first <= (core_rx_converter_converter_sink_first | core_rx_converter_converter_source_first);
			core_rx_converter_converter_source_last <= (core_rx_converter_converter_sink_last | core_rx_converter_converter_source_last);
		end
	end
	if (core_rx_converter_converter_load_part) begin
		case (core_rx_converter_converter_demux)
			1'd0: begin
				core_rx_converter_converter_source_payload_data[9:0] <= core_rx_converter_converter_sink_payload_data;
			end
			1'd1: begin
				core_rx_converter_converter_source_payload_data[19:10] <= core_rx_converter_converter_sink_payload_data;
			end
			2'd2: begin
				core_rx_converter_converter_source_payload_data[29:20] <= core_rx_converter_converter_sink_payload_data;
			end
			2'd3: begin
				core_rx_converter_converter_source_payload_data[39:30] <= core_rx_converter_converter_sink_payload_data;
			end
		endcase
	end
	if (core_rx_converter_converter_load_part) begin
		core_rx_converter_converter_source_payload_valid_token_count <= (core_rx_converter_converter_demux + 1'd1);
	end
	core_rx_cdc_cdc_produce_q_binary <= core_rx_cdc_cdc_produce_q_next_binary;
	core_rx_cdc_cdc_produce_q <= core_rx_cdc_cdc_produce_q_next;
	if (eth_rx_rst) begin
		liteethphyrgmiirx_source_valid <= 1'd0;
		liteethphyrgmiirx_source_payload_data <= 8'd0;
		liteethphyrgmiirx_rx_ctl_d <= 1'd0;
		core_liteethmaccrc32checker_crc_reg <= 32'd4294967295;
		core_liteethmaccrc32checker_fifo_level <= 3'd0;
		core_liteethmaccrc32checker_fifo_produce <= 3'd0;
		core_liteethmaccrc32checker_fifo_consume <= 3'd0;
		core_liteethmaccrc32checker_last_be <= 1'd0;
		core_liteethmaccrc32checker_crc_error1 <= 1'd0;
		core_bufferizeendpoints_pipe_valid_source_valid <= 1'd0;
		core_bufferizeendpoints_pipe_valid_source_payload_data <= 8'd0;
		core_bufferizeendpoints_pipe_valid_source_payload_last_be <= 1'd0;
		core_bufferizeendpoints_pipe_valid_source_payload_error <= 1'd0;
		core_rx_converter_converter_source_payload_data <= 40'd0;
		core_rx_converter_converter_source_payload_valid_token_count <= 3'd0;
		core_rx_converter_converter_demux <= 2'd0;
		core_rx_converter_converter_strobe_all <= 1'd0;
		core_rx_cdc_cdc_produce_q <= 6'd0;
		core_rx_cdc_cdc_produce_q_binary <= 6'd0;
		rx_wdog_clk_div <= 10'd0;
		rx_wdog_clk_toggle <= 1'd0;
		rx_wdog_frame_toggle <= 1'd0;
		rxdatapath_liteethmacpreamblechecker_state <= 1'd0;
		rxdatapath_bufferizeendpoints_state <= 2'd0;
	end
	multiregimpl6_i0 <= core_rx_cdc_cdc_consume_q;
	multiregimpl6_i1 <= multiregimpl6_i0;
end

always @(posedge eth_tx_clk) begin
	core_tx_cdc_cdc_consume_q_binary <= core_tx_cdc_cdc_consume_q_next_binary;
	core_tx_cdc_cdc_consume_q <= core_tx_cdc_cdc_consume_q_next;
	if ((core_tx_converter_converter_source_valid & core_tx_converter_converter_source_ready)) begin
		if (core_tx_converter_converter_last) begin
			core_tx_converter_converter_mux <= 1'd0;
		end else begin
			core_tx_converter_converter_mux <= (core_tx_converter_converter_mux + 1'd1);
		end
	end
	txdatapath_liteethmactxlastbe_state <= txdatapath_liteethmactxlastbe_next_state;
	txdatapath_liteethmacpaddinginserter_state <= txdatapath_liteethmacpaddinginserter_next_state;
	if (core_tx_padding_counter_liteethmac_clockdomainsrenamer0_next_value_ce) begin
		core_tx_padding_counter <= core_tx_padding_counter_liteethmac_clockdomainsrenamer0_next_value;
	end
	if (core_tx_crc_fsm_is_ongoing) begin
		core_tx_crc_cnt <= 2'd3;
	end else begin
		if ((core_tx_crc_sync_is_ongoing & (~core_tx_crc_cnt_done))) begin
			core_tx_crc_cnt <= (core_tx_crc_cnt - core_tx_crc_source_ready);
		end
	end
	if (core_tx_crc_ce) begin
		core_tx_crc_reg <= core_tx_crc_crc_next;
	end
	if (core_tx_crc_reset) begin
		core_tx_crc_reg <= 32'd4294967295;
	end
	txdatapath_bufferizeendpoints_state <= txdatapath_bufferizeendpoints_next_state;
	if (core_tx_crc_crc_packet_liteethmac_clockdomainsrenamer1_next_value_ce0) begin
		core_tx_crc_crc_packet <= core_tx_crc_crc_packet_liteethmac_clockdomainsrenamer1_next_value0;
	end
	if (core_tx_crc_last_be_liteethmac_clockdomainsrenamer1_next_value_ce1) begin
		core_tx_crc_last_be <= core_tx_crc_last_be_liteethmac_clockdomainsrenamer1_next_value1;
	end
	if (((~core_tx_crc_pipe_valid_source_valid) | core_tx_crc_pipe_valid_source_ready)) begin
		core_tx_crc_pipe_valid_source_valid <= core_tx_crc_pipe_valid_sink_valid;
		core_tx_crc_pipe_valid_source_first <= core_tx_crc_pipe_valid_sink_first;
		core_tx_crc_pipe_valid_source_last <= core_tx_crc_pipe_valid_sink_last;
		core_tx_crc_pipe_valid_source_payload_data <= core_tx_crc_pipe_valid_sink_payload_data;
		core_tx_crc_pipe_valid_source_payload_last_be <= core_tx_crc_pipe_valid_sink_payload_last_be;
		core_tx_crc_pipe_valid_source_payload_error <= core_tx_crc_pipe_valid_sink_payload_error;
	end
	txdatapath_liteethmacpreambleinserter_state <= txdatapath_liteethmacpreambleinserter_next_state;
	if (core_tx_preamble_count_liteethmac_clockdomainsrenamer2_next_value_ce) begin
		core_tx_preamble_count <= core_tx_preamble_count_liteethmac_clockdomainsrenamer2_next_value;
	end
	txdatapath_liteethmacgap_state <= txdatapath_liteethmacgap_next_state;
	if (core_tx_gap_counter_liteethmac_clockdomainsrenamer3_next_value_ce) begin
		core_tx_gap_counter <= core_tx_gap_counter_liteethmac_clockdomainsrenamer3_next_value;
	end
	if (eth_tx_rst) begin
		core_tx_cdc_cdc_consume_q <= 6'd0;
		core_tx_cdc_cdc_consume_q_binary <= 6'd0;
		core_tx_converter_converter_mux <= 2'd0;
		core_tx_padding_counter <= 16'd0;
		core_tx_crc_reg <= 32'd4294967295;
		core_tx_crc_cnt <= 2'd3;
		core_tx_crc_pipe_valid_source_valid <= 1'd0;
		core_tx_crc_pipe_valid_source_payload_data <= 8'd0;
		core_tx_crc_pipe_valid_source_payload_last_be <= 1'd0;
		core_tx_crc_pipe_valid_source_payload_error <= 1'd0;
		txdatapath_liteethmactxlastbe_state <= 1'd0;
		txdatapath_liteethmacpaddinginserter_state <= 1'd0;
		txdatapath_bufferizeendpoints_state <= 2'd0;
		txdatapath_liteethmacpreambleinserter_state <= 2'd0;
		txdatapath_liteethmacgap_state <= 1'd0;
	end
	multiregimpl1_i0 <= core_tx_cdc_cdc_produce_q;
	multiregimpl1_i1 <= multiregimpl1_i0;
end

always @(posedge sys_clk) begin
	div <= (div + 1'd1);
	if (rx_wdog_mask) begin
		rx_wdog_clk_s1 <= rx_wdog_clk_toggle;
		rx_wdog_clk_s2 <= rx_wdog_clk_toggle;
		rx_wdog_frame_s1 <= rx_wdog_frame_toggle;
		rx_wdog_frame_s2 <= rx_wdog_frame_toggle;
	end else begin
		rx_wdog_clk_s1 <= rx_wdog_clk_toggle;
		rx_wdog_clk_s2 <= rx_wdog_clk_s1;
		rx_wdog_frame_s1 <= rx_wdog_frame_toggle;
		rx_wdog_frame_s2 <= rx_wdog_frame_s1;
	end
	if ((rx_wdog_clk_edge & (~rx_wdog_mask))) begin
		rx_clk_edges_status <= (rx_clk_edges_status + 1'd1);
	end
	if ((rx_wdog_frame_edge & (~rx_wdog_mask))) begin
		rx_frames_status <= (rx_frames_status + 1'd1);
	end
	rx_wdog_arm_d <= rx_wdog_armed;
	if ((((rx_wdog_kill | rx_wdog_phy) | rx_wdog_kill_start) | rx_wdog_phy_start)) begin
		rx_wdog_mask_tail <= 6'd63;
	end else begin
		if ((rx_wdog_mask_tail != 1'd0)) begin
			rx_wdog_mask_tail <= (rx_wdog_mask_tail - 1'd1);
		end
	end
	if (rx_wdog_kill_start) begin
		rx_wdog_kill <= 1'd1;
		rx_wdog_kill_ctr <= 8'd255;
	end else begin
		if (rx_wdog_kill) begin
			if ((rx_wdog_kill_ctr != 1'd0)) begin
				rx_wdog_kill_ctr <= (rx_wdog_kill_ctr - 1'd1);
			end else begin
				rx_wdog_kill <= 1'd0;
			end
		end
	end
	if (rx_wdog_phy_start) begin
		rx_wdog_phy <= 1'd1;
		rx_wdog_phy_ctr <= 21'd1999999;
	end else begin
		if (rx_wdog_phy) begin
			if ((rx_wdog_phy_ctr != 1'd0)) begin
				rx_wdog_phy_ctr <= (rx_wdog_phy_ctr - 1'd1);
			end else begin
				rx_wdog_phy <= 1'd0;
			end
		end
	end
	if ((~rx_wdog_armed)) begin
		rx_wdog_rxc_ctr <= 29'd450000000;
	end else begin
		if ((rx_wdog_clk_edge & (~rx_wdog_mask))) begin
			rx_wdog_rxc_ctr <= 29'd450000000;
		end else begin
			if ((rx_wdog_rxc_ctr != 1'd0)) begin
				rx_wdog_rxc_ctr <= (rx_wdog_rxc_ctr - 1'd1);
			end
		end
	end
	if ((~rx_wdog_armed)) begin
		rx_wdog_seen <= 1'd0;
		rx_wdog_quiet <= 1'd0;
		rx_wdog_consec <= 1'd0;
		rx_wdog_idle_ctr <= 29'd450000000;
		rx_wdog_kill <= 1'd0;
		rx_wdog_kill_ctr <= 1'd0;
		rx_wdog_phy <= 1'd0;
		rx_wdog_phy_ctr <= 1'd0;
	end else begin
		if (rx_wdog_arm_rise) begin
			rx_wdog_seen <= 1'd0;
			rx_wdog_quiet <= 1'd0;
			rx_wdog_consec <= 1'd0;
			rx_wdog_idle_ctr <= 29'd450000000;
		end else begin
			if ((rx_wdog_frame_edge & (~rx_wdog_mask))) begin
				rx_wdog_seen <= 1'd1;
				rx_wdog_quiet <= 1'd0;
				rx_wdog_consec <= 1'd0;
				rx_wdog_idle_ctr <= 29'd450000000;
			end else begin
				if (rx_wdog_fire_s2) begin
					rx_wdog_fires_status[31:16] <= (rx_wdog_fires_status[31:16] + 1'd1);
					if ((rx_wdog_consec == 1'd1)) begin
						rx_wdog_quiet <= 1'd1;
					end
					rx_wdog_consec <= (rx_wdog_consec + 1'd1);
					rx_wdog_idle_ctr <= 29'd450000000;
				end else begin
					if ((rx_wdog_fire_s1 | rx_wdog_fire_s1b)) begin
						rx_wdog_fires_status[15:0] <= (rx_wdog_fires_status[15:0] + 1'd1);
						rx_wdog_consec <= 1'd1;
						rx_wdog_idle_ctr <= 29'd450000000;
					end else begin
						if ((rx_wdog_idle_ctr != 1'd0)) begin
							rx_wdog_idle_ctr <= (rx_wdog_idle_ctr - 1'd1);
						end
					end
				end
			end
		end
	end
	int_htrans <= {int_start, 1'd0};
	case (r_state)
		1'd0: begin
			r_hready <= (~(exts_hsel & exts_htrans[1]));
			int_hsel <= 1'd0;
			int_haddr <= exts_haddr;
			int_hburst <= exts_hburst;
			int_hprot <= exts_hprot;
			int_hsize <= exts_hsize;
			int_hwrite <= exts_hwrite;
			if ((exts_hsel & exts_htrans[1])) begin
				int_hsel <= 1'd1;
				r_state <= 1'd1;
			end
		end
		1'd1: begin
			r_hready <= 1'd0;
			int_hwdata <= exts_hwdata;
			r_state <= 2'd2;
		end
		2'd2: begin
			if (int_hreadyin) begin
				r_hready <= 1'd1;
				r_hrdata <= int_hrdata;
				r_hresp <= int_hresp;
				r_state <= 1'd0;
			end else begin
				r_hready <= 1'd0;
			end
		end
	endcase
	pll_lock_status_re <= csr_bank_mdio_sel_pll_lock_re;
	if (crg_counter_ce) begin
		crg_counter <= (crg_counter + 1'd1);
	end
	core_tx_cdc_cdc_produce_q_binary <= core_tx_cdc_cdc_produce_q_next_binary;
	core_tx_cdc_cdc_produce_q <= core_tx_cdc_cdc_produce_q_next;
	if (core_pulsesynchronizer0_o) begin
		core_preamble_errors_status <= (core_preamble_errors_status + 1'd1);
	end
	if (core_pulsesynchronizer1_o) begin
		core_crc_errors_status <= (core_crc_errors_status + 1'd1);
	end
	core_pulsesynchronizer0_toggle_o_r <= core_pulsesynchronizer0_toggle_o;
	core_pulsesynchronizer1_toggle_o_r <= core_pulsesynchronizer1_toggle_o;
	core_rx_cdc_cdc_consume_q_binary <= core_rx_cdc_cdc_consume_q_next_binary;
	core_rx_cdc_cdc_consume_q <= core_rx_cdc_cdc_consume_q_next;
	if (((wishbone_interface_writer_stat_fifo_level_we & wishbone_interface_writer_stat_fifo_level_writable) & (~wishbone_interface_writer_stat_fifo_replace))) begin
		wishbone_interface_writer_stat_fifo_produce <= (wishbone_interface_writer_stat_fifo_produce + 1'd1);
	end
	if (wishbone_interface_writer_stat_fifo_do_read) begin
		wishbone_interface_writer_stat_fifo_consume <= (wishbone_interface_writer_stat_fifo_consume + 1'd1);
	end
	if (((wishbone_interface_writer_stat_fifo_level_we & wishbone_interface_writer_stat_fifo_level_writable) & (~wishbone_interface_writer_stat_fifo_replace))) begin
		if ((~wishbone_interface_writer_stat_fifo_do_read)) begin
			wishbone_interface_writer_stat_fifo_level <= (wishbone_interface_writer_stat_fifo_level + 1'd1);
		end
	end else begin
		if (wishbone_interface_writer_stat_fifo_do_read) begin
			wishbone_interface_writer_stat_fifo_level <= (wishbone_interface_writer_stat_fifo_level - 1'd1);
		end
	end
	liteethmacsramwriter_state <= liteethmacsramwriter_next_state;
	if (wishbone_interface_writer_length_liteethmac_liteethmacsramwriter_t_next_value_ce) begin
		wishbone_interface_writer_length <= wishbone_interface_writer_length_liteethmac_liteethmacsramwriter_t_next_value;
	end
	if (wishbone_interface_writer_errors_status_liteethmac_liteethmacsramwriter_f_next_value_ce) begin
		wishbone_interface_writer_errors_status <= wishbone_interface_writer_errors_status_liteethmac_liteethmacsramwriter_f_next_value;
	end
	if (wishbone_interface_writer_slot_liteethmac_liteethmacsramwriter_next_value_ce) begin
		wishbone_interface_writer_slot <= wishbone_interface_writer_slot_liteethmac_liteethmacsramwriter_next_value;
	end
	if (wishbone_interface_reader_done_clear) begin
		wishbone_interface_reader_done_pending <= 1'd0;
	end
	if (wishbone_interface_reader_done_trigger) begin
		wishbone_interface_reader_done_pending <= 1'd1;
	end
	if (((wishbone_interface_reader_cmd_fifo_level_we & wishbone_interface_reader_cmd_fifo_level_writable) & (~wishbone_interface_reader_cmd_fifo_replace))) begin
		wishbone_interface_reader_cmd_fifo_produce <= (wishbone_interface_reader_cmd_fifo_produce + 1'd1);
	end
	if (wishbone_interface_reader_cmd_fifo_do_read) begin
		wishbone_interface_reader_cmd_fifo_consume <= (wishbone_interface_reader_cmd_fifo_consume + 1'd1);
	end
	if (((wishbone_interface_reader_cmd_fifo_level_we & wishbone_interface_reader_cmd_fifo_level_writable) & (~wishbone_interface_reader_cmd_fifo_replace))) begin
		if ((~wishbone_interface_reader_cmd_fifo_do_read)) begin
			wishbone_interface_reader_cmd_fifo_level <= (wishbone_interface_reader_cmd_fifo_level + 1'd1);
		end
	end else begin
		if (wishbone_interface_reader_cmd_fifo_do_read) begin
			wishbone_interface_reader_cmd_fifo_level <= (wishbone_interface_reader_cmd_fifo_level - 1'd1);
		end
	end
	liteethmacsramreader_state <= liteethmacsramreader_next_state;
	if (wishbone_interface_reader_length_liteethmac_liteethmacsramreader_next_value_ce) begin
		wishbone_interface_reader_length <= wishbone_interface_reader_length_liteethmac_liteethmacsramreader_next_value;
	end
	wishbone_interface_interface0_wb_slaves_ack <= 1'd0;
	if (((wishbone_interface_interface0_wb_slaves_cyc & wishbone_interface_interface0_wb_slaves_stb) & ((~wishbone_interface_interface0_wb_slaves_ack) | wishbone_interface_sram0_adr_burst))) begin
		wishbone_interface_interface0_wb_slaves_ack <= 1'd1;
	end
	wishbone_interface_interface1_wb_slaves_ack <= 1'd0;
	if (((wishbone_interface_interface1_wb_slaves_cyc & wishbone_interface_interface1_wb_slaves_stb) & ((~wishbone_interface_interface1_wb_slaves_ack) | wishbone_interface_sram1_adr_burst))) begin
		wishbone_interface_interface1_wb_slaves_ack <= 1'd1;
	end
	wishbone_interface_interface2_wb_slaves_ack <= 1'd0;
	if (((wishbone_interface_interface2_wb_slaves_cyc & wishbone_interface_interface2_wb_slaves_stb) & ((~wishbone_interface_interface2_wb_slaves_ack) | wishbone_interface_sram2_adr_burst))) begin
		wishbone_interface_interface2_wb_slaves_ack <= 1'd1;
	end
	wishbone_interface_interface3_wb_slaves_ack <= 1'd0;
	if (((wishbone_interface_interface3_wb_slaves_cyc & wishbone_interface_interface3_wb_slaves_stb) & ((~wishbone_interface_interface3_wb_slaves_ack) | wishbone_interface_sram3_adr_burst))) begin
		wishbone_interface_interface3_wb_slaves_ack <= 1'd1;
	end
	wishbone_interface_interface4_wb_slaves_ack <= 1'd0;
	if (((wishbone_interface_interface4_wb_slaves_cyc & wishbone_interface_interface4_wb_slaves_stb) & ((~wishbone_interface_interface4_wb_slaves_ack) | wishbone_interface_sram4_adr_burst))) begin
		wishbone_interface_interface4_wb_slaves_ack <= 1'd1;
	end
	wishbone_interface_interface5_wb_slaves_ack <= 1'd0;
	if (((wishbone_interface_interface5_wb_slaves_cyc & wishbone_interface_interface5_wb_slaves_stb) & ((~wishbone_interface_interface5_wb_slaves_ack) | wishbone_interface_sram5_adr_burst))) begin
		wishbone_interface_interface5_wb_slaves_ack <= 1'd1;
	end
	wishbone_interface_interface6_wb_slaves_ack <= 1'd0;
	if (((wishbone_interface_interface6_wb_slaves_cyc & wishbone_interface_interface6_wb_slaves_stb) & ((~wishbone_interface_interface6_wb_slaves_ack) | wishbone_interface_sram6_adr_burst))) begin
		wishbone_interface_interface6_wb_slaves_ack <= 1'd1;
	end
	wishbone_interface_interface7_wb_slaves_ack <= 1'd0;
	if (((wishbone_interface_interface7_wb_slaves_cyc & wishbone_interface_interface7_wb_slaves_stb) & ((~wishbone_interface_interface7_wb_slaves_ack) | wishbone_interface_sram7_adr_burst))) begin
		wishbone_interface_interface7_wb_slaves_ack <= 1'd1;
	end
	wishbone_interface_decoder0_slave_sel_r <= wishbone_interface_decoder0_slave_sel;
	wishbone_interface_interface8_wb_slaves_ack <= 1'd0;
	if (((wishbone_interface_interface8_wb_slaves_cyc & wishbone_interface_interface8_wb_slaves_stb) & ((~wishbone_interface_interface8_wb_slaves_ack) | wishbone_interface_sram8_adr_burst))) begin
		wishbone_interface_interface8_wb_slaves_ack <= 1'd1;
	end
	wishbone_interface_interface9_wb_slaves_ack <= 1'd0;
	if (((wishbone_interface_interface9_wb_slaves_cyc & wishbone_interface_interface9_wb_slaves_stb) & ((~wishbone_interface_interface9_wb_slaves_ack) | wishbone_interface_sram9_adr_burst))) begin
		wishbone_interface_interface9_wb_slaves_ack <= 1'd1;
	end
	wishbone_interface_decoder1_slave_sel_r <= wishbone_interface_decoder1_slave_sel;
	csr_mac_dat_r <= 1'd0;
	if (csr_bank_mac_sel) begin
		case (csr_mac_adr[8:0])
			1'd0: begin
				csr_mac_dat_r <= csr_bank_mac_sel_sram_writer_slot_w;
			end
			1'd1: begin
				csr_mac_dat_r <= csr_bank_mac_sel_sram_writer_length_w;
			end
			2'd2: begin
				csr_mac_dat_r <= csr_bank_mac_sel_sram_writer_errors_w;
			end
			2'd3: begin
				csr_mac_dat_r <= csr_bank_mac_sel_sram_writer_ev_status_w;
			end
			3'd4: begin
				csr_mac_dat_r <= csr_bank_mac_sel_sram_writer_ev_pending_w;
			end
			3'd5: begin
				csr_mac_dat_r <= csr_bank_mac_sel_sram_writer_ev_enable0_w;
			end
			3'd6: begin
				csr_mac_dat_r <= wishbone_interface_reader_start_w;
			end
			3'd7: begin
				csr_mac_dat_r <= csr_bank_mac_sel_sram_reader_ready_w;
			end
			4'd8: begin
				csr_mac_dat_r <= csr_bank_mac_sel_sram_reader_level_w;
			end
			4'd9: begin
				csr_mac_dat_r <= csr_bank_mac_sel_sram_reader_slot0_w;
			end
			4'd10: begin
				csr_mac_dat_r <= csr_bank_mac_sel_sram_reader_length0_w;
			end
			4'd11: begin
				csr_mac_dat_r <= csr_bank_mac_sel_sram_reader_ev_status_w;
			end
			4'd12: begin
				csr_mac_dat_r <= csr_bank_mac_sel_sram_reader_ev_pending_w;
			end
			4'd13: begin
				csr_mac_dat_r <= csr_bank_mac_sel_sram_reader_ev_enable0_w;
			end
			4'd14: begin
				csr_mac_dat_r <= csr_bank_mac_sel_preamble_crc_w;
			end
			4'd15: begin
				csr_mac_dat_r <= csr_bank_mac_sel_rx_datapath_preamble_errors_w;
			end
			5'd16: begin
				csr_mac_dat_r <= csr_bank_mac_sel_rx_datapath_crc_errors_w;
			end
			5'd17: begin
				csr_mac_dat_r <= csr_bank_mac_sel_src_busy_w;
			end
			5'd18: begin
				csr_mac_dat_r <= csr_bank_mac_sel_src_release0_w;
			end
			5'd19: begin
				csr_mac_dat_r <= csr_bank_mac_sel_src_magic_w;
			end
			5'd20: begin
				csr_mac_dat_r <= csr_bank_mac_sel_src_ctrl0_w;
			end
		endcase
	end
	wishbone_interface_writer_slot_re <= csr_bank_mac_sel_sram_writer_slot_re;
	wishbone_interface_writer_length_re <= csr_bank_mac_sel_sram_writer_length_re;
	wishbone_interface_writer_errors_re <= csr_bank_mac_sel_sram_writer_errors_re;
	wishbone_interface_writer_write_status_re <= csr_bank_mac_sel_sram_writer_ev_status_re;
	if (csr_bank_mac_sel_sram_writer_ev_pending_re) begin
		wishbone_interface_writer_write_pending_r <= csr_bank_mac_sel_sram_writer_ev_pending_r;
	end
	wishbone_interface_writer_write_pending_re <= csr_bank_mac_sel_sram_writer_ev_pending_re;
	if (csr_bank_mac_sel_sram_writer_ev_enable0_re) begin
		wishbone_interface_writer_write_enable_storage <= csr_bank_mac_sel_sram_writer_ev_enable0_r;
	end
	wishbone_interface_writer_write_enable_re <= csr_bank_mac_sel_sram_writer_ev_enable0_re;
	wishbone_interface_reader_ready_re <= csr_bank_mac_sel_sram_reader_ready_re;
	wishbone_interface_reader_level_re <= csr_bank_mac_sel_sram_reader_level_re;
	if (csr_bank_mac_sel_sram_reader_slot0_re) begin
		wishbone_interface_reader_slot_storage <= csr_bank_mac_sel_sram_reader_slot0_r;
	end
	wishbone_interface_reader_slot_re <= csr_bank_mac_sel_sram_reader_slot0_re;
	if (csr_bank_mac_sel_sram_reader_length0_re) begin
		wishbone_interface_reader_length_storage[10:0] <= csr_bank_mac_sel_sram_reader_length0_r;
	end
	wishbone_interface_reader_length_re <= csr_bank_mac_sel_sram_reader_length0_re;
	wishbone_interface_reader_read_status_re <= csr_bank_mac_sel_sram_reader_ev_status_re;
	if (csr_bank_mac_sel_sram_reader_ev_pending_re) begin
		wishbone_interface_reader_read_pending_r <= csr_bank_mac_sel_sram_reader_ev_pending_r;
	end
	wishbone_interface_reader_read_pending_re <= csr_bank_mac_sel_sram_reader_ev_pending_re;
	if (csr_bank_mac_sel_sram_reader_ev_enable0_re) begin
		wishbone_interface_reader_read_enable_storage <= csr_bank_mac_sel_sram_reader_ev_enable0_r;
	end
	wishbone_interface_reader_read_enable_re <= csr_bank_mac_sel_sram_reader_ev_enable0_re;
	core_re <= csr_bank_mac_sel_preamble_crc_re;
	core_preamble_errors_re <= csr_bank_mac_sel_rx_datapath_preamble_errors_re;
	core_crc_errors_re <= csr_bank_mac_sel_rx_datapath_crc_errors_re;
	src_busy_re <= csr_bank_mac_sel_src_busy_re;
	if (csr_bank_mac_sel_src_release0_re) begin
		src_release_storage[7:0] <= csr_bank_mac_sel_src_release0_r;
	end
	src_release_re <= csr_bank_mac_sel_src_release0_re;
	src_magic_re <= csr_bank_mac_sel_src_magic_re;
	if (csr_bank_mac_sel_src_ctrl0_re) begin
		src_ctrl_storage <= csr_bank_mac_sel_src_ctrl0_r;
	end
	src_ctrl_re <= csr_bank_mac_sel_src_ctrl0_re;
	wishbone2csr0_state <= wishbone2csr0_next_state;
	if (csr_mac_dat_w_wishbone2csr0_next_value_ce0) begin
		csr_mac_dat_w <= csr_mac_dat_w_wishbone2csr0_next_value0;
	end
	if (csr_mac_adr_wishbone2csr0_next_value_ce1) begin
		csr_mac_adr <= csr_mac_adr_wishbone2csr0_next_value1;
	end
	if (csr_mac_re_wishbone2csr0_next_value_ce2) begin
		csr_mac_re <= csr_mac_re_wishbone2csr0_next_value2;
	end
	if (csr_mac_we_wishbone2csr0_next_value_ce3) begin
		csr_mac_we <= csr_mac_we_wishbone2csr0_next_value3;
	end
	ahb2wishbone0_state <= ahb2wishbone0_next_state;
	if (wb_mac_adr_ahb2wishbone0_next_value_ce0) begin
		wb_mac_adr <= wb_mac_adr_ahb2wishbone0_next_value0;
	end
	if (wb_mac_we_ahb2wishbone0_next_value_ce1) begin
		wb_mac_we <= wb_mac_we_ahb2wishbone0_next_value1;
	end
	if (wb_mac_sel_ahb2wishbone0_next_value_ce2) begin
		wb_mac_sel <= wb_mac_sel_ahb2wishbone0_next_value2;
	end
	if (ahbinterface0_child_rdata_ahb2wishbone0_next_value_ce3) begin
		ahbinterface0_child_rdata <= ahbinterface0_child_rdata_ahb2wishbone0_next_value3;
	end
	csr_mdio_dat_r <= 1'd0;
	if (csr_bank_mdio_sel) begin
		case (csr_mdio_adr[8:0])
			1'd0: begin
				csr_mdio_dat_r <= csr_bank_mdio_sel_reset0_w;
			end
			1'd1: begin
				csr_mdio_dat_r <= csr_bank_mdio_sel_w0_w;
			end
			2'd2: begin
				csr_mdio_dat_r <= csr_bank_mdio_sel_r_w;
			end
			2'd3: begin
				csr_mdio_dat_r <= csr_bank_mdio_sel_pll_lock_w;
			end
			3'd4: begin
				csr_mdio_dat_r <= csr_bank_mdio_sel_rx_wdog_ctrl0_w;
			end
			3'd5: begin
				csr_mdio_dat_r <= csr_bank_mdio_sel_rx_clk_edges_w;
			end
			3'd6: begin
				csr_mdio_dat_r <= csr_bank_mdio_sel_rx_frames_w;
			end
			3'd7: begin
				csr_mdio_dat_r <= csr_bank_mdio_sel_rx_wdog_fires_w;
			end
			4'd8: begin
				csr_mdio_dat_r <= csr_bank_mdio_sel_rx_lat0_hdr_w;
			end
			4'd9: begin
				csr_mdio_dat_r <= csr_bank_mdio_sel_rx_lat0_wr_w;
			end
			4'd10: begin
				csr_mdio_dat_r <= csr_bank_mdio_sel_rx_lat0_ptr_w;
			end
			4'd11: begin
				csr_mdio_dat_r <= csr_bank_mdio_sel_rx_lat0_err_w;
			end
			4'd12: begin
				csr_mdio_dat_r <= csr_bank_mdio_sel_rx_lat1_hdr_w;
			end
			4'd13: begin
				csr_mdio_dat_r <= csr_bank_mdio_sel_rx_lat1_wr_w;
			end
			4'd14: begin
				csr_mdio_dat_r <= csr_bank_mdio_sel_rx_lat1_ptr_w;
			end
			4'd15: begin
				csr_mdio_dat_r <= csr_bank_mdio_sel_rx_lat1_err_w;
			end
		endcase
	end
	if (csr_bank_mdio_sel_reset0_re) begin
		crg_reset_storage <= csr_bank_mdio_sel_reset0_r;
	end
	crg_reset_re <= csr_bank_mdio_sel_reset0_re;
	if (csr_bank_mdio_sel_w0_re) begin
		_w_storage[2:0] <= csr_bank_mdio_sel_w0_r;
	end
	_w_re <= csr_bank_mdio_sel_w0_re;
	_r_re <= csr_bank_mdio_sel_r_re;
	if (csr_bank_mdio_sel_rx_wdog_ctrl0_re) begin
		rx_wdog_ctrl_storage[1:0] <= csr_bank_mdio_sel_rx_wdog_ctrl0_r;
	end
	rx_wdog_ctrl_re <= csr_bank_mdio_sel_rx_wdog_ctrl0_re;
	rx_clk_edges_re <= csr_bank_mdio_sel_rx_clk_edges_re;
	rx_frames_re <= csr_bank_mdio_sel_rx_frames_re;
	rx_wdog_fires_re <= csr_bank_mdio_sel_rx_wdog_fires_re;
	rx_lat0_hdr_re <= csr_bank_mdio_sel_rx_lat0_hdr_re;
	rx_lat0_wr_re <= csr_bank_mdio_sel_rx_lat0_wr_re;
	rx_lat0_ptr_re <= csr_bank_mdio_sel_rx_lat0_ptr_re;
	rx_lat0_err_re <= csr_bank_mdio_sel_rx_lat0_err_re;
	rx_lat1_hdr_re <= csr_bank_mdio_sel_rx_lat1_hdr_re;
	rx_lat1_wr_re <= csr_bank_mdio_sel_rx_lat1_wr_re;
	rx_lat1_ptr_re <= csr_bank_mdio_sel_rx_lat1_ptr_re;
	rx_lat1_err_re <= csr_bank_mdio_sel_rx_lat1_err_re;
	wishbone2csr1_state <= wishbone2csr1_next_state;
	if (csr_mdio_dat_w_wishbone2csr1_next_value_ce0) begin
		csr_mdio_dat_w <= csr_mdio_dat_w_wishbone2csr1_next_value0;
	end
	if (csr_mdio_adr_wishbone2csr1_next_value_ce1) begin
		csr_mdio_adr <= csr_mdio_adr_wishbone2csr1_next_value1;
	end
	if (csr_mdio_re_wishbone2csr1_next_value_ce2) begin
		csr_mdio_re <= csr_mdio_re_wishbone2csr1_next_value2;
	end
	if (csr_mdio_we_wishbone2csr1_next_value_ce3) begin
		csr_mdio_we <= csr_mdio_we_wishbone2csr1_next_value3;
	end
	ahb2wishbone1_state <= ahb2wishbone1_next_state;
	if (wb_mdio_adr_ahb2wishbone1_next_value_ce0) begin
		wb_mdio_adr <= wb_mdio_adr_ahb2wishbone1_next_value0;
	end
	if (wb_mdio_we_ahb2wishbone1_next_value_ce1) begin
		wb_mdio_we <= wb_mdio_we_ahb2wishbone1_next_value1;
	end
	if (wb_mdio_sel_ahb2wishbone1_next_value_ce2) begin
		wb_mdio_sel <= wb_mdio_sel_ahb2wishbone1_next_value2;
	end
	if (ahbinterface1_child_rdata_ahb2wishbone1_next_value_ce3) begin
		ahbinterface1_child_rdata <= ahbinterface1_child_rdata_ahb2wishbone1_next_value3;
	end
	ahb2wishbone2_state <= ahb2wishbone2_next_state;
	if (wb_buf_adr_ahb2wishbone2_next_value_ce0) begin
		wb_buf_adr <= wb_buf_adr_ahb2wishbone2_next_value0;
	end
	if (wb_buf_we_ahb2wishbone2_next_value_ce1) begin
		wb_buf_we <= wb_buf_we_ahb2wishbone2_next_value1;
	end
	if (wb_buf_sel_ahb2wishbone2_next_value_ce2) begin
		wb_buf_sel <= wb_buf_sel_ahb2wishbone2_next_value2;
	end
	if (ahbinterface2_child_rdata_ahb2wishbone2_next_value_ce3) begin
		ahbinterface2_child_rdata <= ahbinterface2_child_rdata_ahb2wishbone2_next_value3;
	end
	if (rx_cdc_flush) begin
		core_rx_cdc_cdc_consume_q <= 6'd0;
		core_rx_cdc_cdc_consume_q_binary <= 6'd0;
	end
	if (sys_rst) begin
		div <= 2'd0;
		pll_lock_status_re <= 1'd0;
		crg_reset_storage <= 1'd0;
		crg_reset_re <= 1'd0;
		crg_counter <= 9'd0;
		_w_storage <= 3'd0;
		_w_re <= 1'd0;
		_r_re <= 1'd0;
		core_re <= 1'd0;
		core_tx_cdc_cdc_produce_q <= 6'd0;
		core_tx_cdc_cdc_produce_q_binary <= 6'd0;
		core_preamble_errors_status <= 32'd0;
		core_preamble_errors_re <= 1'd0;
		core_crc_errors_status <= 32'd0;
		core_crc_errors_re <= 1'd0;
		core_rx_cdc_cdc_consume_q <= 6'd0;
		core_rx_cdc_cdc_consume_q_binary <= 6'd0;
		wishbone_interface_writer_slot_re <= 1'd0;
		wishbone_interface_writer_length_re <= 1'd0;
		wishbone_interface_writer_errors_status <= 32'd0;
		wishbone_interface_writer_errors_re <= 1'd0;
		wishbone_interface_writer_write_status_re <= 1'd0;
		wishbone_interface_writer_write_pending_re <= 1'd0;
		wishbone_interface_writer_write_pending_r <= 1'd0;
		wishbone_interface_writer_write_enable_storage <= 1'd0;
		wishbone_interface_writer_write_enable_re <= 1'd0;
		wishbone_interface_writer_slot <= 3'd0;
		wishbone_interface_writer_length <= 11'd0;
		wishbone_interface_writer_stat_fifo_level <= 4'd0;
		wishbone_interface_writer_stat_fifo_produce <= 3'd0;
		wishbone_interface_writer_stat_fifo_consume <= 3'd0;
		wishbone_interface_reader_ready_re <= 1'd0;
		wishbone_interface_reader_level_re <= 1'd0;
		wishbone_interface_reader_slot_re <= 1'd0;
		wishbone_interface_reader_length_re <= 1'd0;
		wishbone_interface_reader_done_pending <= 1'd0;
		wishbone_interface_reader_read_status_re <= 1'd0;
		wishbone_interface_reader_read_pending_re <= 1'd0;
		wishbone_interface_reader_read_pending_r <= 1'd0;
		wishbone_interface_reader_read_enable_storage <= 1'd0;
		wishbone_interface_reader_read_enable_re <= 1'd0;
		wishbone_interface_reader_length <= 11'd0;
		wishbone_interface_reader_cmd_fifo_level <= 2'd0;
		wishbone_interface_reader_cmd_fifo_produce <= 1'd0;
		wishbone_interface_reader_cmd_fifo_consume <= 1'd0;
		wishbone_interface_interface0_wb_slaves_ack <= 1'd0;
		wishbone_interface_interface1_wb_slaves_ack <= 1'd0;
		wishbone_interface_interface2_wb_slaves_ack <= 1'd0;
		wishbone_interface_interface3_wb_slaves_ack <= 1'd0;
		wishbone_interface_interface4_wb_slaves_ack <= 1'd0;
		wishbone_interface_interface5_wb_slaves_ack <= 1'd0;
		wishbone_interface_interface6_wb_slaves_ack <= 1'd0;
		wishbone_interface_interface7_wb_slaves_ack <= 1'd0;
		wishbone_interface_decoder0_slave_sel_r <= 8'd0;
		wishbone_interface_interface8_wb_slaves_ack <= 1'd0;
		wishbone_interface_interface9_wb_slaves_ack <= 1'd0;
		wishbone_interface_decoder1_slave_sel_r <= 2'd0;
		rx_wdog_ctrl_storage <= 2'd0;
		rx_wdog_ctrl_re <= 1'd0;
		rx_clk_edges_status <= 32'd0;
		rx_clk_edges_re <= 1'd0;
		rx_frames_status <= 32'd0;
		rx_frames_re <= 1'd0;
		rx_wdog_fires_status <= 32'd0;
		rx_wdog_fires_re <= 1'd0;
		rx_lat0_hdr_re <= 1'd0;
		rx_lat0_wr_re <= 1'd0;
		rx_lat0_ptr_re <= 1'd0;
		rx_lat0_err_re <= 1'd0;
		rx_lat1_hdr_re <= 1'd0;
		rx_lat1_wr_re <= 1'd0;
		rx_lat1_ptr_re <= 1'd0;
		rx_lat1_err_re <= 1'd0;
		src_busy_re <= 1'd0;
		src_release_storage <= 8'd0;
		src_release_re <= 1'd0;
		src_magic_re <= 1'd0;
		src_ctrl_storage <= 1'd0;
		src_ctrl_re <= 1'd0;
		rx_wdog_clk_s1 <= 1'd0;
		rx_wdog_clk_s2 <= 1'd0;
		rx_wdog_frame_s1 <= 1'd0;
		rx_wdog_frame_s2 <= 1'd0;
		rx_wdog_mask_tail <= 6'd0;
		rx_wdog_arm_d <= 1'd0;
		rx_wdog_seen <= 1'd0;
		rx_wdog_quiet <= 1'd0;
		rx_wdog_consec <= 3'd0;
		rx_wdog_idle_ctr <= 29'd0;
		rx_wdog_rxc_ctr <= 29'd0;
		rx_wdog_kill <= 1'd0;
		rx_wdog_kill_ctr <= 9'd0;
		rx_wdog_phy <= 1'd0;
		rx_wdog_phy_ctr <= 21'd0;
		int_haddr <= 32'd0;
		int_hburst <= 3'd0;
		int_hprot <= 4'd0;
		int_hsel <= 1'd0;
		int_hsize <= 3'd0;
		int_htrans <= 2'd0;
		int_hwdata <= 32'd0;
		int_hwrite <= 1'd0;
		ahbinterface0_child_rdata <= 32'd0;
		ahbinterface1_child_rdata <= 32'd0;
		ahbinterface2_child_rdata <= 32'd0;
		csr_mac_re <= 1'd0;
		csr_mac_we <= 1'd0;
		wb_mac_we <= 1'd0;
		csr_mdio_re <= 1'd0;
		csr_mdio_we <= 1'd0;
		wb_mdio_we <= 1'd0;
		wb_buf_we <= 1'd0;
		r_state <= 2'd0;
		r_hready <= 1'd1;
		r_hrdata <= 32'd0;
		r_hresp <= 1'd0;
		liteethmacsramwriter_state <= 3'd0;
		liteethmacsramreader_state <= 2'd0;
		wishbone2csr0_state <= 2'd0;
		ahb2wishbone0_state <= 1'd0;
		wishbone2csr1_state <= 2'd0;
		ahb2wishbone1_state <= 1'd0;
		ahb2wishbone2_state <= 1'd0;
	end
	multiregimpl0_i0 <= data_r;
	multiregimpl0_i1 <= multiregimpl0_i0;
	multiregimpl2_i0 <= core_tx_cdc_cdc_consume_q;
	multiregimpl2_i1 <= multiregimpl2_i0;
	multiregimpl3_i0 <= core_pulsesynchronizer0_toggle_i;
	multiregimpl3_i1 <= multiregimpl3_i0;
	multiregimpl4_i0 <= core_pulsesynchronizer1_toggle_i;
	multiregimpl4_i1 <= multiregimpl4_i0;
	multiregimpl5_i0 <= core_rx_cdc_cdc_produce_q;
	multiregimpl5_i1 <= multiregimpl5_i0;
end

Gowin_PLL_ETH125 Gowin_PLL_ETH125(
	.clkin(hclk),
	.enclk0(1'd1),
	.init_clk(hclk),
	.clkout0(tx_clk_125),
	.lock(pll_lock)
);

assign clock_pads_tx = tx_clk_125;

IODELAY #(
	.ADAPT_EN("FALSE"),
	.C_STATIC_DLY(1'd0),
	.DYN_DLY_EN("FALSE")
) IODELAY_1 (
	.DI(tx_tx_ctl_oddrx1f),
	.DLYSTEP(8'd0),
	.SDTAP(1'd0),
	.VALUE(1'd0),
	.DF(tx_specials0),
	.DO(pads_tx_ctl)
);

IODELAY #(
	.ADAPT_EN("FALSE"),
	.C_STATIC_DLY(1'd0),
	.DYN_DLY_EN("FALSE")
) IODELAY_2 (
	.DI(tx_tx_data_oddrx1f[0]),
	.DLYSTEP(8'd0),
	.SDTAP(1'd0),
	.VALUE(1'd0),
	.DF(tx_specials1),
	.DO(pads_tx_data[0])
);

IODELAY #(
	.ADAPT_EN("FALSE"),
	.C_STATIC_DLY(1'd0),
	.DYN_DLY_EN("FALSE")
) IODELAY_3 (
	.DI(tx_tx_data_oddrx1f[1]),
	.DLYSTEP(8'd0),
	.SDTAP(1'd0),
	.VALUE(1'd0),
	.DF(tx_specials2),
	.DO(pads_tx_data[1])
);

IODELAY #(
	.ADAPT_EN("FALSE"),
	.C_STATIC_DLY(1'd0),
	.DYN_DLY_EN("FALSE")
) IODELAY_4 (
	.DI(tx_tx_data_oddrx1f[2]),
	.DLYSTEP(8'd0),
	.SDTAP(1'd0),
	.VALUE(1'd0),
	.DF(tx_specials3),
	.DO(pads_tx_data[2])
);

IODELAY #(
	.ADAPT_EN("FALSE"),
	.C_STATIC_DLY(1'd0),
	.DYN_DLY_EN("FALSE")
) IODELAY_5 (
	.DI(tx_tx_data_oddrx1f[3]),
	.DLYSTEP(8'd0),
	.SDTAP(1'd0),
	.VALUE(1'd0),
	.DF(tx_specials4),
	.DO(pads_tx_data[3])
);

IODELAY #(
	.ADAPT_EN("FALSE"),
	.C_STATIC_DLY(8'd160),
	.DYN_DLY_EN("FALSE")
) IODELAY_6 (
	.DI(pads_rx_ctl),
	.DLYSTEP(8'd0),
	.SDTAP(1'd0),
	.VALUE(1'd0),
	.DF(liteethphyrgmiirx0),
	.DO(liteethphyrgmiirx_rx_ctl_delayf)
);

IODELAY #(
	.ADAPT_EN("FALSE"),
	.C_STATIC_DLY(8'd160),
	.DYN_DLY_EN("FALSE")
) IODELAY_7 (
	.DI(pads_rx_data[0]),
	.DLYSTEP(8'd0),
	.SDTAP(1'd0),
	.VALUE(1'd0),
	.DF(liteethphyrgmiirx1),
	.DO(liteethphyrgmiirx_rx_data_delayf[0])
);

IODELAY #(
	.ADAPT_EN("FALSE"),
	.C_STATIC_DLY(8'd160),
	.DYN_DLY_EN("FALSE")
) IODELAY_8 (
	.DI(pads_rx_data[1]),
	.DLYSTEP(8'd0),
	.SDTAP(1'd0),
	.VALUE(1'd0),
	.DF(liteethphyrgmiirx2),
	.DO(liteethphyrgmiirx_rx_data_delayf[1])
);

IODELAY #(
	.ADAPT_EN("FALSE"),
	.C_STATIC_DLY(8'd160),
	.DYN_DLY_EN("FALSE")
) IODELAY_9 (
	.DI(pads_rx_data[2]),
	.DLYSTEP(8'd0),
	.SDTAP(1'd0),
	.VALUE(1'd0),
	.DF(liteethphyrgmiirx3),
	.DO(liteethphyrgmiirx_rx_data_delayf[2])
);

IODELAY #(
	.ADAPT_EN("FALSE"),
	.C_STATIC_DLY(8'd160),
	.DYN_DLY_EN("FALSE")
) IODELAY_10 (
	.DI(pads_rx_data[3]),
	.DLYSTEP(8'd0),
	.SDTAP(1'd0),
	.VALUE(1'd0),
	.DF(liteethphyrgmiirx4),
	.DO(liteethphyrgmiirx_rx_data_delayf[3])
);

reg [41:0] storage[0:31];
reg [4:0] memadr;
reg [4:0] memadr_1;
always @(posedge sys_clk) begin
	if (core_tx_cdc_cdc_wrport_we)
		storage[core_tx_cdc_cdc_wrport_adr] <= core_tx_cdc_cdc_wrport_dat_w;
	memadr <= core_tx_cdc_cdc_wrport_adr;
end

always @(posedge eth_tx_clk) begin
	memadr_1 <= core_tx_cdc_cdc_rdport_adr;
end

assign core_tx_cdc_cdc_wrport_dat_r = storage[memadr];
assign core_tx_cdc_cdc_rdport_dat_r = storage[memadr_1];

reg [11:0] storage_1[0:4];
reg [11:0] memdat;
always @(posedge clock_pads_rx) begin
	if (core_liteethmaccrc32checker_fifo_wrport_we)
		storage_1[core_liteethmaccrc32checker_fifo_wrport_adr] <= core_liteethmaccrc32checker_fifo_wrport_dat_w;
	memdat <= storage_1[core_liteethmaccrc32checker_fifo_wrport_adr];
end

always @(posedge clock_pads_rx) begin
end

assign core_liteethmaccrc32checker_fifo_wrport_dat_r = memdat;
assign core_liteethmaccrc32checker_fifo_rdport_dat_r = storage_1[core_liteethmaccrc32checker_fifo_rdport_adr];

reg [41:0] storage_2[0:31];
reg [4:0] memadr_2;
reg [4:0] memadr_3;
always @(posedge clock_pads_rx) begin
	if (core_rx_cdc_cdc_wrport_we)
		storage_2[core_rx_cdc_cdc_wrport_adr] <= core_rx_cdc_cdc_wrport_dat_w;
	memadr_2 <= core_rx_cdc_cdc_wrport_adr;
end

always @(posedge sys_clk) begin
	memadr_3 <= core_rx_cdc_cdc_rdport_adr;
end

assign core_rx_cdc_cdc_wrport_dat_r = storage_2[memadr_2];
assign core_rx_cdc_cdc_rdport_dat_r = storage_2[memadr_3];

reg [15:0] storage_3[0:7];
reg [15:0] memdat_1;
always @(posedge sys_clk) begin
	if (wishbone_interface_writer_stat_fifo_wrport_we)
		storage_3[wishbone_interface_writer_stat_fifo_wrport_adr] <= wishbone_interface_writer_stat_fifo_wrport_dat_w;
	memdat_1 <= storage_3[wishbone_interface_writer_stat_fifo_wrport_adr];
end

always @(posedge sys_clk) begin
end

assign wishbone_interface_writer_stat_fifo_wrport_dat_r = memdat_1;
assign wishbone_interface_writer_stat_fifo_rdport_dat_r = storage_3[wishbone_interface_writer_stat_fifo_rdport_adr];

reg [31:0] mem[0:382];
reg [8:0] memadr_4;
reg [31:0] memdat_2;
always @(posedge sys_clk) begin
	if (wishbone_interface_writer_memory0_we)
		mem[wishbone_interface_writer_memory0_adr] <= wishbone_interface_writer_memory0_dat_w;
	memadr_4 <= wishbone_interface_writer_memory0_adr;
end

always @(posedge sys_clk) begin
	memdat_2 <= mem[wishbone_interface_sram0_adr];
end

assign wishbone_interface_writer_memory0_dat_r = mem[memadr_4];
assign wishbone_interface_sram0_dat_r = memdat_2;

reg [31:0] mem_1[0:382];
reg [8:0] memadr_5;
reg [31:0] memdat_3;
always @(posedge sys_clk) begin
	if (wishbone_interface_writer_memory1_we)
		mem_1[wishbone_interface_writer_memory1_adr] <= wishbone_interface_writer_memory1_dat_w;
	memadr_5 <= wishbone_interface_writer_memory1_adr;
end

always @(posedge sys_clk) begin
	memdat_3 <= mem_1[wishbone_interface_sram1_adr];
end

assign wishbone_interface_writer_memory1_dat_r = mem_1[memadr_5];
assign wishbone_interface_sram1_dat_r = memdat_3;

reg [31:0] mem_2[0:382];
reg [8:0] memadr_6;
reg [31:0] memdat_4;
always @(posedge sys_clk) begin
	if (wishbone_interface_writer_memory2_we)
		mem_2[wishbone_interface_writer_memory2_adr] <= wishbone_interface_writer_memory2_dat_w;
	memadr_6 <= wishbone_interface_writer_memory2_adr;
end

always @(posedge sys_clk) begin
	memdat_4 <= mem_2[wishbone_interface_sram2_adr];
end

assign wishbone_interface_writer_memory2_dat_r = mem_2[memadr_6];
assign wishbone_interface_sram2_dat_r = memdat_4;

reg [31:0] mem_3[0:382];
reg [8:0] memadr_7;
reg [31:0] memdat_5;
always @(posedge sys_clk) begin
	if (wishbone_interface_writer_memory3_we)
		mem_3[wishbone_interface_writer_memory3_adr] <= wishbone_interface_writer_memory3_dat_w;
	memadr_7 <= wishbone_interface_writer_memory3_adr;
end

always @(posedge sys_clk) begin
	memdat_5 <= mem_3[wishbone_interface_sram3_adr];
end

assign wishbone_interface_writer_memory3_dat_r = mem_3[memadr_7];
assign wishbone_interface_sram3_dat_r = memdat_5;

reg [31:0] mem_4[0:382];
reg [8:0] memadr_8;
reg [31:0] memdat_6;
always @(posedge sys_clk) begin
	if (wishbone_interface_writer_memory4_we)
		mem_4[wishbone_interface_writer_memory4_adr] <= wishbone_interface_writer_memory4_dat_w;
	memadr_8 <= wishbone_interface_writer_memory4_adr;
end

always @(posedge sys_clk) begin
	memdat_6 <= mem_4[wishbone_interface_sram4_adr];
end

assign wishbone_interface_writer_memory4_dat_r = mem_4[memadr_8];
assign wishbone_interface_sram4_dat_r = memdat_6;

reg [31:0] mem_5[0:382];
reg [8:0] memadr_9;
reg [31:0] memdat_7;
always @(posedge sys_clk) begin
	if (wishbone_interface_writer_memory5_we)
		mem_5[wishbone_interface_writer_memory5_adr] <= wishbone_interface_writer_memory5_dat_w;
	memadr_9 <= wishbone_interface_writer_memory5_adr;
end

always @(posedge sys_clk) begin
	memdat_7 <= mem_5[wishbone_interface_sram5_adr];
end

assign wishbone_interface_writer_memory5_dat_r = mem_5[memadr_9];
assign wishbone_interface_sram5_dat_r = memdat_7;

reg [31:0] mem_6[0:382];
reg [8:0] memadr_10;
reg [31:0] memdat_8;
always @(posedge sys_clk) begin
	if (wishbone_interface_writer_memory6_we)
		mem_6[wishbone_interface_writer_memory6_adr] <= wishbone_interface_writer_memory6_dat_w;
	memadr_10 <= wishbone_interface_writer_memory6_adr;
end

always @(posedge sys_clk) begin
	memdat_8 <= mem_6[wishbone_interface_sram6_adr];
end

assign wishbone_interface_writer_memory6_dat_r = mem_6[memadr_10];
assign wishbone_interface_sram6_dat_r = memdat_8;

reg [31:0] mem_7[0:382];
reg [8:0] memadr_11;
reg [31:0] memdat_9;
always @(posedge sys_clk) begin
	if (wishbone_interface_writer_memory7_we)
		mem_7[wishbone_interface_writer_memory7_adr] <= wishbone_interface_writer_memory7_dat_w;
	memadr_11 <= wishbone_interface_writer_memory7_adr;
end

always @(posedge sys_clk) begin
	memdat_9 <= mem_7[wishbone_interface_sram7_adr];
end

assign wishbone_interface_writer_memory7_dat_r = mem_7[memadr_11];
assign wishbone_interface_sram7_dat_r = memdat_9;

reg [13:0] storage_4[0:1];
reg [13:0] memdat_10;
always @(posedge sys_clk) begin
	if (wishbone_interface_reader_cmd_fifo_wrport_we)
		storage_4[wishbone_interface_reader_cmd_fifo_wrport_adr] <= wishbone_interface_reader_cmd_fifo_wrport_dat_w;
	memdat_10 <= storage_4[wishbone_interface_reader_cmd_fifo_wrport_adr];
end

always @(posedge sys_clk) begin
end

assign wishbone_interface_reader_cmd_fifo_wrport_dat_r = memdat_10;
assign wishbone_interface_reader_cmd_fifo_rdport_dat_r = storage_4[wishbone_interface_reader_cmd_fifo_rdport_adr];

reg [31:0] mem_8[0:382];
reg [31:0] memdat_11;
reg [8:0] memadr_12;
always @(posedge sys_clk) begin
	if (wishbone_interface_reader_memory0_re)
		memdat_11 <= mem_8[wishbone_interface_reader_memory0_adr];
end

always @(posedge sys_clk) begin
	if (wishbone_interface_sram8_we[0])
		mem_8[wishbone_interface_sram8_adr][7:0] <= wishbone_interface_sram8_dat_w[7:0];
	if (wishbone_interface_sram8_we[1])
		mem_8[wishbone_interface_sram8_adr][15:8] <= wishbone_interface_sram8_dat_w[15:8];
	if (wishbone_interface_sram8_we[2])
		mem_8[wishbone_interface_sram8_adr][23:16] <= wishbone_interface_sram8_dat_w[23:16];
	if (wishbone_interface_sram8_we[3])
		mem_8[wishbone_interface_sram8_adr][31:24] <= wishbone_interface_sram8_dat_w[31:24];
	memadr_12 <= wishbone_interface_sram8_adr;
end

assign wishbone_interface_reader_memory0_dat_r = memdat_11;
assign wishbone_interface_sram8_dat_r = mem_8[memadr_12];

reg [31:0] mem_9[0:382];
reg [31:0] memdat_12;
reg [8:0] memadr_13;
always @(posedge sys_clk) begin
	if (wishbone_interface_reader_memory1_re)
		memdat_12 <= mem_9[wishbone_interface_reader_memory1_adr];
end

always @(posedge sys_clk) begin
	if (wishbone_interface_sram9_we[0])
		mem_9[wishbone_interface_sram9_adr][7:0] <= wishbone_interface_sram9_dat_w[7:0];
	if (wishbone_interface_sram9_we[1])
		mem_9[wishbone_interface_sram9_adr][15:8] <= wishbone_interface_sram9_dat_w[15:8];
	if (wishbone_interface_sram9_we[2])
		mem_9[wishbone_interface_sram9_adr][23:16] <= wishbone_interface_sram9_dat_w[23:16];
	if (wishbone_interface_sram9_we[3])
		mem_9[wishbone_interface_sram9_adr][31:24] <= wishbone_interface_sram9_dat_w[31:24];
	memadr_13 <= wishbone_interface_sram9_adr;
end

assign wishbone_interface_reader_memory1_dat_r = memdat_12;
assign wishbone_interface_sram9_dat_r = mem_9[memadr_13];



DFFP DFFP(
	.CLK(eth_tx_clk),
	.D(1'd0),
	.PRESET(crg_reset0),
	.Q(rst10)
);

DFFP DFFP_1(
	.CLK(eth_tx_clk),
	.D(rst10),
	.PRESET(crg_reset0),
	.Q(eth_tx_rst)
);

DFFP DFFP_2(
	.CLK(clock_pads_rx),
	.D(1'd0),
	.PRESET(crg_reset0 | rx_wdog_kill | rx_cdc_release_pending),
	.Q(rst11)
);

DFFP DFFP_3(
	.CLK(clock_pads_rx),
	.D(rst11),
	.PRESET(crg_reset0 | rx_wdog_kill | rx_cdc_release_pending),
	.Q(eth_rx_rst)
);

ODDR ODDR_1(
	.CLK(eth_tx_clk),
	.D0(tx_sink_valid),
	.D1(tx_sink_valid),
	.TX(1'd0),
	.Q0(tx_tx_ctl_oddrx1f),
	.Q1(specials1)
);

ODDR ODDR_2(
	.CLK(eth_tx_clk),
	.D0(tx_sink_payload_data[0]),
	.D1(tx_sink_payload_data[4]),
	.TX(1'd0),
	.Q0(tx_tx_data_oddrx1f[0]),
	.Q1(specials2)
);

ODDR ODDR_3(
	.CLK(eth_tx_clk),
	.D0(tx_sink_payload_data[1]),
	.D1(tx_sink_payload_data[5]),
	.TX(1'd0),
	.Q0(tx_tx_data_oddrx1f[1]),
	.Q1(specials3)
);

ODDR ODDR_4(
	.CLK(eth_tx_clk),
	.D0(tx_sink_payload_data[2]),
	.D1(tx_sink_payload_data[6]),
	.TX(1'd0),
	.Q0(tx_tx_data_oddrx1f[2]),
	.Q1(specials4)
);

ODDR ODDR_5(
	.CLK(eth_tx_clk),
	.D0(tx_sink_payload_data[3]),
	.D1(tx_sink_payload_data[7]),
	.TX(1'd0),
	.Q0(tx_tx_data_oddrx1f[3]),
	.Q1(specials5)
);

IDDR IDDR(
	.CLK(clock_pads_rx),
	.D(liteethphyrgmiirx_rx_ctl_delayf),
	.Q0(liteethphyrgmiirx_rx_ctl),
	.Q1(liteethphyrgmiirx_specials)
);

IDDR IDDR_1(
	.CLK(clock_pads_rx),
	.D(liteethphyrgmiirx_rx_data_delayf[0]),
	.Q0(liteethphyrgmiirx_rx_data[0]),
	.Q1(liteethphyrgmiirx_rx_data[4])
);

IDDR IDDR_2(
	.CLK(clock_pads_rx),
	.D(liteethphyrgmiirx_rx_data_delayf[1]),
	.Q0(liteethphyrgmiirx_rx_data[1]),
	.Q1(liteethphyrgmiirx_rx_data[5])
);

IDDR IDDR_3(
	.CLK(clock_pads_rx),
	.D(liteethphyrgmiirx_rx_data_delayf[2]),
	.Q0(liteethphyrgmiirx_rx_data[2]),
	.Q1(liteethphyrgmiirx_rx_data[6])
);

IDDR IDDR_4(
	.CLK(clock_pads_rx),
	.D(liteethphyrgmiirx_rx_data_delayf[3]),
	.Q0(liteethphyrgmiirx_rx_data[3]),
	.Q1(liteethphyrgmiirx_rx_data[7])
);

IOBUF IOBUF(
	.I(data_w),
	.OEN((~data_oe)),
	.IO(MDIO),
	.O(data_r)
);

// Fire-latch debug capture: SET1 holds the first fire after each arm edge,
// SET2 the most recent fire.
reg [31:0] rx_lat0_hdr_q = 32'd0;
reg [31:0] rx_lat0_wr_q = 32'd0;
reg [31:0] rx_lat0_ptr_q = 32'd0;
reg [31:0] rx_lat0_err_q = 32'd0;
reg [31:0] rx_lat1_hdr_q = 32'd0;
reg [31:0] rx_lat1_wr_q = 32'd0;
reg [31:0] rx_lat1_ptr_q = 32'd0;
reg [31:0] rx_lat1_err_q = 32'd0;
reg rx_lat_first_done = 1'd0;
reg [15:0] rx_lat0_cnt = 16'd0;
reg [15:0] rx_lat1_cnt = 16'd0;
always @(posedge sys_clk) begin
	if (sys_rst) begin
		rx_lat_first_done <= 1'd0;
		rx_lat0_cnt <= 16'd0;
		rx_lat1_cnt <= 16'd0;
		rx_lat0_hdr_q <= 32'd0;
		rx_lat0_wr_q <= 32'd0;
		rx_lat0_ptr_q <= 32'd0;
		rx_lat0_err_q <= 32'd0;
		rx_lat1_hdr_q <= 32'd0;
		rx_lat1_wr_q <= 32'd0;
		rx_lat1_ptr_q <= 32'd0;
		rx_lat1_err_q <= 32'd0;
	end else begin
		if (rx_wdog_arm_rise) begin
			rx_lat_first_done <= 1'd0;
			rx_lat0_cnt <= 16'd0;
			rx_lat1_cnt <= 16'd0;
			rx_lat0_hdr_q <= 32'd0;
			rx_lat0_wr_q <= 32'd0;
			rx_lat0_ptr_q <= 32'd0;
			rx_lat0_err_q <= 32'd0;
		end
		if (rx_wdog_fire_l0) begin
			if (~rx_lat_first_done) begin
				rx_lat0_hdr_q <= {1'b0, rx_wdog_quiet, rx_wdog_seen, rx_wdog_escalate, rx_wdog_armed, rx_wdog_fire_s2, rx_wdog_fire_s1b, rx_wdog_fire_s1, rx_wdog_phy, rx_wdog_kill, rx_wdog_mask_tail[5:0], rx_lat0_cnt + 16'd1};
			end
		end
		if (rx_wdog_fire_l1) begin
			if (~rx_lat_first_done) begin
				rx_lat0_wr_q <= {4'd0, core_rx_cdc_cdc_depth_bits_re, core_rx_cdc_cdc_depth_bits_readable, wishbone_interface_sink_ready, wishbone_interface_sink_valid, wishbone_interface_reader_read_pending_status, wishbone_interface_reader_level_status[1:0], wishbone_interface_reader_ready_status, wishbone_interface_writer_stat_fifo_level[3:0], wishbone_interface_writer_write_status_status, wishbone_interface_writer_write_pending_status, wishbone_interface_writer_length_status[10:0], wishbone_interface_writer_slot_status[2:0]};
			end
		end
		if (rx_wdog_fire_l2) begin
			if (~rx_lat_first_done) begin
				rx_lat0_ptr_q <= {20'd0, core_rx_cdc_cdc_produce_rdomain[5:0], core_rx_cdc_cdc_consume_q[5:0]};
			end
		end
		if (rx_wdog_fire_l3) begin
			if (~rx_lat_first_done) begin
				rx_lat0_err_q <= wishbone_interface_writer_errors_status[31:0];
			end
		end
		if (rx_wdog_fire_l4) begin
			if (~rx_lat_first_done) begin
				rx_lat0_cnt <= rx_lat0_cnt + 16'd1;
				rx_lat_first_done <= 1'd1;
			end
		end
		if (rx_wdog_fire_l5) begin
			rx_lat1_hdr_q <= {1'b0, rx_wdog_quiet, rx_wdog_seen, rx_wdog_escalate, rx_wdog_armed, rx_wdog_fire_s2, rx_wdog_fire_s1b, rx_wdog_fire_s1, rx_wdog_phy, rx_wdog_kill, rx_wdog_mask_tail[5:0], rx_lat1_cnt + 16'd1};
		end
		if (rx_wdog_fire_l6) begin
			rx_lat1_wr_q <= {4'd0, core_rx_cdc_cdc_depth_bits_re, core_rx_cdc_cdc_depth_bits_readable, wishbone_interface_sink_ready, wishbone_interface_sink_valid, wishbone_interface_reader_read_pending_status, wishbone_interface_reader_level_status[1:0], wishbone_interface_reader_ready_status, wishbone_interface_writer_stat_fifo_level[3:0], wishbone_interface_writer_write_status_status, wishbone_interface_writer_write_pending_status, wishbone_interface_writer_length_status[10:0], wishbone_interface_writer_slot_status[2:0]};
		end
		if (rx_wdog_fire_l7) begin
			rx_lat1_ptr_q <= {20'd0, core_rx_cdc_cdc_produce_rdomain[5:0], core_rx_cdc_cdc_consume_q[5:0]};
		end
		if (rx_wdog_fire_l8) begin
			rx_lat1_err_q <= wishbone_interface_writer_errors_status[31:0];
		end
		if (rx_wdog_fire_l9) begin
			rx_lat1_cnt <= rx_lat1_cnt + 16'd1;
		end
	end
end
// Source-slot ownership: set on status push, W1C release.
always @(posedge sys_clk) begin
	if (sys_rst) begin
		src_busy <= 8'd0;
		src_pending <= 8'd0;
	end else begin
		src_busy <= ((src_busy & ~src_release_eff) | src_busy_push);
		src_pending <= ((src_pending & ~src_status_pop) | src_busy_push);
	end
end

endmodule

