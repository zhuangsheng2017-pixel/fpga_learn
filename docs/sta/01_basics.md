# 第 1 章 · 基础概念

> 本章目标：**能从一份 `timing.rpt` 里手算出 slack**，并知道每个符号代表什么。
> 所有数字都来自 `lessons/01_led_flow/timing.rpt`（可对照原文）。

---

## 1.0 符号表（先认符号，再看公式）

| 符号 | 名称 | 含义 | 单位 | 典型值（7 系列） |
| --- | --- | --- | --- | --- |
| `T` | 时钟周期 | 相邻两个有效沿的间隔 | ns | 20（50 MHz） |
| `T_launch` | 发射沿 | 数据从源触发器出发的那个时钟沿 | ns | 0.000（相对） |
| `T_capture` | 捕获沿 | 数据被目的触发器采样的那个时钟沿 | ns | 20.000 |
| `Tco` | 时钟到输出 | 触发器从时钟沿到 Q 端稳定的时间 | ns | 0.3~0.5 |
| `Tdata` | 数据路径延迟 | Vivado 口径 = Tco + 组合 + 布线（见 §1.4） | ns | 1~10 |
| `Tsu` | 建立时间 | 数据要在捕获沿**之前**稳定的时长 | ns | 0.02~0.5 |
| `Th` | 保持时间 | 数据要在捕获沿**之后**保持的时长 | ns | 0.01~0.3 |
| `SCD` | 源时钟延迟 | 时钟源到**发射**触发器 C 脚的延迟 | ns | 3~5 |
| `DCD` | 目的时钟延迟 | 时钟源到**捕获**触发器 C 脚的延迟 | ns | 3~5 |
| `Tskew` | 时钟偏斜 | `DCD − SCD + CPR`（报告就这么算） | ns | −0.5~+0.5 |
| `CPR` | 公共路径悲观度去除 | 分叉前重复计算的悲观量，**加回** | ns | 0.1~0.5 |
| `Tu` | 时钟不确定度 | 抖动 + 相位误差 | ns | 0.03~0.3 |
| `arrival` | 到达时间 | 数据到达目的端 D 的时刻 | ns | —— |
| `required` | 要求时间 | 数据最晚允许到达的时刻 | ns | —— |
| `slack` | 余量 | setup：`required − arrival`；hold：`arrival − required` | ns | 正数=通过 |
| `WNS` | 最差 setup 余量 | 全设计最小的 setup slack | ns | ≥0 |
| `WHS` | 最差 hold 余量 | 全设计最小的 hold slack | ns | ≥0 |
| `TNS` | setup 欠账总和 | 所有违例路径 slack 之和 | ns | 0 最好 |
| `THS` | hold 欠账总和 | 同上，hold 版 | ns | 0 最好 |

> **口径提醒**：Vivado 的 `Data Path Delay` **包含 Tco**；教科书里的 `Tdata` 通常不含。
> 手算时以自己的报告表为准，别混用（见 §1.4）。

---

## 1.1 触发器为什么需要"建立"和"保持"

触发器采样时，数据必须在时钟沿**前后各稳定一段时间**，否则内部锁存结构会进入不确定状态：

```
        ┌── Tsu ──┬── Th ──┐
数据 ────┐        │        ┌────────
         └────────┼────────┘
                  ▲
              时钟沿在这里
```

- **违反 Tsu** → **setup 违例**：数据来晚了（路径太慢 / 时钟太快）；
- **违反 Th** → **hold 违例**：新数据来早了（路径太快 / 偏斜不利）。

**关键区别**：setup 与周期有关（降频可救），**hold 与周期无关**（降频救不了）。

---

## 1.2 一条路径的完整时间账

```
                 SCD                Tco    Tcomb+Troute
T_launch ──► [时钟网络] ──► [FF1/C] ──► [Q] ──► [组合+布线] ──► [FF2/D]
                                                                  ▲
                 DCD                     Tsu                       │
T_capture ──► [时钟网络] ──► [FF2/C] ◄────┴───────────────────────┘
```

### setup（数据要"赶在沿之前"）

```
arrival  = T_launch  + SCD + Tco + Tcomb + Troute
required = T_capture + DCD − Tsu − Tu + CPR
slack    = required − arrival
         = T + (DCD − SCD) + CPR − Tu − Tsu − Tdata
         = T + Tskew − Tu − Tsu − Tdata            （Tskew = DCD − SCD + CPR）
```

### hold（数据要"待到沿之后"）

```
arrival  = T_launch  + SCD + Tco + Tcomb + Troute
required = T_capture + DCD + Th − Tu + CPR
slack    = arrival − required
         = Tco + Tcomb + Troute − Th − Tskew − Tu   （与 T 无关）
```

> **方向记忆**：捕获时钟**晚到**（DCD 大）→ setup 更松、hold 更紧。
> 所以 setup 公式里是 `+Tskew`，hold 公式里是 `−Tskew`。

---

## 1.3 实测：把第 1 课的报告拆开算

报告摘要（原文）：

```
Slack (MET) : 16.907ns  (required time - arrival time)
Source:      cnt_reg[23]/C
Destination: cnt_reg[19]/D
Requirement: 20.000ns
Data Path Delay: 3.049ns (logic 0.800ns, route 2.249ns)
Logic Levels: 3 (LUT2=1, LUT6=2)
Clock Path Skew: -0.041ns (DCD - SCD + CPR)
  Destination Clock Delay (DCD): 4.425ns
  Source Clock Delay      (SCD): 4.691ns
  Clock Pessimism Removal (CPR): 0.225ns
Clock Uncertainty: 0.035ns
```

