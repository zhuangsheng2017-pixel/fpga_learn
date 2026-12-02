# 第 3 课 · 摄像头 SCCB(I²C) 初始化

> 📚 [← 上一课](../02_tft_colorbar/README.md) · [课程表](../README.md) · [下一课 →](../04_dvp_capture/README.md)

> 这一课的目标不是"跑通"，而是**能对着波形讲清楚每一拍在干什么**，
> 并且能在没有摄像头的情况下证明 252 笔寄存器一笔不差。

---

## 0. 本课要回答的四个问题

1. 摄像头为什么"插上不出图"？上电后它到底缺了什么？
2. 一张 252 条的寄存器表，是怎么一步一步变成 SCL/SDAT 两根线上的波形的？
3. 标称 400 kHz 的 SCL，为什么实测是 403 kHz？这个数怎么算？
4. 写完软复位（`0x3008 = 0x82`）为什么要停 5 ms？这个等待在代码里长什么样？

**先修检查**（答不上来就先回第 1、2 课）：

- [ ] `always @(posedge clk)` 里用非阻塞赋值，为什么能描述"寄存器"？
- [ ] 一个 50 MHz 时钟、要产生 2.56 µs 的方波，分频系数怎么算？
- [ ] `inout` 端口在代码里怎么写？`z` 和 `0/1` 有什么区别？
- [ ] testbench 里可以自己写 `initial` 和 `always`，为什么 RTL 里不能这么干？

---

## 1. 上电之后发生了什么（时间轴）

OV5640 上电时内部是一片空白：时钟源、PLL、输出格式、分辨率、镜像、曝光……
全都要通过 **SCCB（和 I²C 兼容的两线总线）** 一条条写寄存器才能配起来。
配好之后它才开始往 DVP 口上吐 `pclk/href/vsync/data[7:0]`。

```
t=0        复位释放                      ← Rst_n 拉高
 │
 │  21.01 ms  什么也不做，干等            ← delay_cnt 数到 21'h100800
 │             （摄像头内部上电稳定 + 1 ms 复位保持）
 ├──► 21.01 ms  第 1 笔：0x3103 = 0x11    ← ROM[0]
 │              第 2 笔：0x3008 = 0x82    ← ROM[1]，软件复位
 │
 │  5.24 ms   再等（软复位后芯片要重新初始化）← i2c_dly_cnt_max = 32'h40000
 ├──► 26.26 ms  第 3 笔开始 …… 一直写到 ROM[251]
 │
 │  23.8 ms  252 笔 × 94.6 µs
 ▼
 50.09 ms  Init_Done 拉高                  ← cnt == lut_size
```

**这张时间轴的每一段，都能在代码里找到对应的一行**（见第 5 节表格）。

---

## 2. 三个模块的分工：各管一层抽象

| 模块 | 抽象层级 | 它只做一件事 | 输入 | 输出 |
| --- | --- | --- | --- | --- |
| `camera_init` | 事务级 | 按顺序把 252 条表项**逐条**交给下层 | ROM 表 | `wrreg_req` 脉冲、`addr/wrdata` |
| `i2c_control` | 字节级 | 一笔寄存器写 = **4 个字节**，管 START/STOP/ACK | `wrreg_req`、addr、data | `Cmd`、`Tx_DATA`、`Go` |
| `i2c_bit_shift` | 位级 | 一个字节 = **8 bit + 1 应答位**，管 SCL 的四相节拍 | `Cmd`、`Tx_DATA`、`Go` | `i2c_sclk`、`i2c_sdat` |

```
camera_init             "第 17 条：地址 0x3A13，数据 0x43，发出去"
  └─ i2c_control        "这笔要发 4 个字节：78, 3A, 13, 43；第 0 个带 START，第 3 个带 STOP"
       └─ i2c_bit_shift "78 = 0111_1000，我一位一位往 SCL 上打，每位后面等应答"
```

**为什么要分三层？** 因为三件事的变化频率完全不同：

- 换摄像头（OV5640 → OV7725）：只改 `camera_init`（换 ROM、换 `addr_mode`）；
- 换总线协议细节（比如加"读寄存器"）：只改 `i2c_control`；
- 换 SCL 频率：只改 `i2c_bit_shift` 的一个 parameter。

