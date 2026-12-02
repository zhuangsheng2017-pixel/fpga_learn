# 第 1 课 · 1 Hz 流水灯

> 📚 [课程表](../README.md) · [下一课 →](../02_tft_colorbar/README.md)

> 这一课的目的不是"点亮 LED"，而是把**写代码 → 加约束 → 仿真 → 综合 → 出 bit** 这条链
> 走通一遍。**本课的每一个文件都会被逐行拆开讲**——因为后面八课的文件，都是这套写法。

---

## 0. 本课要回答的四个问题

1. 50 MHz 的时钟，怎么变成 **1 秒动一次**？分频系数到底是多少？
2. 为什么用"计数器 + 使能"，而**不是**凭空造一个 1 Hz 时钟？
3. `$clog2(50_000_000)` 为什么是 **26**？25 位、27 位分别会怎样？
4. 仿真里把 `CLK_FREQ` 改成 50，是"作弊"吗？这样的 testbench 能验证什么、不能验证什么？

**先修检查**：

- [ ] `reg` 和 `wire` 的区别；什么时候用 `assign`，什么时候用 `always`
- [ ] 阻塞赋值 `=` 和非阻塞赋值 `<=` 在 `always @(posedge clk)` 里的区别
- [ ] `#20` 这种延时为什么只能写在 testbench 里
- [ ] `parameter` 和 `localparam` 的区别

---

## 1. 文件清单：每个文件负责什么

| 文件 | 行数 | 作用 | 读它的时候重点看 |
| --- | ---: | --- | --- |
| `rtl/led_flow.v` | 34 | **设计本身**：分频 + 移位 | `CNT_MAX` 怎么来、`$clog2`、`{led[2:0], led[3]}` |
| `sim/tb_led_flow.v` | 57 | **验证**：把分频系数缩成 50，检查节拍和 one-hot | 参数覆盖、`always @(led)`、`$timeformat` |
| `constrs/led_flow.xdc` | 23 | **物理约束**：引脚 + 时钟 | `PACKAGE_PIN` / `IOSTANDARD` / `create_clock` |
| `run_sim.tcl` | 31 | 只跑仿真（几十秒） | `source_mgmt_mode`、`-quiet`、`launch_simulation` |
| `run.tcl` | 71 | 仿真 + 综合 + 实现 + 报告 + bit | `proc`、两个工程、进程内 `synth_design` |
| `led_flow.bit` | 3.7 MB | 生成物：码流 | 不用读，下载到板子用 |
| `timing.rpt` / `util.rpt` | 17 / 9 KB | 生成物：时序、资源 | 四个固定表格（见 §5） |

> 一句话记法：**`rtl` 是"做什么"，`sim` 是"怎么证明它对"，`xdc` 是"接到哪个脚"，
> `tcl` 是"让工具按顺序做这些事"。**

---

## 2. 逐文件详解 · `rtl/led_flow.v`（34 行）

### 2.1 全集

```verilog
 1  //=============================================================================
 2  // 第 1 课：1Hz 流水灯
 3  //  - 50 MHz 输入，4 个 LED 每 1 秒循环左移一位
 4  //  - 参数化：改 CLK_FREQ / LED_HZ 即可适配其他板卡与频率
 5  //=============================================================================
 6  module led_flow #(
 7      parameter CLK_FREQ = 50_000_000,   // 板载时钟频率
 8      parameter LED_HZ   = 1             // LED 移动频率
 9  )(
10      input  wire       clk50m,
11      input  wire       reset_n,
12      output reg  [3:0] led
13  );
14
15  // 计数到 CLK_FREQ/LED_HZ 个时钟翻转一次
16  localparam CNT_MAX = CLK_FREQ / LED_HZ;
17  // $clog2 自动算出装得下 CNT_MAX 的最少位宽（50_000_000 → 26 位）
18  localparam CNT_W   = $clog2(CNT_MAX);
19
20  reg [CNT_W-1:0] cnt;
21
22  always @(posedge clk50m or negedge reset_n) begin
23      if (!reset_n) begin
24          cnt <= {CNT_W{1'b0}};
25          led <= 4'b0001;
26      end else if (cnt == CNT_MAX - 1) begin
27          cnt <= {CNT_W{1'b0}};
28          led <= {led[2:0], led[3]};        // 循环左移一位
29      end else begin
30          cnt <= cnt + 1'b1;
31      end
32  end
33
34  endmodule
```
### 2.2 逐段解读

