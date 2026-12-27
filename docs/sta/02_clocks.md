# 第 2 章 · 时钟约束

> **人话版**：时钟约束就是告诉 Vivado“这个钟多快、从哪来、哪些钟之间不用互算”。没有时钟约束，后面所有时序都不算数。

## 2.1 为什么一切从时钟开始

Vivado 不知道你的板子晶振是 50 MHz 还是 100 MHz。没有时钟约束：

- 所有路径都"未约束"，WNS 报告只统计已约束的部分；
- 你看到的"0 违例"可能是**假通过**（本仓库第 7 课就踩过：112 个寄存器没时钟）。

## 2.2 主时钟 `create_clock`

> **人话版**：`create_clock` = 告诉 Vivado“板子上这个引脚有一个多快的真实时钟”，名字只是给工具用的别名。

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

> **人话版**：PLL/MMCM 的输出工具自己认得，会自动建；自己用分频器、MUX、门控、转发管脚弄出来的时钟，就要告诉它“这个钟从哪个钟来、分频多少”。

**大多数情况不用手写**：MMCM/PLL 的输出 Vivado 会自动派生（名字形如 `clk_out1_pll`）。
需要手写的三种情况：

1. **你自己用逻辑分频**（`reg` 翻转）出来的时钟；
2. **时钟经过 mux/门控/手工相移等工具不能自动推导的派生**；
3. **转发到管脚的时钟**（源同步输出）。

```tcl
# 逻辑分频得到的 25 MHz
create_generated_clock -name clk25 -source [get_pins pll/inst/plle2_adv_inst/CLKOUT0] \
    -divide_by 2 [get_pins div_reg/Q]

# 转发到 TFT 管脚的时钟（用源引脚做 source）
create_generated_clock -name tft_clk -source [get_pins pll/inst/plle2_adv_inst/CLKOUT3] \
    -divide_by 1 [get_ports TFT_clk]
```

- `-source`：主时钟来自哪个引脚（这里是 MMCM/PLL 输出）；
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

> 如果 `pll` 模块例化了多次（如 `u_pll0`、`u_pll1`），层次路径要带上实例名：`u_pll0/inst/plle2_adv_inst/CLKOUT0`、`u_pll1/inst/plle2_adv_inst/CLKOUT0`。每个实例要单独约束，时钟名要唯一。
> 注意：这里的 `pll` 是**实例名**，不是模块名。如果写成 `pll u_pll (...)`，路径就是 `u_pll/inst/...`；只有一个实例时也一样，实例名叫什么就用什么。
> 本工程的 PLL IP 是 `PLLE2_ADV`，所以内部实例名是 `plle2_adv_inst`（`clk_out4` 对应 `CLKOUT3`）；换用 MMCM IP 时实例名和引脚的对应关系以 IP 为准，不要照抄本文的例子里路径。

关键参数：`-divide_by`、`-multiply_by`、`-edges {1 3 5}`（非 50% 占空比）、`-invert`。

## 2.4 虚拟时钟：不绑定端口的 `create_clock`

> **人话版**：虚拟时钟 = “只存在于 FPGA 外面的钟”。它不驱动 FPGA 里的任何寄存器，只用来给 IO 约束当参考。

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
| 系统同步接口（板上共同时钟，FPGA 也用它采样） | 有（共同时钟进 FPGA） | **物理时钟** `create_clock [get_ports ...]`；输出侧外部参考如要单独建模，可在相位关系明确时用同源虚拟时钟 |
| 纯 IO 直通（输入→组合→输出，内部无时钟域） | 没有 | **虚拟时钟** |
| 外部器件自己有时钟、FPGA 只发数据（两时钟有确定相位关系） | 没有 | **虚拟时钟** |

> 虚拟时钟只是建模参考时钟，前提是收发两端有确定的相位关系。如果外部时钟和 FPGA 内部时钟完全无关，那是异步接口：不能靠 input/output delay 保证数据正确，必须做同步器/FIFO/握手和异步约束（见 2.4.6）。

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
- **不要**把一个用来约束“需要做 setup/hold 分析的同步 IO”的虚拟时钟加进 `set_clock_groups -asynchronous`：一旦声明异步，用它约束的那批 IO 路径会直接不分析。**例外**：如果接口本来就是异步的（如 2.4.6 的异步 ADC 输入），可以把虚拟发射时钟和捕获时钟声明异步；但这时 `set_input_delay` 不再用于捕获域的 setup/hold，CDC 另靠同步器/FIFO。

