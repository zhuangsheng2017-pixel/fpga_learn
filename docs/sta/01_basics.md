# 第 1 章 · 基础概念

> **人话版**：STA 就是算“数据什么时候到、时钟什么时候到、谁早谁晚”。setup 管“别太晚”，hold 管“别太早”。

## 1.1 触发器为什么需要"建立"和"保持"

触发器在时钟沿采样时，数据必须在沿的**前后各稳定一段时间**：

```
        ┌── Tsu ──┬── Th ──┐
数据 ────┐        │        ┌────────
         └────────┼────────┘
                  ▲
              时钟沿在这里
```

- **Tsu（建立时间）**：沿之前数据必须稳定的时长；
- **Th（保持时间）**：沿之后数据还要保持的时长；
- 违反 Tsu → **setup 违例**（数据来得太晚 / 时钟太快，数据没赶上）；
- 违反 Th → **hold 违例**（数据路径太快，新数据来得太早，冲掉了旧数据）。

> **人话版**：Tsu = 时钟沿来之前，数据要提前准备好多久；Th = 时钟沿过去之后，数据还要再稳住多久。

> 两者都源于"触发器内部锁存结构需要时间"。Tsu/Th 的**数值**由器件和单元库决定，与 RTL 写法无关；但一条路径**是否违反** Tsu/Th，取决于 RTL 综合出的组合逻辑延迟、布线延迟和时钟偏斜——**"需求"与 RTL 无关，"是否满足"与 RTL 强相关**。

## 1.2 一条路径的时间账

起点是**发送触发器**（launch FF），终点是**接收触发器**（capture FF），中间是组合逻辑 + 布线。

```
launch edge ──► [FF1] ──Tco──► [组合逻辑 Tdata] ──► [FF2] ◄── capture edge
                                                            ▲
                                                    要求 Tsu 之前到达
```

**符号注释**：

| 符号             | 含义                                                            |
| ---------------- | --------------------------------------------------------------- |
| `launch edge`  | 发送时钟沿：FF1 在此沿打出数据（第 0 拍）                       |
| `FF1`          | 发送触发器（launch FF）：数据起点                               |
| `Tco`          | clock-to-Q：FF1 从时钟沿到 Q 端输出稳定的延迟                   |
| `Tdata`        | 数据路径延迟：组合逻辑 + 布线，从 FF1 的 Q 到 FF2 的 D          |
| `FF2`          | 接收触发器（capture FF）：数据终点                              |
| `capture edge` | 捕获时钟沿：FF2 在此沿采样（同域时比 launch edge 晚一个周期 T） |
| `Tsu`          | 建立时间：FF2 要求数据在 capture edge 之前稳定的时间            |

公式里其余符号：

| 符号                                       | 含义                                                                          |
| ------------------------------------------ | ----------------------------------------------------------------------------- |
| `T_launch`                               | launch edge 在时钟源处的时刻（不含到 FF1 的路径延迟）                         |
| `T_capture`                              | capture edge 在时钟源处的时刻（不含到 FF2 的路径延迟）                        |
| `T = T_capture − T_launch`              | 同域时就是一个时钟周期                                                        |
| `T_launch_path`                          | 时钟从时钟源到 FF1 的延迟（时钟树插入延迟/clock latency，对应 Vivado 的 SCD） |
| `T_capture_path`                         | 时钟从时钟源到 FF2 的延迟（对应 Vivado 的 DCD）                               |
| `skew = T_capture_path − T_launch_path` | 时钟偏斜，**可正可负**：capture 晚到为正，早到为负                      |
| `uncertainty`                            | 时钟抖动 + 余量                                                               |
| `arrival`                                | 数据到达时间 =`T_launch + T_launch_path + Tco + Tdata`                      |
| `required`                               | 要求时间 =`T_capture + T_capture_path − Tsu − uncertainty`                |

> `T_launch` / `T_capture` 是**时刻**，`T_launch_path` / `T_capture_path` 是**延迟**。时钟沿真正到达 FF1/FF2 的时刻分别是 `T_launch + T_launch_path` 和 `T_capture + T_capture_path`。

