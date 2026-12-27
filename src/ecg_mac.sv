// src/ecg_mac.sv — Unit MAC sekuensial INT8 x INT8 -> INT32 dan rekuantiser fixed-point daya rendah.
// Penulis: Firdaus Arif Ramadhani (101032300131)

`timescale 1ns/1ps

module ecg_mac #(
    parameter int DATA_W  = 8,
    parameter int ACC_W   = 32,
    parameter int MULT_W  = 16,
    parameter int SHIFT_W = 5
) (
    input  logic                     clk,
    input  logic                     rst_n,

    // Kendali akumulator MAC
    input  logic                     acc_clear,   // Kosongkan akumulator ke 0
    input  logic                     acc_load,    // Muat bias_in ke akumulator
    input  logic signed [ACC_W-1:0]  bias_in,     // Nilai bias INT32
    input  logic                     mac_en,      // Akumulasi a_in * b_in (bisa digabung dengan acc_load)
    input  logic signed [DATA_W-1:0] a_in,        // Sampel masukan / aktivasi INT8
    input  logic signed [DATA_W-1:0] b_in,        // Bobot INT8

    // Kendali rekuantiser fixed-point (terisolasi operan saat tidak aktif)
    input  logic                     req_en,      // Aktifkan jalur rekuantiser untuk menekan switching
    input  logic                     relu_en,     // 1: jepit negatif ke 0 (ReLU), 0: bertanda [-128, 127]
    input  logic [MULT_W-1:0]        mult_in,     // Pengali fixed-point tak bertanda M0
    input  logic [SHIFT_W-1:0]       shift_in,    // Eksponen geser kanan n (0..31)

    // Keluaran
    output logic signed [ACC_W-1:0]  acc_out,     // Akumulator INT32 mentah (untuk FC/Argmax)
    output logic signed [DATA_W-1:0] q_out        // Keluaran INT8 pasca-rekuantisasi dan saturasi
);

    localparam int PROD_W = 2 * DATA_W;               // Lebar produk perkalian 16-bit
    localparam int SCAL_W = ACC_W + MULT_W + 1;       // Produk bertanda 49-bit (acc * M0 tak bertanda)

    // --- 1. Akumulator sekuensial INT8 x INT8 -> INT32 ---
    // Isolasi masukan pengali ke nol saat mac_en rendah untuk menghemat daya switching.
    logic signed [ACC_W-1:0]  acc_reg;
    logic signed [PROD_W-1:0] mul_prod;
    logic signed [ACC_W-1:0]  mul_prod_ext;

    always_comb begin
        if (mac_en) begin
            mul_prod = $signed(a_in) * $signed(b_in);
        end else begin
            mul_prod = '0;
        end
        mul_prod_ext = {{(ACC_W - PROD_W){mul_prod[PROD_W-1]}}, mul_prod};
    end

    // Pada tap pertama (k = 0), acc_load dan mac_en aktif bersamaan agar muat bias + MAC selesai 1 siklus.
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            acc_reg <= '0;
        end else if (acc_clear) begin
            acc_reg <= '0;
        end else if (acc_load && mac_en) begin
            acc_reg <= bias_in + mul_prod_ext;
        end else if (acc_load) begin
            acc_reg <= bias_in;
        end else if (mac_en) begin
            acc_reg <= acc_reg + mul_prod_ext;
        end
    end

    assign acc_out = acc_reg;

    // --- 2. Rekuantiser fixed-point terisolasi operan + ReLU + saturasi INT8 ---
    // Menghitung y = clamp(round_half_up((acc * M0) / 2^shift)) sesuai Jacob et al. (CVPR 2018).
    // Saat req_en = 0, masukan digerbangi ke nol agar tidak memicu transisi yang tidak perlu.
    logic signed [ACC_W-1:0]    req_acc;
    logic signed [MULT_W:0]     mult_signed;
    logic signed [SCAL_W-1:0]   scaled_prod;
    logic signed [SCAL_W-1:0]   round_bias;
    logic signed [SCAL_W-1:0]   shifted_val;

    localparam logic signed [SCAL_W-1:0] MAX_INT8 =  SCAL_W'(127);
    localparam logic signed [SCAL_W-1:0] MIN_INT8 = -(SCAL_W'(128));
    localparam logic signed [SCAL_W-1:0] ZERO_VAL = '0;
    localparam logic signed [SCAL_W-1:0] ONE_VAL  =  SCAL_W'(1);

    always_comb begin
        // Isolasi operan ke nol ketika rekuantiser diam
        if (req_en) begin
            req_acc     = acc_reg;
            mult_signed = $signed({1'b0, mult_in});
        end else begin
            req_acc     = '0;
            mult_signed = '0;
        end

        // Perkalian skala dan pembulatan half-up sebelum geser kanan aritmetika
        scaled_prod = $signed(req_acc) * $signed(mult_signed);

        if (shift_in == '0) begin
            round_bias  = '0;
            shifted_val = scaled_prod;
        end else begin
            round_bias  = ONE_VAL <<< (shift_in - SHIFT_W'(1));
            shifted_val = (scaled_prod + round_bias) >>> shift_in;
        end

        // ReLU opsional diikuti saturasi ke rentang INT8 [-128, 127]
        if (relu_en && (shifted_val < ZERO_VAL)) begin
            q_out = '0;
        end else if (shifted_val > MAX_INT8) begin
            q_out = 8'sd127;
        end else if (shifted_val < MIN_INT8) begin
            q_out = -8'sd128;
        end else begin
            q_out = shifted_val[DATA_W-1:0];
        end
    end

endmodule
