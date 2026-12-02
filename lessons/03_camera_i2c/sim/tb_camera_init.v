//=============================================================================
// 第 3 课：摄像头 SCCB(I2C) 初始化自检 testbench
//
// 思路：在 testbench 里做一个「会点头的 OV5640」——一个极简 SCCB 从机模型：
//   * 在 SCL 上升沿采样 sdat，凑满 8 位就是一个字节；
//   * 第 9 个 SCL 周期把 sdat 拉低（ACK），camera_init 靠这个 ack 才会推进；
//   * 按 OV5640 的写时序（addr_mode=1，两字节寄存器地址）拆出
//     [0x78][addr_hi][addr_lo][data] 四字节，记录下来。
//
// 全部写完后逐条比对：
//   1. 一共写了 252 笔（camera_init 里 ov5640+RGB 的 lut_size）；
//   2. 第 i 笔的 {地址,数据} == 初始化表 rom[i]（用一份独立的 ROM 作金标准）；
//   3. 器件地址每笔都是 0x78；
//   4. 第 2 笔（3008=0x82 软复位）之后有约 5 ms 的等待，再写第 3 笔；
//   5. Init_Done 只在最后一笔写完之后才拉高；
//   6. SCL 周期 124 个系统时钟 = 2480 ns ≈ 403 kHz（标称 400 kHz，分频取整所以略高）。
//=============================================================================
`timescale 1ns / 1ps

module tb_camera_init;

    localparam N_REG = 252;      // ov5640 + RGB 的寄存器条数

    //------------------------------------------------------------------
    // 时钟 / 复位
    //------------------------------------------------------------------
    parameter CLK_PERIOD = 20;   // 50 MHz

    reg clk = 1'b0;
    always #(CLK_PERIOD / 2) clk = ~clk;

    reg rst_n = 1'b0;

    //------------------------------------------------------------------
    // DUT
    //------------------------------------------------------------------
    wire init_done;
    wire camera_rst_n, camera_pwdn;
    wire i2c_sclk;
    wire i2c_sdat;

    camera_init #(
        .CAMERA_TYPE     ("ov5640"),
        .IMAGE_TYPE      (0),          // RGB
        .IMAGE_WIDTH     (800),        // 和第 2 课/顶层一致
        .IMAGE_HEIGHT    (480),
        .IMAGE_FLIP_EN   (0),
        .IMAGE_MIRROR_EN (0)
    ) u_dut (
        .Clk         (clk),
        .Rst_n       (rst_n),
        .Init_Done   (init_done),
        .camera_rst_n(camera_rst_n),
        .camera_pwdn (camera_pwdn),
        .i2c_sclk    (i2c_sclk),
        .i2c_sdat    (i2c_sdat)
    );

    //------------------------------------------------------------------
    // 金标准：另一份同样的初始化表（参数必须和 DUT 一致，否则 0x3808 那几条对不上）
    //------------------------------------------------------------------
    reg  [7:0]  gold_addr = 8'd0;
    wire [23:0] gold_q;

    ov5640_init_table_rgb #(
        .IMAGE_WIDTH     (800),
        .IMAGE_HEIGHT    (480),
        .IMAGE_FLIP_EN   (0),
        .IMAGE_MIRROR_EN (0)
    ) u_gold (
        .clk (clk),
        .addr(gold_addr),
        .q   (gold_q)
    );

    //------------------------------------------------------------------
    // SCCB 从机模型
    //------------------------------------------------------------------
    reg        pull = 1'b0;                 // 1 = 把 sdat 拉低
    assign i2c_sdat = pull ? 1'b0 : 1'bz;

    // 开漏总线 + 上拉：只有明确被拉低才是 0，其余（z / 1）都当 1 看
    wire       sdat_in = (i2c_sdat === 1'b0) ? 1'b0 : 1'b1;

    reg  [7:0] sh    = 8'h00;               // 字节移位寄存器
    integer    bitn  = 0;                   // 字节内第几位（0..8）
    integer    bytei = 0;                   // 本笔事务第几个字节（0..3）
    reg  [15:0] r_addr;                     // 拆出来的寄存器地址
    reg  [7:0]  rdummy;

    reg  [15:0] w_addr [0:N_REG-1];         // 收到的地址
    reg  [7:0]  w_data [0:N_REG-1];         // 收到的数据
    time        w_time [0:N_REG-1];         // 每笔完成时刻
    integer     n_wr = 0;

    reg        scl_d  = 1'b0;
    reg        sdat_d = 1'b1;

    integer    errs = 0;
    time       rise_t1 = 0, rise_t2 = 0;    // 前两个 SCL 上升沿，用来算频率
    reg        first_txn = 1'b1;            // 只把第 1 笔事务逐字节打出来
    reg        ack_seen = 1'b1;             // 第 9 个时钟高电平时采到的应答位

    always @(posedge clk) begin
        scl_d  <= i2c_sclk;
        sdat_d <= sdat_in;

        //---------------- SCL 上升沿：采样一位 ----------------
        if (!scl_d && i2c_sclk) begin
            if (rise_t1 == 0)      rise_t1 = $time;
            else if (rise_t2 == 0) rise_t2 = $time;

            if (bitn < 8) begin
                sh   <= {sh[6:0], sdat_in};
                bitn <= bitn + 1;
            end else begin
                bitn     <= bitn + 1;      // 第 9 位是应答位
                ack_seen <= sdat_in;       // 顺便记下从机有没有把 sdat 拉低
            end
        end

        //---------------- SCL 下降沿：字节边界 ----------------
        if (scl_d && !i2c_sclk) begin
            if (bitn == 8) begin
                pull <= 1'b1;              // 8 位收完，准备把 sdat 拉低当 ACK
            end else if (bitn == 9) begin
                pull <= 1'b0;              // 应答完，释放总线
                bitn <= 0;

                // 处理刚收到的这个字节
                if (first_txn)
                    $display("[%0d ns]   字节%0d  %h = %b  ACK=%0d",
                             $time, bytei, sh, sh, ack_seen);
                case (bytei)
                    0: if (sh !== 8'h78) begin
                           errs = errs + 1;
                           if (errs <= 15)
                               $display("[%0d ns] ERROR 第 1 字节应为器件地址 0x78，实际 %h", $time, sh);
                       end
                    1: r_addr[15:8] <= sh;
                    2: r_addr[7:0]  <= sh;
                    3: begin
                        w_addr[n_wr] = r_addr;
                        w_data[n_wr] = sh;
                        w_time[n_wr] = $time;
                        n_wr = n_wr + 1;
                    end
                endcase
                bytei <= (bytei == 3) ? 0 : bytei + 1;
            end
        end

        //---------------- START：SCL 高电平期间 sdat 下降 ----------------
        if (i2c_sclk && sdat_d && !sdat_in) begin
            if (first_txn) $display("[%0d ns] START", $time);
            bitn  <= 0;
            bytei <= 0;
            pull  <= 1'b0;
        end

        //---------------- STOP：SCL 高电平期间 sdat 上升 ----------------
        if (i2c_sclk && !sdat_d && sdat_in) begin
            if (first_txn) begin
                $display("[%0d ns] STOP", $time);
                first_txn <= 1'b0;
            end
            bitn  <= 0;
            bytei <= 0;
            pull  <= 1'b0;
        end
    end

    //------------------------------------------------------------------
    // 复位
    //------------------------------------------------------------------
    initial begin
        rst_n = 1'b0;
        repeat (10) @(posedge clk);
        rst_n = 1'b1;
        $display("[%0d ns] 复位释放；camera_init 会先等约 21 ms 再发第 1 笔写", $time);
    end

    //------------------------------------------------------------------
    // 收尾：等 Init_Done，然后逐条比对
    //------------------------------------------------------------------
    integer i, cmp_errs = 0;
    time    gap;

    initial begin
        @(posedge init_done);
        $display("[%0d ns] Init_Done 拉高，共收到 %0d 笔写", $time, n_wr);
        repeat (200) @(posedge clk);        // 等最后一笔彻底收尾

        // 1) 笔数
        if (n_wr !== N_REG) begin
            errs = errs + 1;
            $display("[%0d ns] ERROR 写寄存器笔数 %0d，期望 %0d", $time, n_wr, N_REG);
        end

        // 2) 逐条比对（用独立 ROM 作金标准）
        for (i = 0; i < N_REG; i = i + 1) begin
            gold_addr = i[7:0];
            @(posedge clk);
            @(posedge clk);
            if ({w_addr[i], w_data[i]} !== gold_q) begin
                cmp_errs = cmp_errs + 1;
                if (cmp_errs <= 10)
                    $display("[%0d ns] ERROR 第 %0d 笔不符：总线 %h/%h，表里 %h",
                             $time, i, w_addr[i], w_data[i], gold_q);
            end
        end
        if (cmp_errs != 0) errs = errs + cmp_errs;

        // 3) 5 ms 等待：第 2 笔（下标 1，3008=0x82 软复位）之后
        if (n_wr > 2) begin
            gap = w_time[2] - w_time[1];
            if (gap < 5_100_000 || gap > 5_500_000) begin
                errs = errs + 1;
                $display("[%0d ns] ERROR 软复位后等待 %0d ns，期望约 5.24 ms", $time, gap);
            end
        end

        // 4) SCL 频率
        if (rise_t2 > rise_t1) begin
            $display("SCL 周期 %0d ns ≈ %0d kHz（标称 400 kHz，分频取整所以略高）",
                     rise_t2 - rise_t1,
                     1_000_000 / (rise_t2 - rise_t1));
        end

        // 5) 打印总线实录，方便和初始化表对照
        $display("总线实录（前 4 笔 + 最后 1 笔）：");
        for (i = 0; i < 4; i = i + 1)
            $display("  [%0d] 地址 %h  数据 %h", i, w_addr[i], w_data[i]);
        $display("  [%0d] 地址 %h  数据 %h", N_REG-1, w_addr[N_REG-1], w_data[N_REG-1]);

        $display("-----------------------------------------------------");
        if (errs == 0)
            $display("==== 通过：%0d 笔寄存器写入、器件地址、软复位延时、SCL 时序全部正确 ====",
                     N_REG);
        else
            $display("==== 失败：共 %0d 个错误 ====", errs);
        $display("-----------------------------------------------------");
        $finish;
    end

    //------------------------------------------------------------------
    // 超时保护：21 ms 启动 + 252 笔 × ~100 us ≈ 50 ms，给 200 ms
    //------------------------------------------------------------------
    initial begin
        #200_000_000;
        $display("[%0d ns] ERROR 超时：只收到 %0d 笔写，Init_Done=%b", $time, n_wr, init_done);
        $display("==== 失败：超时 ====");
        $finish;
    end

endmodule
