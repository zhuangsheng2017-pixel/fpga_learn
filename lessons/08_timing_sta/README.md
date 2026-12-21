# 第 8 课 · 时序约束与静态时序分析（STA）

> 📚 [← 上一课](../07_top_integrate/README.md) · [课程表](../README.md) · [下一课 →](../09_async_fifo/README.md)

> 第 7 课的工程一开始只写了一条 `create_clock`，结果 `check_timing` 报出
> **112 个寄存器没有时钟**——而 `WNS` 报告依然写着"0 违例"。
> 这一课就讲清楚：**约束到底在约束什么，以及怎么从报告里定位问题。**

---

**怎么跑**：本课没有 `run_sim.tcl`（它是"读报告 + 改约束"的课）。手工三步：

1. 把 `hw/constrs/timing.xdc` 里 `pclk` 的 `-period 20.000` 改成 `4.000`；
2. 跑第 7 课：`cd lessons\07_top_integrate` → `vivado -mode batch -source run.tcl`；
3. 打开 `lessons\07_top_integrate\timing.rpt`，找 `pclk` 那一行（应变成负值），
   再把它改回 `20.000` 并重跑一次，确认 WNS 恢复。

> 为什么要手动：`run.tcl` 只有第一次跑（IP 的 dcp 还不存在）才会执行 `synth_ip`，
> 之后复用 dcp。**改约束不影响这个流程**，但改完记得改回去。
## 0. 本课要回答的五个问题

1. `create_clock -period 20` 这一行，Vivado 拿它去算什么？
2. 为什么"没约束"比"违例"更危险？
3. `set_input_delay` / `set_output_delay` 里的数字，到底是谁的延迟？
4. 转发时钟（TFT_clk 那种）为什么能用"同频虚拟时钟"代替？
5. 拿到一份 `timing.rpt`，**按什么顺序看**？

**先修检查**：

- [ ] 知道触发器的建立（setup）/保持（hold）时间
- [ ] 第 1 课的"WNS 16.9 ns"是怎么读出来的
- [ ] 第 7 课的工程能跑（`lessons/07_top_integrate/run.tcl`）

---

## 1. slack 公式：所有 STA 问题的起点

```
setup: slack = T + Clock Path Skew − Data Path Delay − Tsu − Clock Uncertainty
hold : slack = Data Path Delay − Th − Clock Path Skew − Clock Uncertainty
```

这里的 `Clock Path Skew` 直接用报告里的值（已含 CPR）；`Tsu`/`Th` 对应报告末尾 `Setup_...`/`Hold_...` 检查行的带符号增量。

`slack > 0` 才算过。看一条真实路径（第 1 课的 LED 工程）：

```
Requirement      : 20.000 ns       ← 时钟周期
Data Path Delay  : 3.049 ns        ← 组合逻辑 + 布线（已含 C→Q）
Clock Uncertainty: 0.035 ns        ← 抖动
Clock Path Skew  : -0.041 ns       ← 两个触发器时钟到达时间的差（已含 CPR）
Setup_fdce_C_D   : +0.032 ns       ← 报告末尾的 setup 检查项
Slack            : 16.907 ns       ≈ 20 − 3.049 − 0.035 + (−0.041) + 0.032
```

**关键理解**：slack 是"还剩多少时间"，不是"跑得多快"。
20 ns 的周期跑 3 ns 的路径，剩下 17 ns 不代表设计好，只代表**周期太松**。

---

## 2. 为什么"没约束"比"违例"更危险

Vivado 只分析**被约束的路径**。没约束的路径不会出现在 WNS 里：

```
约束前：  check_timing → 112 个寄存器没有时钟（camera_pclk 域）
          WNS 报告     → 0.982 ns，0 违例        ← 假象！
约束后：  check_timing → 关键项 0（时钟输出等有理由的保留项除外）
          WNS 报告     → 0.982 ns（MIG 域），pclk 域 14.380 ns
```

所以**看时序报告的第一眼应该是 `check_timing`，不是 WNS**：

| 检查项 | 含义 |
| --- | --- |
| `no_clock` | 有寄存器没有时钟 → 整个域没人管 |
| `unconstrained_internal_endpoints` | 有路径没约束 |
| `no_input_delay` / `no_output_delay` | 端口没约束 → 与外部器件的接口没验 |
| `multiple_clock` | 一个寄存器被多个时钟驱动 → 多半是 CDC 没处理好 |

