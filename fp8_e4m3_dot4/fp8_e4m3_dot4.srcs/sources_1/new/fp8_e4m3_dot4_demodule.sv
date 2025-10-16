`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2025/10/07 21:39:26
// Design Name: 
// Module Name: fuse_e4m3_mac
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


// -----------------------------------------------------------------------------
// 4-input fused FP8 (E4M3) dot product unit
//   Computes: sum(X[i] * W[i]) for i=0..3
//   Based on structure in Fig. 2 (Multiply → Align → Sum → Normalize → Accumulate)
// -----------------------------------------------------------------------------
module fp8_e4m3_dot4_demodule (
    input  logic       clk,
    input  logic       rst,
    input  logic [7:0] in_scale_X,
    input  logic [7:0] in_scale_W,
    input  logic [7:0] in_X [3:0],   // FP8 inputs
    input  logic [7:0] in_W [3:0],   // FP8 weights
    output logic [31:0] out_fp32         // Accumulated FP32 output
);

    // -------------------------------------------------------------------------
    // Stage 1: Decompose FP8 (E4M3)
    // -------------------------------------------------------------------------
    typedef struct packed {
        logic sgn;
        logic signed [4:0] exp;
        logic [3:0] man;
        logic zero;
    } fp8_e4m3_t;

    fp8_e4m3_t X [3:0];
    fp8_e4m3_t W [3:0];


    always_comb begin : extract_component

        for (int i = 0; i<4 ; i++ ) begin
            X[i].sgn = in_X[i][7];
            //normal
           if(in_X[i][6:3] != 0) begin
                X[i].man  = {1'b1,in_X[i][2:0]};
                X[i].exp  = {1'b0,in_X[i][6:3]} - 5'd7;
                X[i].zero = 0;
           end
           //subnormal
           else begin
                    X[i].man = {1'b0,in_X[i][2:0]};
                    X[i].exp  = -5'd6;
                    if(in_X[i][2:0] != 0) 
                        X[i].zero = 0;
                    else 
                        X[i].zero = 1;
           end

            W[i].sgn = in_W[i][7];
            //normal
           if(in_W[i][6:3] != 0) begin
                W[i].man  = {1'b1,in_W[i][2:0]};
                W[i].exp  = {1'b0,in_W[i][6:3]} - 5'd7;
                W[i].zero = 0;
           end
           //subnormal
           else begin
                W[i].man = {1'b0,in_W[i][2:0]};
                W[i].exp  = -5'd6;
                if(in_W[i][2:0] != 0) 
                    W[i].zero = 0;
                else 
                    W[i].zero = 1;
           end
        end
    end

    // -------------------------------------------------------------------------
    // Stage 2: Multiply mantissas and add exponents
    // -------------------------------------------------------------------------
    logic [7:0]  man_prod[3:0],man_prod_norm [3:0];   // 4b * 4b → up to 8 bits
    logic signed [5:0]  exp_sum[3:0];
    logic signed [5:0]  exp_sum_norm  [3:0];   // 5b + 5b → 6 bits
    logic        sgn_prod [3:0];   // XOR of signs
    logic [8:0]  scale_sum; 


    function automatic void normalize_mantissa(
        inout logic [3:0] man,
        inout logic signed [4:0] exp
    );
        logic [1:0] shift_amt;

        // Detect leading zeros (4-bit mantissa)
        casez (man)
            4'b1???: shift_amt = 0;  // Already normalized
            4'b01??: shift_amt = 1;
            4'b001?: shift_amt = 2;
            4'b0001: shift_amt = 3;
            default: shift_amt = 0;
        endcase

        man = man << shift_amt;
        exp = exp - shift_amt;
    endfunction

    always_comb begin : normalize_mantissas
        for (int i = 0; i < 4; i++) begin
            normalize_mantissa(X[i].man, X[i].exp);
            normalize_mantissa(W[i].man, W[i].exp);
        end
    end

    always_comb begin : computation
        scale_sum = in_scale_X + in_scale_W ;
        for (int i = 0; i < 4; i++) begin
            man_prod[i] = X[i].man * W[i].man ; // implicit 1
            exp_sum[i]  = X[i].exp + W[i].exp ; // bias correction (E4)
            sgn_prod[i] = X[i].sgn ^ W[i].sgn;
        end
    end

    always_comb begin :handle_special_case_and_normalize_product
        for (int i = 0; i < 4; i++) begin
            // 0  *?     = s.0000.000
            if(X[i].zero||W[i].zero) begin
                man_prod_norm[i] = 8'h00;
                exp_sum_norm[i]  = 6'h0;
            end
            // 1.5*1.5   = 10.010000 -> 1.0010000 (m = m    , e = e+1)
            else if(man_prod[i][7] == 1) begin
                man_prod_norm[i] = man_prod[i];
                exp_sum_norm[i]  = exp_sum[i] + 1;
            end
            // 1.5*1.125 = 01.101100 -> 1.1011000 (m = m<<1 , e = e)
            else begin
                man_prod_norm[i] = man_prod[i] << 1;
                exp_sum_norm[i] = exp_sum[i];
            end
        end
    end

    // -------------------------------------------------------------------------
    // Stage 3: Max Reduce (find largest exponent among 4)
    // -------------------------------------------------------------------------
    logic signed [5:0] exp_max;
    always_comb begin : max_reduce
        exp_max = exp_sum_norm[0];
        for (int i = 1; i < 4; i++)
            if (exp_sum[i] > exp_max)
                exp_max = exp_sum_norm[i];
            else
                exp_max = exp_max;
    end

    logic [9:0] scale_aligned;
    always_comb begin : scale_add_max_exp
        scale_aligned = scale_sum + exp_max;
    end

    // -------------------------------------------------------------------------
    // Stage 4: Exponent difference (5b Sub)
    // -------------------------------------------------------------------------
    logic [4:0] exp_diff [3:0];
    always_comb begin : expo_difference
        for (int i = 0; i < 4; i++)
            exp_diff[i] = exp_max - exp_sum_norm[i];
    end

    // -------------------------------------------------------------------------
    // Stage 5: Alignment (Shift mantissas according to exp_diff)
    // -------------------------------------------------------------------------
    logic signed [15:0] man_align [3:0];
    //fixed starting index = 12
    always_comb begin
        for (int i = 0; i < 4; i++) begin
            man_align[i] = sgn_prod[i] ? 
                           -($signed({1'b0, man_prod_norm[i], 5'b0}) >>> exp_diff[i]) :
                            ($signed({1'b0, man_prod_norm[i], 5'b0}) >>> exp_diff[i]);
        end
    end

    // -------------------------------------------------------------------------
    // Stage 6: Sum (16-bit Adder Tree)
    // -------------------------------------------------------------------------
    logic signed [15:0] sum_ab, sum_cd;
    logic signed [15:0] sum_all;
    always_comb begin
        sum_ab  = man_align[0] + man_align[1];
        sum_cd  = man_align[2] + man_align[3];
        sum_all = sum_ab + sum_cd;
    end

    // -------------------------------------------------------------------------
    // Stage 7: Normalize (LZD + Shift)
    // -------------------------------------------------------------------------
    function automatic [4:0] leading_zero_detect(input logic [15:0] val);
        int count = 0;
        for (int i = 15; i >= 0; i--) begin
            if (val[i] == 1'b0)
                count++;
            else
                break;
        end
        return count[4:0];
    endfunction

    logic [4:0] lzd;
    logic [15:0] norm_man;
    logic signed [4:0]  norm_exp;
    logic        norm_sgn;

    always_comb begin
        norm_sgn = sum_all[15];
        lzd  = leading_zero_detect(norm_sgn ? -sum_all : sum_all);
        
        norm_man = (norm_sgn ? -sum_all : sum_all) << lzd;
        norm_exp = (lzd == 'd16) ? 5'h0 : (scale_aligned - lzd + 3); //starting index of man_align is at 12 
    end

    // -------------------------------------------------------------------------
    // Stage 8: Accumulate (FP32-style)
    // -------------------------------------------------------------------------
    // Register to store previous accumulation
    logic [7:0]  exp_curr;  // exponent difference for alignment
    logic [22:0] man_curr;  // 23bit mantissa
    logic        sgn_curr;

    // Input normalization: expand to FP32-like fields
    assign man_curr = {norm_man[14:0], 8'b0};  // align mantissa to 24 bits
    assign sgn_curr = norm_sgn;
    assign exp_curr = (norm_exp == 0 && man_curr==0)? norm_exp:norm_exp + 127;   // FP32 mantissa (simplified)
 

    // Final output
    assign out_fp32 = {sgn_curr,exp_curr,man_curr};


endmodule
