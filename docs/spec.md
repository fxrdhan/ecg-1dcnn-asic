# System Technical Specification & Interface Contract

This contract covers the six shared SystemVerilog sources, the board wrapper and the verification data. The core has 12 ports carrying 96 bits.

---

## 1. Real-Use Case & PPA Priorities

- **Scope.** The core classifies a preprocessed 32-sample beat. Python supplies the window, resampling, normalization and quantization. Sensor acquisition and R-peak detection are outside the prototype.
- **Clock.** FPGA and ASIC constraints target 50 MHz (20 ns). Setup and hold pass together in 4/4 FPGA, 6/9 Sky130a and 3/3 IHP SG13G2 conditions. Both ASIC runs have fanout violations.
- **Budget.** At 50 MHz the nominal 628-cycle core budget is 12.56 µs, about 23,885 times shorter than a 300 ms reference interval. This excludes preprocessing, input stalls and board controls.
- **PPA priorities**
  1. Reduce switching with integer arithmetic, a shared MAC and operand isolation on the requantizer.
  2. Fuse convolution, ReLU and pooling. Stored feature values occupy 128 bits versus 896 bits before pooling. The running maximum uses eight additional bits. The portable core uses no memory macro.
  3. Check timing, electrical limits and physical verification separately. See [post-route evidence](log_analysis.md).

---

## 2. Five-Parameter Architecture Contract (`src/ecg_weights_pkg.sv`)

All architectural dimensions, FSM enum states, quantization constants, and lookup functions live in [`src/ecg_weights_pkg.sv`](../src/ecg_weights_pkg.sv):

| Parameter / Function | Default Value | Width / Type | Contract Notes |
| :--- | :--- | :--- | :--- |
| `INPUT_LEN` | `32` | `int` (`IN_ADDR_W = 5`) | 32 signed `INT8` ECG samples (`-128..127`) per heartbeat (256 flip-flops in `ecg_input_buf`) |
| `CONV_FILTERS`, `KERNEL_SIZE` | `4`, `5` | `FILT_W = 2`, `KERN_W = 3` | `CONV_OUT_LEN = 28`; 20 constant Conv1D weight bytes + 4 `INT32` biases |
| `POOL_SIZE`, `POOL_OUT_LEN` | `7`, `4` | `FC_IN_LEN = 16`, `FC_ADDR_W = 4` | Fused MaxPool1D (4 temporal bins per filter = 128 flip-flops in `ecg_conv_pool`) |
| `CONV_MULT`, `CONV_SHIFT` | `16'd47827`, `5'd23` | unsigned `logic [15:0]`, `logic [4:0]` | The trained scale ≈ 0.005701464 is approximated by 47827 / 2²³ ≈ 0.005701423. Conv1D uses ReLU and saturates to 0…127. |
| `NUM_CLASSES` | `2` | `int` | Binary screening: `1'b0` = Normal, `1'b1` = Arrhythmia (32 FC weight bytes + 2 `INT32` biases) |
| `get_conv_weight`, `get_conv_bias`, `get_fc_weight`, `get_fc_bias` | `automatic` functions | `unique case` | **Preserve all parameter names and function signatures** when exporting trained MIT-BIH weights from Python |

The core binds both constants at elaboration. A historical 4.56× area reduction came from an isolated MAC experiment with multiplier 16384 and shift 16. Only the trained pair above applies to this core.

---

## 3. Portable Core Top-Level Port Contract (`src/ecg_cnn_core.sv`)

The top-level module name referenced by `librelane/config.json` (`DESIGN_NAME`), the full-core testbench, and the FPGA wrapper is **`ecg_cnn_core`**.

| Port Name | Direction | Width | SystemVerilog Type | Function |
| :--- | :---: | :---: | :--- | :--- |
| `clk` | Input | 1 | `logic` | Synchronous core clock (50 MHz from DE1-SoC PLL wrapper or LibreLane SDC) |
| `rst_n` | Input | 1 | `logic` | Asynchronous active-low reset. Release synchronously to the core clock in the surrounding system. |
| `start` | Input | 1 | `logic` | 1-cycle start pulse to begin a new inference session (from `ST_IDLE` or `ST_DONE`) |
| `sample_in` | Input | 8 | `logic signed [7:0]` | Quantized `INT8` ECG input sample streamed sequentially |
| `sample_valid` | Input | 1 | `logic` | Indicates `sample_in` is valid on the rising clock edge |
| `sample_ready` | Output | 1 | `logic` | High (`1`) while the core is ready to accept input samples (`ST_LOAD`) |
| `busy` | Output | 1 | `logic` | High (`1`) during active processing (`ST_LOAD`, `ST_CONV_POOL`, `ST_FC`, `ST_ARGMAX`) |
| `done` | Output | 1 | `logic` | High (`1`) when classification outputs are valid (`ST_DONE`) |
| `pred_class` | Output | 1 | `logic` | Predicted class: `1'b0` = Normal, `1'b1` = Arrhythmia |
| `score_normal` | Output | 32 | `logic signed [31:0]` | Raw `INT32` Normal class logit for bit-exact verification and debugging |
| `score_arrhythmia` | Output | 32 | `logic signed [31:0]` | Raw `INT32` Arrhythmia class logit for bit-exact verification and debugging |
| `cycle_count` | Output | 16 | `logic [15:0]` | Inclusive cycle count, modulo 65,536. Sample when `done` is high. |

The accepting edge sets the count to one. With no stalls, 1 + 32 LOAD + 561 CONV_POOL + 33 FC + 1 ARGMAX = **628** (627 intervals between accepting and completing edges). Each LOAD cycle with `sample_valid=0` adds one. The last exact count is 65,535 at 64,907 stalls. At 64,908 stalls the counter returns to zero and the scores remain valid. An external monitor must count long gaps if the total can exceed 65,535.

