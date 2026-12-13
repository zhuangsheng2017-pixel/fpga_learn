# 从零开始学 FPGA · OV5640 采集 → DDR3 缓存 → TFT 显示

本仓库以 **ch46_acx720_ov5640_ddr3_tft**（ACX720-V3 开发板，OV5640 摄像头、
DDR3 缓存、5 寸 TFT 显示）为蓝本，做两件事：

1. **主工程**（`hw/`）：把真正参与综合的 RTL、用到的 IP、约束、重建脚本整份抽出，
   可以直接综合、实现、出 bit；
2. **九课精讲**（`lessons/`）：从点灯到完整工程的逐级练习，每课一个核心问题，
   自带 testbench、实测数据和动手实验。

## 0. 30 秒速览

- **它是什么**：ACX720-V3 开发板上 **OV5640 采集 → DDR3 缓存 → TFT 显示**的完整复刻，
  外加九课"从点灯到拼装"的精讲（每课一个核心问题 + 可跑的 testbench + 实测数据）。
- **想看结构** → [docs/architecture.md](docs/architecture.md)（数据通路 / 四个时钟域 / 地址映射）
- **想跟着学** → [lessons/README.md](lessons/README.md)（课程表 + 学习路径）
- **想准备面试** → [docs/interview.md](docs/interview.md)（简历条目 / 3 分钟讲述 / 高频题）
- **想上板** → [docs/board_bringup.md](docs/board_bringup.md)（10 个检查点 + ILA 探针）

**状态**：RTL / 仿真 / 综合 / 实现 / bit 全部完成（WNS 0.982 ns，6538 LUT）；
**上板实测待硬件到货**，到货后按上板剧本走一遍即可。

---

```
fpga_learn/
├─ README.md                     ← 本文件：总览与导航
├─ docs/                         ← 文字资料
│  ├─ index.md                       文档导航
│  ├─ architecture.md                数据通路 / 时钟域 / 复位 / 地址映射
│  ├─ pinout.md                      引脚表（ACX720-V3）
│  ├─ file_list.md                   每个文件的来源路径与大小
│  ├─ interview.md                   面试准备：简历条目 / 3 分钟讲述 / 高频题
│  ├─ board_bringup.md               上板调试剧本：10 个检查点 + ILA 探针 + 故障树
│  └─ sta/                           时序约束与 STA 教程（10 章）
├─ hw/                           ← 主工程（可综合）
│  ├─ rtl/                           15 个 .v（top / camera_init / DVP_Capture /
│  │                                 ddr3_ctrl_2port / disp_driver / sim_dat_gen）
│  ├─ ip/                            5 个 IP（pll / mig_7series_0 / mig_7series_1 /
│  │                                 wr_ddr3_fifo / rd_ddr3_fifo）
│  ├─ constrs/io.xdc                 引脚 + IOSTANDARD
│  ├─ constrs/timing.xdc             时序约束（输入/输出延时、异步时钟组、false path）
│  └─ sim/                           3 个模块级 testbench
├─ lessons/                      ← 九课练习（每课自成一体，可直接跑）
│  ├─ README.md                      课程表 + 精讲模板 + 节奏约定
│  ├─ 01_led_flow/                   1 Hz 流水灯：工具链 + 计数器 + 仿真
│  ├─ 02_tft_colorbar/               TFT 彩条：disp_driver + 800×480 时序
│  ├─ 03_camera_i2c/                 SCCB 初始化：252 条寄存器逐条验收
│  ├─ 04_dvp_capture/                DVP 采集：字节流 → RGB565
│  ├─ 05_ddr3_loopback/              FIFO ↔ AXI4：突发、wlast、地址自增、反压
│  ├─ 06_ddr3_2port/                 双端口 DDR3：乒乓 + 1024 像素回环
│  ├─ 07_top_integrate/              顶层拼装：15 RTL + 4 真 IP，出 bit
│  ├─ 08_timing_sta/                 时序约束与 STA：约束分类、违例定位
│  └─ 09_async_fifo/                 手写异步 FIFO：格雷码 + 两级同步

├─ scripts/
│  ├─ create_project.tcl             一键重建主工程
│  └─ build_lessons.ps1              一键跑完各课仿真（08 无仿真会跳过）
├─ archive/
│  └─ loose_v/                       上层目录里散落的 8 个 .v（去注释版，仅存档）
└─ .github/workflows/ci.yml          CI：链接检查 + 布局检查 + 构建产物检查
```

### 仓库里提交什么、不提交什么

| 提交 | 说明 |
| --- | --- |
| `hw/rtl hw/sim hw/constrs hw/ip` | 主工程的源与 IP 本体（IP 只留 `.xci/.xml/.dcp/user_design` 等"源"） |
| `lessons/01…07` | 每课的精讲 README、RTL/TB、脚本；`.bit` 与时序报告也保留 |
| `docs/` | 架构、引脚、文件清单 |
| 不提交 | `prj/`、`.Xil/`、`*.log`、`*.jou`、`*.wdb`、`*.bit`（主工程构建产物）、`ip/*/hdl\|sim\|simulation\|synth\|_tmp` |

