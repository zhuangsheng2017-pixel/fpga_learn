# 第 6 章 · 报告怎么读

> **人话版**：读报告就像查成绩：先确认有没有漏考，再看最差哪门（WNS/WHS），再看总欠账（TNS/THS），最后看具体哪条路丢分。

## 6.1 阅读顺序（固定流程）

```
1) check_timing             ← 先确认"有没有人没被考"
2) Clock Summary            ← 时钟名/周期/频率对不对
3) Intra Clock Table        ← 每个域 WNS/WHS，谁最紧
4) Inter Clock Table        ← 域间有没有莫名其妙的内容
5) report_timing -max_paths 10  ← 最差路径长什么样
6) report_cdc               ← CDC 结构问题
```

**顺序不能反**：先看 WNS 容易被"假通过"骗（本仓库第 7 课就是：112 个寄存器没时钟，WNS 仍是 0 违例）。

## 6.2 `check_timing`：体检报告

> **人话版**：`check_timing` 检查“有没有漏掉的人/路径”，不是看快慢。非零不一定有错，但每个非零都要能解释。

```tcl
check_timing
```

关键条目：

| 条目 | 为 0 才合格 | 说明 |
| --- | --- | --- |
| `no_clock` | ✅ | 有寄存器没有时钟 → 整个域没人管 |
| `unconstrained_internal_endpoints` | ✅ | 内部路径没约束 |
| `no_input_delay` | ✅ | 输入端口没约束 |
| `no_output_delay` | ✅（时钟输出除外） | 输出端口没约束 |
| `multiple_clock` | 通常为 0 | 一个寄存器的时钟脚有多路时钟到达（时钟 mux/多个时钟定义等）；要检查时钟结构，不等于数据 CDC 问题 |
| `partial_input_delay` | ✅ | 只给了 max 或只给 min |

本仓库第 7 课实测：

| 检查 | 补约束前 | 补约束后 |
| --- | ---: | ---: |
| 没有时钟的寄存器 | **112** | 0 |
| 无 input delay 的端口 | 11 | 0 |
| 无 output delay 的端口 | 24 | 1（`TFT_clk` 自身） |

## 6.3 Clock Summary：先找你自己的时钟

> **人话版**：先找自己设计里用的时钟；报告里多出来的几十个通常是 IP 内部、反馈或虚拟参考，不用逐个认识。

真实工程会有 20+ 个时钟（MIG 会带进 400/800 MHz 的内部时钟）。**只看你约束过的**：

```
clk50m        20.000 ns   50 MHz    板载
clk_out1_pll  20.000 ns   50 MHz    初始化逻辑
clk_out2_pll   5.000 ns  200 MHz    MIG 输入
clk_out3_pll  42.000 ns   23.81 MHz XCLK 输出（只输出，不采样）
clk_out4_pll  30.000 ns   33.33 MHz TFT 像素
pclk          20.000 ns   50 MHz    摄像头（假设值）
virt_tft      30.000 ns   33.33 MHz TFT 输出参考（虚拟时钟，无端点）
```

此外还有 `clkfbout_pll`（PLL 反馈）和 MIG/PHY 内部生成的 18 个时钟（400/800 MHz 等），它们是报告里数量最多的部分，不用逐个认识。

## 6.4 Intra Clock Table：谁最紧

> **人话版**：每个时钟域看最差 setup（WNS）和 hold（WHS）还剩多少；WPWS 是时钟脉宽检查，别和 setup 混。

```
clk_out1_pll   +15.580 ns   210 端点
clk_out4_pll   +25.802 ns   189 端点
pclk           +14.380 ns   216 端点
clk_out2_pll   + 2.499 ns   126 端点
mem_refclk     + 1.412 ns     1 端点
freq_refclk    WPWS +0.001 ns  8 端点   ← 脉冲宽度检查，不是 setup WNS
```

注意：Intra Clock Table 里 WNS/WHS 与 WPWS 是不同列。`freq_refclk` 这一行没有 setup/hold 端点（WNS/WHS 为空），`0.001 ns` 是 **WPWS（脉冲宽度余量）**，不能当成 WNS。

读法：

1. 有没有负数（有 = 违例）；
2. 谁最接近 0；
3. **最紧的往往是 IP 内部**（MIG 的 400/800 MHz），不是你写的逻辑。

## 6.5 Max Delay Paths：逐项拆解

> **人话版**：一条路径就是四件事：从哪来、到哪去、要求多少时间、实际花了多少。`slack = 要求 − 实际`。

```
Slack (MET) :             0.982ns
Source:      .../plle2_i/CLKOUT2        (sync_pulse, 40 ns)
Destination: .../phy_control_i/SYNCIN   (mem_refclk, 2.5 ns)
Requirement:            1.406ns
Data Path Delay:        0.528ns   (logic 0.000ns, route 0.528ns)
Logic Levels:           0
Clock Path Skew:        0.501ns
Clock Uncertainty:      0.215ns
```

| 项 | 看什么 | 结论 |
| --- | --- | --- |
| Source/Destination | 是不是自己的模块 | 这条在 MIG 内部，不用管 |
| Requirement | 周期或时钟沿差 | 这里 1.406 ns 是 `sync_pulse` 下降沿到 `mem_refclk` 上升沿的**沿差**，不是 400 MHz 的周期（`mem_refclk` 周期是 2.5 ns，`sync_pulse` 是 40 ns） |
| Data Path Delay | 逻辑 vs 布线 | logic 0 → 纯布线/同步路径 |
| Logic Levels | 组合深度 | 0 级 → 不是逻辑问题 |
| Skew | 时钟到达差 | 占了要求的 1/3 |
| Uncertainty | 抖动 | 0.215 ns |

## 6.6 两条典型的"负 slack"报告

### 情况 A：逻辑太深

```
Logic Levels: 12
Data Path Delay: 8.5ns (logic 6.2, route 2.3)
```

→ 插流水线、拆组合逻辑。

### 情况 B：布线太长

```
Logic Levels: 1
Data Path Delay: 5.8ns (logic 0.9, route 4.9)
```

→ 改代码结构（寄存器复制、加 `max_fanout`）、调布局。

## 6.7 其他有用报告

| 命令 | 看什么 |
| --- | --- |
| `report_timing_summary -file x.rpt` | 全量：summary + 各域 + 路径 |
| `report_clock_interaction` | 时钟对之间的路径数（该异步的有没有声明） |
| `report_cdc -details` | 同步器问题 |
| `report_timing -from/-to` | 定点分析某条路径 |
| `report_utilization` | 资源是不是卡住布局 |
| `report_high_fanout_nets` | 高扇出导致的布线延迟 |

## 练习

1. 打开 `lessons/07_top_integrate/timing.rpt`，看 `freq_refclk` 那行的数值；它到底是 WNS 还是别的检查？为什么这么小？
2. 找一条 `Logic Levels = 0` 的路径，说明它不是逻辑问题；
3. 如果 `check_timing` 报 `no_output_delay: 24`，你会先补哪几个端口？为什么？

<details><summary>答案要点</summary>

1. 那一行没有 setup/hold 端点，`0.001 ns` 是 WPWS（脉冲宽度检查余量），不是 WNS；800 MHz（1.25 ns 周期）下脉冲宽度余量很小，属 IP 内部；
2. 纯布线/同步路径（如 MIG 内部的 sync_pulse → SYNCIN）；
3. 先补**真正有时序要求**的（TFT 的 RGB/HS/VS/DE），慢速/静态的（LED、I2C）用 `false_path` 明确排除，而不是不管。
</details>
