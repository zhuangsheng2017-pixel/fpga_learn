#=============================================================================
# 主工程时序约束（和 io.xdc 分开：一个是"接哪个脚"，一个是"要多快"）
#
# 之前的工程只写了 create_clock(clk50m)，于是：
#   * camera_pclk 域的 112 个寄存器完全没有时钟定义（check_timing 报 no_clock）
#   * 摄像头 11 个输入端口没有 input delay
#   * TFT / LED / I2C 共 24 个输出端口没有 output delay
# 这一份把这三类都补上，并把真正异步的时钟域声明清楚。
#
# 所有数值都是"估算值/占位值"，注释里写清依据；真实板卡上应当用示波器或 IBIS 仿真校准。
# 注意：本仓库没有这块板的 PCB 原理图/走线长度/叠层资料，也没有屏和摄像头的 datasheet，
# 这些数只用于演示约束流程、让工具能跑时序分析，不能当上板签核依据。
#=============================================================================

#---------------------------------------------------------------- 摄像头：源同步输入
# OV5640 在 800x480 RGB565 下 PCLK 约 33 MHz；这里按 50 MHz（20 ns）收紧一点，
# 留出余量。真实 pclk 频率由 0x3035/0x3036/0x3108 等寄存器决定。
create_clock -period 20.000 -name pclk [get_ports camera_pclk]

# 数据与 Href/Vsync 由摄像头随 pclk 一起发出，板级走线偏斜按 2 ns 估计
set_input_delay -clock pclk -max 2.000 [get_ports {camera_data[*] camera_href camera_vsync}]
set_input_delay -clock pclk -min 0.500 [get_ports {camera_data[*] camera_href camera_vsync}]

#---------------------------------------------------------------- TFT：源同步输出
# TFT_clk 是把 clk_out4（33.33 MHz / 30 ns）直接送出去的"转发时钟"，
# 屏在它的上升沿采样 RGB/HS/VS/DE。这里用一个同频虚拟时钟做参考，
# 输出延时按"板级走线 + 屏的建立/保持要求"估计。
create_clock -period 30.000 -name virt_tft
set_output_delay -clock virt_tft -max 5.000 [get_ports {TFT_rgb[*] TFT_hs TFT_vs TFT_de}]
set_output_delay -clock virt_tft -min 1.000 [get_ports {TFT_rgb[*] TFT_hs TFT_vs TFT_de}]

#---------------------------------------------------------------- 异步时钟域
# 摄像头 pclk 和板上所有时钟都不同源，跨域只经过 wr_ddr3_fifo（异步 FIFO），
# 所以把它们声明成异步组合，避免工具去做没有意义的跨域时序分析。
set_clock_groups -asynchronous \
    -group [get_clocks pclk] \
    -group [get_clocks clk50m] \
    -group [get_clocks clk_out1_pll] \
    -group [get_clocks clk_out2_pll] \
    -group [get_clocks clk_out3_pll] \
    -group [get_clocks clk_out4_pll] \
    -group [get_clocks clk_out5_pll]

#---------------------------------------------------------------- 慢速/静态信号
# 这些都是"人眼/寄存器级别"的慢信号，跑时序没有意义：
#   led        ：1 Hz 级别
#   I2C/SCCB   ：400 kHz，且是开漏总线
#   camera_xclk：24 MHz 输出给摄像头的时钟，不采样数据
set_false_path -to [get_ports {led[*]}]
set_false_path -to [get_ports {camera_sclk}]
set_false_path -from [get_ports {camera_sdat}]
set_false_path -to [get_ports {camera_sdat}]
set_false_path -to [get_ports {camera_xclk}]
set_false_path -to [get_ports {camera_rst_n}]