---

## 3. 输入/输出延时：数字是谁的

`set_input_delay` 描述的是**芯片外部**的延迟：

```
  摄像头 ──[走线 + 输出缓冲]──► FPGA 引脚 ──► 内部触发器
                  └── 这一段就是 input delay ──┘
```

- `-max`：外部最慢的情况（数据来得晚）→ 影响 **setup**
- `-min`：外部最快的情况（数据来得早）→ 影响 **hold**

```tcl
set_input_delay -clock pclk -max 2.000 [get_ports {camera_data[*] camera_href camera_vsync}]
set_input_delay -clock pclk -min 0.500 [get_ports {camera_data[*] camera_href camera_vsync}]
```

**2 ns 从哪来**：摄像头和 FPGA 之间走线约 5~10 cm，加上摄像头输出缓冲，
量级是 1~2 ns。**这是个估计值**——真实值要用示波器测，或者用 IBIS 做板级仿真。
具体测量和仿真流程见 [03_io.md §3.9](../../docs/sta/03_io.md)。
写注释比写精确数字更重要。

输出延时同理，描述的是"数据离开 FPGA 后到被采样"的时间：

```tcl
set_output_delay -clock virt_tft -max 5.000 [get_ports {TFT_rgb[*] TFT_hs TFT_vs TFT_de}]
```

---

## 4. 转发时钟：为什么能用"同频虚拟时钟"

TFT_clk 是把 `clk_out4`（33.33 MHz）直接送到管脚，屏在**它的上升沿**采样 RGB。
这属于**源同步（source-synchronous）**接口：时钟和数据一起过去。

Vivado 里比较省事的建模方式是**虚拟时钟**：

```tcl
create_clock -period 30.000 -name virt_tft            ;# 没有绑定端口 = 虚拟时钟
set_output_delay -clock virt_tft -max 5.000 [get_ports {TFT_rgb[*]}]
```

它表达的是：相对于 `virt_tft` 的采样沿，FPGA 输出端要留出 5 ns 的外部 setup 预算（屏的 Tsu + 板级数据-时钟走线差），不是“数据在时钟沿之后 5 ns 内到达”。
更严格的做法是用 `create_generated_clock` 把 TFT_clk 定义成"从 clk_out4 转发出去的时钟"，
但对这种慢速并口，虚拟时钟已经够用，而且不依赖 IP 内部引脚路径（转发频率变了要同步改周期）；真实是否满足仍要按板级参数校准。

> 面试里如果被问"转发时钟怎么约束"，先答**源同步 + output delay**，
> 再提虚拟时钟/generated clock 两种建模方式，最后补一句"实际还要看屏的 datasheet 给建立保持时间"。

---

## 5. 怎么定位一个违例（排查顺序）

假设 `report_timing_summary` 报 `WNS = -0.8 ns`：

1. **看是哪个时钟域**：`Intra Clock Table` 里找负的那一行。
   同一个设计里"pclk 有 14 ns 余量、MIG 域 -0.8 ns"完全正常。
2. **看路径**：`report_timing -max_paths 10`，看起点/终点的**逻辑层级**和 `Logic Levels`。
   - `Logic Levels` 很大（>10）→ 组合逻辑太深，**插流水线**；
   - `Logic Levels` 很小但 `Data Path Delay` 大 → **布线太长**，看布局/扇出。
3. **看是不是"假违例"**：
   - 跨异步域没声明 `set_clock_groups` → 工具拿两个不相关时钟硬算；
   - 慢速信号（LED、I2C）没加 `set_false_path`；
   - 多周期路径（比如每 4 拍才采一次）没加 `set_multicycle_path`。
4. **改法优先级**：改约束（如果确实是假违例）→ 改代码（流水线/重定时）→ 改实现
   （`place_design -directive`、`phys_opt_design`）。

---

## 6. 实测：把 pclk 一路收到违例

把 `hw/constrs/timing.xdc` 里 `pclk` 的周期从 20 ns 依次收紧，重跑第 7 课的工程：

| pclk 周期 | pclk 域 WNS | 状态 | 说明 |
| ---: | ---: | --- | --- |
| 20 ns（50 MHz，正常） | **+14.380 ns** | MET | 余量巨大 |
| 5 ns（200 MHz） | **+0.507 ns** | MET | 居然还活着 |
| 4 ns（250 MHz） | **−0.481 ns** | **VIOLATED** | 6 个端点违例，TNS −1.646 ns |

