# 时序约束与 STA · 完整学习资料

> 按 `docs/sta/` 下的 10 章依次学习。每章都有：**概念 → 规则 → XDC 写法 → 本仓库实例 → 练习 → 自测**。
> 配套代码在 `hw/constrs/`（io.xdc、timing.xdc）与 `lessons/07`、`lessons/08`。

## 最简理解（人话版，先看这个）

| 你在写什么 | 人话 |
| --- | --- |
| `create_clock` | 告诉 Vivado：这个引脚上是一个多快的时钟 |
| `create_generated_clock` | 告诉 Vivado：这个内部时钟是从哪个时钟分频或转发来的 |
| `set_input_delay -max/-min` | 外面送来的数据，相对参考时钟最晚/最早什么时候到 FPGA 管脚 |
| `set_output_delay -max/-min` | 外面接收端要求输出数据相对参考时钟提前/保持多少；这是换算后的外部预算 |
| `set_clock_groups` | 这几组时钟之间不用互相做 setup/hold 检查 |
| `set_false_path` | 这些路径不用检查 |
| `set_multicycle_path` | 这些路径每 N 拍才检查一次，不是每拍都查 |
| `set_clock_uncertainty` | 在工具算出的抖动/相位误差之外，再额外留的余量 |
| `set_clock_latency` | 时钟从源头到定义点（`-source`）或定义点到寄存器（不带 `-source`）的延迟 |

记不住公式没关系，先记住这张表，每章再往下展开。

## 目录

| 章 | 文件 | 内容 | 预计 |
| --- | --- | --- | ---: |
| 1 | [01_basics.md](01_basics.md) | 建立/保持、slack 公式、CPPR、OCV | 2 h |
| 2 | [02_clocks.md](02_clocks.md) | 主时钟、生成时钟、虚拟时钟、时钟组 | 3 h |
| 3 | [03_io.md](03_io.md) | input/output delay、源同步、转发时钟、DDR、板级验证（示波器/IBIS） | 4 h |
| 4 | [04_exceptions.md](04_exceptions.md) | false path、多周期、max_delay、case analysis | 2 h |
| 5 | [05_cdc.md](05_cdc.md) | 亚稳态、同步器、CDC 约束与检查 | 2 h |
| 6 | [06_reports.md](06_reports.md) | check_timing、各类报告怎么读 | 2 h |
| 7 | [07_methodology.md](07_methodology.md) | 写约束的顺序、XDC 组织、回归 | 1 h |
| 8 | [08_pitfalls.md](08_pitfalls.md) | 十个经典坑（含真实报错） | 1 h |
| 9 | [09_practice.md](09_practice.md) | 本仓库动手清单 + 两周路径 | 6 h |
| 10 | [10_interview.md](10_interview.md) | 20 问 + 参考答案 | 1 h |

## 三条主线

```
① 时间账：slack 公式 → 每条路径都在这条式子里
② 意图账：时钟多快、接口多快、哪些不用算 → 约束
③ 验收账：check_timing 逐项确认（无未解释项）→ 报告的四个数字 → 造违例再修
```

## 学完应该能做到

- 拿到一个工程，**20 分钟内**写出一份完整的 XDC；
- 看到 `WNS = -0.3`，能在**报告里指出**是哪条路径、哪一级逻辑、该改代码还是改约束；
- 知道什么时候 **不该** 写 `false_path`。
