# 从零开始学 FPGA · 摄像头采集 → DDR3 缓存 → TFT 显示

本目录以 **ch46_acx720_ov5640_ddr3_tft**（OV5640 摄像头采集、DDR3 缓存、TFT 显示）为蓝本，
把该设计中**真正参与综合的 RTL**和**用到的 IP 核**单独抽出来，作为从零复现、逐模块吃透这个设计的起点。

- 只搬源码与 IP 本体，**不搬**工程级构建产物（`.runs / .cache / .gen / .hw / .sim / .ip_user_files`）。
- 原工程保持原样、仍可直接打开编译；本目录里的都是**副本**（已逐字节校验一致）。

---

## 1. 目录结构

```
从零开始学fpga/
├─ README.md                        ← 本文件
├─ rtl/                             ← 设计源码（15 个 .v）
│  ├─ top/ov5640_ddr3_tft.v                 顶层：例化 pll / camera_init / DVP_Capture / disp_driver / ddr3_ctrl_2port
│  ├─ camera_init/                          摄像头 SCCB 初始化
│  │  ├─ camera_init.v
│  │  ├─ ov5640_init_table_rgb.v            寄存器表：RGB 输出（本设计用）
│  │  ├─ ov5640_init_table_jpeg.v           寄存器表：JPEG 输出（备用）
│  │  ├─ ov7725_init_table_rgb.v            寄存器表：OV7725（兼容）
│  │  └─ i2c_control/{i2c_control.v, i2c_bit_shift.v}
│  ├─ DVP_Capture/DVP_Capture.v             DVP 8bit → 16bit RGB565 采集
│  ├─ ddr3_ctrl_2port/                      双端口 DDR3 读写控制器
│  │  ├─ ddr3_ctrl_2port.v
│  │  └─ fifo_axi4_adapter/{fifo_axi4_adapter.v, fifo_to_axi4.v, axi4_to_fifo.v}
│  ├─ disp_driver/                          TFT 时序驱动
│  │  ├─ disp_driver.v
│  │  └─ disp_parameter_cfg.v               分行/分场参数（被 `include，无 module）
│  └─ sim_dat_gen/sim_dat_gen.v             仿真用彩条数据源（默认被注释）
├─ sim/                             ← 3 个 testbench
│  ├─ DVP_Capture_tb.v
│  ├─ ddr3_ctrl_2port_tb.v
│  └─ fifo_axi4_adapter_tb.v
├─ ip/                              ← 5 个 IP 核（.xci 及随带文件）
│  ├─ pll/                                  50M→50/200/24/33/9 MHz，locked
│  ├─ mig_7series_0/                        ★ 主设计真正例化的 DDR3 控制器
│  ├─ mig_7series_1/                        MIG 示例工程用的控制器（参考件）
│  ├─ wr_ddr3_fifo/                         写侧异步 FIFO（pclk → MIG 时钟域）
│  └─ rd_ddr3_fifo/                         读侧异步 FIFO（MIG → 显示时钟域）
├─ constrs/io.xdc                   ← 引脚 + IOSTANDARD + 未用管脚处理（101 行）
├─ reference/loose_v/               ← 上层目录里原本散落的 8 个 .v 副本（仅存档，勿混用）
├─ scripts/create_project.tcl       ← 一键重建 Vivado 工程
├─ lessons/                         ← 逐课练习工程（每课自成一体，可直接跑）
│  ├─ README.md                              课程表 + 精讲模板 + 节奏约定
│  ├─ 01_led_flow/                           1 Hz 流水灯：工具链 + 计数器 + 仿真
│  ├─ 02_tft_colorbar/                       TFT 彩条：disp_driver + 时序自检（不碰 DDR3）
│  ├─ 03_camera_i2c/                         摄像头 SCCB 初始化：252 条寄存器逐条验收
│  ├─ 04_dvp_capture/                        DVP 采集：字节流 → RGB565，字节序/地址/丢帧全验
│  ├─ 05_ddr3_loopback/                      FIFO ↔ AXI4：突发、wlast、地址自增、反压
│  ├─ 06_ddr3_2port/                         双端口 DDR3：乒乓 + 1024 像素回环
│  └─ 07_top_integrate/                      顶层拼装：15 个 RTL + 4 个真 IP，出 bit
├─ docs/file_list.md                  ← 每个文件的来源路径与大小
└─ vivado_prj/                      ← （脚本生成，可删）ov5640_ddr3_tft.xpr 及其构建目录
```

---

### 仓库里提交什么、不提交什么

| 提交 | 说明 |
| --- | --- |
| `rtl/ sim/ constrs/ ip/ docs/ scripts/` | 主工程的源与 IP 本体（IP 只留 `.xci/.xml/.dcp/user_design` 等"源"） |
| `lessons/01…07` | 每课的精讲 README、RTL/TB、脚本；`.bit` 和时序报告也保留 |
| 不提交 | `prj/`、`.Xil/`、`*.log`、`*.jou`、`*.wdb`、`*.bit`（根目录构建）、`ip/*/hdl|sim|synth|_tmp` 等 IP 生成物 |

生成物都能用 `generate_target` / `synth_ip` / `run.tcl` 重建，所以不占仓库体积——
克隆下来约 33 MB，跑一遍第 7 课的 `run.tcl` 就又能出 bit。

---
## 2. 设计概览

**板卡 / 器件**：ACX720-V3，`xc7a100tfgg484-2`，Vivado 2018.3，Verilog，无 Block Design。

**数据通路**

```
                     ┌────────── camera_pclk 域 ──────────┐
 camera_data[7:0] →  DVP_Capture  →  image_data[15:0]  →  wr_ddr3_fifo
 camera_vsync/href      (RAW→RGB565)                        │
                                                            ▼
                                                     fifo_to_axi4 ── AXI4(写)
                                                            │
                                                    ┌───────▼────────┐
                                                    │ mig_7series_0  │ → DDR3 (16bit)
                                                    │  (DDR3 控制器) │
                                                    └───────┬────────┘
                                                            │  AXI4(读)
   disp_driver  ←  rdfifo_dout[15:0]  ←  rd_ddr3_fifo  ←  axi4_to_fifo
   (33MHz 像素时钟)     rdfifo_rden ──────────┘
        │
        └→ TFT_hs / TFT_vs / TFT_de / TFT_clk / TFT_rgb[15:0]
```

**其它分支**

| 功能 | 路径 |
| --- | --- |
| 摄像头初始化（I2C/SCCB） | `camera_init` → `i2c_control` → `i2c_bit_shift` → `camera_sclk/camera_sdat` |
| 时钟 | `clk50m` → `pll`：50M（初始化逻辑）、200M（MIG 输入）、24M（`camera_xclk`）、33M（TFT 像素）、9M（4.3 寸屏备用） |
| 复位 | `ddr3_rst_n = pll_locked`；`g_rst_p = ~ddr3_init_done`（MIG 校准完成后才放开采集/显示） |
| 指示 | `led = {camera_init_done, camera_rst_n, ddr3_init_done, pll_locked}` |

**显示参数**（`rtl/top/ov5640_ddr3_tft.v`）

```verilog
parameter IMAGE_WIDTH  = 800;   // 5.0 寸屏
parameter IMAGE_HEIGHT = 480;
assign clk_disp = loc_clk33m;
// 4.3 寸屏：480×272，clk_disp 用 loc_clk9m（文件内已有注释掉的备选）
```

**MIG 配置**（`ip/mig_7series_0/mig_a.prj`）：MT41J128M16XX-125，16 bit 数据位宽，4:1 PHY，
输入时钟 200 MHz，BANK_ROW_COLUMN 地址映射。

---

## 3. 重建 Vivado 工程

### 方式 A：图形界面（推荐第一次手动做一遍）

1. `Create Project` → 名称 `ov5640_ddr3_tft`，位置选本目录下的 `vivado_prj`（或任意空目录）。
2. 类型选 `RTL Project`；`Do not specify sources at this time` **不勾**，然后一路 Next。
3. Part 选 `xc7a100tfgg484-2`（ACX720-V3 100T）。
4. `Add Sources` → *Add or create design sources* → `Add Files` → 加入 `rtl` 下全部 15 个 `.v`
   （`Copy sources into project` **不要勾**，让工程直接引用本目录）。
5. `Add Sources` → *Add or create simulation sources* → 加入 `sim` 下 3 个 `_tb.v`。
6. `Add Sources` → *Add or create constraints* → 加入 `constrs/io.xdc`。
7. `Add Sources` → *Add Existing IP* → 依次选 `ip/pll/pll.xci`、`ip/mig_7series_0/mig_7series_0.xci`、
   `ip/mig_7series_1/mig_7series_1.xci`、`ip/rd_ddr3_fifo/rd_ddr3_fifo.xci`、`ip/wr_ddr3_fifo/wr_ddr3_fifo.xci`。
8. 设置顶层：`rtl/top/ov5640_ddr3_tft.v`；若提示 `disp_parameter_cfg.v` 找不到，
   在 `Settings → General → Verilog Include Directories` 加入 `rtl/disp_driver`。
9. `Generate Output Products`（对 5 个 IP，Global 即可）→ `Run Synthesis` → `Run Implementation` → `Generate Bitstream`。

### 方式 B：脚本

```powershell
cd C:\Users\12614\Desktop\ch46_acx720_ov5640_ddr3_tft\从零开始学fpga
vivado -mode batch -source scripts/create_project.tcl
```

生成 `vivado_prj/ov5640_ddr3_tft.xpr`，已配好 RTL / TB / 约束 / 5 个 IP、include 路径，
并自动生成 5 个 IP 的输出产物（脚本在 Vivado 2018.3 上执行通过）。
建好后用 GUI 打开工程跑综合即可——纯命令行 batch 模式下 Vivado 的层次更新不一定生效，
那不是文件的问题，在 GUI 里打开一次就会重建。

---

## 4. 关于 IP

| IP | 用途 | 说明 |
| --- | --- | --- |
| `pll` | 时钟 | 输入 50 MHz，输出 50 / 200 / 24 / 33 / 9 MHz + `locked` |
| `mig_7series_0` | **主设计 DDR3 控制器** | 顶层例化的是它：`mig_7series_0 u_mig_7series_0 (...)` |
| `mig_7series_1` | MIG 示例工程 | 只被同级 `mig_7series_1_ex` 工程使用，本设计**没有**例化；保留作 MIG 独立参考 |
| `wr_ddr3_fifo` / `rd_ddr3_fifo` | 跨时钟域缓冲 | 16 bit 数据，写侧 `camera_pclk`、读侧 `clk_disp` |

IP 目录是**整份原样拷贝**（共 156 个文件 / 32 MB），包括 `.xci`、`.veo`（例化模板）、`.dcp`、
`*_sim_netlist.v/.vhdl`、`mig_a.prj/.mig.prj`，以及 `<ip>/<ip>/user_design` 下的 RTL 与 XDC。

> 为什么连 `.dcp` 也不删：实测只留 `.xci` 时，工程直接 `synth` 会报
> `ERROR: [Runs 36-527] DCP does not exist`。要么保留 `.dcp`，要么先执行
> `generate_target all [get_ips]` 重新生成——脚本里两者都做了，所以克隆下来即可综合。

> 注意：`mig_7series_0` 与 `mig_7series_1` 名字不同、但**不能互换**——工程里例化的名字是 `mig_7series_0`。

---

## 5. 注意事项

1. **源码编码是 GBK/GB2312**（中文注释），不是 UTF-8。VS Code 里请用 `GB18030` 打开；
   Vivado 在中文 Windows 下显示正常。若改存成 UTF-8，请保持全工程一致。
2. `reference/loose_v/` 的 8 个 `.v` 原本散落在上层目录，是**去注释的精简版**，而且部分默认参数
   与工程版不同，例如：
   - `fifo_axi4_adapter.v`：`WR/RD_AXI_BYTE_ADDR_END` = 1023 vs 767999，`AXI_ADDR_WIDTH` = 29 vs 28
   - `axi4_to_fifo.v`：`AXI_DATA_WIDTH` = 64 vs 128，`FIFO_ADDR_WIDTH` = 8 vs 6
   - `camera_init.v` / `DVP_Capture.v` / `i2c_*`：端口与内部逻辑也有出入

   **以 `rtl/` 下的工程版为准**，`reference/` 只用来对照阅读。
3. `rtl/disp_driver/disp_parameter_cfg.v` 没有 `module`，是被 `disp_driver.v` 用
   `` `include "disp_parameter_cfg.v" `` 引入的参数文件，**不要**当成独立模块。
4. `rtl/sim_dat_gen/sim_dat_gen.v` 在顶层里是注释掉的，只用于无摄像头时仿真出彩条；
   仿真时反过来屏蔽 `DVP_Capture`。两者共用 `image_data` 这组信号。
5. 引脚约束全部在 `constrs/io.xdc`；MIG 自己的 `mig_7series_*_ooc.xdc` 在 IP 目录内部，无需手动添加。
6. 综合时如果报 `You have not generated the output products for IP` 之类提示，先对 5 个 IP
   `Generate Output Products`；报 `module 'xxx' not found` 时，九成是 IP 没生成产物或
   顶层没设对，而不是源码问题（本目录的 15 个 `.v` 与原工程逐字节一致）。
   另外，Vivado 2018.3 对**中文路径**支持一般，若遇到无从解释的怪问题，把整个目录
   改成纯英文名（如 `learn_fpga`）是成本最低的排除手段。

---

## 6. 建议的学习顺序

1. `pll` + LED 闪烁：跑通工具链、确认板子与引脚。
2. `disp_driver` + `disp_parameter_cfg`：先用 `sim_dat_gen` 灌彩条，把 TFT 点亮（不碰 DDR3）。
3. `camera_init` + `i2c_*`：示波器/逻辑分析仪看 `camera_sclk/sdat`，读回 OV5640 寄存器。
4. `DVP_Capture`：`vsync/href/pclk` 三根线抓时序，得到 RGB565 数据流。
5. `wr_ddr3_fifo` + `fifo_to_axi4` + `mig_7series_0`：先写后读、单端口自环验证。
6. `rd_ddr3_fifo` + `axi4_to_fifo` + `ddr3_ctrl_2port`：打通双端口乒乓，画面稳定。
7. 回到顶层 `ov5640_ddr3_tft`，把 1–6 拼起来，调 `IMAGE_WIDTH/HEIGHT` 与 `clk_disp`。

后续步骤（整理章节笔记、逐模块仿真工程等）可以在这个骨架上继续加。

---

## 7. 课程进度（`lessons/`）

每课都是一个**能独立跑通**的小工程：自己的 RTL、testbench、约束、脚本和 README，
不依赖主工程，也不互相依赖。课程表、精讲模板、写作与脚本约定见
[`lessons/README.md`](lessons/README.md)。跑法统一：

```powershell
cd lessons\<课号_课名>
vivado -mode batch -source run_sim.tcl -log sim.log -journal sim.jou   # 只仿真（快）
vivado -mode batch -source run.tcl     -log run.log -journal run.jou   # 综合 + 实现 + bit
```

> `run.tcl` 第一次跑会顺带生成 IP 输出产物（第 2 课的 PLL），多花 1~2 分钟；
> 同一目录再跑就快了。两个脚本都会在 `prj/` 下重建工程，`prj/` 可以随时删。

| 课 | 内容 | 仿真 | 综合/实现 | 上板 |
| --- | --- | --- | --- | --- |
| 01 | 1 Hz 流水灯（工具链 + 分频 + 参数化） | ✅ 6 次移位 0 错误 | ✅ WNS 16.907 ns，22 LUT / 30 FF，已出 bit | ⏳ 等板子 |
| 02 | TFT 彩条（disp_driver + 800×480 时序） | ✅ 1 个完整帧 0 错误 | ✅ WNS 26.242 ns，96 LUT / 59 FF，已出 bit | ⏳ 等板子 |
| 03 | `camera_init` + SCCB（252 条寄存器逐条验收） | ✅ 252 笔全对，Init_Done 50.09 ms | ✅ WNS 15.120 ns，151 LUT / 118 FF / 0.5 BRAM，已出 bit | ⏳ 等板子 |
| 04 | `DVP_Capture`（DVP 字节流 → RGB565） | ✅ 128 像素/帧 全对，0 错误 | ✅ WNS 17.016 ns，35 LUT / 60 FF（无引脚，不出 bit） | ⏳ 第 7 课一起上板 |
| 05 | `fifo_to_axi4` / `axi4_to_fifo`（FIFO ↔ AXI4） | ✅ 64 拍回环 0 错误 | ➖（本课只仿真） | ⏳ 第 7 课一起上板 |
| 06 | `ddr3_ctrl_2port` 双端口乒乓 | ✅ 1024 像素回环 0 错误 | ➖（本课只仿真） | ⏳ 第 7 课一起上板 |
| 07 | 顶层拼装 `ov5640_ddr3_tft`（真 MIG） | ➖（真 MIG 不适合仿真） | ✅ WNS 0.982 ns，6538 LUT / 5645 FF，已出 bit | ⏳ 等板子 |

> 每课的 README 都是**精讲**：时间轴、时间常数推导、逐段代码（带行号）、实测波形、
> 动手实验和自测题，写作约定见 [`lessons/README.md`](lessons/README.md)。
>
> 本机（Vivado 2018.3 + xc7a100tfgg484-2）已实测：仿真、综合、实现、出 bit 全程可用，
> 第 5 课以后涉及 MIG/200 MHz 的时序数字才有参考意义，前两课 WNS 很大是正常的。
