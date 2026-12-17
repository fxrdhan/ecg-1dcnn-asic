# Checklist Verifikasi & Pengumpulan Mandiri — `ecg_input_buf`

Panduan singkat ini disusun untuk menjalankan ulang verifikasi, mengambil **screenshot asli dengan identitas sendiri**, menyusun laporan PDF, dan menyiapkan repo GitHub individu di **perangkat sendiri** (sesuai ketentuan soal: setiap screenshot wajib memuat nama mahasiswa sendiri).

Seluruh kode RTL, testbench, proyek Quartus, dan hasil signoff LibreLane sudah tersedia di folder `tugas/ecg_input_buf/`.

---

## 1. Ambil Kode dari Repo Tim

```bash
git clone https://github.com/fxrdhan/ecg-1dcnn-asic.git
cd ecg-1dcnn-asic
git checkout feat/tugas-subsistem
cd tugas/ecg_input_buf
```

*(Jika repo sudah ada di lokal: jalankan `git fetch origin && git checkout feat/tugas-subsistem && git pull`.)*

---

## 2. Jalankan Skrip Verifikasi

Skrip membaca **user & hostname OS asli**, path folder, serta waktu saat itu secara otomatis, dan meminta input nama/NIM untuk header & title bar jendela terminal.

**Windows (PowerShell):**
```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\verify.ps1
```
Atau per tahap:
```powershell
.\scripts\verify.ps1 -Step sim
.\scripts\verify.ps1 -Step quartus
.\scripts\verify.ps1 -Step librelane
.\scripts\verify.ps1 -Step docker      # opsional jika Docker Desktop aktif
```

**Linux / macOS / WSL2 (Bash):**
```bash
bash ./scripts/verify.sh
```
Atau per tahap: `sim`, `quartus`, `librelane`, `docker`.

*(Catatan: jika belum punya Icarus Verilog native, gunakan `-Step docker` / `docker` — image berbasis `ghcr.io/librelane/librelane:3.0.17` sudah menyertakan `iverilog`, `vvp`, `verilator`, dan `librelane`.)*

---

## 3. Daftar Screenshot Asli yang Perlu Diambil

Simpan seluruh screenshot di folder lokal `docs/images/` (jangan di-commit ke repo tim). Pastikan **nama dan/atau username OS sendiri** terlihat jelas pada setiap gambar.

| No | Nama File | Isi yang Ditampilkan | Cara Membuka / Tips Menampilkan Nama |
| :-: | :--- | :--- | :--- |
| 1 | `00_rtl_code.png` | Struktur folder `ecg_input_buf` + kode `src/ecg_input_buf.v` (baris header & port) | Buka di VS Code (`code . src/ecg_input_buf.v`). Header baris 5 sudah memuat author; buka terminal bawah (`pwd` / `whoami`) jika ingin path/user ikut tampil. |
| 2 | `01_sim_pass.png` | Output `iverilog -g2001 -Wall` (exit 0) & `PASS: tb_ecg_input_buf (228/228 checks, 0 errors)` | Jalankan `verify.ps1 -Step sim` (atau `verify.sh sim`). |
| 3 | `02_gtkwave_waveform.png` | Waveform penuh (`0–2992 ns`) menampilkan `dut` (`32×8`) & `dut_bounds` (`INPUT_LEN=20`) | Dari folder `tb/`, jalankan `gtkwave tb_ecg_input_buf.vcd ecg_input_buf.gtkw` (preset sinyal sudah otomatis dimuat), lalu tekan `Ctrl+Alt+F` / *Zoom Fit*. Pastikan title bar memuat path user sendiri; tambahkan komentar sinyal berisi nama (*Insert Comment*) jika perlu. |
| 4 | `03_quartus_summary.png` | `Compilation Report — Flow Summary` Quartus (`148 ALM`, `256 reg`, `30 pin`) | Buka `fpga/ecg_input_buf.qpf` di Quartus Prime Lite 25.1 → **Processing → Compilation Report**. *(Jika ingin compile ulang: `cd fpga && quartus_sh --flow compile ecg_input_buf`.)* |
| 5 | `04_quartus_sta.png` | Ringkasan `Fmax` (`63.7` / `65.77 MHz`) & 4-corner Setup/Hold/MPW | Jalankan `verify.ps1 -Step quartus` (atau buka Timing Analyzer di Quartus). |
| 6 | `05_librelane_signoff.png` | `manufacturability.rpt`, metrik area/DRC/LVS/Antenna/power, & tabel STA 9 corner | Jalankan `verify.ps1 -Step librelane` (atau jalankan ulang LibreLane via `docker compose run --rm librelane` / Nix). |
| 7 | `06_klayout_gds.png` | Layout `librelane/signoff_sky130a/ecg_input_buf.gds` (tekan `*` untuk *Full Hierarchy*) | Buka di KLayout dengan `sky130A.lyp`. **Tips:** karena title bar bawaan KLayout hanya menampilkan nama file, screenshot KLayout berdampingan dengan terminal `verify` / Notepad berisi nama & path sendiri. |
| 8 | `07_docker_verify.png` *(opsional)* | Output `docker compose run --rm lint` & `sim` | Jalankan `verify.ps1 -Step docker`. |

---

## 4. Kerangka Laporan PDF (Tulis Sendiri)

Susun laporan menggunakan Word / Google Docs (cover resmi kampus + nama & NIM + gaya bahasa sendiri), lalu ekspor ke `docs/Laporan_ecg_input_buf_<NIM>.pdf`:

