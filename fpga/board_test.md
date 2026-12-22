# DE1-SoC Board Test (Physical Demo)

Owner: Mahesa Aria Sadiwa (101032400233). The bitstream is `fpga/output_files/de1_soc_ecg.sof`, built from `fpga/de1_soc_ecg.qpf` with `src/` unmodified.

## 1. Programming the board

1. Connect the DE1-SoC **USB-Blaster II** port (the USB-B connector next to the power jack) to the PC. Connect the 12 V power supply and switch the board on (red power button).
2. Quartus Prime Lite 25.1 → **Tools → Programmer**.
3. **Hardware Setup…** → select **DE-SoC [USB-1]** → Close. If it is not listed, install the USB-Blaster II driver from `D:\altera_lite\25.1std\quartus\drivers` (Device Manager → Update driver → Browse).
4. Click **Auto Detect**. The JTAG chain shows two devices: `5CSEMA5` (FPGA) and `SOCVHPS` (ARM HPS). If Quartus asks which device, choose **5CSEMA5**.
5. Select the `5CSEMA5` row → **Change File…** → `fpga/output_files/de1_soc_ecg.sof`. Tick **Program/Configure** → **Start**. Progress must reach **100% (Successful)**.

Command-line equivalent (from `fpga/`):

```bash
quartus_pgm -l                                              # lists the cable, e.g. "DE-SoC [USB-1]"
quartus_pgm -c "DE-SoC [USB-1]" -m jtag -o "p;output_files/de1_soc_ecg.sof@2"
```

Note that the FPGA is volatile: after a power cycle, program it again.

## 2. Test procedure (per beat)

1. Put all switches down, then press and release **KEY[0]** (reset). Expect `LEDR[6]` (PLL locked) **on**, `HEX3..HEX0` = `----`, and `HEX5..HEX4` = `00`.
2. Set **SW[3:0]** to the beat number (binary). `HEX5..HEX4` shows it in decimal.
3. Press **KEY[1]**. The inference takes 628 cycles (12.56 µs), so the result looks instantaneous.
4. Read and record:
   - `HEX3..HEX0`: `nor` = Normal, `Arr` = Arrhythmia.
   - `LEDR[9]`: on = Arrhythmia.
   - `LEDR[8]`: done.
   - `LEDR[5]`: prediction matches the label.
   - `LEDR[4:0]`: should read `11111` (sample 31).
5. Optionally flip **SW[9]** up. `HEX3..HEX0` should show `0274` (hex 628 = `cycle_count`). Flip it back down.

## 3. Expected results (golden model) and board results

SW[3:0] is shown as `SW3 SW2 SW1 SW0` (1 = up). Expected values come from `tb/golden/out/demo16_info.csv`. They are reproduced bit-exactly by `fpga/sim/tb_de1_soc_wrapper.sv` with the real core.

