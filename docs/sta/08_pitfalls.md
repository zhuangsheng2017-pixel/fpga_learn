# 第 8 章 · 十个经典坑（含真实报错）

> **人话版**：这十个坑大多是两类——“时钟/要求没说清楚”和“路径被错误地跳过”。报告写“通过”，不代表板子一定没问题。

> 每条都来自实际工程或本仓库踩过的。

## 坑 1：时钟名和端口名混用

```tcl
create_clock -period 20 -name sys_clk [get_ports clk50m]   ;# 名字叫 sys_clk
set_output_delay -clock clk50m ...                          ;# 引用端口名 → 找不到
```

**报错**：`[Vivado 12-1387] No valid object(s) found`
**修**：用 `get_clocks sys_clk`，不是 `clk50m`。

## 坑 2：重复 create_clock 覆盖

```tcl
# io.xdc
create_clock -period 20.000 -name clk50m [get_ports clk50m]
# timing.xdc（后加载）
create_clock -period 20.000 -name sys_clk [get_ports clk50m]
```

**报错**：`CRITICAL WARNING: [Constraints 18-1055] ... completely overrides clock`
**后果**：前面那条失效，所有引用 `clk50m` 的约束报错/失效。
**修**：一个时钟只写一次，或统一命名。

## 坑 3：自己分频/派生的时钟没人管

只写了 `create_clock` 给输入晶振，以为所有派生时钟都自动有约束。

**现象**：MMCM/PLL 的输出通常会自动派生；但你用计数器分频、经过 mux/门控或工具认不出的时钟，会报 `no_clock: N`，相关寄存器没人管。
**修**：MMCM/PLL 输出一般自动派生；手工分频/组合逻辑产生的时钟必须 `create_generated_clock`；用 `report_clocks` 检查。

## 坑 4：输入端口没 `set_input_delay`

**现象**：采集路径全部"未约束"，WNS 假通过。
**修**：`set_input_delay -clock <源同步时钟> -max/-min`。

## 坑 5：输出端口没 `set_output_delay`

**现象**：显示器/外设接口没验，上板花屏。
**修**：`set_output_delay`，或对慢速/静态信号 `false_path` 并写明理由。

## 坑 6：异步域没声明

**现象**：`Inter Clock Table` 出现大量跨域路径；或 WNS 被无关路径拉低。
**修**：`set_clock_groups -asynchronous`。

## 坑 7：`false_path` 打太宽

```tcl
set_false_path -from [all_registers]     ;# 灾难
```

**后果**：真的违例被屏蔽，上板偶发错误。
**修**：只对具体端口/单元写，每条带注释理由。

## 坑 8：多周期只写 setup

**现象**：setup 过了，hold 被放松过头，上板偶发错。
**修**：`set_multicycle_path N -setup` + `set_multicycle_path N-1 -hold`。

## 坑 9：虚拟时钟周期和实际不符

**现象**：TFT 输出时序"过了"，但实际屏上闪。
**修**：虚拟时钟周期 = 转发时钟实际周期；或改用 `create_generated_clock`。

## 坑 10：只看 WNS 不看 check_timing

**现象**：WNS 正，但上板不稳。
**修**：固定流程——`check_timing` 逐项确认（未解释项应为 0）→ 域表 → 最差路径 → `report_cdc`。

> **一句话**：多数坑不是工具算错，而是你给它的时钟、外部要求或例外不完整；看到“通过”先问一句“有没有漏考”。

---

## 附：本仓库真实踩过的三个

| 坑 | 现象 | 根因 |
| --- | --- | --- |
| 只写 `create_clock(clk50m)` | 112 个寄存器没时钟，WNS 假通过 | 约束不完整 |
| `camera_pclk` 经 BUFG 但没建时钟 | 采集路径 unconstrained | 忘了 pclk |
| `synth_ip` 被跳过 + 产物被删 | `module 'pll' not found` | 环境/流程问题（不是时序） |

## 练习

1. 在自己的工程里跑 `check_timing`，把每一条非 0 的项记下来并修复；
2. 找一条你写过的 `false_path`，试着说出理由——说不出来就改成真实约束；
3. 故意写一条重复的 `create_clock`，观察报错并修复。
