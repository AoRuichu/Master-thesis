// -----------------------------------------------------------------------------
// Bucket Getter: Adaptive & Circular Bucket Accumulator with Carry Propagation
// Based on: Lo & Liu, MICRO'23 ("Bucket Getter: A Bucket-based Processing Engine
// for Low-bit Block Floating Point (BFP) DNNs")
// -----------------------------------------------------------------------------
`timescale 1ns / 1ps

module bucket_getter #(
    parameter int N_BUCKETS    = 8,     // number of buckets
    parameter int BUCKET_WIDTH = 16,    // bitwidth of each bucket accumulator
    parameter int EXP_WIDTH    = 8,     // exponent bits (for bucket select)
    parameter int MAN_WIDTH    = 8      // mantissa width
)(
    input  logic                   clk,
    input  logic                   rst,
    input  logic [EXP_WIDTH-1:0]   exp_in,
    input  logic signed [MAN_WIDTH:0] man_in,  // fixed-point mantissa input
    input  logic                   valid_in,
    output logic [BUCKET_WIDTH-1:0] psum_out,
    output logic                   psum_valid
);

    // -------------------------------------------------------------------------
    // Internal registers and wires
    // -------------------------------------------------------------------------
    logic signed [BUCKET_WIDTH-1:0] buckets [0:N_BUCKETS-1];
    logic [EXP_WIDTH-1:0] bucket_exp [0:N_BUCKETS-1];
    logic [$clog2(N_BUCKETS)-1:0] select_bucket;
    logic carry_out;
    logic [$clog2(N_BUCKETS)-1:0] next_bucket;
    logic signed [BUCKET_WIDTH:0] tmp_sum;

    // Example circular buffer pointer for adaptive bucket management
    logic [$clog2(N_BUCKETS)-1:0] front_ptr, rear_ptr;
    logic [EXP_WIDTH-1:0] Emax;

    // -------------------------------------------------------------------------
    // Bucket Selection: map exponent to bucket index (simple modulus mapping)
    // -------------------------------------------------------------------------
    // 8 buckets: 3-bit index
    always_comb begin
        select_bucket = exp_in[EXP_WIDTH-1:EXP_WIDTH-$clog2(N_BUCKETS)]; //[7:5]
        next_bucket = select_bucket + 1;
         tmp_sum = buckets[select_bucket] + man_in;
          // Check for overflow (carry out)
            if (tmp_sum > $signed({1'b0, {(BUCKET_WIDTH){1'b1}}})) begin
                carry_out = 1'b1;
            end else begin
                carry_out = 1'b0;
            end
    end

    // -------------------------------------------------------------------------
    // Bucket Accumulation Logic
    // -------------------------------------------------------------------------
    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            for (int i = 0; i < N_BUCKETS; i++) begin
                buckets[i] <= '0;
                bucket_exp[i] <= '0;
            end
            psum_out   <= '0;
            psum_valid <= 1'b0;
            front_ptr  <= '0;
            rear_ptr   <= '0;
            Emax       <= '0;
        end else if (valid_in) begin
            if (carry_out) begin
                // Inter-bucket carry propagation
                if (select_bucket == N_BUCKETS-1) begin
                    // Overflow at max bucket -> flush to FP accumulator
                    psum_out   <= buckets[select_bucket];
                    psum_valid <= 1'b1;
                    buckets[select_bucket] <= '0;
                end else begin
                    // Propagate carry to next bucket
                    buckets[next_bucket] <= buckets[next_bucket] + (tmp_sum >>> $clog2(BUCKET_WIDTH));
                    buckets[select_bucket] <= tmp_sum[BUCKET_WIDTH-1:0];
                end
            end else begin
                // Normal accumulation in fixed-point domain
                buckets[select_bucket] <= tmp_sum[BUCKET_WIDTH-1:0];
            end

            // Adaptive circular update (tracking max exponent)
            if (exp_in > Emax) begin
                Emax <= exp_in;
                front_ptr <= select_bucket;
            end
        end
    end

endmodule
