//=============================================================================
// sobel3x3：2 行缓存 + 3×3 窗口 → |Gx|+|Gy| → 阈值 → 边缘位
// 延迟 3 拍，out_x/out_v 跟着一起移，方便后面 OSD 对齐。
//=============================================================================
module sobel3x3 #(
    parameter WIDTH = 800
)(
    input  wire        clk,
    input  wire        rst_n,
    input  wire        de,
    input  wire [7:0]  y,
    input  wire [15:0] x,
    input  wire [7:0]  thr,
    output reg         edge_px,
    output reg         edge_v,
    output reg  [15:0] edge_x
);
    reg [7:0] lb0 [0:WIDTH-1];      // 上一行
    reg [7:0] lb1 [0:WIDTH-1];      // 上上行
    reg [7:0] a1,a2,a3, b1,b2,b3, c1,c2,c3;

    integer k;
    initial begin
        for (k = 0; k < WIDTH; k = k + 1) begin lb0[k] = 0; lb1[k] = 0; end
    end

    // 窗口移位（c=当前行, b=上一行, a=上上行）
    always @(posedge clk) begin
        if (de) begin
            c1 <= c2; c2 <= c3; c3 <= y;
            b1 <= b2; b2 <= b3; b3 <= lb0[x];
            a1 <= a2; a2 <= a3; a3 <= lb1[x];
            lb1[x] <= lb0[x];
            lb0[x] <= y;
        end
    end

    // 梯度
    wire signed [11:0] gx = (c3 + 2*b3 + a3) - (c1 + 2*b1 + a1);
    wire signed [11:0] gy = (a1 + 2*a2 + a3) - (c1 + 2*c2 + c3);
    wire        [11:0] mag = (gx[11] ? -gx : gx) + (gy[11] ? -gy : gy);

    // 3 拍对齐
    reg [1:0] v_sr;
    reg [15:0] x_sr0, x_sr1, x_sr2;

    always @(posedge clk) begin
        v_sr  <= {v_sr[0], de};
        x_sr0 <= x; x_sr1 <= x_sr0; x_sr2 <= x_sr1;
        edge_v <= v_sr[1];
        edge_x <= x_sr2;
        edge_px <= (mag > {2'b00, thr, 2'b00});   // thr<<2，补偿 3×3 增益
    end
endmodule
