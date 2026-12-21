# 第 10 章 · 面试 20 问（含参考答案）

> 答案给的是"要点骨架"，面试时按自己的项目展开。

## 基础

**1. setup / hold 的物理含义？**
时钟沿前数据必须稳定 Tsu，沿后必须保持 Th。违反前者 = 数据没赶上；违反后者 = 新数据追上了旧数据。hold 与周期无关。

**2. slack 公式？**
`setup: T + skew − Tco − Tdata − Tsu − uncertainty`；`hold: Tco + Tdata − Th − skew − uncertainty`。

**3. WNS / TNS / WHS / THS 的区别？**
WNS 最差 setup 余量；TNS 所有 setup 违例之和；WHS/THS 是 hold 版本。WNS 是第一眼，TNS 看违例是否集中。

**4. 有负 slack 怎么修？**
先分域 → 看路径（Logic Levels / route 占比 / skew）→ 排除假违例（异步域、慢速信号）→ 改代码（流水线、寄存器复制）或改实现（phys_opt、布局约束）。

**5. 时钟偏斜对 setup/hold 的影响？**
捕获端时钟晚到（capture 比 launch 晚）→ setup 更松、hold 更紧；早到则相反。

## 约束写法

**6. 多周期为什么要配 hold？**
`-setup N` 会把 hold 检查推到第 N−1 拍，等于放松了 hold。必须加 `-hold N-1` 把它拉回同一沿（0 拍）。

**7. `false_path` 和 `clock_groups` 的区别？**
false_path 是按对象/方向逐条排除；clock_groups 是声明整组时钟之间的关系，更适合异步域，且不会漏。

**8. 虚拟时钟什么时候用？**
外部器件有时钟、FPGA 内部没有对应物理来源：纯 IO 接口、板级共同时钟没进 FPGA 被使用等。
源同步输出虽然有内部源，优先用 `create_generated_clock` 约束转发时钟；慢速接口可用同频虚拟时钟近似。

**9. 源同步输出怎么约束？**
定义转发时钟（generated clock 或虚拟时钟同频），再用 `set_output_delay -max/-min` 描述外部 Tsu/Th 与数据/时钟走线差。

**10. DDR 接口怎么约束？**
双边沿：`-clock` + `-clock_fall`，多条用 `-add_delay`；总线偏斜用 `set_bus_skew`。

## 检查与报告

**11. 为什么先看 `check_timing`？**
WNS 只统计已约束的路径。没约束的路径它根本不看，会"假通过"（本工程 112 个寄存器没时钟，WNS 仍 0 违例）。

**12. `no_clock` 说明什么？**
有寄存器没有时钟驱动/时钟没定义。要么时钟没约束，要么时钟网络断了。

**13. `unconstrained endpoints` 怎么修？**
补时钟、补 IO 延时、或对合法不验的路径加例外（并说明理由）。

**14. 什么叫 over-constraining？**
给的约束比实际需求更严（如把 33 MHz 接口按 200 MHz 约束），导致无谓的优化和违例。

**15. `set_max_delay -datapath_only` 用在哪？**
异步域之间需要限延迟的握手/控制信号；`-datapath_only` 忽略时钟偏斜。

## CDC

**16. `report_cdc` 里哪些是 critical？**
**多比特无同步器/无格雷码**最危险（会采到新旧混合值）；单比特无同步器次之；同步器级数不足中等。报告里的 `CDC-x` 编号随版本变化，按描述判断。

**17. 异步复位路径要看什么？**
recovery/removal 检查；复位撤销要在各时钟域同步（异步复位、同步释放）。

## 判断力

**18. WNS 为正但板子不稳，可能是什么？**
约束漏了（IO 没约束、CDC 没声明）、时钟频率实际不符、复位/上电时序问题、电源/信号完整性。

**19. `Logic Levels` 和 `Data Path Delay` 怎么指导优化？**
Logic Levels 大 → 组合太深，插流水线；route 占比高 → 布局/扇出问题。

**20. 约束文件怎么组织、怎么进版本管理？**
拆 io.xdc（引脚/电平）与 timing.xdc（时钟/IO 延时/例外）；PCB 走线变化也会影响 timing.xdc 里的 IO 延时。每次改动重跑并保存报告，commit 里写清"改了什么、WNS 前后变化"。

---

## 加分回答模板

被问"你做过什么时序收敛"时：

> 我的工程最差 WNS 0.982 ns，但它出现在 MIG 内部的 sync_pulse→mem_refclk 路径上，不是我的逻辑；我自己写的三个域分别是 15.6 / 14.4 / 25.8 ns。真正花时间的是发现"112 个寄存器没有时钟"——报告显示 0 违例，是假通过。补完约束后 check_timing 的关键项才清掉（时钟输出等有理由的保留项除外）。

这段话同时体现：**会读报告、知道假通过、能区分 IP 与自己的逻辑**。
