# Spesifikasi Teknis Sistem & Kontrak Antarmuka

Kontrak ini mencakup enam sumber SystemVerilog bersama, wrapper papan FPGA, dan data verifikasi. Inti memiliki 12 port dengan total lebar 96 bit.

---

## 1. Kasus Penggunaan Nyata & Prioritas PPA

- **Ruang lingkup.** Inti mengklasifikasikan satu detak EKG terpraproses berukuran 32 sampel. Python menangani pemotongan jendela, *resampling*, normalisasi, dan kuantisasi. Akuisisi sensor serta deteksi puncak-R berada di luar lingkup prototipe.
- **Clock.** Kendala FPGA dan ASIC menargetkan 50 MHz (20 ns). Setelah penutupan fisik 50 MHz (`librelane/closure.json`), setup dan hold lulus bersama pada 4/4 kondisi FPGA, 9/9 kondisi Sky130a, dan 3/3 kondisi IHP SG13G2 dengan nol pelanggaran slew, kapasitansi, maupun fanout.
- **Anggaran waktu.** Pada 50 MHz, anggaran nominal 628 siklus inti bernilai 12,56 µs, sekitar 23.885 kali lebih singkat daripada interval acuan 300 ms. Nilai ini belum mencakup prapemrosesan, jeda masukan (*stall*), dan kendali papan.
- **Prioritas PPA**
  1. Menekan *switching* lewat aritmetika bilangan bulat, satu unit MAC bersama, dan isolasi operan pada rekuantiser.
  2. Menyatukan konvolusi, ReLU, dan pooling. Nilai fitur tersimpan hanya memakai 128 bit dibandingkan 896 bit sebelum pooling. Nilai maksimum berjalan memakai tambahan 8 bit. Inti portabel tidak memakai makro memori.
  3. Memeriksa pewaktuan, batas kelistrikan, signoff fisik, dan ekuivalensi netlist pasca-perutean secara terpisah. Lihat [bukti penutupan 50 MHz](../librelane/closure/README.md) serta [analisis log awal sebelum penutupan](log_analysis.md).

---

## 2. Kontrak Arsitektur Lima Parameter (`src/ecg_weights_pkg.sv`)

Seluruh dimensi arsitektur, enumerasi keadaan FSM, konstanta kuantisasi, dan fungsi pencarian bobot berada di [`src/ecg_weights_pkg.sv`](../src/ecg_weights_pkg.sv):

| Parameter / Fungsi | Nilai Bawaan | Lebar / Tipe | Catatan Kontrak |
| :--- | :--- | :--- | :--- |
| `INPUT_LEN` | `32` | `int` (`IN_ADDR_W = 5`) | 32 sampel EKG `INT8` bertanda (`-128..127`) per detak (256 flip-flop di `ecg_input_buf`) |
| `CONV_FILTERS`, `KERNEL_SIZE` | `4`, `5` | `FILT_W = 2`, `KERN_W = 3` | `CONV_OUT_LEN = 28`; 20 byte bobot Conv1D konstanta + 4 bias `INT32` |
| `POOL_SIZE`, `POOL_OUT_LEN` | `7`, `4` | `FC_IN_LEN = 16`, `FC_ADDR_W = 4` | MaxPool1D terpadu (4 bin waktu per filter = 128 flip-flop di `ecg_conv_pool`) |
| `CONV_MULT`, `CONV_SHIFT` | `16'd47827`, `5'd23` | tak bertanda `logic [15:0]`, `logic [4:0]` | Skala terlatih ≈ 0,005701464 dihampiri oleh 47827 / 2²³ ≈ 0,005701423. Conv1D memakai ReLU dan saturasi ke 0…127. |
| `NUM_CLASSES` | `2` | `int` | Penyaringan biner: `1'b0` = Normal, `1'b1` = Aritmia (32 byte bobot FC + 2 bias `INT32`) |
| `get_conv_weight`, `get_conv_bias`, `get_fc_weight`, `get_fc_bias` | fungsi `automatic` | `unique case` | **Pertahankan semua nama parameter dan tanda tangan fungsi** saat mengekspor bobot MIT-BIH terlatih dari Python |

Inti mengikat kedua konstanta tersebut saat elaborasi. Pengurangan luas 4,56× pada catatan historis berasal dari eksperimen MAC terisolasi dengan pengali 16384 dan geser 16. Hanya pasangan konstanta terlatih di atas yang berlaku pada inti ini.