---

## 3. 位级：`i2c_bit_shift` 怎么把一个字节"抖"出去

### 3.1 SCL 到底多快

```verilog
// rtl/i2c_bit_shift.v:39
localparam SCL_CNT_M = SYS_CLOCK/SCL_CLOCK/4 - 1;
```

代入 `SYS_CLOCK = 50_000_000`、`SCL_CLOCK = 400_000`：

```
50_000_000 / 400_000 = 125        （整数，刚好）
125 / 4 = 31                      （一个 SCL 周期分成 4 个相位）
31 - 1 = 30                        （计数器从 0 数到 30，共 31 拍）
```

所以：

| 量 | 计算 | 结果 |
| --- | --- | --- |
| 一个相位 | 31 拍 × 20 ns | **620 ns** |
| 一个 SCL 周期 | 4 个相位 | **2480 ns** |
| SCL 频率 | 1 / 2480 ns | **403.2 kHz** |
| 一个数据位 | 1 个 SCL 周期 | 2480 ns |
| 一个字节（8 bit + 1 ACK） | 9 × 2480 ns | 22.32 µs |

> **为什么不是精确的 400 kHz？** 因为 50 MHz 除以 400 kHz 是 125，125 再除以 4 是 31.25，
> 只能取 31。真想要 400.0 kHz，得让 PLL 出一个能被 400 kHz 整除的时钟（比如 40 MHz），
> 或者用小数分频。**这是所有"整数分频"电路的通病，不是 bug。**

### 3.2 一位数据的四相

`WR_DATA` 状态下，32 个相位正好是 8 位 × 4 相（`cnt` 从 0 数到 31）：

```
cnt%4 = 0          1          2          3
      ┌──改数据──┐  ┌─SCL↑──┐  ┌─保持──┐  ┌─SCL↓──┐
SCL   ────────────┐          ┌──────────┐          ┌──
                  └──────────┘          └──────────┘
SDAT  ──┬─────────────────────────────────────────────
        └ 数据在相位 0 改好（SCL 低），相位 1 上升沿被从机采样
          SCL 高电平持续 2 个相位（1、2），给从机留够采样时间
```

对应代码（`rtl/i2c_bit_shift.v:147` 起）：

```verilog
case(cnt)
  0,4,8,12,16,20,24,28: begin i2c_sdat_o <= Tx_DATA[7-cnt[4:2]]; ... end  // 相位 0：放数据
  1,5,9,13,17,21,25,29: begin i2c_sclk <= 1; end                          // 相位 1：SCL 上升
  2,6,10,14,18,22,26,30: begin i2c_sclk <= 1; end                         // 相位 2：保持高
  3,7,11,15,19,23,27,31: begin i2c_sclk <= 0; end                         // 相位 3：SCL 下降
endcase
```

`Tx_DATA[7-cnt[4:2]]` 这一句值得多看两眼：`cnt[4:2]` 就是 `cnt/4`，即"第几位"；
`7 - 位号` 刚好把 `Tx_DATA[7]`（MSB）先发出去——**I²C 是高位先发**。

### 3.3 状态机

| 状态 | 干什么 | 出口条件 |
| --- | --- | --- |
| `IDLE` | 等 `Go`，按 `Cmd` 决定下一站 | `Go` 且带 `STA` → `GEN_STA`；带 `WR` → `WR_DATA`；带 `RD` → `RD_DATA` |
| `GEN_STA` | 4 个相位造 START：SCL 高电平期间把 SDAT 拉低 | `cnt==3`，且带 `WR/RD` → 数据态 |
| `WR_DATA` | 32 个相位 = 8 bit × 4 相，每相按上表动一下 | `cnt==31` → `CHECK_ACK` |
| `CHECK_ACK` | 4 个相位：释放 SDAT、抬 SCL、**第 2 相采样应答**、拉低 | `cnt==3`：带 `STO` → `GEN_STO`；否则 → `IDLE` 且 `Trans_Done=1` |
| `GEN_STO` | 4 个相位：拉低 SDAT → 抬 SCL → 放开 SDAT（SCL 高时上升） | `cnt==3` → `IDLE` 且 `Trans_Done=1` |
| `RD_DATA` | 读方向：每相在 SCL 高电平中间移位采样 | `cnt==31` → `GEN_ACK` |
| `GEN_ACK` | 读完一个字节后，主机发 ACK/NACK | `cnt==3` → `GEN_STO` 或 `IDLE` |

