// =============================================================================
// File        : tb_mimo_power_control.sv
// Project     : Massive MIMO and Cell-Free MIMO Adaptive Power Control
// Description : Self-checking SystemVerilog testbench covering ten required
//               scenarios. Every DUT output is compared against an independent
//               behavioural reference model. X/Z values are detected explicitly.
// =============================================================================
`timescale 1ns/1ps
`default_nettype none

module tb_mimo_power_control;

    // -------------------------------------------------------------------------
    // Clock / reset / DUT signals
    // -------------------------------------------------------------------------
    localparam time CLK_PERIOD = 10ns;

    logic        clk;
    logic        rst_n;
    logic        valid_in;

    logic [15:0] pilot_power;
    logic [15:0] interference_thr;
    logic [15:0] est_error;
    logic [15:0] power_margin;

    wire [31:0]        tx_power;
    wire signed [15:0] spectral_eff;
    wire [15:0]        ber;
    wire [31:0]        interference_load;
    wire               div_zero;
    wire               valid_out;

    // -------------------------------------------------------------------------
    // Scoreboard
    // -------------------------------------------------------------------------
    integer tests_run;
    integer tests_failed;
    integer checks_run;
    integer checks_failed;
    integer test_checks;
    integer test_fails;
    integer test_number;

    // -------------------------------------------------------------------------
    // DUT
    // -------------------------------------------------------------------------
    mimo_power_control dut (
        .clk               (clk),
        .rst_n             (rst_n),
        .valid_in          (valid_in),
        .pilot_power       (pilot_power),
        .interference_thr  (interference_thr),
        .est_error         (est_error),
        .power_margin      (power_margin),
        .tx_power          (tx_power),
        .spectral_eff      (spectral_eff),
        .ber               (ber),
        .interference_load (interference_load),
        .div_zero          (div_zero),
        .valid_out         (valid_out)
    );

    // 100 MHz clock
    initial clk = 1'b0;
    always #(CLK_PERIOD/2) clk = ~clk;

    // -------------------------------------------------------------------------
    // Independent reference model
    // -------------------------------------------------------------------------
    function automatic [31:0] ref_load (
        input [15:0] p_pilot,
        input [15:0] p_interf,
        input [15:0] p_error,
        input [15:0] p_margin
    );
        integer denom;
        begin
            denom = p_margin + p_error;
            if (denom == 0)
                ref_load = 32'd0;
            else
                ref_load = (p_interf * 100) / denom;
        end
    endfunction

    function automatic [31:0] ref_tx_power (
        input [15:0] p_pilot,
        input [15:0] p_interf,
        input [15:0] p_error,
        input [15:0] p_margin
    );
        integer load;
        integer headroom;
        integer cap;
        begin
            if ((p_margin + p_error) == 0) begin
                ref_tx_power = 32'd0;               // fail-safe
            end else begin
                load     = (p_interf * 100) / (p_margin + p_error);
                headroom = 10 * (p_pilot + p_margin - p_interf - p_error);
                if (headroom < 0)
                    headroom = 0;
                cap = (p_pilot * 1000) / (load + 1);
                if (headroom < cap)
                    ref_tx_power = headroom[31:0];
                else
                    ref_tx_power = cap[31:0];
            end
        end
    endfunction

    function automatic signed [15:0] ref_spectral_eff (
        input [15:0] p_pilot,
        input [15:0] p_error
    );
        integer value;
        begin
            value = (p_pilot / 10) - (p_error / 20);
            if (value <= 0)
                ref_spectral_eff = 16'sd0;
            else if (value > 32767)
                ref_spectral_eff = 16'sd32767;
            else
                ref_spectral_eff = value[15:0];
        end
    endfunction

    function automatic [15:0] ref_ber (
        input [15:0] p_error,
        input [15:0] p_interf
    );
        integer value;
        begin
            value = (p_error / 5) + (p_interf / 50);
            if (value > 65535)
                ref_ber = 16'hFFFF;
            else
                ref_ber = value[15:0];
        end
    endfunction

    function automatic ref_div_zero (
        input [15:0] p_error,
        input [15:0] p_margin
    );
        begin
            ref_div_zero = ((p_error + p_margin) == 0);
        end
    endfunction

    // -------------------------------------------------------------------------
    // Check helpers
    // -------------------------------------------------------------------------
    task automatic fail_check(input string what);
        begin
            test_fails  = test_fails + 1;
            checks_failed = checks_failed + 1;
            $display("    [FAIL] %s", what);
        end
    endtask

    task automatic check_outputs(input string label);
        reg [31:0]        exp_tx;
        reg signed [15:0] exp_se;
        reg [15:0]        exp_ber;
        reg [31:0]        exp_load;
        reg               exp_dz;
        begin
            exp_tx   = ref_tx_power(pilot_power, interference_thr, est_error, power_margin);
            exp_se   = ref_spectral_eff(pilot_power, est_error);
            exp_ber  = ref_ber(est_error, interference_thr);
            exp_load = ref_load(pilot_power, interference_thr, est_error, power_margin);
            exp_dz   = ref_div_zero(est_error, power_margin);

            // Unknown / high-impedance detection on the complete output bundle.
            if ((^{tx_power, spectral_eff, ber, interference_load, div_zero, valid_out}) === 1'bx) begin
                fail_check({label, ": X/Z detected on outputs"});
            end

            checks_run = checks_run + 6;
            test_checks = test_checks + 6;

            if (valid_out !== 1'b1) begin
                fail_check($sformatf("%s: valid_out expected 1, got %b", label, valid_out));
            end
            if (tx_power !== exp_tx) begin
                fail_check($sformatf("%s: tx_power expected %0d, got %0d", label, exp_tx, tx_power));
            end
            if (spectral_eff !== exp_se) begin
                fail_check($sformatf("%s: spectral_eff expected %0d, got %0d", label, exp_se, spectral_eff));
            end
            if (ber !== exp_ber) begin
                fail_check($sformatf("%s: ber expected %0d, got %0d", label, exp_ber, ber));
            end
            if (interference_load !== exp_load) begin
                fail_check($sformatf("%s: interference_load expected %0d, got %0d", label, exp_load, interference_load));
            end
            if (div_zero !== exp_dz) begin
                fail_check($sformatf("%s: div_zero expected %b, got %b", label, exp_dz, div_zero));
            end

            $display("    %-28s pilot=%5d interf=%5d err=%5d margin=%5d | tx=%7d se=%5d ber=%5d load=%7d dz=%b",
                     label, pilot_power, interference_thr, est_error, power_margin,
                     tx_power, spectral_eff, ber, interference_load, div_zero);
        end
    endtask

    // Apply one input vector, wait for the 2-cycle pipeline latency, then check.
    task automatic apply_vector(
        input [15:0] p_pilot,
        input [15:0] p_interf,
        input [15:0] p_error,
        input [15:0] p_margin,
        input string label
    );
        begin
            @(negedge clk);
            pilot_power      = p_pilot;
            interference_thr = p_interf;
            est_error        = p_error;
            power_margin     = p_margin;
            valid_in         = 1'b1;

            @(posedge clk);   // stage 1 captures inputs
            @(posedge clk);   // stage 2 captures results
            #1;
            check_outputs(label);
        end
    endtask

    task automatic start_test(input integer number, input string name);
        begin
            test_number = number;
            test_checks = 0;
            test_fails  = 0;
            $display("");
            $display("------------------------------------------------------------------");
            $display("TEST %0d : %s", number, name);
            $display("------------------------------------------------------------------");
        end
    endtask

    task automatic end_test;
        begin
            tests_run = tests_run + 1;
            if (test_fails == 0) begin
                $display("  RESULT: PASS  (%0d checks)", test_checks);
            end else begin
                tests_failed = tests_failed + 1;
                $display("  RESULT: FAIL  (%0d of %0d checks failed)", test_fails, test_checks);
            end
        end
    endtask

    task automatic assert_reset_state(input string label);
        begin
            if (valid_out !== 1'b0) begin
                fail_check({label, ": valid_out not cleared during reset"});
            end
            if (tx_power !== 32'd0) begin
                fail_check({label, ": tx_power not cleared during reset"});
            end
            if (spectral_eff !== 16'sd0) begin
                fail_check({label, ": spectral_eff not cleared during reset"});
            end
            if (ber !== 16'd0) begin
                fail_check({label, ": ber not cleared during reset"});
            end
            if (interference_load !== 32'd0) begin
                fail_check({label, ": interference_load not cleared during reset"});
            end
            if (div_zero !== 1'b0) begin
                fail_check({label, ": div_zero not cleared during reset"});
            end
            if ((^{tx_power, spectral_eff, ber, interference_load, div_zero, valid_out}) === 1'bx) begin
                fail_check({label, ": X/Z detected during reset"});
            end
            checks_run  = checks_run + 6;
            test_checks = test_checks + 6;
        end
    endtask

    // -------------------------------------------------------------------------
    // Stimulus
    // -------------------------------------------------------------------------
    initial begin
        $dumpfile("waveform.vcd");
        $dumpvars(0, tb_mimo_power_control);

        tests_run     = 0;
        tests_failed  = 0;
        checks_run    = 0;
        checks_failed = 0;

        rst_n    = 1'b0;
        valid_in = 1'b0;
        pilot_power      = 16'd0;
        interference_thr = 16'd0;
        est_error        = 16'd0;
        power_margin     = 16'd0;

        $display("==================================================================");
        $display(" Massive MIMO / Cell-Free MIMO Adaptive Power Control Testbench");
        $display("==================================================================");

        repeat (3) @(posedge clk);

        // ---------------------------------------------------------------------
        // TEST 1 : Normal operating conditions
        // ---------------------------------------------------------------------
        start_test(1, "Normal operating conditions");
        @(negedge clk); rst_n = 1'b1;
        apply_vector(16'd80, 16'd50, 16'd10, 16'd5, "normal");
        end_test();

        // ---------------------------------------------------------------------
        // TEST 2 : Increased channel estimation error
        // ---------------------------------------------------------------------
        start_test(2, "Increased channel estimation error");
        apply_vector(16'd80, 16'd50, 16'd30, 16'd10, "high-est-error");
        if (ber < 16'd7) fail_check("BER did not rise with estimation error");
        if (interference_load > 32'd333) fail_check("load metric did not fall with larger denominator");
        end_test();

        // ---------------------------------------------------------------------
        // TEST 3 : High interference conditions
        // ---------------------------------------------------------------------
        start_test(3, "High interference conditions");
        apply_vector(16'd80, 16'd200, 16'd10, 16'd5, "high-interference");
        if (tx_power >= 32'd239) fail_check("tx_power did not fall under high interference");
        if (ber <= 16'd3) fail_check("BER did not rise under high interference");
        end_test();

        // ---------------------------------------------------------------------
        // TEST 4 : Reduced power margin
        // ---------------------------------------------------------------------
        start_test(4, "Reduced power margin");
        apply_vector(16'd80, 16'd50, 16'd10, 16'd1, "reduced-margin");
        if (tx_power >= 32'd239) fail_check("tx_power did not fall with reduced margin");
        end_test();

        // ---------------------------------------------------------------------
        // TEST 5 : Increased pilot power
        // ---------------------------------------------------------------------
        start_test(5, "Increased pilot power");
        apply_vector(16'd100, 16'd50, 16'd10, 16'd5, "increased-pilot");
        if (spectral_eff <= 16'sd8) fail_check("spectral_eff did not improve with pilot power");
        end_test();

        // ---------------------------------------------------------------------
        // TEST 6 : Minimum and maximum input values
        // ---------------------------------------------------------------------
        start_test(6, "Minimum and maximum input values");
        apply_vector(16'd0, 16'd0, 16'd0, 16'd0, "all-minimum");
        apply_vector(16'hFFFF, 16'hFFFF, 16'hFFFF, 16'hFFFF, "all-maximum");
        end_test();

        // ---------------------------------------------------------------------
        // TEST 7 : Zero-value and boundary conditions
        // ---------------------------------------------------------------------
        start_test(7, "Zero-value and boundary conditions");
        apply_vector(16'd10, 16'd0, 16'd0, 16'd0, "zero-denominator");
        apply_vector(16'd0, 16'd0, 16'd10, 16'd0, "zero-pilot");
        apply_vector(16'd10, 16'd1000, 16'd500, 16'd0, "negative-SE-clamp");
        if (spectral_eff !== 16'sd0) fail_check("spectral_eff did not clamp at zero");
        end_test();

        // ---------------------------------------------------------------------
        // TEST 8 : Reset functionality
        // ---------------------------------------------------------------------
        start_test(8, "Reset functionality");
        apply_vector(16'd80, 16'd50, 16'd10, 16'd5, "pre-reset");
        @(negedge clk);
        rst_n    = 1'b0;
        valid_in = 1'b0;
        repeat (2) @(posedge clk);
        #1;
        assert_reset_state("async-reset");
        @(negedge clk);
        rst_n = 1'b1;
        apply_vector(16'd60, 16'd40, 16'd5, 16'd8, "post-reset");
        end_test();

        // ---------------------------------------------------------------------
        // TEST 9 : Multiple changing input conditions
        // ---------------------------------------------------------------------
        start_test(9, "Multiple changing input conditions");
        apply_vector(16'd80, 16'd50, 16'd10, 16'd5, "seq-1");
        apply_vector(16'd60, 16'd70, 16'd20, 16'd7, "seq-2");
        apply_vector(16'd40, 16'd30, 16'd15, 16'd4, "seq-3");
        apply_vector(16'd120, 16'd10, 16'd5, 16'd12, "seq-4");
        apply_vector(16'd20, 16'd25, 16'd40, 16'd3, "seq-5");
        apply_vector(16'd90, 16'd90, 16'd10, 16'd10, "seq-6");
        end_test();

        // ---------------------------------------------------------------------
        // TEST 10 : Invalid or extreme input combinations
        // ---------------------------------------------------------------------
        start_test(10, "Invalid or extreme input combinations");
        apply_vector(16'hFFFF, 16'hFFFF, 16'hFFFF, 16'd0, "extreme-1");
        apply_vector(16'hFFFF, 16'd0, 16'd0, 16'd0, "div-zero-max-pilot");
        if (tx_power !== 32'd0) fail_check("fail-safe tx_power not applied on divide-by-zero");
        apply_vector(16'd0, 16'hFFFF, 16'hFFFF, 16'd0, "extreme-2");
        apply_vector(16'd5, 16'hFFFF, 16'd0, 16'hFFFF, "extreme-3");
        apply_vector(16'd5, 16'd0, 16'hFFFF, 16'hFFFF, "extreme-4");
        end_test();

        // ---------------------------------------------------------------------
        // Summary
        // ---------------------------------------------------------------------
        repeat (2) @(posedge clk);

        $display("");
        $display("==================================================================");
        $display(" SIMULATION SUMMARY");
        $display("==================================================================");
        $display(" Tests run     : %0d", tests_run);
        $display(" Tests passed  : %0d", tests_run - tests_failed);
        $display(" Tests failed  : %0d", tests_failed);
        $display(" Checks run    : %0d", checks_run);
        $display(" Checks failed : %0d", checks_failed);
        $display("==================================================================");

        if (tests_failed != 0 || checks_failed != 0) begin
            $display(" OVERALL RESULT: FAIL");
            $fatal(1, "Self-checking testbench detected failures.");
        end else begin
            $display(" OVERALL RESULT: PASS");
        end

        $finish;
    end

endmodule

`default_nettype wire
