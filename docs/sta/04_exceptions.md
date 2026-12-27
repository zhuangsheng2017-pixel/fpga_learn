# 第 4 章 · 例外约束

> **人话版**：例外约束就是告诉工具“这条路径**不要**按默认规则算”：不用查、隔几拍才查、只限最长多久，或者这个模式根本不成立。

> 例外约束是"告诉工具：这些路径**不要**按默认规则分析"。
> 用得好是精准，用不好是**掩盖问题**——这是面试最容易被追问的地方。

## 4.1 什么时候该用

> **人话版**：先问这条路径是不是“根本不用按时钟查”“不是每拍都采”“根本不可能按这个模式工作”。

| 场景 | 约束 | 判断依据 |
| --- | --- | --- |
| 逻辑上不需要验 | `set_false_path` | 静态配置、慢速信号、上电后不变 |
| 每 N 拍才采一次 | `set_multicycle_path` | 有明确的分频/计数使能 |
| 异步域之间要限延迟 | `set_max_delay -datapath_only` | 同步器/握手/FIFO 保证正确性，这里只想限制路径延迟 |
| 某引脚固定电平 | `set_case_analysis` | 模式选择、测试模式 |
| 工具误判时钟 | `set_disable_timing` | 时钟经过的组合单元 |

## 4.2 `set_false_path`

> **人话版**：这条路径完全不用检查。不是让它变快，而是把它从时序检查里移出去（比如慢信号、静态配置、异步域）。

```tcl
# 单向：从 A 到 B 不分析
set_false_path -to   [get_ports {led[*]}]
set_false_path -to   [get_ports {camera_sclk}]
set_false_path -from [get_clocks pclk] -to [get_clocks clk_out1_pll]

# 通过某单元的路径（慎用）
set_false_path -through [get_pins mux/S]
```

**滥用警告**：`set_false_path -from [all_registers]` 这类"一刀切"会让 WNS 立刻变好看，但**什么都没验**。面试官一问"你这样写依据是什么"就露馅。

正确的写法要能说出**为什么**：

```tcl
# SCCB 是 400 kHz 开漏总线，由软件轮询，不存在建立保持要求
set_false_path -to [get_ports {camera_sclk camera_sdat}]
```

## 4.3 `set_multicycle_path`（最常考）

> **人话版**：数据不是下一个时钟沿就要，而是 N 个周期后才采；setup 放宽到 N 拍，但 hold 也得跟着配回去。

假设数据每 3 拍才被采一次：

```tcl
# setup：默认在 1 拍后检查，改为 3 拍后
set_multicycle_path 3 -setup -from [get_cells src_reg*] -to [get_cells dst_reg*]

# hold：默认会跟着移到 2 拍，必须拉回 1 拍，否则 hold 被放松过头
set_multicycle_path 2 -hold  -from [get_cells src_reg*] -to [get_cells dst_reg*]
```

**为什么必须配 hold**：

```
setup 3 拍后检查 → 数据有 3 个周期可用
hold 默认被推到第 2 拍（launch 后 2T）→ 数据只要保持到 2T，真实的同沿 hold 检查被跳过
加 -hold 2 → hold 回到同一沿（launch 后 0T），恢复正确检查
```

口诀：**N 拍 setup 配 (N-1) 拍 hold**。

## 4.4 `set_max_delay -datapath_only`

> **人话版**：异步跨域没法按普通 setup/hold 保证；如果结构上已经保证功能正确，只想让数据路径别太长，可以用它限一下。

用于异步域之间**需要限延迟**的情况（典型：握手信号、跨域控制）：

```tcl
set_max_delay -datapath_only -from [get_cells handshake_sync*] -to [get_cells handshake_dst*] 4.000
```

- `-datapath_only` 表示**忽略时钟偏斜**，只看数据路径；
- 只用于"结构上已保证正确、只想限制延迟"的场景，**不能替代同步器**。

## 4.5 `set_case_analysis`

> **人话版**：这个引脚在实际工作时固定是 0/1；告诉工具只按这个模式算，别把另一模式的路径也算进去。

```tcl
# 把测试模式引脚固定为 0，工具会裁剪相关路径
set_case_analysis 0 [get_ports test_mode]
```

注意：会**改变网表分析**，忘了还原会导致漏验（建议在单独的 debug XDC 里用）。

## 4.6 `set_disable_timing`

> **人话版**：明确告诉工具某个单元/输入引脚上的时序弧不存在或不用算（常见于时钟经过组合逻辑时被误当成数据路径）。

```tcl
# 某个时钟经过了组合逻辑，工具误判为数据路径
set_disable_timing [get_pins clk_mux/I0]
```

只用于时钟路径，不要用来"消掉"数据路径违例。

## 4.7 优先级与顺序

> **人话版**：例外之间也有优先级，`false_path` 会压过同一路径上的其他例外；不要靠文件顺序猜谁生效，要能说清楚最终是哪条规则在起作用。

XDC 文件按顺序加载；同类冲突约束通常是后面的生效，但不同类时序例外有固定优先级（例如 `false_path` 会压过同一路径上的 `max_delay`/`multicycle`），不是简单“最后一行赢”。推荐按以下顺序组织（主要是可读性和维护性）：

```
1. 时钟（create_clock / generated / groups）
2. IO 延时
3. 例外（false_path / multicycle / max_delay）
4. case_analysis / disable_timing
```

**多周期与 false_path 冲突时**：false_path 优先（路径根本不分析）。

## 4.8 本仓库实例

`hw/constrs/timing.xdc` 末尾：

```tcl
set_false_path -to [get_ports {led[*]}]          ;# 1 Hz 级别
set_false_path -to [get_ports {camera_sclk}]     ;# 400 kHz 开漏
set_false_path -from [get_ports {camera_sdat}]   ;# 双向，由 I2C 时序保证
set_false_path -to [get_ports {camera_sdat}]
set_false_path -to [get_ports {camera_xclk}]     ;# 24 MHz 输出，不采样数据
set_false_path -to [get_ports {camera_rst_n}]
```

每一条都能说出理由——这就是"合格的 false_path"。

## 练习

1. 给第 7 课的工程加一条 `set_false_path -from [get_clocks pclk] -to [get_clocks clk_out1_pll]`，看 WNS 变化，并解释为什么**不该**这么写（已经有 `clock_groups`）；
2. 假设某使能信号每 4 拍有效一次，写出 setup/hold 两条多周期约束；
3. 把 LED 的 false_path 删掉，`check_timing` 会多报什么？

<details><summary>答案要点</summary>

1. WNS 基本不变（`clock_groups` 已经排除了域间分析），但多了一条冗余约束，属于"重复表达"，增加维护成本；
2. `set_multicycle_path 4 -setup ...` + `set_multicycle_path 3 -hold ...`；
3. 会出现 `no_output_delay` 的端口数增加（LED 端口没约束）。
</details>
