
module group_prefix_8way (
    input [63:0] group_transition_in,

    output [63:0] group_prefix_out,
    output [7:0] block_transition
);

// ========================================
// Global Group Prefix Network
//
// Input:
// G0, G1, G2, ... G7
//
// Output:
// H0 = G0
// H1 = G1 o G0
// H2 = G2 o G1 o G0
// ...
// H7 = G7 o ... o G0
// ========================================

lookahead_group_8way U_GLOBAL_PREFIX (
    .transition_in    (group_transition_in),
    .prefix_out       (group_prefix_out),
    .group_transition (block_transition)
);

endmodule

