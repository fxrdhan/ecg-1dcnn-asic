# ASIC Signoff Log Analysis & FPGA vs. ASIC Comparison (`T11`)

Detailed post-signoff analysis of the **Low-Power INT8 1D-CNN ECG Heartbeat Classification Accelerator (`ecg_cnn_core`)** taken through the open-source **LibreLane v3.0.17 Classic RTL-to-GDSII Flow** on **SkyWater Sky130a (`sky130_fd_sc_hd`)** and compared side-by-side against **Intel Quartus Prime Lite 25.1** on an **Intel DE1-SoC (Cyclone V `5CSEMA5F31C6`)** using the exact same portable SystemVerilog RTL in [`src/`](../src/).

- **Signoff Run Tag:** `t10_sky130a_final` (curated artifacts in [`librelane/signoff_sky130a/`](../librelane/signoff_sky130a/))
- **RTL Commit Base:** `731d44e` (`T04` trained MIT-BIH weights + `T05` datapath + `T06` 6-state FSM + `T07` 289/289 bit-exact TB + strict Verilator `-Wall` 0 warnings)
- **Target Clock:** `50 MHz` (`20.0 ns` period, uniform across `librelane/constraints.sdc` and Quartus DE1-SoC `CLOCK_50`)
- **GDSII Visual Render:** [`docs/images/t10_01_klayout_gdsii_sky130.png`](images/t10_01_klayout_gdsii_sky130.png)

---

## 1. Synthesis Statistics & Standard-Cell Breakdown (Yosys 0.62 + `slang`)

Source log: [`librelane/signoff_sky130a/yosys_stat.rpt`](../librelane/signoff_sky130a/yosys_stat.rpt) & [`librelane/signoff_sky130a/cell_function.rpt`](../librelane/signoff_sky130a/cell_function.rpt).

- **RTL Frontend:** `Yosys 0.62` + `slang` (`USE_SLANG: true`), `SYNTH_STRATEGY: "DELAY 4"`, `0` synthesis check errors, `0` inferred latches, `0` BRAM/SRAM/vendor macros.
- **Synthesized Gate Count:** **`6,021` cells** (`5,949` wires, `12` top-level ports / `96` port bits).
- **Synthesized Chip Area:** **`65,686.75 µm²`** (`0.0657 mm²`), of which **`14,346.26 µm²` (`21.84%`)** is sequential storage.
- **Sequential Elements:** **`546` Flip-Flops** (`545 × sky130_fd_sc_hd__dfrtp_2` + `1 × sky130_fd_sc_hd__dfstp_2`) covering:
  - `ecg_input_buf`: `256` DFFs (`32 × 8-bit` input ECG buffer)
  - `ecg_conv_pool`: `136` DFFs (`16 × 8-bit` pooled feature map + `8-bit` running max; **7× reduction** vs. `896` DFFs without fused MaxPool1D)
  - `ecg_fc_argmax`: `65` DFFs (`2 × 32-bit` INT32 class logits + `1-bit` `pred_class`)
  - `ecg_mac`: `32` DFFs (`32-bit` signed accumulator)
  - `ecg_cnn_core` control FSM & counters: `57` DFFs (`state_q[2:0]`, `cycle_count[15:0]`, loop counters, and requantize/pool pipeline control)

### Top Synthesized Standard-Cell Families (`sky130_fd_sc_hd`)

