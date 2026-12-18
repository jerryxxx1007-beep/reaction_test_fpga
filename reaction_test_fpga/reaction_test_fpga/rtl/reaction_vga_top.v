// Standalone build of task 1. The video clock continues through KEY0 reset.
module reaction_vga_top(
 input wire CLOCK_50,KEY0,KEY1,KEY2,
 output wire [17:0] LEDR,
 output wire [6:0] HEX0,HEX1,HEX2,HEX3,HEX4,HEX5,HEX6,HEX7,
 output wire [7:0] VGA_R,VGA_G,VGA_B,
 output wire VGA_CLK,VGA_HS,VGA_VS,VGA_BLANK_N,VGA_SYNC_N,
 output wire LCD_RS,LCD_RW,LCD_EN,LCD_ON,LCD_BLON,
 output wire [3:0] LCD_DATA);
 reg [9:0] por=0;
 always @(posedge CLOCK_50) if(!por[9])por<=por+1'b1;
 wire [9:0] x,y;
 wire [7:0] leds;
 wire stim;
 assign LEDR={10'd0,leds[7:1],stim};
 assign VGA_SYNC_N=1;
 vga_timing scan(.clk50(CLOCK_50),.rst_n(por[9]),.x(x),.y(y),.active(),
 .vga_clk(VGA_CLK),.hsync(VGA_HS),.vsync(VGA_VS),.blank_n(VGA_BLANK_N));
 reaction_test_top test(.CLOCK_50(CLOCK_50),.KEY0(KEY0 && por[9]),.KEY1(KEY1),.KEY2(KEY2),
 .scan_x(x),.scan_y(y),.video({VGA_R,VGA_G,VGA_B}),.LEDR0(stim),.LEDR(leds),
 .HEX0(HEX0),.HEX1(HEX1),.HEX2(HEX2),.HEX3(HEX3),.HEX4(HEX4),.HEX5(HEX5),.HEX6(HEX6),.HEX7(HEX7),
 .LCD_RS(LCD_RS),.LCD_RW(LCD_RW),.LCD_EN(LCD_EN),.LCD_ON(LCD_ON),.LCD_BLON(LCD_BLON),.LCD_DATA(LCD_DATA));
endmodule
