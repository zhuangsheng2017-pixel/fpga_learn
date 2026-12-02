# 文件清单与来源

**来源工程**

- 主工程：`C:\Users\12614\Desktop\ch46_acx720_ov5640_ddr3_tft\ch46_acx720_ov5640_ddr3_tft\ov5640_ddr3_tft.xpr`
  （工程内源目录 `ov5640_ddr3_tft.srcs\`，下表中的 `sources_1\...`、`constrs_1\...` 均相对它）
- 参考工程：`C:\Users\12614\Desktop\ch46_acx720_ov5640_ddr3_tft\mig_7series_1_ex\mig_7series_1_ex.xpr`
  （仅用于确认 `mig_7series_1` 是示例工程用的 MIG；其 IP 已并入 `ip/mig_7series_1`）
- 主工程本身是 `Desktop\ACX720_V3_100T\ch46_acx720_ov5640_ddr3_tft` 的副本

所有文件均为**复制**，原工程未被修改。

---

## 1. RTL（15 个，`hw/rtl/`）

| 本目录路径 | 源路径 | 字节 |
| --- | --- | ---: |
| `hw\rtl\top\ov5640_ddr3_tft.v` | `sources_1\top\ov5640_ddr3_tft.v` | 8 231 |
| `hw\rtl\camera_init\camera_init.v` | `sources_1\camera_init\camera_init.v` | 5 684 |
| `hw\rtl\camera_init\ov5640_init_table_rgb.v` | `sources_1\camera_init\ov5640_init_table_rgb.v` | 11 627 |
| `hw\rtl\camera_init\ov5640_init_table_jpeg.v` | `sources_1\camera_init\ov5640_init_table_jpeg.v` | 11 463 |
| `hw\rtl\camera_init\ov7725_init_table_rgb.v` | `sources_1\camera_init\ov7725_init_table_rgb.v` | 4 388 |
| `hw\rtl\camera_init\i2c_control\i2c_control.v` | `sources_1\camera_init\i2c_control\i2c_control.v` | 6 069 |
| `hw\rtl\camera_init\i2c_control\i2c_bit_shift.v` | `sources_1\camera_init\i2c_control\i2c_bit_shift.v` | 9 198 |
| `hw\rtl\DVP_Capture\DVP_Capture.v` | `sources_1\DVP_Capture\DVP_Capture.v` | 3 675 |
| `hw\rtl\ddr3_ctrl_2port\ddr3_ctrl_2port.v` | `sources_1\ddr3_ctrl_2port\ddr3_ctrl_2port.v` | 10 771 |
| `hw\rtl\ddr3_ctrl_2port\fifo_axi4_adapter\fifo_axi4_adapter.v` | `sources_1\ddr3_ctrl_2port\fifo_axi4_adapter\fifo_axi4_adapter.v` | 11 174 |
| `hw\rtl\ddr3_ctrl_2port\fifo_axi4_adapter\fifo_to_axi4.v` | `sources_1\ddr3_ctrl_2port\fifo_axi4_adapter\fifo_to_axi4.v` | 8 741 |
| `hw\rtl\ddr3_ctrl_2port\fifo_axi4_adapter\axi4_to_fifo.v` | `sources_1\ddr3_ctrl_2port\fifo_axi4_adapter\axi4_to_fifo.v` | 6 674 |
| `hw\rtl\disp_driver\disp_driver.v` | `sources_1\disp_driver\disp_driver.v` | 3 365 |
| `hw\rtl\disp_driver\disp_parameter_cfg.v` | `sources_1\disp_driver\disp_parameter_cfg.v` | 6 397 |
| `hw\rtl\sim_dat_gen\sim_dat_gen.v` | `sources_1\sim_dat_gen\sim_dat_gen.v` | 1 655 |

模块名与文件名一致，唯 `disp_parameter_cfg.v` 例外（纯参数文件，被 `` `include ``）。

## 2. Testbench（3 个，`hw/sim/`）

| 本目录路径 | 源路径 | 字节 |
| --- | --- | ---: |
| `sim\DVP_Capture_tb.v` | `sources_1\DVP_Capture\DVP_Capture_tb.v` | 1 996 |
| `sim\ddr3_ctrl_2port_tb.v` | `sources_1\ddr3_ctrl_2port\ddr3_ctrl_2port_tb.v` | 4 945 |
| `sim\fifo_axi4_adapter_tb.v` | `sources_1\ddr3_ctrl_2port\fifo_axi4_adapter\fifo_axi4_adapter_tb.v` | 12 502 |

