module pu_dfe_64way_lookahead (
    input clk,
    input rst_n,

    input in_valid,
    input [63:0] valid_mask,

    input [639:0] y_main,
    input [639:0] y_para,

    output reg [127:0] data_out,
    output reg out_valid,
    output reg [63:0] out_valid_mask
);

// ========================================
// Internal Signals
// ========================================

// Partial Decision Regions
wire [127:0] region;

// Previous Two Regions
wire [127:0] r1;
wire [127:0] r2;

// Candidate Binary Decisions
wire [127:0] dec00;
wire [127:0] dec01;
wire [127:0] dec10;
wire [127:0] dec11;

// ========================================
// Candidate Pipeline Registers
// ========================================

reg [127:0] dec00_pipe;
reg [127:0] dec01_pipe;
reg [127:0] dec10_pipe;
reg [127:0] dec11_pipe;

reg        valid_pipe;
reg [63:0] mask_pipe;

// Final Binary Decision
wire [127:0] decision;

// Gray Encoded Decision
wire [127:0] gray_out;

// ========================================
// 1. Partial Decision
// ========================================

partial_decision_64way U_PD (
    .y_para (y_para),
    .region (region)
);

// ========================================
// 2. Region History
// ========================================

region_history_64way U_REGION_HISTORY (
    .clk        (clk),
    .rst_n      (rst_n),
    .in_valid   (in_valid),
    .valid_mask (valid_mask),

    .region     (region),

    .r1         (r1),
    .r2         (r2)
);

// ========================================
// 3. Candidate Generation
// ========================================

dfe_candidate_64way U_CANDIDATE (
    .y_main (y_main),

    .r1     (r1),
    .r2     (r2),

    .dec00  (dec00),
    .dec01  (dec01),
    .dec10  (dec10),
    .dec11  (dec11)
);

// ========================================
// 4. Candidate Pipeline Stage
// ========================================

always @(posedge clk or negedge rst_n) begin

    if (!rst_n) begin

        dec00_pipe <= 128'b0;
        dec01_pipe <= 128'b0;
        dec10_pipe <= 128'b0;
        dec11_pipe <= 128'b0;

        valid_pipe <= 1'b0;
        mask_pipe  <= 64'b0;

    end

    else begin

        dec00_pipe <= dec00;
        dec01_pipe <= dec01;
        dec10_pipe <= dec10;
        dec11_pipe <= dec11;

        valid_pipe <= in_valid;
        mask_pipe  <= valid_mask;

    end

end

// ========================================
// 5. Look-ahead Decision MUX
// ========================================

decision_mux_lookahead_64way U_DECISION_MUX (
    .clk        (clk),
    .rst_n      (rst_n),

    .in_valid   (valid_pipe),
    .valid_mask (mask_pipe),

    .dec00      (dec00_pipe),
    .dec01      (dec01_pipe),
    .dec10      (dec10_pipe),
    .dec11      (dec11_pipe),

    .decision   (decision)
);

// ========================================
// 6. Binary to Gray Encoder
//
// Binary 00 -> Gray 00
// Binary 01 -> Gray 01
// Binary 10 -> Gray 11
// Binary 11 -> Gray 10
// ========================================

genvar i;

generate
    for (i = 0; i < 64; i = i + 1)
    begin : GRAY_LANE

        assign gray_out[i*2+1] =
            decision[i*2+1];

        assign gray_out[i*2] =
            decision[i*2+1] ^
            decision[i*2];

    end
endgenerate

// ========================================
// 7. Output Register
// ========================================

always @(posedge clk or negedge rst_n) begin

    if (!rst_n) begin

        data_out       <= 128'b0;
        out_valid      <= 1'b0;
        out_valid_mask <= 64'b0;

    end

    else begin

        out_valid <= valid_pipe;

        if (valid_pipe) begin

            data_out       <= gray_out;
            out_valid_mask <= mask_pipe;

        end

        else begin

            data_out       <= 128'b0;
            out_valid_mask <= 64'b0;

        end

    end

end

endmodule
