# 第 2 章 · 时钟约束

## 2.1 为什么一切从时钟开始

Vivado 不知道你的板子晶振是 50 MHz 还是 100 MHz。没有时钟约束：

- 所有路径都"未约束"，WNS 报告只统计已约束的部分；
- 你看到的"0 违例"可能是**假通过**（本仓库第 7 课就踩过：112 个寄存器没时钟）。

## 2.2 主时钟 `create_clock`

```tcl
# 板载 50 MHz 晶振
create_clock -period 20.000 -name clk50m [get_ports clk50m]

# 摄像头 pclk（源同步输入）
create_clock -period 20.000 -name pclk [get_ports camera_pclk]
```

规则：

| 规则 | 说明 |
| --- | --- |
| 只写一次 | 对同一端口重复 `create_clock` 会**覆盖**，并报 `[Constraints 18-1055]` |
| 尽量放在 PLL 输入端 | 让工具自动派生 MMCM 输出 |
| 名字要唯一 | 两个时钟同名 → 分析混乱 |
| `-period` 是 ns | 20.000 = 50 MHz |
| 占空比 | 默认 50%，可用 `-waveform {0 5}` 改 |

## 2.3 生成时钟 `create_generated_clock`

**大多数情况不用手写**：MMCM/PLL 的输出 Vivado 会自动派生（名字形如 `clk_out1_pll`）。
需要手写的三种情况：

1. **你自己用逻辑分频**（`reg` 翻转）出来的时钟；
2. **改了 MMCM 输出的名字/相位**；
3. **转发到管脚的时钟**（源同步输出）。

```tcl
# 逻辑分频得到的 25 MHz
create_generated_clock -name clk25 -source [get_pins pll/inst/mmcm_adv_inst/CLKOUT0] \
    -divide_by 2 [get_pins div_reg/Q]

# 转发到 TFT 管脚的时钟（用源引脚做 source）
create_generated_clock -name tft_clk -source [get_pins pll/inst/mmcm_adv_inst/CLKOUT3] \
    -divide_by 1 [get_ports TFT_clk]
```

关键参数：`-divide_by`、`-multiply_by`、`-edges {1 3 5}`（非 50% 占空比）、`-invert`。

## 2.4 虚拟时钟 `create_clock`（不绑定端口）

用于"外部器件有时钟，而 FPGA 内部没有对应时钟"的场景：

```tcl
create_clock -period 30.000 -name virt_tft        ;# 没有 [get_ports]
```

典型用途：

- 源同步**输出**（TFT/ADC/DAC 的转发时钟）；
- 纯 IO 接口（只有输入输出，内部无时钟域）；
- 板外芯片的参考时钟。

> 本仓库 `hw/constrs/timing.xdc` 里 `virt_tft` 就是给 TFT 输出做参考的。

## 2.5 时钟关系：`set_clock_groups`

默认情况下，Vivado 会**分析所有时钟对之间的路径**。如果两个时钟本质异步（比如摄像头 pclk 和板上晶振），这种分析毫无意义，还会导致：

- 出现大量"跨域违例"；
- 逼你去加各种 `false_path`。

正确做法是声明关系：

```tcl
# 完全异步（最常见）
set_clock_groups -asynchronous \
    -group [get_clocks pclk] \
    -group [get_clocks clk50m] \
    -group [get_clocks clk_out1_pll]

# 互斥（同一时刻只有一个有效，如多路复用时钟）
set_clock_groups -logically_exclusive -group [get_clocks clkA] -group [get_clocks clkB]

# 物理互斥（不会同时存在，如不同 bank 的时钟）
set_clock_groups -physically_exclusive -group [get_clocks clkC] -group [get_clocks clkD]
```

**注意**：`-asynchronous` 只对**组之间**生效，组内时钟照常分析；同一时钟域的多个时钟（如 MMCM 的多路输出）不能随便分组——它们的相位关系是确定的。

## 2.6 时钟不确定度与延迟

```tcl
# 手工加抖动/余量（PLL 一般已包含，谨慎使用）
set_clock_uncertainty 0.100 [get_clocks clk_out1_pll]

# 时钟延迟（Vivado 通常自动传播，手工设置仅用于虚拟时钟建模）
set_clock_latency -source 1.5 [get_clocks virt_tft]
set_clock_latency 2.0 [get_clocks virt_tft]
```

经验值：

| 场景 | uncertainty 建议 |
| --- | --- |
| 同一 MMCM 输出 | 0（工具已算） |
| 跨器件/板级 | 0.1~0.3 ns |
| 源同步接口 | 按接口规范给（含 PCB 偏斜） |

## 2.7 本仓库实例

`hw/constrs/io.xdc`：只约束了 `clk50m`（最小可用版本）。

`hw/constrs/timing.xdc`：

```tcl
create_clock -period 20.000 -name pclk [get_ports camera_pclk]
create_clock -period 30.000 -name virt_tft
set_clock_groups -asynchronous -group [get_clocks pclk] -group [get_clocks clk_out1_pll] ...
```

报告里能看到 26 个时钟——21 个是 MIG 内部的（400/800 MHz），**不需要你管**，只需要认识你自己的 5 个。

## 练习

1. 在 `timing.xdc` 里给 `clk50m` 也写一条 `create_clock`（现在它在 io.xdc 里），观察是否报重复；
2. 把 `virt_tft` 的周期从 30 ns 改成 25 ns，看 TFT 输出路径的 WNS 怎么变；
3. 把 `set_clock_groups` 注释掉，跑一次 `report_timing_summary`，看 `Failing Endpoints` 是否变化。

<details><summary>答案要点</summary>

1. 会报 `[Constraints 18-1055] ... completely overrides clock`，后写的覆盖先写的；
2. 输出路径要求更紧，WNS 下降约 5 ns；
3. 会出现大量 `pclk → clk_out*` 的跨域路径，`Failing Endpoints` 可能暴增，`check_timing` 里 `no_clock` 不变但 `Inter Clock Table` 会出现内容。
</details>