---

## 3. Kontrak Port Tingkat Atas Inti Portabel (`src/ecg_cnn_core.sv`)

Nama modul tingkat atas yang dirujuk oleh `librelane/config.json` (`DESIGN_NAME`), testbench inti lengkap, dan wrapper FPGA adalah **`ecg_cnn_core`**.

| Nama Port | Arah | Lebar | Tipe SystemVerilog | Fungsi |
| :--- | :---: | :---: | :--- | :--- |
| `clk` | Masuk | 1 | `logic` | Clock inti sinkron (50 MHz dari wrapper PLL DE1-SoC atau SDC LibreLane) |
| `rst_n` | Masuk | 1 | `logic` | Reset aktif-rendah asinkron. Lepaskan secara sinkron terhadap clock inti di sistem luar. |
| `start` | Masuk | 1 | `logic` | Pulsa mulai 1 siklus untuk memulai sesi inferensi baru (dari `ST_IDLE` atau `ST_DONE`) |
| `sample_in` | Masuk | 8 | `logic signed [7:0]` | Sampel masukan EKG `INT8` terkuantisasi yang dialirkan sekuensial |
| `sample_valid` | Masuk | 1 | `logic` | Menandakan `sample_in` valid pada tepi naik clock |
| `sample_ready` | Keluar | 1 | `logic` | Tinggi (`1`) saat inti siap menerima sampel masukan (`ST_LOAD`) |
| `busy` | Keluar | 1 | `logic` | Tinggi (`1`) selama pemrosesan aktif (`ST_LOAD`, `ST_CONV_POOL`, `ST_FC`, `ST_ARGMAX`) |
| `done` | Keluar | 1 | `logic` | Tinggi (`1`) saat keluaran klasifikasi valid (`ST_DONE`) |
| `pred_class` | Keluar | 1 | `logic` | Kelas prediksi: `1'b0` = Normal, `1'b1` = Aritmia |
| `score_normal` | Keluar | 32 | `logic signed [31:0]` | Logit mentah `INT32` kelas Normal untuk verifikasi *bit-exact* dan debug |
| `score_arrhythmia` | Keluar | 32 | `logic signed [31:0]` | Logit mentah `INT32` kelas Aritmia untuk verifikasi *bit-exact* dan debug |
| `cycle_count` | Keluar | 16 | `logic [15:0]` | Hitungan siklus inklusif, modulo 65.536. Baca saat `done` bernilai tinggi. |

Tepi penerimaan perintah mengatur pencacah ke satu. Tanpa jeda (*stall*), 1 + 32 LOAD + 561 CONV_POOL + 33 FC + 1 ARGMAX = **628** (627 interval antara tepi penerimaan dan tepi selesai). Setiap siklus LOAD dengan `sample_valid=0` menambah satu. Hitungan eksak terakhir adalah 65.535 pada 64.907 siklus jeda. Pada 64.908 siklus jeda pencacah kembali ke nol sementara kedua skor tetap valid. Pemantau eksternal wajib menghitung celah panjang bila total siklus dapat melampaui 65.535.

**Aturan Portabilitas Keras:** Nol Intel PLL, BRAM, makro SRAM, pin FPGA, debouncer, atau logika 7-segmen diizinkan di dalam `src/`.

---

## 4. Kontrak FSM Kendali Enam Keadaan (`ecg_state_t` — Penanggung Jawab: Dio)

Definisi enumerasi sudah disediakan di `ecg_weights_pkg::ecg_state_t`:

