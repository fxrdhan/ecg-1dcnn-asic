# ASIC Signoff Log Analysis & FPGA vs. ASIC Comparison

This analysis documents the original submission. The [revised 50 MHz layouts](../librelane/closure/README.md) have separate timing, electrical and power results.

The DE1-SoC prototype and both ASIC flows use the same six SystemVerilog sources. FPGA figures include the wrapper. LibreLane v3.0.17 figures cover only the portable core. The design meets setup and hold at 50 MHz in four FPGA conditions, six of nine Sky130a conditions and all three IHP conditions. Both ASICs exceed fanout limits.

- [Sky130a evidence](../librelane/signoff_sky130a/) and [IHP SG13G2 evidence](../librelane/signoff_ihp_sg13g2/)
- Physical implementation baseline `731d44e`. Changes to source comments and verification do not change the synthesized logic.
- **Target Clock:** `50 MHz` (`20.0 ns` period, uniform across `librelane/constraints.sdc` and Quartus DE1-SoC `CLOCK_50`)
- [Sky130a full layout](images/asic_klayout_gdsii_sky130.png), [Sky130a row and routing detail](images/sky130a_detail.png) and [IHP full layout](images/asic_klayout_gdsii_ihp_sg13g2.png)

---

## 1. Synthesis Statistics & Standard-Cell Breakdown (Yosys 0.62 + `slang`)

Source log: [`librelane/signoff_sky130a/yosys_stat.rpt`](../librelane/signoff_sky130a/yosys_stat.rpt) & [`librelane/signoff_sky130a/cell_function.rpt`](../librelane/signoff_sky130a/cell_function.rpt).

- **RTL Frontend:** `Yosys 0.62` + `slang` (`USE_SLANG: true`), `SYNTH_STRATEGY: "DELAY 4"`, `0` synthesis check errors, `0` inferred latches, `0` BRAM/SRAM/vendor macros.
- **Synthesized Gate Count:** **`6,021` cells** (`5,949` wires, `12` top-level ports / `96` port bits).
- **Synthesized Chip Area:** **`65,686.75 µm²`** (`0.0657 mm²`), of which **`14,346.26 µm²` (`21.84%`)** is sequential storage.
- **Sequential Elements:** **`546` Flip-Flops** (`545 × sky130_fd_sc_hd__dfrtp_2` + `1 × sky130_fd_sc_hd__dfstp_2`) covering:
  - `ecg_input_buf`: `256` DFFs (`32 × 8-bit` input ECG buffer)
  - `ecg_conv_pool` uses 128 DFFs for stored features (896 / 128 = 7) and eight more for the running maximum, for 136 total.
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
| Other families | 1,962 | 32.6% | 20,829.27 | 31.7% | Remaining mapped logic |
| **Total Synthesized** | **6,021** | **100.0%** | **65,686.75** | **100.0%** | **0 latches, 0 macros** |

### Post-PnR Physical Instance Breakdown (`metrics.json`)

After Clock Tree Synthesis (CTS), timing/slew repair, antenna diode insertion, tap-cell insertion, and decap/filler insertion:
- **Active Standard Cells (`design__instance__count__stdcell`):** `12,851` cells (`84,901.4 µm²`), consisting of `4,656` multi-input combinational cells, `546` sequential cells, `718` synth buffers, `101` inverters, `573` timing-repair buffers, `86` clock buffers + `7` clock inverters, `2,059` well-tap cells (`tapvpwrvgnd`), and `4,105` antenna diodes (`diode_2`).
- **Physical Fill/Decap Cells:** `18,381` cells (`14,119` decap + `4,262` filler, `60,488 µm²`).
- **Total Die Instances:** `31,232` instances filling `100%` of the `145,389 µm²` core area.

---

## 2. Static Timing Analysis (OpenSTA 2.7.0 — Pre-Route vs. Post-Route)

