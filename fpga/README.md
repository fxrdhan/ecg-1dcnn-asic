# Intel DE1-SoC Wrapper (`fpga/`)

Board wrapper that runs the portable `ecg_cnn_core` from `src/` on a Terasic DE1-SoC (Cyclone V `5CSEMA5F31C6`). Every board-specific item (PLL, debouncers, demo ROM, 7-segment and LED logic) lives in `fpga/`. **No file in `src/` is modified** (`git diff main -- src` is empty).

Owner: Mahesa Aria Sadiwa (101032400233), FPGA Integration & Documentation Lead.

## Files

| File | Purpose |
| :--- | :--- |
| `de1_soc_wrapper.sv` | Top level: PLL, KEY[0] reset, KEY[1] start, 16-beat sample feeder, LEDs, 7-segment |
| `de1_soc_pll.sv` | `altera_pll` 50 MHz → 50 MHz (pass-through model under `SIMULATION`) |
| `de1_soc_debounce.sv` | 2-FF synchroniser + 20 ms debouncer → debounced level + 1-cycle press pulse |
| `de1_soc_seg7_pkg.sv` | Active-low 7-segment encoder (hex digits, `n o r A -`) |
| `ecg_demo_rom.sv` | 16 × 32 INT8 beat ROM (`$readmemh`, registered read → one M10K) + label ROM |
| `ecg_demo_rom.hex`, `ecg_demo_labels.mem` | ROM contents from the trained MIT-BIH demo set (`scripts/gen_demo_rom.py`) |
| `de1_soc_ecg.qpf`, `.qsf`, `.sdc` | Quartus project, device and pin assignments, 50 MHz timing constraints |
| `output_files/de1_soc_ecg.sof` | Bitstream, ready to program |
| `reports/` | Quartus flow, fitter, timing and critical-path reports of the committed `.sof` |
| `sim/tb_de1_soc_wrapper.sv` | Self-checking wrapper testbench (real core or stub) |
| `sim/ecg_demo_expected.hex` | Golden-model `pred`/scores for the 16 demo beats, used by the testbench |
| `sim/ecg_cnn_core_stub.sv` | Simulation-only stand-in for `ecg_cnn_core` (long compute phase) |
| `board_test.md` | Programming guide, test procedure and 16-beat board result table |

## Architecture

```
CLOCK_50 ─► altera_pll (50 MHz) ─► clk ──────────────────────────────┐
KEY[0] ─► debounce (CLOCK_50) ─► PLL reset, ─► 2-FF reset sync ─► rst_n│
                                  & pll_locked                         │
KEY[1] ─► debounce ─► press pulse ─► start (only when idle)            ▼
SW[3:0] ─► beat select ─► demo ROM (M10K, 16 × 32 INT8) ─► sample_in ─► ecg_cnn_core (src/, unmodified)
                                                         sample_valid      │ pred_class, scores,
LEDR[9:0], HEX5..HEX0 ◄── status / 7-segment decode ◄──────────────────────┘ busy, done, cycle_count
```

- **Reset:** KEY[0] is debounced on `CLOCK_50`, which keeps running while the PLL is held in reset. The debounced level resets the PLL. The core reset is asserted asynchronously and released synchronously, only once the PLL has locked.
- **Start:** KEY[1] is debounced into a single-cycle pulse. The pulse is ignored while the core is busy or still being fed.
- **Feeder:** on `start` it streams the 32 samples of the selected beat with `sample_valid` held high, one per cycle and with no gaps. The ROM address comes from the next-state counters, so the registered M10K read is already ready on the following cycle.
- **Inference time:** 628 cycles from `start` to `done`, which is 12.56 µs at 50 MHz.

## Board controls

| Control | Function |
| :--- | :--- |
| `KEY[0]` | Reset (active-low, debounced) |
| `KEY[1]` | Run inference on the selected beat (debounced, ignored while busy) |
| `SW[3:0]` | Beat select 0–15 (beats 0–7 Normal, 8–15 Arrhythmia) |
| `SW[9]` | `HEX3..HEX0` show `cycle_count` in hex (`0274` = 628) instead of the result |
| `LEDR[9]` | Arrhythmia warning (`pred_class == 1`) |
| `LEDR[8]` / `LEDR[7]` | `done` / `busy` |
| `LEDR[6]` | PLL locked |
| `LEDR[5]` | Prediction matches the ROM ground-truth label |
| `LEDR[4:0]` | Index of the last sample accepted by the core (`11111` after a run) |
| `HEX5..HEX4` | Selected beat number (00–15) |
| `HEX3..HEX0` | `nor` (Normal) / `Arr` (Arrhythmia) for the classified beat, `----` otherwise |

The result is shown only while `SW[3:0]` still selects the beat that was classified, so a stale result is never displayed for another beat.

## Demo ROM

