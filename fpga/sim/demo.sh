#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/../.."
workdir=$(mktemp -d)
trap 'rm -f "$workdir/demo.vvp" "$workdir/compile.txt"; rmdir "$workdir"' EXIT
iverilog -g2012 -DSIMULATION -s live_de1_soc -o "$workdir/demo.vvp" \
    src/ecg_weights_pkg.sv src/ecg_mac.sv src/ecg_input_buf.sv src/ecg_conv_pool.sv \
    src/ecg_fc_argmax.sv src/ecg_cnn_core.sv fpga/de1_soc_seg7_pkg.sv \
    fpga/de1_soc_pll.sv fpga/de1_soc_debounce.sv fpga/ecg_demo_rom.sv \
    fpga/de1_soc_wrapper.sv fpga/sim/live_de1_soc.sv 2>"$workdir/compile.txt" || {
    cat "$workdir/compile.txt" >&2
    exit 1
}
vvp "$workdir/demo.vvp"
