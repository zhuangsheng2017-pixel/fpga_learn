//=============================================================================
// 第 9 课：异步 FIFO 的"断言"——用纯 Verilog 写（原因见 README）
//
// 为什么不用 SystemVerilog 的 assert property：
//   Vivado 2018.3 的 xsim 会报 [XSIM 43-4127] "System Verilog Assertion is not
//   supported yet for simulation"，并把整条语句忽略——断言**静默失效**，比没有更危险。
//   所以这里用过程式写法，保证在任何仿真器上都能跑。
//
// 检查三条性质：
//   P1 满的时候写不进去（写指针冻结）
//   P2 空的时候读不出来（读指针冻结）
//   P3 占用永远不超过深度
//=============================================================================
module fifo_checker #(
    parameter AW = 4
)(
    input  wire          wclk,
    input  wire          wrst_n,
    input  wire          wen,
    input  wire          wfull,
    input  wire [AW:0]   wbin,
    input  wire          rclk,
    input  wire          rrst_n,
    input  wire          ren,
    input  wire          rempty,
    input  wire [AW:0]   rbin,
    output reg  [2:0]    err_flags = 3'b000   // [0]=P1 [1]=P2 [2]=P3
);

    localparam DEPTH = 1 << AW;

    //------------------------------------------------------------------
    // P1 / P3：写侧
    //------------------------------------------------------------------
    reg        wfull_d;
    reg        wen_d;
    reg [AW:0] wbin_d;

    // 读指针是另一个时钟域的信号：**必须**先打两拍再用，
    // 否则会在它跳变的那一拍采到"混合值"，把占用算成负数（我在第一版就踩了这个坑）
    reg [AW:0] rbin_w1, rbin_w2;
    // 占用必须在"指针位宽"里算：放到 32 位上下文做减法会变成无符号负数
    wire [AW:0] occ = wbin - rbin_w2;
    always @(posedge wclk)
        {rbin_w2, rbin_w1} <= {rbin_w1, rbin};

    always @(posedge wclk) begin
        if (!wrst_n) begin
            wfull_d <= 0; wen_d <= 0; wbin_d <= 0;
        end else begin
            // 上一拍"满了还在写"，这一拍写指针就必须没动
            if (wfull_d && wen_d && (wbin !== wbin_d)) begin
                if (!err_flags[0]) $display("[%0d ns] ASSERT P1 违反：满的时候写指针动了", $time);
                err_flags[0] <= 1'b1;
            end
            // 占用不能超过深度
            // 只在读指针"连续两拍没变"时才检查占用：多比特信号跨域采样，
            // 跳变那一拍可能采到新旧混合值（甚至差一个回绕），会误报
            if ((rbin_w1 == rbin_w2) && (occ > DEPTH)) begin
                if (!err_flags[2]) $display("[%0d ns] ASSERT P3 违反：占用 %0d > 深度 %0d",
                                            $time, occ, DEPTH);
                err_flags[2] <= 1'b1;
            end
            wfull_d <= wfull; wen_d <= wen; wbin_d <= wbin;
        end
    end

    //------------------------------------------------------------------
    // P2：读侧
    //------------------------------------------------------------------
    reg        rempty_d;
    reg        ren_d;
    reg [AW:0] rbin_d;

    always @(posedge rclk) begin
        if (!rrst_n) begin
            rempty_d <= 0; ren_d <= 0; rbin_d <= 0;
        end else begin
            if (rempty_d && ren_d && (rbin !== rbin_d)) begin
                if (!err_flags[1]) $display("[%0d ns] ASSERT P2 违反：空的时候读指针动了", $time);
                err_flags[1] <= 1'b1;
            end
            rempty_d <= rempty; ren_d <= ren; rbin_d <= rbin;
        end
    end

endmodule
