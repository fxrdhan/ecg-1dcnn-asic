// =============================================================================
// File        : fpga/sim/tb_de1_soc_wrapper.sv
// Project     : Low-Power INT8 1D-CNN ECG Heartbeat Classification Accelerator
// Author      : Mahesa Aria Sadiwa (101032400233) - FPGA Integration Lead
// Description : Self-checking testbench for fpga/de1_soc_wrapper.sv (T08).
//               For each of the 16 ROM beats it presses a bouncing KEY[1],
//               then checks:
//                 - exactly one start pulse reaches the core (bounces and a
//                   second press while busy are filtered out)
//                 - the 32 samples of the selected beat arrive in order, one
//                   per cycle with no gaps
//                 - LEDR and HEX0..HEX5 show the expected result, the beat
//                   number, the cycle-count view (SW[9]) and "----" once SW
//                   no longer matches the classified beat.
//               With +define+STUB_CORE the core is fpga/sim/ecg_cnn_core_stub.sv
//               and the prediction itself is also checked.
//
// Run from the repository root (see fpga/README.md):
//   iverilog -g2012 -DSIMULATION -DSTUB_CORE -o build/tb_wrap.vvp \
//       src/ecg_weights_pkg.sv fpga/sim/ecg_cnn_core_stub.sv \
//       fpga/de1_soc_seg7_pkg.sv fpga/de1_soc_pll.sv fpga/de1_soc_debounce.sv \
//       fpga/ecg_demo_rom.sv fpga/de1_soc_wrapper.sv fpga/sim/tb_de1_soc_wrapper.sv
//   vvp build/tb_wrap.vvp [+vcd]
// =============================================================================

`timescale 1ns/1ps

module tb_de1_soc_wrapper;

    localparam int    DEBOUNCE   = 8;
    localparam ROM_FILE   = "fpga/ecg_demo_rom.hex";
    localparam LABEL_FILE = "fpga/ecg_demo_labels.mem";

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
    initial begin
        $readmemh(ROM_FILE, rom);
        $readmemb(LABEL_FILE, labels);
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

    // Bouncy press: a few glitches shorter than the debounce window, a solid
    // hold, then a bouncy release.
    task automatic press_key1();
        repeat (3) begin
            KEY[1] = 1'b0; wait_cycles(2);
            KEY[1] = 1'b1; wait_cycles(2);
        end
        KEY[1] = 1'b0; wait_cycles(DEBOUNCE + 6);
        repeat (2) begin
            KEY[1] = 1'b1; wait_cycles(2);
            KEY[1] = 1'b0; wait_cycles(2);
        end
        KEY[1] = 1'b1; wait_cycles(DEBOUNCE + 6);
    endtask

    // -------------------------------------------------------------------------
    // Stimulus
    // -------------------------------------------------------------------------
    initial begin
        if ($test$plusargs("vcd")) begin
            $dumpfile("tb_de1_soc_wrapper.vcd");
            $dumpvars(0, tb_de1_soc_wrapper);
        end

        // Reset held on KEY[0]
        KEY = 2'b10;
        wait_cycles(30);
        KEY[0] = 1'b1;
        // KEY[0] also resets the PLL, so wait for it to re-lock (16 cycles in
        // the simulation model) plus the 2-stage reset synchroniser.
        wait (LEDR[6] === 1'b1);
        wait_cycles(4);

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
`ifdef STUB_CORE
            // Second press while the core is still computing: must be ignored.
            check(LEDR[7] === 1'b1, $sformatf("beat %0d: core not busy during second press", b));
            press_key1();
`endif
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
            exp_pred = dut.pred_class;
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

            $display("[INFO] beat %2d label=%0d pred=%0d %s cycle_count=%0d",
                     b, labels[b], exp_pred, (exp_pred == labels[b]) ? "match   " : "MISMATCH", cc);
        end

        // Reset in the middle of operation returns everything to idle.
        SW = '0;
        wait_cycles(2);
        KEY[0] = 1'b0;
        wait_cycles(5);
        KEY[0] = 1'b1;
        wait (LEDR[6] === 1'b1);
        wait_cycles(4);
        check(LEDR[9:7] === 3'b000 && {HEX3, HEX2, HEX1, HEX0} === {4{P_DASH}} && dut.rst_n === 1'b1,
              "KEY[0] reset did not return to idle");

        $display("============================================================");
        if (errors == 0)
            $display("PASS: DE1-SoC wrapper, 16 beats, 0 errors.");
        else
            $display("FAIL: DE1-SoC wrapper, %0d errors.", errors);
        $display("============================================================");
        $finish;
    end

    initial begin
        #5ms;
        $display("[FAIL] timeout");
        $finish;
    end

endmodule
