# 上板调试剧本（板子到货第一天）

> 这份剧本的前提：你已经用 `lessons/07_top_integrate/run.tcl` 生成了
> `ov5640_ddr3_tft.bit`，并且手边有 **逻辑分析仪 / 示波器**（没有的话 ILA 也能顶一半）。
> 目标不是"点亮"，而是**按顺序把每一个环节单独确认一遍**，出问题时能立刻知道停在哪一段。

---

## 0. 上电前（5 分钟，别省）

| 检查 | 为什么 |
| --- | --- |
| 电源档位/ jumper 是不是 3.3 V 逻辑 | IO 全是 LVCMOS33，接错可能烧 |
| TFT 排线方向（第 1 脚） | 反插必坏 |
| 摄像头排线方向 | 同上 |
| 先**不插** TFT 和摄像头，只上电测板子 | 排除外设短路 |
| 下载器（JTAG）能被 Vivado 识别 | `Hardware Manager` 能看到器件 |

---

## 1. 十个检查点

### ① 下载 bit，看 `led[0]`（PLL 锁定）

| 项 | 内容 |
| --- | --- |
| 期望 | 下载完成后 **1 秒内** `led[0]` 常亮 |
| 工具 | 肉眼 / 万用表 |
| 不亮 | PLL 没锁：查 `clk50m` 是否真的有 50 MHz（示波器看 Y18）、`reset_n` 是否被按住 |

> `led = {camera_init_done, camera_rst_n, ddr3_init_done, pll_locked}`，
> 所以 `led[0]` 就是 `pll_locked`。

### ② 等 `led[3]`（`ddr3_init_done`）

| 项 | 内容 |
| --- | --- |
| 期望 | PLL 锁定后 **几十毫秒内**亮（MIG 校准，最长可能几百 ms） |
| 工具 | 肉眼 / ILA |
| 不亮 | ① MIG 没收到时钟（`clk_out2` 200 MHz）；② `ddr3_rst_n` 极性反；③ DDR3 引脚约束错；④ 供电不足（DDR3 需要 1.5 V） |
| 进阶 | 用 ILA 抓 `init_calib_complete` 和 `app_rdy`，看校准卡在哪一步 |

### ③ 等 `led[2]`（`camera_init_done`）

| 项 | 内容 |
| --- | --- |
| 期望 | 从上电起约 **50 ms** 后亮（21 ms 上电延时 + 23.5 ms 写 252 条 + 5.24 ms 软复位等待） |
| 不亮 | SCCB 没有 ACK：查摄像头 `XCLK` 有没有 24 MHz（M17）、`camera_sdat` 上拉、地址 0x78 |

### ④ 逻辑分析仪抓 SCCB（`camera_sclk` / `camera_sdat`）

| 项 | 内容 |
| --- | --- |
| 期望 | 上电约 21 ms 后出现 **252 笔**突发，每笔 4 字节（`78 / addr_hi / addr_lo / data`），SCL 周期 **2.48 µs（≈403 kHz）** |
| 触发 | `sdat` 下降沿（START） |
| 不对 | 只有 1~2 笔就停 → 从机没 ACK（第 3 课 §4.4）；SCL 频率不对 → 检查 `SCL_CLOCK` 参数 |

### ⑤ 用 I²C 主机读回芯片 ID

| 项 | 内容 |
| --- | --- |
| 期望 | 读 `0x300A/0x300B` → `0x56 0x40` |
| 工具 | 板载 I²C 主机 / 逻辑分析仪模拟 |
| 不对 | 读不到 → 摄像头没上电或 XCLK 没起；读到别的 → 地址/字节序错 |

### ⑥ ILA 抓 DVP（`camera_pclk` / `vsync` / `href` / `data`）

| 探针 | 看什么 |
| --- | --- |
| `camera_pclk` | 有没有翻转、频率多少（800×480 RGB565 约 33 MHz） |
| `camera_vsync` | 每帧一个脉冲（约 60 Hz） |
| `camera_href` | 每行一个高电平，宽度 ≈ 2×800 个 pclk |
| `camera_data[7:0]` | 在 href 高电平期间变化 |

**判断**：若 href 有、data 不变 → 镜头没盖/曝光问题；若 vsync 都没有 → XCLK 或 SCCB 没配好。

### ⑦ ILA 抓 AXI 写（`awvalid/awready/wlast/bvalid`）

| 项 | 内容 |
| --- | --- |
| 期望 | `awvalid & awready` 成对出现，随后 32 拍 `wvalid & wready`，`wlast` 在最后一拍，最后 `bvalid & bready` |
| 频率 | 每 512 字节（256 像素）一次 |
| 不对 | `awvalid` 有但 `awready` 一直低 → MIG 没进入可写状态；`bvalid` 不回来 → MIG 报错 |

### ⑧ 确认写侧 FIFO 在流动

在 ILA 里加 `ddr3_ctrl_2port/wrfifo_wr_cnt` 和 `wrfifo_full`：

- 正常：`wr_cnt` 在 0~512 之间来回；
- 一直满 → 读侧没在消费（下一项）；
- 一直是 0 → 摄像头没数据（回到 ⑥）。

### ⑨ 示波器测 TFT 时序

