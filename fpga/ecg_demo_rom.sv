// fpga/ecg_demo_rom.sv — ROM 16 detak EKG (32 sampel INT8/detak) dan label acuan untuk DE1-SoC.
// Penulis: Mahesa Aria Sadiwa (101032400233)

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

    // Isi ROM sampel (hex beat-major) dan label acuan (0 = Normal, 1 = Aritmia)
    logic [7:0] rom    [0:NUM_BEATS*BEAT_LEN-1];
    logic       labels [0:NUM_BEATS-1];

    initial begin
        $readmemh(ROM_FILE, rom);
        $readmemb(LABEL_FILE, labels);
    end

    // Pembacaan sampel teregister agar Quartus memetakan tabel ini ke 1 blok RAM M10K
    always_ff @(posedge clk) begin
        sample_q <= rom[addr];
    end

    // Label acuan dibaca kombinasional sesuai indeks detak terpilih
    assign label = labels[beat_sel];

endmodule
