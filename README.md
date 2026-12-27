# Akselerator Perangkat Keras 1D-CNN INT8 Berdaya Rendah untuk Klasifikasi Detak Jantung EKG

Tugas besar **Aplikasi Sistem Digital**, S1 Teknik Komputer, Universitas Telkom.

## Ringkasan Proyek

Repositori ini mengimplementasikan **akselerator perangkat keras 1D-CNN bilangan bulat 8-bit (`INT8`) berdaya rendah** untuk klasifikasi biner detak jantung elektrokardiogram (EKG) (**Normal** vs. **Aritmia**) yang dilatih pada MIT-BIH Arrhythmia Database.

Seluruh logika inferensi inti ditulis sebagai **satu inti RTL SystemVerilog portabel** (`src/`) yang sepenuhnya bebas dari primitif vendor (tanpa PLL, tanpa Block RAM, dan tanpa makro SRAM di dalam inti). Hasilnya, RTL yang persis sama dapat menargetkan dua alur perangkat keras tanpa modifikasi:

1. **Prototipe FPGA Fisik** pada papan **Intel DE1-SoC** (Cyclone V `5CSEMA5F31C6`) menggunakan Intel Quartus Prime Lite.
2. **Alur ASIC RTL-to-GDSII Sumber Terbuka** menggunakan **LibreLane** pada PDK terbuka **SkyWater Sky130a** (`sky130_fd_sc_hd`), dilengkapi evaluasi lintas-PDK pada **IHP SG13G2**.

### Pengumpulan dan bukti

