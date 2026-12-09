module ffe_main_core (
    input clk,
    input rst_n,

    input signed [5:0] x1,
    input signed [5:0] x2,
    input signed [5:0] x3,
    input signed [5:0] x4,
    input signed [5:0] x5,
    input signed [5:0] x6,
    input signed [5:0] x7,
    input signed [5:0] x8,
    input signed [5:0] x9,
    input signed [5:0] x10,
    input signed [5:0] x11,
    input signed [5:0] x12,

    output reg signed [9:0] y
);

// Sign Extension
wire signed [15:0] e1, e2, e3, e4;
wire signed [15:0] e5, e6, e7, e8;
wire signed [15:0] e9, e10, e11, e12;

assign e1  = {{10{x1[5]}},  x1};
assign e2  = {{10{x2[5]}},  x2};
assign e3  = {{10{x3[5]}},  x3};
assign e4  = {{10{x4[5]}},  x4};
assign e5  = {{10{x5[5]}},  x5};
assign e6  = {{10{x6[5]}},  x6};
assign e7  = {{10{x7[5]}},  x7};
assign e8  = {{10{x8[5]}},  x8};
assign e9  = {{10{x9[5]}},  x9};
assign e10 = {{10{x10[5]}}, x10};
assign e11 = {{10{x11[5]}}, x11};
assign e12 = {{10{x12[5]}}, x12};

// CSD coefficients (Q format: FL = 7)
// [-4, 14, -56, 192, 40, -48,
//  -8, -3,   0,  -1, -1,  -1]

// CSD Product Registers
reg signed [15:0] m1, m2, m3, m4;
reg signed [15:0] m5, m6, m7, m8;
reg signed [15:0] m9, m10, m11, m12;

// Pipeline Stage 1
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        m1  <= 16'sd0;
        m2  <= 16'sd0;
        m3  <= 16'sd0;
        m4  <= 16'sd0;
        m5  <= 16'sd0;
        m6  <= 16'sd0;
        m7  <= 16'sd0;
        m8  <= 16'sd0;
        m9  <= 16'sd0;
        m10 <= 16'sd0;
        m11 <= 16'sd0;
        m12 <= 16'sd0;
    end
    else begin
        m1  <= -(e1 <<< 2);                 // -4
        m2  <=  (e2 <<< 4) - (e2 <<< 1);   // 14
        m3  <= -(e3 <<< 6) + (e3 <<< 3);   // -56
        m4  <=  (e4 <<< 8) - (e4 <<< 6);   // 192
        m5  <=  (e5 <<< 5) + (e5 <<< 3);   // 40
        m6  <= -(e6 <<< 6) + (e6 <<< 4);   // -48
        m7  <= -(e7 <<< 3);                 // -8
        m8  <= -(e8 <<< 2) + e8;           // -3
        m9  <= 16'sd0;                     // 0
        m10 <= -e10;                       // -1
        m11 <= -e11;                       // -1
        m12 <= -e12;                       // -1
    end
end

// Adder Tree - Level 1
wire signed [16:0] s1, s2, s3;
wire signed [16:0] s4, s5, s6;

assign s1 = m1  + m2;
assign s2 = m3  + m4;
assign s3 = m5  + m6;
assign s4 = m7  + m8;
assign s5 = m9  + m10;
assign s6 = m11 + m12;

// Adder Tree - Level 2
wire signed [17:0] t1, t2, t3;

assign t1 = s1 + s2;
assign t2 = s3 + s4;
assign t3 = s5 + s6;

// Adder Tree - Level 3
wire signed [18:0] u1;

assign u1 = t1 + t2;

// Adder Tree - Level 4
wire signed [19:0] a0;

assign a0 = u1 + t3;

// Pipeline Stage 2
// Fractional bits: 12 -> 7
// Saturation: -512 ~ +511
always @(posedge clk or negedge rst_n) begin
    if (!rst_n)
        y <= 10'sd0;
    else begin
        if (a0 >= 20'sd16384)
            y <= 10'sd511;
        else if (a0 < -20'sd16384)
            y <= 10'sb1000000000;
        else
            y <= a0[14:5];
    end
end

endmodule
