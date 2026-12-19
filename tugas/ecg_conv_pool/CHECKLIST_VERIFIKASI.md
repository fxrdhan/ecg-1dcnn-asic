# Checklist Verifikasi & Pengumpulan Mandiri — `ecg_conv_pool`

Panduan singkat ini disusun untuk menjalankan ulang verifikasi, mengambil **screenshot asli dengan identitas sendiri**, menyusun laporan PDF, dan menyiapkan repo GitHub individu di **perangkat sendiri** (sesuai ketentuan soal: setiap screenshot wajib memuat nama mahasiswa sendiri).

Seluruh kode RTL, testbench, proyek Quartus, dan hasil signoff LibreLane sudah tersedia di folder `tugas/ecg_conv_pool/`.

---

## 1. Ambil Kode dari Repo Tim

```bash
git clone https://github.com/fxrdhan/ecg-1dcnn-asic.git
cd ecg-1dcnn-asic
git checkout feat/tugas-subsistem
cd tugas/ecg_conv_pool
```

*(Jika repo sudah ada di lokal: jalankan `git fetch origin && git checkout feat/tugas-subsistem && git pull`.)*

---

## 2. Jalankan Skrip Verifikasi

Skrip membaca **user & hostname OS asli**, path folder, serta waktu saat itu secara otomatis, dan meminta input nama/NIM opsional untuk header & title bar jendela terminal.

**Linux / macOS / WSL2 (Bash):**
```bash
bash ./scripts/verify.sh
```
Atau per tahap: `sim`, `quartus`, `librelane`.

**Windows (PowerShell):**
```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\verify.ps1
```
Atau per tahap: `-Step sim`, `-Step quartus`, `-Step librelane`.

*(Opsional)* Untuk menjalankan ulang verifikasi statis Verilator atau aliran LibreLane via Nix:
```bash
verilator --lint-only -Wall --top-module ecg_conv_pool src/ecg_conv_pool.v
nix develop ~/librelane --command librelane --pdk sky130A librelane/config.json
nix develop ~/librelane --command librelane --pdk sky130A --last-run --flow OpenInKLayout librelane/config.json
```

---

## 3. Daftar Screenshot Asli yang Perlu Diambil

Simpan seluruh screenshot di folder lokal `docs/images/` (jangan di-commit ke repo tim). Pastikan **nama dan/atau username OS sendiri** terlihat jelas pada setiap gambar.

| No | Nama File | Isi yang Ditampilkan | Cara Membuka / Tips Menampilkan Nama |
| :-: | :--- | :--- | :--- |
| 1 | `00_rtl_code.png` | Struktur folder `ecg_conv_pool` + kode `src/ecg_conv_pool.v` (header & port) | Buka di editor (`code . src/ecg_conv_pool.v`). Header baris 5 sudah memuat author; buka terminal bawah (`pwd` / `whoami`) jika ingin path/user ikut tampil. |
| 2 | `01_sim_pass.png` | Output `iverilog -g2001 -Wall` (exit 0) & `PASS: tb_ecg_conv_pool (99/99 checks, 0 errors)` | Jalankan `bash ./scripts/verify.sh sim` (atau `.\scripts\verify.ps1 -Step sim`). |
| 3 | `02_waveform.png` | Waveform penuh (`0–2163 ns`) menampilkan `dut` (`16×8`, *signed decimal*) & `dut_bounds` (`FC_IN_LEN=12`) | Dari folder `tb/`, jalankan `gtkwave tb_ecg_conv_pool.vcd ecg_conv_pool.gtkw` (lalu *Zoom Fit*) atau buka di `surfer tb_ecg_conv_pool.vcd`. Pastikan title bar memuat path user sendiri; tambahkan komentar sinyal berisi nama jika memakai GTKWave. |
| 4 | `03_quartus_summary.png` | `Compilation Report — Flow Summary` Quartus (`76 ALM`, `137 reg`, `38 pin`) | Buka `fpga/ecg_conv_pool.qpf` di Quartus Prime Lite 25.1 → **Processing → Compilation Report**. *(Jika tidak ada Quartus lokal di macOS/Linux, gunakan `fpga/reports/ecg_conv_pool.fit.summary` dan `verify.sh quartus`.)* |
| 5 | `04_quartus_sta.png` | Ringkasan `Fmax` (`64.17` / `65.58 MHz`) & 4-corner Setup/Hold/MPW | Jalankan `bash ./scripts/verify.sh quartus` (atau buka Timing Analyzer di Quartus). |
| 6 | `05_librelane_signoff.png` | `manufacturability.rpt`, metrik area/DRC/LVS/Antenna/power, & tabel STA 9 corner | Jalankan `bash ./scripts/verify.sh librelane` (atau tampilkan ringkasan dari run Nix terbaru). |
| 7 | `06_klayout_gds.png` | Layout `librelane/signoff_sky130a/ecg_conv_pool.gds` (tekan `*` untuk *Full Hierarchy*) | Buka di KLayout dengan `sky130A.lyp` (atau `--flow OpenInKLayout`). **Tips:** karena title bar bawaan KLayout hanya menampilkan nama file, screenshot KLayout berdampingan dengan terminal `verify` / catatan berisi nama & path sendiri. |

