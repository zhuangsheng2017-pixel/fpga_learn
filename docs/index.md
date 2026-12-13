# 文档导航

| 文件 | 内容 | 什么时候看 |
| --- | --- | --- |
| [architecture.md](architecture.md) | 数据通路、四个时钟域、复位策略、DDR3 地址映射、资源与时序预算 | 想知道"整体怎么转起来的" |
| [pinout.md](pinout.md) | ACX720-V3 的时钟/复位/LED/摄像头/TFT 引脚表 | 上板接线、改约束 |
| [file_list.md](file_list.md) | 每个文件的来源路径与大小（相对原工程） | 核对"这个文件是不是原样搬过来的" |
| [interview.md](interview.md) | 简历条目、3 分钟讲述、高频题要点、上板排查顺序 | 准备面试 / 复盘项目 |
| [board_bringup.md](board_bringup.md) | 上板第一天：10 个检查点、ILA 探针清单、故障树 | 板子到货后按顺序走一遍 |
| [sta/](sta/README.md) | 时序约束与 STA 完整教程（10 章，含练习与 20 道面试题） | 系统学时序 |

根目录 [README.md](../README.md) 是总览与导航；课程在 [../lessons/](../lessons/README.md)。

## 三条最常被问的问题

**Q：为什么 `hw/` 和 `lessons/` 分开？**
`hw/` 是**要综合的主工程**，改它就等于改产品；`lessons/` 是**教学过程**，
每课自带 RTL 副本，随便改、改坏了也不影响主工程。

**Q：为什么 `lessons/` 里还要再放一份 `disp_driver.v` / `camera_init.v`？**
为了每课"能独立跑、能独立改"。主工程里改一行，九课的仿真结果可能全变；
课程要的是"这一课的结论只由这一课的代码决定"。

**Q：`hw/rtl` 和原工程一致吗？**
逐字节一致（`file_list.md` 里有大小和来源）。唯一改动是课程里把部分文件转成了 UTF-8，
`hw/` 下保持原样（GBK）。

**Q：`hw/sim` 那三个 testbench 怎么跑？**
它们是原工程的模块级 tb（`DVP_Capture_tb` / `ddr3_ctrl_2port_tb` / `fifo_axi4_adapter_tb`），
没有配 `run_sim.tcl`——因为同样的事 `lessons/04`、`06` 用更完整的 tb 重做过了。
想跑原 tb，用 `scripts/create_project.tcl` 建好工程后在 GUI 里 Run Simulation 即可。