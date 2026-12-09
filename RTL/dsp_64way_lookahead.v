module dsp_64way_lookahead (
    input          clk,
    input          rst_n,
    input  [383:0] adc_in,
    output [127:0] data_out,
    output         out_valid,
    output [63:0]  out_valid_mask
);

wire [639:0] y_main;
wire [639:0] y_para;
wire         ffe_valid;
wire [63:0]  ffe_valid_mask;

ffe_64way U_FFE (
    .clk        (clk),
    .rst_n      (rst_n),
    .adc_in     (adc_in),
    .y_main     (y_main),
    .y_para     (y_para),
    .out_valid  (ffe_valid),
    .valid_mask (ffe_valid_mask)
);

pu_dfe_64way_lookahead U_DFE (
    .clk            (clk),
    .rst_n          (rst_n),
    .in_valid       (ffe_valid),
    .valid_mask     (ffe_valid_mask),
    .y_main         (y_main),
    .y_para         (y_para),
    .data_out       (data_out),
    .out_valid      (out_valid),
    .out_valid_mask (out_valid_mask)
);

endmodule
