`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2025/10/08 00:02:45
// Design Name: 
// Module Name: tb_fp8_e4m3_dot4
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


`timescale 1ns / 1ps

module tb_fp8_e4m3_dot4;

    // -------------------------------------------------------------------------
    // DUT interface signals
    // -------------------------------------------------------------------------
    logic clk;
    logic rst;
    logic clr;
    logic [7:0] in_scale_X;
    logic [7:0] in_scale_W;
    logic [7:0] in_X [3:0];
    logic [7:0] in_W [3:0];
    logic [31:0] out_fp32;

    // -------------------------------------------------------------------------
    // Instantiate DUT
    // -------------------------------------------------------------------------
    fp8_e4m3_dot4 dut (
        .clk(clk),
        .rst(rst),
        .clr(clr),
        .in_scale_X(in_scale_X),
        .in_scale_W(in_scale_W),
        .in_X(in_X),
        .in_W(in_W),
        .out_fp32(out_fp32)
    );

    // -------------------------------------------------------------------------
    // Clock generation (100 MHz)
    // -------------------------------------------------------------------------
    initial clk = 0;
    always #5 clk = ~clk;

    // -------------------------------------------------------------------------
    // Task: Apply stimulus
    // -------------------------------------------------------------------------
    task apply_inputs(
        input logic [7:0] scaleX,
        input logic [7:0] scaleW,
        input logic [7:0] X0, X1, X2, X3,
        input logic [7:0] W0, W1, W2, W3
    );
    begin
        in_scale_X = scaleX;
        in_scale_W = scaleW;
        in_X[0] = X0;
        in_X[1] = X1;
        in_X[2] = X2;
        in_X[3] = X3;
        in_W[0] = W0;
        in_W[1] = W1;
        in_W[2] = W2;
        in_W[3] = W3;
        @(posedge clk);
    end
    endtask

    // -------------------------------------------------------------------------
    // Stimulus process
    // -------------------------------------------------------------------------
    initial begin
        // VCD or waveform dump
        $dumpfile("fp8_dot4_tb.vcd");
        $dumpvars(0, tb_fp8_e4m3_dot4);

        // Initialize
        rst = 1;
        clr = 1;
        in_scale_X = 8'h00;
        in_scale_W = 8'h00;
        for (int i = 0; i < 4; i++) begin
            in_X[i] = 8'h00;
            in_W[i] = 8'h00;
        end

        repeat (2) @(posedge clk);
        rst = 0;

        // ---------------------------------------------------------------------
        // Test case 1: simple positive FP8 numbers
        // ---------------------------------------------------------------------
        // Example FP8 values (E4M3): sign=0, exp=8 (bias=7), mant=0.5
        // binary: 0_1000_100 → 0x44 ~ 1.5
        $display("\n[TB] Test 1: Simple multiply-add\n");
        apply_inputs(8'h00, 8'h00,
                     8'h44, 8'h44, 8'h44, 8'h44,
                     8'h44, 8'h44, 8'h44, 8'h44);
        @(posedge clk);
        $display("[TB] out_fp32 = %h", out_fp32);

        // ---------------------------------------------------------------------
        // Test case 2: mixed signs
        // ---------------------------------------------------------------------
        $display("\n[TB] Test 2: Mixed signs\n");
        apply_inputs(8'h00, 8'h00,
                     8'h44, 8'hC4, 8'h44, 8'hC4, // alternating signs
                     8'h44, 8'h44, 8'hC4, 8'hC4);
        @(posedge clk);
        $display("[TB] out_fp32 = %h", out_fp32);

        $display("\n[TB] Test 2: Mixed signs\n");
        apply_inputs(8'h00, 8'h00,
                     8'h46, 8'hC4, 8'h44, 8'hC4, // alternating signs
                     8'h44, 8'h44, 8'hC4, 8'hC4);
        @(posedge clk);
        $display("[TB] out_fp32 = %h", out_fp32);

        $display("\n[TB] Test 4: Subnormal signs\n");
        apply_inputs(8'h00, 8'h00,
                     8'h01, 8'h01, 8'h01, 8'h01, // alternating signs
                     8'h01, 8'h01, 8'h01, 8'h01);
        @(posedge clk);
        $display("[TB] out_fp32 = %h", out_fp32);

        $display("\n[TB] Test 8: Subnormal signs + scale\n");
        apply_inputs(8'h10, 8'h03,
                     8'h01, 8'h01, 8'h01, 8'h01, // alternating signs
                     8'h01, 8'h01, 8'h01, 8'h01);
        @(posedge clk);
        $display("[TB] out_fp32 = %h", out_fp32);

        // // ---------------------------------------------------------------------
        // // Test case 3: random FP8 values
        // // ---------------------------------------------------------------------
        // $display("\n[TB] Test 3: Random inputs\n");
        // for (int t = 0; t < 5; t++) begin
        //     for (int i = 0; i < 4; i++) begin
        //         in_X[i] = $urandom_range(0,255);
        //         in_W[i] = $urandom_range(0,255);
        //     end
        //     in_scale_X = $urandom_range(0,255);
        //     in_scale_W = $urandom_range(0,255);
        //     @(posedge clk);
        //     $display("[TB] Cycle %0d -> out_fp32 = %h", t, out_fp32);
        // end

        // ---------------------------------------------------------------------
        // Finish simulation
        // ---------------------------------------------------------------------
        $display("\n[TB] Simulation complete.\n");
        #20;
        $finish;
    end

endmodule