| Keadaan Saat Ini | Kode | Kondisi Transisi | Keadaan Berikutnya | Aktivitas Kendali & Jalur Data |
| :--- | :---: | :--- | :--- | :--- |
| `ST_IDLE` | `3'd0` | `start == 1'b1` | `ST_LOAD` | Bersihkan pencacah dan akumulator; `sample_ready=0`, `busy=0`, `done=0` |
| `ST_LOAD` | `3'd1` | `wr_addr_q == 31 && sample_valid` | `ST_CONV_POOL` | `sample_ready=1`, `busy=1`; tulis 32 sampel `INT8` ke `ecg_input_buf` |
| `ST_CONV_POOL` | `3'd2` | `conv_last_q` setelah 560 operasi MAC | `ST_FC` | Kendalikan `ecg_mac` (kernel 5), `req_en` + `relu_en`, dan MaxPool terpadu (`ecg_conv_pool`, jendela 7) |
| `ST_FC` | `3'd3` | `fc_last_q` setelah 32 operasi MAC | `ST_ARGMAX` | Akumulasi logit `INT32` untuk Normal (`class_sel=0`) dan Aritmia (`class_sel=1`) lewat `ecg_mac` |
| `ST_ARGMAX` | `3'd4` | Perbandingan 1 siklus selesai | `ST_DONE` | Aktifkan `argmax_en` pada `ecg_fc_argmax` untuk mengunci `pred_class` akhir |
| `ST_DONE` | `3'd5` | `start == 1'b1` | `ST_LOAD` | `done=1`, `busy=0`; tahan `pred_class`, logit kelas, dan `cycle_count` sampai pemicu berikutnya |

`IDLE`, `LOAD`, `CONV_POOL`, `FC`, dan `DONE` masing-masing menahan keadaannya hingga kondisi di tabel terpenuhi. Lima *self-loop* dan enam perpindahan keadaan membentuk 11 transisi normal. Reset asinkron mengembalikan keadaan apa pun ke `IDLE`. Pulsa `start` saat sibuk diabaikan. Sinyal `start` yang tinggi saat dicuplik di `DONE` langsung memulai inferensi baru; berikan pulsa tepat 1 siklus agar tidak terjadi pengulangan yang tidak diinginkan.

---

## 5. Antarmuka Sub-Modul Jalur Data (`src/`)

Keempat modul berikut sudah diimplementasikan, bersih lint, dan terverifikasi (755/755 pemeriksaan LULUS) untuk instansiasi langsung di dalam `src/ecg_cnn_core.sv`:

1. **`ecg_input_buf` (`src/ecg_input_buf.sv`):**
   - Antarmuka tulis (`ST_LOAD`): `clr_en`, `wr_en`, `wr_addr[4:0]`, `wr_data[7:0]` (bertanda).
   - Antarmuka baca kombinasional (`ST_CONV_POOL`): `rd_addr[4:0]`, `rd_data[7:0]` (bertanda).
2. **`ecg_mac` (`src/ecg_mac.sv`):**
   - Kendali akumulator: `acc_clear`, `acc_load`, `bias_in[31:0]` (bertanda), `mac_en`, `a_in[7:0]` (bertanda), `b_in[7:0]` (bertanda).
   - Catatan waktu: `acc_load` dan `mac_en` dapat diaktifkan **bersamaan** pada tap `k == 0` untuk menghitung `acc_q <= bias_in + (a_in * b_in)` dalam satu siklus.
   - Rekuantiser bergerbang daya rendah: `req_en` (aktifkan hanya saat menangkap keluaran Conv1D), `relu_en` (`1` untuk Conv1D), `mult_in[15:0]` (ikat ke `CONV_MULT`), `shift_in[4:0]` (ikat ke `CONV_SHIFT`).
   - Keluaran: `acc_out[31:0]` (`INT32` mentah untuk FC/Argmax), `q_out[7:0]` (`INT8` terkuantisasi & tersaturasi untuk `ecg_conv_pool`).
3. **`ecg_conv_pool` (`src/ecg_conv_pool.sv`):**
   - Kendali MaxPool1D terpadu (`ST_CONV_POOL`): `clr_en`, `pool_init` (sampel pertama jendela pool), `pool_update` (sampel berikutnya), `pool_commit` (sampel terakhir jendela pool; dapat digabungkan dengan `pool_update` tanpa siklus ekstra), `wr_idx[3:0]` (`{filter_idx[1:0], pool_bin[1:0]}`), `conv_val_in[7:0]` (dari `ecg_mac.q_out`).
   - Antarmuka baca kombinasional (`ST_FC`): `rd_idx[3:0]`, `rd_data[7:0]` (bertanda), `pool_max_dbg[7:0]`.
4. **`ecg_fc_argmax` (`src/ecg_fc_argmax.sv`):**
   - Kendali: `score_clear`, `latch_en`, `class_sel` (`0` = Normal, `1` = Aritmia), `acc_in[31:0]` (dari `ecg_mac.acc_out`), `argmax_en`.
   - Keluaran: `score_normal[31:0]`, `score_arrhythmia[31:0]`, `pred_class`, `score_margin[31:0]`.
   - Catatan ekuivalensi Python: perbandingan memakai pertidaksamaan tegas `score_arrhythmia > score_normal` agar identik dengan `np.argmax([score_normal, score_arrhythmia])`.

