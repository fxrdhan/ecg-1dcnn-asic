# Team Contribution Guide (Aplikasi Sistem Digital)

This guide defines the collaboration workflow for **Firdaus**, **Dio**, and **Mahesa** so that portable RTL development, verification, Intel DE1-SoC FPGA integration, LibreLane ASIC physical design, and report writing proceed in parallel without merge conflicts.

---

## 1. Branching & Pull Request Workflow

- Keep **`main`** clean at all times (all RTL passes lint and simulation; no broken scratch artifacts).
- Always work on a dedicated branch following these naming conventions:
  - `feat/<name>-<topic>` — new module or feature (e.g., `feat/firdaus-datapath`, `feat/dio-golden-model`, `feat/mahesa-de1soc-wrapper`)
  - `fix/<name>-<topic>` — RTL, timing, or testbench bug fixes
  - `docs/<name>-<topic>` — specifications, log analysis, or documentation updates
- Rebase onto the latest `main` (`git pull --rebase origin main`) before opening a Pull Request to minimize merge conflicts.
- Use clear Conventional Commit prefixes: `feat:`, `fix:`, `test:`, `docs:`, `refactor:`, or `chore:`.

---

## 2. Strict RTL Rules (`src/`)

Every file in `src/` must compile and synthesize identically in **Intel Quartus Prime Lite (DE1-SoC)** and **LibreLane / Yosys-slang (Sky130a)**:

1. **Zero Vendor Primitives or Memory Macros:** Never place Intel PLLs, Block RAM (`altsyncram`), SRAM macros, FPGA pin mappings, debouncers, or 7-segment drivers inside `src/`. All DE1-SoC board logic belongs strictly in `fpga/`.
2. **Synthesizable SystemVerilog Style:**
   - Use `always_ff @(posedge clk or negedge rst_n)` with non-blocking assignments (`<=`) strictly for sequential logic.
   - Use `always_comb` with blocking assignments (`=`) strictly for combinational logic, providing full defaults to guarantee **zero inferred latches**.
   - Define FSM states using `typedef enum logic [...]` (`ecg_weights_pkg::ecg_state_t`, 6 states).
3. **Mandatory Lint & Simulation Before Merge:** Every change in `src/` must pass static lint with zero errors and zero critical warnings:
   ```bash
   # Datapath leaf lint (before T06 full-core integration)
   for m in ecg_mac ecg_input_buf ecg_conv_pool ecg_fc_argmax; do
     verilator --lint-only -Wall --top-module "$m" "src/${m}.sv"
   done

   # Full-core lint (once src/ecg_cnn_core.sv is added in T06)
   verilator --lint-only -Wall --top-module ecg_cnn_core src/*.sv
   ```

---

## 3. Folder Ownership & Interface Contract

All shared parameters and top-level port contracts are locked in [`docs/spec.md`](docs/spec.md).

| Area / Directory | Primary Owner | Coordination Contract |
| :--- | :--- | :--- |
| `src/` (Datapath: MAC, Conv-Pool, FC, Argmax) | **Firdaus** | Consumes parameters and constant weights from `src/ecg_weights_pkg.sv` |
| `src/` (Control FSM & Top-Level `ecg_cnn_core.sv`) | **Dio** | Drives datapath control ports per `docs/spec.md`; binds `CONV_MULT`/`CONV_SHIFT` directly for constant folding |
| `tb/` (Python INT8 Golden Model, TB, `.vcd`) | **Dio** | Exports trained weights to `src/ecg_weights_pkg.sv`, verification vectors to `tb/`, and 16 test beats for FPGA ROM |
| `fpga/` (DE1-SoC Wrapper, `.qsf`, `.sdc`, `.sof`, video) | **Mahesa** | Instantiates `ecg_cnn_core` directly without modifying any file in `src/` |
| `librelane/` (`config.json`, Sky130a signoff, KLayout) | **Firdaus** | Runs LibreLane on the exact same `src/` files without modification |
| `docs/` (`spec.md`, log analysis, `references.bib`, images) | **All Members** | Mahesa leads specs/diagrams; Firdaus leads ASIC log & FPGA vs. ASIC analysis |

Any change to architecture parameters (`INPUT_LEN`, filter count, kernel size, quantization shift) or the 12 top-level ports of `ecg_cnn_core.sv` must be agreed upon by the team first and updated in [`docs/spec.md`](docs/spec.md) and Notion `D04`.

---

## 4. Progress Logging, Screenshots & Zotero Citations

- **Notion Progress Log:** After completing any milestone or experiment (simulation, Quartus compile, LibreLane run, or bug fix), add an entry to the **Daily Progress Log** database in the [Notion Project Hub](https://app.notion.com/p/42ef9660f77681249179c028b90f8f2c) including exact commands, measured metrics, execution screenshots, and clickable GitHub commit/PR URLs.
- **Screenshot Archive:** Store report figures and screenshots (Surfer waveforms, Golden Model plots, Quartus reports, KLayout GDSII) under `docs/images/` using the naming pattern `t<task>_<seq>_<description>.png`.
- **Google Docs Citations (Zotero IEEE):** All in-text citations and the final Bibliography must be managed automatically via **Zotero (IEEE Style)** imported from [`docs/references.bib`](docs/references.bib). Do not manually type `[1]` citation numbers or static reference lists.

---

## 5. Public Repository Hygiene

Because this repository is **public**, never commit:
- API keys, OAuth tokens, SSH keys, private network/host configs, or `.env` files.
- Large temporary build folders (`db/`, `incremental_db/`, raw Quartus scratch files, failed LibreLane `tmp/` runs, or Python `.venv/`). Keep temporary patterns excluded in `.gitignore`.