### 2.4.4 例子一：TFT 输出（本仓库）

```tcl
# hw/constrs/timing.xdc
create_clock -period 30.000 -name virt_tft                  ;# 33.33 MHz 转发时钟
set_output_delay -clock virt_tft -max 5.000 [get_ports {TFT_rgb[*] TFT_hs TFT_vs TFT_de}]
set_output_delay -clock virt_tft -min 1.000 [get_ports {TFT_rgb[*] TFT_hs TFT_vs TFT_de}]
```

**这三句话先记住：**

1. **Tsu/Th 是屏的参数**：屏要求数据在它的采样沿前稳定 Tsu、沿后保持 Th（定义在屏的时钟输入脚上）。这是 datasheet 里的数，不是 `set_output_delay` 命令里的数。
2. **`set_output_delay` 填的是“FPGA 外面要占用的时间”**：把屏的 Tsu/Th 和板级走线差合并，换算成相对于转发时钟的一个值。`-max` 给 setup 用，`-min` 给 hold 用：
   - `max_val = Tsu + t_data − t_clock`（填进 `-max` 选项）
   - `min_val = −Th + t_data − t_clock`（填进 `-min` 选项）

   （`t_data` 是数据走线延迟，`t_clock` 是时钟走线延迟。本仓库的虚拟时钟没有单独建模 `t_clock`，下面先用简化的 `t_data` 讲。）
3. **5.0 / 1.0 只是随手填的占位值，不是这块板的 Tsu/Th**。本仓库没有屏 datasheet，也没有 PCB 走线数据；这两个数只是让 Vivado 有东西可算、能检查 FPGA 内部路径。

**具体例子（假设值，不是本仓库的数据）**：如果屏 datasheet 写 `Tsu = 2 ns`、`Th = 1 ns`，数据走线延迟约 `0.2 ns`，那么算出来是：

- `max_val = 2 + 0.2 = 2.2 ns`（填进 `-max`）
- `min_val = −1 + 0.2 = −0.8 ns`（填进 `-min`）

`min_val` 是负数完全正常——公式里本来就有 `−Th`。如果看到的 `max_val/min_val` 是 5.0/1.0，也只说明“填的人假设了外部要占这么多时间”，不能证明屏一定能采对。

**工具拿这些数做什么**：Vivado 用 `-max/-min` 倒推“FPGA 内部最晚/最早什么时候把数据送到输出管脚”，再去检查内部路径。它不知道屏真正的 datasheet，也不知道 PCB 实际走了多长；数字填错，报告就会假通过。所以 5.0/1.0 只能让流程跑起来，**不能当上板签核依据**。

### 2.4.5 例子二：同一接口的"严格写法"（对比）

```tcl
# 用生成时钟：把输出脚上的时钟定义成 clk_out4 的 1:1 转发
create_generated_clock -name tft_clk_fwd \
    -source [get_pins pll/inst/plle2_adv_inst/CLKOUT3] \
    -divide_by 1 [get_ports TFT_clk]

set_output_delay -clock tft_clk_fwd -max 5.000 [get_ports {TFT_rgb[*] TFT_hs TFT_vs TFT_de}]
set_output_delay -clock tft_clk_fwd -min 1.000 [get_ports {TFT_rgb[*] TFT_hs TFT_vs TFT_de}]
```

| | 虚拟时钟 | 生成时钟 |
| --- | --- | --- |
| 精度 | 不跟踪内部时钟树/转发路径，误差取决于未建模部分 | 含内部时钟树/转发路径延迟 |
| 稳定性 | 不依赖内部引脚路径；但转发频率变了要同步改周期 | 依赖内部引脚路径，IP 重构/改引脚要跟着改 |
| 适用 | 慢速并口（TFT、LED 排线） | 高速源同步（DDR、千兆接口） |

### 2.4.6 例子三：外部 ADC 送数据，FPGA 用另一个时钟采样

板上 25 MHz 振荡器只给 ADC 做发送时钟；ADC 在 25 MHz 下输出数据，FPGA 用内部 100 MHz 采样。先只描述 ADC 的**发射端**：

