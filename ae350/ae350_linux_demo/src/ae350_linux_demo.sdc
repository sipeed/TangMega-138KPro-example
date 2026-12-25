//Copyright (C)2014-2024 GOWIN Semiconductor Corporation.
//All rights reserved.
//File Title: Timing Constraints file
//Tool Version: V1.9.10.03 (64-bit) 
//Created Time: 2024-10-28 17:59:33

create_clock -name clk50m -period 20 -waveform {0 10} [get_ports {CLK}]

// Flash pad-clock model.
// FLASH_SPI_CLK is an output pad driven by the protected AE350 SPI
// controller. No internal register is clocked by it: the applied timing
// report records "No timing paths" for flash_spi_clk and zero setup/hold
// endpoints. It is kept as an external flash device-interface model.
// No input/output delays are added because no documented board/device
// interface timing is available and fabricated delay values would create
// unverifiable constraints.
create_clock -name flash_spi_clk -period 10 -waveform {0 5} [get_ports {FLASH_SPI_CLK}]

create_clock -name ae350_tck_in -period 50 -waveform {0 25} [get_ports {TCK_IN}]


create_generated_clock -name ddr3_sysclk -source [get_ports {CLK}] -master_clock clk50m -divide_by 1 -multiply_by 2 -duty_cycle 50 [get_pins {u_gw_ahb_ddr3_top/u_gw_ahb_ddr3/u_DDR3_Memory_Interface_Top/gw3_top/u_ddr_phy_top/fclkdiv/CLKOUT}]
create_generated_clock -name ddr3_memory_clk -source [get_ports {CLK}] -master_clock clk50m -divide_by 1 -multiply_by 8 -duty_cycle 50 [get_pins {u_Gowin_PLL_DDR3/u_pll/PLL_inst/CLKOUT2}]
create_generated_clock -name ddr3_clkin -source [get_ports {CLK}] -master_clock clk50m -divide_by 1 -multiply_by 1 -duty_cycle 50 [get_pins {u_Gowin_PLL_DDR3/u_pll/PLL_inst/CLKOUT0}]

create_generated_clock -name ae350_ddr_clk -source [get_ports {CLK}] -master_clock clk50m -divide_by 1 -multiply_by 1 -duty_cycle 50 [get_pins {u_Gowin_PLL_AE350/u_pll/PLL_inst/CLKOUT0}]
create_generated_clock -name ae350_ahb_clk -source [get_ports {CLK}] -master_clock clk50m -divide_by 1 -multiply_by 2 -duty_cycle 50 [get_pins {u_Gowin_PLL_AE350/u_pll/PLL_inst/CLKOUT2}]
create_generated_clock -name ae350_apb_clk -source [get_ports {CLK}] -master_clock clk50m -divide_by 1 -multiply_by 2 -duty_cycle 50 [get_pins {u_Gowin_PLL_AE350/u_pll/PLL_inst/CLKOUT3}]
create_generated_clock -name ae350_core_clk -source [get_ports {CLK}] -master_clock clk50m -divide_by 1 -multiply_by 16 -duty_cycle 50 [get_pins {u_Gowin_PLL_AE350/u_pll/PLL_inst/CLKOUT1}]
create_generated_clock -name periph_clk -source [get_ports {CLK}] -master_clock clk50m -divide_by 5 -multiply_by 1 -duty_cycle 50 [get_pins {u_Gowin_PLL_AE350/u_pll/PLL_inst/CLKOUT4}]