---

## 6. Kontrak Wrapper Intel DE1-SoC (`fpga/de1_soc_wrapper.sv` — Penanggung Jawab: Mahesa)

- **Perangkat Sasaran:** Intel Cyclone V **`5CSEMA5F31C6`** (Terasic DE1-SoC).
- **Pemisahan Ketat:** Instansiasi `ecg_cnn_core` langsung tanpa menyunting satu pun berkas di dalam `src/`.
- **Pemetaan Periferal Fisik Papan:**

| Port Fisik DE1-SoC | Arah | Lebar | Fungsi |
| :--- | :---: | :---: | :--- |
| `CLOCK_50` | Masuk | 1 | Osilator papan 50 MHz (`PIN_AF14`) yang mengumpan IP Intel PLL di dalam wrapper |
| `KEY[1:0]` | Masuk | 2 | `KEY[0]` = reset aktif-rendah; `KEY[1]` = pemicu mulai (wajib melewati debouncer + pembangkit pulsa 1 siklus) |
| `SW[9:0]` | Masuk | 10 | Bit 3…0 memilih detak 00…15. Jaga sakelar asinkron ini stabil sebelum `KEY[1]` hingga selesai. Bit 9 memilih tampilan pencacah siklus. Bit 8…4 tidak dipakai. |
| `LEDR[9:0]` | Keluar | 10 | Dari bit 9 turun hingga bit 5: aritmia, done, busy, kunci PLL, dan kecocokan label. Bit 4…0 menyimpan indeks sampel terakhir. |
| `HEX5..HEX0` | Keluar | 6 × 7 | `HEX5..4` menampilkan nomor detak desimal. `HEX3..0` menampilkan `nor` atau `Arr` saat pilihan cocok, selain itu tanda strip (`----`). `SW[9]` tinggi menampilkan siklus heksadesimal (`0274` untuk 628). |

---

## 7. Kontrak Ekspor Model Acuan Python (`tb/golden/` — Penanggung Jawab: Dio)

Pipeline pelatihan dan kuantisasi Python di `tb/golden/` mengekspor tiga artefak terverifikasi:
1. **Paket Bobot & Kuantisasi RTL:** Memperbarui `CONV_MULT`, `CONV_SHIFT`, `get_conv_weight`, `get_conv_bias`, `get_fc_weight`, dan `get_fc_bias` di `src/ecg_weights_pkg.sv` sambil menjaga seluruh nama parameter dan tanda tangan fungsi.
2. **Vektor Verifikasi Testbench (`tb/`):** Vektor teks/hex berisi 32 sampel EKG `INT8` berpasangan dengan nilai harapan *bit-exact* `pred_class`, `score_normal`, dan `score_arrhythmia` (`INT32`) untuk `tb/tb_ecg_cnn_core.sv`.
3. **Set ROM Demo FPGA 16 Detak (`fpga/`):** 8 detak Normal + 8 detak Aritmia terverifikasi (lengkap dengan label acuan dan skor harapan) untuk ROM wrapper DE1-SoC.

### Regenerasi fixture final

Dari akar repositori dengan dependensi pelatihan terpasang, atur `MITDB` ke direktori rekaman asli MIT-BIH. Urutan ini mengganti model dan data uji yang diekspor. Untuk pelatihan evaluasi saja, tambahkan `--no-export` dan lewati langkah regenerasi.

```bash
OMP_NUM_THREADS=1 python3 tb/golden/train_golden.py --data "$MITDB" --epochs 40 --seed 2026
python3 tb/golden/gen_core_vectors.py
python3 fpga/scripts/gen_demo_rom.py --csv tb/golden/out/demo16.csv --info tb/golden/out/demo16_info.csv
python3 tb/verify.py
```

Integrasi final memakai 19 detak terarah, 150 detak acak berbenih, dan 120 detak berlabel (60 per kelas). ROM papan terpisah memilih delapan contoh benar per kelas dari 14 rekaman. Gunakan `--synthetic` hanya bersama `--out-dir` terpisah untuk eksperimen. Jika RTL atau ROM berubah, bangun ulang dan periksa kembali hasil fisik terkait sebelum dipakai ulang.
