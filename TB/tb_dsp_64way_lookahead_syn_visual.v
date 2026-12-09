`timescale 1ns/1ps

module tb_dsp_64way_lookahead_syn_visual;

// ============================================================
// Parameters
// ============================================================

parameter NBLOCKS = 256;
parameter real HALF_PERIOD = 1.000;

localparam N = 64 * NBLOCKS;

// Updated DFE coefficients (Q7)
localparam integer DFE_C1 = 25;
localparam integer DFE_C2 = -34;
localparam integer DFE_FL = 7;

// ============================================================
// Clock and Reset
// ============================================================

reg clk = 0;
reg clk_enable = 0;

initial begin
    wait(clk_enable == 1'b1);
    forever #(HALF_PERIOD) clk = ~clk;
end

reg rst_n = 1;
reg [383:0] adc_in = 0;

wire [127:0] data_out;
wire out_valid;
wire [63:0] out_valid_mask;

// ============================================================
// DUT
// ============================================================

dsp_64way_lookahead U_DUT (
    .clk            (clk),
    .rst_n          (rst_n),
    .adc_in         (adc_in),
    .data_out       (data_out),
    .out_valid      (out_valid),
    .out_valid_mask (out_valid_mask)
);

// ============================================================
// SDF Annotation
// ============================================================

`ifdef SDF
initial begin
    $sdf_annotate(
        "dsp_64way_lookahead_SYN.sdf",
        U_DUT,
        ,
        "sdf_annotate.log",
        "MAXIMUM"
    );
end
`endif

// ============================================================
// Internal Signal Observation
// ============================================================

integer fv;

reg [639:0] main_snap;
reg [639:0] para_snap;
reg [127:0] region_snap;

reg [639:0] main_pending;
reg [639:0] para_pending;
reg [127:0] region_pending;

reg [1:0] state_snap [0:63];
reg signed [11:0] z_snap [0:63];

// Reconstruction uses captured FFE signals
// and actual registered Gray decisions.

reg [1:0] prev_r1 = 2'b01;
reg [1:0] prev_r2 = 2'b01;

reg prev_s1 = 0;
reg prev_s2 = 0;

integer d1_level;
integer d2_level;
integer fb;

// ============================================================
// Candidate Level Selection
// ============================================================

function integer candidate_level(
    input [1:0] r,
    input bit sel_bit
);
begin
    case(r)
        2'b01:
            candidate_level = sel_bit ? -43 : -128;

        2'b10:
            candidate_level = sel_bit ? -43 : 43;

        2'b11:
            candidate_level = sel_bit ? 128 : 43;

        default:
            candidate_level = 0;
    endcase
end
endfunction

// ============================================================
// Test Data and Variables
// ============================================================

integer adc_mem [0:N-1];
integer gold_mem [0:N-1];

integer fa;
integer fg;
integer fo;
integer fm;

integer k;
integer b;
integer j;
integer rc;
integer cycle;
integer idx;

integer errors = 0;
integer mask_errors = 0;
integer valid_errors = 0;
integer invalid_errors = 0;
integer reset_errors = 0;

integer bit_errors = 0;
integer unknown_symbols = 0;
integer boundary_errors = 0;
integer group_errors = 0;
integer valid_samples = 0;

reg [1:0] actual;
reg [1:0] expected;
reg [1:0] diff;

reg expected_valid;

// ============================================================
// Main Simulation
// ============================================================

initial begin

    #0.001;
    rst_n = 0;

    // --------------------------------------------------------
    // Read ADC Input and Golden Data
    // --------------------------------------------------------

    fa = $fopen("adc_64way_input.txt", "r");
    fg = $fopen("golden_dfe_64way.txt", "r");

    if(!fa || !fg)
        $fatal(1, "Cannot open ADC or golden data");

    for(k = 0; k < N; k = k + 1) begin

        rc = $fscanf(fa, "%d", adc_mem[k]);

        if(rc != 1 ||
           adc_mem[k] < -32 ||
           adc_mem[k] > 31)
            $fatal(1, "Bad ADC sample %0d", k);

        rc = $fscanf(fg, "%d", gold_mem[k]);

        if(rc != 1 ||
           gold_mem[k] < 0 ||
           gold_mem[k] > 3)
            $fatal(1, "Bad golden sample %0d", k);

    end

    $fclose(fa);
    $fclose(fg);

    // --------------------------------------------------------
    // Open Output Files
    // --------------------------------------------------------

`ifdef SDF

    fo = $fopen("gate_sdf_dsp_64way.txt", "w");
    fm = $fopen("gate_sdf_dsp_valid_64way.txt", "w");
    fv = $fopen("sdf_dsp_visual.csv", "w");

