// =============================================================================
// File        : fpga/sim/tb_de1_soc_wrapper.sv
// Project     : Low-Power INT8 1D-CNN ECG Heartbeat Classification Accelerator
// Author      : Mahesa Aria Sadiwa (101032400233) - FPGA Integration Lead
// Description : Self-checking testbench for fpga/de1_soc_wrapper.sv.
//               For each of the 16 ROM beats it presses a bouncing KEY[1],
//               then checks:
//                 - exactly one start pulse reaches the core (bounces and a
//                   second press while busy are filtered out)
//                 - the 32 samples of the selected beat arrive in order, one
//                   per cycle with no gaps
//                 - LEDR and HEX0..HEX5 show the expected result, the beat
//                   number, the cycle-count view (SW[9]) and "----" once SW
//                   no longer matches the classified beat.
//                 - with the real core: pred_class, score_normal and
//                   score_arrhythmia equal the golden model
//                   (fpga/sim/ecg_demo_expected.hex) and every prediction
//                   matches the ground-truth label
//               Then KEY[0]: a glitch shorter than the debounce window must
//               not reset a running inference; a real bouncy press must
//               return everything to idle, and the next inference must work.
//               With +define+STUB_CORE the core is fpga/sim/ecg_cnn_core_stub.sv
//               (long compute phase, used to test a second press while busy).
//
// Run from the repository root (see fpga/README.md):
//   Real core:
//   iverilog -g2012 -DSIMULATION -o build/tb_wrap.vvp \
//       src/ecg_weights_pkg.sv src/ecg_mac.sv src/ecg_input_buf.sv \
//       src/ecg_conv_pool.sv src/ecg_fc_argmax.sv src/ecg_cnn_core.sv \
//       fpga/de1_soc_seg7_pkg.sv fpga/de1_soc_pll.sv fpga/de1_soc_debounce.sv \
//       fpga/ecg_demo_rom.sv fpga/de1_soc_wrapper.sv fpga/sim/tb_de1_soc_wrapper.sv
//   Stub core: add -DSTUB_CORE and replace the six src/ files with
//       src/ecg_weights_pkg.sv fpga/sim/ecg_cnn_core_stub.sv
//   vvp build/tb_wrap.vvp [+vcd]
// =============================================================================

`timescale 1ns/1ps

module tb_de1_soc_wrapper;

    localparam int    DEBOUNCE   = 8;
    localparam ROM_FILE   = "fpga/ecg_demo_rom.hex";
    localparam LABEL_FILE = "fpga/ecg_demo_labels.mem";
    localparam EXP_FILE   = "fpga/sim/ecg_demo_expected.hex";

    // Active-low 7-segment patterns ({g,f,e,d,c,b,a}, 0 = lit)
    localparam logic [6:0] P_DASH = ~7'b1000000;
    localparam logic [6:0] P_BLNK = ~7'b0000000;
    localparam logic [6:0] P_N    = ~7'b1010100;
    localparam logic [6:0] P_O    = ~7'b1011100;
    localparam logic [6:0] P_R    = ~7'b1010000;
    localparam logic [6:0] P_A    = ~7'b1110111;

    logic [6:0] hex_digit [0:15];
    initial begin
        hex_digit[0]  = ~7'b0111111; hex_digit[1]  = ~7'b0000110;
        hex_digit[2]  = ~7'b1011011; hex_digit[3]  = ~7'b1001111;
        hex_digit[4]  = ~7'b1100110; hex_digit[5]  = ~7'b1101101;
        hex_digit[6]  = ~7'b1111101; hex_digit[7]  = ~7'b0000111;
        hex_digit[8]  = ~7'b1111111; hex_digit[9]  = ~7'b1101111;
        hex_digit[10] = ~7'b1110111; hex_digit[11] = ~7'b1111100;
        hex_digit[12] = ~7'b0111001; hex_digit[13] = ~7'b1011110;
        hex_digit[14] = ~7'b1111001; hex_digit[15] = ~7'b1110001;
    end

    logic       CLOCK_50 = 1'b0;
    logic [1:0] KEY      = 2'b11;
    logic [9:0] SW       = '0;
    logic [9:0] LEDR;
    logic [6:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5;

    always #10 CLOCK_50 = ~CLOCK_50;   // 50 MHz

    de1_soc_wrapper #(
        .DEBOUNCE_CYCLES (DEBOUNCE),
        .ROM_FILE        (ROM_FILE),
        .LABEL_FILE      (LABEL_FILE)
    ) dut (.*);

`ifdef STUB_CORE
    // Make the compute phase long enough to press KEY[1] again while busy.
    defparam dut.u_core.COMPUTE_CYCLES = 120;
`endif

    // -------------------------------------------------------------------------
    // Reference data
    // -------------------------------------------------------------------------
    logic [7:0] rom    [0:511];
    logic       labels [0:15];
    logic [71:0] expected [0:15];   // {pred[7:0], score_normal, score_arrhythmia}
    initial begin
        int fd;
        fd = $fopen(ROM_FILE, "r");
        if (fd == 0) $fatal(1, "missing ROM");
        $fclose(fd);
        fd = $fopen(LABEL_FILE, "r");
        if (fd == 0) $fatal(1, "missing labels");
        $fclose(fd);
        $readmemh(ROM_FILE, rom);
        $readmemb(LABEL_FILE, labels);
`ifndef STUB_CORE
        fd = $fopen(EXP_FILE, "r");
        if (fd == 0) $fatal(1, "missing scores");
        $fclose(fd);
        $readmemh(EXP_FILE, expected);