| Cell Family | Count | Share (%) | Area (µm²) | Area Share (%) | Primary Architectural Role |
| :--- | ---: | ---: | ---: | ---: | :--- |
| `buf` | 718 | 11.9% | 3,172.38 | 4.8% | Fanout buffering in delay-optimized arithmetic trees |
| `dfrtp` (+ 1 `dfstp`) | 546 | 9.1% | 14,346.26 | 21.8% | All sequential state, sample buffer, pooled fmap, logits, accumulator |
| `mux2` | 522 | 8.7% | 5,881.32 | 9.0% | Indexed reads (`ecg_input_buf`, `ecg_conv_pool`), saturation/ReLU selection |
| `nor2` | 425 | 7.1% | 2,658.80 | 4.0% | Control decode & combinational arithmetic reduction |
| `xnor2` / `xor2` | 543 | 9.0% | 8,898.61 | 13.5% | Partial-product summation in `ecg_mac` INT8×INT8 multiplier & 49-bit requantizer |
| `nand2` | 352 | 5.8% | 2,200.00 | 3.4% | Constant-folded weight lookup & arithmetic trees |
| `a21o` / `a21oi` | 447 | 7.4% | 3,931.28 | 6.0% | Carry-generation & complex combinational cones (AOI/OAI cells) |
| `and2` / `or2` / `o21a` | 506 | 8.4% | 3,768.83 | 5.7% | Operand-isolation gating (`req_en`, `mac_en`) and comparator logic |
| Other AOI/OAI/3–4-input gates | 1,962 | 32.6% | 20,829.27 | 31.8% | Fast parallel-prefix carry stages (`DELAY 4` ABC mapping) |
| **Total Synthesized** | **6,021** | **100.0%** | **65,686.75** | **100.0%** | **0 latches, 0 macros** |

### Post-PnR Physical Instance Breakdown (`metrics.json`)

After Clock Tree Synthesis (CTS), timing/slew repair, antenna diode insertion, tap-cell insertion, and decap/filler insertion:
- **Active Standard Cells (`design__instance__count__stdcell`):** `12,851` cells (`84,901.4 µm²`), consisting of `4,656` multi-input combinational cells, `546` sequential cells, `718` synth buffers, `101` inverters, `573` timing-repair buffers, `86` clock buffers + `7` clock inverters, `2,059` well-tap cells (`tapvpwrvgnd`), and `4,105` antenna diodes (`diode_2`).
- **Physical Fill/Decap Cells:** `18,381` cells (`14,119` decap + `4,262` filler, `60,488 µm²`).
- **Total Die Instances:** `31,232` instances filling `100%` of the `145,389 µm²` core area.

---

## 2. Static Timing Analysis (OpenSTA 2.7.0 — Pre-Route vs. Post-Route)

Source logs: [`librelane/signoff_sky130a/sta_prepnr_summary.rpt`](../librelane/signoff_sky130a/sta_prepnr_summary.rpt), [`librelane/signoff_sky130a/sta_postpnr_summary.rpt`](../librelane/signoff_sky130a/sta_postpnr_summary.rpt), [`librelane/signoff_sky130a/sta_nom_tt_top5.rpt`](../librelane/signoff_sky130a/sta_nom_tt_top5.rpt), [`librelane/signoff_sky130a/sta_nom_ss_top5.rpt`](../librelane/signoff_sky130a/sta_nom_ss_top5.rpt).

### Multi-Corner Setup & Hold Timing Summary (`CLOCK_PERIOD = 20.0 ns` / `50 MHz`)

| PVT Corner | Stage | Setup WNS (ns) | Setup TNS (ns) | Setup Vio | Derived $F_{\max}$ (MHz) | Hold WNS (ns) | Hold Vio | Max Cap / Slew Vio |
| :--- | :---: | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| `nom_tt_025C_1v80` | Pre-PnR | `+10.8286` | `0.0000` | `0` | `109.04` | `+0.2129` | `0` | `1 / 0` |
| **`nom_tt_025C_1v80`** | **Post-PnR** | **`+8.5482`** | **`0.0000`** | **`0`** | **`87.32`** | **`+0.3101`** | **`0`** | **`0 / 0`** |
| `min_tt_025C_1v80` | Post-PnR | `+8.8199` | `0.0000` | `0` | `89.44` | `+0.3082` | `0` | `0 / 0` |
| `max_tt_025C_1v80` | Post-PnR | `+8.3290` | `0.0000` | `0` | `85.68` | `+0.3121` | `0` | `0 / 0` |
| `nom_ff_n40C_1v95` | Post-PnR | `+12.8596` | `0.0000` | `0` | `140.05` | `+0.1054` | `0` | `0 / 0` |
| `min_ff_n40C_1v95` | Post-PnR | `+13.0254` | `0.0000` | `0` | `143.38` | **`+0.1041`** | **`0`** | `0 / 0` |
| `max_ff_n40C_1v95` | Post-PnR | `+12.7177` | `0.0000` | `0` | `137.32` | `+0.1069` | `0` | `0 / 0` |
| `nom_ss_100C_1v60` | Pre-PnR | `+1.6686` | `0.0000` | `0` | `54.55` | `+0.6644` | `0` | `1 / 325` |
| `nom_ss_100C_1v60` | Post-PnR | `-1.5741` | `-153.30` | `140` | `46.35` | `+0.8841` | `0` | `0 / 1559` |
| `min_ss_100C_1v60` | Post-PnR | `-1.1115` | `-90.60` | `132` | `47.37` | `+0.8826` | `0` | `0 / 1108` |
| `max_ss_100C_1v60` | Post-PnR | `-1.9607` | `-207.55` | `140` | `45.54` | `+0.8878` | `0` | `0 / 2149` |