> 这里的"时钟源"指 `create_clock` 定义的位置（输入端口、MMCM 输出等）。`T_launch_path` 包含从该点到 FF1 时钟脚之间的 IBUF/BUFG/时钟树/布线延迟；它不是数据路径延迟，也不等于 `Tco`。

**一句话理解**：数据从 FF1 出发，经过 `Tco + Tdata`，必须在 FF2 的 capture edge 前 `Tsu` 到达；晚到就是 setup 违例。

### setup

```
到达时间   arrival  = T_launch + T_launch_path + Tco + Tdata
要求时间   required = T_capture + T_capture_path − Tsu − uncertainty
slack_setup = required − arrival
            = (T_capture − T_launch) + (T_capture_path − T_launch_path) − Tco − Tdata − Tsu − uncertainty
            = T + skew − Tco − Tdata − Tsu − uncertainty
```

**什么是"要求时间"**：它是 FF2 允许数据到达的**最晚时刻**（deadline）。capture 沿在 `T_capture + T_capture_path` 到达 FF2，数据还要提前 `Tsu` 稳定、并留出 `uncertainty` 余量，所以 `required = T_capture + T_capture_path − Tsu − uncertainty`。`slack = required − arrival` 就是"离截止时间还有多少余量"。

其中 `T = T_capture − T_launch`（同域就是时钟周期），`skew = T_capture_path − T_launch_path`。

> **skew 可正可负**：capture 时钟比 launch 晚到 → `skew > 0`；早到 → `skew < 0`。
> 公式里的 `+skew` 是代数相加，skew 本身可正可负；skew 为负时这一项就是减。
> 正 skew 帮 setup、伤 hold；负 skew 相反。代入 setup / hold 公式即可看出方向。

### hold

```
arrival    = T_launch + T_launch_path + Tco + Tdata
required   = T_capture + T_capture_path + Th + uncertainty   ;# hold 检查同一个沿
slack_hold = arrival − required
           = Tco + Tdata − Th − skew − uncertainty          ;# T_launch = T_capture
```

hold 的 `required` 是"**最早**允许数据变化的时刻"，所以 `slack_hold = arrival − required`（与 setup 的减法方向相反）。

> hold 分析用的是**最快数据路径**（min）和**最慢捕获时钟**（max），setup 分析相反；公式里为了简洁没有区分 min/max。

注意 **hold 与周期 T 无关**——所以"降频"救不了 hold 违例。

> **人话版**：setup 是“实际到达 vs 最后期限”；hold 是“数据最早变化 vs 最早允许变化”。所有 slack 公式都是这两种比较。

## 1.3 一个手算例子（本仓库第 1 课）

第 1 课的 LED 流水灯，WNS = 16.907 ns，报告里的路径：

```
周期 T            = 20.000 ns
Data Path Delay   = 3.049 ns
Clock Uncertainty = 0.035 ns
Clock Path Skew   = -0.041 ns
```

其中 Vivado 的 `Data Path Delay` 已经把 Tco（C→Q）和组合/布线延迟合在一起了（本例 3.049 ns），所以可以直接代入 1.2 的 `Tco + Tdata`。

代入（`− 0.041` 就是 `+skew`，因为 `skew = −0.041`；报告末尾还有一行 setup 检查项 `FDCE (Setup_fdce_C_D)`，本例增量是 `+0.032`）：

```
slack ≈ 20.000 − 3.049 − 0.035 + (−0.041) + 0.032 = 16.907
```

这 0.032 ns 不是取整误差，而是报告里 setup 检查项那一行的符号贡献（本例为正；其他单元/路径也可能是负，直接照报告累加）。省掉它会得到 16.875；**手算能对上报告的 `Requirement` 和 `Arrival` 就够了**，工程上以报告为准。

## 1.4 OCV 与 CPPR

> **人话版**：OCV 是“同一个芯片里不同位置的延时也不完全一样，工具按最坏情况算”；CPPR 是“同一段公共时钟路径被 setup/hold 重复算了两次悲观，把那部分扣回来”。

