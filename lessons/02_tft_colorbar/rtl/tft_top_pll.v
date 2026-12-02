//=============================================================================
// 第 2 课：上板顶层（50 MHz 板载时钟 → PLL 出 33 MHz 像素时钟）
//
//   板载 50 MHz ──► pll ──► 33 MHz ──► tft_top ──► TFT 排针
//                      └──► locked ──► 复位释放 + LED
//
// 为什么必须过 PLL：
//   800x480@60Hz 的像素时钟是 1056 x 525 x 60 ≈ 33.3 MHz，
//   而板子上只有 50 MHz。50 MHz 直接当像素时钟会把刷新率抬到 90 Hz，
//   超出 5 寸屏的规格，所以先用 PLL 分频。
//=============================================================================
module tft_top_pll (
    input  wire        clk50m,      // 板载 50 MHz
    input  wire        reset_n,     // S4，低有效

    output wire [15:0] TFT_rgb,
    output wire        TFT_hs,
    output wire        TFT_vs,
    output wire        TFT_de,
    output wire        TFT_clk,
    output wire        TFT_pwm,

    output wire [3:0]  led          // led[0] = PLL 锁定
);

    wire pll_locked;
    wire clk33m;
    wire clk_disp;

    //------------------------------------------------------------------
    // PLL：50 MHz 输入 → 50 / 200 / 24 / 33 / 9 MHz
    // 本课只用 clk_out4（33 MHz）当像素时钟，其余输出留空
    //------------------------------------------------------------------
    pll u_pll (
        .clk_out1 (            ),   // 50 MHz
        .clk_out2 (            ),   // 200 MHz（给 MIG 用，本课不用）
        .clk_out3 (            ),   // 24 MHz（给摄像头 xclk）
        .clk_out4 (clk33m      ),   // 33 MHz（像素时钟）
        .clk_out5 (            ),   // 9 MHz（4.3 寸屏备用）
        .resetn   (reset_n     ),
        .locked   (pll_locked  ),
        .clk_in1  (clk50m      )
    );

    assign clk_disp = clk33m;
    assign led      = {3'b000, pll_locked};

    //------------------------------------------------------------------
    // 显示核心：PLL 锁定前一直复位，避免屏上出随机花屏
    //------------------------------------------------------------------
    tft_top u_tft_top (
        .clk_pix (clk_disp),
        .reset_n (pll_locked & reset_n),

        .TFT_rgb (TFT_rgb),
        .TFT_hs  (TFT_hs),
        .TFT_vs  (TFT_vs),
        .TFT_de  (TFT_de),
        .TFT_clk (TFT_clk),
        .TFT_pwm (TFT_pwm)
    );

endmodule