- **All 6 nominal/fast corners (`tt` & `ff`):** **`0` setup violations, `0` hold violations, `0` max-cap violations, `0` max-slew violations**.
- **All 9 PVT corners:** **`0` hold violations** (worst hold slack `+0.1041 ns` at `min_ff_n40C_1v95`) and **`0` max-cap violations**.
- **Pre-PnR → Post-PnR parasitic impact:** Parasitic RC extraction (`OpenROAD.RCX` + detailed routing) adds `~2.28 ns` on `nom_tt_025C_1v80` (`+10.83 ns → +8.55 ns`), leaving a comfortable `+8.55 ns` margin at `50 MHz` (`Fmax = 87.32 MHz`).
- **Extreme slow-slow corner (`ss_100C_1v60`, 100°C / 1.60 V):** Worst-case post-PnR `Fmax` is `45.54 MHz` (`-1.96 ns` at 50 MHz, improved from `-8.15 ns` in the initial `AREA 0` run). Because wearable ECG monitoring has a `>20,000×` real-time margin (`12.56 µs` inference vs. `300–1,000 ms` R-R interval), operating at `≤ 45 MHz` guarantees worst-case industrial `ss_100C_1v60` closure as well.

### Standard-Cell Critical Path Trace (`nom_tt_025C_1v80`)

From [`librelane/signoff_sky130a/sta_nom_tt_top5.rpt`](../librelane/signoff_sky130a/sta_nom_tt_top5.rpt):
- **Startpoint:** `_10977_` (`tap_q[1]`, `sky130_fd_sc_hd__dfrtp_2`) — kernel tap counter register in `ecg_cnn_core`
- **Endpoint:** `_11055_` (`u_conv_pool.fmap_mem[16]`, `sky130_fd_sc_hd__dfrtp_2`) — pooled feature-map bit in `ecg_conv_pool`
- **Launch clock path:** `clk` → `clkbuf_0_clk (clkbuf_16)` → `clkbuf_3_2__f_clk (clkbuf_16)` → `clkbuf_leaf_45_clk (clkbuf_8)` → `_10977_/CLK` (`0.959 ns`)
- **Combinational datapath (`10.951 ns` total):**
  1. `tap_q[1]` Q-out (`0.562 ns`) → `rq_fire` / `mac_req_en` decode (`nor3_4` → `o211ai_4`)
  2. High-fanout operand-isolation buffer distribution (`clkbuf_4` → `clkbuf_4` → `clkbuf_2` → `clkbuf_8` → `clkbuf_2` → `buf_6`) gating `req_acc` into `ecg_mac`
  3. Constant-folded `acc_reg × 47827` (`0xBAD3`, 10 active bits) partial-product reduction, 49-bit round-half-up shift (`>>> 23`), ReLU, and INT8 saturation (`xor2`/`xnor2`/`o21ai_2` → `o31a_2` → `o211ai_2` → `a31oi_4` → `a31o_2` → `a221o_2` → `a21o_4`)
  4. `ecg_conv_pool` fused MaxPool comparator & write-enable mux (`nand2_2` → `buf_4` → `a31oi_4`) → `_11055_/D`
