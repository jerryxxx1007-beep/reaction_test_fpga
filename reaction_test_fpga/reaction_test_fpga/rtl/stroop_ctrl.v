//=============================================================================
// Module  : stroop_ctrl.v
// Project : Module 2 ??Stroop Color-Word Cognitive Interference Test
// Target  : ALTERA Cyclone IV EP4CE10F17C8N / DE2-115
// Function: Main controller for the Stroop test.
//           LCD shows a WORD (R/B/G/Y) and an INK colour (R/B/G/Y).
//           User must press the key matching the INK colour, ignoring the WORD.
//           System computes cognitive interference:
//             Interference = avgRT(incongruent) - avgRT(congruent)
//=============================================================================

module stroop_ctrl (
    input  wire        clk,            // 50MHz
    input  wire        rst_n,
    // ---- User inputs ----
    input  wire        key_red,        // KEY0: RED
    input  wire        key_blue,       // KEY1: BLUE
    input  wire        key_green,      // KEY2: GREEN
    input  wire        key_yellow,     // KEY3: YELLOW
    input  wire        key_start,      // start signal (from debounced KEY or SW)
    // ---- LED outputs ----
    output reg         led_red,
    output reg         led_blue,
    output reg         led_green,
    output reg         led_yellow,
    // ---- 7-seg ----
    output reg  [31:0] seg7_data,
    output reg  [7:0]  seg7_blank,
    output reg  [7:0]  seg7_dp,        // decimal-point mask (1 = dot on)
    // ---- to the VGA report page ----
    output wire [11:0] avg_bcd_o,      // average reaction time, 3 BCD digits
    output wire [7:0]  cnt_bcd_o,      // correct count, 2 BCD digits
    output wire        no_correct_o,   // 1 = no correct answer at all
    output wire [7:0]  wrong_bcd_o,    // wrong count, 2 BCD digits
    // ---- LCD message data ----
    output reg  [127:0] lcd_line1,
    output reg  [127:0] lcd_line2,
    output reg          lcd_update,
    // ---- Status ----
    output reg  [15:0] reaction_time,
    output reg         trial_done,
    output reg         test_complete,
    // ---- to the VGA renderer ----
    output wire [1:0]  word_color_o,   // which word is shown
    output wire [1:0]  ink_color_o     // colour it is drawn in
);

    //=========================================================================
    // Colour encoding
    //=========================================================================
    localparam RED    = 2'd0;
    localparam BLUE   = 2'd1;
    localparam GREEN  = 2'd2;
    localparam YELLOW = 2'd3;

    //=========================================================================
    // State machine
    //=========================================================================
    localparam S_IDLE         = 4'd0;
    localparam S_STIMULUS     = 4'd1;   // show word+ink, start timer
    localparam S_WAIT_RESP    = 4'd2;   // wait for key press
    localparam S_CHECK        = 4'd3;   // evaluate correctness
    localparam S_SHOW_RESULT  = 4'd4;   // display RT and correct/wrong
    localparam S_NEXT_TRIAL   = 4'd5;   // advance or go to report
    localparam S_REPORT       = 4'd6;   // show final statistics

    reg [3:0] state;
    reg [3:0] next_state;

    //=========================================================================
    // Test parameters
    //=========================================================================
    localparam NUM_TRIALS = 20;
    reg [4:0]  trial_idx;          // 0..19
    reg [1:0]  word_color;         // the WORD's identity (R/B/G/Y)
    reg [1:0]  ink_color;          // the INK colour (R/B/G/Y)
    reg        is_congruent;       // word == ink ?
    reg [1:0]  key_latch;          // answer latched in S_WAIT_RESP

    assign word_color_o = word_color;
    assign ink_color_o  = ink_color;

    //=========================================================================
    // Data collection
    //=========================================================================
    reg [15:0] rt_buffer [0:NUM_TRIALS-1];    // reaction times
    reg        correct_buffer [0:NUM_TRIALS-1]; // 1=correct
    reg        congru_buffer [0:NUM_TRIALS-1]; // 1=congruent

    reg [15:0] sum_rt_congruent;
    reg [15:0] sum_rt_incongruent;
    reg [4:0]  cnt_congruent;
    reg [4:0]  cnt_incongruent;
    reg [4:0]  cnt_correct;
    reg [15:0] sum_rt_correct;   // RT sum of CORRECT trials only

    reg [15:0] avg_congruent;
    reg [15:0] avg_incongruent;
    reg [15:0] interference;       // signed? we use abs diff

    //=========================================================================
    // Timer
    //=========================================================================
    localparam CYCLES_PER_MS = 50_000;
    reg [15:0] ms_counter;
    reg [15:0] clk_div;
    wire       ms_tick;
    reg        timer_running;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) clk_div <= 16'd0;
        else if (timer_running) begin
            if (clk_div == CYCLES_PER_MS - 1) clk_div <= 16'd0;
            else clk_div <= clk_div + 16'd1;
        end else clk_div <= 16'd0;
    end
    assign ms_tick = timer_running && (clk_div == CYCLES_PER_MS - 1);

    //=========================================================================
    // LFSR for stimulus generation (8-bit)
    //=========================================================================
    reg [7:0] lfsr;
    reg       lfsr_advance;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) lfsr <= 8'h5A;
        else if (lfsr_advance)
            lfsr <= {lfsr[6:0], lfsr[7] ^ lfsr[5] ^ lfsr[4] ^ lfsr[3]};
    end
    // Map LFSR to word, ink, and congruency
    wire [1:0] lfsr_word;
    wire [1:0] lfsr_ink;
    assign lfsr_word = lfsr[1:0];
    assign lfsr_ink  = lfsr[3:2];

    //=========================================================================
    // State register
    //=========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) state <= S_IDLE;
        else state <= next_state;
    end

    always @(*) begin
        next_state = state;
        case (state)
            S_IDLE: if (key_start) next_state = S_STIMULUS;
            S_STIMULUS: next_state = S_WAIT_RESP;
            S_WAIT_RESP:
                if (key_red || key_blue || key_green || key_yellow)
                    next_state = S_CHECK;
            S_CHECK: next_state = S_SHOW_RESULT;
            S_SHOW_RESULT:
                // hold 1.5 s counted from the answer, not an absolute 1500 ms
                if (ms_counter >= reaction_time + 16'd1500)
                    next_state = S_NEXT_TRIAL;
            S_NEXT_TRIAL:
                if (trial_idx == NUM_TRIALS - 1) next_state = S_REPORT;
                else next_state = S_STIMULUS;
            S_REPORT: if (key_start) next_state = S_IDLE;
            default: next_state = S_IDLE;
        endcase
    end

    //=========================================================================
    // Datapath
    //=========================================================================
    integer i;

    //-------------------------------------------------------------------------
    // 2-digit decimal split for a 0..20 counter (used by the report page)
    //-------------------------------------------------------------------------
    function [7:0] bcd2;
        input [4:0] v;
        reg [3:0] t, o;
        begin
            if (v >= 5'd20)      begin t = 4'd2; o = v - 5'd20; end
            else if (v >= 5'd10) begin t = 4'd1; o = v - 5'd10; end
            else                 begin t = 4'd0; o = v;         end
            bcd2 = {t, o};
        end
    endfunction

    //-------------------------------------------------------------------------
    // Average reaction time without a variable divider:
    //   avg = sum / n  ->  (sum * round(65536/n) + 32768) >> 16
    //   n is 1..20 (each trial is either congruent or incongruent)
    //-------------------------------------------------------------------------
    function [16:0] recip;
        input [4:0] n;
        begin
            case (n)
                5'd1:  recip = 17'd65536;
                5'd2:  recip = 17'd32768;
                5'd3:  recip = 17'd21845;
                5'd4:  recip = 17'd16384;
                5'd5:  recip = 17'd13107;
                5'd6:  recip = 17'd10923;
                5'd7:  recip = 17'd9362;
                5'd8:  recip = 17'd8192;
                5'd9:  recip = 17'd7282;
                5'd10: recip = 17'd6554;
                5'd11: recip = 17'd5958;
                5'd12: recip = 17'd5461;
                5'd13: recip = 17'd5041;
                5'd14: recip = 17'd4681;
                5'd15: recip = 17'd4369;
                5'd16: recip = 17'd4096;
                5'd17: recip = 17'd3855;
                5'd18: recip = 17'd3641;
                5'd19: recip = 17'd3449;
                default: recip = 17'd3277;   // n = 20
            endcase
        end
    endfunction

    function [39:0] div_scale;
        input [31:0] val;
        input [4:0]  n;
        begin
            div_scale = ({8'd0, val} * {23'd0, recip(n)} + 40'd32768) >> 16;
        end
    endfunction

    // Decimal renderers + average
    wire [19:0] rt_bcd;
    wire [19:0] avg_bcd;
    // Average over CORRECT trials only; wrong answers are excluded
    wire [15:0] avg_rt_all = (cnt_correct == 5'd0) ? 16'd0
                                                   : div_scale({16'd0, sum_rt_correct}, cnt_correct);

    // No correct answer at all -> the VGA shows the "eyes" message
    wire no_correct = (cnt_correct == 5'd0);
    reg  no_correct_r;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) no_correct_r <= 1'b0;
        else        no_correct_r <= no_correct;
    end

    // Pipeline register between the multiply and the BCD chain: both are long
    // combinational blocks and must not be cascaded inside one 20 ns cycle.
    reg [15:0] avg_rt_r;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) avg_rt_r <= 16'd0;
        else        avg_rt_r <= avg_rt_all;
    end

    bin_to_bcd u_rt_bcd  (.bin(reaction_time), .bcd(rt_bcd));
    bin_to_bcd u_avg_bcd (.bin(avg_rt_r),      .bcd(avg_bcd));
    assign avg_bcd_o = avg_bcd[11:0];
    assign cnt_bcd_o  = bcd2(cnt_correct);
    assign no_correct_o = no_correct;
    assign wrong_bcd_o  = bcd2(5'd20 - cnt_correct);

    // Report page alternates every 2 s between counts and average time
    reg [15:0] rep_ms;
    reg        rep_alt;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            led_red     <= 1'b0; led_blue  <= 1'b0;
            led_green   <= 1'b0; led_yellow <= 1'b0;
            trial_idx   <= 5'd0;
            word_color  <= RED;
            ink_color   <= RED;
            is_congruent <= 1'b0;
            timer_running <= 1'b0;
            ms_counter  <= 16'd0;
            reaction_time <= 16'd0;
            trial_done  <= 1'b0;
            test_complete <= 1'b0;
            lfsr_advance <= 1'b0;
            lcd_update  <= 1'b0;

            sum_rt_congruent   <= 16'd0;
            sum_rt_incongruent <= 16'd0;
            cnt_congruent      <= 5'd0;
            cnt_incongruent    <= 5'd0;
            cnt_correct        <= 5'd0;
            sum_rt_correct     <= 16'd0;
            avg_congruent      <= 16'd0;
            avg_incongruent    <= 16'd0;
            interference       <= 16'd0;

            for (i = 0; i < NUM_TRIALS; i = i + 1) begin
                rt_buffer[i]     <= 16'd0;
                correct_buffer[i]<= 1'b0;
                congru_buffer[i] <= 1'b0;
            end

            seg7_data   <= 32'd0;
            seg7_blank  <= 8'hFF;
            seg7_dp     <= 8'h00;
            rep_ms      <= 16'd0;
            rep_alt     <= 1'b0;
            lcd_line1   <= "Stroop Test     ";
            lcd_line2   <= "Press START     ";

        end else begin
            trial_done    <= 1'b0;
            test_complete <= 1'b0;
            lfsr_advance  <= 1'b0;
            lcd_update    <= 1'b0;

            case (state)
                S_IDLE: begin
                    led_red <= 1'b0; led_blue <= 1'b0;
                    led_green <= 1'b0; led_yellow <= 1'b0;
                    timer_running <= 1'b0;
                    ms_counter <= 16'd0;

                    // Reset stats
                    trial_idx <= 5'd0;
                    sum_rt_congruent   <= 16'd0;
                    sum_rt_incongruent <= 16'd0;
                    cnt_congruent      <= 5'd0;
                    cnt_incongruent    <= 5'd0;
                    cnt_correct        <= 5'd0;
            sum_rt_correct     <= 16'd0;

                    seg7_data  <= 32'hFFFF_FFFF;
                    seg7_blank <= 8'hFF;
                    lcd_line1  <= "Stroop Test     ";
                    lcd_line2  <= "Press KEY0=START";
                    lcd_update <= 1'b1;
                end

                S_STIMULUS: begin
                    // Generate stimulus from LFSR
                    word_color  <= lfsr_word;
                    ink_color   <= lfsr_ink;
                    is_congruent <= (lfsr_word == lfsr_ink);
                    lfsr_advance <= 1'b1;
                    seg7_dp      <= 8'h00;

                    // Light the INK colour LED
                    led_red    <= (lfsr_ink == RED);
                    led_blue   <= (lfsr_ink == BLUE);
                    led_green  <= (lfsr_ink == GREEN);
                    led_yellow <= (lfsr_ink == YELLOW);

                    // Start timer
                    timer_running <= 1'b1;
                    ms_counter <= 16'd0;

                    // Show stimulus on LCD
                    lcd_update <= 1'b1;
                    case (lfsr_word)
                        RED:    lcd_line1 <= "WORD: RED       ";
                        BLUE:   lcd_line1 <= "WORD: BLUE      ";
                        GREEN:  lcd_line1 <= "WORD: GREEN     ";
                        YELLOW: lcd_line1 <= "WORD: YELLOW    ";
                    endcase
                    case (lfsr_ink)
                        RED:    lcd_line2 <= "INK : RED       ";
                        BLUE:   lcd_line2 <= "INK : BLUE      ";
                        GREEN:  lcd_line2 <= "INK : GREEN     ";
                        YELLOW: lcd_line2 <= "INK : YELLOW    ";
                    endcase

                    seg7_data  <= {24'h0, 4'h0, trial_idx[3:0] + 4'd1};
                    seg7_blank <= 8'hFC;
                end

                S_WAIT_RESP: begin
                    if (ms_tick) ms_counter <= ms_counter + 16'd1;
                    // Latch the answer HERE: press_pulse is only one clock wide,
                    // so S_CHECK (one cycle later) can no longer see it.
                    if (key_red)         key_latch <= RED;
                    else if (key_blue)   key_latch <= BLUE;
                    else if (key_green)  key_latch <= GREEN;
                    else if (key_yellow) key_latch <= YELLOW;
                end

                S_CHECK: begin : check_blk
                    // Block-local scratch (declarations must precede statements)
                    reg [1:0] user_answer;

                    timer_running <= 1'b0;
                    reaction_time <= ms_counter;

                    // Determine which key was pressed (latched one cycle earlier)
                    user_answer = key_latch;

                    // Store results
                    rt_buffer[trial_idx]      <= ms_counter;
                    correct_buffer[trial_idx] <= (user_answer == ink_color);
                    congru_buffer[trial_idx]  <= is_congruent;

                    if (user_answer == ink_color) begin
                        cnt_correct     <= cnt_correct + 5'd1;
                        sum_rt_correct  <= sum_rt_correct + ms_counter;
                    end

                    if (is_congruent) begin
                        sum_rt_congruent <= sum_rt_congruent + ms_counter;
                        cnt_congruent    <= cnt_congruent + 5'd1;
                    end else begin
                        sum_rt_incongruent <= sum_rt_incongruent + ms_counter;
                        cnt_incongruent    <= cnt_incongruent + 5'd1;
                    end

                    // Show correct/wrong
                    if (user_answer == ink_color) begin
                        seg7_data  <= {16'h0000, 4'hC, 4'h0, 4'h5, 4'hE}; // "C OrE" ??"CorE"
                        seg7_blank <= 8'h00;
                    end else begin
                        seg7_data  <= {16'h0000, 4'hE, 4'h5, 4'h5, 4'h5}; // "Err"
                        seg7_blank <= 8'hF0;
                    end
                end

                S_SHOW_RESULT: begin
                    led_red <= 1'b0; led_blue <= 1'b0;
                    led_green <= 1'b0; led_yellow <= 1'b0;
                    // timer_running was cleared in S_CHECK: without re-enabling it
                    // ms_tick never fires and the FSM hangs here after a fast answer
                    timer_running <= 1'b1;
                    if (ms_tick) ms_counter <= ms_counter + 16'd1;
                    // Reaction time in DECIMAL (was raw hex digits -> letters showed up)
                    seg7_data  <= {20'h00000, rt_bcd[11:8], rt_bcd[7:4], rt_bcd[3:0]};
                    seg7_blank <= 8'hF8;   // only HEX2..HEX0 visible
                end

                S_NEXT_TRIAL: begin
                    ms_counter <= 16'd0;
                    rep_ms     <= 16'd0;
                    rep_alt    <= 1'b0;
                    if (trial_idx < NUM_TRIALS - 1)
                        trial_idx <= trial_idx + 5'd1;
                end

                S_REPORT: begin
                    test_complete <= 1'b1;
                    avg_congruent   <= 16'd0;
                    avg_incongruent <= 16'd0;
                    interference    <= 16'd0;

                    lcd_line1  <= "Acc:   %  Int:  ";
                    lcd_line2  <= "Cong:___ InC:___";
                    lcd_update <= 1'b1;

                    // Alternate every 2 s:
                    //   page A  ->  <correct>.<congruent>.<incongruent>  (2-digit groups)
                    //   page B  ->  A<avg ms>  (average reaction time)
                    timer_running <= 1'b1;
                    if (ms_tick) begin
                        if (rep_ms >= 16'd2000) begin
                            rep_ms  <= 16'd0;
                            rep_alt <= ~rep_alt;
                        end else begin
                            rep_ms <= rep_ms + 16'd1;
                        end
                    end

                    if (rep_alt) begin
                        seg7_data  <= {16'h0000, 4'hA,
                                       avg_bcd[11:8], avg_bcd[7:4], avg_bcd[3:0]};
                        seg7_blank <= 8'hF0;
                        seg7_dp    <= 8'h00;
                    end else begin
                        seg7_data  <= {8'h00,
                                       bcd2(cnt_correct),
                                       bcd2(cnt_congruent),
                                       bcd2(cnt_incongruent)};
                        seg7_blank <= 8'hC0;
                        seg7_dp    <= 8'b0001_0100;
                    end
                end

                default: ;
            endcase
        end
    end

endmodule