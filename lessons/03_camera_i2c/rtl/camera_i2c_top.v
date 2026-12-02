//=============================================================================
// 第 3 课：上板顶层（50 MHz 板载时钟 → PLL 出 24 MHz 给摄像头 XCLK）
//
//   板载 50 MHz ──► pll ──► 24 MHz ──► camera_xclk
//                      └─► locked ──► 复位释放 + LED
//
//   初始化逻辑用 PLL 出来的 50 MHz（clk_out1）跑，i2c_control 的 SYS_CLOCK
//   默认就是 50_000_000，所以 SCL 频率才准；摄像头 XCLK 必须是 24 MHz，
//   OV5640 靠它才有内部时序去响应 SCCB，所以这课上板一定要过 PLL。
//
//   注意：不要拿板上原始 clk50m 直接去跑逻辑——那样 opt_design 会在
//   IBUF 和 PLL 之间塞一个 BUFG，综合后 DRC 报
//   [DRC REQP-1712] PLLE2_ADV 的 CLKIN1 必须由 clock capable IO 驱动。
//   主工程的做法也是这样：clk50m 只进 PLL，逻辑全吃 PLL 的输出。
//=============================================================================
module camera_i2c_top (
    input  wire       clk50m,       // 板载 50 MHz
    input  wire       reset_n,      // S4，低有效

    output wire       camera_sclk,  // SCCB 时钟
    inout  wire       camera_sdat,  // SCCB 数据（开漏，板上要上拉）
    output wire       camera_xclk,  // 摄像头主时钟 24 MHz

    output wire [3:0] led           // led[0]=PLL 锁定, led[1]=初始化完成
);

    wire pll_locked;
    wire clk50m_i;   // PLL 出的 50 MHz，给初始化逻辑用
    wire clk24m;     // PLL 出的 24 MHz，给摄像头 XCLK
    wire init_done;

    //------------------------------------------------------------------
    // PLL：50 MHz 输入，clk_out3 = 24 MHz
    //------------------------------------------------------------------
    pll u_pll (
        .clk_out1 (clk50m_i    ),
        .clk_out2 (            ),
        .clk_out3 (clk24m      ),
        .clk_out4 (            ),
        .clk_out5 (            ),
        .resetn   (reset_n     ),
        .locked   (pll_locked  ),
        .clk_in1  (clk50m      )
    );

    assign camera_xclk = clk24m;

    //------------------------------------------------------------------
    // 初始化：参数必须和顶层 ov5640_ddr3_tft 一致（800x480，RGB，不翻转不镜像）
    //------------------------------------------------------------------
    camera_init #(
        .CAMERA_TYPE     ("ov5640"),
        .IMAGE_TYPE      (0),
        .IMAGE_WIDTH     (800),
        .IMAGE_HEIGHT    (480),
        .IMAGE_FLIP_EN   (0),
        .IMAGE_MIRROR_EN (0)
    ) u_camera_init (
        .Clk         (clk50m_i),
        .Rst_n       (pll_locked & reset_n),
        .Init_Done   (init_done),
        .camera_rst_n(          ),   // 本课不接：模块内部固定输出 1
        .camera_pwdn (          ),   // 本课不接：模块内部固定输出 0
        .i2c_sclk    (camera_sclk),
        .i2c_sdat    (camera_sdat)
    );

    assign led = {2'b00, init_done, pll_locked};

endmodule