Source logs: [`librelane/signoff_sky130a/sta_prepnr_summary.rpt`](../librelane/signoff_sky130a/sta_prepnr_summary.rpt), [`librelane/signoff_sky130a/sta_postpnr_summary.rpt`](../librelane/signoff_sky130a/sta_postpnr_summary.rpt), [`librelane/signoff_sky130a/sta_nom_tt_top5.rpt`](../librelane/signoff_sky130a/sta_nom_tt_top5.rpt), [`librelane/signoff_sky130a/sta_nom_ss_top5.rpt`](../librelane/signoff_sky130a/sta_nom_ss_top5.rpt).

### Setup and hold at 20 ns

WS is the smallest reported slack, which can be positive. TNS sums only negative slack within a corner. The frequency estimate in MHz is 1000 / (20 − setup WS in ns). Each corner combines process, voltage, temperature and a parasitic model.

| PVT Corner | Stage | Setup WS (ns) | Setup TNS (ns) | Setup Vio | Derived $F_{\max}$ (MHz) | Hold WS (ns) | Hold Vio | Max Cap / Slew Vio |
| :--- | :---: | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| `nom_tt_025C_1v80` | Pre-PnR | `+10.8286` | `0.0000` | `0` | `109.04` | `+0.2129` | `0` | `1 / 0` |
| **`nom_tt_025C_1v80`** | **Post-PnR** | **`+8.5482`** | **`0.0000`** | **`0`** | **`87.32`** | **`+0.3101`** | **`0`** | **`0 / 0`** |
| `min_tt_025C_1v80` | Post-PnR | `+8.8199` | `0.0000` | `0` | `89.44` | `+0.3082` | `0` | `0 / 0` |
| `max_tt_025C_1v80` | Post-PnR | `+8.3290` | `0.0000` | `0` | `85.68` | `+0.3121` | `0` | `0 / 0` |
| `nom_ff_n40C_1v95` | Post-PnR | `+12.8596` | `0.0000` | `0` | `140.05` | `+0.1054` | `0` | `0 / 0` |
| `min_ff_n40C_1v95` | Post-PnR | `+13.0254` | `0.0000` | `0` | `143.38` | **`+0.1041`** | **`0`** | `0 / 0` |
| `max_ff_n40C_1v95` | Post-PnR | `+12.7177` | `0.0000` | `0` | `137.32` | `+0.1069` | `0` | `0 / 0` |
| `nom_ss_100C_1v60` | Pre-PnR | `+1.6686` | `0.0000` | `0` | `54.55` | `+0.6644` | `0` | `1 / 325` |
| `nom_ss_100C_1v60` | Post-PnR | `-1.5741` | `-153.31` | `140` | `46.35` | `+0.8841` | `0` | `0 / 1559` |
| `min_ss_100C_1v60` | Post-PnR | `-1.1115` | `-90.60` | `132` | `47.37` | `+0.8826` | `0` | `0 / 1108` |
| `max_ss_100C_1v60` | Post-PnR | `-1.9607` | `-207.54` | `140` | `45.54` | `+0.8878` | `0` | `0 / 2149` |

- **All 6 nominal/fast corners (`tt` & `ff`):** **`0` setup violations, `0` hold violations, `0` max-cap violations, `0` max-slew violations**.
- **All 9 PVT corners:** **`0` hold violations** (worst hold slack `+0.1041 ns` at `min_ff_n40C_1v95`) and **`0` max-cap violations**.
- **Slack change.** Typical setup WS falls by 2.2804 ns, from +10.8286 ns to +8.5482 ns. Placement, clock distribution, cell sizing, routing and extracted parasitics all change between these reports.
- **Slow corners.** All three 100 °C, 1.60 V cases fail setup and slew. The worst has 140 setup violations, TNS −207.541 ns and 2,149 slew violations. The Sky130a timing checker uses the `*tt*` filter. Examine the full STA summary even when that checker passes. The 45.54 MHz estimate suggests testing 45 MHz in a new run. A longer period alone leaves fanout and slew to be checked separately.

