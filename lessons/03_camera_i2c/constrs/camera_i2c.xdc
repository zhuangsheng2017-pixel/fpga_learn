#=============================================================================
# 第 3 课约束：ACX720-V3 / xc7a100tfgg484-2
# 只保留系统时钟、复位、LED 和摄像头 SCCB / XCLK 这几组引脚，
# 其余和主工程 constrs/io.xdc 一致。
#=============================================================================

set_property BITSTREAM.CONFIG.UNUSEDPIN Pullnone [current_design]

#---------------------------------------------------------------- 时钟 / 复位
set_property PACKAGE_PIN Y18 [get_ports clk50m]
set_property IOSTANDARD LVCMOS33 [get_ports clk50m]
# 名字和 PLL IP 自带约束保持一致，避免 "completely overrides clock" 的冲突
create_clock -period 20.000 -name clk50m [get_ports clk50m]

set_property PACKAGE_PIN B21 [get_ports reset_n]
set_property IOSTANDARD LVCMOS33 [get_ports reset_n]

#---------------------------------------------------------------- LED
set_property PACKAGE_PIN M22 [get_ports {led[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[0]}]
set_property PACKAGE_PIN N22 [get_ports {led[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[1]}]
set_property PACKAGE_PIN L21 [get_ports {led[2]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[2]}]
set_property PACKAGE_PIN K21 [get_ports {led[3]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[3]}]

#---------------------------------------------------------------- 摄像头（板载接口）
set_property PACKAGE_PIN M17 [get_ports camera_xclk]
set_property IOSTANDARD LVCMOS33 [get_ports camera_xclk]

set_property PACKAGE_PIN M20 [get_ports camera_sclk]
set_property IOSTANDARD LVCMOS33 [get_ports camera_sclk]
set_property PULLUP true [get_ports camera_sclk]

set_property PACKAGE_PIN L18 [get_ports camera_sdat]
set_property IOSTANDARD LVCMOS33 [get_ports camera_sdat]
set_property PULLUP true [get_ports camera_sdat]