---

## 4. Catatan Opsional Optimasi DRV

Pada hasil `signoff_sky130a/` saat ini (`DIE_AREA = [0, 0, 140, 140]`), DRC, LVS, Antenna, Setup, dan Hold seluruhnya bersih (`0` violation di 9 corner), namun terdapat `3` *max-cap* (`max_ss_100C_1v60`) serta `154` (`nom_tt`) / `705` (`max_ss`) *max-slew*. Jika ingin menurunkannya menjadi `0`, perbesar `DIE_AREA` di `librelane/config.json` (misalnya `[0, 0, 170, 170]`) dan/atau ubah `SYNTH_STRATEGY` ke `"DELAY 4"`, lalu jalankan ulang LibreLane dan salin artefak barunya ke `signoff_sky130a/`.

---

## 5. Kerangka Laporan PDF (Tulis Sendiri)

Susun laporan menggunakan Word / Google Docs / LaTeX (cover resmi kampus + nama & NIM + gaya bahasa sendiri), lalu ekspor ke `docs/Laporan_ecg_conv_pool_<NIM>.pdf`:

- [ ] **Cover:** Judul tugas, subsistem `ecg_conv_pool`, logo kampus, nama & NIM, prodi/fakultas, tahun.
- [ ] **1. Pendahuluan:** Peran *fused* MaxPool1D `ecg_conv_pool` di `ecg_cnn_core` (`ST_CONV_POOL` → `ST_FC`, reduksi 7× FF untuk `POOL_SIZE = 7`: 128 vs 896 FF + 8 FF `pool_max_reg`), konversi ke Verilog-2001, dan link repo GitHub individu.
- [ ] **2. Modul RTL (`src/ecg_conv_pool.v`):** Tabel parameter (`FC_IN_LEN`, `DATA_W`, `ADDR_W`), daftar port (11 port, 38 bit), protokol pooling (`init`/`update`/`commit`, `POOL_SIZE = 1`, prioritas kontrol), penyesuaian ke Verilog-2001, dan `Gambar 1`.
- [ ] **3. Verifikasi Fungsional (`tb/tb_ecg_conv_pool.v`):** Penjelasan 2 instansi (`dut` `FC_IN_LEN=16`, `dut_bounds` `FC_IN_LEN=12`), tabel 10 skenario (`T1`–`T10`), hasil `99/99 PASS`, serta `Gambar 2` & `Gambar 3`.
- [ ] **4. Sintesis & Timing FPGA (Quartus):** Sumber daya (`fpga/reports/ecg_conv_pool.fit.summary` — catatan: 137 reg = 136 FF RTL + 1 duplikasi `pool_max_reg[1]~DUPLICATE`), `Fmax` & slack 4 corner (`ecg_conv_pool.sta.rpt`, `ecg_conv_pool.sta.summary`), serta `Gambar 4` & `Gambar 5`.
- [ ] **5. RTL-to-GDSII (LibreLane Sky130a):** Konfigurasi (`librelane/config.json`, `constraints.sdc`), sintesis & geometri (`yosys_stat.rpt`, `metrics.json`), signoff fisik (`manufacturability.rpt`, `netgen_lvs.rpt`, `magic_drc.rpt`), STA 9 corner + catatan DRV (`sta_postpnr_summary.rpt`), daya (`power_nom_tt.rpt`), serta `Gambar 6` & `Gambar 7`.
- [ ] **6. Kesimpulan:** Ringkasan hasil tahap 1–4.

