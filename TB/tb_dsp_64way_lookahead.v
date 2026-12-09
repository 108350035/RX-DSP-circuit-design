
`timescale 1ns/1ps

module tb_dsp_64way_lookahead;

// ============================================================
// Parameters
// ============================================================

parameter NBLOCKS = 256;
parameter real HALF_PERIOD = 1.000;  // 500 MHz

localparam N = 64 * NBLOCKS;

// ============================================================
// Clock and Reset
// ============================================================

reg clk = 0;
reg clk_enable = 0;
reg rst_n = 1;

initial begin
    wait(clk_enable == 1'b1);
    forever #(HALF_PERIOD) clk = ~clk;
end

// ============================================================
// DUT Interface
// ============================================================

reg  [383:0] adc_in = 0;

wire [127:0] data_out;
wire         out_valid;
wire [63:0]  out_valid_mask;

dsp_64way_lookahead U_DUT (
    .clk            (clk),
    .rst_n          (rst_n),
    .adc_in         (adc_in),
    .data_out       (data_out),
    .out_valid      (out_valid),
    .out_valid_mask (out_valid_mask)
);

// ============================================================
// Test Data
// ============================================================

integer adc_mem  [0:N-1];
integer gold_mem [0:N-1];

integer fa, fg, fo, fm;
integer k, b, j, rc, cycle, idx;

// ============================================================
// Error Counters
// ============================================================

integer errors          = 0;
integer mask_errors     = 0;
integer valid_errors    = 0;
integer invalid_errors  = 0;
integer reset_errors    = 0;

integer bit_errors      = 0;
integer unknown_symbols = 0;
integer boundary_errors = 0;
integer group_errors    = 0;
integer valid_samples   = 0;

reg [1:0] actual;
reg [1:0] expected;
reg [1:0] diff;

reg expected_valid;

// ============================================================
// Main Test Procedure
// ============================================================

initial begin

    // --------------------------------------------------------
    // Assert asynchronous reset
    // --------------------------------------------------------

    #0.001;
    rst_n = 0;

    // --------------------------------------------------------
    // Read ADC and Golden Data
    // --------------------------------------------------------

    fa = $fopen("adc_64way_input.txt", "r");
    fg = $fopen("golden_dfe_64way.txt", "r");

    if (!fa || !fg)
        $fatal(1, "Cannot open ADC or golden data");

    for (k = 0; k < N; k = k + 1) begin

        rc = $fscanf(fa, "%d", adc_mem[k]);

        if (rc != 1 ||
            adc_mem[k] < -32 ||
            adc_mem[k] > 31)
            $fatal(1, "Bad ADC sample %0d", k);

        rc = $fscanf(fg, "%d", gold_mem[k]);

        if (rc != 1 ||
            gold_mem[k] < 0 ||
            gold_mem[k] > 3)
            $fatal(1, "Bad golden sample %0d", k);

    end

    $fclose(fa);
    $fclose(fg);

    // --------------------------------------------------------
    // Open Output Files
    // --------------------------------------------------------

fo = $fopen("rtl_dsp_64way.txt", "w");
    fm = $fopen("rtl_dsp_valid_64way.txt", "w");

    if (!fo || !fm)
        $fatal(1, "Cannot open output files");

    // ========================================================
    // Modified Reset and Clock Startup
    // ========================================================

    // Hold asynchronous reset for 20 ns.
    // Clock remains stopped.

    #20;

    // Check reset state.

    if ({out_valid, out_valid_mask, data_out}
        !== 193'b0) begin

        reset_errors = reset_errors + 1;

        $display(
            "RESET ERROR time=%0t valid=%b mask=%h data=%h",
            $time,
            out_valid,
            out_valid_mask,
            data_out
        );

    end

    // Preload the first ADC block.

    for (j = 0; j < 64; j = j + 1)
        adc_in[j*6+:6] = adc_mem[j];

    // Release reset while clock is stopped.

    rst_n = 1;

    $display("Reset released at time=%0t", $time);

    // Allow reset and ADC input signals to settle.

    #5;

    // Start clock.

    clk_enable = 1;

    $display("Clock enabled at time=%0t", $time);
    $display("Clock period = %0.3f ns", 2.0*HALF_PERIOD);
    $display("Clock frequency = %0.3f MHz",
             1000.0/(2.0*HALF_PERIOD));

    // ========================================================
    // Main Simulation Loop
    // ========================================================

    for (cycle = 1;
         cycle <= NBLOCKS + 4;
         cycle = cycle + 1) begin

        @(posedge clk);

        // ----------------------------------------------------
        // Launch next ADC block after current capture
        // ----------------------------------------------------

        #0.2;

        if (cycle < NBLOCKS) begin

            for (j = 0; j < 64; j = j + 1)
                adc_in[j*6+:6] =
                    adc_mem[cycle*64+j];

        end
        else begin

            adc_in = 0;

        end

        // Check registered outputs 0.8 ns after posedge.

        #0.6;

        // ====================================================
        // Pipeline Warm-up
        // ====================================================

        if (cycle < 5) begin

            if (out_valid !== 1'b0) begin

                valid_errors = valid_errors + 1;

                $display(
                    "VALID ERROR cycle=%0d expected=0 actual=%b time=%0t",
                    cycle,
                    out_valid,
                    $time
                );

            end

            if (out_valid_mask !== 64'b0) begin

                mask_errors = mask_errors + 1;

                $display(
                    "MASK ERROR warmup cycle=%0d expected=0 actual=%h time=%0t",
                    cycle,
                    out_valid_mask,
                    $time
                );

            end

        end

        // ====================================================
        // Valid Output Verification
        // ====================================================

        else begin

            b = cycle - 5;

            if (out_valid !== 1'b1) begin

                valid_errors = valid_errors + 1;

                $display(
                    "VALID ERROR cycle=%0d expected=1 actual=%b time=%0t",
                    cycle,
                    out_valid,
                    $time
                );

            end

            if (b == 0)
                $display(
                    "First expected output cycle=%0d valid=%b mask=%h",
                    cycle,
                    out_valid,
                    out_valid_mask
                );

            // ------------------------------------------------
            // Verify all 64 lanes
            // ------------------------------------------------

            for (j = 0; j < 64; j = j + 1) begin

                idx = b*64 + j;

                expected_valid = (idx >= 11);

                actual   = data_out[j*2+:2];
                expected = gold_mem[idx];

                // --------------------------------------------
                // Valid Mask Verification
                // --------------------------------------------

                if (out_valid_mask[j]
                    !== expected_valid) begin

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
                // Symbol Verification
                // --------------------------------------------

                if (expected_valid) begin

                    valid_samples = valid_samples + 1;

                    if (actual !== expected) begin

                        errors = errors + 1;

                        // Print every mismatch.

                        $display(
                            "Mismatch block=%0d lane=%0d expected=%b actual=%b time=%0t",
                            b,
                            j,
                            expected,
                            actual,
                            $time
                        );

                        // Block boundary errors.

                        if (b > 0 && j < 2)
                            boundary_errors =
                                boundary_errors + 1;

                        // 8-way group boundary errors.

                        if (j >= 8 && j%8 < 2)
                            group_errors =
                                group_errors + 1;

                    end

                    // ----------------------------------------
                    // Unknown and Bit Error Verification
                    // ----------------------------------------

                    if ((^actual) === 1'bx) begin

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

                else if (actual !== 2'b00) begin

                    invalid_errors = invalid_errors + 1;

                    $display(
                        "INVALID ERROR block=%0d lane=%0d actual=%b time=%0t",
                        b,
                        j,
                        actual,
                        $time
                    );

                end

                // --------------------------------------------
                // Export Simulation Results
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

    // ========================================================
    // Simulation Summary
    // ========================================================

    $display("");
    $display("========================================");
    $display("  64-WAY PAM4 RX DSP RTL SUMMARY");
    $display("========================================");

$display("Simulation mode : RTL");

    $display("Clock frequency : %0.3f MHz",
             1000.0/(2.0*HALF_PERIOD));

    $display("DSP throughput  : %0.3f Gb/s",
             128.0/(2.0*HALF_PERIOD));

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

    // ========================================================
    // Final PASS / FAIL
    // ========================================================

    if (errors +
        mask_errors +
        valid_errors +
        invalid_errors +
        reset_errors != 0)

        $fatal(1, "FAIL");

    $display("PASS");

    $finish;

end

endmodule
