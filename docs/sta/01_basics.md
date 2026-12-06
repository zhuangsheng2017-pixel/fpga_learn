# 第 1 章 · 基础概念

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
- 违反 Tsu → **setup 违例**（跑太快，数据没赶上）；
- 违反 Th → **hold 违例**（跑太快，新数据追上了旧数据）。

> 两者都源于"触发器内部锁存结构需要时间"，与 RTL 写法无关，只与器件和路径有关。

## 1.2 一条路径的时间账

起点是发送触发器，终点是接收触发器，中间是组合逻辑 + 布线。

```
launch edge ──► [FF1] ──Tco──► [组合逻辑 Tdata] ──► [FF2] ◄── capture edge
                                                            ▲
                                                    要求 Tsu 之前到达
```

### setup

```
到达时间   arrival  = T_launch + Tco + Tdata
要求时间   required = T_capture − Tsu − uncertainty
slack_setup = required − arrival
            = T + (T_capture_path − T_launch_path) − Tco − Tdata − Tsu − uncertainty
            = T + skew − Tco − Tdata − Tsu − uncertainty
```

其中 `T = T_capture − T_launch`（同域就是时钟周期），`skew = T_capture_path − T_launch_path`。

### hold

```
slack_hold = Tco + Tdata − Th − skew − uncertainty
```

注意 **hold 与周期 T 无关**——所以"降频"救不了 hold 违例。

## 1.3 一个手算例子（本仓库第 1 课）

第 1 课的 LED 流水灯，WNS = 16.907 ns，报告里的路径：

```
周期 T            = 20.000 ns
Data Path Delay   = 3.049 ns
Clock Uncertainty = 0.035 ns
Clock Path Skew   = -0.041 ns
```

代入：

```
slack = 20.000 − 3.049 − 0.035 − 0.041 ≈ 16.875
```

报告写 16.907，差 0.03 ns 来自 CPPR（公共路径悲观度去除）等修正项——**手算能对上量级就够了**，工程上看报告。

## 1.4 CPPR 与 OCV

- **OCV（On-Chip Variation）**：同一根走线在不同工艺角下延迟不同，工具按"最悲观"组合算（发射慢、捕获快）；
- **CPPR（Common Path Pessimism Removal）**：发射和捕获时钟在分叉前走的是同一段路径，这段的悲观被**加回**一点。
- 报告里会有 `Clock Pessimism Removal = -0.449ns` 这样的行，**负值是正常的**（表示从悲观里扣回来）。

## 1.5 四个数字的含义

| 指标 | 含义 | 何时看 |
| --- | --- | --- |
| **WNS** | 最差 setup slack | 第一眼 |
| **TNS** | 所有 setup 违例路径的 slack 之和（负） | 看违例是否集中 |
| **WHS** | 最差 hold slack | 第二眼 |
| **THS** | hold 违例总和 | 少量违例通常是工具没修完 |

补充：
- `Failing Endpoints`：违例的端点数。**WNS 为正但端点数不为 0** 是不可能的（WNS 是取最差）；
- `WPWS`：脉冲宽度（时钟高/低电平太窄）。

## 1.6 速查：slack 为负时先看什么

| 现象 | 可能原因 | 下一步 |
| --- | --- | --- |
| `Logic Levels` > 10 | 组合逻辑太深 | 插流水线 |
| `Data Path Delay` 里 route 占 > 70% | 布局远/扇出大 | 改代码结构、加 `max_fanout` |
| `Clock Path Skew` 很大 | 时钟树/时钟选择 | 检查时钟约束与 BUFG |
| 只有某几条路径负 | 跨域未声明、伪路径 | 检查 `clock_groups` / `false_path` |

## 练习

1. 用第 1 课的报告，手算 WNS，并与报告值比较（差多少？为什么？）；
2. 找出报告里 `Clock Pessimism Removal` 那一行，解释它为什么是负的；
3. 如果周期从 20 ns 改成 10 ns，其余不变，WNS 会变成多少？

<details><summary>答案</summary>

1. 手算 16.875 vs 报告 16.907，差 0.032 ns（CPPR 与 uncertainty 的取整）；
2. CPPR 是把"公共路径被算了两遍悲观"的部分扣回来，所以是减少悲观、在公式里表现为负值；
3. 20 → 10，slack 减少 10 ns：16.907 − 10 = 6.907 ns（假设路径延迟不变）。
</details>