> 本课 `camera_init` 只**写**不读，所以 `RD_DATA` / `GEN_ACK` 这两条路一次都没走到。
> 想让它们跑起来，做第 8 节的实验 3。

### 3.4 三态：`inout` 到底怎么写的

```verilog
// rtl/i2c_bit_shift.v:68
assign i2c_sdat = (!i2c_sdat_o) && i2c_sdat_oe ? 1'b0 : 1'bz;
```

拆开看就是"两个条件同时满足才拉低"：

| `i2c_sdat_o` | `i2c_sdat_oe` | 总线 | 什么场景 |
| --- | --- | --- | --- |
| 1 | x | `z`（放开） | 发"1"、或者准备读 |
| 0 | 1 | `0`（拉低） | 发"0"、发 ACK |
| 0 | 0 | `z`（放开） | 检测应答位时，必须放开让从机说话 |

**为什么发"1"不是输出高电平？** 因为 I²C 是**开漏**总线：所有设备只会"拉低"或"放开"，
高电平靠板上的上拉电阻。要是两边都推挽输出，一个发 1 一个发 0 就直接短路了。

---

## 4. 字节级：`i2c_control` 怎么把一笔写拆成 4 个字节

### 4.1 位级模块只会"发一个字节"，所以这里要数数

`i2c_control` 的核心就是**"发第几个字节"这个计数器 `cnt`**：

| 状态 | 干什么 | 细节 |
| --- | --- | --- |
| `IDLE` | 等 `wrreg_req` / `rdreg_req` | 同时把 `RW_Done`、`ack`、`dly_cnt` 清零 |
| `WR_REG` | 按 `cnt` 发**一个**字节 | `cnt=0` 带 `STA`；`cnt=3` 带 `STO` |
| `WAIT_WR_DONE` | 等这个字节发完，`cnt` 自增 | 累加 `ack`，决定下面发第几个字节 |
| `WR_REG_DONE` | 过渡一拍 | 转 `WAIT_DLY` |
| `WAIT_DLY` | 数 `dly_cnt_max` 个时钟 | 数完 → `RW_Done=1` → `IDLE` |
| `RD_REG` / `WAIT_RD_DONE` / `RD_REG_DONE` | 读方向的 5 个字节 | 本课没用到 |

### 4.2 4 个字节是怎么排的

```verilog
// rtl/i2c_control.v:122（WR_REG 状态）
case(cnt)
  0: write_byte(WR | STA, device_id);          // 0x78  + START
  1: write_byte(WR, reg_addr[15:8]);           // 地址高字节
  2: write_byte(WR, reg_addr[7:0]);            // 地址低字节
  3: write_byte(WR | STO, wrdata);             // 数据  + STOP
endcase
```

于是总线上长这样（`device_id = 0x78`，`addr = 0x3103`，`data = 0x11`）：

```
START → 78 → 31 → 03 → 11 → STOP
        ↑    ↑    ↑    ↑
       每发完一个字节，从机都要在第 9 个 SCL 周期把 SDAT 拉低（ACK）
```

### 4.3 一个容易看漏的细节：OV7725 为什么少一个字节

```verilog
// rtl/i2c_control.v:51
assign reg_addr = addr_mode ? addr : {addr[7:0], addr[15:8]};
```

```verilog
// rtl/i2c_control.v:139（WAIT_WR_DONE，cnt==1 的出口）
if(addr_mode) cnt <= 2;   // 5640：16 位地址，继续发地址低字节
else          cnt <= 3;   // 7725：8 位地址，跳过低字节，直接发数据
```

`sensor` 不同，寄存器地址宽度不同：