- **Arrival vs. Required:** Data arrival `11.910 ns` vs. required time `20.458 ns` (capture clock `20.800 ns` − `0.250 ns` uncertainty + `0.045 ns` CRPR − `0.137 ns` library setup) → **Slack = `+8.548 ns` (MET)**.

---

## 3. Floorplan, Die/Core Geometry, Routing & Power-Grid Integrity (OpenROAD)

- **Die Bounding Box & Area:** `393.10 µm × 403.82 µm` = **`158,742 µm²` (`0.159 mm²`)**
- **Core Bounding Box & Area:** `381.80 µm × 380.80 µm` (`[5.52, 10.88]` to `[387.32, 391.68]`) = **`145,389 µm²` (`0.145 mm²`)**
- **Core Utilization:** **`58.40%`** (target `FP_CORE_UTIL = 45%` pre-PnR, rising naturally to `58.40%` after CTS, timing/slew buffers, tap cells, and `4,105` antenna diodes — well below congestion thresholds, confirming a **core-limited**, compact layout with `0` routing congestion).
- **Clock Tree Skew:** Setup worst skew `0.389 ns` (`nom_tt_025C_1v80`), hold worst skew `-0.476 ns` (`nom_tt_025C_1v80`) across `546` sinks driven by `86` clock buffers and `7` clock inverters.
- **Detailed Routing Convergence:** Converged cleanly in `4` iterations (`2,082 → 769 → 589 → 45 → 0` DRT DRC errors), final total wirelength **`226,815 µm`** (longest net `627.85 µm`).
- **Power-Grid IR Drop (`nom_tt_025C_1v80`, `1.80 V`):**
  - `VPWR`: Average `0.0695 mV`, Worst-case **`0.288 mV` (`0.02%` drop)** — all PDN shapes connected (`PSM-0040`).
  - `VGND`: Average `0.0679 mV`, Worst-case **`0.273 mV` (`0.02%` bounce)**.

---

## 4. Power Analysis (OpenSTA / OpenROAD — 50 MHz)

Source log: [`librelane/signoff_sky130a/power_nom_tt.rpt`](../librelane/signoff_sky130a/power_nom_tt.rpt) & [`librelane/signoff_sky130a/metrics.json`](../librelane/signoff_sky130a/metrics.json).

### Power Breakdown by Functional Group (`nom_tt_025C_1v80`, 25°C, 1.80 V @ 50 MHz)

| Group | Internal Power (mW) | Switching Power (mW) | Leakage Power (µW) | Total Power (mW) | Share (%) |
| :--- | ---: | ---: | ---: | ---: | ---: |
| **Combinational** | `1.0653` | `1.2242` | `0.0229` | **`2.2895`** | **50.5%** |
| **Sequential** | `1.2740` | `0.0990` | `0.0064` | **`1.3730`** | **30.3%** |
| **Clock Tree** | `0.4131` | `0.4606` | `0.0464` | **`0.8737`** | **19.3%** |
| **Macro / Pad** | `0.0000` | `0.0000` | `0.0000` | **`0.0000`** | **0.0%** |
| **Total (`nom_tt_025C_1v80`)** | **`2.7524` (60.7%)** | **`1.7838` (39.3%)** | **`0.0758` (<0.01%)** | **`4.5362`** | **100.0%** |

### PVT Corner Power Scaling & Wearable Energy Budget

- **`nom_tt_025C_1v80` (25°C, 1.80 V):** `4.536 mW` total (`75.8 nW` leakage).
- **`nom_ss_100C_1v60` (100°C, 1.60 V):** `3.633 mW` total (`43.5 µW` leakage — illustrates the classic CMOS $P_{\text{dyn}} \propto V_{DD}^2$ decrease paired with exponential subthreshold leakage rise at 100°C).
- **`max_ff_n40C_1v95` (-40°C, 1.95 V, worst dynamic corner in `metrics.json`):** `5.339 mW` total (`3.149 mW` internal + `2.190 mW` switching + `138.7 nW` leakage).
- **Energy per ECG Heartbeat (`628` cycles = `12.56 µs` @ 50 MHz):**
  $$E_{\text{beat}} = 4.536\,\text{mW} \times 12.56\,\mu\text{s} = \mathbf{56.97\,\text{nJ/beat}}$$
  Under continuous 1 Hz (60 BPM) duty-cycled wearable screening, active inference averages only **`57 nW`** plus **`76 nW`** static leakage (`~0.13 µW` average core power), validating the wearable battery-powered use case.

