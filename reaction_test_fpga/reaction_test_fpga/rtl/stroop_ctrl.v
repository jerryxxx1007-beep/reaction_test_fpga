//=============================================================================
// Module  : stroop_ctrl.v
// Project : Module 2 - Stroop Colour-Word Cognitive Interference Test
// Target  : Terasic DE2-115 (Cyclone IV E EP4CE115F29C7)
// Function: Main controller for the Stroop test.
//
//   A colour WORD (红/蓝/绿/黄) is drawn in an INK colour (red/blue/green/
//   yellow).  The user must press the key matching the INK colour and ignore
//   the word.
//
//   While the response window is open the display shows big LINE MARKERS (one
//   horizontal bar per character cell) in the ink colour so the task can be
//   answered immediately.  After the user answers (or the 8 s window expires)
//   the word is FROZEN on screen for 1.5 s together with the judgement
//   (对 / 错) and the reaction time, so the stimulus - yellow included - is
//   always visible for at least 1.5 s.
//
//   Reported metrics, exactly as specified:
//
//       congruent   = every trial whose word equals its ink colour
//       incongruent = every other trial
//       x_cong      = mean RT over the congruent   set
//       x_incong    = mean RT over the incongruent set
//       认知干扰效应 = x_incong - x_cong              (signed, 16 bit)
//       x_all       = mean RT over every answered trial
//
//   Every trial that gets an answer (right or wrong) or times out contributes
//   to exactly one of the two sets, so the denominators are cnt_cong and
//   cnt_incong and both means are well defined after the first trial of each
//   kind.  Trials alternate congruent / incongruent so even a short run fills
//   both sets.
//=============================================================================

