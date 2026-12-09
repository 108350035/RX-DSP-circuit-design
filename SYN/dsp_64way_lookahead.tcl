# 08_DSP_64way_Lookahead -- DC synthesis, run from SYN/
if {![info exists ::env(TECH_LIB_DIR)]} {error "Set TECH_LIB_DIR to your licensed timing library directory"}
set search_path [list $::env(TECH_LIB_DIR) ../RTL .]
set target_library {tcbn28hpcplusbwp7t40p140ssg0p9v125c.db}
set synthetic_library {dw_foundation.sldb}
set link_library {* dw_foundation.sldb standard.sldb tcbn28hpcplusbwp7t40p140ssg0p9v125c.db}
set DESIGN dsp_64way_lookahead
set CLK_period 2.0
set RPT_DIR Report
set NET_DIR Netlist
file mkdir $RPT_DIR $NET_DIR WORK
define_design_lib WORK -path ./WORK
set RTL_FILES {../RTL/adc_history.v ../RTL/ffe_main_core.v ../RTL/ffe_para_core.v ../RTL/ffe_main_64way.v ../RTL/ffe_para_64way.v ../RTL/ffe_64way.v ../RTL/partial_decision.v ../RTL/decision_mux.v ../RTL/partial_decision_64way.v ../RTL/region_history_64way.v ../RTL/dfe_candidate_opt.v ../RTL/dfe_candidate_64way.v ../RTL/state_transition_core.v ../RTL/state_compose.v ../RTL/lookahead_group_8way.v ../RTL/group_prefix_8way.v ../RTL/decision_mux_lookahead_64way.v ../RTL/pu_dfe_64way_lookahead.v ../RTL/dsp_64way_lookahead.v}
foreach f $RTL_FILES {if {![file exists $f]} {error "Missing RTL: $f"}}
analyze -format verilog $RTL_FILES
elaborate $DESIGN
current_design $DESIGN
link
uniquify
set_wire_load_mode top
create_clock -name clk -period $CLK_period [get_ports clk]
set_clock_uncertainty -setup 0.1 [get_clocks clk]
set_clock_uncertainty -hold 0.02 [get_clocks clk]
set_clock_transition 0.05 [get_clocks clk]
set DATA_INPUTS [remove_from_collection [all_inputs] [get_ports {clk rst_n}]]
set_input_delay -max 0.2 -clock clk $DATA_INPUTS
set_input_delay -min 0.05 -clock clk $DATA_INPUTS
set_output_delay -max 0.2 -clock clk [all_outputs]
set_output_delay -min 0.0 -clock clk [all_outputs]
set_load 0.05 [all_outputs]
set_false_path -from [get_ports rst_n]
check_design > ${RPT_DIR}/${DESIGN}.check
set_fix_multiple_port_nets -all -buffer_constants
set_fix_hold [get_clocks clk]
compile_ultra -no_autoungroup
report_timing -delay_type max -significant_digits 6 -max_paths 20 -input_pins -nets -transition_time -capacitance > ${RPT_DIR}/${DESIGN}.timing
report_timing -delay_type min -significant_digits 6 -max_paths 20 -input_pins -nets > ${RPT_DIR}/${DESIGN}.hold
report_timing -from [all_registers -output_pins] -to [all_registers -data_pins] -delay_type max -max_paths 20 -input_pins -nets > ${RPT_DIR}/${DESIGN}.reg2reg
report_timing -from $DATA_INPUTS -to [all_registers -data_pins] -delay_type max -max_paths 10 > ${RPT_DIR}/${DESIGN}.in2reg
report_timing -from [all_registers -output_pins] -to [all_outputs] -delay_type max -max_paths 10 > ${RPT_DIR}/${DESIGN}.reg2out
report_area -hierarchy > ${RPT_DIR}/${DESIGN}.area
report_power -hierarchy > ${RPT_DIR}/${DESIGN}.power
report_resources > ${RPT_DIR}/${DESIGN}.resource
report_qor > ${RPT_DIR}/${DESIGN}.qor
report_constraint -all_violators > ${RPT_DIR}/${DESIGN}.constraint
report_constraint -min_pulse_width -all_violators > ${RPT_DIR}/${DESIGN}.pulse_width
report_clock > ${RPT_DIR}/${DESIGN}.clock
check_timing > ${RPT_DIR}/${DESIGN}.check_timing
change_names -hierarchy -rule verilog
set verilogout_higher_designs_first true
write -format verilog -hierarchy -output ${NET_DIR}/${DESIGN}_SYN.v
write_sdf -version 3.0 -context verilog -load_delay cell -significant_digits 6 ${NET_DIR}/${DESIGN}_SYN.sdf
write_sdc ${NET_DIR}/${DESIGN}_SYN.sdc
write -format ddc -hierarchy -output ${NET_DIR}/${DESIGN}_SYN.ddc
report_qor
exit
