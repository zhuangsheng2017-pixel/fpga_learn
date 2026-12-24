# 第 5 章 · 跨时钟域（CDC）与时序

## 5.1 亚稳态

当数据在时钟沿的**建立-保持窗口**内跳变，触发器输出可能停在 0 和 1 之间：

```
        ┌── Tsu ──┬── Th ──┐
数据 ────┐        │        ┌────────
         └────────┼────────┘
                  ▲ 沿落在这里 → 输出可能是 0、1，或"半个 1"
```

后果：

- 单比特：下游可能晚一拍或多拍看到新值、也可能仍采到旧值；用同步器后，对单比特**电平/控制信号**通常可接受；
- 多比特：不同位"摔"向不同方向 → 采到**新旧混合值**（功能错误），必须用格雷码/FIFO/握手保证一致性。

## 5.2 四种常见同步结构

| 结构 | 适用 | 资源 | 注意 |
| --- | --- | --- | --- |
| 两级触发器 | 单比特电平 | 2 FF | 只保证不亚稳态，不保证多比特一致 |
| 脉冲同步（toggle） | 单比特事件 | 2 FF + 边沿检测 | 信号不能太密（否则丢脉冲） |
| 格雷码 | 计数器/指针 | 编码逻辑 | 相邻码只变 1 位 |
| 异步 FIFO | 批量数据 | BRAM + 指针 | 满/空判断要保守 |

握手（req/ack）适合低频控制；FIFO 适合吞吐。

## 5.3 CDC 的约束怎么写

### ① 完全异步的时钟域

```tcl
set_clock_groups -asynchronous -group [get_clocks pclk] -group [get_clocks clk_out1_pll]
```

这表示两组之间的路径**不分析**。前提是：**跨域的每一根信号都有同步器或 FIFO**。

### ② 需要限延迟的握手信号

```tcl
set_max_delay -datapath_only -from [get_cells u_sync/rq1_reg] -to [get_cells u_ctrl/ack_reg] 4.000
```

`set_max_delay` 只限制路径延迟，**不能替代同步器**；跨域结构本身仍要正确（同步器、握手或 FIFO）。

### ③ 不要做的事

- 用 `set_false_path` 一条条写（漏一条就翻车），用 `clock_groups` 一次性表达；
- 给**多比特总线**只加同步器不加格雷码/FIFO；
- 以为建了虚拟时钟就处理了 CDC：虚拟时钟不驱动寄存器，只用作 I/O 参考模型；CDC 仍要靠同步器/FIFO/握手和异步约束；
- 觉得"仿真过了就没问题"——**CDC 的 bug 仿真基本测不出来**。

## 5.4 怎么检查 CDC

```tcl
report_cdc -details
```

看三类问题：

| 类别 | 含义 | 危险度 |
| --- | --- | --- |
| 单比特无同步器 | 直接跨域 | 高 |
| **多比特无同步器/无格雷码** | 总线跨域 | **最高** |
| 同步器级数不足 | 只有 1 级 FF | 中 |

> Vivado 的 `report_cdc` 会给每类一个 `CDC-x` 编号，**编号随版本可能变化**——
> 看报告里的描述文字，别背编号。

另外看：

- `report_clock_interaction`：有没有"未声明关系"的时钟对；
- `check_timing` 里的 `multiple_clock`：一个寄存器的时钟脚有多路时钟到达（时钟 mux/多个时钟定义等），要检查时钟结构，不等于数据 CDC 问题。

## 5.5 复位也要跨域

```verilog
// 异步复位、同步释放
reg rst_meta, rst_sync;
always @(posedge clk or negedge rst_n)
    if (!rst_n) {rst_sync, rst_meta} <= 2'b00;
    else        {rst_sync, rst_meta} <= {rst_meta, 1'b1};
```

- 复位的**撤销**要在每个时钟域里同步（否则不同触发器退出复位的时间不同）；
- 时序上，异步复位的 recovery/removal 也要看（`check_timing` 里有对应检查）。

## 5.6 本仓库的 CDC 实践

| 位置 | 做法 |
| --- | --- |
| `hw/rtl/ddr3_ctrl_2port` | `fifo_axi4_adapter` 里有两个异步 FIFO：写 FIFO 跨 **pclk ↔ DDR 控制器 ui_clk**，读 FIFO 跨 **ui_clk ↔ clk_out4（TFT）**；pclk 和 clk_out4 不直接同步 |
| `hw/constrs/timing.xdc` | `set_clock_groups -asynchronous` 把 pclk 与 PLL 输出分开 |
| `lessons/09_async_fifo` | 手写异步 FIFO：格雷码 + 两级同步 + 3 条断言 |

`lessons/09` 的结论值得记住：**功能仿真验证不了 CDC**——把格雷码改成二进制、把两级同步改成一级，仿真照样通过。所以真实项目靠 `report_cdc` + 结构规范。

## 练习

1. 在 `lessons/09` 的 tb 里把两级同步改成一级，跑 `report_cdc` 看有没有告警（需要综合）；
2. 解释为什么格雷码指针"采到旧值"是安全的，"采到混合值"是致命的；
3. 异步 FIFO 的满/空判断为什么可以偏保守，但不能偏激进？

<details><summary>答案要点</summary>

1. 会报"同步器级数不足"类的告警（报告里的 `CDC-x` 编号随版本变化）；
2. 旧值只导致"晚一拍看到"，最坏是满/空判断保守一点；混合值会让指针跳变到非法地址；
3. 保守只会让 FIFO 少用一点空间（性能损失）；激进会**写到未读区域或读未写区域**（数据错误）。
</details>