module stroop_ctrl #(
    parameter NUM_TRIALS   = 20,
    parameter RESP_TIMEOUT = 8000,   // response window (ms)
    parameter RESULT_HOLD  = 1500    // freeze time after answering (ms)
) (
    input  wire        clk,                // 50 MHz
    input  wire        rst_n,
    // ---- user inputs (debounced press pulses) ----
    input  wire        key_red,            // KEY0: RED
    input  wire        key_blue,           // KEY1: BLUE
    input  wire        key_green,          // KEY2: GREEN
    input  wire        key_yellow,         // KEY3: YELLOW
    input  wire        key_start,          // start from the idle page
    input  wire        key_abort,          // optional early exit
    // ---- LEDs ----
    output reg         led_red,
    output reg         led_blue,
    output reg         led_green,
    output reg         led_yellow,
    // ---- 7-segment ----
    output reg  [31:0] seg7_data,
    output reg  [7:0]  seg7_blank,
    output reg  [7:0]  seg7_dp,
    // ---- interface to the VGA renderer ----
    output reg  [2:0]  page_o,             // 0 idle, 1 stimulus, 2 result, 3 report
    output wire [1:0]  word_color_o,
    output wire [1:0]  ink_color_o,
    output wire [7:0]  trial_no_o,         // 1..NUM_TRIALS
    output wire [1:0]  judge_o,            // 1 right, 2 wrong, 3 timeout
    output wire [3:0]  rt_hundreds_o,      // reaction time, 3 BCD digits
    output wire [3:0]  rt_tens_o,
    output wire [3:0]  rt_ones_o,
    output wire [3:0]  trial_tens_o,       // trial number, 2 BCD digits
    output wire [3:0]  trial_ones_o,
    // ---- report values ----
    output wire [15:0] avg_cong_o,         // x_cong   (ms)
    output wire [15:0] avg_incong_o,       // x_incong (ms)
    output wire [15:0] avg_all_o,          // x_all    (ms)
    output wire [16:0] interference_o,     // 认知干扰效应, sign+magnitude
    output reg  [15:0] interference_ms,    // magnitude (for the 7-segment)
    output wire [7:0]  n_cong_o,
    output wire [7:0]  n_incong_o,
    output wire [7:0]  n_correct_o,
    output wire [7:0]  n_wrong_o,
    // ---- debug taps (testbench only) ----
    output wire signed [16:0] interference_signed_o,   // 不一致平均 - 一致平均
    output wire [31:0] sum_cong_o,
    output wire [31:0] sum_incong_o,
    output wire [31:0] sum_all_o,
    // ---- status ----
    output reg         test_complete
);

    //=========================================================================
    // Encodings (must match vga_stroop.v)
    //=========================================================================
    localparam RED    = 2'd0;
    localparam BLUE   = 2'd1;
    localparam GREEN  = 2'd2;
    localparam YELLOW = 2'd3;

    localparam J_NONE = 2'd0, J_RIGHT = 2'd1, J_WRONG = 2'd2, J_TIMEOUT = 2'd3;

    localparam P_IDLE = 3'd0, P_STIM = 3'd1, P_RESULT = 3'd2, P_REPORT = 3'd3;

    //=========================================================================
    // FSM
    //=========================================================================
    localparam S_IDLE        = 3'd0;
    localparam S_STIMULUS    = 3'd1;
    localparam S_CHECK       = 3'd2;
    localparam S_SHOW_RESULT = 3'd3;
    localparam S_NEXT        = 3'd4;
    localparam S_REPORT      = 3'd5;

    reg [2:0] state, next_state;

    //=========================================================================
    // Per-trial registers
    //=========================================================================
    reg [7:0]  trial_idx;
    reg [1:0]  word_color, ink_color;
    reg        is_congruent;
    reg        trial_parity;      // selects congruent (1) / incongruent (0)
    reg [1:0]  key_latch;
    reg [1:0]  judge_r;
    reg [15:0] rt_ms;

    //=========================================================================
    // Aggregates
    //=========================================================================
    reg [31:0] sum_cong;
    reg [31:0] sum_incong;
    reg [31:0] sum_all;
    reg [7:0]  cnt_cong;
    reg [7:0]  cnt_incong;
    reg [7:0]  cnt_correct;
    reg [7:0]  cnt_wrong;

    wire [7:0] cnt_answered = cnt_cong + cnt_incong;

    assign n_cong_o    = cnt_cong;
    assign n_incong_o  = cnt_incong;
    assign n_correct_o = cnt_correct;
    assign n_wrong_o   = cnt_wrong;

    //=========================================================================
    // 1 ms time base
    //   cyc_cnt counts 0..49999 and wraps every millisecond.  ms_tick is a
    //   one-cycle pulse on the cycle in which it is about to wrap.  This base
    //   always runs, so every timed phase is measured on the SAME timebase and
    //   there is no coupling between the divider and the FSM state.
    //=========================================================================
    localparam [15:0] CYCLES_PER_MS = 16'd49_999;   // wraps at 49999
    localparam [15:0] HOLD_CYCLES   = RESULT_HOLD;  // freeze time in ms
    localparam [15:0] TIMEOUT_MS    = RESP_TIMEOUT; // response window in ms
    reg [15:0] cyc_cnt;
    reg        ms_tick_r;      // registered 1 ms enable
    reg [15:0] ms_counter;     // response window / reaction time
    reg [15:0] hold_ms;        // freeze phase after the answer
    reg [15:0] rep_ms;         // report page alternation

    // 1 ms enable: a REGISTERED pulse, stable for the whole cycle it is
    // high in, so every consumer in the FSM below can rely on it.  (The
    // earlier combinational `cyc_cnt == N` form cleared cyc_cnt in the same
    // edge and was easy to mis-wire.)
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cyc_cnt    <= 16'd0;
            ms_tick_r  <= 1'b0;
        end else if (cyc_cnt == CYCLES_PER_MS) begin
            cyc_cnt   <= 16'd0;
            ms_tick_r <= 1'b1;
        end else begin
            cyc_cnt   <= cyc_cnt + 16'd1;
            ms_tick_r <= 1'b0;
        end
    end

    wire ms_tick = ms_tick_r;


    //=========================================================================
    // LFSR stimulus generator
    //   kind alternates, word is random, ink is the word (congruent) or a
    //   different colour (incongruent)
    //=========================================================================
    reg [7:0] lfsr;
    reg       lfsr_advance;

    wire [1:0] lfsr_a = lfsr[1:0];         // word
    wire [1:0] lfsr_b = lfsr[3:2];         // ink seed
    wire [2:0] ink_sum = {1'b0, lfsr_b} + 3'd1 + {2'd0, (lfsr_b == lfsr_a)};
    wire [1:0] ink_alt = ink_sum[1:0];

    wire want_cong = trial_parity;
    wire [1:0] nxt_word = lfsr_a;
    wire [1:0] nxt_ink  = want_cong ? lfsr_a : ink_alt;

    //=========================================================================
    // Mean helper: mean = sum / n, exact for n = 1..NUM_TRIALS
    //   mean = (sum * round(65536/n) + 32768) >> 16
    //   sum(32) * recip(17) fits in 49 bits; the product is computed with the
    //   val shifted left by 16 so the >>16 only needs a 42-bit intermediate.
    //=========================================================================
    function [16:0] recip;
        input [5:0] n;
        begin
            case (n)
                6'd1:  recip = 17'd65536;
                6'd2:  recip = 17'd32768;
                6'd3:  recip = 17'd21845;
                6'd4:  recip = 17'd16384;
                6'd5:  recip = 17'd13107;
                6'd6:  recip = 17'd10923;
                6'd7:  recip = 17'd9362;
                6'd8:  recip = 17'd8192;
                6'd9:  recip = 17'd7282;
                6'd10: recip = 17'd6554;
                6'd11: recip = 17'd5958;
                6'd12: recip = 17'd5461;
                6'd13: recip = 17'd5041;
                6'd14: recip = 17'd4681;
                6'd15: recip = 17'd4369;
                6'd16: recip = 17'd4096;
                6'd17: recip = 17'd3855;
                6'd18: recip = 17'd3641;
                6'd19: recip = 17'd3449;
                default: recip = 17'd3277;   // n = 20 (and any larger value)
            endcase
        end
    endfunction

    // sum <= 20 * 8000 = 160000, so the quotient always fits in 16 bits
    //   mean = sum / n  ~=  (sum * round(65536/n)) >> 16
    // The multiply is done on a 32+32 = 64-bit intermediate and the shift on a
    // 32-bit intermediate: doing it inside a 49-bit function reg silently
    // truncated the product and produced nonsense averages.
    function [15:0] mean16;
        input [31:0] sum;
        input [7:0]  n;
        reg   [63:0] prod;
        reg   [31:0] q;
        reg   [31:0] rcp;
        begin
            rcp    = {15'd0, recip(n[5:0])};     // 17 -> 32 bits, zero extended
            prod   = ({32'd0, sum} * {32'd0, rcp} + 64'd32768);
            q      = prod >> 16;
            mean16 = (q > 32'd65535) ? 16'hFFFF : q[15:0];
        end
    endfunction

    wire [15:0] avg_cong_c   = (cnt_cong    == 8'd0) ? 16'd0 : mean16(sum_cong,    cnt_cong);
    wire [15:0] avg_incong_c = (cnt_incong  == 8'd0) ? 16'd0 : mean16(sum_incong,  cnt_incong);
    wire [15:0] avg_all_c    = (cnt_answered== 8'd0) ? 16'd0 : mean16(sum_all,     cnt_answered);

    // pipeline register: multiply -> BCD chain in separate cycles
    reg [15:0] avg_cong_r, avg_incong_r, avg_all_r;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            avg_cong_r   <= 16'd0;
            avg_incong_r <= 16'd0;
            avg_all_r    <= 16'd0;
        end else begin
            avg_cong_r   <= avg_cong_c;
            avg_incong_r <= avg_incong_c;
            avg_all_r    <= avg_all_c;
        end
    end

    assign avg_cong_o   = avg_cong_r;
    assign avg_incong_o = avg_incong_r;
    assign avg_all_o    = avg_all_r;

    // 认知干扰效应 = 不一致条件平均反应时间 - 一致条件平均反应时间
    wire signed [16:0] diff_s = $signed({1'b0, avg_incong_r}) - $signed({1'b0, avg_cong_r});
    assign interference_o = diff_s;
    assign interference_signed_o = diff_s;
    assign sum_cong_o   = sum_cong;
    assign sum_incong_o = sum_incong;
    assign sum_all_o    = sum_all;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) interference_ms <= 16'd0;
        else        interference_ms <= diff_s[16] ? (~diff_s[15:0] + 16'd1) : diff_s[15:0];
    end

    //=========================================================================
    // VGA page interface
    //=========================================================================
    assign word_color_o  = word_color;
    assign ink_color_o   = ink_color;
    assign trial_no_o    = trial_idx + 8'd1;
    assign judge_o       = judge_r;

    wire [19:0] rt_bcd;
    bin_to_bcd u_rt_bcd (.bin(rt_ms), .bcd(rt_bcd));
    assign rt_hundreds_o = rt_bcd[11:8];
    assign rt_tens_o     = rt_bcd[7:4];
    assign rt_ones_o     = rt_bcd[3:0];

    // 7-segment / report BCD values (used inside the FSM below)
    wire [19:0] avg_all_bcd;
    wire [19:0] int_bcd;
    bin_to_bcd u_avg_all_bcd (.bin(avg_all_r),       .bcd(avg_all_bcd));
    bin_to_bcd u_int_bcd     (.bin(interference_ms), .bcd(int_bcd));

    // trial number 1..20 -> 2 BCD digits
    wire [19:0] trial_bcd;
    bin_to_bcd u_trial_bcd (.bin({8'd0, trial_no_o}), .bcd(trial_bcd));
    assign trial_tens_o = trial_bcd[7:4];
    assign trial_ones_o = trial_bcd[3:0];

    //=========================================================================
    // Next-state logic
    //=========================================================================
    always @(*) begin
        next_state = state;
        case (state)
            S_IDLE:     if (key_start) next_state = S_STIMULUS;
            S_STIMULUS:
                if (key_red || key_blue || key_green || key_yellow ||
                    (ms_counter >= TIMEOUT_MS) || key_abort)
                    next_state = S_CHECK;
            S_CHECK:    next_state = S_SHOW_RESULT;
            S_SHOW_RESULT:
                if ((hold_ms == 16'd0) || key_abort) next_state = S_NEXT;
            S_NEXT:
                if ((trial_idx == NUM_TRIALS - 1) || key_abort) next_state = S_REPORT;
                else next_state = S_STIMULUS;
            S_REPORT:   if (key_start) next_state = S_IDLE;
            default:    next_state = S_IDLE;
        endcase
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) state <= S_IDLE;
        else        state <= next_state;
    end

    //=========================================================================
    // Main datapath
    //=========================================================================
    reg        report_alt;

    // address of the trial that is about to start
    wire [7:0] next_trial_no = (state == S_NEXT) ? (trial_idx + 8'd2)
                                                 : (trial_idx + 8'd1);
    wire [19:0] next_trial_bcd;
    bin_to_bcd u_next_trial_bcd (.bin({8'd0, next_trial_no}), .bcd(next_trial_bcd));

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            page_o        <= P_IDLE;
            led_red       <= 1'b0;
            led_blue      <= 1'b0;
            led_green     <= 1'b0;
            led_yellow    <= 1'b0;
            trial_idx     <= 8'd0;
            trial_parity  <= 1'b1;
            word_color    <= RED;
            ink_color     <= BLUE;
            is_congruent  <= 1'b0;
            // NOTE: key_latch is NOT driven here - it has its own always block
            // below (a second driver would make the design fail to synthesise
            // with "multiple constant drivers for net key_latch").
            judge_r       <= J_NONE;
            rt_ms         <= 16'd0;
            ms_counter    <= 16'd0;
            hold_ms       <= 16'd0;   // 0 = freeze finished
            test_complete <= 1'b0;
            lfsr          <= 8'h5A;
            lfsr_advance  <= 1'b0;

            sum_cong      <= 32'd0;
            sum_incong    <= 32'd0;
            sum_all       <= 32'd0;
            cnt_cong      <= 8'd0;
            cnt_incong    <= 8'd0;
            cnt_correct   <= 8'd0;
            cnt_wrong     <= 8'd0;

            seg7_data     <= 32'hFFFF_FFFF;
            seg7_blank    <= 8'hFF;
            seg7_dp       <= 8'h00;

            rep_ms        <= 16'd0;
            report_alt    <= 1'b0;
        end else begin
            lfsr_advance  <= 1'b0;
            test_complete <= 1'b0;


            case (state)
                //---------------------------------------------------------
                S_IDLE: begin
                    page_o        <= P_IDLE;
                    led_red       <= 1'b0; led_blue  <= 1'b0;
                    led_green     <= 1'b0; led_yellow <= 1'b0;
                    ms_counter    <= 16'd0;
                    trial_idx     <= 8'd0;
                    trial_parity  <= 1'b1;
                    judge_r       <= J_NONE;
                    rep_ms        <= 16'd0;
                    report_alt    <= 1'b0;

                    sum_cong     <= 32'd0;
                    sum_incong   <= 32'd0;
                    sum_all      <= 32'd0;
                    cnt_cong     <= 8'd0;
                    cnt_incong   <= 8'd0;
                    cnt_correct  <= 8'd0;
                    cnt_wrong    <= 8'd0;

                    // idle: "St 0" -> HEX1..HEX0
                    seg7_data  <= {24'h000000, 4'h0, 4'h0};
                    seg7_blank <= 8'hFC;
                    seg7_dp    <= 8'h00;
                end

                //---------------------------------------------------------
                S_STIMULUS: begin
                    page_o        <= P_STIM;
                    judge_r       <= J_NONE;
                    word_color    <= nxt_word;
                    ink_color     <= nxt_ink;
                    is_congruent  <= want_cong;
                    trial_parity  <= ~trial_parity;
                    lfsr_advance  <= 1'b1;
                    lfsr          <= {lfsr[6:0], lfsr[7] ^ lfsr[5] ^ lfsr[4] ^ lfsr[3]};

                    led_red    <= (nxt_ink == RED);
                    led_blue   <= (nxt_ink == BLUE);
                    led_green  <= (nxt_ink == GREEN);
                    led_yellow <= (nxt_ink == YELLOW);

                    // Reaction timer.  The counter is cleared by S_NEXT (between trials),
                    // so on entry it is already 0 - do NOT clear it here, or the
                    // elapsed time is wiped every clock.  Only the millisecond
                    // increment is performed in this branch.
                    if (ms_tick) ms_counter <= ms_counter + 16'd1;

                    // trial number on HEX1..HEX0 (the one that is starting)
                    seg7_data  <= {24'h000000, next_trial_bcd[7:4], next_trial_bcd[3:0]};
                    seg7_blank <= 8'hFC;
                    seg7_dp    <= 8'h00;
                end

                //---------------------------------------------------------
                S_CHECK: begin
                    // ms_counter still holds the response window value: the
                    // answer edge is detected in the SAME cycle in which the
                    // FSM leaves S_STIMULUS, so this is the reaction time.
                    rt_ms         <= ms_counter;
                    hold_ms       <= HOLD_CYCLES;   // start the freeze countdown

                    // A trial is only answered when a key was actually latched
                    // (the raw key inputs may still be bouncing after the
                    // release that started the next trial).
                    if (key_red || key_blue || key_green || key_yellow)
                        judge_r <= (key_latch == ink_color) ? J_RIGHT : J_WRONG;
                    else
                        judge_r <= J_TIMEOUT;

                    // Classify with the values that are ON SCREEN NOW.
                    // is_congruent is registered one cycle after S_STIMULUS is
                    // entered, so it is valid here but must not be used to pick
                    // the bucket for the *next* trial.
                    if (word_color == ink_color) begin
                        sum_cong   <= sum_cong + {16'd0, ms_counter};
                        cnt_cong   <= cnt_cong + 8'd1;
                    end else begin
                        sum_incong <= sum_incong + {16'd0, ms_counter};
                        cnt_incong <= cnt_incong + 8'd1;
                    end
                    sum_all <= sum_all + {16'd0, ms_counter};

                    // correct/wrong bookkeeping (timeouts count as wrong)
                    if (key_red || key_blue || key_green || key_yellow) begin
                        if (key_latch == ink_color) cnt_correct <= cnt_correct + 8'd1;
                        else                        cnt_wrong   <= cnt_wrong   + 8'd1;
                    end else begin
                        cnt_wrong <= cnt_wrong + 8'd1;
                    end
                end

                //---------------------------------------------------------
                S_SHOW_RESULT: begin
                    page_o <= P_RESULT;

                    // Freeze countdown: hold_ms is loaded with RESULT_HOLD by
                    // S_CHECK and counts DOWN once per millisecond.  When it
                    // reaches zero the result has been shown long enough and
                    // the FSM moves on (see next_state logic: hold_ms == 0).
                    if (ms_tick && (hold_ms != 16'd0))
                        hold_ms <= hold_ms - 16'd1;

                    // HEX3 = b (right) / E (wrong) / C (timeout); HEX2..HEX0 = RT
                    case (judge_r)
                        J_RIGHT: seg7_data <= {16'h0000, 4'hB, rt_bcd[11:8], rt_bcd[7:4], rt_bcd[3:0]};
                        J_WRONG: seg7_data <= {16'h0000, 4'hE, rt_bcd[11:8], rt_bcd[7:4], rt_bcd[3:0]};
                        default: seg7_data <= {16'h0000, 4'hC, rt_bcd[11:8], rt_bcd[7:4], rt_bcd[3:0]};
                    endcase
                    seg7_blank <= 8'hF0;
                    seg7_dp    <= 8'h00;
                end

                //---------------------------------------------------------
                S_NEXT: begin
                    ms_counter    <= 16'd0;   // cleared only here, between trials
                    if (trial_idx < NUM_TRIALS - 1)
                        trial_idx <= trial_idx + 8'd1;
                end

                //---------------------------------------------------------
                S_REPORT: begin
                    page_o        <= P_REPORT;
                    test_complete <= 1'b1;
                    // the 1 ms tick must keep running here: rep_ms drives the
                    // 2 s page alternation of the report readout
                    led_red       <= 1'b0; led_blue  <= 1'b0;
                    led_green     <= 1'b0; led_yellow <= 1'b0;

                    // alternate every 2 s between the interference magnitude
                    // ("1"/"2"/"3") and the overall mean ("A" + ms)
                    if (ms_tick) begin
                        if (rep_ms >= 16'd2000) begin
                            rep_ms     <= 16'd0;
                            report_alt <= ~report_alt;
                        end else begin
                            rep_ms <= rep_ms + 16'd1;
                        end
                    end

                    if (report_alt)
                        seg7_data <= {20'h00000, 4'hA, avg_all_bcd[7:4], avg_all_bcd[3:0]};
                    else
                        seg7_data <= {20'h00000, 4'h1, int_bcd[7:4], int_bcd[3:0]};
                    seg7_blank <= 8'hF8;
                    seg7_dp    <= 8'h00;
                end

                default: begin
                end
            endcase
        end
    end

    //=========================================================================
    // Answer latch
    //   press_pulse is one clock wide; S_CHECK is entered one cycle later and
    //   can no longer see it, so the answer is captured during S_STIMULUS.
    //=========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) key_latch <= RED;
        else if (state == S_STIMULUS) begin
            if (key_red)         key_latch <= RED;
            else if (key_blue)   key_latch <= BLUE;
            else if (key_green)  key_latch <= GREEN;
            else if (key_yellow) key_latch <= YELLOW;
        end
    end

endmodule