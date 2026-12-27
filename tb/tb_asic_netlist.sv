`timescale 1ns/1ps
// Drive the gate netlist with the exact stimulus used by the RTL regression.
module tb_asic_netlist;
    tb_ecg_cnn_core ref_tb();
    wire busy, done, sample_ready, pred_class;
    wire [15:0] cycle_count;
    wire [31:0] score_normal, score_arrhythmia;

    ecg_cnn_core_routed routed (
        .clk(ref_tb.clk), .rst_n(ref_tb.rst_n), .start(ref_tb.start),
        .sample_in(ref_tb.sample_in), .sample_valid(ref_tb.sample_valid),
        .busy, .done, .sample_ready, .pred_class,
        .cycle_count, .score_normal, .score_arrhythmia
    );

    // Sample halfway between active clock edges, after combinational settling.
    always @(negedge ref_tb.clk) begin
        if ({busy, done, sample_ready, pred_class, cycle_count, score_normal, score_arrhythmia}
            !== {ref_tb.busy, ref_tb.done, ref_tb.sample_ready, ref_tb.pred_class,
                 ref_tb.cycle_count, ref_tb.score_normal, ref_tb.score_arrhythmia})
            $fatal(1, "Post-route outputs differ from RTL at %0t, count=%d vs %d", $time,
                   cycle_count, ref_tb.cycle_count);
    end
endmodule
