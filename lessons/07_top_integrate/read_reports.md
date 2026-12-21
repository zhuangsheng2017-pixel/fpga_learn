# 读结果：第 7 课的 bit、时序报告、资源报告怎么看

> 综合实现跑完之后，目录里会多出三样东西：`ov5640_ddr3_tft.bit`（3.65 MB）、
> `timing.rpt`（562 KB）、`util.rpt`（12 KB）。**会读它们，比会跑它们更值钱**——
> 面试官问"你这个设计时序怎么样"，你要能当场指出"哪条路径、多少余量、瓶颈在哪"。

---

## 0. 先建立"看什么"的顺序

```
1) timing.rpt 的 Design Timing Summary   ← 只看 5 个数字
2) check_timing                          ← 有没有"没人管"的路径（比 WNS 更重要）
3) Intra Clock Table                     ← 哪个时钟域最紧
4) Max Delay Paths                       ← 最差的那条路长什么样
5) util.rpt 的第一张表                    ← 资源用了多少
6) 需要时再看 .bit / DRC 消息
```

---

## 1. Design Timing Summary：五个数字

```
WNS(ns)   TNS(ns)   Failing Endpoints   WHS(ns)   THS(ns)
0.982     0.000     0                   0.057     0.000
```

| 名字 | 含义 | 本工程 | 怎么判断 |
| --- | --- | ---: | --- |
| **WNS** | 最差 setup 余量 | +0.982 ns | 必须 ≥ 0；越大越宽松 |
| **TNS** | 所有违例路径的欠账总和 | 0 | 只要 WNS ≥ 0，TNS 必然是 0 |
| **Failing Endpoints** | 违例端点数 | 0 | 非 0 就要去修 |
| **WHS** | 最差 hold 余量 | +0.057 ns | 也 ≥ 0；hold 违例通常由工具自动修 |
| **THS** | hold 欠账总和 | 0 | —— |

> **WNS 0.982 ns 不是"设计很紧"，而是"MIG 内部最紧"。** 你自己的 RTL 余量大得多（见 §3）。

---

## 2. Clock Summary：26 个时钟，数据通路要认识 5 个

MIG 会带进来一堆内部时钟（`freq_refclk` 800 MHz、`iserdes_clk` 400 MHz…），
第一次看会被吓到。**先找你自己约束过的那几个**：

| 时钟 | 周期 | 频率 | 谁在用 |
| --- | ---: | ---: | --- |
| `clk50m` | 20 ns | 50 MHz | 板载晶振（PLL 输入） |
| `clk_out1_pll` | 20 ns | 50 MHz | 初始化逻辑（`camera_init`、I2C） |
| `clk_out2_pll` | 5 ns | 200 MHz | MIG 输入 |
| `clk_out4_pll` | 30 ns | 33.33 MHz | TFT 像素时钟 |
| `pclk` | 20 ns | 50 MHz（**假设值**） | 摄像头 DVP 输入 |

其余 21 个里：18 个是 MIG/PHY 内部派生（400 / 800 MHz 等，**由 IP 自己约束**），另外是 `clk_out3_pll`（只做 XCLK 输出）、`clkfbout_pll`（PLL 反馈）和 `virt_tft`（TFT 输出的虚拟参考，不驱动寄存器）。所以“数据通路要认识 5 个”和“总数 26”并不矛盾。

---

## 3. Intra Clock Table：哪个域最紧

| 时钟 | WNS | 端点数 | 说明 |
| --- | ---: | ---: | --- |
| `clk_out1_pll` | **+15.580 ns** | 210 | 初始化逻辑，很松 |
| `clk_out4_pll` | **+25.802 ns** | 189 | TFT 输出，更松 |
| `pclk` | **+14.380 ns** | 216 | 摄像头采集，松 |
| `clk_out2_pll` | +2.499 ns | 126 | MIG 200 MHz 入口 |
| `mem_refclk` | +1.412 ns | 1 | MIG 内部 400 MHz |
| `oserdes_clk` | +1.195 ns | 4 | MIG 输出串行器 |
| `iserdes_clk` | +1.029 ns | 16 | MIG 输入串行器 |
| `freq_refclk` | **WPWS +0.001 ns** | 8 | 800 MHz；该行没有 setup/hold 端点，这个数是脉冲宽度余量 |

