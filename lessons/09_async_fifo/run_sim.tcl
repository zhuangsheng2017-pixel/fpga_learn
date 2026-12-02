# 第 9 课：只跑仿真（异步 FIFO 跨两个时钟）
# 用法（在本目录下）：
#   vivado -mode batch -source run_sim.tcl -log sim.log -journal sim.jou
set here [file normalize [file dirname [info script]]]
set part "xc7a100tfgg484-2"

create_project async_fifo_sim [file join $here prj sim] -part $part -force
set_property target_language Verilog [current_project]

add_files -norecurse -fileset sources_1 [list [file join $here rtl async_fifo.v]]
add_files -norecurse -fileset sim_1     [list [file join $here sim tb_async_fifo.v] \
                                              [file join $here sim fifo_checker.v]]

set_property source_mgmt_mode None [current_project]
set_property -quiet top async_fifo    [get_filesets sources_1]
set_property -quiet top tb_async_fifo [get_filesets sim_1]
update_compile_order -quiet -fileset sources_1
update_compile_order -quiet -fileset sim_1

launch_simulation -mode behavioral
run all
close_sim
close_project