---

## 6. Buat Repo GitHub Individu (Kode + PDF Saja)

Gunakan **akun GitHub sendiri** (`gh auth status` untuk memastikan akun aktif benar). Salin folder ini ke direktori sejajar repo tim agar `.git` tidak bertumpuk, dan sertakan **hanya kode bersih + laporan PDF** (tanpa `fpga/db/`, `fpga/output_files/`, `librelane/runs/`, `*.vvp`, `*.log`, maupun file `.docx`/`.html`/`.png` mentah).

**Linux / macOS / WSL2 (Bash, dari dalam `tugas/ecg_conv_pool`):**
```bash
DST="../../../ecg-conv-pool-rtl2gds"
mkdir -p "$DST/fpga/reports" "$DST/librelane" "$DST/docs"
cp .gitignore README.md "$DST/"
cp -r src tb "$DST/"
rm -f "$DST"/tb/*.vvp
cp fpga/ecg_conv_pool.{qpf,qsf,sdc} "$DST/fpga/"
cp -r fpga/reports/* "$DST/fpga/reports/"
cp librelane/{config.json,constraints.sdc} "$DST/librelane/"
cp -r librelane/signoff_sky130a "$DST/librelane/"
cp docs/Laporan_ecg_conv_pool_<NIM>.pdf "$DST/docs/"

cd "$DST"
git init -b main
git add -A
git status   # pastikan tidak ada folder db/, runs/, atau file .png/.html/.docx
git commit -m "feat: add standalone ecg_conv_pool Verilog-2001 subsystem and PDF report"
gh repo create ecg-conv-pool-rtl2gds --public --source . --remote origin --push
```

**Windows (PowerShell, dari dalam `tugas/ecg_conv_pool`):**
```powershell
$dst = "..\..\..\ecg-conv-pool-rtl2gds"
New-Item -ItemType Directory -Path "$dst\fpga\reports", "$dst\librelane", "$dst\docs" -Force | Out-Null
Copy-Item .gitignore, README.md $dst
Copy-Item -Recurse src, tb $dst
Remove-Item "$dst\tb\*.vvp" -ErrorAction SilentlyContinue
Copy-Item fpga\ecg_conv_pool.qpf, fpga\ecg_conv_pool.qsf, fpga\ecg_conv_pool.sdc "$dst\fpga"
Copy-Item -Recurse fpga\reports\* "$dst\fpga\reports"
Copy-Item librelane\config.json, librelane\constraints.sdc "$dst\librelane"
Copy-Item -Recurse librelane\signoff_sky130a "$dst\librelane"
Copy-Item docs\Laporan_ecg_conv_pool_<NIM>.pdf "$dst\docs"

cd $dst
git init -b main
git add -A
git status
git commit -m "feat: add standalone ecg_conv_pool Verilog-2001 subsystem and PDF report"
gh repo create ecg-conv-pool-rtl2gds --public --source . --remote origin --push
```

---

## 7. Pembersihan Setelah Selesai (di Repo Tim)

```bash
# Jika tb_ecg_conv_pool.vcd berubah hanya karena timestamp $date saat sim ulang:
git checkout -- tb/tb_ecg_conv_pool.vcd
```
