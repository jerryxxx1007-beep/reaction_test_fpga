module stroop_test;
reg clk=0, reset=1, sw=0;
always #5 clk=~clk;
stroop_top #(.RESULT_HOLD(3)) dut(.CLOCK_50(clk),.SW0(reset),.SW1(sw),
 .KEY0(1'b1),.KEY1(1'b1),.KEY2(1'b1),.KEY3(1'b1),
 .LEDR0(),.LEDR1(),.LEDR2(),.LEDG0(),.HEX0(),.HEX1(),.HEX2(),.HEX3(),.HEX4(),.HEX5(),.HEX6(),.HEX7(),
 .VGA_R(),.VGA_B(),.VGA_G(),.VGA_CLK(),.VGA_HS(),.VGA_VS(),.VGA_BLANK_N(),.VGA_SYNC_N());
`define C dut.game.u_ctrl
integer n,ms,co=0,ic=0;
reg [3:0] keys=0;
reg frame=0;
reg [15:0] counter=0;
always @(negedge clk) counter<=counter==0 ? 16'd49999 : 16'd0;
task tick; begin @(negedge clk);end endtask
initial begin
 repeat(180000)tick(); $fatal(1,"watchdog");
end
initial begin
 repeat(3)tick();reset=0;sw=1;
 force dut.game.frame_tick=frame;
 force dut.game.k0_press=keys[0];
 force dut.game.k1_press=keys[1];
 force dut.game.k2_press=keys[2];
 force dut.game.k3_press=keys[3];
 force `C.cyc_cnt=counter;
 for(n=1;n<=20;n=n+1)begin
  wait(`C.state==6);tick();repeat(4)tick();
  if(`C.page_o===1)$fatal(1,"early");
  frame=1;tick();frame=0;
  if(`C.page_o!==1 || `C.trial_no_o!==n || {dut.LEDR0,dut.LEDR1,dut.LEDR2,dut.LEDG0}!==0)$fatal(1,"start");
  ms=n==20 ? 8000 : `C.word_color==`C.ink_color ? 2200 : 480;
  if(`C.word_color==`C.ink_color)co+=ms;else ic+=ms;
  wait(`C.ms_counter==ms);tick();
  if(n!=20)keys=1<<(`C.ink_color^(n==7));
  tick();keys=0;
  wait(`C.page_o==2);tick();
  if(`C.judge_o!==(n==20 ? 3 : n==7 ? 2 : 1) || `C.rt_ms!==ms)$fatal(1,"judge %d %d",n,`C.rt_ms);
  if(ms==2200 && `C.seg7_data[15:0]!==16'h2200)$fatal(1,"thousands");
 end
 wait(`C.page_o==3);repeat(5)tick();
 if(`C.cnt_correct!==18 || `C.cnt_wrong!==2 || `C.cnt_cong!==10 || `C.cnt_incong!==10 ||
   `C.avg_all_o!==(co+ic+10)/20 || `C.interference_signed_o!==((ic+5)/10-(co+5)/10))$fatal(1,"totals");
 $display("PASS Stroop 20 trials, mean %d signed %d",`C.avg_all_o,`C.interference_signed_o);
 sw=0;repeat(6)tick();sw=1;repeat(6)tick();frame=1;tick();
 if(`C.page_o!==1 || `C.trial_no_o!==1 || `C.cnt_correct!==0 || `C.sum_all!==0)$fatal(1,"replay");
 $display("PASS Stroop restart"); $finish;
end
`undef C
endmodule
