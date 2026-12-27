# Inti RTL Portabel (`src/`)

Direktori ini berisi **enam berkas SystemVerilog yang dapat disintesis** penyusun akselerator `ecg_cnn_core` yang bebas ketergantungan vendor. Keenam berkas yang persis sama digunakan untuk Intel Quartus Prime Lite (FPGA DE1-SoC) dan LibreLane 3.0.17 (ASIC Sky130a & IHP SG13G2) tanpa modifikasi.

## Urutan Kompilasi & Peta Modul

Selalu sertakan `ecg_weights_pkg.sv` paling awal saat menjalankan lint, simulasi, maupun sintesis:

| Urutan | Berkas | Peran | Penanggung Jawab |
|---:|---|---|---|
| 1 | [`ecg_weights_pkg.sv`](ecg_weights_pkg.sv) | Konstanta arsitektur (`INPUT_LEN=32`, `CONV_FILTERS=4`, `KERNEL_SIZE=5`, `POOL_SIZE=7`, `NUM_CLASSES=2`), enumerasi `ecg_state_t`, skala kuantisasi (`CONV_MULT=47827`, `CONV_SHIFT=23`), serta fungsi pencarian bobot dan bias konstanta hasil ekspor Python. | Firdaus / Dio |
| 2 | [`ecg_mac.sv`](ecg_mac.sv) | Unit *multiply-accumulate* INT8 sekuensial bersama (akumulator `INT32`) dilengkapi rekuantiser *fixed-point* bergerbang (`req_en`), ReLU, dan saturasi `[0..127]`. | Firdaus |
| 3 | [`ecg_input_buf.sv`](ecg_input_buf.sv) | Penyangga register flip-flop murni untuk 32 sampel EKG INT8 bertanda (256 DFF) dengan port baca kombinasional. | Firdaus |
| 4 | [`ecg_conv_pool.sv`](ecg_conv_pool.sv) | MaxPool1D terpadu *on-the-fly* (jendela 7) yang menyimpan 16 fitur INT8 hasil pooling (128 DFF + 8 bit maksimum berjalan, 7× lebih kecil dibandingkan menyimpan 112 keluaran Conv1D). | Firdaus |
| 5 | [`ecg_fc_argmax.sv`](ecg_fc_argmax.sv) | Mengunci `score_normal` dan `score_arrhythmia` (`INT32`) serta menghitung `pred_class = (score_arrhythmia > score_normal)` agar identik dengan `np.argmax`. | Firdaus |
| 6 | [`ecg_cnn_core.sv`](ecg_cnn_core.sv) | Modul tingkat atas 12 port yang mengintegrasikan FSM kendali 6 keadaan (`ST_IDLE`, `ST_LOAD`, `ST_CONV_POOL`, `ST_FC`, `ST_ARGMAX`, `ST_DONE`), pencacah siklus (628 siklus inklusif tanpa jeda), dan seluruh blok jalur data. | Dio |

## Aturan Portabilitas

- **Nol primitif vendor atau makro memori:** Dilarang menempatkan Intel PLL, BRAM (`altsyncram`), makro SRAM, pemetaan pin, debouncer, atau logika 7-segmen di sini; seluruh I/O papan ditempatkan di [`fpga/`](../fpga/README.md).
- **Kontrak antarmuka terkunci:** Definisi port lengkap, transisi FSM, dan jabat tangan sub-modul dirinci di [`docs/spec.md`](../docs/spec.md).

## Lint & Verifikasi

Jalankan dari akar repositori:

```bash
# Lint modul jalur data mandiri
for m in ecg_mac ecg_input_buf ecg_conv_pool ecg_fc_argmax; do
  verilator --lint-only -Wall --top-module "$m" "src/${m}.sv"
done

# Lint inti lengkap & regresi penuh
verilator --lint-only -Wall --top-module ecg_cnn_core \
  src/ecg_weights_pkg.sv src/ecg_mac.sv src/ecg_input_buf.sv \
  src/ecg_conv_pool.sv src/ecg_fc_argmax.sv src/ecg_cnn_core.sv
python3 tb/verify.py
```
