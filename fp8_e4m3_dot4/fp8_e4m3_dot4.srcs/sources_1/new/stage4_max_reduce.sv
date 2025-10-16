(* keep_hierarchy = "yes" *)
module stage4_max_reduce (
    input  logic signed [5:0] exp_sum_norm [3:0],
    input  logic [8:0] scale_sum,
    output logic signed [5:0] exp_max,
    output logic [4:0] exp_diff [3:0],
    output logic [9:0] scale_aligned
);
    always_comb begin
        exp_max = exp_sum_norm[0];
        for (int i = 1; i < 4; i++)
            if (exp_sum_norm[i] > exp_max)
                exp_max = exp_sum_norm[i];
    end

    always_comb begin
        scale_aligned = scale_sum + exp_max;
        for (int i = 0; i < 4; i++)
            exp_diff[i] = exp_max - exp_sum_norm[i];
    end
endmodule
