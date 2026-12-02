//=============================================================================
// 第 1 课 testbench：验证 led_flow 的移位节拍与 one-hot 特性
//  - 真实 50MHz 下 1 秒才移一位，仿真里把分频系数缩成 50，跑起来快
//=============================================================================
`timescale 1ns / 1ps

module tb_led_flow;

    localparam CLK_PERIOD = 20;     // 50 MHz
    localparam CNT_MAX    = 50;     // 仿真专用的分频系数

    reg        clk50m;
    reg        reset_n;
    wire [3:0] led;

    integer   errors = 0;
    integer   shifts = 0;
    reg [3:0] led_d  = 4'b0000;

    led_flow #(
        .CLK_FREQ ( CNT_MAX ),
        .LED_HZ   ( 1       )
    ) u_dut (
        .clk50m  ( clk50m  ),
        .reset_n ( reset_n ),
        .led     ( led     )
    );

    always #(CLK_PERIOD/2) clk50m = ~clk50m;

    initial begin
        $timeformat(-9, 0, " ns", 10);   // %t 统一按 ns 打印
        clk50m  = 1'b0;
        reset_n = 1'b0;
        #(CLK_PERIOD * 2);
        reset_n = 1'b1;
        // 留出 6 次移位的时间
        #(CLK_PERIOD * CNT_MAX * 6 + CLK_PERIOD * 4);
        $display("---- 结束：共 %0d 次移位，%0d 个错误 ----", shifts, errors);
        $finish;
    end

    // 每次 led 变化都打印，并检查是否始终 one-hot
    always @(led) begin
        if (reset_n) begin
            $display("%0t : led = %b", $time, led);
            if (led !== 4'b0001 && led !== 4'b0010 &&
                led !== 4'b0100 && led !== 4'b1000) begin
                $display("  ** ERROR: led 不是 one-hot：%b", led);
                errors = errors + 1;
            end
            if (led !== led_d) shifts = shifts + 1;
            led_d = led;
        end
    end

endmodule
