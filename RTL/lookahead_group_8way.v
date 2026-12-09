
module lookahead_group_8way (
    input [63:0] transition_in,

    output [63:0] prefix_out,
    output [7:0] group_transition
);

// ========================================
// Internal Transition Tables
// ========================================

wire [7:0] t  [0:7];

wire [7:0] p1 [0:7];
wire [7:0] p2 [0:7];
wire [7:0] p3 [0:7];

// ========================================
// Unpack Input Transition Tables
// ========================================

genvar i;

generate
    for (i = 0; i < 8; i = i + 1) begin : UNPACK

        assign t[i] =
            transition_in[i*8 +: 8];

    end
endgenerate

// ========================================
// Prefix Stage 1
// Distance = 1
// 7 Composition Units
// ========================================

genvar j;

generate
    for (j = 0; j < 8; j = j + 1) begin : STAGE1

        if (j >= 1) begin : COMPOSE

            state_compose U_COMPOSE (
                .transition_a   (t[j-1]),
                .transition_b   (t[j]),
                .transition_out (p1[j])
            );

        end
        else begin : BYPASS

            assign p1[j] = t[j];

        end

    end
endgenerate

// ========================================
// Prefix Stage 2
// Distance = 2
// 6 Composition Units
// ========================================

genvar k;

generate
    for (k = 0; k < 8; k = k + 1) begin : STAGE2

        if (k >= 2) begin : COMPOSE

            state_compose U_COMPOSE (
                .transition_a   (p1[k-2]),
                .transition_b   (p1[k]),
                .transition_out (p2[k])
            );

        end
        else begin : BYPASS

            assign p2[k] = p1[k];

        end

    end
endgenerate

// ========================================
// Prefix Stage 3
// Distance = 4
// 4 Composition Units
// ========================================

genvar m;

generate
    for (m = 0; m < 8; m = m + 1) begin : STAGE3

        if (m >= 4) begin : COMPOSE

            state_compose U_COMPOSE (
                .transition_a   (p2[m-4]),
                .transition_b   (p2[m]),
                .transition_out (p3[m])
            );

        end
        else begin : BYPASS

            assign p3[m] = p2[m];

        end

    end
endgenerate

// ========================================
// Pack Inclusive Prefix Tables
// ========================================

genvar n;

generate
    for (n = 0; n < 8; n = n + 1) begin : PACK

        assign prefix_out[n*8 +: 8] =
            p3[n];

    end
endgenerate

// ========================================
// Complete Group Transition
//
// T_GROUP = T7 o T6 o ... o T0
// ========================================

assign group_transition = p3[7];

endmodule

