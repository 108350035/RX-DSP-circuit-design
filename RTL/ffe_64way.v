
module ffe_64way (
    input          clk,
    input          rst_n,

    input  [383:0] adc_in,

    output [639:0] y_main,
    output [639:0] y_para,

    output         out_valid,
    output [63:0]  valid_mask
);

// ========================================
// ADC History Register
// ========================================

wire [449:0] data_window;

adc_history U_ADC_HISTORY (
    .clk         (clk),
    .rst_n       (rst_n),
    .adc_in      (adc_in),
    .data_window (data_window)
);

// ========================================
// 64-way Main FFE
// ========================================

ffe_main_64way U_MAIN_FFE (
    .clk         (clk),
    .rst_n       (rst_n),
    .data_window (data_window),
    .y_main      (y_main)
);

// ========================================
// 64-way Parallel FFE
// ========================================

ffe_para_64way U_PARA_FFE (
    .clk         (clk),
    .rst_n       (rst_n),
    .data_window (data_window),
    .y_para      (y_para)
);

// ========================================
// Pipeline Valid Control
// ========================================

reg valid_d1;
reg valid_d2;
reg valid_d3;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        valid_d1 <= 1'b0;
        valid_d2 <= 1'b0;
        valid_d3 <= 1'b0;
    end
    else begin
        valid_d1 <= 1'b1;
        valid_d2 <= valid_d1;
        valid_d3 <= valid_d2;
    end
end

assign out_valid = valid_d3;

// ========================================
// First Block Detection
// ========================================

reg history_ready;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n)
        history_ready <= 1'b0;
    else
        history_ready <= 1'b1;
end

// ========================================
// Lane Valid Mask Pipeline
// ========================================

reg [63:0] mask_d1;
reg [63:0] mask_d2;
reg [63:0] mask_d3;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        mask_d1 <= 64'd0;
        mask_d2 <= 64'd0;
        mask_d3 <= 64'd0;
    end
    else begin

        if (history_ready)
            mask_d1 <= 64'hFFFF_FFFF_FFFF_FFFF;
        else
            mask_d1 <= 64'hFFFF_FFFF_FFFF_F800;

        mask_d2 <= mask_d1;
        mask_d3 <= mask_d2;

    end
end

assign valid_mask = mask_d3;

endmodule

