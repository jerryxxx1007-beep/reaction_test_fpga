//=============================================================================
// Module  : vga_stroop.v
// Project : Module 2 - Stroop colour-word test, VGA output
// Target  : Terasic DE2-115 (Cyclone IV E EP4CE115F29C7)
// Function: 640x480@60 VGA renderer.
//
//   STIMULUS page (show = 1)
//       One large KaiTi character (32x32 ROM scaled 8x -> 256x256) in the INK
//       colour; its MEANING conflicts with its COLOUR.
//
//   REPORT page (report = 1) - three 64 px rows:
//       row1 :  正确 dd 题        (correct count)
//       row2 :  错误 dd 题        (wrong count)
//       row3 :  平均 ddd ms       (average RT over CORRECT answers only)
//
//   TAUNT page (report && no_correct)
//       shown only when every trial was wrong
//=============================================================================

module vga_stroop (
    input  wire        clk50,
    input  wire        rst_n,
    input  wire [1:0]  word_color,   // 0=red 1=blue 2=green 3=yellow
    input  wire [1:0]  ink_color,    // colour to draw the character in
    input  wire        show,         // stimulus page active
    input  wire        report,       // report page active
    input  wire [11:0] avg_bcd,      // average RT, 3 BCD digits
    input  wire [7:0]  cnt_bcd,      // correct count, 2 BCD digits
    input  wire [7:0]  wrong_bcd,    // wrong count, 2 BCD digits
    input  wire        no_correct,   // 1 = every answer was wrong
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

    //------------------------------------------------------------------
    // Timing
    //------------------------------------------------------------------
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

    assign vga_sync_n = 1'b1;

    //------------------------------------------------------------------
    // STIMULUS page: one 32x32 glyph scaled 8x, centred (256x256)
    //------------------------------------------------------------------
    wire [9:0] sx = x - 10'd192;
    wire [9:0] sy = y - 10'd112;

    wire in_char = (x >= 10'd192) && (x < 10'd448) &&
                   (y >= 10'd112) && (y < 10'd368);

    wire [4:0] spx = sx[7:3];
    wire [4:0] spy = sy[7:3];

    wire [31:0] stim_bits;
    cjk_glyph u_glyph_stim (
        .c    ({3'd0, word_color}),
        .row  (spy),
        .bits (stim_bits)
    );

    wire stim_pix = show && in_char && stim_bits[31 - spx];

    //------------------------------------------------------------------
    // REPORT rows: glyph cells are 64x64 px (32x32 ROM scaled 2x)
    //   row1 y=120, 7 cells, x0=96   正确 dd 题
    //   row2 y=208, 7 cells, x0=96   错误 dd 题
    //   row3 y=296, 9 cells, x0=32   平均 ddd ms
    //------------------------------------------------------------------
    localparam Y1 = 10'd120;
    localparam Y2 = 10'd208;
    localparam Y3 = 10'd296;
    localparam X7 = 10'd96;    // 7 cells  = 448 px
    localparam X9 = 10'd32;    // 9 cells  = 576 px

    wire [9:0] rxa = x - X7;
    wire [9:0] rxb = x - X7;
    wire [9:0] rxc = x - X9;

    wire in_row1 = (x >= X7) && (x < X7 + 10'd448) && (y >= Y1) && (y < Y1 + 10'd64);
    wire in_row2 = (x >= X7) && (x < X7 + 10'd448) && (y >= Y2) && (y < Y2 + 10'd64);
    wire in_row3 = (x >= X9) && (x < X9 + 10'd576) && (y >= Y3) && (y < Y3 + 10'd64);

    wire [3:0] n1 = rxa[9:6];
    wire [3:0] n2 = rxb[9:6];
    wire [3:0] n3 = rxc[9:6];
    wire [4:0] p1 = rxa[5:1];
    wire [4:0] p2 = rxb[5:1];
    wire [4:0] p3 = rxc[5:1];

    // row1: 正 确 _ dd _ 题
    reg [4:0] c1;
    reg       b1;
    always @(*) begin
        b1 = 1'b0;
        case (n1)
            4'd0:    c1 = 5'd18;                    // zheng
            4'd1:    c1 = 5'd19;                    // que
            4'd2:    begin c1 = 5'd0; b1 = 1'b1; end
            4'd3:    c1 = 5'd6 + cnt_bcd[7:4];
            4'd4:    c1 = 5'd6 + cnt_bcd[3:0];
            4'd5:    begin c1 = 5'd0; b1 = 1'b1; end
            4'd6:    c1 = 5'd20;                    // ti
            default: begin c1 = 5'd0; b1 = 1'b1; end
        endcase
    end

    // row2: 错 误 _ dd _ 题
    reg [4:0] c2;
    reg       b2;
    always @(*) begin
        b2 = 1'b0;
        case (n2)
            4'd0:    c2 = 5'd29;                    // cuo
            4'd1:    c2 = 5'd30;                    // wu
            4'd2:    begin c2 = 5'd0; b2 = 1'b1; end
            4'd3:    c2 = 5'd6 + wrong_bcd[7:4];
            4'd4:    c2 = 5'd6 + wrong_bcd[3:0];
            4'd5:    begin c2 = 5'd0; b2 = 1'b1; end
            4'd6:    c2 = 5'd20;                    // ti
            default: begin c2 = 5'd0; b2 = 1'b1; end
        endcase
    end

    // row3: 平 均 _ ddd _ m s
    reg [4:0] c3;
    reg       b3;
    always @(*) begin
        b3 = 1'b0;
        case (n3)
            4'd0:    c3 = 5'd4;                     // ping
            4'd1:    c3 = 5'd5;                     // jun
            4'd2:    begin c3 = 5'd0; b3 = 1'b1; end
            4'd3:    c3 = 5'd6 + avg_bcd[11:8];
            4'd4:    c3 = 5'd6 + avg_bcd[7:4];
            4'd5:    c3 = 5'd6 + avg_bcd[3:0];
            4'd6:    begin c3 = 5'd0; b3 = 1'b1; end
            4'd7:    c3 = 5'd16;                    // m
            default: c3 = 5'd17;                    // s
        endcase
    end

    wire [31:0] bits1, bits2, bits3;
    cjk_glyph u_g1 (.c(c1), .row((y - Y1) >> 1), .bits(bits1));
    cjk_glyph u_g2 (.c(c2), .row((y - Y2) >> 1), .bits(bits2));
    cjk_glyph u_g3 (.c(c3), .row((y - Y3) >> 1), .bits(bits3));

    //------------------------------------------------------------------
    // TAUNT row (all answers wrong): 8 cells, x0 = 64, y = 208
    //------------------------------------------------------------------
    localparam XT = 10'd64;
    localparam YT = 10'd208;

    wire [9:0] rxt = x - XT;
    wire in_taunt = (x >= XT) && (x < XT + 10'd512) &&
                    (y >= YT) && (y < YT + 10'd64);

    wire [3:0] nt = rxt[9:6];
    wire [4:0] pt = rxt[5:1];

    reg [4:0] ct;
    reg       bt;
    always @(*) begin
        bt = 1'b0;
        ct = 5'd21 + nt;                 // glyphs 21..28
        if (nt > 4'd7) bt = 1'b1;
    end

    wire [31:0] bitsT;
    cjk_glyph u_gT (.c(ct), .row((y - YT) >> 1), .bits(bitsT));

    //------------------------------------------------------------------
    // Compose report pixels
    //------------------------------------------------------------------
    wire rep_pix = report &&
                   ( no_correct
                     ? (in_taunt && !bt && bitsT[31 - pt])
                     : ((in_row1 && !b1 && bits1[31 - p1]) ||
                        (in_row2 && !b2 && bits2[31 - p2]) ||
                        (in_row3 && !b3 && bits3[31 - p3])) );

    //------------------------------------------------------------------
    // Always-on markers (so the VGA link can be checked when idle)
    //------------------------------------------------------------------
    wire alive_marker = (x < 10'd24) && (y < 10'd24);
    wire frame = (x < 10'd4) || (x > 10'd635) || (y < 10'd4) || (y > 10'd475);

    //------------------------------------------------------------------
    // Ink colour
    //------------------------------------------------------------------
    reg [7:0] ink_r, ink_g, ink_b;
    always @(*) begin
        case (ink_color)
            2'd0:    begin ink_r = 8'hFF; ink_g = 8'h00; ink_b = 8'h00; end
            2'd1:    begin ink_r = 8'h00; ink_g = 8'h00; ink_b = 8'hFF; end
            2'd2:    begin ink_r = 8'h00; ink_g = 8'hFF; ink_b = 8'h00; end
            default: begin ink_r = 8'hFF; ink_g = 8'hFF; ink_b = 8'h00; end
        endcase
    end

    reg [7:0] out_r, out_g, out_b;
    always @(*) begin
        if (!active) begin
            out_r = 8'h00; out_g = 8'h00; out_b = 8'h00;
        end else if (stim_pix) begin
            out_r = ink_r; out_g = ink_g; out_b = ink_b;
        end else if (rep_pix) begin
            out_r = 8'hFF; out_g = 8'hFF; out_b = 8'hFF;
        end else if (alive_marker) begin
            out_r = 8'hFF; out_g = 8'hFF; out_b = 8'hFF;
        end else if (frame) begin
            out_r = 8'h20; out_g = 8'h20; out_b = 8'h20;
        end else begin
            out_r = 8'h00; out_g = 8'h00; out_b = 8'h00;
        end
    end

    assign vga_r = out_r;
    assign vga_g = out_g;
    assign vga_b = out_b;

endmodule