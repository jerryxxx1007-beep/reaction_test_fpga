//=============================================================================
// Module  : reaction_ctrl.v
// Project : Visual Reaction Speed Test (Module 1)
// Target  : ALTERA Cyclone IV EP4CE10F17C8N / ED2-115 Board
// Function: Main FSM that orchestrates the entire visual reaction speed test.
//           Controls 5 trials, records each reaction time, detects early
//           presses, and computes the average reaction time at the end.
//=============================================================================

module reaction_ctrl (
    input  wire        clk,             // 50MHz system clock
    input  wire        rst_n,           // asynchronous reset, active low
    // ---- User I/O ----
    input  wire        key_start,       // start button (debounced)
    input  wire        key_response,    // response button (debounced, press edge)
    output reg         led_stimulus,    // LED: visual stimulus indicator
    output reg  [7:0]  led_debug,       // 8 LEDs for status / debugging
    // ---- submodule interfaces ----
    // random_wait
    output reg         rw_start,
    input  wire        rw_done,
    input  wire [15:0] rw_wait_ms,
    // reaction_timer
    output reg         rt_arm,
    output reg         rt_stimulus_on,
    input  wire        rt_measurement_done,
    input  wire        rt_early_press,
    input  wire        rt_timed_out,
    input  wire [15:0] rt_reaction_ms,
    // ---- Display data outputs ----
    output reg  [31:0] seg7_data,       // 8-digit value for 7-segment
    output reg  [7:0]  seg7_blank,      // blank mask
    // ---- Status ----
    output wire [3:0]  test_state_out,  // current state (for debug)
    output reg         test_done,       // all 5 tests completed
    // ---- LCD message data ----
    output wire [2:0]  trial_idx_out,   // current trial index
    output wire [15:0] current_reaction_ms, // latest reaction time
    output wire [15:0] avg_reaction_ms,     // computed average
    output wire        early_press_flag     // early press detected
);

    //=========================================================================
    // State machine
    //=========================================================================
    localparam S_IDLE         = 4'd0;
    localparam S_COUNTDOWN    = 4'd1;   // 3-2-1 countdown
    localparam S_WAIT_RANDOM  = 4'd2;   // random delay from LFSR
    localparam S_STIMULUS     = 4'd3;   // LED on, timer counting
    localparam S_WAIT_RESP    = 4'd4;   // waiting for user button press
    localparam S_CHECK_RESULT = 4'd5;   // evaluate: early/normal/timeout
    localparam S_SHOW_RESULT  = 4'd6;   // display reaction time for 2s
    localparam S_NEXT_TEST    = 4'd7;   // increment trial counter or go to avg
    localparam S_AVG_CALC     = 4'd8;   // latch divider operands
    localparam S_AVG_DISPLAY  = 4'd9;   // show average until restart
    localparam S_EARLY_WARN   = 4'd10;  // warn user about early press
    localparam S_AVG_DIV      = 4'd11;  // 16-cycle serial division

    reg [3:0] state;
    reg [3:0] next_state;
    reg replay;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) replay <= 0;
        else replay <= (state==S_AVG_DISPLAY && key_start);

    //=========================================================================
    // Trial data storage
    //=========================================================================
    localparam NUM_TRIALS = 5;
    reg [15:0] trial_times [0:NUM_TRIALS-1];  // reaction time for each trial
    reg [2:0]  trial_idx;                      // current trial (0..4)
    reg [15:0] time_sum;                       // accumulator for average
    reg [15:0] avg_time;                       // average reaction time
    reg        trial_valid [0:NUM_TRIALS-1];   // was this trial valid?
    reg [2:0]  valid_count;                    // number of valid (non-cheat) trials

    //=========================================================================
    // Serial restoring divider: avg = time_sum / valid_count
    // One quotient bit per clock, so the datapath stays short enough for 50 MHz.
    //=========================================================================
    reg [15:0] div_dividend;                   // shifted left one bit per step
    reg [15:0] div_den;                        // divisor (valid_count, 1..5)
    reg [15:0] div_rem;                        // running remainder
    reg [15:0] div_quo;                        // quotient, built LSB first
    reg [4:0]  div_step;                       // 16 down to 1; 0 = idle

    wire [15:0] div_rem_shift = {div_rem[14:0], div_dividend[15]};
    wire        div_ge        = (div_rem_shift >= div_den);

    //=========================================================================
    // Countdown timer
    //=========================================================================
    localparam COUNTDOWN_MS  = 3500;           // 3.5s total for 3-2-1
    localparam CYCLES_PER_MS = 50_000;
    reg [15:0] cd_counter;
    reg [3:0]  cd_value;                       // 3, 2, 1, 0
    wire        cd_tick;

    // 1 ms tick for the countdown / result display (REGISTERED pulse)
    reg [15:0] cd_clk_div;
    reg        cd_tick_r;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cd_clk_div <= 16'd0;
            cd_tick_r  <= 1'b0;
        end else if ((state == S_COUNTDOWN) ||
                     (state == S_SHOW_RESULT) ||
                     (state == S_EARLY_WARN)) begin
            if (cd_clk_div == CYCLES_PER_MS - 1) begin
                cd_clk_div <= 16'd0;
                cd_tick_r  <= 1'b1;
            end else begin
                cd_clk_div <= cd_clk_div + 16'd1;
                cd_tick_r  <= 1'b0;
            end
        end else begin
            cd_clk_div <= 16'd0;
            cd_tick_r  <= 1'b0;
        end
    end
    assign cd_tick = cd_tick_r;

    //=========================================================================
    // Result display timer (hold result for ~2s)
    //=========================================================================
    localparam RESULT_DISPLAY_MS = 2000;
    reg [15:0] result_timer;
    wire       result_timeout;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            result_timer <= 16'd0;
        end else begin
            if ((state == S_SHOW_RESULT) || (state == S_EARLY_WARN)) begin
                if (cd_tick) begin
                    if (result_timer >= RESULT_DISPLAY_MS)
                        result_timer <= 16'd0;
                    else
                        result_timer <= result_timer + 16'd1;
                end
            end else begin
                result_timer <= 16'd0;
            end
        end
    end
    assign result_timeout = (result_timer >= RESULT_DISPLAY_MS);

    //=========================================================================
    // State register
    //=========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S_IDLE;
        end else begin
            state <= next_state;
        end
    end

    //=========================================================================
    // Next-state logic
    //=========================================================================
    always @(*) begin
        next_state = state;
        case (state)
            S_IDLE: begin
                if (key_start || replay)
                    next_state = S_COUNTDOWN;
            end

            S_COUNTDOWN: begin
                if (cd_counter >= 16'd2999 && cd_tick)
                    next_state = S_WAIT_RANDOM;
            end

            S_WAIT_RANDOM: begin
                // Early press detection during random wait
                if (key_response)
                    next_state = S_EARLY_WARN;
                else if (rw_done)
                    next_state = S_STIMULUS;
            end

            S_STIMULUS: begin
                // Immediately transition to wait-for-response
                next_state = S_WAIT_RESP;
            end

            S_WAIT_RESP: begin
                if (rt_measurement_done)
                    next_state = S_CHECK_RESULT;
            end

            S_CHECK_RESULT: begin
                // Brief evaluation state (combinational → next)
                next_state = S_SHOW_RESULT;
            end

            S_SHOW_RESULT: begin
                if (result_timeout)
                    next_state = S_NEXT_TEST;
            end

            S_NEXT_TEST: begin
                if (trial_idx == NUM_TRIALS - 1)
                    next_state = S_AVG_CALC;
                else
                    next_state = S_COUNTDOWN;
            end

            S_EARLY_WARN: begin
                // Show warning for ~2s then restart this trial
                if (result_timeout)
                    next_state = S_COUNTDOWN;  // retry same trial
            end

            S_AVG_CALC: begin
                // Latch dividers, then run the serial division
                if (valid_count == 3'd0)
                    next_state = S_AVG_DISPLAY;   // no valid trial: average = 0
                else
                    next_state = S_AVG_DIV;
            end

            S_AVG_DIV: begin
                // 16 iterations; div_step reaches 1 on the last one
                if (div_step == 5'd1)
                    next_state = S_AVG_DISPLAY;
            end

            S_AVG_DISPLAY: begin
                if (key_start)
                    next_state = S_IDLE;       // restart whole test
                // otherwise stay here forever
            end

            default: next_state = S_IDLE;
        endcase
    end

    //=========================================================================
    // Datapath: all registered outputs and control signals
    //=========================================================================
    integer i;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            // Control outputs
            led_stimulus   <= 1'b0;
            led_debug      <= 8'd0;
            rw_start       <= 1'b0;
            rt_arm         <= 1'b0;
            rt_stimulus_on <= 1'b0;
            test_done      <= 1'b0;

            // Countdown
            cd_counter     <= 16'd0;
            cd_value       <= 4'd3;

            // Trial data
            trial_idx      <= 3'd0;
            time_sum       <= 16'd0;
            avg_time       <= 16'd0;
            valid_count    <= 3'd0;

            // Divider
            div_step       <= 5'd0;
            div_quo        <= 16'd0;
            div_rem        <= 16'd0;
            div_dividend   <= 16'd0;
            div_den        <= 16'd0;
            for (i = 0; i < NUM_TRIALS; i = i + 1) begin
                trial_times[i]  <= 16'd0;
                trial_valid[i]  <= 1'b0;
            end

            // Display
            seg7_data      <= 32'd0;
            seg7_blank     <= 8'h00;

        end else begin
            // Defaults for pulse signals
            rw_start       <= (state==S_COUNTDOWN && next_state==S_WAIT_RANDOM);
            rt_arm         <= 1'b0;
            rt_stimulus_on <= 1'b0;
            test_done      <= 1'b0;

            case (state)
                //=================================================================
                S_IDLE: begin
                    led_stimulus <= 1'b0;
                    led_debug    <= 8'b0000_0001;   // LED[0] on = idle
                    
                    // Reset trial data for new test
                    cd_value     <= 4'd3;
                    trial_idx    <= 3'd0;
                    time_sum     <= 16'd0;
                    valid_count  <= 3'd0;
                    for (i = 0; i < NUM_TRIALS; i = i + 1) begin
                        trial_times[i] <= 16'd0;
                        trial_valid[i] <= 1'b0;
                    end

                    // Display "----" on 7-seg (blank)
                    seg7_data    <= 32'hFFFF_FFFF;
                    seg7_blank   <= 8'hFF;          // all blank
                end

                //=================================================================
                S_COUNTDOWN: begin
                    led_stimulus <= 1'b0;
                    led_debug    <= 8'b0000_0010;   // LED[1] = countdown

                    // Count from 3 to 1
                    if (cd_tick) begin
                        if (cd_counter < 999) begin        // 0-999ms: show "3"
                            cd_value <= 4'd3;
                            cd_counter <= cd_counter + 16'd1;
                        end else if (cd_counter < 1999) begin // 1000-1999ms: show "2"
                            cd_value <= 4'd2;
                            cd_counter <= cd_counter + 16'd1;
                        end else if (cd_counter < 3000) begin // 2000-2999ms: show "1"
                            cd_value <= 4'd1;
                            cd_counter <= cd_counter + 16'd1;
                        end else begin                        // 3000ms+: done → "0"
                            cd_value <= 4'd0;
                        end
                    end

                    // Show countdown on rightmost digit
                    seg7_data    <= {28'h0000_000, cd_value};
                    seg7_blank   <= 8'hFE;          // only digit 0 visible
                end

                //=================================================================
                S_WAIT_RANDOM: begin
                    led_stimulus <= 1'b0;
                    led_debug    <= 8'b0000_0100;   // LED[2] = random wait
                    // Single request issued on entry to this state.
                    rt_arm       <= 1'b1;            // arm the reaction timer
                    
                    // Show current test number: "t-1", "t-2", etc.
                    seg7_data    <= {24'h00000A, 4'd0, trial_idx + 4'd1};
                    seg7_blank   <= 8'hFC;          // rightmost 2 digits
                end

                //=================================================================
                S_STIMULUS: begin
                    led_stimulus   <= 1'b1;          // TURN ON LED!
                    led_debug      <= 8'b0000_1000;  // LED[3] = stimulus
                    rt_stimulus_on <= 1'b1;           // tell timer: stimulus active
                    rt_arm         <= 1'b0;
                    
                    seg7_data      <= 32'hFFFF_FFFF;
                    seg7_blank     <= 8'hFF;          // blank 7-seg during stimulus
                end

                //=================================================================
                S_WAIT_RESP: begin
                    led_stimulus <= 1'b1;            // keep LED on
                    led_debug    <= 8'b0001_0000;    // LED[4] = waiting response
                end

                //=================================================================
                S_CHECK_RESULT: begin
                    led_stimulus <= 1'b0;            // turn off LED
                    
                    if (rt_early_press) begin
                        // Cheat detected — invalidate this trial
                        led_debug <= 8'b0010_0000;   // LED[5]
                        trial_times[trial_idx] <= 16'hFFFF;  // marker
                        trial_valid[trial_idx] <= 1'b0;
                    end else if (rt_timed_out) begin
                        // No response
                        led_debug <= 8'b0100_0000;   // LED[6]
                        trial_times[trial_idx] <= 16'hFFFF;
                        trial_valid[trial_idx] <= 1'b0;
                    end else begin
                        // Valid measurement!
                        led_debug <= 8'b1000_0000;   // LED[7]
                        trial_times[trial_idx] <= rt_reaction_ms;
                        trial_valid[trial_idx] <= 1'b1;
                        time_sum <= time_sum + rt_reaction_ms;
                        valid_count <= valid_count + 3'd1;
                    end
                end

                //=================================================================
                S_SHOW_RESULT: begin
                    led_stimulus <= 1'b0;
                    
                    if (trial_valid[trial_idx]) begin
                        // Show reaction time in ms (e.g., "  235" for 235ms)
                        // Format: upper 4 digits blank, lower 4 show value
                        seg7_data <= {
                            4'h0, 4'h0, 4'h0, 4'h0,   // blank
                            trial_times[trial_idx][15:12],
                            trial_times[trial_idx][11:8],
                            trial_times[trial_idx][7:4],
                            trial_times[trial_idx][3:0]
                        };
                        seg7_blank <= 8'hF0;          // top 4 digits blank
                    end else begin
                        // Show "FAIL"
                        seg7_data  <= {16'h0000, 4'hF, 4'hA, 4'h1, 4'hF};
                        seg7_blank <= 8'hF0;
                    end
                end

                //=================================================================
                S_NEXT_TEST: begin
                    led_stimulus <= 1'b0;
                    cd_counter   <= 16'd0;     // reset countdown for next trial
                    cd_value     <= 4'd3;
                    if (trial_idx < NUM_TRIALS - 1)
                        trial_idx <= trial_idx + 3'd1;
                end

                //=================================================================
                S_EARLY_WARN: begin
                    led_stimulus <= 1'b0;
                    led_debug    <= 8'b1111_1111;     // all LEDs on = warning
                    cd_counter   <= 16'd0;             // reset countdown for retry
                    cd_value     <= 4'd3;
                    // Show "EARL" on 7-seg
                    seg7_data    <= {16'h0000, 4'hE, 4'hA, 4'h5, 4'hE};
                    seg7_blank   <= 8'hF0;
                end

                //=================================================================
                S_AVG_CALC: begin
                    led_stimulus <= 1'b0;

                    // Guard against division by zero if every trial was invalid
                    if (valid_count == 3'd0) begin
                        avg_time <= 16'd0;
                    end else begin
                        div_den      <= {13'd0, valid_count};
                        div_rem      <= 16'd0;
                        div_dividend <= time_sum;
                        div_quo      <= 16'd0;
                        div_step     <= 5'd16;
                    end
                end

                //=================================================================
                S_AVG_DIV: begin
                    // One restoring-division step per clock:
                    //   rem = (rem << 1) | next dividend bit
                    //   if (rem >= divisor) { rem -= divisor; quotient bit = 1 }
                    div_rem      <= div_ge ? (div_rem_shift - div_den) : div_rem_shift;
                    div_dividend <= {div_dividend[14:0], 1'b0};
                    div_quo      <= {div_quo[14:0], div_ge};
                    div_step     <= div_step - 5'd1;

                    if (div_step == 5'd1)
                        avg_time <= {div_quo[14:0], div_ge};
                end

                //=================================================================
                S_AVG_DISPLAY: begin
                    led_stimulus <= 1'b0;
                    test_done    <= 1'b1;
                    
                    // Show average: "A xxx" (A + 3-digit value)
                    seg7_data <= {
                        4'hA, 4'h0, 4'h0, 4'h0,
                        avg_time[15:12],
                        avg_time[11:8],
                        avg_time[7:4],
                        avg_time[3:0]
                    };
                    seg7_blank <= 8'hF0;   // top 4 digits: "A", rest blank
                    // Rightmost 3 show value
                end

                default: begin
                    led_stimulus <= 1'b0;
                end
            endcase
        end
    end

    //=========================================================================
    // Debug: expose current state
    //=========================================================================
    assign test_state_out = state;

    //=========================================================================
    // LCD message data outputs (continuous assignments)
    //=========================================================================
    reg [15:0] latest_reaction_ms;
    reg        early_press_latched;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            latest_reaction_ms  <= 16'd0;
            early_press_latched <= 1'b0;
        end else if (state == S_CHECK_RESULT) begin
            latest_reaction_ms  <= rt_reaction_ms;
            early_press_latched <= rt_early_press;
        end
    end

    assign trial_idx_out      = trial_idx;
    assign current_reaction_ms = latest_reaction_ms;
    assign avg_reaction_ms     = avg_time;
    assign early_press_flag    = early_press_latched;

endmodule