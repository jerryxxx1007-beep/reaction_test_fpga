// 256 glyph slots x 16 rows. Path relative to proj_tasks.
module arcade_font(input wire clk,input wire [11:0] addr,output reg [15:0] line);
 (* ramstyle = "M9K" *) reg [15:0] bitmap [0:4095];
 initial $readmemh("../reaction_test_fpga/rtl/arcade_font.hexdata", bitmap);
 always @(posedge clk) line<=bitmap[addr];
endmodule
