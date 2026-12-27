# Low-Power INT8 1D-CNN Hardware Accelerator for ECG Heartbeat Classification

Capstone project for **Digital System Applications** (*Aplikasi Sistem Digital*), Computer Engineering, Telkom University.

## Project Overview

This repository implements a **low-power 8-bit integer (INT8) 1D-CNN hardware accelerator** for binary electrocardiogram (ECG) heartbeat classification (**Normal** vs. **Arrhythmia**) trained on the MIT-BIH Arrhythmia Database.

All core inference logic is written as a **single portable SystemVerilog RTL core** (`src/`) completely free of vendor primitives (no PLLs, no Block RAMs, and no SRAM macros inside the core). As a result, the exact same RTL targets two hardware flows without modification:

1. **Physical FPGA Prototype** on an **Intel DE1-SoC** board (Cyclone V `5CSEMA5F31C6`) using Intel Quartus Prime Lite.
2. **Open-Source ASIC RTL-to-GDSII Flow** using **LibreLane** on the open **SkyWater Sky130a** PDK (`sky130_fd_sc_hd`), with cross-PDK evaluation on **IHP SG13G2**.

### Submission and evidence

- [Visual evidence and source logs](docs/evidence/README.md) · [Project logbook on Notion](https://harmless-port-162.notion.site/APSISDIG-Akselerator-1D-CNN-INT8-EKG-FPGA-ASIC-42ef9660f77681249179c028b90f8f2c) · [Literature and equations](https://harmless-port-162.notion.site/42ef9660f776816bbcb8cb4bee112c06) · [Demo guide](https://harmless-port-162.notion.site/42ef9660f77681648a14e0c7a6221f44)

- [Submission index](docs/submission.md) · [Report](https://docs.google.com/document/d/1vpX1ymqf0efkonEVKApLWnMwP-ekSHtY8SGBUZSfCTI/edit) · [Slides](https://docs.google.com/presentation/d/1Zo-T_9ZlMG2FJzepob8oXaZ7cLwUAEZvT7X6-gWyAmU/edit) · [Board video](https://drive.google.com/file/d/1JAcKSCy6k9pi_OWTX4WOh_tJd5i2KiVL/view)
- [Interface specification](docs/spec.md) · [FPGA instructions](fpga/README.md) · [ASIC instructions](librelane/README.md) · [Log analysis and comparison](docs/log_analysis.md)
- [Presentation notes and live demo](docs/slide_outline.md) · [References](docs/references.bib) · [Contribution guide](CONTRIBUTING.md)

### Verified results and limits

| Test | Result | Interpretation |
|---|---|---|
| [INT8 on DS2](docs/evidence/training.txt) | 86.37% accuracy, 54.10% sensitivity, 90.34% specificity | The 90% accuracy target was missed. The model detected 2,946 of 5,445 labeled arrhythmias. |
| [RTL regression](docs/evidence/regression.txt) | 755/755 unit checks and 289/289 integration cases in both Icarus and Verilator | Both signed scores and the class agree with the reference, including 31 classification errors on the 120 annotated test cases. |
| [Board](fpga/board_test.md) | 16 selected beats and five controls passed | The examples were selected from correct predictions. This test checks the board interface. |
| [Physical checks](librelane/closure/README.md) | Both ASICs pass Magic and KLayout DRC, LVS, XOR and antenna checks | All tested corners meet setup, hold, slew, capacitance and fanout limits. The estimates cover the core only. |

| At 50 MHz | DE1-SoC with wrapper | Sky130a core | IHP SG13G2 core |
|---|---:|---:|---:|
| Setup and hold met | 4/4 | 9/9 | 3/3 |
| Worst setup slack | +3.502 ns | +1.2955 ns | +3.6265 ns |
| Worst hold slack | +0.172 ns | +0.1036 ns | +0.1368 ns |
| Lowest estimated frequency limit | 60.61 MHz | 53.46 MHz | 61.07 MHz |
| Fanout violations per corner | — | 0 | 0 |
| Typical power / energy per beat | Unmeasured | 5.335744 mW / 67.02 nJ | 7.053290 mW / 88.59 nJ |

The core accepts preprocessed samples. At 50 MHz its uninterrupted budget is 628 cycles (12.56 µs), including the accepting edge. Power is estimated for each ASIC at its own typical operating point. No idle power or battery life was measured.

The table uses the [revised physical implementation](librelane/closure/README.md). Typical power increased by 17.6% on Sky130a and 5.1% on IHP. The [original submission analysis](docs/log_analysis.md) retains the earlier results. See the [updated presentation notes](docs/slide_50mhz.md) for slides 10–14 and A9–A10.

---

## System Architecture

### 1. Core Inference Pipeline (`src/`)

Each heartbeat segment consists of **32 signed 8-bit (`INT8`) ECG samples**. The portable core processes one beat sequentially through a 6-state synchronous Finite State Machine (`ecg_state_t`: `ST_IDLE`, `ST_LOAD`, `ST_CONV_POOL`, `ST_FC`, `ST_ARGMAX`, `ST_DONE`):

1. **Sample Loading (`ST_LOAD`):** Streams 32 `INT8` samples into a pure flip-flop register buffer (`ecg_input_buf`) using a valid/ready handshake.
2. **Fused Conv1D + ReLU + MaxPool1D (`ST_CONV_POOL`):** Reuses a single sequential `INT8` Multiply-Accumulate unit (`ecg_mac`) with constant synthesizable weights from `ecg_weights_pkg`. A low-power gated fixed-point requantizer (`req_en`) scales `INT32` accumulators back to `INT8` and feeds a fused *on-the-fly* MaxPool1D block (`ecg_conv_pool`), cutting intermediate feature-map storage by **7×** (896 to 128 bits for the stored features, plus eight bits for the running maximum).
3. **Fully Connected Layer (`ST_FC`):** Reuses the same `ecg_mac` unit to accumulate `INT32` class logits across the 16 pooled features for both output classes (**Normal** and **Arrhythmia**).
4. **Classification (`ST_ARGMAX` and `ST_DONE`):** Compares the signed `INT32` logits in `ecg_fc_argmax`, outputs `pred_class` along with debug logits and `cycle_count`, and asserts `done`.

### 2. Intel DE1-SoC Board Demonstration (`fpga/`)

All board-specific logic (Intel PLL from `CLOCK_50`, pin assignments, button debouncers, 7-segment display drivers, and a 16-beat ECG test ROM) lives strictly inside `fpga/` so `src/` stays 100% portable:

- **`SW[3:0]`:** Selects one of 16 real ECG heartbeat test vectors stored in the wrapper ROM (hold stable before KEY1 through completion).
- **`KEY[0]` / `KEY[1]`:** System reset (`KEY[0]`) and debounced one-shot inference trigger (`KEY[1]`).
- **`HEX5..HEX0`:** HEX5…4 show the decimal beat index. HEX3…0 show the result or, with SW9 high, hexadecimal cycles (`0274` for 628).
- **`LEDR[9:0]`:** Displays `busy`, `done`, last accepted sample index, and an arrhythmia alert indicator.

---

## Prerequisites & Role-Based Setup

Not every team member needs to install every tool. Clone the repository first, then install only the tools required for your role:

```bash
git clone https://github.com/fxrdhan/ecg-1dcnn-asic.git
cd ecg-1dcnn-asic
```

> **Before writing code:** Read [`docs/spec.md`](docs/spec.md) (locked 12-port `ecg_cnn_core` interface, 5 architecture parameters in `ecg_weights_pkg.sv`, and datapath/wrapper contracts) and [`CONTRIBUTING.md`](CONTRIBUTING.md) (branching, PR workflow, and strict `src/` portability rules).

### 1. Dio — Golden Model, Control FSM & Testbench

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

### 2. Mahesa — Intel DE1-SoC FPGA Integration

Install Intel FPGA tools on Windows or Linux. Nix and LibreLane are **not** required.

- **Intel Quartus Prime Lite Edition** with **Cyclone V (`5CSEMA5F31C6`)** device support enabled.
- **Intel FPGA USB-Blaster II Driver** (bundled with Quartus) for flashing `.sof` bitstreams onto the physical DE1-SoC board.
- *(Optional for local practice without hardware)* **DESim** or **Icarus Verilog** for wrapper pre-board simulation.

### 3. Firdaus — Core Datapath & LibreLane ASIC Flow

- **Verilator `5.054`**, **Icarus Verilog `13.0`**, and **Surfer `0.7.0`** for static lint and datapath unit verification.
- **Determinate Nix** (package manager on macOS/Linux/WSL2, not NixOS) configured with the FOSSi binary cache (`https://nix-cache.fossi-foundation.org`), **LibreLane `v3.0.17`**, and PDK **`sky130A`** (`sky130_fd_sc_hd`). See [`librelane/README.md`](librelane/README.md) for full run and KLayout commands.

### Reproduce the verification

Run from the repository root with Python 3.10+, Icarus Verilog, Verilator, Make and a C++ toolchain. The checked-in vectors and model package are sufficient for the regression. See [model export](docs/spec.md#regenerate-the-final-fixtures) for training from raw records.

```bash
verilator --lint-only -Wall --top-module ecg_cnn_core src/ecg_weights_pkg.sv src/ecg_mac.sv src/ecg_input_buf.sv src/ecg_conv_pool.sv src/ecg_fc_argmax.sv src/ecg_cnn_core.sv
python3 tb/verify.py
bash fpga/sim/demo.sh
```

The runner uses a temporary directory. It regenerates six fixtures, runs lint, tests the core on both simulators, exercises the wrapper under Icarus and checks that deliberate failures return nonzero status. `REJECT` lines indicate expected failures. The stub checks the wrapper protocol only. The final line must read `PASS: complete regression including intentional failures`.

For the interactive demonstration enter `0`, `15`, `16`, `17`, then `99` on separate lines. It drives the real RTL with a simulated PLL and shortened debounce. See [hardware programming](fpga/README.md#programming) for the physical board.

### Supplemental full-DS2 check

The report and slides use the 289-case SystemVerilog regression. A [separate Verilator check](docs/evidence/ds2_rtl.txt) also streams all 49,696 DS2 beats through the unchanged core without stalls. The driver counts clock edges independently and checks the 16-bit output. Python compares both scores and the class to NumPy using the saved quantization parameters, then compares predictions to annotations.

To reproduce this check on Linux, WSL or macOS, install [the Python dependencies](tb/requirements.txt), supply the [MIT-BIH v1.0.0 records](https://physionet.org/content/mitdb/1.0.0/) and set `MITDB` to their directory. No training step is required.

```bash
python3 tb/verify_ds2.py --data "$MITDB"
```

---

## Team Members & Responsibilities

### 1. Firdaus Arif Ramadhani (`101032300131`)
**Primary Role:** Physical Design & Core Datapath Lead
- **Technical Ownership:** Core datapath modules in `src/` (`ecg_weights_pkg.sv`, `ecg_mac.sv`, `ecg_input_buf.sv`, `ecg_conv_pool.sv`, `ecg_fc_argmax.sv`), LibreLane Sky130a physical verification and timing analysis, KLayout GDSII inspection, and cross-PDK comparison (`IHP SG13G2`).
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

## Evaluation scope

DS1 supplies 18 training and four validation recordings. All 22 DS1 recordings are used for calibration. DS2 contains 49,696 beats from 22 test recordings. Records 201 and 202 share a subject across the split. Removing 202 in a separate sensitivity analysis leaves 47,560 beats and gives 85.87% accuracy and 54.36% sensitivity.

The original evaluation has 39,977 true negatives, 4,274 false positives, 2,499 false negatives and 2,946 true positives. Positive predictive value is 40.80% and balanced accuracy is 72.22%. Always predicting Normal would achieve 89.04% accuracy with zero sensitivity. The prototype classifies supplied windows and has no clinical validation.

The [regression](tb/verify.py) checks external behavior separately from the [training results](tb/golden/out/metrics.json). The latter include 99.57% agreement between floating-point and INT8 predictions. The [subsystem assignments](tugas/README.md) have separate Verilog-2001 implementations and metrics.