- **OV5640**：16 位地址 → 4 个字节 `[78][addr_hi][addr_lo][data]`；
- **OV7725**：8 位地址 → 3 个字节 `[42][addr][data]`，而且人家给的表里地址放在高字节，
  所以要 `{addr[7:0], addr[15:8]}` 把字节序掰过来。

这就是为什么 `camera_init` 里 OV7725 分支的 `addr = lut[15:8]`、`addr_mode = 0`。

### 4.4 应答位是怎么攒起来的

```verilog
// rtl/i2c_control.v:135
ack <= ack | ack_o;
```

`ack_o` 是位级模块在第 9 个 SCL 高电平采到的 SDAT：**0 = 从机应答了，1 = 没应答**。
用"或"累积，是"只要有一个字节没被应答就记住"。

`camera_init` 靠这个判断要不要重试：

```verilog
// rtl/camera_init.v:173
if(RW_Done && (!ack))  cnt <= cnt + 1'b1;   // 全部应答 → 写下一笔
```

**如果从机不应答，`cnt` 永远不动，主设备就一直重写同一条寄存器**——
这不是死锁，是"重试"，但没有退避，所以现象是"总线一直在跑，`Init_Done` 永远不来"。
（第 7 节有实测。）

### 4.5 `WAIT_DLY`：那个 5 ms 从哪来

```verilog
// rtl/i2c_control.v:213
WAIT_DLY:
  if(dly_cnt <= dly_cnt_max) begin dly_cnt <= dly_cnt + 1; state <= WAIT_DLY; end
  else begin dly_cnt <= 0; RW_Done <= 1'b1; state <= IDLE; end
```

`dly_cnt_max` 是**上层**给的（`camera_init` 的 `i2c_dly_cnt_max`），
所以"哪一笔之后要停多久"这个策略留在事务层，字节层只负责数数——这是分层的好处。

---

## 5. 事务级：`camera_init` 的三个 always

### 5.1 上电延时

```verilog
// rtl/camera_init.v:153
else if (delay_cnt == 21'h100800)  delay_cnt <= 21'h100800;   // 数到了就卡住
...
// rtl/camera_init.v:159
assign Go = (delay_cnt == 21'h1007ff) ? 1'b1 : 1'b0;          // 差一拍时给一个脉冲
```

`21'h100800 = 1_050_624`，× 20 ns = **21.0125 ms**。

注释里说得很清楚：本来是"上电 1.0034 ms + 再等 20 ms"，但为了少几个比较器，
直接凑成 `21'h100800`。**这是典型的"用可读性换资源"**，代价是这 12 µs 只能靠注释解释。

`Go` 用 `21'h1007ff`（比终值少 1）来产生**单拍脉冲**，同时 `delay_cnt` 在到终点时
停止计数——两个比较器、一个脉冲、一个自锁，一行干三件事。

### 5.2 寄存器序号 `cnt`

```verilog
// rtl/camera_init.v:172
else if(cnt < lut_size) begin
  if(RW_Done && (!ack))  cnt <= cnt + 1'b1;   // 只有"发完且被应答"才 +1
  else                   cnt <= cnt;
end
else cnt <= 0;                                 // 全部写完，回到 0
```

`lut_size` 在 `camera_init.v:69` 是 252（OV5640 + RGB）。

### 5.3 请求握手（state 0/1/2）

| 状态 | 动作 | 下一状态 |
| --- | --- | --- |
| 0 | 等 `Go` | `Go` → 1 |
| 1 | `wrreg_req <= 1`（单拍），顺便按 `cnt` 决定 `dly_cnt_max` | → 2 |
| 2 | `wrreg_req <= 0`，等 `RW_Done` | `RW_Done` → 1（写下一笔） |

关键在第 1 个状态里这两行：

```verilog
// rtl/camera_init.v:208-211
if(cnt == 1) i2c_dly_cnt_max <= 32'h40000;   // 写完第 2 条（软复位）之后等 5 ms
else         i2c_dly_cnt_max <= 32'd0;
```

`32'h40000 = 262_144`，× 20 ns = **5.24288 ms**，满足 OV5640 数据手册"软复位后
至少 5 ms"的要求。

### 5.4 完成标志

