
module region_history_64way (
    input          clk,
    input          rst_n,

    input          in_valid,
    input  [63:0]  valid_mask,

    input  [127:0] region,

    output [127:0] r1,
    output [127:0] r2
);

// ========================================
// Region History Registers
// ========================================

// Previous 1 valid symbol
reg [1:0] prev_r1;

// Previous 2 valid symbols
reg [1:0] prev_r2;

// ========================================
// Unpack Current Block Regions
// ========================================

wire [1:0] r [0:63];

genvar j;

generate

    for (j = 0; j < 64; j = j + 1) begin : UNPACK

        assign r[j] = region[j*2 +: 2];

    end

endgenerate

// ========================================
// Cross-Block Region History
// ========================================

always @(posedge clk or negedge rst_n) begin

    if (!rst_n) begin

        prev_r1 <= 2'b01;
        prev_r2 <= 2'b01;

    end
    else if (in_valid) begin

        if (valid_mask[63] && valid_mask[62]) begin

            prev_r1 <= r[63];
            prev_r2 <= r[62];

        end

    end

end

// ========================================
// Cross-Lane Region Distribution
// ========================================

genvar i;

generate

    for (i = 0; i < 64; i = i + 1) begin : REGION_LANE

        // ================================
        // Lane 0
        // ================================

        if (i == 0) begin : FIRST_LANE

            assign r1[i*2 +: 2] =
                valid_mask[i] ?
                prev_r1 : 2'b01;

            assign r2[i*2 +: 2] =
                valid_mask[i] ?
                prev_r2 : 2'b01;

        end

        // ================================
        // Lane 1
        // ================================

        else if (i == 1) begin : SECOND_LANE

            assign r1[i*2 +: 2] =
                valid_mask[i] ?
                (valid_mask[0] ?
                 r[0] : prev_r1) :
                2'b01;

            assign r2[i*2 +: 2] =
                valid_mask[i] ?
                (valid_mask[0] ?
                 prev_r1 : prev_r2) :
                2'b01;

        end

        // ================================
        // Lane 2 ~ Lane 63
        // ================================

        else begin : OTHER_LANES

            assign r1[i*2 +: 2] =
                (valid_mask[i] &&
                 valid_mask[i-1]) ?
                r[i-1] : 2'b01;

            assign r2[i*2 +: 2] =
                (valid_mask[i] &&
                 valid_mask[i-1] &&
                 valid_mask[i-2]) ?
                r[i-2] : 2'b01;

        end

    end

endgenerate

endmodule

