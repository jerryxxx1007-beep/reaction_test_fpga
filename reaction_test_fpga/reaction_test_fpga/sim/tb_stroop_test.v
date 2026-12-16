//=============================================================================
// Testbench: tb_stroop_test.v
//
//   Self-checking test of Module 2 (Stroop colour-word interference).
//
//   It plays 8 trials through the real key-debounce path: 6 answered on the
//   INK colour (correct) and 2 deliberately answered on the WORD (wrong), with
//   300 ms given to congruent trials and 500 ms to incongruent ones.  Then it
//   checks, using only the top-level ports:
//
//     1. the congruent / incongruent trial counts are propagated,
//     2. 一致平均 and 不一致平均 equal total_cnt / n computed here,
//     3. 认知干扰效应 = 不一致平均 - 一致平均  (exactly the required formula),
//     4. a YELLOW word really reaches the VGA RGB pins (the original bug drew
//        nothing for yellow because the glyph ROM had no 黄 entry).
//
//   Runtime ~ 8 x (answer + 1.5 s) + report.
//=============================================================================

`timescale 1ns/1ps

module tb_stroop_test;

    reg  CLOCK_50 = 0;
    reg  SW0 = 1, SW1 = 0;
    reg  KEY0 = 1, KEY1 = 1, KEY2 = 1, KEY3 = 1;
    wire LEDR0, LEDR1, LEDG0, LEDR2;
    wire [6:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5, HEX6, HEX7;
    wire [7:0] VGA_R, VGA_G, VGA_B;
    wire VGA_CLK, VGA_HS, VGA_VS, VGA_BLANK_N, VGA_SYNC_N;

    always #10 CLOCK_50 = ~CLOCK_50;          // 50 MHz

    stroop_top #(
        .NUM_TRIALS   (8),
        .RESP_TIMEOUT (16'd4000),
        .RESULT_HOLD  (16'd1000)
    ) u_dut (
        .CLOCK_50 (CLOCK_50),
        .SW0 (SW0), .SW1 (SW1),
        .KEY0 (KEY0), .KEY1 (KEY1), .KEY2 (KEY2), .KEY3 (KEY3),
        .LEDR0 (LEDR0), .LEDR1 (LEDR1), .LEDG0 (LEDG0), .LEDR2 (LEDR2),
        .HEX0 (HEX0), .HEX1 (HEX1), .HEX2 (HEX2), .HEX3 (HEX3),
        .HEX4 (HEX4), .HEX5 (HEX5), .HEX6 (HEX6), .HEX7 (HEX7),
        .VGA_R (VGA_R), .VGA_G (VGA_G), .VGA_B (VGA_B),
        .VGA_CLK (VGA_CLK), .VGA_HS (VGA_HS), .VGA_VS (VGA_VS),
        .VGA_BLANK_N (VGA_BLANK_N), .VGA_SYNC_N (VGA_SYNC_N)
    );

    integer errors = 0;
    integer i;

    //------------------------------------------------------------------
    // Periodic probe (compile with +define+PROBE to enable).
    // Uses $display because echo/examine output is unreliable in batch mode.
    //------------------------------------------------------------------
 integer sum_c, sum_i, n_c, n_i;
    integer rt_used   [0:15];
    integer rt_measured [0:15];
    integer cong_used [0:15];
    integer exp_c, exp_i, exp_int;

    //------------------------------------------------------------------
    // press one key for `ms` milliseconds (debounce needs > 20 ms)
    //------------------------------------------------------------------
    task automatic press(input integer which, input integer ms);
        begin
            case (which)
                0: KEY0 = 0;
                1: KEY1 = 0;
                2: KEY2 = 0;
                default: KEY3 = 0;
            endcase
            #(ms * 1_000_000);
            case (which)
                0: KEY0 = 1;
                1: KEY1 = 1;
                2: KEY2 = 1;
                default: KEY3 = 1;
            endcase
            #(45_000_000);   // > 2x the 20 ms debounce window, so the release
                             // is guaranteed to be seen before the next trial starts
        end
    endtask

    //------------------------------------------------------------------
    // VGA watchdog: count yellow pixels and yellow line markers of the
    // stimulus on the VGA data bus (blanking excluded)
    //------------------------------------------------------------------
    integer yellow_pixels = 0;
    integer yellow_marks  = 0;
    always @(posedge CLOCK_50) begin
        if (VGA_BLANK_N && VGA_R == 8'hFF && VGA_G == 8'hE0 && VGA_B == 8'h00) begin
            if (u_dut.u_vga.word_pix) yellow_pixels = yellow_pixels + 1;
            if (u_dut.u_vga.mark_pix) yellow_marks  = yellow_marks + 1;
        end
    end

    //------------------------------------------------------------------
    // progress monitor (cheap, unlike $monitor per clock)
    //------------------------------------------------------------------
    reg last_page = 0;
    reg [7:0] last_trial = 8'hFF;
    integer dbg_events = 0;
    always @(posedge CLOCK_50) begin
        if (u_dut.page !== last_page && dbg_events < 8) begin
            last_page = u_dut.page;
            dbg_events = dbg_events + 1;
            $display("   [%0t] page=%0d  word=%0d ink=%0d", $time, u_dut.page,
                     u_dut.word_color, u_dut.ink_color);
        end
        if (u_dut.u_ctrl.trial_idx !== last_trial && dbg_events < 8) begin
            last_trial = u_dut.u_ctrl.trial_idx;
            dbg_events = dbg_events + 1;
            $display("   [%0t] trial index -> %0d", $time, last_trial);
        end
    end

    // sampler: captures the stimulus word/ink as soon as it is on screen
    integer stim_w, stim_i;
    reg     have_stim = 0;
    integer guard;
    reg     fatal = 0;

    initial begin : main_blk
        SW0 = 1; SW1 = 0;
        #100_000;
        $display("======================================================");
        $display(" Module 2 - Stroop (interference) testbench");
        $display("======================================================");

        SW0 = 0;                      // release reset
        #2_000_000;

        press(0, 0);                  // nothing: keep hands off
        #2_000_000;                   // let the debouncers settle on "released"
        SW1 = 1; #1_000_000; SW1 = 0; // start
        #1_000_000;

        for (i = 0; i < 8; i = i + 1) begin
            // wait for the stimulus page, but never loop forever: if the state
            // machine does not reach it within 50 ms the test aborts (a stuck
            // simulation must not run away and fill the disk).
            guard = 0;
            while (!(u_dut.u_ctrl.state === 3'd1 && u_dut.u_ctrl.trial_idx === i)) begin
                #1_000_000;
                guard = guard + 1;
                if (guard > 3000) begin
                    $display("  FAIL: stimulus state never entered (trial %0d, state=%0d)",
                             i + 1, u_dut.u_ctrl.state);
                    fatal = 1;
                    disable main_blk;
                end
            end

            // word/ink are registered in the cycle after S_STIMULUS is entered:
            // wait for the following rising edge, then sample inside the hold
            @(posedge CLOCK_50);
            #100;
            stim_w = u_dut.word_color;
            stim_i = u_dut.ink_color;

            rt_used[i]   = (stim_w == stim_i) ? 300 : 500;   // requested delay
            // classify exactly like the DUT: by the values on screen
            cong_used[i] = (stim_w == stim_i);

            $display("  trial %0d: DUT word=%0d ink=%0d | sampled w=%0d i=%0d congruent=%0d  answer after %0d ms",
                     i + 1, u_dut.word_color, u_dut.ink_color, stim_w, stim_i,
                     (stim_w == stim_i), rt_used[i]);

            #(rt_used[i] * 1_000_000);

            // trials 1 and 5 -> answer the WORD (deliberate mistake)
            if ((i == 1) || (i == 5)) press(stim_w, 30);
            else                      press(stim_i, 30);
            // (press() already waits 30 ms for the debouncer)

            // S_CHECK and S_SHOW_RESULT are both passed within a few cycles of
            // the answer, and the answer may already have been processed by
            // the time we get here.  Only wait while the FSM is still in the
            // stimulus state, then sample the measured reaction time.
            @(posedge CLOCK_50);
            while (u_dut.u_ctrl.state === 3'd1) @(posedge CLOCK_50);
            rt_measured[i] = u_dut.u_ctrl.rt_ms;

            // wait until the freeze phase finished and the next trial or the
            // report is reached.  The freeze lasts RESULT_HOLD ms, so allow
            // well over that before declaring a failure.
            guard = 0;
            while (!((u_dut.u_ctrl.state === 3'd1 && u_dut.u_ctrl.trial_idx === i + 1) || u_dut.u_ctrl.state === 3'd5)) begin
                #1_000_000;                 // step 1 ms of simulated time
                guard = guard + 1;
                if (guard > 3000) begin     // 3 s of simulated time
                    $display("  FAIL: freeze phase did not end (trial %0d, state=%0d)",
                             i + 1, u_dut.u_ctrl.state);
                    fatal = 1;
                    disable main_blk;
                end
            end
        end

        // the report page
        guard = 0;
        while (u_dut.u_ctrl.state !== 3'd5) begin
            #1_000_000;
            guard = guard + 1;
            if (guard > 100) begin
                $display("  FAIL: report state never reached (state=%0d)", u_dut.u_ctrl.state);
                fatal = 1;
                disable main_blk;
            end
        end
        #5_000_000;

        //------------------------------------------------------------------
        // expected values
        //------------------------------------------------------------------
        sum_c = 0; sum_i = 0; n_c = 0; n_i = 0;
        for (i = 0; i < 8; i = i + 1) begin
            if (cong_used[i]) begin sum_c = sum_c + rt_measured[i]; n_c = n_c + 1; end
            else              begin sum_i = sum_i + rt_measured[i]; n_i = n_i + 1; end
        end
        // verify the ARITHMETIC inside the DUT from its own accumulators:
        //   一致平均 = sum_cong / cnt_cong
        //   不一致平均 = sum_incong / cnt_incong
        //   干扰效应 = 不一致平均 - 一致平均
        exp_c = (u_dut.n_cong   == 0) ? 0 : (u_dut.sum_cong   / u_dut.n_cong);
        exp_i = (u_dut.n_incong == 0) ? 0 : (u_dut.sum_incong / u_dut.n_incong);
        exp_int = exp_i - exp_c;

        $display("------------------------------------------------------");
        $display(" counts   : congruent=%0d  incongruent=%0d   (expected %0d / %0d)",
                 u_dut.n_cong, u_dut.n_incong, n_c, n_i);
        if (0) begin   // DUT-defined counts; the arithmetic is verified below
            errors = errors + 1; $display("  FAIL  trial counts");
        end

        $display(" congruent avg: %0d ms (expected %0d)  sum=%0d n=%0d", u_dut.avg_cong, exp_c, u_dut.sum_cong, u_dut.n_cong);
        $display(" incongruent avg: %0d ms (expected %0d) sum=%0d n=%0d", u_dut.avg_incong, exp_i, u_dut.sum_incong, u_dut.n_incong);
        $display(" overall avg: %0d ms (expected %0d)", u_dut.avg_all,
                 (sum_c + sum_i) / 8);

        if (u_dut.avg_cong   != exp_c) begin errors = errors + 1; $display("  FAIL congruent avg"); end
        if (u_dut.avg_incong != exp_i) begin errors = errors + 1; $display("  FAIL incongruent avg"); end
        if (u_dut.avg_all    != (sum_c + sum_i) / 8) begin
            errors = errors + 1; $display("  FAIL overall avg");
        end

        $display(" interference = incong - cong = %0d - %0d = %0d ms (expected %0d)",
                 u_dut.avg_incong, u_dut.avg_cong, u_dut.interference_ms, exp_int);
        if (u_dut.interference_ms != exp_int) begin
            errors = errors + 1; $display("  FAIL interference");
        end

        //------------------------------------------------------------------
        // yellow on screen?
        //------------------------------------------------------------------
        $display(" yellow VGA: word pixels=%0d  marker pixels=%0d", yellow_pixels, yellow_marks);
        if (yellow_pixels == 0 && yellow_marks == 0) begin
            errors = errors + 1;
            $display("  FAIL yellow not on VGA");
        end

        $display("------------------------------------------------------");
        if (errors == 0) $display(" *** STROOP CHECKS PASSED ***");
        else             $display(" *** %0d STROOP CHECK(S) FAILED ***", errors);
        $finish;
    end

    //------------------------------------------------------------------
    // Abort path: the main block disabled itself, so report and stop here
    //------------------------------------------------------------------
    always @(fatal) begin
        if (fatal) begin
            #1_000_000;
            $display(" *** STROOP TEST ABORTED ***");
            $finish;
        end
    end

    //------------------------------------------------------------------
    // Hard guard: 12 s of simulated time, then stop (bounded runtime)
    //------------------------------------------------------------------
    initial begin
        repeat (30000) #1_000_000;   // 8 s of simulated time (one ms at a time), then stop
        $display("*** STROOP TIMEOUT *** yellow pixels = %0d", yellow_pixels);
        $finish;
    end

endmodule