| 行 | 代码 | 作用 | 为什么这么写 |
| ---: | --- | --- | --- |
| 6-9 | `module led_flow #(parameter …)` | 定义模块和两个**可覆盖参数** | 用 `parameter` 而不是写死，是为了让 testbench 能把它改成 50（见 §3） |
| 10-12 | `input wire clk50m / reset_n / output reg [3:0] led` | 端口 | `led` 是 **`reg`**，因为它要在 `always` 里被赋值；输入只能是 `wire` |
| 15-16 | `CNT_MAX = CLK_FREQ / LED_HZ` | 分频系数 | 50 MHz 数 50 000 000 个沿正好 1 秒 |
| 17-18 | `CNT_W = $clog2(CNT_MAX)` | 计数器位宽 | `$clog2` 是**综合期常量函数**，不占硬件 |
| 20 | `reg [CNT_W-1:0] cnt` | 26 位计数器 | 位宽由上面算出来，改参数自动跟着变 |
| 22 | `always @(posedge clk50m or negedge reset_n)` | 时序逻辑 + **异步复位** | 复位一按立刻生效，不等时钟 |
| 23-25 | `if (!reset_n) …` | 复位：`cnt=0`、`led=0001` | 有确定的初值，仿真不会从 `x` 开始 |
| 26 | `cnt == CNT_MAX - 1` | 数满一圈 | **为什么减 1**：`cnt` 从 0 数到 `CNT_MAX-1` 正好 `CNT_MAX` 个值 |
| 27-28 | 清零 + 循环左移 | 一秒到点做的事 | `{led[2:0], led[3]}` = 左移一格，最高位绕回最低位 |
| 29-31 | `cnt <= cnt + 1` | 平时只加一 | 这一段是"什么都不发生"的默认路径 |

### 2.3 四个必须想清楚的细节

**① 为什么比较 `CNT_MAX - 1`**

`cnt` 从 0 开始：`0,1,2,…,49_999_999` 一共 **50 000 000 个值**，正好一秒。
如果写成 `cnt == CNT_MAX`，就会变成 50 000 001 个周期，慢 20 ns——小到看不出来，
但这是"差一"的源头，后面第 4 课就真实踩到了（丢帧数从 10 变 9）。

**② `$clog2(50_000_000)` 为什么是 26**

| 表达式 | 值 | 够不够装 49_999_999 |
| --- | --- | --- |
| `2^25` | 33 554 432 | ❌ 不够（最大只能数到 33 554 431） |
| `2^26` | 67 108 864 | ✅ 够 |
| `2^27` | 134 217 728 | 够，但浪费 1 位 |

手写成 `reg [24:0]`（25 位）会怎样？计数器永远数不到 49 999 999，
在 33 554 431 处回绕，**LED 变成每 0.67 秒动一次**——而且**综合不会报任何错**。

**③ 为什么用非阻塞 `<=`**

这段是"寄存器"：每个触发器都该看到**同一时刻的旧值**。
用阻塞 `=` 会让赋值按书写顺序立即生效，仿真和综合可能出现不一致（竞争）。

**④ 异步复位 vs 同步复位**

`or negedge reset_n` 是异步复位：复位信号一走低，寄存器立刻清，不依赖时钟沿。
代价是复位路径上的毛刺会直接干扰触发器，所以真实板子上复位信号要加去抖/同步；
本课只有一个按键，可以忽略。

---

## 3. 逐文件详解 · `sim/tb_led_flow.v`（57 行）

### 3.1 全集

```verilog
 1  //=============================================================================
 2  // 第 1 课 testbench：验证 led_flow 的移位节拍与 one-hot 特性
 3  //  - 真实 50MHz 下 1 秒才移一位，仿真里把分频系数缩成 50，跑起来快
 4  //=============================================================================
 5  `timescale 1ns / 1ps
 6
 7  module tb_led_flow;
 8
 9      localparam CLK_PERIOD = 20;     // 50 MHz
