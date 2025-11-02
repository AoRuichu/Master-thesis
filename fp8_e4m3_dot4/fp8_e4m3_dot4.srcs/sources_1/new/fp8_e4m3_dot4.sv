import fp8_e4m3_pkg::*;

module fp8_e4m3_dot4 (
    input  logic clk,
    input  logic rst,
    input  logic clr,
    input  logic [7:0] in_scale_X,
    input  logic [7:0] in_scale_W,
    input  logic [7:0] in_X [3:0],
    input  logic [7:0] in_W [3:0],
    output logic [31:0] out_fp32
);
    // Stage 1
    fp8_e4m3_t X[3:0], W[3:0];
    stage1_decompose u_dec (.in_X(in_X), .in_W(in_W), .X(X), .W(W));

    // Stage 2
    logic [7:0] man_prod[3:0];
    logic signed [5:0] exp_sum[3:0];
    logic sgn_prod[3:0];
    logic [8:0] scale_sum;
    stage2_multiply u_mul (.X(X), .W(W), .in_scale_X(in_scale_X), .in_scale_W(in_scale_W),
                           .man_prod(man_prod), .exp_sum(exp_sum), .sgn_prod(sgn_prod),
                           .scale_sum(scale_sum));

    // Stage 3
    logic [7:0] man_prod_norm[3:0];
    logic signed [5:0] exp_sum_norm[3:0];
    stage3_normalize_mul u_norm_mul (.man_prod(man_prod), .exp_sum(exp_sum), .X(X), .W(W),
                                     .man_prod_norm(man_prod_norm), .exp_sum_norm(exp_sum_norm));

    // Stage 4
    logic signed [5:0] exp_max;
    logic [4:0] exp_diff[3:0];
    logic [9:0] scale_aligned;
    stage4_max_reduce u_max (.exp_sum_norm(exp_sum_norm), .scale_sum(scale_sum),
                             .exp_max(exp_max), .exp_diff(exp_diff), .scale_aligned(scale_aligned));

    // Stage 5
    logic signed [15:0] man_align[3:0];
    stage5_align u_align (.man_prod_norm(man_prod_norm), .exp_diff(exp_diff),
                          .sgn_prod(sgn_prod), .man_align(man_align));

    // Stage 6
    logic signed [15:0] sum_all;
    stage6_adder_tree u_adder_tree (.man_align(man_align), .sum_all(sum_all));


    logic [15:0] norm_man;
    logic signed [4:0] norm_exp;
    logic norm_sgn;
    // Stage 7
    stage7_normalize_accum u_norm_acc (.sum_all(sum_all), .scale_aligned(scale_aligned), .norm_sgn(norm_sgn), .norm_exp(norm_exp),.norm_man(norm_man));

    logic [15:0] reg_man;
    logic signed [4:0] reg_exp;
    logic reg_sgn;
    logic [15:0] acc_man;
    logic signed [4:0] acc_exp;
    logic acc_sgn;
    //stage 8
    stage8_fp32_accumulator u_fp32_acc (.clr(clr), .a_sgn(norm_sgn), .a_exp(norm_exp), .a_man(norm_man), .b_sgn(reg_sgn), .b_exp(reg_exp), .b_man(reg_man), .out_sgn(acc_sgn), .out_exp(acc_exp), .out_man(acc_man));


    always_ff @(posedge clk) begin
        if (rst) begin
            reg_sgn <= 1'b0;
            reg_exp  <= '0;
            reg_man <= '0;
        end else begin
            reg_sgn <= acc_sgn;
            reg_exp  <= acc_exp;
            reg_man <= acc_man;
        end
    end

    logic [22:0] man_fp32;
    logic [7:0]  exp_fp32;

    assign man_fp32 = {reg_man[14:0], 8'b0};
    assign exp_fp32 = (reg_exp == 0 && reg_man == 0) ? reg_exp : reg_exp + 127;
    assign out_fp32 = {reg_sgn,exp_fp32,man_fp32};


endmodule
