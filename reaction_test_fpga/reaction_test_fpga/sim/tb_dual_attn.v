//=============================================================================
// Testbench: tb_dual_attn.v
//=============================================================================
`timescale 1ns/1ps
module tb_dual_attn;
    reg clk, rst_n, key_start, key1, key2, key3, key4;
    wire [3:0] visual_num;
    wire [1:0] audio_freq, current_mode;
    wire audio_en, test_complete;
    wire [15:0] reaction_ms;
    wire [31:0] seg7_data;

    dual_attn_ctrl u_dut (.*);

    initial begin clk=0; forever #10 clk=~clk; end

    task btn; inout reg k; begin k=1; #200_000; k=0; #200_000; end endtask

    initial begin
        rst_n=0; key_start=0; key1=0; key2=0; key3=0; key4=0;
        #200_000; rst_n=1; #100_000;

        $display("=== Dual Attention Test ===");
        #2_000_000;

        // Start test
        btn(key_start);

        // Run 15 trials (5 vis + 5 aud + 5 dual)
        repeat(15) begin
            @(posedge u_dut.audio_en or posedge u_dut.timer_en);
            $display("Trial %0d: mode=%0d num=%0d freq=%0d",
                u_dut.trial_idx, u_dut.current_mode,
                u_dut.visual_num, u_dut.audio_freq);

            // React
            #(150_000_000 + {$random} % 300_000_000);
            case(u_dut.correct_answer)
                4'd1: btn(key1);
                4'd2: btn(key2);
                4'd3: btn(key3);
                4'd4: btn(key4);
            endcase
            #2_000_000_000;
        end

        #2_000_000_000;
        $display("=== Complete ===");
        $display("VIS corr:%0d avg:%0d", u_dut.corr_vis, u_dut.avg_vis);
        $display("AUD corr:%0d avg:%0d", u_dut.corr_aud, u_dut.avg_aud);
        $display("DUAL corr:%0d avg:%0d", u_dut.corr_dual, u_dut.avg_dual);
        $finish;
    end
endmodule