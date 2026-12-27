# 第 7 章 · 约束方法学

> **人话版**：写约束的顺序就是：先告诉工具有哪些时钟 → 再告诉它外面要多快 → 把不用算的路径排除 → 最后体检并与上一版对比。

## 7.1 写约束的六步法

```
① 时钟      create_clock / create_generated_clock / clock_groups
② IO        set_input_delay / set_output_delay
③ 例外      false_path / multicycle / max_delay
④ 特殊      case_analysis / disable_timing
⑤ 验收      check_timing 逐项确认（无未解释项）→ report_cdc → WNS/WHS
⑥ 回归      改约束必重跑，与基线对比
```

**顺序不能乱**：IO 延时依赖时钟；例外依赖路径；验收必须在最后。

## 7.2 XDC 怎么组织

> **人话版**：把“引脚/电平”和“时序要求”分成两个文件，出问题先判断是硬件接错，还是时序要求不对。

推荐拆成两个文件（本仓库的做法）：

| 文件 | 内容 | 谁改 |
| --- | --- | --- |
| `io.xdc` | 引脚、电平、配置电压 | 硬件/PCB 相关，改得少 |
| `timing.xdc` | 时钟、IO 延时、例外 | 逻辑相关，改得多 |

好处：

- review 时一眼看出"这是引脚问题还是时序问题"；
- 改引脚/电平动 io.xdc，改逻辑/时序动 timing.xdc；注意 PCB 走线长度变化也会影响 timing.xdc 里的板级 IO 延时，不能只改 io.xdc；
- 出问题能快速二分。

## 7.3 约束也是一份"设计文档"

> **人话版**：XDC 不只给工具看，也给未来的自己/同事看；每条 `false_path` 都要能说出理由。

好的 XDC 应该能回答：

1. 系统有几个时钟？各多快？（看 `create_clock`）
2. 哪些接口有时序要求？（看 `set_*_delay`）
3. 哪些路径故意不验？（看 `false_path`，每条都要有注释说明理由）

**没有注释的 false_path 等于没有依据。**

## 7.4 版本管理与回归

> **人话版**：约束改完就重跑、存报告，和上一版对比；不要只看眼前这一份“过了”就结束。

```bash
git diff hw/constrs/          # 改了什么
```

每次改约束后：

1. 重跑 `synth + impl`；
2. 保存 `timing.rpt`、`util.rpt`；
3. 与上一版对比 WNS/WHS/资源（本仓库 `lessons/*/timing.rpt` 就是快照）。

> 建议：把“约束变更 + 前后 WNS/未约束寄存器数”写进 commit message。本仓库补约束的那次提交就写了“112 个未约束寄存器 → 0”；你的项目也可以顺手带上 WNS/WHS 前后值。

## 7.5 什么时候该改约束、什么时候该改代码

> **人话版**：设计意图说错了改约束；实现太慢改代码。逻辑太深不是靠 `false_path` 糊过去的。

| 现象 | 改约束 | 改代码 |
| --- | --- | --- |
| 异步域被分析 | ✅ `clock_groups` | — |
| 慢速信号进了时序 | ✅ `false_path` | — |
| 每 N 拍采一次被按 1 拍验 | ✅ `multicycle` | — |
| 组合逻辑太深（Logic Levels 大） | ❌ | ✅ 插流水线 |
| 布线太长（route 占比高） | ❌ | ✅ 改结构/复制寄存器 |
| 时钟树偏斜大 | 可能（约束缺失） | 可能（时钟选择） |

**判断法则**：约束描述"设计意图"，代码描述"实现"。**意图错的改约束，实现慢的改代码。**

## 7.6 一个可复用的 XDC 模板

> **人话版**：模板只是骨架；里面的 2.0/5.0 等数字都是占位，按自己的器件 datasheet 和 PCB 替换。

```tcl
#=========================================================
# 1) 时钟
#=========================================================
create_clock -period 20.000 -name sys_clk [get_ports clk50m]
# MMCM 输出自动派生，无需手写

# 源同步输入
create_clock -period 20.000 -name pclk [get_ports camera_pclk]

# 转发时钟（输出）
create_clock -period 30.000 -name virt_tft

# 异步域：pclk 与 sys_clk（连同 PLL 派生时钟）互异步
# 注意：不要把 virt_tft 这种给 IO 当参考的虚拟时钟放进 async 组，
#       否则 TFT 输出路径直接不分析
set_clock_groups -asynchronous \
    -group [get_clocks pclk] \
    -group [get_clocks -include_generated_clocks sys_clk]

#=========================================================
# 2) IO
#=========================================================
set_input_delay  -clock pclk -max 2.000 [get_ports {cam_data[*] cam_href}]
set_input_delay  -clock pclk -min 0.500 [get_ports {cam_data[*] cam_href}]
set_output_delay -clock virt_tft -max 5.000 [get_ports {lcd_rgb[*] lcd_de}]
set_output_delay -clock virt_tft -min 1.000 [get_ports {lcd_rgb[*] lcd_de}]

#=========================================================
# 3) 例外（每条都要有理由）
#=========================================================
set_false_path -to [get_ports {led[*]}]        ;# 1 Hz 指示，无需时序
set_false_path -to [get_ports {i2c_scl}]       ;# 400 kHz 开漏

#=========================================================
# 4) 配置
#=========================================================
set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
```

> 模板里的 `2.000`/`0.500`/`5.000`/`1.000` 都是占位值，不是某块板的实测；用之前要按 datasheet、PCB 走线和示波器/IBIS 结果替换。

## 练习

1. 用这个模板给一个"只有 clk50m + 一个 UART"的小设计写约束；
2. 说出你写的每条 `false_path` 的理由（写不出来就删掉）；
3. 把你的 XDC 拆成 io/timing 两个文件，比较改动前后的可读性。

<details><summary>答案要点</summary>

1. UART 的 TX/RX 是慢速异步串口，`set_false_path` 或按波特率给宽松的 `set_max_delay`；
2. 例：`-to led`（人眼）、`-to uart_tx`（115200 波特，位宽 8.7 µs，远大于周期）；
3. 拆分后 review 更快，且 PCB 改动不影响时序文件。
</details>