```tcl
# 这个虚拟时钟只描述 ADC 的“发射时钟”（6.0/2.0 是示例值，真实值要按 datasheet/走线算）
create_clock -period 40.000 -name virt_adc
set_input_delay -clock virt_adc -max 6.000 [get_ports {adc_data[*]}]
set_input_delay -clock virt_adc -min 2.000 [get_ports {adc_data[*]}]
```

**关键是要分两种情况：**

- **25 MHz 和 FPGA 内部 100 MHz 没有相位关系**：这是异步输入。`set_input_delay` 只是在说“ADC 的输出相对 ADC 自己的时钟晚多少到 FPGA 管脚”，**不能让 100 MHz 的采样变成同步采样**。必须处理 CDC：
  - 单比特电平/控制信号：两级同步器；
  - 多比特数据：不要在 100 MHz 域逐位打两拍（会采到新旧混合值），要用异步 FIFO/握手保证数据一致性。
  - 跨域路径按异步处理（`set_clock_groups -asynchronous` 或 `set_false_path`；要限制路径延迟可用 `set_max_delay -datapath_only`）。声明异步后，上面那条 `set_input_delay` 不再用于 100 MHz 的 setup/hold 检查，它只保留了“描述外部发射端”的意义。
- **100 MHz 与 25 MHz 同源、有确定相位**：那它们不是异步关系，要把相位关系建出来。25 MHz 若进了 FPGA 作为 PLL 参考或寄存器时钟，应建**物理时钟/生成时钟**，而不是只用虚拟时钟。

一句话：**虚拟时钟只能描述“外部时钟长什么样、数据相对它怎么来”，不能代替 CDC 处理。** 如果数据进 FPGA 后由无关时钟采样，除了 input delay，还要同步器/FIFO + 异步约束，三者缺一不可。

**那“都 CDC 了，还要虚拟时钟吗？”**

- **如果目标只是保证跨时钟域的数据正确：不需要虚拟时钟。** 真正要做的是同步器/FIFO/握手，加异步路径约束（或按需要限制路径延迟）。虚拟时钟不驱动寄存器，不能给 FIFO/同步器当时钟，也不能消除亚稳态。
- **如果你还想把外部接口的时钟/走线窗口写成 I/O 约束**（例如外部数据相对外部时钟的延迟、总线 skew），可以建一个虚拟时钟作为外部参考模型；它是可选的，描述的是外部接口，不是 CDC 解决方案。
- 在本例子里，如果 ADC 的 25 MHz 没有作为时钟进入 FPGA，FPGA 里就不能拿它给异步 FIFO 的写侧当时钟；这时要么把 25 MHz 作为真实时钟接进 FPGA，要么使用能处理异步数据的握手/其他结构。多比特数据不要只用逐位两级同步器。

### 2.4.7 常见错误

| 错误 | 后果 |
| --- | --- |
| 虚拟时钟拿去约束内部寄存器路径 | 不可能——它没有端口，寄存器不会"在"这个时钟域里 |
| 周期写错（和实际转发时钟不一致） | 时序报告全错，可能"过了"但上板出问题 |
| `set_input_delay` 忘了写 `-clock` | 参考时钟不明确（依赖端口/设计中的时钟），约束可能挂错对象或报错 |
| 虚拟时钟与已有物理时钟同名 | 覆盖，报 `[Constraints 18-1055]` |
| 把虚拟时钟加进 `-asynchronous` 组 | 该虚拟时钟约束的同步 IO 路径不再被分析；异步接口本来就是例外，但此时 input delay 也不再用于捕获域 |
| 用虚拟时钟却不写 `set_*_delay` | 只是建了个没人用的时钟对象 |

### 2.4.8 怎么确认写对了

```tcl
report_clocks                 ;# 虚拟时钟也在列表里，但没有 source pin
report_timing -group virt_tft ;# 能看到挂在这个时钟下的 IO 路径
check_timing                  ;# 逐项确认；no_input_delay/no_output_delay 若不为 0，要能解释（如时钟输出 TFT_clk）
```

## 2.5 时钟关系：`set_clock_groups`

> **人话版**：`set_clock_groups` = “这几组钟之间不用互相算 setup/hold”。它只屏蔽组与组之间，组内时钟照常分析。

