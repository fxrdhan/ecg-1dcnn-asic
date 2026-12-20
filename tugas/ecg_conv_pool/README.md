# `ecg_conv_pool` — Standalone Verilog-2001 Subsystem

- **Pemilik:** Firdaus Arif Ramadhani (`101032300131`)
- **Sumber asal:** `src/ecg_conv_pool.sv` (proyek `ecg-1dcnn-asic`)
- **Fungsi:** Fused MaxPool1D running comparator + register file feature map ter-pool (`16 × 8-bit` INT8), memangkas kebutuhan FF 7× dibanding menyimpan feature map mentah (`112 × 8-bit`).
- **Port:** `clk`, `rst_n`, `clr_en`, `pool_init`, `pool_update`, `pool_commit`, `wr_idx[3:0]`, `conv_val_in[7:0]`, `rd_idx[3:0]` (in); `rd_data[7:0]`, `pool_max_dbg[7:0]` (out) — total 38 bit port.

## 1. Simulasi Fungsional (Icarus Verilog + GTKWave)
```powershell
cd tb
iverilog -g2001 -Wall -o tb_ecg_conv_pool.vvp ..\src\ecg_conv_pool.v tb_ecg_conv_pool.v
vvp tb_ecg_conv_pool.vvp
gtkwave tb_ecg_conv_pool.vcd ecg_conv_pool.gtkw
```
Hasil terverifikasi: **`PASS: tb_ecg_conv_pool (99/99 checks, 0 errors)`** (0 warning `-g2001 -Wall`).

## 2. Sintesis & Timing FPGA (Quartus Prime Lite 25.1 — Cyclone V `5CSEMA5F31C6`)
```powershell
cd fpga
quartus_sh --flow compile ecg_conv_pool
```
Hasil di `fpga/reports/` (target `50 MHz` / `20.0 ns`, `VERILOG_2001`):
- **ALMs:** `76 / 32,070 (< 1%)` | **Registers:** `137` | **Pins:** `38` | **DSP / RAM / PLL:** `0`
- **Fmax (Slow 1100mV 85°C):** `64.17 MHz` (`Setup +4.417 ns`, `Hold +0.044 ns`)
- **Fmax (Slow 1100mV 0°C):** `65.58 MHz` (`Setup +4.751 ns`, `Hold +0.386 ns`)
- **Worst Hold (Fast 1100mV 0°C):** `+0.041 ns` — seluruh corner **MET** (`TNS = 0.000`).

## 3. RTL-to-GDSII (LibreLane — Sky130a)
```bash
# Via Nix (macOS/Linux/WSL2)
nix develop ~/librelane --command librelane --pdk sky130A librelane/config.json

# Via KLayout (setelah .gds dihasilkan)
nix develop ~/librelane --command librelane --pdk sky130A --last-run --flow OpenInKLayout librelane/config.json
```
Untuk eksekusi via Docker di Windows, lihat `tugas/README.md`.

Panduan langkah demi langkah verifikasi mandiri, pengambilan screenshot, dan pembuatan repo GitHub individu tersedia di [`CHECKLIST_VERIFIKASI.md`](CHECKLIST_VERIFIKASI.md) (beserta skrip [`scripts/verify.sh`](scripts/verify.sh) untuk Linux/macOS/WSL2 dan [`scripts/verify.ps1`](scripts/verify.ps1) untuk Windows).

Hasil signoff terverifikasi di `librelane/signoff_sky130a/` (`LibreLane v3.0.17`, `sky130A` / `sky130_fd_sc_hd`, `CLOCK_PERIOD = 20.0 ns`):
- **Die / Core:** `140.0 × 140.0 µm` (`19,600 µm²`) / `15,064.4 µm²` | **Util:** `71.40%`
- **Std Cells:** `1,395` (`136` sequential FF) | **GDS:** `librelane/signoff_sky130a/ecg_conv_pool.gds`
- **DRC / LVS / Antenna:** `0` DRT DRC, `0` Magic DRC, `0` KLayout DRC, `0` LVS, `0` Antenna (`Passed`)
- **Setup (semua 9 corner):** `0` violation (`nom_tt`: `+8.475 ns`, worst `max_ss`: `+5.062 ns`)
- **Hold (semua 9 corner):** `0` violation (`nom_tt`: `+0.733 ns`, worst `min_ff`: `+0.394 ns`)
- **Max Cap / Max Slew:** `0` max cap di 8 corner (`3` di `max_ss`); max slew `154` di `nom_tt` / `705` di `max_ss` *(bisa diturunkan jika `DIE_AREA` diperbesar dari `140×140`)*
- Jumlah pelanggaran fanout tertinggi per kondisi adalah **45** menurut [metrik pascarute](librelane/signoff_sky130a/metrics.json).
