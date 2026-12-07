# 第 2 章 · 时钟约束

> 本章目标：**给一个工程写出完整的时钟约束**，并能解释报告里每个时钟的来历。
> 实例全部取自本仓库（`hw/ip/pll`、`hw/constrs/*.xdc`、`lessons/07/timing.rpt`）。

---

## 2.1 为什么一切从时钟开始

本节只需要一个事实：**Vivado 不知道你的板子晶振多快**。

没有时钟约束时：

- 所有路径"未约束"，WNS 只统计已约束的部分；
- 你看到的"0 违例"可能是**假通过**。

第 7 课实测：只写了一条 `create_clock(clk50m)`，`check_timing` 报 **112 个寄存器没有时钟**，
而 WNS 依然显示 0.982 ns、0 违例。

---

## 2.2 主时钟：`create_clock`

本节用到三个参数：

- `-period`：时钟周期（ns），50 MHz → 20.000；
- `-name`：时序分析里的**时钟名**（不是端口名，可以不一样）；
- `-waveform {rise fall}`：占空比，默认 `{0 period/2}`。

```tcl
# 板载 50 MHz 晶振（本仓库 io.xdc）
create_clock -period 20.000 -name clk50m [get_ports clk50m]

# 摄像头 pclk（源同步输入，timing.xdc）
create_clock -period 20.000 -name pclk [get_ports camera_pclk]
```

规则：

| 规则 | 说明 |
| --- | --- |
| 一个端口只写一次 | 重复写会覆盖，并报 `CRITICAL WARNING: [Constraints 18-1055] ... completely overrides clock` |
| 放在 PLL 输入端 | 让工具自动派生 PLL 输出 |
| **不要**在 PLL 输出脚上再 `create_clock` | 会用你的定义覆盖自动派生的时钟，相位关系全丢 |
| 名字要唯一 | 两个时钟同名 → 分析混乱、约束报 `No valid object(s)` |

---

## 2.3 生成时钟：`create_generated_clock`

本节用到：`-source`（相对哪个时钟/引脚）、`-divide_by` / `-multiply_by`、`-edges`。

**大多数情况不用手写**：MMCM/PLL 的输出，Vivado 会自动派生时钟，名字通常就是那根网络的名称——
本工程报告里就是 `clk_out1_pll` … `clk_out4_pll`。

必须手写的三种情况：

1. **逻辑分频/倍频**（`reg` 翻转出来的时钟）；
2. **改了 MMCM 输出的名字或相位**，需要显式命名；
3. **转发到管脚的时钟**（源同步输出，见第 3 章）。

```tcl
# 逻辑二分频（div_reg 是普通寄存器）
create_generated_clock -name clk25 \
    -source [get_pins pll/inst/mmcm_adv_inst/CLKOUT0] \
    -divide_by 2 [get_pins div_reg/Q]

# 非 50% 占空比：在源时钟的第 1、3、5 个沿翻转
create_generated_clock -name clk_pulse -source [get_ports clk50m] -edges {1 3 5} [get_pins gen/Q]
```

---

## 2.4 虚拟时钟：没有端口的 `create_clock`

本节用到：虚拟时钟 = **不绑定任何端口**的时钟，只用来描述"外部器件的时钟"。

```tcl
create_clock -period 30.000 -name virt_tft     ;# 注意：没有 [get_ports]
```

什么时候用：

- **源同步输出**：FPGA 把时钟和数据一起送出去（TFT、ADC、DAC），屏/器件在"转发时钟"的沿上采样；
- **纯 IO 接口**：内部没有对应时钟域；
- **板外芯片的参考时钟**。

本仓库 `timing.xdc` 里的 `virt_tft` 就是给 TFT 输出做参考的（33.33 MHz → 30 ns）：

```tcl
create_clock -period 30.000 -name virt_tft
set_output_delay -clock virt_tft -max 5.000 [get_ports {TFT_rgb[*] TFT_hs TFT_vs TFT_de}]
```

---

## 2.5 时钟关系：`set_clock_groups`

本节用到：**默认情况下 Vivado 会分析每一对时钟之间的路径**。

两个时钟本质异步（如摄像头 pclk 与板上晶振）时，这种分析没有意义，还会让跨域"违例"一片。

```tcl
# 完全异步：组内各自分析，组间不分析
set_clock_groups -asynchronous \
    -group [get_clocks pclk] \
    -group [get_clocks clk50m] \
    -group [get_clocks clk_out1_pll]

# 逻辑互斥（同一时刻只有一个有效，如时钟多路选择）
set_clock_groups -logically_exclusive -group [get_clocks clk_a] -group [get_clocks clk_b]

# 物理互斥（不可能同时存在，如不同 bank 的时钟）
set_clock_groups -physically_exclusive -group [get_clocks clk_c] -group [get_clocks clk_d]
```

要点：

