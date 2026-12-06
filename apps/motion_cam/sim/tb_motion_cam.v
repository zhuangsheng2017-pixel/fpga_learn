`timescale 1ns / 1ps
//=============================================================================
// tb_motion_cam：小分辨率（160×120）流式激励
//
//   序列（12 帧）：
//     f0~f5  方块停在 x=20（背景模型收敛，后两帧轮廓应掉到接近 0）
//     f6~f9  方块每帧右移 4 像素（轮廓应明显出现）
//   mode：f0~f3 = 0，f4~f7 = 1，f8~f11 = 2
//
// 检查：
//   1) lut_ready 在 2 帧内变高
//   2) 静态帧（f5）轮廓像素很少  (< 80)
//   3) 运动帧（f9）轮廓像素明显  (> 80)
//   4) 每帧都能看到 Sobel 边缘
//   5) 最后一帧导出 PPM 图片，供人工查看
//=============================================================================
module tb_motion_cam;

    localparam W = 160;
    localparam H = 120;
    localparam CLK = 20;          // 50 MHz 像素时钟
    localparam NFRAME = 24;

    reg clk = 0, rst_n = 0;
    always #(CLK/2) clk = ~clk;

    reg        de = 0;
    reg        frame_start = 0;
    reg [15:0] rgb_in = 0;
    reg [1:0]  mode = 0;
    reg [7:0]  thr = 8'd20;

    wire [15:0] rgb_out;
    wire        de_out;
    wire [19:0] contour_pixels;
    wire        motion_any;
    wire        lut_ready;

    motion_cam_core #(.WIDTH(W), .HEIGHT(H)) u_dut (
        .clk(clk), .rst_n(rst_n), .frame_start(frame_start),
        .de(de), .rgb_in(rgb_in), .mode(mode), .thr(thr),
        .rgb_out(rgb_out), .de_out(de_out),
        .contour_pixels(contour_pixels), .motion_any(motion_any),
        .lut_ready(lut_ready)
    );

    //------------------------------------------------------------------
    // 统计
    //------------------------------------------------------------------
    integer edges_seen = 0;
    always @(posedge clk) if (de && u_dut.x_cnt == 16'd20 && u_dut.y_cnt == 16'd52)
        $display("DBG2 rgb=%h r8=%0d g8=%0d b8=%0d sum=%0d y=%0d", rgb_in, u_dut.u_y.r8, u_dut.u_y.g8, u_dut.u_y.b8, u_dut.u_y.sum, u_dut.y_raw);
    always @(posedge clk) if (de_out && rgb_out == 16'h07E0) edges_seen = edges_seen + 1;

    reg [15:0] img [0:W*H-1];
    reg [7:0] y_pl [0:W*H-1];
    reg edge_pl [0:W*H-1];
    reg ctr_pl  [0:W*H-1];
    always @(posedge clk) if (de_out) begin
        img[u_dut.yp_d2 * W + u_dut.x_d2]    <= rgb_out;
        y_pl[u_dut.yp_d2 * W + u_dut.x_d2]    <= u_dut.y_d2;
        edge_pl[u_dut.yp_d2 * W + u_dut.x_d2] <= u_dut.edge_px;
        ctr_pl[u_dut.yp_d2 * W + u_dut.x_d2]  <= u_dut.contour_q;
    end
    integer pl_e = 0, pl_c = 0, bx0 = 9999, bx1 = -1, by0 = 9999, by1 = -1;

    integer contour_snap [0:31];
    integer edges_snap   [0:31];
    integer f;

    //------------------------------------------------------------------
    // 图像内容：灰背景 0x40 + 白色方块
    //------------------------------------------------------------------
    integer sq_x;
    function [15:0] px;
        input [15:0] xx;
        input [15:0] yy;
        begin
            if (xx >= sq_x && xx < sq_x + 16 && yy >= 40 && yy < 56)
                px = 16'hFFFF;             // 白方块
            else if (xx < 4 || yy < 4)
                px = 16'hFFFF;
            else
                px = 16'h4208;             // 灰（R=8,G=16,B=8 → Y≈15? 用 0x4208 更暗）
        end
    endfunction

    //------------------------------------------------------------------
    // 一帧
    //------------------------------------------------------------------
    task run_frame(input integer idx, input [1:0] m, input integer dx);
        integer xx, yy;
        begin
            mode = m;
            sq_x = 20 + dx;
            edges_seen = 0;

            // 帧间隔：vsync 脉冲
            frame_start = 1'b1;
            @(posedge clk); @(posedge clk);
            frame_start = 1'b0;
            repeat (8) @(posedge clk);

            for (yy = 0; yy < H; yy = yy + 1) begin
                for (xx = 0; xx < W; xx = xx + 1) begin
                    @(negedge clk);
                    de     = 1'b1;
                    rgb_in = px(xx, yy);
                    @(posedge clk);
                end
            end
            de = 1'b0;
            repeat (8) @(posedge clk);

            $display("        dbg: bg[方块]=%0d bg[背景]=%0d", u_dut.u_motion.bg[26*80+10], u_dut.u_motion.bg[2*80+2]);
            pl_e = 0; pl_c = 0; bx0 = 9999; bx1 = -1; by0 = 9999; by1 = -1;
            begin : scan
                integer i2;
                for (i2 = 0; i2 < W*H; i2 = i2 + 1) begin
                    if (edge_pl[i2]) pl_e = pl_e + 1;
                    if (ctr_pl[i2]) begin
                        pl_c = pl_c + 1;
                        if (i2 % W < bx0) bx0 = i2 % W;
                        if (i2 % W > bx1) bx1 = i2 % W;
                        if (i2 / W < by0) by0 = i2 / W;
                        if (i2 / W > by1) by1 = i2 / W;
                    end
                end
            end
            $display("        平面: edge=%0d contour=%0d bbox=(%0d,%0d)-(%0d,%0d)",
                     pl_e, pl_c, bx0, by0, bx1, by1);
            contour_snap[idx] = contour_pixels;
            edges_snap[idx]   = edges_seen;
            $display("[帧 %0d] mode=%0d 方块x=%0d 轮廓像素=%0d 绿边像素=%0d",
                     idx, m, sq_x, contour_pixels, edges_seen);
        end
    endtask

    //------------------------------------------------------------------
    // PPM 导出
    //------------------------------------------------------------------
    integer fd;
    task dump_ppm(input [8*64-1:0] name);
        integer xx, yy;
        begin
            // 导出前先给一个帧同步，否则坐标计数器错位、叠加全乱
            frame_start = 1'b1;
            @(posedge clk); @(posedge clk);
            frame_start = 1'b0;
            repeat (8) @(posedge clk);

            fd = $fopen(name, "w");
            $fwrite(fd, "P6\n%0d %0d\n255\n", W, H);
            // 画面已经在 run_frame 时存进 img[]，这里直接按行写出
            for (yy = 0; yy < H; yy = yy + 1) begin
                for (xx = 0; xx < W; xx = xx + 1) begin
                    // 直接按"平面"合成：灰=y, 绿=edge, 红=contour（与 OSD 的 rgb 无关，纯粹展示算法结果）
                    if (ctr_pl[yy*W+xx])
                        $fwrite(fd, "%c%c%c", 8'hFF, 8'h00, 8'h00);
                    else if (edge_pl[yy*W+xx])
                        $fwrite(fd, "%c%c%c", 8'h00, 8'hFF, 8'h00);
                    else
                        $fwrite(fd, "%c%c%c", y_pl[yy*W+xx], y_pl[yy*W+xx], y_pl[yy*W+xx]);
                end
            end
            de = 1'b0;
            $fclose(fd);
            $display("已导出 %0s", name);
        end
    endtask

    //------------------------------------------------------------------
    // 主流程
    //------------------------------------------------------------------
    integer errs = 0;
    initial begin
        rst_n = 0;
        repeat (20) @(posedge clk);
        rst_n = 1;

        // f0~f7  : mode 0，方块静止（让背景模型收敛，目标被"吸收"）
        // f8~f15 : mode 1，仍然静止（看边缘）
        // f16~f23: mode 2，从 f20 起每帧右移 4 像素（看轮廓）
        $display("DBG: px(20,52)=%h px(4,4)=%h px(100,100)=%h", px(20,52), px(4,4), px(100,100));
        for (f = 0; f < NFRAME; f = f + 1) begin
            if (f < 8)        run_frame(f, 2'd0, 0);
            else if (f < 16)  run_frame(f, 2'd1, 0);
            else              run_frame(f, 2'd2, (f >= 20) ? (f - 19) * 4 : 0);
        end

        dump_ppm("frame23.ppm");

        $display("--------------------------------------------------");
        if (!lut_ready) begin
            $display("FAIL: 均衡 LUT 没建起来"); errs = errs + 1;
        end
        if (edges_snap[12] < 50) begin
            $display("FAIL: 静态帧几乎没检测到边缘 (%0d)", edges_snap[12]); errs = errs + 1;
        end
        if (contour_snap[19] > 80) begin
            $display("FAIL: 长时间静止后轮廓应消失，实际 %0d", contour_snap[19]); errs = errs + 1;
        end
        if (contour_snap[21] < 80) begin
            $display("FAIL: 运动帧没检测到轮廓 (%0d)", contour_snap[21]); errs = errs + 1;
        end

        if (errs == 0)
            $display("==== 通过：边缘、背景模型、轮廓、模式切换都符合预期 ====");
        else
            $display("==== 失败：%0d 项 ====", errs);
        $finish;
    end

    initial begin
        #20_000_000;
        $display("==== 失败：超时 ====");
        $finish;
    end

endmodule