```verilog
// rtl/camera_init.v:187
else if(cnt == lut_size) Init_Done <= 1;
```

注意 `cnt` 只在"发完且被应答"时自增，所以 `Init_Done` 的含义是
**"252 条全部写出去并且全部被应答"**，不是"发完了"。

---

## 6. 把时间常数一次算清楚

| 量 | 代码位置 | 计算 | 结果 |
| --- | --- | --- | --- |
| SCL 相位 | `i2c_bit_shift.v:39` | 125/4 → 31 拍 | 620 ns |
| SCL 周期 | —— | 4 相位 | 2480 ns（403.2 kHz） |
| 一个字节 | `WR_DATA` 32 相 + `CHECK_ACK` 4 相 | 9 × 2480 ns | 22.32 µs |
| 一笔写在总线上的突发 | 4 字节 + START + STOP | 实测 START→STOP | 91.9 µs |
| **一笔写的完整周期** | 突发 + STOP 收尾 + 事务握手 | 实测 START→下一个 START | **94.6 µs** |
| 上电延时 | `camera_init.v:153` | `21'h100800` × 20 ns | 21.0125 ms |
| 软复位等待 | `camera_init.v:208-209` | `32'h40000` × 20 ns | 5.2429 ms |
| 整轮 | 21.01 + 5.24 + 252 × 94.6 µs | —— | **50.10 ms**（实测 50.095 ms） |

**为什么"突发 91.9 µs"和"周期 94.6 µs"差 2.7 µs？** 因为 `START→STOP` 的测量点在
STOP 的**第 2 个相位**（SDAT 上升那一刻），后面还有 2 个相位把 STOP 走完，再加上
`Trans_Done` → `WAIT_DLY` → `RW_Done` → 下一笔请求的握手，合计 133 拍 ≈ 2.66 µs。

把 94.6 µs 代进整轮式子：`21.01 + 5.24 + 252 × 0.0946 = 50.10 ms`，
和实测的 **50.0948 ms** 只差 5 µs——**时间账能对上，说明每个状态都没多花时钟**。

---

## 7. 仿真：一个"假 OV5640"的诞生

### 7.1 为什么必须自己写从机模型

真摄像头有 252 条寄存器、还有 5 ms 的等待，仿真里根本没法"盯着看"；
而这次要验证的恰恰是**"每一笔都发对了"**。所以 testbench 里做了一个从机：

1. 在 SCL **上升沿**采样 `sdat`，凑 8 位是一个字节；
2. 第 9 个 SCL 周期把 `sdat` **拉低**（ACK）——不回 ACK，主设备就会无限重试；
3. 按 `[78][addr_hi][addr_lo][data]` 拆包，记录下来；
4. 全部写完后，用**另一份独立的 ROM** 作金标准，逐条比对。

### 7.2 一次事务的逐字节实录（真实仿真输出）

```
[21014610 ns] START
[21037550 ns]   字节0  78 = 01111000  ACK=0     ← 器件地址 0x78 + 写
[21059930 ns]   字节1  31 = 00110001  ACK=0     ← 地址高字节
[21082310 ns]   字节2  03 = 00000011  ACK=0     ← 地址低字节
[21104690 ns]   字节3  11 = 00010001  ACK=0     ← 数据
[21106550 ns] STOP
```

对着看：

- `START` 到第一笔结束 `21106550 - 21014610 = 91 940 ns`，和"约 92 µs"对得上；
- 相邻字节间隔 `22 380 ns`，比 9 位 × 2480 ns = 22 320 ns 多 **60 ns**，
  这 60 ns 就是状态机从 `CHECK_ACK` 回 `WAIT_WR_DONE` 再回 `WR_REG` 的 3 拍开销；
- 4 个字节的 `ACK=0`，说明从机每次都点头了。

### 7.3 全部结果

```
[190 ns] 复位释放；camera_init 会先等约 21 ms 再发第 1 笔写
[50094750 ns] Init_Done 拉高，共收到 252 笔写
SCL 周期 2480 ns ≈ 403 kHz（标称 400 kHz，分频取整所以略高）
总线实录（前 4 笔 + 最后 1 笔）：
  [0] 地址 3103  数据 11
  [1] 地址 3008  数据 82
  [2] 地址 3008  数据 42
  [3] 地址 3103  数据 03
  [251] 地址 4740  数据 20
==== 通过：252 笔寄存器写入、器件地址、软复位延时、SCL 时序全部正确 ====
```

