#!/usr/bin/env python3
"""Simulasi fungsional netlist pasca-perutean ASIC secara lockstep terhadap RTL (289 detak).

Penulis: Firdaus Arif Ramadhani (101032300131)
"""

import argparse
import json
from pathlib import Path
import re
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[1]


def compare(run):
    """Kompilasi dan simulasikan satu netlist hasil perutean secara lockstep dengan RTL."""
    config = json.loads((run / "resolved.json").read_text())
    models = config["CELL_VERILOG_MODELS"]
    if not models or config["DESIGN_NAME"] != "ecg_cnn_core":
        raise ValueError("expected an ecg_cnn_core run with functional cell models")

    # Netlist hasil sintesis memakai nama modul yang sama dengan RTL; ubah nama modul
    # pada salinan sementara agar keduanya bisa disimulasikan berdampingan di Icarus.
    netlist = (run / "final/nl/ecg_cnn_core.nl.v").read_text()
    routed, replacements = re.subn(
        r"(?m)^module\s+ecg_cnn_core\b", "module ecg_cnn_core_routed", netlist
    )
    if replacements != 1:
        raise ValueError("expected one ecg_cnn_core module in the final netlist")

    # Kompilasi dengan model sel fungsional PDK (tanpa SDF) lalu jalankan 289 detak uji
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