路径表给出的两个锚点：

```
required time  24.647
arrival  time   7.740
slack          16.907   ← 24.647 − 7.740
```

**验证 1：arrival**
```
SCD 4.691 + Tco 0.348 + 逻辑 0.452 + 布线 2.249 = 7.740  ✓
（0.348 + 0.452 + 2.249 = 3.049，正是报告里的 Data Path Delay）
```

**验证 2：required**
```
20.000（捕获沿）+ 4.425（DCD）+ 0.225（CPR）− 0.035（Tu）+ 0.032（FDCE 的 Setup 弧）= 24.647  ✓
```

**验证 3：skew**
```
DCD − SCD + CPR = 4.425 − 4.691 + 0.225 = −0.041  ✓
```

> **手算建议**：用 `slack = required − arrival` 最稳。报告里各项的符号（尤其 Setup 弧的
> 正负）容易让人算反；练公式时只做**量级**校验，差 0.03~0.05 ns 属于正常（CPR/取整）。

---

## 1.4 一个容易算错的地方：Tdata 含不含 Tco

| 口径 | 构成 | 本报告数值 |
| --- | --- | ---: |
| Vivado `Data Path Delay` | **Tco + 组合 + 布线** | 3.049 |
| 教科书 `Tdata` | 组合 + 布线（不含 Tco） | 2.701 |

差 0.348 ns 就是 Tco。**看报告用 Vivado 口径，推公式用教科书口径**，两者不要混。

---

## 1.5 四个数字怎么用

| 指标 | 含义 | 什么时候看 |
| --- | --- | --- |
| **WNS** | 最差 setup 余量 | 第一眼 |
| **TNS** | 违例总和 | 看违例是"一条深"还是"一片浅" |
| **WHS** | 最差 hold 余量 | 第二眼（上板稳定性） |
| **THS** | hold 欠账 | 少量违例常是工具没修完 |

补充：

- `Failing Endpoints`：违例端点数（WNS 为负时必 > 0）；
- `WPWS`：脉冲宽度（时钟高/低电平太窄），由 MMCM 配置或分频产生。

---

## 1.6 从 slack 反推最高频率（Fmax）

```
Fmax ≈ 1 / (T − slack)        （setup 口径，忽略 hold 与抖动）
```

本路径：`T=20`、`slack=16.907` → 路径延迟 ≈ 3.093 ns → **Fmax ≈ 323 MHz**。

反过来：若实测 Fmax 250 MHz（4 ns），而需求只有 50 MHz，说明**这条路径根本不紧**——
真正的瓶颈在别处（例如 MIG 内部 400/800 MHz 的路径）。

> 面试问"你的设计能跑多快"：只报 WNS 不够，要说"关键路径 X ns，对应 Fmax 约 Y MHz"。

---

## 1.7 违例分类与修法对照

| 类型 | 现象 | 修法 |
| --- | --- | --- |
| setup 违例 | `Logic Levels` 大 | 插流水线、拆组合、重定时 |
| setup 违例 | route 占比 > 70% | 改结构（复制寄存器、降扇出）、布局约束 |
| hold 违例 | 路径很短、直连 | 插延时单元、调时钟偏斜、别用 `max_delay` 硬压 |
| 伪 setup 违例 | 只在异步域之间出现 | `set_clock_groups -asynchronous` |
| 伪 setup 违例 | 慢速信号（LED/I2C） | `set_false_path`（必须写明理由） |

---

## 1.8 常见误解

| 误解 | 事实 |
| --- | --- |
| "降频能修所有违例" | 只能修 setup，hold 与周期无关 |
| "WNS 正就没问题" | 未约束的路径不统计（第 7 课：112 个寄存器没时钟，WNS 照样正） |
| "slack 就是能跑的最高频率" | slack 是**周期余量**；Fmax = 1/(T − slack) |
| "Tdata 越大越糟" | 要跟 T 比：3 ns / 20 ns 很宽松 |
| "CPR 是误差" | 它是**修正项**：把重复计算的悲观扣回来（所以显示为正） |

---

## 练习

1. 在报告原文里找到 required / arrival / slack 三行，以及 SCD/DCD/CPR 的位置；
2. 若周期改为 10 ns，其余不变，WNS 与 Fmax 各是多少？
3. `Clock Path Skew = −0.041` 对 setup 是**有利**还是**不利**？为什么？
4. 某路径 `Tdata=9.5 ns`、`Tsu=0.1`、`Tu=0.05`、`Tskew=0`，周期 10 ns，slack 是多少？会违例吗？
5. 为什么 hold 违例不能靠降频解决？

<details><summary>答案</summary>

1. 路径表末尾三行（required/arrival/slack）；顶部摘要里是 SCD/DCD/CPR。
2. WNS = 16.907 − 10 = **6.907 ns**；Fmax **不变**（路径本身没变，仍约 323 MHz）。
3. **不利**。DCD < SCD 表示捕获时钟**早到**，留给数据的时间更少；公式里 `+Tskew`（负值）使 slack 变小。
4. slack = 10 + 0 − 0.05 − 0.1 − 9.5 = **0.35 ns**，通过。
5. hold 检查比较的是**同一个时钟沿前后**的稳定窗口，与周期长短无关；降频不会让新数据来得更晚。
</details>
