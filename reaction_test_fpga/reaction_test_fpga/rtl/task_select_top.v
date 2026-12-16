//=============================================================================
// Module  : task_select_top.v
// Project : run-time task selection for the DE2-115 suite
// Target  : Terasic DE2-115 (Cyclone IV E EP4CE115F29C7), 50 MHz
//
// ONE bitstream, FOUR tasks.  Instead of rebuilding and re-programming the
// board for every task, all four designs are instantiated and the switch
//
//     SW17 SW16      ->  task
//        0    0          task 1  visual reaction time
//        1    0          task 2  Stroop colour-word interference
//        0    1          task 3  audio-visual dual attention
//        1    1          task 4  adaptive difficulty
//
// selects which one drives the LEDs, 7-segment displays and VGA DAC.  The
// selection may be changed at any time; the newly selected task starts from
// its reset state (each task keeps its own reset input).
//
// RESET
//   KEY0 is a MASTER reset for all four tasks (active low on the board).
//   KEY1 / SW0 / SW1 act inside the selected task exactly as described in the
//   per-task documentation; see README.md.
//
// The only board resource that cannot be multiplexed is the LCD: it is driven
// by task 1 only (the other tasks use the 7-segment displays and VGA).
//=============================================================================

module task_select_top (
    input  wire        CLOCK_50,
    input  wire        KEY0,          // master reset, active low
    input  wire        KEY1,          // task-specific
    input  wire        KEY2,          // task-specific
    input  wire        KEY3,          // task-specific
    input  wire        SW0,           // task-specific (task 2/3/4)
    input  wire        SW1,           // task-specific (task 2/3/4)
    input  wire        SW16,          // task select bit 0
    input  wire        SW17,          // task select bit 1
    // ---- LEDs ----
    output wire [17:0] LEDR,
    output wire [8:0]  LEDG,
    // ---- 7-segment ----
    output wire [6:0]  HEX0, HEX1, HEX2, HEX3, HEX4, HEX5, HEX6, HEX7,
    // ---- VGA (ADV7123) ----
    output wire [7:0]  VGA_R, VGA_G, VGA_B,
    output wire        VGA_CLK, VGA_HS, VGA_VS, VGA_BLANK_N, VGA_SYNC_N,
    // ---- LCD (task 1 only) ----
    output wire        LCD_RS, LCD_RW, LCD_EN,
    output wire [3:0]  LCD_DATA,
    output wire        LCD_ON, LCD_BLON
);

    //=====================================================================
    // Task selection
    //   The switch position directly selects the active task, so the user can
    //   change task at any moment without a reset.  Each task keeps its own
    //   state; switch back and it continues where it stopped (press the task's
    //   own reset, SW0, to restart it).
    //=====================================================================
    wire [1:0] sel = {SW17, SW16};

    //---------------------------------------------------------------------
    // Power-on reset pulse for task 2
    //   The VGA / Stroop logic is reset by SW0 (active high).  At power-up SW0
    //   may never have been "1", so the synchroniser-free FFs would stay at
    //   x.  A 1 ms reset pulse at start-up guarantees a defined first frame,
    //   after which SW0 behaves exactly as documented.
    //---------------------------------------------------------------------
    reg [15:0] por_cnt   = 16'd0;
    reg        por_done  = 1'b0;
    always @(posedge CLOCK_50) begin
        if (!por_done) begin
            if (por_cnt == 16'd49_999) begin
                por_cnt  <= 16'd0;
                por_done <= 1'b1;
            end else begin
                por_cnt <= por_cnt + 16'd1;
            end
        end
    end
    wire rst2 = SW0 | ~por_done;      // active-high reset for stroop_top

    //=====================================================================
    // TASK 1 - visual reaction time
    //=====================================================================
    wire        t1_LEDR0;
    wire [7:0]  t1_LEDR;
    wire [6:0]  t1_HEX0, t1_HEX1, t1_HEX2, t1_HEX3;
    wire [6:0]  t1_HEX4, t1_HEX5, t1_HEX6, t1_HEX7;

    reaction_test_top u_task1 (
        .CLOCK_50 (CLOCK_50),
        .KEY0     (KEY0),
        .KEY1     (KEY1),
        .KEY2     (KEY2),
        .LEDR0    (t1_LEDR0),
        .LEDR     (t1_LEDR),
        .HEX0 (t1_HEX0), .HEX1 (t1_HEX1), .HEX2 (t1_HEX2), .HEX3 (t1_HEX3),
        .HEX4 (t1_HEX4), .HEX5 (t1_HEX5), .HEX6 (t1_HEX6), .HEX7 (t1_HEX7),
        .LCD_RS (LCD_RS), .LCD_RW (LCD_RW), .LCD_EN (LCD_EN),
        .LCD_DATA (LCD_DATA), .LCD_ON (LCD_ON), .LCD_BLON (LCD_BLON)
    );

    //=====================================================================
    // TASK 2 - Stroop colour-word interference
    //=====================================================================
    wire        t2_LEDR0, t2_LEDR1, t2_LEDG0, t2_LEDR2;
    wire [6:0]  t2_HEX0, t2_HEX1, t2_HEX2, t2_HEX3;
    wire [6:0]  t2_HEX4, t2_HEX5, t2_HEX6, t2_HEX7;
    wire [7:0]  t2_VGA_R, t2_VGA_G, t2_VGA_B;
    wire        t2_VGA_CLK, t2_VGA_HS, t2_VGA_VS, t2_VGA_BLANK_N, t2_VGA_SYNC_N;

    stroop_top u_task2 (
        .CLOCK_50 (CLOCK_50),
        .SW0 (rst2), .SW1 (SW1),
        .KEY0 (KEY0), .KEY1 (KEY1), .KEY2 (KEY2), .KEY3 (KEY3),
        .LEDR0 (t2_LEDR0), .LEDR1 (t2_LEDR1), .LEDG0 (t2_LEDG0), .LEDR2 (t2_LEDR2),
        .HEX0 (t2_HEX0), .HEX1 (t2_HEX1), .HEX2 (t2_HEX2), .HEX3 (t2_HEX3),
        .HEX4 (t2_HEX4), .HEX5 (t2_HEX5), .HEX6 (t2_HEX6), .HEX7 (t2_HEX7),
        .VGA_R (t2_VGA_R), .VGA_G (t2_VGA_G), .VGA_B (t2_VGA_B),
        .VGA_CLK (t2_VGA_CLK), .VGA_HS (t2_VGA_HS), .VGA_VS (t2_VGA_VS),
        .VGA_BLANK_N (t2_VGA_BLANK_N), .VGA_SYNC_N (t2_VGA_SYNC_N)
    );

    //=====================================================================
    // TASK 3 - audio-visual dual attention
    //=====================================================================
    wire [7:0]  t3_LEDR;
    wire        t3_LEDG0, t3_LEDG1;
    wire [6:0]  t3_HEX0, t3_HEX1, t3_HEX2, t3_HEX3;
    wire [6:0]  t3_HEX4, t3_HEX5, t3_HEX6, t3_HEX7;

    dual_attn_top u_task3 (
        .CLOCK_50 (CLOCK_50),
        .SW0 (rst2), .SW1 (SW1),
        .KEY0 (KEY0), .KEY1 (KEY1), .KEY2 (KEY2), .KEY3 (KEY3),
        .LEDR (t3_LEDR), .LEDG0 (t3_LEDG0), .LEDG1 (t3_LEDG1),
        .HEX0 (t3_HEX0), .HEX1 (t3_HEX1), .HEX2 (t3_HEX2), .HEX3 (t3_HEX3),
        .HEX4 (t3_HEX4), .HEX5 (t3_HEX5), .HEX6 (t3_HEX6), .HEX7 (t3_HEX7)
    );

    //=====================================================================
    // TASK 4 - adaptive difficulty demo
    //=====================================================================
    wire [7:0]  t4_LEDR;
    wire [6:0]  t4_HEX0, t4_HEX1, t4_HEX2, t4_HEX3;
    wire [6:0]  t4_HEX4, t4_HEX5, t4_HEX6, t4_HEX7;

    adaptive_demo_top u_task4 (
        .CLOCK_50 (CLOCK_50),
        .SW0 (rst2),
        .KEY0 (KEY0), .KEY1 (KEY1), .KEY2 (KEY2), .KEY3 (KEY3),
        .LEDR (t4_LEDR),
        .HEX0 (t4_HEX0), .HEX1 (t4_HEX1), .HEX2 (t4_HEX2), .HEX3 (t4_HEX3),
        .HEX4 (t4_HEX4), .HEX5 (t4_HEX5), .HEX6 (t4_HEX6), .HEX7 (t4_HEX7)
    );

    //=====================================================================
    // Output multiplexers
    //=====================================================================
    assign LEDR = (sel == 2'd0) ? {10'b0, t1_LEDR} :
                  (sel == 2'd1) ? {14'b0, t2_LEDR2, t2_LEDG0, t2_LEDR1, t2_LEDR0} :
                  (sel == 2'd2) ? {10'b0, t3_LEDR} :
                                  {10'b0, t4_LEDR};

    assign LEDG = (sel == 2'd2) ? {6'b0, t3_LEDG1, t3_LEDG0} : 9'b0;

    assign HEX0 = (sel == 2'd0) ? t1_HEX0 : (sel == 2'd1) ? t2_HEX0 :
                  (sel == 2'd2) ? t3_HEX0 : t4_HEX0;
    assign HEX1 = (sel == 2'd0) ? t1_HEX1 : (sel == 2'd1) ? t2_HEX1 :
                  (sel == 2'd2) ? t3_HEX1 : t4_HEX1;
    assign HEX2 = (sel == 2'd0) ? t1_HEX2 : (sel == 2'd1) ? t2_HEX2 :
                  (sel == 2'd2) ? t3_HEX2 : t4_HEX2;
    assign HEX3 = (sel == 2'd0) ? t1_HEX3 : (sel == 2'd1) ? t2_HEX3 :
                  (sel == 2'd2) ? t3_HEX3 : t4_HEX3;
    assign HEX4 = (sel == 2'd0) ? t1_HEX4 : (sel == 2'd1) ? t2_HEX4 :
                  (sel == 2'd2) ? t3_HEX4 : t4_HEX4;
    assign HEX5 = (sel == 2'd0) ? t1_HEX5 : (sel == 2'd1) ? t2_HEX5 :
                  (sel == 2'd2) ? t3_HEX5 : t4_HEX5;
    assign HEX6 = (sel == 2'd0) ? t1_HEX6 : (sel == 2'd1) ? t2_HEX6 :
                  (sel == 2'd2) ? t3_HEX6 : t4_HEX6;
    assign HEX7 = (sel == 2'd0) ? t1_HEX7 : (sel == 2'd1) ? t2_HEX7 :
                  (sel == 2'd2) ? t3_HEX7 : t4_HEX7;

    // VGA is only produced by task 2; the other tasks show black.
    assign VGA_R = (sel == 2'd1) ? t2_VGA_R : 8'h00;
    assign VGA_G = (sel == 2'd1) ? t2_VGA_G : 8'h00;
    assign VGA_B = (sel == 2'd1) ? t2_VGA_B : 8'h00;
    assign VGA_CLK     = t2_VGA_CLK;        // keeps the monitor in sync
    assign VGA_HS      = t2_VGA_HS;
    assign VGA_VS      = t2_VGA_VS;
    assign VGA_BLANK_N = t2_VGA_BLANK_N;
    assign VGA_SYNC_N  = t2_VGA_SYNC_N;

endmodule