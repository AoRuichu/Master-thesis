package fp8_e4m3_pkg;
    typedef struct packed {
        logic sgn;
        logic signed [4:0] exp;
        logic [3:0] man;
        logic zero;
    } fp8_e4m3_t;
endpackage
