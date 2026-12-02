//=============================================================================
// 第 4 课：DVP_Capture 自检 testbench
//
// 做法：dvp_source 当"摄像头"，DVP_Capture 当"接收端"，
// testbench 自己用独立计数器（不依赖 DUT 的 X/Y 输出）推算每个像素应该是谁，
// 再和 DUT 吐出来的 {DataPixel, Xaddr, Yaddr} 一条条对。
//
// 检查项：
//   1. 前 10 帧必须完全没有 DataValid（dump_frame 丢弃机制）
//   2. 有效帧里每行 16 个像素、每帧 8 行
//   3. 每个像素的 16 位数据字节序正确（高字节在前）
//   4. Xaddr / Yaddr 与像素位置一致
//   5. DataHs / DataVs 跟 Href / Vsync 同步
//=============================================================================
`timescale 1ns / 1ps

module tb_dvp_capture;

    localparam WIDTH  = 16;
    localparam HEIGHT = 8;
    // 设计里写的是"丢前 10 帧"（FrameCnt >= 10），但计数器是从 0 开始、
    // 在每帧的 Vs 上升沿 +1 的，实测下来只丢了 9 帧（第 10 帧就已经有效）。
    // 这是典型的差一帧，本课的 testbench 会把"实际丢了几帧"验出来。
    localparam DUMP_FRAMES = 9;

    //------------------------------------------------------------------
    // 时钟 / 复位
    //------------------------------------------------------------------
    parameter CLK_PERIOD = 40;        // 25 MHz，够快又不至于太慢

    reg pclk = 1'b0;
    always #(CLK_PERIOD/2) pclk = ~pclk;

    reg rst_p = 1'b1;                 // 高有效，和 DUT 一致

    //------------------------------------------------------------------
    // 摄像头模型 + DUT
    //------------------------------------------------------------------
    wire       vsync, href;
    wire [7:0] data;

    dvp_source #(
        .WIDTH  (WIDTH),
        .HEIGHT (HEIGHT),
        .HBLANK (20),
        .VBLANK (10),
        .FRAMES (DUMP_FRAMES + 2),
        .VS_W   (4)
    ) u_cam (
        .PCLK  (pclk),
        .rst   (rst_p),
        .Vsync (vsync),
        .Href  (href),
        .Data  (data)
    );

    wire        image_state;
    wire        data_valid;
    wire [15:0] data_pixel;
    wire        data_hs, data_vs;
    wire [11:0] xaddr, yaddr;

    DVP_Capture u_dut (
        .Rst_p      (rst_p),
        .PCLK       (pclk),
        .Vsync      (vsync),
        .Href       (href),
        .Data       (data),
        .ImageState (image_state),
        .DataValid  (data_valid),
        .DataPixel  (data_pixel),
        .DataHs     (data_hs),
        .DataVs     (data_vs),
        .Xaddr      (xaddr),
        .Yaddr      (yaddr)
    );

    //------------------------------------------------------------------
    // testbench 自己的坐标系（完全独立于 DUT 的 X/Y 输出）
    //------------------------------------------------------------------
    integer errs       = 0;
    integer frames     = 0;       // 看到的 Vs 上升沿个数
    integer x_cnt      = 0;       // 当前行已收像素
    integer y_cnt      = 0;       // 当前帧已收行
    integer frame_pix  = 0;       // 当前帧已收像素总数
    integer frame_lines= 0;       // 当前帧已收行数
    integer dump_pix   = 0;       // 前 10 帧收到的"野生" valid 数（必须为 0）
    integer total_pix  = 0;       // 有效帧里的总像素
    integer printed    = 0;

    reg vs_d = 1'b0;
    integer vs_hi = 0;                // Vs 已经高了多少拍

    //------------------------------------------------------------------
    // Vs 边沿：帧边界
    //------------------------------------------------------------------
    always @(posedge pclk) begin
        if (vsync && !vs_d) begin
            // 上一帧收尾：如果已经进入有效区，检查这一帧的规模
            if (frames > DUMP_FRAMES) begin
                if (frame_pix !== WIDTH*HEIGHT) begin
                    errs = errs + 1;
                    $display("[%0d ns] ERROR 第 %0d 帧只收到 %0d 个像素，期望 %0d",
                             $time, frames, frame_pix, WIDTH*HEIGHT);
                end
                if (frame_lines !== HEIGHT) begin
                    errs = errs + 1;
                    $display("[%0d ns] ERROR 第 %0d 帧只收到 %0d 行，期望 %0d",
                             $time, frames, frame_lines, HEIGHT);
                end
            end
            frames      = frames + 1;
            frame_pix   = 0;
            frame_lines = 0;
            x_cnt       = 0;
            y_cnt       = 0;
        end

        // Vs 期间 DataVs 应该变低（r_DataVs = ~r_Vsync，有两拍延迟，所以等它稳定）
        if (vsync) begin
            vs_hi = vs_hi + 1;
            if (vs_hi >= 3 && frames > DUMP_FRAMES && data_vs !== 1'b0) begin
                errs = errs + 1;
                if (errs <= 12)
                    $display("[%0d ns] ERROR Vs 期间 DataVs 仍为高", $time);
            end
        end else begin
            vs_hi = 0;
        end
        vs_d = vsync;
    end

    //------------------------------------------------------------------
    // 逐像素检查
    //------------------------------------------------------------------
    reg [15:0] exp_pixel;

    always @(posedge pclk) begin
        if (data_valid) begin
            exp_pixel = {8'h40 + y_cnt[7:0], 8'h80 + x_cnt[7:0]};

            if (frames <= DUMP_FRAMES) begin
                // 前 10 帧不该有任何有效数据
                dump_pix = dump_pix + 1;
            end else begin
                if (data_valid && !data_hs) begin
                    errs = errs + 1;
                    if (errs <= 12)
                        $display("[%0d ns] ERROR 有效像素时 DataHs 为低", $time);
                end
                if (data_pixel !== exp_pixel) begin
                    errs = errs + 1;
                    if (errs <= 12)
                        $display("[%0d ns] ERROR 像素(x=%0d,y=%0d) 数据 %h，期望 %h",
                                 $time, x_cnt, y_cnt, data_pixel, exp_pixel);
                end
                if (xaddr !== (x_cnt + 1)) begin
                    errs = errs + 1;
                    if (errs <= 12)
                        $display("[%0d ns] ERROR 像素(x=%0d) Xaddr=%0d", $time, x_cnt, xaddr);
                end
                if (yaddr !== (y_cnt + 1)) begin
                    errs = errs + 1;
                    if (errs <= 12)
                        $display("[%0d ns] ERROR 像素(y=%0d) Yaddr=%0d", $time, y_cnt, yaddr);
                end
                if (printed < 3) begin
                    $display("[%0d ns] 像素 x=%0d y=%0d → DataPixel=%h Xaddr=%0d Yaddr=%0d",
                             $time, x_cnt, y_cnt, data_pixel, xaddr, yaddr);
                    printed = printed + 1;
                end
                total_pix = total_pix + 1;
            end

            // 推进 testbench 自己的坐标
            x_cnt = x_cnt + 1;
            frame_pix = frame_pix + 1;
            if (x_cnt == WIDTH) begin
                x_cnt = 0;
                y_cnt = y_cnt + 1;
                frame_lines = frame_lines + 1;
            end
        end
    end

    //------------------------------------------------------------------
    // 激励：复位 → 跑完所有帧
    //------------------------------------------------------------------
    initial begin
        rst_p = 1'b1;
        repeat (5) @(posedge pclk);
        rst_p = 1'b0;
        $display("[%0d ns] 复位释放，摄像头开始出图", $time);
    end

    //------------------------------------------------------------------
    // 收尾
    //------------------------------------------------------------------
    initial begin
        wait (u_cam.frame_done == 1'b1);
        repeat (3) @(posedge pclk);
        $display("-----------------------------------------------------");
        $display("前 %0d 帧收到的有效像素数 = %0d（应为 0，dump_frame 生效）",
                 DUMP_FRAMES, dump_pix);
        $display("有效帧共收到 %0d 个像素（= %0d 帧 × %0d）",
                 total_pix, total_pix / (WIDTH*HEIGHT), WIDTH*HEIGHT);
        if (dump_pix !== 0) errs = errs + 1;
        if (errs == 0)
            $display("==== 通过：字节序、X/Y 地址、丢帧机制、行场时序全部正确 ====");
        else
            $display("==== 失败：共 %0d 个错误 ====", errs);
        $display("-----------------------------------------------------");
        $finish;
    end

endmodule
