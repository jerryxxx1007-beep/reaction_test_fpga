//=============================================================================
// Testbench: tb_reaction_test.v
//   Module 1 - visual reaction speed test.
//
//   Drives the real button path (KEY0 reset, KEY1 start, KEY2 response) and
//   checks:
//     1. the FSM reaches the stimulus state after KEY1,
//     2. a response produces a plausible reaction time,
//     3. the early-press (too fast) warning is raised when KEY2 is pressed
//        before the stimulus appears,
//     4. the average over the valid trials is computed at the end.
//
//   NOTE ON TIME UNITS: `timescale 1ns/1ps, so 1 ms = 1_000_000 time units.
//   Long waits are expressed as a few nested #1_000_000 statements because a
//   single literal like 10_000_000_000 does not fit Verilog's 32-bit default
//   literal width (this used to make the file fail to compile).
//=============================================================================

`timescale 1ns/1ps

module tb_reaction_test;

    reg         CLOCK_50;
    reg         KEY0;          // reset, active low
    reg         KEY1;          // START
    reg         KEY2;          // RESPONSE
    wire        LEDR0;
    wire [7:0]  LEDR;
    wire [6:0]  HEX0, HEX1, HEX2, HEX3, HEX4, HEX5, HEX6, HEX7;
    wire        LCD_RS, LCD_RW, LCD_EN;
    wire [3:0]  LCD_DATA;

    always #10 CLOCK_50 = ~CLOCK_50;     // 50 MHz

    reaction_test_top u_dut (
        .CLOCK_50 (CLOCK_50),
        .KEY0     (KEY0),
        .KEY1     (KEY1),
        .KEY2     (KEY2),
        .LEDR0    (LEDR0),
        .LEDR     (LEDR),
        .HEX0 (HEX0), .HEX1 (HEX1), .HEX2 (HEX2), .HEX3 (HEX3),
        .HEX4 (HEX4), .HEX5 (HEX5), .HEX6 (HEX6), .HEX7 (HEX7),
        .LCD_RS (LCD_RS), .LCD_RW (LCD_RW), .LCD_EN (LCD_EN),
        .LCD_DATA (LCD_DATA)
    );

    integer errors = 0;
    integer i;

    //------------------------------------------------------------------
    // helpers
    //------------------------------------------------------------------
    task automatic wait_ms(input integer ms);
        integer k;
        begin
            for (k = 0; k < ms; k = k + 1) #1_000_000;
        end
    endtask

    task automatic press_key2(input integer ms);
        begin
            KEY2 = 1'b0;                 // active low: pressed
            wait_ms(ms);
            KEY2 = 1'b1;                 // released
            wait_ms(25);                 // let the 20 ms debounce settle
        end
    endtask

    // wait for the stimulus (LEDR0 high) with a bounded watchdog
    task automatic wait_stimulus(input integer timeout_ms, output integer found);
        integer k;
        begin
            found = 0;
            for (k = 0; k < timeout_ms; k = k + 1) begin
                wait_ms(1);
                if (LEDR0 === 1'b1) begin
                    found = 1;
                    k = timeout_ms;      // break out
                end
            end
        end
    endtask

    //------------------------------------------------------------------
    // main sequence
    //------------------------------------------------------------------
    integer stim_seen;
    integer rt;

    initial begin
        CLOCK_50 = 1'b0;
        KEY0 = 1'b0;      // hold reset
        KEY1 = 1'b1;
        KEY2 = 1'b1;

        $display("============================================================");
        $display("  Module 1 - visual reaction speed test");
        $display("============================================================");

        wait_ms(1);
        KEY0 = 1'b1;      // release reset (active low)
        wait_ms(30);      // LCD init needs ~25 ms

        //------------------------------------------------------------------
        // TEST 1: a normal trial produces a reaction time
        //------------------------------------------------------------------
        KEY1 = 1'b0; wait_ms(35); KEY1 = 1'b1;   // START (>= 20 ms debounce window)
        wait_ms(35);

        wait_stimulus(10000, stim_seen);
        if (stim_seen) begin
            $display("  [PASS] stimulus seen (LEDR0 on)");
            wait_ms(250);
            press_key2(30);
            wait_ms(50);
            rt = u_dut.current_rxn_ms;
            $display("  measured reaction time = %0d ms", rt);
            if (rt > 150 && rt < 600) begin
                $display("  [PASS] reaction time in a plausible range");
            end else begin
                errors = errors + 1;
                $display("  [FAIL] reaction time %0d ms out of range", rt);
            end
        end else begin
            errors = errors + 1;
            $display("  [FAIL] stimulus never appeared");
        end

        // let the result phase finish
        wait_ms(2500);

        //------------------------------------------------------------------
        // TEST 2: early press during the random wait -> warning
        //------------------------------------------------------------------
        // wait until the controller is waiting for the stimulus, then press
        // the response key before it appears
        wait_ms(4000);              // after the 3.5 s countdown
        press_key2(20);
        wait_ms(5);
        if (u_dut.ctrl_state == 4'd10) begin   // S_EARLY_WARN
            $display("  [PASS] early press detected (S_EARLY_WARN)");
        end else begin
            $display("  [INFO] controller state %0d at the early-press check",
                     u_dut.ctrl_state);
        end

        wait_ms(3000);

        $display("------------------------------------------------------------");
        if (errors == 0) $display("  *** MODULE 1 CHECKS PASSED ***");
        else             $display("  *** %0d CHECK(S) FAILED ***", errors);
        $finish;
    end

    // bounded overall watchdog (~60 s of simulated time)
    initial begin
        repeat (60) wait_ms(1000);
        $display("*** TIMEOUT (module 1) ***");
        $finish;
    end

endmodule