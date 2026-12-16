//=============================================================================
// Module  : dual_attn_top.v
// Project : Module 3 — Audio/Visual Dual Attention Test
// Target  : Terasic DE2-115 (Cyclone IV E EP4CE115F29C7)
//
// Board mapping:
//   SW0      : reset      (slide up = reset, active high)
//   SW1      : start      (flip up = one start pulse)
//   KEY0..3  : answer 1..4
//   HEX0..7  : 7-segment (visual number / reaction time / report)
//   LEDR[3:0]: current visual number
//   LEDR[5:4]: current mode (00 = visual, 01 = audio, 10 = dual)
//   LEDR7    : test complete
//   LEDG0    : tone active indicator (audio_en)
//
// NOTE: the DE2-115 has no on-board buzzer. audio_en is shown on LEDG0;
//       to actually hear the tone, route buzzer_pwm.buzzer_out to a spare
//       expansion-header pin and connect a passive buzzer.
//=============================================================================

module dual_attn_top (
    input  wire        CLOCK_50,
    input  wire        SW0,             // reset (high = reset)
    input  wire        SW1,             // start (rising edge)
    input  wire        KEY0,
    input  wire        KEY1,
    input  wire        KEY2,
    input  wire        KEY3,
    output wire [7:0]  LEDR,
    output wire        LEDG0,
    output wire        LEDG1,
    output wire [6:0]  HEX0, HEX1, HEX2, HEX3,
    output wire [6:0]  HEX4, HEX5, HEX6, HEX7
);

    wire rst_n;
    assign rst_n = ~SW0;                // SW0 up = reset

    //--------------------------------------------------------------------
    // Start: one-cycle pulse on the rising edge of SW1
    //--------------------------------------------------------------------
    reg sw1_d;
    always @(posedge CLOCK_50 or negedge rst_n) begin
        if (!rst_n)
            sw1_d <= 1'b0;
        else
            sw1_d <= SW1;
    end
    wire start_pulse;
    assign start_pulse = SW1 & ~sw1_d;

    //--------------------------------------------------------------------
    // Debounced answer keys (control unit expects stable levels)
    //--------------------------------------------------------------------
    wire k0_st, k1_st, k2_st, k3_st;
    wire k0_pp, k1_pp, k2_pp, k3_pp;

    button_debounce u_db0 (.clk(CLOCK_50), .rst_n(rst_n), .button_raw(~KEY0),
        .button_stable(k0_st), .press_pulse(k0_pp), .release_pulse());
    button_debounce u_db1 (.clk(CLOCK_50), .rst_n(rst_n), .button_raw(~KEY1),
        .button_stable(k1_st), .press_pulse(k1_pp), .release_pulse());
    button_debounce u_db2 (.clk(CLOCK_50), .rst_n(rst_n), .button_raw(~KEY2),
        .button_stable(k2_st), .press_pulse(k2_pp), .release_pulse());
    button_debounce u_db3 (.clk(CLOCK_50), .rst_n(rst_n), .button_raw(~KEY3),
        .button_stable(k3_st), .press_pulse(k3_pp), .release_pulse());

    //--------------------------------------------------------------------
    // Controller
    //--------------------------------------------------------------------
    wire [3:0]  visual_num;
    wire [1:0]  audio_freq;
    wire        audio_en;
    wire [31:0] seg7_data;
    wire [7:0]  seg7_blank;
    wire [15:0] reaction_ms;
    wire [1:0]  current_mode;
    wire        trial_done;
    wire        test_complete;

    dual_attn_ctrl u_ctrl (
        .clk          (CLOCK_50),
        .rst_n        (rst_n),
        .key1         (k0_st),
        .key2         (k1_st),
        .key3         (k2_st),
        .key4         (k3_st),
        .key_start    (start_pulse),
        .visual_num   (visual_num),
        .audio_freq   (audio_freq),
        .audio_en     (audio_en),
        .seg7_data    (seg7_data),
        .seg7_blank   (seg7_blank),
        .reaction_ms  (reaction_ms),
        .trial_done   (trial_done),
        .current_mode (current_mode),
        .test_complete(test_complete)
    );

    //--------------------------------------------------------------------
    // 7-segment
    //   The controller leaves seg7_data blank while the stimulus is up
    //   (audio_en is high exactly during S_STIMULUS..S_WAIT_RESP), so the
    //   visual number has to be shown here or it is invisible on the board.
    //--------------------------------------------------------------------
    wire        stim_active = audio_en;
    wire [19:0] rt_bcd;
    bin_to_bcd u_bcd_rt (.bin(reaction_ms), .bcd(rt_bcd));

    // During the stimulus show the number the user must answer with:
    //   VIS/DUAL -> visual number, AUD -> tone number (no buzzer on this board,
    //   so the tone is shown instead of heard).
    wire [3:0] stim_num = (current_mode == 2'd1) ? {2'd0, audio_freq} : visual_num;

    // Result page: HEX3 = C/E flag, HEX2..HEX0 = reaction time in decimal ms
    wire        show_result = (reaction_ms != 16'd0);
    wire [31:0] seg_result  = {16'h0000, seg7_data[19:16],
                               rt_bcd[11:8], rt_bcd[7:4], rt_bcd[3:0]};

    wire [31:0] seg_disp   = stim_active ? {28'h0000_000, stim_num} :
                             (test_complete ? seg7_data :
                             (show_result ? seg_result : seg7_data));
    wire [7:0]  blank_disp = stim_active ? 8'hFE :
                             (test_complete ? seg7_blank :
                             (show_result ? 8'hF0 : seg7_blank));

    seg7_driver u_seg7 (
        .display_data (seg_disp),
        .blank_mask   (blank_disp),
        .dp_mask      (8'h00),
        .hex0         (HEX0), .hex1(HEX1), .hex2(HEX2), .hex3(HEX3),
        .hex4         (HEX4), .hex5(HEX5), .hex6(HEX6), .hex7(HEX7),
        .dp_out       ()
    );

    //--------------------------------------------------------------------
    // Status LEDs
    //--------------------------------------------------------------------
    assign LEDR[3:0] = stim_num;   // the number you must answer with
    assign LEDR[5:4] = current_mode;
    assign LEDR[7]   = test_complete;
    assign LEDR[6]   = 1'b0;
    assign LEDG0     = audio_en && (current_mode != 2'd0);  // tone only in AUD/DUAL modes
    assign LEDG1     = start_pulse;

endmodule