//=============================================================================
// 第 2 课：TFT 显示核心（不含 PLL，像素时钟由外部直接给）
//
//   clk_pix ──► colorbar_gen ──► disp_driver ──► TFT_hs/vs/de/rgb/clk
//
// 800x480@60Hz 需要 33.33 MHz 像素时钟；上板时由 tft_top_pll.v 里的 PLL 提供，
// 仿真时则由 testbench 直接产生，这样仿真里就不用带 IP 了。
//=============================================================================
module tft_top (
    input  wire        clk_pix,     // 像素时钟（33.33 MHz）
    input  wire        reset_n,     // 低有效复位

    output wire [15:0] TFT_rgb,     // RGB565
    output wire        TFT_hs,      // 行同步
    output wire        TFT_vs,      // 场同步
    output wire        TFT_de,      // 数据使能
    output wire        TFT_clk,     // 像素时钟输出（给屏）
    output wire        TFT_pwm      // 背光，1 = 点亮
);

    wire [15:0] pix_data;   // 像素数据
    wire        pix_req;    // 读请求（提前一拍）
    wire [11:0] h_addr;     // 行内坐标（本课不用，留给以后）
    wire [11:0] v_addr;     // 行号
    wire        frame_begin;// 每帧起始一个时钟的高脉冲

    //---------------- 彩条数据源 ----------------
    colorbar_gen #(
        .WIDTH   (800),
        .BAR_CNT (8)
    ) u_colorbar (
        .clk_pix (clk_pix),
        .rst_n   (reset_n),
        .req     (pix_req),
        .data    (pix_data)
    );

    //---------------- 显示时序驱动 ----------------
    disp_driver #(
        .AHEAD_CLK_CNT (1)      // 读请求比 DE 提前 1 拍，配 FIFO 读延迟
    ) u_disp_driver (
        .ClkDisp  (clk_pix),
        .Rst_n    (reset_n),

        .Data     (pix_data),
        .DataReq  (pix_req),

        .H_Addr   (h_addr),
        .V_Addr   (v_addr),
        .Disp_Sof (frame_begin),

        .Disp_HS  (TFT_hs),
        .Disp_VS  (TFT_vs),
        .Disp_Red (TFT_rgb[15:11]),
        .Disp_Green(TFT_rgb[10:5]),
        .Disp_Blue(TFT_rgb[4:0]),
        .Disp_DE  (TFT_de),
        .Disp_PCLK(TFT_clk)
    );

    assign TFT_pwm = 1'b1;      // 背光常亮

endmodule
