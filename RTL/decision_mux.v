module decision_mux (
    input [1:0] dec00,
    input [1:0] dec01,
    input [1:0] dec10,
    input [1:0] dec11,

    input s1,
    input s2,

    output [1:0] decision
);

    wire [1:0] mux0, mux1;

    assign mux0 = s2 ? dec01 : dec00;
    assign mux1 = s2 ? dec11 : dec10;

    assign decision = s1 ? mux1 : mux0;

endmodule
