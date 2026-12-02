# 第 2 课 · TFT 彩条（先不碰 DDR3）

> 📚 [← 上一课](../01_led_flow/README.md) · [课程表](../README.md) · [下一课 →](../03_camera_i2c/README.md)

> 这一课只解决一件事：**显示器到底要什么样的行场时序，以及怎么证明自己做对了。**
> 摄像头、DDR3 全部拿掉，数据源就是 8 条彩条。

---

## 0. 本课要回答的五个问题

1. 800×480@60 Hz 的 **1056 × 525** 是哪来的？多出来的那部分（消隐）花在哪？
2. `DE` 的窗口为什么是 `[215, 1015)` 和 `[34, 514)`？这两个数怎么推？
3. 为什么数据源要"**比请求晚一拍**"？早一拍或晚一拍会怎样？
4. 怎么证明"画面没偏、颜色没错"？—— 只跑一遍看不出错，要**逐像素**比对。
5. 上板时 33.33 MHz 从哪来？为什么不能直接拿 50 MHz 当像素时钟？

**先修检查**：

- [ ] 会写计数器（第 1 课）
- [ ] 知道 `parameter` / `localparam`
- [ ] 知道 `` `include `` 是"文本拼接"，不是"模块例化"
- [ ] 能看懂 `assign A = B ? C : D` 这种三目运算

---

## 1. 先看时序图：一行和一帧

```
一行 1056 拍：
┌── 128 ──┬─── 88 ───┬───────── 800 ─────────┬── 40 ──┐
│  HS低   │ 后肩     │      有效像素          │ 前肩   │
└─────────┴──────────┴────────────────────────┴────────┘
           ↑ 从 215 开始 DE 有效          ↑ 到 1015 结束

一帧 525 行：
┌─ 2 ─┬── 25 ──┬─ 8 ─┬────── 480 ──────┬─ 8 ─┬── 2 ─┐
│VS低 │后肩    │上边 │    有效行        │下边 │前肩  │
└─────┴────────┴─────┴─────────────────┴─────┴──────┘
           ↑ 从第 34 行开始 DE 有效     ↑ 到第 514 行结束
```

**消隐（porch）不是浪费**：老式 CRT 用它让电子束回扫；现在的 TFT 靠它让源极驱动
有时间换向。没有消隐，屏会花、会抖，甚至不认信号。

像素时钟：`1056 × 525 × 60 ≈ 33.26 MHz`。PLL 给 33.333 MHz，实际刷新
`1056 × 525 × 33.333M⁻¹` ≈ **60.1 Hz**，落在屏的规格内。

---

## 2. 参数从哪来：`disp_parameter_cfg.v`

这是一份**被 `` `include `` 进来的宏文件**，没有 module（所以别把它当独立模块加进去）。

```verilog
// rtl/disp_parameter_cfg.v（HW_TFT50 选中的那组）
`define H_Total_Time    12'd1056
`define H_Sync_Time     12'd128
`define H_Back_Porch    12'd88
`define H_Front_Porch   12'd40
`define V_Total_Time    12'd525
`define V_Sync_Time     12'd2
`define V_Back_Porch    12'd25
`define V_Front_Porch   12'd2
`define V_Top_Border    12'd8
`define V_Bottom_Border 12'd8
```

> ⚠️ 注意这些宏是 **12 位字面量**（`12'd1056`）。表达式里混着它算，结果就是 12 位。
> 第 3 课就踩过这个坑：`800 × 480` 在自决定上下文里被截成 `3072`（384000 mod 4096）。

---

## 3. `disp_driver` 逐段读

### 3.1 两个计数器

