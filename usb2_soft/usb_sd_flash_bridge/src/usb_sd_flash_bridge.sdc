// usb_sd_flash_bridge timing constraints.
// CLK_IN 50 MHz; PLLs generate 48 MHz, 960 MHz and 60 MHz (PHY_CLKOUT).
// SD_CLK is asynchronous to PHY_CLKOUT; SPI pins are not timed.
create_clock -name clk_50M -period 20 -waveform {0 10} [get_ports {CLK_IN}]
create_clock -name sclk -period 8.333 -waveform {0 4.166} [get_nets {u_USB_SoftPHY_Top/usb2_0_softphy/u_usb_20_phy_utmi/u_usb2_0_softphy/u_usb_phy_hs/sclk}] -add

create_generated_clock -name CLK_48M -source [get_ports {CLK_IN}] -master_clock clk_50M -divide_by 50 -multiply_by 48 [get_pins {u_pll_F/u_pll/PLL_inst/CLKOUT0}]
create_generated_clock -name PHY_CLKOUT -source [get_pins {u_pll_F/u_pll/PLL_inst/CLKOUT0}] -master_clock CLK_48M -divide_by 4 -multiply_by 5 [get_pins {u_pll_B/u_pll/PLL_inst/CLKOUT1}]
create_generated_clock -name fclk_960M  -source [get_pins {u_pll_F/u_pll/PLL_inst/CLKOUT0}] -master_clock CLK_48M -divide_by 2 -multiply_by 40 [get_pins {u_pll_B/u_pll/PLL_inst/CLKOUT0}]

create_clock -name SD_CLK_d -period 40 -waveform {0 20} [get_ports {sd_clk}]

set_clock_groups -asynchronous -group [get_clocks {PHY_CLKOUT}] -group [get_clocks {sclk}] -group [get_clocks {fclk_960M}] -group [get_clocks {clk_50M}] -group [get_clocks {SD_CLK_d}]

