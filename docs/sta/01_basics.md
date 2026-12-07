# 第 1 章 · 基础概念

> 本章目标：**能从一份 `timing.rpt` 里手算出 slack**。
> 所有数字都来自 `lessons/01_led_flow/timing.rpt`，可对照原文。

---

## 1.1 触发器为什么需要"建立"和"保持"

本节用到两个符号：

- `Tsu`：**建立时间**，数据要在时钟沿**之前**稳定的时长（7 系列典型 0.02~0.5 ns）；
- `Th`：**保持时间**，数据要在时钟沿**之后**继续稳定的时长（典型 0.01~0.3 ns）。

```
        ┌── Tsu ──┬── Th ──┐
数据 ────┐        │        ┌────────
         └────────┼────────┘
                  ▲
              时钟沿在这里
```

- 违反 `Tsu` → **setup 违例**：数据来晚了（路径太慢 / 时钟太快）；
- 违反 `Th` → **hold 违例**：新数据来早了（路径太快 / 偏斜不利）。

**关键区别**：setup 与时钟周期有关（降频可救）；**hold 与周期无关**（降频救不了）。

---

## 1.2 一条路径的完整时间账

本节用到（后面公式里第一次出现的符号都在括号里解释，不再单独列表）：

```
                 SCD                Tco    Tcomb+Troute
T_launch ──► [时钟网络] ──► [FF1/C] ──► [Q] ──► [组合+布线] ──► [FF2/D]
                                                                  ▲
                 DCD                     Tsu                       │
T_capture ──► [时钟网络] ──► [FF2/C] ◄────┴───────────────────────┘
```

| 符号 | 在图上是什么 |
| --- | --- |
| `T_launch` | 发射沿：数据从源触发器出发的那个时钟沿 |
| `T_capture` | 捕获沿：数据被目的触发器采样的那个时钟沿（同域时 `T_capture − T_launch = T`） |
| `SCD` | 源时钟延迟：时钟源到**发射**触发器 C 脚的延迟 |
| `DCD` | 目的时钟延迟：时钟源到**捕获**触发器 C 脚的延迟 |
| `Tco` | 时钟到输出：触发器从时钟沿到 Q 端稳定的时间 |
| `Tcomb + Troute` | 组合逻辑延迟 + 布线延迟 |

### setup：数据要"赶在沿之前"

```
arrival  （到达时间）= T_launch  + SCD + Tco + Tcomb + Troute
required （要求时间）= T_capture + DCD − Tsu − Tu + CPR
slack    （余量）    = required − arrival
```

再引入两个量：

- `Tu`：**时钟不确定度**（抖动 + 相位误差，典型 0.03~0.3 ns）；
- `CPR`：**公共路径悲观度去除**（发射/捕获时钟在分叉前走同一段路，这段被算了两遍悲观，这里**加回**）。

把 `Tskew = DCD − SCD + CPR` 代入，得到常见形式：

```
slack = T + Tskew − Tu − Tsu − Tdata        （Tdata = Tco + Tcomb + Troute，Vivado 口径）
```

### hold：数据要"待到沿之后"

```
arrival   = T_launch  + SCD + Tco + Tcomb + Troute
required  = T_capture + DCD + Th − Tu + CPR
slack     = arrival − required
          = Tco + Tcomb + Troute − Th − Tskew − Tu    （没有 T）
```

> **方向记忆**：捕获时钟**晚到**（`DCD` 大）→ setup 更松、hold 更紧。
> 所以 setup 里是 `+Tskew`，hold 里是 `−Tskew`。

---

## 1.3 实测：把第 1 课的报告拆开算

报告摘要（原文），字段含义就在旁边：

```
Slack (MET) : 16.907ns        ← 余量，正数=通过
Source:      cnt_reg[23]/C    ← 起点：发射触发器的时钟脚
Destination: cnt_reg[19]/D    ← 终点：捕获触发器的数据脚
Requirement: 20.000ns         ← 时钟周期（同一时钟域）
Data Path Delay: 3.049ns      ← Tco + 组合 + 布线（logic 0.800 + route 2.249）
Logic Levels: 3 (LUT2=1, LUT6=2)   ← 组合逻辑级数，3 级
Clock Path Skew: -0.041ns     ← Tskew = DCD − SCD + CPR
  Destination Clock Delay (DCD): 4.425ns
  Source Clock Delay      (SCD): 4.691ns
  Clock Pessimism Removal (CPR): 0.225ns
Clock Uncertainty: 0.035ns    ← Tu
```

