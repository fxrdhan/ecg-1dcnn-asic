// =============================================================================
// File        : tb/tb_ecg_cnn_core.sv
// Project     : Low-Power INT8 1D-CNN ECG Heartbeat Classification Accelerator
// Course      : Digital System Applications (Telkom University)
// Author      : Dio Al Iqbal Framoko (101032400060) - Verification Lead
// Description : Self-checking full-core testbench for src/ecg_cnn_core.sv.
//
//   Bit-exact check of pred_class, score_normal and score_arrhythmia against
//   the Python golden model (tb/golden/ecg_ref_model.py -> tb/vectors/) for
//   every beat, plus protocol checks from docs/spec.md §3-4:
//     - sample_ready only in ST_LOAD, busy in LOAD..ARGMAX, done only in DONE
//     - exactly 32 samples accepted; valid outside ST_LOAD is ignored
//     - cycle_count == 628 for an uninterrupted stream, 628 + bubbles otherwise
//     - start while busy is ignored; restart from ST_DONE works
//     - results hold stable in ST_DONE; async reset mid-run returns to IDLE
//
//   Every third beat streams samples with random valid bubbles.
//
// Run (repository root):
//   python tb/golden/gen_core_vectors.py
//   iverilog -g2012 -o build/tb_core.vvp src/ecg_weights_pkg.sv src/ecg_mac.sv \
//       src/ecg_input_buf.sv src/ecg_conv_pool.sv src/ecg_fc_argmax.sv \
//       src/ecg_cnn_core.sv tb/tb_ecg_cnn_core.sv
//   vvp build/tb_core.vvp +vcd          # beats 0-2, 171, 229, reset and recovery
//
//   $ verilator --binary --timing -Wall --top-module tb_ecg_cnn_core \
//       src/ecg_weights_pkg.sv src/ecg_mac.sv src/ecg_input_buf.sv \
//       src/ecg_conv_pool.sv src/ecg_fc_argmax.sv src/ecg_cnn_core.sv \
//       tb/tb_ecg_cnn_core.sv && ./obj_dir/Vtb_ecg_cnn_core
// =============================================================================