// Open LiteX LiteSDCard SD host (sd_litesdcard_glue) behind the APB -> WB
// bridge. The glue runs entirely in the AE350 APB clock domain
// (APB_PCLK = ae350_apb_clk = 100 MHz); there is no independent pclk<->sdio
// CDC. SD_CLK is a divided OUTPUT generated inside SDPHYClocker from APB_PCLK,
// so declare it as its own clock (period only affects setup checks) and keep
// it in its own asynchronous group. No new create_clock is needed.
// SD pad-clock model. SD_CLK is the divided output of
// u_sd_litesdcard_glue; all glue logic is clocked by APB_PCLK and no
// internal register is clocked by SD_CLK (the applied timing report
// shows zero SD_CLK setup/hold endpoints). The clocker divider is
// software-programmable at runtime (clocker_storage, 9-bit, reset 256;
// div=2 -> 50 MHz), so no fixed generated-clock ratio exists. The
// period below models the intended 50 MHz card-interface operating
// point. The card-input capture margin at 50 MHz is addressed in the
// glue: clocker_divider bit 0 selects a 5 ns clock-side phase shift of
// the SD_CLK pad (effective at div=2) while the PHY input strobe stays
// fixed; IODELAY fine delay remains the follow-on option. Still an
// APB-domain, pad-model-only constraint.
create_clock -name SD_CLK -period 20 -waveform {0 10} [get_ports {SD_CLK}]

// LiteEth RGMII clocks (125 MHz).
// RGMII_RXC is the only new input clock. The glue generates TXC from its own
// Gowin_PLL_ETH125 (hclk 100 MHz -> 125 MHz), so eth_tx is not the
// forwarded RX clock. eth_tx_clk_125 is asynchronous to the AHB/sys domain
// (the MAC crosses eth_tx <-> sys in its own CDC) and to RGMII_RXC; both
// clocks share one asynchronous group, keeping the 12-group count.
create_clock -name eth_rgmii_rxc -period 8 -waveform {0 4} [get_ports {ETH_RGMII_RXC}]
create_generated_clock -name eth_tx_clk_125 -source [get_pins {u_Gowin_PLL_AE350/u_pll/PLL_inst/CLKOUT2}] -master_clock ae350_ahb_clk -divide_by 4 -multiply_by 5 -duty_cycle 50 [get_pins {u_eth_liteeth_glue/Gowin_PLL_ETH125/u_pll/PLL_inst/CLKOUT0}]

// Treat every clock domain as asynchronous. This removes inferred clock
// relationships, including the protected SoC/Flash and DDR CDC paths; it is a
// timing exception only and does not prove the CDC implementations are safe.

// The AE350 SMU RTC input and the PL PCA9548 I2C target share the single
// 10 MHz periph_clk generated from PLL CLKOUT4 (800 MHz VCO / 80).
// The PLL's fifth output is disabled in the IP (no wrapper port).

set_clock_groups -asynchronous  -group [get_clocks {clk50m}] 
                                -group [get_clocks {flash_spi_clk}] 
                                -group [get_clocks {ddr3_clkin}] 
                                -group [get_clocks {ddr3_sysclk}] 
                                -group [get_clocks {ddr3_memory_clk}] 
// ae350_ahb_clk and ae350_apb_clk are 1:1 synchronous clocks from the same
// AE350 PLL
// (MUG1031-1.3.1 §4.1), so they share ONE asynchronous group. AHB<->APB
// paths are analyzed and must be checked in the timing report.
                                -group [get_clocks {ae350_apb_clk ae350_ahb_clk}]
                                -group [get_clocks {ae350_ddr_clk}] 
                                -group [get_clocks {ae350_core_clk}] 
                                -group [get_clocks {SD_CLK}]
                                -group [get_clocks {periph_clk}]
                                -group [get_clocks {ae350_tck_in}]
                                -group [get_clocks {eth_rgmii_rxc eth_tx_clk_125}]

// USB preventive guard: these pads are asynchronous external pins whose values
// are only sunk into an unused logic trap (see ae350_linux_demo.v), so
// they have no functional timing requirement.
set_false_path -from [get_ports {usb_rxdp_i usb_rxdn_i usb_dxp_io usb_dxn_io usb_term_dp_io usb_term_dn_io}]

//set_operating_conditions -grade c -model slow -speed 1 -setup
//set_operating_conditions -grade c -model fast -speed 1 -hold
