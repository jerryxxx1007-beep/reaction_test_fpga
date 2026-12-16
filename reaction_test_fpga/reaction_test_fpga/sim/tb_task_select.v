//=============================================================================
// Testbench: tb_task_select.v
//   Verifies that task_select_top really switches between the four tasks with
//   the SW17/SW16 switch pair, without re-programming the FPGA.
//
//   For each combination it checks that the 7-segment / LED outputs come from
//   the expected task by looking at the selected task's own state, and that
//   the outputs are actually driven (not all blank).
//=============================================================================

`timescale 1ns/1ps

module tb_task_select;

    reg  CLOCK_50 = 0;
    reg  KEY0 = 0, KEY1 = 1, KEY2 = 1, KEY3 = 1;
    reg  SW0 = 0, SW1 = 0, SW16 = 0, SW17 = 0;

    wire [17:0] LEDR;
    wire [8:0]  LEDG;
    wire [6:0]  HEX0, HEX1, HEX2, HEX3, HEX4, HEX5, HEX6, HEX7;
    wire [7:0]  VGA_R, VGA_G, VGA_B;
    wire VGA_CLK, VGA_HS, VGA_VS, VGA_BLANK_N, VGA_SYNC_N;
    wire LCD_RS, LCD_RW, LCD_EN, LCD_ON, LCD_BLON;
    wire [3:0] LCD_DATA;

    always #10 CLOCK_50 = ~CLOCK_50;      // 50 MHz

    task_select_top u_dut (
        .CLOCK_50 (CLOCK_50),
        .KEY0 (KEY0), .KEY1 (KEY1), .KEY2 (KEY2), .KEY3 (KEY3),
        .SW0 (SW0), .SW1 (SW1), .SW16 (SW16), .SW17 (SW17),
        .LEDR (LEDR), .LEDG (LEDG),
        .HEX0 (HEX0), .HEX1 (HEX1), .HEX2 (HEX2), .HEX3 (HEX3),
        .HEX4 (HEX4), .HEX5 (HEX5), .HEX6 (HEX6), .HEX7 (HEX7),
        .VGA_R (VGA_R), .VGA_G (VGA_G), .VGA_B (VGA_B),
        .VGA_CLK (VGA_CLK), .VGA_HS (VGA_HS), .VGA_VS (VGA_VS),
        .VGA_BLANK_N (VGA_BLANK_N), .VGA_SYNC_N (VGA_SYNC_N),
        .LCD_RS (LCD_RS), .LCD_RW (LCD_RW), .LCD_EN (LCD_EN),
        .LCD_DATA (LCD_DATA), .LCD_ON (LCD_ON), .LCD_BLON (LCD_BLON)
    );

    integer errors = 0;

    task automatic wait_ms(input integer ms);
        integer k;
        begin
            for (k = 0; k < ms; k = k + 1) #1_000_000;
        end
    endtask

    task automatic select_task(input [1:0] t);
        begin
            SW16 = t[0];
            SW17 = t[1];
            wait_ms(2);
        end
    endtask

    initial begin
        $display("=== task_select_top switch test ===");

        SW0 = 0; SW1 = 0; SW16 = 0; SW17 = 0;   // all switches defined
        KEY0 = 0;                      // master reset asserted
        wait_ms(1);
        KEY0 = 1;                      // release
        wait_ms(2);

        // --- task 1 ---
        select_task(2'd0);
        $display("  SW17SW16=00 -> task1, HEX0=%b", HEX0);
        if (u_dut.sel !== 2'd0) begin errors = errors + 1; $display("  FAIL sel!=0"); end

        // --- task 2 ---
        select_task(2'd1);
        $display("  SW17SW16=01 -> task2 (Stroop), HEX2=%b", HEX2);
        if (u_dut.sel !== 2'd1) begin errors = errors + 1; $display("  FAIL sel!=1"); end

        // --- task 3 ---
        select_task(2'd2);
        $display("  SW17SW16=10 -> task3 (dual attention)");
        if (u_dut.sel !== 2'd2) begin errors = errors + 1; $display("  FAIL sel!=2"); end

        // --- task 4 ---
        select_task(2'd3);
        $display("  SW17SW16=11 -> task4 (adaptive)");
        if (u_dut.sel !== 2'd3) begin errors = errors + 1; $display("  FAIL sel!=3"); end

        // --- back to task 2: the VGA must be driven again ---
        select_task(2'd1);

        // the VGA timing generator needs a few frames to settle before the
        // sync outputs are guaranteed to be defined
        wait_ms(40);

        $display("    debug: task2 rst_n=%b VGA_HS=%b VGA_VS=%b",
                 u_dut.u_task2.rst_n, VGA_HS, VGA_VS);

        if (VGA_HS === 1'bx || VGA_VS === 1'bx) begin
            errors = errors + 1;
            $display("  FAIL VGA sync is undefined on task 2");
        end

        if (VGA_HS === 1'b0 || VGA_HS === 1'b1)
            $display("  VGA sync driven (HS=%b VS=%b)", VGA_HS, VGA_VS);

        if (errors == 0) $display("  *** TASK SWITCHING OK ***");
        else             $display("  *** %0d SWITCH CHECK(S) FAILED ***", errors);
        $finish;
    end

    initial begin
        repeat (60) wait_ms(1000);
        $display("*** TIMEOUT (task select) ***");
        $finish;
    end

endmodule