#=============================================================================
# 第 6 课：只跑仿真（双端口 DDR3 控制器 + 乒乓）
#
# 用法（在本目录下）：
#   vivado -mode batch -source run_sim.tcl -log sim.log -journal sim.jou
#
# 注意：sim/ 下三个文件是"替身"——
#   mig_7series_0.v   代替真实 MIG 控制器（只有 AXI 从机 + 初始化时序）
#   wr_ddr3_fifo.v / rd_ddr3_fifo.v  代替两个 FIFO IP
# 端口名和真实 IP 完全一致，可以直接替换。
#=============================================================================
set here [file normalize [file dirname [info script]]]
set part "xc7a100tfgg484-2"

set rtl_files [list \
    [file join $here rtl ddr3_ctrl_2port.v]  \
    [file join $here rtl fifo_axi4_adapter.v] \
    [file join $here rtl fifo_to_axi4.v]     \
    [file join $here rtl axi4_to_fifo.v]     ]
set sim_files [list \
    [file join $here sim mig_7series_0.v]   \
    [file join $here sim wr_ddr3_fifo.v]    \
    [file join $here sim rd_ddr3_fifo.v]    \
    [file join $here sim tb_ddr3_2port.v]   ]

create_project ddr3_2p_sim [file join $here prj sim] -part $part -force
set_property target_language Verilog [current_project]

add_files -norecurse -fileset sources_1 $rtl_files
add_files -norecurse -fileset sim_1     $sim_files

set_property source_mgmt_mode None [current_project]
set_property -quiet top ddr3_ctrl_2port [get_filesets sources_1]
set_property -quiet top tb_ddr3_2port   [get_filesets sim_1]
update_compile_order -quiet -fileset sources_1
update_compile_order -quiet -fileset sim_1

launch_simulation -mode behavioral
run all
close_sim
close_project