路径表末尾给出两个锚点，**slack 就是两者之差**：

```
required time  24.647
arrival  time   7.740
slack          16.907   ← 24.647 − 7.740
```

**验证 1：arrival 怎么拼出来**

```
SCD 4.691 + Tco 0.348 + 逻辑 0.452 + 布线 2.249 = 7.740
                └────── 0.348+0.452+2.249 = 3.049 = Data Path Delay ──────┘
```

**验证 2：required 怎么拼出来**

```
20.000（捕获沿）+ 4.425（DCD）+ 0.225（CPR）− 0.035（Tu）+ 0.032（FDCE 的 Setup 弧）= 24.647
```

**验证 3：skew 与报告一致**

```
DCD − SCD + CPR = 4.425 − 4.691 + 0.225 = −0.041
```

> **手算建议**：用 `slack = required − arrival` 最稳。报告里各项的符号（尤其 Setup 弧的正负）
> 容易算反；练公式时只做**量级**校验，差 0.03~0.05 ns 属于正常（CPR/取整）。

---

## 1.4 容易算错的地方：`Tdata` 含不含 `Tco`

| 口径 | 构成 | 本报告数值 |
| --- | --- | ---: |
| Vivado 的 `Data Path Delay` | **Tco + 组合 + 布线** | 3.049 |
| 教科书里的 `Tdata` | 组合 + 布线（不含 Tco） | 2.701 |

差 0.348 ns 就是 `Tco`。**看报告用 Vivado 口径，推公式用教科书口径**，别混。

---

## 1.5 四个数字怎么用

- `WNS`：**最差 setup 余量**（全设计最小的 setup slack）——第一眼看它；
- `WHS`：**最差 hold 余量**——第二眼看它（关系上板稳定性）；
- `TNS`：所有 setup 违例 slack 的**总和**——看违例是"一条深"还是"一片浅"；
- `THS`：hold 违例总和。

补充两个：

- `Failing Endpoints`：违例端点数（WNS 为负时必 > 0）；
- `WPWS`：脉冲宽度（时钟高/低电平太窄），由 MMCM 配置或分频产生。

---

## 1.6 从 slack 反推最高频率（Fmax）

```
Fmax ≈ 1 / (T − slack)
```

本路径：`T = 20 ns`、`slack = 16.907 ns` → 路径延迟 ≈ 3.093 ns → **Fmax ≈ 323 MHz**。

反过来：若实测 Fmax 250 MHz（4 ns），而需求只有 50 MHz，说明**这条路径根本不紧**，
真正的瓶颈在别处（例如 MIG 内部 400/800 MHz 的路径）。

> 面试问"你的设计能跑多快"：只报 WNS 不够，要说"关键路径 X ns，对应 Fmax 约 Y MHz"。

---

## 1.7 违例分类与修法对照

| 类型 | 现象 | 修法 |
| --- | --- | --- |
| setup 违例 | `Logic Levels` 大（组合深） | 插流水线、拆逻辑、重定时 |
| setup 违例 | route 占比 > 70%（布线长） | 改结构（复制寄存器、降扇出）、布局约束 |
| hold 违例 | 路径很短、直连 | 插延时单元、调时钟偏斜 |
| 伪 setup 违例 | 只在异步域之间出现 | `set_clock_groups -asynchronous` |
| 伪 setup 违例 | 慢速信号（LED/I2C） | `set_false_path`（必须写明理由） |

---

## 1.8 五个常见误解

| 误解 | 事实 |
| --- | --- |
| "降频能修所有违例" | 只能修 setup，hold 与周期无关 |
| "WNS 正就没问题" | 未约束的路径不统计（第 7 课：112 个寄存器没时钟，WNS 照样正） |
| "slack 就是最高频率" | slack 是**周期余量**，Fmax = 1/(T − slack) |
| "Tdata 越大越糟" | 要跟 T 比：3 ns 路径配 20 ns 周期很宽松 |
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
5. hold 检查的是**同一个时钟沿前后**的稳定窗口，与周期长短无关；降频不会让新数据来得更晚。
</details>
