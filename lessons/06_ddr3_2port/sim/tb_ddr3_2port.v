//=============================================================================
// 第 6 课：双端口 DDR3 控制器（乒乓）自检
//
// 分两步：
//   阶段 1（写）：testbench 按像素节奏往 wrfifo 灌 NPIX 个 16 位像素，
//                 等它们被 AXI 突发搬进"DDR3"（wrfifo_wr_cnt 归零）
//   阶段 2（读）：放开 rdfifo_clr，让读通道从地址 0 开始读回来，逐像素比对
//
// 中间那一坨（两个 FIFO + 两个 AXI 适配器 + AXI 突发搬运）全是真实 RTL，
// 只有 DDR3 控制器换成了行为级替身 mig_7series_0.v。
//=============================================================================
`timescale 1ns / 1ps

module tb_ddr3_2port;

    parameter NPIX = 1024;          // 灌 1024 个像素（16 位）

    //------------------------------------------------------------------
    // 200 MHz 系统时钟（MIG 的参考时钟）
    //------------------------------------------------------------------
    reg sys_clk = 1'b0;
    always #2.5 sys_clk = ~sys_clk;

    reg ddr3_rst_n = 1'b0;

    //------------------------------------------------------------------
    // DUT 接口
    //------------------------------------------------------------------
    wire        ui_clk;
    wire        ddr3_init_done;
    wire        wrfifo_full;
    wire [15:0] wrfifo_wr_cnt;
    wire [15:0] rdfifo_dout;
    wire        rdfifo_empty;
    wire [15:0] rdfifo_rd_cnt;

    reg         wrfifo_wren = 1'b0;
    reg  [15:0] wrfifo_din  = 16'd0;
    reg         rdfifo_rden = 1'b0;
    reg         rdfifo_clr  = 1'b1;     // 一开始把读侧地址/FIFO 压住

    wire [13:0] ddr3_addr;
    wire [2:0]  ddr3_ba;
    wire        ddr3_ras_n, ddr3_cas_n, ddr3_we_n, ddr3_reset_n;
    wire [0:0]  ddr3_ck_p, ddr3_ck_n, ddr3_cke, ddr3_cs_n, ddr3_odt;
    wire [1:0]  ddr3_dm;
    wire [15:0] ddr3_dq;
    wire [1:0]  ddr3_dqs_n, ddr3_dqs_p;

    ddr3_ctrl_2port #(
        .FIFO_DW            (16),
        .WR_BYTE_ADDR_BEGIN (0),
        .WR_BYTE_ADDR_END   (65535),
        .RD_BYTE_ADDR_BEGIN (0),
        .RD_BYTE_ADDR_END   (65535),
        .FIFO_ADDR_DEPTH    (64)
    ) u_dut (
        .ddr3_clk200m   (sys_clk),
        .ddr3_rst_n     (ddr3_rst_n),
        .ddr3_init_done (ddr3_init_done),
        .wrfifo_clr     (1'b0),
        .wrfifo_clk     (ui_clk),
        .wrfifo_wren    (wrfifo_wren),
        .wrfifo_din     (wrfifo_din),
        .wrfifo_full    (wrfifo_full),
        .wrfifo_wr_cnt  (wrfifo_wr_cnt),
        .rdfifo_clr     (rdfifo_clr),
        .rdfifo_clk     (ui_clk),
        .rdfifo_rden    (rdfifo_rden),
        .rdfifo_dout    (rdfifo_dout),
        .rdfifo_empty   (rdfifo_empty),
        .rdfifo_rd_cnt  (rdfifo_rd_cnt),
        .ddr3_dq        (ddr3_dq),
        .ddr3_dqs_n     (ddr3_dqs_n),
        .ddr3_dqs_p     (ddr3_dqs_p),
        .ddr3_addr      (ddr3_addr),
        .ddr3_ba        (ddr3_ba),
        .ddr3_ras_n     (ddr3_ras_n),
        .ddr3_cas_n     (ddr3_cas_n),
        .ddr3_we_n      (ddr3_we_n),
        .ddr3_reset_n   (ddr3_reset_n),
        .ddr3_ck_p      (ddr3_ck_p),
        .ddr3_ck_n      (ddr3_ck_n),
        .ddr3_cke       (ddr3_cke),
        .ddr3_cs_n      (ddr3_cs_n),
        .ddr3_dm        (ddr3_dm),
        .ddr3_odt       (ddr3_odt)
    );

    assign ui_clk = u_dut.u_mig_7series_0.ui_clk;

    //------------------------------------------------------------------
    // 阶段 1：写
    //------------------------------------------------------------------
    integer wr_idx = 0;

    always @(posedge ui_clk) begin
        if (ddr3_init_done && !wrfifo_full && (wr_idx < NPIX)) begin
            wrfifo_wren <= 1'b1;
            wrfifo_din  <= wr_idx[15:0] ^ 16'h5A5A;
            wr_idx      <= wr_idx + 1;
        end else begin
            wrfifo_wren <= 1'b0;
        end
    end

    //------------------------------------------------------------------
    // 阶段 2：读 + 比对
    //------------------------------------------------------------------
    integer rd_idx = 0;
    integer i;
    integer errs   = 0;
    reg     rden_d = 1'b0;

    always @(posedge ui_clk) begin
        rdfifo_rden <= !rdfifo_empty && (rd_idx < NPIX);
        rden_d      <= rdfifo_rden;

        if (rden_d && (rd_idx < NPIX)) begin
            if (rdfifo_dout !== (rd_idx[15:0] ^ 16'h5A5A)) begin
                errs = errs + 1;
                if (errs <= 10)
                    $display("[%0d ns] ERROR 第 %0d 个像素：读到 %h，期望 %h",
                             $time, rd_idx, rdfifo_dout, rd_idx[15:0] ^ 16'h5A5A);
            end
            rd_idx = rd_idx + 1;
        end
    end

    //------------------------------------------------------------------
    // 激励
    //------------------------------------------------------------------
    initial begin
        ddr3_rst_n = 1'b0;
        repeat (20) @(posedge sys_clk);
        ddr3_rst_n = 1'b1;
        $display("[%0d ns] 复位释放，等 MIG 替身校准", $time);

        wait (ddr3_init_done === 1'b1);
        $display("[%0d ns] init_done 拉高，开始灌 %0d 个像素", $time, NPIX);

        // 等写侧全部搬进 DDR3（wrfifo 空 = 数据都出去了）
        wait ((wr_idx == NPIX) && (wrfifo_wr_cnt[10:0] == 11'd0));
        repeat (20) @(posedge ui_clk);
        $display("[%0d ns] 写侧完成：%0d 个像素已进 DDR3，放开读侧", $time, wr_idx);
        rdfifo_clr <= 1'b0;
    end

    //------------------------------------------------------------------
    // 收尾
    //------------------------------------------------------------------
    initial begin
        wait (rd_idx == NPIX);
        repeat (100) @(posedge ui_clk);
        $display("-----------------------------------------------------");
        for (i = 0; i < u_dut.u_mig_7series_0.aw_n && i < 8; i = i + 1)
            $display("  AXI 写地址[%0d] = %0d", i, u_dut.u_mig_7series_0.aw_log[i]);
        $display("写入 %0d 个像素，读出 %0d 个像素", wr_idx, rd_idx);
        if (errs == 0)
            $display("==== 通过：%0d 个像素经 FIFO→AXI→内存→AXI→FIFO 原样回来 ====", NPIX);
        else
            $display("==== 失败：共 %0d 个错误 ====", errs);
        $display("-----------------------------------------------------");
        $finish;
    end

    initial begin
        #2_000_000;
        $display("[%0d ns] ERROR 超时：写 %0d / 读 %0d", $time, wr_idx, rd_idx);
        $display("==== 失败：超时 ====");
        $finish;
    end

endmodule
