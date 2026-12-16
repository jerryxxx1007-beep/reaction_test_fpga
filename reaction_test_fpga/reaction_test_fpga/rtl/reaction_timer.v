//=============================================================================
// Module  : reaction_timer.v
// Project : Visual Reaction Speed Test (Module 1)
// Target  : ALTERA Cyclone IV EP4CE10F17C8N / ED2-115 Board
// Function: Precision reaction-time counter (1ms resolution) with early-press
//           detection to prevent the user from anticipating the stimulus.
//=============================================================================

module reaction_timer (
    input  wire        clk,           // 50MHz system clock
    input  wire        rst_n,         // asynchronous reset, active low
    // ---- control ----
    input  wire        arm,           // arm the timer: ready for stimulus
    input  wire        stimulus_on,   // stimulus (LED) is now active
    input  wire        button_press,  // debounced user button press
    // ---- status / results ----
    output reg  [15:0] reaction_ms,   // measured reaction time in ms
    output reg         early_press,   // flag: user pressed BEFORE stimulus
    output reg         timed_out,     // flag: no response within timeout (5s)
    output reg         measurement_done, // pulse: a valid measurement finished
    output wire        waiting_stimulus // high while armed & waiting for stimulus
);

    //=========================================================================
    // Parameters
    //=========================================================================
    localparam CLK_FREQ        = 50_000_000;
    localparam CYCLES_PER_MS   = CLK_FREQ / 1000;   // 50,000
    localparam TIMEOUT_MS      = 16'd5000;           // 5 seconds timeout

    //=========================================================================
    // Internal signals
    //=========================================================================
    reg  [15:0] clk_div;
    reg         ms_tick_r;
    wire        ms_tick;
    reg  [15:0] ms_counter;
    reg         timer_running;
    
    // Edge detection for button press
    reg         button_press_d;
    wire        button_press_edge;

    //=========================================================================
    // 1 ms tick generator
    //   ms_tick is REGISTERED: it is high for the full clock cycle that
    //   follows the divider reaching its last value.  A combinational
    //   `clk_div == CYCLES_PER_MS-1` pulse is cleared by the same edge that
    //   raises it, so consumers easily miss it (this is exactly what made the
    //   Stroop freeze phase stall in simulation).
    //=========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            clk_div <= 16'd0;
            ms_tick_r <= 1'b0;
        end else if (!timer_running) begin
            clk_div   <= 16'd0;
            ms_tick_r <= 1'b0;
        end else if (clk_div == CYCLES_PER_MS - 1) begin
            clk_div   <= 16'd0;
            ms_tick_r <= 1'b1;
        end else begin
            clk_div   <= clk_div + 16'd1;
            ms_tick_r <= 1'b0;
        end
    end

    assign ms_tick = ms_tick_r;

    //=========================================================================
    // Button edge detection (for precise timing)
    //=========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            button_press_d <= 1'b0;
        else
            button_press_d <= button_press;
    end

    assign button_press_edge = button_press && ~button_press_d;

    //=========================================================================
    // State machine
    //=========================================================================
    localparam IDLE        = 3'd0;   // idle, waiting for arm
    localparam ARMED       = 3'd1;   // armed, detecting early press
    localparam COUNTING    = 3'd2;   // stimulus active, measuring
    localparam DONE_EARLY  = 3'd3;   // user pressed early → cheat
    localparam DONE_VALID  = 3'd4;   // valid measurement done
    localparam DONE_TIMEOUT= 3'd5;   // user did not respond in time

    reg [2:0] state;
    reg [2:0] next_state;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
        end else begin
            state <= next_state;
        end
    end

    always @(*) begin
        next_state = state;
        case (state)
            IDLE: begin
                if (arm)
                    next_state = ARMED;
            end

            ARMED: begin
                if (button_press_edge)
                    // User pressed before stimulus appeared → CHEAT!
                    next_state = DONE_EARLY;
                else if (stimulus_on)
                    // Stimulus appeared, start timing
                    next_state = COUNTING;
            end

            COUNTING: begin
                if (button_press_edge)
                    // User responded → valid measurement
                    next_state = DONE_VALID;
                else if (ms_counter >= TIMEOUT_MS)
                    // No response within 5s
                    next_state = DONE_TIMEOUT;
            end

            DONE_EARLY:   next_state = IDLE;
            DONE_VALID:   next_state = IDLE;
            DONE_TIMEOUT: next_state = IDLE;

            default: next_state = IDLE;
        endcase
    end

    //=========================================================================
    // Datapath
    //=========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ms_counter       <= 16'd0;
            reaction_ms      <= 16'd0;
            early_press      <= 1'b0;
            timed_out        <= 1'b0;
            measurement_done <= 1'b0;
            timer_running    <= 1'b0;
        end else begin
            // Defaults (pulse signals default to 0)
            measurement_done <= 1'b0;

            case (state)
                IDLE: begin
                    ms_counter    <= 16'd0;
                    timer_running <= 1'b0;
                    // NOTE: early_press, timed_out, and reaction_ms
                    // retain their values from the last measurement so the
                    // controller has time to read them in S_CHECK_RESULT.
                    // They are reset in ARMED when a new measurement starts.
                end

                ARMED: begin
                    timer_running <= 1'b0;
                    ms_counter    <= 16'd0;
                    early_press   <= 1'b0;   // reset for new measurement
                    timed_out     <= 1'b0;   // reset for new measurement
                end

                COUNTING: begin
                    timer_running <= 1'b1;
                    if (ms_tick)
                        ms_counter <= ms_counter + 16'd1;
                end

                DONE_EARLY: begin
                    timer_running    <= 1'b0;
                    reaction_ms      <= 16'd0;
                    early_press      <= 1'b1;
                    timed_out        <= 1'b0;
                    measurement_done <= 1'b1;
                end

                DONE_VALID: begin
                    timer_running    <= 1'b0;
                    reaction_ms      <= ms_counter;   // capture reaction time
                    early_press      <= 1'b0;
                    timed_out        <= 1'b0;
                    measurement_done <= 1'b1;
                end

                DONE_TIMEOUT: begin
                    timer_running    <= 1'b0;
                    reaction_ms      <= 16'd0;
                    early_press      <= 1'b0;
                    timed_out        <= 1'b1;
                    measurement_done <= 1'b1;
                end

                default: begin
                    timer_running    <= 1'b0;
                end
            endcase
        end
    end

    //=========================================================================
    // Status output (combinational — for external modules to read)
    //=========================================================================
    assign waiting_stimulus = (state == ARMED);

endmodule