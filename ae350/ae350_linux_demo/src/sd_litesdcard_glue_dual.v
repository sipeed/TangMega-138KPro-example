/* Machine-generated using Migen */
module sd_litesdcard_glue_nodma(
	input [31:0] csr_wb_adr,
	input [31:0] csr_wb_dat_w,
	input [3:0] csr_wb_sel,
	input csr_wb_cyc,
	input csr_wb_stb,
	input csr_wb_we,
	output [31:0] csr_wb_dat_r,
	output csr_wb_ack,
	output csr_wb_err,
	output ext_irq,
	input hclk,
	input hresetn,
	output sd_clk,
	inout sd_cmd,
	inout [3:0] sd_data,
	input sd_cd_n,
	input sd_tx_valid,
	output sd_tx_ready,
	input [7:0] sd_tx_data,
	input sd_tx_last,
	output sd_rx_valid,
	input sd_rx_ready,
	output [7:0] sd_rx_data,
	output sd_rx_last
);

wire sys_clk;
wire sys_rst;
wire card_detect_status0;
wire card_detect_we;
reg card_detect_re = 1'd0;
reg [8:0] clocker_storage = 9'd256;
reg clocker_re = 1'd0;
wire clocker_stop;
wire clocker_ce;
wire clocker_clk_en;
wire clocker_clk0;
reg clocker_clk1 = 1'd0;
reg [9:0] clocker_count = 10'd0;
reg clocker_clk_d = 1'd0;
reg clocker_ce_delayed = 1'd0;
reg clocker_ce_latched;
reg init_initialize_re;
wire init_initialize_r;
reg init_initialize_we;
reg init_initialize_w = 1'd0;
wire init_pads_in_valid;
wire init_pads_in_payload_cmd_i;
wire [3:0] init_pads_in_payload_data_i;
wire init_pads_out_ready;
reg init_pads_out_payload_clk;
reg init_pads_out_payload_cmd_o;
reg init_pads_out_payload_cmd_oe;
reg [3:0] init_pads_out_payload_data_o;
reg init_pads_out_payload_data_oe;
reg [7:0] init_count = 8'd0;
wire cmdw_pads_in_valid;
wire cmdw_pads_in_payload_cmd_i;
wire [3:0] cmdw_pads_in_payload_data_i;
wire cmdw_pads_out_ready;
reg cmdw_pads_out_payload_clk;
reg cmdw_pads_out_payload_cmd_o;
reg cmdw_pads_out_payload_cmd_oe;
reg [3:0] cmdw_pads_out_payload_data_o = 4'd0;
reg cmdw_pads_out_payload_data_oe = 1'd0;
reg cmdw_sink_valid;
reg cmdw_sink_ready;
reg cmdw_sink_last;
reg [7:0] cmdw_sink_payload_data;
reg [1:0] cmdw_sink_payload_cmd_type;
reg cmdw_done;
reg [7:0] cmdw_count = 8'd0;
wire cmdr_pads_in_pads_in_valid;
wire cmdr_pads_in_pads_in_ready;
reg cmdr_pads_in_pads_in_first = 1'd0;
reg cmdr_pads_in_pads_in_last = 1'd0;
reg cmdr_pads_in_pads_in_payload_clk = 1'd0;
wire cmdr_pads_in_pads_in_payload_cmd_i;
reg cmdr_pads_in_pads_in_payload_cmd_o = 1'd0;
reg cmdr_pads_in_pads_in_payload_cmd_oe = 1'd0;
wire [3:0] cmdr_pads_in_pads_in_payload_data_i;
reg [3:0] cmdr_pads_in_pads_in_payload_data_o = 4'd0;
reg cmdr_pads_in_pads_in_payload_data_oe = 1'd0;
reg cmdr_pads_in_pads_in_payload_data_i_ce = 1'd0;
wire cmdr_pads_out_ready;
reg cmdr_pads_out_payload_clk;
reg cmdr_pads_out_payload_cmd_o;
reg cmdr_pads_out_payload_cmd_oe;
reg [3:0] cmdr_pads_out_payload_data_o = 4'd0;
reg cmdr_pads_out_payload_data_oe = 1'd0;
reg cmdr_sink_valid;
reg cmdr_sink_ready;
reg [1:0] cmdr_sink_payload_cmd_type;
reg [1:0] cmdr_sink_payload_data_type;
reg [7:0] cmdr_sink_payload_length;
reg cmdr_source_source_valid;
reg cmdr_source_source_ready;
reg cmdr_source_source_last;
reg [7:0] cmdr_source_source_payload_data;
reg [2:0] cmdr_source_source_payload_status;
reg [31:0] cmdr_timeout = 32'd100000000;
reg [7:0] cmdr_count = 8'd0;
reg cmdr_busy = 1'd0;
wire cmdr_cmdr_pads_in_valid;
reg cmdr_cmdr_pads_in_ready = 1'd0;
wire cmdr_cmdr_pads_in_first;
wire cmdr_cmdr_pads_in_last;
wire cmdr_cmdr_pads_in_payload_clk;
wire cmdr_cmdr_pads_in_payload_cmd_i;
wire cmdr_cmdr_pads_in_payload_cmd_o;
wire cmdr_cmdr_pads_in_payload_cmd_oe;
wire [3:0] cmdr_cmdr_pads_in_payload_data_i;
wire [3:0] cmdr_cmdr_pads_in_payload_data_o;
wire cmdr_cmdr_pads_in_payload_data_oe;
wire cmdr_cmdr_pads_in_payload_data_i_ce;
wire cmdr_cmdr_source_valid;
reg cmdr_cmdr_source_ready;
wire cmdr_cmdr_source_first;
wire cmdr_cmdr_source_last;
wire [7:0] cmdr_cmdr_source_payload_data;
wire cmdr_cmdr_start;
reg cmdr_cmdr_run = 1'd0;
wire cmdr_cmdr_converter_converter_sink_valid;
wire cmdr_cmdr_converter_converter_sink_ready;
reg cmdr_cmdr_converter_converter_sink_first = 1'd0;
reg cmdr_cmdr_converter_converter_sink_last = 1'd0;
wire cmdr_cmdr_converter_converter_sink_payload_data;
wire cmdr_cmdr_converter_converter_source_valid;
wire cmdr_cmdr_converter_converter_source_ready;
reg cmdr_cmdr_converter_converter_source_first = 1'd0;
reg cmdr_cmdr_converter_converter_source_last = 1'd0;
reg [7:0] cmdr_cmdr_converter_converter_source_payload_data = 8'd0;
reg [3:0] cmdr_cmdr_converter_converter_source_payload_valid_token_count = 4'd0;
reg [2:0] cmdr_cmdr_converter_converter_demux = 3'd0;
wire cmdr_cmdr_converter_converter_load_part;
reg cmdr_cmdr_converter_converter_strobe_all = 1'd0;
wire cmdr_cmdr_converter_source_source_valid;
wire cmdr_cmdr_converter_source_source_ready;
wire cmdr_cmdr_converter_source_source_first;
wire cmdr_cmdr_converter_source_source_last;
wire [7:0] cmdr_cmdr_converter_source_source_payload_data;
wire cmdr_cmdr_buf_sink_sink_valid;
wire cmdr_cmdr_buf_sink_sink_ready;
wire cmdr_cmdr_buf_sink_sink_first;
wire cmdr_cmdr_buf_sink_sink_last;
wire [7:0] cmdr_cmdr_buf_sink_sink_payload_data;
wire cmdr_cmdr_buf_source_source_valid;
wire cmdr_cmdr_buf_source_source_ready;
wire cmdr_cmdr_buf_source_source_first;
wire cmdr_cmdr_buf_source_source_last;
wire [7:0] cmdr_cmdr_buf_source_source_payload_data;
wire cmdr_cmdr_buf_pipe_valid_sink_valid;
wire cmdr_cmdr_buf_pipe_valid_sink_ready;
wire cmdr_cmdr_buf_pipe_valid_sink_first;
wire cmdr_cmdr_buf_pipe_valid_sink_last;
wire [7:0] cmdr_cmdr_buf_pipe_valid_sink_payload_data;
reg cmdr_cmdr_buf_pipe_valid_source_valid = 1'd0;
wire cmdr_cmdr_buf_pipe_valid_source_ready;
reg cmdr_cmdr_buf_pipe_valid_source_first = 1'd0;
reg cmdr_cmdr_buf_pipe_valid_source_last = 1'd0;
reg [7:0] cmdr_cmdr_buf_pipe_valid_source_payload_data = 8'd0;
reg cmdr_cmdr_reset = 1'd0;
wire dataw_pads_in_pads_in_valid;
reg dataw_pads_in_pads_in_ready = 1'd0;
reg dataw_pads_in_pads_in_first = 1'd0;
reg dataw_pads_in_pads_in_last = 1'd0;
reg dataw_pads_in_pads_in_payload_clk = 1'd0;
wire dataw_pads_in_pads_in_payload_cmd_i;
reg dataw_pads_in_pads_in_payload_cmd_o = 1'd0;
reg dataw_pads_in_pads_in_payload_cmd_oe = 1'd0;
wire [3:0] dataw_pads_in_pads_in_payload_data_i;
reg [3:0] dataw_pads_in_pads_in_payload_data_o = 4'd0;
reg dataw_pads_in_pads_in_payload_data_oe = 1'd0;
reg dataw_pads_in_pads_in_payload_data_i_ce = 1'd0;
wire dataw_pads_out_ready;
reg dataw_pads_out_payload_clk;
reg dataw_pads_out_payload_cmd_o;
reg dataw_pads_out_payload_cmd_oe;
reg [3:0] dataw_pads_out_payload_data_o;
reg dataw_pads_out_payload_data_oe;
reg dataw_sink_valid;
reg dataw_sink_ready;
reg dataw_sink_first;
reg dataw_sink_last;
reg [7:0] dataw_sink_payload_data;
reg dataw_stop;
wire dataw_accepted0;
wire dataw_status_crc_error;
wire dataw_status_write_error;
reg [2:0] dataw_status_status;
wire dataw_status_we;
reg dataw_status_re = 1'd0;
wire dataw_timeout_busy_timeout;
wire dataw_timeout_crc_timeout;
reg [1:0] dataw_timeout_status;
wire dataw_timeout_we;
reg dataw_timeout_re = 1'd0;
wire [31:0] dataw_timeout_count_status;
wire dataw_timeout_count_we;
reg dataw_timeout_count_re = 1'd0;
reg [31:0] dataw_counter = 32'd100000000;
reg [7:0] dataw_count = 8'd0;
reg dataw_accepted1 = 1'd0;
reg dataw_crc_error = 1'd0;
reg dataw_write_error = 1'd0;
reg dataw_busy_timeout = 1'd0;
reg dataw_crc_timeout = 1'd0;
reg [31:0] dataw_timeout_count = 32'd0;
wire dataw_crc_pads_in_valid;
wire dataw_crc_pads_in_ready;
wire dataw_crc_pads_in_first;
wire dataw_crc_pads_in_last;
wire dataw_crc_pads_in_payload_clk;
wire dataw_crc_pads_in_payload_cmd_i;
wire dataw_crc_pads_in_payload_cmd_o;
wire dataw_crc_pads_in_payload_cmd_oe;
wire [3:0] dataw_crc_pads_in_payload_data_i;
wire [3:0] dataw_crc_pads_in_payload_data_o;
wire dataw_crc_pads_in_payload_data_oe;
wire dataw_crc_pads_in_payload_data_i_ce;
wire dataw_crc_source_valid;
reg dataw_crc_source_ready = 1'd0;
wire dataw_crc_source_first;
wire dataw_crc_source_last;
wire [7:0] dataw_crc_source_payload_data;
wire dataw_crc_start;
reg dataw_crc_run = 1'd0;
wire dataw_crc_converter_converter_sink_valid;
wire dataw_crc_converter_converter_sink_ready;
reg dataw_crc_converter_converter_sink_first = 1'd0;
reg dataw_crc_converter_converter_sink_last = 1'd0;
wire dataw_crc_converter_converter_sink_payload_data;
wire dataw_crc_converter_converter_source_valid;
wire dataw_crc_converter_converter_source_ready;
reg dataw_crc_converter_converter_source_first = 1'd0;
reg dataw_crc_converter_converter_source_last = 1'd0;
reg [7:0] dataw_crc_converter_converter_source_payload_data = 8'd0;
reg [3:0] dataw_crc_converter_converter_source_payload_valid_token_count = 4'd0;
reg [2:0] dataw_crc_converter_converter_demux = 3'd0;
wire dataw_crc_converter_converter_load_part;
reg dataw_crc_converter_converter_strobe_all = 1'd0;
wire dataw_crc_converter_source_source_valid;
wire dataw_crc_converter_source_source_ready;
wire dataw_crc_converter_source_source_first;
wire dataw_crc_converter_source_source_last;
wire [7:0] dataw_crc_converter_source_source_payload_data;
wire dataw_crc_buf_sink_sink_valid;
wire dataw_crc_buf_sink_sink_ready;
wire dataw_crc_buf_sink_sink_first;
wire dataw_crc_buf_sink_sink_last;
wire [7:0] dataw_crc_buf_sink_sink_payload_data;
wire dataw_crc_buf_source_source_valid;
wire dataw_crc_buf_source_source_ready;
wire dataw_crc_buf_source_source_first;
wire dataw_crc_buf_source_source_last;
wire [7:0] dataw_crc_buf_source_source_payload_data;
wire dataw_crc_buf_pipe_valid_sink_valid;
wire dataw_crc_buf_pipe_valid_sink_ready;
wire dataw_crc_buf_pipe_valid_sink_first;
wire dataw_crc_buf_pipe_valid_sink_last;
wire [7:0] dataw_crc_buf_pipe_valid_sink_payload_data;
reg dataw_crc_buf_pipe_valid_source_valid = 1'd0;
wire dataw_crc_buf_pipe_valid_source_ready;
reg dataw_crc_buf_pipe_valid_source_first = 1'd0;
reg dataw_crc_buf_pipe_valid_source_last = 1'd0;
reg [7:0] dataw_crc_buf_pipe_valid_source_payload_data = 8'd0;
reg dataw_crc_reset;
wire datar_pads_in_pads_in_valid;
wire datar_pads_in_pads_in_ready;
reg datar_pads_in_pads_in_first = 1'd0;
reg datar_pads_in_pads_in_last = 1'd0;
reg datar_pads_in_pads_in_payload_clk = 1'd0;
wire datar_pads_in_pads_in_payload_cmd_i;
reg datar_pads_in_pads_in_payload_cmd_o = 1'd0;
reg datar_pads_in_pads_in_payload_cmd_oe = 1'd0;
wire [3:0] datar_pads_in_pads_in_payload_data_i;
reg [3:0] datar_pads_in_pads_in_payload_data_o = 4'd0;
reg datar_pads_in_pads_in_payload_data_oe = 1'd0;
reg datar_pads_in_pads_in_payload_data_i_ce = 1'd0;
wire datar_pads_out_ready;
reg datar_pads_out_payload_clk;
reg datar_pads_out_payload_cmd_o = 1'd0;
reg datar_pads_out_payload_cmd_oe = 1'd0;
reg [3:0] datar_pads_out_payload_data_o = 4'd0;
reg datar_pads_out_payload_data_oe = 1'd0;
reg datar_sink_valid;
reg datar_sink_ready;
reg datar_sink_last;
reg [9:0] datar_sink_payload_block_length;
reg [9:0] datar_block_length_latched = 10'd0;
reg datar_source_source_valid;
reg datar_source_source_ready;
reg datar_source_source_first;
reg datar_source_source_last;
reg [7:0] datar_source_source_payload_data;
reg [2:0] datar_source_source_payload_status;
reg datar_stop;
reg [31:0] datar_timeout = 32'd100000000;
reg [9:0] datar_count = 10'd0;
wire datar_datar_pads_in_valid;
reg datar_datar_pads_in_ready = 1'd0;
wire datar_datar_pads_in_first;
wire datar_datar_pads_in_last;
wire datar_datar_pads_in_payload_clk;
wire datar_datar_pads_in_payload_cmd_i;
wire datar_datar_pads_in_payload_cmd_o;
wire datar_datar_pads_in_payload_cmd_oe;
wire [3:0] datar_datar_pads_in_payload_data_i;
wire [3:0] datar_datar_pads_in_payload_data_o;
wire datar_datar_pads_in_payload_data_oe;
wire datar_datar_pads_in_payload_data_i_ce;
wire datar_datar_source_valid;
reg datar_datar_source_ready;
wire datar_datar_source_first;
wire datar_datar_source_last;
wire [7:0] datar_datar_source_payload_data;
wire datar_datar_start;
reg datar_datar_run = 1'd0;
wire datar_datar_converter_converter_sink_valid;
wire datar_datar_converter_converter_sink_ready;
reg datar_datar_converter_converter_sink_first = 1'd0;
reg datar_datar_converter_converter_sink_last = 1'd0;
wire [3:0] datar_datar_converter_converter_sink_payload_data;
wire datar_datar_converter_converter_source_valid;
wire datar_datar_converter_converter_source_ready;
reg datar_datar_converter_converter_source_first = 1'd0;
reg datar_datar_converter_converter_source_last = 1'd0;
reg [7:0] datar_datar_converter_converter_source_payload_data = 8'd0;
reg [1:0] datar_datar_converter_converter_source_payload_valid_token_count = 2'd0;
reg datar_datar_converter_converter_demux = 1'd0;
wire datar_datar_converter_converter_load_part;
reg datar_datar_converter_converter_strobe_all = 1'd0;
wire datar_datar_converter_source_source_valid;
wire datar_datar_converter_source_source_ready;
wire datar_datar_converter_source_source_first;
wire datar_datar_converter_source_source_last;
wire [7:0] datar_datar_converter_source_source_payload_data;
wire datar_datar_buf_sink_sink_valid;
wire datar_datar_buf_sink_sink_ready;
wire datar_datar_buf_sink_sink_first;
wire datar_datar_buf_sink_sink_last;
wire [7:0] datar_datar_buf_sink_sink_payload_data;
wire datar_datar_buf_source_source_valid;
wire datar_datar_buf_source_source_ready;
wire datar_datar_buf_source_source_first;
wire datar_datar_buf_source_source_last;
wire [7:0] datar_datar_buf_source_source_payload_data;
wire datar_datar_buf_pipe_valid_sink_valid;
wire datar_datar_buf_pipe_valid_sink_ready;
wire datar_datar_buf_pipe_valid_sink_first;
wire datar_datar_buf_pipe_valid_sink_last;
wire [7:0] datar_datar_buf_pipe_valid_sink_payload_data;
reg datar_datar_buf_pipe_valid_source_valid = 1'd0;
wire datar_datar_buf_pipe_valid_source_ready;
reg datar_datar_buf_pipe_valid_source_first = 1'd0;
reg datar_datar_buf_pipe_valid_source_last = 1'd0;
reg [7:0] datar_datar_buf_pipe_valid_source_payload_data = 8'd0;
reg datar_datar_reset = 1'd0;
wire sdpads_clk;
wire sdpads_cmd_i;
wire sdpads_cmd_o;
wire sdpads_cmd_oe;
wire [3:0] sdpads_data_i;
wire [3:0] sdpads_data_o;
wire sdpads_data_oe;
wire sdpads_data_i_ce;
wire clk_i;
reg clk_i_d = 1'd0;
reg card_detect_irq = 1'd0;
reg card_detect_d = 1'd0;
wire core_sink_sink_valid0;
wire core_sink_sink_ready0;
wire core_sink_sink_first0;
wire core_sink_sink_last0;
wire [7:0] core_sink_sink_payload_data0;
wire core_source_source_valid0;
wire core_source_source_ready0;
wire core_source_source_first0;
wire core_source_source_last0;
wire [7:0] core_source_source_payload_data0;
reg core_irq = 1'd0;
reg [31:0] core_cmd_argument_storage = 32'd0;
reg core_cmd_argument_re = 1'd0;
wire [1:0] core_cmd_type0;
wire [1:0] core_cmd_command_data_type;
wire [5:0] core_cmd_command_cmd;
reg [13:0] core_cmd_command_storage = 14'd0;
reg core_cmd_command_re = 1'd0;
reg core_cmd_send_storage = 1'd0;
reg core_cmd_send_re = 1'd0;
reg [127:0] core_cmd_response_status = 128'd0;
wire core_cmd_response_we;
reg core_cmd_response_re = 1'd0;
wire core_done0;
wire core_error0;
wire core_cmd_event_timeout;
wire core_cmd_event_crc;
reg [3:0] core_cmd_event_status;
wire core_cmd_event_we;
reg core_cmd_event_re = 1'd0;
wire core_done1;
wire core_error1;
wire core_data_event_timeout;
wire core_data_event_crc;
reg [3:0] core_data_event_status;
wire core_data_event_we;
reg core_data_event_re = 1'd0;
reg [9:0] core_block_length_storage = 10'd0;
reg core_block_length_re = 1'd0;
reg [31:0] core_block_count_storage = 32'd0;
reg [31:0] core_block_count_minus1 = 32'hFFFFFFFF;
reg core_block_count_re = 1'd0;
wire core_crc7_inserter_reset;
wire core_crc7_inserter_enable;
wire [39:0] core_crc7_inserter_din;
reg [6:0] core_crc7_inserter_crc;
reg [6:0] core_crc7_inserter_reg0 = 7'd0;
wire [6:0] core_crc7_inserter_reg1;
wire [6:0] core_crc7_inserter_reg2;
wire [6:0] core_crc7_inserter_reg3;
wire [6:0] core_crc7_inserter_reg4;
wire [6:0] core_crc7_inserter_reg5;
wire [6:0] core_crc7_inserter_reg6;
wire [6:0] core_crc7_inserter_reg7;
wire [6:0] core_crc7_inserter_reg8;
wire [6:0] core_crc7_inserter_reg9;
wire [6:0] core_crc7_inserter_reg10;
wire [6:0] core_crc7_inserter_reg11;
wire [6:0] core_crc7_inserter_reg12;
wire [6:0] core_crc7_inserter_reg13;
wire [6:0] core_crc7_inserter_reg14;
wire [6:0] core_crc7_inserter_reg15;
wire [6:0] core_crc7_inserter_reg16;
wire [6:0] core_crc7_inserter_reg17;
wire [6:0] core_crc7_inserter_reg18;
wire [6:0] core_crc7_inserter_reg19;
wire [6:0] core_crc7_inserter_reg20;
wire [6:0] core_crc7_inserter_reg21;
wire [6:0] core_crc7_inserter_reg22;
wire [6:0] core_crc7_inserter_reg23;
wire [6:0] core_crc7_inserter_reg24;
wire [6:0] core_crc7_inserter_reg25;
wire [6:0] core_crc7_inserter_reg26;
wire [6:0] core_crc7_inserter_reg27;
wire [6:0] core_crc7_inserter_reg28;
wire [6:0] core_crc7_inserter_reg29;
wire [6:0] core_crc7_inserter_reg30;
wire [6:0] core_crc7_inserter_reg31;
wire [6:0] core_crc7_inserter_reg32;
wire [6:0] core_crc7_inserter_reg33;
wire [6:0] core_crc7_inserter_reg34;
wire [6:0] core_crc7_inserter_reg35;
wire [6:0] core_crc7_inserter_reg36;
wire [6:0] core_crc7_inserter_reg37;
wire [6:0] core_crc7_inserter_reg38;
wire [6:0] core_crc7_inserter_reg39;
wire [6:0] core_crc7_inserter_reg40;
wire core_crc16_inserter_sink_valid;
reg core_crc16_inserter_sink_ready;
wire core_crc16_inserter_sink_first;
wire core_crc16_inserter_sink_last;
wire [7:0] core_crc16_inserter_sink_payload_data;
reg core_crc16_inserter_source_valid;
reg core_crc16_inserter_source_ready;
reg core_crc16_inserter_source_first;
reg core_crc16_inserter_source_last;
reg [7:0] core_crc16_inserter_source_payload_data;
reg [2:0] core_crc16_inserter_count = 3'd0;
wire core_crc16_inserter_crc0_reset;
wire core_crc16_inserter_crc0_enable;
reg [1:0] core_crc16_inserter_crc0_din;
reg [15:0] core_crc16_inserter_crc0_crc;
reg [15:0] core_crc16_inserter_crc0_reg0 = 16'd0;
wire [15:0] core_crc16_inserter_crc0_reg1;
wire [15:0] core_crc16_inserter_crc0_reg2;
wire core_crc16_inserter_crc1_reset;
wire core_crc16_inserter_crc1_enable;
reg [1:0] core_crc16_inserter_crc1_din;
reg [15:0] core_crc16_inserter_crc1_crc;
reg [15:0] core_crc16_inserter_crc1_reg0 = 16'd0;
wire [15:0] core_crc16_inserter_crc1_reg1;
wire [15:0] core_crc16_inserter_crc1_reg2;
wire core_crc16_inserter_crc2_reset;
wire core_crc16_inserter_crc2_enable;
reg [1:0] core_crc16_inserter_crc2_din;
reg [15:0] core_crc16_inserter_crc2_crc;
reg [15:0] core_crc16_inserter_crc2_reg0 = 16'd0;
wire [15:0] core_crc16_inserter_crc2_reg1;
wire [15:0] core_crc16_inserter_crc2_reg2;
wire core_crc16_inserter_crc3_reset;
wire core_crc16_inserter_crc3_enable;
reg [1:0] core_crc16_inserter_crc3_din;
reg [15:0] core_crc16_inserter_crc3_crc;
reg [15:0] core_crc16_inserter_crc3_reg0 = 16'd0;
wire [15:0] core_crc16_inserter_crc3_reg1;
wire [15:0] core_crc16_inserter_crc3_reg2;
reg core_sink_sink_valid1;
wire core_sink_sink_ready1;
reg core_sink_sink_first1;
reg core_sink_sink_last1;
reg [7:0] core_sink_sink_payload_data1;
wire core_source_source_valid1;
wire core_source_source_ready1;
wire core_source_source_first1;
wire core_source_source_last1;
wire [7:0] core_source_source_payload_data1;
wire core_fifo_sink_valid;
wire core_fifo_sink_ready;
wire core_fifo_sink_first;
wire core_fifo_sink_last;
wire [7:0] core_fifo_sink_payload_data;
wire core_fifo_source_valid;
wire core_fifo_source_ready;
wire core_fifo_source_first;
wire core_fifo_source_last;
wire [7:0] core_fifo_source_payload_data;
wire core_fifo_level_we;
wire core_fifo_level_writable;
wire core_fifo_level_re;
wire core_fifo_level_readable;
wire [9:0] core_fifo_level_din;
wire [9:0] core_fifo_level_dout;
reg [3:0] core_fifo_level = 4'd0;
reg core_fifo_replace = 1'd0;
reg [2:0] core_fifo_produce = 3'd0;
reg [2:0] core_fifo_consume = 3'd0;
reg [2:0] core_fifo_wrport_adr;
wire [9:0] core_fifo_wrport_dat_r;
wire core_fifo_wrport_we;
wire [9:0] core_fifo_wrport_dat_w;
wire core_fifo_do_read;
wire [2:0] core_fifo_rdport_adr;
wire [9:0] core_fifo_rdport_dat_r;
wire [7:0] core_fifo_fifo_in_payload_data;
wire core_fifo_fifo_in_first;
wire core_fifo_fifo_in_last;
wire [7:0] core_fifo_fifo_out_payload_data;
wire core_fifo_fifo_out_first;
wire core_fifo_fifo_out_last;
wire core_fifo_reset;
wire [1:0] core_cmd_type1;
reg [2:0] core_cmd_count = 3'd0;
reg core_cmd_done = 1'd0;
reg core_cmd_error = 1'd0;
reg core_cmd_timeout = 1'd0;
wire [1:0] core_data_type;
reg [31:0] core_data_count = 32'd0;
reg core_data_done = 1'd0;
reg core_data_error = 1'd0;
reg core_data_timeout = 1'd0;
wire [5:0] core_cmd;
reg core_done_d = 1'd0;
wire irq_irq;
wire card_detect_status1;
reg card_detect_pending = 1'd0;
wire card_detect_trigger;
reg card_detect_clear;
wire cmd_done_status;
wire cmd_done_pending;
wire cmd_done_trigger;
reg cmd_done_clear;
wire data_timeout_status;
reg data_timeout_pending = 1'd0;
wire data_timeout_trigger;
reg data_timeout_clear;
wire status_card_detect;
wire status_cmd_done;
wire status_data_timeout;
reg [2:0] status_status;
wire status_we;
reg status_re = 1'd0;
wire pending_card_detect;
wire pending_cmd_done;
wire pending_data_timeout;
reg [2:0] pending_status;
wire pending_we;
reg pending_re = 1'd0;
reg [2:0] pending_r = 3'd0;
wire enable_card_detect;
wire enable_cmd_done;
wire enable_data_timeout;
reg [2:0] enable_storage = 3'd0;
reg enable_re = 1'd0;
wire phy_hit;
wire [29:0] interface0_wb_adr;
wire [31:0] interface0_wb_dat_w;
reg [31:0] interface0_wb_dat_r;
wire [3:0] interface0_wb_sel;
wire interface0_wb_cyc;
wire interface0_wb_stb;
reg interface0_wb_ack;
wire interface0_wb_we;
wire core_hit;
wire [29:0] interface1_wb_adr;
wire [31:0] interface1_wb_dat_w;
reg [31:0] interface1_wb_dat_r;
wire [3:0] interface1_wb_sel;
wire interface1_wb_cyc;
wire interface1_wb_stb;
reg interface1_wb_ack;
wire interface1_wb_we;
wire irq_hit;
wire [29:0] interface2_wb_adr;
wire [31:0] interface2_wb_dat_w;
reg [31:0] interface2_wb_dat_r;
wire [3:0] interface2_wb_sel;
wire interface2_wb_cyc;
wire interface2_wb_stb;
reg interface2_wb_ack;
wire interface2_wb_we;
reg [13:0] interface0_csr_adr = 14'd0;
reg interface0_csr_re = 1'd0;
reg interface0_csr_we = 1'd0;
reg [31:0] interface0_csr_dat_w = 32'd0;
reg [31:0] interface0_csr_dat_r = 32'd0;
reg csrbank0_sel_card_detect_re;
wire csrbank0_sel_card_detect_r;
reg csrbank0_sel_card_detect_we;
wire csrbank0_sel_card_detect_w;
reg csrbank0_sel_clocker_divider0_re;
wire [8:0] csrbank0_sel_clocker_divider0_r;
reg csrbank0_sel_clocker_divider0_we;
wire [8:0] csrbank0_sel_clocker_divider0_w;
reg csrbank0_sel_dataw_status_re;
wire [2:0] csrbank0_sel_dataw_status_r;
reg csrbank0_sel_dataw_status_we;
wire [2:0] csrbank0_sel_dataw_status_w;
reg csrbank0_sel_dataw_timeout_re;
wire [1:0] csrbank0_sel_dataw_timeout_r;
reg csrbank0_sel_dataw_timeout_we;
wire [1:0] csrbank0_sel_dataw_timeout_w;
reg csrbank0_sel_dataw_timeout_count_re;
wire [31:0] csrbank0_sel_dataw_timeout_count_r;
reg csrbank0_sel_dataw_timeout_count_we;
wire [31:0] csrbank0_sel_dataw_timeout_count_w;
wire csrbank0_sel;
reg [13:0] interface1_csr_adr = 14'd0;
reg interface1_csr_re = 1'd0;
reg interface1_csr_we = 1'd0;
reg [31:0] interface1_csr_dat_w = 32'd0;
reg [31:0] interface1_csr_dat_r = 32'd0;
reg csrbank1_sel_cmd_argument0_re;
wire [31:0] csrbank1_sel_cmd_argument0_r;
reg csrbank1_sel_cmd_argument0_we;
wire [31:0] csrbank1_sel_cmd_argument0_w;
reg csrbank1_sel_cmd_command0_re;
wire [13:0] csrbank1_sel_cmd_command0_r;
reg csrbank1_sel_cmd_command0_we;
wire [13:0] csrbank1_sel_cmd_command0_w;
reg csrbank1_sel_cmd_send0_re;
wire csrbank1_sel_cmd_send0_r;
reg csrbank1_sel_cmd_send0_we;
wire csrbank1_sel_cmd_send0_w;
reg csrbank1_sel_cmd_response3_re;
wire [31:0] csrbank1_sel_cmd_response3_r;
reg csrbank1_sel_cmd_response3_we;
wire [31:0] csrbank1_sel_cmd_response3_w;
reg csrbank1_sel_cmd_response2_re;
wire [31:0] csrbank1_sel_cmd_response2_r;
reg csrbank1_sel_cmd_response2_we;
wire [31:0] csrbank1_sel_cmd_response2_w;
reg csrbank1_sel_cmd_response1_re;
wire [31:0] csrbank1_sel_cmd_response1_r;
reg csrbank1_sel_cmd_response1_we;
wire [31:0] csrbank1_sel_cmd_response1_w;
reg csrbank1_sel_cmd_response0_re;
wire [31:0] csrbank1_sel_cmd_response0_r;
reg csrbank1_sel_cmd_response0_we;
wire [31:0] csrbank1_sel_cmd_response0_w;
reg csrbank1_sel_cmd_event_re;
wire [3:0] csrbank1_sel_cmd_event_r;
reg csrbank1_sel_cmd_event_we;
wire [3:0] csrbank1_sel_cmd_event_w;
reg csrbank1_sel_data_event_re;
wire [3:0] csrbank1_sel_data_event_r;
reg csrbank1_sel_data_event_we;
wire [3:0] csrbank1_sel_data_event_w;
reg csrbank1_sel_block_length0_re;
wire [9:0] csrbank1_sel_block_length0_r;
reg csrbank1_sel_block_length0_we;
wire [9:0] csrbank1_sel_block_length0_w;
reg csrbank1_sel_block_count0_re;
wire [31:0] csrbank1_sel_block_count0_r;
reg csrbank1_sel_block_count0_we;
wire [31:0] csrbank1_sel_block_count0_w;
wire csrbank1_sel;
reg [13:0] interface2_csr_adr = 14'd0;
reg interface2_csr_re = 1'd0;
reg interface2_csr_we = 1'd0;
reg [31:0] interface2_csr_dat_w = 32'd0;
reg [31:0] interface2_csr_dat_r = 32'd0;
reg csrbank2_sel_status_re;
wire [2:0] csrbank2_sel_status_r;
reg csrbank2_sel_status_we;
wire [2:0] csrbank2_sel_status_w;
reg csrbank2_sel_pending_re;
wire [2:0] csrbank2_sel_pending_r;
reg csrbank2_sel_pending_we;
wire [2:0] csrbank2_sel_pending_w;
reg csrbank2_sel_enable0_re;
wire [2:0] csrbank2_sel_enable0_r;
reg csrbank2_sel_enable0_we;
wire [2:0] csrbank2_sel_enable0_w;
wire csrbank2_sel;
reg sdphyinit_state = 1'd0;
reg sdphyinit_next_state;
reg [7:0] init_count_sdphyinit_next_value;
reg init_count_sdphyinit_next_value_ce;
reg [1:0] sdphycmdw_state = 2'd0;
reg [1:0] sdphycmdw_next_state;
reg [7:0] cmdw_count_sdphycmdw_next_value;
reg cmdw_count_sdphycmdw_next_value_ce;
reg [2:0] sdphycmdr_state = 3'd0;
reg [2:0] sdphycmdr_next_state;
reg [31:0] cmdr_timeout_sdphycmdr_next_value0;
reg cmdr_timeout_sdphycmdr_next_value_ce0;
reg [7:0] cmdr_count_sdphycmdr_next_value1;
reg cmdr_count_sdphycmdr_next_value_ce1;
reg cmdr_busy_sdphycmdr_next_value2;
reg cmdr_busy_sdphycmdr_next_value_ce2;
reg cmdr_cmdr_reset_sdphycmdr_next_value3;
reg cmdr_cmdr_reset_sdphycmdr_next_value_ce3;
reg [2:0] sdphydataw_state = 3'd0;
reg [2:0] sdphydataw_next_state;
reg dataw_accepted1_sdphydataw_next_value0;
reg dataw_accepted1_sdphydataw_next_value_ce0;
reg dataw_crc_error_sdphydataw_next_value1;
reg dataw_crc_error_sdphydataw_next_value_ce1;
reg dataw_write_error_sdphydataw_next_value2;
reg dataw_write_error_sdphydataw_next_value_ce2;
reg [7:0] dataw_count_sdphydataw_next_value3;
reg dataw_count_sdphydataw_next_value_ce3;
reg [31:0] dataw_counter_sdphydataw_next_value4;
reg dataw_counter_sdphydataw_next_value_ce4;
reg dataw_crc_timeout_sdphydataw_next_value5;
reg dataw_crc_timeout_sdphydataw_next_value_ce5;
reg [31:0] dataw_timeout_count_sdphydataw_next_value6;
reg dataw_timeout_count_sdphydataw_next_value_ce6;
reg dataw_busy_timeout_sdphydataw_next_value7;
reg dataw_busy_timeout_sdphydataw_next_value_ce7;
reg [2:0] sdphydatar_state = 3'd0;
reg [2:0] sdphydatar_next_state;
reg [9:0] datar_count_sdphydatar_next_value0;
reg datar_count_sdphydatar_next_value_ce0;
reg [31:0] datar_timeout_sdphydatar_next_value1;
reg datar_timeout_sdphydatar_next_value_ce1;
reg datar_datar_reset_sdphydatar_next_value2;
reg datar_datar_reset_sdphydatar_next_value_ce2;
reg crc16inserter_state = 1'd0;
reg crc16inserter_next_state;
reg [2:0] core_crc16_inserter_count_crc16inserter_next_value;
reg core_crc16_inserter_count_crc16inserter_next_value_ce;
reg [2:0] fsm_state = 3'd0;
reg [2:0] fsm_next_state;
reg core_cmd_done_fsm_next_value0;
reg core_cmd_done_fsm_next_value_ce0;
reg core_data_done_fsm_next_value1;
reg core_data_done_fsm_next_value_ce1;
reg [2:0] core_cmd_count_fsm_next_value2;
reg core_cmd_count_fsm_next_value_ce2;
reg [31:0] core_data_count_fsm_next_value3;
reg core_data_count_fsm_next_value_ce3;
wire core_data_count_fsm_next_value_ce3_lane0 /*synthesis syn_dont_touch = 1*/;
assign core_data_count_fsm_next_value_ce3_lane0 = core_data_count_fsm_next_value_ce3;
wire core_data_count_fsm_next_value_ce3_lane1 /*synthesis syn_dont_touch = 1*/;
assign core_data_count_fsm_next_value_ce3_lane1 = core_data_count_fsm_next_value_ce3;
wire core_data_count_fsm_next_value_ce3_lane2 /*synthesis syn_dont_touch = 1*/;
assign core_data_count_fsm_next_value_ce3_lane2 = core_data_count_fsm_next_value_ce3;
wire core_data_count_fsm_next_value_ce3_lane3 /*synthesis syn_dont_touch = 1*/;
assign core_data_count_fsm_next_value_ce3_lane3 = core_data_count_fsm_next_value_ce3;
reg core_cmd_error_fsm_next_value4;
reg core_cmd_error_fsm_next_value_ce4;
reg core_cmd_timeout_fsm_next_value5;
reg core_cmd_timeout_fsm_next_value_ce5;
reg core_data_error_fsm_next_value6;
reg core_data_error_fsm_next_value_ce6;
reg core_data_timeout_fsm_next_value7;
reg core_data_timeout_fsm_next_value_ce7;
reg [127:0] core_cmd_response_status_fsm_next_value8;
reg core_cmd_response_status_fsm_next_value_ce8;
reg [1:0] wishbone2csr0_state = 2'd0;
reg [1:0] wishbone2csr0_next_state;
reg [31:0] interface0_csr_dat_w_wishbone2csr0_next_value0;
reg interface0_csr_dat_w_wishbone2csr0_next_value_ce0;
reg [13:0] interface0_csr_adr_wishbone2csr0_next_value1;
reg interface0_csr_adr_wishbone2csr0_next_value_ce1;
reg interface0_csr_re_wishbone2csr0_next_value2;
reg interface0_csr_re_wishbone2csr0_next_value_ce2;
reg interface0_csr_we_wishbone2csr0_next_value3;
reg interface0_csr_we_wishbone2csr0_next_value_ce3;
reg [1:0] wishbone2csr1_state = 2'd0;
reg [1:0] wishbone2csr1_next_state;
reg [31:0] interface1_csr_dat_w_wishbone2csr1_next_value0;
reg interface1_csr_dat_w_wishbone2csr1_next_value_ce0;
reg [13:0] interface1_csr_adr_wishbone2csr1_next_value1;
reg interface1_csr_adr_wishbone2csr1_next_value_ce1;
reg interface1_csr_re_wishbone2csr1_next_value2;
reg interface1_csr_re_wishbone2csr1_next_value_ce2;
reg interface1_csr_we_wishbone2csr1_next_value3;
reg interface1_csr_we_wishbone2csr1_next_value_ce3;
reg [1:0] wishbone2csr2_state = 2'd0;
reg [1:0] wishbone2csr2_next_state;
reg [31:0] interface2_csr_dat_w_wishbone2csr2_next_value0;
reg interface2_csr_dat_w_wishbone2csr2_next_value_ce0;
reg [13:0] interface2_csr_adr_wishbone2csr2_next_value1;
reg interface2_csr_adr_wishbone2csr2_next_value_ce1;
reg interface2_csr_re_wishbone2csr2_next_value2;
reg interface2_csr_re_wishbone2csr2_next_value_ce2;
reg interface2_csr_we_wishbone2csr2_next_value3;
reg interface2_csr_we_wishbone2csr2_next_value_ce3;
wire [16:0] slice_proxy0;
wire [16:0] slice_proxy1;
wire [16:0] slice_proxy2;
wire gw5asdrtristateimpl0__o;
wire gw5asdrtristateimpl0_oe_n;
wire gw5asdrtristateimpl0__i;
wire gw5asdrtristateimpl1__o;
wire gw5asdrtristateimpl1_oe_n;
wire gw5asdrtristateimpl1__i;
wire gw5asdrtristateimpl2__o;
wire gw5asdrtristateimpl2_oe_n;
wire gw5asdrtristateimpl2__i;
wire gw5asdrtristateimpl3__o;
wire gw5asdrtristateimpl3_oe_n;
wire gw5asdrtristateimpl3__i;
wire gw5asdrtristateimpl4__o;
wire gw5asdrtristateimpl4_oe_n;
wire gw5asdrtristateimpl4__i;
(* no_retiming = "true" *) reg i = 1'd0;

