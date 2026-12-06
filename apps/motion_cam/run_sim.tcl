# 运动轮廓相机：流式核心仿真（160x120，12 帧）
set here [file normalize [file dirname [info script]]]
set part "xc7a100tfgg484-2"

create_project motion_cam_sim [file join $here prj sim] -part $part -force
set_property target_language Verilog [current_project]

add_files -norecurse -fileset sources_1 [list \
    [file join $here rtl rgb2y.v] \
    [file join $here rtl hist_stat.v] \
    [file join $here rtl sobel3x3.v] \
    [file join $here rtl bin_op3.v] \
    [file join $here rtl motion_detect.v] \
    [file join $here rtl osd_overlay.v] [file join $here rtl delay8.v] \
    [file join $here rtl motion_cam_core.v]]
add_files -norecurse -fileset sim_1 [list [file join $here sim tb_motion_cam.v]]

set_property source_mgmt_mode None [current_project]
set_property -quiet top motion_cam_core [get_filesets sources_1]
set_property -quiet top tb_motion_cam    [get_filesets sim_1]
update_compile_order -quiet -fileset sources_1
update_compile_order -quiet -fileset sim_1

launch_simulation -mode behavioral
run all
close_sim
close_project