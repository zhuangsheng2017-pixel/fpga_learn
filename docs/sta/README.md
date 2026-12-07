# 时序约束与 STA · 完整学习资料

> 按 `docs/sta/` 下的 10 章依次学习。每章都有：**概念 → 规则 → XDC 写法 → 本仓库实例 → 练习 → 自测**。
> 配套代码在 `hw/constrs/`（io.xdc、timing.xdc）与 `lessons/07`、`lessons/08`。

## 目录

| 章 | 文件 | 内容 | 预计 |
| --- | --- | --- | ---: |
| 1 | [01_basics.md](01_basics.md) | 建立/保持、slack 公式、CPPR、OCV | 2 h |
| 2 | [02_clocks.md](02_clocks.md) | 主时钟、生成时钟、虚拟时钟、时钟组 | 3 h |
| 3 | [03_io.md](03_io.md) | input/output delay、源同步、转发时钟、DDR | 3 h |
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
③ 验收账：check_timing 清零 → 报告的四个数字 → 造违例再修
```

## 学完应该能做到

- 拿到一个工程，**20 分钟内**写出一份完整的 XDC；
- 看到 `WNS = -0.3`，能在**报告里指出**是哪条路径、哪一级逻辑、该改代码还是改约束；
- 知道什么时候 **不该** 写 `false_path`。
## 离线版（PDF）

同一份内容已导出为 **[sta-tutorial.pdf](sta-tutorial.pdf)**（24 页，含封面/目录/页码，字体已嵌入）。

重新生成（改了 md 之后）：

```powershell
python scripts\ci\md2pdf.py docs/sta
```

脚本不依赖浏览器或 LaTeX：用 reportlab + 系统字体（雅黑正文、新宋体代码）直接排版。