#=============================================================================
# 跑主工程 hw/sim 下"自包含"的 testbench（DVP_Capture_tb）
#
# 用法（在仓库根目录）：
#   vivado -mode batch -source scripts/run_hw_sim.tcl -log hw_sim.log -journal hw_sim.jou
#
# 为什么只跑 DVP_Capture_tb：
#   另外两个（ddr3_ctrl_2port_tb / fifo_axi4_adapter_tb）依赖 FIFO 与 MIG 的
#   仿真模型，直接跑要么缺模块、要么要把真 MIG 的仿真网表拉进来（几十分钟）。
#   这两块在 lessons/05、lessons/06 里用更完整的 testbench + 行为级替身重做过了，
#   效果等价而且跑得快。
#=============================================================================
set here [file normalize [file dirname [info script]]]
set root [file normalize [file join $here ..]]
set part "xc7a100tfgg484-2"

set rtl_files [list [file join $root hw rtl DVP_Capture DVP_Capture.v]]
set tb_files  [list [file join $root hw sim DVP_Capture_tb.v]]

puts "===== 建工程 ====="
create_project hw_sim [file join $root prj hw_sim] -part $part -force
set_property target_language Verilog [current_project]

add_files -norecurse -fileset sources_1 $rtl_files
add_files -norecurse -fileset sim_1     $tb_files

set_property source_mgmt_mode None [current_project]
set_property -quiet top DVP_Capture    [get_filesets sources_1]
set_property -quiet top DVP_Capture_tb [get_filesets sim_1]
update_compile_order -quiet -fileset sources_1
update_compile_order -quiet -fileset sim_1

puts "===== 跑仿真（原工程的 tb，跑完会 stop）====="
launch_simulation -mode behavioral
run all
close_sim
close_project
puts "===== 完成：日志看 hw/sim 那三个 tb 的说明见 docs/index.md ====="
