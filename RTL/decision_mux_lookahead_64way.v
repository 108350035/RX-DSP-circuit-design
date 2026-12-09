
module decision_mux_lookahead_64way (
    input clk,
    input rst_n,

    input in_valid,
    input [63:0] valid_mask,

    input [127:0] dec00,
    input [127:0] dec01,
    input [127:0] dec10,
    input [127:0] dec11,

    output [127:0] decision
);

// ========================================
// Feedback State Register
//
// prev_state[1] = s1
// prev_state[0] = s2
// ========================================

reg [1:0] prev_state;

wire [1:0] next_state;

// ========================================
// Internal Signals
// ========================================

// 64 Lane Transition Tables
wire [511:0] lane_transition;

// 64 Local Inclusive Prefix Tables
wire [511:0] local_prefix;

// 8 Group Transition Tables
wire [63:0] group_transition;

// 8 Global Inclusive Prefix Tables
wire [63:0] group_prefix;

// Complete 64-way Transition Table
wire [7:0] block_transition;

// Input State of Each Group
wire [1:0] group_state [0:7];

// Input State of Each Lane
wire [1:0] lane_state [0:63];

// ========================================
// State Selection Function
// ========================================

function [1:0] select_state;

    input [7:0] transition;
    input [1:0] state;

    begin

        case (state)

            2'b00:
                select_state = transition[1:0];

            2'b01:
                select_state = transition[3:2];

            2'b10:
                select_state = transition[5:4];

            2'b11:
                select_state = transition[7:6];

            default:
                select_state = 2'bxx;

        endcase

    end

endfunction

// ========================================
// Stage 1
// 64 Lane Transition Tables
// ========================================

genvar i;

generate
    for (i = 0; i < 64; i = i + 1)
    begin : TRANSITION_LANE

        wire lane_valid;

        assign lane_valid =
            in_valid & valid_mask[i];

        state_transition_core U_TRANSITION (
            .dec00 (
                dec00[i*2 +: 2]
            ),

            .dec01 (
                dec01[i*2 +: 2]
            ),

            .dec10 (
                dec10[i*2 +: 2]
            ),

            .dec11 (
                dec11[i*2 +: 2]
            ),

            .lane_valid (
                lane_valid
            ),

            .transition (
                lane_transition[i*8 +: 8]
            )
        );

    end
endgenerate

// ========================================
// Stage 2
// 8 Local Prefix Networks
//
// Each Group Contains 8 Lanes
// ========================================

genvar g;

generate
    for (g = 0; g < 8; g = g + 1)
    begin : LOCAL_GROUP

        lookahead_group_8way U_LOCAL_PREFIX (

            .transition_in (
                lane_transition[g*64 +: 64]
            ),

            .prefix_out (
                local_prefix[g*64 +: 64]
            ),

            .group_transition (
                group_transition[g*8 +: 8]
            )

        );

    end
endgenerate

// ========================================
// Stage 3
// Global Group Prefix Network
// ========================================

group_prefix_8way U_GLOBAL_PREFIX (

    .group_transition_in (
        group_transition
    ),

    .group_prefix_out (
        group_prefix
    ),

    .block_transition (
        block_transition
    )

);

// ========================================
// Stage 4
// Group Input State Selection
//
// Group 0 uses prev_state.
//
// Group g uses global prefix H[g-1].
// ========================================

genvar j;

generate
    for (j = 0; j < 8; j = j + 1)
    begin : GROUP_STATE

        if (j == 0)
        begin : FIRST_GROUP

            assign group_state[j] =
                prev_state;

        end

        else
        begin : OTHER_GROUP

            assign group_state[j] =
                select_state(
                    group_prefix[(j-1)*8 +: 8],
                    prev_state
                );

        end

    end
endgenerate

// ========================================
// Stage 5
// Local Lane Input State Selection
//
// First Lane of Each Group:
//     Use Group Input State
//
// Other Lanes:
//     Use Previous Local Prefix
// ========================================

genvar k;

generate
    for (k = 0; k < 64; k = k + 1)
    begin : LANE_STATE

        if ((k % 8) == 0)
        begin : FIRST_LANE

            assign lane_state[k] =
                group_state[k/8];

        end

        else
        begin : OTHER_LANE

            assign lane_state[k] =
                select_state(
                    local_prefix[(k-1)*8 +: 8],
                    group_state[k/8]
                );

        end

    end
endgenerate

// ========================================
// Stage 6
// Final Decision MUX
// ========================================

genvar m;

generate
    for (m = 0; m < 64; m = m + 1)
    begin : DECISION_LANE

        wire [1:0] selected_decision;

        wire lane_valid;

        assign lane_valid =
            in_valid & valid_mask[m];

        decision_mux U_DECISION_MUX (

            .dec00 (
                dec00[m*2 +: 2]
            ),

            .dec01 (
                dec01[m*2 +: 2]
            ),

            .dec10 (
                dec10[m*2 +: 2]
            ),

            .dec11 (
                dec11[m*2 +: 2]
            ),

            .s1 (
                lane_state[m][1]
            ),

            .s2 (
                lane_state[m][0]
            ),

            .decision (
                selected_decision
            )

        );

        assign decision[m*2 +: 2] =
            lane_valid ?
            selected_decision :
            2'b00;

    end
endgenerate

// ========================================
// Block Feedback State
//
// S64 = T_BLOCK(S0)
// ========================================

assign next_state =
    select_state(
        block_transition,
        prev_state
    );

// ========================================
// Cross-Block Feedback Register
// ========================================

always @(posedge clk or negedge rst_n) begin

    if (!rst_n) begin

        prev_state <= 2'b00;

    end

    else if (in_valid) begin

        prev_state <= next_state;

    end

end

endmodule

