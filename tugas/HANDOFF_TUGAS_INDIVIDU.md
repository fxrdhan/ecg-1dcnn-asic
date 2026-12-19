# Handoff — Tugas Individu RTL-to-GDSII (Aplikasi Sistem Digital)

Dokumen ini merangkum seluruh konteks, keputusan, hasil terverifikasi, lingkungan lokal, artefak, dan sisa langkah untuk **tugas individu subsistem RTL-to-GDSII** yang terhubung dengan proyek tugas besar **Low-Power INT8 1D-CNN Hardware Accelerator for ECG Heartbeat Classification** (`Aplikasi Sistem Digital`, S1 Teknik Komputer, Telkom University).

- **Tanggal handoff:** 17 Desember 2026 (WIB)
- **Host pengerjaan:** `Mahesa@LAPTOP-QJ419RK9` (Windows 11 Home Single Language `10.0.26300`)
- **Workspace lokal:** `c:\Users\Mahesa\apsisdig\ecg-1dcnn-asic`

---

## 1. Ringkasan Persyaratan Tugas (dari Instruksi Dosen)

1. **Penyusunan Modul RTL (`<nama_modul>.v`):** Implementasikan **satu subsistem fungsional** dari tugas besar menggunakan **Verilog-2001** (IEEE 1364-2001) yang sepenuhnya *synthesizable*. Terapkan standar sinyal `clk`, `rst_n` (atau `rst`), dan konvensi port yang konsisten dengan rancangan sistem utama.
2. **Verifikasi Fungsional (`tb_<nama_modul>.v`):** Rancang *self-checking testbench* untuk memvalidasi operasi dasar dan kondisi batas (*edge cases*) hingga seluruh skenario berstatus `PASS`.
3. **Sintesis & Timing FPGA:** Kompilasi modul pada perangkat lunak FPGA (mis. Intel Quartus), catat kebutuhan sumber daya logika (*Logic Elements*/LUT/ALM, register) serta frekuensi kerja maksimum (`Fmax`) dari laporan STA.
4. **Aliran Fisik RTL-to-GDSII:** Jalankan **kode RTL yang sama** melalui OpenLane / LibreLane hingga menghasilkan berkas `.gds` yang bersih dari pelanggaran DRC/LVS dan memenuhi batasan timing pada periode clock yang ditentukan.

**Ketentuan pengumpulan:**
- Laporan lengkap dengan **screenshot dan keterangannya** — **wajib ada nama masing-masing di setiap screenshot** untuk mencegah kecurangan.
- Lampirkan **link GitHub** berisi **kode project saja dan laporan dalam PDF**.

---

## 2. Status Git & Pull Request

