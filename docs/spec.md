# System Technical Specification & Interface Contract

This document is the in-repository single source of truth for **Firdaus (Datapath & LibreLane)**, **Dio (Golden Model, FSM & Testbench)**, and **Mahesa (DE1-SoC Wrapper & Quartus)** so parallel work across separate machines remains 100% port- and parameter-compatible.

---

## 1. Real-Use Case & PPA Priorities

- **Target Application:** Ultra-low-power 1D-CNN `INT8` co-processor for continuous on-device arrhythmia screening in battery-powered wearable ECG monitors (ECG patch / portable Holter).
- **Uniform Target Clock:** **50 MHz (`20.0 ns`)** across both Intel DE1-SoC FPGA timing constraints and `librelane/constraints.sdc` (may be scaled uniformly to 25 MHz if needed for timing closure).
- **Real-Time Margin:** Sequential inference takes ~600–700 clock cycles (~12–14 µs at 50 MHz), whereas physiological human heartbeat intervals span 300–1,000 ms (60–200 BPM), providing a **> 20,000× real-time margin**.
- **PPA Optimization Order:**
  1. **Low Power:** Integer-only `INT8` arithmetic (zero FPU), single time-multiplexed MAC unit, and operand-isolated requantizer gated by `req_en`.
  2. **Small Area:** Fused Conv1D-ReLU-MaxPool1D (7× fewer feature-map flip-flops), constant-folded weights, and zero BRAM/SRAM macros.
  3. **Controlled Performance:** Clean positive setup/hold slack (`WNS >= 0 ns`) at 50 MHz.

---

## 2. Five-Parameter Architecture Contract (`src/ecg_weights_pkg.sv`)

All architectural dimensions, FSM enum states, quantization constants, and lookup functions live in [`src/ecg_weights_pkg.sv`](../src/ecg_weights_pkg.sv):

| Parameter / Function | Default Value | Width / Type | Contract Notes |
| :--- | :--- | :--- | :--- |
| `INPUT_LEN` | `32` | `int` (`IN_ADDR_W = 5`) | 32 signed `INT8` ECG samples (`-128..127`) per heartbeat (256 flip-flops in `ecg_input_buf`) |
| `CONV_FILTERS`, `KERNEL_SIZE` | `4`, `5` | `FILT_W = 2`, `KERN_W = 3` | `CONV_OUT_LEN = 28`; 20 constant Conv1D weight bytes + 4 `INT32` biases |
| `POOL_SIZE`, `POOL_OUT_LEN` | `7`, `4` | `FC_IN_LEN = 16`, `FC_ADDR_W = 4` | Fused MaxPool1D (4 temporal bins per filter = 128 flip-flops in `ecg_conv_pool`) |
| `CONV_MULT`, `CONV_SHIFT` | `16'd16384`, `5'd16` *(placeholder)* | `logic [15:0]`, `logic [4:0]` | Integer-only rescaling (Jacob et al., CVPR 2018): `M = 2^(-CONV_SHIFT) * CONV_MULT` |
| `NUM_CLASSES` | `2` | `int` | Binary screening: `1'b0` = Normal, `1'b1` = Arrhythmia (32 FC weight bytes + 2 `INT32` biases) |
| `get_conv_weight`, `get_conv_bias`, `get_fc_weight`, `get_fc_bias` | `automatic` functions | `unique case` | **Preserve all parameter names and function signatures** when exporting trained MIT-BIH weights from Python (`T04`) |

> **Area Optimization Note for `T06` (Dio):** Inside `src/ecg_cnn_core.sv`, tie `ecg_mac.mult_in` directly to `CONV_MULT` and `ecg_mac.shift_in` directly to `CONV_SHIFT` from `ecg_weights_pkg`. Constant folding cuts `ecg_mac` Sky130a cell area by **4.56×** (verified in `T05` Yosys synthesis).

---

## 3. Portable Core Top-Level Port Contract (`src/ecg_cnn_core.sv`)

The top-level module name referenced by `librelane/config.json` (`DESIGN_NAME`), the full-core testbench (`T07`), and the FPGA wrapper (`T08`) is **`ecg_cnn_core`**.