---

## 5. Physical Signoff Verification & Optimization Log (`AREA 0` → `DELAY 4`)

### Physical Signoff Checklist (`t10_sky130a_final`)

| Signoff Gate | Tool & Log File | Result |
| :--- | :--- | :---: |
| **Detailed Routing DRC** | OpenROAD TritonRoute (`metrics.json`) | **`0` errors** (PASS) |
| **Magic DRC (full ruleset)** | Magic `8.3.623` ([`magic_drc.rpt`](../librelane/signoff_sky130a/magic_drc.rpt)) | **`0` violations** (PASS) |
| **KLayout DRC (FEOL+BEOL)** | KLayout `0.30.7` ([`klayout_drc.json`](../librelane/signoff_sky130a/klayout_drc.json)) | **`0` violations** (PASS) |
| **KLayout XOR (Magic vs. KLayout GDS)** | KLayout XOR (`64-checker-xor`) | **`0` differences** (PASS) |
| **Netgen LVS** | Netgen `1.5.316` ([`netgen_lvs.rpt`](../librelane/signoff_sky130a/netgen_lvs.rpt)) | **`Circuits match uniquely`** (PASS) |
| **Antenna Check** | OpenROAD + `4,105` diodes ([`manufacturability.rpt`](../librelane/signoff_sky130a/manufacturability.rpt)) | **`0` nets / `0` pins** (PASS) |

### Engineering Optimization Progression (Zero Changes to `src/`)

During `T10` bring-up, two real physical-design issues were encountered and resolved cleanly inside `librelane/config.json` without modifying a single line of `src/`:

1. **SystemVerilog Package Order (`Verilator.Lint`):** Expanding `dir::../src/*.sv` alphabetically loaded `ecg_cnn_core.sv` before `ecg_weights_pkg.sv`, triggering an IEEE 1800-2023 forward-typedef error on `ecg_state_t`. Replacing the glob with an explicit package-first `VERILOG_FILES` list solved it deterministically.
2. **Trained Requantizer Multiplier Depth (`AREA 0` → `DELAY 4` + Multi-Corner Resizer):** Replacing the placeholder `CONV_MULT = 16384` ($2^{14}$, a single wire shift) with the MIT-BIH trained `CONV_MULT = 47827` (`0xBAD3`, 10 set bits) turned `ecg_mac`'s requantizer into a multi-level constant-folded adder tree. Under `AREA 0`, Yosys/ABC synthesized a deep ripple-carry tree that suffered heavy glitching (`21.57 mW`) and `-8.15 ns` slow-corner setup slack. Switching to `DELAY 4` plus Sky130a multi-corner `RSZ_CORNERS` + `RUN_POST_GRT_RESIZER_TIMING: true` cut worst-corner total power by **4.0×** (`21.57 mW → 5.34 mW`) and boosted typical `Fmax` by **`+17.0 MHz`** (`70.3 MHz → 87.32 MHz`):

| Experiment Run | `librelane/config.json` Setting | Die Area (µm²) | Std Cells | Worst Power (mW) | `nom_tt` WNS (`Fmax`) | `max_ss` WNS (`Fmax`) | DRC / LVS / Ant |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | :---: |
| Run 1 (`AREA 0`) | `SYNTH_STRATEGY="AREA 0"`, default `tt` RSZ | `118,793` (`0.119 mm²`) | `9,241` | `21.57` | `+5.78 ns` (`70.3 MHz`) | `-8.15 ns` (`35.5 MHz`) | `0 / 0 / 0` ✅ |
| Run 2 (`DELAY 4`) | `SYNTH_STRATEGY="DELAY 4"`, default `tt` RSZ | `158,742` (`0.159 mm²`) | `12,853` | `5.34` | `+7.86 ns` (`82.4 MHz`) | `-3.50 ns` (`42.6 MHz`) | `0 / 0 / 0` ✅ |
| **Run 3 (Final)** | `DELAY 4` + multi-corner `RSZ_CORNERS` + post-GRT RSZ | **`158,742` (`0.159 mm²`)** | **`12,851`** | **`5.34`** (`4.54` tt) | **`+8.55 ns` (`87.32 MHz`)** | **`-1.96 ns` (`45.54 MHz`)** | **`0 / 0 / 0` ✅** |

