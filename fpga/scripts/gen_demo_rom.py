#!/usr/bin/env python3
"""Membangkitkan berkas ROM demo DE1-SoC (ecg_demo_rom.hex, labels.mem, expected.hex).

Penulis: Mahesa Aria Sadiwa (101032400233)
"""

from __future__ import annotations

import argparse
import csv
import math
from pathlib import Path

NUM_BEATS = 16
BEAT_LEN = 32
FPGA_DIR = Path(__file__).resolve().parent.parent


def clamp_i8(x: float) -> int:
    return max(-128, min(127, int(round(x))))


def gauss(t: float, mu: float, sigma: float) -> float:
    return math.exp(-0.5 * ((t - mu) / sigma) ** 2)


def synthetic_beats() -> list[tuple[int, list[int]]]:
    """Bangkitkan 8 detak sintetis QRS sempit (Normal) dan 8 detak lebar/terbalik (PVC)."""
    beats = []
    for k in range(8):
        amp, shift = 90 + 4 * k, (k % 3) - 1
        s = [clamp_i8(12 * gauss(t, 7 + shift, 2.0)          # P wave
                      - 15 * gauss(t, 14 + shift, 0.8)      # Q
                      + amp * gauss(t, 16 + shift, 1.0)     # R
                      - 25 * gauss(t, 18 + shift, 0.8)      # S
                      + 20 * gauss(t, 25 + shift, 2.5))     # T wave
             for t in range(BEAT_LEN)]
        beats.append((0, s))
    for k in range(8):
        amp, shift = 70 + 5 * k, (k % 3) - 1
        sign = -1 if k % 2 else 1
        s = [clamp_i8(sign * amp * gauss(t, 15 + shift, 3.0)  # wide QRS
                      - sign * 35 * gauss(t, 24 + shift, 3.0))  # discordant T
             for t in range(BEAT_LEN)]
        beats.append((1, s))
    return beats


def csv_beats(path: Path) -> list[tuple[int, list[int]]]:
    """Baca dan validasi rentang 16 detak INT8 dari ekspor CSV model acuan."""
    beats = []
    with path.open(newline="") as f:
        for row_no, row in enumerate(csv.reader(f), start=1):
            if not row or row[0].strip().startswith("#"):
                continue
            vals = [int(v) for v in row]
            if len(vals) != BEAT_LEN + 1:
                raise SystemExit(f"{path}:{row_no}: expected {BEAT_LEN + 1} values, got {len(vals)}")
            label, samples = vals[0], vals[1:]
            if label not in (0, 1):
                raise SystemExit(f"{path}:{row_no}: label must be 0 or 1")
            if any(not -128 <= s <= 127 for s in samples):
                raise SystemExit(f"{path}:{row_no}: sample outside INT8 range")
            beats.append((label, samples))
    if len(beats) != NUM_BEATS:
        raise SystemExit(f"{path}: expected {NUM_BEATS} beats, got {len(beats)}")
    return beats


def info_rows(path: Path, beats: list[tuple[int, list[int]]]) -> list[dict]:
    """Muat metadata acuan dan pastikan label cocok dengan urutan CSV detak."""
    with path.open(newline="") as f:
        rows = list(csv.DictReader(f))
    if len(rows) != NUM_BEATS:
        raise SystemExit(f"{path}: expected {NUM_BEATS} rows, got {len(rows)}")
    for k, (row, (label, _)) in enumerate(zip(rows, beats)):
        if int(row["label"]) != label:
            raise SystemExit(f"{path}: beat {k} label {row['label']} does not match the beat CSV ({label})")
    return rows


def write_lf(path: Path, lines: list[str]) -> None:
    """Tulis berkas teks dengan akhiran baris LF agar diff lintas OS tetap bersih."""
    path.write_text("\n".join(lines) + "\n", newline="\n")


def main() -> None:
    """Urai argumen CLI, validasi 16 detak demo, lalu ekspor berkas ROM dan label."""
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--csv", type=Path, help="16-row CSV of label,s0..s31 from the golden model")
    ap.add_argument("--info", type=Path, help="demo16_info.csv: record, golden prediction and scores per beat")
    ap.add_argument("--out-dir", type=Path, default=FPGA_DIR)
    ap.add_argument("--synthetic", action="store_true", help="stub only, requires separate --out-dir")
    args = ap.parse_args()
    if args.synthetic:
        if args.csv or args.info or args.out_dir.resolve() == FPGA_DIR:
            ap.error("use --synthetic only with a separate --out-dir and no CSVs")
    elif not args.csv and not args.info:
        args.csv = FPGA_DIR.parent / "tb/golden/out/demo16.csv"
        args.info = args.csv.with_name("demo16_info.csv")
    elif not args.csv or not args.info:
        ap.error("supply --csv and --info together")

    beats = csv_beats(args.csv) if args.csv else synthetic_beats()
    source = "synthetic experiment"
    if args.csv:
        path = args.csv.resolve()
        source = path.relative_to(FPGA_DIR.parent).as_posix() if path.is_relative_to(FPGA_DIR.parent) else path.name
    info = info_rows(args.info, beats) if args.info else None
    if info is not None:
        if [label for label, _ in beats] != [0] * 8 + [1] * 8:
            ap.error("expected eight Normal then eight Arrhythmia beats")
        for k, row in enumerate(info):
            sn, sa = int(row["score_normal"]), int(row["score_arrhythmia"])
            if int(row["pred"]) != int(sa > sn) or int(row["pred"]) != beats[k][0]:
                ap.error(f"inconsistent scores or incorrect prediction at beat {k}")
        (args.out_dir / "sim").mkdir(parents=True, exist_ok=True)
    else:
        args.out_dir.mkdir(parents=True, exist_ok=True)
    header = [f"// generated by fpga/scripts/gen_demo_rom.py from {source}"]

    def beat_note(k: int) -> str:
        name = "Arrhythmia" if beats[k][0] else "Normal"
        if info is None:
            return f"// beat {k:2d} (SW[3:0]={k:2d}): {name}"
        r = info[k]
        return (f"// beat {k:2d} (SW[3:0]={k:2d}): {name}, MIT-BIH record {r['record']} "
                f"beat #{r['ann_index']}, golden pred={r['pred']} "
                f"score_normal={r['score_normal']} score_arrhythmia={r['score_arrhythmia']}")

    # Tulis ecg_demo_rom.hex (beat-major), label biner, dan skor harapan testbench
    rom_lines = list(header)
    for k, (_, samples) in enumerate(beats):
        rom_lines.append(beat_note(k))
        rom_lines += [f"{s & 0xFF:02x}" for s in samples]
    label_lines = header + [f"{label}  {beat_note(k)}" for k, (label, _) in enumerate(beats)]

    write_lf(args.out_dir / "ecg_demo_rom.hex", rom_lines)
    write_lf(args.out_dir / "ecg_demo_labels.mem", label_lines)
    if info is not None:
        exp = header + [f"{int(r['pred']):02x}{int(r['score_normal']) & 0xFFFFFFFF:08x}"
                        f"{int(r['score_arrhythmia']) & 0xFFFFFFFF:08x}" for r in info]
        write_lf(args.out_dir / "sim" / "ecg_demo_expected.hex", exp)
    print(f"wrote {len(beats)} beats ({source}) to {args.out_dir}")


if __name__ == "__main__":
    main()
