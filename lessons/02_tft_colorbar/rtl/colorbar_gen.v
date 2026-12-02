//=============================================================================
// 第 2 课：彩条数据源
//
// 作用：替代「摄像头采集 + DDR3 缓存」这一段，直接给 disp_driver 喂 RGB565。
//
// 为什么这样写：
//   disp_driver 的 DataReq 是「提前一拍」的读请求（AHEAD_CLK_CNT=1），
//   DE 有效前 1 个时钟拉高；外部数据源必须在**下一个时钟**把该像素放到 Data 上。
//   这正好等于一个标准 FIFO 的读延迟（rden 拉高 → 下一拍 dout 有效），
//   所以本模块的时序和真实设计里的 rd_ddr3_fifo 完全一致，将来换成 FIFO
//   时上层一行都不用改。
//=============================================================================
module colorbar_gen #(
    parameter WIDTH   = 800,   // 每行有效像素数（要和 disp_parameter_cfg.v 一致）
    parameter BAR_CNT = 8      // 竖彩条条数，WIDTH 必须能被它整除
)(
    input  wire        clk_pix,
    input  wire        rst_n,
    input  wire        req,    // 来自 disp_driver 的 DataReq
    output reg  [15:0] data    // RGB565：{R[4:0], G[5:0], B[4:0]}
);

    localparam BAR_W = WIDTH / BAR_CNT;   // 每根彩条的宽度（800/8 = 100）

    //------------------------------------------------------------------
    // 行内像素序号：每来一个读请求加 1，满一行自动回零
    //   （每行恰好 WIDTH 个请求，所以不依赖 hcount/vcount 也能对齐）
    //------------------------------------------------------------------
    reg [11:0] x;

    always @(posedge clk_pix or negedge rst_n)
        if (!rst_n)   x <= 12'd0;
        else if (req) x <= (x == WIDTH - 1) ? 12'd0 : x + 12'd1;

    //------------------------------------------------------------------
    // 数据比请求晚一拍：本拍用「上一拍的 x」，也就是刚才被请求的那个像素
    //------------------------------------------------------------------
    always @(posedge clk_pix or negedge rst_n)
        if (!rst_n) data <= 16'h0000;
        else        data <= bar_color(x);

    //------------------------------------------------------------------
    // 条号 → 颜色。用比较链选条号，避免引入除法器。
    // 8 条标准彩条：白 黄 青 绿 品红 红 蓝 黑
    //------------------------------------------------------------------
    function [15:0] bar_color(input integer px);
        integer  i;
        reg [11:0] idx;
        begin
            idx = 12'd0;
            for (i = 1; i < BAR_CNT; i = i + 1)
                if (px >= i * BAR_W)
                    idx = i;             // 最后一个满足条件的 i 就是条号
            case (idx)
                12'd0:   bar_color = 16'hFFFF;  // 白
                12'd1:   bar_color = 16'hFFE0;  // 黄
                12'd2:   bar_color = 16'h07FF;  // 青
                12'd3:   bar_color = 16'h07E0;  // 绿
                12'd4:   bar_color = 16'hF81F;  // 品红
                12'd5:   bar_color = 16'hF800;  // 红
                12'd6:   bar_color = 16'h001F;  // 蓝
                default: bar_color = 16'h0000;  // 黑
            endcase
        end
    endfunction

endmodule
