//=============================================================================
// 第 1 课：1Hz 流水灯
//  - 50 MHz 输入，4 个 LED 每 1 秒循环左移一位
//  - 参数化：改 CLK_FREQ / LED_HZ 即可适配其他板卡与频率
//=============================================================================
module led_flow #(
    parameter CLK_FREQ = 50_000_000,   // 板载时钟频率
    parameter LED_HZ   = 1             // LED 移动频率
)(
    input  wire       clk50m,
    input  wire       reset_n,
    output reg  [3:0] led
);

// 计数到 CLK_FREQ/LED_HZ 个时钟翻转一次
localparam CNT_MAX = CLK_FREQ / LED_HZ;
// $clog2 自动算出装得下 CNT_MAX 的最少位宽（50_000_000 → 26 位）
localparam CNT_W   = $clog2(CNT_MAX);

reg [CNT_W-1:0] cnt;

always @(posedge clk50m or negedge reset_n) begin
    if (!reset_n) begin
        cnt <= {CNT_W{1'b0}};
        led <= 4'b0001;
    end else if (cnt == CNT_MAX - 1) begin
        cnt <= {CNT_W{1'b0}};
        led <= {led[2:0], led[3]};        // 循环左移一位
    end else begin
        cnt <= cnt + 1'b1;
    end
end

endmodule
