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

> **术语 · 源同步（source-synchronous）**：时钟和数据由**同一端一起发出**，接收端用这根时钟采样。
> 两个方向：摄像头把 `pclk` 随数据送给 FPGA（输入源同步）；FPGA 把 `TFT_clk` 随像素送给屏（输出源同步）。
> 相对的是**系统同步**——板上有一颗共同时钟，收发两端各用它的副本打拍。
> 输出源同步的时钟由 FPGA **内部产生再转发出去**：严格的建模是在转发管脚上定义
> `create_generated_clock`，把它和内部时钟源关联起来；慢速接口也可以用一个同频的
> **虚拟时钟**来近似。两种写法都见 [3.4 源同步](03_io.md#34-源同步source-synchronous)。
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

## 2.4 虚拟时钟：不绑定端口的 `create_clock`

### 2.4.1 它是什么

**虚拟时钟（virtual clock）** 是一个"没有物理来源"的时钟对象：

```tcl
create_clock -period 30.000 -name virt_tft     ;# 注意：没有 [get_ports]
```

它不驱动任何寄存器、不出现在 `Intra Clock Table`，唯一作用是**给 IO 路径当参考**——
告诉工具"外部那个器件是按这个周期采样的"。

### 2.4.2 什么时候用

判断标准只有一句：**被参考的时钟，在 FPGA 里有没有对应的物理来源？**
有（输入口进来的，或内部源转发到管脚的）就用物理时钟/生成时钟；纯粹只在外部的才用虚拟时钟。

| 场景 | FPGA 里有这个时钟吗 | 用什么 |
| --- | --- | --- |
| 源同步**输入**（摄像头送 pclk + 数据） | 有（pclk 进 FPGA） | **物理时钟** `create_clock [get_ports pclk]` |
| 源同步**输出**（FPGA 送时钟 + 数据给屏/ADC，严格建模） | 有内部时钟源，经 OBUF 转发到 TFT_clk 管脚；屏经 PCB 收到这根时钟，在屏的时钟输入脚采样 | **生成时钟** `create_generated_clock -source <内部引脚> -divide_by 1 [get_ports TFT_clk]` |
| 源同步**输出**（同一接口，慢速近似） | 有内部源，但虚拟时钟不跟踪内部时钟树和转发路径 | **同频虚拟时钟** `create_clock -period <转发时钟周期> -name virt_tft` |
| 系统同步接口（板上共同时钟，但 FPGA 内部没用它打拍） | 没有 | **虚拟时钟** |
| 纯 IO 直通（输入→组合→输出，内部无时钟域） | 没有 | **虚拟时钟** |
| 外部器件自己有时钟、FPGA 只发数据 | 没有 | **虚拟时钟** |

源同步输出的那两行是**同一个接口的二选一**：严格用生成时钟（2.4.5），慢速/图省事用同频虚拟时钟（2.4.4）。

反过来，在**输入侧**，只要那个时钟**进了 FPGA 并且被寄存器使用**，就必须用物理时钟（`get_ports`），
用虚拟时钟建模会丢掉真实的时钟树延迟。输出侧同理：只要转发时钟有内部源，优先用生成时钟把它和源关联起来。

### 2.4.3 怎么写（四步）

```tcl
# ① 建虚拟时钟：只给周期和名字
create_clock -period 30.000 -name virt_tft

# ②（可选）描述虚拟时钟的延迟与抖动
#   这里是输出接口（TFT）：虚拟时钟代表"屏那端用来采样的时钟"，
#   它的源延迟 = 转发时钟从 FPGA 内部时钟源到屏的时钟输入脚的延迟（时钟树/OBUF/板级走线，估算值）
set_clock_latency    -source 1.500 [get_clocks virt_tft]
set_clock_uncertainty 0.150        [get_clocks virt_tft]   ;# 抖动 + 板级（时钟/数据）偏斜

# ③ 用 -clock 把 IO 延时挂到它上面
set_output_delay -clock virt_tft -max 5.000 [get_ports {TFT_rgb[*] TFT_hs TFT_vs TFT_de}]
set_output_delay -clock virt_tft -min 1.000 [get_ports {TFT_rgb[*] TFT_hs TFT_vs TFT_de}]

# ④ 输入接口要用另一个虚拟时钟做外部时钟参考（不是 virt_tft）
# create_clock -period 40.000 -name virt_rx
# set_clock_latency -source 0.800 [get_clocks virt_rx]   ;# 输入方向：外部时钟源 → FPGA 输入管脚
# set_input_delay -clock virt_rx -max 2.000 [get_ports {adc_data[*]}]
```

要点：

- `set_clock_latency -source` 是"时钟从源头到定义点"的延迟，**方向随接口而变**：输入接口是外部时钟→FPGA 管脚，输出接口是转发时钟从内部源→屏的时钟输入脚。虚拟时钟没有物理链路可算，要手填；物理时钟的时钟树延迟由工具自动算，但定义点之前的外部延迟同样要用 `-source` 建模；
- 参考点取在**屏的时钟输入脚**，不是屏内部的采样寄存器：屏内部的输入缓冲/时钟树延迟已包含在屏 datasheet 的 Tsu/Th 里，不要再算一遍；
- `set_output_delay` 的 `-max/-min` 不是单纯走线延时，而是**外部器件的要求**：外部 Tsu/Th + 数据板级走线（相对参考时钟；时钟板级走线若已计入 clock latency 就别重复算）；FPGA 内部 FF→管脚的延迟由工具自己算；
- **不要**把虚拟时钟加进 `set_clock_groups -asynchronous`：一旦声明异步，
  用它约束的那批 IO 路径会**直接不分析**，等于白写。

### 2.4.4 例子一：TFT 输出（本仓库）

```tcl
# hw/constrs/timing.xdc
create_clock -period 30.000 -name virt_tft                  ;# 33.33 MHz 转发时钟
set_output_delay -clock virt_tft -max 5.000 [get_ports {TFT_rgb[*] TFT_hs TFT_vs TFT_de}]
set_output_delay -clock virt_tft -min 1.000 [get_ports {TFT_rgb[*] TFT_hs TFT_vs TFT_de}]
```

含义：示例假设屏在 `TFT_clk` 上升沿采样，数据在沿前 5 ns 稳定、沿后 1 ns 仍保持。
`-max 5.0` / `-min 1.0` 只是按"屏的 Tsu/Th + 板级走线"设的占位值——本仓库没有 PCB 走线数据和屏 datasheet，**不是签核值**，也不能据此判断板上一定满足。

### 2.4.5 例子二：同一接口的"严格写法"（对比）

```tcl
# 用生成时钟：把输出脚上的时钟定义成 clk_out4 的 1:1 转发
create_generated_clock -name tft_clk_fwd \
    -source [get_pins pll/inst/mmcm_adv_inst/CLKOUT3] \
    -divide_by 1 [get_ports TFT_clk]

set_output_delay -clock tft_clk_fwd -max 5.000 [get_ports {TFT_rgb[*]}]
```

| | 虚拟时钟 | 生成时钟 |
| --- | --- | --- |
| 精度 | 一般（不跟踪内部时钟树） | 高（含内部时钟树延迟） |
| 稳定性 | IP 改了也不失效 | 依赖内部引脚路径，IP 改动要跟着改 |
| 适用 | 慢速并口（TFT、LED 排线） | 高速源同步（DDR、千兆接口） |

### 2.4.6 例子三：系统同步输入（外部芯片送数据，FPGA 只收）

```tcl
# 板上有一颗 25 MHz 振荡器同时给 FPGA 和 ADC；FPGA 内部并没有用这 25 MHz
create_clock -period 40.000 -name virt_adc
set_input_delay -clock virt_adc -max 6.000 [get_ports {adc_data[*]}]
set_input_delay -clock virt_adc -min 2.000 [get_ports {adc_data[*]}]
```

这里数据由外部 25 MHz 打拍、进 FPGA 后被**内部另一个时钟**采样——
所以是"跨时钟域 + IO 延时"，除了 `set_input_delay`，还要用同步器处理 CDC。

### 2.4.7 常见错误

| 错误 | 后果 |
| --- | --- |
| 虚拟时钟拿去约束内部寄存器路径 | 不可能——它没有端口，寄存器不会"在"这个时钟域里 |
| 周期写错（和实际转发时钟不一致） | 时序报告全错，可能"过了"但上板出问题 |
| `set_input_delay` 忘了写 `-clock` | 默认挂到某个时钟上，结果不可控 |
| 虚拟时钟与已有物理时钟同名 | 覆盖，报 `[Constraints 18-1055]` |
| 把虚拟时钟加进 `-asynchronous` 组 | 用它约束的 IO 路径不再被分析 |
| 用虚拟时钟却不写 `set_*_delay` | 只是建了个没人用的时钟对象 |

### 2.4.8 怎么确认写对了

```tcl
report_clocks                 ;# 虚拟时钟也在列表里，但没有 source pin
report_timing -path_group virt_tft   ;# 能看到挂在这个时钟下的 IO 路径
check_timing                  ;# no_input_delay / no_output_delay 应为 0
```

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

# 时钟延迟：-source 是"源头→定义点"的延迟（外部走线/转发路径），
# 不带 -source 是"定义点→寄存器"的时钟树延迟，物理时钟由工具自动算。
# 虚拟时钟没有物理时钟树，只设 -source。
set_clock_latency -source 1.5 [get_clocks virt_tft]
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
3. 把 `set_clock_groups` 注释掉，跑一次 `report_timing_summary`，看 `Failing Endpoints` 是否变化；
4. `virt_tft` 为什么不直接建在输出脚上（`create_clock ...[get_ports TFT_clk]`）？
5. `set_clock_groups -asynchronous` 会不会影响组内两个时钟之间的分析？
6. 板上有一颗 25 MHz 晶振**只给外部 ADC 用**，FPGA 收到数据后用内部 100 MHz 采样。
   该建物理时钟还是虚拟时钟？写出完整约束。

<details><summary>答案要点</summary>

1. 会报 `[Constraints 18-1055] ... completely overrides clock`，后写的覆盖先写的；
2. 输出路径要求更紧，WNS 下降约 5 ns；
3. 会出现大量 `pclk → clk_out*` 的跨域路径，`Failing Endpoints` 可能暴增，
   `check_timing` 里 `no_clock` 不变，但 `Inter Clock Table` 会出现内容；
4. 那等于在输出脚上另立一个时钟，和内部时钟源的相位关系脱钩；
   转发时钟应该用 `create_generated_clock -source <内部引脚>`（严格），或同频虚拟时钟（近似）；
5. 不会。`-asynchronous` 只作用于**组与组之间**，组内时钟照常分析；
6. 用**虚拟时钟**（那 25 MHz 没进 FPGA 当时钟用）：
   `create_clock -period 40.000 -name virt_adc` +
   `set_input_delay -clock virt_adc -max ... -min ... [get_ports {adc_data[*]}]`；
   数据进 100 MHz 域后还要加同步器处理 CDC。
</details>

