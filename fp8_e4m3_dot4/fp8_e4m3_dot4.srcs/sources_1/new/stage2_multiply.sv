import fp8_e4m3_pkg::*;
(* keep_hierarchy = "yes" *)
module stage2_multiply (
    input  fp8_e4m3_t X [3:0],
    input  fp8_e4m3_t W [3:0],
    input  logic [7:0] in_scale_X,
    input  logic [7:0] in_scale_W,
    output logic [7:0]  man_prod [3:0],
    output logic signed [5:0] exp_sum [3:0],
    output logic        sgn_prod [3:0],
    output logic [8:0]  scale_sum
);
    assign scale_sum = in_scale_X + in_scale_W;

    always_comb begin
        for (int i = 0; i < 4; i++) begin
            man_prod[i] = X[i].man * W[i].man;
            exp_sum[i]  = X[i].exp + W[i].exp;
            sgn_prod[i] = X[i].sgn ^ W[i].sgn;
        end
    end
endmodule