| Beat | SW[3:0] | MIT-BIH record (beat #) | Label | Golden score N / A | Expected HEX3..0 | Expected LEDR[9] | Board HEX3..0 | Board LEDR[9] | Board LEDR[5] | Pass |
| :-: | :-: | :-: | :-: | :-: | :-: | :-: | :-: | :-: | :-: | :-: |
| 0 | 0000 | 100 (#1112) | Normal | 3701 / −2509 | `nor` | off | `nor` | off | on | ✅ |
| 1 | 0001 | 214 (#477) | Normal | 596 / 572 | `nor` | off | `nor` | off | on | ✅ |
| 2 | 0010 | 123 (#901) | Normal | 5658 / −4959 | `nor` | off | `nor` | off | on | ✅ |
| 3 | 0011 | 221 (#1569) | Normal | 4943 / −3491 | `nor` | off | `nor` | off | on | ✅ |
| 4 | 0100 | 219 (#1832) | Normal | 4788 / −3466 | `nor` | off | `nor` | off | on | ✅ |
| 5 | 0101 | 213 (#2669) | Normal | 1925 / −31 | `nor` | off | `nor` | off | on | ✅ |
| 6 | 0110 | 103 (#326) | Normal | 2510 / −1256 | `nor` | off | `nor` | off | on | ✅ |
| 7 | 0111 | 113 (#905) | Normal | 3223 / −1983 | `nor` | off | `nor` | off | on | ✅ |
| 8 | 1000 | 213 (#2501) | Arrhythmia | −4149 / 7926 | `Arr` | on | `Arr` | on | on | ✅ |
| 9 | 1001 | 221 (#1721) | Arrhythmia | −7213 / 9473 | `Arr` | on | `Arr` | on | on | ✅ |
| 10 | 1010 | 200 (#2427) | Arrhythmia | −7151 / 2017 | `Arr` | on | `Arr` | on | on | ✅ |
| 11 | 1011 | 233 (#2184) | Arrhythmia | −9328 / 4473 | `Arr` | on | `Arr` | on | on | ✅ |
| 12 | 1100 | 222 (#1666) | Arrhythmia | 568 / 1169 | `Arr` | on | `Arr` | on | on | ✅ |
| 13 | 1101 | 228 (#1759) | Arrhythmia | −8656 / 6952 | `Arr` | on | `Arr` | on | on | ✅ |
| 14 | 1110 | 210 (#1379) | Arrhythmia | −1567 / 652 | `Arr` | on | `Arr` | on | on | ✅ |
| 15 | 1111 | 232 (#1745) | Arrhythmia | −211 / 105 | `Arr` | on | `Arr` | on | on | ✅ |

**Board result:** **16/16 beats verified correct (100%, 8/8 Normal + 8/8 Arrhythmia)**; `cycle_count` on `SW[9]` = `0274` (628 cycles, 12.56 µs at 50 MHz).

Additional checks:

| Check | Expected | Board |
| :--- | :--- | :--- |
| `LEDR[6]` after power-up / reset | on (PLL locked) | on ✅ |
| `SW[9]` view after any beat | `0274` | `0274` ✅ |
| Change `SW[3:0]` after a result | `----` (stale result hidden) | `01 ----` (LEDs retained from beat 0) ✅ |
| Press `KEY[1]` repeatedly / quickly | one result per press, no glitches | stable, no glitches ✅ |
| Press `KEY[0]` | `----`, all status LEDs off except `LEDR[6]` | `----`, only `LEDR[6]` on ✅ |

## 4. Evidence

| File | Content |
| :--- | :--- |
| `docs/images/fpga_quartus_summary.png` | Quartus Compilation Summary and Timing Analyzer (Fmax / slack) |
| `docs/images/fpga_de1soc_normal.jpg` | Board photo with a Normal result (`nor`, `LEDR[9]` off), HEX and LEDR readable |
| `docs/images/fpga_de1soc_arrhythmia.jpg` | Board photo with an Arrhythmia result (`Arr`, `LEDR[9]` on), HEX and LEDR readable |
| Demo video (10–30 s) | [Video Demo Alat Tubes Apsisdig (Google Drive)](https://drive.google.com/file/d/1JAcKSCy6k9pi_OWTX4WOh_tJd5i2KiVL/view) |

### Frames from the recorded demo

The timestamps below refer to the 21-second video included as `fpga/Demo-DE1-SoC.mp4` in the submission. Each frame is cropped to the switches and displays and rotated for readability. The display values are unchanged.

| Time | Display | Observation |
|---|---|---|
| [0.50 s](../docs/images/board_00_clear.png) | `00 ----` | No class is displayed yet. |
| [3.50 s](../docs/images/board_01_normal.png) | `01 nor` | Beat 01 is classified as Normal. |
| [4.50 s](../docs/images/board_02_change.png) | `02 ----` | Changing the index hides the previous class. |
| [9.50 s](../docs/images/board_15_arrhythmia.png) | `15 Arr` | Beat 15 is classified as Arrhythmia. |

The SW[9] reading in section 3 comes from the board test log. The archived video does not clearly show the counter. The [separate simulation capture](../docs/images/t09_01_demo.png) reproduces `0274` using the wrapper, a PLL model and a shorter debounce interval.
