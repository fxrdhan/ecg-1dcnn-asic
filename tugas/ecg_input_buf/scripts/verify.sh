#!/usr/bin/env bash
# Interactive verification and evidence-display helper for ecg_input_buf (Verilog-2001).
# Prints the real OS user/host (whoami@hostname), working path, and timestamp alongside
# optional name/NIM input so the student can capture genuine screenshots on their own machine.
#
# Usage:
#   ./scripts/verify.sh [all|sim|docker|quartus|librelane] [--no-pause] [--non-interactive]

set -u

STEP="all"
NO_PAUSE=0
NON_INTERACTIVE=0

for arg in "$@"; do
  case "$arg" in
    all|sim|docker|quartus|librelane) STEP="$arg" ;;
    --no-pause) NO_PAUSE=1 ;;
    --non-interactive) NON_INTERACTIVE=1 ;;
    -h|--help)
      echo "Usage: $0 [all|sim|docker|quartus|librelane] [--no-pause] [--non-interactive]"
      exit 0
      ;;
    *)
      echo "Argumen tidak dikenal: $arg" >&2
      exit 1
      ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MOD_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
USER_NAME="$(id -un 2>/dev/null || whoami 2>/dev/null || echo "${USER:-unknown}")"
HOST_NAME="$(hostname 2>/dev/null || uname -n 2>/dev/null || echo "${HOSTNAME:-unknown}")"
OS_ID="${USER_NAME}@${HOST_NAME}"
NAMA="${STUDENT_NAME:-}"
NIM="${STUDENT_NIM:-}"

if [ "$NON_INTERACTIVE" -eq 0 ] && [ -t 0 ] && [ -z "$NAMA" ]; then
  read -r -p "Nama lengkap (kosongkan untuk hanya tampilkan user OS): " NAMA
  if [ -n "$NAMA" ] && [ -z "$NIM" ]; then
    read -r -p "NIM (opsional): " NIM
  fi
fi

if [ -z "$NAMA" ]; then
  DISPLAY_LABEL="$OS_ID"
elif [ -z "$NIM" ]; then
  DISPLAY_LABEL="$NAMA"
else
  DISPLAY_LABEL="$NAMA ($NIM)"
fi

show_banner() {
  local title="$1"
  local subtitle="$2"
  printf '\033]0;%s - %s (ecg_input_buf)\007' "$DISPLAY_LABEL" "$title" 2>/dev/null || true
  if [ "$NO_PAUSE" -eq 0 ] && [ -t 1 ]; then
    clear
  fi
  printf '==================================================================================================\n'
  if [ -n "$NAMA" ]; then
    printf '  Nama  : %s\n' "$DISPLAY_LABEL"
  fi
  printf '  Host  : %s  |  OS: %s\n' "$OS_ID" "$(uname -sr)"
  printf '  Modul : ecg_input_buf (Verilog-2001)  |  %s\n' "$subtitle"
  printf '  Path  : %s\n' "$MOD_ROOT"
  printf '  Waktu : %s\n' "$(date '+%Y-%m-%d %H:%M:%S %z')"
  printf '==================================================================================================\n\n'
}

wait_next() {
  local next_label="$1"
  if [ "$STEP" = "all" ] && [ "$NO_PAUSE" -eq 0 ] && [ "$NON_INTERACTIVE" -eq 0 ] && [ -t 0 ]; then
    echo ""
    read -r -p "Ambil screenshot jika perlu, lalu tekan Enter untuk lanjut ke ${next_label}..." _
  fi
}

run_sim() {
  show_banner "Simulasi Verilog-2001" "32x8-bit INT8, Icarus Verilog"
  if ! command -v iverilog >/dev/null 2>&1 || ! command -v vvp >/dev/null 2>&1; then
    echo "[INFO] iverilog/vvp tidak ditemukan di PATH."
    echo "       Pasang Icarus Verilog atau jalankan: ./scripts/verify.sh docker"
    return
  fi
  (
    cd "$MOD_ROOT/tb" || exit 1
    echo "\$ iverilog -V | head -n 1"
    iverilog -V | head -n 1
    echo ""
    echo "\$ iverilog -g2001 -Wall -o tb_ecg_input_buf.vvp ../src/ecg_input_buf.v tb_ecg_input_buf.v"
    iverilog -g2001 -Wall -o tb_ecg_input_buf.vvp ../src/ecg_input_buf.v tb_ecg_input_buf.v
    ec=$?
    echo "Exit code: $ec"
    if [ "$ec" -eq 0 ]; then
      echo ""
      echo "\$ vvp tb_ecg_input_buf.vvp"
      vvp tb_ecg_input_buf.vvp
      echo "Exit code: $?"
    fi
    echo ""
    echo "\$ ls -lh ../src/ecg_input_buf.v tb_ecg_input_buf.v tb_ecg_input_buf.vcd"
    ls -lh ../src/ecg_input_buf.v tb_ecg_input_buf.v tb_ecg_input_buf.vcd
  )
}

