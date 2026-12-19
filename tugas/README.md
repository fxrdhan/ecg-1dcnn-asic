# Tugas Subsistem RTL-to-GDSII (Opsi A — 3 Anggota)

Folder ini berisi 3 subsistem fungsional standalone dari proyek **Akselerator 1D-CNN INT8 Klasifikasi Detak Jantung EKG** (`ACK3DAB3 — Aplikasi Sistem Digital`), sudah dikonversi ke **Verilog-2001 (IEEE 1364-2001)** murni dan sepenuhnya terpisah dari branch `feat/mahesa-t08-t09-fpga` maupun `main`.

Setiap subfolder bersifat **self-contained** (memiliki `src/`, `tb/`, `fpga/`, `librelane/`, `.gitignore`, dan `README.md`), sehingga bisa langsung di-push sebagai repo GitHub terpisah jika diminta per individu.

## Pembagian Modul

| Anggota | NIM | Subfolder / Modul | Fungsi Ringkas |
| :--- | :---: | :--- | :--- |
| Mahesa Aria Sadiwa | `101032400233` | `de1_soc_debounce/` | 2-FF synchronizer + debouncer tombol + pulsa 1 siklus |
| Firdaus Arif Ramadhani | `101032300131` | `ecg_conv_pool/` | Fused MaxPool1D comparator + register file `16×8-bit` |
| Dio Al Iqbal Framoko | `101032400060` | `ecg_input_buf/` | Buffer register sampel ECG `32×8-bit` (tanpa BRAM/SRAM) |

## Alur Pengerjaan Singkat (Ganti `<modul>` dengan nama modul)

1. **Simulasi Verilog-2001 (Icarus Verilog + GTKWave):**
   ```powershell
   cd tugas\<modul>\tb
   iverilog -g2001 -Wall -o tb_<modul>.vvp ..\src\<modul>.v tb_<modul>.v
   vvp tb_<modul>.vvp
   gtkwave tb_<modul>.vcd
   ```
2. **Sintesis & Timing FPGA (Intel Quartus Prime Lite 25.1):**
   Buka `tugas\<modul>\fpga\<modul>.qpf` di Quartus → **Compile Design**, atau via CLI:
   ```powershell
   cd tugas\<modul>\fpga
   D:\altera_lite\25.1std\quartus\bin64\quartus_sh.exe --flow compile <modul>
   ```
   Cek `output_files\<modul>.fit.summary` (ALM/register) dan `output_files\<modul>.sta.rpt` / `.sta.summary` (`Fmax`, setup/hold slack).
3. **RTL-to-GDSII (LibreLane — Sky130a):**
   ```bash
   # Opsi A: Via Nix (macOS/Linux/WSL2) — sama dengan setup tim (v3.0.17)
   nix develop ~/librelane --command librelane --pdk sky130A tugas/<modul>/librelane/config.json

   # Buka GDSII di KLayout (Nix)
   nix develop ~/librelane --command librelane --pdk sky130A --last-run --flow OpenInKLayout tugas/<modul>/librelane/config.json
   ```
   ```powershell
   # Opsi B: Via Docker Desktop (Windows PowerShell, setelah WSL2 & Docker Desktop aktif)
   # Jalankan dari root repo; simpan PDK di volume Docker agar cepat
   docker run --rm `
     -v "${PWD}\tugas\<modul>:/work" `
     -v "librelane-ciel:/ciel" `
     -e PDK_ROOT=/ciel `
     -w /work/librelane `
     ghcr.io/librelane/librelane:3.0.17 `
     librelane --pdk sky130A config.json
   ```
   Buka file `.gds` hasil akhir (`tugas\<modul>\librelane\runs\RUN_*\final\gds\<modul>.gds`) menggunakan KLayout Windows (`C:\Users\Mahesa\AppData\Roaming\KLayout\klayout_app.exe`).
4. **Checklist Pengumpulan:**
   - Ambil screenshot sendiri di setiap tahap dengan **nama masing-masing terlihat** (kode RTL, terminal `PASS`, waveform, Quartus Flow Summary + STA, log LibreLane DRC/LVS/STA, dan layout GDSII di KLayout).
   - Susun laporan lengkap dalam **PDF** dan simpan di repo GitHub (beserta kode project saja).
