#=============================================================================
# 第 2 课：综合 + 实现 + 出 bit（上板用）
#
# 用法（在本目录下）：
#   vivado -mode batch -source run.tcl -log run.log -journal run.jou
#
# 和 run_sim.tcl 的区别：
#   - 这里综合的是「上板顶层」tft_top_pll（带 PLL），不是 tft_top；
#   - PLL 是 IP，.gen/.dcp 不随仓库拷贝：generate_target 只生成 RTL，还得用
#     synth_ip 把它单独综合成 OOC 网表（pll.dcp），顶层综合才能找到
#     module 'pll'。少这一步就报 [Synth 8-439] module 'pll' not found。
#     （project 模式下 synth_ip 会报一条 CRITICAL WARNING 说不支持，可它确实
#      把 dcp 做出来了，实测唯一可行的顺序。这行必须留着。）
#   - add_files 会把 source_mgmt_mode 改回自动，所以在这之后再设 None；
#     set_property top / update_compile_order 加 -quiet 压掉 batch 模式的
#     "Could not find a top module" 警告。
#=============================================================================
set here [file normalize [file dirname [info script]]]
set part "xc7a100tfgg484-2"

set rtl_files [list \
    [file join $here rtl colorbar_gen.v] \
    [file join $here rtl disp_driver.v]  \
    [file join $here rtl tft_top.v]      \
    [file join $here rtl tft_top_pll.v]  ]
set xdc_files [list [file join $here constrs tft_top.xdc]]
set ip_files  [list [file join $here ip pll pll.xci]]

puts "===== 1) 建工程 ====="
create_project tft_board [file join $here prj impl] -part $part -force
set_property target_language Verilog [current_project]

add_files -norecurse -fileset sources_1 $rtl_files
add_files -norecurse -fileset constrs_1 $xdc_files
add_files -norecurse -fileset sources_1 $ip_files

set_property include_dirs [list [file join $here rtl]] [get_filesets sources_1]
set_property source_mgmt_mode None [current_project]
set_property -quiet top tft_top_pll [get_filesets sources_1]
update_compile_order -quiet -fileset sources_1

puts "===== 2) 生成 PLL 输出产物 + OOC 综合 ====="
generate_target all [get_ips pll]
synth_ip [get_ips pll]

puts "===== 3) 综合 ====="
synth_design -top tft_top_pll -part $part

puts "===== 4) 实现 ====="
opt_design
place_design
route_design

puts "===== 5) 报告 + bit ====="
report_timing_summary -file [file join $here timing.rpt] -warn_on_violation
report_utilization    -file [file join $here util.rpt]
write_bitstream -force [file join $here tft_colorbar.bit]

set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set whs [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -hold]]
puts "RESULT WNS=$wns WHS=$whs"
puts "===== 全部完成 ====="
close_project