### 7.4 这 6 条检查，每一条都在防什么

| 检查 | 防的是哪种错 |
| --- | --- |
| 笔数 = 252 | ROM 地址位宽不够、`lut_size` 写错、中途卡死 |
| 第 i 笔 == `rom[i]` | 地址/数据接错、字节序反了、漏发或多发 |
| 每笔第 1 字节 = 0x78 | `device_id` 写错（OV7725 是 0x42） |
| 软复位后 5.24 ms | `dly_cnt_max` 没生效、接错寄存器 |
| `Init_Done` 只在最后一笔后 | 状态机提前结束 |
| SCL 周期 2480 ns | 分频系数算错（最常见：少减 1 / 除错） |

第 2 条是最有价值的：它要求**顺序、地址、数据三者同时正确**，
只要任何一个环节错位，从某一条开始就会全线报错。

### 7.5 在 GUI 里怎么看波形

1. `Run Simulation` → 在波形窗口加：`i2c_sclk`、`i2c_sdat`、`i2c_sdat_oe`、
   `i2c_sdat_o`、`u_dut/i2c_control/state`、`u_dut/i2c_control/cnt`；
2. 时间轴先 `Zoom Fit` 看整体（能看到 21 ms 的空白 + 252 个突发的包络），
   再对第 1 笔 `Zoom In`；
3. 重点确认三件事：
   - START 时 **SCL 是高电平**，SDAT 下降；
   - 每个字节第 9 个 SCL 周期 `i2c_sdat_oe=0`（主机放开），SDAT 被从机拉低；
   - STOP 时 SCL 高电平，SDAT 上升。

---

## 8. 上板

### 8.1 架构

```
板载 50 MHz ──► pll ──► clk_out1 = 50 MHz ──► camera_init（SCL 节拍靠它）
                 └───► clk_out3 = 23.81 MHz ──► camera_xclk（OV5640 的心脏）
```

**为什么 XCLK 必须要 PLL**：OV5640 的 SCCB 是从机接口，但它内部的状态机要靠
XCLK 才能跑起来。XCLK 停了，它连"我是 0x78"都不应答。板子上没有 24 MHz 晶振，
只能从 50 MHz 分出来。

### 8.2 实测

```
synth_ip（PLL OOC）→ synth_design → opt → place → route   全部 0 error
RESULT WNS=15.120  WHS=0.138
Slice LUTs 151（0.24%）  Slice Registers 118（0.09%）  Block RAM Tile 0.5（0.37%）
write_bitstream completed successfully → camera_i2c.bit（3.7 MB）
```

- **0.5 个 Block RAM**：252 × 24 bit 的表被推断成 **1 个 RAMB18**，所以 LUT 只有 151 个；
- **PLL 的"24 MHz"实际是 23.81 MHz**（`clk_out3_pll` 周期 42 ns）——PLL 只能整数分频，
  OV5640 的 XCLK 允许 6~27 MHz，没影响，但你要知道它不是标称值。

### 8.3 踩的坑：`[DRC REQP-1712]`

第一版顶层里，`clk50m` 既进 PLL、又直接当时钟去跑 `camera_init`。结果 `opt_design`
在 IBUF 和 PLL 之间塞了一个 BUFG，place 前的 DRC 直接报：

```
ERROR: [DRC REQP-1712] Input clock driver: Unsupported PLLE2_ADV connectivity.
The signal .../CLKIN1 pin ... must be driven by a clock capable IO.
```

改法（也是主工程的写法）：**原始时钟只进 PLL，逻辑全吃 PLL 的输出**。

### 8.4 上板要抓什么

逻辑分析仪（或 ILA）接 `camera_sclk / camera_sdat`：