run_docker() {
  show_banner "Docker Lint & Sim" "ghcr.io/librelane/librelane:3.0.17"
  if ! command -v docker >/dev/null 2>&1; then
    echo "[INFO] docker tidak ditemukan di PATH."
    return
  fi
  (
    cd "$MOD_ROOT" || exit 1
    echo "\$ docker compose run --rm lint"
    docker compose run --rm lint
    echo "Exit code: $?"
    echo ""
    echo "\$ docker compose run --rm sim"
    docker compose run --rm sim
    echo "Exit code: $?"
  )
}

run_quartus() {
  show_banner "Quartus 25.1 STA Report" "Cyclone V 5CSEMA5F31C6, 50 MHz (20.0 ns)"
  local rpt_dir="$MOD_ROOT/fpga/reports"
  if [ ! -d "$rpt_dir" ]; then
    echo "[ERROR] Folder $rpt_dir tidak ditemukan."
    return
  fi
  echo "[1] Fmax Summary (ecg_input_buf.sta.rpt):"
  grep -A 5 -E '^; Slow 1100mV (85C|0C) Model Fmax Summary' "$rpt_dir/ecg_input_buf.sta.rpt" | while IFS= read -r ln; do printf '  %s\n' "$ln"; done
  echo ""
  echo "[2] Setup / Hold / MPW Summary (ecg_input_buf.sta.summary):"
  cat "$rpt_dir/ecg_input_buf.sta.summary"
}

run_librelane() {
  show_banner "LibreLane Sky130a Signoff" "LibreLane v3.0.17, sky130A, 20.0 ns / 50 MHz"
  local sig_dir="$MOD_ROOT/librelane/signoff_sky130a"
  if [ ! -d "$sig_dir" ]; then
    echo "[ERROR] Folder $sig_dir tidak ditemukan."
    return
  fi
  echo "[1] Manufacturability (manufacturability.rpt):"
  while IFS= read -r ln; do
    [ -n "${ln// /}" ] && printf '  %s\n' "$ln"
  done < "$sig_dir/manufacturability.rpt"
  echo ""
  if command -v python3 >/dev/null 2>&1; then
    python3 - "$sig_dir" <<'PY'
import json, os, sys
d = sys.argv[1]
m = json.load(open(os.path.join(d, "metrics.json"), encoding="utf-8"))
gds = os.path.join(d, "ecg_input_buf.gds")
gsz = os.path.getsize(gds) if os.path.exists(gds) else 0
print(f"[2] Layout & Area  : Die {m['design__die__bbox']} ({m['design__die__area']} um^2) | Core {m['design__core__area']} um^2 | Util {m['design__instance__utilization']*100:.2f}%")
print(f"    Instances      : {m['design__instance__count__stdcell']} stdcells ({m['design__instance__count__class:sequential_cell']} FF) | GDS: ecg_input_buf.gds ({gsz:,} bytes)")
print(f"[3] Signoff Counts : DRT DRC={m['route__drc_errors']} | Magic DRC={m['magic__drc_error__count']} | KLayout DRC={m['klayout__drc_error__count']} | LVS={m['design__lvs_error__count']} | Antenna={m['antenna__violating__nets']}/{m['antenna__violating__pins']} | Power={m['power__total']*1000:.4f} mW (worst)")
PY
    echo ""
  fi
  echo "[4] Post-PnR STA Multi-Corner Summary (sta_postpnr_summary.rpt):"
  cat "$sig_dir/sta_postpnr_summary.rpt"
}

case "$STEP" in
  sim)       run_sim ;;
  docker)    run_docker ;;
  quartus)   run_quartus ;;
  librelane) run_librelane ;;
  all)
    run_sim
    wait_next "Quartus STA"
    run_quartus
    wait_next "LibreLane Signoff"
    run_librelane
    if command -v docker >/dev/null 2>&1; then
      wait_next "Docker Lint & Sim"
      run_docker
    fi
    ;;
esac
