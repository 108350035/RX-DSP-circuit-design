
module state_transition_core (
    input [1:0] dec00,
    input [1:0] dec01,
    input [1:0] dec10,
    input [1:0] dec11,
    input lane_valid,

    output [7:0] transition
);

// ========================================
// State Transition
//
// Current State = {s1, s2}
//
// Next State = {decision[0], s1}
// ========================================

wire [1:0] t00;
wire [1:0] t01;
wire [1:0] t10;
wire [1:0] t11;

// ========================================
// Calculate All Possible Next States
// ========================================

assign t00 = {dec00[0], 1'b0};
assign t01 = {dec01[0], 1'b0};
assign t10 = {dec10[0], 1'b1};
assign t11 = {dec11[0], 1'b1};

// ========================================
// Valid Lane / Identity Transition
// ========================================

assign transition[1:0] =
    lane_valid ? t00 : 2'b00;

assign transition[3:2] =
    lane_valid ? t01 : 2'b01;

assign transition[5:4] =
    lane_valid ? t10 : 2'b10;

assign transition[7:6] =
    lane_valid ? t11 : 2'b11;

endmodule