### Standard-Cell Critical Path Trace (`nom_tt_025C_1v80`)

From [`librelane/signoff_sky130a/sta_nom_tt_top5.rpt`](../librelane/signoff_sky130a/sta_nom_tt_top5.rpt):
- **Startpoint:** `_10977_` (`tap_q[1]`, `sky130_fd_sc_hd__dfrtp_2`) — kernel tap counter register in `ecg_cnn_core`
- **Endpoint:** `_11055_` (`u_conv_pool.fmap_mem[16]`, `sky130_fd_sc_hd__dfrtp_2`) — pooled feature-map bit in `ecg_conv_pool`
- **Launch clock path:** `clk` → `clkbuf_0_clk (clkbuf_16)` → `clkbuf_3_2__f_clk (clkbuf_16)` → `clkbuf_leaf_45_clk (clkbuf_8)` → `_10977_/CLK` (`0.959 ns`)
- **Launch CLK to capture D.** The path takes 10.951 ns, including 0.562 ns clock-to-Q and about 10.390 ns from Q to D. The components are rounded independently.
  1. `tap_q[1]` Q-out (`0.562 ns`) → `rq_fire` / `mac_req_en` decode (`nor3_4` → `o211ai_4`)
  2. High-fanout operand-isolation buffer distribution (`clkbuf_4` → `clkbuf_4` → `clkbuf_2` → `clkbuf_8` → `clkbuf_2` → `buf_6`) gating `req_acc` into `ecg_mac`
  3. Constant-folded `acc_reg × 47827` (`0xBAD3`, 10 active bits) partial-product reduction, 49-bit round-half-up shift (`>>> 23`), ReLU, and INT8 saturation (`xor2`/`xnor2`/`o21ai_2` → `o31a_2` → `o211ai_2` → `a31oi_4` → `a31o_2` → `a221o_2` → `a21o_4`)
  4. `ecg_conv_pool` fused MaxPool comparator & write-enable mux (`nand2_2` → `buf_4` → `a31oi_4`) → `_11055_/D`
- **Arrival vs. Required:** Data arrival `11.910 ns` vs. required time `20.458 ns` (capture clock `20.800 ns` − `0.250 ns` uncertainty + `0.045 ns` CRPR − `0.137 ns` library setup) → **Slack = `+8.548 ns` (MET)**.

---

## 3. Floorplan, Die/Core Geometry, Routing & Power-Grid Integrity (OpenROAD)

- **Die Bounding Box & Area:** `393.10 µm × 403.82 µm` = **`158,742 µm²` (`0.159 mm²`)**
- **Core Bounding Box & Area:** `381.80 µm × 380.80 µm` (`[5.52, 10.88]` to `[387.32, 391.68]`) = **`145,389 µm²` (`0.145 mm²`)**
- **Utilization.** The initial target was 45%. Placed standard-cell area divided by core area gives 58.40% after routing.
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

### Power across corners and energy per inference

- **`nom_tt_025C_1v80` (25°C, 1.80 V):** `4.536 mW` total (`75.8 nW` leakage).
- At 100 °C and 1.60 V, `nom_ss` gives 3.633 mW including 43.5 µW of leakage. This corner fails setup at the target period.
- **`max_ff_n40C_1v95` (-40°C, 1.95 V, worst dynamic corner in `metrics.json`):** `5.339 mW` total (`3.149 mW` internal + `2.190 mW` switching + `138.7 nW` leakage).
- **Energy per ECG Heartbeat (`628` cycles = `12.56 µs` @ 50 MHz):**
  **4.536236 mW × 12.56 µs = 56.98 nJ per beat** at the typical corner.
  This estimate uses the timing budget for uninterrupted input and the activity assumptions of the power report. Idle power, the board power and battery life were not measured.

---

## 5. Physical Signoff Verification & Optimization Log (`AREA 0` → `DELAY 4`)