- [Bukti visual dan log sumber](docs/evidence/README.md) · [Buku catatan proyek di Notion](https://harmless-port-162.notion.site/APSISDIG-Akselerator-1D-CNN-INT8-EKG-FPGA-ASIC-42ef9660f77681249179c028b90f8f2c) · [Literatur dan persamaan](https://harmless-port-162.notion.site/42ef9660f776816bbcb8cb4bee112c06) · [Panduan demo](https://harmless-port-162.notion.site/42ef9660f77681648a14e0c7a6221f44)

- [Indeks penyerahan](docs/submission.md) · [Laporan (127 hlm.)](https://docs.google.com/document/d/1uty-0-mS7tEc9WoGeL1TYBriQDCnAuWZUVodMrvVS8M/edit?tab=t.0) · [Presentasi (25 slide)](https://docs.google.com/presentation/d/1bpnGuKjPkrBaUMr4p_F2pF7cJDP-qxuwHCLTJeh4dDk/edit) · [Video papan](https://drive.google.com/file/d/1JAcKSCy6k9pi_OWTX4WOh_tJd5i2KiVL/view)
- [Spesifikasi antarmuka](docs/spec.md) · [Inti RTL](src/README.md) · [Paket verifikasi](tb/README.md) · [Panduan FPGA](fpga/README.md) · [Panduan ASIC](librelane/README.md)
- [Penutupan ASIC 50 MHz](librelane/closure/README.md) · [Analisis log awal](docs/log_analysis.md) · [Naskah presentasi](docs/slide_outline.md) · [Daftar pustaka](docs/references.bib) · [Panduan kontribusi](CONTRIBUTING.md)

### Hasil terverifikasi dan batasannya

| Pengujian | Hasil | Interpretasi |
|---|---|---|
| [INT8 pada DS2](docs/evidence/training.txt) | Akurasi 86,37%, sensitivitas 54,10%, spesifisitas 90,34% | Target akurasi 90% belum tercapai. Model mendeteksi 2.946 dari 5.445 detak aritmia berlabel. |
| [Regresi RTL](docs/evidence/regression.txt) | 755/755 uji unit dan 289/289 kasus integrasi pada Icarus maupun Verilator | Kedua skor bertanda dan kelas keluaran cocok persis dengan model acuan, termasuk 31 salah klasifikasi pada 120 kasus uji beranotasi. |
| [Papan DE1-SoC](fpga/board_test.md) | 16 detak pilihan dan 5 uji kendali lulus | Contoh dipilih dari prediksi yang benar. Pengujian ini memeriksa antarmuka papan secara menyeluruh. |
| [Pemeriksaan fisik](librelane/closure/README.md) | Kedua ASIC lulus DRC Magic & KLayout, LVS, XOR, antena, dan simulasi netlist pasca-perutean 289/289 | Seluruh 12 kondisi uji (9 Sky130a, 3 IHP) memenuhi batas setup, hold, slew, kapasitansi, dan fanout. Simulasi netlist bersifat fungsional (tanpa SDF); pewaktuan diperiksa lewat STA parasitik SPEF. |

| Pada 50 MHz | DE1-SoC dengan wrapper | Inti Sky130a | Inti IHP SG13G2 |
|---|---:|---:|---:|
| Setup dan hold terpenuhi | 4/4 | 9/9 | 3/3 |
| Slack setup terburuk | +3,502 ns | +1,2955 ns | +3,6265 ns |
| Slack hold terburuk | +0,172 ns | +0,1036 ns | +0,1368 ns |
| Estimasi batas frekuensi terendah | 60,61 MHz | 53,46 MHz | 61,07 MHz |
| Pelanggaran fanout per kondisi | — | 0 | 0 |
| Daya tipikal / energi per detak | Tidak diukur | 5,335744 mW / 67,02 nJ | 7,053290 mW / 88,59 nJ |

Inti menerima sampel yang sudah melalui prapemrosesan. Pada 50 MHz, anggaran waktu tanpa jeda adalah 628 siklus (12,56 µs), termasuk tepi clock penerimaan perintah. Daya diestimasi untuk masing-masing ASIC pada titik operasi tipikalnya sendiri. Daya diam (*idle*) dan daya tahan baterai belum diukur.

Tabel di atas memakai [implementasi fisik revisi 50 MHz](librelane/closure/README.md). Daya tipikal naik 17,6% pada Sky130a dan 5,1% pada IHP. [Analisis log awal](docs/log_analysis.md) tetap menyimpan hasil sebelum optimasi penutupan. Lihat [naskah presentasi](docs/slide_outline.md) untuk catatan lengkap 25 slide (3 blok berurutan: Dio 1–5, Firdaus 6–10, Mahesa 11–14, serta slide cadangan 15–25).

---

## Arsitektur Sistem

### 1. Pipeline Inferensi Inti (`src/`)

Setiap segmen detak jantung terdiri atas **32 sampel EKG bertanda 8-bit (`INT8`)**. Inti portabel memproses satu detak secara sekuensial melalui *Finite State Machine* (FSM) sinkron 6 keadaan (`ecg_state_t`: `ST_IDLE`, `ST_LOAD`, `ST_CONV_POOL`, `ST_FC`, `ST_ARGMAX`, `ST_DONE`):

1. **Pemuatan Sampel (`ST_LOAD`):** Mengalirkan 32 sampel `INT8` ke penyangga register flip-flop murni (`ecg_input_buf`) memakai jabat tangan *valid/ready*.
2. **Conv1D + ReLU + MaxPool1D Terpadu (`ST_CONV_POOL`):** Menggunakan kembali satu unit *Multiply-Accumulate* `INT8` sekuensial (`ecg_mac`) dengan bobot konstanta yang dapat disintesis dari `ecg_weights_pkg`. Rekuantiser *fixed-point* bergerbang daya rendah (`req_en`) menskalakan akumulator `INT32` kembali ke `INT8` dan langsung mengumpankan blok MaxPool1D terpadu *on-the-fly* (`ecg_conv_pool`), memangkas penyimpanan peta fitur perantara sebesar **7×** (dari 896 bit menjadi 128 bit untuk fitur tersimpan, ditambah 8 bit untuk nilai maksimum berjalan).
3. **Lapisan Fully Connected (`ST_FC`):** Menggunakan kembali unit `ecg_mac` yang sama untuk mengakumulasi logit kelas `INT32` dari 16 fitur hasil pooling bagi kedua kelas keluaran (**Normal** dan **Aritmia**).
4. **Klasifikasi (`ST_ARGMAX` dan `ST_DONE`):** Membandingkan logit bertanda `INT32` di `ecg_fc_argmax`, mengeluarkan `pred_class` beserta kedua logit debug dan `cycle_count`, lalu mengaktifkan `done`.

### 2. Demonstrasi Papan Intel DE1-SoC (`fpga/`)

Seluruh logika khusus papan (Intel PLL dari `CLOCK_50`, pemetaan pin, *debouncer* tombol, pengendali 7-segmen, dan ROM uji EKG 16 detak) berada sepenuhnya di dalam `fpga/` sehingga `src/` tetap 100% portabel:

- **`SW[3:0]`:** Memilih satu dari 16 vektor uji detak jantung EKG nyata di ROM wrapper (tahan stabil sebelum `KEY[1]` hingga selesai).
- **`KEY[0]` / `KEY[1]`:** Reset sistem (`KEY[0]`) dan pemicu inferensi *one-shot* ber-debouncer (`KEY[1]`).
- **`HEX5..HEX0`:** `HEX5..4` menampilkan indeks detak desimal. `HEX3..0` menampilkan hasil klasifikasi (`nor`/`Arr`) atau, saat `SW[9]` aktif, jumlah siklus dalam heksadesimal (`0274` untuk 628).
- **`LEDR[9:0]`:** Menampilkan `busy`, `done`, indeks sampel terakhir yang diterima, serta indikator peringatan aritmia.

---

## Prasyarat & Pemasangan Berdasarkan Peran

Tidak semua anggota tim perlu memasang seluruh perangkat lunak. Klon repositori terlebih dahulu, lalu pasang alat sesuai peran masing-masing:

```bash
git clone https://github.com/fxrdhan/ecg-1dcnn-asic.git
cd ecg-1dcnn-asic
```

> **Sebelum menulis kode:** Baca [`docs/spec.md`](docs/spec.md) (kontrak 12 port terkunci `ecg_cnn_core`, 5 parameter arsitektur di `ecg_weights_pkg.sv`, dan kontrak jalur data/wrapper) serta [`CONTRIBUTING.md`](CONTRIBUTING.md) (aturan branch, PR, dan portabilitas ketat `src/`).

### 1. Dio — Model Acuan, FSM Kendali & Testbench

Pasang **Python 3.10+** dan simulator RTL sumber terbuka (**Verilator**, **Icarus Verilog**, **Surfer**). Intel Quartus dan Nix/LibreLane **tidak** diperlukan.

- **Lingkungan Python (Model Acuan INT8 MIT-BIH):**
  ```bash
  # Linux / macOS / WSL2
  python3 -m venv .venv && source .venv/bin/activate
  pip install -r tb/requirements.txt

  # Windows PowerShell
  python -m venv .venv
  .\.venv\Scripts\Activate.ps1
  pip install -r tb/requirements.txt
  ```
- **Simulator RTL & Penampil Gelombang:**
  - **Windows (disarankan via WSL2 Ubuntu):** `sudo apt update && sudo apt install -y verilator iverilog` (atau unduh [YosysHQ OSS CAD Suite](https://github.com/YosysHQ/oss-cad-suite-build/releases) untuk Windows native) serta pasang [Surfer](https://surfer-project.org/) untuk membuka berkas `.vcd`.
  - **macOS (Homebrew):** `brew install verilator icarus-verilog surfer`

### 2. Mahesa — Integrasi FPGA Intel DE1-SoC

Pasang perangkat FPGA Intel di Windows atau Linux. Nix dan LibreLane **tidak** diperlukan.

- **Intel Quartus Prime Lite Edition** dengan dukungan perangkat **Cyclone V (`5CSEMA5F31C6`)**.
- **Driver Intel FPGA USB-Blaster II** (terpasang bersama Quartus) untuk memprogram bitstream `.sof` ke papan DE1-SoC fisik.
- *(Opsional untuk latihan lokal tanpa papan)* **DESim** atau **Icarus Verilog** untuk simulasi wrapper sebelum uji papan.

### 3. Firdaus — Jalur Data Inti & Alur ASIC LibreLane

- **Verilator `5.054`**, **Icarus Verilog `13.0`**, dan **Surfer `0.7.0`** untuk lint statis dan verifikasi unit jalur data.
- **Determinate Nix** (pengelola paket di macOS/Linux/WSL2, bukan NixOS) dengan cache biner FOSSi (`https://nix-cache.fossi-foundation.org`), **LibreLane `v3.0.17`**, serta PDK **`sky130A`** (`sky130_fd_sc_hd`) dan **`ihp-sg13g2`**. Lihat [`librelane/README.md`](librelane/README.md) untuk perintah lengkap dan KLayout.

### Reproduksi verifikasi

Jalankan dari akar repositori dengan Python 3.10+, Icarus Verilog, Verilator, Make, dan kompilator C++. Vektor dan paket model yang tersimpan di repositori sudah cukup untuk seluruh regresi. Lihat [regenerasi fixture final](docs/spec.md#regenerasi-fixture-final) untuk melatih ulang dari rekaman mentah MIT-BIH.

```bash
verilator --lint-only -Wall --top-module ecg_cnn_core src/ecg_weights_pkg.sv src/ecg_mac.sv src/ecg_input_buf.sv src/ecg_conv_pool.sv src/ecg_fc_argmax.sv src/ecg_cnn_core.sv
python3 tb/verify.py
bash fpga/sim/demo.sh
```

Skrip regresi berjalan di direktori sementara. Skrip ini meregenerasi enam fixture, menjalankan lint, menguji inti pada kedua simulator, menguji wrapper pada Icarus, dan memastikan kegagalan yang disengaja mengembalikan status bukan nol. Baris `REJECT` menandakan kegagalan yang memang diharapkan. Stub hanya menguji protokol wrapper. Baris terakhir harus berbunyi `PASS: complete regression including intentional failures`.

Untuk demonstrasi interaktif, masukkan `0`, `15`, `16`, `17`, lalu `99` pada baris terpisah. Simulasi menggerakkan RTL asli dengan model PLL dan waktu debounce yang dipersingkat. Lihat [pemrograman papan](fpga/README.md#pemrograman-papan) untuk papan DE1-SoC fisik.

Jika Anda sudah membangun hasil lokal LibreLane 50 MHz (`sky_50mhz_v3` dan `ihp_50mhz_v2`, lihat [`librelane/README.md`](librelane/README.md)), verifikasi seluruh 12 kondisi signoff dan jalankan uji ekuivalensi netlist pasca-perutean 289 detak terhadap RTL:

```bash
python3 librelane/check_signoff.py librelane/runs/sky_50mhz_v3 librelane/runs/ihp_50mhz_v2
python3 librelane/verify_netlist.py librelane/runs/sky_50mhz_v3 librelane/runs/ihp_50mhz_v2
```

### Pengujian tambahan pada seluruh DS2

Laporan dan slide menggunakan regresi SystemVerilog 289 kasus. [Pengujian Verilator terpisah](docs/evidence/ds2_rtl.txt) juga mengalirkan seluruh 49.696 detak DS2 melalui inti yang sama tanpa jeda. Driver C++ menghitung tepi clock secara independen dan memeriksa keluaran 16-bit. Python membandingkan kedua skor dan kelas terhadap NumPy memakai parameter kuantisasi tersimpan, lalu membandingkan prediksi dengan anotasi.

Untuk mereproduksi pengujian ini di Linux, WSL, atau macOS, pasang [dependensi Python](tb/requirements.txt), sediakan [rekaman MIT-BIH v1.0.0](https://physionet.org/content/mitdb/1.0.0/), dan atur variabel `MITDB` ke direktorinya. Tahap pelatihan ulang tidak diperlukan.

```bash
python3 tb/verify_ds2.py --data "$MITDB"
```

---

## Anggota Tim & Tanggung Jawab

### 1. Firdaus Arif Ramadhani (`101032300131`)
**Peran Utama:** Penanggung Jawab Perancangan Fisik & Jalur Data Inti
- **Kepemilikan Teknis:** Modul jalur data inti di `src/` (`ecg_weights_pkg.sv`, `ecg_mac.sv`, `ecg_input_buf.sv`, `ecg_conv_pool.sv`, `ecg_fc_argmax.sv`), penutupan pewaktuan & fanout 50 MHz LibreLane (`librelane/closure.json`), verifikasi fisik Sky130a & IHP SG13G2 (`check_signoff.py`, `verify_netlist.py`), dan inspeksi GDSII KLayout.
- **Laporan & Presentasi:** Bab II (CMOS/PDK), Bab III (prioritas PPA), Bab V (jalur data & konfigurasi/penutupan LibreLane), Bab VI (signoff Yosys/OpenSTA/OpenROAD & perbandingan FPGA vs. ASIC), Lampiran B serta D–F; **Presentasi Blok 2 (Slide 6–10)** dan slide cadangan 21, 23–24.

### 2. Dio Al Iqbal Framoko (`101032400060`)
**Peran Utama:** Penanggung Jawab Verifikasi, Model Acuan & FSM
- **Kepemilikan Teknis:** Prapemrosesan dataset MIT-BIH dan model acuan Python INT8 *bit-exact* di `tb/golden/`, ekspor bobot ke `src/ecg_weights_pkg.sv`, FSM kendali dan integrasi tingkat atas (`src/ecg_cnn_core.sv`), testbench RTL otomatis (`tb/verify.py`, `tb/verify_ds2.py`), lint Verilator, dan gelombang `.vcd`.
- **Laporan & Presentasi:** Bab II (teori SystemVerilog/FSM & 1D-CNN INT8), Bab IV (diagram FSM, tabel transisi, model acuan), Bab VI (regresi RTL & akurasi DS2), Lampiran A, C, & F; **Presentasi Blok 1 (Slide 1–5)** dan slide cadangan 15–20, 25.

### 3. Mahesa Aria Sadiwa (`101032400233`)
**Peran Utama:** Penanggung Jawab Integrasi FPGA & Dokumentasi Sistem
- **Kepemilikan Teknis:** Spesifikasi sistem (`docs/spec.md`), wrapper Intel DE1-SoC (`fpga/de1_soc_wrapper.sv` berisi PLL, debouncer, pengendali 7-segmen, ROM 16 detak), kendala pin/pewaktuan, kompilasi Quartus Prime Lite (ringkasan sumber daya, Fmax, `.sof`), pengujian papan fisik & video demonstrasi 21 detik, serta diagram blok/hierarki sistem.
- **Laporan & Presentasi:** Bab I, Bab II (alur digital & arsitektur FPGA), Bab IV (diagram blok & tabel port terpisah Inti/Wrapper), Bab V (wrapper DE1-SoC), Bab VI (laporan sumber daya/Fmax FPGA & uji papan), Bab VII, Lampiran D–F; **Presentasi Blok 3 (Slide 11–14, termasuk video demo DE1-SoC)** dan slide cadangan 22.

---

## Ruang Lingkup Evaluasi

DS1 menyediakan 18 rekaman pelatihan dan 4 rekaman validasi. Seluruh 22 rekaman DS1 dipakai untuk kalibrasi. DS2 memuat 49.696 detak dari 22 rekaman uji. Rekaman 201 dan 202 berasal dari subjek yang sama di lintas partisi. Menghapus rekaman 202 pada analisis sensitivitas terpisah menyisakan 47.560 detak dengan akurasi 85,87% dan sensitivitas 54,36%.

Evaluasi awal menghasilkan 39.977 *true negative*, 4.274 *false positive*, 2.499 *false negative*, dan 2.946 *true positive*. Presisi (*positive predictive value*) bernilai 40,80% dan akurasi berimbang 72,22%. Prediksi konstan Normal akan mencapai akurasi 89,04% dengan sensitivitas nol. Prototipe ini mengklasifikasikan jendela sampel yang sudah disiapkan dan belum melalui validasi klinis.

[Regresi](tb/verify.py) memeriksa perilaku eksternal secara terpisah dari [hasil pelatihan](tb/golden/out/metrics.json). Hasil pelatihan mencakup kecocokan 99,57% antara prediksi *floating-point* dan INT8. [Tugas subsistem](tugas/README.md) memiliki implementasi Verilog-2001 dan metrik tersendiri.