默认情况下，Vivado 会**分析所有时钟对之间的路径**。如果两个时钟本质异步（比如摄像头 pclk 和板上晶振），这种分析毫无意义，还会导致：

- 出现大量"跨域违例"；
- 逼你去加各种 `false_path`。

正确做法是声明关系：

```tcl
# 完全异步（最常见）：pclk 与板上时钟域异步
# clk50m 和它经 MMCM/PLL 派生的输出是一个同步时钟域，放在同一组；
# 用 -include_generated_clocks 自动带上这些生成时钟，避免漏掉
set_clock_groups -asynchronous \
    -group [get_clocks pclk] \
    -group [get_clocks -include_generated_clocks clk50m]

# 互斥（同一时刻只有一个有效，如多路复用时钟）
set_clock_groups -logically_exclusive -group [get_clocks clkA] -group [get_clocks clkB]

# 物理互斥（不会同时存在，如不同 bank 的时钟）
set_clock_groups -physically_exclusive -group [get_clocks clkC] -group [get_clocks clkD]
```

**注意**：`-asynchronous` 只对**组之间**生效，组内时钟照常分析。同一个物理时钟域（如 MMCM 的多路输出）之间如果有需要做同步时序分析的路径，就不能随便分组——它们的相位关系是确定的；只有当这些域之间所有跨域路径都经过异步 FIFO/握手、且你确认不需要同步分析时，才可以把它们声明成异步。声明时记得用 `-include_generated_clocks`（或显式写出生成时钟），否则生成时钟会漏在组外。

## 2.6 时钟不确定度与延迟

> **人话版**：uncertainty 是“额外留的抖动/偏斜余量”；`-source` 延迟是“钟从源头走到定义点”；不带 `-source` 的延迟是“定义点走到寄存器”，物理时钟的这部分工具自己算。

