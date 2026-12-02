#=============================================================================
# 第 4 课：综合 + 实现 + 报告（不出 bit）
#
# 用法（在本目录下）：
#   vivado -mode batch -source run.tcl -log run.log -journal run.jou
#
# 为什么要跑综合：DVP_Capture 里有一堆比较器、计数器和字节拼接，
# 看看它在 PCLK 域里能跑多快、占多少资源，比"仿真通过"更有说服力。
#
# 为什么不出 bit：本课没有做引脚约束（真正上板要等第 7 课把摄像头、
# DDR3、TFT 拼在一起），没有引脚就没有合法的 bitstream。
#=============================================================================
set here [file normalize [file dirname [info script]]]
set part "xc7a100tfgg484-2"

set rtl_files [list [file join $here rtl DVP_Capture.v]]
set xdc_files [list [file join $here constrs dvp.xdc]]

puts "===== 1) 建工程 ====="
create_project dvp_board [file join $here prj impl] -part $part -force
set_property target_language Verilog [current_project]

add_files -norecurse -fileset sources_1 $rtl_files
add_files -norecurse -fileset constrs_1 $xdc_files

set_property source_mgmt_mode None [current_project]
set_property -quiet top DVP_Capture [get_filesets sources_1]
update_compile_order -quiet -fileset sources_1

puts "===== 2) 综合 ====="
synth_design -top DVP_Capture -part $part

puts "===== 3) 实现 ====="
opt_design
place_design
route_design

puts "===== 4) 报告 ====="
report_timing_summary -file [file join $here timing.rpt] -warn_on_violation
report_utilization    -file [file join $here util.rpt]

set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set whs [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -hold]]
puts "RESULT WNS=$wns WHS=$whs"
puts "===== 全部完成（本课不出 bit）====="
close_project
