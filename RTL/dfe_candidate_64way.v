
module dfe_candidate_64way (
    input  [639:0] y_main,

    input  [127:0] r1,
    input  [127:0] r2,

    output [127:0] dec00,
    output [127:0] dec01,
    output [127:0] dec10,
    output [127:0] dec11
);

// ========================================
// 64-way DFE Candidate Generation
// ========================================

genvar i;

generate

    for (i = 0; i < 64; i = i + 1) begin : DFE_LANE

        // Signed Main FFE Output
        wire signed [9:0] main_data;

        // Previous Symbol Regions
        wire [1:0] region1;
        wire [1:0] region2;

        // ================================
        // Unpack Input Data
        // ================================

        assign main_data = y_main[i*10 +: 10];

        assign region1 = r1[i*2 +: 2];
        assign region2 = r2[i*2 +: 2];

        // ================================
        // DFE Candidate Core
        // ================================

        dfe_candidate_opt U_CORE (
            .y_main (main_data),

            .r1 (region1),
            .r2 (region2),

            .dec00 (dec00[i*2 +: 2]),
            .dec01 (dec01[i*2 +: 2]),
            .dec10 (dec10[i*2 +: 2]),
            .dec11 (dec11[i*2 +: 2])
        );

    end

endgenerate

endmodule

