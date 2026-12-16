//=============================================================================
// Module  : buzzer_pwm.v
// Project : Module 3 — Audio-Visual Dual Attention Test
// Target  : ALTERA Cyclone IV EP4CE10F17C8N / DE2-115
// Function: Generates PWM square wave for passive buzzer at selectable
//           frequencies: 440Hz (low), 880Hz (mid), 1760Hz (high), OFF.
//=============================================================================

module buzzer_pwm (
    input  wire        clk,           // 50MHz
    input  wire        rst_n,
    input  wire [1:0]  freq_sel,      // 0=OFF, 1=440Hz, 2=880Hz, 3=1760Hz
    output reg         buzzer_out     // PWM output (connect to buzzer pin)
);

    //=========================================================================
    // Frequency calculation: period = 50_000_000 / freq / 2 (half-period)
    //=========================================================================
    // 440Hz:  period = 113636 cycles → half = 56818
    // 880Hz:  period = 56818  cycles → half = 28409
    // 1760Hz: period = 28409  cycles → half = 14204
    localparam HP_440  = 17'd56_818;
    localparam HP_880  = 17'd28_409;
    localparam HP_1760 = 17'd14_204;

    reg [16:0] counter;
    reg [16:0] half_period;

    always @(*) begin
        case (freq_sel)
            2'd1: half_period = HP_440;
            2'd2: half_period = HP_880;
            2'd3: half_period = HP_1760;
            default: half_period = 17'd0;  // OFF
        endcase
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            counter    <= 17'd0;
            buzzer_out <= 1'b0;
        end else begin
            if (freq_sel == 2'd0) begin
                counter    <= 17'd0;
                buzzer_out <= 1'b0;
            end else begin
                if (counter >= half_period) begin
                    counter    <= 17'd0;
                    buzzer_out <= ~buzzer_out;
                end else begin
                    counter <= counter + 17'd1;
                end
            end
        end
    end

endmodule