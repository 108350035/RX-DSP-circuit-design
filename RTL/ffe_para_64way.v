
module ffe_para_64way (
    input          clk,
    input          rst_n,
    input  [449:0] data_window,
    output [639:0] y_para
);

// Unpack 75 ADC samples
wire signed [5:0] x [0:74];

genvar j;

generate
    for (j = 0; j < 75; j = j + 1) begin : UNPACK
        assign x[j] = data_window[j*6 +: 6];
    end
endgenerate

// 64-way Parallel FFE
genvar i;

generate
    for (i = 0; i < 64; i = i + 1) begin : PARA_LANE

        ffe_para_core U_PARA_CORE (
            .clk   (clk),
            .rst_n (rst_n),

            .x1 (x[i+9]),
            .x2 (x[i+8]),
            .x3 (x[i+7]),
            .x4 (x[i+6]),

            .y (y_para[i*10 +: 10])
        );

    end
endgenerate

endmodule

