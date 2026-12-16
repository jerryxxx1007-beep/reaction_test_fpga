//=============================================================================
// Module  : seg7_driver.v  (revised for ED2-115: 8 independent digits)
// Project : Visual Reaction Speed Test (Module 1)
// Target  : ALTERA Cyclone IV EP4CE10F17C8N / ED2-115 Board
// Function: 8 parallel 7-segment decoders. Each of the 8 HEX displays on the
//           ED2-115 has its own dedicated segment pins (non-multiplexed).
//           Converts 32-bit display_data (8 digits × 4 bits) into 8 sets of
//           7-segment outputs with per-digit blank control.
//=============================================================================

module seg7_driver (
    input  wire [31:0] display_data,   // 8 digits × 4 bits
                                       // display_data[31:28] = HEX7 (leftmost)
                                       // display_data[3:0]    = HEX0 (rightmost)
    input  wire [7:0]  blank_mask,     // per-digit blank: 1 = blank that digit
    input  wire [7:0]  dp_mask,        // per-digit decimal point: 1 = DP on
    // ---- 8 independent 7-segment outputs ----
    output wire [6:0]  hex0,           // segments for digit 0 (rightmost)
    output wire [6:0]  hex1,
    output wire [6:0]  hex2,
    output wire [6:0]  hex3,
    output wire [6:0]  hex4,
    output wire [6:0]  hex5,
    output wire [6:0]  hex6,
    output wire [6:0]  hex7,           // segments for digit 7 (leftmost)
    output wire [7:0]  dp_out          // decimal point per digit
);

    //=========================================================================
    // Segment decoder function
    //   seg[6:0] = {g, f, e, d, c, b, a}  — active low for common anode
    //       a
    //     f   b
    //       g
    //     e   c
    //       d    + dp
    //=========================================================================
    function [6:0] seg_decode;
        input [3:0] val;
        input       blank;
        begin
            if (blank)
                seg_decode = 7'b111_1111;   // all off
            else begin
                case (val)
                    4'h0: seg_decode = 7'b100_0000;   // "0"
                    4'h1: seg_decode = 7'b111_1001;   // "1"
                    4'h2: seg_decode = 7'b010_0100;   // "2"
                    4'h3: seg_decode = 7'b011_0000;   // "3"
                    4'h4: seg_decode = 7'b001_1001;   // "4"
                    4'h5: seg_decode = 7'b001_0010;   // "5"
                    4'h6: seg_decode = 7'b000_0010;   // "6"
                    4'h7: seg_decode = 7'b111_1000;   // "7"
                    4'h8: seg_decode = 7'b000_0000;   // "8"
                    4'h9: seg_decode = 7'b001_0000;   // "9"
                    4'hA: seg_decode = 7'b000_1000;   // "A"
                    4'hB: seg_decode = 7'b000_0011;   // "b"
                    4'hC: seg_decode = 7'b100_0110;   // "C"
                    4'hD: seg_decode = 7'b010_0001;   // "d"
                    4'hE: seg_decode = 7'b000_0110;   // "E"
                    4'hF: seg_decode = 7'b000_1110;   // "F"
                endcase
            end
        end
    endfunction

    //=========================================================================
    // Apply decoder to each digit
    //=========================================================================
    assign hex0 = seg_decode(display_data[3:0],    blank_mask[0]);
    assign hex1 = seg_decode(display_data[7:4],    blank_mask[1]);
    assign hex2 = seg_decode(display_data[11:8],   blank_mask[2]);
    assign hex3 = seg_decode(display_data[15:12],  blank_mask[3]);
    assign hex4 = seg_decode(display_data[19:16],  blank_mask[4]);
    assign hex5 = seg_decode(display_data[23:20],  blank_mask[5]);
    assign hex6 = seg_decode(display_data[27:24],  blank_mask[6]);
    assign hex7 = seg_decode(display_data[31:28],  blank_mask[7]);

    // Decimal point: active low for common anode
    assign dp_out = ~dp_mask;

endmodule