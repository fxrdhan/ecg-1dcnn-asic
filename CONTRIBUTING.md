# Panduan Kontribusi Tim (Aplikasi Sistem Digital)

Panduan ini mengatur alur kerja kolaborasi **Firdaus**, **Dio**, dan **Mahesa** agar pengembangan RTL portabel, verifikasi, integrasi FPGA Intel DE1-SoC, perancangan fisik ASIC LibreLane, dan penulisan laporan dapat berjalan paralel tanpa konflik *merge*.

---

## 1. Alur Branch & Pull Request

- Jaga branch **`main`** selalu bersih (seluruh RTL lulus lint dan simulasi; tanpa berkas sementara yang rusak).
- Selalu kerjakan perubahan pada branch khusus dengan konvensi penamaan berikut:
  - `feat/<nama>-<topik>` — modul atau fitur baru (mis. `feat/firdaus-datapath`, `feat/dio-golden-model`, `feat/mahesa-de1soc-wrapper`)
  - `fix/<nama>-<topik>` — perbaikan bug RTL, pewaktuan, atau testbench
  - `docs/<nama>-<topik>` — spesifikasi, analisis log, atau pembaruan dokumentasi
- Lakukan rebase ke `main` terbaru (`git pull --rebase origin main`) sebelum membuka Pull Request untuk meminimalkan konflik.
- Gunakan awalan *Conventional Commit* yang jelas: `feat:`, `fix:`, `test:`, `docs:`, `refactor:`, atau `chore:`.

---

## 2. Aturan Ketat RTL (`src/`)

Setiap berkas di `src/` harus terkompilasi dan tersintesis secara identik pada **Intel Quartus Prime Lite (DE1-SoC)** dan **LibreLane / Yosys-slang (Sky130a & IHP SG13G2)**:

1. **Nol Primitif Vendor atau Makro Memori:** Dilarang menempatkan Intel PLL, Block RAM (`altsyncram`), makro SRAM, pemetaan pin FPGA, debouncer, atau pengendali 7-segmen di dalam `src/`. Seluruh logika papan DE1-SoC ditempatkan ketat di `fpga/`.
2. **Gaya SystemVerilog yang Dapat Disintesis:**
   - Gunakan `always_ff @(posedge clk or negedge rst_n)` dengan penugasan non-blocking (`<=`) khusus untuk logika sekuensial.
   - Gunakan `always_comb` dengan penugasan blocking (`=`) khusus untuk logika kombinasional, lengkap dengan nilai bawaan agar **nol inferred latch**.
   - Definisikan keadaan FSM memakai `typedef enum logic [...]` (`ecg_weights_pkg::ecg_state_t`, 6 keadaan).
3. **Lint & Simulasi Wajib Sebelum Merge:** Setiap perubahan di `src/` harus lulus lint statis tanpa galat maupun peringatan kritis:
   ```bash
   # Lint modul jalur data mandiri
   for m in ecg_mac ecg_input_buf ecg_conv_pool ecg_fc_argmax; do
     verilator --lint-only -Wall --top-module "$m" "src/${m}.sv"
   done

   # Lint inti lengkap & regresi
   verilator --lint-only -Wall --top-module ecg_cnn_core src/ecg_weights_pkg.sv src/ecg_mac.sv src/ecg_input_buf.sv src/ecg_conv_pool.sv src/ecg_fc_argmax.sv src/ecg_cnn_core.sv
   python3 tb/verify.py
   ```

---

## 3. Kepemilikan Folder & Kontrak Antarmuka

Seluruh parameter bersama dan kontrak port tingkat atas dikunci di [`docs/spec.md`](docs/spec.md).

| Area / Direktori | Penanggung Jawab Utama | Kontrak Koordinasi |
| :--- | :--- | :--- |
| `src/` (Jalur data: MAC, Conv-Pool, FC, Argmax) | **Firdaus** | Menggunakan parameter dan bobot konstanta dari `src/ecg_weights_pkg.sv` |
| `src/` (FSM Kendali & Tingkat Atas `ecg_cnn_core.sv`) | **Dio** | Mengendalikan port jalur data sesuai `docs/spec.md`; mengikat `CONV_MULT`/`CONV_SHIFT` langsung untuk *constant folding* |
| `tb/` (Model Acuan Python INT8, TB, `.vcd`) | **Dio** | Mengekspor bobot terlatih ke `src/ecg_weights_pkg.sv`, vektor verifikasi ke `tb/`, dan 16 detak uji untuk ROM FPGA |
| `fpga/` (Wrapper DE1-SoC, `.qsf`, `.sdc`, `.sof`, video) | **Mahesa** | Menginstansiasi `ecg_cnn_core` langsung tanpa memodifikasi berkas apa pun di `src/` |
| `librelane/` (`config.json`, `closure.json`, signoff ASIC, KLayout) | **Firdaus** | Menjalankan LibreLane pada enam berkas `src/` yang persis sama tanpa modifikasi |
| `docs/` (`spec.md`, analisis log, `references.bib`, gambar) | **Seluruh Anggota** | Mahesa memimpin spesifikasi/diagram; Firdaus memimpin analisis log ASIC & perbandingan FPGA vs. ASIC |

Setiap perubahan parameter arsitektur (`INPUT_LEN`, jumlah filter, ukuran kernel, pergeseran kuantisasi) atau 12 port tingkat atas `ecg_cnn_core.sv` wajib disepakati tim terlebih dahulu dan diperbarui pada [`docs/spec.md`](docs/spec.md).

---

## 4. Pencatatan Progres, Tangkapan Layar & Sitasi Zotero

- **Log Progres Notion:** Setelah menyelesaikan setiap tonggak atau eksperimen (simulasi, kompilasi Quartus, run LibreLane, atau perbaikan bug), tambahkan entri ke basis data **Daily Progress Log** di ruang kerja tim lengkap dengan perintah persis, metrik terukur, tangkapan layar eksekusi, dan tautan commit/PR GitHub.
- **Arsip Gambar:** Simpan gambar dan tangkapan layar laporan (gelombang Surfer, plot model acuan, laporan Quartus, GDSII KLayout) di bawah `docs/images/` memakai pola penamaan `t<tugas>_<urutan>_<deskripsi>.png`.
- **Sitasi Google Docs (Zotero IEEE):** Seluruh sitasi teks dan Daftar Pustaka akhir dikelola otomatis melalui **Zotero (gaya IEEE)** yang diimpor dari [`docs/references.bib`](docs/references.bib). Jangan mengetik nomor sitasi `[1]` atau daftar referensi statis secara manual.

---

## 5. Kebersihan Repositori Publik

Karena repositori ini bersifat **publik**, jangan pernah melakukan commit atas:
- Kunci API, token OAuth, kunci SSH, konfigurasi jaringan/host pribadi, atau berkas `.env`.
- Folder build sementara berukuran besar (`db/`, `incremental_db/`, berkas scratch Quartus mentah, folder run `tmp/` LibreLane, atau `.venv/` Python). Pastikan seluruh pola sementara tetap dikecualikan di `.gitignore`.