`else

    fo = $fopen("gate_dsp_64way.txt", "w");
    fm = $fopen("gate_dsp_valid_64way.txt", "w");
    fv = $fopen("syn_dsp_visual.csv", "w");

`endif

    if(!fv)
        $fatal(1, "Cannot open visual CSV");

    if(!fo || !fm)
        $fatal(1, "Cannot open output files");

    $fwrite(
        fv,
        "index,block,lane,adc,main,para,dfe,region,state,gray,valid\n"
    );

    // --------------------------------------------------------
    // Reset and First Input Block
    // --------------------------------------------------------

    #20;

    if({out_valid, out_valid_mask, data_out} !== 193'b0)
        reset_errors = reset_errors + 1;

    for(j = 0; j < 64; j = j + 1)
        adc_in[j*6+:6] = adc_mem[j];

    rst_n = 1;

    $display("Reset released at %0t", $time);

    #5;

    clk_enable = 1;

    $display("========================================");

`ifdef SDF
    $display("Simulation mode : Gate-level SDF");
`else
    $display("Simulation mode : Gate-level");
`endif

    $display(
        "Clock frequency : %0.3f MHz",
        1000.0 / (2.0 * HALF_PERIOD)
    );

    $display(
        "DSP throughput  : %0.3f Gb/s",
        128.0 / (2.0 * HALF_PERIOD)
    );

    $display(
        "DFE coefficients: C1=%0d C2=%0d",
        DFE_C1,
        DFE_C2
    );

    $display("========================================");

    // --------------------------------------------------------
    // Pipeline Simulation
    // --------------------------------------------------------

    for(cycle = 1;
        cycle <= NBLOCKS + 4;
        cycle = cycle + 1) begin

        @(posedge clk);

        // Move previous block snapshot into
        // the output-aligned observation stage.

        if(cycle >= 5) begin

            main_snap = main_pending;
            para_snap = para_pending;
            region_snap = region_pending;

        end

        // Capture FFE and region signals entering
        // the candidate pipeline.

        if(cycle >= 4) begin

            main_pending = U_DUT.y_main;
            para_pending = U_DUT.y_para;
            region_pending = U_DUT.U_DFE.region;

        end

        // ----------------------------------------------------
        // Launch Next Input Block
        // ----------------------------------------------------

        #0.2;

        if(cycle < NBLOCKS) begin

            for(j = 0; j < 64; j = j + 1)
                adc_in[j*6+:6] =
                    adc_mem[cycle*64+j];

        end
        else begin

            adc_in = 0;

        end

        #0.6;

        // ----------------------------------------------------
        // Pipeline Warm-up
        // ----------------------------------------------------

        if(cycle < 5) begin

            if(out_valid !== 1'b0) begin

                valid_errors = valid_errors + 1;

                $display(
                    "VALID ERROR cycle=%0d expected=0 actual=%b time=%0t",
                    cycle,
                    out_valid,
                    $time
                );

            end

            if(out_valid_mask !== 64'b0) begin

                mask_errors = mask_errors + 1;

                $display(
                    "MASK ERROR warmup cycle=%0d expected=0 actual=%h time=%0t",
                    cycle,
                    out_valid_mask,
                    $time
                );

            end

        end

        // ----------------------------------------------------
        // Valid Output Blocks
        // ----------------------------------------------------

        else begin

            b = cycle - 5;

            if(out_valid !== 1'b1) begin

                valid_errors = valid_errors + 1;

                $display(
                    "VALID ERROR cycle=%0d expected=1 actual=%b time=%0t",
                    cycle,
                    out_valid,
                    $time
                );

            end

            if(b == 0)
                $display(
                    "First expected output cycle=%0d valid=%b mask=%h",
                    cycle,
                    out_valid,
                    out_valid_mask
                );

            // ------------------------------------------------
            // Check All 64 Lanes
            // ------------------------------------------------

            for(j = 0; j < 64; j = j + 1) begin

                idx = b*64 + j;

                expected_valid = (idx >= 11);

                actual = data_out[j*2+:2];
                expected = gold_mem[idx];

                // --------------------------------------------
                // Valid Mask Verification
                // --------------------------------------------

                if(out_valid_mask[j] !== expected_valid) begin

                    mask_errors = mask_errors + 1;

                    $display(
                        "MASK ERROR cycle=%0d block=%0d lane=%0d expected=%b actual=%b time=%0t",
                        cycle,
                        b,
                        j,
                        expected_valid,
                        out_valid_mask[j],
                        $time
                    );

                end

                // --------------------------------------------
                // Valid Symbol Verification
                // --------------------------------------------

                if(expected_valid) begin

                    valid_samples = valid_samples + 1;

                    // Previous valid decisions are actual
                    // DUT outputs, not golden data.

                    state_snap[j] = {prev_s1, prev_s2};

                    d1_level = candidate_level(
                        prev_r1,
                        prev_s1
                    );

                    d2_level = candidate_level(
                        prev_r2,
                        prev_s2
                    );

                    // ========================================
                    // Updated DFE Feedback
                    //
                    // C1 =  25 / 128
                    // C2 = -34 / 128
                    //
                    // Arithmetic right shift preserves
                    // the signed fixed-point floor operation.
                    // ========================================

                    fb = (
                        DFE_C1 * d1_level +
                        DFE_C2 * d2_level
                    ) >>> DFE_FL;

                    z_snap[j] =
                        $signed(main_snap[j*10+:10]) - fb;

                    // ----------------------------------------
                    // Internal Unknown Signal Check
                    // ----------------------------------------

                    if((^{
                        main_snap[j*10+:10],
                        para_snap[j*10+:10],
                        z_snap[j],
                        region_snap[j*2+:2],
                        state_snap[j]
                    }) === 1'bx)

                        $fatal(
                            1,
                            "Unknown internal signal at %0d",
                            idx
                        );

                    // ----------------------------------------
                    // Export Visual Data
                    // ----------------------------------------

                    $fwrite(
                        fv,
                        "%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,1\n",
                        idx,
                        b,
                        j,
                        adc_mem[idx-3],
                        $signed(main_snap[j*10+:10]),
                        $signed(para_snap[j*10+:10]),
                        $signed(z_snap[j]),
                        region_snap[j*2+:2],
                        state_snap[j],
                        actual
                    );

                    // ----------------------------------------
                    // Reconstructed DFE Slicer Verification
                    // ----------------------------------------

                    if((
                        z_snap[j] <= -12'sd86 ? 2'b00 :
                        z_snap[j] <=  12'sd0  ? 2'b01 :
                        z_snap[j] <=  12'sd85 ? 2'b11 :
                                               2'b10
                    ) !== actual)

                        $fatal(
                            1,
                            "Internal DFE / output mismatch at %0d",
                            idx
                        );

                    // ----------------------------------------
                    // Update Region History
                    // ----------------------------------------

                    prev_r2 = prev_r1;

                    prev_r1 = region_snap[j*2+:2];

                    // ----------------------------------------
                    // Update Decision History
                    // ----------------------------------------

                    prev_s2 = prev_s1;

                    // Gray code to binary LSB

                    prev_s1 = actual[1] ^ actual[0];

                    // ----------------------------------------
                    // Compare with Golden Data
                    // ----------------------------------------

                    if(actual !== expected) begin

                        errors = errors + 1;

                        $display(
                            "Mismatch block=%0d lane=%0d expected=%b actual=%b",
                            b,
                            j,
                            expected,
                            actual
                        );

                        if(b > 0 && j < 2)
                            boundary_errors =
                                boundary_errors + 1;

                        if(j >= 8 && j%8 < 2)
                            group_errors =
                                group_errors + 1;

                    end

                    // ----------------------------------------
                    // Bit Error Calculation
                    // ----------------------------------------

                    if((^actual) === 1'bx) begin

                        unknown_symbols =
                            unknown_symbols + 1;

                    end
                    else begin

                        diff = actual ^ expected;

                        bit_errors =
                            bit_errors +
                            diff[0] +
                            diff[1];

                    end

                end

                // --------------------------------------------
                // Invalid Lane Verification
                // --------------------------------------------

                else if(actual !== 2'b00) begin

                    invalid_errors = invalid_errors + 1;

                end

                // --------------------------------------------
                // Export DSP Output and Valid Mask
                // --------------------------------------------

                $fwrite(fo, "%0d ", actual);

                $fwrite(
                    fm,
                    "%0d ",
                    out_valid_mask[j]
                );

            end

            $fwrite(fo, "\n");
            $fwrite(fm, "\n");

        end

    end

    // ========================================================
    // Close Output Files
    // ========================================================

    $fclose(fo);
    $fclose(fm);
    $fclose(fv);

    // ========================================================
    // Simulation Summary
    // ========================================================

    $display("========================================");

`ifdef SDF
    $display("Simulation mode : Gate-level SDF");
`else
    $display("Simulation mode : Gate-level");
`endif

    $display(
        "Clock frequency : %0.3f MHz",
        1000.0 / (2.0 * HALF_PERIOD)
    );

    $display(
        "DSP throughput  : %0.3f Gb/s",
        128.0 / (2.0 * HALF_PERIOD)
    );

    $display("Blocks                 = %0d", NBLOCKS);
    $display("Valid symbols          = %0d", valid_samples);
    $display("Valid bits             = %0d", 2*valid_samples);

    $display("Symbol errors          = %0d", errors);
    $display("Known bit errors       = %0d", bit_errors);
    $display("Unknown symbols        = %0d", unknown_symbols);

    $display("Block boundary errors  = %0d", boundary_errors);
    $display("Group boundary errors  = %0d", group_errors);

    $display("Mask errors            = %0d", mask_errors);
    $display("Valid errors           = %0d", valid_errors);
    $display("Invalid errors         = %0d", invalid_errors);
    $display("Reset errors           = %0d", reset_errors);

    $display("========================================");

    if(errors +
       mask_errors +
       valid_errors +
       invalid_errors +
       reset_errors != 0)

        $fatal(1, "FAIL");

    $display("PASS");

    $finish;

end

endmodule
