//=============================================================================
// 第 9 课：异步 FIFO 自检
//
//   * 两个时钟不同频、不同相：wclk 10 ns，rclk 13 ns（76.9 MHz）
//   * 写侧每 4 拍写 3 个，读侧每 3 拍读 2 个 —— 速度不匹配，FIFO 会时不时满/空
//   * 数据用递增的 16 位数，读出来必须和写进去的**顺序完全一致**
//   * 额外检查：满时写不进、空时读不出
//=============================================================================
`timescale 1ns / 1ps

module tb_async_fifo;

    localparam DW = 16;
    localparam AW = 4;              // 深度 16
    localparam NW = 500;            // 一共写 500 个数

    //------------------------------------------------------------------
    // 两个时钟
    //------------------------------------------------------------------
    reg wclk = 0, rclk = 0;
    always #5.0  wclk = ~wclk;      // 100 MHz
    always #6.5  rclk = ~rclk;      // 76.9 MHz

    reg wrst_n = 0, rrst_n = 0;

    reg          wen = 0;
    wire [DW-1:0] din;
    wire         wfull;

    reg          ren = 0;
    wire [DW-1:0] dout;
    wire         rempty;

    async_fifo #(.DW(DW), .AW(AW)) u_fifo (
        .wclk(wclk), .wrst_n(wrst_n), .wen(wen), .din(din), .wfull(wfull),
        .rclk(rclk), .rrst_n(rrst_n), .ren(ren), .dout(dout), .rempty(rempty)
    );

    //------------------------------------------------------------------
    // SVA 断言：绑到 FIFO 内部信号上（层次化引用，生产代码不用改）
    //------------------------------------------------------------------
    wire [2:0] chk_err;

    fifo_checker #(.AW(AW)) u_chk (
        .wclk  (wclk),   .wrst_n(wrst_n), .wen(wen), .wfull(wfull),
        .wbin  (u_fifo.wbin),
        .rclk  (rclk),   .rrst_n(rrst_n), .ren(ren), .rempty(rempty),
        .rbin  (u_fifo.rbin),
        .err_flags(chk_err)
    );
    //------------------------------------------------------------------
    // 写侧：每 4 拍写 3 个
    //------------------------------------------------------------------
    integer wcnt = 0;       // 已经"发起"的写次数
    integer wacc = 0;       // 被 FIFO 真正接收的次数
    integer wcyc = 0;

    // 数据组合驱动：wen 有效的那个周期，din 正好是"下一个要写的数"
    assign din = 16'h1000 + wcnt;

    always @(posedge wclk) begin
        if (!wrst_n) begin
            wen <= 0; wcyc <= 0;
        end else begin
            wcyc <= wcyc + 1;
            // 只有"想写 且 没满"才算一次真正的写；满了就跳过，数据不能丢
            wen <= (wcnt < NW) && (wcyc % 4 != 3) && !wfull;
            if (wen && !wfull) begin
                wcnt <= wcnt + 1;
                wacc <= wacc + 1;
            end
        end
    end

    //------------------------------------------------------------------
    // 读侧：每 3 拍读 2 个（比写慢一点，FIFO 会累积）
    //------------------------------------------------------------------
    integer rcyc = 0;
    integer rcnt = 0;       // 读出的个数
    integer errs = 0;
    reg     ren_d = 0;

    always @(posedge rclk) begin
        if (!rrst_n) begin
            ren <= 0; rcyc <= 0;
        end else begin
            rcyc <= rcyc + 1;
            ren  <= (rcyc % 3 != 2);
        end
    end

    // 标准 FIFO：ren 之后下一拍 dout 才有效；rdv 记录"上一拍确实读走了一笔"
    reg rdv = 0;
    always @(posedge rclk) begin
        rdv <= ren && !rempty;
        if (rrst_n && rdv) begin
            if (dout !== (16'h1000 + rcnt)) begin
                errs = errs + 1;
                if (errs <= 10)
                    $display("[%0d ns] ERROR 第 %0d 个：读到 %h，期望 %h",
                             $time, rcnt, dout, 16'h1000 + rcnt);
            end
            rcnt = rcnt + 1;
        end
    end

    //------------------------------------------------------------------
    // 满 / 空 的边界检查
    //------------------------------------------------------------------
    integer full_hits = 0, empty_hits = 0;
    always @(posedge wclk) if (wrst_n && wfull)  full_hits  = full_hits + 1;
    always @(posedge rclk) if (rrst_n && rempty) empty_hits = empty_hits + 1;

    // 满的时候还在写 = 丢掉数据（这里只统计，不判错，因为本来就是这么设计的）
    integer wr_while_full = 0;
    always @(posedge wclk) if (wrst_n && wfull && wen) wr_while_full = wr_while_full + 1;

    //------------------------------------------------------------------
    // 激励与收尾
    //------------------------------------------------------------------
    initial begin
        wrst_n = 0; rrst_n = 0;
        repeat (5) @(posedge wclk);
        wrst_n = 1;
        repeat (5) @(posedge rclk);
        rrst_n = 1;
        $display("[%0d ns] 复位释放：写 %0d 个数，wclk=100 MHz / rclk=76.9 MHz", $time, NW);
    end

    initial begin
        wait (rcnt == NW);
        repeat (100) @(posedge rclk);
        $display("-----------------------------------------------------");
        $display("写：发起 %0d 次，接收 %0d 次；FIFO 满 %0d 拍（其中带写 %0d 拍）",
                 wcnt, wacc, full_hits, wr_while_full);
        $display("读：读出 %0d 个；FIFO 空 %0d 拍", rcnt, empty_hits);
        $display("断言：P1(满时写) %0d / P2(空时读) %0d / P3(不超深度) %0d",
                 chk_err[0], chk_err[1], chk_err[2]);
        if (|chk_err) errs = errs + 1;
        if (rcnt !== NW) errs = errs + 1;
        if (errs == 0)
            $display("==== 通过：%0d 个数跨两个异步时钟原样搬过去，顺序一致 ====", NW);
        else
            $display("==== 失败：共 %0d 个错误 ====", errs);
        $display("-----------------------------------------------------");
        $finish;
    end

    initial begin
        #200_000;
        $display("[%0d ns] ERROR 超时：写 %0d(收 %0d) / 读 %0d", $time, wcnt, wacc, rcnt);
        $display("==== 失败：超时 ====");
        $finish;
    end

endmodule