10      localparam CNT_MAX    = 50;     // 仿真专用的分频系数
11
12      reg        clk50m;
13      reg        reset_n;
14      wire [3:0] led;
15
16      integer   errors = 0;
17      integer   shifts = 0;
18      reg [3:0] led_d  = 4'b0000;
19
20      led_flow #(
21          .CLK_FREQ ( CNT_MAX ),
22          .LED_HZ   ( 1       )
23      ) u_dut (
24          .clk50m  ( clk50m  ),
25          .reset_n ( reset_n ),
26          .led     ( led     )
27      );
28
29      always #(CLK_PERIOD/2) clk50m = ~clk50m;
30
31      initial begin
32          $timeformat(-9, 0, " ns", 10);
33          clk50m  = 1'b0;
34          reset_n = 1'b0;
35          #(CLK_PERIOD * 2);
36          reset_n = 1'b1;
37          #(CLK_PERIOD * CNT_MAX * 6 + CLK_PERIOD * 4);
38          $display("---- 结束：共 %0d 次移位，%0d 个错误 ----", shifts, errors);
39          $finish;
40      end
41
42      // 每次 led 变化都打印，并检查是否始终 one-hot
43      always @(led) begin
44          if (reset_n) begin
45              $display("%0t : led = %b", $time, led);
46              if (led !== 4'b0001 && led !== 4'b0010 &&
47                  led !== 4'b0100 && led !== 4'b1000) begin
48                  $display("  ** ERROR: led 不是 one-hot：%b", led);
49                  errors = errors + 1;
50              end
51              if (led !== led_d) shifts = shifts + 1;
52              led_d = led;
53          end
54      end
55
56  endmodule
```

### 3.2 逐段解读

| 行 | 代码 | 作用 | 为什么这么写 |
| ---: | --- | --- | --- |
| 5 | `` `timescale 1ns / 1ps `` | 时间单位 1 ns、精度 1 ps | 没有它 `#20` 的含义不确定 |
| 9-10 | `CLK_PERIOD=20`、`CNT_MAX=50` | 仿真参数 | 50 MHz → 20 ns；分频系数缩成 50 |
| 12-14 | `reg clk50m, reset_n; wire [3:0] led` | 给 DUT 的信号 | testbench 里**驱动**的用 `reg`，**观察**的用 `wire` |
| 16-18 | `errors / shifts / led_d` | 判卷用的计数器和"上一次的值" | `led_d` 用来判断"变了没有" |
| 20-27 | `led_flow #(.CLK_FREQ(CNT_MAX)) u_dut (...)` | 例化，并**覆盖参数** | 这是本课"缩比仿真"的关键一行 |
| 29 | `always #(CLK_PERIOD/2) clk50m = ~clk50m` | 产生 50 MHz 时钟 | 半周期翻转一次 = 周期 20 ns |
| 32 | `$timeformat(-9, 0, " ns", 10)` | 让 `%t` 按 ns 打印 | 参数依次是：单位 10⁻⁹ s、小数 0 位、后缀 " ns"、字段宽 10 |
| 33-36 | 初始化 + 复位 2 拍 | 给 DUT 初值 | 复位至少要保持到时钟跑起来 |
| 37 | `#(20*50*6 + 20*4)` | 等 6 次移位 | 6 个周期 × 50 拍 + 余量 |
| 43 | `always @(led)` | **只在 led 变化时**执行 | 比"每个时钟都看"效率高，也不会刷屏 |
| 44 | `if (reset_n)` | 复位期间不检查 | 复位时 `led` 从 `x` 变 `0001`，不算一次移位 |
| 46-50 | one-hot 检查 | `led` 只能是 4 个值之一 | 用 `!==` 而不是 `!=`：能抓出 `x`/`z` |
| 51-52 | 变一次 +1，记住旧值 | 统计移位次数 | —— |
| 38 | 打印结论 + `$finish` | 收尾 | 没有 `$finish` 仿真会一直跑 |

### 3.3 这个 testbench 的"能"与"不能"

| 验证了 | 没验证 |
| --- | --- |
| 每 `CNT_MAX` 拍移一位 | 真实 **1 秒**（要靠参数算，仿不出来） |
| 4 位始终 one-hot | 引脚分配（要上板） |
| 复位后初值 `0001` | 时序能不能收敛（要看 WNS） |

**所以"仿真通过"≠"板子上对"**。它只证明"逻辑关系对"。

