//=============================================================================
// Testbench: tb_adaptive.v  ??Module 4 adaptive difficulty
//=============================================================================
`timescale 1ns/1ps
module tb_adaptive;
    reg clk, rst_n, trial_valid, trial_correct;
    reg [15:0] trial_rt;
    wire [2:0] diff_level;
    wire [15:0] stimulus_window;
    wire [7:0] recent_accuracy;
    wire [3:0]  interference_pct;
    wire        reduce_stimulus;
    wire [15:0] avg_rt_recent;

    adaptive_ctrl u_dut (.*);

    initial begin clk=0; forever #10 clk=~clk; end

    initial begin
        rst_n=0; trial_valid=0; trial_correct=0; trial_rt=0;
        #200_000; rst_n=1; #100_000;

        $display("=== Adaptive Difficulty Test ===");

        // Simulate 30 trials: start poor, improve
        // Trials 1-10: 50% accuracy, slow RT
        repeat(10) begin
            @(posedge clk);
            trial_valid   <= 1; trial_correct <= ($random % 2);
            trial_rt      <= 400 + {$random} % 200;
            @(posedge clk); trial_valid <= 0;
            #2_000;
            $display("Trial: correct=%0d RT=%0d ??diff=%0d acc=%0d%%",
                trial_correct, trial_rt, diff_level, recent_accuracy);
        end

        // Trials 11-20: 85% accuracy, moderate RT
        repeat(10) begin
            @(posedge clk);
            trial_valid   <= 1; trial_correct <= ({$random} % 100 < 85);
            trial_rt      <= 250 + {$random} % 150;
            @(posedge clk); trial_valid <= 0;
            #2_000;
            $display("Trial: correct=%0d RT=%0d ??diff=%0d acc=%0d%%",
                trial_correct, trial_rt, diff_level, recent_accuracy);
        end

        // Trials 21-30: 98% accuracy, fast RT
        repeat(10) begin
            @(posedge clk);
            trial_valid   <= 1; trial_correct <= ({$random} % 100 < 98);
            trial_rt      <= 150 + {$random} % 100;
            @(posedge clk); trial_valid <= 0;
            #2_000;
            $display("Trial: correct=%0d RT=%0d ??diff=%0d acc=%0d%%",
                trial_correct, trial_rt, diff_level, recent_accuracy);
        end

        #100_000;
        $display("=== Final level: %0d ===", diff_level);
        $finish;
    end
endmodule