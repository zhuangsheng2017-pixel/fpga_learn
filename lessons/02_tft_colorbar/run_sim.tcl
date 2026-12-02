#=============================================================================
# 第 2 课：只跑仿真（不综合、不带 IP，几十秒）
#
# 用法（在本目录下）：
#   vivado -mode batch -source run_sim.tcl -log sim.log -journal sim.jou
#
# 说明：add_files 会把 source_mgmt_mode 改回自动，所以在这之后再设 None；
# set_property top / update_compile_order 加 -quiet 是为了压掉 batch 模式下
# "Could not find a top module" 的 CRITICAL WARNING（不影响结果）。
#=============================================================================
set here [file normalize [file dirname [info script]]]
set part "xc7a100tfgg484-2"

set rtl_files [list \
    [file join $here rtl colorbar_gen.v] \
    [file join $here rtl disp_driver.v]  \
    [file join $here rtl tft_top.v]      ]
set tb_files  [list [file join $here sim tb_tft_timing.v]]

create_project tft_sim [file join $here prj sim] -part $part -force
set_property target_language Verilog [current_project]

add_files -norecurse -fileset sources_1 $rtl_files
add_files -norecurse -fileset sim_1     $tb_files

# disp_driver.v 里 `include "disp_parameter_cfg.v"；testbench 里也 include 同一份
set_property include_dirs [list [file join $here rtl]] [get_filesets sources_1]
set_property include_dirs [list [file join $here rtl]] [get_filesets sim_1]

set_property source_mgmt_mode None [current_project]
set_property -quiet top tft_top       [get_filesets sources_1]
set_property -quiet top tb_tft_timing [get_filesets sim_1]
update_compile_order -quiet -fileset sources_1
update_compile_order -quiet -fileset sim_1

launch_simulation -mode behavioral
run all
close_sim
close_project
