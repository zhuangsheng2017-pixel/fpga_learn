//=============================================================================
// bin_op3：3×3 二值形态学（腐蚀 / 膨胀），输入是"每格 1 bit"的掩膜流
//   腐蚀：9 个邻居全为 1 → 1
//   膨胀：9 个邻居任一为 1 → 1
// 行缓存是位向量，宽 WDS（400 / 80 都行）
//=============================================================================
module bin_op3 #(
    parameter WDS = 400,
    parameter XW  = 10,
    parameter IS_ERODE = 1
)(
    input  wire          clk,
    input  wire          rst_n,
    input  wire          v,          // 输入有效
    input  wire          b,          // 输入位
    input  wire [XW-1:0] x,          // 输入列号
    output reg           out_v,
    output reg           out_b,
    output reg  [XW-1:0] out_x
);
    reg [WDS-1:0] lb0, lb1;          // 上一行、上上行
    reg t1,t2,t3, m1,m2,m3, c1,c2,c3;

    initial begin lb0 = 0; lb1 = 0; end

    always @(posedge clk) begin
        if (v) begin
            c1 <= c2; c2 <= c3; c3 <= b;
            m1 <= m2; m2 <= m3; m3 <= lb0[x];
            t1 <= t2; t2 <= t3; t3 <= lb1[x];
            lb1[x] <= lb0[x];
            lb0[x] <= b;
        end
        out_v <= v;
        out_x <= x;
        if (IS_ERODE)
            out_b <= c1 & c2 & c3 & m1 & m2 & m3 & t1 & t2 & t3;
        else
            out_b <= c1 | c2 | c3 | m1 | m2 | m3 | t1 | t2 | t3;
    end
endmodule