- [ ] **Cover:** Judul tugas, subsistem `ecg_input_buf`, logo kampus, nama & NIM, prodi/fakultas, tahun.
- [ ] **1. Pendahuluan:** Peran `ecg_input_buf` di `ecg_cnn_core` (`ST_LOAD` → `ST_CONV_POOL`, `32×8` INT8 tanpa BRAM/SRAM), alasan konversi ke Verilog-2001, dan link repo GitHub individu.
- [ ] **2. Modul RTL (`src/ecg_input_buf.v`):** Tabel parameter (`INPUT_LEN`, `DATA_W`, `ADDR_W`), daftar port (30 bit), penyesuaian dari SystemVerilog ke Verilog-2001 (tanpa `$clog2`, `assign rd_data`, `localparam INPUT_LEN_U`), dan `Gambar 1`.
- [ ] **3. Verifikasi Fungsional (`tb/tb_ecg_input_buf.v`):** Penjelasan 2 instansi (`dut` `INPUT_LEN=32`, `dut_bounds` `INPUT_LEN=20`), tabel 8 skenario (`T1`–`T8`), hasil `228/228 PASS`, serta `Gambar 2` & `Gambar 3`.
- [ ] **4. Sintesis & Timing FPGA (Quartus):** Sumber daya (`fpga/reports/ecg_input_buf.fit.summary`), `Fmax` & slack 4 corner (`ecg_input_buf.sta.rpt`, `ecg_input_buf.sta.summary`), serta `Gambar 4` & `Gambar 5`.
- [ ] **5. RTL-to-GDSII (LibreLane Sky130a):** Konfigurasi (`librelane/config.json`, `constraints.sdc`), sintesis & geometri (`yosys_stat.rpt`, `metrics.json`), signoff fisik (`manufacturability.rpt`, `netgen_lvs.rpt`, `magic_drc.rpt`), STA 9 corner (`sta_postpnr_summary.rpt`), daya (`power_nom_tt.rpt`), serta `Gambar 6` & `Gambar 7`.
- [ ] **6. Kesimpulan:** Ringkasan hasil tahap 1–4.

---

## 5. Buat Repo GitHub Individu (Kode + PDF Saja)

Gunakan **akun GitHub sendiri** (`gh auth status` untuk memastikan akun aktif benar). Salin folder ini ke direktori sejajar repo tim agar `.git` tidak bertumpuk, dan sertakan **hanya kode bersih + laporan PDF** (tanpa `fpga/db/`, `fpga/output_files/`, `librelane/runs/`, `*.vvp`, `*.log`, maupun file `.docx`/`.html`/`.png` mentah).

**Windows (PowerShell, dari dalam `tugas/ecg_input_buf`):**
```powershell
$dst = "..\..\..\ecg-input-buf-rtl2gds"
New-Item -ItemType Directory -Path $dst -Force | Out-Null
Copy-Item .gitignore, .dockerignore, Dockerfile, docker-compose.yml, README.md $dst
Copy-Item -Recurse src, tb $dst
New-Item -ItemType Directory -Path "$dst\fpga\reports", "$dst\librelane", "$dst\docs" -Force | Out-Null
Copy-Item fpga\ecg_input_buf.qpf, fpga\ecg_input_buf.qsf, fpga\ecg_input_buf.sdc "$dst\fpga"
Copy-Item -Recurse fpga\reports\* "$dst\fpga\reports"
Copy-Item librelane\config.json, librelane\constraints.sdc "$dst\librelane"
Copy-Item -Recurse librelane\signoff_sky130a "$dst\librelane"
Copy-Item docs\Laporan_ecg_input_buf_<NIM>.pdf "$dst\docs"
Remove-Item "$dst\tb\*.vvp" -ErrorAction SilentlyContinue

cd $dst
git init -b main
git add -A
git status   # pastikan tidak ada folder db/, runs/, atau file .png/.html/.docx
git commit -m "feat: add standalone ecg_input_buf Verilog-2001 subsystem and PDF report"
gh repo create ecg-input-buf-rtl2gds --public --source . --remote origin --push
```

**Linux / macOS / WSL2 (Bash, dari dalam `tugas/ecg_input_buf`):**
```bash
DST="../../../ecg-input-buf-rtl2gds"
mkdir -p "$DST/fpga/reports" "$DST/librelane" "$DST/docs"
cp .gitignore .dockerignore Dockerfile docker-compose.yml README.md "$DST/"
cp -r src tb "$DST/"
rm -f "$DST"/tb/*.vvp
cp fpga/ecg_input_buf.{qpf,qsf,sdc} "$DST/fpga/"
cp -r fpga/reports/* "$DST/fpga/reports/"
cp librelane/{config.json,constraints.sdc} "$DST/librelane/"
cp -r librelane/signoff_sky130a "$DST/librelane/"
cp docs/Laporan_ecg_input_buf_<NIM>.pdf "$DST/docs/"

cd "$DST"
git init -b main
git add -A
git status
git commit -m "feat: add standalone ecg_input_buf Verilog-2001 subsystem and PDF report"
gh repo create ecg-input-buf-rtl2gds --public --source . --remote origin --push
```

---

## 6. Pembersihan Setelah Selesai (di Repo Tim)

```powershell
# Jika sempat menjalankan docker compose (tanpa -v agar cache PDK tetap aman):
docker compose down

# Jika tb_ecg_input_buf.vcd berubah hanya karena timestamp $date saat sim ulang:
git checkout -- tb/tb_ecg_input_buf.vcd
```
