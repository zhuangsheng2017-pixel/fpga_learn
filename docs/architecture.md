# 架构：数据通路、时钟域、复位、地址映射

## 1. 四个时钟域

```
        clk50m (Y18, 50 MHz)
           │
        ┌──▼──┐
        │ pll │  locked → ddr3_rst_n
        └──┬──┘
   ┌───────┼────────┬─────────┬──────────┐
   │       │        │         │          │
 clk50m  clk200m  clk24m   clk33m     clk9m
 (初始化)  (MIG)   (XCLK)  (TFT 像素) (4.3 寸备用)
```

| 域 | 时钟 | 谁在里面 |
| --- | --- | --- |
| 初始化 | `clk_out1` = 50 MHz | `camera_init`（SCL 400 kHz 靠它分频） |
| DDR3 | `clk_out2` = 200 MHz → MIG 内部 `ui_clk`（100 MHz） | `ddr3_ctrl_2port`、两个 FIFO 的 AXI 侧 |
| 摄像头 | `camera_pclk`（外部输入，经 BUFG） | `DVP_Capture`、`wr_ddr3_fifo` 写侧 |
| 显示 | `clk_out4` = 33.33 MHz | `disp_driver`、`rd_ddr3_fifo` 读侧 |

**跨域只有两处**，都由异步 FIFO 完成：

- `wr_ddr3_fifo`：`camera_pclk` → `ui_clk`（16 位进、128 位出）；
- `rd_ddr3_fifo`：`ui_clk` → `clk_disp`（128 位进、16 位出）。

> `camera_pclk` 是外部输入，必须过 BUFG（`BUFG BUFG_inst`），否则时钟走不到全局网络。

## 2. 复位策略

```
pll.locked ──────────────► ddr3_rst_n     （给 MIG）
                 └───────► camera_init.Rst_n / DVP_Capture.Rst_p 等
ddr3_init_done ──────────► g_rst_p = ~init_done
                            ├─ camera_init 的复位（高有效）
                            └─ disp_driver 的 Rst_n（低有效，取反）
```

两段式：

1. **PLL 锁不定就不放 MIG**（`ddr3_rst_n = locked`）；
2. **MIG 校准没完成就不放采集和显示**（`g_rst_p = ~ddr3_init_done`），
   否则显示会读到还没校准的 DDR3，满屏随机数据。

`camera_init` 的复位是高有效（`Rst_p`），`disp_driver` 的是低有效（`Rst_n`）——
看端口名，别看习惯。

## 3. DDR3 地址映射

顶层给 `ddr3_ctrl_2port` 的参数：

```verilog
.WR_BYTE_ADDR_BEGIN (0)
.WR_BYTE_ADDR_END   (IMAGE_WIDTH*IMAGE_HEIGHT*2 - 1)   // 800×480×2-1 = 767999
.RD_BYTE_ADDR_BEGIN (0)
.RD_BYTE_ADDR_END   (IMAGE_WIDTH*IMAGE_HEIGHT*2 - 1)
.FIFO_ADDR_DEPTH    (64)
```

- 一帧 **800×480 像素 × 2 字节 = 768 000 字节**，正好占满 0…767999；
- 读写指针都从这里走，走完回绕——**只有一帧的缓存**，所以读的那一帧和写的那一帧
  是同一块地址，靠"读比写慢一点 + 每帧清零"来错开（详见第 6 课）；
- 一次 AXI 突发 32 拍 × 16 字节 = 512 字节，地址按 512 递增。

## 4. 位宽换算（最容易算错的地方）

| 位置 | 单位 | 换算 |
| --- | --- | --- |
| 摄像头输出 | 16 位 = 1 像素 | —— |
| `wr_ddr3_fifo` 输出 | 128 位 | = 8 个像素 |
| AXI 一拍 | 128 位 = 16 字节 | = 8 个像素 |
| 一次突发 | 32 拍 = 512 字节 | = **256 个像素** |
| 一帧 | 768000 字节 | = 1500 次突发 |

## 5. 资源与时序（实测，Vivado 2018.3）

| 项 | 值 |
| --- | --- |
| Slice LUTs | 6538（10.31%） |
| Slice Registers | 5645（4.45%） |
| WNS / WHS | **+0.982 ns / +0.036 ns** |
| 关键时钟 | `clk_out2_pll` = 5 ns（200 MHz，MIG 域） |
| bitstream | `ov5640_ddr3_tft.bit`（3.65 MB） |

> 最紧的路径在 200 MHz 的 MIG 域（还有 400 MHz 的 ISERDES、800 MHz 的 `freq_refclk`），
> 不在 50 MHz 那边。这也是"仿真通过 ≠ 能上板"的量化答案。

## 6. 一帧数据怎么流动（按时间顺序）

```
上电
 ├─ PLL 锁定                      (~100 µs)
 ├─ MIG 校准 init_calib_complete  (~几十 ms)
 │    └─ g_rst_p 放开
 ├─ camera_init 写 252 条寄存器    (~50 ms)   ← 第 3 课
 │    └─ Init_Done → wrfifo_clr 放开
 ├─ 摄像头开始出 DVP 数据
 │    └─ DVP_Capture 拼成 RGB565  →  wr_ddr3_fifo   ← 第 4 课
 ├─ FIFO 攒够 32 拍 → 突发写 DDR3                  ← 第 5/6 课
 └─ disp_driver 每行/每帧请求数据 ←  rd_ddr3_fifo  ← 第 2 课
      └─ TFT 上出现画面
```
