//=============================================================================
// Module  : reaction_test_top.v  (revised: ED2-115 pin-compatible)
// Project : Visual Reaction Speed Test (Module 1)
// Target  : ALTERA Cyclone IV EP4CE10F17C8N / ED2-115 Board
// Function: Top-level integration. Instantiates and interconnects:
//             - reaction_ctrl    (main FSM)
//             - random_wait      (LFSR random delay)
//             - reaction_timer   (ms-precision + early-press)
//             - button_debounce  (×2: START + RESPONSE)
//             - seg7_driver      (8 parallel 7-seg decoders)
//             - lcd_msg_gen      (LCD message formatter)
//             - lcd_driver       (HD44780 4-bit protocol)
//=============================================================================

module reaction_test_top (
    input wire [9:0] scan_x, scan_y,
    output wire [23:0] video,
    // ---- Clock & Reset ----
    input  wire        CLOCK_50,         // 50MHz system clock
    input  wire        KEY0,             // KEY[0]: global reset (active low)
    // ---- Push buttons ----
    input  wire        KEY1,             // KEY[1]: START test
    input  wire        KEY2,             // KEY[2]: RESPONSE button
    // ---- LEDs ----
    output wire        LEDR0,            // LEDR[0]: stimulus indicator
    output wire [7:0]  LEDR,            // LEDR[7:1]: status / debug
    // ---- 7-Segment displays (8 independent digits) ----
    output wire [6:0]  HEX0,            // digit 0 (rightmost)
    output wire [6:0]  HEX1,
    output wire [6:0]  HEX2,
    output wire [6:0]  HEX3,
    output wire [6:0]  HEX4,
    output wire [6:0]  HEX5,
    output wire [6:0]  HEX6,
    output wire [6:0]  HEX7,            // digit 7 (leftmost)
    // ---- LCD (HD44780 16×2) ----
    output wire        LCD_RS,
    output wire        LCD_RW,
    output wire        LCD_EN,
    output wire [3:0]  LCD_DATA,
    output wire        LCD_ON,        // LCD power enable (must be 1)
    output wire        LCD_BLON       // LCD backlight (this module has none)
);

    //=========================================================================
    // Reset
    //=========================================================================
    wire rst_n;
    assign rst_n = KEY0;

    //=========================================================================
    // DE2-115 buttons are active-low (press = 0).  Invert to make
    // the design work with active-high internal logic (press = 1).
    //=========================================================================
    wire key1_inv, key2_inv;
    assign key1_inv = ~KEY1;
    assign key2_inv = ~KEY2;

    //=========================================================================
    // Debounced buttons
    //=========================================================================
    wire btn_start_stable, btn_start_press, btn_start_release;
    wire btn_resp_stable,  btn_resp_press,  btn_resp_release;

    //=========================================================================
    // random_wait ↔ reaction_ctrl
    //=========================================================================
    wire        rw_start;
    wire        rw_done;
    wire [15:0] rw_wait_ms;

    //=========================================================================
    // reaction_timer ↔ reaction_ctrl
    //=========================================================================
    wire        rt_arm;
    wire        rt_stimulus_on;
    wire        rt_measurement_done;
    wire        rt_early_press;
    wire        rt_timed_out;
    wire [15:0] rt_reaction_ms;

    //=========================================================================
    // reaction_ctrl outputs
    //=========================================================================
    wire        led_stimulus;
    wire [7:0]  led_debug;
    wire [31:0] seg7_data;
    wire [7:0]  seg7_blank;
    wire [3:0]  ctrl_state;
    wire [2:0]  trial_idx;
    wire [15:0] current_rxn_ms;
    wire [15:0] avg_rxn_ms;
    wire        early_flag;

    //=========================================================================
    // LCD interface
    //=========================================================================
    wire        lcd_wr_en;
    wire        lcd_line_sel;
    wire [3:0]  lcd_col;
    wire [7:0]  lcd_char;
    wire        lcd_busy;

    //=========================================================================
    // Submodule instantiations
    //=========================================================================

    // --- Button debounce: START key (KEY1) ---
    button_debounce u_debounce_start (
        .clk           (CLOCK_50),
        .rst_n         (rst_n),
        .button_raw    (key1_inv),
        .button_stable (btn_start_stable),
        .press_pulse   (btn_start_press),
        .release_pulse (btn_start_release)
    );

    // --- Button debounce: RESPONSE key (KEY2) ---
    button_debounce u_debounce_response (
        .clk           (CLOCK_50),
        .rst_n         (rst_n),
        .button_raw    (key2_inv),
        .button_stable (btn_resp_stable),
        .press_pulse   (btn_resp_press),
        .release_pulse (btn_resp_release)
    );

    // --- Random wait generator ---
    random_wait u_random_wait (
        .clk      (CLOCK_50),
        .rst_n    (rst_n),
        .start    (rw_start),
        .wait_done(rw_done),
        .wait_ms  (rw_wait_ms)
    );

    // --- Reaction timer ---
    reaction_timer u_reaction_timer (
        .clk              (CLOCK_50),
        .rst_n            (rst_n),
        .arm              (rt_arm),
        .stimulus_on      (rt_stimulus_on),
        .button_press     (btn_resp_press),
        .reaction_ms      (rt_reaction_ms),
        .early_press      (rt_early_press),
        .timed_out        (rt_timed_out),
        .measurement_done (rt_measurement_done),
        .waiting_stimulus ()
    );

    // Hold the random pulse to the end of vertical blanking. Start the
    // timer and LED just before the first visible pixel of the new frame.
    reg ready;
    always @(posedge CLOCK_50 or negedge rst_n)
        if (!rst_n) ready <= 0;
        else if (ctrl_state!=2) ready <= 0;
        else if (rw_done) ready <= 1;
    wire show_now = ready && scan_y==524 && scan_x==796;
    // --- Main controller ---
    reaction_ctrl u_reaction_ctrl (
        .clk                 (CLOCK_50),
        .rst_n               (rst_n),
        .key_start           (btn_start_press),
        .key_response        (btn_resp_press || btn_resp_stable),
        .led_stimulus        (led_stimulus),
        .led_debug           (led_debug),
        .rw_start            (rw_start),
        .rw_done             (show_now),
        .rw_wait_ms          (rw_wait_ms),
        .rt_arm              (rt_arm),
        .rt_stimulus_on      (rt_stimulus_on),
        .rt_measurement_done (rt_measurement_done),
        .rt_early_press      (rt_early_press),
        .rt_timed_out        (rt_timed_out),
        .rt_reaction_ms      (rt_reaction_ms),
        .seg7_data           (seg7_data),
        .seg7_blank          (seg7_blank),
        .test_state_out      (ctrl_state),
        .test_done           (),
        .trial_idx_out       (trial_idx),
        .current_reaction_ms (current_rxn_ms),
        .avg_reaction_ms     (avg_rxn_ms),
        .early_press_flag    (early_flag)
    );

    // --- 7-Segment driver (8 independent digits) ---
    // BCD converters for decimal display
    wire [19:0] bcd_reaction;   // 5 BCD digits for reaction time
    wire [19:0] bcd_average;    // 5 BCD digits for average

    bin_to_bcd u_bcd_react (
        .bin(current_rxn_ms),
        .bcd(bcd_reaction)
    );
    bin_to_bcd u_bcd_avg (
        .bin(avg_rxn_ms),
        .bcd(bcd_average)
    );

    // Mux: BCD for result states, raw seg7_data otherwise
    wire [31:0] seg7_final;
    wire [7:0]  blank_final;
    reg         use_bcd;

    always @(*) begin
        // S_SHOW_RESULT=6, S_AVG_DISPLAY=9
        if (ctrl_state == 4'd6 && !rt_timed_out && !early_flag) begin
            use_bcd = 1'b1;
            // reaction time: bcd[19:0] -> upper 3 digits empty, lower 5 for value
            // bcd: bcd[19:16]=10k, bcd[15:12]=1k, bcd[11:8]=100, bcd[7:4]=10, bcd[3:0]=1
        end else if (ctrl_state == 4'd9) begin
            use_bcd = 1'b1;
        end else begin
            use_bcd = 1'b0;
        end
    end

    wire [19:0] bcd_shown = (ctrl_state == 4'd9) ? bcd_average : bcd_reaction;
    wire [11:0] lcd_bcd   = bcd_shown[11:0];   // 3 low digits for the LCD text

    assign seg7_final = use_bcd
        ? {12'h000, bcd_shown}
        : seg7_data;
    // Result / average readout: blank the digits ABOVE the value (blank bit = 1
    // turns that digit off). 0..999 ms -> HEX2..HEX0, 1000 ms and up -> HEX3..HEX0
    // so a 4-digit reading is never truncated.
    wire [15:0] disp_value = (ctrl_state == 4'd9) ? avg_rxn_ms : current_rxn_ms;

    assign blank_final = use_bcd
        ? ((disp_value >= 16'd1000) ? 8'hF0 : 8'hF8)
        : seg7_blank;

    seg7_driver u_seg7_driver (
        .display_data (seg7_final),
        .blank_mask   (blank_final),
        .dp_mask      (8'h00),
        .hex0         (HEX0),
        .hex1         (HEX1),
        .hex2         (HEX2),
        .hex3         (HEX3),
        .hex4         (HEX4),
        .hex5         (HEX5),
        .hex6         (HEX6),
        .hex7         (HEX7),
        .dp_out       ()              // decimal points not used
    );

    reaction_screen panel(.clk(CLOCK_50),.rst_n(rst_n),.x(scan_x),.y(scan_y),
      .state(ctrl_state),.trial(trial_idx),.digit(seg7_data[3:0]),
      .lit(led_stimulus),.invalid(rt_timed_out || early_flag),
      .elapsed(current_rxn_ms),.result(bcd_reaction[15:0]),.avg(bcd_average[15:0]),.rgb(video));

    // --- LCD message generator ---
    lcd_msg_gen u_lcd_msg_gen (
        .clk          (CLOCK_50),
        .rst_n        (rst_n),
        .ctrl_state   (ctrl_state),
        .trial_idx    (trial_idx),
        .reaction_ms  (current_rxn_ms),
        .avg_time     (avg_rxn_ms),
        .bcd_value    (lcd_bcd),
        .early_flag   (early_flag),
        .lcd_wr_en    (lcd_wr_en),
        .lcd_line_sel (lcd_line_sel),
        .lcd_col      (lcd_col),
        .lcd_char     (lcd_char),
        .lcd_busy     (lcd_busy)
    );

    // --- LCD hardware driver ---
    lcd_driver u_lcd_driver (
        .clk       (CLOCK_50),
        .rst_n     (rst_n),
        .wr_en     (lcd_wr_en),
        .line_sel  (lcd_line_sel),
        .col       (lcd_col),
        .char_data (lcd_char),
        .busy      (lcd_busy),
        .lcd_rs    (LCD_RS),
        .lcd_rw    (LCD_RW),
        .lcd_en    (LCD_EN),
        .lcd_data  (LCD_DATA)
    );

    //=========================================================================
    // LED outputs
    //=========================================================================
    assign LEDR0    = led_stimulus;
    assign LEDR[7:1] = led_debug[7:1];

    // LCD power / backlight (DE2-115 wires these to FPGA pins)
    assign LCD_ON   = 1'b1;     // power the LCD module
    assign LCD_BLON = 1'b0;     // no backlight on the DE2-115 LCD

endmodule