The ROM holds the 16-beat demo set exported by the golden model: `tb/golden/out/demo16.csv`, with labels, MIT-BIH records and golden scores in `tb/golden/out/demo16_info.csv`. It contains 8 Normal and 8 Arrhythmia beats from 14 MIT-BIH records (records 213 and 221 each contribute one Normal and one Arrhythmia beat), each classified correctly by the INT8 model. Each beat in `ecg_demo_rom.hex` is preceded by a comment naming its record and golden scores. To regenerate it:

```bash
python fpga/scripts/gen_demo_rom.py --csv tb/golden/out/demo16.csv --info tb/golden/out/demo16_info.csv
```

With no arguments, the generator uses both committed CSV files and creates the output directories. For experiments only, use `--synthetic --out-dir build/stub`. Synthetic beats cannot replace the board ROM through this option.

## Live demonstration

From the repository root run `bash fpga/sim/demo.sh` with Icarus Verilog 13. The terminal drives the actual board wrapper and CNN in simulation. The PLL uses a pass-through model and debounce is shortened. Each selection settles SW, presses KEY1 and displays the simulated LED and HEX pins. The scores come from internal signals. This exercise does not reprogram a board.

1. Wait for LEDR[6]. Enter `0` to see `00 nor` and scores 3701 / −2509.
2. Enter `15` to see `15 Arr` and scores −211 / 105.
3. Enter `16` to toggle SW[9] and see `0274` (628 decimal). Enter `17` for KEY[0] reset and `99` to exit.
4. On hardware, release KEY[0], wait for PLL lock, lower SW[9], set SW[3:0] and allow the switches to settle **before** pressing KEY[1]. Hold the selection until done. KEY debounce does not synchronize the multi-bit selector. The timing constraints exclude SW, so a switch transition near start can corrupt the first ROM read. A general external interface would require synchronized, validated input shared between the address and the index.


## Simulation (Icarus Verilog ≥ 12)

From the repository root:

```bash
mkdir -p build
iverilog -g2012 -DSIMULATION -o build/tb_wrap.vvp \
    src/ecg_weights_pkg.sv src/ecg_mac.sv src/ecg_input_buf.sv src/ecg_conv_pool.sv \
    src/ecg_fc_argmax.sv src/ecg_cnn_core.sv \
    fpga/de1_soc_seg7_pkg.sv fpga/de1_soc_pll.sv fpga/de1_soc_debounce.sv \
    fpga/ecg_demo_rom.sv fpga/de1_soc_wrapper.sv fpga/sim/tb_de1_soc_wrapper.sv
vvp build/tb_wrap.vvp          # add +vcd to dump tb_de1_soc_wrapper.vcd
```

Result: `PASS: DE1-SoC wrapper, 16 beats, 0 errors.` For every beat the testbench checks the following:

- **Start pulse:** exactly one reaches the core, despite button bounce and a second press while busy.
- **Samples:** all 32 are streamed in order with no stall cycles.
- **Golden model:** `pred_class`, `score_normal` and `score_arrhythmia` match `fpga/sim/ecg_demo_expected.hex` bit-exactly, and the prediction matches the label (16/16). The elapsed clock edges and `cycle_count` are checked independently against 628.
- **Board outputs:** the LEDs, the `nor`/`Arr` display, the `SW[9]` cycle-count view, and stale-result hiding.

After the 16 beats it also tests KEY[0]:

- A glitch shorter than the debounce window must not disturb a running inference. This check fails if the KEY[0] debouncer is removed.
- A bouncy KEY[0] press during an inference must return everything to idle.
- The next inference must still match the golden model.

To use the stub core instead, add `-DSTUB_CORE` and replace the six `src/` files with `src/ecg_weights_pkg.sv fpga/sim/ecg_cnn_core_stub.sv`.

## Quartus compile results

Open `fpga/de1_soc_ecg.qpf` in Quartus Prime Lite and run **Compile Design**, or from `fpga/`:

```bash
quartus_sh --flow compile de1_soc_ecg
```

The project reads the six core files straight from `../src/`, with `ecg_weights_pkg.sv` first, followed by the wrapper files.

Results of the committed bitstream, taken from `reports/`:

- Tool: **Quartus Prime Lite 25.1std.0 Build 1129**.
- Device: `5CSEMA5F31C6`.
- Flow: **0 errors**, 21 warnings (listed below).

