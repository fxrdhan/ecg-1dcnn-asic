# =============================================================================
# File        : fpga/de1_soc_ecg.sdc
# Project     : Low-Power INT8 1D-CNN ECG Heartbeat Classification Accelerator
# Author      : Mahesa Aria Sadiwa (101032400233) - FPGA Integration Lead
# Description : Quartus TimeQuest constraints for the DE1-SoC wrapper.
#               50 MHz (20.0 ns), the same target as librelane/constraints.sdc.
# =============================================================================

create_clock -name CLOCK_50 -period 20.000 [get_ports CLOCK_50]

derive_pll_clocks
derive_clock_uncertainty

# Push-buttons and slide switches are asynchronous human inputs; they are
# synchronised inside the wrapper (KEY[0] reset synchroniser, KEY[1] debouncer,
# SW latched on start), so their pad-to-register paths are not timed.
set_false_path -from [get_ports {KEY[*] SW[*]}]

# LEDs and 7-segment displays are static indicators.
set_false_path -to [get_ports {LEDR[*] HEX0[*] HEX1[*] HEX2[*] HEX3[*] HEX4[*] HEX5[*]}]
