//=============================================================================
// Module  : vga_timing.v
// Project : Visual Reaction Speed Test (Module 1) — VGA display
// Target  : Terasic DE2-115 (Cyclone IV E EP4CE115F29C7)
// Function: 640x480 @ 60 Hz VGA timing generator.
//
//   Pixel clock 25 MHz is derived from the 50 MHz system clock by toggling
//   (640x480@60 needs 25.175 MHz; 25.000 MHz gives ~59.5 Hz, accepted by
//   essentially every monitor).
//
//   Counters advance on pix_en (one 50 MHz cycle every second cycle), so the
//   whole design stays in the 50 MHz clock domain and no gated clock is used.
//=============================================================================

module vga_timing (
    input  wire        clk50,
    input  wire        rst_n,
    // ---- to the pixel generator ----
    output wire [9:0]  x,            // visible-area X (0..639)
    output wire [9:0]  y,            // visible-area Y (0..479)
    output wire        active,       // inside the visible area
    // ---- to the DAC ----
    output wire        vga_clk,      // 25 MHz pixel clock
    output wire        hsync,
    output wire        vsync,
    output wire        blank_n
);

    //------------------------------------------------------------------
    // 25 MHz pixel enable / pixel clock
    //------------------------------------------------------------------
    reg pix_clk_r;
    always @(posedge clk50 or negedge rst_n) begin
        if (!rst_n) pix_clk_r <= 1'b0;
        else        pix_clk_r <= ~pix_clk_r;
    end
    wire pix_en = ~pix_clk_r;          // one clk50 cycle per pixel
    assign vga_clk = pix_clk_r;

    //------------------------------------------------------------------
    // 640x480 @ 60 Hz timing
    //------------------------------------------------------------------
    localparam H_VISIBLE = 640;
    localparam H_FP      = 16;
    localparam H_SYNC    = 96;
    localparam H_BP      = 48;
    localparam H_TOTAL   = 800;        // 640+16+96+48

    localparam V_VISIBLE = 480;
    localparam V_FP      = 10;
    localparam V_SYNC    = 2;
    localparam V_BP      = 33;
    localparam V_TOTAL   = 525;        // 480+10+2+33

    reg [9:0] h_cnt;
    reg [9:0] v_cnt;

    always @(posedge clk50 or negedge rst_n) begin
        if (!rst_n) begin
            h_cnt <= 10'd0;
            v_cnt <= 10'd0;
        end else if (pix_en) begin
            if (h_cnt == H_TOTAL - 1) begin
                h_cnt <= 10'd0;
                if (v_cnt == V_TOTAL - 1)
                    v_cnt <= 10'd0;
                else
                    v_cnt <= v_cnt + 10'd1;
            end else begin
                h_cnt <= h_cnt + 10'd1;
            end
        end
    end

    // Negative-polarity syncs (standard for 640x480)
    assign hsync = ~((h_cnt >= H_VISIBLE + H_FP) &&
                     (h_cnt <  H_VISIBLE + H_FP + H_SYNC));
    assign vsync = ~((v_cnt >= V_VISIBLE + V_FP) &&
                     (v_cnt <  V_VISIBLE + V_FP + V_SYNC));

    assign active = (h_cnt < H_VISIBLE) && (v_cnt < V_VISIBLE);
    assign x      = h_cnt;
    assign y      = v_cnt;

    // BLANK_N high only inside the visible area
    assign blank_n = active;

endmodule