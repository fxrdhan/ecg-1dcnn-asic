// fpga/de1_soc_wrapper.sv — Wrapper papan Intel DE1-SoC (Cyclone V) untuk inti portabel ecg_cnn_core.
// Penulis: Mahesa Aria Sadiwa (101032400233)

`timescale 1ns/1ps

module de1_soc_wrapper
    import de1_soc_seg7_pkg::*;
#(
    parameter int    DEBOUNCE_CYCLES = 1_000_000,          // 20 ms pada 50 MHz
    parameter ROM_FILE        = "ecg_demo_rom.hex",
    parameter LABEL_FILE      = "ecg_demo_labels.mem"
) (
    input  logic       CLOCK_50,
    input  logic [1:0] KEY,
    input  logic [9:0] SW,
    output logic [9:0] LEDR,
    output logic [6:0] HEX0,
    output logic [6:0] HEX1,
    output logic [6:0] HEX2,
    output logic [6:0] HEX3,
    output logic [6:0] HEX4,
    output logic [6:0] HEX5
);

    localparam int NUM_BEATS = 16;
    localparam int BEAT_LEN  = 32;   // ecg_weights_pkg::INPUT_LEN

    // --- Clock dan reset (KEY[0] -> PLL -> sinkronisasi reset 2-FF ke domain clock inti) ---
    logic clk;
    logic pll_locked;
    logic key0_pressed;

    // KEY[0] di-debounce pada CLOCK_50 agar tetap berjalan saat PLL dalam keadaan reset
    de1_soc_debounce #(
        .STABLE_CYCLES (DEBOUNCE_CYCLES)
    ) u_key0 (
        .clk     (CLOCK_50),
        .rst_n   (1'b1),
        .btn_n   (KEY[0]),
        .level   (key0_pressed),
        .press   ()
    );

    de1_soc_pll u_pll (
        .refclk (CLOCK_50),
        .rst    (key0_pressed),
        .outclk (clk),
        .locked (pll_locked)
    );

    // Reset diaktifkan asinkron dan dilepaskan sinkron setelah PLL terkunci
    logic rst_raw_n;
    logic [1:0] rst_sync;
    logic rst_n;

    assign rst_raw_n = ~key0_pressed & pll_locked;

    always_ff @(posedge clk or negedge rst_raw_n) begin
        if (!rst_raw_n) rst_sync <= 2'b00;
        else            rst_sync <= {rst_sync[0], 1'b1};
    end
    assign rst_n = rst_sync[1];

    // --- Tombol mulai (KEY[1] -> debouncer -> pulsa tekan 1 siklus) ---
    logic start_press;

    de1_soc_debounce #(
        .STABLE_CYCLES (DEBOUNCE_CYCLES)
    ) u_key1 (
        .clk     (clk),
        .rst_n   (rst_n),
        .btn_n   (KEY[1]),
        .level   (),
        .press   (start_press)
    );

    // --- Inti portabel ecg_cnn_core (dari src/, tanpa modifikasi) ---
    logic               core_start;
    logic signed [7:0]  sample_in;
    logic               sample_valid;
    logic               sample_ready;
    logic               busy;
    logic               done;
    logic               pred_class;
    logic signed [31:0] score_normal;
    logic signed [31:0] score_arrhythmia;
    logic [15:0]        cycle_count;

    ecg_cnn_core u_core (
        .clk              (clk),
        .rst_n            (rst_n),
        .start            (core_start),
        .sample_in        (sample_in),
        .sample_valid     (sample_valid),
        .sample_ready     (sample_ready),
        .busy             (busy),
        .done             (done),
        .pred_class       (pred_class),
        .score_normal     (score_normal),
        .score_arrhythmia (score_arrhythmia),
        .cycle_count      (cycle_count)
    );

    // --- Pengumpan sampel dari ROM M10K (32 sampel berurutan tanpa siklus jeda) ---
    // Alamat ROM memakai nilai next-state (beat_d, idx_d) agar pembacaan teregister siap tepat waktu.
    logic [3:0] beat_q, beat_d;
    logic [5:0] idx_q,  idx_d;       // 0..32
    logic       feeding_q, feeding_d;
    logic [4:0] last_idx_q;
    logic       has_result_q;
    logic       accept;
    logic       label;
    logic signed [7:0] rom_q;

    // Terima pemicu start hanya saat inti diam dan tidak sedang mengirim sampel
    assign core_start = start_press && !busy && !feeding_q;
    assign accept     = feeding_q && sample_ready;

    always_comb begin
        beat_d    = beat_q;
        idx_d     = idx_q;
        feeding_d = feeding_q;
        if (core_start) begin
            beat_d    = SW[3:0];
            idx_d     = '0;
            feeding_d = 1'b1;
        end else if (accept) begin
            idx_d = idx_q + 6'd1;
            if (idx_q == 6'(BEAT_LEN - 1)) feeding_d = 1'b0;
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            beat_q       <= '0;
            idx_q        <= '0;
            feeding_q    <= 1'b0;
            last_idx_q   <= '0;
            has_result_q <= 1'b0;
        end else begin
            beat_q    <= beat_d;
            idx_q     <= idx_d;
            feeding_q <= feeding_d;
            if (accept)     last_idx_q   <= idx_q[4:0];
            if (core_start) has_result_q <= 1'b1;
        end
    end

    ecg_demo_rom #(
        .NUM_BEATS  (NUM_BEATS),
        .BEAT_LEN   (BEAT_LEN),
        .ROM_FILE   (ROM_FILE),
        .LABEL_FILE (LABEL_FILE)
    ) u_rom (
        .clk       (clk),
        .addr      ({beat_d, idx_d[4:0]}),
        .sample_q  (rom_q),
        .beat_sel  (beat_q),
        .label     (label)
    );

    assign sample_in    = rom_q;
    assign sample_valid = feeding_q;

    // --- Indikator LED: [9]=aritmia, [8]=done, [7]=busy, [6]=PLL lock, [5]=cocok label, [4:0]=sampel akhir ---
    logic result_valid;
    assign result_valid = done && has_result_q;

    assign LEDR[9]   = result_valid && pred_class;
    assign LEDR[8]   = done;
    assign LEDR[7]   = busy;
    assign LEDR[6]   = pll_locked;
    assign LEDR[5]   = result_valid && (pred_class == label);
    assign LEDR[4:0] = last_idx_q;

    // --- Tampilan 7-segmen: HEX5..4 indeks detak desimal; HEX3..0 nor/Arr/---- atau siklus hex saat SW[9]=1 ---
    seg_code_t code [5:0];
    logic      show_result;

    // Tampilkan hasil hanya selama sakelar SW[3:0] masih menunjuk detak yang baru diklasifikasi
    assign show_result = result_valid && (SW[3:0] == beat_q);

    always_comb begin
        code[5] = (SW[3:0] >= 4'd10) ? SEG_1 : SEG_0;
        code[4] = seg_code_t'((SW[3:0] >= 4'd10) ? SW[3:0] - 4'd10 : SW[3:0]);

        if (SW[9]) begin
            code[3] = seg_code_t'(cycle_count[15:12]);
            code[2] = seg_code_t'(cycle_count[11:8]);
            code[1] = seg_code_t'(cycle_count[7:4]);
            code[0] = seg_code_t'(cycle_count[3:0]);
        end else if (show_result && pred_class) begin
            code[3] = SEG_A;  code[2] = SEG_R;  code[1] = SEG_R;  code[0] = SEG_BLANK;
        end else if (show_result) begin
            code[3] = SEG_N;  code[2] = SEG_O;  code[1] = SEG_R;  code[0] = SEG_BLANK;
        end else begin
            code[3] = SEG_DASH; code[2] = SEG_DASH; code[1] = SEG_DASH; code[0] = SEG_DASH;
        end
    end

    assign HEX5 = seg7_encode(code[5]);
    assign HEX4 = seg7_encode(code[4]);
    assign HEX3 = seg7_encode(code[3]);
    assign HEX2 = seg7_encode(code[2]);
    assign HEX1 = seg7_encode(code[1]);
    assign HEX0 = seg7_encode(code[0]);

endmodule