// synthesis translate_off
reg dummy_s;
initial dummy_s <= 1'd0;
// synthesis translate_on

assign sys_clk = hclk;
assign sys_rst = (~hresetn);
assign sd_rx_valid = core_source_source_valid0;
assign sd_rx_data = core_source_source_payload_data0;
assign sd_rx_last = core_source_source_last0;
assign core_source_source_ready0 = sd_rx_ready;
assign core_sink_sink_valid0 = sd_tx_valid;
assign core_sink_sink_first0 = 1'd0;
assign core_sink_sink_last0 = sd_tx_last;
assign core_sink_sink_payload_data0 = sd_tx_data;
assign sd_tx_ready = core_sink_sink_ready0;
assign card_detect_trigger = card_detect_irq;
assign cmd_done_trigger = core_done0;
assign data_timeout_trigger = (dataw_timeout_busy_timeout | dataw_timeout_crc_timeout);
assign ext_irq = irq_irq;
assign phy_hit = (((csr_wb_adr[31:16] == 1'd0) & (csr_wb_adr[15:0] >= 1'd0)) & (csr_wb_adr[15:0] < 9'd256));
assign interface0_wb_adr = slice_proxy0[16:2];
assign interface0_wb_dat_w = csr_wb_dat_w;
assign interface0_wb_sel = csr_wb_sel;
assign interface0_wb_cyc = (csr_wb_cyc & phy_hit);
assign interface0_wb_stb = (csr_wb_stb & phy_hit);
assign interface0_wb_we = csr_wb_we;
assign core_hit = (((csr_wb_adr[31:16] == 1'd0) & (csr_wb_adr[15:0] >= 9'd256)) & (csr_wb_adr[15:0] < 10'd512));
assign interface1_wb_adr = slice_proxy1[16:2];
assign interface1_wb_dat_w = csr_wb_dat_w;
assign interface1_wb_sel = csr_wb_sel;
assign interface1_wb_cyc = (csr_wb_cyc & core_hit);
assign interface1_wb_stb = (csr_wb_stb & core_hit);
assign interface1_wb_we = csr_wb_we;
assign irq_hit = (((csr_wb_adr[31:16] == 1'd0) & (csr_wb_adr[15:0] >= 11'd1024)) & (csr_wb_adr[15:0] < 11'd1280));
assign interface2_wb_adr = slice_proxy2[16:2];
assign interface2_wb_dat_w = csr_wb_dat_w;
assign interface2_wb_sel = csr_wb_sel;
assign interface2_wb_cyc = (csr_wb_cyc & irq_hit);
assign interface2_wb_stb = (csr_wb_stb & irq_hit);
assign interface2_wb_we = csr_wb_we;
assign csr_wb_dat_r = (phy_hit ? interface0_wb_dat_r : (core_hit ? interface1_wb_dat_r : interface2_wb_dat_r));
assign csr_wb_ack = (phy_hit ? interface0_wb_ack : (core_hit ? interface1_wb_ack : interface2_wb_ack));
assign csr_wb_err = ((csr_wb_cyc & csr_wb_stb) & (~((phy_hit | core_hit) | irq_hit)));
assign card_detect_status0 = sd_cd_n;
assign sdpads_clk = ((((init_pads_out_payload_clk | cmdw_pads_out_payload_clk) | cmdr_pads_out_payload_clk) | dataw_pads_out_payload_clk) | datar_pads_out_payload_clk);
assign sdpads_cmd_oe = ((((init_pads_out_payload_cmd_oe | cmdw_pads_out_payload_cmd_oe) | cmdr_pads_out_payload_cmd_oe) | dataw_pads_out_payload_cmd_oe) | datar_pads_out_payload_cmd_oe);
assign sdpads_cmd_o = ((((init_pads_out_payload_cmd_o | cmdw_pads_out_payload_cmd_o) | cmdr_pads_out_payload_cmd_o) | dataw_pads_out_payload_cmd_o) | datar_pads_out_payload_cmd_o);
assign sdpads_data_oe = ((((init_pads_out_payload_data_oe | cmdw_pads_out_payload_data_oe) | cmdr_pads_out_payload_data_oe) | dataw_pads_out_payload_data_oe) | datar_pads_out_payload_data_oe);
assign sdpads_data_o = ((((init_pads_out_payload_data_o | cmdw_pads_out_payload_data_o) | cmdr_pads_out_payload_data_o) | dataw_pads_out_payload_data_o) | datar_pads_out_payload_data_o);

// Keep the SD data output register in the fabric and place a post-Q identity
// LUT barrier before the data IOBUFs. It is logically cycle-neutral; the
// pad-side delay is not covered by the internal timing gate (external SD
// output-timing risk remains).
(* syn_preserve = 1, syn_keep = 1, keep = 1 *) reg [3:0] sd_data_o_q = 4'd0;
always @(posedge sys_clk) begin
	sd_data_o_q <= sdpads_data_o;
end
wire [3:0] sd_data_pad;
LUT1 #(.INIT(2'h2)) u_sd_data_io_q0 (.F(sd_data_pad[0]), .I0(sd_data_o_q[0]));
LUT1 #(.INIT(2'h2)) u_sd_data_io_q1 (.F(sd_data_pad[1]), .I0(sd_data_o_q[1]));
LUT1 #(.INIT(2'h2)) u_sd_data_io_q2 (.F(sd_data_pad[2]), .I0(sd_data_o_q[2]));
LUT1 #(.INIT(2'h2)) u_sd_data_io_q3 (.F(sd_data_pad[3]), .I0(sd_data_o_q[3]));
assign init_pads_out_ready = clocker_ce;
assign cmdw_pads_out_ready = clocker_ce;
assign cmdr_pads_out_ready = clocker_ce;
assign dataw_pads_out_ready = clocker_ce;
assign datar_pads_out_ready = clocker_ce;
assign clocker_clk_en = sdpads_clk;
assign init_pads_in_valid = sdpads_data_i_ce;
assign init_pads_in_payload_cmd_i = sdpads_cmd_i;
assign init_pads_in_payload_data_i = sdpads_data_i;
assign cmdw_pads_in_valid = sdpads_data_i_ce;
assign cmdw_pads_in_payload_cmd_i = sdpads_cmd_i;
assign cmdw_pads_in_payload_data_i = sdpads_data_i;
assign cmdr_pads_in_pads_in_valid = sdpads_data_i_ce;
assign cmdr_pads_in_pads_in_payload_cmd_i = sdpads_cmd_i;
assign cmdr_pads_in_pads_in_payload_data_i = sdpads_data_i;
assign dataw_pads_in_pads_in_valid = sdpads_data_i_ce;
assign dataw_pads_in_pads_in_payload_cmd_i = sdpads_cmd_i;
assign dataw_pads_in_pads_in_payload_data_i = sdpads_data_i;
assign datar_pads_in_pads_in_valid = sdpads_data_i_ce;
assign datar_pads_in_pads_in_payload_cmd_i = sdpads_cmd_i;
assign datar_pads_in_pads_in_payload_data_i = sd_rx_data_i;
assign clocker_stop = (dataw_stop | datar_stop);
assign clocker_ce = (clocker_clk1 & (~clocker_clk_d));

// synthesis translate_off
reg dummy_d;
// synthesis translate_on
always @(*) begin
	clocker_ce_latched <= 1'd0;
	if (clocker_clk_d) begin
		clocker_ce_latched <= clocker_clk_en;
	end else begin
		clocker_ce_latched <= clocker_ce_delayed;
	end
// synthesis translate_off
	dummy_d <= dummy_s;
// synthesis translate_on
end
assign clocker_clk0 = ((~clocker_clk1) & clocker_ce_latched);

// synthesis translate_off
reg dummy_d_1;
// synthesis translate_on
always @(*) begin
	init_pads_out_payload_clk <= 1'd0;
	init_pads_out_payload_cmd_o <= 1'd0;
	init_pads_out_payload_cmd_oe <= 1'd0;
	init_pads_out_payload_data_o <= 4'd0;
	init_pads_out_payload_data_oe <= 1'd0;
	sdphyinit_next_state <= 1'd0;
	init_count_sdphyinit_next_value <= 8'd0;
	init_count_sdphyinit_next_value_ce <= 1'd0;
	sdphyinit_next_state <= sdphyinit_state;
	case (sdphyinit_state)
		1'd1: begin
			init_pads_out_payload_clk <= 1'd1;
			init_pads_out_payload_cmd_oe <= 1'd1;
			init_pads_out_payload_cmd_o <= 1'd1;
			init_pads_out_payload_data_oe <= 1'd1;
			init_pads_out_payload_data_o <= 4'd15;
			if (init_pads_out_ready) begin
				init_count_sdphyinit_next_value <= (init_count + 1'd1);
				init_count_sdphyinit_next_value_ce <= 1'd1;
				if ((init_count == 7'd79)) begin
					sdphyinit_next_state <= 1'd0;
				end
			end
		end
		default: begin
			init_count_sdphyinit_next_value <= 1'd0;
			init_count_sdphyinit_next_value_ce <= 1'd1;
			if (init_initialize_re) begin
				sdphyinit_next_state <= 1'd1;
			end
		end
	endcase
// synthesis translate_off
	dummy_d_1 <= dummy_s;
// synthesis translate_on
end

// synthesis translate_off
reg dummy_d_2;
// synthesis translate_on
always @(*) begin
	cmdw_pads_out_payload_clk <= 1'd0;
	cmdw_pads_out_payload_cmd_o <= 1'd0;
	cmdw_pads_out_payload_cmd_oe <= 1'd0;
	cmdw_sink_ready <= 1'd0;
	cmdw_done <= 1'd0;
	sdphycmdw_next_state <= 2'd0;
	cmdw_count_sdphycmdw_next_value <= 8'd0;
	cmdw_count_sdphycmdw_next_value_ce <= 1'd0;
	sdphycmdw_next_state <= sdphycmdw_state;
	case (sdphycmdw_state)
		1'd1: begin
			cmdw_pads_out_payload_clk <= 1'd1;
			cmdw_pads_out_payload_cmd_oe <= 1'd1;
			case (cmdw_count)
				1'd0: begin
					cmdw_pads_out_payload_cmd_o <= cmdw_sink_payload_data[7];
				end
				1'd1: begin
					cmdw_pads_out_payload_cmd_o <= cmdw_sink_payload_data[6];
				end
				2'd2: begin
					cmdw_pads_out_payload_cmd_o <= cmdw_sink_payload_data[5];
				end
				2'd3: begin
					cmdw_pads_out_payload_cmd_o <= cmdw_sink_payload_data[4];
				end
				3'd4: begin
					cmdw_pads_out_payload_cmd_o <= cmdw_sink_payload_data[3];
				end
				3'd5: begin
					cmdw_pads_out_payload_cmd_o <= cmdw_sink_payload_data[2];
				end
				3'd6: begin
					cmdw_pads_out_payload_cmd_o <= cmdw_sink_payload_data[1];
				end
				3'd7: begin
					cmdw_pads_out_payload_cmd_o <= cmdw_sink_payload_data[0];
				end
			endcase
			if (cmdw_pads_out_ready) begin
				cmdw_count_sdphycmdw_next_value <= (cmdw_count + 1'd1);
				cmdw_count_sdphycmdw_next_value_ce <= 1'd1;
				if ((cmdw_count == 3'd7)) begin
					if ((cmdw_sink_last & (cmdw_sink_payload_cmd_type == 1'd0))) begin
						sdphycmdw_next_state <= 2'd2;
					end else begin
						cmdw_sink_ready <= 1'd1;
						sdphycmdw_next_state <= 1'd0;
					end
				end
			end
		end
		2'd2: begin
			cmdw_pads_out_payload_clk <= 1'd1;
			cmdw_pads_out_payload_cmd_oe <= 1'd1;
			cmdw_pads_out_payload_cmd_o <= 1'd1;
			if (cmdw_pads_out_ready) begin
				cmdw_count_sdphycmdw_next_value <= (cmdw_count + 1'd1);
				cmdw_count_sdphycmdw_next_value_ce <= 1'd1;
				if ((cmdw_count == 3'd7)) begin
					cmdw_sink_ready <= 1'd1;
					sdphycmdw_next_state <= 1'd0;
				end
			end
		end
		default: begin
			cmdw_count_sdphycmdw_next_value <= 1'd0;
			cmdw_count_sdphycmdw_next_value_ce <= 1'd1;
			if ((cmdw_sink_valid & cmdw_pads_out_ready)) begin
				sdphycmdw_next_state <= 1'd1;
			end else begin
				cmdw_done <= 1'd1;
			end
		end
	endcase
// synthesis translate_off
	dummy_d_2 <= dummy_s;
// synthesis translate_on
end
assign cmdr_cmdr_pads_in_valid = cmdr_pads_in_pads_in_valid;
assign cmdr_pads_in_pads_in_ready = cmdr_cmdr_pads_in_ready;
assign cmdr_cmdr_pads_in_first = cmdr_pads_in_pads_in_first;
assign cmdr_cmdr_pads_in_last = cmdr_pads_in_pads_in_last;
assign cmdr_cmdr_pads_in_payload_clk = cmdr_pads_in_pads_in_payload_clk;
assign cmdr_cmdr_pads_in_payload_cmd_i = cmdr_pads_in_pads_in_payload_cmd_i;
assign cmdr_cmdr_pads_in_payload_cmd_o = cmdr_pads_in_pads_in_payload_cmd_o;
assign cmdr_cmdr_pads_in_payload_cmd_oe = cmdr_pads_in_pads_in_payload_cmd_oe;
assign cmdr_cmdr_pads_in_payload_data_i = cmdr_pads_in_pads_in_payload_data_i;
assign cmdr_cmdr_pads_in_payload_data_o = cmdr_pads_in_pads_in_payload_data_o;
assign cmdr_cmdr_pads_in_payload_data_oe = cmdr_pads_in_pads_in_payload_data_oe;
assign cmdr_cmdr_pads_in_payload_data_i_ce = cmdr_pads_in_pads_in_payload_data_i_ce;
assign cmdr_cmdr_start = (cmdr_cmdr_pads_in_payload_cmd_i == 1'd0);
assign cmdr_cmdr_converter_converter_sink_valid = (cmdr_cmdr_pads_in_valid & (cmdr_cmdr_start | cmdr_cmdr_run));
assign cmdr_cmdr_converter_converter_sink_payload_data = cmdr_cmdr_pads_in_payload_cmd_i;
assign cmdr_cmdr_buf_sink_sink_valid = cmdr_cmdr_converter_source_source_valid;
assign cmdr_cmdr_converter_source_source_ready = cmdr_cmdr_buf_sink_sink_ready;
assign cmdr_cmdr_buf_sink_sink_first = cmdr_cmdr_converter_source_source_first;
assign cmdr_cmdr_buf_sink_sink_last = cmdr_cmdr_converter_source_source_last;
assign cmdr_cmdr_buf_sink_sink_payload_data = cmdr_cmdr_converter_source_source_payload_data;
assign cmdr_cmdr_source_valid = cmdr_cmdr_buf_source_source_valid;
assign cmdr_cmdr_buf_source_source_ready = cmdr_cmdr_source_ready;
assign cmdr_cmdr_source_first = cmdr_cmdr_buf_source_source_first;
assign cmdr_cmdr_source_last = cmdr_cmdr_buf_source_source_last;
assign cmdr_cmdr_source_payload_data = cmdr_cmdr_buf_source_source_payload_data;
assign cmdr_cmdr_converter_source_source_valid = cmdr_cmdr_converter_converter_source_valid;
assign cmdr_cmdr_converter_converter_source_ready = cmdr_cmdr_converter_source_source_ready;
assign cmdr_cmdr_converter_source_source_first = cmdr_cmdr_converter_converter_source_first;
assign cmdr_cmdr_converter_source_source_last = cmdr_cmdr_converter_converter_source_last;
assign cmdr_cmdr_converter_source_source_payload_data = cmdr_cmdr_converter_converter_source_payload_data;
assign cmdr_cmdr_converter_converter_sink_ready = ((~cmdr_cmdr_converter_converter_strobe_all) | cmdr_cmdr_converter_converter_source_ready);
assign cmdr_cmdr_converter_converter_source_valid = cmdr_cmdr_converter_converter_strobe_all;
assign cmdr_cmdr_converter_converter_load_part = (cmdr_cmdr_converter_converter_sink_valid & cmdr_cmdr_converter_converter_sink_ready);
assign cmdr_cmdr_buf_pipe_valid_sink_ready = ((~cmdr_cmdr_buf_pipe_valid_source_valid) | cmdr_cmdr_buf_pipe_valid_source_ready);
assign cmdr_cmdr_buf_pipe_valid_sink_valid = cmdr_cmdr_buf_sink_sink_valid;
assign cmdr_cmdr_buf_sink_sink_ready = cmdr_cmdr_buf_pipe_valid_sink_ready;
assign cmdr_cmdr_buf_pipe_valid_sink_first = cmdr_cmdr_buf_sink_sink_first;
assign cmdr_cmdr_buf_pipe_valid_sink_last = cmdr_cmdr_buf_sink_sink_last;
assign cmdr_cmdr_buf_pipe_valid_sink_payload_data = cmdr_cmdr_buf_sink_sink_payload_data;
assign cmdr_cmdr_buf_source_source_valid = cmdr_cmdr_buf_pipe_valid_source_valid;
assign cmdr_cmdr_buf_pipe_valid_source_ready = cmdr_cmdr_buf_source_source_ready;
assign cmdr_cmdr_buf_source_source_first = cmdr_cmdr_buf_pipe_valid_source_first;
assign cmdr_cmdr_buf_source_source_last = cmdr_cmdr_buf_pipe_valid_source_last;
assign cmdr_cmdr_buf_source_source_payload_data = cmdr_cmdr_buf_pipe_valid_source_payload_data;

// synthesis translate_off
reg dummy_d_3;
// synthesis translate_on
always @(*) begin
	cmdr_pads_out_payload_clk <= 1'd0;
	cmdr_pads_out_payload_cmd_o <= 1'd0;
	cmdr_pads_out_payload_cmd_oe <= 1'd0;
	cmdr_sink_ready <= 1'd0;
	cmdr_source_source_valid <= 1'd0;
	cmdr_source_source_last <= 1'd0;
	cmdr_source_source_payload_data <= 8'd0;
	cmdr_source_source_payload_status <= 3'd0;
	cmdr_cmdr_source_ready <= 1'd0;
	sdphycmdr_next_state <= 3'd0;
	cmdr_timeout_sdphycmdr_next_value0 <= 32'd0;
	cmdr_timeout_sdphycmdr_next_value_ce0 <= 1'd0;
	cmdr_count_sdphycmdr_next_value1 <= 8'd0;
	cmdr_count_sdphycmdr_next_value_ce1 <= 1'd0;
	cmdr_busy_sdphycmdr_next_value2 <= 1'd0;
	cmdr_busy_sdphycmdr_next_value_ce2 <= 1'd0;
	cmdr_cmdr_reset_sdphycmdr_next_value3 <= 1'd0;
	cmdr_cmdr_reset_sdphycmdr_next_value_ce3 <= 1'd0;
	sdphycmdr_next_state <= sdphycmdr_state;
	case (sdphycmdr_state)
		1'd1: begin
			cmdr_pads_out_payload_clk <= 1'd1;
			cmdr_cmdr_reset_sdphycmdr_next_value3 <= 1'd0;
			cmdr_cmdr_reset_sdphycmdr_next_value_ce3 <= 1'd1;
			if (cmdr_cmdr_source_valid) begin
				sdphycmdr_next_state <= 2'd2;
			end
			cmdr_timeout_sdphycmdr_next_value0 <= (cmdr_timeout - 1'd1);
			cmdr_timeout_sdphycmdr_next_value_ce0 <= 1'd1;
			if ((cmdr_timeout == 1'd0)) begin
				sdphycmdr_next_state <= 3'd5;
			end
		end
		2'd2: begin
			cmdr_pads_out_payload_clk <= 1'd1;
			cmdr_source_source_valid <= cmdr_cmdr_source_valid;
			cmdr_source_source_payload_status <= 1'd0;
			cmdr_source_source_last <= (cmdr_count == (cmdr_sink_payload_length - 1'd1));
			cmdr_source_source_payload_data <= cmdr_cmdr_source_payload_data;
			if ((cmdr_cmdr_source_valid & cmdr_source_source_ready)) begin
				cmdr_cmdr_source_ready <= 1'd1;
				cmdr_count_sdphycmdr_next_value1 <= (cmdr_count + 1'd1);
				cmdr_count_sdphycmdr_next_value_ce1 <= 1'd1;
				if (cmdr_source_source_last) begin
					cmdr_sink_ready <= 1'd1;
					if ((cmdr_sink_payload_cmd_type == 2'd3)) begin
						cmdr_source_source_valid <= 1'd0;
						cmdr_timeout_sdphycmdr_next_value0 <= 27'd100000000;
						cmdr_timeout_sdphycmdr_next_value_ce0 <= 1'd1;
						sdphycmdr_next_state <= 2'd3;
					end else begin
						if ((cmdr_sink_payload_data_type == 1'd0)) begin
							cmdr_count_sdphycmdr_next_value1 <= 1'd0;
							cmdr_count_sdphycmdr_next_value_ce1 <= 1'd1;
							sdphycmdr_next_state <= 3'd4;
						end else begin
							sdphycmdr_next_state <= 1'd0;
						end
					end
				end
			end
			cmdr_timeout_sdphycmdr_next_value0 <= (cmdr_timeout - 1'd1);
			cmdr_timeout_sdphycmdr_next_value_ce0 <= 1'd1;
			if ((cmdr_timeout == 1'd0)) begin
				sdphycmdr_next_state <= 3'd5;
			end
		end
		2'd3: begin
			cmdr_pads_out_payload_clk <= 1'd1;
			if ((cmdr_pads_in_pads_in_valid & cmdr_pads_in_pads_in_payload_data_i[0])) begin
				cmdr_busy_sdphycmdr_next_value2 <= 1'd0;
				cmdr_busy_sdphycmdr_next_value_ce2 <= 1'd1;
			end
			if ((~cmdr_busy)) begin
				cmdr_source_source_valid <= 1'd1;
				cmdr_source_source_last <= 1'd1;
				cmdr_source_source_payload_status <= 1'd0;
				if (cmdr_source_source_ready) begin
					cmdr_count_sdphycmdr_next_value1 <= 1'd0;
					cmdr_count_sdphycmdr_next_value_ce1 <= 1'd1;
					sdphycmdr_next_state <= 3'd4;
				end
			end
			cmdr_timeout_sdphycmdr_next_value0 <= (cmdr_timeout - 1'd1);
			cmdr_timeout_sdphycmdr_next_value_ce0 <= 1'd1;
			if ((cmdr_timeout == 1'd0)) begin
				sdphycmdr_next_state <= 3'd5;
			end
		end
		3'd4: begin
			cmdr_pads_out_payload_clk <= 1'd1;
			cmdr_pads_out_payload_cmd_oe <= 1'd1;
			cmdr_pads_out_payload_cmd_o <= 1'd1;
			if (cmdr_pads_out_ready) begin
				cmdr_count_sdphycmdr_next_value1 <= (cmdr_count + 1'd1);
				cmdr_count_sdphycmdr_next_value_ce1 <= 1'd1;
				if ((cmdr_count == 3'd7)) begin
					sdphycmdr_next_state <= 1'd0;
				end
			end
		end
		3'd5: begin
			cmdr_sink_ready <= 1'd1;
			cmdr_source_source_valid <= 1'd1;
			cmdr_source_source_last <= 1'd1;
			cmdr_source_source_payload_status <= 1'd1;
			if (cmdr_source_source_ready) begin
				sdphycmdr_next_state <= 1'd0;
			end
		end
		default: begin
			cmdr_timeout_sdphycmdr_next_value0 <= 27'd100000000;
			cmdr_timeout_sdphycmdr_next_value_ce0 <= 1'd1;
			cmdr_count_sdphycmdr_next_value1 <= 1'd0;
			cmdr_count_sdphycmdr_next_value_ce1 <= 1'd1;
			cmdr_busy_sdphycmdr_next_value2 <= 1'd1;
			cmdr_busy_sdphycmdr_next_value_ce2 <= 1'd1;
			if (((cmdr_sink_valid & cmdr_pads_out_ready) & cmdw_done)) begin
				cmdr_cmdr_reset_sdphycmdr_next_value3 <= 1'd1;
				cmdr_cmdr_reset_sdphycmdr_next_value_ce3 <= 1'd1;
				sdphycmdr_next_state <= 1'd1;
			end
		end
	endcase
// synthesis translate_off
	dummy_d_3 <= dummy_s;
// synthesis translate_on
end
assign dataw_accepted0 = dataw_accepted1;
assign dataw_status_crc_error = dataw_crc_error;
assign dataw_status_write_error = dataw_write_error;
assign dataw_timeout_busy_timeout = dataw_busy_timeout;
assign dataw_timeout_crc_timeout = dataw_crc_timeout;
assign dataw_timeout_count_status = dataw_timeout_count;
assign dataw_crc_pads_in_valid = dataw_pads_in_pads_in_valid;
assign dataw_crc_pads_in_ready = dataw_pads_in_pads_in_ready;
assign dataw_crc_pads_in_first = dataw_pads_in_pads_in_first;
assign dataw_crc_pads_in_last = dataw_pads_in_pads_in_last;
assign dataw_crc_pads_in_payload_clk = dataw_pads_in_pads_in_payload_clk;
assign dataw_crc_pads_in_payload_cmd_i = dataw_pads_in_pads_in_payload_cmd_i;
assign dataw_crc_pads_in_payload_cmd_o = dataw_pads_in_pads_in_payload_cmd_o;
assign dataw_crc_pads_in_payload_cmd_oe = dataw_pads_in_pads_in_payload_cmd_oe;
assign dataw_crc_pads_in_payload_data_i = dataw_pads_in_pads_in_payload_data_i;
assign dataw_crc_pads_in_payload_data_o = dataw_pads_in_pads_in_payload_data_o;
assign dataw_crc_pads_in_payload_data_oe = dataw_pads_in_pads_in_payload_data_oe;
assign dataw_crc_pads_in_payload_data_i_ce = dataw_pads_in_pads_in_payload_data_i_ce;
assign dataw_crc_start = (dataw_crc_pads_in_payload_data_i[0] == 1'd0);
assign dataw_crc_converter_converter_sink_valid = (dataw_crc_pads_in_valid & dataw_crc_run);
assign dataw_crc_converter_converter_sink_payload_data = dataw_crc_pads_in_payload_data_i[0];
assign dataw_crc_buf_sink_sink_valid = dataw_crc_converter_source_source_valid;
assign dataw_crc_converter_source_source_ready = dataw_crc_buf_sink_sink_ready;
assign dataw_crc_buf_sink_sink_first = dataw_crc_converter_source_source_first;
assign dataw_crc_buf_sink_sink_last = dataw_crc_converter_source_source_last;
assign dataw_crc_buf_sink_sink_payload_data = dataw_crc_converter_source_source_payload_data;
assign dataw_crc_source_valid = dataw_crc_buf_source_source_valid;
assign dataw_crc_buf_source_source_ready = dataw_crc_source_ready;
assign dataw_crc_source_first = dataw_crc_buf_source_source_first;
assign dataw_crc_source_last = dataw_crc_buf_source_source_last;
assign dataw_crc_source_payload_data = dataw_crc_buf_source_source_payload_data;
assign dataw_crc_converter_source_source_valid = dataw_crc_converter_converter_source_valid;
assign dataw_crc_converter_converter_source_ready = dataw_crc_converter_source_source_ready;
assign dataw_crc_converter_source_source_first = dataw_crc_converter_converter_source_first;
assign dataw_crc_converter_source_source_last = dataw_crc_converter_converter_source_last;
assign dataw_crc_converter_source_source_payload_data = dataw_crc_converter_converter_source_payload_data;
assign dataw_crc_converter_converter_sink_ready = ((~dataw_crc_converter_converter_strobe_all) | dataw_crc_converter_converter_source_ready);
assign dataw_crc_converter_converter_source_valid = dataw_crc_converter_converter_strobe_all;
assign dataw_crc_converter_converter_load_part = (dataw_crc_converter_converter_sink_valid & dataw_crc_converter_converter_sink_ready);
assign dataw_crc_buf_pipe_valid_sink_ready = ((~dataw_crc_buf_pipe_valid_source_valid) | dataw_crc_buf_pipe_valid_source_ready);
assign dataw_crc_buf_pipe_valid_sink_valid = dataw_crc_buf_sink_sink_valid;
assign dataw_crc_buf_sink_sink_ready = dataw_crc_buf_pipe_valid_sink_ready;
assign dataw_crc_buf_pipe_valid_sink_first = dataw_crc_buf_sink_sink_first;
assign dataw_crc_buf_pipe_valid_sink_last = dataw_crc_buf_sink_sink_last;
assign dataw_crc_buf_pipe_valid_sink_payload_data = dataw_crc_buf_sink_sink_payload_data;
assign dataw_crc_buf_source_source_valid = dataw_crc_buf_pipe_valid_source_valid;
assign dataw_crc_buf_pipe_valid_source_ready = dataw_crc_buf_source_source_ready;
assign dataw_crc_buf_source_source_first = dataw_crc_buf_pipe_valid_source_first;
assign dataw_crc_buf_source_source_last = dataw_crc_buf_pipe_valid_source_last;
assign dataw_crc_buf_source_source_payload_data = dataw_crc_buf_pipe_valid_source_payload_data;

// synthesis translate_off
reg dummy_d_4;
// synthesis translate_on
always @(*) begin
	dataw_pads_out_payload_clk <= 1'd0;
	dataw_pads_out_payload_cmd_o <= 1'd0;
	dataw_pads_out_payload_cmd_oe <= 1'd0;
	dataw_pads_out_payload_data_o <= 4'd0;
	dataw_pads_out_payload_data_oe <= 1'd0;
	dataw_sink_ready <= 1'd0;
	dataw_stop <= 1'd0;
	dataw_crc_reset <= 1'd0;
	sdphydataw_next_state <= 3'd0;
	dataw_accepted1_sdphydataw_next_value0 <= 1'd0;
	dataw_accepted1_sdphydataw_next_value_ce0 <= 1'd0;
	dataw_crc_error_sdphydataw_next_value1 <= 1'd0;
	dataw_crc_error_sdphydataw_next_value_ce1 <= 1'd0;
	dataw_write_error_sdphydataw_next_value2 <= 1'd0;
	dataw_write_error_sdphydataw_next_value_ce2 <= 1'd0;
	dataw_count_sdphydataw_next_value3 <= 8'd0;
	dataw_count_sdphydataw_next_value_ce3 <= 1'd0;
	dataw_counter_sdphydataw_next_value4 <= 32'd0;
	dataw_counter_sdphydataw_next_value_ce4 <= 1'd0;
	dataw_crc_timeout_sdphydataw_next_value5 <= 1'd0;
	dataw_crc_timeout_sdphydataw_next_value_ce5 <= 1'd0;
	dataw_timeout_count_sdphydataw_next_value6 <= 32'd0;
	dataw_timeout_count_sdphydataw_next_value_ce6 <= 1'd0;
	dataw_busy_timeout_sdphydataw_next_value7 <= 1'd0;
	dataw_busy_timeout_sdphydataw_next_value_ce7 <= 1'd0;
	sdphydataw_next_state <= sdphydataw_state;
	case (sdphydataw_state)
		1'd1: begin
			dataw_pads_out_payload_clk <= 1'd1;
			dataw_pads_out_payload_cmd_oe <= 1'd1;
			dataw_pads_out_payload_cmd_o <= 1'd1;
			if (dataw_pads_out_ready) begin
				dataw_count_sdphydataw_next_value3 <= (dataw_count + 1'd1);
				dataw_count_sdphydataw_next_value_ce3 <= 1'd1;
				if ((dataw_count == 3'd7)) begin
					dataw_count_sdphydataw_next_value3 <= 1'd0;
					dataw_count_sdphydataw_next_value_ce3 <= 1'd1;
					sdphydataw_next_state <= 2'd2;
				end
			end
		end
		2'd2: begin
			dataw_pads_out_payload_clk <= 1'd1;
			dataw_pads_out_payload_data_oe <= 1'd1;
			dataw_pads_out_payload_data_o <= 1'd0;
			if (dataw_pads_out_ready) begin
				sdphydataw_next_state <= 2'd3;
			end
		end
		2'd3: begin
			dataw_stop <= (~dataw_sink_valid);
			dataw_pads_out_payload_clk <= 1'd1;
			dataw_pads_out_payload_data_oe <= 1'd1;
			// The nibble select only needs
			// dataw_count[2:0] (bits [7:3] are identically 0), so the
			// dataw_count[7] -> decode -> data mux -> sd_data_o_q setup path
			// is removed entirely.  Semantics unchanged.
			case (dataw_count[2:0])
				3'd0: begin
					dataw_pads_out_payload_data_o <= dataw_sink_payload_data[7:4];
				end
				3'd1: begin
					dataw_pads_out_payload_data_o <= dataw_sink_payload_data[3:0];
				end
			endcase
			if (dataw_pads_out_ready) begin
				dataw_count_sdphydataw_next_value3 <= (dataw_count + 1'd1);
				dataw_count_sdphydataw_next_value_ce3 <= 1'd1;
				if ((dataw_count == 1'd1)) begin
					dataw_count_sdphydataw_next_value3 <= 1'd0;
					dataw_count_sdphydataw_next_value_ce3 <= 1'd1;
					if (dataw_sink_last) begin
						sdphydataw_next_state <= 3'd4;
					end else begin
						dataw_sink_ready <= 1'd1;
					end
				end
			end
		end
		3'd4: begin
			dataw_pads_out_payload_clk <= 1'd1;
			dataw_pads_out_payload_data_oe <= 1'd1;
			dataw_pads_out_payload_data_o <= 4'd15;
			if (dataw_pads_out_ready) begin
				dataw_crc_reset <= 1'd1;
				sdphydataw_next_state <= 3'd5;
			end
		end
		3'd5: begin
			dataw_pads_out_payload_clk <= 1'd1;
			dataw_counter_sdphydataw_next_value4 <= (dataw_counter - 1'd1);
			dataw_counter_sdphydataw_next_value_ce4 <= 1'd1;
			if (dataw_crc_source_valid) begin
				dataw_accepted1_sdphydataw_next_value0 <= (dataw_crc_source_payload_data[7:5] == 2'd2);
				dataw_accepted1_sdphydataw_next_value_ce0 <= 1'd1;
				dataw_crc_error_sdphydataw_next_value1 <= (dataw_crc_source_payload_data[7:5] == 3'd5);
				dataw_crc_error_sdphydataw_next_value_ce1 <= 1'd1;
				dataw_write_error_sdphydataw_next_value2 <= (dataw_crc_source_payload_data[7:5] == 3'd6);
				dataw_write_error_sdphydataw_next_value_ce2 <= 1'd1;
				dataw_counter_sdphydataw_next_value4 <= 32'd100000000;
				dataw_counter_sdphydataw_next_value_ce4 <= 1'd1;
				sdphydataw_next_state <= 3'd6;
			end else begin
				if ((dataw_counter == 1'd0)) begin
					dataw_crc_timeout_sdphydataw_next_value5 <= 1'd1;
					dataw_crc_timeout_sdphydataw_next_value_ce5 <= 1'd1;
					dataw_timeout_count_sdphydataw_next_value6 <= (dataw_timeout_count + 1'd1);
					dataw_timeout_count_sdphydataw_next_value_ce6 <= 1'd1;
					dataw_sink_ready <= 1'd1;
					sdphydataw_next_state <= 1'd0;
				end
			end
		end
		3'd6: begin
			dataw_pads_out_payload_clk <= 1'd1;
			dataw_counter_sdphydataw_next_value4 <= (dataw_counter - 1'd1);
			dataw_counter_sdphydataw_next_value_ce4 <= 1'd1;
			if ((dataw_pads_in_pads_in_valid & dataw_pads_in_pads_in_payload_data_i[0])) begin
				dataw_sink_ready <= 1'd1;
				sdphydataw_next_state <= 1'd0;
			end else begin
				if ((dataw_counter == 1'd0)) begin
					dataw_busy_timeout_sdphydataw_next_value7 <= 1'd1;
					dataw_busy_timeout_sdphydataw_next_value_ce7 <= 1'd1;
					dataw_timeout_count_sdphydataw_next_value6 <= (dataw_timeout_count + 1'd1);
					dataw_timeout_count_sdphydataw_next_value_ce6 <= 1'd1;
					dataw_sink_ready <= 1'd1;
					sdphydataw_next_state <= 1'd0;
				end
			end
		end
		default: begin
			dataw_accepted1_sdphydataw_next_value0 <= 1'd0;
			dataw_accepted1_sdphydataw_next_value_ce0 <= 1'd1;
			dataw_crc_error_sdphydataw_next_value1 <= 1'd0;
			dataw_crc_error_sdphydataw_next_value_ce1 <= 1'd1;
			dataw_write_error_sdphydataw_next_value2 <= 1'd0;
			dataw_write_error_sdphydataw_next_value_ce2 <= 1'd1;
			dataw_count_sdphydataw_next_value3 <= 1'd0;
			dataw_count_sdphydataw_next_value_ce3 <= 1'd1;
			dataw_counter_sdphydataw_next_value4 <= 32'd100000000;
			dataw_counter_sdphydataw_next_value_ce4 <= 1'd1;
			if ((dataw_sink_valid & dataw_pads_out_ready)) begin
				sdphydataw_next_state <= 1'd1;
			end
		end
	endcase
// synthesis translate_off
	dummy_d_4 <= dummy_s;
// synthesis translate_on
end
assign datar_datar_pads_in_valid = datar_pads_in_pads_in_valid;
assign datar_pads_in_pads_in_ready = datar_datar_pads_in_ready;
assign datar_datar_pads_in_first = datar_pads_in_pads_in_first;
assign datar_datar_pads_in_last = datar_pads_in_pads_in_last;
assign datar_datar_pads_in_payload_clk = datar_pads_in_pads_in_payload_clk;
assign datar_datar_pads_in_payload_cmd_i = datar_pads_in_pads_in_payload_cmd_i;
assign datar_datar_pads_in_payload_cmd_o = datar_pads_in_pads_in_payload_cmd_o;
assign datar_datar_pads_in_payload_cmd_oe = datar_pads_in_pads_in_payload_cmd_oe;
assign datar_datar_pads_in_payload_data_i = datar_pads_in_pads_in_payload_data_i;
assign datar_datar_pads_in_payload_data_o = datar_pads_in_pads_in_payload_data_o;
assign datar_datar_pads_in_payload_data_oe = datar_pads_in_pads_in_payload_data_oe;
assign datar_datar_pads_in_payload_data_i_ce = datar_pads_in_pads_in_payload_data_i_ce;
assign datar_datar_start = (datar_datar_pads_in_payload_data_i[3:0] == 1'd0);
assign datar_datar_converter_converter_sink_valid = (datar_datar_pads_in_valid & datar_datar_run);
assign datar_datar_converter_converter_sink_payload_data = datar_datar_pads_in_payload_data_i[3:0];
assign datar_datar_buf_sink_sink_valid = datar_datar_converter_source_source_valid;
assign datar_datar_converter_source_source_ready = datar_datar_buf_sink_sink_ready;
assign datar_datar_buf_sink_sink_first = datar_datar_converter_source_source_first;
assign datar_datar_buf_sink_sink_last = datar_datar_converter_source_source_last;
assign datar_datar_buf_sink_sink_payload_data = datar_datar_converter_source_source_payload_data;
assign datar_datar_source_valid = datar_datar_buf_source_source_valid;
assign datar_datar_buf_source_source_ready = datar_datar_source_ready;
assign datar_datar_source_first = datar_datar_buf_source_source_first;
assign datar_datar_source_last = datar_datar_buf_source_source_last;
assign datar_datar_source_payload_data = datar_datar_buf_source_source_payload_data;
assign datar_datar_converter_source_source_valid = datar_datar_converter_converter_source_valid;
assign datar_datar_converter_converter_source_ready = datar_datar_converter_source_source_ready;
assign datar_datar_converter_source_source_first = datar_datar_converter_converter_source_first;
assign datar_datar_converter_source_source_last = datar_datar_converter_converter_source_last;
assign datar_datar_converter_source_source_payload_data = datar_datar_converter_converter_source_payload_data;
assign datar_datar_converter_converter_sink_ready = ((~datar_datar_converter_converter_strobe_all) | datar_datar_converter_converter_source_ready);
assign datar_datar_converter_converter_source_valid = datar_datar_converter_converter_strobe_all;
assign datar_datar_converter_converter_load_part = (datar_datar_converter_converter_sink_valid & datar_datar_converter_converter_sink_ready);
assign datar_datar_buf_pipe_valid_sink_ready = ((~datar_datar_buf_pipe_valid_source_valid) | datar_datar_buf_pipe_valid_source_ready);
assign datar_datar_buf_pipe_valid_sink_valid = datar_datar_buf_sink_sink_valid;
assign datar_datar_buf_sink_sink_ready = datar_datar_buf_pipe_valid_sink_ready;
assign datar_datar_buf_pipe_valid_sink_first = datar_datar_buf_sink_sink_first;
assign datar_datar_buf_pipe_valid_sink_last = datar_datar_buf_sink_sink_last;
assign datar_datar_buf_pipe_valid_sink_payload_data = datar_datar_buf_sink_sink_payload_data;
assign datar_datar_buf_source_source_valid = datar_datar_buf_pipe_valid_source_valid;
assign datar_datar_buf_pipe_valid_source_ready = datar_datar_buf_source_source_ready;
assign datar_datar_buf_source_source_first = datar_datar_buf_pipe_valid_source_first;
assign datar_datar_buf_source_source_last = datar_datar_buf_pipe_valid_source_last;
assign datar_datar_buf_source_source_payload_data = datar_datar_buf_pipe_valid_source_payload_data;

// synthesis translate_off
reg dummy_d_5;
// synthesis translate_on
always @(*) begin
	datar_pads_out_payload_clk <= 1'd0;
	datar_sink_ready <= 1'd0;
	datar_source_source_valid <= 1'd0;
	datar_source_source_first <= 1'd0;
	datar_source_source_last <= 1'd0;
	datar_source_source_payload_data <= 8'd0;
	datar_source_source_payload_status <= 3'd0;
	datar_stop <= 1'd0;
	datar_datar_source_ready <= 1'd0;
	sdphydatar_next_state <= 3'd0;
	datar_count_sdphydatar_next_value0 <= 10'd0;
	datar_count_sdphydatar_next_value_ce0 <= 1'd0;
	datar_timeout_sdphydatar_next_value1 <= 32'd0;
	datar_timeout_sdphydatar_next_value_ce1 <= 1'd0;
	datar_datar_reset_sdphydatar_next_value2 <= 1'd0;
	datar_datar_reset_sdphydatar_next_value_ce2 <= 1'd0;
	sdphydatar_next_state <= sdphydatar_state;
	case (sdphydatar_state)
		1'd1: begin
			datar_pads_out_payload_clk <= 1'd1;
			datar_datar_reset_sdphydatar_next_value2 <= 1'd0;
			datar_datar_reset_sdphydatar_next_value_ce2 <= 1'd1;
			datar_timeout_sdphydatar_next_value1 <= (datar_timeout - 1'd1);
			datar_timeout_sdphydatar_next_value_ce1 <= 1'd1;
			if (datar_datar_source_valid) begin
				sdphydatar_next_state <= 2'd2;
			end
			datar_timeout_sdphydatar_next_value1 <= (datar_timeout - 1'd1);
			datar_timeout_sdphydatar_next_value_ce1 <= 1'd1;
			if ((datar_timeout == 1'd0)) begin
				datar_sink_ready <= 1'd1;
				sdphydatar_next_state <= 3'd4;
			end
		end
		2'd2: begin
			datar_pads_out_payload_clk <= 1'd1;
			datar_source_source_valid <= datar_datar_source_valid;
			datar_source_source_payload_status <= 1'd0;
			datar_source_source_first <= (datar_count == 1'd0);
			datar_source_source_last <= (datar_count == ((datar_block_length_latched + 4'd8) - 1'd1));
			datar_source_source_payload_data <= datar_datar_source_payload_data;
			if (datar_source_source_valid) begin
				if (datar_source_source_ready) begin
					datar_datar_source_ready <= 1'd1;
					datar_count_sdphydatar_next_value0 <= (datar_count + 1'd1);
					datar_count_sdphydatar_next_value_ce0 <= 1'd1;
					if (datar_source_source_last) begin
						datar_sink_ready <= 1'd1;
						if (datar_sink_last) begin
							datar_count_sdphydatar_next_value0 <= 1'd0;
							datar_count_sdphydatar_next_value_ce0 <= 1'd1;
							sdphydatar_next_state <= 2'd3;
						end else begin
							sdphydatar_next_state <= 1'd0;
						end
					end
				end else begin
					datar_stop <= 1'd1;
				end
			end
			datar_timeout_sdphydatar_next_value1 <= (datar_timeout - 1'd1);
			datar_timeout_sdphydatar_next_value_ce1 <= 1'd1;
			if ((datar_timeout == 1'd0)) begin
				datar_sink_ready <= 1'd1;
				sdphydatar_next_state <= 3'd4;
			end
		end
		2'd3: begin
			datar_pads_out_payload_clk <= 1'd1;
			if (datar_pads_out_ready) begin
				datar_count_sdphydatar_next_value0 <= (datar_count + 1'd1);
				datar_count_sdphydatar_next_value_ce0 <= 1'd1;
				if ((datar_count == 6'd39)) begin
					sdphydatar_next_state <= 1'd0;
				end
			end
		end
		3'd4: begin
			datar_source_source_valid <= 1'd1;
			datar_source_source_payload_status <= 1'd1;
			datar_source_source_last <= 1'd1;
			if (datar_source_source_ready) begin
				sdphydatar_next_state <= 1'd0;
			end
		end
		default: begin
			datar_count_sdphydatar_next_value0 <= 1'd0;
			datar_count_sdphydatar_next_value_ce0 <= 1'd1;
			if ((datar_sink_valid & datar_pads_out_ready)) begin
				datar_pads_out_payload_clk <= 1'd1;
				datar_timeout_sdphydatar_next_value1 <= 32'd100000000;
				datar_timeout_sdphydatar_next_value_ce1 <= 1'd1;
				datar_count_sdphydatar_next_value0 <= 1'd0;
				datar_count_sdphydatar_next_value_ce0 <= 1'd1;
				datar_datar_reset_sdphydatar_next_value2 <= 1'd1;
				datar_datar_reset_sdphydatar_next_value_ce2 <= 1'd1;
				sdphydatar_next_state <= 1'd1;
			end
		end
	endcase
// synthesis translate_off
	dummy_d_5 <= dummy_s;
// synthesis translate_on
end
assign sdpads_data_i_ce = (clk_i & (~clk_i_d));
assign core_crc16_inserter_sink_valid = core_sink_sink_valid0;
assign core_sink_sink_ready0 = core_crc16_inserter_sink_ready;
assign core_crc16_inserter_sink_first = core_sink_sink_first0;
assign core_crc16_inserter_sink_last = core_sink_sink_last0;
assign core_crc16_inserter_sink_payload_data = core_sink_sink_payload_data0;
assign core_source_source_valid0 = core_source_source_valid1;
assign core_source_source_ready1 = core_source_source_ready0;
assign core_source_source_first0 = core_source_source_first1;
assign core_source_source_last0 = core_source_source_last1;
assign core_source_source_payload_data0 = core_source_source_payload_data1;
assign core_cmd_type1 = core_cmd_type0;
assign core_data_type = core_cmd_command_data_type;
assign core_cmd = core_cmd_command_cmd;
assign core_done0 = core_cmd_done;
assign core_error0 = core_cmd_error;
assign core_cmd_event_timeout = core_cmd_timeout;
assign core_cmd_event_crc = 1'd0;
assign core_done1 = core_data_done;
assign core_error1 = core_data_error;
assign core_data_event_timeout = core_data_timeout;
assign core_data_event_crc = 1'd0;
assign core_crc7_inserter_din = {1'd0, 1'd1, core_cmd, core_cmd_argument_storage};
assign core_crc7_inserter_reset = 1'd1;
assign core_crc7_inserter_enable = 1'd1;
assign core_crc7_inserter_reg1 = {core_crc7_inserter_reg0[5], core_crc7_inserter_reg0[4], core_crc7_inserter_reg0[3], (core_crc7_inserter_reg0[2] ^ (core_crc7_inserter_din[39] ^ core_crc7_inserter_reg0[6])), core_crc7_inserter_reg0[1], core_crc7_inserter_reg0[0], (core_crc7_inserter_din[39] ^ core_crc7_inserter_reg0[6])};
assign core_crc7_inserter_reg2 = {core_crc7_inserter_reg1[5], core_crc7_inserter_reg1[4], core_crc7_inserter_reg1[3], (core_crc7_inserter_reg1[2] ^ (core_crc7_inserter_din[38] ^ core_crc7_inserter_reg1[6])), core_crc7_inserter_reg1[1], core_crc7_inserter_reg1[0], (core_crc7_inserter_din[38] ^ core_crc7_inserter_reg1[6])};
assign core_crc7_inserter_reg3 = {core_crc7_inserter_reg2[5], core_crc7_inserter_reg2[4], core_crc7_inserter_reg2[3], (core_crc7_inserter_reg2[2] ^ (core_crc7_inserter_din[37] ^ core_crc7_inserter_reg2[6])), core_crc7_inserter_reg2[1], core_crc7_inserter_reg2[0], (core_crc7_inserter_din[37] ^ core_crc7_inserter_reg2[6])};
assign core_crc7_inserter_reg4 = {core_crc7_inserter_reg3[5], core_crc7_inserter_reg3[4], core_crc7_inserter_reg3[3], (core_crc7_inserter_reg3[2] ^ (core_crc7_inserter_din[36] ^ core_crc7_inserter_reg3[6])), core_crc7_inserter_reg3[1], core_crc7_inserter_reg3[0], (core_crc7_inserter_din[36] ^ core_crc7_inserter_reg3[6])};
assign core_crc7_inserter_reg5 = {core_crc7_inserter_reg4[5], core_crc7_inserter_reg4[4], core_crc7_inserter_reg4[3], (core_crc7_inserter_reg4[2] ^ (core_crc7_inserter_din[35] ^ core_crc7_inserter_reg4[6])), core_crc7_inserter_reg4[1], core_crc7_inserter_reg4[0], (core_crc7_inserter_din[35] ^ core_crc7_inserter_reg4[6])};
assign core_crc7_inserter_reg6 = {core_crc7_inserter_reg5[5], core_crc7_inserter_reg5[4], core_crc7_inserter_reg5[3], (core_crc7_inserter_reg5[2] ^ (core_crc7_inserter_din[34] ^ core_crc7_inserter_reg5[6])), core_crc7_inserter_reg5[1], core_crc7_inserter_reg5[0], (core_crc7_inserter_din[34] ^ core_crc7_inserter_reg5[6])};
assign core_crc7_inserter_reg7 = {core_crc7_inserter_reg6[5], core_crc7_inserter_reg6[4], core_crc7_inserter_reg6[3], (core_crc7_inserter_reg6[2] ^ (core_crc7_inserter_din[33] ^ core_crc7_inserter_reg6[6])), core_crc7_inserter_reg6[1], core_crc7_inserter_reg6[0], (core_crc7_inserter_din[33] ^ core_crc7_inserter_reg6[6])};
assign core_crc7_inserter_reg8 = {core_crc7_inserter_reg7[5], core_crc7_inserter_reg7[4], core_crc7_inserter_reg7[3], (core_crc7_inserter_reg7[2] ^ (core_crc7_inserter_din[32] ^ core_crc7_inserter_reg7[6])), core_crc7_inserter_reg7[1], core_crc7_inserter_reg7[0], (core_crc7_inserter_din[32] ^ core_crc7_inserter_reg7[6])};
assign core_crc7_inserter_reg9 = {core_crc7_inserter_reg8[5], core_crc7_inserter_reg8[4], core_crc7_inserter_reg8[3], (core_crc7_inserter_reg8[2] ^ (core_crc7_inserter_din[31] ^ core_crc7_inserter_reg8[6])), core_crc7_inserter_reg8[1], core_crc7_inserter_reg8[0], (core_crc7_inserter_din[31] ^ core_crc7_inserter_reg8[6])};
assign core_crc7_inserter_reg10 = {core_crc7_inserter_reg9[5], core_crc7_inserter_reg9[4], core_crc7_inserter_reg9[3], (core_crc7_inserter_reg9[2] ^ (core_crc7_inserter_din[30] ^ core_crc7_inserter_reg9[6])), core_crc7_inserter_reg9[1], core_crc7_inserter_reg9[0], (core_crc7_inserter_din[30] ^ core_crc7_inserter_reg9[6])};
assign core_crc7_inserter_reg11 = {core_crc7_inserter_reg10[5], core_crc7_inserter_reg10[4], core_crc7_inserter_reg10[3], (core_crc7_inserter_reg10[2] ^ (core_crc7_inserter_din[29] ^ core_crc7_inserter_reg10[6])), core_crc7_inserter_reg10[1], core_crc7_inserter_reg10[0], (core_crc7_inserter_din[29] ^ core_crc7_inserter_reg10[6])};
assign core_crc7_inserter_reg12 = {core_crc7_inserter_reg11[5], core_crc7_inserter_reg11[4], core_crc7_inserter_reg11[3], (core_crc7_inserter_reg11[2] ^ (core_crc7_inserter_din[28] ^ core_crc7_inserter_reg11[6])), core_crc7_inserter_reg11[1], core_crc7_inserter_reg11[0], (core_crc7_inserter_din[28] ^ core_crc7_inserter_reg11[6])};
assign core_crc7_inserter_reg13 = {core_crc7_inserter_reg12[5], core_crc7_inserter_reg12[4], core_crc7_inserter_reg12[3], (core_crc7_inserter_reg12[2] ^ (core_crc7_inserter_din[27] ^ core_crc7_inserter_reg12[6])), core_crc7_inserter_reg12[1], core_crc7_inserter_reg12[0], (core_crc7_inserter_din[27] ^ core_crc7_inserter_reg12[6])};
assign core_crc7_inserter_reg14 = {core_crc7_inserter_reg13[5], core_crc7_inserter_reg13[4], core_crc7_inserter_reg13[3], (core_crc7_inserter_reg13[2] ^ (core_crc7_inserter_din[26] ^ core_crc7_inserter_reg13[6])), core_crc7_inserter_reg13[1], core_crc7_inserter_reg13[0], (core_crc7_inserter_din[26] ^ core_crc7_inserter_reg13[6])};
assign core_crc7_inserter_reg15 = {core_crc7_inserter_reg14[5], core_crc7_inserter_reg14[4], core_crc7_inserter_reg14[3], (core_crc7_inserter_reg14[2] ^ (core_crc7_inserter_din[25] ^ core_crc7_inserter_reg14[6])), core_crc7_inserter_reg14[1], core_crc7_inserter_reg14[0], (core_crc7_inserter_din[25] ^ core_crc7_inserter_reg14[6])};
assign core_crc7_inserter_reg16 = {core_crc7_inserter_reg15[5], core_crc7_inserter_reg15[4], core_crc7_inserter_reg15[3], (core_crc7_inserter_reg15[2] ^ (core_crc7_inserter_din[24] ^ core_crc7_inserter_reg15[6])), core_crc7_inserter_reg15[1], core_crc7_inserter_reg15[0], (core_crc7_inserter_din[24] ^ core_crc7_inserter_reg15[6])};
assign core_crc7_inserter_reg17 = {core_crc7_inserter_reg16[5], core_crc7_inserter_reg16[4], core_crc7_inserter_reg16[3], (core_crc7_inserter_reg16[2] ^ (core_crc7_inserter_din[23] ^ core_crc7_inserter_reg16[6])), core_crc7_inserter_reg16[1], core_crc7_inserter_reg16[0], (core_crc7_inserter_din[23] ^ core_crc7_inserter_reg16[6])};
assign core_crc7_inserter_reg18 = {core_crc7_inserter_reg17[5], core_crc7_inserter_reg17[4], core_crc7_inserter_reg17[3], (core_crc7_inserter_reg17[2] ^ (core_crc7_inserter_din[22] ^ core_crc7_inserter_reg17[6])), core_crc7_inserter_reg17[1], core_crc7_inserter_reg17[0], (core_crc7_inserter_din[22] ^ core_crc7_inserter_reg17[6])};
assign core_crc7_inserter_reg19 = {core_crc7_inserter_reg18[5], core_crc7_inserter_reg18[4], core_crc7_inserter_reg18[3], (core_crc7_inserter_reg18[2] ^ (core_crc7_inserter_din[21] ^ core_crc7_inserter_reg18[6])), core_crc7_inserter_reg18[1], core_crc7_inserter_reg18[0], (core_crc7_inserter_din[21] ^ core_crc7_inserter_reg18[6])};
assign core_crc7_inserter_reg20 = {core_crc7_inserter_reg19[5], core_crc7_inserter_reg19[4], core_crc7_inserter_reg19[3], (core_crc7_inserter_reg19[2] ^ (core_crc7_inserter_din[20] ^ core_crc7_inserter_reg19[6])), core_crc7_inserter_reg19[1], core_crc7_inserter_reg19[0], (core_crc7_inserter_din[20] ^ core_crc7_inserter_reg19[6])};
assign core_crc7_inserter_reg21 = {core_crc7_inserter_reg20[5], core_crc7_inserter_reg20[4], core_crc7_inserter_reg20[3], (core_crc7_inserter_reg20[2] ^ (core_crc7_inserter_din[19] ^ core_crc7_inserter_reg20[6])), core_crc7_inserter_reg20[1], core_crc7_inserter_reg20[0], (core_crc7_inserter_din[19] ^ core_crc7_inserter_reg20[6])};
assign core_crc7_inserter_reg22 = {core_crc7_inserter_reg21[5], core_crc7_inserter_reg21[4], core_crc7_inserter_reg21[3], (core_crc7_inserter_reg21[2] ^ (core_crc7_inserter_din[18] ^ core_crc7_inserter_reg21[6])), core_crc7_inserter_reg21[1], core_crc7_inserter_reg21[0], (core_crc7_inserter_din[18] ^ core_crc7_inserter_reg21[6])};
assign core_crc7_inserter_reg23 = {core_crc7_inserter_reg22[5], core_crc7_inserter_reg22[4], core_crc7_inserter_reg22[3], (core_crc7_inserter_reg22[2] ^ (core_crc7_inserter_din[17] ^ core_crc7_inserter_reg22[6])), core_crc7_inserter_reg22[1], core_crc7_inserter_reg22[0], (core_crc7_inserter_din[17] ^ core_crc7_inserter_reg22[6])};
assign core_crc7_inserter_reg24 = {core_crc7_inserter_reg23[5], core_crc7_inserter_reg23[4], core_crc7_inserter_reg23[3], (core_crc7_inserter_reg23[2] ^ (core_crc7_inserter_din[16] ^ core_crc7_inserter_reg23[6])), core_crc7_inserter_reg23[1], core_crc7_inserter_reg23[0], (core_crc7_inserter_din[16] ^ core_crc7_inserter_reg23[6])};
assign core_crc7_inserter_reg25 = {core_crc7_inserter_reg24[5], core_crc7_inserter_reg24[4], core_crc7_inserter_reg24[3], (core_crc7_inserter_reg24[2] ^ (core_crc7_inserter_din[15] ^ core_crc7_inserter_reg24[6])), core_crc7_inserter_reg24[1], core_crc7_inserter_reg24[0], (core_crc7_inserter_din[15] ^ core_crc7_inserter_reg24[6])};
assign core_crc7_inserter_reg26 = {core_crc7_inserter_reg25[5], core_crc7_inserter_reg25[4], core_crc7_inserter_reg25[3], (core_crc7_inserter_reg25[2] ^ (core_crc7_inserter_din[14] ^ core_crc7_inserter_reg25[6])), core_crc7_inserter_reg25[1], core_crc7_inserter_reg25[0], (core_crc7_inserter_din[14] ^ core_crc7_inserter_reg25[6])};
assign core_crc7_inserter_reg27 = {core_crc7_inserter_reg26[5], core_crc7_inserter_reg26[4], core_crc7_inserter_reg26[3], (core_crc7_inserter_reg26[2] ^ (core_crc7_inserter_din[13] ^ core_crc7_inserter_reg26[6])), core_crc7_inserter_reg26[1], core_crc7_inserter_reg26[0], (core_crc7_inserter_din[13] ^ core_crc7_inserter_reg26[6])};
assign core_crc7_inserter_reg28 = {core_crc7_inserter_reg27[5], core_crc7_inserter_reg27[4], core_crc7_inserter_reg27[3], (core_crc7_inserter_reg27[2] ^ (core_crc7_inserter_din[12] ^ core_crc7_inserter_reg27[6])), core_crc7_inserter_reg27[1], core_crc7_inserter_reg27[0], (core_crc7_inserter_din[12] ^ core_crc7_inserter_reg27[6])};
assign core_crc7_inserter_reg29 = {core_crc7_inserter_reg28[5], core_crc7_inserter_reg28[4], core_crc7_inserter_reg28[3], (core_crc7_inserter_reg28[2] ^ (core_crc7_inserter_din[11] ^ core_crc7_inserter_reg28[6])), core_crc7_inserter_reg28[1], core_crc7_inserter_reg28[0], (core_crc7_inserter_din[11] ^ core_crc7_inserter_reg28[6])};
assign core_crc7_inserter_reg30 = {core_crc7_inserter_reg29[5], core_crc7_inserter_reg29[4], core_crc7_inserter_reg29[3], (core_crc7_inserter_reg29[2] ^ (core_crc7_inserter_din[10] ^ core_crc7_inserter_reg29[6])), core_crc7_inserter_reg29[1], core_crc7_inserter_reg29[0], (core_crc7_inserter_din[10] ^ core_crc7_inserter_reg29[6])};
assign core_crc7_inserter_reg31 = {core_crc7_inserter_reg30[5], core_crc7_inserter_reg30[4], core_crc7_inserter_reg30[3], (core_crc7_inserter_reg30[2] ^ (core_crc7_inserter_din[9] ^ core_crc7_inserter_reg30[6])), core_crc7_inserter_reg30[1], core_crc7_inserter_reg30[0], (core_crc7_inserter_din[9] ^ core_crc7_inserter_reg30[6])};
assign core_crc7_inserter_reg32 = {core_crc7_inserter_reg31[5], core_crc7_inserter_reg31[4], core_crc7_inserter_reg31[3], (core_crc7_inserter_reg31[2] ^ (core_crc7_inserter_din[8] ^ core_crc7_inserter_reg31[6])), core_crc7_inserter_reg31[1], core_crc7_inserter_reg31[0], (core_crc7_inserter_din[8] ^ core_crc7_inserter_reg31[6])};
assign core_crc7_inserter_reg33 = {core_crc7_inserter_reg32[5], core_crc7_inserter_reg32[4], core_crc7_inserter_reg32[3], (core_crc7_inserter_reg32[2] ^ (core_crc7_inserter_din[7] ^ core_crc7_inserter_reg32[6])), core_crc7_inserter_reg32[1], core_crc7_inserter_reg32[0], (core_crc7_inserter_din[7] ^ core_crc7_inserter_reg32[6])};
assign core_crc7_inserter_reg34 = {core_crc7_inserter_reg33[5], core_crc7_inserter_reg33[4], core_crc7_inserter_reg33[3], (core_crc7_inserter_reg33[2] ^ (core_crc7_inserter_din[6] ^ core_crc7_inserter_reg33[6])), core_crc7_inserter_reg33[1], core_crc7_inserter_reg33[0], (core_crc7_inserter_din[6] ^ core_crc7_inserter_reg33[6])};
assign core_crc7_inserter_reg35 = {core_crc7_inserter_reg34[5], core_crc7_inserter_reg34[4], core_crc7_inserter_reg34[3], (core_crc7_inserter_reg34[2] ^ (core_crc7_inserter_din[5] ^ core_crc7_inserter_reg34[6])), core_crc7_inserter_reg34[1], core_crc7_inserter_reg34[0], (core_crc7_inserter_din[5] ^ core_crc7_inserter_reg34[6])};
assign core_crc7_inserter_reg36 = {core_crc7_inserter_reg35[5], core_crc7_inserter_reg35[4], core_crc7_inserter_reg35[3], (core_crc7_inserter_reg35[2] ^ (core_crc7_inserter_din[4] ^ core_crc7_inserter_reg35[6])), core_crc7_inserter_reg35[1], core_crc7_inserter_reg35[0], (core_crc7_inserter_din[4] ^ core_crc7_inserter_reg35[6])};
assign core_crc7_inserter_reg37 = {core_crc7_inserter_reg36[5], core_crc7_inserter_reg36[4], core_crc7_inserter_reg36[3], (core_crc7_inserter_reg36[2] ^ (core_crc7_inserter_din[3] ^ core_crc7_inserter_reg36[6])), core_crc7_inserter_reg36[1], core_crc7_inserter_reg36[0], (core_crc7_inserter_din[3] ^ core_crc7_inserter_reg36[6])};
assign core_crc7_inserter_reg38 = {core_crc7_inserter_reg37[5], core_crc7_inserter_reg37[4], core_crc7_inserter_reg37[3], (core_crc7_inserter_reg37[2] ^ (core_crc7_inserter_din[2] ^ core_crc7_inserter_reg37[6])), core_crc7_inserter_reg37[1], core_crc7_inserter_reg37[0], (core_crc7_inserter_din[2] ^ core_crc7_inserter_reg37[6])};
assign core_crc7_inserter_reg39 = {core_crc7_inserter_reg38[5], core_crc7_inserter_reg38[4], core_crc7_inserter_reg38[3], (core_crc7_inserter_reg38[2] ^ (core_crc7_inserter_din[1] ^ core_crc7_inserter_reg38[6])), core_crc7_inserter_reg38[1], core_crc7_inserter_reg38[0], (core_crc7_inserter_din[1] ^ core_crc7_inserter_reg38[6])};
assign core_crc7_inserter_reg40 = {core_crc7_inserter_reg39[5], core_crc7_inserter_reg39[4], core_crc7_inserter_reg39[3], (core_crc7_inserter_reg39[2] ^ (core_crc7_inserter_din[0] ^ core_crc7_inserter_reg39[6])), core_crc7_inserter_reg39[1], core_crc7_inserter_reg39[0], (core_crc7_inserter_din[0] ^ core_crc7_inserter_reg39[6])};

// synthesis translate_off
reg dummy_d_6;
// synthesis translate_on
always @(*) begin
	core_crc7_inserter_crc <= 7'd0;
	if (core_crc7_inserter_enable) begin
		core_crc7_inserter_crc <= core_crc7_inserter_reg40;
	end else begin
		core_crc7_inserter_crc <= core_crc7_inserter_reg0;
	end
// synthesis translate_off
	dummy_d_6 <= dummy_s;
// synthesis translate_on
end
assign core_crc16_inserter_crc0_reset = ((core_crc16_inserter_source_valid & core_crc16_inserter_source_ready) & core_crc16_inserter_source_last);
assign core_crc16_inserter_crc0_enable = (core_crc16_inserter_sink_valid & core_crc16_inserter_sink_ready);

// synthesis translate_off
reg dummy_d_7;
// synthesis translate_on
always @(*) begin
	core_crc16_inserter_crc0_din <= 2'd0;
	core_crc16_inserter_crc0_din[0] <= core_crc16_inserter_sink_payload_data[0];
	core_crc16_inserter_crc0_din[1] <= core_crc16_inserter_sink_payload_data[4];
// synthesis translate_off
	dummy_d_7 <= dummy_s;
// synthesis translate_on
end
assign core_crc16_inserter_crc1_reset = ((core_crc16_inserter_source_valid & core_crc16_inserter_source_ready) & core_crc16_inserter_source_last);
assign core_crc16_inserter_crc1_enable = (core_crc16_inserter_sink_valid & core_crc16_inserter_sink_ready);

// synthesis translate_off
reg dummy_d_8;
// synthesis translate_on
always @(*) begin
	core_crc16_inserter_crc1_din <= 2'd0;
	core_crc16_inserter_crc1_din[0] <= core_crc16_inserter_sink_payload_data[1];
	core_crc16_inserter_crc1_din[1] <= core_crc16_inserter_sink_payload_data[5];
// synthesis translate_off
	dummy_d_8 <= dummy_s;
// synthesis translate_on
end
assign core_crc16_inserter_crc2_reset = ((core_crc16_inserter_source_valid & core_crc16_inserter_source_ready) & core_crc16_inserter_source_last);
assign core_crc16_inserter_crc2_enable = (core_crc16_inserter_sink_valid & core_crc16_inserter_sink_ready);

// synthesis translate_off
reg dummy_d_9;
// synthesis translate_on
always @(*) begin
	core_crc16_inserter_crc2_din <= 2'd0;
	core_crc16_inserter_crc2_din[0] <= core_crc16_inserter_sink_payload_data[2];
	core_crc16_inserter_crc2_din[1] <= core_crc16_inserter_sink_payload_data[6];
// synthesis translate_off
	dummy_d_9 <= dummy_s;
// synthesis translate_on
end
assign core_crc16_inserter_crc3_reset = ((core_crc16_inserter_source_valid & core_crc16_inserter_source_ready) & core_crc16_inserter_source_last);
assign core_crc16_inserter_crc3_enable = (core_crc16_inserter_sink_valid & core_crc16_inserter_sink_ready);

// synthesis translate_off
reg dummy_d_10;
// synthesis translate_on
always @(*) begin
	core_crc16_inserter_crc3_din <= 2'd0;
	core_crc16_inserter_crc3_din[0] <= core_crc16_inserter_sink_payload_data[3];
	core_crc16_inserter_crc3_din[1] <= core_crc16_inserter_sink_payload_data[7];
// synthesis translate_off
	dummy_d_10 <= dummy_s;
// synthesis translate_on
end
assign core_crc16_inserter_crc0_reg1 = {core_crc16_inserter_crc0_reg0[14], core_crc16_inserter_crc0_reg0[13], core_crc16_inserter_crc0_reg0[12], (core_crc16_inserter_crc0_reg0[11] ^ (core_crc16_inserter_crc0_din[1] ^ core_crc16_inserter_crc0_reg0[15])), core_crc16_inserter_crc0_reg0[10], core_crc16_inserter_crc0_reg0[9], core_crc16_inserter_crc0_reg0[8], core_crc16_inserter_crc0_reg0[7], core_crc16_inserter_crc0_reg0[6], core_crc16_inserter_crc0_reg0[5], (core_crc16_inserter_crc0_reg0[4] ^ (core_crc16_inserter_crc0_din[1] ^ core_crc16_inserter_crc0_reg0[15])), core_crc16_inserter_crc0_reg0[3], core_crc16_inserter_crc0_reg0[2], core_crc16_inserter_crc0_reg0[1], core_crc16_inserter_crc0_reg0[0], (core_crc16_inserter_crc0_din[1] ^ core_crc16_inserter_crc0_reg0[15])};
assign core_crc16_inserter_crc0_reg2 = {core_crc16_inserter_crc0_reg1[14], core_crc16_inserter_crc0_reg1[13], core_crc16_inserter_crc0_reg1[12], (core_crc16_inserter_crc0_reg1[11] ^ (core_crc16_inserter_crc0_din[0] ^ core_crc16_inserter_crc0_reg1[15])), core_crc16_inserter_crc0_reg1[10], core_crc16_inserter_crc0_reg1[9], core_crc16_inserter_crc0_reg1[8], core_crc16_inserter_crc0_reg1[7], core_crc16_inserter_crc0_reg1[6], core_crc16_inserter_crc0_reg1[5], (core_crc16_inserter_crc0_reg1[4] ^ (core_crc16_inserter_crc0_din[0] ^ core_crc16_inserter_crc0_reg1[15])), core_crc16_inserter_crc0_reg1[3], core_crc16_inserter_crc0_reg1[2], core_crc16_inserter_crc0_reg1[1], core_crc16_inserter_crc0_reg1[0], (core_crc16_inserter_crc0_din[0] ^ core_crc16_inserter_crc0_reg1[15])};

// synthesis translate_off
reg dummy_d_11;
// synthesis translate_on
always @(*) begin
	core_crc16_inserter_crc0_crc <= 16'd0;
	if (core_crc16_inserter_crc0_enable) begin
		core_crc16_inserter_crc0_crc <= core_crc16_inserter_crc0_reg2;
	end else begin
		core_crc16_inserter_crc0_crc <= core_crc16_inserter_crc0_reg0;
	end
// synthesis translate_off
	dummy_d_11 <= dummy_s;
// synthesis translate_on
end
assign core_crc16_inserter_crc1_reg1 = {core_crc16_inserter_crc1_reg0[14], core_crc16_inserter_crc1_reg0[13], core_crc16_inserter_crc1_reg0[12], (core_crc16_inserter_crc1_reg0[11] ^ (core_crc16_inserter_crc1_din[1] ^ core_crc16_inserter_crc1_reg0[15])), core_crc16_inserter_crc1_reg0[10], core_crc16_inserter_crc1_reg0[9], core_crc16_inserter_crc1_reg0[8], core_crc16_inserter_crc1_reg0[7], core_crc16_inserter_crc1_reg0[6], core_crc16_inserter_crc1_reg0[5], (core_crc16_inserter_crc1_reg0[4] ^ (core_crc16_inserter_crc1_din[1] ^ core_crc16_inserter_crc1_reg0[15])), core_crc16_inserter_crc1_reg0[3], core_crc16_inserter_crc1_reg0[2], core_crc16_inserter_crc1_reg0[1], core_crc16_inserter_crc1_reg0[0], (core_crc16_inserter_crc1_din[1] ^ core_crc16_inserter_crc1_reg0[15])};
assign core_crc16_inserter_crc1_reg2 = {core_crc16_inserter_crc1_reg1[14], core_crc16_inserter_crc1_reg1[13], core_crc16_inserter_crc1_reg1[12], (core_crc16_inserter_crc1_reg1[11] ^ (core_crc16_inserter_crc1_din[0] ^ core_crc16_inserter_crc1_reg1[15])), core_crc16_inserter_crc1_reg1[10], core_crc16_inserter_crc1_reg1[9], core_crc16_inserter_crc1_reg1[8], core_crc16_inserter_crc1_reg1[7], core_crc16_inserter_crc1_reg1[6], core_crc16_inserter_crc1_reg1[5], (core_crc16_inserter_crc1_reg1[4] ^ (core_crc16_inserter_crc1_din[0] ^ core_crc16_inserter_crc1_reg1[15])), core_crc16_inserter_crc1_reg1[3], core_crc16_inserter_crc1_reg1[2], core_crc16_inserter_crc1_reg1[1], core_crc16_inserter_crc1_reg1[0], (core_crc16_inserter_crc1_din[0] ^ core_crc16_inserter_crc1_reg1[15])};

// synthesis translate_off
reg dummy_d_12;
// synthesis translate_on
always @(*) begin
	core_crc16_inserter_crc1_crc <= 16'd0;
	if (core_crc16_inserter_crc1_enable) begin
		core_crc16_inserter_crc1_crc <= core_crc16_inserter_crc1_reg2;
	end else begin
		core_crc16_inserter_crc1_crc <= core_crc16_inserter_crc1_reg0;
	end
// synthesis translate_off
	dummy_d_12 <= dummy_s;
// synthesis translate_on
end
assign core_crc16_inserter_crc2_reg1 = {core_crc16_inserter_crc2_reg0[14], core_crc16_inserter_crc2_reg0[13], core_crc16_inserter_crc2_reg0[12], (core_crc16_inserter_crc2_reg0[11] ^ (core_crc16_inserter_crc2_din[1] ^ core_crc16_inserter_crc2_reg0[15])), core_crc16_inserter_crc2_reg0[10], core_crc16_inserter_crc2_reg0[9], core_crc16_inserter_crc2_reg0[8], core_crc16_inserter_crc2_reg0[7], core_crc16_inserter_crc2_reg0[6], core_crc16_inserter_crc2_reg0[5], (core_crc16_inserter_crc2_reg0[4] ^ (core_crc16_inserter_crc2_din[1] ^ core_crc16_inserter_crc2_reg0[15])), core_crc16_inserter_crc2_reg0[3], core_crc16_inserter_crc2_reg0[2], core_crc16_inserter_crc2_reg0[1], core_crc16_inserter_crc2_reg0[0], (core_crc16_inserter_crc2_din[1] ^ core_crc16_inserter_crc2_reg0[15])};
assign core_crc16_inserter_crc2_reg2 = {core_crc16_inserter_crc2_reg1[14], core_crc16_inserter_crc2_reg1[13], core_crc16_inserter_crc2_reg1[12], (core_crc16_inserter_crc2_reg1[11] ^ (core_crc16_inserter_crc2_din[0] ^ core_crc16_inserter_crc2_reg1[15])), core_crc16_inserter_crc2_reg1[10], core_crc16_inserter_crc2_reg1[9], core_crc16_inserter_crc2_reg1[8], core_crc16_inserter_crc2_reg1[7], core_crc16_inserter_crc2_reg1[6], core_crc16_inserter_crc2_reg1[5], (core_crc16_inserter_crc2_reg1[4] ^ (core_crc16_inserter_crc2_din[0] ^ core_crc16_inserter_crc2_reg1[15])), core_crc16_inserter_crc2_reg1[3], core_crc16_inserter_crc2_reg1[2], core_crc16_inserter_crc2_reg1[1], core_crc16_inserter_crc2_reg1[0], (core_crc16_inserter_crc2_din[0] ^ core_crc16_inserter_crc2_reg1[15])};

// synthesis translate_off
reg dummy_d_13;
// synthesis translate_on
always @(*) begin
	core_crc16_inserter_crc2_crc <= 16'd0;
	if (core_crc16_inserter_crc2_enable) begin
		core_crc16_inserter_crc2_crc <= core_crc16_inserter_crc2_reg2;
	end else begin
		core_crc16_inserter_crc2_crc <= core_crc16_inserter_crc2_reg0;
	end
// synthesis translate_off
	dummy_d_13 <= dummy_s;
// synthesis translate_on
end
assign core_crc16_inserter_crc3_reg1 = {core_crc16_inserter_crc3_reg0[14], core_crc16_inserter_crc3_reg0[13], core_crc16_inserter_crc3_reg0[12], (core_crc16_inserter_crc3_reg0[11] ^ (core_crc16_inserter_crc3_din[1] ^ core_crc16_inserter_crc3_reg0[15])), core_crc16_inserter_crc3_reg0[10], core_crc16_inserter_crc3_reg0[9], core_crc16_inserter_crc3_reg0[8], core_crc16_inserter_crc3_reg0[7], core_crc16_inserter_crc3_reg0[6], core_crc16_inserter_crc3_reg0[5], (core_crc16_inserter_crc3_reg0[4] ^ (core_crc16_inserter_crc3_din[1] ^ core_crc16_inserter_crc3_reg0[15])), core_crc16_inserter_crc3_reg0[3], core_crc16_inserter_crc3_reg0[2], core_crc16_inserter_crc3_reg0[1], core_crc16_inserter_crc3_reg0[0], (core_crc16_inserter_crc3_din[1] ^ core_crc16_inserter_crc3_reg0[15])};
assign core_crc16_inserter_crc3_reg2 = {core_crc16_inserter_crc3_reg1[14], core_crc16_inserter_crc3_reg1[13], core_crc16_inserter_crc3_reg1[12], (core_crc16_inserter_crc3_reg1[11] ^ (core_crc16_inserter_crc3_din[0] ^ core_crc16_inserter_crc3_reg1[15])), core_crc16_inserter_crc3_reg1[10], core_crc16_inserter_crc3_reg1[9], core_crc16_inserter_crc3_reg1[8], core_crc16_inserter_crc3_reg1[7], core_crc16_inserter_crc3_reg1[6], core_crc16_inserter_crc3_reg1[5], (core_crc16_inserter_crc3_reg1[4] ^ (core_crc16_inserter_crc3_din[0] ^ core_crc16_inserter_crc3_reg1[15])), core_crc16_inserter_crc3_reg1[3], core_crc16_inserter_crc3_reg1[2], core_crc16_inserter_crc3_reg1[1], core_crc16_inserter_crc3_reg1[0], (core_crc16_inserter_crc3_din[0] ^ core_crc16_inserter_crc3_reg1[15])};

// synthesis translate_off
reg dummy_d_14;
// synthesis translate_on
always @(*) begin
	core_crc16_inserter_crc3_crc <= 16'd0;
	if (core_crc16_inserter_crc3_enable) begin
		core_crc16_inserter_crc3_crc <= core_crc16_inserter_crc3_reg2;
	end else begin
		core_crc16_inserter_crc3_crc <= core_crc16_inserter_crc3_reg0;
	end
// synthesis translate_off
	dummy_d_14 <= dummy_s;
// synthesis translate_on
end

// synthesis translate_off
reg dummy_d_15;
// synthesis translate_on
always @(*) begin
	core_crc16_inserter_sink_ready <= 1'd0;
	core_crc16_inserter_source_valid <= 1'd0;
	core_crc16_inserter_source_first <= 1'd0;
	core_crc16_inserter_source_last <= 1'd0;
	core_crc16_inserter_source_payload_data <= 8'd0;
	crc16inserter_next_state <= 1'd0;
	core_crc16_inserter_count_crc16inserter_next_value <= 3'd0;
	core_crc16_inserter_count_crc16inserter_next_value_ce <= 1'd0;
	crc16inserter_next_state <= crc16inserter_state;
	case (crc16inserter_state)
		1'd1: begin
			core_crc16_inserter_source_valid <= 1'd1;
			core_crc16_inserter_source_last <= (core_crc16_inserter_count == 3'd7);
			case (core_crc16_inserter_count)
				1'd0: begin
					core_crc16_inserter_source_payload_data[0] <= core_crc16_inserter_crc0_crc[14];
					core_crc16_inserter_source_payload_data[1] <= core_crc16_inserter_crc1_crc[14];
					core_crc16_inserter_source_payload_data[2] <= core_crc16_inserter_crc2_crc[14];
					core_crc16_inserter_source_payload_data[3] <= core_crc16_inserter_crc3_crc[14];
					core_crc16_inserter_source_payload_data[4] <= core_crc16_inserter_crc0_crc[15];
					core_crc16_inserter_source_payload_data[5] <= core_crc16_inserter_crc1_crc[15];
					core_crc16_inserter_source_payload_data[6] <= core_crc16_inserter_crc2_crc[15];
					core_crc16_inserter_source_payload_data[7] <= core_crc16_inserter_crc3_crc[15];
				end
				1'd1: begin
					core_crc16_inserter_source_payload_data[0] <= core_crc16_inserter_crc0_crc[12];
					core_crc16_inserter_source_payload_data[1] <= core_crc16_inserter_crc1_crc[12];
					core_crc16_inserter_source_payload_data[2] <= core_crc16_inserter_crc2_crc[12];
					core_crc16_inserter_source_payload_data[3] <= core_crc16_inserter_crc3_crc[12];
					core_crc16_inserter_source_payload_data[4] <= core_crc16_inserter_crc0_crc[13];
					core_crc16_inserter_source_payload_data[5] <= core_crc16_inserter_crc1_crc[13];
					core_crc16_inserter_source_payload_data[6] <= core_crc16_inserter_crc2_crc[13];
					core_crc16_inserter_source_payload_data[7] <= core_crc16_inserter_crc3_crc[13];
				end
				2'd2: begin
					core_crc16_inserter_source_payload_data[0] <= core_crc16_inserter_crc0_crc[10];
					core_crc16_inserter_source_payload_data[1] <= core_crc16_inserter_crc1_crc[10];
					core_crc16_inserter_source_payload_data[2] <= core_crc16_inserter_crc2_crc[10];
					core_crc16_inserter_source_payload_data[3] <= core_crc16_inserter_crc3_crc[10];
					core_crc16_inserter_source_payload_data[4] <= core_crc16_inserter_crc0_crc[11];
					core_crc16_inserter_source_payload_data[5] <= core_crc16_inserter_crc1_crc[11];
					core_crc16_inserter_source_payload_data[6] <= core_crc16_inserter_crc2_crc[11];
					core_crc16_inserter_source_payload_data[7] <= core_crc16_inserter_crc3_crc[11];
				end
				2'd3: begin
					core_crc16_inserter_source_payload_data[0] <= core_crc16_inserter_crc0_crc[8];
					core_crc16_inserter_source_payload_data[1] <= core_crc16_inserter_crc1_crc[8];
					core_crc16_inserter_source_payload_data[2] <= core_crc16_inserter_crc2_crc[8];
					core_crc16_inserter_source_payload_data[3] <= core_crc16_inserter_crc3_crc[8];
					core_crc16_inserter_source_payload_data[4] <= core_crc16_inserter_crc0_crc[9];
					core_crc16_inserter_source_payload_data[5] <= core_crc16_inserter_crc1_crc[9];
					core_crc16_inserter_source_payload_data[6] <= core_crc16_inserter_crc2_crc[9];
					core_crc16_inserter_source_payload_data[7] <= core_crc16_inserter_crc3_crc[9];
				end
				3'd4: begin
					core_crc16_inserter_source_payload_data[0] <= core_crc16_inserter_crc0_crc[6];
					core_crc16_inserter_source_payload_data[1] <= core_crc16_inserter_crc1_crc[6];
					core_crc16_inserter_source_payload_data[2] <= core_crc16_inserter_crc2_crc[6];
					core_crc16_inserter_source_payload_data[3] <= core_crc16_inserter_crc3_crc[6];
					core_crc16_inserter_source_payload_data[4] <= core_crc16_inserter_crc0_crc[7];
					core_crc16_inserter_source_payload_data[5] <= core_crc16_inserter_crc1_crc[7];
					core_crc16_inserter_source_payload_data[6] <= core_crc16_inserter_crc2_crc[7];
					core_crc16_inserter_source_payload_data[7] <= core_crc16_inserter_crc3_crc[7];
				end
				3'd5: begin
					core_crc16_inserter_source_payload_data[0] <= core_crc16_inserter_crc0_crc[4];
					core_crc16_inserter_source_payload_data[1] <= core_crc16_inserter_crc1_crc[4];
					core_crc16_inserter_source_payload_data[2] <= core_crc16_inserter_crc2_crc[4];
					core_crc16_inserter_source_payload_data[3] <= core_crc16_inserter_crc3_crc[4];
					core_crc16_inserter_source_payload_data[4] <= core_crc16_inserter_crc0_crc[5];
					core_crc16_inserter_source_payload_data[5] <= core_crc16_inserter_crc1_crc[5];
					core_crc16_inserter_source_payload_data[6] <= core_crc16_inserter_crc2_crc[5];
					core_crc16_inserter_source_payload_data[7] <= core_crc16_inserter_crc3_crc[5];
				end
				3'd6: begin
					core_crc16_inserter_source_payload_data[0] <= core_crc16_inserter_crc0_crc[2];
					core_crc16_inserter_source_payload_data[1] <= core_crc16_inserter_crc1_crc[2];
					core_crc16_inserter_source_payload_data[2] <= core_crc16_inserter_crc2_crc[2];
					core_crc16_inserter_source_payload_data[3] <= core_crc16_inserter_crc3_crc[2];
					core_crc16_inserter_source_payload_data[4] <= core_crc16_inserter_crc0_crc[3];
					core_crc16_inserter_source_payload_data[5] <= core_crc16_inserter_crc1_crc[3];
					core_crc16_inserter_source_payload_data[6] <= core_crc16_inserter_crc2_crc[3];
					core_crc16_inserter_source_payload_data[7] <= core_crc16_inserter_crc3_crc[3];
				end
				3'd7: begin
					core_crc16_inserter_source_payload_data[0] <= core_crc16_inserter_crc0_crc[0];
					core_crc16_inserter_source_payload_data[1] <= core_crc16_inserter_crc1_crc[0];
					core_crc16_inserter_source_payload_data[2] <= core_crc16_inserter_crc2_crc[0];
					core_crc16_inserter_source_payload_data[3] <= core_crc16_inserter_crc3_crc[0];
					core_crc16_inserter_source_payload_data[4] <= core_crc16_inserter_crc0_crc[1];
					core_crc16_inserter_source_payload_data[5] <= core_crc16_inserter_crc1_crc[1];
					core_crc16_inserter_source_payload_data[6] <= core_crc16_inserter_crc2_crc[1];
					core_crc16_inserter_source_payload_data[7] <= core_crc16_inserter_crc3_crc[1];
				end
			endcase
			if ((core_crc16_inserter_source_valid & core_crc16_inserter_source_ready)) begin
				core_crc16_inserter_count_crc16inserter_next_value <= (core_crc16_inserter_count + 1'd1);
				core_crc16_inserter_count_crc16inserter_next_value_ce <= 1'd1;
				if (core_crc16_inserter_source_last) begin
					crc16inserter_next_state <= 1'd0;
				end
			end
		end
		default: begin
			core_crc16_inserter_count_crc16inserter_next_value <= 1'd0;
			core_crc16_inserter_count_crc16inserter_next_value_ce <= 1'd1;
			core_crc16_inserter_source_valid <= core_crc16_inserter_sink_valid;
			core_crc16_inserter_sink_ready <= core_crc16_inserter_source_ready;
			core_crc16_inserter_source_first <= core_crc16_inserter_sink_first;
			core_crc16_inserter_source_payload_data <= core_crc16_inserter_sink_payload_data;
			core_crc16_inserter_source_last <= 1'd0;
			if ((core_crc16_inserter_sink_valid & core_crc16_inserter_sink_ready)) begin
				if (core_crc16_inserter_sink_last) begin
					crc16inserter_next_state <= 1'd1;
				end
			end
		end
	endcase
// synthesis translate_off
	dummy_d_15 <= dummy_s;
// synthesis translate_on
end
assign core_fifo_sink_valid = core_sink_sink_valid1;
assign core_sink_sink_ready1 = core_fifo_sink_ready;
assign core_fifo_sink_first = core_sink_sink_first1;
assign core_fifo_sink_last = core_sink_sink_last1;
assign core_fifo_sink_payload_data = core_sink_sink_payload_data1;
assign core_source_source_first1 = core_fifo_source_first;
assign core_source_source_last1 = core_fifo_source_last;
assign core_source_source_payload_data1 = core_fifo_source_payload_data;
assign core_source_source_valid1 = (core_fifo_level >= 4'd8);
assign core_fifo_source_ready = (core_source_source_valid1 & core_source_source_ready1);
assign core_fifo_reset = ((core_sink_sink_valid1 & core_sink_sink_ready1) & core_sink_sink_last1);
assign core_fifo_level_din = {core_fifo_fifo_in_last, core_fifo_fifo_in_first, core_fifo_fifo_in_payload_data};
assign {core_fifo_fifo_out_last, core_fifo_fifo_out_first, core_fifo_fifo_out_payload_data} = core_fifo_level_dout;
assign core_fifo_sink_ready = core_fifo_level_writable;
assign core_fifo_level_we = core_fifo_sink_valid;
assign core_fifo_fifo_in_first = core_fifo_sink_first;
assign core_fifo_fifo_in_last = core_fifo_sink_last;
assign core_fifo_fifo_in_payload_data = core_fifo_sink_payload_data;
assign core_fifo_source_valid = core_fifo_level_readable;
assign core_fifo_source_first = core_fifo_fifo_out_first;
assign core_fifo_source_last = core_fifo_fifo_out_last;
assign core_fifo_source_payload_data = core_fifo_fifo_out_payload_data;
assign core_fifo_level_re = core_fifo_source_ready;

// synthesis translate_off
reg dummy_d_16;
// synthesis translate_on
always @(*) begin
	core_fifo_wrport_adr <= 3'd0;
	if (core_fifo_replace) begin
		core_fifo_wrport_adr <= (core_fifo_produce - 1'd1);
	end else begin
		core_fifo_wrport_adr <= core_fifo_produce;
	end
// synthesis translate_off
	dummy_d_16 <= dummy_s;
// synthesis translate_on
end
assign core_fifo_wrport_dat_w = core_fifo_level_din;
assign core_fifo_wrport_we = (core_fifo_level_we & (core_fifo_level_writable | core_fifo_replace));
assign core_fifo_do_read = (core_fifo_level_readable & core_fifo_level_re);
assign core_fifo_rdport_adr = core_fifo_consume;
assign core_fifo_level_dout = core_fifo_rdport_dat_r;
assign core_fifo_level_writable = (core_fifo_level != 4'd8);
assign core_fifo_level_readable = (core_fifo_level != 1'd0);

// synthesis translate_off
reg dummy_d_17;
// synthesis translate_on
always @(*) begin
	cmdw_sink_valid <= 1'd0;
	cmdw_sink_last <= 1'd0;
	cmdw_sink_payload_cmd_type <= 2'd0;
	cmdr_sink_valid <= 1'd0;
	cmdr_sink_payload_cmd_type <= 2'd0;
	cmdr_sink_payload_data_type <= 2'd0;
	cmdr_sink_payload_length <= 8'd0;
	cmdr_source_source_ready <= 1'd0;
	dataw_sink_valid <= 1'd0;
	dataw_sink_first <= 1'd0;
	dataw_sink_last <= 1'd0;
	dataw_sink_payload_data <= 8'd0;
	datar_sink_valid <= 1'd0;
	datar_sink_last <= 1'd0;
	datar_sink_payload_block_length <= 10'd0;
	datar_source_source_ready <= 1'd0;
	core_crc16_inserter_source_ready <= 1'd0;
	core_sink_sink_valid1 <= 1'd0;
	core_sink_sink_first1 <= 1'd0;
	core_sink_sink_last1 <= 1'd0;
	core_sink_sink_payload_data1 <= 8'd0;
	fsm_next_state <= 3'd0;
	core_cmd_done_fsm_next_value0 <= 1'd0;
	core_cmd_done_fsm_next_value_ce0 <= 1'd0;
	core_data_done_fsm_next_value1 <= 1'd0;
	core_data_done_fsm_next_value_ce1 <= 1'd0;
	core_cmd_count_fsm_next_value2 <= 3'd0;
	core_cmd_count_fsm_next_value_ce2 <= 1'd0;
	core_data_count_fsm_next_value3 <= 32'd0;
	core_data_count_fsm_next_value_ce3 <= 1'd0;
	core_cmd_error_fsm_next_value4 <= 1'd0;
	core_cmd_error_fsm_next_value_ce4 <= 1'd0;
	core_cmd_timeout_fsm_next_value5 <= 1'd0;
	core_cmd_timeout_fsm_next_value_ce5 <= 1'd0;
	core_data_error_fsm_next_value6 <= 1'd0;
	core_data_error_fsm_next_value_ce6 <= 1'd0;
	core_data_timeout_fsm_next_value7 <= 1'd0;
	core_data_timeout_fsm_next_value_ce7 <= 1'd0;
	core_cmd_response_status_fsm_next_value8 <= 128'd0;
	core_cmd_response_status_fsm_next_value_ce8 <= 1'd0;
	fsm_next_state <= fsm_state;
	case (fsm_state)
		1'd1: begin
			cmdw_sink_valid <= 1'd1;
			cmdw_sink_last <= (core_cmd_count == 3'd5);
			cmdw_sink_payload_cmd_type <= core_cmd_type1;
			if (cmdw_sink_ready) begin
				core_cmd_count_fsm_next_value2 <= (core_cmd_count + 1'd1);
				core_cmd_count_fsm_next_value_ce2 <= 1'd1;
				if (cmdw_sink_last) begin
					if ((core_cmd_type1 == 1'd0)) begin
						fsm_next_state <= 1'd0;
					end else begin
						fsm_next_state <= 2'd2;
					end
				end
			end
		end
		2'd2: begin
			cmdr_sink_valid <= 1'd1;
			cmdr_sink_payload_cmd_type <= core_cmd_type1;
			cmdr_sink_payload_data_type <= core_data_type;
			if ((core_cmd_type1 == 2'd2)) begin
				cmdr_sink_payload_length <= 5'd18;
			end else begin
				cmdr_sink_payload_length <= 3'd6;
			end
			cmdr_source_source_ready <= 1'd1;
			if (cmdr_source_source_valid) begin
				if ((cmdr_source_source_payload_status == 1'd1)) begin
					core_cmd_timeout_fsm_next_value5 <= 1'd1;
					core_cmd_timeout_fsm_next_value_ce5 <= 1'd1;
					fsm_next_state <= 1'd0;
				end else begin
					if (cmdr_source_source_last) begin
						if ((core_data_type == 2'd2)) begin
							fsm_next_state <= 2'd3;
						end else begin
							if ((core_data_type == 1'd1)) begin
								fsm_next_state <= 3'd4;
							end else begin
								fsm_next_state <= 1'd0;
							end
						end
					end else begin
						core_cmd_response_status_fsm_next_value8 <= {core_cmd_response_status, cmdr_source_source_payload_data};
						core_cmd_response_status_fsm_next_value_ce8 <= 1'd1;
					end
				end
			end
		end
		2'd3: begin
			dataw_sink_valid <= core_crc16_inserter_source_valid;
			core_crc16_inserter_source_ready <= dataw_sink_ready;
			dataw_sink_first <= core_crc16_inserter_source_first;
			dataw_sink_last <= core_crc16_inserter_source_last;
			dataw_sink_payload_data <= core_crc16_inserter_source_payload_data;
			if (((dataw_sink_valid & dataw_sink_ready) & dataw_sink_last)) begin
				core_data_count_fsm_next_value3 <= (core_data_count + 1'd1);
				core_data_count_fsm_next_value_ce3 <= 1'd1;
				if ((core_data_count == core_block_count_minus1)) begin
					fsm_next_state <= 1'd0;
				end
			end
			datar_source_source_ready <= 1'd1;
			if (datar_source_source_valid) begin
				if ((datar_source_source_payload_status != 2'd2)) begin
					core_data_error_fsm_next_value6 <= 1'd1;
					core_data_error_fsm_next_value_ce6 <= 1'd1;
				end
			end
		end
		3'd4: begin
			datar_sink_valid <= 1'd1;
			datar_sink_payload_block_length <= core_block_length_storage;
			datar_sink_last <= (core_data_count == core_block_count_minus1);
			if (datar_source_source_valid) begin
				if ((datar_source_source_payload_status == 1'd0)) begin
					core_sink_sink_valid1 <= datar_source_source_valid;
					datar_source_source_ready <= core_sink_sink_ready1;
					core_sink_sink_first1 <= datar_source_source_first;
					core_sink_sink_last1 <= datar_source_source_last;
					core_sink_sink_payload_data1 <= datar_source_source_payload_data;
					if ((datar_source_source_last & datar_source_source_ready)) begin
						core_data_count_fsm_next_value3 <= (core_data_count + 1'd1);
						core_data_count_fsm_next_value_ce3 <= 1'd1;
						if ((core_data_count == core_block_count_minus1)) begin
							fsm_next_state <= 1'd0;
						end
					end
				end else begin
					if ((datar_source_source_payload_status == 1'd1)) begin
						core_data_timeout_fsm_next_value7 <= 1'd1;
						core_data_timeout_fsm_next_value_ce7 <= 1'd1;
						datar_source_source_ready <= 1'd1;
						fsm_next_state <= 1'd0;
					end
				end
			end
		end
		default: begin
			core_cmd_done_fsm_next_value0 <= 1'd1;
			core_cmd_done_fsm_next_value_ce0 <= 1'd1;
			core_data_done_fsm_next_value1 <= 1'd1;
			core_data_done_fsm_next_value_ce1 <= 1'd1;
			core_cmd_count_fsm_next_value2 <= 1'd0;
			core_cmd_count_fsm_next_value_ce2 <= 1'd1;
			core_data_count_fsm_next_value3 <= 1'd0;
			core_data_count_fsm_next_value_ce3 <= 1'd1;
			if (core_cmd_send_re) begin
				core_cmd_done_fsm_next_value0 <= 1'd0;
				core_cmd_done_fsm_next_value_ce0 <= 1'd1;
				core_cmd_error_fsm_next_value4 <= 1'd0;
				core_cmd_error_fsm_next_value_ce4 <= 1'd1;
				core_cmd_timeout_fsm_next_value5 <= 1'd0;
				core_cmd_timeout_fsm_next_value_ce5 <= 1'd1;
				core_data_done_fsm_next_value1 <= 1'd0;
				core_data_done_fsm_next_value_ce1 <= 1'd1;
				core_data_error_fsm_next_value6 <= 1'd0;
				core_data_error_fsm_next_value_ce6 <= 1'd1;
				core_data_timeout_fsm_next_value7 <= 1'd0;
				core_data_timeout_fsm_next_value_ce7 <= 1'd1;
				fsm_next_state <= 1'd1;
			end
		end
	endcase
// synthesis translate_off
	dummy_d_17 <= dummy_s;
// synthesis translate_on
end
assign status_card_detect = card_detect_status1;
assign pending_card_detect = card_detect_pending;

// synthesis translate_off
reg dummy_d_18;
// synthesis translate_on
always @(*) begin
	card_detect_clear <= 1'd0;
	if ((pending_re & pending_r[0])) begin
		card_detect_clear <= 1'd1;
	end
// synthesis translate_off
	dummy_d_18 <= dummy_s;
// synthesis translate_on
end
assign status_cmd_done = cmd_done_status;
assign pending_cmd_done = cmd_done_pending;

// synthesis translate_off
reg dummy_d_19;
// synthesis translate_on
always @(*) begin
	cmd_done_clear <= 1'd0;
	if ((pending_re & pending_r[1])) begin
		cmd_done_clear <= 1'd1;
	end
// synthesis translate_off
	dummy_d_19 <= dummy_s;
// synthesis translate_on
end
assign status_data_timeout = data_timeout_status;
assign pending_data_timeout = data_timeout_pending;

// synthesis translate_off
reg dummy_d_20;
// synthesis translate_on
always @(*) begin
	data_timeout_clear <= 1'd0;
	if ((pending_re & pending_r[2])) begin
		data_timeout_clear <= 1'd1;
	end
// synthesis translate_off
	dummy_d_20 <= dummy_s;
// synthesis translate_on
end
assign irq_irq = (((pending_status[0] & enable_storage[0]) | (pending_status[1] & enable_storage[1])) | (pending_status[2] & enable_storage[2]));
assign card_detect_status1 = 1'd0;
assign cmd_done_status = cmd_done_trigger;
assign cmd_done_pending = cmd_done_trigger;
assign data_timeout_status = 1'd0;
assign csrbank0_sel = (interface0_csr_adr[13:9] == 1'd0);
assign csrbank0_sel_card_detect_r = interface0_csr_dat_w[0];

// synthesis translate_off
reg dummy_d_21;
// synthesis translate_on
always @(*) begin
	csrbank0_sel_card_detect_re <= 1'd0;
	csrbank0_sel_card_detect_we <= 1'd0;
	if ((csrbank0_sel & (interface0_csr_adr[8:0] == 1'd0))) begin
		csrbank0_sel_card_detect_re <= interface0_csr_we;
		csrbank0_sel_card_detect_we <= interface0_csr_re;
	end
// synthesis translate_off
	dummy_d_21 <= dummy_s;
// synthesis translate_on
end
assign csrbank0_sel_clocker_divider0_r = interface0_csr_dat_w[8:0];

// synthesis translate_off
reg dummy_d_22;
// synthesis translate_on
always @(*) begin
	csrbank0_sel_clocker_divider0_re <= 1'd0;
	csrbank0_sel_clocker_divider0_we <= 1'd0;
	if ((csrbank0_sel & (interface0_csr_adr[8:0] == 1'd1))) begin
		csrbank0_sel_clocker_divider0_re <= interface0_csr_we;
		csrbank0_sel_clocker_divider0_we <= interface0_csr_re;
	end
// synthesis translate_off
	dummy_d_22 <= dummy_s;
// synthesis translate_on
end
assign init_initialize_r = interface0_csr_dat_w[0];

// synthesis translate_off
reg dummy_d_23;
// synthesis translate_on
always @(*) begin
	init_initialize_re <= 1'd0;
	init_initialize_we <= 1'd0;
	if ((csrbank0_sel & (interface0_csr_adr[8:0] == 2'd2))) begin
		init_initialize_re <= interface0_csr_we;
		init_initialize_we <= interface0_csr_re;
	end
// synthesis translate_off
	dummy_d_23 <= dummy_s;
// synthesis translate_on
end
assign csrbank0_sel_dataw_status_r = interface0_csr_dat_w[2:0];

// synthesis translate_off
reg dummy_d_24;
// synthesis translate_on
always @(*) begin
	csrbank0_sel_dataw_status_re <= 1'd0;
	csrbank0_sel_dataw_status_we <= 1'd0;
	if ((csrbank0_sel & (interface0_csr_adr[8:0] == 2'd3))) begin
		csrbank0_sel_dataw_status_re <= interface0_csr_we;
		csrbank0_sel_dataw_status_we <= interface0_csr_re;
	end
// synthesis translate_off
	dummy_d_24 <= dummy_s;
// synthesis translate_on
end
assign csrbank0_sel_dataw_timeout_r = interface0_csr_dat_w[1:0];

// synthesis translate_off
reg dummy_d_25;
// synthesis translate_on
always @(*) begin
	csrbank0_sel_dataw_timeout_re <= 1'd0;
	csrbank0_sel_dataw_timeout_we <= 1'd0;
	if ((csrbank0_sel & (interface0_csr_adr[8:0] == 3'd4))) begin
		csrbank0_sel_dataw_timeout_re <= interface0_csr_we;
		csrbank0_sel_dataw_timeout_we <= interface0_csr_re;
	end
// synthesis translate_off
	dummy_d_25 <= dummy_s;
// synthesis translate_on
end
assign csrbank0_sel_dataw_timeout_count_r = interface0_csr_dat_w[31:0];

// synthesis translate_off
reg dummy_d_26;
// synthesis translate_on
always @(*) begin
	csrbank0_sel_dataw_timeout_count_re <= 1'd0;
	csrbank0_sel_dataw_timeout_count_we <= 1'd0;
	if ((csrbank0_sel & (interface0_csr_adr[8:0] == 3'd5))) begin
		csrbank0_sel_dataw_timeout_count_re <= interface0_csr_we;
		csrbank0_sel_dataw_timeout_count_we <= interface0_csr_re;
	end
// synthesis translate_off
	dummy_d_26 <= dummy_s;
// synthesis translate_on
end
assign csrbank0_sel_card_detect_w = card_detect_status0;
assign card_detect_we = csrbank0_sel_card_detect_we;
assign csrbank0_sel_clocker_divider0_w = clocker_storage[8:0];

// synthesis translate_off
reg dummy_d_27;
// synthesis translate_on
always @(*) begin
	dataw_status_status <= 3'd0;
	dataw_status_status[0] <= dataw_accepted0;
	dataw_status_status[1] <= dataw_status_crc_error;
	dataw_status_status[2] <= dataw_status_write_error;
// synthesis translate_off
	dummy_d_27 <= dummy_s;
// synthesis translate_on
end
assign csrbank0_sel_dataw_status_w = dataw_status_status[2:0];
assign dataw_status_we = csrbank0_sel_dataw_status_we;

// synthesis translate_off
reg dummy_d_28;
// synthesis translate_on
always @(*) begin
	dataw_timeout_status <= 2'd0;
	dataw_timeout_status[0] <= dataw_timeout_busy_timeout;
	dataw_timeout_status[1] <= dataw_timeout_crc_timeout;
// synthesis translate_off
	dummy_d_28 <= dummy_s;
// synthesis translate_on
end
assign csrbank0_sel_dataw_timeout_w = dataw_timeout_status[1:0];
assign dataw_timeout_we = csrbank0_sel_dataw_timeout_we;
assign csrbank0_sel_dataw_timeout_count_w = dataw_timeout_count_status[31:0];
assign dataw_timeout_count_we = csrbank0_sel_dataw_timeout_count_we;

// synthesis translate_off
reg dummy_d_29;
// synthesis translate_on
always @(*) begin
	interface0_wb_dat_r <= 32'd0;
	interface0_wb_ack <= 1'd0;
	wishbone2csr0_next_state <= 2'd0;
	interface0_csr_dat_w_wishbone2csr0_next_value0 <= 32'd0;
	interface0_csr_dat_w_wishbone2csr0_next_value_ce0 <= 1'd0;
	interface0_csr_adr_wishbone2csr0_next_value1 <= 14'd0;
	interface0_csr_adr_wishbone2csr0_next_value_ce1 <= 1'd0;
	interface0_csr_re_wishbone2csr0_next_value2 <= 1'd0;
	interface0_csr_re_wishbone2csr0_next_value_ce2 <= 1'd0;
	interface0_csr_we_wishbone2csr0_next_value3 <= 1'd0;
	interface0_csr_we_wishbone2csr0_next_value_ce3 <= 1'd0;
	wishbone2csr0_next_state <= wishbone2csr0_state;
	case (wishbone2csr0_state)
		1'd1: begin
			interface0_csr_adr_wishbone2csr0_next_value1 <= 1'd0;
			interface0_csr_adr_wishbone2csr0_next_value_ce1 <= 1'd1;
			interface0_csr_re_wishbone2csr0_next_value2 <= 1'd0;
			interface0_csr_re_wishbone2csr0_next_value_ce2 <= 1'd1;
			interface0_csr_we_wishbone2csr0_next_value3 <= 1'd0;
			interface0_csr_we_wishbone2csr0_next_value_ce3 <= 1'd1;
			wishbone2csr0_next_state <= 2'd2;
		end
		2'd2: begin
			interface0_wb_ack <= 1'd1;
			interface0_wb_dat_r <= interface0_csr_dat_r;
			wishbone2csr0_next_state <= 1'd0;
		end
		default: begin
			interface0_csr_dat_w_wishbone2csr0_next_value0 <= interface0_wb_dat_w;
			interface0_csr_dat_w_wishbone2csr0_next_value_ce0 <= 1'd1;
			if ((interface0_wb_cyc & interface0_wb_stb)) begin
				interface0_csr_adr_wishbone2csr0_next_value1 <= interface0_wb_adr[29:0];
				interface0_csr_adr_wishbone2csr0_next_value_ce1 <= 1'd1;
				interface0_csr_re_wishbone2csr0_next_value2 <= ((~interface0_wb_we) & (interface0_wb_sel != 1'd0));
				interface0_csr_re_wishbone2csr0_next_value_ce2 <= 1'd1;
				interface0_csr_we_wishbone2csr0_next_value3 <= (interface0_wb_we & (interface0_wb_sel != 1'd0));
				interface0_csr_we_wishbone2csr0_next_value_ce3 <= 1'd1;
				wishbone2csr0_next_state <= 1'd1;
			end
		end
	endcase
// synthesis translate_off
	dummy_d_29 <= dummy_s;
// synthesis translate_on
end
assign csrbank1_sel = (interface1_csr_adr[13:9] == 1'd0);
assign csrbank1_sel_cmd_argument0_r = interface1_csr_dat_w[31:0];

// synthesis translate_off
reg dummy_d_30;
// synthesis translate_on
always @(*) begin
	csrbank1_sel_cmd_argument0_re <= 1'd0;
	csrbank1_sel_cmd_argument0_we <= 1'd0;
	if ((csrbank1_sel & (interface1_csr_adr[8:0] == 1'd0))) begin
		csrbank1_sel_cmd_argument0_re <= interface1_csr_we;
		csrbank1_sel_cmd_argument0_we <= interface1_csr_re;
	end
// synthesis translate_off
	dummy_d_30 <= dummy_s;
// synthesis translate_on
end
assign csrbank1_sel_cmd_command0_r = interface1_csr_dat_w[13:0];

// synthesis translate_off
reg dummy_d_31;
// synthesis translate_on
always @(*) begin
	csrbank1_sel_cmd_command0_re <= 1'd0;
	csrbank1_sel_cmd_command0_we <= 1'd0;
	if ((csrbank1_sel & (interface1_csr_adr[8:0] == 1'd1))) begin
		csrbank1_sel_cmd_command0_re <= interface1_csr_we;
		csrbank1_sel_cmd_command0_we <= interface1_csr_re;
	end
// synthesis translate_off
	dummy_d_31 <= dummy_s;
// synthesis translate_on
end
assign csrbank1_sel_cmd_send0_r = interface1_csr_dat_w[0];

// synthesis translate_off
reg dummy_d_32;
// synthesis translate_on
always @(*) begin
	csrbank1_sel_cmd_send0_re <= 1'd0;
	csrbank1_sel_cmd_send0_we <= 1'd0;
	if ((csrbank1_sel & (interface1_csr_adr[8:0] == 2'd2))) begin
		csrbank1_sel_cmd_send0_re <= interface1_csr_we;
		csrbank1_sel_cmd_send0_we <= interface1_csr_re;
	end
// synthesis translate_off
	dummy_d_32 <= dummy_s;
// synthesis translate_on
end
assign csrbank1_sel_cmd_response3_r = interface1_csr_dat_w[31:0];

// synthesis translate_off
reg dummy_d_33;
// synthesis translate_on
always @(*) begin
	csrbank1_sel_cmd_response3_re <= 1'd0;
	csrbank1_sel_cmd_response3_we <= 1'd0;
	if ((csrbank1_sel & (interface1_csr_adr[8:0] == 2'd3))) begin
		csrbank1_sel_cmd_response3_re <= interface1_csr_we;
		csrbank1_sel_cmd_response3_we <= interface1_csr_re;
	end
// synthesis translate_off
	dummy_d_33 <= dummy_s;
// synthesis translate_on
end
assign csrbank1_sel_cmd_response2_r = interface1_csr_dat_w[31:0];

// synthesis translate_off
reg dummy_d_34;
// synthesis translate_on
always @(*) begin
	csrbank1_sel_cmd_response2_re <= 1'd0;
	csrbank1_sel_cmd_response2_we <= 1'd0;
	if ((csrbank1_sel & (interface1_csr_adr[8:0] == 3'd4))) begin
		csrbank1_sel_cmd_response2_re <= interface1_csr_we;
		csrbank1_sel_cmd_response2_we <= interface1_csr_re;
	end
// synthesis translate_off
	dummy_d_34 <= dummy_s;
// synthesis translate_on
end
assign csrbank1_sel_cmd_response1_r = interface1_csr_dat_w[31:0];

// synthesis translate_off
reg dummy_d_35;
// synthesis translate_on
always @(*) begin
	csrbank1_sel_cmd_response1_re <= 1'd0;
	csrbank1_sel_cmd_response1_we <= 1'd0;
	if ((csrbank1_sel & (interface1_csr_adr[8:0] == 3'd5))) begin
		csrbank1_sel_cmd_response1_re <= interface1_csr_we;
		csrbank1_sel_cmd_response1_we <= interface1_csr_re;
	end
// synthesis translate_off
	dummy_d_35 <= dummy_s;
// synthesis translate_on
end
assign csrbank1_sel_cmd_response0_r = interface1_csr_dat_w[31:0];

// synthesis translate_off
reg dummy_d_36;
// synthesis translate_on
always @(*) begin
	csrbank1_sel_cmd_response0_re <= 1'd0;
	csrbank1_sel_cmd_response0_we <= 1'd0;
	if ((csrbank1_sel & (interface1_csr_adr[8:0] == 3'd6))) begin
		csrbank1_sel_cmd_response0_re <= interface1_csr_we;
		csrbank1_sel_cmd_response0_we <= interface1_csr_re;
	end
// synthesis translate_off
	dummy_d_36 <= dummy_s;
// synthesis translate_on
end
assign csrbank1_sel_cmd_event_r = interface1_csr_dat_w[3:0];

// synthesis translate_off
reg dummy_d_37;
// synthesis translate_on
always @(*) begin
	csrbank1_sel_cmd_event_re <= 1'd0;
	csrbank1_sel_cmd_event_we <= 1'd0;
	if ((csrbank1_sel & (interface1_csr_adr[8:0] == 3'd7))) begin
		csrbank1_sel_cmd_event_re <= interface1_csr_we;
		csrbank1_sel_cmd_event_we <= interface1_csr_re;
	end
// synthesis translate_off
	dummy_d_37 <= dummy_s;
// synthesis translate_on
end
assign csrbank1_sel_data_event_r = interface1_csr_dat_w[3:0];

// synthesis translate_off
reg dummy_d_38;
// synthesis translate_on
always @(*) begin
	csrbank1_sel_data_event_re <= 1'd0;
	csrbank1_sel_data_event_we <= 1'd0;
	if ((csrbank1_sel & (interface1_csr_adr[8:0] == 4'd8))) begin
		csrbank1_sel_data_event_re <= interface1_csr_we;
		csrbank1_sel_data_event_we <= interface1_csr_re;
	end
// synthesis translate_off
	dummy_d_38 <= dummy_s;
// synthesis translate_on
end
assign csrbank1_sel_block_length0_r = interface1_csr_dat_w[9:0];

// synthesis translate_off
reg dummy_d_39;
// synthesis translate_on
always @(*) begin
	csrbank1_sel_block_length0_re <= 1'd0;
	csrbank1_sel_block_length0_we <= 1'd0;
	if ((csrbank1_sel & (interface1_csr_adr[8:0] == 4'd9))) begin
		csrbank1_sel_block_length0_re <= interface1_csr_we;
		csrbank1_sel_block_length0_we <= interface1_csr_re;
	end
// synthesis translate_off
	dummy_d_39 <= dummy_s;
// synthesis translate_on
end
assign csrbank1_sel_block_count0_r = interface1_csr_dat_w[31:0];

// synthesis translate_off
reg dummy_d_40;
// synthesis translate_on
always @(*) begin
	csrbank1_sel_block_count0_re <= 1'd0;
	csrbank1_sel_block_count0_we <= 1'd0;
	if ((csrbank1_sel & (interface1_csr_adr[8:0] == 4'd10))) begin
		csrbank1_sel_block_count0_re <= interface1_csr_we;
		csrbank1_sel_block_count0_we <= interface1_csr_re;
	end
// synthesis translate_off
	dummy_d_40 <= dummy_s;
// synthesis translate_on
end
assign csrbank1_sel_cmd_argument0_w = core_cmd_argument_storage[31:0];
assign core_cmd_type0 = core_cmd_command_storage[1:0];
assign core_cmd_command_data_type = core_cmd_command_storage[6:5];
assign core_cmd_command_cmd = core_cmd_command_storage[13:8];
assign csrbank1_sel_cmd_command0_w = core_cmd_command_storage[13:0];
assign csrbank1_sel_cmd_send0_w = core_cmd_send_storage;
assign csrbank1_sel_cmd_response3_w = core_cmd_response_status[127:96];
assign csrbank1_sel_cmd_response2_w = core_cmd_response_status[95:64];
assign csrbank1_sel_cmd_response1_w = core_cmd_response_status[63:32];
assign csrbank1_sel_cmd_response0_w = core_cmd_response_status[31:0];
assign core_cmd_response_we = csrbank1_sel_cmd_response0_we;

// synthesis translate_off
reg dummy_d_41;
// synthesis translate_on
always @(*) begin
	core_cmd_event_status <= 4'd0;
	core_cmd_event_status[0] <= core_done0;
	core_cmd_event_status[1] <= core_error0;
	core_cmd_event_status[2] <= core_cmd_event_timeout;
	core_cmd_event_status[3] <= core_cmd_event_crc;
// synthesis translate_off
	dummy_d_41 <= dummy_s;
// synthesis translate_on
end
assign csrbank1_sel_cmd_event_w = core_cmd_event_status[3:0];
assign core_cmd_event_we = csrbank1_sel_cmd_event_we;

// synthesis translate_off
reg dummy_d_42;
// synthesis translate_on
always @(*) begin
	core_data_event_status <= 4'd0;
	core_data_event_status[0] <= core_done1;
	core_data_event_status[1] <= core_error1;
	core_data_event_status[2] <= core_data_event_timeout;
	core_data_event_status[3] <= core_data_event_crc;
// synthesis translate_off
	dummy_d_42 <= dummy_s;
// synthesis translate_on
end
assign csrbank1_sel_data_event_w = core_data_event_status[3:0];
assign core_data_event_we = csrbank1_sel_data_event_we;
assign csrbank1_sel_block_length0_w = core_block_length_storage[9:0];
assign csrbank1_sel_block_count0_w = core_block_count_storage[31:0];

// synthesis translate_off
reg dummy_d_43;
// synthesis translate_on
always @(*) begin
	interface1_wb_dat_r <= 32'd0;
	interface1_wb_ack <= 1'd0;
	wishbone2csr1_next_state <= 2'd0;
	interface1_csr_dat_w_wishbone2csr1_next_value0 <= 32'd0;
	interface1_csr_dat_w_wishbone2csr1_next_value_ce0 <= 1'd0;
	interface1_csr_adr_wishbone2csr1_next_value1 <= 14'd0;
	interface1_csr_adr_wishbone2csr1_next_value_ce1 <= 1'd0;
	interface1_csr_re_wishbone2csr1_next_value2 <= 1'd0;
	interface1_csr_re_wishbone2csr1_next_value_ce2 <= 1'd0;
	interface1_csr_we_wishbone2csr1_next_value3 <= 1'd0;
	interface1_csr_we_wishbone2csr1_next_value_ce3 <= 1'd0;
	wishbone2csr1_next_state <= wishbone2csr1_state;
	case (wishbone2csr1_state)
		1'd1: begin
			interface1_csr_adr_wishbone2csr1_next_value1 <= 1'd0;
			interface1_csr_adr_wishbone2csr1_next_value_ce1 <= 1'd1;
			interface1_csr_re_wishbone2csr1_next_value2 <= 1'd0;
			interface1_csr_re_wishbone2csr1_next_value_ce2 <= 1'd1;
			interface1_csr_we_wishbone2csr1_next_value3 <= 1'd0;
			interface1_csr_we_wishbone2csr1_next_value_ce3 <= 1'd1;
			wishbone2csr1_next_state <= 2'd2;
		end
		2'd2: begin
			interface1_wb_ack <= 1'd1;
			interface1_wb_dat_r <= interface1_csr_dat_r;
			wishbone2csr1_next_state <= 1'd0;
		end
		default: begin
			interface1_csr_dat_w_wishbone2csr1_next_value0 <= interface1_wb_dat_w;
			interface1_csr_dat_w_wishbone2csr1_next_value_ce0 <= 1'd1;
			if ((interface1_wb_cyc & interface1_wb_stb)) begin
				interface1_csr_adr_wishbone2csr1_next_value1 <= interface1_wb_adr[29:0];
				interface1_csr_adr_wishbone2csr1_next_value_ce1 <= 1'd1;
				interface1_csr_re_wishbone2csr1_next_value2 <= ((~interface1_wb_we) & (interface1_wb_sel != 1'd0));
				interface1_csr_re_wishbone2csr1_next_value_ce2 <= 1'd1;
				interface1_csr_we_wishbone2csr1_next_value3 <= (interface1_wb_we & (interface1_wb_sel != 1'd0));
				interface1_csr_we_wishbone2csr1_next_value_ce3 <= 1'd1;
				wishbone2csr1_next_state <= 1'd1;
			end
		end
	endcase
// synthesis translate_off
	dummy_d_43 <= dummy_s;
// synthesis translate_on
end
assign csrbank2_sel = (interface2_csr_adr[13:9] == 1'd0);
assign csrbank2_sel_status_r = interface2_csr_dat_w[2:0];

// synthesis translate_off
reg dummy_d_44;
// synthesis translate_on
always @(*) begin
	csrbank2_sel_status_re <= 1'd0;
	csrbank2_sel_status_we <= 1'd0;
	if ((csrbank2_sel & (interface2_csr_adr[8:0] == 1'd0))) begin
		csrbank2_sel_status_re <= interface2_csr_we;
		csrbank2_sel_status_we <= interface2_csr_re;
	end
// synthesis translate_off
	dummy_d_44 <= dummy_s;
// synthesis translate_on
end
assign csrbank2_sel_pending_r = interface2_csr_dat_w[2:0];

// synthesis translate_off
reg dummy_d_45;
// synthesis translate_on
always @(*) begin
	csrbank2_sel_pending_re <= 1'd0;
	csrbank2_sel_pending_we <= 1'd0;
	if ((csrbank2_sel & (interface2_csr_adr[8:0] == 1'd1))) begin
		csrbank2_sel_pending_re <= interface2_csr_we;
		csrbank2_sel_pending_we <= interface2_csr_re;
	end
// synthesis translate_off
	dummy_d_45 <= dummy_s;
// synthesis translate_on
end
assign csrbank2_sel_enable0_r = interface2_csr_dat_w[2:0];

// synthesis translate_off
reg dummy_d_46;
// synthesis translate_on
always @(*) begin
	csrbank2_sel_enable0_re <= 1'd0;
	csrbank2_sel_enable0_we <= 1'd0;
	if ((csrbank2_sel & (interface2_csr_adr[8:0] == 2'd2))) begin
		csrbank2_sel_enable0_re <= interface2_csr_we;
		csrbank2_sel_enable0_we <= interface2_csr_re;
	end
// synthesis translate_off
	dummy_d_46 <= dummy_s;
// synthesis translate_on
end

// synthesis translate_off
reg dummy_d_47;
// synthesis translate_on
always @(*) begin
	status_status <= 3'd0;
	status_status[0] <= status_card_detect;
	status_status[1] <= status_cmd_done;
	status_status[2] <= status_data_timeout;
// synthesis translate_off
	dummy_d_47 <= dummy_s;
// synthesis translate_on
end
assign csrbank2_sel_status_w = status_status[2:0];
assign status_we = csrbank2_sel_status_we;

// synthesis translate_off
reg dummy_d_48;
// synthesis translate_on
always @(*) begin
	pending_status <= 3'd0;
	pending_status[0] <= pending_card_detect;
	pending_status[1] <= pending_cmd_done;
	pending_status[2] <= pending_data_timeout;
// synthesis translate_off
	dummy_d_48 <= dummy_s;
// synthesis translate_on
end
assign csrbank2_sel_pending_w = pending_status[2:0];
assign pending_we = csrbank2_sel_pending_we;
assign enable_card_detect = enable_storage[0];
assign enable_cmd_done = enable_storage[1];
assign enable_data_timeout = enable_storage[2];
assign csrbank2_sel_enable0_w = enable_storage[2:0];

// synthesis translate_off
reg dummy_d_49;
// synthesis translate_on
always @(*) begin
	interface2_wb_dat_r <= 32'd0;
	interface2_wb_ack <= 1'd0;
	wishbone2csr2_next_state <= 2'd0;
	interface2_csr_dat_w_wishbone2csr2_next_value0 <= 32'd0;
	interface2_csr_dat_w_wishbone2csr2_next_value_ce0 <= 1'd0;
	interface2_csr_adr_wishbone2csr2_next_value1 <= 14'd0;
	interface2_csr_adr_wishbone2csr2_next_value_ce1 <= 1'd0;
	interface2_csr_re_wishbone2csr2_next_value2 <= 1'd0;
	interface2_csr_re_wishbone2csr2_next_value_ce2 <= 1'd0;
	interface2_csr_we_wishbone2csr2_next_value3 <= 1'd0;
	interface2_csr_we_wishbone2csr2_next_value_ce3 <= 1'd0;
	wishbone2csr2_next_state <= wishbone2csr2_state;
	case (wishbone2csr2_state)
		1'd1: begin
			interface2_csr_adr_wishbone2csr2_next_value1 <= 1'd0;
			interface2_csr_adr_wishbone2csr2_next_value_ce1 <= 1'd1;
			interface2_csr_re_wishbone2csr2_next_value2 <= 1'd0;
			interface2_csr_re_wishbone2csr2_next_value_ce2 <= 1'd1;
			interface2_csr_we_wishbone2csr2_next_value3 <= 1'd0;
			interface2_csr_we_wishbone2csr2_next_value_ce3 <= 1'd1;
			wishbone2csr2_next_state <= 2'd2;
		end
		2'd2: begin
			interface2_wb_ack <= 1'd1;
			interface2_wb_dat_r <= interface2_csr_dat_r;
			wishbone2csr2_next_state <= 1'd0;
		end
		default: begin
			interface2_csr_dat_w_wishbone2csr2_next_value0 <= interface2_wb_dat_w;
			interface2_csr_dat_w_wishbone2csr2_next_value_ce0 <= 1'd1;
			if ((interface2_wb_cyc & interface2_wb_stb)) begin
				interface2_csr_adr_wishbone2csr2_next_value1 <= interface2_wb_adr[29:0];
				interface2_csr_adr_wishbone2csr2_next_value_ce1 <= 1'd1;
				interface2_csr_re_wishbone2csr2_next_value2 <= ((~interface2_wb_we) & (interface2_wb_sel != 1'd0));
				interface2_csr_re_wishbone2csr2_next_value_ce2 <= 1'd1;
				interface2_csr_we_wishbone2csr2_next_value3 <= (interface2_wb_we & (interface2_wb_sel != 1'd0));
				interface2_csr_we_wishbone2csr2_next_value_ce3 <= 1'd1;
				wishbone2csr2_next_state <= 1'd1;
			end
		end
	endcase
// synthesis translate_off
	dummy_d_49 <= dummy_s;
// synthesis translate_on
end
assign slice_proxy0 = (csr_wb_adr[15:0] - 1'd0);
assign slice_proxy1 = (csr_wb_adr[15:0] - 9'd256);
assign slice_proxy2 = (csr_wb_adr[15:0] - 11'd1024);
assign clk_i = i;

always @(posedge sys_clk) begin
	card_detect_d <= card_detect_status0;
	card_detect_irq <= (card_detect_status0 ^ card_detect_d);
	if ((~clocker_stop)) begin
		clocker_count <= (clocker_count + 1'd1);
		if ((clocker_count >= (clocker_storage[8:1] - 1'd1))) begin
			clocker_clk1 <= (~clocker_clk1);
			clocker_count <= 1'd0;
		end
	end
	clocker_clk_d <= clocker_clk1;
	if (clocker_clk_d) begin
		clocker_ce_delayed <= clocker_clk_en;
	end
	sdphyinit_state <= sdphyinit_next_state;
	if (init_count_sdphyinit_next_value_ce) begin
		init_count <= init_count_sdphyinit_next_value;
	end
	sdphycmdw_state <= sdphycmdw_next_state;
	if (cmdw_count_sdphycmdw_next_value_ce) begin
		cmdw_count <= cmdw_count_sdphycmdw_next_value;
	end
	if (cmdr_cmdr_pads_in_valid) begin
		cmdr_cmdr_run <= (cmdr_cmdr_start | cmdr_cmdr_run);
	end
	if (cmdr_cmdr_converter_converter_source_ready) begin
		cmdr_cmdr_converter_converter_strobe_all <= 1'd0;
	end
	if (cmdr_cmdr_converter_converter_load_part) begin
		if (((cmdr_cmdr_converter_converter_demux == 3'd7) | cmdr_cmdr_converter_converter_sink_last)) begin
			cmdr_cmdr_converter_converter_demux <= 1'd0;
			cmdr_cmdr_converter_converter_strobe_all <= 1'd1;
		end else begin
			cmdr_cmdr_converter_converter_demux <= (cmdr_cmdr_converter_converter_demux + 1'd1);
		end
	end
	if ((cmdr_cmdr_converter_converter_source_valid & cmdr_cmdr_converter_converter_source_ready)) begin
		if ((cmdr_cmdr_converter_converter_sink_valid & cmdr_cmdr_converter_converter_sink_ready)) begin
			cmdr_cmdr_converter_converter_source_first <= cmdr_cmdr_converter_converter_sink_first;
			cmdr_cmdr_converter_converter_source_last <= cmdr_cmdr_converter_converter_sink_last;
		end else begin
			cmdr_cmdr_converter_converter_source_first <= 1'd0;
			cmdr_cmdr_converter_converter_source_last <= 1'd0;
		end
	end else begin
		if ((cmdr_cmdr_converter_converter_sink_valid & cmdr_cmdr_converter_converter_sink_ready)) begin
			cmdr_cmdr_converter_converter_source_first <= (cmdr_cmdr_converter_converter_sink_first | cmdr_cmdr_converter_converter_source_first);
			cmdr_cmdr_converter_converter_source_last <= (cmdr_cmdr_converter_converter_sink_last | cmdr_cmdr_converter_converter_source_last);
		end
	end
	if (cmdr_cmdr_converter_converter_load_part) begin
		case (cmdr_cmdr_converter_converter_demux)
			1'd0: begin
				cmdr_cmdr_converter_converter_source_payload_data[7] <= cmdr_cmdr_converter_converter_sink_payload_data;
			end
			1'd1: begin
				cmdr_cmdr_converter_converter_source_payload_data[6] <= cmdr_cmdr_converter_converter_sink_payload_data;
			end
			2'd2: begin
				cmdr_cmdr_converter_converter_source_payload_data[5] <= cmdr_cmdr_converter_converter_sink_payload_data;
			end
			2'd3: begin
				cmdr_cmdr_converter_converter_source_payload_data[4] <= cmdr_cmdr_converter_converter_sink_payload_data;
			end
			3'd4: begin
				cmdr_cmdr_converter_converter_source_payload_data[3] <= cmdr_cmdr_converter_converter_sink_payload_data;
			end
			3'd5: begin
				cmdr_cmdr_converter_converter_source_payload_data[2] <= cmdr_cmdr_converter_converter_sink_payload_data;
			end
			3'd6: begin
				cmdr_cmdr_converter_converter_source_payload_data[1] <= cmdr_cmdr_converter_converter_sink_payload_data;
			end
			3'd7: begin
				cmdr_cmdr_converter_converter_source_payload_data[0] <= cmdr_cmdr_converter_converter_sink_payload_data;
			end
		endcase
	end
	if (cmdr_cmdr_converter_converter_load_part) begin
		cmdr_cmdr_converter_converter_source_payload_valid_token_count <= (cmdr_cmdr_converter_converter_demux + 1'd1);
	end
	if (((~cmdr_cmdr_buf_pipe_valid_source_valid) | cmdr_cmdr_buf_pipe_valid_source_ready)) begin
		cmdr_cmdr_buf_pipe_valid_source_valid <= cmdr_cmdr_buf_pipe_valid_sink_valid;
		cmdr_cmdr_buf_pipe_valid_source_first <= cmdr_cmdr_buf_pipe_valid_sink_first;
		cmdr_cmdr_buf_pipe_valid_source_last <= cmdr_cmdr_buf_pipe_valid_sink_last;
		cmdr_cmdr_buf_pipe_valid_source_payload_data <= cmdr_cmdr_buf_pipe_valid_sink_payload_data;
	end
	if (cmdr_cmdr_reset) begin
		cmdr_cmdr_run <= 1'd0;
		cmdr_cmdr_converter_converter_source_payload_data <= 8'd0;
		cmdr_cmdr_converter_converter_source_payload_valid_token_count <= 4'd0;
		cmdr_cmdr_converter_converter_demux <= 3'd0;
		cmdr_cmdr_converter_converter_strobe_all <= 1'd0;
		cmdr_cmdr_buf_pipe_valid_source_valid <= 1'd0;
		cmdr_cmdr_buf_pipe_valid_source_payload_data <= 8'd0;
	end
	sdphycmdr_state <= sdphycmdr_next_state;
	if (cmdr_timeout_sdphycmdr_next_value_ce0) begin
		cmdr_timeout <= cmdr_timeout_sdphycmdr_next_value0;
	end
	if (cmdr_count_sdphycmdr_next_value_ce1) begin
		cmdr_count <= cmdr_count_sdphycmdr_next_value1;
	end
	if (cmdr_busy_sdphycmdr_next_value_ce2) begin
		cmdr_busy <= cmdr_busy_sdphycmdr_next_value2;
	end
	if (cmdr_cmdr_reset_sdphycmdr_next_value_ce3) begin
		cmdr_cmdr_reset <= cmdr_cmdr_reset_sdphycmdr_next_value3;
	end
	if (dataw_crc_pads_in_valid) begin
		dataw_crc_run <= (dataw_crc_start | dataw_crc_run);
	end
	if (dataw_crc_converter_converter_source_ready) begin
		dataw_crc_converter_converter_strobe_all <= 1'd0;
	end
	if (dataw_crc_converter_converter_load_part) begin
		if (((dataw_crc_converter_converter_demux == 3'd7) | dataw_crc_converter_converter_sink_last)) begin
			dataw_crc_converter_converter_demux <= 1'd0;
			dataw_crc_converter_converter_strobe_all <= 1'd1;
		end else begin
			dataw_crc_converter_converter_demux <= (dataw_crc_converter_converter_demux + 1'd1);
		end
	end
	if ((dataw_crc_converter_converter_source_valid & dataw_crc_converter_converter_source_ready)) begin
		if ((dataw_crc_converter_converter_sink_valid & dataw_crc_converter_converter_sink_ready)) begin
			dataw_crc_converter_converter_source_first <= dataw_crc_converter_converter_sink_first;
			dataw_crc_converter_converter_source_last <= dataw_crc_converter_converter_sink_last;
		end else begin
			dataw_crc_converter_converter_source_first <= 1'd0;
			dataw_crc_converter_converter_source_last <= 1'd0;
		end
	end else begin
		if ((dataw_crc_converter_converter_sink_valid & dataw_crc_converter_converter_sink_ready)) begin
			dataw_crc_converter_converter_source_first <= (dataw_crc_converter_converter_sink_first | dataw_crc_converter_converter_source_first);
			dataw_crc_converter_converter_source_last <= (dataw_crc_converter_converter_sink_last | dataw_crc_converter_converter_source_last);
		end
	end
	if (dataw_crc_converter_converter_load_part) begin
		case (dataw_crc_converter_converter_demux)
			1'd0: begin
				dataw_crc_converter_converter_source_payload_data[7] <= dataw_crc_converter_converter_sink_payload_data;
			end
			1'd1: begin
				dataw_crc_converter_converter_source_payload_data[6] <= dataw_crc_converter_converter_sink_payload_data;
			end
			2'd2: begin
				dataw_crc_converter_converter_source_payload_data[5] <= dataw_crc_converter_converter_sink_payload_data;
			end
			2'd3: begin
				dataw_crc_converter_converter_source_payload_data[4] <= dataw_crc_converter_converter_sink_payload_data;
			end
			3'd4: begin
				dataw_crc_converter_converter_source_payload_data[3] <= dataw_crc_converter_converter_sink_payload_data;
			end
			3'd5: begin
				dataw_crc_converter_converter_source_payload_data[2] <= dataw_crc_converter_converter_sink_payload_data;
			end
			3'd6: begin
				dataw_crc_converter_converter_source_payload_data[1] <= dataw_crc_converter_converter_sink_payload_data;
			end
			3'd7: begin
				dataw_crc_converter_converter_source_payload_data[0] <= dataw_crc_converter_converter_sink_payload_data;
			end
		endcase
	end
	if (dataw_crc_converter_converter_load_part) begin
		dataw_crc_converter_converter_source_payload_valid_token_count <= (dataw_crc_converter_converter_demux + 1'd1);
	end
	if (((~dataw_crc_buf_pipe_valid_source_valid) | dataw_crc_buf_pipe_valid_source_ready)) begin
		dataw_crc_buf_pipe_valid_source_valid <= dataw_crc_buf_pipe_valid_sink_valid;
		dataw_crc_buf_pipe_valid_source_first <= dataw_crc_buf_pipe_valid_sink_first;
		dataw_crc_buf_pipe_valid_source_last <= dataw_crc_buf_pipe_valid_sink_last;
		dataw_crc_buf_pipe_valid_source_payload_data <= dataw_crc_buf_pipe_valid_sink_payload_data;
	end
	if (dataw_crc_reset) begin
		dataw_crc_run <= 1'd0;
		dataw_crc_converter_converter_source_payload_data <= 8'd0;
		dataw_crc_converter_converter_source_payload_valid_token_count <= 4'd0;
		dataw_crc_converter_converter_demux <= 3'd0;
		dataw_crc_converter_converter_strobe_all <= 1'd0;
		dataw_crc_buf_pipe_valid_source_valid <= 1'd0;
		dataw_crc_buf_pipe_valid_source_payload_data <= 8'd0;
	end
	sdphydataw_state <= sdphydataw_next_state;
	if (dataw_accepted1_sdphydataw_next_value_ce0) begin
		dataw_accepted1 <= dataw_accepted1_sdphydataw_next_value0;
	end
	if (dataw_crc_error_sdphydataw_next_value_ce1) begin
		dataw_crc_error <= dataw_crc_error_sdphydataw_next_value1;
	end
	if (dataw_write_error_sdphydataw_next_value_ce2) begin
		dataw_write_error <= dataw_write_error_sdphydataw_next_value2;
	end
	if (dataw_count_sdphydataw_next_value_ce3) begin
		dataw_count <= dataw_count_sdphydataw_next_value3;
	end
	if (dataw_counter_sdphydataw_next_value_ce4) begin
		dataw_counter <= dataw_counter_sdphydataw_next_value4;
	end
	if (dataw_crc_timeout_sdphydataw_next_value_ce5) begin
		dataw_crc_timeout <= dataw_crc_timeout_sdphydataw_next_value5;
	end
	if (dataw_timeout_count_sdphydataw_next_value_ce6) begin
		dataw_timeout_count <= dataw_timeout_count_sdphydataw_next_value6;
	end
	if (dataw_busy_timeout_sdphydataw_next_value_ce7) begin
		dataw_busy_timeout <= dataw_busy_timeout_sdphydataw_next_value7;
	end
	if (datar_datar_pads_in_valid) begin
		datar_datar_run <= (datar_datar_start | datar_datar_run);
	end
	if (datar_datar_converter_converter_source_ready) begin
		datar_datar_converter_converter_strobe_all <= 1'd0;
	end
	if (datar_datar_converter_converter_load_part) begin
		if (((datar_datar_converter_converter_demux == 1'd1) | datar_datar_converter_converter_sink_last)) begin
			datar_datar_converter_converter_demux <= 1'd0;
			datar_datar_converter_converter_strobe_all <= 1'd1;
		end else begin
			datar_datar_converter_converter_demux <= (datar_datar_converter_converter_demux + 1'd1);
		end
	end
	if ((datar_datar_converter_converter_source_valid & datar_datar_converter_converter_source_ready)) begin
		if ((datar_datar_converter_converter_sink_valid & datar_datar_converter_converter_sink_ready)) begin
			datar_datar_converter_converter_source_first <= datar_datar_converter_converter_sink_first;
			datar_datar_converter_converter_source_last <= datar_datar_converter_converter_sink_last;
		end else begin
			datar_datar_converter_converter_source_first <= 1'd0;
			datar_datar_converter_converter_source_last <= 1'd0;
		end
	end else begin
		if ((datar_datar_converter_converter_sink_valid & datar_datar_converter_converter_sink_ready)) begin
			datar_datar_converter_converter_source_first <= (datar_datar_converter_converter_sink_first | datar_datar_converter_converter_source_first);
			datar_datar_converter_converter_source_last <= (datar_datar_converter_converter_sink_last | datar_datar_converter_converter_source_last);
		end
	end
	if (datar_datar_converter_converter_load_part) begin
		case (datar_datar_converter_converter_demux)
			1'd0: begin
				datar_datar_converter_converter_source_payload_data[7:4] <= datar_datar_converter_converter_sink_payload_data;
			end
			1'd1: begin
				datar_datar_converter_converter_source_payload_data[3:0] <= datar_datar_converter_converter_sink_payload_data;
			end
		endcase
	end
	if (datar_datar_converter_converter_load_part) begin
		datar_datar_converter_converter_source_payload_valid_token_count <= (datar_datar_converter_converter_demux + 1'd1);
	end
	if (((~datar_datar_buf_pipe_valid_source_valid) | datar_datar_buf_pipe_valid_source_ready)) begin
		datar_datar_buf_pipe_valid_source_valid <= datar_datar_buf_pipe_valid_sink_valid;
		datar_datar_buf_pipe_valid_source_first <= datar_datar_buf_pipe_valid_sink_first;
		datar_datar_buf_pipe_valid_source_last <= datar_datar_buf_pipe_valid_sink_last;
		datar_datar_buf_pipe_valid_source_payload_data <= datar_datar_buf_pipe_valid_sink_payload_data;
	end
	if (datar_datar_reset) begin
		datar_datar_run <= 1'd0;
		datar_datar_converter_converter_source_payload_data <= 8'd0;
		datar_datar_converter_converter_source_payload_valid_token_count <= 2'd0;
		datar_datar_converter_converter_demux <= 1'd0;
		datar_datar_converter_converter_strobe_all <= 1'd0;
		datar_datar_buf_pipe_valid_source_valid <= 1'd0;
		datar_datar_buf_pipe_valid_source_payload_data <= 8'd0;
	end
	sdphydatar_state <= sdphydatar_next_state;
	if (datar_count_sdphydatar_next_value_ce0) begin
		datar_count <= datar_count_sdphydatar_next_value0;
	end
	if (datar_timeout_sdphydatar_next_value_ce1) begin
		datar_timeout <= datar_timeout_sdphydatar_next_value1;
	end
	if (datar_datar_reset_sdphydatar_next_value_ce2) begin
		datar_datar_reset <= datar_datar_reset_sdphydatar_next_value2;
	end
	clk_i_d <= clk_i;
	core_done_d <= core_cmd_done;
	core_irq <= (core_cmd_done & (~core_done_d));
	if (core_crc7_inserter_reset) begin
		core_crc7_inserter_reg0 <= 1'd0;
	end else begin
		if (core_crc7_inserter_enable) begin
			core_crc7_inserter_reg0 <= core_crc7_inserter_reg40;
		end
	end
	if (core_crc16_inserter_crc0_reset) begin
		core_crc16_inserter_crc0_reg0 <= 1'd0;
	end else begin
		if (core_crc16_inserter_crc0_enable) begin
			core_crc16_inserter_crc0_reg0 <= core_crc16_inserter_crc0_reg2;
		end
	end
	if (core_crc16_inserter_crc1_reset) begin
		core_crc16_inserter_crc1_reg0 <= 1'd0;
	end else begin
		if (core_crc16_inserter_crc1_enable) begin
			core_crc16_inserter_crc1_reg0 <= core_crc16_inserter_crc1_reg2;
		end
	end
	if (core_crc16_inserter_crc2_reset) begin
		core_crc16_inserter_crc2_reg0 <= 1'd0;
	end else begin
		if (core_crc16_inserter_crc2_enable) begin
			core_crc16_inserter_crc2_reg0 <= core_crc16_inserter_crc2_reg2;
		end
	end
	if (core_crc16_inserter_crc3_reset) begin
		core_crc16_inserter_crc3_reg0 <= 1'd0;
	end else begin
		if (core_crc16_inserter_crc3_enable) begin
			core_crc16_inserter_crc3_reg0 <= core_crc16_inserter_crc3_reg2;
		end
	end
	crc16inserter_state <= crc16inserter_next_state;
	if (core_crc16_inserter_count_crc16inserter_next_value_ce) begin
		core_crc16_inserter_count <= core_crc16_inserter_count_crc16inserter_next_value;
	end
	if (((core_fifo_level_we & core_fifo_level_writable) & (~core_fifo_replace))) begin
		core_fifo_produce <= (core_fifo_produce + 1'd1);
	end
	if (core_fifo_do_read) begin
		core_fifo_consume <= (core_fifo_consume + 1'd1);
	end
	if (((core_fifo_level_we & core_fifo_level_writable) & (~core_fifo_replace))) begin
		if ((~core_fifo_do_read)) begin
			core_fifo_level <= (core_fifo_level + 1'd1);
		end
	end else begin
		if (core_fifo_do_read) begin
			core_fifo_level <= (core_fifo_level - 1'd1);
		end
	end
	if (core_fifo_reset) begin
		core_fifo_level <= 4'd0;
		core_fifo_produce <= 3'd0;
		core_fifo_consume <= 3'd0;
	end
	fsm_state <= fsm_next_state;
	if (core_cmd_done_fsm_next_value_ce0) begin
		core_cmd_done <= core_cmd_done_fsm_next_value0;
	end
	if (core_data_done_fsm_next_value_ce1) begin
		core_data_done <= core_data_done_fsm_next_value1;
	end
	if (core_cmd_count_fsm_next_value_ce2) begin
		core_cmd_count <= core_cmd_count_fsm_next_value2;
	end
	if (core_data_count_fsm_next_value_ce3_lane0) begin
		core_data_count[7:0] <= core_data_count_fsm_next_value3[7:0];
	end
	if (core_data_count_fsm_next_value_ce3_lane1) begin
		core_data_count[15:8] <= core_data_count_fsm_next_value3[15:8];
	end
	if (core_data_count_fsm_next_value_ce3_lane2) begin
		core_data_count[23:16] <= core_data_count_fsm_next_value3[23:16];
	end
	if (core_data_count_fsm_next_value_ce3_lane3) begin
		core_data_count[31:24] <= core_data_count_fsm_next_value3[31:24];
	end
	if (core_cmd_error_fsm_next_value_ce4) begin
		core_cmd_error <= core_cmd_error_fsm_next_value4;
	end
	if (core_cmd_timeout_fsm_next_value_ce5) begin
		core_cmd_timeout <= core_cmd_timeout_fsm_next_value5;
	end
	if (core_data_error_fsm_next_value_ce6) begin
		core_data_error <= core_data_error_fsm_next_value6;
	end
	if (core_data_timeout_fsm_next_value_ce7) begin
		core_data_timeout <= core_data_timeout_fsm_next_value7;
	end
	if (core_cmd_response_status_fsm_next_value_ce8) begin
		core_cmd_response_status <= core_cmd_response_status_fsm_next_value8;
	end
	if (card_detect_clear) begin
		card_detect_pending <= 1'd0;
	end
	if (card_detect_trigger) begin
		card_detect_pending <= 1'd1;
	end
	if (data_timeout_clear) begin
		data_timeout_pending <= 1'd0;
	end
	if (data_timeout_trigger) begin
		data_timeout_pending <= 1'd1;
	end
	interface0_csr_dat_r <= 1'd0;
	if (csrbank0_sel) begin
		case (interface0_csr_adr[8:0])
			1'd0: begin
				interface0_csr_dat_r <= csrbank0_sel_card_detect_w;
			end
			1'd1: begin
				interface0_csr_dat_r <= csrbank0_sel_clocker_divider0_w;
			end
			2'd2: begin
				interface0_csr_dat_r <= init_initialize_w;
			end
			2'd3: begin
				interface0_csr_dat_r <= csrbank0_sel_dataw_status_w;
			end
			3'd4: begin
				interface0_csr_dat_r <= csrbank0_sel_dataw_timeout_w;
			end
			3'd5: begin
				interface0_csr_dat_r <= csrbank0_sel_dataw_timeout_count_w;
			end
		endcase
	end
	card_detect_re <= csrbank0_sel_card_detect_re;
	if (csrbank0_sel_clocker_divider0_re) begin
		clocker_storage[8:0] <= csrbank0_sel_clocker_divider0_r;
	end
	clocker_re <= csrbank0_sel_clocker_divider0_re;
	dataw_status_re <= csrbank0_sel_dataw_status_re;
	dataw_timeout_re <= csrbank0_sel_dataw_timeout_re;
	dataw_timeout_count_re <= csrbank0_sel_dataw_timeout_count_re;
	wishbone2csr0_state <= wishbone2csr0_next_state;
	if (interface0_csr_dat_w_wishbone2csr0_next_value_ce0) begin
		interface0_csr_dat_w <= interface0_csr_dat_w_wishbone2csr0_next_value0;
	end
	if (interface0_csr_adr_wishbone2csr0_next_value_ce1) begin
		interface0_csr_adr <= interface0_csr_adr_wishbone2csr0_next_value1;
	end
	if (interface0_csr_re_wishbone2csr0_next_value_ce2) begin
		interface0_csr_re <= interface0_csr_re_wishbone2csr0_next_value2;
	end
	if (interface0_csr_we_wishbone2csr0_next_value_ce3) begin
		interface0_csr_we <= interface0_csr_we_wishbone2csr0_next_value3;
	end
	interface1_csr_dat_r <= 1'd0;
	if (csrbank1_sel) begin
		case (interface1_csr_adr[8:0])
			1'd0: begin
				interface1_csr_dat_r <= csrbank1_sel_cmd_argument0_w;
			end
			1'd1: begin
				interface1_csr_dat_r <= csrbank1_sel_cmd_command0_w;
			end
			2'd2: begin
				interface1_csr_dat_r <= csrbank1_sel_cmd_send0_w;
			end
			2'd3: begin
				interface1_csr_dat_r <= csrbank1_sel_cmd_response3_w;
			end
			3'd4: begin
				interface1_csr_dat_r <= csrbank1_sel_cmd_response2_w;
			end
			3'd5: begin
				interface1_csr_dat_r <= csrbank1_sel_cmd_response1_w;
			end
			3'd6: begin
				interface1_csr_dat_r <= csrbank1_sel_cmd_response0_w;
			end
			3'd7: begin
				interface1_csr_dat_r <= csrbank1_sel_cmd_event_w;
			end
			4'd8: begin
				interface1_csr_dat_r <= csrbank1_sel_data_event_w;
			end
			4'd9: begin
				interface1_csr_dat_r <= csrbank1_sel_block_length0_w;
			end
			4'd10: begin
				interface1_csr_dat_r <= csrbank1_sel_block_count0_w;
			end
		endcase
	end
	if (csrbank1_sel_cmd_argument0_re) begin
		core_cmd_argument_storage[31:0] <= csrbank1_sel_cmd_argument0_r;
	end
	core_cmd_argument_re <= csrbank1_sel_cmd_argument0_re;
	if (csrbank1_sel_cmd_command0_re) begin
		core_cmd_command_storage[13:0] <= csrbank1_sel_cmd_command0_r;
	end
	core_cmd_command_re <= csrbank1_sel_cmd_command0_re;
	if (csrbank1_sel_cmd_send0_re) begin
		core_cmd_send_storage <= csrbank1_sel_cmd_send0_r;
	end
	core_cmd_send_re <= csrbank1_sel_cmd_send0_re;
	core_cmd_response_re <= csrbank1_sel_cmd_response0_re;
	core_cmd_event_re <= csrbank1_sel_cmd_event_re;
	core_data_event_re <= csrbank1_sel_data_event_re;
	if (csrbank1_sel_block_length0_re) begin
		core_block_length_storage[9:0] <= csrbank1_sel_block_length0_r;
	end
	core_block_length_re <= csrbank1_sel_block_length0_re;
	if (csrbank1_sel_block_count0_re) begin
		core_block_count_storage[31:0] <= csrbank1_sel_block_count0_r;
		core_block_count_minus1 <= csrbank1_sel_block_count0_r - 1'd1;
	end
	core_block_count_re <= csrbank1_sel_block_count0_re;
	wishbone2csr1_state <= wishbone2csr1_next_state;
	if (interface1_csr_dat_w_wishbone2csr1_next_value_ce0) begin
		interface1_csr_dat_w <= interface1_csr_dat_w_wishbone2csr1_next_value0;
	end
	if (interface1_csr_adr_wishbone2csr1_next_value_ce1) begin
		interface1_csr_adr <= interface1_csr_adr_wishbone2csr1_next_value1;
	end
	if (interface1_csr_re_wishbone2csr1_next_value_ce2) begin
		interface1_csr_re <= interface1_csr_re_wishbone2csr1_next_value2;
	end
	if (interface1_csr_we_wishbone2csr1_next_value_ce3) begin
		interface1_csr_we <= interface1_csr_we_wishbone2csr1_next_value3;
	end
	interface2_csr_dat_r <= 1'd0;
	if (csrbank2_sel) begin
		case (interface2_csr_adr[8:0])
			1'd0: begin
				interface2_csr_dat_r <= csrbank2_sel_status_w;
			end
			1'd1: begin
				interface2_csr_dat_r <= csrbank2_sel_pending_w;
			end
			2'd2: begin
				interface2_csr_dat_r <= csrbank2_sel_enable0_w;
			end
		endcase
	end
	status_re <= csrbank2_sel_status_re;
	if (csrbank2_sel_pending_re) begin
		pending_r[2:0] <= csrbank2_sel_pending_r;
	end
	pending_re <= csrbank2_sel_pending_re;
	if (csrbank2_sel_enable0_re) begin
		enable_storage[2:0] <= csrbank2_sel_enable0_r;
	end
	enable_re <= csrbank2_sel_enable0_re;
	wishbone2csr2_state <= wishbone2csr2_next_state;
	if (interface2_csr_dat_w_wishbone2csr2_next_value_ce0) begin
		interface2_csr_dat_w <= interface2_csr_dat_w_wishbone2csr2_next_value0;
	end
	if (interface2_csr_adr_wishbone2csr2_next_value_ce1) begin
		interface2_csr_adr <= interface2_csr_adr_wishbone2csr2_next_value1;
	end
	if (interface2_csr_re_wishbone2csr2_next_value_ce2) begin
		interface2_csr_re <= interface2_csr_re_wishbone2csr2_next_value2;
	end
	if (interface2_csr_we_wishbone2csr2_next_value_ce3) begin
		interface2_csr_we <= interface2_csr_we_wishbone2csr2_next_value3;
	end
	if (sys_rst) begin
		card_detect_re <= 1'd0;
		clocker_storage <= 9'd256;
		clocker_re <= 1'd0;
		clocker_clk1 <= 1'd0;
		clocker_count <= 10'd0;
		clocker_clk_d <= 1'd0;
		clocker_ce_delayed <= 1'd0;
		init_count <= 8'd0;
		cmdw_count <= 8'd0;
		cmdr_timeout <= 32'd100000000;
		cmdr_count <= 8'd0;
		cmdr_busy <= 1'd0;
		cmdr_cmdr_run <= 1'd0;
		cmdr_cmdr_converter_converter_source_payload_data <= 8'd0;
		cmdr_cmdr_converter_converter_source_payload_valid_token_count <= 4'd0;
		cmdr_cmdr_converter_converter_demux <= 3'd0;
		cmdr_cmdr_converter_converter_strobe_all <= 1'd0;
		cmdr_cmdr_buf_pipe_valid_source_valid <= 1'd0;
		cmdr_cmdr_buf_pipe_valid_source_payload_data <= 8'd0;
		cmdr_cmdr_reset <= 1'd0;
		dataw_status_re <= 1'd0;
		dataw_timeout_re <= 1'd0;
		dataw_timeout_count_re <= 1'd0;
		dataw_counter <= 32'd100000000;
		dataw_count <= 8'd0;
		dataw_accepted1 <= 1'd0;
		dataw_crc_error <= 1'd0;
		dataw_write_error <= 1'd0;
		dataw_busy_timeout <= 1'd0;
		dataw_crc_timeout <= 1'd0;
		dataw_timeout_count <= 32'd0;
		dataw_crc_run <= 1'd0;
		dataw_crc_converter_converter_source_payload_data <= 8'd0;
		dataw_crc_converter_converter_source_payload_valid_token_count <= 4'd0;
		dataw_crc_converter_converter_demux <= 3'd0;
		dataw_crc_converter_converter_strobe_all <= 1'd0;
		dataw_crc_buf_pipe_valid_source_valid <= 1'd0;
		dataw_crc_buf_pipe_valid_source_payload_data <= 8'd0;
		datar_timeout <= 32'd100000000;
		datar_count <= 10'd0;
		datar_datar_run <= 1'd0;
		datar_datar_converter_converter_source_payload_data <= 8'd0;
		datar_datar_converter_converter_source_payload_valid_token_count <= 2'd0;
		datar_datar_converter_converter_demux <= 1'd0;
		datar_datar_converter_converter_strobe_all <= 1'd0;
		datar_datar_buf_pipe_valid_source_valid <= 1'd0;
		datar_datar_buf_pipe_valid_source_payload_data <= 8'd0;
		datar_datar_reset <= 1'd0;
		clk_i_d <= 1'd0;
		card_detect_irq <= 1'd0;
		card_detect_d <= 1'd0;
		core_irq <= 1'd0;
		core_cmd_argument_storage <= 32'd0;
		core_cmd_argument_re <= 1'd0;
		core_cmd_command_storage <= 14'd0;
		core_cmd_command_re <= 1'd0;
		core_cmd_send_storage <= 1'd0;
		core_cmd_send_re <= 1'd0;
		core_cmd_response_status <= 128'd0;
		core_cmd_response_re <= 1'd0;
		core_cmd_event_re <= 1'd0;
		core_data_event_re <= 1'd0;
		core_block_length_storage <= 10'd0;
		core_block_length_re <= 1'd0;
		core_block_count_storage <= 32'd0;
		core_block_count_minus1 <= 32'hFFFFFFFF;
		core_block_count_re <= 1'd0;
		core_crc7_inserter_reg0 <= 7'd0;
		core_crc16_inserter_count <= 3'd0;
		core_crc16_inserter_crc0_reg0 <= 16'd0;
		core_crc16_inserter_crc1_reg0 <= 16'd0;
		core_crc16_inserter_crc2_reg0 <= 16'd0;
		core_crc16_inserter_crc3_reg0 <= 16'd0;
		core_fifo_level <= 4'd0;
		core_fifo_produce <= 3'd0;
		core_fifo_consume <= 3'd0;
		core_cmd_count <= 3'd0;
		core_cmd_done <= 1'd0;
		core_cmd_error <= 1'd0;
		core_cmd_timeout <= 1'd0;
		core_data_count <= 32'd0;
		core_data_done <= 1'd0;
		core_data_error <= 1'd0;
		core_data_timeout <= 1'd0;
		core_done_d <= 1'd0;
		card_detect_pending <= 1'd0;
		data_timeout_pending <= 1'd0;
		status_re <= 1'd0;
		pending_re <= 1'd0;
		pending_r <= 3'd0;
		enable_storage <= 3'd0;
		enable_re <= 1'd0;
		interface0_csr_re <= 1'd0;
		interface0_csr_we <= 1'd0;
		interface1_csr_re <= 1'd0;
		interface1_csr_we <= 1'd0;
		interface2_csr_re <= 1'd0;
		interface2_csr_we <= 1'd0;
		sdphyinit_state <= 1'd0;
		sdphycmdw_state <= 2'd0;
		sdphycmdr_state <= 3'd0;
		sdphydataw_state <= 3'd0;
		sdphydatar_state <= 3'd0;
		crc16inserter_state <= 1'd0;
		fsm_state <= 3'd0;
		wishbone2csr0_state <= 2'd0;
		wishbone2csr1_state <= 2'd0;
		wishbone2csr2_state <= 2'd0;
	end
	i <= (~clocker_clk0);
end

reg [9:0] storage[0:7];
reg [9:0] memdat;
always @(posedge sys_clk) begin
	if (core_fifo_wrport_we)
		storage[core_fifo_wrport_adr] <= core_fifo_wrport_dat_w;
	memdat <= storage[core_fifo_wrport_adr];
end

always @(posedge sys_clk) begin
end

assign core_fifo_wrport_dat_r = memdat;
assign core_fifo_rdport_dat_r = storage[core_fifo_rdport_adr];

// SD_CLK pad clock-side phase select.  sd_clk_a
// is the historical registered output; sd_clk_b latches the same
// next-level expression on the negative sys edge (a 5 ns delayed
// copy).  clocker_divider bit 0 selects the pad clock when the SD
// divider is 2 ([8:1]==1, 50 MHz); other dividers keep phase A.
// The PHY input strobe (sdpads_data_i_ce) is deliberately untouched.
wire sd_clk_a;
DFFSE DFFSE(
	.CE(1'd1),
	.CLK(sys_clk),
	.D((~clocker_clk0)),
	.SET(1'd0),
	.Q(sd_clk_a)
);
reg sd_clk_next_q = 1'd0;
always @(posedge sys_clk) begin
	sd_clk_next_q <= (~clocker_clk0);
end
reg sd_clk_b = 1'd0;
always @(negedge sys_clk) begin
	sd_clk_b <= sd_clk_next_q;
end
wire sd_clk_phase_eff = clocker_storage[0] & (clocker_storage[8:1] == 8'd1);
assign sd_clk = sd_clk_phase_eff ? sd_clk_b : sd_clk_a;

IOBUF IOBUF(
	.I(gw5asdrtristateimpl0__o),
	.OEN(gw5asdrtristateimpl0_oe_n),
	.IO(sd_cmd),
	.O(gw5asdrtristateimpl0__i)
);

IOBUF IOBUF_1(
	.I(sd_data_pad[0]),
	.OEN(gw5asdrtristateimpl1_oe_n),
	.IO(sd_data[0]),
	.O(gw5asdrtristateimpl1__i)
);

IOBUF IOBUF_2(
	.I(sd_data_pad[1]),
	.OEN(gw5asdrtristateimpl2_oe_n),
	.IO(sd_data[1]),
	.O(gw5asdrtristateimpl2__i)
);

IOBUF IOBUF_3(
	.I(sd_data_pad[2]),
	.OEN(gw5asdrtristateimpl3_oe_n),
	.IO(sd_data[2]),
	.O(gw5asdrtristateimpl3__i)
);

IOBUF IOBUF_4(
	.I(sd_data_pad[3]),
	.OEN(gw5asdrtristateimpl4_oe_n),
	.IO(sd_data[3]),
	.O(gw5asdrtristateimpl4__i)
);

DFFSE DFFSE_1(
	.CE(1'd1),
	.CLK(sys_clk),
	.D(sdpads_cmd_o),
	.SET(1'd0),
	.Q(gw5asdrtristateimpl0__o)
);

DFFSE DFFSE_2(
	.CE(1'd1),
	.CLK(sys_clk),
	.D((~sdpads_cmd_oe)),
	.SET(1'd0),
	.Q(gw5asdrtristateimpl0_oe_n)
);

DFFSE DFFSE_3(
	.CE(1'd1),
	.CLK(sys_clk),
	.D(gw5asdrtristateimpl0__i),
	.SET(1'd0),
	.Q(sdpads_cmd_i)
);


DFFSE DFFSE_5(
	.CE(1'd1),
	.CLK(sys_clk),
	.D((~sdpads_data_oe)),
	.SET(1'd0),
	.Q(gw5asdrtristateimpl1_oe_n)
);

DFFSE DFFSE_6(
	.CE(1'd1),
	.CLK(sys_clk),
	.D(gw5asdrtristateimpl1__i),
	.SET(1'd0),
	.Q(sdpads_data_i[0])
);


DFFSE DFFSE_8(
	.CE(1'd1),
	.CLK(sys_clk),
	.D((~sdpads_data_oe)),
	.SET(1'd0),
	.Q(gw5asdrtristateimpl2_oe_n)
);

DFFSE DFFSE_9(
	.CE(1'd1),
	.CLK(sys_clk),
	.D(gw5asdrtristateimpl2__i),
	.SET(1'd0),
	.Q(sdpads_data_i[1])
);


DFFSE DFFSE_11(
	.CE(1'd1),
	.CLK(sys_clk),
	.D((~sdpads_data_oe)),
	.SET(1'd0),
	.Q(gw5asdrtristateimpl3_oe_n)
);

DFFSE DFFSE_12(
	.CE(1'd1),
	.CLK(sys_clk),
	.D(gw5asdrtristateimpl3__i),
	.SET(1'd0),
	.Q(sdpads_data_i[2])
);


DFFSE DFFSE_14(
	.CE(1'd1),
	.CLK(sys_clk),
	.D((~sdpads_data_oe)),
	.SET(1'd0),
	.Q(gw5asdrtristateimpl4_oe_n)
);

DFFSE DFFSE_15(
	.CE(1'd1),
	.CLK(sys_clk),
	.D(gw5asdrtristateimpl4__i),
	.SET(1'd0),
	.Q(sdpads_data_i[3])
);

reg [3:0] sd_data_i_neg = 4'd0;
always @(negedge sys_clk) begin
	if (sys_rst) begin
		sd_data_i_neg <= 4'd0;
	end else begin
		sd_data_i_neg <= {gw5asdrtristateimpl4__i, gw5asdrtristateimpl3__i,
		                   gw5asdrtristateimpl2__i, gw5asdrtristateimpl1__i};
	end
end
wire sd_rx_sample_neg = (clocker_storage[8:1] == 8'd1);
wire [3:0] sd_rx_data_i = sd_rx_sample_neg ? sd_data_i_neg : sdpads_data_i;

// Cycle-exact retiming of the core cmdw byte mux.
// The register takes the same index the core FSM count will take
// on this edge (its own next-value signals), so it holds f(count)
// in every cycle: identical waveform, one register boundary.
always @(posedge sys_clk) begin
	if (sys_rst) begin
		cmdw_sink_payload_data <= 8'd0;
	end else if ((fsm_state == 3'd1) || (fsm_next_state == 3'd1)) begin
		case (core_cmd_count_fsm_next_value_ce2 ? core_cmd_count_fsm_next_value2 : core_cmd_count)
			1'd0: begin
				cmdw_sink_payload_data <= {1'd0, 1'd1, core_cmd};
			end
			1'd1: begin
				cmdw_sink_payload_data <= core_cmd_argument_storage[31:24];
			end
			2'd2: begin
				cmdw_sink_payload_data <= core_cmd_argument_storage[23:16];
			end
			2'd3: begin
				cmdw_sink_payload_data <= core_cmd_argument_storage[15:8];
			end
			3'd4: begin
				cmdw_sink_payload_data <= core_cmd_argument_storage[7:0];
			end
			3'd5: begin
				cmdw_sink_payload_data <= {core_crc7_inserter_crc, 1'd1};
			end
		endcase
	end
end

// Latch the datar block length.  The core holds
// datar_sink_payload_block_length == core_block_length_storage for
// the whole transfer, so the latched value drives the datar last
// compare without traversing the core FSM state mux.
always @(posedge sys_clk) begin
	if (sys_rst) begin
		datar_block_length_latched <= 10'd0;
	end else if (datar_sink_valid) begin
		datar_block_length_latched <= datar_sink_payload_block_length;
	end
end

endmodule

