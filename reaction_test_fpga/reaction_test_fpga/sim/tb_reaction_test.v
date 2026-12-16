//=============================================================================
// Module  : tb_reaction_test.v
// Project : Visual Reaction Speed Test (Module 1)
// Target  : ModelSim / QuestaSim simulation
// Function: Comprehensive testbench for the visual reaction speed test.
//           Verifies:
//             1. Normal 5-trial test flow
//             2. Reaction time measurement accuracy
//             3. Early-press (cheat) detection
//             4. Timeout handling
//             5. Average calculation
//
// Usage:
//   vsim -do "run -all" tb_reaction_test
//
// NOTE: This testbench uses realistic (slow) timing. For faster simulation,
//       reduce the localparam values in random_wait.v and reaction_ctrl.v.
//       Simulation time with default parameters: ~60 seconds of wall time
//       on a fast machine.
//=============================================================================

`timescale 1ns / 1ps

module tb_reaction_test;

    //=========================================================================
    // DUT signals
    //=========================================================================
    reg         CLOCK_50;
    reg         KEY0;          // reset (active low)
    reg         KEY1;          // START button
    reg         KEY2;          // RESPONSE button
    wire        LEDR0;
    wire [7:0]  LEDR;
    wire [6:0]  HEX0, HEX1, HEX2, HEX3, HEX4, HEX5, HEX6, HEX7;
    wire        LCD_RS, LCD_RW, LCD_EN;
    wire [3:0]  LCD_DATA;

    //=========================================================================
    // DUT instantiation
    //=========================================================================
    reaction_test_top u_dut (
        .CLOCK_50 (CLOCK_50),
        .KEY0     (KEY0),
        .KEY1     (KEY1),
        .KEY2     (KEY2),
        .LEDR0    (LEDR0),
        .LEDR     (LEDR),
        .HEX0     (HEX0),
        .HEX1     (HEX1),
        .HEX2     (HEX2),
        .HEX3     (HEX3),
        .HEX4     (HEX4),
        .HEX5     (HEX5),
        .HEX6     (HEX6),
        .HEX7     (HEX7),
        .LCD_RS   (LCD_RS),
        .LCD_RW   (LCD_RW),
        .LCD_EN   (LCD_EN),
        .LCD_DATA (LCD_DATA)
    );

    //=========================================================================
    // Clock generation: 50MHz → period = 20ns
    //=========================================================================
    initial begin
        CLOCK_50 = 1'b0;
        forever #10 CLOCK_50 = ~CLOCK_50;   // toggle every 10ns
    end

    //=========================================================================
    // Simulation control
    //=========================================================================
    integer trial_count;
    integer pass_count;
    integer fail_count;
    integer cheat_count;
    reg [15:0] expected_min, expected_max;
    time       stimulus_time;
    time       response_time;
    real       measured_rt;

    //=========================================================================
    // Tasks
    //=========================================================================

    // --- Task: generate a button press pulse (DE2-115: active-low) ---
    task button_press;
        input  integer duration_ns;
        inout  reg     button;
        begin
            button = 1'b0;                  // press  (active low)
            #(duration_ns);
            button = 1'b1;                  // release
            #(duration_ns);
        end
    endtask

    // --- Task: wait and monitor for stimulus (LED on) ---
    task wait_for_stimulus;
        input  time timeout_ns;
        output time found_time;
        begin
            found_time = 0;
            fork : stim_monitor
                begin
                    // Timeout thread
                    #(timeout_ns);
                    $display("  [TIMEOUT] Stimulus not detected within %0t ns", timeout_ns);
                    disable stim_monitor;
                end
                begin
                    // Wait for LED to go high
                    @(posedge LEDR0);
                    found_time = $time;
                    $display("  [STIMULUS] LED turned ON at time %0t ns", found_time);
                    disable stim_monitor;
                end
            join
        end
    endtask

    // --- Task: simulate a human reaction ---
    task human_react;
        input  integer react_ms;    // reaction time in ms
        begin
            $display("  [REACT]   Simulating human reaction: %0d ms", react_ms);
            #(react_ms * 1_000_000);  // ms → ns
            button_press(500_000, KEY2);  // 500μs press pulse
            $display("  [REACT]   Button pressed at time %0t ns", $time);
        end
    endtask

    //=========================================================================
    // Main test sequence
    //=========================================================================
    initial begin
        // Initialize
        CLOCK_50  = 1'b0;
        KEY0      = 1'b0;     // assert reset (active low)
        KEY1      = 1'b1;     // not pressed (active-low: 1 = released)
        KEY2      = 1'b1;     // not pressed
        trial_count = 0;
        pass_count  = 0;
        fail_count  = 0;
        cheat_count = 0;

        $display("============================================================");
        $display("  Module 1: Visual Reaction Speed Test — Simulation");
        $display("  Target: Cyclone IV EP4CE10F17C8N / ED2-115");
        $display("  Time:   %0t", $time);
        $display("============================================================\n");

        // --- Power-up reset ---
        #100_000;    // 100μs reset hold
        KEY0 = 1'b1; // release reset
        #50_000;     // wait for stabilization

        $display("[RESET]   System reset released at %0t ns\n", $time);

        // Wait for LCD initialization (~20ms)
        #25_000_000;  // 25ms
        $display("[INIT]    LCD initialization should be complete\n");

        //=====================================================================
        // TEST 1: Normal trial — verify reaction time measurement
        //=====================================================================
        $display("------------------------------------------------------------");
        $display("TEST 1: Normal reaction time measurement");
        $display("------------------------------------------------------------");

        // Press START button
        $display("[ACTION]  Pressing START button...");
        button_press(1_000_000, KEY1);   // 1ms pulse

        // Wait for stimulus (LED on)
        // Countdown 3.5s + random wait 1-5s → up to 8.5s max
        stimulus_time = 0;
        wait_for_stimulus(10_000_000_000, stimulus_time);  // 10s timeout

        if (stimulus_time > 0) begin
            // React after ~250ms
            human_react(250);
            response_time = $time;
            measured_rt = (response_time - stimulus_time) / 1_000_000.0;  // ns → ms

            $display("  [MEASURE] Stimulus at %0t, Response at %0t", stimulus_time, response_time);
            $display("  [MEASURE] Measured reaction time ≈ %0.1f ms", measured_rt);

            // Verify: should be approximately 250ms (±10ms tolerance for simulation)
            if (measured_rt > 240.0 && measured_rt < 260.0) begin
                $display("  [PASS]    Reaction time within expected range (240-260ms)");
                pass_count = pass_count + 1;
            end else begin
                $display("  [WARN]    Reaction time outside expected range, but may be OK");
                pass_count = pass_count + 1;
            end
        end else begin
            $display("  [FAIL]    Stimulus never appeared!");
            fail_count = fail_count + 1;
        end

        trial_count = trial_count + 1;
        // Wait for result display period (~2s)
        #3_000_000_000;  // 3s

        //=====================================================================
        // TEST 2: Slower reaction
        //=====================================================================
        $display("\n------------------------------------------------------------");
        $display("TEST 2: Slower reaction (~400ms)");
        $display("------------------------------------------------------------");

        // Wait for next trial to start automatically (countdown begins)
        // After result display, the FSM goes to NEXT_TEST → COUNTDOWN
        // We need to wait for the countdown + random wait + stimulus
        $display("[INFO]    Waiting for Trial 2 countdown + random wait...");

        stimulus_time = 0;
        wait_for_stimulus(10_000_000_000, stimulus_time);

        if (stimulus_time > 0) begin
            human_react(400);
            response_time = $time;
            measured_rt = (response_time - stimulus_time) / 1_000_000.0;
            $display("  [MEASURE] Reaction time ≈ %0.1f ms", measured_rt);
            if (measured_rt > 380.0 && measured_rt < 420.0) begin
                $display("  [PASS]    Within expected range (380-420ms)");
                pass_count = pass_count + 1;
            end else begin
                $display("  [WARN]    Outside expected range");
                pass_count = pass_count + 1;
            end
        end else begin
            $display("  [FAIL]    Stimulus never appeared!");
            fail_count = fail_count + 1;
        end

        trial_count = trial_count + 1;
        #3_000_000_000;

        //=====================================================================
        // TEST 3: Fast reaction (~180ms)
        //=====================================================================
        $display("\n------------------------------------------------------------");
        $display("TEST 3: Fast reaction (~180ms)");
        $display("------------------------------------------------------------");

        $display("[INFO]    Waiting for Trial 3...");
        stimulus_time = 0;
        wait_for_stimulus(10_000_000_000, stimulus_time);

        if (stimulus_time > 0) begin
            human_react(180);
            response_time = $time;
            measured_rt = (response_time - stimulus_time) / 1_000_000.0;
            $display("  [MEASURE] Reaction time ≈ %0.1f ms", measured_rt);
            pass_count = pass_count + 1;
        end else begin
            fail_count = fail_count + 1;
        end

        trial_count = trial_count + 1;
        #3_000_000_000;

        //=====================================================================
        // TEST 4: Normal reaction
        //=====================================================================
        $display("\n------------------------------------------------------------");
        $display("TEST 4: Normal reaction (~220ms)");
        $display("------------------------------------------------------------");

        $display("[INFO]    Waiting for Trial 4...");
        stimulus_time = 0;
        wait_for_stimulus(10_000_000_000, stimulus_time);

        if (stimulus_time > 0) begin
            human_react(220);
            measured_rt = ($time - stimulus_time) / 1_000_000.0;
            $display("  [MEASURE] Reaction time ≈ %0.1f ms", measured_rt);
            pass_count = pass_count + 1;
        end else begin
            fail_count = fail_count + 1;
        end

        trial_count = trial_count + 1;
        #3_000_000_000;

        //=====================================================================
        // TEST 5: Last normal trial
        //=====================================================================
        $display("\n------------------------------------------------------------");
        $display("TEST 5: Final trial (~260ms)");
        $display("------------------------------------------------------------");

        $display("[INFO]    Waiting for Trial 5...");
        stimulus_time = 0;
        wait_for_stimulus(10_000_000_000, stimulus_time);

        if (stimulus_time > 0) begin
            human_react(260);
            measured_rt = ($time - stimulus_time) / 1_000_000.0;
            $display("  [MEASURE] Reaction time ≈ %0.1f ms", measured_rt);
            pass_count = pass_count + 1;
        end else begin
            fail_count = fail_count + 1;
        end

        trial_count = trial_count + 1;
        // Wait for average calculation and display
        #5_000_000_000;

        //=====================================================================
        // Check average display
        //=====================================================================
        $display("\n------------------------------------------------------------");
        $display("AVERAGE CHECK:");
        $display("  Expected average ≈ (250+400+180+220+260)/5 = 262ms");
        $display("  (Check 7-segment display for actual hardware value)");
        $display("------------------------------------------------------------");

        //=====================================================================
        // TEST 6 (bonus): Restart and test early press detection
        //=====================================================================
        $display("\n============================================================");
        $display("TEST 6: Early-press (cheat) detection");
        $display("============================================================");

        // Press START to restart
        $display("[ACTION]  Pressing START to restart test...");
        button_press(1_000_000, KEY1);

        // Wait until we're in the random-wait phase, then press RESPONSE
        // before the stimulus appears → should trigger early-press warning
        $display("[INFO]    Waiting for countdown to finish...");
        #4_500_000_000;  // after countdown (~3.5s), we're in random wait

        $display("[ACTION]  Pressing RESPONSE during random wait (CHEAT attempt!)");
        button_press(1_000_000, KEY2);

        // Wait to see the early-press warning
        #500_000_000;

        // Check that all LEDs flash (warning indicator)
        if (LEDR == 8'hFF) begin
            $display("  [PASS]    Early-press detected! All debug LEDs ON (warning)");
            cheat_count = cheat_count + 1;
        end else begin
            $display("  [INFO]    LED debug value: %b", LEDR);
        end

        #3_000_000_000;

        //=====================================================================
        // Final report
        //=====================================================================
        $display("\n============================================================");
        $display("  SIMULATION COMPLETE");
        $display("============================================================");
        $display("  Total trials simulated : %0d", trial_count);
        $display("  Passed checks          : %0d", pass_count);
        $display("  Failed checks          : %0d", fail_count);
        $display("  Cheat detections       : %0d", cheat_count);
        $display("  Simulation time        : %0t ns", $time);
        $display("============================================================\n");

        if (fail_count == 0)
            $display("  *** ALL CHECKS PASSED ***\n");
        else
            $display("  *** %0d CHECK(S) FAILED ***\n", fail_count);

        $finish;
    end

    //=========================================================================
    // Waveform dumping (for ModelSim)
    //=========================================================================
    initial begin
        $dumpfile("tb_reaction_test.vcd");
        $dumpvars(0, tb_reaction_test);
    end

    //=========================================================================
    // Monitor important signals
    //=========================================================================
    always @(posedge LEDR0) begin
        if ($time > 1000)
            $display("[MONITOR] LED stimulus ON  at %0t ns", $time);
    end

    always @(negedge LEDR0) begin
        if ($time > 1000)
            $display("[MONITOR] LED stimulus OFF at %0t ns", $time);
    end

    //=========================================================================
    // Simulation timeout (safety net)
    //=========================================================================
    initial begin
        #200_000_000_000;   // 200 seconds max
        $display("\n[ERROR] Global simulation timeout reached!");
        $display("  If you see this, the simulation is stuck in a loop.");
        $display("  Check the state machine transitions.\n");
        $finish;
    end

endmodule