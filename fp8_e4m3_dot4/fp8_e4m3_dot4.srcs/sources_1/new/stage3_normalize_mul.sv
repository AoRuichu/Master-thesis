(* keep_hierarchy = "yes" *)
module stage3_normalize_mul (
    input  logic [7:0] man_prod [3:0],
    input  logic signed [5:0] exp_sum [3:0],
    input  fp8_e4m3_t X [3:0],
    input  fp8_e4m3_t W [3:0],
    output logic [7:0] man_prod_norm [3:0],
    output logic signed [5:0] exp_sum_norm [3:0]
);
    always_comb begin
        for (int i = 0; i < 4; i++) begin
            if (X[i].zero || W[i].zero) begin
                man_prod_norm[i] = 8'h00;
                exp_sum_norm[i]  = 6'h0;
            end else if (man_prod[i][7]) begin //10.0000
                man_prod_norm[i] = man_prod[i];
                exp_sum_norm[i]  = exp_sum[i] + 1;
            end else begin  //1.？？？
                man_prod_norm[i] = man_prod[i] << 1;
                exp_sum_norm[i]  = exp_sum[i];
            end
            // else 0.??? (LZD)
        end
    end
endmodule
