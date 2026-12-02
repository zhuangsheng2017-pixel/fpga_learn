#=============================================================================
# 第 1 课：只跑仿真（不综合，几十秒）
# 用法（在本目录下）：
#   vivado -mode batch -source run_sim.tcl -log sim.log -journal sim.jou
#
# 说明：batch 模式下 Vivado 不会自动更新源码层次，所以
#   1) add_files 之后再把 source_mgmt_mode 设成 None（add_files 会把它改回自动）；
#   2) set_property top / update_compile_order 加 -quiet —— 层次没建起来时
#      Vivado 会刷 "Could not find a top module in the fileset" 的 CRITICAL
#      WARNING，纯属 batch 模式的行为，不影响仿真/综合。
#=============================================================================
set here [file normalize [file dirname [info script]]]
set part "xc7a100tfgg484-2"

create_project led_flow_sim [file join $here prj sim] -part $part -force
set_property target_language Verilog [current_project]

add_files -norecurse -fileset sources_1 [list [file join $here rtl led_flow.v]]
add_files -norecurse -fileset sim_1     [list [file join $here sim tb_led_flow.v]]

set_property source_mgmt_mode None [current_project]
set_property -quiet top led_flow    [get_filesets sources_1]
set_property -quiet top tb_led_flow [get_filesets sim_1]
update_compile_order -quiet -fileset sources_1
update_compile_order -quiet -fileset sim_1

launch_simulation -mode behavioral
run all
close_sim
close_project
puts "===== 仿真完成 ====="