| Port Name | Direction | Width | SystemVerilog Type | Function |
| :--- | :---: | :---: | :--- | :--- |
| `clk` | Input | 1 | `logic` | Synchronous core clock (50 MHz from DE1-SoC PLL wrapper or LibreLane SDC) |
| `rst_n` | Input | 1 | `logic` | Active-low asynchronous reset for all registers and FSM state |
| `start` | Input | 1 | `logic` | 1-cycle start pulse to begin a new inference session (from `ST_IDLE` or `ST_DONE`) |
| `sample_in` | Input | 8 | `logic signed [7:0]` | Quantized `INT8` ECG input sample streamed sequentially |
| `sample_valid` | Input | 1 | `logic` | Indicates `sample_in` is valid on the rising clock edge |
| `sample_ready` | Output | 1 | `logic` | High (`1`) while the core is ready to accept input samples (`ST_LOAD`) |
| `busy` | Output | 1 | `logic` | High (`1`) during active processing (`ST_LOAD`, `ST_CONV_POOL`, `ST_FC`, `ST_ARGMAX`) |
| `done` | Output | 1 | `logic` | High (`1`) when classification outputs are valid (`ST_DONE`) |
| `pred_class` | Output | 1 | `logic` | Predicted class: `1'b0` = Normal, `1'b1` = Arrhythmia |
| `score_normal` | Output | 32 | `logic signed [31:0]` | Raw `INT32` Normal class logit for bit-exact verification and debugging |
| `score_arrhythmia` | Output | 32 | `logic signed [31:0]` | Raw `INT32` Arrhythmia class logit for bit-exact verification and debugging |
| `cycle_count` | Output | 16 | `logic [15:0]` | Exact clock cycle count elapsed from `start` until `done` |

**Hard Portability Rule:** Zero Intel PLLs, BRAMs, SRAM macros, FPGA pins, debouncers, or 7-segment logic are allowed inside `src/`.

---

## 4. Six-State Control FSM Contract (`ecg_state_t` — Owner: Dio `T06`)

The enum definition is already provided in `ecg_weights_pkg::ecg_state_t`:

| Current State | Encoding | Transition Condition | Next State | Control & Datapath Activity |
| :--- | :---: | :--- | :--- | :--- |
| `ST_IDLE` | `3'd0` | `start == 1'b1` | `ST_LOAD` | Clear counters and accumulators; `sample_ready=0`, `busy=0`, `done=0` |
| `ST_LOAD` | `3'd1` | `wr_addr == 31 && sample_valid` | `ST_CONV_POOL` | `sample_ready=1`, `busy=1`; write 32 `INT8` samples into `ecg_input_buf` |
| `ST_CONV_POOL` | `3'd2` | All 4 filters × 28 positions done | `ST_FC` | Drive `ecg_mac` (kernel 5), `req_en` + `relu_en`, and fused MaxPool (`ecg_conv_pool`, window 7) |
| `ST_FC` | `3'd3` | 2 classes × 16 pooled features done | `ST_ARGMAX` | Accumulate `INT32` logits for Normal (`class_sel=0`) and Arrhythmia (`class_sel=1`) via `ecg_mac` |
| `ST_ARGMAX` | `3'd4` | 1-cycle compare completes | `ST_DONE` | Assert `argmax_en` on `ecg_fc_argmax` to latch final `pred_class` |
| `ST_DONE` | `3'd5` | `start == 1'b1` | `ST_LOAD` | `done=1`, `busy=0`; hold `pred_class`, class logits, and `cycle_count` until next trigger |

---

## 5. Datapath Sub-Module Interfaces (`src/` — Completed in `T05`)

These four modules are already implemented, lint-clean, and verified (755/755 checks PASS) for direct instantiation inside `src/ecg_cnn_core.sv`:

1. **`ecg_input_buf` (`src/ecg_input_buf.sv`):**
   - Write interface (`ST_LOAD`): `clr_en`, `wr_en`, `wr_addr[4:0]`, `wr_data[7:0]` (signed).
   - Combinational read interface (`ST_CONV_POOL`): `rd_addr[4:0]`, `rd_data[7:0]` (signed).
