// 20 trials. Each pair contains both conditions in random order.
// Means include errors and timeouts (8000 ms). Display signed incongruent - congruent.
module stroop_ctrl #(
    parameter NUM_TRIALS   = 20,
    parameter RESP_TIMEOUT = 8000,   // response window (ms)
    parameter RESULT_HOLD  = 1500    // freeze time after answering (ms)
) (
    input  wire        clk,                // 50 MHz
    input  wire        rst_n, frame_tick,
    output wire [15:0] elapsed,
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
    output wire [15:0] rt_ms_o,
    output wire [3:0]  rt_hundreds_o,      // reaction time, 3 BCD digits
    output wire [3:0]  rt_tens_o,
    output wire [3:0]  rt_ones_o,
    output wire [3:0]  trial_tens_o,       // trial number, 2 BCD digits
    output wire [3:0]  trial_ones_o,
    // ---- report values ----
    output wire [15:0] avg_cong_o,         // x_cong   (ms)
    output wire [15:0] avg_incong_o,       // x_incong (ms)
    output wire [15:0] avg_all_o,          // x_all    (ms)
    output wire [16:0] interference_o,     // 认知干扰效应, two's complement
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

    localparam S_ARM = 3'd6;
    reg [2:0] state, next_state;

    //=========================================================================
    // Per-trial registers
    //=========================================================================
    reg [7:0]  trial_idx;
    reg [1:0]  word_color, ink_color;
    reg pair_first;


    reg [1:0]  key_latch;
    reg answered;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) answered <= 1'b0;
        else answered <= (state == S_STIMULUS) &&
                         (key_red || key_blue || key_green || key_yellow);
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
    //   resets in S_ARM then runs, so every timed phase is measured on the SAME timebase and
    //   there is no coupling between the divider and the FSM state.
    //=========================================================================
    localparam [15:0] CYCLES_PER_MS = 16'd49_999;   // wraps at 49999
    localparam [15:0] HOLD_CYCLES   = RESULT_HOLD;  // freeze time in ms
    localparam [15:0] TIMEOUT_MS    = RESP_TIMEOUT; // response window in ms
    reg [15:0] cyc_cnt;
    reg        ms_tick_r;      // registered 1 ms enable
    reg [15:0] ms_counter;     // response window / reaction time
    reg [15:0] hold_ms;        // freeze phase after the answer
    assign elapsed = ms_counter;

    // 1 ms enable: a REGISTERED pulse, stable for the whole cycle it is
    // high in, so every consumer in the FSM below can rely on it.  (The
    // earlier combinational `cyc_cnt == N` form cleared cyc_cnt in the same
    // edge and was easy to mis-wire.)
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cyc_cnt    <= 16'd0;
            ms_tick_r  <= 1'b0;
        end else if (state==S_ARM) begin cyc_cnt<=0; ms_tick_r<=0; end else if (cyc_cnt == CYCLES_PER_MS) begin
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
    // Free running while waiting so the user start time changes the sequence.
    reg [15:0] lfsr;
    wire want_cong = trial_idx[0] ? ~pair_first : lfsr[8];
    wire [1:0] nxt_word = lfsr[1:0];
    wire [1:0] offset = lfsr[3:2]==0 ? 2'd1 : lfsr[3:2];
    wire [1:0] nxt_ink = want_cong ? nxt_word : nxt_word + offset;

    //=========================================================================
    // Round half up for n=1..20. Bias numerator before reciprocal multiplication.
    // Upward reciprocal error < 160011/2^24, smaller than 1/20.
    function [15:0] mean16;
        input [31:0] sum;
        input [7:0] count;
        reg [24:0] mul;
        reg [42:0] prod;
        begin
            case(count)
                1: mul=25'd16777216;
                2: mul=25'd8388608;
                3: mul=25'd5592406;
                4: mul=25'd4194304;
                5: mul=25'd3355444;
                6: mul=25'd2796203;
                7: mul=25'd2396746;
                8: mul=25'd2097152;
                9: mul=25'd1864136;
                10: mul=25'd1677722;
                11: mul=25'd1525202;
                12: mul=25'd1398102;
                13: mul=25'd1290556;
                14: mul=25'd1198373;
                15: mul=25'd1118482;
                16: mul=25'd1048576;
                17: mul=25'd986896;
                18: mul=25'd932068;
                19: mul=25'd883012;
                20: mul=25'd838861;
                default: mul=0;
            endcase
            prod=(sum[17:0]+{11'd0,count[7:1]})*mul;
            mean16=prod[39:24];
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
    assign rt_ms_o = rt_ms;
    assign rt_hundreds_o = rt_bcd[11:8];
    assign rt_tens_o     = rt_bcd[7:4];
    assign rt_ones_o     = rt_bcd[3:0];

    // 7-segment / report BCD values (used inside the FSM below)
    wire [19:0] avg_all_bcd;

    bin_to_bcd u_avg_all_bcd (.bin(avg_all_r),       .bcd(avg_all_bcd));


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
            S_IDLE:     if (key_start) next_state = S_ARM;
            S_ARM:      if (frame_tick) next_state = S_STIMULUS;
            S_STIMULUS:
                if (key_red || key_blue || key_green || key_yellow ||
                    (ms_counter >= TIMEOUT_MS) || key_abort)
                    next_state = S_CHECK;
            S_CHECK:    next_state = S_SHOW_RESULT;
            S_SHOW_RESULT:
                if ((hold_ms == 16'd0) || key_abort) next_state = S_NEXT;
            S_NEXT:
                if ((trial_idx == NUM_TRIALS - 1) || key_abort) next_state = S_REPORT;
                else next_state = S_ARM;
            S_REPORT:   if (key_start) next_state = S_ARM;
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
    wire [19:0] score_bcd;
    bin_to_bcd score(.bin({8'd0,cnt_correct}),.bcd(score_bcd));

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            page_o        <= P_IDLE;
            led_red       <= 1'b0;
            led_blue      <= 1'b0;
            led_green     <= 1'b0;
            led_yellow    <= 1'b0;
            trial_idx     <= 8'd0;
            pair_first <= 0;
            word_color <= RED;
            ink_color <= BLUE;
            judge_r       <= J_NONE;
            rt_ms         <= 16'd0;
            ms_counter    <= 16'd0;
            hold_ms       <= 16'd0;   // 0 = freeze finished
            test_complete <= 1'b0;
            lfsr <= 16'h5A37;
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

        end else begin
            lfsr <= {lfsr[14:0],lfsr[15]^lfsr[13]^lfsr[12]^lfsr[10]};
            test_complete <= 0;
            if ((state==S_IDLE || state==S_REPORT) && key_start) begin
                trial_idx<=0;
                sum_cong<=0; sum_incong<=0; sum_all<=0;
                cnt_cong<=0; cnt_incong<=0; cnt_correct<=0; cnt_wrong<=0;
            end
            case (state)
                //---------------------------------------------------------
                S_IDLE: begin
                    seg7_data<=0; seg7_blank<=8'hFC;
                end
                S_ARM: if (frame_tick) begin
                    page_o <= P_STIM;
                    judge_r <= J_NONE;
                    ms_counter <= 0;
                    word_color <= nxt_word;
                    ink_color <= nxt_ink;
                    if (!trial_idx[0]) pair_first <= want_cong;
                    led_red<=0; led_blue<=0; led_green<=0; led_yellow<=0;
                end
                S_STIMULUS: begin
                    if (ms_tick) ms_counter <= ms_counter + 16'd1;

                    // trial number on HEX1..HEX0 (the one that is starting)
                    seg7_data  <= {24'h000000, trial_bcd[7:4], trial_bcd[3:0]};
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
                    if (answered)
                        judge_r <= (key_latch == ink_color) ? J_RIGHT : J_WRONG;
                    else
                        judge_r <= J_TIMEOUT;

                    // Reveal the answer only after judgement.
                    led_red<=ink_color==RED; led_blue<=ink_color==BLUE;
                    led_green<=ink_color==GREEN; led_yellow<=ink_color==YELLOW;
                    if (word_color == ink_color) begin
                        sum_cong   <= sum_cong + {16'd0, ms_counter};
                        cnt_cong   <= cnt_cong + 8'd1;
                    end else begin
                        sum_incong <= sum_incong + {16'd0, ms_counter};
                        cnt_incong <= cnt_incong + 8'd1;
                    end
                    sum_all <= sum_all + {16'd0, ms_counter};

                    // correct/wrong bookkeeping (timeouts count as wrong)
                    if (answered) begin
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

                    seg7_data <= {trial_bcd[7:0],4'h0,
                        judge_r==J_RIGHT ? 4'hB : judge_r==J_WRONG ? 4'hE : 4'hC,rt_bcd[15:0]};
                    seg7_blank <= 8'h20;
                end
                S_NEXT: begin
                    if (trial_idx < NUM_TRIALS-1) trial_idx <= trial_idx+8'd1;
                end
                S_REPORT: begin
                    page_o<=P_REPORT; test_complete<=1;
                    led_red<=0;led_blue<=0;led_green<=0;led_yellow<=0;
                    seg7_data<={score_bcd[7:0],8'd0,avg_all_bcd[15:0]};
                    seg7_blank<=8'h30;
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