# Low-Power INT8 1D-CNN Hardware Accelerator for ECG Heartbeat Classification

Capstone project for **ACK3DAB3 — Digital System Applications** (*Aplikasi Sistem Digital*), Computer Engineering, Telkom University.

## Project Overview

This repository implements a **low-power 8-bit integer (INT8) 1D-CNN hardware accelerator** for binary electrocardiogram (ECG) heartbeat classification (**Normal** vs. **Arrhythmia**) trained on the MIT-BIH Arrhythmia Database.

All core inference logic is written as a **single portable SystemVerilog RTL core** (`src/`) completely free of vendor primitives (no PLLs, no Block RAMs, and no SRAM macros inside the core). As a result, the exact same RTL targets two hardware flows without modification:

1. **Physical FPGA Prototype** on an **Intel DE1-SoC** board (Cyclone V `5CSEMA5F31C6`) using Intel Quartus Prime Lite.
2. **Open-Source ASIC RTL-to-GDSII Flow** using **LibreLane** on the open **SkyWater Sky130a** PDK (`sky130_fd_sc_hd`), with optional cross-PDK evaluation on **IHP SG13G2**.

### Team Workspace Links

- **Technical Specification & Interface Contract (Read First):** [`docs/spec.md`](docs/spec.md)
- **Contribution & Git Workflow Guide:** [`CONTRIBUTING.md`](CONTRIBUTING.md)
- **LibreLane ASIC Flow Guide:** [`librelane/README.md`](librelane/README.md)
- **Notion Project Hub** (Task Tracker, Daily Progress Logs, Technical Docs `D01`–`D06`): [APSISDIG — Notion Hub](https://app.notion.com/p/42ef9660f77681249179c028b90f8f2c)
- **Final Report Draft (Google Docs):** [ACK3DAB3 Final Report — 1D-CNN INT8 ECG](https://docs.google.com/document/d/1vpX1ymqf0efkonEVKApLWnMwP-ekSHtY8SGBUZSfCTI/edit)
- **Presentation Deck (Google Slides):** [ACK3DAB3 Final Presentation — 1D-CNN INT8 ECG](https://docs.google.com/presentation/d/1Zo-T_9ZlMG2FJzepob8oXaZ7cLwUAEZvT7X6-gWyAmU/edit) *(14 slides + speaker notes)*
- **Project Google Drive** (Course Materials W1–W7 & Primary References): [APSISDIG — 1D-CNN INT8 EKG](https://drive.google.com/drive/folders/1bXI-NkoI0pWcTzwH4HNJrBrhzp0XqYd0)
- **Zotero Bibliography (IEEE BibTeX):** [`docs/references.bib`](docs/references.bib)

---

## System Architecture

### 1. Core Inference Pipeline (`src/`)

Each heartbeat segment consists of **32 signed 8-bit (`INT8`) ECG samples**. The portable core processes one beat sequentially through a 6-state synchronous Finite State Machine (`ecg_state_t`: `ST_IDLE`, `ST_LOAD`, `ST_CONV_POOL`, `ST_FC`, `ST_ARGMAX`, `ST_DONE`):

1. **Sample Loading (`ST_LOAD`):** Streams 32 `INT8` samples into a pure flip-flop register buffer (`ecg_input_buf`) using a valid/ready handshake.
2. **Fused Conv1D + ReLU + MaxPool1D (`ST_CONV_POOL`):** Reuses a single sequential `INT8` Multiply-Accumulate unit (`ecg_mac`) with constant synthesizable weights from `ecg_weights_pkg`. A low-power gated fixed-point requantizer (`req_en`) scales `INT32` accumulators back to `INT8` and feeds a fused *on-the-fly* MaxPool1D block (`ecg_conv_pool`), cutting intermediate feature-map storage by **7×** (128 flip-flops instead of 896).
3. **Fully Connected Layer (`ST_FC`):** Reuses the same `ecg_mac` unit to accumulate `INT32` class logits across the 16 pooled features for both output classes (**Normal** and **Arrhythmia**).
4. **Classification (`ST_ARGMAX` and `ST_DONE`):** Compares the signed `INT32` logits in `ecg_fc_argmax`, outputs `pred_class` along with debug logits and `cycle_count`, and asserts `done`.

### 2. Intel DE1-SoC Board Demonstration (`fpga/`)

All board-specific logic (Intel PLL from `CLOCK_50`, pin assignments, button debouncers, 7-segment display drivers, and a 16-beat ECG test ROM) lives strictly inside `fpga/` so `src/` stays 100% portable:

- **`SW[3:0]`:** Selects one of 16 real ECG heartbeat test vectors stored in the wrapper ROM (mix of Normal and Arrhythmia beats).
- **`KEY[0]` / `KEY[1]`:** System reset (`KEY[0]`) and debounced one-shot inference trigger (`KEY[1]`).
- **`HEX5..HEX0`:** Displays the classification label (`Normal` or `Arrhythmia`) and selected sample index.
- **`LEDR[9:0]`:** Displays `busy`, `done`, active sample index, and an arrhythmia alert indicator.

---

## Prerequisites & Role-Based Setup

Not every team member needs to install every tool. Clone the repository first, then install only the tools required for your role:

```bash
git clone https://github.com/fxrdhan/ecg-1dcnn-asic.git
cd ecg-1dcnn-asic
```

> **Before writing code:** Read [`docs/spec.md`](docs/spec.md) (locked 12-port `ecg_cnn_core` interface, 5 architecture parameters in `ecg_weights_pkg.sv`, and datapath/wrapper contracts) and [`CONTRIBUTING.md`](CONTRIBUTING.md) (branching, PR workflow, and strict `src/` portability rules).

### 1. Dio — Golden Model, Control FSM & Testbench (`T04`, `T06`, `T07`)

Install **Python 3.10+** and open-source RTL simulation tools (**Verilator**, **Icarus Verilog**, **Surfer**). Intel Quartus and Nix/LibreLane are **not** required.

- **Python Environment (MIT-BIH INT8 Golden Model):**
  ```bash
  # Linux / macOS / WSL2
  python3 -m venv .venv && source .venv/bin/activate
  pip install -r tb/requirements.txt

  # Windows PowerShell
  python -m venv .venv
  .\.venv\Scripts\Activate.ps1
  pip install -r tb/requirements.txt
  ```
- **RTL Simulator & Waveform Viewer:**
  - **Windows (recommended via WSL2 Ubuntu):** `sudo apt update && sudo apt install -y verilator iverilog` (or download the standalone [YosysHQ OSS CAD Suite](https://github.com/YosysHQ/oss-cad-suite-build/releases) for native Windows) and install [Surfer](https://surfer-project.org/) to view `.vcd` waveforms.
  - **macOS (Homebrew):** `brew install verilator icarus-verilog surfer`

### 2. Mahesa — Intel DE1-SoC FPGA Integration (`T02`, `T03`, `T08`, `T09`)

Install Intel FPGA tools on Windows or Linux. Nix and LibreLane are **not** required.

- **Intel Quartus Prime Lite Edition** with **Cyclone V (`5CSEMA5F31C6`)** device support enabled.
- **Intel FPGA USB-Blaster II Driver** (bundled with Quartus) for flashing `.sof` bitstreams onto the physical DE1-SoC board.
- *(Optional for local practice without hardware)* **DESim** or **Icarus Verilog** for wrapper pre-board simulation.

### 3. Firdaus — Core Datapath & LibreLane ASIC Flow (`T05`, `T10`, `T11`)

- **Verilator `5.054`**, **Icarus Verilog `13.0`**, and **Surfer `0.7.0`** for static lint and datapath unit verification.
- **Determinate Nix** (package manager on macOS/Linux/WSL2, not NixOS) configured with the FOSSi binary cache (`https://nix-cache.fossi-foundation.org`), **LibreLane `v3.0.17`**, and PDK **`sky130A`** (`sky130_fd_sc_hd`). See [`librelane/README.md`](librelane/README.md) for full run and KLayout commands.

### Quick Verification Commands (Run Before Opening a PR)

```bash
# 1. Static lint on datapath modules (must pass with 0 warnings, 0 errors)
for m in ecg_mac ecg_input_buf ecg_conv_pool ecg_fc_argmax; do
  verilator --lint-only -Wall --top-module "$m" "src/${m}.sv"
done

# 2. Run the datapath unit testbench (target: PASS 755/755 checks)
iverilog -g2012 -o /tmp/tb_datapath.vvp \
  src/ecg_weights_pkg.sv src/ecg_mac.sv src/ecg_input_buf.sv \
  src/ecg_conv_pool.sv src/ecg_fc_argmax.sv tb/tb_datapath_unit.sv
vvp /tmp/tb_datapath.vvp

# 3. Full-core lint (once src/ecg_cnn_core.sv is merged in T06)
# verilator --lint-only -Wall --top-module ecg_cnn_core src/*.sv
```

---

## Repository Structure

The directory layout follows the course RTL-to-GDSII deliverable structure:

| Directory | Contents | Target Window |
| :--- | :--- | :--- |
| `src/` | Portable core RTL in SystemVerilog (zero vendor primitives) | Days 1–3 |
| `tb/` | Python INT8 Golden Model (`tb/golden/`), `requirements.txt`, self-checking testbenches, and `.vcd` waveforms | Days 3–4 |
| `fpga/` | Intel DE1-SoC wrapper (PLL & I/O), pin/timing constraints, `.sof` bitstream, Quartus reports, and demo video | Days 5–6 |
| `librelane/` | `config.json`, `constraints.sdc`, and final LibreLane run artifacts (GDSII, Yosys/OpenSTA/OpenROAD logs) | Days 7–9 |
| `docs/` | Technical specification (`spec.md`), Zotero BibTeX (`references.bib`), screenshots (`images/`), log analysis, and slides | Days 10–14 |

---

## Team Members & Responsibilities

### 1. Firdaus Arif Ramadhani (`101032300131`)
**Primary Role:** Physical Design & Core Datapath Lead
- **Technical Ownership:** Core datapath modules in `src/` (`ecg_weights_pkg.sv`, `ecg_mac.sv`, `ecg_input_buf.sv`, `ecg_conv_pool.sv`, `ecg_fc_argmax.sv`), LibreLane Sky130a signoff (`0 DRC`, LVS clean, timing closure), KLayout GDSII inspection, and optional cross-PDK comparison (`IHP SG13G2`).
- **Report & Demo:** Chapter III (PPA priorities), Chapter V (datapath & LibreLane config), Chapter VI (Yosys/OpenSTA/OpenROAD log analysis & FPGA vs. ASIC comparison), and live KLayout GDSII walkthrough.

### 2. Dio Al Iqbal Framoko (`101032400060`)
**Primary Role:** Verification, Golden Model & FSM Lead
- **Technical Ownership:** MIT-BIH dataset preprocessing and bit-exact Python INT8 Golden Model in `tb/golden/`, exporting weights to `src/ecg_weights_pkg.sv`, Control FSM and top-level integration (`src/ecg_cnn_core.sv`), self-checking testbench (`tb/tb_ecg_cnn_core.sv`), Verilator lint, and `.vcd` waveforms.
- **Report & Demo:** Chapter II (SystemVerilog/FSM & 1D-CNN INT8 theory), Chapter IV (FSM diagram, transition table, Golden Model), Chapter VI (testbench verification & accuracy), and waveform presentation.

### 3. Mahesa Aria Sadiwa (`101032400233`)
**Primary Role:** FPGA Integration & System Documentation Lead
- **Technical Ownership:** System specification (`docs/spec.md`), Intel DE1-SoC wrapper (`fpga/de1_soc_wrapper.sv` with PLL, debouncer, 7-segment driver, 16-beat ROM), pin/timing constraints, Quartus Prime Lite compilation (resource summary, Fmax, `.sof`), live physical board demonstration and video, and system block/hierarchy diagrams.
- **Report & Demo:** Chapter I–II (digital flow & FPGA architecture), Chapter IV (block diagram & separate Core/Wrapper port tables), Chapter V (DE1-SoC wrapper), Chapter VI (FPGA resource/Fmax report), Chapter VII, and live DE1-SoC hardware demo.

---

## Two-Week Sprint Plan (Dec 6–20, 2026)

| Window | Primary Focus | Parallel Team Execution |
| :--- | :--- | :--- |
| **Days 1–3** *(Dec 6–8)* | Toolchain setup, spec lock, Golden Model & Core RTL | Firdaus sets up Nix/LibreLane and builds datapath RTL; Dio builds MIT-BIH INT8 Golden Model and Control FSM; Mahesa sets up Quartus, diagrams, interface tables, and DE1-SoC wrapper skeleton. |
| **Days 4–6** *(Dec 9–11)* | Full RTL verification & physical DE1-SoC demo | Dio completes self-checking testbench, lint, and `.vcd`; Mahesa compiles Quartus bitstream (Fmax, resources, `.sof`) and runs live DE1-SoC demo; Firdaus prepares and validates `librelane/config.json`. |
| **Days 7–9** *(Dec 12–14)* | LibreLane ASIC signoff & log analysis | Firdaus runs Sky130a signoff (`0 DRC`, LVS clean), captures KLayout GDSII, and optional cross-PDK run; Dio cross-checks STA & accuracy; Mahesa builds side-by-side FPGA vs. ASIC table. |
| **Days 10–13** *(Dec 15–18)* | Final report & presentation slides | All members write assigned chapters in parallel (target ≥ 30 body pages, IEEE citations via Zotero, all mandatory figures/tables). |
| **Day 14** *(Dec 19–20)* | Repository freeze & dress rehearsal | Final audit of all GitHub deliverables, DE1-SoC + KLayout live demo check, and Q&A rehearsal. |

---

## Project Deliverable Checklist

- [x] Core datapath RTL (`T05`, [PR #1](https://github.com/fxrdhan/ecg-1dcnn-asic/pull/1), [PR #5](https://github.com/fxrdhan/ecg-1dcnn-asic/pull/5)): `ecg_weights_pkg.sv`, `ecg_mac.sv`, `ecg_input_buf.sv`, `ecg_conv_pool.sv`, `ecg_fc_argmax.sv` — 755/755 unit checks PASS, Quartus 25.1 & Yosys Sky130a clean
- [x] LibreLane v3.0.17 configuration (`T10` prep, [PR #2](https://github.com/fxrdhan/ecg-1dcnn-asic/pull/2)): `librelane/config.json` and `librelane/constraints.sdc` validated
- [x] In-repo architecture & interface specification (`docs/spec.md`) and Zotero BibTeX (`docs/references.bib`)
- [x] Python INT8 Golden Model on MIT-BIH (`T04`, [PR #7](https://github.com/fxrdhan/ecg-1dcnn-asic/pull/7)): De Chazal DS1→DS2 (`86.4%` INT8 DS2, `99.57%` Float/INT8 agreement), trained weights exported to `src/ecg_weights_pkg.sv` + `demo16.csv`
- [x] Control FSM & top-level `src/ecg_cnn_core.sv` (`T06`, [PR #6](https://github.com/fxrdhan/ecg-1dcnn-asic/pull/6)) + full-core self-checking testbench & `.vcd` (`T07`, [PR #8](https://github.com/fxrdhan/ecg-1dcnn-asic/pull/8)): 289/289 beats PASS (Icarus & Verilator), strict Verilator `-Wall` 0 warnings
- [x] Intel DE1-SoC wrapper, Quartus resource/Fmax report, `.sof`, and physical board test (`T08`–`T09`, [PR #11](https://github.com/fxrdhan/ecg-1dcnn-asic/pull/11)): `419` ALMs (`1.31%`), `634` registers, `4,096` bit ROM (`1` M10K; core `0` bit), `3` DSP, `60.96 MHz` Slow 85°C (`+3.596 ns` setup, `+0.321 ns` hold), `16/16` beats PASS + `5/5` control checks (`0` lines changed in `src/`; [demo video](https://drive.google.com/file/d/1JAcKSCy6k9pi_OWTX4WOh_tJd5i2KiVL/view))
- [x] Full-core LibreLane Sky130a signoff (`T10`, [PR #9](https://github.com/fxrdhan/ecg-1dcnn-asic/pull/9)): `0` Magic/KLayout DRC, Netgen LVS clean, `0` Antenna, `87.32 MHz` typical (`4.54 mW`, `0.159 mm²` die), KLayout GDSII render + [`docs/log_analysis.md`](docs/log_analysis.md) (`T11`)
- [x] *(Optional Bonus)* Cross-PDK comparison: Sky130a vs. IHP SG13G2 (`T13`): `80/80` LibreLane stages PASS (`0` Magic/KLayout DRC, Netgen LVS clean, `0` Antenna, `0` setup/hold/cap/slew violations across all 3 corners including `125°C/1.08 V` at `58.26 MHz`, `91.88 MHz` typical, `6.71 mW`, `0.238 mm²` die) — artifacts in [`librelane/signoff_ihp_sg13g2/`](librelane/signoff_ihp_sg13g2/) & analysis in [`docs/log_analysis.md`](docs/log_analysis.md#7-cross-pdk-asic-comparison-skywater-sky130a-vs-ihp-sg13g2-t13-bonus)
- [x] Standalone Verilog-2001 subsystem packages under [`tugas/`](tugas/) ([PR #13](https://github.com/fxrdhan/ecg-1dcnn-asic/pull/13))
- [x] Final report ([Google Docs](https://docs.google.com/document/d/1vpX1ymqf0efkonEVKApLWnMwP-ekSHtY8SGBUZSfCTI/edit): 116 pages / 46 body pages across Bab I–VII + Daftar Pustaka + Lampiran A–E, 12/12 figures including [PR #14](https://github.com/fxrdhan/ecg-1dcnn-asic/pull/14) and original Bab II literature figures, 4/4 auto-generated TOCs refreshed with 0 page mismatches, 65 in-text / 119 total live Zotero IEEE links across `[1]`–`[14]`, 0 placeholders) and [presentation deck](https://docs.google.com/presentation/d/1Zo-T_9ZlMG2FJzepob8oXaZ7cLwUAEZvT7X6-gWyAmU/edit) ([`docs/slide_outline.md`](docs/slide_outline.md), 14/14 slides with speaker notes & all figures, 0 placeholders) (`T12`)
- [ ] Live demo & Q&A rehearsal (DE1-SoC board + KLayout GDSII + slides, `T12`)

---

## Contribution Rules Summary

Full workflow details are documented in [`CONTRIBUTING.md`](CONTRIBUTING.md):

- **Branch & PR:** Develop on feature branches (`feat/<name>-<topic>`, `fix/<name>-<topic>`, `docs/<name>-<topic>`) and merge to `main` via Pull Request.
- **Strict `src/` Portability:** Zero PLLs, BRAMs, SRAM macros, or vendor primitives inside `src/`. Use `always_ff` (`<=`), `always_comb` (`=`), `typedef enum` FSMs, zero latches, and clean Verilator lint.
- **Progress Logs & Evidence:** Record every completed milestone in the **Daily Progress Log (Notion)** with commands, measured metrics, screenshots in `docs/images/`, and GitHub commit/PR URLs.
- **Report Citations:** Manage all Google Docs citations and Bibliography automatically with **Zotero (IEEE Style)** using [`docs/references.bib`](docs/references.bib).
