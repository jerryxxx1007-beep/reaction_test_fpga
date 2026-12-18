//=============================================================================
// Module  : stroop_top.v
// Project : Module 2 - Stroop colour-word cognitive-interference test
// Target  : Terasic DE2-115 (Cyclone IV E EP4CE115F29C7), 50 MHz
//
// Board controls
//   SW0        reset (slide up = reset, as in the original design)
//   SW1        start  (rising edge starts a run from the idle page)
//   KEY0..KEY3 answer 红 / 蓝 / 绿 / 黄  (the INK colour of the word)
//
// Board outputs
//   VGA        idle page / stimulus word / result / report
//   HEX0..HEX7 trial number, judgement and reaction time, report paging
//   LEDR       red / blue / yellow ink indicator,  LEDG0 = green ink
//=============================================================================

module stroop_core #(
    parameter COMBINED = 0,
    parameter NUM_TRIALS   = 20,
    parameter RESP_TIMEOUT = 8000,   // response window, ms
    parameter RESULT_HOLD  = 1500    // freeze time after answering, ms
) (
    input wire selected,
    input  wire        CLOCK_50,
    input  wire        SW0,           // reset, active high
    input  wire        SW1,           // start, rising edge
    input  wire        KEY0,          // RED
    input  wire        KEY1,          // BLUE
    input  wire        KEY2,          // GREEN
    input  wire        KEY3,          // YELLOW
    output wire        LEDR0,         // RED ink
    output wire        LEDR1,         // BLUE ink
    output wire        LEDG0,         // GREEN ink
    output wire        LEDR2,         // YELLOW ink
    output wire [6:0]  HEX0, HEX1, HEX2, HEX3, HEX4, HEX5, HEX6, HEX7,
    // ---- VGA (ADV7123) ----
    output wire [7:0]  VGA_R,
    output wire [7:0]  VGA_G,
    output wire [7:0]  VGA_B,
    output wire        VGA_CLK,
    output wire        VGA_HS,
    output wire        VGA_VS,
    output wire        VGA_BLANK_N,
    output wire        VGA_SYNC_N
);

    wire rst_n;
    assign rst_n = ~SW0;                 // SW0 up = reset

    //--------------------------------------------------------------------
    // Debounced answer keys
    //--------------------------------------------------------------------
    wire k0_press, k1_press, k2_press, k3_press;

    button_debounce u_db0 (.clk(CLOCK_50), .rst_n(rst_n), .button_raw(~KEY0),
        .button_stable(), .press_pulse(k0_press), .release_pulse());
    button_debounce u_db1 (.clk(CLOCK_50), .rst_n(rst_n), .button_raw(~KEY1),
        .button_stable(), .press_pulse(k1_press), .release_pulse());
    button_debounce u_db2 (.clk(CLOCK_50), .rst_n(rst_n), .button_raw(~KEY2),
        .button_stable(), .press_pulse(k2_press), .release_pulse());
    button_debounce u_db3 (.clk(CLOCK_50), .rst_n(rst_n), .button_raw(~KEY3),
        .button_stable(), .press_pulse(k3_press), .release_pulse());

    //--------------------------------------------------------------------
    // Start: one-cycle pulse on the rising edge of SW1
    //   KEY0 deliberately does NOT start the test any more: it is also the
    //   RED answer, so using it as the start button swallowed the first red
    //   answer of every run.
    //--------------------------------------------------------------------
    wire frame_tick;
    wire [15:0] elapsed;
    wire game_rst_n = rst_n && (!COMBINED || selected);
    reg sw1_d, sync1, sync2;
    always @(posedge CLOCK_50 or negedge game_rst_n)
        if(!game_rst_n) begin sync1<=0; sync2<=0; end
        else begin sync1<=SW1; sync2<=sync1; end
    always @(posedge CLOCK_50 or negedge game_rst_n) begin
        if (!game_rst_n) sw1_d <= 1'b0;
        else        sw1_d <= sync2;
    end
    wire start_pulse = sync2 & ~sw1_d;

    //--------------------------------------------------------------------
    // Controller
    //--------------------------------------------------------------------
    wire [2:0]  page;
    wire [1:0]  word_color, ink_color;
    wire [7:0]  trial_no;
    wire [1:0]  judge;
    wire [15:0] rt_ms;
    wire [3:0]  rt_h, rt_t, rt_o;
    wire [3:0]  trial_t, trial_o;
    wire [15:0] avg_cong, avg_incong, avg_all;
    wire [16:0] interference;
    wire [15:0] interference_ms;
    wire [7:0]  n_cong, n_incong, n_correct, n_wrong;
    wire signed [16:0] interference_signed;
    wire [31:0] sum_cong, sum_incong, sum_all;
    wire        test_complete;
    // raw page/sum taps used by the testbench (no board side effect)
    wire signed [16:0] interference_signed_dbg;
    wire [31:0] sum_cong_dbg, sum_incong_dbg, sum_all_dbg;
    wire        led_red, led_blue, led_green, led_yellow;
    wire [31:0] seg7_data;
    wire [7:0]  seg7_blank, seg7_dp;

    stroop_ctrl #(
        .NUM_TRIALS   (NUM_TRIALS),
        .RESP_TIMEOUT (RESP_TIMEOUT),
        .RESULT_HOLD  (RESULT_HOLD)
    ) u_ctrl (
        .clk              (CLOCK_50),
        .rst_n(game_rst_n),.frame_tick(frame_tick),.elapsed(elapsed),
        .key_red          (k0_press),
        .key_blue         (k1_press),
        .key_green        (k2_press),
        .key_yellow       (k3_press),
        .key_start        (start_pulse),
        .key_abort        (1'b0),
        .led_red          (led_red),
        .led_blue         (led_blue),
        .led_green        (led_green),
        .led_yellow       (led_yellow),
        .seg7_data        (seg7_data),
        .seg7_blank       (seg7_blank),
        .seg7_dp          (seg7_dp),
        .page_o           (page),
        .word_color_o     (word_color),
        .ink_color_o      (ink_color),
        .trial_no_o       (trial_no),
        .judge_o          (judge),
        .rt_ms_o          (rt_ms),
        .rt_hundreds_o    (rt_h),
        .rt_tens_o        (rt_t),
        .rt_ones_o        (rt_o),
        .trial_tens_o     (trial_t),
        .trial_ones_o     (trial_o),
        .avg_cong_o       (avg_cong),
        .avg_incong_o     (avg_incong),
        .avg_all_o        (avg_all),
        .interference_o   (interference),
        .interference_ms  (interference_ms),
        .n_cong_o         (n_cong),
        .n_incong_o       (n_incong),
        .n_correct_o      (n_correct),
        .n_wrong_o        (n_wrong),
        .interference_signed_o (interference_signed),
        .sum_cong_o       (sum_cong),
        .sum_incong_o     (sum_incong),
        .sum_all_o        (sum_all),
        .test_complete    (test_complete)
    );

    //--------------------------------------------------------------------
    // VGA
    //--------------------------------------------------------------------
    wire reveal_word = (page == 3'd1) || (page == 3'd2);

    vga_stroop u_vga (
        .clk50       (CLOCK_50),
        .rst_n       (rst_n),
        .page        (page),
        .word_color  (word_color),
        .ink_color   (ink_color),
        .reveal_word (reveal_word),
        .judge       (judge),
        .trial_no    (trial_no),
        .rt_ms       (rt_ms),
        .avg_cong    (avg_cong),
        .avg_incong  (avg_incong),
        .avg_all     (avg_all),
        .interference(interference_ms),.negative(interference[16]),
        .score(n_correct),.frame_tick(frame_tick),.elapsed(elapsed),
        .vga_r       (VGA_R),
        .vga_g       (VGA_G),
        .vga_b       (VGA_B),
        .vga_clk     (VGA_CLK),
        .vga_hs      (VGA_HS),
        .vga_vs      (VGA_VS),
        .vga_blank_n (VGA_BLANK_N),
        .vga_sync_n  (VGA_SYNC_N)
    );

    //--------------------------------------------------------------------
    // LEDs: ink colour indicator
    //--------------------------------------------------------------------
    assign LEDR0 = led_red;
    assign LEDR1 = led_blue;
    assign LEDG0 = led_green;
    assign LEDR2 = led_yellow;

    //--------------------------------------------------------------------
    // 7-segment
    //--------------------------------------------------------------------
    seg7_driver u_seg7 (
        .display_data (seg7_data),
        .blank_mask   (seg7_blank),
        .dp_mask      (seg7_dp),
        .hex0 (HEX0), .hex1 (HEX1), .hex2 (HEX2), .hex3 (HEX3),
        .hex4 (HEX4), .hex5 (HEX5), .hex6 (HEX6), .hex7 (HEX7),
        .dp_out ()
    );

endmodule
module stroop_top #(
    parameter NUM_TRIALS   = 20,
    parameter RESP_TIMEOUT = 8000,   // response window, ms
    parameter RESULT_HOLD  = 1500    // freeze time after answering, ms
) (
    input  wire        CLOCK_50,
    input  wire        SW0,           // reset, active high
    input  wire        SW1,           // start, rising edge
    input  wire        KEY0,          // RED
    input  wire        KEY1,          // BLUE
    input  wire        KEY2,          // GREEN
    input  wire        KEY3,          // YELLOW
    output wire        LEDR0,         // RED ink
    output wire        LEDR1,         // BLUE ink
    output wire        LEDG0,         // GREEN ink
    output wire        LEDR2,         // YELLOW ink
    output wire [6:0]  HEX0, HEX1, HEX2, HEX3, HEX4, HEX5, HEX6, HEX7,
    // ---- VGA (ADV7123) ----
    output wire [7:0]  VGA_R,
    output wire [7:0]  VGA_G,
    output wire [7:0]  VGA_B,
    output wire        VGA_CLK,
    output wire        VGA_HS,
    output wire        VGA_VS,
    output wire        VGA_BLANK_N,
    output wire        VGA_SYNC_N
);
    stroop_core #(0,NUM_TRIALS,RESP_TIMEOUT,RESULT_HOLD) game(
        .selected(1'b1),.CLOCK_50(CLOCK_50),
        .SW0(SW0),
        .SW1(SW1),
        .KEY0(KEY0),
        .KEY1(KEY1),
        .KEY2(KEY2),
        .KEY3(KEY3),
        .LEDR0(LEDR0),
        .LEDR1(LEDR1),
        .LEDG0(LEDG0),
        .LEDR2(LEDR2),
        .HEX0(HEX0),
        .HEX1(HEX1),
        .HEX2(HEX2),
        .HEX3(HEX3),
        .HEX4(HEX4),
        .HEX5(HEX5),
        .HEX6(HEX6),
        .HEX7(HEX7),
        .VGA_R(VGA_R),
        .VGA_G(VGA_G),
        .VGA_B(VGA_B),
        .VGA_CLK(VGA_CLK),
        .VGA_HS(VGA_HS),
        .VGA_VS(VGA_VS),
        .VGA_BLANK_N(VGA_BLANK_N),
        .VGA_SYNC_N(VGA_SYNC_N));
endmodule
