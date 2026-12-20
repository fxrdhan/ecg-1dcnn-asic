#!/usr/bin/env python3
"""Run the final regression in a disposable tree. Requires Python 3.10+."""
import argparse
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PKG = "src/ecg_weights_pkg.sv"
DATA = [f"src/ecg_{name}.sv" for name in ("mac", "input_buf", "conv_pool", "fc_argmax")]
CORE = [PKG, *DATA, "src/ecg_cnn_core.sv"]
WRAP = [f"fpga/{name}.sv" for name in ("de1_soc_seg7_pkg", "de1_soc_pll",
        "de1_soc_debounce", "ecg_demo_rom", "de1_soc_wrapper", "sim/tb_de1_soc_wrapper")]


def run(*args, expect="", reject=False):
    proc = subprocess.run(args, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    if (proc.returncode != 0) != reject or expect not in proc.stdout:
        raise SystemExit(f"unexpected status {proc.returncode}: {' '.join(args)}\n{proc.stdout[-2000:]}")
    if reject:
        print(f"REJECT: {expect} (nonzero exit)")
    else:
        for line in proc.stdout.splitlines():
            if line.startswith(("PASS:", "Beats:", "Stalls=", "[INFO] beat")):
                print(line)


def golden():
    gen = [sys.executable, "tb/golden/gen_core_vectors.py"]
    rom = [sys.executable, "fpga/scripts/gen_demo_rom.py"]
    run(*gen, "--out-dir", "regen/vectors")
    run(*rom, "--out-dir", "regen/fpga")
    for fixture in ("core_meta.txt", "core_expected.hex", "core_inputs.hex"):
        compare("tb/vectors/" + fixture, "regen/vectors/" + fixture)
    for fixture in ("ecg_demo_rom.hex", "sim/ecg_demo_expected.hex", "ecg_demo_labels.mem"):
        compare("fpga/" + fixture, "regen/fpga/" + fixture)
    print("PASS: all six regenerated fixtures match")
    path = Path("tb/golden/out/test_beats.csv")
    data = path.read_bytes()
    path.unlink()
    run(*gen, expect="FileNotFoundError", reject=True)
    path.write_bytes(data.rsplit(b"\n", 2)[0] + b"\n")
    run(*gen, expect="expected 60 Normal", reject=True)
    path.write_bytes(data)
    run(*rom, "--synthetic", expect="separate --out-dir", reject=True)


def compare(a, b):
    if Path(a).read_bytes() != Path(b).read_bytes():
        raise SystemExit(f"{a} differs from regenerated file")


def negative_tests(cmd):
    for file, edit, reason in [
        ("expected.hex", lambda s: s[:36] + f"{int(s[36], 16) ^ 1:x}" + s[37:], "FAIL: ecg_cnn_core"),
        ("inputs.hex", lambda s: s[:-3], "bad input sample"),
        ("expected.hex", lambda s: s + s[:19], "extra scores"),
        ("meta.txt", lambda s: "169" + s[3:], "expected 289 beats"),
    ]:
        path = Path("tb/vectors/core_" + file)
        original = path.read_text()
        path.write_text(edit(original))
        run(*cmd, expect=reason, reject=True)
        path.write_text(original)


def regression():
    golden()
    for source in DATA:
        run("verilator", "--lint-only", "-Wall", source)
    run("verilator", "--lint-only", "-Wall", "--top-module", "ecg_cnn_core", *CORE)
    print("PASS: four standalone modules and full core lint")
    for top, sources, result in [
        ("tb_datapath_unit", [PKG, *DATA], "PASS: All 755"),
        ("tb_ecg_cnn_core", CORE, "PASS: ecg_cnn_core"),
    ]:
        files = [*sources, "tb/" + top + ".sv"]
        run("iverilog", "-g2012", "-s", top, "-o", top, *files)
        run("verilator", "--binary", "--timing", "-Wall", "-j", "3", "--top-module", top, *files)
        for cmd in (["vvp", top], ["obj_dir/V" + top]):
            print("Simulator:", *cmd)
            run(*cmd, *(["+vcd"] if cmd[0] == "vvp" else []), expect=result)
            if sources == CORE:
                run(*cmd, "+overflow", expect=result)
                negative_tests(cmd)
    wrap = ["iverilog", "-g2012", "-s", "tb_de1_soc_wrapper", "-DSIMULATION", "-o", "wrapper"]
    for sources in (CORE, ["-DSTUB_CORE", PKG, "fpga/sim/ecg_cnn_core_stub.sv"]):
        run(*wrap, *sources, *WRAP)
        run("vvp", "wrapper", expect="PASS: DE1-SoC wrapper, 16 beats")
    path = Path(CORE[-1])
    path.write_text(path.read_text().replace("cycle_count <= 16'd1;", "cycle_count <= 16'd2;"))
    run(*wrap, *CORE, *WRAP)
    run("vvp", "wrapper", expect="counter=629 expected=628", reject=True)
    print("PASS: complete regression including intentional failures")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--waves", type=Path, help="new directory for Icarus VCD files")
    args = parser.parse_args()
    output = args.waves.resolve() if args.waves else None
    with tempfile.TemporaryDirectory() as tmp:
        for folder in ("src", "tb", "fpga"):
            shutil.copytree(ROOT / folder, Path(tmp) / folder,
                            ignore=shutil.ignore_patterns("*.vcd", "db", "output_files", "reports",
                                                         "incremental_db", "__pycache__", "*.vvp"))
        os.chdir(tmp)
        try:
            regression()
            if output:
                output.mkdir(parents=True)
                for name in ("datapath_unit.vcd", "tb_ecg_cnn_core.vcd"):
                    shutil.copyfile(Path("tb") / name, output / name)
        finally:
            os.chdir(ROOT)


if __name__ == "__main__":
    main()