2. **`ecg_mac` (`src/ecg_mac.sv`):**
   - Accumulator control: `acc_clear`, `acc_load`, `bias_in[31:0]` (signed), `mac_en`, `a_in[7:0]` (signed), `b_in[7:0]` (signed).
   - Timing note: `acc_load` and `mac_en` can be asserted **simultaneously** on tap `k == 0` to compute `acc_q <= bias_in + (a_in * b_in)` in one cycle.
   - Low-power gated requantizer: `req_en` (assert only when capturing a Conv1D output), `relu_en` (`1` for Conv1D), `mult_in[15:0]` (tie to `CONV_MULT`), `shift_in[4:0]` (tie to `CONV_SHIFT`).
   - Outputs: `acc_out[31:0]` (raw `INT32` for FC/Argmax), `q_out[7:0]` (requantized saturated `INT8` for `ecg_conv_pool`).
3. **`ecg_conv_pool` (`src/ecg_conv_pool.sv`):**
   - Fused MaxPool1D control (`ST_CONV_POOL`): `clr_en`, `pool_init` (first sample of pool window), `pool_update` (subsequent samples), `pool_commit` (final sample of pool window; combinable with `pool_update` with zero extra cycles), `wr_idx[3:0]` (`{filter_idx[1:0], pool_bin[1:0]}`), `conv_val_in[7:0]` (from `ecg_mac.q_out`).
   - Combinational read interface (`ST_FC`): `rd_idx[3:0]`, `rd_data[7:0]` (signed), `pool_max_dbg[7:0]`.
4. **`ecg_fc_argmax` (`src/ecg_fc_argmax.sv`):**
   - Control: `score_clear`, `latch_en`, `class_sel` (`0` = Normal, `1` = Arrhythmia), `acc_in[31:0]` (from `ecg_mac.acc_out`), `argmax_en`.
   - Outputs: `score_normal[31:0]`, `score_arrhythmia[31:0]`, `pred_class`, `score_margin[31:0]`.
   - Python equivalence note: comparison uses strict `score_arrhythmia > score_normal` to match `np.argmax([score_normal, score_arrhythmia])` identically.

---

## 6. Intel DE1-SoC Wrapper Contract (`fpga/de1_soc_wrapper.sv` — Owner: Mahesa `T08`)

- **Target Device:** Intel Cyclone V **`5CSEMA5F31C6`** (Terasic DE1-SoC).
- **Strict Separation:** Instantiate `ecg_cnn_core` directly without editing any file inside `src/`.
- **Physical Board Peripheral Mapping:**

| DE1-SoC Physical Port | Direction | Width | Function |
| :--- | :---: | :---: | :--- |
| `CLOCK_50` | Input | 1 | On-board 50 MHz oscillator (`PIN_AF14`) feeding the Intel PLL IP inside the wrapper |
| `KEY[1:0]` | Input | 2 | `KEY[0]` = active-low reset; `KEY[1]` = start trigger (must pass through debouncer + 1-cycle pulse generator) |
| `SW[3:0]` | Input | 4 | Selects 1 of 16 real ECG test beats (Normal & Arrhythmia) from the wrapper test ROM |
| `LEDR[9:0]` | Output | 10 | Displays `busy`, `done`, active sample index, and arrhythmia warning LED (`pred_class == 1'b1`) |
| `HEX5..HEX0` | Output | 6 × 7 | Active-low 7-segment displays showing classification result (`Normal` / `Arrhythmia`) and sample index |

---

## 7. Python Golden Model Export Contract (`tb/golden/` — Owner: Dio `T04`)

The Python training and quantization pipeline in `tb/golden/` must export three verified artifacts:
1. **RTL Weights & Quantization Package:** Update `CONV_MULT`, `CONV_SHIFT`, `get_conv_weight`, `get_conv_bias`, `get_fc_weight`, and `get_fc_bias` in `src/ecg_weights_pkg.sv` while preserving all parameter names and function signatures.
2. **Testbench Verification Vectors (`tb/`):** Text/hex vectors containing 32-sample `INT8` ECG beats paired with bit-exact expected `pred_class`, `score_normal`, and `score_arrhythmia` (`INT32`) for `tb/tb_ecg_cnn_core.sv`.
3. **16-Beat FPGA Demo ROM Set (`fpga/`):** 8 verified Normal + 8 verified Arrhythmia beats (with ground-truth labels and expected scores) for Mahesa's DE1-SoC wrapper ROM.