`endif
    end

    // -------------------------------------------------------------------------
    // Monitors on the core interface
    // -------------------------------------------------------------------------
    int          errors = 0;
    int          start_pulses;
    int          n_samples;
    int          gaps;
    logic signed [7:0] got [0:31];
    longint      cyc = 0;
    longint      last_accept_cyc;
`ifndef STUB_CORE
    longint      start_cyc;
    // At the first negedge after done, cyc already includes the final edge.
    always @(posedge dut.clk)
        if (dut.core_start) start_cyc <= cyc;
    always @(posedge dut.done) begin
        @(negedge dut.clk);
        if (cyc - start_cyc != 628 || dut.cycle_count !== 16'd628)
            $fatal(1, "latency: elapsed=%0d counter=%0d expected=628",
                   cyc - start_cyc, dut.cycle_count);
    end
`endif

    always @(posedge dut.clk) begin
        cyc <= cyc + 1;
        if (dut.core_start) start_pulses <= start_pulses + 1;
        if (dut.sample_valid && dut.sample_ready) begin
            if (n_samples < 32) got[n_samples] <= dut.sample_in;
            if (n_samples > 0 && cyc != last_accept_cyc + 1) gaps <= gaps + 1;
            last_accept_cyc <= cyc;
            n_samples       <= n_samples + 1;
        end
    end

    task automatic check(input bit cond, input string msg);
        if (!cond) begin
            errors++;
            $display("[FAIL] t=%0t %s", $time, msg);
        end
    endtask

    task automatic wait_cycles(input int n);
        repeat (n) @(posedge CLOCK_50);
    endtask

    // Bouncy press of KEY[k]: a few glitches shorter than the debounce
    // window, a solid hold, then a bouncy release.
    task automatic press_key(input int k);
        repeat (3) begin
            KEY[k] = 1'b0; wait_cycles(2);
            KEY[k] = 1'b1; wait_cycles(2);
        end
        KEY[k] = 1'b0; wait_cycles(DEBOUNCE + 6);
        repeat (2) begin
            KEY[k] = 1'b1; wait_cycles(2);
            KEY[k] = 1'b0; wait_cycles(2);
        end
        KEY[k] = 1'b1; wait_cycles(DEBOUNCE + 6);
    endtask

    task automatic press_key1();
        press_key(1);
    endtask

    // After a KEY[0] press the PLL re-locks (16 cycles in the simulation
    // model), then the 2-stage reset synchroniser releases the core.
    task automatic wait_reset_release();
        wait (LEDR[6] === 1'b1);
        wait_cycles(4);
    endtask

    // -------------------------------------------------------------------------
    // Stimulus
    // -------------------------------------------------------------------------
    initial begin
        if ($test$plusargs("vcd")) begin
            $dumpfile("tb_de1_soc_wrapper.vcd");
            $dumpvars(0, tb_de1_soc_wrapper);
        end

        // Power-on: KEY[0] held long enough to pass the debouncer, released.
        KEY = 2'b10;
        wait_cycles(DEBOUNCE + 20);
        check(LEDR[6] === 1'b0, "PLL not held in reset while KEY[0] is pressed");
        KEY[0] = 1'b1;
        wait_reset_release();

        check(LEDR[6] === 1'b1, "PLL lock LED not on");
        check(dut.rst_n === 1'b1, "reset not released");
        check({HEX3, HEX2, HEX1, HEX0} === {4{P_DASH}}, "idle display is not ----");
        check(LEDR[9:7] === 3'b000, "status LEDs not idle after reset");

        for (int b = 0; b < 16; b++) begin
            logic signed [31:0] exp_acc;
            logic               exp_pred;
            logic [15:0]        cc;

            SW = 10'(b);
            start_pulses = 0;
            n_samples    = 0;
            gaps         = 0;
            wait_cycles(2);

            check(HEX5 === hex_digit[b / 10], $sformatf("beat %0d: HEX5 tens digit", b));
            check(HEX4 === hex_digit[b % 10], $sformatf("beat %0d: HEX4 units digit", b));

            press_key1();
            // Second press while the core is still computing: must be ignored.
            check(LEDR[7] === 1'b1, $sformatf("beat %0d: core not busy during second press", b));
            press_key1();
            wait (LEDR[8] === 1'b1);
            wait_cycles(2);

            check(start_pulses == 1,
                  $sformatf("beat %0d: %0d start pulses reached the core (expected 1)", b, start_pulses));
            check(n_samples == 32,
                  $sformatf("beat %0d: %0d samples streamed (expected 32)", b, n_samples));
            check(gaps == 0, $sformatf("beat %0d: %0d stall cycles in sample stream", b, gaps));

            exp_acc = 0;
            for (int i = 0; i < 32; i++) begin
                check(got[i] === $signed(rom[b*32 + i]),
                      $sformatf("beat %0d sample %0d: got %0d expected %0d",
                                b, i, got[i], $signed(rom[b*32 + i])));
                exp_acc += $signed(rom[b*32 + i]) * (i + 1);
            end

            check(LEDR[4:0] === 5'd31, $sformatf("beat %0d: last sample index LED = %0d", b, LEDR[4:0]));
            check(LEDR[7] === 1'b0, $sformatf("beat %0d: busy still high at done", b));

`ifdef STUB_CORE
            exp_pred = (exp_acc < 0);
            check(dut.pred_class === exp_pred,
                  $sformatf("beat %0d: stub pred_class %0b expected %0b", b, dut.pred_class, exp_pred));
`else
            exp_pred = expected[b][64];
            check(dut.pred_class === exp_pred,
                  $sformatf("beat %0d: pred_class %0b, golden model %0b", b, dut.pred_class, exp_pred));
            check(dut.score_normal === $signed(expected[b][63:32]),
                  $sformatf("beat %0d: score_normal %0d, golden model %0d",
                            b, dut.score_normal, $signed(expected[b][63:32])));
            check(dut.score_arrhythmia === $signed(expected[b][31:0]),
                  $sformatf("beat %0d: score_arrhythmia %0d, golden model %0d",
                            b, dut.score_arrhythmia, $signed(expected[b][31:0])));
            check(exp_pred == labels[b],
                  $sformatf("beat %0d: demo beat is misclassified (label %0d)", b, labels[b]));
`endif
            check(LEDR[9] === exp_pred, $sformatf("beat %0d: arrhythmia LED", b));
            check(LEDR[5] === (exp_pred == labels[b]), $sformatf("beat %0d: label-match LED", b));

            if (exp_pred)
                check({HEX3, HEX2, HEX1, HEX0} === {P_A, P_R, P_R, P_BLNK},
                      $sformatf("beat %0d: display is not 'Arr '", b));
            else
                check({HEX3, HEX2, HEX1, HEX0} === {P_N, P_O, P_R, P_BLNK},
                      $sformatf("beat %0d: display is not 'nor '", b));

            // Cycle-count view
            SW[9] = 1'b1;
            wait_cycles(1);
            cc = dut.cycle_count;
            check({HEX3, HEX2, HEX1, HEX0} ===
                  {hex_digit[cc[15:12]], hex_digit[cc[11:8]], hex_digit[cc[7:4]], hex_digit[cc[3:0]]},
                  $sformatf("beat %0d: cycle_count view (cycle_count=%0d)", b, cc));
            SW[9] = 1'b0;

            // Selecting a different beat hides the stale result.
            SW[3:0] = 4'(b + 1);
            wait_cycles(1);
            check({HEX3, HEX2, HEX1, HEX0} === {4{P_DASH}},
                  $sformatf("beat %0d: stale result shown for another beat", b));

            $display("[INFO] beat %2d label=%0d pred=%0d %s score_normal=%0d score_arrhythmia=%0d cycle_count=%0d",
                     b, labels[b], exp_pred, (exp_pred == labels[b]) ? "match   " : "MISMATCH",
                     dut.score_normal, dut.score_arrhythmia, cc);
        end

        // KEY[0] during an inference: a short glitch is filtered, a real
        // (bouncy) press resets everything back to idle.
        SW = '0;
        wait_cycles(2);
        press_key1();
        check(LEDR[7] === 1'b1, "core not busy before the KEY[0] glitch test");
        KEY[0] = 1'b0; wait_cycles(DEBOUNCE - 4);
        KEY[0] = 1'b1; wait_cycles(DEBOUNCE + 4);
        check(dut.rst_n === 1'b1 && LEDR[6] === 1'b1 && LEDR[7] === 1'b1,
              "KEY[0] glitch shorter than the debounce window reset the design");

        press_key(0);
        wait_reset_release();
        check(LEDR[9:7] === 3'b000 && {HEX3, HEX2, HEX1, HEX0} === {4{P_DASH}} && dut.rst_n === 1'b1,
              "KEY[0] reset did not return to idle");

        // And the design still classifies correctly after that reset.
        start_pulses = 0;
        n_samples    = 0;
        press_key1();
        wait (LEDR[8] === 1'b1);
        wait_cycles(2);
        check(start_pulses == 1 && n_samples == 32, "inference after KEY[0] reset did not run");
`ifndef STUB_CORE
        check(dut.pred_class === expected[0][64] && dut.score_normal === $signed(expected[0][63:32]) &&
              dut.score_arrhythmia === $signed(expected[0][31:0]),
              "inference after KEY[0] reset differs from the golden model");
`endif

        $display("============================================================");
        if (errors == 0)
            $display("PASS: DE1-SoC wrapper, 16 beats, 0 errors.");
        else
            $fatal(1, "FAIL: DE1-SoC wrapper, %0d errors.", errors);
        $display("============================================================");
        $finish;
    end

    initial begin
        #5ms;
        $fatal(1, "timeout");
    end

endmodule
