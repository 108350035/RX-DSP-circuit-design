module partial_decision (
    input signed [9:0] in,
    output reg [1:0] region
);

    always @(*) begin
        if (in < -10'sd43)
            region = 2'b01;
        else if (in > 10'sd43)
            region = 2'b11;
        else
            region = 2'b10;
    end

endmodule
