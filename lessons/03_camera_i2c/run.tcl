#=============================================================================
# 第 3 课：综合 + 实现 + 出 bit（上板看 I2C 波形用）
#
# 用法（在本目录下）：
#   vivado -mode batch -source run.tcl -log run.log -journal run.jou
#
# 说明：
#   - 上板顶层是 camera_i2c_top（带 24 MHz PLL），不是 camera_init；
#   - PLL 是 IP，.gen/.dcp 不随仓库拷贝，generate_target 之后还要 synth_ip
#     才能出 pll.dcp（细节见第 2 课 README 的“踩坑”一节）；
#   - 第一次跑要生成 IP 产物，多花 1~2 分钟。
#=============================================================================
set here [file normalize [file dirname [info script]]]
set part "xc7a100tfgg484-2"

set rtl_files [list \
    [file join $here rtl i2c_bit_shift.v]         \
    [file join $here rtl i2c_control.v]           \
    [file join $here rtl ov5640_init_table_rgb.v] \
    [file join $here rtl camera_init.v]           \
    [file join $here rtl camera_i2c_top.v]        ]
set xdc_files [list [file join $here constrs camera_i2c.xdc]]
set ip_files  [list [file join $here ip pll pll.xci]]

puts "===== 1) 建工程 ====="
create_project camera_board [file join $here prj impl] -part $part -force
set_property target_language Verilog [current_project]

add_files -norecurse -fileset sources_1 $rtl_files
add_files -norecurse -fileset constrs_1 $xdc_files
add_files -norecurse -fileset sources_1 $ip_files

set_property source_mgmt_mode None [current_project]
set_property -quiet top camera_i2c_top [get_filesets sources_1]
update_compile_order -quiet -fileset sources_1

puts "===== 2) 生成 PLL 输出产物 + OOC 综合 ====="
generate_target all [get_ips pll]
synth_ip [get_ips pll]

puts "===== 3) 综合 ====="
synth_design -top camera_i2c_top -part $part

puts "===== 4) 实现 ====="
opt_design
place_design
route_design

puts "===== 5) 报告 + bit ====="
report_timing_summary -file [file join $here timing.rpt] -warn_on_violation
report_utilization    -file [file join $here util.rpt]
write_bitstream -force [file join $here camera_i2c.bit]

set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set whs [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -hold]]
puts "RESULT WNS=$wns WHS=$whs"
puts "===== 全部完成 ====="
close_project