- **Repositori tim:** `https://github.com/fxrdhan/ecg-1dcnn-asic`
- **Branch lokal aktif:** `feat/tugas-subsistem` (tracking `origin/feat/tugas-subsistem`, sudah di-rebase ke `origin/main` `817c137`)
- **Commit di `feat/tugas-subsistem`:** `9d20810` — `feat(tugas): add standalone Verilog-2001 subsystems and FPGA/ASIC signoff` (**73 file**, seluruhnya di dalam `tugas/`, tidak menyentuh file lain di `main`)
- **Pull Request (OPEN):** `https://github.com/fxrdhan/ecg-1dcnn-asic/pull/13` (`main ← feat/tugas-subsistem`)
- **Status `origin/main` (`817c137`):** Sudah memuat PR #11 (`845ca43`, `feat/mahesa-t08-t09-fpga`) dan PR #12 (`817c137`, `feat/firdaus-t13-ihp-and-t12-slides`).
- **GitHub CLI (`gh`):** Login aktif sebagai `mahesaariasadiwaa`.
- **File lokal *untracked* (sengaja tidak masuk PR #13):**
  - `tugas/*/docs/` (laporan PDF/DOCX/HTML dan screenshot PNG individu — tetap lokal di masing-masing perangkat, tidak pernah ikut ter-push ke riwayat remote).

---

## 3. Pembagian Subsistem & Keputusan Desain

### 3.1 Audit 11 File RTL di Repo Tubes
- **5 subsistem standalone ideal** (`clk`/`rst_n`, 0 dependensi, pure RTL): `ecg_mac.sv`, `ecg_conv_pool.sv`, `ecg_fc_argmax.sv`, `ecg_input_buf.sv`, `de1_soc_debounce.sv`.
- **2 opsional / bersyarat:** `ecg_cnn_core.sv` (6 file total; di signoff Sky130a full core lama, 3 corner `ss_100C_1v60` masih setup violation, worst `max_ss` WNS `-1.9607 ns`, 140 setup vio) dan `ecg_demo_rom.sv` (tanpa `rst_n`, bergantung pada `$readmemh`/`$readmemb`).
- **4 tidak cocok:** `ecg_weights_pkg.sv`, `de1_soc_seg7_pkg.sv` (hanya `package` konstanta/fungsi), `de1_soc_pll.sv`, `de1_soc_wrapper.sv` (terikat vendor primitive `altera_pll` & I/O DE1-SoC).

### 3.2 Mapping yang Dipilih (Opsi A — 3 Termudah)

| Anggota | NIM | Modul | File Asal Tubes | Alasan |
| :--- | :---: | :--- | :--- | :--- |
| **Mahesa Aria Sadiwa** | `101032400233` | `de1_soc_debounce` | `fpga/de1_soc_debounce.sv` | Sudah ditulis sendiri, paling ringkas (24 FF, 5 bit port), *edge case* bounce/glitch jelas. |
| **Firdaus Arif Ramadhani** | `101032300131` | `ecg_conv_pool` | `src/ecg_conv_pool.sv` | Author asli, logika dangkal, port ringkas (38 bit), cerita optimasi FF 7× kuat. |
| **Dio Al Iqbal Framoko** | `101032400060` | `ecg_input_buf` | `src/ecg_input_buf.sv` | Paling simpel (32×8 register file, 30 bit port), terhubung langsung ke state `ST_LOAD` di FSM buatannya. |

*Catatan cadangan:* Jika dosen mewajibkan 3-3nya blok inti CNN di `src/`, ganti `de1_soc_debounce` dengan `ecg_fc_argmax.sv` (Opsi B: Mahesa `ecg_input_buf`, Firdaus `ecg_conv_pool`, Dio `ecg_fc_argmax`; catatan: `ecg_fc_argmax` punya 135 bit port sehingga rawan *pin-limited* jika `DIE_AREA` terlalu kecil). `ecg_mac.sv` tidak dipilih karena saat standalone multiplier `32×16` tidak ter-constant-fold dan port-nya 116 bit.

### 3.3 Penyesuaian ke Verilog-2001 (IEEE 1364-2001)
- Seluruh `logic` → `wire`/`reg`, `always_ff` → `always @(posedge clk or negedge rst_n)`, `always_comb` → `always @(*)`, `'0` → `{W{1'b0}}`, `i++` → `i = i + 1`, `integer i;` di scope modul.
- `de1_soc_debounce.v`: fungsi konstan `clog2` menggantikan `$clog2` (karena `$clog2` baru ada di Verilog-2005); `localparam [CNT_W-1:0] STABLE_MAX` dan `CNT_ONE` menggantikan *cast* `CNT_W'(...)`; **inline power-up initializer** (`= 2'b00`, `= 1'b0`, `= '0`) dihapus agar bersih untuk ASIC (semua FF di-reset oleh `rst_n`).
- `ecg_conv_pool.v` & `ecg_input_buf.v`: `ADDR_W` diberi default literal integer (`4` dan `5`) pada header `#(...)` karena Verilog-2001 tidak mengizinkan pemanggilan fungsi body modul sebelum dideklarasikan; baca kombinasional memakai `assign rd_data = ...` (menghindari bug sensitivitas `@(*)` pada *unpacked array* di Icarus Verilog `-g2001`).
- **Bug testbench yang sudah diperbaiki:** Pada run awal, `tb_ecg_conv_pool.v` gagal `T7_overwrite` karena strobe `pool_commit` masih aktif ketika sweep baca `16 ns` (`check_all_mem`) melewati posedge clock berikutnya (`CLK_PERIOD = 20 ns`). Sudah diperbaiki dengan men-deassert semua strobe pada `@(negedge clk)` di awal `check_all_mem`.

---

## 4. Hasil Terverifikasi (Tahap 1–4)

Target clock seragam di semua modul dan flow: **`50.0 MHz` (`20.0 ns`)**.

### 4.1 Simulasi & FPGA (Quartus Prime Lite `25.1std.0`, Cyclone V `5CSEMA5F31C6`)

| Modul | `iverilog -g2001 -Wall` + `vvp` | ALMs / 32.070 | Registers | Pins | `Fmax` Slow 85°C / 0°C | Worst Setup / Hold Slack | Error / Warn |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| `de1_soc_debounce` | `PASS 119/119` (0 warn) | `18` (`<1%`) | `25` | `5` | `92.6` / `93.82 MHz` | `+9.201` / `+0.190 ns` | `0 / 6` |
| `ecg_conv_pool` | `PASS 99/99` (0 warn) | `76` (`<1%`) | `137` | `38` | `64.17` / `65.58 MHz` | `+4.417` / `+0.041 ns` | `0 / 6` |
| `ecg_input_buf` | `PASS 228/228` (0 warn) | `148` (`<1%`) | `256` | `30` | `63.7` / `65.77 MHz` | `+4.302` / `+0.483 ns` | `0 / 6` |

- Ketiga modul: `0` DSP, `0` RAM block, `0` PLL, `0` negative slack di semua 4 corner PVT (`TNS = 0.000 ns`).
- 6 warning pada `de1_soc_debounce` adalah warning standar standalone (pin belum di-assign ke lokasi fisik, lisensi LogicLock, dan pemotongan literal `32→20` bit pada `localparam STABLE_MAX = 999999`).

### 4.2 ASIC RTL-to-GDSII (LibreLane `v3.0.17`, `sky130A` / `sky130_fd_sc_hd`, 80/80 stage)

| Modul | Die (`µm`) / Core (`µm²`) / Util | Std Cells (FF) | DRC (DRT/Magic/KL) | LVS / Ant | Setup WNS (`nom_tt` / `max_ss`) | Hold WNS (`min_ff`) | Max Cap / Max Slew | Power (`nom_tt` / worst) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| `de1_soc_debounce` | `100×100` / `6,761.48` / `25.89%` | `220` (`24`) | `0 / 0 / 0` | `0 / 0` | `+14.419` / `+13.268 ns` | `+0.102 ns` | `0` / `0` (`tt`/`ff`), `11` (`ss`) | `0.1184` / `0.1383 mW` |
| `ecg_conv_pool` | `140×140` / `15,064.4` / `71.40%` | `1,395` (`136`) | `0 / 0 / 0` | `0 / 0` | `+8.475` / `+5.062 ns` | `+0.394 ns` | `3` (`max_ss`) / `154` (`nom_tt`), `705` (`max_ss`) | `0.5727` / `0.6749 mW` |
| `ecg_input_buf` | `189.04×199.76` / `31,392.6` / `64.56%` | `2,646` (`256`) | `0 / 0 / 0` | `0 / 0` | `+6.886` / `+1.614 ns` | `+0.392 ns` | `0` / `0` (`tt`/`ff`), `645` (`ss`) | `1.0419` / `1.2285 mW` |

- **Setup & Hold:** `0` violation di **seluruh 9 corner PVT** untuk ketiga modul.
- **Detail tambahan `de1_soc_debounce`** (`signoff_sky130a/`):
  - Yosys 0.62: `96` sel (`1,254.95 µm²`), `24 × sky130_fd_sc_hd__dfrtp_2` (`630.60 µm²` / `50.25%`).
  - Pasca-PnR: `220` std cell aktif (`24` FF, `65` comb multi-input, `7` inv, `5` clkbuf, `26` timing-repair buf, `3` antenna diode, `90` tap cell) + `1,403` filler = `1,623` total instance.
  - Wirelength total `2,612 µm` (terpanjang `113.39 µm`); clock skew setup `0.261 ns` / hold `-0.298 ns`.
  - Power `nom_tt_025C_1v80`: Sequential `50.50 µW` (42.7%), Combinational `5.95 µW` (5.0%), Clock `61.91 µW` (52.3%), Total `118.36 µW` (`0.1184 mW`, leakage `4.85 nW`).
  - `Verilator.Lint`: `0` warning pada `de1_soc_debounce.v` (446 warning yang tercatat seluruhnya `TIMESCALEMOD` pada stub blackbox Sky130).
  - `netgen_lvs.rpt`: `Final result: Circuits match uniquely.`
  - `FP_PDN_MULTILAYER` diganti ke `PDN_MULTILAYER` di `config.json` **setelah** run `sky130a_v1` (menghilangkan deprecation warning untuk run berikutnya; perilaku sama).
  - Estimasi `Fmax` ASIC (20 ns − slack): `148.6 MHz` (`max_ss` incl. I/O), `179.2 MHz` (`nom_tt` incl. I/O), `192.7 MHz` (`max_ss` reg-to-reg, `+14.8106 ns`), `384.1 MHz` (`nom_tt` reg-to-reg, `+17.3966 ns`).
- **Catatan `ecg_conv_pool`:** Jika Firdaus ingin membersihkan `3` max-cap & `154` max-slew (`nom_tt`), perbesar `DIE_AREA` dari `[0, 0, 140, 140]` ke misalnya `[0, 0, 170, 170]` dan/atau ubah `SYNTH_STRATEGY` ke `"DELAY 4"`.

---

## 5. Struktur Folder & Artefak

```text
tugas/
  README.md                         # Panduan ringkas 3 modul + perintah run
  HANDOFF_TUGAS_INDIVIDU.md         # File ini
  <modul>/                          # de1_soc_debounce | ecg_conv_pool | ecg_input_buf
    .gitignore                      # Mengabaikan db/, output_files/, runs/, *.vvp, *.log
    README.md                       # Metrik & perintah khusus modul
    src/<modul>.v                   # RTL Verilog-2001 murni
    tb/tb_<modul>.v                 # Self-checking testbench Verilog-2001
    tb/tb_<modul>.vcd               # Waveform simulasi (ter-commit)
    fpga/<modul>.{qpf,qsf,sdc}      # Proyek Quartus 25.1 (Cyclone V, VERILOG_2001)
    fpga/reports/*                  # fit.summary, map.summary, sta.summary, sta.rpt, flow.rpt
    librelane/config.json           # Config LibreLane v3.0.17 (tanpa USE_SLANG)
    librelane/constraints.sdc       # Timing constraints OpenSTA (20 ns, false_path rst_n)
    librelane/signoff_sky130a/      # <modul>.gds, metrics.{json,csv}, manufacturability.rpt,
                                    # sta_postpnr_summary.rpt, yosys_stat.rpt, magic_drc.rpt,
                                    # netgen_lvs.rpt, power_nom_tt.rpt
    Dockerfile                      # Khusus ecg_input_buf (base librelane:3.0.17)
    docker-compose.yml              # Khusus ecg_input_buf (service: sim, lint, librelane)
    .dockerignore                   # Khusus ecg_input_buf
    docs/                           # Untracked lokal (laporan PDF/DOCX/HTML & screenshot)
```

**Ukuran `.gds`:** `de1_soc_debounce.gds` (`580,912` B), `ecg_conv_pool.gds` (`1,822,660` B), `ecg_input_buf.gds` (`3,110,386` B).

**Scratch (di luar repo, untuk referensi/rebuild):** `C:\Users\Mahesa\.gemini\antigravity\brain\4a73262c-7637-42bd-9584-feec0cad7203\scratch\` — berisi `sky130A.lyp` (242 KB, diekstrak dari volume `librelane-ciel`), `de1_soc_debounce.gtkw`, `gtkwaverc`, `show_sim.ps1`, `show_quartus_sta.ps1`, `show_librelane.ps1`, `edge_pdf_prof/`, `pr_body.md`.

---

## 6. Status Laporan & Screenshot Mahesa (`de1_soc_debounce`)

- **PDF:** `tugas/de1_soc_debounce/docs/Laporan_de1_soc_debounce_101032400233.pdf` (`1,605,367` B, **7 halaman A4**, sudah diverifikasi visual halaman 1–7, rapi tanpa halaman kosong/terpotong).
- **Sumber HTML:** `tugas/de1_soc_debounce/docs/laporan_de1_soc_debounce.html` (memuat inline SVG Diagram 1 & link relatif ke `images/*.png`).

| File | Isi | Resolusi | Nama/Path Terlihat? |
| :--- | :--- | :---: | :---: |
| `00_rtl_code.png` | VS Code: tree folder & `de1_soc_debounce.v` | `2880×1523` | Ya (`Author : Mahesa Aria Sadiwa (101032400233)`) |
| `01_sim_pass.png` | PowerShell: `iverilog -g2001 -Wall` & `PASS 119/119` | `2316×1511` | Ya (title bar, header, `Mahesa@LAPTOP-QJ419RK9`, path) |
| `02_gtkwave_waveform.png` | GTKWave `0–1651 ns` (sudah di-crop dari padding DPI GTK2) | `1441×790` | Ya (title bar `C:\Users\Mahesa\...` & label merah) |
| `03_quartus_summary.png` | Quartus 25.1 GUI: Flow Summary | `2878×1522` | Ya (title bar `C:/Users/Mahesa/...`) |
| `04_quartus_sta.png` | PowerShell: Fmax & 4-corner STA dari `.sta.rpt`/`.summary` | `2316×1511` | Ya (title bar, header, `Mahesa@LAPTOP-QJ419RK9`, path) |
| `05_librelane_signoff.png` | PowerShell: signoff DRC/LVS/Ant + STA 9 corner | `2316×1511` | Ya (title bar, header, `Mahesa@LAPTOP-QJ419RK9`, path) |
| `06_klayout_gds.png` | KLayout 0.30.13 (`sky130A.lyp`, Full Hierarchy `Levels 0..2`) | `1602×1258` | **Belum** (title bar KLayout hanya tampil nama file) |

**Gap minor screenshot (opsional diperbaiki sebelum submit):**
1. **`06_klayout_gds.png`:** belum menampilkan nama/path Mahesa. Jika dosen strict per-gambar, ambil `Win+Shift+S` jendela KLayout berdampingan dengan jendela terminal/catatan `Mahesa Aria Sadiwa`, timpa `06_klayout_gds.png`, lalu rebuild PDF.
2. **`04_quartus_sta.png`:** dari report asli di PowerShell (bukan GUI Timing Analyzer), dan ada spasi rapat kosmetik `'clk'Slack` di baris `Minimum Pulse Width`.
3. **`00_rtl_code.png`:** masih menampilkan panel Chat VS Code di sisi kanan (tetap terbaca jelas).

---

## 7. Lingkungan & Toolchain Lokal (`Mahesa@LAPTOP-QJ419RK9`)

- **OS:** Windows 11 Home Single Language `10.0.26300` (**tidak ada Hyper-V** — Docker wajib WSL2).
- **Icarus Verilog & GTKWave:** `D:\iverilog\bin\iverilog.exe` (v12.0), `D:\iverilog\bin\vvp.exe`, `D:\iverilog\gtkwave\bin\gtkwave.exe` (sudah di `PATH`). Verilator & Surfer tidak terpasang native.
- **Quartus Prime Lite 25.1 (PENTING):**
  - `D:\quartus` **TIDAK** punya device Cyclone V — **jangan dipakai**.
  - Pakai **`D:\altera_lite\25.1std\quartus\bin64\quartus_sh.exe`** (dan `quartus.exe`). `D:\DintelFPGA_lite25.1\quartus` juga punya Cyclone V.
- **WSL2:** Sudah diperbaiki dari paket Appx `2.7.8.0` yang rusak ke **WSL `3.0.5.0`** (kernel `6.18.58.1-1`) via `dism` + `winget install -e --id Microsoft.WSL --force`.
- **Docker Desktop:** `29.6.2` (`linux/x86_64`, 12 CPU, ~7.5 GB RAM), distro `docker-desktop` (WSL2).
  - Image: `ghcr.io/librelane/librelane:3.0.17` (`LibreLane v3.0.17`, `Yosys 0.62`, `OpenROAD 2026-02-17`, `Magic 8.3.623`, `KLayout`, `Netgen 1.5.316`, `Ciel 2.4.0`).
  - Volume PDK: `librelane-ciel` (berisi `sky130A` versi `8afc8346a57fe1ab7934ba5a6056ea8b43078e71`).
- **KLayout:** `0.30.13` (diinstall via `winget`) di `C:\Users\Mahesa\AppData\Roaming\KLayout\klayout_app.exe`.
- **Python `.venv`:** Memiliki `PIL` (Pillow); tidak memiliki `weasyprint`/`reportlab`/`pypdf`. Render PDF memakai headless Microsoft Edge (`C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe`).
- **Catatan `cua-driver`:** Pada sesi `mahesa-ss`, `invoke_menu` `File -> Layout Properties` di KLayout (`pid 4760`) membuka dialog modal yang sempat menahan UI Automation (`end_session` tertunda hingga dialog ditutup). Sebelum memakai `cua-driver` lagi, tutup dialog modal tersebut; hindari raw pixel click pada jendela Quartus Qt (gunakan `element_token` / `press_key`).

---

## 8. Perintah Siap Pakai (Copy-Paste)

**Simulasi Verilog-2001 (PowerShell):**
```powershell
cd tugas\<modul>\tb
iverilog -g2001 -Wall -o tb_<modul>.vvp ..\src\<modul>.v tb_<modul>.v
vvp tb_<modul>.vvp
gtkwave tb_<modul>.vcd
```

**Quartus compile (PowerShell):**
```powershell
cd tugas\<modul>\fpga
D:\altera_lite\25.1std\quartus\bin64\quartus_sh.exe --flow compile <modul>
```

**Docker Compose khusus `ecg_input_buf` (PowerShell / Bash, dari `tugas/ecg_input_buf/`):**
```bash
docker compose run --rm lint        # Verilator --lint-only -Wall
docker compose run --rm sim         # iverilog -g2001 -Wall + vvp (tulis tb/*.vcd)
docker compose run --rm librelane   # LibreLane v3.0.17 Sky130a (volume librelane-ciel)
```
*(Jalankan `docker compose down` setelah selesai untuk membersihkan network sementara; volume `librelane-ciel` tetap aman.)*

**LibreLane via Docker (Windows PowerShell, dari root repo):**
```powershell
docker run --rm --platform linux/amd64 `
  -v "${PWD}\tugas\<modul>:/work" `
  -v "librelane-ciel:/ciel" `
  -e PDK_ROOT=/ciel `
  -w /work/librelane `
  ghcr.io/librelane/librelane:3.0.17 `
  librelane --pdk sky130A --run-tag sky130a_v2 config.json
```

**LibreLane via Nix (macOS/Linux/WSL2, setup Firdaus):**
```bash
nix develop ~/librelane --command librelane --pdk sky130A tugas/<modul>/librelane/config.json
nix develop ~/librelane --command librelane --pdk sky130A --last-run --flow OpenInKLayout tugas/<modul>/librelane/config.json
```

**Rebuild PDF laporan Mahesa (PowerShell, setelah edit HTML atau ganti PNG):**
```powershell
$edge = "C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
$prof = "C:\Users\Mahesa\.gemini\antigravity\brain\4a73262c-7637-42bd-9584-feec0cad7203\scratch\edge_pdf_prof"
Start-Process -FilePath $edge -ArgumentList @(
  "--headless=new","--disable-gpu","--no-pdf-header-footer",
  "--run-all-compositor-stages-before-draw","--virtual-time-budget=5000",
  "--user-data-dir=`"$prof`"",
  "--print-to-pdf=`"C:\Users\Mahesa\apsisdig\ecg-1dcnn-asic\tugas\de1_soc_debounce\docs\Laporan_de1_soc_debounce_101032400233.pdf`"",
  "`"file:///C:/Users/Mahesa/apsisdig/ecg-1dcnn-asic/tugas/de1_soc_debounce/docs/laporan_de1_soc_debounce.html`""
) -Wait -WindowStyle Hidden
```

**Buka KLayout dengan warna Sky130a (PowerShell):**
```powershell
& "$env:APPDATA\KLayout\klayout_app.exe" `
  -l "C:\Users\Mahesa\.gemini\antigravity\brain\4a73262c-7637-42bd-9584-feec0cad7203\scratch\sky130A.lyp" `
  "tugas\de1_soc_debounce\librelane\signoff_sky130a\de1_soc_debounce.gds"
```
*(Tekan `*` di KLayout untuk menampilkan Full Hierarchy.)*

---

## 9. Sisa TODO & Guardrail untuk Sesi Berikutnya

### Untuk Mahesa (`de1_soc_debounce`)
- [ ] Review & merge PR #13 (`https://github.com/fxrdhan/ecg-1dcnn-asic/pull/13`) bersama tim.
- [ ] *(Opsional)* Perbarui `06_klayout_gds.png` agar memuat nama Mahesa di dalam frame gambar, lalu rebuild PDF.
- [ ] *(Opsional)* Perbarui `04_quartus_sta.png` (GUI Timing Analyzer atau rapikan spasi `'clk'Slack`) dan rebuild PDF.
- [ ] Buat repo GitHub individu baru jika dosen mengharuskan link repo terpisah berisi **kode + laporan PDF saja** (salin isi `tugas/de1_soc_debounce/` lalu `git init && git add . && git commit && gh repo create ... --push`).

### Untuk Firdaus (`ecg_conv_pool`) & Dio (`ecg_input_buf`)
- [ ] Ambil folder `tugas/ecg_conv_pool/` atau `tugas/ecg_input_buf/` dari branch `feat/tugas-subsistem` (atau `main` setelah PR #13 di-merge). Khusus `ecg_input_buf`, tersedia `Dockerfile` + `docker-compose.yml` (`docker compose run --rm sim` / `lint` / `librelane`).
- [ ] Jalankan/verifikasi dan ambil **screenshot sendiri dengan nama masing-masing** untuk seluruh 4 tahap, lalu susun laporan PDF masing-masing.
- [ ] *(Opsional, Firdaus)* Besarkan `DIE_AREA` `ecg_conv_pool` (mis. `170×170 µm`) jika ingin menurunkan `max_slew`/`max_cap`.

### Guardrail untuk Agent di Sesi Berikutnya
- **Jangan memalsukan/menambahkan nama anggota lain** pada screenshot (mematuhi aturan anti-kecurangan di soal).
- **Jangan commit/push `tugas/*/docs/`** ke repo tim `fxrdhan/ecg-1dcnn-asic` kecuali user memintanya secara eksplisit.
- **Jangan mengubah file tubes utama** (`src/`, `fpga/`, `librelane/` di root repo) saat mengerjakan tugas individu di `tugas/`.
