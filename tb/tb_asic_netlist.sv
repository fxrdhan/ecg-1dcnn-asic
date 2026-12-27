// tb/tb_asic_netlist.sv — Perbandingan lockstep netlist pasca-perutean terhadap RTL acuan (289 detak).
// Penulis: Firdaus Arif Ramadhani (101032300131)

`timescale 1ns/1ps
module tb_asic_netlist;
    tb_ecg_cnn_core ref_tb();
    wire busy, done, sample_ready, pred_class;
    wire [15:0] cycle_count;
    wire [31:0] score_normal, score_arrhythmia;

    // Instansiasi netlist hasil perutean dengan stimulus yang sama persis dari ref_tb
    ecg_cnn_core_routed routed (
        .clk(ref_tb.clk), .rst_n(ref_tb.rst_n), .start(ref_tb.start),
        .sample_in(ref_tb.sample_in), .sample_valid(ref_tb.sample_valid),
        .busy, .done, .sample_ready, .pred_class,
        .cycle_count, .score_normal, .score_arrhythmia
    );

    // Bandingkan seluruh port keluaran pada negedge clock setelah logika kombinasional stabil
    always @(negedge ref_tb.clk) begin
        if ({busy, done, sample_ready, pred_class, cycle_count, score_normal, score_arrhythmia}
            !== {ref_tb.busy, ref_tb.done, ref_tb.sample_ready, ref_tb.pred_class,
                 ref_tb.cycle_count, ref_tb.score_normal, ref_tb.score_arrhythmia})
            $fatal(1, "Post-route outputs differ from RTL at %0t, count=%d vs %d", $time,
                   cycle_count, ref_tb.cycle_count);
    end
endmodule