```verilog
// rtl/disp_driver.v:83-106
assign hcount_ov = (hcount_r >= `H_Total_Time - 1);   // 一行数满
assign vcount_ov = (vcount_r >= `V_Total_Time - 1);   // 一场数满
```

- `hcount_r` 在 `0 .. 1055` 之间循环，**一个值就是一个像素时钟**；
- `vcount_r` 在 `0 .. 524` 之间循环，**每行加一次**（`else if(hcount_ov)`）。

两者是"嵌套计数器"：行计数器溢出时行号 +1。

### 3.2 DE 窗口：减 1 的由来

```verilog
// rtl/disp_driver.v:73-77
localparam hdat_begin = `H_Sync_Time + `H_Back_Porch + `H_Left_Border - 1'b1;
localparam hdat_end   = `H_Total_Time - `H_Right_Border - `H_Front_Porch - 1'b1;

localparam vdat_begin = `V_Sync_Time + `V_Back_Porch + `V_Top_Border - 1'b1;
localparam vdat_end   = `V_Total_Time - `V_Bottom_Border - `V_Front_Porch - 1'b1;
```

代入 800×480：

```
hdat_begin = 128 + 88 + 0 - 1        = 215
hdat_end   = 1056 - 0 - 40 - 1       = 1015      → 1015 - 215 = 800 像素 ✅
vdat_begin = 2 + 25 + 8 - 1          = 34
vdat_end   = 525 - 8 - 2 - 1         = 514       → 514 - 34 = 480 行 ✅
```

**为什么都减 1？** 因为 `hcount_r` 从 0 开始数，"第 128 个时钟"对应 `hcount_r = 127`。
减 1 之后，`hcount_r >= hdat_begin` 恰好是"第 216 个时钟开始"，对应的正是消隐结束后的
第一个像素。**这种 ±1 的边界是显示驱动最常见的 bug 来源**，本课的 testbench 会一行一行
数拍数来兜底。

### 3.3 为什么 DE 要"打一拍"

```verilog
// rtl/disp_driver.v:108-121
always@(posedge ClkDisp)
  Disp_DE_pre <= (hcount_r >= hdat_begin && hcount_r < hdat_end) &&
                 (vcount_r >= vdat_begin && vcount_r < vdat_end);

always@(posedge ClkDisp) begin
  Disp_HS <= (hcount_r > `H_Sync_Time - 1);
  Disp_VS <= (vcount_r > `V_Sync_Time - 1);
  {Disp_Red,Disp_Green,Disp_Blue} <= (Disp_DE_pre) ? Data : 1'd0;
  Disp_DE <= Disp_DE_pre;
end
```

`Disp_DE` 比 `Disp_DE_pre` 晚一拍，是为了和**数据对齐**：`Disp_Red` 是寄存器输出，
它在 `DE` 有效的**同一拍**采样 `Data`。所以：

```
          n-1        n         n+1
DE_pre     0         1         1
DE         0         0         1        ← 晚一拍
Data       D(p)      D(p+1)    ...
RGB        0         D(p)      D(p+1)   ← 在 DE 有效的那拍采样
```

> 这一步叫"**输出流水对齐**"：显示、ADC、DAC 这类接口，最后一级寄存器几乎总是和
> 使能信号同拍，因为它们要一起送到引脚上。

### 3.4 请求为什么要"提前"

```verilog
// rtl/disp_driver.v:112-114
always@(posedge ClkDisp)
  DataReq <= ((hcount_r >= hdat_begin - AHEAD_CLK_CNT) &&
              (hcount_r <  hdat_end   - AHEAD_CLK_CNT)) && ...;
```

顶层例化时 `.AHEAD_CLK_CNT(1)`。这一句把请求窗口整体**前移 1 个 hcount**。

为什么？因为真实数据来自 `rd_ddr3_fifo`：**`rden` 拉高后，`dout` 下一拍才有效**。
如果请求和 DE 同拍，那么 DE 有效时 FIFO 还在吐上一个数据，整幅画面就会**左移一个像素**
（第一列显示的是上一行最后一个像素）。

`AHEAD_CLK_CNT = 1` 正好抵消 FIFO 的 1 拍读延迟。加上 DE 自身那 1 拍，从波形上看
**请求比 DE 早 2 拍**（第 6 节有实测）。

### 3.5 帧起始 `Disp_Sof`

```verilog
// rtl/disp_driver.v:123-128
always@(posedge ClkDisp) begin
  Disp_VS_dly1 <= Disp_VS;
  Disp_Sof <= (!Disp_VS_dly1 && Disp_VS);   // 检测 VS 的上升沿
end
```

`Sof`（Start of Frame）在 VS 上升沿出一个单拍脉冲。真实设计里它是
`rdfifo_clr`——**每帧开始把读 FIFO 清一次，让读写指针重新对齐**，否则一旦丢一个像素，
错位会永久保留。本课用彩条，`Sof` 只是接出来看看。

---

## 4. 彩条数据源：`colorbar_gen`

```verilog
// rtl/colorbar_gen.v
always @(posedge clk_pix) if (req) x <= (x == WIDTH-1) ? 0 : x + 1;   // 行内列号
always @(posedge clk_pix)              data <= bar_color(x);           // 晚一拍出数
```

两个要点：

1. **`x` 只被 `req` 推进**，因此不依赖 `hcount/vcount`，天然和 DE 对齐；
   每行恰好 800 个请求，`x` 自动在 0..799 里循环。
2. **`data` 是寄存器输出**，比 `req` 晚一拍——这正是 FIFO 的语义，将来换成真 FIFO，
   上层一行都不用改。

`bar_color()` 用**比较链**选条号（`px >= i*100`），避免引入除法器；
64 个 `fff0_...` 之类的十六进制常量一眼能看出是"白黄青绿品红红蓝黑"：

| 条号 | 颜色 | RGB565 |
| --- | --- | --- |
| 0 | 白 | `FFFF` |
| 1 | 黄 | `FFE0` |
| 2 | 青 | `07FF` |
| 3 | 绿 | `07E0` |
| 4 | 品红 | `F81F` |
| 5 | 红 | `F800` |
| 6 | 蓝 | `001F` |
| 7 | 黑 | `0000` |

---

## 5. 仿真：7 条检查，一条比一条狠

| # | 检查 | 它在防什么 |
| --- | --- | --- |
| 1 | 行周期 = 1056 拍 | `H_Total_Time` 写错、计数器溢出点错 |
| 2 | HS 低电平 = 128 拍 | `Disp_HS` 的比较边界差一 |
| 3 | 每行 DE = 800 拍且**只有一段** | DE 窗口算错、或者 DE 断开 |
| 4 | 场周期 = 525 行 | `V_Total_Time`、行计数 |
| 5 | 有效行 = 480，VS 消隐 = 2 行 | 场窗口边界 |
| 6 | 整帧 DE = 384 000，且**每个像素都等于对应彩条颜色** | 数据通路错位（最关键） |
| 7 | DE 无效时 RGB = 0000 | 消隐区漏数据（会看到花边） |

第 6 条是这课的**核心**：它把"时序"和"数据"绑在一起验证。时序对、数据早一拍或晚一拍，
条 1~5 全过，只有第 6 条会炸——因为第 100 列本该是黄色，实际却是白色。

### 5.1 实测：一次行首的 7 拍流水

```
— 第一条有效行开头 7 拍（从上到下是时间先后）：
   x(列号)  req  data   DE   rgb
        0    0   ffff  0   0000
        0    0   ffff  0   0000
        0    0   ffff  0   0000
        0    0   ffff  0   0000
        0    1   ffff  0   0000
        1    1   ffff  0   0000
        2    1   ffff  1   ffff   ← DE 上升的这一拍
```

对着第 3.4 节读这张表：

- **第 5 拍** `req` 拉高（此时 DE 还是 0）；
- **第 6 拍** `x` 变成 1（请求被消化，彩条源开始准备下一个像素），`data` 仍是 `ffff`；
- **第 7 拍** `DE` 拉高，`rgb = ffff`——正好是第 0 列的颜色（白）。

所以波形上：**`req` 比 `DE` 早 2 拍，`data` 比 `req` 晚 1 拍**，两者刚好在 DE 上升时对上。

### 5.2 实测：条与条的边界

```
   第 99 列：rgb = ffff     ← 第 0 条（白）的最后一列
   第 100 列：rgb = ffe0    ← 第 1 条（黄）的第一列
   第 101 列：rgb = ffe0
```

**一列都不差**。如果是"晚一拍"，第 100 列会是 `ffff`；如果是"早一拍"，第 99 列就变黄。
这 3 行输出是本课最有说服力的证据。

---

## 6. 上板：PLL 与那两个坑

### 6.1 为什么必须过 PLL

800×480@60 Hz 要 33.3 MHz，板子只有 50 MHz。直接拿 50 MHz 当像素时钟，刷新率会变成
90 Hz，超出 5 寸屏规格。`tft_top_pll` 用 PLL 的 `clk_out4`（33.333 MHz）。

### 6.2 实测

```
synth_ip（PLL OOC）→ synth_design → opt → place → route   0 error
RESULT WNS=26.242  WHS=0.167
Slice LUTs 96（0.15%）  Slice Registers 59（0.05%）
write_bitstream completed successfully → tft_colorbar.bit（3.8 MB）
```

### 6.3 坑 1：`[Synth 8-439] module 'pll' not found`

`generate_target all` 只生成 IP 的 **RTL**，不生成 OOC 综合后的 `pll.dcp`。
必须再跑一次 `synth_ip`（它虽然报一条 "not supported in project mode" 的
CRITICAL WARNING，但确实把 dcp 做出来了）。少这一步，顶层综合直接报找不到 `pll`。

### 6.4 坑 2：`create_clock` 撞名

PLL IP 自带的 `pll.xdc` 里有一句 `create_clock -period 20.000 [get_ports clk_in1]`，
作用在 PLL 输入脚（也就是顶层 `clk50m` 那根网线上），时钟名就叫 `clk50m`。
顶层如果另起一个名字（`sys_clk`）就会报
`CRITICAL WARNING [Constraints 18-1055] Clock 'sys_clk' completely overrides clock 'clk50m'`。
**用同名**就只剩一条无害的 `already exists, overwriting`。

### 6.5 坑 3：位宽决定资源

`bar_color()` 的入参写成 `input integer px`（32 位），8 个比较器全是 32 位，
实测 **96 LUT**；改成 `input [11:0] px` 只要 **59 LUT**。同样的功能，差 37 个 LUT。
**RTL 里的每个位宽都是真金白银**。

---

## 7. 动手实验

### 实验 1：把 `AHEAD_CLK_CNT` 改成 0

改 `rtl/tft_top.v` 里的 `.AHEAD_CLK_CNT(0)`，跑 `run_sim.tcl`。

**实测结果**（真的跑过）：

```
   第 99 列：rgb = ffff
[1086915 ns] ERROR 像素 100 颜色 ffff, 期望 ffe0
   第 100 列：rgb = ffff
   第 101 列：rgb = ffe0
[1089915 ns] ERROR 像素 200 颜色 ffe0, 期望 07ff
```

读法：第 100 列显示的仍是**第 99 列的白**，说明每个位置都在显示"上一个像素"——
整幅画面**右移一列**，左边丢一列、右边多一列。第 1~5 条检查照样全过（时序没变），
只有第 6 条会炸，报了 6 次之后就不再刷屏了。

把 `AHEAD_CLK_CNT` 改成 2，方向相反：每个位置显示"下一个像素"，画面**左移一列**，
第 99 列就该变黄了。

这个对比能把"为什么请求要提前"钉死在脑子里。

### 实验 2：改 H_Front_Porch

把 `disp_parameter_cfg.v` 里的 `H_Front_Porch` 从 40 改成 20（`H_Total` 也该跟着改成 1036，
否则 DE 会超出总行宽）。**预期**：testbench 仍然全部通过——因为它读的是同一份宏。

这就是"参数化"的价值：**改一个数，仿真和硬件一起变，不用改两处**。
（反例：如果 tb 里把 1056 写死，这里就会误报。）

### 实验 3：换成 4.3 寸屏（480×272）

三处要改：

1. `disp_parameter_cfg.v`：把 `` `define HW_TFT50 `` 注释掉，打开 `` `define HW_TFT43 ``；
2. `tft_top_pll.v`：像素时钟从 `clk_out4`（33 MHz）换成 `clk_out5`（9 MHz）；
3. `colorbar_gen` 的 `WIDTH` 改成 480（`BAR_CNT` 还是 8，每根 60 像素）。

**预期**：仿真通过，`Init` 里 `H_Total=525`、`V_Total=286`；刷新率 9 MHz/(525×286)≈60 Hz。

---

## 8. 自测题

1. `hdat_begin` 为什么有个 `-1`？如果去掉，DE 会早一拍还是晚一拍？
   *提示：`hcount_r` 从 0 开始，第 1 个像素对应 `hcount_r = ?`*
2. 1056 − 800 = 256 这 256 拍花在哪三处？为什么 HS 要放在行首而不是行尾？
3. `AHEAD_CLK_CNT = 1` 时，请求比 DE 早几拍？为什么不是早 1 拍？
   *提示：DE 本身比 `DE_pre` 晚了几拍？*
4. 为什么"DE 无效时 RGB 必须是 0"？如果漏一个像素会看到什么现象？
5. 如果 `H_Total_Time` 写成 1055（少 1），第 1 条检查会报什么？屏上会怎样？

---

## 9. 复盘

1. **时序参数永远成对出现**：总长 / 有效长度 / 前后肩，三者必须自洽
   （`H_Sync + H_Back + 有效 + H_Front = H_Total`）。改一个就要重算全部。
2. **DE 是"数据有效"的唯一标准**：屏只认 DE，不认你"觉得"数据到了没有。
3. **数据通路的对齐要用"边界"来验**：整幅图看颜色是看不出 1 个像素错位的，
   只有第 99/100 列这种**跳变点**才能暴露它。
4. **参数化不是为了好看**，是为了让"仿真"和"硬件"共用同一份数字。
