# Quartus TimeQuest constraints for de1_soc_debounce (50 MHz / 20.0 ns)
create_clock -name clk -period 20.000 [get_ports clk]
derive_clock_uncertainty

# Active-low asynchronous reset and raw asynchronous push-button input
set_false_path -from [get_ports {rst_n btn_n}]

set_output_delay -clock clk -max 2.000 [all_outputs]
set_output_delay -clock clk -min 0.000 [all_outputs]