- **`-asynchronous` 只对组之间生效**，组内时钟照常分析；
- 同一 MMCM 的多路输出**相位关系确定**，不能随便分组；
- 用 `clock_groups` 比逐条 `false_path` 好：**新增的跨域路径会自动被覆盖**，不会漏。

---

## 2.6 不确定度与延迟

本节用到：

- `set_clock_uncertainty`：手工加抖动/余量（PLL 输出的抖动工具已算，别重复加）；
- `set_clock_latency`：时钟延迟，**虚拟时钟**常用它建模外部时钟到达时间。

```tcl
set_clock_uncertainty -setup 0.100 [get_clocks clk_out1_pll]
set_clock_uncertainty -hold  0.050 [get_clocks clk_out1_pll]

# 虚拟时钟的源延迟（外部时钟相对 FPGA 的到达时间）
set_clock_latency -source 1.500 [get_clocks virt_tft]
```

经验值：

| 场景 | uncertainty |
| --- | --- |
| 同一 MMCM 输出 | 0（工具已算） |
| 跨器件 / 板级 | 0.1~0.3 ns |
| 源同步接口 | 按接口规范（含 PCB 偏斜） |

---

## 2.7 本仓库的时钟逐个核对

打开 `lessons/07_top_integrate/timing.rpt` 的 `Clock Summary`，本工程自有 6 个：

| 时钟（报告里的名字） | 周期 | 频率 | 顶层信号 | 用途 |
| --- | ---: | ---: | --- | --- |
| `clk50m` | 20.000 ns | 50 MHz | 输入端口 | 板载晶振 |
| `clk_out1_pll` | 20.000 ns | 50 MHz | `loc_clk50m` | 初始化逻辑、I2C |
| `clk_out2_pll` | 5.000 ns | 200 MHz | `loc_clk200m` | MIG 输入时钟 |
| `clk_out3_pll` | 42.000 ns | 23.81 MHz | `loc_clk24m` | 摄像头 XCLK |
| `clk_out4_pll` | 30.000 ns | 33.33 MHz | `loc_clk33m` | TFT 像素时钟 |
| `pclk` | 20.000 ns（假设） | 50 MHz | `camera_pclk` | 摄像头 DVP 输入 |

**第 7 路 `clk_out5_pll`（9 MHz，给 4.3 寸屏备选）在报告里看不到**——顶层取的是
`loc_clk33m`，`loc_clk9m` 没被使用，综合时被优化掉了。

其余 20 个时钟是 MIG 内部派生（`mem_refclk` 400 MHz、`freq_refclk` 800 MHz、
`iserdes_clk` 等），**由 IP 自己约束，不用管**。

---

## 2.8 查漏补缺：几种容易忽略的时钟情况

| 情况 | 现象 | 处理 |
| --- | --- | --- |
| 时钟经过 BUFG | 正常，工具会传播时钟 | 不用手写约束 |
| 时钟经过普通 LUT（gated clock） | 报 `no_clock` 或时钟被当数据 | 用 `BUFGCE` 代替 LUT 门控 |
| 时钟多路选择（BUFGMUX） | 两个时钟都到同一寄存器 → `multiple_clock` | 用 `-logically_exclusive` 或确认真需要切换 |
| 时钟进普通 IO | 综合可能把时钟当数据 | `set_property CLOCK_DEDICATED_ROUTE FALSE`（慎用，本仓库 `io.xdc` 里给 `camera_pclk` 用过） |
| 未使用的 MMCM 输出 | 报告里没有该时钟 | 正常，被优化 |

---

## 练习

1. 本工程的 `clk_out4_pll` 周期是多少？它对应顶层哪个信号？
2. 如果把 `pclk` 的 `create_clock` 删掉，`check_timing` 会报什么？WNS 会变吗？
3. "两个互斥时钟接到同一个 BUFGMUX 再送寄存器"，写出合适的时钟组约束；
4. `virt_tft` 为什么不能直接 `create_clock ...[get_ports TFT_clk]` 建在输出脚上？
5. `set_clock_groups -asynchronous` 会不会影响组内两个时钟之间的分析？

<details><summary>答案</summary>

1. 30 ns（33.33 MHz），对应 `loc_clk33m` → `clk_disp` → TFT 像素时钟。
2. 报 `no_clock`（camera_pclk 域全部未约束）；WNS 数值可能不变（只统计已约束路径），
   但采集路径**实际没被验证**——这就是"假通过"。
3. `set_clock_groups -logically_exclusive -group [get_clocks clkA] -group [get_clocks clkB]`。
4. 那等于在输出脚上另立一个时钟，和内部实际时钟的相位关系脱钩；
   转发时钟应该用虚拟时钟，或 `create_generated_clock -source <内部引脚>`。
5. 不会。`-asynchronous` 只作用于**组与组之间**。
</details>
