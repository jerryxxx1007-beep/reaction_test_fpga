// Accelerate only the three millisecond enables and bypass mechanical debounce.
module rx_test;
reg clk=0,key=0,answer=0;
always #10 clk=~clk;
wire [17:0] leds;
wire [6:0] h0,h1,h2,h3,h4,h5,h6,h7;
wire [7:0] r,g,b;
wire vc,hs,vs,blank,sync,rs,rw,en,on,bl;
wire [3:0] data;
reaction_vga_top dut(clk,1'b1,1'b1,1'b1,leds,h0,h1,h2,h3,h4,h5,h6,h7,r,g,b,vc,hs,vs,blank,sync,rs,rw,en,on,bl,data);
wire [3:0] st=dut.test.ctrl_state;
integer i;
reg [1:0] subcycle=0;
always @(posedge clk) subcycle<=subcycle+1'b1;
wire measure_tick=subcycle==0;
task automatic arrive;
begin
 wait(st==1);
 repeat(14)@(negedge clk);
 if(dut.test.seg7_data[3:0]!==3)$fatal(1,"3");
 repeat(1000)@(negedge clk);
 if(dut.test.seg7_data[3:0]!==2)$fatal(1,"2");
 repeat(1000)@(negedge clk);
 if(dut.test.seg7_data[3:0]!==1)$fatal(1,"1");
 wait(st==2);
end endtask
task automatic trial_run(input integer delay_ms);
begin
 arrive();
 wait(dut.test.ready);
 if(leds[0]!==0)$fatal(1,"premature light");
 @(negedge clk);
 dut.scan.h_cnt=795;dut.scan.v_cnt=524;
 wait(leds[0]);if(dut.y!=524)$fatal(1,"not in blank");
 if(delay_ms<5000)begin
  wait(dut.test.u_reaction_timer.ms_counter==delay_ms);@(negedge clk);
  answer=1;@(negedge clk);answer=0;
 end
 wait(st==6);repeat(4)@(negedge clk);
 if(delay_ms<5000 && dut.test.current_rxn_ms!==delay_ms)$fatal(1,"reaction %d",dut.test.current_rxn_ms);
 if(delay_ms==5000 && !dut.test.rt_timed_out)$fatal(1,"expected timeout");
end endtask
initial begin
 force dut.test.u_reaction_ctrl.cd_tick=1;
 force dut.test.u_random_wait.ms_tick=1;
 force dut.test.u_reaction_timer.ms_tick=measure_tick;
 force dut.test.btn_start_press=key;
 force dut.test.btn_resp_press=answer;
 repeat(550)@(negedge clk);key=1;@(negedge clk);key=0;
 arrive();repeat(30)@(negedge clk);answer=1;@(negedge clk);answer=0;
 if(st!==10 || leds[0] || dut.test.trial_idx!=0)$fatal(1,"early retry");
 trial_run(305);trial_run(256);trial_run(5000);trial_run(420);trial_run(403);
 wait(st==9);repeat(10)@(negedge clk);
 if(dut.test.avg_rxn_ms!==346 || dut.test.panel.best!==16'h0256 ||
    dut.test.panel.valid!==5'b11011 || dut.test.panel.values[4]!==16'h0403)$fatal(1,"report");
 $display("PASS countdown, retry, alignment, timeout, fastest and average");
 key=1;@(negedge clk);key=0;
 for(i=0;i<5;i=i+1)trial_run(5000);
 wait(st==9);repeat(5)@(negedge clk);
 if(dut.test.panel.valid!==0 || dut.test.panel.completed!==31 || dut.test.avg_rxn_ms!==0)$fatal(1,"empty report");
 $display("PASS replay and all-timeout report");$finish;
end
initial #10000000 $fatal(1,"timeout %d",st);
endmodule
