// Timing constraints shared by the SATA and SFP1 builds.
//
// The merged SerDes IP contains both PHY groups (Q1 LN2/LN3 for SATA and
// Q1L1 for the loopback test), so the hierarchical pin paths use wildcards.
// The SerDes fabric side runs at the 80-bit word clock: 75 MHz at 6G,
// 37.5 MHz at 3G, 18.75 MHz at 1.5G. This period only over-constrains the
// slower tiers. `drp_clk` names the life clock net kept for the asynchronous
// clock-group reference; the DRP/UPAR island uses oob_clk.
// Do not merge the clock groups without adding synchronizers first.

create_clock -name drp_clk -period 16.667 -waveform {0 8.333} [get_pins {*gtr12_quad_inst1/FABRIC_CM_LIFE_CLK_O}]
create_clock -name usr_clk_16m -period 62.500 [get_ports {usr_clk}]
create_clock -name clk_50m -period 20.000 [get_ports {clk}]
create_clock -name tx_pcs_clk -period 13.333 -waveform {0 6.6665} [get_pins {*gtr12_quad_inst1/LANE1_PCS_TX_O_FABRIC_CLK *gtr12_quad_inst1/LANE3_PCS_TX_O_FABRIC_CLK}]
create_clock -name rx_pcs_clk -period 13.333 -waveform {0 6.6665} [get_pins {*gtr12_quad_inst1/LANE1_PCS_RX_O_FABRIC_CLK *gtr12_quad_inst1/LANE2_PCS_RX_O_FABRIC_CLK}]
create_clock -name oob_clk -period 8.000 -waveform {0 4.000} [get_pins {*u_pll_oob_125m/u_pll/PLL_inst/CLKOUT0}]
set_clock_groups -asynchronous -group [get_clocks {tx_pcs_clk}] -group [get_clocks {rx_pcs_clk}] -group [get_clocks {oob_clk}]
set_false_path -from [get_ports {key0}]
set_clock_groups -asynchronous -group [get_clocks {clk_50m}] -group [get_clocks {usr_clk_16m}] -group [get_clocks {drp_clk}] -group [get_clocks {tx_pcs_clk}] -group [get_clocks {rx_pcs_clk}] -group [get_clocks {oob_clk}]

report_timing -setup -max_paths 1000 -max_common_paths 1
report_timing -hold -max_paths 1000 -max_common_paths 1
report_timing -recovery -max_paths 200 -max_common_paths 1
report_timing -removal -max_paths 200 -max_common_paths 1
report_high_fanout_nets -max_nets 200 -slr
report_route_congestion -max_grids 100 -min_route_congestion 0.5 -max_route_congestion 1
report_min_pulse_width -nworst 100 -detail