> 原工程 `sim_1` 文件集里只登记了 `DVP_Capture_tb.v`；另外两个 tb 只是放在目录里，未加入工程。

## 3. 约束（1 个）

| 本目录路径 | 源路径 | 行数 | 字节 |
| --- | --- | ---: | ---: |
| `constrs\io.xdc` | `constrs_1\new\io.xdc` | 101 | 5 103 |

## 4. IP（5 个，`hw/ip/`）

| IP | 文件数 | 大小 | 来源 | 关键配置 |
| --- | ---: | ---: | --- | --- |
| `mig_7series_0` | 29 | 7.0 MB | `sources_1\ip\mig_7series_0` | MT41J128M16XX-125，16 bit，4:1 PHY，输入 200 MHz |
| `mig_7series_1` | 121 | 23.3 MB | `sources_1\ip\mig_7series_1` | 同上规格，供 `mig_7series_1_ex` 示例工程使用 |
| `pll` | 2 | 0.4 MB | `sources_1\ip\pll` | 50 MHz 输入 → 50 / 200 / 24 / 33 / 9 MHz |
| `rd_ddr3_fifo` | 2 | 0.6 MB | `sources_1\ip\rd_ddr3_fifo` | 异步 FIFO，读时钟域 |
| `wr_ddr3_fifo` | 2 | 0.6 MB | `sources_1\ip\wr_ddr3_fifo` | 异步 FIFO，写时钟域 |

每个 IP 目录与源工程**逐字节一致**（156 个文件，32.0 MB），包含 `<ip>.xci`、`<ip>.xml`、`<ip>.veo`、
`<ip>.dcp`、`<ip>_sim_netlist.v/.vhdl`、`mig_a.prj` 以及 `<ip>/`（user_design RTL + XDC、mig.prj）。
`.dcp` / 仿真网表虽然属于“生成物”，但缺失时工程首次 `synth` 会报 `[Runs 36-527] DCP does not exist`，
所以原样保留。

## 5. 上层目录散放的 .v（8 个，`archive/loose_v/`）

| 文件 | 字节 | 与 `rtl/` 工程版的关系 |
| --- | ---: | --- |
| `axi4_to_fifo.v` | 6 349 | 参数不同：`AXI_DATA_WIDTH` 64 vs 128，`FIFO_ADDR_WIDTH` 8 vs 6 |
| `camera_init.v` | 3 320 | 去注释精简版，端口/内部结构有出入 |
| `DVP_Capture.v` | 2 221 | 去注释精简版 |
| `fifo_axi4_adapter.v` | 12 387 | 参数不同：地址范围 1023 vs 767999，`AXI_ADDR_WIDTH` 29 vs 28 |
| `fifo_to_axi4.v` | 8 741 | 与工程版**逐字节相同** |
| `i2c_bit_shift.v` | 5 401 | 去注释精简版 |
| `i2c_control.v` | 5 338 | 去注释精简版 |
| `ov5640_init_table_rgb.v` | 22 250 | 去注释精简版（表内容未逐条比对） |

## 6. 未搬入的内容

| 未搬入 | 原因 |
| --- | --- |
| `ov5640_ddr3_tft.xpr`、`.runs/`、`.cache/`、`.gen/`、`.hw/`、`.sim/`、`.ip_user_files/`、`.Xil/`、`bit/` | 构建产物，重建工程即可再生成 |
| `vivado.jou`、`vivado.log` | 工具日志 |
| `ddr3_ctrl_2port\.gitmodules` | 子模块标记，不影响编译 |
| `mig_7series_1_ex\` 整个工程 | 只作参考；该工程唯一特有的东西就是 `mig_7series_1` 这个 IP 和它自带的 `example_design\sim\sim_tb_top.v`（已在 `ip/mig_7series_1/.../example_design/sim/` 内） |

合计：RTL 15 + TB 3 + 约束 1 + IP 156 + 参考 8 = **183 个文件，约 32.2 MB**
（另有 `README.md`、`docs/`、`scripts/` 与本机验证时生成的 `vivado_prj/`）。
