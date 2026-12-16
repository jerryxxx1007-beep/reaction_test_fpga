//=============================================================================
// Module  : stroop_top.v
// Project : Module 2 ??Stroop Colour-Word Test
// Target  : ALTERA Cyclone IV EP4CE10F17C8N / DE2-115
//=============================================================================

module stroop_top (
    input  wire        CLOCK_50,
    input  wire        SW0,           // reset (active high for slide switch)
    input  wire        KEY0,          // RED response
    input  wire        KEY1,          // BLUE response
    input  wire        KEY2,          // GREEN response
    input  wire        KEY3,          // YELLOW response
    output wire        LEDR0,         // RED indicator
    output wire        LEDR1,         // BLUE indicator
    output wire        LEDG0,         // GREEN indicator (green LED)
    output wire        LEDR2,         // YELLOW indicator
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
    assign rst_n = ~SW0;   // SW0 up = reset

    // Debounced keys
    wire k0_stable, k0_press;  wire k1_stable, k1_press;
    wire k2_stable, k2_press;  wire k3_stable, k3_press;

    button_debounce u_db0 (.clk(CLOCK_50),.rst_n(rst_n),.button_raw(~KEY0),
        .button_stable(k0_stable),.press_pulse(k0_press),.release_pulse());
    button_debounce u_db1 (.clk(CLOCK_50),.rst_n(rst_n),.button_raw(~KEY1),
        .button_stable(k1_stable),.press_pulse(k1_press),.release_pulse());
    button_debounce u_db2 (.clk(CLOCK_50),.rst_n(rst_n),.button_raw(~KEY2),
        .button_stable(k2_stable),.press_pulse(k2_press),.release_pulse());
    button_debounce u_db3 (.clk(CLOCK_50),.rst_n(rst_n),.button_raw(~KEY3),
        .button_stable(k3_stable),.press_pulse(k3_press),.release_pulse());

    // Start signal: KEY0 held for first press
    wire start_sig;
    assign start_sig = k0_press;   // KEY0 starts AND serves as RED response

    // Controller signals
    wire [31:0] seg7_data;
    wire [7:0]  seg7_dp;
    wire [7:0]  seg7_blank;
    wire        led_red, led_blue, led_green, led_yellow;

    stroop_ctrl u_ctrl (
        .clk          (CLOCK_50),
        .rst_n        (rst_n),
        .key_red      (k0_press),
        .key_blue     (k1_press),
        .key_green    (k2_press),
        .key_yellow   (k3_press),
        .key_start    (start_sig),
        .led_red      (led_red),
        .led_blue     (led_blue),
        .led_green    (led_green),
        .led_yellow   (led_yellow),
        .seg7_data    (seg7_data),
        .seg7_blank   (seg7_blank),
        .seg7_dp      (seg7_dp),
        .lcd_line1    (),
        .lcd_line2    (),
        .lcd_update   (),
        .reaction_time(),
        .trial_done   (),
        .test_complete(test_complete),
        .word_color_o (word_color),
        .ink_color_o  (ink_color),
        .avg_bcd_o    (avg_bcd),
        .cnt_bcd_o    (cnt_bcd),
        .no_correct_o (no_correct),
        .wrong_bcd_o  (wrong_bcd)
    );

    //--------------------------------------------------------------------
    // VGA: stimulus page (word in ink colour) + report page (??? xxx ms)
    //--------------------------------------------------------------------
    wire [1:0]  word_color;
    wire [1:0]  ink_color;
    wire        test_complete;
    wire [11:0] avg_bcd;
    wire        no_correct;
    wire [7:0]  cnt_bcd;
    wire [7:0]  wrong_bcd;

    vga_stroop u_vga (
        .clk50       (CLOCK_50),
        .rst_n       (rst_n),
        .word_color  (word_color),
        .ink_color   (ink_color),
        .show        (led_red | led_blue | led_green | led_yellow),
        .report      (test_complete),
        .avg_bcd     (avg_bcd),
        .cnt_bcd     (cnt_bcd),
        .no_correct  (no_correct),
        .wrong_bcd   (wrong_bcd),
        .vga_r       (VGA_R),
        .vga_g       (VGA_G),
        .vga_b       (VGA_B),
        .vga_clk     (VGA_CLK),
        .vga_hs      (VGA_HS),
        .vga_vs      (VGA_VS),
        .vga_blank_n (VGA_BLANK_N),
        .vga_sync_n  (VGA_SYNC_N)
    );

    // LED outputs
    assign LEDR0 = led_red;
    assign LEDR1 = led_blue;
    assign LEDG0 = led_green;
    assign LEDR2 = led_yellow;

    // 7-seg
    seg7_driver u_seg7 (
        .display_data(seg7_data), .blank_mask(seg7_blank), .dp_mask(seg7_dp),
        .hex0(HEX0),.hex1(HEX1),.hex2(HEX2),.hex3(HEX3),
        .hex4(HEX4),.hex5(HEX5),.hex6(HEX6),.hex7(HEX7),.dp_out()
    );

endmodule