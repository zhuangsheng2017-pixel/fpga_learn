# 第 7 课 · 顶层拼装（真 MIG，出 bit）

> 📚 [← 上一课](../06_ddr3_2port/README.md) · [课程表](../README.md) · [下一课 →](../08_timing_sta/README.md)

> 前六课每课一个模块，这一课**不加任何替身**：15 个 RTL + 4 个真实 IP（含 MIG）+
> 真实引脚约束，一路综合、实现、出 bit。这一步过了，工程本身就是可上板的状态。

---

> **配套**：`run.tcl` 跑完会生成 `timing.rpt`（562 KB）、`util.rpt`、`ov5640_ddr3_tft.bit`。
> 这三样东西怎么读——WNS 那条 0.982 ns 的路径到底在哪、26 个时钟该看哪 5 个、
> 资源都花在哪——见 **[read_reports.md](read_reports.md)**。
## 0. 本课要回答的四个问题

1. 15 个 `.v` 的例化关系到底是什么？（谁连谁、时钟怎么分域）
2. 4 个 IP 里哪些是"必须的"，哪些只是参考？（`mig_7series_1` 用不用？）
3. 真 MIG 参与综合后，时序数字变成了什么样？为什么 WNS 从 26 ns 掉到 1 ns？
4. 为什么这一课要**复用仓库根目录的 `hw/rtl/` 和 `hw/ip/`，而不是像前几课那样再拷一份？

---

## 1. 例化关系

```
ov5640_ddr3_tft (顶层)
├─ pll                       50M → 50M / 200M / 24M / 33M / 9M + locked
├─ camera_init               50M 域：SCCB 写 252 条寄存器
│   ├─ ov5640_init_table_rgb  寄存器表（ROM）
│   └─ i2c_control
│       └─ i2c_bit_shift
├─ BUFG(camera_pclk)         → pclk_bufg_o
├─ DVP_Capture               pclk 域：8bit → RGB565
├─ disp_driver               33M 域：行场时序 + 读请求
└─ ddr3_ctrl_2port           200M(sys) / ui_clk(100M) 域
    ├─ fifo_axi4_adapter
    │   ├─ wr_ddr3_fifo      16 → 128
    │   ├─ rd_ddr3_fifo      128 → 16
    │   ├─ fifo_to_axi4
    │   └─ axi4_to_fifo
    └─ mig_7series_0         真实 DDR3 控制器（4:1 PHY，200 MHz 输入）
```

四个时钟域：**pclk（摄像头）→ ui_clk（MIG）→ clk33m（显示）**，中间靠两个异步 FIFO 过渡。

---

## 2. 关于 4 个 IP

| IP | 用不用 | 说明 |
| --- | --- | --- |
| `pll` | ✅ | 5 路时钟 |
| `mig_7series_0` | ✅ | 顶层例化的就是它 |
| `wr_ddr3_fifo` / `rd_ddr3_fifo` | ✅ | 16↔128 位宽转换 |
| `mig_7series_1` | ❌ | MIG 示例工程用的，本设计**没有**例化。留着只是为了对照 MIG 配置 |

所以 `run.tcl` 只加 4 个 `.xci`，不加 `mig_7series_1`——少一个 MIG 的综合时间。

---

## 3. 为什么要复用根目录的 `hw/rtl/` 和 `hw/ip/`

前六课都"自带一份"，是为了**能独立跑、能改**。这一课反过来：

- `rtl/` 有 15 个文件、`ip/` 有 30 MB，再拷一份纯属浪费；
- 这一课的意义就是"**把真家伙原样拼起来**"，用根目录的源码才是对的。

所以 `run.tcl` 里 `root = ../..`，直接引用根目录；这也是唯一一课不"自包含"的。

---

## 4. 两个脚本上的坑（都踩过）

### 坑 1：`glob` 只搜一层，漏掉 `i2c_control/`

第一次跑，顶层综合报：

```
ERROR: [Synth 8-439] module 'i2c_control' not found  [rtl/camera_init/camera_init.v:128]
```

因为 `hw/rtl/camera_init/i2c_control/` 是**第二层**子目录，`glob -directory $dir *.v`
扫不到。改成显式列出所有子目录（写死最稳，batch 模式下递归 proc 还容易出别的岔子）。

### 坑 2：`synth_ip` 每次都重跑 MIG，一次 10 分钟

MIG 的 OOC 综合要 ~10 分钟。第二次跑的时候 `ip/mig_7series_0/mig_7series_0.dcp`
已经存在了，没必要再综合一次：

```tcl
if {[file exists $dcp]} { puts "跳过 synth_ip" } else { synth_ip $ip }
```

这一改，重跑从 ~15 分钟降到 ~5 分钟。

---

## 5. 实测结果

```
== RTL 文件：15 个
synth_design completed successfully
route_design completed successfully
write_bitstream completed successfully

RESULT WNS=0.982  WHS=0.057
Slice LUTs 6538（10.31%）  Slice Registers 5645（4.45%）
ov5640_ddr3_tft.bit（3.65 MB）
```

