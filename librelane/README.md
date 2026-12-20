# LibreLane RTL-to-GDSII ASIC Flow

This directory contains the validated **LibreLane v3.0.17** configuration for synthesizing and placing/routing the portable top-level core `ecg_cnn_core` (six files in package-first order) onto the open **SkyWater `sky130A`** PDK (`sky130_fd_sc_hd`), with a second implementation on **IHP SG13G2**.

---

## 1. Configuration Files

- **`librelane/config.json`** — LibreLane *Classic* flow configuration (`USE_SLANG: true`, `CLOCK_PORT: clk`, `CLOCK_PERIOD: 20.0 ns` / 50 MHz, `SYNTH_STRATEGY: DELAY 4`, `FP_CORE_UTIL: 45%`, `PL_TARGET_DENSITY_PCT: 55%`, Magic & KLayout DRC enabled, Netgen LVS enabled).
- **`librelane/constraints.sdc`** — OpenSTA timing constraints with a 20 ns (50 MHz) `create_clock`, proportional input/output delays, clock uncertainty, timing derating, and `set_false_path` on the asynchronous reset `rst_n`.

---

## 2. Inspect or reproduce the two implementations

Run these commands from the repository root. With KLayout on the search path, open the saved layouts directly. The [Sky130a detail](../docs/images/sky130a_detail.png) shows a 31.2 × 32 µm region.

```bash
klayout librelane/signoff_sky130a/ecg_cnn_core.gds
klayout librelane/signoff_ihp_sg13g2/ecg_cnn_core.gds
```

For a new run use a LibreLane v3.0.17 environment with the corresponding PDK available. Let LibreLane generate fresh output directories. The original run tags are `t10_sky130a_final` and `t13_ihp_sg13g2_v1`.

```bash
python3 tb/verify.py
librelane --pdk sky130A librelane/config.json
librelane --pdk ihp-sg13g2 librelane/config.json
```

## 3. Locate the signoff evidence

Paths are relative to `librelane/runs/<tag>/`. Step numbers can change. Post-route STA was step 57 for Sky130a and 56 for IHP. The submission archive includes the final output directories. The repository keeps a [Sky130a selection](signoff_sky130a/) and an [IHP selection](signoff_ihp_sg13g2/) from the two runs.

| Question | Run output | Repository copy |
|---|---|---|
| How many cells did synthesis use? | `*-yosys-synthesis/reports/stat.rpt` | `yosys_stat.rpt` |
| What changed after placement and routing? | `*-openroad-staprepnr/`, `*-openroad-stapostpnr/` | `sta_prepnr_summary.rpt`, `sta_postpnr_summary.rpt` |
| Which nets exceed fanout limits? | `*-openroad-stapostpnr/<corner>/checks.rpt` | `checks_nom.rpt` in each selection |
| What limits setup at 50 MHz? | `*-openroad-stapostpnr/<corner>/max.rpt` | `sta_nom_ss_top5.rpt`, `sta_nom_slow_top1.rpt`, all-corner summary |
| How much active power is estimated? | `*-openroad-stapostpnr/<corner>/power.rpt` | `power_nom_tt.rpt`, `power_nom_typ.rpt` |
| Do geometry and connectivity pass? | `*-magic-drc/`, `*-klayout-drc/`, `*-netgen-lvs/`, `*-klayout-xor/` | `manufacturability.rpt`, `klayout_drc.json`, `netgen_lvs.rpt`, `metrics.json` |
| Which layout and numbers were compared? | `final/gds/ecg_cnn_core.gds`, `final/metrics.json` | `ecg_cnn_core.gds`, `metrics.json` |

The [analysis](../docs/log_analysis.md) separates geometry, timing and electrical limits. The flow completed with 78 active steps on Sky130a and 77 on IHP. Check every STA corner and the fanout reports before drawing conclusions from a successful run.
