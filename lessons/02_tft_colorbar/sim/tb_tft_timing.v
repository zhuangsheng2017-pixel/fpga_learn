//=============================================================================
// 第 2 课：TFT 时序自检 testbench
//
// 检查项（全部按「时钟拍数」比较，不依赖具体频率）：
//   1. 行周期   = H_Total_Time（1056 拍）
//   2. 行同步低电平宽度 = H_Sync_Time（128 拍）
//   3. 每行 DE 高电平拍数 = 有效宽度（800），且 DE 只有一段、不会断开
//   4. 场周期   = V_Total_Time（525 行）
//   5. 每帧有效行数 = 有效高度（480），每帧 DE 总拍数 = 800x480
//   6. DE 有效的每个像素都等于对应彩条颜色（验数据通路对齐）
//   7. DE 无效时 RGB 必须是 0（黑屏，不能漏出花点）
//
// 期望值全部来自 disp_parameter_cfg.v 的宏，换个分辨率这套检查照样成立。
//=============================================================================
`timescale 1ns / 1ps
`include "disp_parameter_cfg.v"

module tb_tft_timing;

    //------------------------------------------------------------------
    // 时钟 / 复位
    //   30 ns = 33.33 MHz。只影响仿真耗时，不影响任何检查结果；
    //   想跑快一点可以把 CLK_PERIOD 改成 300（相当于 3.33 MHz）。
    //------------------------------------------------------------------
    parameter CLK_PERIOD = 30;

    reg clk_pix = 1'b0;
    always #(CLK_PERIOD / 2) clk_pix = ~clk_pix;

    reg rst_n = 1'b0;

    wire [15:0] TFT_rgb;
    wire TFT_hs, TFT_vs, TFT_de, TFT_clk, TFT_pwm;

    tft_top u_dut (
        .clk_pix (clk_pix),
        .reset_n (rst_n),
        .TFT_rgb (TFT_rgb),
        .TFT_hs  (TFT_hs),
        .TFT_vs  (TFT_vs),
        .TFT_de  (TFT_de),
        .TFT_clk (TFT_clk),
        .TFT_pwm (TFT_pwm)
    );

    //------------------------------------------------------------------
    // 期望值
    //------------------------------------------------------------------
    localparam integer H_TOTAL = `H_Total_Time;
    localparam integer H_SYNC  = `H_Sync_Time;
    localparam integer V_TOTAL = `V_Total_Time;
    localparam integer V_SYNC  = `V_Sync_Time;
    localparam integer WIDTH   = `H_Total_Time - `H_Sync_Time - `H_Back_Porch
                        - `H_Front_Porch - `H_Left_Border - `H_Right_Border;
    localparam integer HEIGHT  = `V_Total_Time - `V_Sync_Time - `V_Back_Porch
                        - `V_Front_Porch - `V_Top_Border - `V_Bottom_Border;
    localparam integer BAR_W   = WIDTH / 8;

    //------------------------------------------------------------------
    // 统计变量（都在同一个 always 里用阻塞赋值，避免竞争）
    //------------------------------------------------------------------
    integer errs       = 0;
    integer line_clk   = 0;   // 本行已过的时钟拍数
    integer line_hsl   = 0;   // 本行 HS 低电平拍数
    integer line_de    = 0;   // 本行 DE 高电平拍数
    integer pix        = 0;   // 行内像素序号
    integer frame_line = 0;   // 本帧已过行数
    integer frame_act  = 0;   // 本帧有效行数
    integer frame_vsl  = 0;   // 本帧 VS 低电平的行数
    integer frame_de   = 0;   // 本帧 DE 总拍数
    integer frames     = 0;   // 已完成的帧数
    integer de_done    = 0;   // 本行 DE 是否已经结束
    integer first_act_line_printed = 0;
    integer bnd_dumped   = 0;   // 第 99/100/101 列的边界实录只打一次
    integer guard      = 0;   // 复位释放后的预热计数，前几拍寄存器还是 X，先不检查

    reg hs_d = 1'b0;
    reg vs_d = 1'b0;

    //------------------------------------------------------------------
    // 彩条颜色（与 colorbar_gen.v 一一对应）
    //------------------------------------------------------------------
    function [15:0] exp_color(input integer p);
        integer idx;
        begin
            idx = p / BAR_W;
            case (idx)
                0: exp_color = 16'hFFFF;  // 白
                1: exp_color = 16'hFFE0;  // 黄
                2: exp_color = 16'h07FF;  // 青
                3: exp_color = 16'h07E0;  // 绿
                4: exp_color = 16'hF81F;  // 品红
                5: exp_color = 16'hF800;  // 红
                6: exp_color = 16'h001F;  // 蓝
                default: exp_color = 16'h0000;  // 黑
            endcase
        end
    endfunction

    task fail(input [1023:0] what, input integer got, input integer want);
        begin
            errs = errs + 1;
            if (errs <= 20)
                $display("[%0d ns] ERROR %0s: got %0d, want %0d", $time, what, got, want);
        end
    endtask

    //------------------------------------------------------------------
    // 行结束检查
    //------------------------------------------------------------------
    task check_line;
        begin
            // 第 1 行是复位后不完整的行，跳过
            if (frame_line > 0) begin
                if (line_clk !== H_TOTAL) fail("行周期(拍)", line_clk, H_TOTAL);
                if (line_hsl !== H_SYNC)  fail("HS 低电平(拍)", line_hsl, H_SYNC);
                if (line_de  !== 0 && line_de !== WIDTH)
                    fail("行内 DE(拍)", line_de, WIDTH);
                if (de_done && TFT_de) begin
                    errs = errs + 1;
                    $display("[%0d ns] ERROR DE 在一行里出现了两段", $time);
                end
            end
        end
    endtask

    //------------------------------------------------------------------
    // 主监视器：每个像素时钟采样一次
    //------------------------------------------------------------------
    always @(posedge clk_pix) begin
        if (!rst_n) begin
            line_clk = 0; line_hsl = 0; line_de = 0; pix = 0; de_done = 0;
            frame_line = 0; frame_act = 0; frame_vsl = 0; frame_de = 0; guard = 0;
            hs_d = 1'b0; vs_d = 1'b0;
        end else begin
            if (guard < 8) guard = guard + 1;

            //================ 1) 行边界：HS 上升沿 ================
            if (TFT_hs && !hs_d) begin
                check_line;
                frame_line = frame_line + 1;
                if (line_de != 0) frame_act = frame_act + 1;
                if (!TFT_vs)      frame_vsl = frame_vsl + 1;
                line_clk = 0; line_hsl = 0; line_de = 0; pix = 0; de_done = 0;
            end

            //================ 2) 场边界：VS 上升沿 ================
            if (TFT_vs && !vs_d) begin
                if (frames >= 1) begin          // 第 1 帧从复位中途开始，不算；从下一个完整帧开始比
                    if (frame_line !== V_TOTAL) fail("场周期(行)", frame_line, V_TOTAL);
                    if (frame_act  !== HEIGHT)  fail("有效行数",   frame_act,  HEIGHT);
                    if (frame_vsl  !== V_SYNC)  fail("VS 低电平行数", frame_vsl, V_SYNC);
                    if (frame_de   !== WIDTH*HEIGHT)
                        fail("整帧 DE 总拍数", frame_de, WIDTH*HEIGHT);
                    $display("[%0d ns] 完整帧统计：行数=%0d 有效行=%0d VS 消隐行=%0d DE 总拍数=%0d",
                             $time, frame_line, frame_act, frame_vsl, frame_de);
                end
                frames = frames + 1;
                frame_line = 0; frame_act = 0; frame_vsl = 0; frame_de = 0;
            end

            //================ 3) 逐像素检查（复位后前几拍寄存器还是 X，跳过）====
            if (TFT_de && guard > 4) begin
                // DE 有效的像素必须等于对应彩条颜色
                if (TFT_rgb !== exp_color(pix)) begin
                    errs = errs + 1;
                    if (errs <= 20)
                        $display("[%0d ns] ERROR 像素 %0d 颜色 %h, 期望 %h",
                                 $time, pix, TFT_rgb, exp_color(pix));
                end
                if (pix == 0 && first_act_line_printed == 0 && frames >= 1) begin
                    $display("[%0d ns] 第一条有效行开始：DE 上升，首像素 = %h（白）",
                             $time, TFT_rgb);
                    first_act_line_printed = 1;
                end
                // 彩条在 100 列处由白变黄，用这 3 拍看数据有没有错位
                if (frames >= 1 && !bnd_dumped &&
                    (pix == 99 || pix == 100 || pix == 101)) begin
                    $display("   第 %0d 列：rgb = %h", pix, TFT_rgb);
                    if (pix == 101) bnd_dumped = 1;
                end
                pix      = pix + 1;
                line_de  = line_de + 1;
                frame_de = frame_de + 1;
            end else begin
                if (line_de != 0) de_done = 1;
                // 消隐区必须是全黑
                if (guard > 4 && TFT_rgb !== 16'h0000) begin
                    errs = errs + 1;
                    if (errs <= 20)
                        $display("[%0d ns] ERROR 消隐区 RGB = %h，应为 0000", $time, TFT_rgb);
                end
            end

            //================ 4) 本拍计数 =================
            line_clk = line_clk + 1;
            if (!TFT_hs) line_hsl = line_hsl + 1;

            hs_d = TFT_hs;
            vs_d = TFT_vs;

            //================ 5) 收满一整帧就收工 =================
            if (frames >= 2) begin
                $display("-----------------------------------------------------");
                if (errs == 0)
                    $display("==== 通过：1 个完整帧（%0d 行 / %0d 行有效 / %0d 像素）时序与彩条全部正确 ====",
                             V_TOTAL, HEIGHT, WIDTH*HEIGHT);
                else
                    $display("==== 失败：共 %0d 个错误 ====", errs);
                $display("-----------------------------------------------------");
                $finish;
            end
        end
    end

    //------------------------------------------------------------------
    // 波形实录：第一条有效行刚开始时，把 req / data / DE / rgb 的流水打出来
    //   做法是存 6 拍历史，等 DE 第一次上升时回头把前 6 拍也打印出来
    //------------------------------------------------------------------
    reg [15:0] h_rgb [0:5];
    reg [15:0] h_dat [0:5];
    reg        h_de  [0:5];
    reg        h_req [0:5];
    reg        h_clk [0:5];
    integer    hi;
    reg        de_q   = 1'b0;
    reg        dumped = 1'b0;

    always @(posedge clk_pix) begin
        for (hi = 5; hi > 0; hi = hi - 1) begin
            h_rgb[hi] <= h_rgb[hi-1];
            h_dat[hi] <= h_dat[hi-1];
            h_de [hi] <= h_de [hi-1];
            h_req[hi] <= h_req[hi-1];
            h_clk[hi] <= h_clk[hi-1];
        end
        h_rgb[0] <= TFT_rgb;
        h_dat[0] <= u_dut.u_colorbar.data;
        h_de [0] <= TFT_de;
        h_req[0] <= u_dut.u_disp_driver.DataReq;
        h_clk[0] <= u_dut.u_colorbar.x;

        if (TFT_de && !de_q && !dumped && frames >= 1) begin
            $display("— 第一条有效行开头 7 拍（从上到下是时间先后）：");
            $display("   x(列号)  req  data   DE   rgb");
            for (hi = 5; hi >= 0; hi = hi - 1)
                $display("   %6d    %b   %h  %b   %h", h_clk[hi], h_req[hi], h_dat[hi],
                         h_de[hi], h_rgb[hi]);
            $display("   %6d    %b   %h  %b   %h   ← DE 上升的这一拍",
                     u_dut.u_colorbar.x, u_dut.u_disp_driver.DataReq,
                     u_dut.u_colorbar.data, TFT_de, TFT_rgb);
            dumped <= 1'b1;
        end
        de_q <= TFT_de;
    end



    //------------------------------------------------------------------
    // 激励：复位 10 拍后放开
    //------------------------------------------------------------------
    initial begin
        rst_n = 1'b0;
        repeat (10) @(posedge clk_pix);
        rst_n = 1'b1;
        $display("[%0d ns] 复位释放，开始监视 TFT 时序", $time);
    end

    //------------------------------------------------------------------
    // 超时保护：一整帧约 17 ms，给 100 ms 上限
    //------------------------------------------------------------------
    initial begin
        #100_000_000;
        $display("[%0d ns] ERROR 超时：没有收完完整帧", $time);
        $display("==== 失败：超时 ====");
        $finish;
    end

endmodule