生成物都能用 `generate_target` / `synth_ip` / `run.tcl` 重建，仓库约 33 MB。

---

## 1. 设计概览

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
| 摄像头初始化（I²C/SCCB） | `camera_init` → `i2c_control` → `i2c_bit_shift` → `camera_sclk/sdat` |
| 时钟 | `clk50m` → `pll`：50M（初始化）、200M（MIG 输入）、24M（`camera_xclk`）、33M（TFT）、9M（4.3 寸备用） |
| 复位 | `ddr3_rst_n = pll_locked`；`g_rst_p = ~ddr3_init_done`（MIG 校准完才放开采集/显示） |
| 指示 | `led = {camera_init_done, camera_rst_n, ddr3_init_done, pll_locked}` |

细节（时钟域、复位、地址映射、资源预算）见 **[docs/architecture.md](docs/architecture.md)**。

**显示参数**（`hw/rtl/top/ov5640_ddr3_tft.v`）

```verilog
parameter IMAGE_WIDTH  = 800;   // 5.0 寸屏
parameter IMAGE_HEIGHT = 480;
assign clk_disp = loc_clk33m;
// 4.3 寸屏：480×272，clk_disp 用 loc_clk9m（文件内已有注释掉的备选）
```

**MIG 配置**（`hw/ip/mig_7series_0/mig_a.prj`）：MT41J128M16XX-125，16 bit 数据位宽，
4:1 PHY，输入时钟 200 MHz，BANK_ROW_COLUMN 地址映射。

---

## 2. 重建主工程

### 方式 A：脚本（推荐）

```powershell
cd <本目录>
vivado -mode batch -source scripts/create_project.tcl
```

生成 `vivado_prj/ov5640_ddr3_tft.xpr`，已配好 RTL / TB / 约束 / 5 个 IP、include 路径，
并自动生成 IP 输出产物。

### 方式 B：图形界面

1. `Create Project`，名称 `ov5640_ddr3_tft`，Part `xc7a100tfgg484-2`；
2. `Add Sources` 加 `hw/rtl` 下全部 15 个 `.v`（**不要勾** Copy sources into project）；
3. 仿真源加 `hw/sim` 下 3 个 `_tb.v`；约束加 `hw/constrs/io.xdc`；
4. `Add Existing IP` 依次选 `hw/ip/` 下 5 个 `.xci`；
5. 顶层设 `hw/rtl/top/ov5640_ddr3_tft.v`；若提示 `disp_parameter_cfg.v` 找不到，
   在 `Settings → General → Verilog Include Directories` 加 `hw/rtl/disp_driver`；
6. `Generate Output Products` → `Run Synthesis` → `Run Implementation` → `Generate Bitstream`。

> 想在命令行里一口气跑完"综合 + 实现 + bit"，用
> `lessons/07_top_integrate/run.tcl`（它直接引用 `hw/`，实测 WNS 0.982 ns、已出 bit）。

---

## 3. 关于 IP

| IP | 用途 | 说明 |
| --- | --- | --- |
| `pll` | 时钟 | 输入 50 MHz，输出 50 / 200 / 24 / 33 / 9 MHz + `locked` |
| `mig_7series_0` | **主设计 DDR3 控制器** | 顶层例化的就是它 |
| `mig_7series_1` | MIG 示例工程 | 本设计**没有**例化；保留作 MIG 独立参考 |
| `wr_ddr3_fifo` / `rd_ddr3_fifo` | 跨时钟域缓冲 | 16↔128 位宽转换，写侧 `camera_pclk`、读侧 `clk_disp` |

IP 目录是"源"的原样拷贝：`.xci`、`.xml`、`.prj`、`user_design` 下的 RTL 与 XDC 都在仓库里；
**生成物不进仓库**（`.dcp`、`*.veo`、`*_sim_netlist.*`、`hdl/` 等，`.gitignore` 已覆盖）。

> 为什么必须重新生成：只拿 `.xci` 直接 `synth` 会报
> `ERROR: [Runs 36-527] DCP does not exist`。所以 `create_project.tcl` 会先
> `generate_target all [get_ips]`；命令行流程（第 7 课）还要再补一步 `synth_ip`，
> 才会产出 `mig_7series_0.dcp`。第一次跑约 10 分钟，之后有 dcp 就快。
>
> 注意：`mig_7series_0` 与 `mig_7series_1` 名字不同、但**不能互换**——顶层例化的是前者。

---

## 4. 九课练习

每课都是一个能独立跑通的小工程：自己的 RTL、testbench、约束、脚本和精讲 README。

