
module state_compose (
    input [7:0] transition_a,
    input [7:0] transition_b,

    output [7:0] transition_out
);

// ========================================
// State Transition Composition
//
// transition_out = T_B o T_A
//
// T_OUT(s) = T_B(T_A(s))
// ========================================

// Intermediate States from Transition A

wire [1:0] a00;
wire [1:0] a01;
wire [1:0] a10;
wire [1:0] a11;

assign a00 = transition_a[1:0];
assign a01 = transition_a[3:2];
assign a10 = transition_a[5:4];
assign a11 = transition_a[7:6];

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
// Parallel State Composition
// ========================================

assign transition_out[1:0] =
    select_state(transition_b, a00);

assign transition_out[3:2] =
    select_state(transition_b, a01);

assign transition_out[5:4] =
    select_state(transition_b, a10);

assign transition_out[7:6] =
    select_state(transition_b, a11);

endmodule

