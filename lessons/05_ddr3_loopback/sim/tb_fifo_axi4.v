//=============================================================================
// 第 5 课：FIFO ↔ AXI4 双向搬运自检
//
//   ┌──────────────┐   AXI4 写   ┌──────────────┐
//   │ fifo_to_axi4 │────────────►│              │
//   └──────────────┘             │ axi_ram_model│
//   ┌──────────────┐   AXI4 读   │  ("假 DDR3") │
//   │ axi4_to_fifo │◄────────────│              │
//   └──────────────┘             └──────────────┘
//
//   testbench 负责喂"写 FIFO 侧"、收"读 FIFO 侧"，并逐拍比对。
//   两侧的 FIFO 用数组模拟，端口语义和真实 FIFO 一致（rdreq 后下一拍出数）。
//=============================================================================
`timescale 1ns / 1ps

module tb_fifo_axi4;

    parameter CLK_PERIOD = 10;         // 100 MHz
    parameter NBEAT      = 64;         // 一共搬 64 拍（每拍 16 字节 = 1 KB）

    reg clk = 1'b0;
    always #(CLK_PERIOD/2) clk = ~clk;

    reg reset = 1'b1;

    //==================================================================
    // AXI4 总线（两个 adapter 共用一条，一写一读）
    //==================================================================
    wire [3:0]   awid;   wire [27:0] awaddr;  wire [7:0] awlen;
    wire [2:0]   awsize; wire [1:0]  awburst; wire       awvalid;
    wire         awready;
    wire [127:0] wdata;  wire [15:0] wstrb;   wire       wlast, wvalid, wready;
    wire [3:0]   bid;    wire [1:0]  bresp;   wire       bvalid, bready;

    wire [3:0]   arid;   wire [27:0] araddr;  wire [7:0] arlen;
    wire [2:0]   arsize; wire [1:0]  arburst; wire       arvalid;
    wire         arready;
    wire [3:0]   rid;    wire [127:0] rdata;  wire [1:0] rresp;
    wire         rlast, rvalid, rready;

    // 未用的那些通道信号（adapter 内部固定输出，这里只是让它们有名字）
    wire        awlock, arlock;
    wire [3:0]  awcache, awqos, awregion, arcache, arqos, arregion;
    wire [2:0]  awprot, arprot;

    axi_ram_model #(
        .ADDR_WIDTH (28),
        .DATA_WIDTH (128),
        .ID_WIDTH   (4),
        .MEM_WORDS  (4096)
    ) u_ram (
        .clk (clk), .rst (reset),
        .awid (awid), .awaddr (awaddr), .awlen (awlen), .awvalid (awvalid), .awready (awready),
        .wdata (wdata), .wstrb (wstrb), .wlast (wlast), .wvalid (wvalid), .wready (wready),
        .bid (bid), .bresp (bresp), .bvalid (bvalid), .bready (bready),
        .arid (arid), .araddr (araddr), .arlen (arlen), .arvalid (arvalid), .arready (arready),
        .rid (rid), .rdata (rdata), .rresp (rresp), .rlast (rlast), .rvalid (rvalid), .rready (rready)
    );

    //==================================================================
    // 写侧：testbench 当 FIFO（rdreq 后一拍出数，和真实 FIFO 一致）
    //==================================================================
    reg  [127:0] wq [0:NBEAT-1];
    integer      wq_rd = 0;
    reg  [127:0] wr_fifo_dout;
    wire [5:0]   wr_fifo_cnt;
    wire         wr_fifo_rdreq;
    wire         wr_fifo_empty;

    assign wr_fifo_empty = (wq_rd >= NBEAT);
    assign wr_fifo_cnt   = (NBEAT - wq_rd > 63) ? 6'd63 : (NBEAT - wq_rd);

    always @(posedge clk) begin
        if (wr_fifo_rdreq && !wr_fifo_empty) begin
            wr_fifo_dout <= wq[wq_rd];
            wq_rd        <= wq_rd + 1;
        end
    end

    fifo_to_axi4 #(
        .WR_AXI_BYTE_ADDR_BEGIN (0),
        .WR_AXI_BYTE_ADDR_END   (8191),
        .AXI_DATA_WIDTH         (128),
        .AXI_ADDR_WIDTH         (28),
        .AXI_ID_WIDTH           (4),
        .AXI_ID                 (4'b0000),
        .AXI_BURST_LEN          (8'd31),
        .FIFO_ADDR_WIDTH        (6)
    ) u_wr (
        .clk           (clk),
        .reset         (reset),
        .addr_clr      (1'b0),
        .fifo_rdreq    (wr_fifo_rdreq),
        .fifo_rddata   (wr_fifo_dout),
        .fifo_empty    (wr_fifo_empty),
        .fifo_rd_cnt   (wr_fifo_cnt),
        .fifo_rst_busy (1'b0),
        .m_axi_awid    (awid),
        .m_axi_awaddr  (awaddr),
        .m_axi_awlen   (awlen),
        .m_axi_awsize  (awsize),
        .m_axi_awburst (awburst),
        .m_axi_awlock  (awlock),
        .m_axi_awcache (awcache),
        .m_axi_awprot  (awprot),
        .m_axi_awqos   (awqos),
        .m_axi_awregion(awregion),
        .m_axi_awvalid (awvalid),
        .m_axi_awready (awready),
        .m_axi_wdata   (wdata),
        .m_axi_wstrb   (wstrb),
        .m_axi_wlast   (wlast),
        .m_axi_wvalid  (wvalid),
        .m_axi_wready  (wready),
        .m_axi_bid     (bid),
        .m_axi_bresp   (bresp),
        .m_axi_bvalid  (bvalid),
        .m_axi_bready  (bready)
    );

    //==================================================================
    // 读侧：testbench 当 FIFO，顺便当"慢消费者"制造反压
    //==================================================================
    reg  [127:0] rq [0:63];            // 模拟 64 深的读 FIFO
    integer      rq_wr = 0, rq_rd = 0;
    reg  [1:0]   drain_div = 2'd0;
    wire [6:0]   rd_occ;
    wire [5:0]   rd_fifo_cnt;
    wire         rd_fifo_alfull;
    // 等重要：先让写通道把 NBEAT 拍全部写进内存，再允许读
    // （真实设计里读写地址是同一套"乒乓"指针，不会同时从 0 开始）
    wire         wr_done  = (u_ram.wr_beats >= NBEAT);
    assign rd_occ         = rq_wr - rq_rd;
    assign rd_fifo_cnt    = (!wr_done)               ? 6'd63 :
                            ((rd_occ > 7'd63)        ? 6'd63 : rd_occ[5:0]);
    assign rd_fifo_alfull = (rq_wr >= NBEAT) || (wr_done && (rd_occ >= 7'd60));
    wire         rd_fifo_wrreq;
    wire [127:0] rd_fifo_wrdata;

    always @(posedge clk) begin
        if (reset) begin
            rq_wr <= 0; rq_rd <= 0; drain_div <= 2'd0;
        end else begin
            if (rd_fifo_wrreq) begin
                rq[rq_wr[5:0]] <= rd_fifo_wrdata;
                rq_wr <= rq_wr + 1;
            end
            // 消费者：每 3 拍取一个（故意慢，制造反压）
            if (rq_rd < rq_wr) begin
                drain_div <= drain_div + 2'd1;
                if (drain_div == 2'd2) begin
                    if (rq[rq_rd[5:0]] !== wq[rq_rd]) begin
                        errs = errs + 1;
                        if (errs <= 10)
                            $display("[%0d ns] ERROR 第 %0d 拍：读到 %h，期望 %h",
                                     $time, rq_rd, rq[rq_rd[5:0]], wq[rq_rd]);
                    end
                    got     = got + 1;
                    rq_rd   <= rq_rd + 1;
                    drain_div <= 2'd0;
                end
            end else drain_div <= 2'd0;
        end
    end

    axi4_to_fifo #(
        .RD_AXI_BYTE_ADDR_BEGIN (0),
        .RD_AXI_BYTE_ADDR_END   (8191),
        .AXI_DATA_WIDTH         (128),
        .AXI_ADDR_WIDTH         (28),
        .AXI_ID_WIDTH           (4),
        .AXI_ID                 (4'b0000),
        .AXI_BURST_LEN          (8'd31),
        .FIFO_ADDR_WIDTH        (6)
    ) u_rd (
        .clk           (clk),
        .reset         (reset),
        .addr_clr      (1'b0),
        .fifo_wrreq    (rd_fifo_wrreq),
        .fifo_wrdata   (rd_fifo_wrdata),
        .fifo_alfull   (rd_fifo_alfull),
        .fifo_wr_cnt   (rd_fifo_cnt),
        .fifo_rst_busy (1'b0),
        .m_axi_arid    (arid),
        .m_axi_araddr  (araddr),
        .m_axi_arlen   (arlen),
        .m_axi_arsize  (arsize),
        .m_axi_arburst (arburst),
        .m_axi_arlock  (arlock),
        .m_axi_arcache (arcache),
        .m_axi_arprot  (arprot),
        .m_axi_arqos   (arqos),
        .m_axi_arregion(arregion),
        .m_axi_arvalid (arvalid),
        .m_axi_arready (arready),
        .m_axi_rid     (rid),
        .m_axi_rdata   (rdata),
        .m_axi_rresp   (rresp),
        .m_axi_rlast   (rlast),
        .m_axi_rvalid  (rvalid),
        .m_axi_rready  (rready)
    );

    //==================================================================
    // 收尾比对
    //==================================================================
    integer errs  = 0;
    integer got   = 0;
    integer i;

    always @(posedge clk) begin
        // 每"消费"一个就比对一次
        if (!reset && (rq_rd < rq_wr) && ($time % 30 == 0)) begin
            if (rq[rq_rd[5:0]] !== wq[rq_rd]) begin
                errs = errs + 1;
                if (errs <= 10)
                    $display("[%0d ns] ERROR 第 %0d 拍：读到 %h，期望 %h",
                             $time, rq_rd, rq[rq_rd[5:0]], wq[rq_rd]);
            end
            got = got + 1;
        end
    end

    initial begin
        reset = 1'b1;
        // 预置数据
        for (i = 0; i < NBEAT; i = i + 1)
            wq[i] = {4{32'hA5A5_0000 + i}};
        repeat (5) @(posedge clk);
        reset = 1'b0;
        $display("[%0d ns] 复位释放，开始搬 %0d 拍（每拍 16 字节）", $time, NBEAT);
    end

    initial begin
        wait (got == NBEAT);
        repeat (200) @(posedge clk);
        $display("-----------------------------------------------------");
        $display("AXI 上：写 %0d 拍，读 %0d 拍", u_ram.wr_beats, u_ram.rd_beats);
        $display("比对：共收 %0d 拍", got);
        if (got !== NBEAT) errs = errs + 1;
        if (errs == 0)
            $display("==== 通过：%0d 拍数据原样写进再读出，突发/地址/顺序全对 ====", NBEAT);
        else
            $display("==== 失败：共 %0d 个错误 ====", errs);
        $display("-----------------------------------------------------");
        $finish;
    end

    initial begin
        #200_000;
        $display("[%0d ns] ERROR 超时：写 %0d / 读 %0d 拍", $time, u_ram.wr_beats, u_ram.rd_beats);
        $display("==== 失败：超时 ====");
        $finish;
    end

endmodule
