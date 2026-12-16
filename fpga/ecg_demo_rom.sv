// =============================================================================
// File        : fpga/ecg_demo_rom.sv
// Project     : Low-Power INT8 1D-CNN ECG Heartbeat Classification Accelerator
// Author      : Mahesa Aria Sadiwa (101032400233) - FPGA Integration Lead
// Description : 16-beat ECG demo ROM for the DE1-SoC wrapper.
//               - ROM_FILE   : NUM_BEATS*BEAT_LEN lines, one signed INT8 sample
//                              per line in 2-digit hex, beat-major order
//                              (address = {beat[3:0], sample[4:0]}).
//               - LABEL_FILE : NUM_BEATS lines, ground-truth label bit per beat
//                              (0 = Normal, 1 = Arrhythmia), read in binary.
//               Both files are produced by fpga/scripts/gen_demo_rom.py.
//               The sample read is registered so Quartus can map it to M10K.
// =============================================================================

`timescale 1ns/1ps

module ecg_demo_rom #(
    parameter int    NUM_BEATS  = 16,
    parameter int    BEAT_LEN   = 32,
    parameter ROM_FILE   = "ecg_demo_rom.hex",
    parameter LABEL_FILE = "ecg_demo_labels.mem"
) (
    input  logic                                       clk,
    input  logic [$clog2(NUM_BEATS*BEAT_LEN)-1:0]      addr,
    output logic signed [7:0]                          sample_q,
    input  logic [$clog2(NUM_BEATS)-1:0]               beat_sel,
    output logic                                       label
);

    logic [7:0] rom    [0:NUM_BEATS*BEAT_LEN-1];
    logic       labels [0:NUM_BEATS-1];

    initial begin
        $readmemh(ROM_FILE, rom);
        $readmemb(LABEL_FILE, labels);
    end

    always_ff @(posedge clk) begin
        sample_q <= rom[addr];
    end

    assign label = labels[beat_sel];

endmodule
