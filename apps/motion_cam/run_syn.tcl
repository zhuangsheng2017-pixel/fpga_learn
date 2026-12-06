set here [file normalize [file dirname [info script]]]
create_project motion_cam_syn [file join $here prj syn] -part xc7a100tfgg484-2 -force
set_property target_language Verilog [current_project]
add_files -norecurse -fileset sources_1 [list \
    [file join $here rtl rgb2y.v] [file join $here rtl hist_stat.v] \
    [file join $here rtl sobel3x3.v] [file join $here rtl bin_op3.v] \
    [file join $here rtl motion_detect.v] [file join $here rtl osd_overlay.v] \
    [file join $here rtl motion_cam_core.v]]
set_property source_mgmt_mode None [current_project]
set_property -quiet top motion_cam_core [get_filesets sources_1]
update_compile_order -quiet -fileset sources_1
synth_design -top motion_cam_core -part xc7a100tfgg484-2 -mode out_of_context
report_utilization -file [file join $here util.rpt]
puts "SYNTH DONE"