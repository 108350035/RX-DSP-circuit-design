
module ffe_main_64way (
    input          clk,
    input          rst_n,
    input  [449:0] data_window,
    output [639:0] y_main
);

// Unpack 75 ADC samples
wire signed [5:0] x [0:74];

genvar j;

generate
    for (j = 0; j < 75; j = j + 1) begin : UNPACK
        assign x[j] = data_window[j*6 +: 6];
    end
endgenerate

// 64-way Main FFE
genvar i;

generate
    for (i = 0; i < 64; i = i + 1) begin : MAIN_LANE

        ffe_main_core U_MAIN_CORE (
            .clk   (clk),
            .rst_n (rst_n),

            .x1  (x[i+11]),
            .x2  (x[i+10]),
            .x3  (x[i+9]),
            .x4  (x[i+8]),
            .x5  (x[i+7]),
            .x6  (x[i+6]),
            .x7  (x[i+5]),
            .x8  (x[i+4]),
            .x9  (x[i+3]),
            .x10 (x[i+2]),
            .x11 (x[i+1]),
            .x12 (x[i]),

            .y (y_main[i*10 +: 10])
        );

    end
endgenerate

endmodule