### 违例报告长什么样

```
Slack (VIOLATED) :        -0.481ns  (required time - arrival time)
Source:                 camera_href
(input port clocked by pclk {rise@0.000ns fall@2.000ns period=4.000ns})
Destination:            DVP_Capture/r_Href_reg/D
Requirement:            4.000ns
Data Path Delay:        7.319ns  (logic 1.457ns, route 5.862ns)
Input Delay:            2.000ns
Clock Path Skew:        4.912ns  (DCD 4.912ns)
```

### 怎么读这条路径

1. **Requirement 只有 4 ns**，而 **Data Path Delay 已经 7.319 ns**，其中
   **5.862 ns 是布线**（`Logic Levels = 1`，只有一个 IBUF！）。
2. **Input Delay 2 ns** 也吃掉了半个周期。
3. **Clock Path Skew 4.912 ns**：捕获时钟比参考时钟晚到（正 skew）。按 setup 公式，正 skew 其实会**增大**可用窗口、帮助 setup；真正把 slack 拉负的是 Input Delay 2 ns + 内部数据路径 7.319 ns（其中路由 5.862 ns）已经超过 4 ns 周期。

**结论**：这条违例不是"逻辑写得太复杂"，而是**这个接口在 250 MHz 下物理上不可行**
（板级走线 + IBUF 延迟 + 时钟树延迟就超过了 4 ns）。正确的做法不是去优化
`DVP_Capture`，而是承认"OV5640 的 PCLK 最高也就 100 MHz 量级，20 ns 的约束是合理的"。

> 这就是 STA 的价值：它能把"我不确定能不能跑这么快"变成
> "在多少 ns 下会挂、挂在哪条路上、被什么吃掉"。

---

## 7. 动手实验

### 实验 1：把 pclk 收到 4 ns，读一份"违例报告"

改 `hw/constrs/timing.xdc` 的 `pclk` 周期为 `4.000`，跑第 7 课的 `run.tcl`。

**要看的四样东西**：
1. `Intra Clock Table` 里 `pclk` 那行的 WNS 变成负数；
2. `Max Delay Paths` 里 `Data Path Delay` 和 `Logic Levels`；
3. `TNS`（总违例时间）和 `Failing Endpoints`（违例端点数）；
4. 修回 20 ns 之后，确认 WNS 恢复。

### 实验 2：删掉 `set_clock_groups`

把异步时钟组那几行注释掉，重跑。

**预期**：出现大量 `pclk → clk_out*` 的跨域路径，slack 可能为负，也可能"恰好为正"，
但**这些路径本来就是异步的，分析它们没有意义**。这就是为什么 CDC 要显式声明。

### 实验 3：把 `set_false_path` 换成真实的输出延时

把 LED 的 `set_false_path` 去掉，改成 `set_output_delay -clock clk50m -max 2 [get_ports {led[*]}]`。

**预期**：依然通过（1 Hz 的信号，时序毫无压力），但 `check_timing` 里
"无 output delay"的端口数会变化——**约束的完整性是可以量化的**。

---

## 8. 自测题

1. `WNS`、`TNS`、`WHS`、`THS` 分别是什么？哪个和"能不能上板"直接相关？
2. 为什么 `check_timing` 里的 `no_clock` 比 `WNS = -0.1` 更该先处理？
3. `set_input_delay -max` 影响 setup 还是 hold？`-min` 呢？
4. 一条路径 `Logic Levels = 12`、`Data Path Delay = 4 ns`，你会怎么改？
5. 异步时钟域不加 `set_clock_groups`，Vivado 会怎么分析？会误报吗？

---

## 9. 复盘

1. **约束是"设计意图"的数字化**：告诉工具"这个接口要多快、这个域和那个域没关系"。
2. **没约束 ≠ 没问题**，只是没被检查。`check_timing` 是体检报告，`WNS` 是成绩单。
3. **数字要有出处**：2 ns 的输入延时、5 ns 的输出延时都是板级估计，
   写清假设比写精确值更专业。
4. **违例定位有套路**：先分域 → 再看路径 → 再排除假违例 → 最后才改代码/工具。