```tcl
# 用户额外的 uncertainty：会叠加在工具算的 jitter/phase error 之上，没有依据不要乱加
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

> **人话版**：报告里几十个时钟不用都背下来，先找自己设计里真正用的那几个；其余通常是 IP 内部时钟、PLL 反馈或虚拟参考。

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

> 这段是实际文件的节选：它把 `clk50m` 和每个 PLL 输出**分别**放进不同的异步组，是按“各功能域之间跨域走异步 FIFO”的设计意图写的，**不是通用模板**。另外，它没有用 `-include_generated_clocks`，所以 MIG 内部由 `clk_out2` 等派生的时钟不在这些组里；报告 Inter Clock Table 里仍能看到 `clk_out4_pll → clk_pll_i` 等跨组路径。若要把整个时钟域声明异步，更完整的写法是用 `-include_generated_clocks` 或显式纳入这些生成时钟。

报告（`lessons/07_top_integrate/timing.rpt` 的 Clock Summary）一共列出 **26 个时钟**：

| 归谁 | 数量 | 说明 |
| --- | ---: | --- |
| MIG/PHY 内部派生 | **18** | `mem_refclk` 400 MHz、`freq_refclk` 800 MHz、`iserdes/oserdes` 系列、`sync_pulse`、`pll_clk3_out`、`clk_pll_i`、`pll_clkfbout` |
| 顶层用到的用户时钟 | **6** | 见下表；其中 `clk50m`/`pclk` 是显式约束，4 路 PLL 输出由工具自动派生 |
| PLL 自动反馈 | **1** | `clkfbout_pll` |
| 虚拟时钟 | **1** | `virt_tft` |
| **合计** | **26** | |

| 时钟 | 周期 | 频率 | 顶层信号 | 用途 |
| --- | ---: | ---: | --- | --- |
| `clk50m` | 20.000 ns | 50 MHz | 输入端口 | 板载晶振 |
| `clk_out1_pll` | 20.000 ns | 50 MHz | `loc_clk50m` | 初始化逻辑 / I2C |
| `clk_out2_pll` | 5.000 ns | 200 MHz | `loc_clk200m` | MIG 输入 |
| `clk_out3_pll` | 42.000 ns | 23.81 MHz | `loc_clk24m` | 摄像头 XCLK（只输出，不被采样） |
| `clk_out4_pll` | 30.000 ns | 33.33 MHz | `loc_clk33m` | TFT 像素时钟 |
| `pclk` | 20.000 ns | 50 MHz（假设） | `camera_pclk` | DVP 输入 |

> 所以常说"**要认识 5 个**"，指的是参与数据通路的那 5 个（`clk50m`、`clk_out1`、`clk_out2`、`clk_out4`、`pclk`）；`clk_out3` 只做 XCLK 输出。
> `virt_tft` 也在这 26 个里（Clock Summary 里能看到），但它不驱动任何寄存器，所以不会出现在 Intra Clock Table；`clkfbout_pll` 是 PLL 的自动反馈时钟。
> 第 7 路 `clk_out5`（9 MHz，4.3 寸屏备选）因为顶层没用（取的是 33 MHz 那路），综合时被优化掉了，报告里看不到。

## 练习

1. 在 `timing.xdc` 里给 `clk50m` 也写一条 `create_clock`（现在它在 io.xdc 里），观察是否报重复；
2. 把 `virt_tft` 的周期从 30 ns 改成 25 ns（只改 XDC，PLL 的 `clk_out4` 实际转发时钟仍是 30 ns），看 TFT 输出路径的 WNS 怎么变；这个实验说明了什么？
3. 把 `set_clock_groups` 注释掉，跑一次 `report_timing_summary`，看 `Failing Endpoints` 是否变化；
4. `virt_tft` 为什么不直接建在输出脚上（`create_clock ...[get_ports TFT_clk]`）？
5. `set_clock_groups -asynchronous` 会不会影响组内两个时钟之间的分析？
6. 板上有一颗 25 MHz 晶振**只给外部 ADC 用**，FPGA 收到数据后用内部 100 MHz 采样。
   该建物理时钟还是虚拟时钟？写出完整约束。

<details><summary>答案要点</summary>

1. 会报 `[Constraints 18-1055] ... completely overrides clock`，后写的覆盖先写的；
2. 不是“两个都变成 25”。改 `virt_tft` 只改约束，不改 PLL：发射时钟仍是 `clk_out4_pll` 的 30 ns，只是捕获参考 `virt_tft` 变成了 25 ns；工具会按这两个不同周期的时钟分析，结果不能代表真实接口。虚拟时钟周期必须与实际转发时钟一致；如果要把真实接口改成 25 ns，要同时改 PLL（clk_out4 输出）和 `virt_tft` 周期。想单独观察 setup 收紧，应把 `set_output_delay -max` **调大**（外部 setup 预算变大），不是调小；调小是放松（见第 3 章练习 2）。把虚拟时钟周期改小也不等于“对同一个 30 ns 接口单纯收紧”：它把捕获参考的周期也改了，工具按两个不同周期的时钟关系分析；要只给同一个 30 ns 接口留 margin，应保持两个时钟都是 30 ns，调大 `-max` 或加 `set_clock_uncertainty`；
3. 会出现大量 `pclk → clk_out*` 的跨域路径，`Failing Endpoints` 可能暴增，
   `check_timing` 里 `no_clock` 不变，但 `Inter Clock Table` 会出现内容；
4. 那等于在输出脚上另立一个时钟，和内部时钟源的相位关系脱钩；
   转发时钟应该用 `create_generated_clock -source <内部引脚>`（严格），或同频虚拟时钟（近似）；
5. 不会。`-asynchronous` 只作用于**组与组之间**，组内时钟照常分析；
6. 先判断 25 MHz 和 FPGA 内部 100 MHz 的关系：
   - **同源、有确定相位**：通常意味着 25 MHz（或同一主时钟）确实作为 PLL 参考/物理时钟进入 FPGA；把进入 FPGA 的时钟建物理主时钟（或生成时钟），PLL 的 100 MHz 由工具派生，不要用虚拟时钟绕过这条真实路径。
   - **不同源/相位无关**（“只给 ADC 用”通常就是这种）：这是异步输入，**不能用 `set_input_delay` 假装同步**；把到第一级同步器的路径按异步处理（`set_clock_groups -asynchronous` 或 `set_false_path`；只想限组合延迟可用 `set_max_delay -datapath_only`），再接两级同步器。虚拟时钟只用于描述外部发射时钟，不是内部 100 MHz 的 setup/hold 依据。
   - 如果 25 MHz 完全没进 FPGA、只是板上的另一个振荡器，就没有可用的相位关系；不要为了“同源”硬建一个虚拟时钟。
</details>

