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

> `get_ports` 取的是**顶层 Verilog 模块的端口名**，不是 XDC 里随便起的名字。名字必须和顶层模块的 `input`/`output`/`inout` 端口一致（区分大小写）。在 Vivado Tcl 控制台里用 `get_ports *` 可以列出所有顶层端口，用 `report_property [get_ports clk50m]` 可以看某个端口的属性。
> 子模块的端口不是 `get_ports` 的对象；综合后它们变成实例的引脚/连线，用 `get_pins`、`get_nets` 访问（如 `get_pins u_sub/clk`）。

规则：

| 规则 | 说明 |
| --- | --- |
| 只写一次 | 对同一端口重复 `create_clock` 会**覆盖**，并报 `[Constraints 18-1055]` |
| 尽量放在 PLL 输入端 | 让工具自动派生 MMCM 输出 |
| 名字要唯一 | 两个时钟同名 → 分析混乱 |
| `-name` 是时钟对象名 | 不必等于端口名，但建议和端口名一致，方便 `get_clocks` 引用 |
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

- `-source`：主时钟来自哪个引脚（这里是 MMCM 输出）；
- `-divide_by 2`：输出**频率** = 主时钟频率 / 2（周期 ×2）；
- `[get_pins div_reg/Q]`：生成时钟定义在分频寄存器的输出引脚上；
- `-divide_by 1`：不分频，只做转发（常用于输出到管脚的时钟）。

| 选项 | 输出频率 | 输出周期 | 典型用途 |
| --- | --- | --- | --- |
| `-divide_by 1` | 等于主时钟 | 等于主时钟周期 | 时钟转发，即不分频 |
| `-divide_by 2` | 主时钟频率 ÷ 2 | 主时钟周期 × 2 | 二分频 |

> 例如主时钟 100 MHz（10 ns）：`-divide_by 1` 输出 100 MHz（10 ns），`-divide_by 2` 输出 50 MHz（20 ns）。

> 不能整除时：
> - 分数倍频/分频：`-multiply_by 3 -divide_by 2`（×1.5）、`-multiply_by 2 -divide_by 5`（÷2.5）；
> - 任意占空比/边沿：`-edges {1 2 5}`（上升沿=主时钟边沿 1，下降沿=边沿 2，下一个上升沿=边沿 5，即 2 分频、25% 占空比）；
> - 复杂频率（如 33.33 MHz）优先用 MMCM/PLL 生成，让工具自动派生约束。

> `-divide_by 1` 并非"什么都不做"：它是在告诉 Vivado"这个引脚上的时钟是主时钟的 1:1 生成时钟"。不写的话，TFT 输出路径可能被当成无约束或异步路径。

> 如果 `pll` 模块例化了多次（如 `u_pll0`、`u_pll1`），层次路径要带上实例名：`u_pll0/inst/mmcm_adv_inst/CLKOUT0`、`u_pll1/inst/mmcm_adv_inst/CLKOUT0`。每个实例要单独约束，时钟名要唯一。
> 注意：这里的 `pll` 是**实例名**，不是模块名。如果写成 `pll u_pll (...)`，路径就是 `u_pll/inst/...`；只有一个实例时也一样，实例名叫什么就用什么。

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
# 完全异步（最常见）：pclk 与板上时钟域异步
# clk50m 和它的 MMCM 输出是同步的，必须放在同一组
set_clock_groups -asynchronous \
    -group [get_clocks pclk] \
    -group [get_clocks "clk50m clk_out1_pll"]

# 或者用 -include_generated_clocks 自动带上 clk50m 的所有生成时钟
set_clock_groups -asynchronous \
    -group [get_clocks pclk] \
    -group [get_clocks -include_generated_clocks clk50m]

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
set_clock_groups -asynchronous \
    -group [get_clocks pclk] \
    -group [get_clocks clk50m] \
    -group [get_clocks clk_out1_pll] ...
```

报告（`lessons/07_top_integrate/timing.rpt` 的 Clock Summary）一共列出 **26 个时钟**：

| 归谁 | 数量 | 说明 |
| --- | ---: | --- |
| MIG 内部派生 | **20** | `mem_refclk` 400 MHz、`freq_refclk` 800 MHz、`iserdes/oserdes` 系列 |
| 我们自己约束的 | **6** | 见下表 |

| 时钟 | 周期 | 频率 | 顶层信号 | 用途 |
| --- | ---: | ---: | --- | --- |
| `clk50m` | 20.000 ns | 50 MHz | 输入端口 | 板载晶振 |
| `clk_out1_pll` | 20.000 ns | 50 MHz | `loc_clk50m` | 初始化逻辑 / I2C |
| `clk_out2_pll` | 5.000 ns | 200 MHz | `loc_clk200m` | MIG 输入 |
| `clk_out3_pll` | 42.000 ns | 23.81 MHz | `loc_clk24m` | 摄像头 XCLK（只输出，不被采样） |
| `clk_out4_pll` | 30.000 ns | 33.33 MHz | `loc_clk33m` | TFT 像素时钟 |
| `pclk` | 20.000 ns | 50 MHz（假设） | `camera_pclk` | DVP 输入 |

> 所以常说"**要认识 5 个**"，指的是参与数据通路的那 5 个；`clk_out3` 只做 XCLK 输出。
> `virt_tft` 是虚拟时钟，**不计入**这 26 个。
> 第 7 路 `clk_out5`（9 MHz，4.3 寸屏备选）因为顶层没用（取的是 33 MHz 那路），综合时被优化掉了，报告里看不到。

## 练习

1. 在 `timing.xdc` 里给 `clk50m` 也写一条 `create_clock`（现在它在 io.xdc 里），观察是否报重复；
2. 把 `virt_tft` 的周期从 30 ns 改成 25 ns，看 TFT 输出路径的 WNS 怎么变；
3. 把 `set_clock_groups` 注释掉，跑一次 `report_timing_summary`，看 `Failing Endpoints` 是否变化。

<details><summary>答案要点</summary>

1. 会报 `[Constraints 18-1055] ... completely overrides clock`，后写的覆盖先写的；
2. 输出路径要求更紧，WNS 下降约 5 ns；
3. 会出现大量 `pclk → clk_out*` 的跨域路径，`Failing Endpoints` 可能暴增，`check_timing` 里 `no_clock` 不变但 `Inter Clock Table` 会出现内容。
</details>