---

## 4. 逐文件详解 · `constrs/led_flow.xdc`（23 行）

```tcl
 1  # 第 1 课约束：ACX720-V3 (xc7a100tfgg484-2)
 2  set_property BITSTREAM.CONFIG.UNUSEDPIN Pullnone [current_design]
 3
 4  # 50MHz 系统时钟
 5  set_property PACKAGE_PIN Y18 [get_ports clk50m]
 6  set_property IOSTANDARD LVCMOS33 [get_ports clk50m]
 7
 8  # 复位按键 S4（低有效）
 9  set_property PACKAGE_PIN B21 [get_ports reset_n]
10  set_property IOSTANDARD LVCMOS33 [get_ports reset_n]
11
12  # 4 个 LED
13  set_property PACKAGE_PIN M22 [get_ports {led[0]}]
14  set_property PACKAGE_PIN N22 [get_ports {led[1]}]
15  set_property PACKAGE_PIN L21 [get_ports {led[2]}]
16  set_property PACKAGE_PIN K21 [get_ports {led[3]}]
17  set_property IOSTANDARD LVCMOS33 [get_ports {led[*]}]
18
19  #-----------------------------------------------------------------------------
20  # 时序约束：告诉工具 clk50m 是 20ns 周期的时钟
21  # 没有这一行，所有时序路径都是"未约束"，WNS 无从谈起
22  #-----------------------------------------------------------------------------
23  create_clock -period 20.000 -name sys_clk [get_ports clk50m]
```

| 行 | 作用 | 说明 |
| ---: | --- | --- |
| 2 | 未用引脚不驱动 | 板子上没接的脚保持高阻，避免和外部电路打架 |
| 5-6 | 时钟脚 + 电平标准 | `PACKAGE_PIN` 是**物理引脚**，`IOSTANDARD` 是 bank 电压对应的电平标准（3.3 V） |
| 9-10 | 复位脚 | 低有效，接 S4 |
| 13-17 | 4 个 LED | 每个脚一行 `PACKAGE_PIN`；`IOSTANDARD` 可以用通配 `{led[*]}` 一次写完 |
| 23 | **时钟约束** | `-period 20` = 50 MHz；`-name sys_clk` 给时钟起名，报告里就看这个名字 |

**为什么没有 `create_clock` 就没法看时序**：Vivado 必须知道"时钟多快"，才能算出
"数据要在多少 ns 内到达"。没有约束的路径一律报 unconstrained，`WNS` 也就无从谈起。

> 注意 `-name sys_clk` 和端口名 `clk50m` 不一样是允许的：端口是硬件名，时钟名是
> 时序分析里的标签。第 2 课会遇到"两个时钟同名冲突"的坑，到时就知道名字的分量。

---

## 5. 逐文件详解 · `run_sim.tcl`（31 行）

```tcl
12  set here [file normalize [file dirname [info script]]]
13  set part "xc7a100tfgg484-2"
15  create_project led_flow_sim [file join $here prj sim] -part $part -force
16  set_property target_language Verilog [current_project]
18  add_files -norecurse -fileset sources_1 [list [file join $here rtl led_flow.v]]
19  add_files -norecurse -fileset sim_1     [list [file join $here sim tb_led_flow.v]]
21  set_property source_mgmt_mode None [current_project]
22  set_property -quiet top led_flow    [get_filesets sources_1]
23  set_property -quiet top tb_led_flow [get_filesets sim_1]
24  update_compile_order -quiet -fileset sources_1
25  update_compile_order -quiet -fileset sim_1
27  launch_simulation -mode behavioral
28  run all
29  close_sim
30  close_project
```

| 行 | 作用 | 为什么这么写 |
| ---: | --- | --- |
| 12 | 取脚本所在目录 | 用 `[info script]` 而不是写死路径，**在任何机器上都能跑** |
| 15 | 建工程 | `prj/sim` 是构建目录，随时可删 |
| 18-19 | 加 RTL / TB | `-norecurse`：只加列出的文件，不递归扫目录 |
| 21 | 切到**手动层次** | `add_files` 会把模式改回自动，所以必须在这之后设 |
| 22-23 | 指定顶层 | 加 `-quiet` 压掉 batch 模式的假警告（见 §8 坑 1） |
| 24-25 | 更新编译顺序 | 让工具认识文件之间的例化关系 |
| 27 | 启动仿真 | 内部走三步：`compile`（xvlog）→ `elaborate`（xelab）→ `simulate`（xsim） |
| 28 | 跑到底 | `run all` = 一直跑到 `$finish` |
| 29-30 | 收尾 | 关仿真、关工程，避免下次占用 |

