`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2025/10/29 16:08:34
// Design Name: 
// Module Name: simple_tb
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


module simple_tb;

// Parameters
    localparam int VectorSize = 4;
    localparam int SRC_WIDTH = 8;
    localparam int SUPER_SRC_MAN_WIDTH = 16;
    localparam int SUPER_SRC_EXP_WIDTH = 8;
    localparam int exp_bits = 5;
    localparam int man_bits = 2;

    // DUT I/O
    logic [VectorSize-1:0] [SRC_WIDTH-1:0] operand_a_packed;
    logic [SRC_WIDTH-1:0] operands_a_i [VectorSize-1:0];
   
    // Test stimulus
    initial begin
        for (int i = 0; i < VectorSize; i++) begin
            operands_a_i[i] = 8'hA0 + i;  // 0xA0, 0xA1, 0xA2, 0xA3
        end

        // Now we can pack them manually into operand_a_packed
        // Pack as {operands_a_i[3], operands_a_i[2], operands_a_i[1], operands_a_i[0]}
        for (int i = 0; i < VectorSize; i++) begin
            operand_a_packed[i] = operands_a_i[i];
        end

        $display("\n--- Packed vs Unpacked Comparison ---");
        for (int i = 0; i < VectorSize; i++) begin
            $display("Index %0d : operands_a_i[%0d] = %b", i, i, operands_a_i[i]);
        end


        $display("\noperand_a_packed (flat bits): %b", operand_a_packed);

        $display("\noperand_a_packed[0]: %b", operand_a_packed[0]);

        $display("\noperand_a_packed[0][0]: %b", operand_a_packed[0][0]);
    end
endmodule

