//=============================================================================
// Module  : dual_attn_ctrl.v
// Project : Module 3 — Audio-Visual Dual Attention Test
// Target  : ALTERA Cyclone IV EP4CE10F17C8N / DE2-115
// Function: Controller for dual-attention test with 3 sub-modes:
//           VISUAL_ONLY — respond to number on LCD
//           AUDIO_ONLY  — respond to buzzer frequency
//           DUAL        — both present, selectively attend
//=============================================================================

module dual_attn_ctrl (
    input  wire        clk, rst_n,
    // ---- User inputs ----
    input  wire        key1, key2, key3, key4,   // response keys (debounced)
    input  wire        key_start,
    // ---- Stimulus outputs ----
    output reg  [3:0]  visual_num,    // 1~4 displayed on 7-seg/LCD
    output reg  [1:0]  audio_freq,    // 0=off, 1=440, 2=880, 3=1760
    output reg         audio_en,
    // ---- 7-seg ----
    output reg  [31:0] seg7_data,
    output reg  [7:0]  seg7_blank,
    // ---- Status ----
    output reg  [15:0] reaction_ms,
    output reg         trial_done,
    output reg  [1:0]  current_mode,   // 0=VIS, 1=AUD, 2=DUAL
    output reg         test_complete
);

    //=========================================================================
    // Modes
    //=========================================================================
    localparam MODE_VIS  = 2'd0;
    localparam MODE_AUD  = 2'd1;
    localparam MODE_DUAL = 2'd2;

    //=========================================================================
    // State machine
    //=========================================================================
    localparam S_IDLE        = 3'd0;
    localparam S_STIMULUS    = 3'd1;
    localparam S_WAIT_RESP   = 3'd2;
    localparam S_CHECK       = 3'd3;
    localparam S_SHOW        = 3'd4;
    localparam S_NEXT        = 3'd5;
    localparam S_REPORT      = 3'd6;

    reg [2:0] state, next_state;

    //=========================================================================
    // Test config
    //=========================================================================
    localparam TRIALS_PER_MODE = 5;
    localparam TOTAL_TRIALS    = 15;  // 5 vis + 5 aud + 5 dual
    reg [3:0] trial_idx;
    reg [3:0] correct_answer;   // 1-4 expected key
    reg [15:0] timer_ms;
    reg        timer_en;
    reg [15:0] clk_div;
    reg        ms_tick_r;
    wire       ms_tick;

    // Data collection
    reg [15:0] rt_vis [0:4], rt_aud [0:4], rt_dual [0:4];
    reg        ok_vis [0:4], ok_aud [0:4], ok_dual [0:4];
    reg [2:0]  idx_vis, idx_aud, idx_dual;
    reg [15:0] avg_vis, avg_aud, avg_dual;
    reg [4:0]  corr_vis, corr_aud, corr_dual;
    reg [15:0] acc;               // scratch accumulator for the report averages

    // LFSR
    reg [7:0] lfsr;
    reg       lfsr_adv;

    //=========================================================================
    // 1 ms tick
    //   Registered pulse (see reaction_timer.v): a combinational
    //   `clk_div == 49_999` term is cleared by the very edge that raises it,
    //   which made the FSM measurement states stall.
    //=========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            clk_div   <= 16'd0;
            ms_tick_r <= 1'b0;
        end else if (!timer_en) begin
            clk_div   <= 16'd0;
            ms_tick_r <= 1'b0;
        end else if (clk_div == 16'd49_999) begin
            clk_div   <= 16'd0;
            ms_tick_r <= 1'b1;
        end else begin
            clk_div   <= clk_div + 16'd1;
            ms_tick_r <= 1'b0;
        end
    end
    assign ms_tick = ms_tick_r;

    //=========================================================================
    // LFSR
    //=========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) lfsr <= 8'h9A;
        else if (lfsr_adv) lfsr <= {lfsr[6:0], lfsr[7]^lfsr[5]^lfsr[4]^lfsr[3]};
    end

    //=========================================================================
    // FSM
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
                // 5 s timeout: an unanswered trial advances instead of hanging
                if (key1||key2||key3||key4 || (timer_ms >= 16'd5000))
                    next_state = S_CHECK;
            S_CHECK: next_state = S_SHOW;
            S_SHOW: if (timer_ms >= (reaction_ms + 16'd1000)) next_state = S_NEXT;
            S_NEXT:
                if (trial_idx == TOTAL_TRIALS-1) next_state = S_REPORT;
                else next_state = S_STIMULUS;
            S_REPORT: if (key_start) next_state = S_IDLE;
            default: next_state = S_IDLE;
        endcase
    end

    //=========================================================================
    // Datapath
    //=========================================================================
    integer i;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            trial_idx   <= 4'd0;  current_mode <= MODE_VIS;
            visual_num  <= 4'd1;  audio_freq <= 2'd0;  audio_en <= 1'b0;
            timer_en    <= 1'b0;  timer_ms   <= 16'd0;
            reaction_ms <= 16'd0; trial_done <= 1'b0;  test_complete <= 1'b0;
            lfsr_adv    <= 1'b0;  correct_answer <= 4'd1;
            idx_vis <= 3'd0; idx_aud <= 3'd0; idx_dual <= 3'd0;
            avg_vis <= 16'd0; avg_aud <= 16'd0; avg_dual <= 16'd0;
            corr_vis <= 5'd0; corr_aud <= 5'd0; corr_dual <= 5'd0;
            seg7_data <= 32'd0; seg7_blank <= 8'hFF;
            for (i=0;i<5;i=i+1) begin
                rt_vis[i]<=0; rt_aud[i]<=0; rt_dual[i]<=0;
                ok_vis[i]<=0; ok_aud[i]<=0; ok_dual[i]<=0;
            end
        end else begin
            trial_done <= 1'b0; test_complete <= 1'b0; lfsr_adv <= 1'b0;

            case (state)
                S_IDLE: begin
                    timer_en <= 1'b0; timer_ms <= 16'd0; audio_en <= 1'b0;
                    reaction_ms <= 16'd0;
                    trial_idx <= 4'd0; idx_vis <= 3'd0; idx_aud <= 3'd0; idx_dual <= 3'd0;
                    seg7_data <= 32'hFFFF_FFFF; seg7_blank <= 8'hFF;
                end

                S_STIMULUS: begin
                    lfsr_adv <= 1'b1;
                    // Determine mode based on trial_idx
                    if (trial_idx < TRIALS_PER_MODE)
                        current_mode <= MODE_VIS;
                    else if (trial_idx < 2*TRIALS_PER_MODE)
                        current_mode <= MODE_AUD;
                    else
                        current_mode <= MODE_DUAL;

                    // Generate stimulus
                    visual_num <= {2'd0, lfsr[1:0]} + 4'd1;   // 1-4
                    // A 2-bit value + 1 would wrap 3 -> 0 (silence), so clamp to 1..3
                    audio_freq <= (lfsr[3:2] == 2'd3) ? 2'd3 : (lfsr[3:2] + 2'd1);
                    audio_en   <= 1'b1;
                    // AUD trials are answered by tone number, others by the visual number
                    correct_answer <= (trial_idx >= TRIALS_PER_MODE &&
                                       trial_idx < 2*TRIALS_PER_MODE)
                                      ? {2'd0, ((lfsr[3:2] == 2'd3) ? 2'd3
                                                                   : (lfsr[3:2] + 2'd1))}
                                      : ({2'd0, lfsr[1:0]} + 4'd1);

                    timer_en  <= 1'b1;
                    timer_ms  <= 16'd0;
                end

                S_WAIT_RESP: begin
                    if (ms_tick) timer_ms <= timer_ms + 16'd1;
                end

                S_CHECK: begin : check_blk
                    // Block-local scratch (declarations must precede statements)
                    reg [3:0] user_ans;     // must be 4 bits: values 0..4
                    reg       ok;

                    timer_en <= 1'b0; audio_en <= 1'b0;
                    reaction_ms <= timer_ms;

                    // 0 = nothing pressed (timeout); never matches an answer
                    user_ans = key1 ? 4'd1 : key2 ? 4'd2 : key3 ? 4'd3 :
                               key4 ? 4'd4 : 4'd0;
                    ok = (user_ans == correct_answer);

                    // Store in appropriate mode array
                    case (current_mode)
                        MODE_VIS: begin
                            rt_vis[idx_vis] <= timer_ms;
                            ok_vis[idx_vis] <= ok;
                            if (ok) corr_vis <= corr_vis + 5'd1;
                            idx_vis <= idx_vis + 3'd1;
                        end
                        MODE_AUD: begin
                            rt_aud[idx_aud] <= timer_ms;
                            ok_aud[idx_aud] <= ok;
                            if (ok) corr_aud <= corr_aud + 5'd1;
                            idx_aud <= idx_aud + 3'd1;
                        end
                        MODE_DUAL: begin
                            rt_dual[idx_dual] <= timer_ms;
                            ok_dual[idx_dual] <= ok;
                            if (ok) corr_dual <= corr_dual + 5'd1;
                            idx_dual <= idx_dual + 3'd1;
                        end
                    endcase

                    seg7_data <= {16'h0,
                        ok ? 4'hC : 4'hE,
                        timer_ms[15:12], timer_ms[11:8],
                        timer_ms[7:4], timer_ms[3:0]};
                    seg7_blank <= 8'hF0;
                end

                S_SHOW: begin
                    // timer_en was cleared in S_CHECK, so re-enable it here or
                    // ms_tick never fires and the FSM hangs in this state
                    timer_en <= 1'b1;
                    if (ms_tick) timer_ms <= timer_ms + 16'd1;
                end

                S_NEXT: begin
                    timer_ms <= 16'd0; timer_en <= 1'b0;
                    if (trial_idx < TOTAL_TRIALS-1)
                        trial_idx <= trial_idx + 4'd1;
                end

                S_REPORT: begin
                    test_complete <= 1'b1;
                    // NOTE: averages use variable dividers, which cannot meet
                    // 50 MHz here. Show the per-mode correct counts instead.
                    avg_vis  <= 16'd0;
                    avg_aud  <= 16'd0;
                    avg_dual <= 16'd0;

                    // Three 2-digit groups: <visual><audio><dual> correct counts.
                    // d7,d6 are blanked so it reads "030201" instead of "00030201"
                    seg7_data  <= {12'h000,
                                   corr_vis[3:0],  4'h0,
                                   corr_aud[3:0],  4'h0,
                                   corr_dual[3:0]};
                    seg7_blank <= 8'hC0;
                end

                default: ;
            endcase
        end
    end

endmodule