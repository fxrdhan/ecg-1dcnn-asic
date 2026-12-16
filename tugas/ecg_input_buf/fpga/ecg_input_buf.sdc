# Quartus TimeQuest constraints for ecg_input_buf (50 MHz / 20.0 ns)
create_clock -name clk -period 20.000 [get_ports clk]
derive_clock_uncertainty

set_false_path -from [get_ports rst_n]

set_input_delay  -clock clk -max 2.000 [remove_from_collection [all_inputs] [get_ports {clk rst_n}]]
set_input_delay  -clock clk -min 0.000 [remove_from_collection [all_inputs] [get_ports {clk rst_n}]]
set_output_delay -clock clk -max 2.000 [all_outputs]
set_output_delay -clock clk -min 0.000 [all_outputs]