| 信号 | 期望 | 依据 |
| --- | --- | --- |
| `TFT_clk` | 33.33 MHz（30 ns） | `clk_out4` |
| `TFT_hs` 周期 | **31.68 µs** | 1056 × 30 ns |
| `TFT_hs` 低电平 | 3.84 µs | 128 × 30 ns |
| `TFT_de` 高电平 | **24 µs** | 800 × 30 ns |
| `TFT_vs` 周期 | **16.63 ms**（60.1 Hz） | 525 × 31.68 µs |

**任何一个对不上**，先回第 2 课查 `disp_parameter_cfg.v`；都对但屏不亮 → 背光（`TFT_pwm`）、
排线、屏的初始化（有些屏要复位脚）。

> 上面测的是帧时序（频率、周期、DE 宽度），还没验证数据相对时钟的 Tsu/Th 余量。
> Tsu/Th 余量怎么用示波器测、怎么用 IBIS 仿真，见 [docs/sta/03_io.md §3.9](sta/03_io.md)。

### ⑩ 看画面

| 现象 | 可能原因 | 去哪查 |
| --- | --- | --- |
| 全黑 | 背光没开 / `TFT_pwm` 接错 / 屏没初始化 | ⑥⑨ |
| 彩条错位一列 | `AHEAD_CLK_CNT` 不对 | 第 2 课实验 1 |
| 颜色整体偏（红蓝反） | RGB565 位序 | `TFT_rgb` 分配 |
| 画面撕裂 | 读写指针不同步（`Sof` 没清） | 第 6 课 §2 |
| 花屏、闪烁 | CDC 问题 / 时序违例 | 第 9 课 §1、`report_cdc` |
| 有图但偏暗 | 摄像头曝光没稳（前 10 帧） | 第 4 课 §2.6 |

---

## 2. ILA 探针清单（建议一次配好）

| 层次 | 信号 | 位宽 | 触发条件 |
| --- | --- | --- | --- |
| 复位/时钟 | `pll_locked`, `ddr3_init_done`, `camera_init_done` | 3 | 上升沿 |
| SCCB | `camera_sclk`, `camera_sdat` | 2 | `sdat` 下降沿 |
| DVP | `camera_pclk`, `camera_vsync`, `camera_href`, `camera_data` | 11 | `vsync` 上升沿 |
| 写 FIFO | `wrfifo_wr_cnt`, `wrfifo_full` | 17 | `full` 上升沿 |
| AXI 写 | `m_axi_awvalid/awready/wvalid/wready/wlast/bvalid` | 6 | `awvalid & awready` |
| 读 FIFO | `rdfifo_rd_cnt`, `rdfifo_empty` | 17 | `empty` 上升沿 |
| 显示 | `TFT_de`, `TFT_vs`, `TFT_hs`, `TFT_rgb` | 19 | `TFT_vs` 上升沿 |

> ILA 的采样深度有限，**一次只抓一段**：先抓初始化（①②③），再抓 DVP（⑥），
> 最后抓 AXI（⑦）。同时抓会看到"什么都没发生"。

---

## 3. 故障树（按现象查）

```
上电没反应
├─ led 全灭 → 电源/JTAG/bit 没下进去
├─ led[0] 不亮 → clk50m 或 reset_n
└─ led[0] 亮、led[3] 不亮
   ├─ 示波器看 clk_out2（200 MHz）有没有 → PLL 配置
   ├─ ddr3_reset_n 是否一直低 → 复位极性
   └─ 都正常 → DDR3 引脚约束 / 焊接

led[3] 亮、led[2] 不亮
├─ 抓 SCCB：有没有时钟 → XCLK 24 MHz
├─ 有 252 笔但 sdat 无 ACK → 上拉电阻/地址
└─ 笔数不到 252 → 从机 NACK，检查摄像头供电

全都亮、屏黑
├─ 测 TFT_clk 有没有 33 MHz → PLL clk_out4
├─ 有 clock 但 DE 一直低 → disp_driver 复位（g_rst_p）
└─ 都有 → 背光 / 排线 / 屏型号参数
```

---

## 4. 第一天的时间预算（2 小时）

| 时间 | 做什么 |
| --- | --- |
| 0:00-0:15 | 上电前检查 + 下载 bit + 看 4 个 LED |
| 0:15-0:45 | SCCB 抓包（④⑤）+ 摄像头 ID 读回 |
| 0:45-1:15 | ILA 抓 DVP + AXI（⑥⑦⑧） |
| 1:15-1:45 | 示波器测 TFT 时序（⑨） |
| 1:45-2:00 | 看画面、记录现象（⑩） |

**记录方式**：每个检查点截一张图（ILA 波形 / 示波器），按 `checkpoint-NN.png` 命名，
回头补进本仓库的 `docs/bringup/` 目录——这就是"上板实测"的证据。

---

## 5. 面试时怎么讲这段

> "板子回来我先不急着看画面。先确认 PLL 锁定、MIG 校准、SCCB 三盏灯；
> 然后用逻辑分析仪抓 SCCB，确认 252 笔寄存器写全、每笔 4 字节；
> 再用 ILA 抓 DVP 的 vsync/href 和 AXI 的 awvalid/awready；
> 最后用示波器量 TFT 的 HS 周期应该是 1056×30ns=31.68µs。
> 这样任何一步出问题，都能立刻定位到是时钟、配置、采集还是显示。"
