# archive/ —— 只存档，不当源码用

这里放的是**上层目录里原本散落的 8 个 `.v`**（`loose_v/`），保留它们的原因是：

1. 它们和 `hw/rtl` 里的同名文件**不是同一份**——是去掉了注释、部分默认参数也不同的精简版；
2. 初学时对照阅读有用（例如 `fifo_axi4_adapter.v` 的精简版更容易看清接口）。

**使用规则**：

- 编译、仿真、综合一律用 `hw/rtl`；
- 不要从 `archive/` 里复制文件回 `hw/rtl`；
- `docs/file_list.md` 第 5 节记录了这 8 个文件的来源。

| 文件 | 对应主工程文件 |
| --- | --- |
| `loose_v/camera_init.v` | `hw/rtl/camera_init/camera_init.v` |
| `loose_v/i2c_control.v` | `hw/rtl/camera_init/i2c_control/i2c_control.v` |
| `loose_v/i2c_bit_shift.v` | `hw/rtl/camera_init/i2c_control/i2c_bit_shift.v` |
| `loose_v/ov5640_init_table_rgb.v` | `hw/rtl/camera_init/ov5640_init_table_rgb.v` |
| `loose_v/DVP_Capture.v` | `hw/rtl/DVP_Capture/DVP_Capture.v` |
| `loose_v/fifo_axi4_adapter.v` | `hw/rtl/ddr3_ctrl_2port/fifo_axi4_adapter/fifo_axi4_adapter.v` |
| `loose_v/fifo_to_axi4.v` | `hw/rtl/ddr3_ctrl_2port/fifo_axi4_adapter/fifo_to_axi4.v` |
| `loose_v/axi4_to_fifo.v` | `hw/rtl/ddr3_ctrl_2port/fifo_axi4_adapter/axi4_to_fifo.v` |