### 时钟一览（这是本课最该看的东西）

| 时钟 | 周期 | 谁在用 |
| --- | --- | --- |
| `clk50m` | 20 ns | 板载晶振 → PLL 输入 |
| `clk_out1_pll` | 20 ns | 初始化逻辑 |
| `clk_out2_pll` | **5 ns（200 MHz）** | **MIG** |
| `clk_out3/4/5` | 42 / 30 / 111 ns | XCLK / 像素时钟 / 备用 |

### 为什么 WNS 从 26 ns 掉到 0.98 ns

第 2 课那个彩条工程 WNS 是 26 ns，因为最难的路径只是一个 12 位比较器。
这一课里 **200 MHz 的 MIG 域**周期只有 5 ns，还要穿过 DDR3 PHY 的 ISERDES
（400 MHz）、`freq_refclk`（800 MHz）这些高速时钟——**0.982 ns 的余量是真刀真枪算出来的**。

> 这也解释了一件事：为什么"功能仿真通过"不等于"能上板"。
> 仿真里没有 5 ns 的物理限制，0.982 ns 的余量才是板子能不能跑的关键。

---

### 改进：把 112 个"没人管"的寄存器收进时序分析

第一版工程只有 `create_clock(clk50m)` 一条约束。`report_timing_summary` 的
`check_timing` 把它戳穿了：

| 检查项 | 改进前 | 改进后 |
| --- | ---: | ---: |
| 没有时钟的寄存器 | **112 个**（全是 `camera_pclk` 域） | 0 |
| 没有 input delay 的输入端口 | **11 个** | 0 |
| 没有 output delay 的输出端口 | **24 个** | 1（`TFT_clk` 自身，时钟输出不需要） |

补上 `hw/constrs/timing.xdc` 之后，各域余量：

| 时钟域 | 周期 | WNS | 端点数 |
| --- | ---: | ---: | ---: |
| `pclk`（摄像头） | 20 ns | **14.380 ns** | 216 |
| `clk_out4_pll`（TFT） | 30 ns | **25.802 ns** | 189 |
| `clk_out2_pll`（MIG） | 5 ns | 2.499 ns | 126 |
| 全设计 | —— | **0.982 ns** | 16065 |

**一条违例都没有**，瓶颈仍在 MIG 的 200 MHz 域。

这四类约束分别是：源同步输入（`set_input_delay`）、转发时钟输出
（同频虚拟时钟 + `set_output_delay`）、异步时钟组（`set_clock_groups`）、
慢速信号（`set_false_path`）——细节和踩坑写在
[docs/architecture.md](../../docs/architecture.md#7-时序约束本项目踩过的最大坑)。

> **教训**：WNS 只统计"已约束的路径"。112 个寄存器没有时钟时，报告照样"0 违例"。
> 所以看时序报告，第一眼应该看 `check_timing`，不是 WNS。

---
## 6. 和前六课的关系

| 课 | 在顶层里对应哪一块 | 验证方式 |
| --- | --- | --- |
| 01 | 时钟/复位/LED | 仿真 + bit |
| 02 | `disp_driver` + TFT 引脚 | 仿真 + bit |
| 03 | `camera_init` + SCCB | 仿真（252 笔逐条）+ bit |
| 04 | `DVP_Capture` | 仿真（逐像素）+ 综合 |
| 05 | `fifo_to_axi4` / `axi4_to_fifo` | 仿真（回环） |
| 06 | `ddr3_ctrl_2port` | 仿真（1024 像素回环） |
| **07** | **全部拼起来** | **综合 + 实现 + bit** |

---

## 7. 自测题

1. 四个时钟域之间，哪两对是"异步"的？各自的 FIFO 是哪两个？
2. `mig_7series_1` 为什么不加进工程？加了会怎样（时间/资源）？
3. WNS 0.982 ns 是哪条路径？为什么不是 clk50m 域？
4. 如果 `ip/mig_7series_0/*.dcp` 被删了，`run.tcl` 会怎么处理？
5. 为什么这一课没有 `run_sim.tcl`？（提示：真 MIG 的仿真代价，见第 6 课的替身）

---

## 8. 复盘

1. **分层验证的收益在这一课兑现**：前六课各自把一块验干净，拼装时只可能出"接线错误"，
   不会出"逻辑没写对"。
2. **综合时间要管理**：IP 的 OOC 综合是重活，能缓存就缓存（`synth_ip` 只在缺 dcp 时跑）。
3. **时序数字要看时钟域**：同一个设计里，"26 ns 余量"和"0.98 ns 余量"可以同时存在，
   取决于你看的是哪个时钟。
4. **替身只在"验证目标不需要它"时成立**：第 6 课用假 MIG 验搬运逻辑没问题，
   但第 7 课必须换真的，否则 0.982 ns 这个数字根本不会出现。
