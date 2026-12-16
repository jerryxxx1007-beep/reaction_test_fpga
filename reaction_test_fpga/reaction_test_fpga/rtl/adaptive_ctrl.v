//=============================================================================
// Module  : adaptive_ctrl.v
// Project : Module 4 ??Adaptive Difficulty Adjustment
// Target  : ALTERA Cyclone IV EP4CE10F17C8N / DE2-115
// Function: Tracks user performance and adjusts test difficulty in real time.
//           Difficulty levels affect:
//             - stimulus available time (window_ms)
//             - interference ratio (Stroop incongruent %)
//             - task switching frequency
//=============================================================================

module adaptive_ctrl (
    input  wire        clk, rst_n,
    // ---- Performance inputs (from test module) ----
    input  wire        trial_valid,     // a trial just completed
    input  wire        trial_correct,   // was the answer correct?
    input  wire [15:0] trial_rt,        // reaction time in ms
    // ---- Difficulty outputs ----
    output reg  [2:0]  diff_level,      // 0(easy) ~ 5(hard)
    output reg  [15:0] stimulus_window, // max time allowed for response (ms)
    output reg  [3:0]  interference_pct,// % of incongruent trials (Stroop)
    output reg         reduce_stimulus,  // flag: shorten stimulus duration
    // ---- Statistics ----
    output reg  [7:0]  recent_accuracy, // percentage (0-100)
    output reg  [15:0] avg_rt_recent    // avg RT of last 5 trials
);

    //=========================================================================
    // Difficulty levels: 0 (easiest) to 5 (hardest)
    //=========================================================================
    // Level | Window(ms) | Interference% | Stimulus duration
    //   0   |   5000     |     20%       |    normal
    //   1   |   4000     |     40%       |    normal
    //   2   |   3000     |     60%       |    shorter
    //   3   |   2000     |     70%       |    shorter
    //   4   |   1500     |     80%       |    very short
    //   5   |   1000     |     90%       |    very short

    //=========================================================================
    // Sliding window: track last 10 trials
    //=========================================================================
    localparam WIN_SIZE = 10;
    reg         correct_hist [0:WIN_SIZE-1];
    reg [15:0]  rt_hist      [0:WIN_SIZE-1];
    reg [3:0]   hist_idx;
    reg [4:0]   total_correct;
    reg [15:0]  total_rt;
    reg [3:0]   num_tracked;    // how many trials tracked so far

    //=========================================================================
    // Performance evaluation
    //   A variable divider cannot meet 50 MHz here, so division by n (1..10)
    //   is done as a multiply by round(65536/n) followed by >>16.
    //=========================================================================
    function [17:0] recip;          // 2^16 / n
        input [3:0] n;
        begin
            case (n)
                4'd1:    recip = 18'd65536;
                4'd2:    recip = 18'd32768;
                4'd3:    recip = 18'd21845;
                4'd4:    recip = 18'd16384;
                4'd5:    recip = 18'd13107;
                4'd6:    recip = 18'd10923;
                4'd7:    recip = 18'd9362;
                4'd8:    recip = 18'd8192;
                4'd9:    recip = 18'd7282;
                default: recip = 18'd6553;   // n = 10
            endcase
        end
    endfunction

    function [39:0] div_scale;      // (val / n) * 65536 / 65536
        input [31:0] val;
        input [3:0]  n;
        begin
            div_scale = ({8'd0, val} * {22'd0, recip(n)} + 40'd32768) >> 16;  // round to nearest
        end
    endfunction

    wire [7:0] accuracy_pct;
    assign accuracy_pct = (num_tracked > 0)
        ? div_scale(total_correct * 32'd100, num_tracked)
        : 8'd100;

    integer i;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            diff_level      <= 3'd2;    // start at medium
            stimulus_window <= 16'd3000;
            interference_pct <= 4'd6;    // 60%
            reduce_stimulus <= 1'b0;
            recent_accuracy <= 8'd100;
            avg_rt_recent   <= 16'd0;
            hist_idx        <= 4'd0;
            total_correct   <= 5'd0;
            total_rt        <= 16'd0;
            num_tracked     <= 4'd0;
            for (i = 0; i < WIN_SIZE; i = i + 1) begin
                correct_hist[i] <= 1'b1;
                rt_hist[i]      <= 16'd250;
            end
        end else begin
            if (trial_valid) begin
                // Sliding-window bookkeeping.
                // NOTE: "remove oldest" and "add new" are merged into ONE
                // assignment per register. Two non-blocking assignments to the
                // same reg in one always block would silently drop the first
                // one, making total_correct / total_rt grow forever (accuracy
                // then exceeds 100%).
                total_correct <= total_correct
                                 + (trial_correct ? 5'd1 : 5'd0)
                                 - (((num_tracked >= WIN_SIZE) && correct_hist[hist_idx]) ? 5'd1 : 5'd0);

                total_rt      <= total_rt
                                 + trial_rt
                                 - ((num_tracked >= WIN_SIZE) ? rt_hist[hist_idx] : 16'd0);

                if (num_tracked < WIN_SIZE)
                    num_tracked <= num_tracked + 4'd1;

                correct_hist[hist_idx] <= trial_correct;
                rt_hist[hist_idx]      <= trial_rt;

                hist_idx <= (hist_idx == WIN_SIZE-1) ? 4'd0 : hist_idx + 4'd1;

                // Compute recent stats (reciprocal multiply, see div_scale above)
                if (num_tracked >= 5) begin
                    recent_accuracy <= accuracy_pct;
                    avg_rt_recent   <= div_scale({16'd0, total_rt}, num_tracked);
                end

                // ---- Difficulty adjustment ----
                if (num_tracked >= 5) begin  // wait for enough data
                    if (accuracy_pct > 95 && diff_level < 5) begin
                        // Performance >95%: increase difficulty
                        diff_level <= diff_level + 3'd1;
                    end else if (accuracy_pct < 80 && diff_level > 0) begin
                        // Performance <80%: decrease difficulty
                        diff_level <= diff_level - 3'd1;
                    end
                    // else keep current level (80-95%)
                end
            end

            // Map difficulty level to parameters
            case (diff_level)
                3'd0: begin stimulus_window <= 16'd5000; interference_pct <= 4'd2; reduce_stimulus <= 1'b0; end
                3'd1: begin stimulus_window <= 16'd4000; interference_pct <= 4'd4; reduce_stimulus <= 1'b0; end
                3'd2: begin stimulus_window <= 16'd3000; interference_pct <= 4'd6; reduce_stimulus <= 1'b0; end
                3'd3: begin stimulus_window <= 16'd2000; interference_pct <= 4'd7; reduce_stimulus <= 1'b1; end
                3'd4: begin stimulus_window <= 16'd1500; interference_pct <= 4'd8; reduce_stimulus <= 1'b1; end
                3'd5: begin stimulus_window <= 16'd1000; interference_pct <= 4'd9; reduce_stimulus <= 1'b1; end
                default: begin stimulus_window <= 16'd3000; interference_pct <= 4'd6; reduce_stimulus <= 1'b0; end
            endcase
        end
    end

endmodule