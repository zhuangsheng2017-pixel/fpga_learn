# 第 9 章 · 在本仓库动手（两周路径）

> **人话版**：这一章是“上手练”：先看报告 → 补约束 → 故意造违例 → 读报告解释 → 写出 5 行结论。

> 全部练习都能在现有工程上做，不需要买板子。

## 9.1 练习清单

> **人话版**：这些练习的目标不是“做完”，而是以后拿到一个新工程，能自己先看报告、找问题。

| # | 练习 | 用到的文件 | 产出 |
| --- | --- | --- | --- |
| 1 | 手算 slack 并与报告对比 | `lessons/01_led_flow/timing.rpt` | 一张对比表 |
| 2 | 只写 `create_clock` 跑一次 | `hw/constrs/io.xdc` | `check_timing` 截图（112 个 no_clock） |
| 3 | 补全时钟/IO/异步组 | `hw/constrs/timing.xdc` | `check_timing` 逐项确认（无未解释项） |
| 4 | 读 26 个时钟，分清内部/虚拟/反馈，写出"数据通路该管的 5 个" | `lessons/07/timing.rpt` | 5 行结论 |
| 5 | 收紧 pclk 到 4 ns，造违例 | 改 `timing.xdc` + 跑 07 | −0.481 ns 报告 |
| 6 | 修违例（插流水线或改约束） | 同上 | WNS 恢复 |
| 7 | 给 TFT 输出写 output delay | `timing.xdc` | TFT 域 WNS 变化 |
| 8 | 手写异步 FIFO + 断言 | `lessons/09` | 500 数 0 错 |
| 9 | 跑 `report_cdc` | 07 工程 | 无 critical |
| 10 | 写一份 5 行时序结论 | 全部 | 面试可讲的总结 |

## 9.2 第 1 步：造一个"假通过"

> **人话版**：只留 io.xdc 时，摄像头那 112 个寄存器没人管，但报告照样显示 0 违例——这就是假通过。

把 `hw/constrs/timing.xdc` 临时移走（只留 io.xdc），重跑第 7 课：

```powershell
cd lessons\07_top_integrate
vivado -mode batch -source run.tcl -log run.log -journal run.jou
```

你会看到：

```
check_timing: 112 个寄存器没有时钟
WNS: 0.982 ns, 0 违例        ← 假象
```

**记住这个感觉**：报告说"过"，其实 112 个寄存器没人管。

## 9.3 第 2 步：补齐约束

把 `timing.xdc` 放回去，重跑，对比：

| 检查项 | 前 | 后 |
| --- | ---: | ---: |
| 无时钟寄存器 | 112 | 0 |
| 无 input delay 端口 | 11 | 0 |
| 无 output delay 端口 | 24 | 1 |
| pclk 域 WNS | 不存在 | +14.380 |

## 9.4 第 3 步：造违例并修

> **人话版**：把 pclk 收紧到 4 ns，看报告长什么样；违例不一定是逻辑复杂，也可能是物理上达不到。

```tcl
# timing.xdc 里把 pclk 改成 4 ns
create_clock -period 4.000 -name pclk [get_ports camera_pclk]
```

重跑 → `WNS = -0.481`、`6 个违例端点`，报告指出：

```
Source: camera_href (input port)
Destination: DVP_Capture/r_Href_reg
Data Path: 7.319 ns (route 5.862)
Input Delay: 2.000 ns
Clock Path Skew: 4.912 ns
```

**结论**：不是逻辑深，是**输入路径 + 时钟树延迟**超过了 4 ns。
**修法**：把 pclk 改回 20 ns（承认物理限制），或改用 IDDR/输入寄存器。

## 9.5 第 4 步：写结论（面试用）

> **人话版**：用 5 行话说清：有哪些时钟、最差路径在哪、自己逻辑余量多少、有没有漏约束。

模板：

> 这个工程报告里有 26 个时钟：18 个是 MIG/PHY 内部派生，6 个是顶层用到的（clk50m、clk_out1/2/3/4、pclk），另外 clkfbout_pll 是 PLL 反馈，virt_tft 是 TFT 输出的虚拟参考。
> 数据通路要认识的是 5 个（clk50m / clk_out1 / clk_out2 / clk_out4 / pclk）；clk_out3 只做摄像头 XCLK 输出、不被逻辑采样。
> 最差 WNS 0.982 ns 出现在 MIG 内部的 sync_pulse→mem_refclk，不是我的逻辑；我自己写的三个域余量是 15.6 / 14.4 / 25.8 ns。
> 补约束前有 112 个寄存器没有时钟，报告却显示 0 违例——所以我现在先看 check_timing。

## 9.6 两周计划

| 天 | 任务 | 验收 |
| --- | --- | --- |
| 1 | 读第 1 章 + 手算 slack | 误差 < 0.1 ns |
| 2 | 读第 2 章 + 改时钟约束 | 时钟表里自己的 5 个都能对上 |
| 3–4 | 读第 3 章 + 写 IO 约束 | `check_timing` 输入/输出项无未解释项（时钟输出除外） |
| 5 | 读第 4 章 + 加一条多周期 | setup/hold 同时变化符合预期 |
| 6–7 | 读第 5 章 + 跑 `report_cdc` | 无 critical |
| 8–9 | 读第 6 章 + 写 5 行结论 | 能脱稿讲 |
| 10 | 第 8 章十个坑逐条自查 | 每一条能说出例子 |
| 11–14 | 造违例 → 定位 → 修 → 复现 | 一份完整的排查记录 |

## 9.7 自检：你算入门了吗

- [ ] 能不看报告说出 slack 公式；
- [ ] 能解释为什么 `check_timing` 比 WNS 先看；
- [ ] 能说出本工程 5 个数据通路时钟的周期和用途；
- [ ] 能给一个源同步输入写完整的 `set_input_delay`；
- [ ] 能解释 `multicycle` 为什么要配 hold；
- [ ] 能在报告里指出"这条违例是假违例"的依据。
