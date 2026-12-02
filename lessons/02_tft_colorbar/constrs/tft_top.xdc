#=============================================================================
# 第 2 课约束：ACX720-V3 / xc7a100tfgg484-2
#
# 与 ov5640_ddr3_tft 工程的 constrs/io.xdc 完全相同的引脚，只是把没用到
# 的摄像头 / DDR3 管脚去掉了（本课只驱动 TFT 排针和 LED）。
#=============================================================================

# 未用管脚处理：不驱动、不上下拉，避免和 TFT 排针打架
set_property BITSTREAM.CONFIG.UNUSEDPIN Pullnone [current_design]

#---------------------------------------------------------------- 时钟 / 复位
# 板载 50 MHz 晶振
set_property PACKAGE_PIN Y18 [get_ports clk50m]
set_property IOSTANDARD LVCMOS33 [get_ports clk50m]
create_clock -period 20.000 -name clk50m [get_ports clk50m]
# 名字故意和 PLL IP 自带约束里那个（clk_in1 端口 → 网线名 clk50m）保持一致，
# 否则 Vivado 会报 "Clock 'sys_clk' completely overrides clock 'clk50m'" 的
# CRITICAL WARNING：两条约束指向同一个输入端口，后读到的会覆盖先读到的。

# S4 按键，低有效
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

#---------------------------------------------------------------- TFT（扩展口 GPIO2）
set_property PACKAGE_PIN AB21 [get_ports TFT_pwm]
set_property IOSTANDARD LVCMOS33 [get_ports TFT_pwm]
set_property PACKAGE_PIN AB22 [get_ports TFT_de]
set_property IOSTANDARD LVCMOS33 [get_ports TFT_de]
set_property PACKAGE_PIN V19  [get_ports TFT_hs]
set_property IOSTANDARD LVCMOS33 [get_ports TFT_hs]
set_property PACKAGE_PIN Y19  [get_ports TFT_vs]
set_property IOSTANDARD LVCMOS33 [get_ports TFT_vs]
set_property PACKAGE_PIN AB20 [get_ports TFT_clk]
set_property IOSTANDARD LVCMOS33 [get_ports TFT_clk]

set_property PACKAGE_PIN N14 [get_ports {TFT_rgb[15]}]
set_property IOSTANDARD LVCMOS33 [get_ports {TFT_rgb[15]}]
set_property PACKAGE_PIN P16 [get_ports {TFT_rgb[14]}]
set_property IOSTANDARD LVCMOS33 [get_ports {TFT_rgb[14]}]
set_property PACKAGE_PIN R17 [get_ports {TFT_rgb[13]}]
set_property IOSTANDARD LVCMOS33 [get_ports {TFT_rgb[13]}]
set_property PACKAGE_PIN N15 [get_ports {TFT_rgb[12]}]
set_property IOSTANDARD LVCMOS33 [get_ports {TFT_rgb[12]}]
set_property PACKAGE_PIN L6  [get_ports {TFT_rgb[11]}]
set_property IOSTANDARD LVCMOS33 [get_ports {TFT_rgb[11]}]
set_property PACKAGE_PIN T18 [get_ports {TFT_rgb[10]}]
set_property IOSTANDARD LVCMOS33 [get_ports {TFT_rgb[10]}]
set_property PACKAGE_PIN N17 [get_ports {TFT_rgb[9]}]
set_property IOSTANDARD LVCMOS33 [get_ports {TFT_rgb[9]}]
set_property PACKAGE_PIN P17 [get_ports {TFT_rgb[8]}]
set_property IOSTANDARD LVCMOS33 [get_ports {TFT_rgb[8]}]
set_property PACKAGE_PIN P15 [get_ports {TFT_rgb[7]}]
set_property IOSTANDARD LVCMOS33 [get_ports {TFT_rgb[7]}]
set_property PACKAGE_PIN R16 [get_ports {TFT_rgb[6]}]
set_property IOSTANDARD LVCMOS33 [get_ports {TFT_rgb[6]}]
set_property PACKAGE_PIN N13 [get_ports {TFT_rgb[5]}]
set_property IOSTANDARD LVCMOS33 [get_ports {TFT_rgb[5]}]
set_property PACKAGE_PIN U17 [get_ports {TFT_rgb[4]}]
set_property IOSTANDARD LVCMOS33 [get_ports {TFT_rgb[4]}]
set_property PACKAGE_PIN U18 [get_ports {TFT_rgb[3]}]
set_property IOSTANDARD LVCMOS33 [get_ports {TFT_rgb[3]}]
set_property PACKAGE_PIN P14 [get_ports {TFT_rgb[2]}]
set_property IOSTANDARD LVCMOS33 [get_ports {TFT_rgb[2]}]
set_property PACKAGE_PIN R14 [get_ports {TFT_rgb[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {TFT_rgb[1]}]
set_property PACKAGE_PIN R18 [get_ports {TFT_rgb[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {TFT_rgb[0]}]

#---------------------------------------------------------------- 说明
# 像素时钟 clk_pix 来自 PLL 的 clk_out4，Vivado 会从 clk50m 自动推导出它的
# 派生时钟并做时序分析，所以这里不需要再写 create_generated_clock。
# TFT_clk 是把 clk_pix 直接送到管脚（转发时钟），本课不做输出延时约束。