**怎么读**：WNS/WHS 与 WPWS 是不同检查，别把脉冲宽度的 1 ps 当成 setup 余量。这里的 WNS 最差是 0.982 ns（MIG 内部）；`freq_refclk` 的 +0.001 ns 是 WPWS。先看 WNS/WHS 有没有负数，再看谁最接近 0。

---

## 4. Max Delay Paths：那条 0.982 ns 的路

```
Slack (MET) :             0.982ns  (required time - arrival time)
Source:      ddr3_ctrl_2port/u_mig_7series_0/.../plle2_i/CLKOUT2
             (clock source 'sync_pulse'  {rise@1.094ns fall@3.594ns period=40.000ns})
Destination: .../ddr_phy_4lanes_0.u_ddr_phy_4lanes/phy_control_i/SYNCIN
             (rising edge-triggered cell PHY_CONTROL clocked by mem_refclk {period=2.500ns})
Requirement      : 1.406ns      (mem_refclk 上升沿 5.000 − sync_pulse 下降沿 3.594)
Data Path Delay  : 0.528ns      (logic 0.000ns, route 0.528ns)
Logic Levels     : 0
Clock Path Skew  : 0.501ns
Clock Uncertainty: 0.215ns      (sqrt(0.071^2 + 0.177^2)/2 + 0.120 ≈ 0.215)
```

### 逐项解读

| 项 | 值 | 含义 |
| --- | --- | --- |
| Requirement | 1.406 ns | sync_pulse（40 ns）下降沿到 mem_refclk（2.5 ns）上升沿的沿差，不是 400 MHz 周期 |
| Data Path | 0.528 ns | **纯布线**（logic 0 级）——中间没有任何逻辑 |
| Logic Levels | 0 | 就是一根线，说明这是**时钟/同步路径**，不是数据计算 |
| Skew | 0.501 ns | 两个时钟源的到达差，占了 1.406 的三分之一 |
| Slack | 0.982 | 1.406 − 0.528 + 0.501 − 0.215 + (−0.182) = 0.982 ✓（−0.182 是报告里的 setup 检查项 `Setup_phy_control_MEMREFCLK_SYNCIN`） |

**这条路径在 MIG 内部**（`plle2_i/CLKOUT2 → PHY_CONTROL.SYNCIN`），
是 DDR3 PHY 的同步脉冲跨到 400 MHz 域，**你的 RTL 一行都没参与**。

> 面试可以这样讲："我的顶层 WNS 是 0.98 ns，但它出现在 MIG 内部的 sync_pulse→mem_refclk
> 路径上；我自己写的三个域分别是 15.6 / 14.4 / 25.8 ns。所以这个数字说明的是
> 'MIG 在 200 MHz 下能收敛'，不是我逻辑写得好。"

---

## 5. check_timing：比 WNS 更该先看

| 检查项 | 补约束前 | 补约束后 |
| --- | ---: | ---: |
| 没有时钟的寄存器 | **112** | 0 |
| 没 input delay 的输入端口 | 11 | 0 |
| 没 output delay 的输出端口 | 24 | 1（`TFT_clk`，时钟输出不需要） |
| 未约束的内部端点 | —— | 0 |

**为什么先看它**：WNS 只统计"已约束"的路径。112 个寄存器没时钟的时候，
报告照样写"0 违例"——**这是一种假通过**。

---

## 6. util.rpt：资源用在哪了

