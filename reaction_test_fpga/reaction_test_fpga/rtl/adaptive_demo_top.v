//=============================================================================
// Module  : adaptive_demo_top.v
// Project : Module 4 — Adaptive Difficulty (stand-alone demo harness)
// Target  : Terasic DE2-115 (Cyclone IV E EP4CE115F29C7)
//
// adaptive_ctrl is a library block with no user I/O, so this top adds a small
// harness that feeds it synthetic trial results:
//
//   SW0  : reset (slide up = reset)
//   KEY0 : simulate a CORRECT, fast trial   (200 ms)
//   KEY1 : simulate a CORRECT, slow trial   (1200 ms)
//   KEY2 : simulate a WRONG trial           (800 ms)
//   KEY3 : simulate a CORRECT, very fast trial (150 ms)
//
// Display:
//   HEX7..HEX4 : stimulus_window (ms, BCD)
//   HEX3       : current difficulty level 0..5
//   HEX2..HEX0 : recent accuracy (%, BCD)
//   LEDR[2:0]  : difficulty level (binary)
//   LEDR6      : reduce_stimulus flag
//=============================================================================

module adaptive_demo_top (
    input  wire        CLOCK_50,
    input  wire        SW0,             // reset (high = reset)
    input  wire        KEY0,
    input  wire        KEY1,
    input  wire        KEY2,
    input  wire        KEY3,
    output wire [7:0]  LEDR,
    output wire [6:0]  HEX0, HEX1, HEX2, HEX3,
    output wire [6:0]  HEX4, HEX5, HEX6, HEX7
);

    wire rst_n;
    assign rst_n = ~SW0;

    //--------------------------------------------------------------------
    // Debounced keys -> press pulses
    //--------------------------------------------------------------------
    wire [3:0] pp;
    button_debounce u_db0 (.clk(CLOCK_50), .rst_n(rst_n), .button_raw(~KEY0),
        .button_stable(), .press_pulse(pp[0]), .release_pulse());
    button_debounce u_db1 (.clk(CLOCK_50), .rst_n(rst_n), .button_raw(~KEY1),
        .button_stable(), .press_pulse(pp[1]), .release_pulse());
    button_debounce u_db2 (.clk(CLOCK_50), .rst_n(rst_n), .button_raw(~KEY2),
        .button_stable(), .press_pulse(pp[2]), .release_pulse());
    button_debounce u_db3 (.clk(CLOCK_50), .rst_n(rst_n), .button_raw(~KEY3),
        .button_stable(), .press_pulse(pp[3]), .release_pulse());

    //--------------------------------------------------------------------
    // Synthesise one trial per key press
    //--------------------------------------------------------------------
    reg        trial_valid_r;
    reg        trial_correct_r;
    reg [15:0] trial_rt_r;

    always @(posedge CLOCK_50 or negedge rst_n) begin
        if (!rst_n) begin
            trial_valid_r   <= 1'b0;
            trial_correct_r <= 1'b0;
            trial_rt_r      <= 16'd0;
        end else begin
            trial_valid_r   <= |pp;
            trial_correct_r <= pp[0] | pp[1] | pp[3];   // KEY2 = wrong
            trial_rt_r      <= pp[0] ? 16'd200  :
                               pp[1] ? 16'd1200 :
                               pp[3] ? 16'd150  : 16'd800;
        end
    end

    //--------------------------------------------------------------------
    // Adaptive controller
    //--------------------------------------------------------------------
    wire [2:0]  diff_level;
    wire [15:0] stimulus_window;
    wire [3:0]  interference_pct;
    wire        reduce_stimulus;
    wire [7:0]  recent_accuracy;
    wire [15:0] avg_rt_recent;

    adaptive_ctrl u_ctrl (
        .clk              (CLOCK_50),
        .rst_n            (rst_n),
        .trial_valid      (trial_valid_r),
        .trial_correct    (trial_correct_r),
        .trial_rt         (trial_rt_r),
        .diff_level       (diff_level),
        .stimulus_window  (stimulus_window),
        .interference_pct (interference_pct),
        .reduce_stimulus  (reduce_stimulus),
        .recent_accuracy  (recent_accuracy),
        .avg_rt_recent    (avg_rt_recent)
    );

    //--------------------------------------------------------------------
    // BCD conversion for the display
    //--------------------------------------------------------------------
    wire [19:0] window_bcd;
    wire [19:0] acc_bcd;

    bin_to_bcd u_bcd_win (.bin(stimulus_window), .bcd(window_bcd));
    bin_to_bcd u_bcd_acc (.bin({8'd0, recent_accuracy}), .bcd(acc_bcd));

    wire [31:0] seg_data = {
        window_bcd[15:12], window_bcd[11:8], window_bcd[7:4], window_bcd[3:0],
        {1'b0, diff_level},
        acc_bcd[11:8], acc_bcd[7:4], acc_bcd[3:0]
    };

    seg7_driver u_seg7 (
        .display_data (seg_data),
        .blank_mask   (8'h00),
        .dp_mask      (8'h00),
        .hex0         (HEX0), .hex1(HEX1), .hex2(HEX2), .hex3(HEX3),
        .hex4         (HEX4), .hex5(HEX5), .hex6(HEX6), .hex7(HEX7),
        .dp_out       ()
    );

    assign LEDR[2:0] = diff_level;
    assign LEDR[6]   = reduce_stimulus;
    assign LEDR[7]   = |pp;
    assign LEDR[5:3] = 3'b000;

endmodule