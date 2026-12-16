//=============================================================================
// Module  : button_debounce.v
// Project : Visual Reaction Speed Test (Module 1)
// Target  : ALTERA Cyclone IV EP4CE10F17C8N / ED2-115 Board
// Function: Mechanical button debounce with ~20ms stable window.
//           Outputs a single-cycle pulse on both press and release edges.
//=============================================================================

module button_debounce (
    input  wire clk,              // 50MHz system clock
    input  wire rst_n,            // asynchronous reset, active low
    input  wire button_raw,       // raw button input (noisy)
    output wire button_stable,    // debounced stable level
    output wire press_pulse,      // single-cycle pulse on press (0→1)
    output wire release_pulse     // single-cycle pulse on release (1→0)
);

    //=========================================================================
    // Parameters
    //=========================================================================
    localparam CLK_FREQ        = 50_000_000;
    // 20ms debounce window = 1,000,000 cycles at 50MHz
    localparam DEBOUNCE_LIMIT  = CLK_FREQ / 50;   // 20ms → 1,000,000
    localparam COUNTER_WIDTH   = 20;               // ceil(log2(1,000,000)) = 20

    //=========================================================================
    // Synchronizer (2-stage flip-flop) to avoid metastability
    //=========================================================================
    reg sync_0;
    reg sync_1;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sync_0 <= 1'b0;
            sync_1 <= 1'b0;
        end else begin
            sync_0 <= button_raw;
            sync_1 <= sync_0;
        end
    end

    //=========================================================================
    // Debounce counter
    //=========================================================================
    reg [COUNTER_WIDTH-1:0] counter;
    reg                     stable_out;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            counter    <= {COUNTER_WIDTH{1'b0}};
            stable_out <= 1'b0;
        end else begin
            if (sync_1 != stable_out) begin
                // Input changed → count until stable
                if (counter >= DEBOUNCE_LIMIT) begin
                    // Signal stable for long enough → accept the change
                    stable_out <= sync_1;
                    counter    <= {COUNTER_WIDTH{1'b0}};
                end else begin
                    counter <= counter + 1'b1;
                end
            end else begin
                // Input matches stable output → reset counter
                counter <= {COUNTER_WIDTH{1'b0}};
            end
        end
    end

    assign button_stable = stable_out;

    //=========================================================================
    // Edge detection
    //=========================================================================
    reg stable_d;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            stable_d <= 1'b0;
        else
            stable_d <= stable_out;
    end

    assign press_pulse   =  stable_out && ~stable_d;   // rising edge
    assign release_pulse = ~stable_out &&  stable_d;   // falling edge

endmodule