| Metric | Value | Source |
| :--- | :--- | :--- |
| Logic utilization | **419 / 32,070 ALMs (1 %)** | `de1_soc_ecg.fit.summary` |
| Total registers | **634** | `de1_soc_ecg.fit.summary` |
| Block memory bits | **4,096 / 4,065,280 (< 1 %)**, 1 / 397 RAM blocks (M10K) | `de1_soc_ecg.fit.summary` |
| DSP blocks | **3 / 87 (3 %)** | `de1_soc_ecg.fit.summary` |
| PLLs | 1 / 6 (17 %) | `de1_soc_ecg.fit.summary` |
| Pins | 65 / 457 (14 %) | `de1_soc_ecg.fit.summary` |
| **Fmax, Slow 1100mV 85C** (core clock) | **60.96 MHz** (constraint 50 MHz) | `de1_soc_ecg.sta.rpt` |
| Fmax, Slow 1100mV 0C (core clock) | 60.61 MHz | `de1_soc_ecg.sta.rpt` |
| **Setup slack, Slow 1100mV 85C** | **+3.596 ns** (TNS 0.000) | `de1_soc_ecg.sta.summary` |
| Setup slack, worst corner (Slow 1100mV 0C) | +3.502 ns | `de1_soc_ecg.sta.summary` |
| **Hold slack, Slow 1100mV 85C** | **+0.321 ns** (TNS 0.000) | `de1_soc_ecg.sta.summary` |
| Hold slack, worst corner (Fast 1100mV 0C) | +0.172 ns | `de1_soc_ecg.sta.summary` |
| Recovery / removal slack, Slow 85C | +13.141 ns / +0.825 ns | `de1_soc_ecg.sta.summary` |

All timing is met at every corner.

**Critical path** (Slow 1100mV 85C; `reports/de1_soc_ecg.critical_path_slow85c.rpt`):

- From `ecg_cnn_core|tap_q[2]` (FSM tap counter) to `ecg_conv_pool|fmap_mem[10][6]`.
- 10 logic levels, data delay 16.203 ns, clock skew −0.121 ns, slack +3.596 ns.
- The path runs through:
  1. the MAC request enable (`mac_req_en`);
  2. the requantization multiply `acc × CONV_MULT`, split across two DSP blocks (`Mult1~mult_llmac` → `Mult1~mult_hlmac`, about 5.2 ns);
  3. the rounding adder and the ReLU/saturation logic (`q_out`);
  4. the MaxPool compare (`next_max`), into the feature-map register.

It is the overlapped requant → pool step of the core. The wrapper logic is not on it: the `CLOCK_50` domain, where the KEY[0] debouncer runs, has 16.3 ns of setup slack.

**Warnings (21):**

| Warning(s) | Cause | Effect |
| :--- | :--- | :--- |
| 6 × 10030 | ROM write ports have no driver | Expected for a `$readmemh` ROM |
| 1 × 10259 | Constant overflow at `src/ecg_mac.sv:122` (`-8'sd128`) | In `src/`, left untouched |
| 13024 | HEX segments stuck at VCC | Blank segments |
| 21074 | `SW[8:4]` unused | — |
| 15714 | Outputs use the default drive strength and slew rate | Defaults are fine for LEDs and 7-segment displays |
| 177007 | No PLL compensation mode set | Quartus compensates all PLL clocks by default |
| 12241 | Unused debug or unconnected outputs, info severity: `score_margin`, debouncer `level`/`press` | Removed by synthesis |
| 292013 | LogicLock is a licensed feature | — |

None affects function or timing.

## Programming

See [`board_test.md`](board_test.md). In short, from `fpga/`:

```bash
quartus_pgm -c "DE-SoC [USB-1]" -m jtag -o "p;output_files/de1_soc_ecg.sof@2"   # device 2 = FPGA on the DE1-SoC JTAG chain
```

The pin map in `de1_soc_ecg.qsf` (65 pins: CLOCK_50, KEY, SW, LEDR, HEX0–HEX5, 3.3-V LVTTL) follows the Terasic DE1-SoC User Manual / golden top.

## Board test result

Verified on the physical DE1-SoC board (`de1_soc_ecg.sof` programmed over USB-Blaster II, `5CSEMA5` device 2):

- **Classification accuracy:** **16/16 (100%)** — 8/8 Normal (`nor`, `LEDR[9]` off) and 8/8 Arrhythmia (`Arr`, `LEDR[9]` on), matching the INT8 golden model and ROM labels (`LEDR[5]` on for all 16 beats).
- **Latency on hardware:** `SW[9]` reads `0274` hex (**628 cycles**, **12.56 µs** at 50 MHz).
- **Control checks:** PLL lock (`LEDR[6]` on after reset), stale-result hiding (`HEX3..HEX0` shows `----` when `SW[3:0]` changes before `KEY[1]`), debounced `KEY[1]` under rapid presses (no glitches), and `KEY[0]` reset (`----`, only `LEDR[6]` on) all passed.
- **Evidence:** [`docs/images/fpga_quartus_summary.png`](../docs/images/fpga_quartus_summary.png), [`docs/images/fpga_de1soc_normal.jpg`](../docs/images/fpga_de1soc_normal.jpg), [`docs/images/fpga_de1soc_arrhythmia.jpg`](../docs/images/fpga_de1soc_arrhythmia.jpg), and [demo video (Google Drive)](https://drive.google.com/file/d/1JAcKSCy6k9pi_OWTX4WOh_tJd5i2KiVL/view).

The full 16-beat table and check log are in [`board_test.md`](board_test.md).
