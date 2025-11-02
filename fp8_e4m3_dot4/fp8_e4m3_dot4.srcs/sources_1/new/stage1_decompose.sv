import fp8_e4m3_pkg::*;
(* keep_hierarchy = "yes" *)
module stage1_decompose (
    input  logic [7:0] in_X [3:0], 
    input  logic [7:0] in_W [3:0],
    output fp8_e4m3_t  X [3:0],
    output fp8_e4m3_t  W [3:0]
);
    always_comb begin : extract_component
        for (int i = 0; i < 4; i++) begin
            // --- X ---
            X[i].sgn = in_X[i][7];
            if (in_X[i][6:3] != 0) begin
                X[i].man  = {1'b1, in_X[i][2:0]};
                X[i].exp  = {1'b0, in_X[i][6:3]} - 5'd7;
                X[i].zero = 0;
            end else begin
                X[i].man  = {1'b0, in_X[i][2:0]};
                X[i].exp  = -5'd6;
                X[i].zero = (in_X[i][2:0] == 0);
            end

            // --- W ---
            W[i].sgn = in_W[i][7];
            if (in_W[i][6:3] != 0) begin
                W[i].man  = {1'b1, in_W[i][2:0]};
                W[i].exp  = {1'b0, in_W[i][6:3]} - 5'd7;
                W[i].zero = 0;
            end else begin
                W[i].man  = {1'b0, in_W[i][2:0]};
                W[i].exp  = -5'd6;
                W[i].zero = (in_W[i][2:0] == 0);
            end
        end
    end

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


endmodule