`timescale 1ns/1ps

module tb_ecg_cnn_core;

    import ecg_weights_pkg::*;

    localparam int    MAX_BEATS     = 289;
    localparam int    NOMINAL_CYCLES = 628;
    localparam string IN_FILE       = "tb/vectors/core_inputs.hex";
    localparam string EXP_FILE      = "tb/vectors/core_expected.hex";
    localparam string META_FILE     = "tb/vectors/core_meta.txt";

    // -------------------------------------------------------------------------
    // DUT
    // -------------------------------------------------------------------------
    logic               clk;
    logic               rst_n;
    logic               start;
    logic signed [7:0]  sample_in;
    logic               sample_valid;
    logic               sample_ready;
    logic               busy;
    logic               done;
    logic               pred_class;
    logic signed [31:0] score_normal;
    logic signed [31:0] score_arrhythmia;
    logic [15:0]        cycle_count;

    initial clk = 1'b0;
    always #10 clk = ~clk;   // 50 MHz

    ecg_cnn_core dut (.*);

    // -------------------------------------------------------------------------
    // Vectors
    // -------------------------------------------------------------------------
    logic [7:0]  vin  [0:MAX_BEATS*INPUT_LEN-1];
    logic [71:0] vexp [0:MAX_BEATS-1];
    int          n_beats;

    initial begin
        int fd, rc, positives;
        string word;
        fd = $fopen(META_FILE, "r");
        if (fd == 0) $fatal(1, "missing %s", META_FILE);
        rc = $fscanf(fd, "%d", n_beats);
        $fclose(fd);
        if (rc != 1 || n_beats != MAX_BEATS)
            $fatal(1, "expected 289 beats in %s", META_FILE);

        // Parse exact widths and counts even on two-state simulators.
        fd = $fopen(IN_FILE, "r");
        if (fd == 0) $fatal(1, "missing %s", IN_FILE);
        for (int i = 0; i < MAX_BEATS*INPUT_LEN; i++) begin
            rc = $fscanf(fd, "%s", word);
            if (rc != 1 || word.len() != 2 || $sscanf(word, "%h", vin[i]) != 1)
                $fatal(1, "bad input sample %0d", i);
            if ($sformatf("%02h", vin[i]) != word || $isunknown(vin[i]))
                $fatal(1, "noncanonical sample %0d", i);
        end
        if ($fscanf(fd, "%s", word) == 1) $fatal(1, "extra samples");
        $fclose(fd);

        positives = 0;
        fd = $fopen(EXP_FILE, "r");
        if (fd == 0) $fatal(1, "missing %s", EXP_FILE);
        for (int i = 0; i < MAX_BEATS; i++) begin
            rc = $fscanf(fd, "%s", word);
            if (rc != 1 || word.len() != 18 || $sscanf(word, "%h", vexp[i]) != 1)
                $fatal(1, "bad expected word %0d", i);
            if ($sformatf("%018h", vexp[i]) != word || $isunknown(vexp[i]) ||
                vexp[i][71:65] != 0) $fatal(1, "invalid expected word %0d", i);
            positives += vexp[i][64];
        end
        if ($fscanf(fd, "%s", word) == 1) $fatal(1, "extra scores");
        if (positives == 0 || positives == MAX_BEATS) $fatal(1, "missing class");
        $fclose(fd);
    end

    // -------------------------------------------------------------------------
    // Protocol monitors (checked every cycle)
    // -------------------------------------------------------------------------
    int errors;
    int checks;
    int accepted;

    initial begin
        errors   = 0;
        checks   = 0;
        accepted = 0;
    end

    task automatic fail(input string msg);
        errors++;
        if (errors <= 25) $display("[FAIL] t=%0t %s", $time, msg);
    endtask

    /* verilator lint_off BLKSEQ */
    /* verilator lint_off SYNCASYNCNET */
    always @(posedge clk) if (rst_n) begin
        checks++;
        if (sample_ready !== (dut.state_q == ST_LOAD))
            fail("sample_ready does not match ST_LOAD");
        if (busy !== (dut.state_q == ST_LOAD || dut.state_q == ST_CONV_POOL ||
                      dut.state_q == ST_FC   || dut.state_q == ST_ARGMAX))
            fail("busy does not match LOAD..ARGMAX");
        if (done !== (dut.state_q == ST_DONE))
            fail("done does not match ST_DONE");
        if (busy && done)
            fail("busy and done both high");
        if (sample_valid && sample_ready)
            accepted++;
    end
    /* verilator lint_on SYNCASYNCNET */
    /* verilator lint_on BLKSEQ */

    // -------------------------------------------------------------------------
    // Helpers
    // -------------------------------------------------------------------------
    task automatic pulse_start();
        @(negedge clk) start = 1'b1;
        @(negedge clk) start = 1'b0;
    endtask

    // Raises start for one cycle; stream_beat drops it on the next negedge
    // together with the first sample, so the stream has no leading bubble.
    task automatic raise_start();
        @(negedge clk) start = 1'b1;
    endtask

    // Streams beat b; returns the number of bubble cycles inserted.
    task automatic stream_beat(input int b, input bit bubbles, output int n_bubbles);
        int i;
        n_bubbles = 0;
        i = 0;
        while (i < INPUT_LEN) begin
            @(negedge clk);
            start = 1'b0;
            if (bubbles && ($urandom_range(0, 3) == 0)) begin
                sample_valid = 1'b0;
                sample_in    = 8'($urandom);      // garbage while not valid
                n_bubbles++;
            end else begin
                sample_valid = 1'b1;
                sample_in    = $signed(vin[b*INPUT_LEN + i]);
                i++;
            end
        end
        @(negedge clk);
        sample_valid = 1'b0;
        sample_in    = 8'($urandom);
    endtask

    task automatic check_result(input int b, input int exp_cycles);
        logic               e_pred;
        logic signed [31:0] e_sn, e_sa;
        e_pred = vexp[b][64];
        e_sn   = $signed(vexp[b][63:32]);
        e_sa   = $signed(vexp[b][31:0]);
        if (pred_class !== e_pred || score_normal !== e_sn || score_arrhythmia !== e_sa)
            fail($sformatf("beat %0d: got pred=%0b sn=%0d sa=%0d, expected pred=%0b sn=%0d sa=%0d",
                           b, pred_class, score_normal, score_arrhythmia, e_pred, e_sn, e_sa));
        if (cycle_count !== 16'(exp_cycles))
            fail($sformatf("beat %0d: cycle_count=%0d expected %0d", b, cycle_count, exp_cycles));
    endtask

    // -------------------------------------------------------------------------
    // Stimulus
    // -------------------------------------------------------------------------
    initial begin
        int bub, n_arr;
        logic               hold_pred;
        logic signed [31:0] hold_sn, hold_sa;
        logic [15:0]        hold_cc;

        if ($test$plusargs("vcd")) begin
            $dumpfile("tb/tb_ecg_cnn_core.vcd");
            $dumpvars(0, tb_ecg_cnn_core);
        end

        rst_n        = 1'b0;
        start        = 1'b0;
        sample_valid = 1'b1;            // valid while IDLE must be ignored
        sample_in    = 8'sd55;
        repeat (4) @(negedge clk);
        rst_n = 1'b1;
        repeat (4) @(negedge clk);

        if (dut.state_q !== ST_IDLE || busy || done || sample_ready)
            fail("core not idle after reset");
        if (accepted != 0)
            fail("samples accepted while IDLE");
        sample_valid = 1'b0;
        n_arr = 0;
        for (int b = 0; b < n_beats; b++) begin
            accepted = 0;
            if ((b == 171 || b == 229) && $test$plusargs("vcd")) $dumpon;
            raise_start();
            stream_beat(b, (b % 3) == 2, bub);

            // Start while busy (in ST_CONV_POOL) must be ignored
            if (b == 1) begin
                repeat (100) @(negedge clk);
                if (dut.state_q !== ST_CONV_POOL) fail("beat 1: expected ST_CONV_POOL");
                pulse_start();
            end

            wait (done === 1'b1);
            @(negedge clk);
            if (accepted != INPUT_LEN)
                fail($sformatf("beat %0d: %0d samples accepted (expected %0d)", b, accepted, INPUT_LEN));
            check_result(b, NOMINAL_CYCLES + bub);
            n_arr += pred_class;

            // Results must hold in ST_DONE
            hold_pred = pred_class; hold_sn = score_normal; hold_sa = score_arrhythmia; hold_cc = cycle_count;
            sample_valid = 1'b1;                 // ignored in ST_DONE
            repeat (5) @(negedge clk);
            sample_valid = 1'b0;
            if (!done || pred_class !== hold_pred || score_normal !== hold_sn ||
                score_arrhythmia !== hold_sa || cycle_count !== hold_cc)
                fail($sformatf("beat %0d: outputs changed while in ST_DONE", b));

            // Beats 0-2 cover protocol tests. Record both MIT-BIH classes too.
            if ((b == 2 || b == 171 || b == 229) && $test$plusargs("vcd"))
                $dumpoff;
        end

        // Asynchronous reset in the middle of an inference
        if ($test$plusargs("vcd")) $dumpon;
        raise_start();
        stream_beat(0, 1'b0, bub);
        repeat (50) @(negedge clk);
        rst_n = 1'b0;
        #3;
        if (dut.state_q !== ST_IDLE || busy || done || sample_ready ||
            cycle_count !== 0) fail("async reset did not return to IDLE");
        @(negedge clk) rst_n = 1'b1;
        repeat (2) @(negedge clk);

        // ... and the core works again afterwards
        accepted = 0;
        raise_start();
        stream_beat(0, 1'b0, bub);
        wait (done === 1'b1);
        @(negedge clk);
        check_result(0, NOMINAL_CYCLES);
        if (accepted != INPUT_LEN) fail("recovery sample count");
        if ($test$plusargs("vcd")) $dumpoff;
        if (errors == 0)
            $display("PASS: stalls, busy start, DONE restart/hold, async reset and recovery.");
        // Separate boundary stress from the nominal protocol-cycle count.
        if ($test$plusargs("overflow")) begin
            for (int delay_n = 64907; delay_n <= 64908; delay_n++) begin
                accepted = 0;
                raise_start();
                @(negedge clk) start = 0;
                repeat (delay_n - 1) @(negedge clk);
                stream_beat(0, 1'b0, bub);
                wait (done === 1'b1);
                @(negedge clk);
                if (accepted != INPUT_LEN) fail("overflow sample count");
                check_result(0, NOMINAL_CYCLES + delay_n);
                $display("Stalls=%0d count=%0d scores=%0d/%0d", delay_n,
                         cycle_count, score_normal, score_arrhythmia);
            end
        end

        $display("============================================================");
        $display("Beats: %0d (%0d Arrhythmia, %0d Normal), protocol checks: %0d cycles",
                 n_beats, n_arr, n_beats - n_arr, checks);
        if (errors == 0)
            $display("PASS: ecg_cnn_core bit-exact vs golden model, 0 errors.");
        else
            $fatal(1, "FAIL: ecg_cnn_core, %0d errors.", errors);
        $display("============================================================");
        $finish;
    end

    initial begin
        #50ms;
        $fatal(1, "timeout");
    end

endmodule
