#=============================================================================
# 第 7 课：把 1–6 课拼成完整工程（真 MIG，出 bit）
#
# 用法（在本目录下）：
#   vivado -mode batch -source run.tcl -log run.log -journal run.jou
#
# 和前面几课不同，这一课**不再放替身**：
#   * RTL 直接用仓库根目录的 rtl/（15 个 .v，和原工程逐字节一致）
#   * IP 直接用根目录 ip/ 下的 4 个真实 IP：pll、mig_7series_0、wr_ddr3_fifo、rd_ddr3_fifo
#   * 约束用根目录 constrs/io.xdc
#
# 之所以复用根目录而不是再拷一份：IP 目录有 30 MB，而且这一课的意义就是
# "原样把真家伙拼起来"，拷贝反而弱化了这个目的。
#
# 预期耗时：IP 生成 + MIG OOC 综合 + 顶层综合/实现/bit，约 10–20 分钟。
#=============================================================================
set here [file normalize [file dirname [info script]]]
set root [file normalize [file join $here .. ..]]
set part "xc7a100tfgg484-2"

#-------------------------------------------------------------------- 源文件
# 显式列出所有子目录（camera_init/i2c_control、ddr3_ctrl_2port/fifo_axi4_adapter
# 都是两层，递归 glob 在 batch 模式下容易出岔子，这里写死最稳）
set rtl_files [list]
foreach sub {
    top camera_init camera_init/i2c_control
    DVP_Capture ddr3_ctrl_2port ddr3_ctrl_2port/fifo_axi4_adapter
    disp_driver sim_dat_gen
} {
    foreach f [glob -nocomplain -directory [file join $root hw rtl $sub] *.v] {
        lappend rtl_files $f
    }
}
puts "== RTL 文件：[llength $rtl_files] 个"
set xdc_files [list \
    [file join $root hw constrs io.xdc]    \
    [file join $root hw constrs timing.xdc]]
set ip_files  [list \
    [file join $root hw ip pll pll.xci]                    \
    [file join $root hw ip mig_7series_0 mig_7series_0.xci] \
    [file join $root hw ip wr_ddr3_fifo wr_ddr3_fifo.xci]  \
    [file join $root hw ip rd_ddr3_fifo rd_ddr3_fifo.xci]  ]

puts "===== 1) 建工程（[llength $rtl_files] 个 RTL，4 个 IP）====="
create_project ov5640_top [file join $here prj impl] -part $part -force
set_property target_language Verilog [current_project]

add_files -norecurse -fileset sources_1 $rtl_files
add_files -norecurse -fileset constrs_1 $xdc_files
add_files -norecurse -fileset sources_1 $ip_files

# disp_driver.v 里 `include "disp_parameter_cfg.v"
set_property include_dirs [list [file join $root rtl disp_driver]] [get_filesets sources_1]
set_property source_mgmt_mode None [current_project]
set_property -quiet top ov5640_ddr3_tft [get_filesets sources_1]
update_compile_order -quiet -fileset sources_1

puts "===== 2) 生成 IP 产物 + OOC 综合（MIG 要跑一会儿）====="
generate_target all [get_ips]
foreach ip [get_ips] {
    set dcp [file join [file dirname [get_property IP_FILE $ip]] "[get_property NAME $ip].dcp"]
    if {[file exists $dcp]} {
        puts "---- $ip 的 dcp 已存在，跳过 synth_ip ----"
    } else {
        puts "---- synth_ip $ip ----"
        synth_ip $ip
    }
}

puts "===== 3) 顶层综合 ====="
synth_design -top ov5640_ddr3_tft -part $part

puts "===== 4) 实现 ====="
opt_design
place_design
route_design

puts "===== 5) 报告 + bit ====="
report_timing_summary -file [file join $here timing.rpt] -warn_on_violation
report_utilization    -file [file join $here util.rpt]
write_bitstream -force [file join $here ov5640_ddr3_tft.bit]

set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set whs [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -hold]]
puts "RESULT WNS=$wns WHS=$whs"
puts "===== 全部完成 ====="
close_project
