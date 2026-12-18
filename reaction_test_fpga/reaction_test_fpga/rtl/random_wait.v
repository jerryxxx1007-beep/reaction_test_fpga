//=============================================================================
// Module  : random_wait.v
// Project : Visual Reaction Speed Test (Module 1)
// Target  : ALTERA Cyclone IV EP4CE10F17C8N / ED2-115 Board
// Function: LFSR-based pseudo-random wait time generator (1.0s ~ 5.0s)
//=============================================================================

module random_wait (
    input  wire        clk,          // 50MHz system clock
    input  wire        rst_n,        // asynchronous reset, active low
    input  wire        start,        // trigger: start generating random wait
    output reg         wait_done,    // pulse: random wait period finished
    output reg  [15:0] wait_ms       // debug: generated wait time in ms
);

    //=========================================================================
    // Parameters
    //=========================================================================
    // 50,000,000 cycles per second → 50,000 cycles per ms
    localparam CLK_FREQ     = 50_000_000;
    localparam CYCLES_PER_MS = CLK_FREQ / 1000;   // 50,000
    
    // Wait range: 1000ms ~ 5000ms (1.0s ~ 5.0s)
    localparam WAIT_MIN_MS  = 16'd1000;
    localparam WAIT_MAX_MS  = 16'd5000;
    localparam RANGE_MS     = WAIT_MAX_MS - WAIT_MIN_MS;  // 4000

    //=========================================================================
    // 16-bit LFSR for pseudo-random number generation
    // Polynomial: x^16 + x^14 + x^13 + x^11 + 1
    // This gives a maximal-length sequence of 2^16 - 1 = 65535 states
    //=========================================================================
    reg [15:0] lfsr;
    reg        lfsr_advance;
    
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            lfsr <= 16'hACE1;    // non-zero seed
        end else if (lfsr_advance) begin
            // Fibonacci LFSR (shift right): polynomial x^16 + x^14 + x^13 + x^11 + 1
            // Shifts toward LSB; feedback computed from taps goes into bit 15
            lfsr[15:1] <= lfsr[14:0];
            lfsr[0]    <= lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10];
        end
    end

    //=========================================================================
    // Map LFSR output to wait time range [1000, 5000] ms
    // wait_ms = WAIT_MIN_MS + (lfsr % RANGE_MS)
    //=========================================================================
    wire [15:0] lfsr_scaled;
    assign lfsr_scaled = WAIT_MIN_MS + (lfsr % RANGE_MS);

    //=========================================================================
    // Millisecond counter
    //=========================================================================
    reg  [15:0] ms_counter;      // counts ms within current wait period
    reg  [15:0] clk_div;         // clock divider: 0 ~ 49999
    reg         ms_tick;         // 1 pulse per ms
    reg         active;          // wait generator is running

    // Clock divider: generate 1kHz enable pulse
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            clk_div  <= 16'd0;
            ms_tick  <= 1'b0;
        end else begin
            if (active) begin
                if (clk_div == CYCLES_PER_MS - 1) begin
                    clk_div <= 16'd0;
                    ms_tick <= 1'b1;
                end else begin
                    clk_div <= clk_div + 16'd1;
                    ms_tick <= 1'b0;
                end
            end else begin
                clk_div <= 16'd0;
                ms_tick <= 1'b0;
            end
        end
    end

    //=========================================================================
    // Main control FSM
    //=========================================================================
    localparam IDLE    = 2'd0;
    localparam WAITING = 2'd1;
    localparam DONE    = 2'd2;

    reg [1:0] state;
    reg [1:0] next_state;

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
                if (start)
                    next_state = WAITING;
            end
            WAITING: begin
                if (!start && ms_counter >= wait_ms)
                    next_state = DONE;
            end
            DONE: begin
                next_state = IDLE;
            end
            default: next_state = IDLE;
        endcase
    end

    //=========================================================================
    // Datapath: counters and outputs
    //=========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ms_counter   <= 16'd0;
            wait_ms      <= 16'd0;
            wait_done    <= 1'b0;
            active       <= 1'b0;
            lfsr_advance <= 1'b0;
        end else begin
            // Defaults
            wait_done    <= 1'b0;
            lfsr_advance <= 1'b0;

            case (state)
                IDLE: begin
                    ms_counter <= 16'd0;
                    active     <= 1'b0;
                    if (start) begin
                        // Latch the random target when starting
                        wait_ms      <= lfsr_scaled;
                        lfsr_advance <= 1'b1;   // advance LFSR for next time
                        active       <= 1'b1;
                    end
                end

                WAITING: begin
                    // A retried trial can start while a previous wait remains.
                    if (start) begin
                        wait_ms <= lfsr_scaled;
                        ms_counter <= 0;
                        active <= 1;
                        lfsr_advance <= 1;
                    end else if (ms_tick) begin
                        if (ms_counter >= wait_ms) begin
                            // Wait period completed
                            ms_counter <= 16'd0;
                            active     <= 1'b0;
                        end else begin
                            ms_counter <= ms_counter + 16'd1;
                        end
                    end
                end

                DONE: begin
                    wait_done <= 1'b1;
                    active    <= 1'b0;
                end

                default: begin
                    ms_counter <= 16'd0;
                    active     <= 1'b0;
                end
            endcase
        end
    end

endmodule