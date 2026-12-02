#=============================================================================
# 第 1 课自动化脚本：仿真 → 综合 → 实现 → 时序/资源报告 → bit
#
# 用法（在本目录下）：
#   vivado -mode batch -source run.tcl -log run.log -journal run.jou
#
# 说明：
#   1. 不在 batch 里用 launch_runs（run manager 会派生 helper 子进程），而是
#      进程内直接 synth_design / opt / place / route，结果完全等价（同样出
#      dcp、bit、时序报告），在受限环境里更稳。
#   2. 仿真与实现分成两个工程：仿真工程保留 testbench，实现工程只装 RTL +
#      约束，层次更干净。
#   3. `set_property top` / `update_compile_order` 加 -quiet：batch 模式下
#      Vivado 不会自动更新源码层次，会刷 "Could not find a top module" 的
#      CRITICAL WARNING，属于批处理模式的行为，不影响结果。
#=============================================================================
set here [file normalize [file dirname [info script]]]
set part "xc7a100tfgg484-2"

set rtl_files [list [file join $here rtl led_flow.v]]
set tb_files  [list [file join $here sim tb_led_flow.v]]
set xdc_files [list [file join $here constrs led_flow.xdc]]

#--------------------------------------------------------------- 公共流程
proc new_project {name dir part} {
    create_project $name $dir -part $part -force
    set_property target_language Verilog [current_project]
}

proc add_sources {rtl_files tb_files xdc_files} {
    add_files -norecurse -fileset sources_1 $rtl_files
    if {[llength $tb_files]  > 0} { add_files -norecurse -fileset sim_1     $tb_files }
    if {[llength $xdc_files] > 0} { add_files -norecurse -fileset constrs_1 $xdc_files }
    # add_files 会把层次更新模式改回自动，这里再设一次（手动模式）
    set_property source_mgmt_mode None [current_project]
}

#--------------------------------------------------------------- 1) 仿真
puts "===== 1) 仿真 ====="
new_project led_flow_sim [file join $here prj sim] $part
add_sources $rtl_files $tb_files $xdc_files
set_property -quiet top led_flow    [get_filesets sources_1]
set_property -quiet top tb_led_flow [get_filesets sim_1]
update_compile_order -quiet -fileset sources_1
update_compile_order -quiet -fileset sim_1
launch_simulation -mode behavioral
run all
close_sim
close_project

#--------------------------------------------------------------- 2) 综合 + 实现
puts "===== 2) 综合 + 实现 ====="
new_project led_flow_impl [file join $here prj impl] $part
add_sources $rtl_files {} $xdc_files
set_property -quiet top led_flow [get_filesets sources_1]
update_compile_order -quiet -fileset sources_1

synth_design -top led_flow -part $part
opt_design
place_design
route_design

report_timing_summary -file [file join $here timing.rpt] -warn_on_violation
report_utilization    -file [file join $here util.rpt]
write_bitstream -force [file join $here led_flow.bit]

set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set whs [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -hold]]
puts "RESULT WNS=$wns WHS=$whs"
puts "===== 全部完成 ====="
close_project
