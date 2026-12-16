// =============================================================================
// File        : tb/tb_de1_soc_debounce.v
// Project     : Low-Power INT8 1D-CNN ECG Heartbeat Classification Accelerator
// Course      : ACK3DAB3 - Digital System Applications (Telkom University)
// Author      : Mahesa Aria Sadiwa (101032400233)
// Description : Self-checking Verilog-2001 testbench for de1_soc_debounce.v.
//               Validates async reset, idle stability, glitch rejection,
//               boundary bounce, single-cycle press pulse, release bounce,
//               mid-press reset, back-to-back presses, and STABLE_CYCLES = 1.
// =============================================================================

`timescale 1ns/1ps

module tb_de1_soc_debounce;

    localparam CLK_PERIOD    = 20;  // 50 MHz
    localparam STABLE_CYCLES = 4;

    reg  clk;
    reg  rst_n;
    reg  btn_n;
    wire level;
    wire press;

    // Second instance to verify degenerate STABLE_CYCLES = 1 edge case
    reg  rst1_n;
    reg  btn1_n;
    wire level1;
    wire press1;

    integer check_cnt;
    integer err_cnt;
    integer pulse_cnt;
    integer k;

    de1_soc_debounce #(
        .STABLE_CYCLES(STABLE_CYCLES)
    ) dut (
        .clk   (clk),
        .rst_n (rst_n),
        .btn_n (btn_n),
        .level (level),
        .press (press)
    );

    de1_soc_debounce #(
        .STABLE_CYCLES(1)
    ) dut_min (
        .clk   (clk),
        .rst_n (rst1_n),
        .btn_n (btn1_n),
        .level (level1),
        .press (press1)
    );

    initial clk = 1'b0;
    always #(CLK_PERIOD / 2) clk = ~clk;

    task check_eq;
        input         actual;
        input         expected;
        input [255:0] label;
        begin
            check_cnt = check_cnt + 1;
            if (actual !== expected) begin
                $display("FAIL [%0t ps] %0s: got=%b expected=%b",
                         $time, label, actual, expected);
                err_cnt = err_cnt + 1;
            end
        end
    endtask

    task check_int;
        input integer actual;
        input integer expected;
        input [255:0] label;
        begin
            check_cnt = check_cnt + 1;
            if (actual !== expected) begin
                $display("FAIL [%0t ps] %0s: got=%0d expected=%0d",
                         $time, label, actual, expected);
                err_cnt = err_cnt + 1;
            end
        end
    endtask

    // Drive btn_n on negedge, then sample outputs shortly after next posedge
    task step_btn;
        input val;
        begin
            @(negedge clk);
            btn_n = val;
            @(posedge clk);
            #1;
        end
    endtask

    initial begin
        $dumpfile("tb_de1_soc_debounce.vcd");
        $dumpvars(0, tb_de1_soc_debounce);

        check_cnt = 0;
        err_cnt   = 0;
        pulse_cnt = 0;

        // ---------------------------------------------------------------------
        // 1. Async reset while button is actively pressed (btn_n = 0)
        // ---------------------------------------------------------------------
        rst_n  = 1'b0;
        btn_n  = 1'b0;
        rst1_n = 1'b0;
        btn1_n = 1'b1;
        #2;
        check_eq(level, 1'b0, "T1_rst_level_async");
        check_eq(press, 1'b0, "T1_rst_press_async");

        @(negedge clk);
        btn_n  = 1'b1;
        rst_n  = 1'b1;
        rst1_n = 1'b1;
        @(posedge clk);
        #1;
        check_eq(level, 1'b0, "T1_post_rst_level");
        check_eq(press, 1'b0, "T1_post_rst_press");

        // ---------------------------------------------------------------------
        // 2. Idle stability (released)
        // ---------------------------------------------------------------------
        for (k = 0; k < 8; k = k + 1) begin
            step_btn(1'b1);
            check_eq(level, 1'b0, "T2_idle_level");
            check_eq(press, 1'b0, "T2_idle_press");
        end

        // ---------------------------------------------------------------------
        // 3. Short glitches (1, 2, STABLE_CYCLES-1 cycles low) must be rejected
        // ---------------------------------------------------------------------
        for (k = 0; k < 1; k = k + 1) step_btn(1'b0);
        for (k = 0; k < 6; k = k + 1) begin
            step_btn(1'b1);
            check_eq(level, 1'b0, "T3_glitch1_level");
            check_eq(press, 1'b0, "T3_glitch1_press");
        end

        for (k = 0; k < 2; k = k + 1) step_btn(1'b0);
        for (k = 0; k < 6; k = k + 1) begin
            step_btn(1'b1);
            check_eq(level, 1'b0, "T3_glitch2_level");
            check_eq(press, 1'b0, "T3_glitch2_press");
        end

        for (k = 0; k < STABLE_CYCLES - 1; k = k + 1) step_btn(1'b0);
        for (k = 0; k < 6; k = k + 1) begin
            step_btn(1'b1);
            check_eq(level, 1'b0, "T3_glitch3_level");
            check_eq(press, 1'b0, "T3_glitch3_press");
        end

        // ---------------------------------------------------------------------
        // 4. Boundary bounce: STABLE_CYCLES-1 low, 1 high, then stable low
        // ---------------------------------------------------------------------
        pulse_cnt = 0;
        for (k = 0; k < STABLE_CYCLES - 1; k = k + 1) begin
            step_btn(1'b0);
            pulse_cnt = pulse_cnt + press;
            check_eq(level, 1'b0, "T4_pre_bounce_level");
        end
        step_btn(1'b1);  // Single high sample resets debounce window
        pulse_cnt = pulse_cnt + press;
        check_eq(level, 1'b0, "T4_bounce_hi_level");

        // Now hold low for 2 (sync) + STABLE_CYCLES - 1 cycles: still 0
        for (k = 0; k < 2 + STABLE_CYCLES - 1; k = k + 1) begin
            step_btn(1'b0);
            pulse_cnt = pulse_cnt + press;
            check_eq(level, 1'b0, "T4_settling_level");
        end
        // Next cycle (2 + STABLE_CYCLES): asserts level and 1-cycle press pulse
        step_btn(1'b0);
        pulse_cnt = pulse_cnt + press;
        check_eq(level, 1'b1, "T4_assert_level");
        check_eq(press, 1'b1, "T4_assert_press");

        // ---------------------------------------------------------------------
        // 5. Hold pressed: level stays 1, press returns to 0 and stays 0
        // ---------------------------------------------------------------------
        for (k = 0; k < 8; k = k + 1) begin
            step_btn(1'b0);
            pulse_cnt = pulse_cnt + press;
            check_eq(level, 1'b1, "T5_hold_level");
            check_eq(press, 1'b0, "T5_hold_press");
        end
        check_int(pulse_cnt, 1, "T5_total_press_pulses");

        // ---------------------------------------------------------------------
        // 6. Short release glitch while held: level stays 1, no press pulse
        // ---------------------------------------------------------------------
        for (k = 0; k < STABLE_CYCLES - 1; k = k + 1) step_btn(1'b1);
        for (k = 0; k < 6; k = k + 1) begin
            step_btn(1'b0);
            check_eq(level, 1'b1, "T6_rel_glitch_level");
            check_eq(press, 1'b0, "T6_rel_glitch_press");
        end

        // ---------------------------------------------------------------------
        // 7. Bouncy release: level drops to 0 after 2 + STABLE_CYCLES, press = 0
        // ---------------------------------------------------------------------
        step_btn(1'b1);
        step_btn(1'b0);
        step_btn(1'b1);
        step_btn(1'b1);
        step_btn(1'b0);  // Bounce back low resets release counter
        for (k = 0; k < 2 + STABLE_CYCLES - 1; k = k + 1) begin
            step_btn(1'b1);
            check_eq(level, 1'b1, "T7_rel_settling_level");
            check_eq(press, 1'b0, "T7_rel_settling_press");
        end
        step_btn(1'b1);
        check_eq(level, 1'b0, "T7_rel_done_level");
        check_eq(press, 1'b0, "T7_rel_done_press");

        // ---------------------------------------------------------------------
        // 8. Second press + mid-hold async reset
        // ---------------------------------------------------------------------
        pulse_cnt = 0;
        for (k = 0; k < 2 + STABLE_CYCLES; k = k + 1) begin
            step_btn(1'b0);
            pulse_cnt = pulse_cnt + press;
        end
        check_eq(level, 1'b1, "T8_repress_level");
        check_int(pulse_cnt, 1, "T8_repress_pulses");

        #3;
        rst_n = 1'b0;  // Async reset away from clock edge
        btn_n = 1'b1;
        #1;
        check_eq(level, 1'b0, "T8_mid_rst_level");
        check_eq(press, 1'b0, "T8_mid_rst_press");
        @(negedge clk);
        rst_n = 1'b1;
        @(posedge clk);
        #1;
        check_eq(level, 1'b0, "T8_post_mid_rst_level");

        // ---------------------------------------------------------------------
        // 9. Degenerate STABLE_CYCLES = 1 instance (2 sync + 1 = 3 cycles)
        // ---------------------------------------------------------------------
        @(negedge clk); btn1_n = 1'b0;
        @(posedge clk); #1; check_eq(level1, 1'b0, "T9_min_c1_level");
        @(posedge clk); #1; check_eq(level1, 1'b0, "T9_min_c2_level");
        @(posedge clk); #1;
        check_eq(level1, 1'b1, "T9_min_c3_level");
        check_eq(press1, 1'b1, "T9_min_c3_press");
        @(posedge clk); #1;
        check_eq(level1, 1'b1, "T9_min_c4_level");
        check_eq(press1, 1'b0, "T9_min_c4_press");

        // ---------------------------------------------------------------------
        // Summary
        // ---------------------------------------------------------------------
        if (err_cnt == 0) begin
            $display("PASS: tb_de1_soc_debounce (%0d/%0d checks, 0 errors)",
                     check_cnt, check_cnt);
        end else begin
            $display("FAIL: tb_de1_soc_debounce (%0d errors out of %0d checks)",
                     err_cnt, check_cnt);
        end
        $finish;
    end

endmodule
