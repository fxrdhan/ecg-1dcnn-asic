#!/usr/bin/env python3
"""Membangkitkan 289 vektor verifikasi bit-exact ke tb/vectors/ dari src/ecg_weights_pkg.sv.

Penulis: Dio Al Iqbal Framoko (101032400060)
"""

from __future__ import annotations

import argparse
import csv
import math
import random
from pathlib import Path

from ecg_ref_model import REPO, Model

OUT = REPO / "tb" / "vectors"
REAL_BEATS = REPO / "tb" / "golden" / "out" / "test_beats.csv"


def clamp8(x: float) -> int:
    return max(-128, min(127, int(round(x))))


def g(t: float, mu: float, s: float) -> float:
    return math.exp(-0.5 * ((t - mu) / s) ** 2)


def beat_set(n_len: int, n_random: int, seed: int, synthetic: bool) -> list[tuple[str, list[int]]]:
    """Susun kasus batas terarah, detak acak berbenih, dan 120 detak MIT-BIH DS2."""
    rng = random.Random(seed)
    beats: list[tuple[str, list[int]]] = [
        ("zeros", [0] * n_len),
        ("all +127", [127] * n_len),
        ("all -128", [-128] * n_len),
        ("alternating +127/-128", [127 if i % 2 == 0 else -128 for i in range(n_len)]),
        ("ramp up", [clamp8(-128 + i * 255 / (n_len - 1)) for i in range(n_len)]),
        ("ramp down", [clamp8(127 - i * 255 / (n_len - 1)) for i in range(n_len)]),
        ("single spike", [127 if i == n_len // 2 else 0 for i in range(n_len)]),
    ]
    for k in range(6):
        s = (k % 3) - 1
        beats.append((f"synthetic normal {k}",
                      [clamp8(12 * g(t, 7 + s, 2) - 15 * g(t, 14 + s, .8) + (85 + 6 * k) * g(t, 16 + s, 1)
                              - 25 * g(t, 18 + s, .8) + 20 * g(t, 25 + s, 2.5)) for t in range(n_len)]))
        sign = -1 if k % 2 else 1
        beats.append((f"synthetic PVC {k}",
                      [clamp8(sign * (65 + 7 * k) * g(t, 15 + s, 3) - sign * 35 * g(t, 24 + s, 3))
                       for t in range(n_len)]))
    for k in range(n_random):
        beats.append((f"random {k}", [rng.randint(-128, 127) for _ in range(n_len)]))
    if not synthetic:
        labels = []
        with REAL_BEATS.open(newline="") as f:
            for row in csv.reader(f):
                if not row or row[0].startswith("#"):
                    continue
                label, rec, samples = row[0], row[1], [int(v) for v in row[2:]]
                if label not in ("0", "1") or len(samples) != n_len or any(
                        not -128 <= v <= 127 for v in samples):
                    raise ValueError(f"invalid MIT-BIH beat from record {rec}")
                labels.append(label)
                beats.append((f"MIT-BIH rec {rec} label {label}", samples))
        if labels.count("0") != 60 or labels.count("1") != 60:
            raise ValueError("expected 60 Normal and 60 Arrhythmia annotations")
    return beats


def main() -> None:
    """Bangkitkan vektor masukan, skor acuan 72-bit, dan metadata ke tb/vectors/."""
    ap = argparse.ArgumentParser()
    ap.add_argument("--random", type=int, default=150, help="Jumlah detak INT8 acak")
    ap.add_argument("--seed", type=int, default=2026)
    ap.add_argument("--synthetic", action="store_true", help="Mode eksperimen saja, tanpa MIT-BIH")
    ap.add_argument("--out-dir", type=Path, default=OUT)
    args = ap.parse_args()
    if args.random < 0 or (not args.synthetic and args.random != 150):
        ap.error("final verification requires exactly 150 random beats")
    if args.synthetic and args.out_dir.resolve() == OUT.resolve():
        ap.error("synthetic mode requires a separate --out-dir")
    out = args.out_dir

    # Baca parameter dari src/ecg_weights_pkg.sv lalu hitung skor harapan tiap detak
    m = Model.from_pkg()
    beats = beat_set(m.input_len, args.random, args.seed, args.synthetic)

    inputs, expected, meta = [], [], [str(len(beats))]
    n_arr = 0
    for desc, x in beats:
        pred, sn, sa = m.infer(x)
        n_arr += pred
        inputs += [f"{v & 0xFF:02x}" for v in x]
        expected.append(f"{pred:02x}{sn & 0xFFFFFFFF:08x}{sa & 0xFFFFFFFF:08x}")
        meta.append(f"{desc} | pred={pred} score_normal={sn} score_arrhythmia={sa}")

    if not args.synthetic and (len(beats) != 289 or n_arr in (0, len(beats))):
        raise ValueError("expected 289 beats with both predicted classes")
    out.mkdir(parents=True, exist_ok=True)
    # Tulis dengan akhiran baris LF agar diff konsisten di Windows/macOS/Linux
    (out / "core_inputs.hex").write_text("\n".join(inputs) + "\n", newline="\n")
    (out / "core_expected.hex").write_text("\n".join(expected) + "\n", newline="\n")
    (out / "core_meta.txt").write_text("\n".join(meta) + "\n", newline="\n")
    print(f"wrote {len(beats)} beats ({n_arr} predicted Arrhythmia) to {out}")


if __name__ == "__main__":
    main()