- **OCV（On-Chip Variation）**：同一工艺角下，芯片内部不同位置/晶体管之间的延迟差异，工具按"最悲观"组合算（setup 时发射慢、捕获快；hold 时相反）；
- **CPPR（Common Path Pessimism Removal）**：发射和捕获时钟在分叉前走的是同一段路径，这段的悲观被**加回**一点。
- 报告里会有 `Clock Pessimism Removal (CPR)` 这样的行，用来修正公共路径被重复计算的悲观量。**报告显示的 CPR 值可正可负**（本仓库的 `timing.rpt` 里两种情况都有），不要默认它是正值。
- setup 路径报告写的是 `Clock Path Skew = DCD − SCD + CPR`，hold 路径写的是 `DCD − SCD − CPR`；`Clock Path Skew` 这一行已经含 CPR 修正。

> 注意：1.2 公式里的 `skew` 是 `T_capture_path − T_launch_path`（不含 CPR）；报告里的 `Clock Path Skew` 已经包含 CPR。手算时如果直接用报告值，就不要再重复加/减 CPR。

## 1.5 四个数字的含义

> **人话版**：WNS/WHS 看“最差的那一条还有多少余量”，TNS/THS 看“所有违例一共欠了多少”。

| 指标          | 全称                 | 含义                                   | 何时看                   |
| ------------- | -------------------- | -------------------------------------- | ------------------------ |
| **WNS** | Worst Negative Slack | 最差 setup slack                       | 第一眼                   |
| **TNS** | Total Negative Slack | 所有 setup 违例路径的 slack 之和（负） | 看违例是否集中           |
| **WHS** | Worst Hold Slack     | 最差 hold slack                        | 第二眼                   |
| **THS** | Total Hold Slack     | 所有 hold 违例路径的 slack 之和（负）  | 少量违例通常是工具没修完 |

> WNS 字面是“最差负 slack”，但 Vivado 报告里该列显示的是该域的最差 slack，**无违例时可能是正数**；只有为负才表示 setup 违例。

补充：

- `Failing Endpoints`：违例的端点数。**setup 的 Failing Endpoints 为 0 当且仅当 WNS ≥ 0**（WNS 取最差）；不要把它和 hold / pulse width 的失败端点数混在一起；
- `WPWS`：**Worst Pulse Width Slack**，最差脉冲宽度裕量；时钟高/低电平太窄时违规。

## 1.6 速查：slack 为负时先看什么

> **人话版**：先判断这条路径是“本来就不用算”“逻辑太深”“线太长”，还是“时钟偏斜太大”。

| 现象                                  | 可能原因                         | 下一步                                                                       |
| ------------------------------------- | -------------------------------- | ---------------------------------------------------------------------------- |
| `Logic Levels` > 10（相对目标频率） | 组合逻辑太深                     | 插流水线、拆分逻辑                                                           |
| `Data Path Delay` 里 route 占 > 70% | 布局远/扇出大/拥塞               | 改代码结构、加`MAX_FANOUT`、复制寄存器                                     |
| `Clock Path Skew` 很大（尤其负值）  | 时钟树不平衡/时钟选择            | 检查时钟约束与 BUFG、看时钟树                                                |
| 只有某几条路径负                      | 跨域未声明、伪路径、或真实慢路径 | 先用`report_timing -from/-to` 定位；再查 `clock_groups` / `false_path` |

## 练习

1. 用第 1 课的报告，手算 WNS，并与报告值比较（差多少？为什么？）；
2. 找出报告里 `Clock Pessimism Removal` 那一行，解释它的符号（本例为正值；其他路径可能为负）和在 skew 里起什么作用；
3. 如果周期从 20 ns 改成 10 ns，其余不变，WNS 会变成多少？

<details><summary>答案</summary>

1. 手算 16.875 vs 报告 16.907，差 0.032 ns，就是报告里 `FDCE (Setup_fdce_C_D)` 这一行的 `+0.032`；加上后与报告一致。`Clock Path Skew` 已含 CPR，不能再重复加；
2. CPPR 是把"公共路径被算了两遍悲观"的部分扣回来，方向是减少悲观；具体显示值可正可负，setup 报告用 `DCD − SCD + CPR`，hold 报告用 `DCD − SCD − CPR`，以报告的表达式符号为准；
3. 用报告值：16.907 − 10 = 6.907 ns（假设路径延迟和检查项不变）。

</details>