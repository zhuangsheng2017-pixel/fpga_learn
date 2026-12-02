# 引脚表（ACX720-V3 / xc7a100tfgg484-2）

全部来自 `hw/constrs/io.xdc`；IOSTANDARD 一律 **LVCMOS33**。
DDR3 引脚不在这里——它们在 MIG 自己的 `hw/ip/mig_7series_0/mig_7series_0_ooc.xdc` 里。

## 系统

| 信号 | 引脚 | 说明 |
| --- | --- | --- |
| `clk50m` | **Y18** | 板载 50 MHz 晶振，PLL 输入；`create_clock -period 20` |
| `reset_n` | **B21** | S4 按键，低有效 |

## LED

| 信号 | 引脚 |
| --- | --- |
| `led[0]` | M22 |
| `led[1]` | N22 |
| `led[2]` | L21 |
| `led[3]` | K21 |

顶层里 `led = {camera_init_done, camera_rst_n, ddr3_init_done, pll_locked}`。

## 摄像头（板载接口）

| 信号 | 引脚 | 备注 |
| --- | --- | --- |
| `camera_rst_n` | N20 | |
| `camera_xclk` | M17 | PLL 出 24 MHz（实际 23.81 MHz） |
| `camera_pclk` | B1 | 输入时钟，需 `CLOCK_DEDICATED_ROUTE FALSE` |
| `camera_href` | A1 | |
| `camera_vsync` | B2 | |
| `camera_sclk` | M20 | SCCB，上拉 |
| `camera_sdat` | L18 | SCCB，双向，上拉 |
| `camera_data[0]` | J2 | |
| `camera_data[1]` | J1 | |
| `camera_data[2]` | G1 | |
| `camera_data[3]` | H2 | |
| `camera_data[4]` | F1 | |
| `camera_data[5]` | G2 | |
| `camera_data[6]` | D1 | |
| `camera_data[7]` | E1 | |

> `io.xdc` 里有一句 `set_property CLOCK_DEDICATED_ROUTE FALSE [get_nets camera_pclk_IBUF]`：
> `camera_pclk` 不是时钟专用引脚，不加这句布线会报错。

## TFT（扩展口 GPIO2，5.0 寸 800×480 / 4.3 寸 480×272 通用）

| 信号 | 引脚 | 信号 | 引脚 |
| --- | --- | --- | --- |
| `TFT_pwm`（背光） | AB21 | `TFT_de` | AB22 |
| `TFT_hs` | V19 | `TFT_vs` | Y19 |
| `TFT_clk` | AB20 | | |

数据线（RGB565）：

| 位 | 引脚 | 位 | 引脚 |
| --- | --- | --- | --- |
| `TFT_rgb[15]` (R4) | N14 | `TFT_rgb[7]` (G1) | P15 |
| `TFT_rgb[14]` (R3) | P16 | `TFT_rgb[6]` (G0) | R16 |
| `TFT_rgb[13]` (R2) | R17 | `TFT_rgb[5]` (B4) | N13 |
| `TFT_rgb[12]` (R1) | N15 | `TFT_rgb[4]` (B3) | U17 |
| `TFT_rgb[11]` (R0) | L6 | `TFT_rgb[3]` (B2) | U18 |
| `TFT_rgb[10]` (G5) | T18 | `TFT_rgb[2]` (B1) | P14 |
| `TFT_rgb[9]` (G4) | N17 | `TFT_rgb[1]` (B0) | R14 |
| `TFT_rgb[8]` (G3) | P17 | `TFT_rgb[0]` | R18 |

> 注意 `TFT_rgb[0]` 在顶层映射到 `Disp_Blue[0]`，而 `TFT_rgb[15:11]` 是红、`[10:5]` 是绿、
> `[4:0]` 是蓝——**和常见的 RGB565 位序一致**，别被 `[0]` 那个引脚名误导。

## 换屏要改哪里

| 屏 | 分辨率 | 像素时钟 | 改动 |
| --- | --- | --- | --- |
| 5.0 寸（默认） | 800×480 | 33 MHz | 无 |
| 4.3 寸 | 480×272 | 9 MHz | `disp_parameter_cfg.v` 换 `HW_TFT43`；顶层 `clk_disp = loc_clk9m`；`IMAGE_WIDTH/HEIGHT` 改 480/272 |