| 课 | 一句话问题 | 关键实测 |
| --- | --- | --- |
| [01 流水灯](lessons/01_led_flow/README.md) | 怎么把一段 Verilog 变成板子上看得见的现象？ | 仿真 6 次移位 0 错误；WNS 16.907 ns |
| [02 TFT 彩条](lessons/02_tft_colorbar/README.md) | 显示器的行场时序到底是什么？ | 384000 像素逐点比对全对；WNS 26.242 ns |
| [03 SCCB](lessons/03_camera_i2c/README.md) | 摄像头为什么"插上不出图"？ | 252 笔寄存器全对；Init_Done 50.09 ms |
| [04 DVP](lessons/04_dvp_capture/README.md) | 8 位字节流怎么拼成 RGB565？ | 字节序/1-based 地址/丢 9 帧全部实测 |
| [05 FIFO↔AXI](lessons/05_ddr3_loopback/README.md) | 突发、wlast、地址自增怎么配合？ | 64 拍回环 0 错误 |
| [06 双端口](lessons/06_ddr3_2port/README.md) | 读写为什么必须"乒乓"？ | 1024 像素回环 0 错误 |
| [07 顶层拼装](lessons/07_top_integrate/README.md) | 把 1–6 拼起来还能跑多快？ | WNS 0.982 ns，6538 LUT / 5645 FF，出 bit |
| [08 时序与 STA](lessons/08_timing_sta/README.md) | 约束在约束什么？违例怎么定位？ | pclk 收到 4 ns 出 −0.481 ns 违例 |
| [09 异步 FIFO](lessons/09_async_fifo/README.md) | 两个时钟之间怎么安全传数据？ | 500 个数跨 100/76.9 MHz，0 错误 |

跑法（在课目录下）：

```powershell
vivado -mode batch -source run_sim.tcl -log sim.log -journal sim.jou   # 只仿真
vivado -mode batch -source run.tcl     -log run.log -journal run.jou   # 综合/实现/bit
```

一次跑完全部仿真：

```powershell
powershell -ExecutionPolicy Bypass -File scripts\build_lessons.ps1
```

---

## 5. 注意事项

1. **源码编码是 GBK/GB2312**（中文注释），不是 UTF-8。VS Code 里请用 `GB18030` 打开；
   课程 `lessons/` 下的是 UTF-8（由本仓库重写），两套编码不要混着改同一个文件。
2. `archive/loose_v/` 的 8 个 `.v` 原本散落在上层目录，是**去注释的精简版**，且部分默认参数
   与工程版不同（`fifo_axi4_adapter.v`、`axi4_to_fifo.v`、`camera_init.v` 等）。
   **以 `hw/rtl/` 为准**，`archive/` 只用来对照阅读。
3. `hw/rtl/disp_driver/disp_parameter_cfg.v` 没有 `module`，是被 `disp_driver.v` 用
   `` `include "disp_parameter_cfg.v" `` 引入的参数文件，**不要**当独立模块加。
4. `hw/rtl/sim_dat_gen/sim_dat_gen.v` 在顶层里是注释掉的，只用于无摄像头时仿真出彩条；
   仿真时反过来屏蔽 `DVP_Capture`。
5. 引脚约束全部在 `hw/constrs/io.xdc`；MIG 自己的 `mig_7series_*_ooc.xdc` 在 IP 目录内部。
6. 综合报 `module 'xxx' not found` 时，九成是 IP 没生成产物或顶层没设对，而不是源码问题。
   另外 Vivado 2018.3 对**中文路径**支持一般，遇到怪问题先把目录改成纯英文名。
7. 编辑器规则在 `.editorconfig` 里：`hw/` 下的 `.v` 被显式标成"不要改编码和行尾"，
   因为它们是逐字节复制的原工程文件；`lessons/` 下的才是可以随便改的 UTF-8。
8. 仓库自检不需要 Vivado：

   ```powershell
   python scripts/ci/check_repo.py   # 链接 / 布局 / 有没有混进构建产物
   ```

   CI（`.github/workflows/ci.yml`）每次 push 跑的就是这一条；**它不跑综合和仿真**，
   因为没有 Vivado license，这一点在 CI 文件里也写明了。
9. **踩过的坑**：手动删过 `hw/ip/*/hdl` 之类的产物后，再跑综合可能报
   `ERROR: [Synth 8-439] module 'pll' not found`。原因是 IP 的 `.dcp` 还在、
   `synth_ip` 被跳过，但生成的逻辑源码没了。解法：把对应 IP 目录下的 `*.dcp`
   一起删掉（或整目录只留 `.xci/.xml/.prj`），让流程重新 `generate_target` + `synth_ip`。

---

## 6. 学习顺序

`lessons/README.md` 里有完整的课程表、精讲模板和写作约定。建议按 01 → 07 顺序，
每课做完它的"动手实验"再看下一课——这些实验就是用来暴露"以为懂了"的地方。
