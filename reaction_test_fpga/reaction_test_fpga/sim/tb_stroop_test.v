//=============================================================================
// Testbench: tb_stroop_test.v
//=============================================================================
`timescale 1ns/1ps
module tb_stroop_test;
    reg CLOCK_50, SW0, KEY0, KEY1, KEY2, KEY3;
    wire LEDR0, LEDR1, LEDG0, LEDR2;
    wire [6:0] HEX0,HEX1,HEX2,HEX3,HEX4,HEX5,HEX6,HEX7;

    stroop_top u_dut (.*);

    initial begin CLOCK_50=0; forever #10 CLOCK_50=~CLOCK_50; end

    task key_press; input reg k; begin k=0; #500_000; k=1; #500_000; end endtask

    initial begin
        SW0=1; KEY0=1; KEY1=1; KEY2=1; KEY3=1;
        #200_000; SW0=0; #100_000; // reset release

        $display("=== Stroop Test Simulation ===");
        #5_000_000;

        // Simulate 20 trials
        repeat(20) begin
            // Wait for stimulus (monitor LED change)
            @(posedge u_dut.u_ctrl.led_red or posedge u_dut.u_ctrl.led_blue or
              posedge u_dut.u_ctrl.led_green or posedge u_dut.u_ctrl.led_yellow);
            $display("Trial %0d: word=%0d ink=%0d congruent=%0d",
                u_dut.u_ctrl.trial_idx, u_dut.u_ctrl.word_color,
                u_dut.u_ctrl.ink_color, u_dut.u_ctrl.is_congruent);

            // React after random delay 200-600ms
            #(200_000_000 + {$random} % 400_000_000);

            // Press the key matching INK colour (correct answer)
            case(u_dut.u_ctrl.ink_color)
                2'd0: key_press(KEY0);
                2'd1: key_press(KEY1);
                2'd2: key_press(KEY2);
                2'd3: key_press(KEY3);
            endcase

            // Wait for result display
            #3_000_000_000;
        end

        // Check report
        #2_000_000_000;
        $display("=== Test Complete ===");
        $display("Correct count: %0d", u_dut.u_ctrl.cnt_correct);
        $display("Interference: %0d ms", u_dut.u_ctrl.interference);
        $finish;
    end
endmodule