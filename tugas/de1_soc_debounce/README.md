# `de1_soc_debounce` — Standalone Verilog-2001 Subsystem

- **Pemilik:** Mahesa Aria Sadiwa (`101032400233`)
- **Sumber asal:** `fpga/de1_soc_debounce.sv` (proyek `ecg-1dcnn-asic`)
- **Fungsi:** 2-FF synchronizer + debouncer tombol active-low (`STABLE_CYCLES = 1_000_000` ≈ 20 ms @ 50 MHz) + generator pulsa 1 siklus `press`.
- **Port:** `clk`, `rst_n`, `btn_n` (in); `level`, `press` (out) — total 5 bit port.

## 1. Simulasi Fungsional (Icarus Verilog + GTKWave)
```powershell
cd tb
iverilog -g2001 -Wall -o tb_de1_soc_debounce.vvp ..\src\de1_soc_debounce.v tb_de1_soc_debounce.v
vvp tb_de1_soc_debounce.vvp
gtkwave tb_de1_soc_debounce.vcd
```
Hasil terverifikasi: **`PASS: tb_de1_soc_debounce (119/119 checks, 0 errors)`** (0 warning `-g2001 -Wall`).

## 2. Sintesis & Timing FPGA (Quartus Prime Lite 25.1 — Cyclone V `5CSEMA5F31C6`)
```powershell
cd fpga
D:\altera_lite\25.1std\quartus\bin64\quartus_sh.exe --flow compile de1_soc_debounce
```
Hasil di `fpga/reports/` (target `50 MHz` / `20.0 ns`, `VERILOG_2001`):
- **ALMs:** `18 / 32,070 (< 1%)` | **Registers:** `25` | **Pins:** `5` | **DSP / RAM / PLL:** `0`
- **Fmax (Slow 1100mV 85°C):** `92.6 MHz` (`Setup +9.201 ns`, `Hold +0.380 ns`)
- **Fmax (Slow 1100mV 0°C):** `93.82 MHz` (`Setup +9.341 ns`, `Hold +0.377 ns`)
- **Worst Hold (Fast 1100mV 0°C):** `+0.190 ns` — seluruh corner **MET** (`TNS = 0.000`).

## 3. RTL-to-GDSII (LibreLane — Sky130a)
```bash
# Via Nix (macOS/Linux/WSL2)
nix develop ~/librelane --command librelane --pdk sky130A librelane/config.json

# Via KLayout (setelah .gds dihasilkan)
nix develop ~/librelane --command librelane --pdk sky130A --last-run --flow OpenInKLayout librelane/config.json
```
Untuk eksekusi via Docker di Windows, lihat `tugas/README.md`.

Hasil signoff terverifikasi di `librelane/signoff_sky130a/` (`LibreLane v3.0.17`, `sky130A` / `sky130_fd_sc_hd`, `CLOCK_PERIOD = 20.0 ns`):
- **Die / Core:** `100.0 × 100.0 µm` (`10,000 µm²`) / `6,761.48 µm²` | **Util:** `25.89%`
- **Std Cells:** `220` (`24` sequential FF) | **GDS:** `librelane/signoff_sky130a/de1_soc_debounce.gds`
- **DRC / LVS / Antenna:** `0` DRT DRC, `0` Magic DRC, `0` KLayout DRC, `0` LVS, `0` Antenna (`Passed`)
- **Setup (semua 9 corner):** `0` violation (`nom_tt`: `+14.419 ns`, worst `max_ss`: `+13.268 ns`)
- **Hold (semua 9 corner):** `0` violation (`nom_tt`: `+0.317 ns`, worst `min_ff`: `+0.102 ns`)
- **Max Cap / Max Slew:** `0` max cap; `0` max slew di 6 corner `tt`/`ff` (`11` di `ss_100C_1v60`)
- Jumlah pelanggaran fanout tertinggi per kondisi adalah **0** menurut [metrik pascarute](librelane/signoff_sky130a/metrics.json).
