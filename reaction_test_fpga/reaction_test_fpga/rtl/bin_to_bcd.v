//=============================================================================
// Module  : bin_to_bcd.v
// Project : Reaction Test Suite (shared)
// Target  : ALTERA Cyclone IV EP4CE10F17C8N / DE2-115
// Function: 16-bit binary to 5-digit BCD converter (double-dabble algorithm).
//           Converts reaction time in ms (0-9999) to 5 BCD digits for
//           decimal display on 7-segment LEDs.
//=============================================================================

module bin_to_bcd (
    input  wire [15:0] bin,          // 16-bit binary input (0-9999 valid)
    output wire [19:0] bcd           // 5 BCD digits × 4 bits = 20 bits
                                     // bcd[19:16]=10k, bcd[15:12]=1k,
                                     // bcd[11:8]=100,  bcd[7:4]=10, bcd[3:0]=1
);

    //=========================================================================
    // Double-dabble (shift-add-3) — purely combinational for 16 bits
    //=========================================================================
    reg [35:0] scratch;   // 16-bit binary (lsb) + 20-bit BCD (msb) = 36 bits

    integer i;
    always @(*) begin
        scratch = {20'd0, bin};   // BCD part = 0, binary part = input

        for (i = 0; i < 16; i = i + 1) begin
            // Add 3 to each BCD digit if ≥ 5
            if (scratch[19:16] >= 5) scratch[19:16] = scratch[19:16] + 3;
            if (scratch[23:20] >= 5) scratch[23:20] = scratch[23:20] + 3;
            if (scratch[27:24] >= 5) scratch[27:24] = scratch[27:24] + 3;
            if (scratch[31:28] >= 5) scratch[31:28] = scratch[31:28] + 3;
            if (scratch[35:32] >= 5) scratch[35:32] = scratch[35:32] + 3;

            // Shift left by 1
            scratch = scratch << 1;
        end
    end

    assign bcd = scratch[35:16];   // top 20 bits are BCD result

endmodule