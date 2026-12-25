//Copyright (C)2014-2026 Gowin Semiconductor Corporation.
//All rights reserved.
//File Title: Template file for instantiation
//Part Number: GW5AST-LV138FPG676AC1/I0
//Device: GW5AST-138
//Device Version: B


//Change the instance name and port connections to the signal names
//--------Copy here to design--------
    Gowin_PLL_DDR3 your_instance_name(
        .clkin(clkin), //input  clkin
        .init_clk(init_clk), //input  init_clk
        .enclk0(enclk0), //input  enclk0
        .enclk2(enclk2), //input  enclk2
        .clkout0(clkout0), //output  clkout0
        .clkout2(clkout2), //output  clkout2
        .lock(lock), //output  lock
        .reset(reset) //input  reset
);


//--------Copy end-------------------
