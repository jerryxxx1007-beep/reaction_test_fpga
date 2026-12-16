//=============================================================================
// Module  : vga_stroop.v
// Project : Module 2 - Stroop colour-word test, VGA output
// Target  : Terasic DE2-115 (Cyclone IV E EP4CE115F29C7)
// Function: 640x480@60 renderer.
//
//   A 40x30 grid of 16x16 cells carries the text; the stroke test word is a
//   256x256 block at (192,112) made of 4 characters of 64x64 (ROM scaled 8x).
//
//   page 0  IDLE      任务二 色词干扰测试
//   page 1  STIMULUS  the WORD drawn in the INK colour.  While the response
//                     window is open, nine line markers in the ink colour
//                     stand in for it (reveal_word = 0); after the answer the
//                     word stays on screen (reveal_word = 1).
//   page 2  RESULT    same word + 对/错
//   page 3  REPORT    一致 / 不一致 / 干扰效应 / 平均  (each with ms)
//
//   WHY NO YELLOW WAS EVER SHOWN BY THE OLD CODE:
//     the stimulus glyph index came from the INK colour, and the old glyph ROM
//     contained no 黄 entry at all (index 3 was blank), so ink = yellow drew
//     nothing.  Here the word glyph is ALWAYS word_color + k (k = 0..3), i.e.
//     红/蓝/绿/黄 are fixed ROM entries, and only the ink colour (a pure RGB
//     mux) changes.  Yellow therefore cannot disappear.
//=============================================================================