**Hard Portability Rule:** Zero Intel PLLs, BRAMs, SRAM macros, FPGA pins, debouncers, or 7-segment logic are allowed inside `src/`.

---

## 4. Six-State Control FSM Contract (`ecg_state_t` — Owner: Dio)

The enum definition is already provided in `ecg_weights_pkg::ecg_state_t`:

| Current State | Encoding | Transition Condition | Next State | Control & Datapath Activity |
| :--- | :---: | :--- | :--- | :--- |
| `ST_IDLE` | `3'd0` | `start == 1'b1` | `ST_LOAD` | Clear counters and accumulators; `sample_ready=0`, `busy=0`, `done=0` |
| `ST_LOAD` | `3'd1` | `wr_addr_q == 31 && sample_valid` | `ST_CONV_POOL` | `sample_ready=1`, `busy=1`; write 32 `INT8` samples into `ecg_input_buf` |
| `ST_CONV_POOL` | `3'd2` | `conv_last_q` after 560 MAC issues | `ST_FC` | Drive `ecg_mac` (kernel 5), `req_en` + `relu_en`, and fused MaxPool (`ecg_conv_pool`, window 7) |
| `ST_FC` | `3'd3` | `fc_last_q` after 32 MAC issues | `ST_ARGMAX` | Accumulate `INT32` logits for Normal (`class_sel=0`) and Arrhythmia (`class_sel=1`) via `ecg_mac` |
| `ST_ARGMAX` | `3'd4` | 1-cycle compare completes | `ST_DONE` | Assert `argmax_en` on `ecg_fc_argmax` to latch final `pred_class` |
| `ST_DONE` | `3'd5` | `start == 1'b1` | `ST_LOAD` | `done=1`, `busy=0`; hold `pred_class`, class logits, and `cycle_count` until next trigger |

IDLE, LOAD, CONV_POOL, FC and DONE each hold their state until the listed condition is true. These five self-loops and six changes of state give 11 normal transitions. Asynchronous reset returns any state to IDLE. A start pulse while busy is ignored. A high start sampled in DONE starts another inference. Pulse it for one cycle to avoid unintended restarts.

---

## 5. Datapath Sub-Module Interfaces (`src/`)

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

## 6. Intel DE1-SoC Wrapper Contract (`fpga/de1_soc_wrapper.sv` — Owner: Mahesa)

- **Target Device:** Intel Cyclone V **`5CSEMA5F31C6`** (Terasic DE1-SoC).
- **Strict Separation:** Instantiate `ecg_cnn_core` directly without editing any file inside `src/`.
- **Physical Board Peripheral Mapping:**

| DE1-SoC Physical Port | Direction | Width | Function |
| :--- | :---: | :---: | :--- |
| `CLOCK_50` | Input | 1 | On-board 50 MHz oscillator (`PIN_AF14`) feeding the Intel PLL IP inside the wrapper |
| `KEY[1:0]` | Input | 2 | `KEY[0]` = active-low reset; `KEY[1]` = start trigger (must pass through debouncer + 1-cycle pulse generator) |
| `SW[9:0]` | Input | 10 | Bits 3…0 select beat 00…15. Keep these asynchronous switches stable before KEY1 through completion. Bit 9 selects the cycle display. Bits 8…4 are unused. |
| `LEDR[9:0]` | Output | 10 | From bit 9 down through bit 5, arrhythmia, done, busy, PLL lock and label match. Bits 4…0 hold the last sample index. |
| `HEX5..HEX0` | Output | 6 × 7 | HEX5…4 show the selected decimal beat. HEX3…0 show `nor` or `Arr` for a valid matching selection, otherwise dashes. SW9 high shows hexadecimal cycles (`0274` for 628). |

---

## 7. Python Golden Model Export Contract (`tb/golden/` — Owner: Dio)

The Python training and quantization pipeline in `tb/golden/` must export three verified artifacts:
1. **RTL Weights & Quantization Package:** Update `CONV_MULT`, `CONV_SHIFT`, `get_conv_weight`, `get_conv_bias`, `get_fc_weight`, and `get_fc_bias` in `src/ecg_weights_pkg.sv` while preserving all parameter names and function signatures.
2. **Testbench Verification Vectors (`tb/`):** Text/hex vectors containing 32-sample `INT8` ECG beats paired with bit-exact expected `pred_class`, `score_normal`, and `score_arrhythmia` (`INT32`) for `tb/tb_ecg_cnn_core.sv`.
3. **16-Beat FPGA Demo ROM Set (`fpga/`):** 8 verified Normal + 8 verified Arrhythmia beats (with ground-truth labels and expected scores) for Mahesa's DE1-SoC wrapper ROM.

### Regenerate the final fixtures

From the repository root with the training dependencies installed, set `MITDB` to the directory holding the original records. This sequence replaces the exported model and test data. For an evaluation-only training run, use `--no-export` and skip regeneration.

```bash
OMP_NUM_THREADS=1 python3 tb/golden/train_golden.py --data "$MITDB" --epochs 40 --seed 2026
python3 tb/golden/gen_core_vectors.py
python3 fpga/scripts/gen_demo_rom.py --csv tb/golden/out/demo16.csv --info tb/golden/out/demo16_info.csv
python3 tb/verify.py
```

Final integration uses 19 directed, 150 seeded random and 120 labeled beats (60 per class). The separate board ROM selects eight correct examples per class from 14 records. Use `--synthetic` only with a separate `--out-dir` for experiments. If the RTL or the ROM changes, rebuild and recheck the associated physical results before reusing them.