---

## 6. Side-by-Side Comparison: FPGA (Intel DE1-SoC) vs. ASIC (Sky130a)

Both hardware targets synthesize the **exact same 6 SystemVerilog files in `src/`** with zero vendor primitives and zero RTL modifications. FPGA figures below are from Intel Quartus Prime Lite `25.1std.0 Build 1129` on Cyclone V `5CSEMA5F31C6` with the final DE1-SoC wrapper (`PR #11`, `fpga/reports/`, **16/16** physical board beats verified); ASIC figures are from LibreLane `v3.0.17` `t10_sky130a_final` on Sky130a (`sky130_fd_sc_hd`).

| Comparison Aspect | FPGA — Intel DE1-SoC (Cyclone V, 28 nm) | ASIC — LibreLane (Sky130a, 130 nm) | Engineering Trade-Off & Root Cause |
| :--- | :--- | :--- | :--- |
| **Logic Mapping Architecture** | Reconfigurable 6-input ALMs/LUTs, dedicated flip-flops, and hard 18×18/27×27 DSP blocks | Custom-placed CMOS standard cells (`sky130_fd_sc_hd`: `dfrtp_2`, `mux2`, `xor2`/`xnor2`, AOI/OAI) | FPGA maps `ecg_mac` multipliers into hard DSP slices; ASIC folds `CONV_MULT = 47827` directly into dedicated standard-cell logic with zero general-purpose routing fabric overhead. |
| **Resource / Cell Footprint** | **`419` ALMs** (`1.31%` of 32,070; `418.5` needed: core `343.5` + wrapper `75.0`), **`634` registers** (core `552` + wrapper `82`), **`4,096` bit BRAM (`1` M10K for demo ROM; core `0` bit)**, **`3` DSP blocks**, `1` PLL | **`6,021` synth cells** (`546` DFFs, `0` macros) → **`12,851` post-PnR stdcells** (`31,232` total incl. fill/decap/tap) | Cyclone V absorbs wrapper + 20 ms debouncers + reset sync into 82 extra registers and places the 16-beat demo ROM into 1 M10K block (`u_core` uses `0` BRAM bits); ASIC uses `546` pure `dfrtp`/`dfstp` flip-flops. |
| **Uniform Target Clock** | `50.0 MHz` (`20.0 ns` via `CLOCK_50` + PLL) | `50.0 MHz` (`20.0 ns` via `constraints.sdc`) | Identical timing target ensures apples-to-apples latency (`628` cycles = `12.56 µs` per heartbeat). |
| **Maximum Frequency ($F_{\max}$)** | **`60.96 MHz`** (Slow 1100 mV 85°C `divclk`; setup slack `+3.596 ns`, hold `+0.321 ns`; Slow 0°C `60.61 MHz` / `+3.502 ns`; worst hold `+0.172 ns` Fast 0°C) | **`87.32 MHz`** (`nom_tt_025C_1v80`, `+8.548 ns` slack) / **`45.54 MHz`** (`max_ss_100C_1v60` 100°C/1.60 V) | Despite using an older `130 nm` node vs. `28 nm` Cyclone V, the ASIC achieves **1.43× higher typical $F_{\max}$** because direct metal interconnects avoid FPGA programmable switch-matrix routing delays; at worst-case `100°C/1.60 V`, `130 nm` transistor delay makes `ss` slower than `28 nm` Cyclone V Slow 85°C. |
| **Critical Path Structure** | `u_core\|tap_q[2]` → `mac_req_en` → cascaded 2-DSP requantizer → round/ReLU/sat → MaxPool → `u_conv_pool\|fmap_mem[10][6]`, `16.203 ns` data delay (`51%` cell / `49%` IC, 10 logic levels, `fpga/reports/de1_soc_ecg.critical_path_slow85c.rpt`) | `tap_q[1]` (`dfrtp_2`) → `rq_fire` buffer tree → constant-folded `×47827` requantizer (`xor2`/`xnor2`/AOI/OAI) → `u_conv_pool.fmap_mem[16]` (`dfrtp_2`), `10.95 ns` combinational delay (`nom_tt`) | Both flows hit the exact same architectural bottleneck (`mac_req_en` → requantizer → MaxPool); FPGA hides multiplication inside 2 cascaded DSP blocks yet pays `49%` (`7.93 ns`) in programmable interconnect delay. |
| **Silicon Area / Footprint** | Fixed Cyclone V SoC die (`5CSEMA5F31C6`, `< 2%` logic utilized; massive unused silicon) | **`393.1 × 403.82 µm` (`0.159 mm²` die)**; `0.145 mm²` core at `58.40%` utilization | ASIC uses only the exact `0.159 mm²` required by `ecg_cnn_core`—orders of magnitude smaller than a discrete FPGA package, enabling miniature wearable ECG patches. |
| **Power & Energy per Beat** | Board/chip static + dynamic FPGA overhead *(Quartus Power Analyzer optional in `T09`; Cyclone V static power typically hundreds of mW)* | **`4.54 mW` typical (`5.34 mW` worst `ff` corner)** @ 50 MHz; **`75.8 nW` leakage**; **`56.97 nJ/beat`** | ASIC eliminates FPGA configuration SRAM and unused routing-switch leakage, cutting static leakage to `75.8 nW`—making coin-cell wearable operation feasible. |
| **Design Iteration & Cost** | **`09:06` (`9m 06s`)** full compile to `.sof` (`fpga/reports/de1_soc_ecg.flow.rpt`); zero NRE; ideal for rapid prototyping and live board verification (`T09`) | **~6 min** (`5m 39s`) local PnR/signoff per iteration; high tapeout NRE & months of fabrication lead time; lowest unit cost & power at volume | Classic FPGA-to-ASIC progression: prototype and validate live ECG classification on DE1-SoC first, then freeze RTL for Sky130a GDSII tapeout. |