### Physical Signoff Checklist (`librelane/signoff_sky130a/`)

| Signoff Gate | Tool & Log File | Result |
| :--- | :--- | :---: |
| **Detailed Routing DRC** | OpenROAD TritonRoute (`metrics.json`) | **`0` errors** (PASS) |
| **Magic DRC (full ruleset)** | Magic `8.3.623` ([`magic_drc.rpt`](../librelane/signoff_sky130a/magic_drc.rpt)) | **`0` violations** (PASS) |
| **KLayout DRC (FEOL+BEOL)** | KLayout `0.30.7` ([`klayout_drc.json`](../librelane/signoff_sky130a/klayout_drc.json)) | **`0` violations** (PASS) |
| **KLayout XOR** | Magic and KLayout GDS comparison in `metrics.json` | **0 differences** |
| **Netgen LVS** | Netgen `1.5.316` ([`netgen_lvs.rpt`](../librelane/signoff_sky130a/netgen_lvs.rpt)) | **`Circuits match uniquely`** (PASS) |
| **Antenna Check** | OpenROAD + `4,105` diodes ([`manufacturability.rpt`](../librelane/signoff_sky130a/manufacturability.rpt)) | **`0` nets / `0` pins** (PASS) |

### Configuration history

The first two rows below are historical summaries. The repository contains detailed reports for the final configuration.

1. **SystemVerilog Package Order (`Verilator.Lint`):** Expanding `dir::../src/*.sv` alphabetically loaded `ecg_cnn_core.sv` before `ecg_weights_pkg.sv`, triggering an IEEE 1800-2023 forward-typedef error on `ecg_state_t`. Replacing the glob with an explicit package-first `VERILOG_FILES` list solved it deterministically.
2. **Delay and area.** The trained multiplier 47827 requires a constant arithmetic network. Synthesis strategy and resizer settings changed during optimization. The maximum estimated power fell from 21.57 to 5.34 mW (75.2%), while die area grew from 0.119 to 0.159 mm². These runs do not isolate the contribution of each change or measure glitch power.

| Experiment Run | `librelane/config.json` Setting | Die Area (µm²) | Std Cells | Worst Power (mW) | `nom_tt` WS (`Fmax`) | `max_ss` WS (`Fmax`) | DRC / LVS / Ant |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | :---: |
| Run 1 (`AREA 0`) | `SYNTH_STRATEGY="AREA 0"`, default `tt` RSZ | `118,793` (`0.119 mm²`) | `9,241` | `21.57` | `+5.78 ns` (`70.3 MHz`) | `-8.15 ns` (`35.5 MHz`) | `0 / 0 / 0` |
| Run 2 (`DELAY 4`) | `SYNTH_STRATEGY="DELAY 4"`, default `tt` RSZ | `158,742` (`0.159 mm²`) | `12,853` | `5.34` | `+7.86 ns` (`82.4 MHz`) | `-3.50 ns` (`42.6 MHz`) | `0 / 0 / 0` |
| **Run 3 (Final)** | `DELAY 4` + multi-corner `RSZ_CORNERS` + post-GRT RSZ | **`158,742` (`0.159 mm²`)** | **`12,851`** | **`5.34`** (`4.54` tt) | **`+8.55 ns` (`87.32 MHz`)** | **`-1.96 ns` (`45.54 MHz`)** | **`0 / 0 / 0`** |

---

## 6. Comparing the complete FPGA with the ASIC core

[Quartus reports](../fpga/reports/) cover the core, PLL, 4,096-bit ROM, button logic and displays. The design uses 419 ALMs, 634 registers, three DSP blocks, one M10K and one PLL. The slow 85 °C estimate is 60.96 MHz and the slow 0 °C estimate is 60.61 MHz. Across four analyzed conditions the minimum setup and hold slacks are +3.502 and +0.172 ns respectively. The [slow 85 °C path](../fpga/reports/de1_soc_ecg.critical_path_slow85c.rpt) runs from `tap_q[2]` to `fmap_mem[10][6]`. Its 16.203 ns data delay includes 7.930 ns of interconnect.

