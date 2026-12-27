// src/ecg_fc_argmax.sv — Bank register logit kelas (INT32) dan komparator Argmax bit-exact.
// Penulis: Firdaus Arif Ramadhani (101032300131)

`timescale 1ns/1ps

module ecg_fc_argmax #(
    parameter int ACC_W = 32
) (
    input  logic                    clk,
    input  logic                    rst_n,

    // Sinyal kendali dari FSM
    input  logic                    score_clear,  // Kosongkan register skor dan prediksi
    input  logic                    latch_en,     // Kunci acc_in ke register kelas terpilih
    input  logic                    class_sel,    // 1'b0: Normal, 1'b1: Aritmia
    input  logic signed [ACC_W-1:0] acc_in,       // Logit INT32 dari ecg_mac.acc_out
    input  logic                    argmax_en,    // Evaluasi dan kunci pred_class akhir

    // Keluaran skor dan keputusan kelas
    output logic signed [ACC_W-1:0] score_normal,
    output logic signed [ACC_W-1:0] score_arrhythmia,
    output logic                    pred_class,   // 1'b0: Normal, 1'b1: Aritmia
    output logic signed [ACC_W-1:0] score_margin  // Selisih score_arrhythmia - score_normal
);

    logic signed [ACC_W-1:0] score_norm_reg;
    logic signed [ACC_W-1:0] score_arrh_reg;
    logic                    pred_class_reg;
    logic                    cmp_arrhythmia;

    // Pertidaksamaan tegas '>' agar seri selalu memilih Normal (selaras np.argmax Python)
    always_comb begin
        cmp_arrhythmia = ($signed(score_arrh_reg) > $signed(score_norm_reg));
        score_margin   = score_arrh_reg - score_norm_reg;
    end

    // Simpan kedua logit kelas dan kunci hasil perbandingan saat argmax_en aktif
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            score_norm_reg <= '0;
            score_arrh_reg <= '0;
            pred_class_reg <= 1'b0;
        end else if (score_clear) begin
            score_norm_reg <= '0;
            score_arrh_reg <= '0;
            pred_class_reg <= 1'b0;
        end else begin
            if (latch_en) begin
                if (!class_sel) begin
                    score_norm_reg <= acc_in;
                end else begin
                    score_arrh_reg <= acc_in;
                end
            end

            if (argmax_en) begin
                pred_class_reg <= cmp_arrhythmia;
            end
        end
    end

    assign score_normal     = score_norm_reg;
    assign score_arrhythmia = score_arrh_reg;
    assign pred_class       = pred_class_reg;

endmodule
