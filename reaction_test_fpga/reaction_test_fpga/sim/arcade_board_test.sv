module arcade_board_test;
reg clk=0,k0=0,k1=1,k2=1,k3=1,sw0=0,sw1=0;
reg [3:0] sel=0;
wire [17:0] red;
wire [8:0] green;
wire [23:0] rgb;
wire [55:0] hex;
wire blank,vs,hs,vclk,sync,lrs,lrw,len,lon,lb;
wire [3:0] lcd;
always #10 clk=~clk;
task_select_top t(.CLOCK_50(clk),.KEY0(k0),.KEY1(k1),.KEY2(k2),.KEY3(k3),
 .SW17(sel[3]),.SW16(sel[2]),.SW15(sel[1]),.SW14(sel[0]),.SW0(sw0),.SW1(sw1),
 .VGA_R(rgb[23:16]),.VGA_G(rgb[15:8]),.VGA_B(rgb[7:0]),.VGA_HS(hs),.VGA_VS(vs),.VGA_CLK(vclk),.VGA_SYNC_N(sync),.VGA_BLANK_N(blank),
 .HEX0(hex[6:0]),.HEX1(hex[13:7]),.HEX2(hex[20:14]),.HEX3(hex[27:21]),.HEX4(hex[34:28]),.HEX5(hex[41:35]),.HEX6(hex[48:42]),.HEX7(hex[55:49]),
 .LEDR(red),.LEDG(green),.LCD_RS(lrs),.LCD_RW(lrw),.LCD_EN(len),.LCD_ON(lon),.LCD_BLON(lb),.LCD_DATA(lcd));
integer m, samples=0;
reg [26:0] expected;
reg valid=0;
reg [23:0] src;
always @(posedge clk) begin
 if(t.rst2) valid=0;
 else if(!t.t2_VGA_CLK) begin
  case(t.sel)
   0: src=t.rx_video;
   1: src={t.t2_VGA_R,t.t2_VGA_G,t.t2_VGA_B};
   default:src=t.picture;
  endcase
  expected={t.x<640 && t.y<480 ? src : 24'd0,t.x<640 && t.y<480,
            !(t.x>=656 && t.x<752),!(t.y>=490 && t.y<492)};
  valid=1;
 end
end
// Check both half cycles including the DAC sampling edge.
always @(negedge clk) if(valid && !t.rst2)begin
 if($isunknown(expected) || {rgb,blank,hs,vs}!==expected || vclk!==~t.t2_VGA_CLK)
    $fatal(1,"VGA data/sync phase mismatch at %d %d",t.x,t.y);
 if(vclk)samples=samples+1;
end
initial begin
 repeat(50100)@(negedge clk);k0=1;
 if(rgb===0 || $isunknown(rgb) || t.sel!==0)$fatal(1,"reaction selection");
 sel=4;repeat(100)@(negedge clk);
 if(t.sel!==1)$fatal(1,"Stroop video");
 for(m=8;m<16;m=m+1)begin
  sel=m; repeat(120)@(negedge clk);
  if(t.games.game!==sel[2:1] || t.games.duo!==(sel[2]&sel[0]) || t.games.state!==0)$fatal(1,"selector");
  if($isunknown({rgb,hex,green,red,hs,vs}) || (blank && rgb===0))$fatal(1,"floating outputs %h %h %b %b",rgb,hex,green,red);
 end
 sel=8;repeat(840010)@(negedge clk);
 sel=12;repeat(840010)@(negedge clk);
 if(samples<840000)$fatal(1,"short scan");
 $display("PASS VGA data and sync on both clock phases, %d samples",samples);
 $display("PASS board 00/01/10/11 and SW15/14");
 sw1=1;repeat(500000)@(negedge clk);
 if(t.games.state!==0)$fatal(1,"switch bounce");
 repeat(560000)@(negedge clk);
 if(t.games.state!==1)$fatal(1,"start");
 sw0=1;repeat(6)@(negedge clk);
 if(t.games.state!==0)$fatal(1,"reset");
 $display("PASS physical SW1 debounce, countdown and SW0 reset");
 $finish;
end
endmodule