#=====================================================================
# 从零开始学 FPGA —— 用本目录的源码/IP 重建 Vivado 工程
#
# 用法（PowerShell / cmd，先 cd 到本仓库根目录）：
#     vivado -mode batch -source scripts/create_project.tcl
#   指定工程位置：
#     vivado -mode batch -source scripts/create_project.tcl -tclargs D:/fpga_prj
#
# 目标：ACX720-V3 / xc7a100tfgg484-2 / Vivado 2018.3 / Verilog
#
# 说明：脚本做三件事——建工程、把 hw/ 下的 rtl/sim/constrs/ip 加进去、生成 5 个 IP 的
#      输出产物。综合/实现请在 GUI 里点 Run（命令行 batch 下 Vivado 的层次
#      更新可能不生效，属于工具批处理模式的行为，与文件本身无关）。
#=====================================================================

set script_dir [file normalize [file dirname [info script]]]
set root       [file normalize [file join $script_dir ..]]

if {[llength $argv] > 0} {
    set prj_dir [file normalize [lindex $argv 0]]
} else {
    set prj_dir [file join $root vivado_prj]
}

set prj_name "ov5640_ddr3_tft"
set part     "xc7a100tfgg484-2"

proc collect {dir pattern} {
    set out {}
    if {![file isdirectory $dir]} { return $out }
    foreach f [lsort [glob -nocomplain -directory $dir *]] {
        if {[file isdirectory $f]} {
            set out [concat $out [collect $f $pattern]]
        } elseif {[string match $pattern [file tail $f]]} {
            lappend out $f
        }
    }
    return $out
}

set rtl_files [collect [file join $root hw rtl] *.v]
set tb_files  [collect [file join $root hw sim] *.v]
set ip_files  [collect [file join $root hw ip]  *.xci]
set xdc_file  [list [file join $root hw constrs io.xdc] [file join $root hw constrs timing.xdc]]

puts "== 源文件：RTL [llength $rtl_files] 个，TB [llength $tb_files] 个，IP [llength $ip_files] 个"

create_project $prj_name $prj_dir -part $part -force
set_property target_language Verilog [current_project]

add_files -norecurse -fileset sources_1 $rtl_files
add_files -norecurse -fileset sim_1     $tb_files
add_files -norecurse -fileset constrs_1 $xdc_file
add_files -norecurse -fileset sources_1 $ip_files

# disp_driver.v 里 `include "disp_parameter_cfg.v"
set_property include_dirs [list [file join $root hw rtl disp_driver]] [get_filesets sources_1]

set_property top ov5640_ddr3_tft [get_filesets sources_1]
set_property top DVP_Capture_tb  [get_filesets sim_1]

update_compile_order -fileset sources_1

# 由 .xci 重新生成 IP 输出产物（.gen 没有随仓库拷贝）；
# 生成物会写回 ip/<ip>/ 目录下。
puts "== 正在生成 5 个 IP 的输出产物，请稍候……"
generate_target all [get_ips]

puts "== 完成： [file join $prj_dir $prj_name.xpr]"
puts "== 下一步：用 Vivado GUI 打开工程 → Run Synthesis → Run Implementation → Generate Bitstream"
