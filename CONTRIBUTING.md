# Panduan Kontribusi Tim (ACK3DAB3 — APSISDIG)

Panduan ini mengatur alur kerja kolaborasi antara **Firdaus**, **Dio**, dan **Mahesa** agar pengembangan *portable RTL core*, verifikasi, integrasi FPGA DE1-SoC, alur ASIC LibreLane, dan penyusunan laporan berjalan paralel tanpa konflik.

---

## 1. Alur Branch & Pull Request

- Branch **`main`** harus selalu dalam kondisi bersih (kode RTL lolos *lint*, tidak ada berkas sementara rusak).
- Kerjakan fitur atau tugas pada branch terpisah dengan pola nama:
  - `feat/<nama>-<topik>` — fitur atau modul baru (contoh: `feat/firdaus-datapath`, `feat/dio-golden-model`, `feat/mahesa-de1soc-wrapper`)
  - `fix/<nama>-<topik>` — perbaikan bug RTL, timing, atau *testbench*
  - `docs/<nama>-<topik>` — pembaruan spesifikasi, analisis log, atau dokumentasi
- Sebelum membuka *Pull Request* ke `main`, selalu tarik pembaruan terbaru dari `main` (`git pull --rebase origin main`) agar konflik minimal.
- Gunakan pesan commit yang jelas dengan awalan standar: `feat:`, `fix:`, `test:`, `docs:`, `refactor:`, atau `chore:`.

---

## 2. Aturan Keras Kode RTL (`src/`)

Seluruh berkas di dalam folder `src/` harus berjalan identik pada **Intel Quartus Prime Lite (DE1-SoC)** maupun **LibreLane (Sky130a)**:

1. **Bebas *Vendor Primitive* & Memori Khusus:** dilarang keras memasukkan Intel PLL, Block RAM (`altsyncram`), SRAM macro, pemetaan pin FPGA, *debouncer*, atau *driver* 7-segment di dalam `src/`. Seluruh kode khusus board DE1-SoC wajib ditempatkan di `fpga/`.
2. **Gaya SystemVerilog *Synthesizable*:**
   - Gunakan `always_ff @(posedge clk or negedge rst_n)` dengan *non-blocking assignment* (`<=`) khusus untuk logika sekuensial.
   - Gunakan `always_comb` dengan *blocking assignment* (`=`) khusus untuk logika kombinasional, dengan nilai *default* lengkap agar **nol *inferred latch***.
   - Definisikan seluruh state FSM menggunakan `typedef enum logic [...]` (minimal 4 state; rancangan kita 6 state).
3. **Wajib Lolos Lint Sebelum *Merge*:** setiap perubahan pada `src/` harus bersih tanpa *error* maupun *warning* krusial pada pemeriksaan:
   ```bash
   verilator --lint-only -Wall src/*.sv
   ```

---

## 3. Kepemilikan Folder & Kontrak Antarmuka

| Area / Folder | PIC Utama | Catatan Koordinasi |
| --- | --- | --- |
| `src/` (Datapath: MAC, Conv-Pool, FC, Argmax) | **Firdaus** | Menggunakan parameter dan konstanta dari `src/ecg_weights_pkg.sv` |
| `src/` (Control FSM & Top-Level `ecg_cnn_core.sv`) | **Dio** | Menggerakkan sinyal kontrol datapath sesuai kontrak antarmuka |
| `tb/` (Golden Model Python MIT-BIH, TB, `.vcd`) | **Dio** | Skrip Python mengekspor `src/ecg_weights_pkg.sv`, vektor uji, dan 16 sampel ROM |
| `fpga/` (Wrapper DE1-SoC, `.qsf`, `.sdc`, `.sof`, video) | **Mahesa** | Menginstansiasi `ecg_cnn_core` tanpa mengubah berkas di `src/` |
| `librelane/` (`config.json`, signoff Sky130, KLayout) | **Firdaus** | Menjalankan alur LibreLane memakai berkas `src/` yang persis sama |
| `docs/` (`spec.md`, analisis log, `references.bib`, gambar) | **Semua Tim** | Mahesa memimpin `spec.md`, Firdaus memimpin analisis log & perbandingan |

Jika ada perubahan pada **parameter arsitektur** (`INPUT_LEN`, jumlah filter, panjang kernel, skema *bit-shift*) atau **port top-level `ecg_cnn_core.sv`**, wajib disepakati dulu di grup tim lalu diperbarui pada `docs/spec.md` dan dokumen `D04` di Notion.

---

## 4. Dokumentasi Progress, Tangkapan Layar, & Sitasi Zotero

- **Log Progress Notion:** setiap menyelesaikan satu tahapan atau eksperimen teknis (simulasi, sintesis Quartus, run LibreLane, atau perbaikan bug), catat satu entri baru pada database **Log Progress Harian dan Eksperimen** di [Notion Project Hub](https://app.notion.com/p/42ef9660f77681249179c028b90f8f2c) lengkap dengan perintah, metrik terukur, tangkapan layar eksekusi, dan hash commit GitHub.
- **Arsip Tangkapan Layar & Grafik:** simpan gambar pendukung laporan (waveform Surfer, grafik Golden Model, laporan Quartus, layout KLayout) di `docs/images/` dengan penamaan rapi `t<nomor>_<urutan>_<deskripsi>.png`.
- **Sitasi Laporan Google Docs (Zotero IEEE):** seluruh sitasi dalam teks dan Daftar Pustaka pada laporan akhir wajib dikelola otomatis memakai **Zotero (Citation Style: IEEE)** dari berkas [`docs/references.bib`](docs/references.bib). Jangan mengetik nomor `[1]` atau menyusun Daftar Pustaka secara manual.

---

## 5. Kebersihan Repositori Publik

Karena repositori ini bersifat **publik**, jangan pernah meng-commit:
- Kredensial, token API, kunci SSH, konfigurasi jaringan pribadi, atau file `.env`.
- Berkas kompilasi sementara yang besar (folder `db/`, `incremental_db/`, `output_files/` mentah Quartus, atau seluruh folder run LibreLane gagal). Pastikan pola berkas sementara tercatat di `.gitignore`.