---

## 6. 逐文件详解 · `run.tcl`（71 行）

### 6.1 结构

```
17-22   路径与文件清单
25-28   proc new_project   把"建工程"这三行封装起来
30-36   proc add_sources   加文件 + 切手动层次
39-49   阶段 1：仿真工程（带 TB）
52-71   阶段 2：实现工程（只装 RTL + 约束）→ 综合 → 实现 → 报告 → bit
```

### 6.2 关键行

| 行 | 代码 | 说明 |
| ---: | --- | --- |
| 25-28 | `proc new_project {name dir part} {…}` | Tcl 的过程（相当于函数）。**注意：proc 里的变量默认看不到外面** |
| 40 | `new_project led_flow_sim …` | 第一个工程：仿真用（有 TB） |
| 53 | `new_project led_flow_impl …` | 第二个工程：实现用（**没有 TB**），层次更干净 |
| 58 | `synth_design -top led_flow -part $part` | **进程内综合**，不用 `launch_runs` |
| 59-61 | `opt/place/route_design` | 优化 → 布局 → 布线，一步一步来 |
| 63 | `report_timing_summary -file timing.rpt` | 生成时序报告（§7 教你怎么读） |
| 64 | `report_utilization -file util.rpt` | 生成资源报告 |
| 65 | `write_bitstream -force led_flow.bit` | 出码流，`-force` 覆盖旧文件 |
| 67-68 | `get_timing_paths …` 取 `SLACK` | 直接从工具里把 WNS/WHS 抓出来打印，不用去翻报告 |

**为什么不用 `launch_runs`**：batch 模式下的 run manager 会派生 helper 子进程，
在某些受限环境里会出问题。进程内 `synth_design / opt / place / route` 结果完全等价
（同样出 dcp、bit、报告），但更稳、日志更直观。

**为什么要两个工程**：仿真工程需要 testbench，实现工程不需要——混在一起会多出
一堆无用的编译单元，层次也不清爽。

### 6.3 这个脚本里的"坑"（真实踩过）

```tcl
proc add_sources {rtl_files tb_files xdc_files} {
    …
}
```

第一版 `run.tcl` 的 proc 里直接用了外层的 `$here`，结果**综合、实现、布线全部成功之后**，
崩在一句 `can't read "here": no such variable`——前面十几分钟白跑。
修法是 proc 里加 `global here`，或者像现在这样**通过参数传进去**（更干净）。

---

## 7. 产物怎么读

### 7.1 `led_flow.bit`（3.7 MB）

7 系列 FPGA 的码流是**定长**的：不管设计多小，一个 xc7a100t 的 bit 大约 3.6~3.7 MB
（带文件头、配置帧、CRC）。所以"设计简单 → bit 变小"是不成立的。

### 7.2 `timing.rpt`：只看四个地方

| 段 | 看什么 |
| --- | --- |
| `Clock Summary` | 时钟名、周期、频率（本课应看到 `sys_clk 20.000 ns`） |
| `Intra Clock Table` | 每个时钟域的 **WNS / WHS**、失败端点数（本课 0 失败） |
| `Max Delay Paths` | 最慢那条路：起点、终点、数据路径延迟、逻辑级数 |
| `check_timing` | `no_clock`、`unconstrained_internal_endpoints` 是不是 0 |

本课的实测：`WNS=16.907`、`WHS=0.275`，路径是 `cnt_reg[23] → cnt_reg[19]`，
数据路径 3.049 ns（3 级 LUT 的进位链）。

### 7.3 `util.rpt`：只看第一张表

```
Slice LUTs        22
Slice Registers   30
```

22 个 LUT 里大部分是 26 位比较器拆出来的；30 个触发器 = 26 位 cnt + 4 位 led。

---

## 8. 踩过的坑

**坑 1：batch 模式下的 `Could not find a top module`**

