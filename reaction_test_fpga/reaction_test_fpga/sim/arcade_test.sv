module arcade_test;
reg clk=0,pwr=0,reset=0,enable=1,start=0;
reg [2:0] cfg=0;
reg [3:0] keys=0;
reg [9:0] x=0,y=0;
wire [23:0] rgb;
always #5 clk=~clk;
neuro_arcade #(.TICKS(1)) d(clk,pwr,reset,enable,cfg[2],cfg[1],cfg[0],start,keys,x,y,rgb,,,);
task automatic run_game(input [2:0] c);
 begin
 cfg=c;reset=1;repeat(3)@(negedge clk);reset=0;start=1;@(negedge clk);start=0;
 if(d.state!==1)$fatal(1,"start failed");
 end
endtask
task automatic press(input [3:0] value);
 begin keys=value;@(negedge clk);keys=0;end
endtask
integer f,n,k,j,s,p,q;
initial begin
 repeat(4)@(negedge clk);pwr=1;
 run_game(0);
 for(n=3;n<=12;n=n+1)begin
  wait(d.state==3);@(negedge clk);
  for(k=0;k<n;k=k+1) begin
   repeat(100)@(negedge clk);press(8>>d.symbol);
  end
  if(d.verdict!==1)$fatal(1,"memory failed");
 end
 wait(d.state==11);repeat(125)@(negedge clk);
 if(d.score[0]!==750 || d.stats[1]!==100 || d.record!==750 || d.span!==12)$fatal(1,"memory report");
 $display("PASS memory 10 levels, 75 inputs");
 run_game(0);wait(d.state==3);@(negedge clk);press(15);wait(d.state==11);
 if(d.record!==750 || d.score[0]!==0)$fatal(1,"record");
 run_game(2);
 for(n=0;n<10;n=n+1)begin
  wait(d.state==4);
  while(d.state==4)begin
   @(negedge clk);y=d.timer%17==0?480:0;
   for(j=0;j<d.balls;j=j+1)if(d.bx[j]<45 || d.bx[j]>595 || d.by[j]<118 || d.by[j]>375)$fatal(1,"ball out of bounds");
  end
  y=0;
  if(d.state!==5 || d.candidate(d.slot)!==d.target)$fatal(1,"candidate");
  for(j=0;j<4;j=j+1)for(k=0;k<j;k=k+1)if(d.candidate(j)==d.candidate(k))$fatal(1,"duplicate");
  press(8>>d.slot);
 end
 wait(d.state==11);if(d.score[0]!==1000)$fatal(1,"tracking score");
 $display("PASS tracking 10 levels and bounds");
 run_game(5);
 for(n=0;n<20;n=n+1)begin
  wait(d.state==6);
  while(d.state==6)begin
   @(negedge clk);
   keys={d.error_px[0]<=8 && !d.used[0],2'b0,d.error_px[1]<=8 && !d.used[1]};
  end
  keys=0;
 end
 wait(d.state==11);repeat(125)@(negedge clk);
 if(d.score[0]!==3600 || d.score[1]!==3600 || d.peak[0]!==20 || d.stats[1]!==100)$fatal(1,"shooting score %d %d",d.score[0],d.score[1]);
 $display("PASS 20 targets per lane and combo cap");
 run_game(4);wait(d.state==6);@(negedge clk);press(9);repeat(600)@(negedge clk);press(8);
 if(d.score[0]!==0 || d.tries[0]!==1 || d.tries[1]!==0)$fatal(1,"miss or repeat");
 run_game(7);wait(d.state==7);@(negedge clk);press(1);
 if(d.faults[1]!==1 || d.score[0]!==1)$fatal(1,"false start");
 wait(d.state==9);@(negedge clk);press(9);
 if(d.verdict!==0)$fatal(1,"tie");
 for(n=0;n<3;n=n+1)begin
  wait(d.state==9);repeat(200)@(negedge clk);press(8);repeat(100)@(negedge clk);press(1);
 end
 wait(d.state==11);if(d.score[0]!==4 || d.level!==4)$fatal(1,"race");
 $display("PASS race: false start, tie replay, first to four");
 run_game(6);for(n=0;n<7;n=n+1)begin wait(d.state==9);repeat(245)@(negedge clk);press(8);end
 wait(d.state==11);repeat(120)@(negedge clk);
 if(d.score[0]!==7 || d.stats[0]!==244)$fatal(1,"solo average %d",d.stats[0]);
 $display("PASS solo race and average");$finish;
end
initial #9000000 $fatal(1,"timeout state=%d game=%d",d.state,d.game);
endmodule