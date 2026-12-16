//=============================================================================
// Module  : lcd_msg_gen.v
// Project : Visual Reaction Speed Test (Module 1)
// Target  : ALTERA Cyclone IV EP4CE10F17C8N / ED2-115 Board
// Function: Generates human-readable LCD messages based on the controller
//           state machine phase.  Writes characters one at a time to the
//           lcd_driver, waiting for !busy between each write.
//=============================================================================

module lcd_msg_gen (
    input  wire        clk,           // 50MHz
    input  wire        rst_n,
    // ---- Controller status ----
    input  wire [3:0]  ctrl_state,    // state from reaction_ctrl
    input  wire [2:0]  trial_idx,     // current trial 0..4
    input  wire [15:0] reaction_ms,   // latest reaction time
    input  wire [15:0] avg_time,      // final average time
    input  wire [11:0] bcd_value,     // 3 BCD digits to print: [11:8]=100s [7:4]=10s [3:0]=1s
    input  wire        early_flag,    // early press detected
    // ---- LCD driver interface ----
    output reg         lcd_wr_en,
    output reg         lcd_line_sel,
    output reg  [3:0]  lcd_col,
    output reg  [7:0]  lcd_char,
    input  wire        lcd_busy
);

    //=========================================================================
    // Message ROM: for each controller state, define line1[0:15] + line2[0:15]
    // We store messages as 32 ASCII characters (line1 concatenated with line2)
    //=========================================================================
    // Total states: 11  (S_IDLE through S_AVG_DISPLAY)
    // Each message: 32 chars = 256 bits
    // We store only static part; dynamic fields (numbers) are inserted at
    // write time.
    //=========================================================================

    // Messages for line 1 (16 chars each)
    function [127:0] get_line1;
        input [3:0] st;
        begin
            case (st)
                //                "................"  (16 columns)
                4'd0:  get_line1 = "Reaction Test   ";   // S_IDLE
                4'd1:  get_line1 = "Get Ready...    ";   // S_COUNTDOWN
                4'd2:  get_line1 = "Waiting...      ";   // S_WAIT_RANDOM
                4'd3:  get_line1 = ">>> REACT! <<<  ";   // S_STIMULUS
                4'd4:  get_line1 = ">>> REACT! <<<  ";   // S_WAIT_RESP
                4'd5:  get_line1 = "Measuring...    ";   // S_CHECK_RESULT
                4'd6:  get_line1 = "Trial _: ___ms  ";   // S_SHOW_RESULT
                4'd7:  get_line1 = "Next trial...   ";   // S_NEXT_TEST
                4'd8:  get_line1 = "Calculating avg ";   // S_AVG_CALC
                4'd9:  get_line1 = "Average: ___ms  ";   // S_AVG_DISPLAY
                4'd10: get_line1 = ">>> TOO EARLY!  ";   // S_EARLY_WARN
                default: get_line1 = "                ";
            endcase
        end
    endfunction

    function [127:0] get_line2;
        input [3:0] st;
        begin
            case (st)
                4'd0:  get_line2 = "Press KEY1      ";   // S_IDLE
                4'd1:  get_line2 = "  3  .  2  .  1  ";   // S_COUNTDOWN
                4'd2:  get_line2 = "Trial _ of 5    ";   // S_WAIT_RANDOM
                4'd3:  get_line2 = "Press KEY2 NOW! ";   // S_STIMULUS
                4'd4:  get_line2 = "Press KEY2 NOW! ";   // S_WAIT_RESP
                4'd5:  get_line2 = "Please wait...  ";   // S_CHECK_RESULT
                4'd6:  get_line2 = "                ";   // S_SHOW_RESULT
                4'd7:  get_line2 = "                ";   // S_NEXT_TEST
                4'd8:  get_line2 = "Please wait...  ";   // S_AVG_CALC
                4'd9:  get_line2 = "Press KEY1      ";   // S_AVG_DISPLAY
                4'd10: get_line2 = "Wait 4 stimulus ";   // S_EARLY_WARN
                default: get_line2 = "                ";
            endcase
        end
    endfunction

    //=========================================================================
    // Character-by-character write sequencer
    //=========================================================================
    localparam W_IDLE    = 3'd0;
    localparam W_START   = 3'd1;
    localparam W_WAIT    = 3'd2;
    localparam W_OV      = 3'd3;   // write the dynamic number over the template
    localparam W_OV_WAIT = 3'd4;

    reg [2:0]  wstate;
    reg [4:0]  char_ptr;       // 0..31: which char in the 32-char message
    reg [2:0]  ov_ptr;         // 0..3: which dynamic field
    reg [3:0]  ov_state;       // ctrl_state latched while the message is drawn
    reg [3:0]  last_state;     // previous ctrl_state, for change detection
    reg [127:0] cur_line1, cur_line2;

    // States that carry a number: 6 = trial result, 9 = average
    wire show_number = (ov_state == 4'd6) || (ov_state == 4'd9);
    wire is_average  = (ov_state == 4'd9);

    // State change detection
    wire state_changed;
    assign state_changed = (ctrl_state != last_state);

    //=========================================================================
    // Main sequencer
    //=========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wstate       <= W_IDLE;
            char_ptr     <= 5'd0;
            ov_ptr       <= 3'd0;
            ov_state     <= 4'd0;
            last_state   <= 4'd0;
            lcd_wr_en    <= 1'b0;
            lcd_line_sel <= 1'b0;
            lcd_col      <= 4'd0;
            lcd_char     <= 8'h20;     // space
        end else begin
            // Default: deassert write strobe
            lcd_wr_en <= 1'b0;
            last_state <= ctrl_state;

            case (wstate)
                W_IDLE: begin
                    char_ptr <= 5'd0;
                    if (state_changed) begin
                        // Load the new message
                        cur_line1 <= get_line1(ctrl_state);
                        cur_line2 <= get_line2(ctrl_state);
                        ov_state  <= ctrl_state;
                        ov_ptr    <= 3'd0;
                        wstate    <= W_START;
                    end
                end

                W_START: begin
                    if (!lcd_busy) begin
                        // Determine which character to write
                        if (char_ptr < 16) begin
                            // Line 1
                            lcd_line_sel <= 1'b0;
                            lcd_col      <= char_ptr[3:0];
                            // Extract the char from cur_line1 (big-endian: ptr 0 = MSB)
                            lcd_char     <= cur_line1[127 - char_ptr*8 -: 8];
                        end else if (char_ptr < 32) begin
                            // Line 2
                            lcd_line_sel <= 1'b1;
                            lcd_col      <= (char_ptr - 16);
                            lcd_char     <= cur_line2[127 - (char_ptr-16)*8 -: 8];
                        end

                        // Handle dynamic fields (replace '_' placeholders)
                        // (simplified: we write the template as-is; dynamic
                        //  values are shown on 7-seg display instead)

                        lcd_wr_en <= 1'b1;
                        wstate    <= W_WAIT;
                    end
                end

                W_WAIT: begin
                    // Wait for busy to assert (acknowledging the write),
                    // then wait for it to deassert
                    if (!lcd_busy) begin
                        if (char_ptr < 31) begin
                            char_ptr <= char_ptr + 5'd1;
                            wstate   <= W_START;
                        end else begin
                            // All 32 characters written; overlay the number if any
                            ov_ptr <= 3'd0;
                            wstate <= show_number ? W_OV : W_IDLE;
                        end
                    end
                end

                // ---- Overlay: put the actual number where the template has '_' ----
                W_OV: begin
                    if (!lcd_busy) begin
                        lcd_line_sel <= 1'b0;
                        if (is_average) begin
                            // "Average: ___ms  " -> cols 9,10,11
                            case (ov_ptr)
                                3'd0: begin
                                    lcd_col  <= 4'd9;
                                    lcd_char <= (bcd_value[11:8] == 4'd0) ? 8'h20
                                              : (8'h30 + {4'd0, bcd_value[11:8]});
                                end
                                3'd1: begin
                                    lcd_col  <= 4'd10;
                                    lcd_char <= 8'h30 + {4'd0, bcd_value[7:4]};
                                end
                                default: begin
                                    lcd_col  <= 4'd11;
                                    lcd_char <= 8'h30 + {4'd0, bcd_value[3:0]};
                                end
                            endcase
                        end else begin
                            // "Trial _: ___ms  " -> col 6 = trial no, cols 9..11 = ms
                            case (ov_ptr)
                                3'd0: begin
                                    lcd_col  <= 4'd6;
                                    lcd_char <= 8'h30 + {5'd0, trial_idx} + 8'd1;
                                end
                                3'd1: begin
                                    lcd_col  <= 4'd9;
                                    lcd_char <= (bcd_value[11:8] == 4'd0) ? 8'h20
                                              : (8'h30 + {4'd0, bcd_value[11:8]});
                                end
                                3'd2: begin
                                    lcd_col  <= 4'd10;
                                    lcd_char <= 8'h30 + {4'd0, bcd_value[7:4]};
                                end
                                default: begin
                                    lcd_col  <= 4'd11;
                                    lcd_char <= 8'h30 + {4'd0, bcd_value[3:0]};
                                end
                            endcase
                        end
                        lcd_wr_en <= 1'b1;
                        ov_ptr    <= ov_ptr + 3'd1;
                        wstate    <= W_OV_WAIT;
                    end
                end

                W_OV_WAIT: begin
                    if (!lcd_busy) begin
                        if (ov_ptr > (is_average ? 3'd2 : 3'd3))
                            wstate <= W_IDLE;
                        else
                            wstate <= W_OV;
                    end
                end

                default: wstate <= W_IDLE;
            endcase
        end
    end

endmodule