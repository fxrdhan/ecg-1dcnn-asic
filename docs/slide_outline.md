# Presentation Slide Outline & Demo Script (`T12`)

Ready-to-build 14-slide deck outline (target duration: **12–15 minutes** + Q&A) for **ACK3DAB3 — Aplikasi Sistem Digital** (*Telkom University*), mapped directly to all 6 grading rubric components.

- **Live Google Slides Deck:** [Presentasi Akhir ACK3DAB3 — Akselerator 1D-CNN INT8 EKG (FPGA & ASIC)](https://docs.google.com/presentation/d/1Zo-T_9ZlMG2FJzepob8oXaZ7cLwUAEZvT7X6-gWyAmU/edit) *(14 slides + speaker notes; only Dio's `Gambar 4.2` on Slide 6 & `Gambar 6.1` waveform on Slide 7 remain as placeholders)*
- **Deck Language:** Bahasa Indonesia (slide copy & speaker cues ready to paste into Google Slides / Canva / Figma).
- **Recommended Theme:** Clean academic dark-navy/slate (`#0F172A`) + Telkom crimson accent (`#B91C1C`) + high-contrast white/light-gray content slides so HDL diagrams, waveforms, and KLayout GDSII renders stay crisp on a projector.
- **Speaker Rotation (balanced ~4–5 min each):**
  - **Mahesa Aria Sadiwa (`101032400233`):** Problem, Spec, FPGA DE1-SoC Wrapper & Live Demo (Slides 1–3, 8–9, Demo Part 1).
  - **Dio Al Iqbal Framoko (`101032400060`):** Golden Model MIT-BIH, Control FSM & Verification (Slides 4, 6–7).
  - **Firdaus Arif Ramadhani (`101032300131`):** Datapath Microarchitecture, LibreLane Sky130a Signoff, FPGA vs. ASIC Trade-off, KLayout & Closing (Slides 5, 10–14, Demo Part 2).

---

## Slide-by-Slide Blueprint

### Slide 1 — Judul *(~30 dtk | Mahesa)*
- **Judul:** Perancangan dan Implementasi Akselerator 1D-CNN INT8 Berdaya Rendah untuk Klasifikasi Detak Jantung EKG pada FPGA Intel DE1-SoC dan ASIC Sky130
- **Subjudul:** ACK3DAB3 — Aplikasi Sistem Digital | Tema 08: AI Accelerator & CNN
- **Anggota:** Firdaus Arif Ramadhani (`101032300131`), Dio Al Iqbal Framoko (`101032400060`), Mahesa Aria Sadiwa (`101032400233`) — S1 Teknik Komputer, Universitas Telkom
- **Visual:** Logo Telkom University + thumbnail `docs/images/t10_01_klayout_gdsii_sky130.png` + foto board DE1-SoC (`docs/images/t09_02_de1soc_normal.jpg` & `docs/images/t09_03_de1soc_arrhythmia.jpg`).

### Slide 2 — Latar Belakang & Rumusan Masalah *(~1 mnt | Mahesa)*
- **Poin Utama (maks. 4 bullet):**
  - Pemantauan aritmia EKG *wearable* butuh inferensi lokal (*edge*) — kirim data mentah ke cloud boros daya radio, tinggi latensi, dan sensitif privasi.
  - Sinyal EKG 1D (`360 Hz`, kanal MLII, pola P-QRS-T) jauh lebih ringan daripada citra 2D-CNN → cocok untuk akselerator tanpa BRAM/SRAM.
  - **Tantangan:** Satu inti RTL SystemVerilog portabel (*zero vendor primitives*) harus jalan identik di **FPGA DE1-SoC** dan lulus **RTL-to-GDSII Sky130a**.
- **Visual:** Ringkasan visual *Corong Keputusan 5 Lapis* (`Tabel 1.1` → 1D-CNN biner, INT8, 1× MAC, *fused Conv-Pool*).

### Slide 3 — Spesifikasi Sistem & Prioritas PPA *(~1 mnt | Mahesa | Rubrik: Spec & RTL 20%)*
- **Metrik Kunci (kartu ringkas):**
  - Input: `32 × INT8` sampel EKG (`[-128, 127]`) | Output: Biner `Normal (0)` vs `Aritmia (1)` + skor logit `INT32`
  - Clock Target: `50 MHz` (`20,0 ns`, seragam FPGA & ASIC) | Antarmuka Core: `12 port` (`96 bit`)
  - **Prioritas PPA:** `1. Low Power` → `2. Small Area` → `3. Performance` (margin waktu nyata > `20.000×` terhadap interval detak `300 ms` @ 200 BPM).
- **Visual:** Diagram alur *1 Portable Core → 2 Target* (`docs/images/fig_2_1_rtl_to_gdsii.png`) + mini-tabel prioritas PPA.

### Slide 4 — Golden Model Python & Kuantisasi INT8 (`T04`) *(~1,5 mnt | Dio | Rubrik: Verification 15%)*
- **Poin Utama:**
  - Dataset **MIT-BIH Arrhythmia** (*inter-patient* De Chazal: `DS1` 51.008 beat latih → `DS2` 49.696 beat uji, record *paced* dikecualikan).
  - Topologi ringkas: `Conv1D(1→4, k=5, ReLU)` → `MaxPool1D(7)` → `FC(16→2)` → `Argmax` (hanya `58` parameter terlatih).
  - Kuantisasi *integer-only* (Jacob et al.): `INT8 × INT8 → INT32`, requantizer *fixed-point* `CONV_MULT = 47827`, `CONV_SHIFT = 23` (tanpa FPU).
  - **Hasil:** Akurasi `DS2` **86,37% (INT8)** vs **86,27% (FP32)**, `DS1` **92,74%**, kesesuaian FP32↔INT8 **99,57%** (recall kelas V: `84,1%`).
- **Visual:** `docs/images/t04_02_confusion_int8_ds2.png` + `docs/images/t04_03_example_beats.png`.

### Slide 5 — Mikroarsitektur Datapath Portabel (`T05`) *(~1,5 mnt | Firdaus | Rubrik: Spec & RTL 20%)*
- **Kaitan Teori CMOS (W1–W7) → Keputusan RTL:**
  - `ecg_weights_pkg.sv`: Bobot konstanta → *constant folding* di Yosys pangkas luas `ecg_mac` **4,56×** (dari `27.915` ke `6.120 µm²` pada uji datapath).
  - `ecg_mac.sv`: 1× MAC sekuensial + requantizer 49-bit ber-**operand isolation** (`req_en`) → tekan aktivitas switching ($\alpha$).
  - `ecg_conv_pool.sv`: **Fused Conv-ReLU-MaxPool1D** *on-the-fly* → hemat register peta fitur **7×** (`128` DFF vs `896` DFF).
  - `ecg_input_buf.sv` (`256` DFF) & `ecg_fc_argmax.sv` (tie-break `>` identik `np.argmax`).
- **Visual:** Diagram blok datapath (`docs/images/fig_4_1_block_diagram.png`) + highlight `7× hemat DFF` & `0 BRAM/SRAM`.

### Slide 6 — Control FSM & Integrasi `ecg_cnn_core` (`T06`) *(~1 mnt | Dio | Rubrik: Spec & RTL 20%)*
- **Poin Utama:**
  - `typedef enum` **6 state sinkron:** `ST_IDLE → ST_LOAD → ST_CONV_POOL → ST_FC → ST_ARGMAX → ST_DONE`.
  - Reset asinkron *active-low* (`rst_n`), `always_ff` non-blocking, `always_comb` blocking dengan default lengkap (`0` *inferred latch*).
  - Total latensi deterministik: **`628` siklus clock = `12,56 µs` @ 50 MHz** (32 siklus *load* + Conv-Pool + FC + Argmax + Done).
- **Visual:** Diagram state FSM (`Gambar 4.2` dari Dio) + ringkasan siklus per tahap.

### Slide 7 — Verifikasi Fungsional & Static Lint (`T07`) *(~1 mnt | Dio | Rubrik: Verification 15%)*
- **Bukti Pengujian (Tabel Ringkas):**
  - Verilator `5.054 --lint-only -Wall` (full core, tanpa `-Wno-` di `src/`): **0 warning, 0 error** (`PR #8`).
  - Unit TB datapath (`tb_datapath_unit.sv`): **755 / 755 PASS** (Icarus & Verilator).
  - Full-core TB (`tb_ecg_cnn_core.sv`): **289 / 289 beat PASS** (`184.982` cek protokol, logit `INT32` bit-exact 100% vs Python).
- **Catatan Bug Portabilitas (`PR #5`):** `-SCAL_W'(128)` → `-(SCAL_W'(128))` di `ecg_mac.sv:92` (lolos Verilator/Icarus/Yosys, kena `Error 10170` di Quartus 25.1).
- **Visual:** `docs/images/t05_01_surfer_datapath_waveform.jpg` + waveform full-core `T07` (`Gambar 6.1`).

### Slide 8 — Implementasi Wrapper FPGA DE1-SoC (`T08`) *(~1 mnt | Mahesa | Rubrik: FPGA 15%)*
- **Poin Utama:**
  - Seluruh logika vendor terisolasi di `fpga/de1_soc_wrapper.sv` (`src/` **0 baris diubah**).
  - Pemetaan periferal DE1-SoC (`Cyclone V 5CSEMA5F31C6`):
    - `CLOCK_50` → clock 50 MHz | `KEY[0]` reset, `KEY[1]` trigger *start* (debounced)
    - `SW[3:0]` → pilih 1 dari 16 beat EKG real (`demo16.csv`); `SW[9]` → toggle tampilan `cycle_count` (`0274` hex = `628` siklus)
    - `HEX5..HEX0` & `LEDR[9:0]` → tampilkan hasil (`nor`/`Arr`), indeks sampel, `LEDR[6]` PLL lock, `LEDR[5]` match label, `LEDR[8]` done, `LEDR[9]` alert aritmia.
- **Visual:** Hierarki modul (`docs/images/fig_4_3_module_hierarchy.png`) + pemetaan periferal DE1-SoC.

### Slide 9 — Hasil Kompilasi Quartus & Pengujian Board (`T09`) *(~1 mnt | Mahesa | Rubrik: FPGA 15%)*
- **Ringkasan Quartus Prime Lite 25.1 (`PR #11`, `0` error):**
  - ALM: **`419 / 32.070`** (`1,31%`; core `343,5` + wrapper `75,0`) | Register: **`634`** | DSP: **`3`** | BRAM: `4.096 bit` (`1 M10K` khusus ROM; **core `0` bit**) | PLL: `1` | Pin: `65`
  - Fmax (Slow 1100 mV 85°C): **`60,96 MHz`** (setup slack **`+3,596 ns`**, hold **`+0,321 ns`**; worst hold `+0,172 ns` Fast 0°C, `TNS = 0,000 ns`)
- **Hasil Uji 16 Sampel Fisik DE1-SoC:** **`16/16 PASS` (100%: 8/8 Normal + 8/8 Aritmia)** + `5/5` uji kontrol lulus (`SW[9]` tampil `0274` hex = `628` siklus).
- **Visual:** `docs/images/t09_01_quartus_summary.png` + foto board `t09_02_de1soc_normal.jpg` (`00 nor`) & `t09_03_de1soc_arrhythmia.jpg` (`15 Arr`).

### Slide 10 — Alur LibreLane Sky130a & Optimasi Sintesis (`T10`) *(~1,5 mnt | Firdaus | Rubrik: LibreLane 25%)*
- **Toolchain & Run:** LibreLane `v3.0.17` Classic Flow (Nix deterministik), Yosys `0.62 + slang`, OpenROAD, OpenSTA `2.7.0`, Magic `8.3.623`, Netgen `1.5.316`, KLayout `0.30.7`, PDK `sky130A` (`sky130_fd_sc_hd`) — **80/80 tahap PASS** (`5m 39s`).
- **Temuan Optimasi Penting (0 ubahan RTL):**
  - Bobot terlatih `CONV_MULT = 47827` (`0xBAD3`, 10 bit aktif) bikin strategi `AREA 0` boros (`21,57 mW`, slow-corner WNS `-8,15 ns`).
  - Pindah ke `SYNTH_STRATEGY: "DELAY 4"` + multi-corner `RSZ_CORNERS` + `RUN_POST_GRT_RESIZER_TIMING: true` → **daya turun ~4×** (`4,54 mW` tipikal / `5,34 mW` worst `ff`) dan `nom_tt` Fmax naik ke **`87,32 MHz`**!
- **Visual:** Diagram before/after `AREA 0` vs `DELAY 4` + statistik sintesis (`6.021` sel, `546` DFF, `65.686,75 µm²`).

### Slide 11 — Hasil Signoff Fisik & Layout GDSII Sky130a (`T10`–`T11`) *(~1,5 mnt | Firdaus | Rubrik: LibreLane 25%)*
- **Kartu Metrik Signoff (`t10_sky130a_final`):**
  - **Die / Core:** `393,10 × 403,82 µm` (`0,159 mm²`) / `0,145 mm²` | Utilisasi `58,40%` | Wirelength `226.815 µm`
  - **Timing (`50 MHz`):** `nom_tt` Setup WNS **`+8,548 ns`** (`Fmax 87,32 MHz`), Hold `+0,310 ns`; **9/9 sudut 0 hold & 0 max-cap**; `max_ss_100C_1v60` WNS `-1,961 ns` (`45,54 MHz`).
  - **Daya (`nom_tt` @ 50 MHz):** **`4,536 mW`** (`Comb 50,5%`, `Seq 30,3%`, `Clock 19,3%`, *leakage* `75,8 nW`) → **`56,97 nJ/beat`** (`~0,13 µW` rata-rata @ 60 BPM *duty-cycle*!).
  - **IR Drop:** maks. `0,288 mV` (`0,02%` dari `1,80 V`).
  - **Manufacturability:** **0 DRT DRC | 0 Magic DRC | 0 KLayout DRC (257 rules) | 0 XOR | LVS `Circuits match uniquely` (7.261 dev, 6.701 net) | 0 Antenna (`4.105` dioda)**.
- **Visual:** `docs/images/t10_01_klayout_gdsii_sky130.png` (besar, jelas di sisi kanan slide).

### Slide 12 — Perbandingan FPGA vs. ASIC & Lintas PDK (`T11` + Bonus `T13`) *(~1,5 mnt | Firdaus | Rubrik: Compare 10% + Extra Credit)*
- **Tabel 3-Target (100% RTL `src/` Identik — 0 Baris Diubah):**
  | Metrik | FPGA DE1-SoC (28 nm) | ASIC Sky130a (130 nm) | ASIC IHP SG13G2 (130 nm, Bonus) |
  | :--- | :--- | :--- | :--- |
  | Fmax (Typ / Slow) | **`60,96 MHz`** (Slow 85°C) | `87,32` / `45,54 MHz` | **`91,88` / `58,26 MHz`** (125°C, 0 vio!) |
  | Luas / Resource | **`419 ALM`** (1,31%), `634` FF, `3` DSP, `1` M10K ROM | **`0,159 mm²`**, `6.021` sel (`546` FF) | `0,238 mm²`, `7.049` sel (`546` FF) |
  | Daya @ 50 MHz | Overhead >98% chip + SRAM | **`4,54 mW`** (`75,8 nW` leakage) | `6,71 mW` (`5,46 µW` leakage) |
  | Energi / Beat | — | **`56,97 nJ/beat`** | `84,26 nJ/beat` |
  | Signoff DRC/LVS/Ant | Quartus clean | **`0 / Match / 0`** | **`0 / Match / 0`** (80/80 PASS) |
- **Insight Utama:** Meski node **130 nm** lebih tua dari **28 nm**, kedua ASIC **≥1,43× lebih cepat** (tipikal) berkat *dedicated metal routing* (di FPGA, `49%` / `7,93 ns` *critical path* habis di interkoneksi terprogram). Antar-PDK 130 nm: **Sky130a** unggul untuk *wearable* (die `33%` lebih kecil, *leakage* `~72×` lebih rendah), sedangkan **IHP SG13G2** unggul di *timing closure* ekstrem (menutup 50 MHz di `125°C/1,08 V` tanpa 1 pun pelanggaran).
- **Visual:** Thumbnail `docs/images/t10_01_klayout_gdsii_sky130.png` vs `docs/images/t13_01_klayout_gdsii_ihp_sg13g2.png`.

### Slide 13 — Skenario Demo Live *(~2 mnt | Mahesa + Firdaus | Rubrik: Demo 15%)*
1. **Board DE1-SoC (Mahesa):**
   - Tunjukkan `KEY[0]` reset → pilih sampel **Normal** di `SW[3:0]` → tekan `KEY[1]` → `HEX`/`LEDR` tampilkan **Normal**.
   - Ganti `SW[3:0]` ke sampel **Aritmia** → tekan `KEY[1]` → `HEX`/`LEDR` tampilkan **Aritmia**.
   - *(Cadangan jika koneksi proyektor/board bermasalah: putar [video demo rekaman `T09` (Google Drive)](https://drive.google.com/file/d/1JAcKSCy6k9pi_OWTX4WOh_tJd5i2KiVL/view).)*
2. **GDSII Layout KLayout (Firdaus):**
   - Buka `librelane/signoff_sky130a/ecg_cnn_core.gds` di KLayout (zoom *die* penuh → zoom ke baris sel standar `sky130_fd_sc_hd`, pin I/O, dan grid daya `met4`/`met5`).
   - Tunjukkan bukti `0 DRC` & `LVS match` di terminal (`manufacturability.rpt`).

### Slide 14 — Kesimpulan, Tantangan & Pengembangan *(~1 mnt | Firdaus)*
- **Kesimpulan:**
  - Satu inti SystemVerilog portabel berhasil diverifikasi bit-exact (**289/289 beat**), dikompilasi ke **DE1-SoC**, dan lulus **80/80 tahap** LibreLane pada **dua PDK terbuka** sekaligus: **Sky130a** (**0 DRC, LVS bersih, `0,159 mm²`, `56,97 nJ/beat`**) dan bonus **IHP SG13G2** (**0 DRC, LVS bersih, `0,238 mm²`, 0 pelanggaran timing di semua sudut termasuk `125°C`**).
- **Kendala & Solusi:**
  - Cast parser Quartus 25.1 (`PR #5`), strict Verilator `-Wall` (`PR #8`), urutan package `VERILOG_FILES`, dan ledakan daya `AREA 0` pada `CONV_MULT = 47827` (tuntas via `DELAY 4`).
- **Saran Pengembangan:**
  - Tambah *pipeline register* 1 tahap pada jalur requantizer `×47827` untuk menutup slack `max_ss_100C_1v60` (`-1,96 ns` → `≥ 0 ns`) di 50 MHz.
  - Ekspansi ke klasifikasi 5 kelas AAMI & integrasi *front-end* ADC/SPI + *clock gating* untuk *duty-cycle* nyata di silikon.
- **Terima Kasih & Q&A** — QR/tautan repo `github.com/fxrdhan/ecg-1dcnn-asic`.

---

## Cheat Sheet Q&A Dosen (Ringkas)

1. **Kenapa tidak pakai BRAM/SRAM?** → Aturan portabilitas core (`src/` bebas primitif vendor) + `fused MaxPool1D` memangkas buffer peta fitur 7× (`128` DFF) sehingga total hanya `546` DFF — SRAM makro justru memperbesar area dan routing untuk memori sekecil `48 byte`.
2. **Kenapa `max_ss_100C_1v60` masih `-1,96 ns` (`45,54 MHz`)?** → Jalur kritis ada di *constant-folded multiplier* requantizer `×47827` (`tap_q[1]` → `rq_fire` → `ecg_mac` → `fmap_mem[16]`, `10,95 ns` kombinasional di `tt`). Untuk EKG (periode `≥ 300 ms`), menurunkan clock ASIC ke `40 MHz` atau menambah 1 tahap register *pipeline* sebelum saturasi langsung menutup *worst-case corner* tanpa dampak nyata ke *real-time*.
3. **Kenapa daya bisa `0,13 µW` di wearable?** → Bukan saat aktif terus-terusan: saat aktif `50 MHz`, daya `4,54 mW` selama `12,56 µs` per detak (`56,97 nJ`). Pada 60 BPM (1 detak/detik), 99,9987% waktu chip bisa *clock-gated/idle* (`leakage 75,8 nW`), sehingga rata-rata `56,97 nJ/s + 75,8 nW ≈ 0,133 µW`.
4. **Apa bukti kode FPGA dan ASIC 100% identik?** → `librelane/config.json` menunjuk langsung ke 6 berkas `src/*.sv` yang sama dengan project Quartus di `fpga/`; seluruh PLL, debouncer, ROM 16 sampel, dan driver 7-segment berada di `fpga/de1_soc_wrapper.sv`.
5. **Kenapa daya IHP SG13G2 (1,20 V) justru lebih besar daripada Sky130a (1,80 V)?** → Pustaka `sg13g2_stdcell` lebih besar (*cell pitch* lebih lebar, `7.049` sel / `311.904 µm` kawat vs `6.021` sel / `226.815 µm` di `sky130_fd_sc_hd`) sehingga kapasitansi total ($C_L$) dan *internal switching* lebih tinggi, ditambah *leakage* statis `~72×` lebih besar (`5,46 µW` vs `75,8 nW`) sebagai *trade-off* agar *delay* transistor lebih cepat (menutup 50 MHz di `125°C/1,08 V`).
