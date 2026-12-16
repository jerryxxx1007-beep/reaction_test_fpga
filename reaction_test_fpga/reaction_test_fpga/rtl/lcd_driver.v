//=============================================================================
// Module  : lcd_driver.v  (revised: clean command-based architecture)
// Project : Visual Reaction Speed Test (Module 1)
// Target  : ALTERA Cyclone IV EP4CE10F17C8N / ED2-115 Board
// Function: HD44780-compatible 16×2 character LCD driver (4-bit mode).
//           Provides a simple write interface: the controller asserts wr_en
//           with a target position (line, column) and an ASCII character.
//           The driver handles all HD44780 protocol timing internally.
//=============================================================================

module lcd_driver (
    input  wire        clk,           // 50MHz system clock
    input  wire        rst_n,         // asynchronous reset, active low
    // ---- Controller interface ----
    input  wire        wr_en,         // write strobe (1-cycle pulse)
    input  wire        line_sel,      // 0 = line 1,  1 = line 2
    input  wire [3:0]  col,           // column 0..15
    input  wire [7:0]  char_data,     // ASCII character to display
    output reg         busy,          // high while driver cannot accept writes
    // ---- LCD hardware interface ----
    output reg         lcd_rs,        // 0=command, 1=data
    output wire        lcd_rw,        // always write (0)
    output reg         lcd_en,        // enable strobe
    output reg  [3:0]  lcd_data       // 4-bit data bus
);

    //=========================================================================
    // Parameters
    //=========================================================================
    localparam CLK_FREQ = 50_000_000;

    // HD44780 DDRAM base addresses
    localparam DDRAM_LINE1 = 8'h00;
    localparam DDRAM_LINE2 = 8'h40;

    //=========================================================================
    // State machine: high-level phases
    //=========================================================================
    localparam S_POWERUP    = 4'd0;   // wait >15ms after reset
    localparam S_INIT0      = 4'd1;   // FN set 8-bit #1 + wait 4.1ms
    localparam S_INIT1      = 4'd2;   // FN set 8-bit #2 + wait 100μs
    localparam S_INIT2      = 4'd3;   // FN set 8-bit #3
    localparam S_FN_4BIT    = 4'd4;   // switch to 4-bit
    localparam S_FN_4BIT_2L = 4'd5;   // FN set: 4-bit, 2 lines, 5×8
    localparam S_DISP_OFF   = 4'd6;   // display off
    localparam S_CLEAR      = 4'd7;   // clear display
    localparam S_ENTRY      = 4'd8;   // entry mode: inc, no shift
    localparam S_DISP_ON    = 4'd9;   // display on, cursor off
    localparam S_IDLE       = 4'd10;  // ready for commands
    localparam S_SET_ADDR   = 4'd11;  // send DDRAM address command
    localparam S_WRITE_DATA = 4'd12;  // send character data

    reg [3:0] state;
    reg [3:0] next_state;

    //=========================================================================
    // Timing counters
    //=========================================================================
    reg [19:0] timer;          // general-purpose μs-level counter
    reg        timer_en;
    reg        timer_clr;

    // Timing thresholds (in 50MHz cycles)
    localparam T_15MS    = 750_000;   // 15ms
    localparam T_4_1MS   = 205_000;   // 4.1ms
    localparam T_100US   = 5_000;     // 100μs
    localparam T_2MS     = 100_000;   // 2ms  (clear/home)
    localparam T_50US    = 2_500;     // 50μs (standard commands)

    wire timer_expired;
    assign timer_expired = timer_en && (
        (state == S_POWERUP && timer >= T_15MS)   ||
        (state == S_INIT0   && timer >= T_4_1MS)  ||
        (state == S_INIT1   && timer >= T_100US)  ||
        (state == S_CLEAR   && timer >= T_2MS)    ||
        (timer >= T_50US)                           // default for others
    );

    //=========================================================================
    // Nibble-send sub-machine
    //=========================================================================
    localparam N_IDLE  = 2'd0;
    localparam N_HIGH  = 2'd1;   // sending high nibble
    localparam N_GAP   = 2'd2;   // gap between nibbles
    localparam N_LOW   = 2'd3;   // sending low nibble

    reg [1:0] ns;
    reg [1:0] ns_next;
    reg [7:0] ns_byte;         // byte being sent (valid only while starting)
    reg       ns_rs;           // RS value for this byte
    reg       ns_start;
    reg       ns_single;       // 1 = send high nibble only (8-bit init cmds)

    // The byte/RS/single settings are combinational outputs of the command FSM
    // and are only valid in the cycle that asserts ns_start, so latch them.
    reg [7:0] byte_hold;
    reg       rs_hold;
    reg       single_hold;
    reg       ns_done_r;       // registered: pulses 1 cycle when nibble-send finishes
    wire      ns_done_comb;    // combinational: asserted in the cycle BEFORE ns transitions

    // ns_done_comb is true when the nibble machine is about to finish
    // (normal byte: after the low nibble; single-nibble byte: after the high one)
    assign ns_done_comb = ((ns == N_LOW) || ((ns == N_HIGH) && single_hold))
                          && (ns_next == N_IDLE);

    // Nibble timer
    // HD44780 needs >= 37us between instruction *bytes*. One byte = high nibble
    // + gap + low nibble, so 50us per nibble gives ~100us per byte (was 2us,
    // which made the controller drop/garbled almost every command).
    localparam T_EN_PULSE = 50;     // 1us EN pulse
    localparam T_NIBBLE   = 2500;   // 50us per nibble
    reg [12:0] ns_timer;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ns       <= N_IDLE;
            ns_timer <= 13'd0;
            ns_done_r <= 1'b0;
            byte_hold <= 8'h00;
            rs_hold   <= 1'b0;
            single_hold <= 1'b0;
        end else begin
            ns <= ns_next;
            ns_done_r <= ns_done_comb;
            if (ns_start) begin
                byte_hold   <= ns_byte;
                rs_hold     <= ns_rs;
                single_hold <= ns_single;
            end
            if (ns != ns_next)
                ns_timer <= 13'd0;
            else
                ns_timer <= ns_timer + 13'd1;
        end
    end

    always @(*) begin
        ns_next = ns;
        case (ns)
            N_IDLE: if (ns_start) ns_next = N_HIGH;
            N_HIGH: if (ns_timer >= T_NIBBLE) ns_next = single_hold ? N_IDLE : N_GAP;
            N_GAP:  if (ns_timer >= 10)       ns_next = N_LOW;
            N_LOW:  if (ns_timer >= T_NIBBLE) ns_next = N_IDLE;
            default: ns_next = N_IDLE;
        endcase
    end

    //=========================================================================
    // Main state register + timer
    //=========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S_POWERUP;
            timer <= 20'd0;
        end else begin
            state <= next_state;
            if (timer_clr)
                timer <= 20'd0;
            else if (timer_en)
                timer <= timer + 20'd1;
        end
    end

    //=========================================================================
    // Next-state logic + output decoding
    //=========================================================================
    reg [7:0] ddr_addr;    // DDRAM address to set (retained from S_IDLE)

    always @(*) begin
        // Defaults
        next_state  = state;
        timer_en    = 1'b0;
        timer_clr   = 1'b0;
        ns_start    = 1'b0;
        ns_byte     = 8'h00;
        ns_rs       = 1'b0;
        ns_single   = 1'b0;
        busy        = 1'b1;
        // ddr_addr is NOT defaulted here — it retains the value from S_IDLE

        case (state)
            // ---- Power-up: wait >15ms ----
            S_POWERUP: begin
                timer_en = 1'b1;
                if (timer_expired) begin
                    timer_clr  = 1'b1;
                    next_state = S_INIT0;
                end
            end

            // ---- Init step 0: FN set 8-bit #1 ----
            S_INIT0: begin
                if (ns == N_IDLE && !ns_done_r) begin
                    ns_byte  = 8'h30;       // FN set, 8-bit
                    ns_rs    = 1'b0;
                    ns_single = 1'b1;     // 8-bit init: high nibble only
                    ns_start = 1'b1;
                end
                if (ns_done_r) begin
                    timer_en   = 1'b1;
                    if (timer_expired) begin
                        timer_clr  = 1'b1;
                        next_state = S_INIT1;
                    end
                end
            end

            // ---- Init step 1: FN set 8-bit #2 ----
            S_INIT1: begin
                if (ns == N_IDLE && !ns_done_r) begin
                    ns_byte  = 8'h30;
                    ns_rs    = 1'b0;
                    ns_single = 1'b1;     // 8-bit init: high nibble only
                    ns_start = 1'b1;
                end
                if (ns_done_r) begin
                    timer_en   = 1'b1;
                    if (timer_expired) begin
                        timer_clr  = 1'b1;
                        next_state = S_INIT2;
                    end
                end
            end

            // ---- Init step 2: FN set 8-bit #3 ----
            S_INIT2: begin
                if (ns == N_IDLE && !ns_done_r) begin
                    ns_byte  = 8'h30;
                    ns_rs    = 1'b0;
                    ns_single = 1'b1;     // 8-bit init: high nibble only
                    ns_start = 1'b1;
                end
                if (ns_done_r) begin
                    timer_clr  = 1'b1;
                    next_state = S_FN_4BIT;
                end
            end

            // ---- Switch to 4-bit mode ----
            S_FN_4BIT: begin
                if (ns == N_IDLE && !ns_done_r) begin
                    ns_byte  = 8'h20;       // FN set, 4-bit
                    ns_rs    = 1'b0;
                    ns_single = 1'b1;     // switch to 4-bit: high nibble only
                    ns_start = 1'b1;
                end
                if (ns_done_r) begin
                    timer_clr  = 1'b1;
                    next_state = S_FN_4BIT_2L;
                end
            end

            // ---- FN set: 4-bit, 2 lines, 5×8 dots ----
            S_FN_4BIT_2L: begin
                if (ns == N_IDLE && !ns_done_r) begin
                    ns_byte  = 8'h28;
                    ns_rs    = 1'b0;
                    ns_start = 1'b1;
                end
                if (ns_done_r) begin
                    timer_clr  = 1'b1;
                    next_state = S_DISP_OFF;
                end
            end

            // ---- Display OFF ----
            S_DISP_OFF: begin
                if (ns == N_IDLE && !ns_done_r) begin
                    ns_byte  = 8'h08;
                    ns_rs    = 1'b0;
                    ns_start = 1'b1;
                end
                if (ns_done_r) begin
                    timer_clr  = 1'b1;
                    next_state = S_CLEAR;
                end
            end

            // ---- Clear display (needs 2ms) ----
            S_CLEAR: begin
                if (ns == N_IDLE && !ns_done_r) begin
                    ns_byte  = 8'h01;
                    ns_rs    = 1'b0;
                    ns_start = 1'b1;
                end
                if (ns_done_r) begin
                    timer_en = 1'b1;
                    if (timer_expired) begin
                        timer_clr  = 1'b1;
                        next_state = S_ENTRY;
                    end
                end
            end

            // ---- Entry mode: increment, no shift ----
            S_ENTRY: begin
                if (ns == N_IDLE && !ns_done_r) begin
                    ns_byte  = 8'h06;
                    ns_rs    = 1'b0;
                    ns_start = 1'b1;
                end
                if (ns_done_r) begin
                    timer_clr  = 1'b1;
                    next_state = S_DISP_ON;
                end
            end

            // ---- Display ON, cursor OFF, blink OFF ----
            S_DISP_ON: begin
                if (ns == N_IDLE && !ns_done_r) begin
                    ns_byte  = 8'h0C;
                    ns_rs    = 1'b0;
                    ns_start = 1'b1;
                end
                if (ns_done_r) begin
                    timer_clr  = 1'b1;
                    next_state = S_IDLE;
                end
            end

            // ---- IDLE: wait for write commands ----
            S_IDLE: begin
                busy = 1'b0;
                if (wr_en) begin
                    // Compute DDRAM address from line_sel and col
                    ddr_addr = line_sel
                        ? (DDRAM_LINE2 + {3'd0, col})
                        : (DDRAM_LINE1 + {3'd0, col});
                    next_state = S_SET_ADDR;
                end
            end

            // ---- Set DDRAM address ----
            S_SET_ADDR: begin
                if (ns == N_IDLE && !ns_done_r) begin
                    ns_byte  = {1'b1, ddr_addr[6:0]};  // bit7=1 for DDRAM
                    ns_rs    = 1'b0;
                    ns_start = 1'b1;
                end
                if (ns_done_r) begin
                    timer_clr  = 1'b1;
                    next_state = S_WRITE_DATA;
                end
            end

            // ---- Write character data ----
            S_WRITE_DATA: begin
                if (ns == N_IDLE && !ns_done_r) begin
                    ns_byte  = char_data;
                    ns_rs    = 1'b1;        // RS=1 for data
                    ns_start = 1'b1;
                end
                if (ns_done_r) begin
                    timer_clr  = 1'b1;
                    next_state = S_IDLE;
                end
            end

            default: next_state = S_POWERUP;
        endcase
    end

    //=========================================================================
    // LCD output registers (synchronous to avoid glitches)
    //=========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            lcd_rs   <= 1'b0;
            lcd_en   <= 1'b0;
            lcd_data <= 4'h0;
        end else begin
            lcd_rs <= rs_hold;

            case (ns)
                N_HIGH: begin
                    lcd_data <= byte_hold[7:4];
                    lcd_en   <= (ns_timer < T_EN_PULSE) ? 1'b1 : 1'b0;
                end
                N_LOW: begin
                    lcd_data <= byte_hold[3:0];
                    lcd_en   <= (ns_timer < T_EN_PULSE) ? 1'b1 : 1'b0;
                end
                default: begin
                    lcd_data <= 4'h0;
                    lcd_en   <= 1'b0;
                end
            endcase
        end
    end

    assign lcd_rw = 1'b0;   // always write

endmodule