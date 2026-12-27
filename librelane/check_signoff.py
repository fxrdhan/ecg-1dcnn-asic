#!/usr/bin/env python3
"""Memeriksa seluruh metrik signoff 50 MHz (20 ns) dari run LibreLane 3.0.17.

Penulis: Firdaus Arif Ramadhani (101032300131)
"""

import argparse
import json
import math
from pathlib import Path


# Daftar lengkap kondisi STA pasca-perutean untuk Sky130a (9) dan IHP SG13G2 (3)
CORNERS = {
    "sky130A": [
        f"{rc}_{pvt}"
        for rc in ("nom", "min", "max")
        for pvt in ("tt_025C_1v80", "ss_100C_1v60", "ff_n40C_1v95")
    ],
    "ihp-sg13g2": ["nom_typ_1p20V_25C", "nom_slow_1p08V_125C", "nom_fast_1p32V_m40C"],
}

# Metrik yang wajib bernilai nol di setiap kondisi dan di tingkat run akhir
ZERO_PER_CORNER = (
    "timing__setup_vio__count",
    "timing__hold_vio__count",
    "design__max_slew_violation__count",
    "design__max_cap_violation__count",
    "design__max_fanout_violation__count",
    "timing__unannotated_net_filtered__count",
)
ZERO_PER_RUN = (
    "route__drc_errors",
    "magic__drc_error__count",
    "klayout__drc_error__count",
    "magic__illegal_overlap__count",
    "design__xor_difference__count",
    "design__lvs_error__count",
    "design__disconnected_pin__count",
    "design__power_grid_violation__count",
    "route__antenna_violation__count",
    "antenna__violating__nets",
    "antenna__violating__pins",
    "flow__errors__count",
)


def check(run):
    """Validasi konfigurasi, hitungan STA/DRV per kondisi, dan gerbang fisik satu run."""
    config = json.loads((run / "resolved.json").read_text())
    metrics = json.loads((run / "final/metrics.json").read_text())
    pdk = config["PDK"]
    corners = CORNERS[pdk]
    expected = {
        "DESIGN_NAME": "ecg_cnn_core",
        "CLOCK_PORT": "clk",
        "CLOCK_PERIOD": 20,
        "IO_DELAY_CONSTRAINT": 20,
        "CLOCK_UNCERTAINTY_CONSTRAINT": 0.25,
        "TIME_DERATING_CONSTRAINT": 5,
        "MAX_FANOUT_CONSTRAINT": 10,
        "MAX_TRANSITION_CONSTRAINT": 0.75 if pdk == "sky130A" else None,
    }
    # Pastikan setelan clock, kendala, dan daftar kondisi cocok dengan spesifikasi 50 MHz
    for key, value in expected.items():
        if config[key] != value:
            raise ValueError(f"expected {key}={value}, got {config[key]}")
    if sorted(config["STA_CORNERS"]) != sorted(corners):
        raise ValueError(f"unexpected STA_CORNERS for {pdk}")
    if not (run / "final/gds/ecg_cnn_core.gds").stat().st_size:
        raise ValueError("empty GDS")

    def number(key):
        value = metrics[key]
        if type(value) not in (int, float) or not math.isfinite(value):
            raise ValueError(f"invalid {key}={value!r}")
        return value

    # Cetak ringkasan slack dan jumlah pelanggaran tiap kondisi
    passed = True
    print(f"{run.name} ({pdk}, 20 ns)")
    print("corner                setup ns   hold ns   setup  hold  slew   cap   fanout  unannotated")
    for corner in corners:
        suffix = f"__corner:{corner}"
        setup = number("timing__setup__ws" + suffix)
        hold = number("timing__hold__ws" + suffix)
        counts = [number(key + suffix) for key in ZERO_PER_CORNER]
        ok = min(setup, hold) >= 0 and not any(counts)
        passed &= ok
        print(f"{corner:21} {setup:8.4f} {hold:9.4f}   "
              + "".join(f"{count:6}" for count in counts)
              + ("   OK" if ok else "   FAIL"))

    # Periksa gerbang fisik akhir (DRC, LVS, XOR, antena, dan kebersihan alur)
    for key in ZERO_PER_RUN:
        value = number(key)
        if value != 0:
            print(f"FAIL {key}={value}")
            passed = False
    return passed


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("runs", nargs="+", type=Path, help="LibreLane run directory")
    passed = True
    for run in parser.parse_args().runs:
        try:
            ok = check(run)
        except (OSError, KeyError, ValueError, TypeError) as error:
            print(f"{run.name}: invalid or incomplete run ({error})")
            ok = False
        print(f"{run.name}: {'PASS' if ok else 'FAIL'}")
        passed &= ok
    return 0 if passed else 1


if __name__ == "__main__":
    raise SystemExit(main())