The asynchronous switch inputs and static indicators have timing exceptions. Stabilize the beat selector before pressing KEY1 and hold it through completion. The [board test](../fpga/board_test.md) covers 16 selected beats and five controls. Quantitative power comparison is limited to the ASIC cores because board power was not measured.

## 7. ASIC comparison under the 20 ns constraint

| Quantity | Sky130a | IHP SG13G2 |
|---|---:|---:|
| Executed steps | 78 | 77 |
| Synthesis cells / flip-flops | 6,021 / 546 | 7,049 / 546 |
| Synthesis area (µm²) | 65,686.75 | 98,215.32 |
| Die / core area (mm²) | 0.159 / 0.145 | 0.238 / 0.217 |
| Placed standard cells / utilization | 12,851 / 58.40% | 13,490 / 65.19% |
| Wire length (µm) | 226,815 | 311,904 |
| Setup and hold met | 6/9 | 3/3 |
| Typical setup WS / estimated frequency | +8.5482 ns / 87.32 MHz | +9.1158 ns / 91.88 MHz |
| Worst setup WS / estimated frequency | −1.9607 ns / 45.54 MHz | +2.8351 ns / 58.26 MHz |
| Worst hold WS | +0.1041 ns | +0.1124 ns |
| Maximum slew / capacitance violations | 2,149 / 0 | 0 / 0 |
| Fanout violations per corner | 400 | 521 |
| Typical voltage at 25 °C | 1.80 V | 1.20 V |
| Typical power / energy per beat | 4.536236 mW / 56.98 nJ | 6.708287 mW / 84.26 nJ |
| Magic / KLayout DRC violations | 0 / 0 (257 KLayout entries) | 0 / 0 (174 KLayout entries) |
| Antenna violations / XOR differences / LVS | 0 / 0 / match | 0 / 0 / match |

Both runs skipped `RepairDesignPostGRT` and `EQY`. IHP also skipped `ResizerTimingPostGRT`. The comparison uses different libraries, supplies and sets of corners. The smaller Sky130a implementation has lower estimated typical energy. IHP has more setup margin under its tested conditions.

### IHP timing and power

The [fast pre-route corner](../librelane/signoff_ihp_sg13g2/sta_prepnr_summary.rpt) had 464 hold violations, WS −0.0638 ns and TNS −17.1139 ns. The [post-route summary](../librelane/signoff_ihp_sg13g2/sta_postpnr_summary.rpt) shows zero hold violations. At 1.08 V and 125 °C the [slow setup path](../librelane/signoff_ihp_sg13g2/sta_nom_slow_top1.rpt) goes from `_13034_` (tap_q[1]) to `_13131_` (fmap_mem[5]). Data arrives at 17.387 ns, leaving +2.8351 ns slack.

The [typical IHP power report](../librelane/signoff_ihp_sg13g2/power_nom_typ.rpt) gives 3.741890 mW internal, 2.960938 mW switching and 5.459 µW leakage. Combinational cells account for 64.4% of the total.

### Electrical limits and next experiment

[Sky130a checks](../librelane/signoff_sky130a/checks_nom.rpt) show 21 loads against a limit of 10 at `_05475_/X`. [IHP checks](../librelane/signoff_ihp_sg13g2/checks_nom.rpt) show 31 against 8 at `clkbuf_leaf_20_clk/X`. The design constraint is 10, but that IHP pin has a stricter reported limit. The counts repeat per corner and cannot be summed as unique nets.

Review clock-tree loads separately from data and control loads. Test buffer insertion and load splitting, then rerun routing, extraction, STA, power and physical checks. Pipelining the requantizer would also require new latency expectations and functional tests. The existing layouts still have the violations above.
