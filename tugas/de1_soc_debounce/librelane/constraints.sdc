# =============================================================================
# File        : librelane/constraints.sdc
# Project     : Akselerator 1D-CNN INT8 Klasifikasi Detak Jantung EKG
# Author      : Firdaus Arif Ramadhani (101032300131) - Physical Design Lead
# Description : OpenSTA / LibreLane timing constraints for ecg_cnn_core
#               Target clock: 50 MHz (CLOCK_PERIOD = 20.0 ns), matching
#               Intel DE1-SoC CLOCK_50 for apples-to-apples FPGA vs ASIC compare.
# =============================================================================

set clock_port __VIRTUAL_CLK__
if { [info exists ::env(CLOCK_PORT)] } {
    set port_count [llength $::env(CLOCK_PORT)]
    if { $port_count > 0 } {
        set ::clock_port [lindex $::env(CLOCK_PORT) 0]
    }
}

set port_args [get_ports $clock_port]
puts "\[INFO\] Creating clock $clock_port with period $::env(CLOCK_PERIOD) ns"
create_clock {*}$port_args -name $clock_port -period $::env(CLOCK_PERIOD)

set input_delay_value  [expr $::env(CLOCK_PERIOD) * $::env(IO_DELAY_CONSTRAINT) / 100.0]
set output_delay_value [expr $::env(CLOCK_PERIOD) * $::env(IO_DELAY_CONSTRAINT) / 100.0]
puts "\[INFO\] Input delay: $input_delay_value ns | Output delay: $output_delay_value ns"

set_max_fanout $::env(MAX_FANOUT_CONSTRAINT) [current_design]
if { [info exists ::env(MAX_TRANSITION_CONSTRAINT)] } {
    set_max_transition $::env(MAX_TRANSITION_CONSTRAINT) [current_design]
}
if { [info exists ::env(MAX_CAPACITANCE_CONSTRAINT)] } {
    set_max_capacitance $::env(MAX_CAPACITANCE_CONSTRAINT) [current_design]
}

set clk_input [get_ports $clock_port]
set clk_indx  [lsearch [all_inputs] $clk_input]
set all_inputs_wo_clk [lreplace [all_inputs] $clk_indx $clk_indx ""]

# Exclude active-low async reset (rst_n) from synchronous input delay paths
set rst_ports [get_ports -quiet rst_n]
if { [llength $rst_ports] > 0 } {
    set rst_indx [lsearch $all_inputs_wo_clk $rst_ports]
    if { $rst_indx >= 0 } {
        set all_inputs_wo_clk_rst [lreplace $all_inputs_wo_clk $rst_indx $rst_indx ""]
    } else {
        set all_inputs_wo_clk_rst $all_inputs_wo_clk
    }
    set_false_path -from $rst_ports
    puts "\[INFO\] Applied set_false_path on async reset port rst_n"
} else {
    set all_inputs_wo_clk_rst $all_inputs_wo_clk
}

set clocks [get_clocks $clock_port]
set_input_delay  $input_delay_value  -clock $clocks $all_inputs_wo_clk_rst
set_output_delay $output_delay_value -clock $clocks [all_outputs]

if { ![info exists ::env(SYNTH_CLK_DRIVING_CELL)] } {
    set ::env(SYNTH_CLK_DRIVING_CELL) $::env(SYNTH_DRIVING_CELL)
}

set_driving_cell \
    -lib_cell [lindex [split $::env(SYNTH_DRIVING_CELL) "/"] 0] \
    -pin [lindex [split $::env(SYNTH_DRIVING_CELL) "/"] 1] \
    $all_inputs_wo_clk_rst

set_driving_cell \
    -lib_cell [lindex [split $::env(SYNTH_CLK_DRIVING_CELL) "/"] 0] \
    -pin [lindex [split $::env(SYNTH_CLK_DRIVING_CELL) "/"] 1] \
    $clk_input

set cap_load [expr $::env(OUTPUT_CAP_LOAD) / 1000.0]
puts "\[INFO\] Output capacitive load: $cap_load pF"
set_load $cap_load [all_outputs]

set_clock_uncertainty $::env(CLOCK_UNCERTAINTY_CONSTRAINT) $clocks
set_clock_transition  $::env(CLOCK_TRANSITION_CONSTRAINT)  $clocks

set_timing_derate -early [expr 1.0 - ($::env(TIME_DERATING_CONSTRAINT) / 100.0)]
set_timing_derate -late  [expr 1.0 + ($::env(TIME_DERATING_CONSTRAINT) / 100.0)]