| 资源 | 用量 | 占比 | 主要消耗者 |
| --- | ---: | ---: | --- |
| Slice LUTs | 6538 | 10.31% | 控制逻辑 + MIG |
| Slice Registers | 5645 | 4.45% | 同上 |
| Block RAM Tile | 4.5 | 3.33% | 两个 FIFO（16↔128）+ MIG 内部 |
| DSPs | 0 | 0% | 本设计没有乘加 |
| Bonded IOB | 90 | 31.58% | 摄像头 18 + TFT 21 + DDR3 51 |

**怎么读**：先看有没有"超过 80%"的资源（那是布局的雷），再看 DSP/BRAM 是不是 0
（说明逻辑没被推断成硬核，可能是写法问题）。

> 90 个 IO 里 DDR3 占了一大半（DQ 16 + DQS 4 + 地址/命令 20+），
> 这就是为什么"引脚分配"在 DDR3 工程里要格外小心。

---

## 7. .bit：3.65 MB 里是什么

```
文件头（前 13 字节）：00 09 0F F0 0F F0 0F F0 0F F0 00 00 01
大小：3,825,900 字节 = 3.65 MB
```

- 前 13 字节是 7 系列的**同步字**（`0xAA995566` 之前的那串 `0F F0`），
  后面跟 `0x61`（'a'）等配置命令；
- 大小**几乎固定**：xc7a100t 的配置帧数量是定死的，设计再小也不会小多少
  （第 1 课那个流水灯的 bit 也是 3.65 MB）；
- 判断"码流有没有生成成功"不要看大小，看日志里的
  `write_bitstream completed successfully` 和 DRC 有没有 Error。

---

## 8. 消息等级：先看 ERROR，再看 CRITICAL WARNING

| 等级 | 意思 | 本工程 |
| --- | --- | --- |
| `ERROR` | 流程中断 | 0 |
| `CRITICAL WARNING` | 可能影响功能/时序，要看 | 0（补约束前有 `synth_ip` 那条） |
| `WARNING` | 通常是"我提醒你一下" | 47 条（CFGBVS、未用引脚、MIG OOC 的 DONT_TOUCH 等） |
| `INFO` | 过程信息 | 忽略 |

> 47 条 warning 里最值得看的是 **CFGBVS-1**（配置 bank 电压没声明）——
> 它不影响本工程（板子已经固定 3.3 V），但正式项目应该在 XDC 里写
> `set_property CFGBVS VCCO` / `CONFIG_VOLTAGE 3.3`。

---

## 9. 练习：打开报告找答案

**练习 1**：`timing.rpt` 里 `freq_refclk` 那行的 +0.001 ns 是 WNS 吗？它是什么检查？
<details><summary>答案</summary>不是 WNS。该行没有 setup/hold 端点，+0.001 ns 是 8 个端点的 **WPWS（脉冲宽度余量）**。800 MHz 周期只有 1.25 ns，接近最小脉宽限制，属于 IP 内部特性。</details>

**练习 2**：`pclk` 域有多少个时序端点？WNS 多少？
<details><summary>答案</summary>216 个端点，WNS 14.380 ns。</details>

**练习 3**：`util.rpt` 里 Block RAM 用了几个？为什么是 4.5 而不是整数？
<details><summary>答案</summary>4.5 个 tile。0.5 表示用了半个（RAMB18 而非 RAMB36），
两个异步 FIFO 的位宽转换各占一部分。</details>

**练习 4**：`ov5640_ddr3_tft.bit` 的前 4 个字节是什么？
<details><summary>答案</summary>`00 09 0F F0`，7 系列 bit 文件的同步头。</details>

**练习 5**：如果 WNS 变成 −0.3 ns，你会按什么顺序排查？
<details><summary>答案</summary>① 看是哪条时钟域（Intra Clock Table）；② 看路径的
Logic Levels 和 Data Path Delay；③ 排除假违例（异步域没声明 clock_groups、
慢速信号没 false_path）；④ 改代码（流水线）或改实现（phys_opt）。</details>

---

## 10. 一句话总结

> **WNS 是"成绩单"，check_timing 是"体检报告"。**
> 先确认"每个人都被考了"，再看"最高分是多少"。
