# LibreLane RTL-to-GDSII ASIC Flow (`T10` & `T11`)

This directory contains the validated **LibreLane v3.0.17** configuration for synthesizing and placing/routing the portable top-level core `ecg_cnn_core` (`src/*.sv`) onto the open **SkyWater `sky130A`** PDK (`sky130_fd_sc_hd`), along with optional cross-PDK support for **IHP SG13G2** (`T13`).

---

## 1. Configuration Files

- **`librelane/config.json`** — LibreLane *Classic* flow configuration (`USE_SLANG: true`, `CLOCK_PORT: clk`, `CLOCK_PERIOD: 20.0 ns` / 50 MHz, `SYNTH_STRATEGY: AREA 0`, `FP_CORE_UTIL: 45%`, `PL_TARGET_DENSITY_PCT: 55%`, Magic & KLayout DRC enabled, Netgen LVS enabled).
- **`librelane/constraints.sdc`** — OpenSTA timing constraints with a 20 ns (50 MHz) `create_clock`, proportional input/output delays, clock uncertainty, timing derating, and `set_false_path` on the asynchronous reset `rst_n`.

---

## 2. Execution Commands (macOS Apple Silicon / Linux / WSL2 via Nix)

Ensure `src/ecg_cnn_core.sv` (`T06`, Dio) and trained weights in `src/ecg_weights_pkg.sv` (`T04`, Dio) are merged to `main` and pass `T07` verification before running full signoff:

### Run Full Sky130a Signoff (`T10`)

```bash
nix develop ~/librelane --command librelane --pdk sky130A librelane/config.json
```

### Inspect Final GDSII Layout in KLayout

```bash
nix develop ~/librelane --command librelane --pdk sky130A --last-run --flow OpenInKLayout librelane/config.json
```

### Optional: Cross-PDK Comparison on IHP SG13G2 (`T13`)

```bash
nix develop ~/librelane --command librelane --pdk ihp-sg13g2 librelane/config.json
```

---

## 3. Signoff Log Map for Chapter VI Analysis (`T11` & Notion `D05`)

After a run completes under `librelane/runs/RUN_<timestamp>/`:

| Analysis Stage | Log / Report Location | Metrics to Extract |
| :--- | :--- | :--- |
| **Aggregated Summary** | `final/metrics.json` | Total cells, die/core dimensions, utilization, WNS/TNS, total power, DRC/LVS counts |
| **Yosys Synthesis** | `06-yosys-synthesis/reports/stat.rpt` | Standard cell breakdown by type (`nand2`, `nor2`, `inv`, `dfrtp_1`, etc.) and cell area |
| **OpenSTA Signoff** | `54-openroad-stapostpnr/` | Setup/Hold WNS & TNS, standard-cell critical path trace, actual post-route Fmax |
| **OpenROAD Power** | `54-openroad-stapostpnr/` & `metrics.json` | Internal power, switching power, leakage power, total power (mW) |
| **Magic & KLayout DRC** | `64-magic-drc/` & `66-klayout-drc/` | Confirmation of `0` manufacturing DRC violations |
| **Netgen LVS** | `70-netgen-lvs/` | Schematic-versus-layout netlist equivalence check |
| **Final GDSII Layout** | `final/gds/ecg_cnn_core.gds` | Opened in KLayout for final report figures and live presentation demo |
