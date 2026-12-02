#=============================================================================
# 第 5 课：只跑仿真（FIFO ↔ AXI4 双向搬运）
#
# 用法（在本目录下）：
#   vivado -mode batch -source run_sim.tcl -log sim.log -journal sim.jou
#=============================================================================
set here [file normalize [file dirname [info script]]]
set part "xc7a100tfgg484-2"

set rtl_files [list \
    [file join $here rtl fifo_to_axi4.v]  \
    [file join $here rtl axi4_to_fifo.v]  ]
set tb_files  [list \
    [file join $here sim axi_ram_model.v] \
    [file join $here sim tb_fifo_axi4.v]  ]

create_project ddr3_axi_sim [file join $here prj sim] -part $part -force
set_property target_language Verilog [current_project]

add_files -norecurse -fileset sources_1 $rtl_files
add_files -norecurse -fileset sim_1     $tb_files

set_property source_mgmt_mode None [current_project]
set_property -quiet top fifo_to_axi4   [get_filesets sources_1]
set_property -quiet top tb_fifo_axi4   [get_filesets sim_1]
update_compile_order -quiet -fileset sources_1
update_compile_order -quiet -fileset sim_1

launch_simulation -mode behavioral
run all
close_sim
close_project