---

## 7. Cross-PDK ASIC Comparison: SkyWater Sky130a vs. IHP SG13G2 (`T13` Bonus)

To validate that `src/` and `librelane/` are truly PDK-agnostic (not only vendor-agnostic between FPGA and ASIC), the **exact same 6 RTL files (`src/*.sv`), `librelane/config.json`, and `librelane/constraints.sdc`** were executed end-to-end on the open-source **IHP SG13G2** `130 nm` BiCMOS PDK (`sg13g2_stdcell`, nominal `1.20 V`, PDK revision `c4b8b4e5`) using LibreLane `v3.0.17`:

```bash
nix develop ~/.cache/librelane-devshell --command \
  librelane --pdk ihp-sg13g2 --run-tag t13_ihp_sg13g2_v1 librelane/config.json
```

- **Run Result:** **`80 / 80` stages PASS** on the first try (`13m 13s`), curated artifacts in [`librelane/signoff_ihp_sg13g2/`](../librelane/signoff_ihp_sg13g2/), KLayout GDSII render in [`docs/images/t13_01_klayout_gdsii_ihp_sg13g2.png`](images/t13_01_klayout_gdsii_ihp_sg13g2.png). *(The `106` Verilator lint warnings reported inside the flow are solely `%Warning-TIMESCALEMOD` on auto-generated IHP `.bb.v` blackbox stdcell wrappers lacking `` `timescale ``; `src/` remains `0` warnings.)*

### Side-by-Side 130 nm Cross-PDK Signoff Table (`50 MHz` / `20.0 ns` Target)

| Metric | SkyWater Sky130a (`sky130_fd_sc_hd`) | IHP SG13G2 (`sg13g2_stdcell`) | Delta / Engineering Takeaway |
| :--- | :---: | :---: | :--- |
| **Nominal $V_{DD}$ / Node** | `1.80 V` / `130 nm` CMOS | `1.20 V` / `130 nm` BiCMOS | Lower core supply on SG13G2, paired with faster standard cells |
| **Yosys Synth Cells / Area** | `6,021` / **`65,686.75 µm²`** | `7,049` / `98,215.32 µm²` | Sky130a HD library is **1.50× denser** post-synthesis |
| **Sequential Flip-Flops** | `546` (`21.84%` area) | `546` (`27.23%` area) | Identical architectural register count (`0` latches, `0` macros) |
| **Die Area / Core Area** | **`0.159 mm²`** / `0.145 mm²` | `0.238 mm²` / `0.217 mm²` | Sky130a die is **33.3% smaller** (`393×404` vs. `479×497 µm`) |
| **Post-PnR Stdcells / Util** | `12,851` / `58.40%` | `13,490` / `65.19%` | Both comfortably below congestion thresholds |
| **Total Wirelength** | **`226,815 µm`** | `311,904 µm` | Proportional to die perimeter and standard-cell pitch |
| **Typical Setup WNS ($F_{\max}$)** | `+8.548 ns` (`87.32 MHz`) | **`+9.116 ns` (`91.88 MHz`)** | IHP SG13G2 is **+5.2% faster** at typical corner |
| **Worst Slow Setup WNS ($F_{\max}$)** | `-1.961 ns` (`45.54 MHz`, `max_ss` 100°C/1.60 V) | **`+2.835 ns` (`58.26 MHz`, `nom_slow` 125°C/1.08 V)** | **IHP closes 50 MHz across 100% of corners** (`0` setup/hold/cap/slew violations even at 125°C) |
| **Fast Corner ($F_{\max}$)** | `143.38 MHz` (`min_ff`) | `140.13 MHz` (`nom_fast`) | Comparable peak speed |
| **Worst Hold WNS / Violations** | `+0.104 ns` / `0` (9 corners) | `+0.112 ns` / `0` (3 corners) | Clean hold closure on both PDKs |
| **Typical Power @ 50 MHz** | **`4.536 mW`** (`5.339 mW` worst `ff`) | `6.708 mW` (`8.389 mW` worst `ff`) | Sky130a HD consumes **32.4% less active power** |
| **Typical Static Leakage** | **`75.8 nW`** (`< 0.01%`) | `5,459 nW` (`5.46 µW`, `0.1%`) | Sky130a HD has **~72× lower leakage** (ideal for low-duty-cycle wearables) |
| **Energy per Beat (`12.56 µs`)** | **`56.97 nJ/beat`** | `84.26 nJ/beat` | Sky130a wins on wearable energy efficiency |
| **Worst-Case IR Drop** | **`0.288 mV` (`0.02%`)** | `3.94 mV` (`0.33%`) | Both well inside standard `< 5%` IR-drop margin |
| **DRC (DRT / Magic / KLayout)** | `0 / 0 / 0` (257 rules) | `0 / 0 / 0` (174 rules) | Both tapeout-clean |
| **XOR / Antenna / LVS** | `0` / `0` (`4,105` diodes) / **Unique match** | `0` / `0` (`5,247` diodes) / **Unique match** (`13,494` dev, `8,257` net) | **100% clean signoff on both PDKs** |

### Key Cross-PDK Conclusion

This experiment directly demonstrates the classic **PPA standard-cell library trade-off** within the same `130 nm` node:
- **SkyWater Sky130a (`sky130_fd_sc_hd`)** is the superior match for our primary **wearable ECG** priority (**Low Power & Small Area**): `33%` smaller die (`0.159 mm²`), `32%` lower active power (`4.54 mW`), and `~72×` lower static leakage (`75.8 nW` vs. `5.46 µW`), giving `~0.13 µW` average power at 60 BPM duty-cycling.
- **IHP SG13G2 (`sg13g2_stdcell`)** is the superior match when **strict worst-case timing closure** dominates: it closes `50 MHz` with **`+2.835 ns` slack (`58.26 MHz`)** even at `125°C / 1.08 V` with `0` setup, hold, max-cap, or max-slew violations across all corners—at the cost of larger cell pitch and higher leakage/dynamic power.

