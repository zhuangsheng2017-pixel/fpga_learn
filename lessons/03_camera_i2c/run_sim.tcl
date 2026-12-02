#=============================================================================
# 第 3 课：只跑仿真（SCCB 初始化全过程，约 50 ms 仿真时间）
#
# 用法（在本目录下）：
#   vivado -mode batch -source run_sim.tcl -log sim.log -journal sim.jou
#=============================================================================
set here [file normalize [file dirname [info script]]]
set part "xc7a100tfgg484-2"

set rtl_files [list \
    [file join $here rtl i2c_bit_shift.v]        \
    [file join $here rtl i2c_control.v]          \
    [file join $here rtl ov5640_init_table_rgb.v] \
    [file join $here rtl camera_init.v]          ]
set tb_files  [list [file join $here sim tb_camera_init.v]]

create_project camera_sim [file join $here prj sim] -part $part -force
set_property target_language Verilog [current_project]

add_files -norecurse -fileset sources_1 $rtl_files
add_files -norecurse -fileset sim_1     $tb_files

set_property source_mgmt_mode None [current_project]
set_property -quiet top camera_init    [get_filesets sources_1]
set_property -quiet top tb_camera_init [get_filesets sim_1]
update_compile_order -quiet -fileset sources_1
update_compile_order -quiet -fileset sim_1

launch_simulation -mode behavioral
run all
close_sim
close_project
