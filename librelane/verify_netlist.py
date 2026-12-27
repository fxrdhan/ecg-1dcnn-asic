#!/usr/bin/env python3
"""Simulate final, unpowered core netlists alongside the RTL and golden-model checks."""

import argparse
import json
from pathlib import Path
import re
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[1]


def compare(run):
    config = json.loads((run / "resolved.json").read_text())
    models = config["CELL_VERILOG_MODELS"]
    if not models or config["DESIGN_NAME"] != "ecg_cnn_core":
        raise ValueError("expected an ecg_cnn_core run with functional cell models")

    # The synthesized top and RTL have the same name. Rename just the module
    # declaration in a disposable copy so Icarus can simulate both together.
    netlist = (run / "final/nl/ecg_cnn_core.nl.v").read_text()
    routed, replacements = re.subn(
        r"(?m)^module\s+ecg_cnn_core\b", "module ecg_cnn_core_routed", netlist
    )
    if replacements != 1:
        raise ValueError("expected one ecg_cnn_core module in the final netlist")

    with tempfile.TemporaryDirectory() as tmp:
        gate = Path(tmp) / "routed.v"
        binary = Path(tmp) / "tb.vvp"
        gate.write_text(routed)
        subprocess.run(
            [
                "iverilog", "-g2012", "-DFUNCTIONAL", "-DUNIT_DELAY=#0",
                "-s", "tb_asic_netlist", "-o", binary,
                *models, *config["VERILOG_FILES"], gate,
                "tb/tb_ecg_cnn_core.sv", "tb/tb_asic_netlist.sv",
            ],
            cwd=ROOT,
            check=True,
        )
        subprocess.run(["vvp", binary], cwd=ROOT, check=True)
    print(f"{run.name}: PASS, routed outputs match RTL", flush=True)


def main():
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("runs", nargs="+", type=Path, help="LibreLane run directory")
    for run in args.parse_args().runs:
        compare(run.resolve())


if __name__ == "__main__":
    main()