module vga_stroop (
    input  wire        clk50,
    input  wire        rst_n,
    // ---- test data ----
    input  wire [2:0]  page,          // 0 idle, 1 stimulus, 2 result, 3 report
    input  wire [1:0]  word_color,    // 0 red 1 blue 2 green 3 yellow
    input  wire [1:0]  ink_color,     // ink colour of the word
    input  wire        reveal_word,   // 1 = word, 0 = line markers
    input  wire [1:0]  judge,         // 1 right, 2 wrong, 3 timeout
    input  wire [7:0]  trial_no,      // 1..NUM_TRIALS
    input  wire [15:0] rt_ms,
    input  wire [15:0] avg_cong,
    input  wire [15:0] avg_incong,
    input  wire [15:0] avg_all,
    input  wire [15:0] interference,  // magnitude of 不一致 - 一致
    // ---- VGA / ADV7123 ----
    output wire [7:0]  vga_r,
    output wire [7:0]  vga_g,
    output wire [7:0]  vga_b,
    output wire        vga_clk,
    output wire        vga_hs,
    output wire        vga_vs,
    output wire        vga_blank_n,
    output wire        vga_sync_n
);

    assign vga_sync_n = 1'b1;

    //=====================================================================
    // Timing
    //=====================================================================
    wire [9:0] x, y;
    wire       active;

    vga_timing u_timing (
        .clk50   (clk50),
        .rst_n   (rst_n),
        .x       (x),
        .y       (y),
        .active  (active),
        .vga_clk (vga_clk),
        .hsync   (vga_hs),
        .vsync   (vga_vs),
        .blank_n (vga_blank_n)
    );

    //=====================================================================
    // Glyph indices (rtl/cjk_glyph.v)
    //=====================================================================
    localparam [5:0] SP    = 6'd28;
    localparam [5:0] RED   = 6'd0;
    localparam [5:0] BLUE  = 6'd1;
    localparam [5:0] GREEN = 6'd2;
    localparam [5:0] YEL   = 6'd3;
    localparam [5:0] PING  = 6'd4;
    localparam [5:0] JUN   = 6'd5;
    localparam [5:0] DIG   = 6'd6;    // DIG + digit
    localparam [5:0] M     = 6'd16;
    localparam [5:0] S     = 6'd17;
    localparam [5:0] GAN   = 6'd40;
    localparam [5:0] RAO   = 6'd41;
    localparam [5:0] YI    = 6'd42;
    localparam [5:0] ZHI   = 6'd43;
    localparam [5:0] BU    = 6'd44;
    localparam [5:0] DUI   = 6'd45;
    localparam [5:0] CUO2  = 6'd46;
    localparam [5:0] CHAO  = 6'd47;
    localparam [5:0] SHI   = 6'd48;
    localparam [5:0] DI    = 6'd49;
    localparam [5:0] TI2   = 6'd50;
    localparam [5:0] CE    = 6'd51;
    localparam [5:0] SHI2  = 6'd52;
    localparam [5:0] SE    = 6'd53;
    localparam [5:0] CI    = 6'd54;
    localparam [5:0] XUAN  = 6'd55;
    localparam [5:0] JIAN  = 6'd56;
    localparam [5:0] REN   = 6'd57;
    localparam [5:0] WU2   = 6'd58;
    localparam [5:0] ER    = 6'd59;
    localparam [5:0] XIAO  = 6'd64;
    localparam [5:0] YING  = 6'd65;
    localparam [5:0] SLASH = 6'd66;

    //=====================================================================
    // BCD of the printed numbers
    //=====================================================================
    wire [19:0] bc_trial, bc_rt, bc_cong, bc_incong, bc_all, bc_int;
    bin_to_bcd u_bc_trial  (.bin({8'd0, trial_no}),   .bcd(bc_trial));
    bin_to_bcd u_bc_rt     (.bin(rt_ms),              .bcd(bc_rt));
    bin_to_bcd u_bc_cong   (.bin(avg_cong),           .bcd(bc_cong));
    bin_to_bcd u_bc_incong (.bin(avg_incong),         .bcd(bc_incong));
    bin_to_bcd u_bc_all    (.bin(avg_all),            .bcd(bc_all));
    bin_to_bcd u_bc_int    (.bin(interference),       .bcd(bc_int));

    //=====================================================================
    // Text canvas
    //=====================================================================
    wire [5:0] col = x[9:4];        // 0..39
    wire [4:0] row = y[9:4];        // 0..29

    wire in_word = (x >= 10'd192) && (x < 10'd448) &&
                   (y >= 10'd112) && (y < 10'd368);

    // 3-digit decimal with leading-zero suppression
    function [5:0] n3;
        input [3:0] h, t, o;
        input [1:0] which;
        begin
            case (which)
                2'd0:    n3 = (h == 4'd0) ? SP : (DIG + {2'd0, h});
                2'd1:    n3 = ((h == 4'd0) && (t == 4'd0)) ? SP : (DIG + {2'd0, t});
                default: n3 = DIG + {2'd0, o};
            endcase
        end
    endfunction

    // 2-digit
    function [5:0] n2;
        input [3:0] t, o;
        input       which;
        begin
            n2 = which ? (DIG + {2'd0, o})
                       : ((t == 4'd0) ? SP : (DIG + {2'd0, t}));
        end
    endfunction

    //---------------------------------------------------------------------
    // Cell -> glyph
    //---------------------------------------------------------------------
    reg [5:0] gi;

    always @(*) begin
        gi = SP;
        if (!in_word) begin
            case (row)
                //---- header: 任务二 色词干扰测试  第 NN 题 / 20 ----------
                5'd1: case (col)
                    6'd1:  gi = REN;
                    6'd2:  gi = WU2;
                    6'd3:  gi = ER;
                    6'd5:  gi = SE;
                    6'd6:  gi = CI;
                    6'd7:  gi = GAN;
                    6'd8:  gi = RAO;
                    6'd9:  gi = CE;
                    6'd10: gi = SHI2;
                    6'd12: gi = DI;
                    6'd13: gi = n2(bc_trial[7:4], bc_trial[3:0], 1'b0);
                    6'd14: gi = n2(bc_trial[7:4], bc_trial[3:0], 1'b1);
                    6'd15: gi = TI2;
                    6'd16: gi = SLASH;
                    6'd17: gi = DIG + 4'd2;
                    6'd18: gi = DIG + 4'd0;
                    default: gi = SP;
                endcase

                //---- 一致   ddd ms --------------------------------------
                5'd8: case (col)
                    6'd8:  gi = YI;
                    6'd9:  gi = ZHI;
                    6'd15: gi = n3(bc_cong[11:8], bc_cong[7:4], bc_cong[3:0], 2'd0);
                    6'd16: gi = n3(bc_cong[11:8], bc_cong[7:4], bc_cong[3:0], 2'd1);
                    6'd17: gi = n3(bc_cong[11:8], bc_cong[7:4], bc_cong[3:0], 2'd2);
                    6'd19: gi = M;
                    6'd20: gi = S;
                    default: gi = SP;
                endcase

                //---- 不一致 ddd ms --------------------------------------
                5'd12: case (col)
                    6'd8:  gi = BU;
                    6'd9:  gi = YI;
                    6'd10: gi = ZHI;
                    6'd15: gi = n3(bc_incong[11:8], bc_incong[7:4], bc_incong[3:0], 2'd0);
                    6'd16: gi = n3(bc_incong[11:8], bc_incong[7:4], bc_incong[3:0], 2'd1);
                    6'd17: gi = n3(bc_incong[11:8], bc_incong[7:4], bc_incong[3:0], 2'd2);
                    6'd19: gi = M;
                    6'd20: gi = S;
                    default: gi = SP;
                endcase

                //---- 干扰效应 ddd ms ------------------------------------
                5'd16: case (col)
                    6'd8:  gi = GAN;
                    6'd9:  gi = RAO;
                    6'd10: gi = XIAO;
                    6'd11: gi = YING;
                    6'd15: gi = n3(bc_int[11:8], bc_int[7:4], bc_int[3:0], 2'd0);
                    6'd16: gi = n3(bc_int[11:8], bc_int[7:4], bc_int[3:0], 2'd1);
                    6'd17: gi = n3(bc_int[11:8], bc_int[7:4], bc_int[3:0], 2'd2);
                    6'd19: gi = M;
                    6'd20: gi = S;
                    default: gi = SP;
                endcase

                //---- 平均   ddd ms --------------------------------------
                5'd20: case (col)
                    6'd8:  gi = PING;
                    6'd9:  gi = JUN;
                    6'd15: gi = n3(bc_all[11:8], bc_all[7:4], bc_all[3:0], 2'd0);
                    6'd16: gi = n3(bc_all[11:8], bc_all[7:4], bc_all[3:0], 2'd1);
                    6'd17: gi = n3(bc_all[11:8], bc_all[7:4], bc_all[3:0], 2'd2);
                    6'd19: gi = M;
                    6'd20: gi = S;
                    default: gi = SP;
                endcase

                //---- reaction time under the word (result page) ---------
                5'd24: case (col)
                    6'd14: gi = n3(bc_rt[11:8], bc_rt[7:4], bc_rt[3:0], 2'd0);
                    6'd15: gi = n3(bc_rt[11:8], bc_rt[7:4], bc_rt[3:0], 2'd1);
                    6'd16: gi = n3(bc_rt[11:8], bc_rt[7:4], bc_rt[3:0], 2'd2);
                    6'd18: gi = M;
                    6'd19: gi = S;
                    default: gi = SP;
                endcase

                //---- judgement (result page) ----------------------------
                5'd26: case (col)
                    6'd18: gi = (judge == 2'd1) ? DUI : CUO2;
                    6'd19: gi = (judge == 2'd3) ? CHAO : SP;
                    6'd20: gi = (judge == 2'd3) ? SHI : SP;
                    default: gi = SP;
                endcase

                default: gi = SP;
            endcase
        end
    end

    //=====================================================================
    // Text pixels: 16 px cell shows ROM columns 6..21 and even rows 0..30
    //=====================================================================
    wire [4:0] tcol = {1'b0, x[4:1]};
    wire [4:0] trow = {1'b0, y[3:0]} << 1;

    wire [31:0] text_bits;
    cjk_glyph u_text_rom (
        .c    (gi),
        .row  (trow),
        .bits (text_bits)
    );

    wire text_pix = text_bits[31 - (tcol + 5'd6)] && !in_word;

    //=====================================================================
    // Big stroke word: 4 cells of 64 x 64, glyph scaled 8x
    //   wk  = which character (0..3)
    //   wrow= ROM row 0..31 (y[7:3])
    //   pix = ROM column x[2:0] of that row
    //=====================================================================
    wire [1:0] wk   = x[7:6];
    wire [4:0] wrow = {1'b0, y[7:3]};

    wire [5:0] word_glyph = {4'd0, word_color} + {4'd0, wk};

    wire [31:0] word_bits;
    cjk_glyph u_word_rom (
        .c    (word_glyph),
        .row  (wrow),
        .bits (word_bits)
    );

    wire word_pix = in_word && word_bits[31 - x[2:0]];

    //=====================================================================
    // Response-window markers: nine short bars, in the ink colour
    //=====================================================================
    wire mark_row = (y[5:0] >= 6'd12) && (y[5:0] <= 6'd15);
    wire mark_col = (x[9:6] >= 4'd6) && (x[9:6] <= 4'd9);
    wire mark_pix = in_word && mark_row && mark_col;

    //=====================================================================
    // Ink colour (pure RGB mux - the glyph itself never depends on it)
    //=====================================================================
    reg [7:0] ink_r, ink_g, ink_b;
    always @(*) begin
        case (ink_color)
            2'd0:    begin ink_r = 8'hFF; ink_g = 8'h00; ink_b = 8'h00; end
            2'd1:    begin ink_r = 8'h00; ink_g = 8'h60; ink_b = 8'hFF; end
            2'd2:    begin ink_r = 8'h00; ink_g = 8'hFF; ink_b = 8'h00; end
            default: begin ink_r = 8'hFF; ink_g = 8'hE0; ink_b = 8'h00; end
        endcase
    end

    //=====================================================================
    // Compose
    //=====================================================================
    reg [7:0] out_r, out_g, out_b;
    always @(*) begin
        if (!active) begin
            out_r = 8'h00; out_g = 8'h00; out_b = 8'h00;
        end else if ((word_pix && reveal_word) || (!reveal_word && mark_pix)) begin
            out_r = ink_r; out_g = ink_g; out_b = ink_b;
        end else if (text_pix) begin
            out_r = 8'hFF; out_g = 8'hFF; out_b = 8'hFF;
        end else begin
            out_r = 8'h00; out_g = 8'h00; out_b = 8'h00;
        end
    end

    assign vga_r = out_r;
    assign vga_g = out_g;
    assign vga_b = out_b;

endmodule