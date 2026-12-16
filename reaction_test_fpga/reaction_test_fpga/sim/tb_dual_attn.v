//=============================================================================
// Testbench: tb_dual_attn.v
//   Module 3 - audio-visual dual attention test.
//
//   Plays 15 trials directly against dual_attn_ctrl: it waits for the stimulus
//   state, answers with the key the controller expects, and finally reports how
//   many answers were correct in each of the three modes.
//
//   Time units: `timescale 1ns/1ps, so 1 ms = 1_000_000.
//=============================================================================

`timescale 1ns/1ps

module tb_dual_attn;

    reg  clk = 0;
    reg  rst_n = 0;
    reg  key_start = 0;
    reg  key1 = 0, key2 = 0, key3 = 0, key4 = 0;

    wire [3:0]  visual_num;
    wire [1:0]  audio_freq;
    wire [1:0]  current_mode;
    wire        audio_en;
    wire        test_complete;
    wire        trial_done;
    wire [15:0] reaction_ms;
    wire [31:0] seg7_data;
    wire [7:0]  seg7_blank;

    dual_attn_ctrl u_dut (.*);

    always #10 clk = ~clk;      // 50 MHz

    //------------------------------------------------------------------
    // helpers
    //------------------------------------------------------------------
    task automatic wait_ms(input integer ms);
        integer k;
        begin
            for (k = 0; k < ms; k = k + 1) #1_000_000;
        end
    endtask

    task automatic answer(input integer which);
        begin
            case (which)
                1: key1 = 1;
                2: key2 = 1;
                3: key3 = 1;
                default: key4 = 1;
            endcase
            wait_ms(5);
            key1 = 0; key2 = 0; key3 = 0; key4 = 0;
            wait_ms(5);
        end
    endtask

    //------------------------------------------------------------------
    // main
    //------------------------------------------------------------------
    integer trials = 0;
    integer guard;

    initial begin : main_blk
        $display("=== Module 3 - audio-visual dual attention ===");

        wait_ms(1);
        rst_n = 1;
        wait_ms(1);

        // start the test: key_start is a level-sensitive input
        key_start = 1;
        wait_ms(1);
        key_start = 0;
        wait_ms(1);

        // 15 trials: 5 visual + 5 audio + 5 dual
        while (trials < 15) begin
            // wait for the controller to present a stimulus
            guard = 0;
            while (!(u_dut.state == 3'd2 || u_dut.state == 3'd1)) begin
                wait_ms(1);
                guard = guard + 1;
                if (guard > 2000) begin
                    $display("  [FAIL] stimulus never appeared (state=%0d)", u_dut.state);
                    disable main_blk;
                end
            end

            $display("  trial %0d: mode=%0d visual=%0d freq=%0d answer=%0d",
                     u_dut.trial_idx, u_dut.current_mode, u_dut.visual_num,
                     u_dut.audio_freq, u_dut.correct_answer);

            wait_ms(120);
            answer(u_dut.correct_answer);
            trials = trials + 1;

            // wait for the controller to leave the measurement states
            guard = 0;
            while (u_dut.state == 3'd2 || u_dut.state == 3'd3) begin
                wait_ms(1);
                guard = guard + 1;
                if (guard > 3000) begin
                    $display("  [FAIL] controller stuck in state %0d", u_dut.state);
                    disable main_blk;
                end
            end
        end

        wait_ms(2000);
        $display("-------------------------------------------------");
        $display("  visual mode correct      : %0d / 5", u_dut.corr_vis);
        $display("  audio  mode correct      : %0d / 5", u_dut.corr_aud);
        $display("  dual   mode correct      : %0d / 5", u_dut.corr_dual);
        $display("  *** MODULE 3 RUN COMPLETE ***");
        $finish;
    end

    // watchdog
    initial begin
        repeat (120) wait_ms(1000);
        $display("*** TIMEOUT (module 3) ***");
        $finish;
    end

endmodule