// fpga/de1_soc_debounce.sv — Sinkronisasi 2-FF dan debouncer tombol tekan aktif-rendah DE1-SoC.
// Penulis: Mahesa Aria Sadiwa (101032400233)

`timescale 1ns/1ps

module de1_soc_debounce #(
    parameter int STABLE_CYCLES = 1_000_000   // 20 ms pada 50 MHz
) (
    input  logic clk,
    input  logic rst_n,
    input  logic btn_n,    // Masukan tombol mentah asinkron (aktif-rendah)
    output logic level,    // Level stabil hasil debounce (1 = ditekan)
    output logic press     // Pulsa 1 siklus saat penekanan stabil dimulai
);

    localparam int CNT_W = (STABLE_CYCLES > 1) ? $clog2(STABLE_CYCLES) : 1;

    // Nilai awal saat nyala agar tetap aman ketika rst_n diikat tinggi (untuk KEY[0])
    logic [1:0]       sync_q   = 2'b00;
    logic             stable_q = 1'b0;
    logic [CNT_W-1:0] cnt_q    = '0;
    logic             press_q  = 1'b0;

    // Sinkronkan tombol lalu tunggu stabil selama STABLE_CYCLES sebelum mengubah level
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sync_q   <= 2'b00;
            stable_q <= 1'b0;
            cnt_q    <= '0;
            press_q  <= 1'b0;
        end else begin
            sync_q  <= {sync_q[0], ~btn_n};
            press_q <= 1'b0;

            if (sync_q[1] == stable_q) begin
                cnt_q <= '0;
            end else if (cnt_q == CNT_W'(STABLE_CYCLES - 1)) begin
                cnt_q    <= '0;
                stable_q <= sync_q[1];
                press_q  <= sync_q[1];      // Tepi naik sinyal "ditekan"
            end else begin
                cnt_q <= cnt_q + 1'b1;
            end
        end
    end

    assign level = stable_q;
    assign press = press_q;

endmodule
