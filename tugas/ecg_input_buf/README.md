# `ecg_input_buf` — Standalone Verilog-2001 Subsystem

- **Pemilik:** Dio Al Iqbal Framoko (`101032400060`)
- **Sumber asal:** `src/ecg_input_buf.sv` (proyek `ecg-1dcnn-asic`)
- **Fungsi:** Buffer register sampel ECG 1D (`32 × 8-bit` INT8 = 256 DFF) tanpa BRAM/SRAM, dengan tulis sinkron (`wr_en`, `clr_en`) dan baca kombinasional terindeks (`rd_addr` → `rd_data`).
- **Port:** `clk`, `rst_n`, `clr_en`, `wr_en`, `wr_addr[4:0]`, `wr_data[7:0]`, `rd_addr[4:0]` (in); `rd_data[7:0]` (out) — total 30 bit port.

## 1. Simulasi Fungsional (Icarus Verilog + GTKWave)
```powershell
cd tb
iverilog -g2001 -Wall -o tb_ecg_input_buf.vvp ..\src\ecg_input_buf.v tb_ecg_input_buf.v
vvp tb_ecg_input_buf.vvp
gtkwave tb_ecg_input_buf.vcd ecg_input_buf.gtkw
```
Hasil terverifikasi: **`PASS: tb_ecg_input_buf (228/228 checks, 0 errors)`** (0 warning `-g2001 -Wall`).

## 2. Sintesis & Timing FPGA (Quartus Prime Lite 25.1 — Cyclone V `5CSEMA5F31C6`)
```powershell
cd fpga
quartus_sh --flow compile ecg_input_buf
```
Hasil di `fpga/reports/` (target `50 MHz` / `20.0 ns`, `VERILOG_2001`):
- **ALMs:** `148 / 32,070 (< 1%)` | **Registers:** `256` | **Pins:** `30` | **DSP / RAM / PLL:** `0`
- **Fmax (Slow 1100mV 85°C):** `63.7 MHz` (`Setup +4.302 ns`, `Hold +0.735 ns`)
- **Fmax (Slow 1100mV 0°C):** `65.77 MHz` (`Setup +4.795 ns`, `Hold +3.018 ns`)
- **Worst Hold (Fast 1100mV 0°C):** `+0.483 ns` — seluruh corner **MET** (`TNS = 0.000`).

## 3. RTL-to-GDSII (LibreLane — Sky130a)
```bash
# Via Nix (macOS/Linux/WSL2)
nix develop ~/librelane --command librelane --pdk sky130A librelane/config.json

# Via KLayout (setelah .gds dihasilkan)
nix develop ~/librelane --command librelane --pdk sky130A --last-run --flow OpenInKLayout librelane/config.json
# Via Docker Compose (Windows/macOS/Linux, dari folder tugas/ecg_input_buf/)
docker compose run --rm lint
docker compose run --rm sim
docker compose run --rm librelane
```

Panduan langkah demi langkah verifikasi mandiri, pengambilan screenshot, dan pembuatan repo GitHub individu tersedia di [`CHECKLIST_VERIFIKASI.md`](CHECKLIST_VERIFIKASI.md) (beserta skrip [`scripts/verify.ps1`](scripts/verify.ps1) untuk Windows dan [`scripts/verify.sh`](scripts/verify.sh) untuk Linux/macOS/WSL2).

Hasil signoff terverifikasi di `librelane/signoff_sky130a/` (`LibreLane v3.0.17`, `sky130A` / `sky130_fd_sc_hd`, `CLOCK_PERIOD = 20.0 ns`):
- **Die / Core:** `189.04 × 199.76 µm` (`37,762.6 µm²`) / `31,392.6 µm²` | **Util:** `64.56%`
- **Std Cells:** `2,646` (`256` sequential FF) | **GDS:** `librelane/signoff_sky130a/ecg_input_buf.gds`
- **DRC / LVS / Antenna:** `0` DRT DRC, `0` Magic DRC, `0` KLayout DRC, `0` LVS, `0` Antenna (`Passed`)
- **Setup (semua 9 corner):** `0` violation (`nom_tt`: `+6.886 ns`, worst `max_ss`: `+1.614 ns`)
- **Hold (semua 9 corner):** `0` violation (`nom_tt`: `+0.728 ns`, worst `min_ff`: `+0.392 ns`)
- **Max Cap / Max Slew:** `0` max cap di semua 9 corner; `0` max slew di 6 corner `tt`/`ff` (`645` di `max_ss`)
- Jumlah pelanggaran fanout tertinggi per kondisi adalah **91** menurut [metrik pascarute](librelane/signoff_sky130a/metrics.json).
