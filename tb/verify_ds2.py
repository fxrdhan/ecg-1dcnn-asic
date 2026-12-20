#!/usr/bin/env python3
"""Compare the Verilated core with NumPy on all 22 MIT-BIH DS2 records."""
import argparse
import io
import json
from pathlib import Path
import subprocess
import tempfile

import numpy as np

from golden import train_golden as model
from verify import CORE, ROOT, run


def simulate(samples):
    with tempfile.TemporaryDirectory() as work:
        build = Path(work) / "build"
        run("verilator", "--cc", "--exe", "--build", "-Wall", "-j", "3",
            "--Mdir", str(build), "--top-module", "ecg_cnn_core",
            *(str(ROOT / src) for src in CORE), str(ROOT / "tb/verify_ds2.cpp"))
        result = subprocess.run([build / "Vecg_cnn_core"], input=samples.tobytes(),
                                stdout=subprocess.PIPE, check=True)
        return np.loadtxt(io.BytesIO(result.stdout), dtype=np.int64, ndmin=2)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--data", required=True, type=Path,
                        help="MIT-BIH directory with the DS2 .dat, .hea and .atr files")
    args = parser.parse_args()
    data = json.loads((ROOT / "tb/golden/out/metrics.json").read_text())
    x, labels, meta = model.load_split(args.data.resolve(), model.DS2)
    if (x.shape != (49696, 32) or x.dtype != np.int8 or len(set(meta)) != len(x)
            or {record for record, _ in meta} != set(model.DS2)):
        raise SystemExit("Expected 49,696 distinct annotated beats from all 22 DS2 records")
    params = {k: np.array(v) if isinstance(v, list) else v for k, v in data["quant"].items()}
    pred, scores = model.int_infer(x, params)
    expected = np.column_stack((pred, scores))
    actual = simulate(x)
    if actual.shape != expected.shape:
        raise SystemExit(f"Unexpected RTL output shape {actual.shape}")
    errors = np.flatnonzero((actual != expected).any(axis=1))
    if len(errors):
        raise SystemExit(f"{len(errors)} RTL mismatches, first at beat {errors[0] + 1}")
    matrix = model.confusion(labels, actual[:, 0])
    if matrix != data["int8_ds2"]["confusion"]:
        raise SystemExit(f"DS2 confusion matrix changed: {matrix}")
    print("PASS: 49696 DS2 beats from 22 records, Verilator vs NumPy")
    print("PASS: class and both INT32 scores match, 628 inclusive edges without stalls")
    print("Annotation rows and RTL prediction columns (Normal, Arrhythmia):", matrix)


if __name__ == "__main__":
    main()
