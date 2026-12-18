// SW17:16 00 reaction, 01 Stroop, 10 memory/tracking, 11 aim/race.
module task_select_top (
    input  wire        CLOCK_50,
    input  wire        KEY0,          // active low
    input  wire        KEY1,          // task-specific
    input  wire        KEY2,          // task-specific
    input  wire        KEY3,          // task-specific
    input  wire        SW0,           // task-specific (task 2/3/4)
    input  wire        SW1,           // task-specific (task 2/3/4)
    input wire SW14, SW15,
    input  wire        SW16,          // task select bit 0
    input  wire        SW17,          // task select bit 1
    // ---- LEDs ----
    output wire [17:0] LEDR,
    output wire [8:0]  LEDG,
    // ---- 7-segment ----
    output wire [6:0]  HEX0, HEX1, HEX2, HEX3, HEX4, HEX5, HEX6, HEX7,
    // ---- VGA (ADV7123) ----
    output wire [7:0]  VGA_R, VGA_G, VGA_B,
    output wire        VGA_CLK, VGA_HS, VGA_VS, VGA_BLANK_N, VGA_SYNC_N,
    // ---- LCD (task 1 only) ----
    output wire        LCD_RS, LCD_RW, LCD_EN,
    output wire [3:0]  LCD_DATA,
    output wire        LCD_ON, LCD_BLON
);

    //=====================================================================
    // Task selection
    //   The switch position directly selects the active task, so the user can
    //   change task at any moment without a reset.  Each task keeps its own
    //   state; switch back and it continues where it stopped (press the task's
    //   own reset, SW0, to restart it).
    //=====================================================================
    reg [4:0] meta, stable;
    always @(posedge CLOCK_50) begin
        meta <= {SW17,SW16,SW15,SW14,SW0};
        stable <= meta;
    end
    wire [1:0] sel = stable[4:3];

    //---------------------------------------------------------------------
    // Power-on reset pulse for task 2
    //   The VGA / Stroop logic is reset by SW0 (active high).  At power-up SW0
    //   may never have been "1", so the synchroniser-free FFs would stay at
    //   x.  A 1 ms reset pulse at start-up guarantees a defined first frame,
    //   after which SW0 behaves exactly as documented.
    //---------------------------------------------------------------------
    reg [15:0] por_cnt   = 16'd0;
    reg        por_done  = 1'b0;
    always @(posedge CLOCK_50) begin
        if (!por_done) begin
            if (por_cnt == 16'd49_999) begin
                por_cnt  <= 16'd0;
                por_done <= 1'b1;
            end else begin
                por_cnt <= por_cnt + 16'd1;
            end
        end
    end
    wire rst2 = (stable[0] && sel!=0) | ~por_done;      // active-high reset for stroop_top

    //=====================================================================
    // TASK 1 - visual reaction time
    //=====================================================================
    wire        t1_LEDR0;
    wire [7:0]  t1_LEDR;
    wire [6:0]  t1_HEX0, t1_HEX1, t1_HEX2, t1_HEX3;
    wire [6:0]  t1_HEX4, t1_HEX5, t1_HEX6, t1_HEX7;

    wire [9:0] x,y;
    wire [23:0] rx_video;
    reaction_test_top u_task1 (
        .scan_x(x),.scan_y(y),.video(rx_video),
        .CLOCK_50 (CLOCK_50),
        .KEY0     (KEY0 && sel==0 && por_done),
        .KEY1     (KEY1),
        .KEY2     (KEY2),
        .LEDR0    (t1_LEDR0),
        .LEDR     (t1_LEDR),
        .HEX0 (t1_HEX0), .HEX1 (t1_HEX1), .HEX2 (t1_HEX2), .HEX3 (t1_HEX3),
        .HEX4 (t1_HEX4), .HEX5 (t1_HEX5), .HEX6 (t1_HEX6), .HEX7 (t1_HEX7),
        .LCD_RS (LCD_RS), .LCD_RW (LCD_RW), .LCD_EN (LCD_EN),
        .LCD_DATA (LCD_DATA), .LCD_ON (LCD_ON), .LCD_BLON (LCD_BLON)
    );

    //=====================================================================
    // TASK 2 - Stroop colour-word interference
    //=====================================================================
    wire        t2_LEDR0, t2_LEDR1, t2_LEDG0, t2_LEDR2;
    wire [6:0]  t2_HEX0, t2_HEX1, t2_HEX2, t2_HEX3;
    wire [6:0]  t2_HEX4, t2_HEX5, t2_HEX6, t2_HEX7;
    wire [7:0]  t2_VGA_R, t2_VGA_G, t2_VGA_B;
    wire        t2_VGA_CLK, t2_VGA_HS, t2_VGA_VS, t2_VGA_BLANK_N, t2_VGA_SYNC_N;

    stroop_core #(.COMBINED(1)) u_task2 (.selected(sel==1),
        .CLOCK_50 (CLOCK_50),
        .SW0 (rst2), .SW1 (SW1 && sel==1),
        .KEY0 (KEY0 || sel!=1), .KEY1 (KEY1 || sel!=1), .KEY2 (KEY2 || sel!=1), .KEY3 (KEY3 || sel!=1),
        .LEDR0 (t2_LEDR0), .LEDR1 (t2_LEDR1), .LEDG0 (t2_LEDG0), .LEDR2 (t2_LEDR2),
        .HEX0 (t2_HEX0), .HEX1 (t2_HEX1), .HEX2 (t2_HEX2), .HEX3 (t2_HEX3),
        .HEX4 (t2_HEX4), .HEX5 (t2_HEX5), .HEX6 (t2_HEX6), .HEX7 (t2_HEX7),
        .VGA_R (t2_VGA_R), .VGA_G (t2_VGA_G), .VGA_B (t2_VGA_B),
        .VGA_CLK (t2_VGA_CLK), .VGA_HS (t2_VGA_HS), .VGA_VS (t2_VGA_VS),
        .VGA_BLANK_N (t2_VGA_BLANK_N), .VGA_SYNC_N (t2_VGA_SYNC_N)
    );

    //=====================================================================

    wire [4:0] raw={SW1,~KEY3,~KEY2,~KEY1,~KEY0};
    wire [4:0] press;
    genvar bitno;
    generate for(bitno=0;bitno<5;bitno=bitno+1) begin: keys
        button_debounce db(.clk(CLOCK_50),.rst_n(por_done),.button_raw(raw[bitno]),
          .button_stable(),.press_pulse(press[bitno]),.release_pulse());
    end endgenerate

    wire [23:0] picture;
    wire [17:0] r;
    wire [8:0] g;
    wire [55:0] digits;
    vga_timing scan(.clk50(CLOCK_50),.rst_n(~rst2),.x(x),.y(y),.active(),.hsync(),.vsync(),.blank_n(),.vga_clk());
    neuro_arcade games(.clk(CLOCK_50),.power_ok(por_done),.reset(rst2),.enabled(sel[1]),
     .mode(sel[0]),.sub(stable[2]),.two(stable[1]),.start(press[4]),.buttons(press[3:0]),
     .x(x),.y(y),.rgb(picture),.red(r),.green(g),.hex(digits));
    assign LEDR=sel[1]?r:sel[0]?{14'd0,t2_LEDR2,t2_LEDG0,t2_LEDR1,t2_LEDR0}:{10'd0,t1_LEDR[7:1],t1_LEDR0};
    assign LEDG=sel[1]?g:{8'd0,sel[0] && t2_LEDG0};
    // Commit one whole pixel on the falling edge of the forwarded clock.
    // All renderers still use their original scan phase. Keep data, blanking
    // and both syncs stable through the DAC rising edge 20 ns later.
    wire [23:0] pixel_in = sel[1] ? picture :
                           sel[0] ? {t2_VGA_R,t2_VGA_G,t2_VGA_B} : rx_video;
    reg [23:0] dac_rgb;
    reg dac_hs, dac_vs, dac_active;
    always @(posedge CLOCK_50) begin
        if (rst2) begin
            dac_rgb <= 24'd0;
            dac_hs <= 1'b1;
            dac_vs <= 1'b1;
            dac_active <= 1'b0;
        end else if (!t2_VGA_CLK) begin
            dac_rgb <= t2_VGA_BLANK_N ? pixel_in : 24'd0;
            dac_hs <= t2_VGA_HS;
            dac_vs <= t2_VGA_VS;
            dac_active <= t2_VGA_BLANK_N;
        end
    end
    assign {VGA_R,VGA_G,VGA_B} = dac_rgb;
    assign VGA_CLK = ~t2_VGA_CLK;
    assign VGA_HS = dac_hs;
    assign VGA_VS = dac_vs;
    assign VGA_BLANK_N = dac_active;
    assign VGA_SYNC_N=t2_VGA_SYNC_N;
    assign HEX0=sel[1]?digits[0 +: 7]:sel[0]?t2_HEX0:t1_HEX0;
    assign HEX1=sel[1]?digits[7 +: 7]:sel[0]?t2_HEX1:t1_HEX1;
    assign HEX2=sel[1]?digits[14 +: 7]:sel[0]?t2_HEX2:t1_HEX2;
    assign HEX3=sel[1]?digits[21 +: 7]:sel[0]?t2_HEX3:t1_HEX3;
    assign HEX4=sel[1]?digits[28 +: 7]:sel[0]?t2_HEX4:t1_HEX4;
    assign HEX5=sel[1]?digits[35 +: 7]:sel[0]?t2_HEX5:t1_HEX5;
    assign HEX6=sel[1]?digits[42 +: 7]:sel[0]?t2_HEX6:t1_HEX6;
    assign HEX7=sel[1]?digits[49 +: 7]:sel[0]?t2_HEX7:t1_HEX7;
endmodule
