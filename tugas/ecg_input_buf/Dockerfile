# Standalone simulation, lint, and RTL-to-GDSII image for ecg_input_buf (Verilog-2001)
# Base image bundles Icarus Verilog, Verilator 5.044, Yosys 0.62, OpenROAD,
# Magic 8.3.623, KLayout, Netgen 1.5.316, Ciel 2.4.0, and LibreLane v3.0.17.
FROM ghcr.io/librelane/librelane:3.0.17

LABEL org.opencontainers.image.title="ecg-input-buf-rtl2gds" \
      org.opencontainers.image.description="Standalone Verilog-2001 ecg_input_buf subsystem (sim, lint, LibreLane Sky130a)" \
      org.opencontainers.image.source="https://github.com/fxrdhan/ecg-1dcnn-asic"

ENV PDK_ROOT=/ciel \
    PYTHONDONTWRITEBYTECODE=1

WORKDIR /work

COPY src/ ./src/
COPY tb/ ./tb/
COPY librelane/config.json librelane/constraints.sdc ./librelane/
COPY README.md ./

# Default command runs the strict Verilog-2001 self-checking testbench
CMD ["sh", "-c", "iverilog -g2001 -Wall -o /tmp/tb_ecg_input_buf.vvp src/ecg_input_buf.v tb/tb_ecg_input_buf.v && cd tb && vvp /tmp/tb_ecg_input_buf.vvp"]
