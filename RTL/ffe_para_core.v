module ffe_para_core (
    input clk,
    input rst_n,

    input signed [5:0] x1,
    input signed [5:0] x2,
    input signed [5:0] x3,
    input signed [5:0] x4,

    output reg signed [9:0] y
);

// Sign Extension
wire signed [15:0] e1, e2, e3, e4;

assign e1 = {{10{x1[5]}}, x1};
assign e2 = {{10{x2[5]}}, x2};
assign e3 = {{10{x3[5]}}, x3};
assign e4 = {{10{x4[5]}}, x4};

// CSD coefficients (Q format: FL = 7)
// [-56, 192, -9, 7]

// CSD Product Registers
reg signed [15:0] m1, m2, m3, m4;

// Pipeline Stage 1
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        m1 <= 16'sd0;
        m2 <= 16'sd0;
        m3 <= 16'sd0;
        m4 <= 16'sd0;
    end
    else begin
        m1 <= -(e1 <<< 6) + (e1 <<< 3);  // -56
        m2 <=  (e2 <<< 8) - (e2 <<< 6);  // 192
        m3 <= -(e3 <<< 3) - e3;          // -9
        m4 <=  (e4 <<< 3) - e4;          // 7
    end
end

// Adder Tree - Level 1
wire signed [16:0] s1, s2;

assign s1 = m1 + m2;
assign s2 = m3 + m4;

// Adder Tree - Level 2
wire signed [17:0] a0;

assign a0 = s1 + s2;

// Pipeline Stage 2
// Fractional bits: 12 -> 7
// Saturation: -512 ~ +511
always @(posedge clk or negedge rst_n) begin
    if (!rst_n)
        y <= 10'sd0;
    else begin
        if (a0 >= 18'sd16384)
            y <= 10'sd511;
        else if (a0 < -18'sd16384)
            y <= 10'sb1000000000;
        else
            y <= a0[14:5];
    end
end

endmodule