- 上电后**先看到约 21 ms 的静默**，然后是一串密集的突发；
- 每个突发 = 4 个字节，`START` 处 SCL 高、SDAT 下降；
- `led[1]` 亮 ≈ 初始化完成（约 50 ms 后）；
- 想验证读回，用 I²C 主机读 `0x300A/0x300B`，应为 `0x56 0x40`。

---

## 9. 动手实验（每个 15 分钟内能做完）

### 实验 1：把 SCCB 降到 100 kHz

改 `rtl/i2c_control.v:22` 的默认参数 `SCL_CLOCK = 400_000` → `100_000`
（`camera_init` 例化时没传参，改默认值就生效）。

**先预测再跑**：

| 量 | 预测 | 验证方法 |
| --- | --- | --- |
| `SCL_CNT_M` | 50e6/100e3/4-1 = **124** | 看波形里 SCL 周期 |
| SCL 周期 | 4 × 125 拍 × 20 ns = **10 µs** | 看 tb 打印的 SCL 周期 |
| 整轮耗时 | 21 + 5.24 + 252 × 370 µs ≈ **119 ms** | 看 `Init_Done` 时刻 |

⚠️ testbench 的超时是 200 ms，够用；但如果你再降到 50 kHz 就会超时——
**这时候先改超时，再怀疑设计**，这也是个练习。

### 实验 2：让从机在第 3 笔不回 ACK

把 testbench 里的三态驱动改成"只有前 2 笔应答"：

```verilog
assign i2c_sdat = (pull && n_wr < 2) ? 1'b0 : 1'bz;
```

**预期现象**：`n_wr` 涨到 3 之后不再增加；`cnt` 卡在 2；总线一直重复写
`0x3008 = 0x42`；`Init_Done` 永远不来；200 ms 超时并打印"只收到 N 笔写"。

对照第 4.4 节看代码，确认你能解释**为什么是"一直重写同一条"而不是"停住"**。

### 实验 3：把读路径用起来（`RD_REG` 现在一次都没走到）

写一个小 tb，直接例化 `i2c_control`：

1. `wrreg_req` 发一次，地址 `0x300A`；
2. 等 `RW_Done`；
3. `rdreg_req` 发一次；
4. 从机模型在第 5 个字节回 `0x56`（芯片 ID）；
5. 检查 `rddata == 0x56`。

提示：读事务是 **5 个字节**——`[78][addr_hi][addr_lo]` 之后再来一个
**重复 START + 0x79（读方向）**，然后才是数据。对照 `i2c_control.v:163` 的 `RD_REG`。

---

## 10. 自测题

1. 为什么写完 `0x3008 = 0x82`（软复位）要等 5 ms？这个等待在代码里是哪一行？
   *提示：`i2c_dly_cnt_max` 在哪儿被赋值，`WAIT_DLY` 又在什么状态下才数数。*
2. `SCL_CNT_M` 为什么是 `50e6/400e3/4 - 1` 而不是 `50e6/400e3 - 1`？
   *提示：一个 SCL 周期里有几个相位，每个相位几拍。*
3. 把 `camera_init.v` 里的 `if(RW_Done && (!ack))` 改成 `if(RW_Done)` 会怎样？
   *提示：实验 2 的现象反过来看。*
4. `i2c_sdat` 三态里为什么要 `(!i2c_sdat_o) && i2c_sdat_oe` 两个条件？
   只用一个行不行？
5. `addr_mode = 0` 时，`cnt` 从 1 直接跳到 3，那 `reg_addr[15:8]` 是什么？
   为什么这样刚好能发对 8 位地址？

---

## 11. 复盘

这课真正学到的方法，比"会写 I2C"更值钱：

1. **分层 = 把"变化"隔离开**。换芯片只动一层，另外两层一行不改。
2. **总线上的一切错误，最后都表现为"时间不对"或"顺序不对"**。
   所以验证要盯住"第几个字节、什么时候、什么值"，而不是"仿真通过了"。
3. **没有外设的时候，用模型替代**。一个好的从机模型 = 协议的一半知识。
4. **魔数必须能反推**：`21'h100800`、`32'h40000` 这种数，注释里没写清楚的话，
   三个月后没人知道它是干什么的。
5. **"能跑"和"知道为什么能跑"之间，差着一次逐字节实录。**
