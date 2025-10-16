(* keep_hierarchy = "yes" *)
module stage5_align (
    input  logic [7:0] man_prod_norm [3:0],
    input  logic [4:0] exp_diff [3:0],
    input  logic sgn_prod [3:0],
    output logic signed [15:0] man_align [3:0]
);
    always_comb begin
        for (int i = 0; i < 4; i++) begin
            man_align[i] = sgn_prod[i] ?
                -($signed({1'b0, man_prod_norm[i], 5'b0}) >>> exp_diff[i]) :
                 ($signed({1'b0, man_prod_norm[i], 5'b0}) >>> exp_diff[i]);
        end
    end
endmodule
