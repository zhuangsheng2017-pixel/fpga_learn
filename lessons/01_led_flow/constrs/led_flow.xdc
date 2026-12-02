# 第 1 课约束：ACX720-V3 (xc7a100tfgg484-2)
set_property BITSTREAM.CONFIG.UNUSEDPIN Pullnone [current_design]

# 50MHz 系统时钟
set_property PACKAGE_PIN Y18 [get_ports clk50m]
set_property IOSTANDARD LVCMOS33 [get_ports clk50m]

# 复位按键 S4（低有效）
set_property PACKAGE_PIN B21 [get_ports reset_n]
set_property IOSTANDARD LVCMOS33 [get_ports reset_n]

# 4 个 LED
set_property PACKAGE_PIN M22 [get_ports {led[0]}]
set_property PACKAGE_PIN N22 [get_ports {led[1]}]
set_property PACKAGE_PIN L21 [get_ports {led[2]}]
set_property PACKAGE_PIN K21 [get_ports {led[3]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[*]}]

#-----------------------------------------------------------------------------
# 时序约束：告诉工具 clk50m 是 20ns 周期的时钟
# 没有这一行，所有时序路径都是"未约束"，WNS 无从谈起
#-----------------------------------------------------------------------------
create_clock -period 20.000 -name sys_clk [get_ports clk50m]
