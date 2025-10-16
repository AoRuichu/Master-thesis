(* keep_hierarchy = "yes" *)
module stage6_adder_tree (
    input  logic signed [15:0] man_align [3:0],
    output logic signed [15:0] sum_all
);
    logic signed [15:0] sum_ab, sum_cd;
    always_comb begin
        sum_ab  = man_align[0] + man_align[1];
        sum_cd  = man_align[2] + man_align[3];
        sum_all = sum_ab + sum_cd;
    end
endmodule
