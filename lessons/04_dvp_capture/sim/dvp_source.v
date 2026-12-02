`timescale 1ns / 1ps

//=============================================================================
// 第 4 课：摄像头 DVP 时序模型（"会说话的摄像头"）
//
// 输出和 OV5640 一样的四根线：PCLK（外部给）、Vsync、Href、Data[7:0]。
// 一帧的格式（RGB565）：
//
//   Vs 脉冲 → 场消隐若干行 → HEIGHT 行有效行 → 每行：
//       Href 拉高 2*WIDTH 个 PCLK，每个 PCLK 送 1 个字节
//       偶数第 1 个字节是"高字节"，第 2 个是"低字节"
//       Href 拉低 HBLANK 个 PCLK
//
// 像素内容由 tb 通过 PAT_* 决定，本模块只负责"时序 + 字节流"。
//=============================================================================
module dvp_source #(
    parameter WIDTH  = 16,   // 每行像素数
    parameter HEIGHT = 8,    // 每帧行数
    parameter HBLANK = 20,   // 行消隐（PCLK 个数）
    parameter VBLANK = 10,   // 场消隐（行数）
    parameter FRAMES = 12,   // 发多少帧
    parameter VS_W   = 4     // Vs 脉冲宽度（PCLK 个数）
)(
    input  wire       PCLK,
    input  wire       rst,      // 高有效，和 DUT 同源
    output reg        Vsync,
    output reg        Href,
    output reg  [7:0] Data,
    output reg        frame_done   // 所有帧发完 = 1（不自己 $finish，交给 tb 收尾）
);

    integer frame, y, x;

    // 像素内容：高字节 = 0x40 + 行号，低字节 = 0x80 + 列号
    function [7:0] byte_hi(input integer yy); byte_hi = 8'h40 + yy[7:0]; endfunction
    function [7:0] byte_lo(input integer xx); byte_lo = 8'h80 + xx[7:0]; endfunction

    initial begin
        Vsync = 1'b0;
        Href  = 1'b0;
        Data  = 8'h00;

        // 等复位释放
        wait (rst == 1'b0);
        repeat (5) @(posedge PCLK);

        for (frame = 0; frame < FRAMES; frame = frame + 1) begin
            //---------------- 场同步脉冲 ----------------
            Vsync = 1'b1;
            repeat (VS_W) @(posedge PCLK);
            Vsync = 1'b0;

            //---------------- 场消隐 ----------------
            Href = 1'b0;
            Data = 8'h00;
            repeat (VBLANK * 2) @(posedge PCLK);

            //---------------- 有效行 ----------------
            for (y = 0; y < HEIGHT; y = y + 1) begin
                Href = 1'b1;
                for (x = 0; x < WIDTH; x = x + 1) begin
                    Data = byte_hi(y);   @(posedge PCLK);
                    Data = byte_lo(x);   @(posedge PCLK);
                end
                Href = 1'b0;
                Data = 8'h00;
                repeat (HBLANK) @(posedge PCLK);
            end
        end

        $display("[%0d ns] dvp_source：%0d 帧发完", $time, FRAMES);
        frame_done = 1'b1;
    end

endmodule