```
CRITICAL WARNING: [filemgmt 20-730] Could not find a top module in the fileset sources_1.
```

batch 模式下 Vivado 不会自动更新源码层次，`update_compile_order` 时就会刷这条。
它**不影响结果**（我们后面显式给了 `synth_design -top`），所以脚本里用 `-quiet` 压掉。

**坑 2：proc 里的变量作用域**（见 §6.3）。

**坑 3：一次"综合必崩"的假警报**

某个版本里 `synth_design` 在 `done synthesizing module` 处退出，错误码 `0xC0000374`
（堆损坏），换器件、换路径、换 Vivado 版本（2025.2）都一样。同一天重跑却**无法复现**，
最终判定是本机环境问题（当时怀疑安全软件注入）。

> 教训：**"换一个环境/重开一次工具"永远应该排在你怀疑自己代码之前。**

---

## 9. 动手实验

### 实验 1：把 `LED_HZ` 改成 4

改 `rtl/led_flow.v:8`，**先预测**再跑：

| 场景 | `CNT_MAX` | `CNT_W` | 移位周期 |
| --- | --- | --- | --- |
| 板子（`CLK_FREQ=50_000_000`） | 12 500 000 | 24 | 0.25 s |
| 仿真（`CLK_FREQ=50`） | **12**（整数除法！不是 12.5） | 4 | 240 ns |

`CLK_FREQ / LED_HZ` 是**整数除法**：50/4 = 12，所以仿真里实际是"每 12 拍移一位"。
真实参数 50_000_000/4 刚好整除；但如果你写 `LED_HZ = 3`，50_000_000/3 = 16 666 666，
实际频率是 3.0000006 Hz——**参数里藏着的取整误差，只有算过才知道**。

### 实验 2：故意把位宽写窄

把 `localparam CNT_W = $clog2(CNT_MAX);` 改成 `localparam CNT_W = 25;`。
仿真（`CLK_FREQ=50`）看不出问题；把 `CLK_FREQ` 改回 50_000_000 再综合，
`led` 周期会变成 0.67 s——**综合器不会报错，只有仿真/上板能发现**。

### 实验 3：去掉异步复位

把 `always @(posedge clk50m or negedge reset_n)` 改成 `always @(posedge clk50m)`，
删掉复位分支。仿真里 `led` 会从 `xxxx` 开始，要等第一次移位才确定。
**这解释了为什么"复位"不是可选项。**

### 实验 4：读一遍自己的报告

打开 `timing.rpt`，找到 `Max Delay Paths`，回答三个问题：
起点终点是谁？数据路径延迟多少 ns？逻辑几级？——再去对比第 2 课的 30 ns 域，
体会一下"同一个工具、不同的时钟，结论完全不同"。

---

## 10. 自测题

1. `CNT_MAX` 为什么是 50 000 000 而不是 49 999 999？两者的差别在哪一拍？
   *提示：数 0 到 49 999 999 一共几个数。*
2. `$clog2(50_000_000)` 为什么是 26？如果写成 25 位，LED 多久动一次？
3. 为什么仿真要把 `CLK_FREQ` 从 5000_0000 改成 50？不改会怎样（跑多久、看到几次移位）？
4. testbench 里为什么用 `always @(led)` 而不是 `always @(posedge clk)`？
5. `create_clock -period 20` 和 50 MHz 是什么关系？如果写成 `-period 10`，WNS 会怎么变？
6. `run.tcl` 里为什么要建**两个**工程？合成一个会有什么问题？

---

## 11. 复盘

1. **分频的本质是"数数 + 到点干活"**，不是"造一个新时钟"。用门电路造时钟会带来
   时钟树、跨时钟域、时序约束一连串麻烦，能不用就不用。
2. **位宽要算不要猜**。`$clog2` 是工具，不是装饰。
3. **仿真通过 ≠ 上板正确**：仿真验"逻辑关系"，WNS 验"物理实现"，上板验"引脚和电平"。
4. **每个文件只干一件事**：`rtl` 设计、`sim` 验证、`xdc` 接脚、`tcl` 编排。
   看懂这四类文件的分工，后面八课的结构就都能一眼看穿。
5. **一次崩溃不代表代码有问题**。先把"环境"这条变量排除掉，再怀疑自己。
