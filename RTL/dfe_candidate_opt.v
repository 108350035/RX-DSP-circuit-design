module dfe_candidate_opt (
    input signed [9:0] y_main,
    input [1:0] r1, r2,
    output [1:0] dec00, dec01, dec10, dec11
);

    // Candidate level index:
    // 0=-128, 1=-43, 2=43, 3=128, 4=0.

    function [2:0] level_index;
        input [1:0] region;
        input sel;
        begin
            case (region)
                2'b01: level_index = sel ? 3'd1 : 3'd0;
                2'b10: level_index = sel ? 3'd1 : 3'd2;
                2'b11: level_index = sel ? 3'd3 : 3'd2;
                default: level_index = 3'd4;
            endcase
        end
    endfunction

    // DFE coefficients:
    // C1 =  25 / 128
    // C2 = -34 / 128
    //
    // FB = floor((25*d1 - 34*d2)/128)
    //
    // T1 = -86 + FB
    // T2 =       FB
    // T3 =  85 + FB
    //
    // Packed signed thresholds:
    // T1, T2, T3 (9 bits each).

    function [26:0] threshold_lut;
        input [2:0] a, b;
        begin
            case ({a,b})

                // d1 = -128
                6'b000000: threshold_lut = {-9'sd77,   9'sd9,  9'sd94};
                6'b000001: threshold_lut = {-9'sd100, -9'sd14, 9'sd71};
                6'b000010: threshold_lut = {-9'sd123, -9'sd37, 9'sd48};
                6'b000011: threshold_lut = {-9'sd145, -9'sd59, 9'sd26};
                6'b000100: threshold_lut = {-9'sd111, -9'sd25, 9'sd60};

                // d1 = -43
                6'b001000: threshold_lut = {-9'sd61,   9'sd25, 9'sd110};
                6'b001001: threshold_lut = {-9'sd83,   9'sd3,  9'sd88};
                6'b001010: threshold_lut = {-9'sd106, -9'sd20, 9'sd65};
                6'b001011: threshold_lut = {-9'sd129, -9'sd43, 9'sd42};
                6'b001100: threshold_lut = {-9'sd95,  -9'sd9,  9'sd76};

                // d1 = 43
                6'b010000: threshold_lut = {-9'sd44,   9'sd42, 9'sd127};
                6'b010001: threshold_lut = {-9'sd67,   9'sd19, 9'sd104};
                6'b010010: threshold_lut = {-9'sd90,  -9'sd4,  9'sd81};
                6'b010011: threshold_lut = {-9'sd112, -9'sd26, 9'sd59};
                6'b010100: threshold_lut = {-9'sd78,   9'sd8,  9'sd93};

                // d1 = 128
                6'b011000: threshold_lut = {-9'sd27,   9'sd59, 9'sd144};
                6'b011001: threshold_lut = {-9'sd50,   9'sd36, 9'sd121};
                6'b011010: threshold_lut = {-9'sd73,   9'sd13, 9'sd98};
                6'b011011: threshold_lut = {-9'sd95,  -9'sd9,  9'sd76};
                6'b011100: threshold_lut = {-9'sd61,   9'sd25, 9'sd110};

                // d1 = 0 (default region)
                6'b100000: threshold_lut = {-9'sd52,   9'sd34, 9'sd119};
                6'b100001: threshold_lut = {-9'sd75,   9'sd11, 9'sd96};
                6'b100010: threshold_lut = {-9'sd98,  -9'sd12, 9'sd73};
                6'b100011: threshold_lut = {-9'sd120, -9'sd34, 9'sd51};
                6'b100100: threshold_lut = {-9'sd86,   9'sd0,  9'sd85};

                default: threshold_lut = {-9'sd86, 9'sd0, 9'sd85};

            endcase
        end
    endfunction

    // PAM4 decision using precomputed thresholds
    function [1:0] slice_threshold;
        input signed [9:0] y;
        input [26:0] thresholds;

        reg signed [8:0] t1, t2, t3;

        begin
            {t1,t2,t3} = thresholds;

            if (y <= t1)
                slice_threshold = 2'b00;
            else if (y <= t2)
                slice_threshold = 2'b01;
            else if (y <= t3)
                slice_threshold = 2'b10;
            else
                slice_threshold = 2'b11;
        end
    endfunction

    // Candidate level indices
    wire [2:0] a0, a1, b0, b1;

    assign a0 = level_index(r1, 1'b0);
    assign a1 = level_index(r1, 1'b1);

    assign b0 = level_index(r2, 1'b0);
    assign b1 = level_index(r2, 1'b1);

    // Four candidate decisions
    assign dec00 = slice_threshold(
        y_main, threshold_lut(a0,b0));

    assign dec01 = slice_threshold(
        y_main, threshold_lut(a0,b1));

    assign dec10 = slice_threshold(
        y_main, threshold_lut(a1,b0));

    assign dec11 = slice_threshold(
        y_main, threshold_lut(a1,b1));

endmodule
