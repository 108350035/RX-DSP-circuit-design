
module partial_decision_64way (
    input  [639:0] y_para,
    output [127:0] region
);

// ========================================
// 64-way Partial Decision
// ========================================

genvar i;

generate

    for (i = 0; i < 64; i = i + 1) begin : PD_LANE

        wire signed [9:0] para_data;

        assign para_data = y_para[i*10 +: 10];

        partial_decision U_PD (
            .in     (para_data),
            .region (region[i*2 +: 2])
        );

    end

endgenerate

endmodule

