//=============================================================================
// motion_detect：2×2 下采样 → 背景模型 → 差分 → 形态学 → 轮廓
//
//   bg 更新：bg ← bg + (Y − bg)/8     （IIR，静止目标 1~2 秒被吸收）
//   mask   ：|Y − bg| > thr
//   轮廓   ：开运算（腐蚀→膨胀）后取形态学梯度（膨胀 − 腐蚀）
//
// 轮廓写到 CT 里，OSD 按 (x>>1, y>>1) 读，2×2 放大。
//=============================================================================
module motion_detect #(
    parameter WIDTH  = 800,
    parameter HEIGHT = 480,
    parameter DS     = 2
)(
    input  wire        clk,
    input  wire        rst_n,
    input  wire        de,
    input  wire [7:0]  y,
    input  wire [15:0] x,
    input  wire [15:0] ypos,
    input  wire [7:0]  thr,
    input  wire        frame_end,
    // 轮廓查询（读口）
    input  wire [15:0] qx,
    input  wire [15:0] qy,
    output wire        contour_q,
    output reg  [19:0] contour_pixels,   // 本帧轮廓像素数（调试/断言用）
    output reg         motion_any
);
    localparam WDS = WIDTH  / DS;
    localparam HDS = HEIGHT / DS;
    localparam NC  = WDS * HDS;
    localparam XW  = 10;

    reg [7:0]  bg   [0:NC-1];
    reg        ct   [0:NC-1];        // 轮廓
    reg [1:0]  ctag [0:NC-1];        // 写入时的帧号（老帧自动失效，不用逐帧清零）
    reg [1:0]  frame_id = 2'd0;
    integer    dbg_cnt = 0;
    reg        mask_line [0:NC-1];   // 调试用（不可综合成 BRAM 也没关系，仿真用）

    //------------------------------------------------------------------
    // 1) 采样 + 背景模型 + 差分
    //------------------------------------------------------------------
    wire samp     = de && (x[0] == 1'b0) && (ypos[0] == 1'b0);
    wire [XW-1:0] cx = x[15:1];
    wire [XW-1:0] cy = ypos[15:1];
    wire [31:0]   ci = cy * WDS + cx;

    // BRAM 式时序：第 1 拍给地址（读 bg），第 2 拍用读回的数据比较/回写。
    // 直接在同一拍"读-比-写"会把上一个格子的背景拿来比，是错的。
    reg [7:0]  bg_q;
    reg [7:0]  y_q;
    reg [31:0] ci_q;
    reg [XW-1:0] cx_q, cy_q;
    reg        samp_q;

    always @(posedge clk) begin
        samp_q <= samp;
        if (samp) begin
            bg_q <= bg[ci];
            y_q  <= y;
            ci_q <= ci;
            cx_q <= cx;
            cy_q <= cy;
        end
    end

    reg        m0_v;
    reg        m0_b;
    reg [XW-1:0] m0_x, m0_y;
    reg [7:0]  bg_new;

    wire [7:0] d = (y_q > bg_q) ? (y_q - bg_q) : (bg_q - y_q);

    always @(posedge clk) begin
        if (samp_q) begin
            m0_v <= 1'b1;
            m0_x <= cx_q;
            m0_y <= cy_q;
            m0_b <= (d > thr);
            // IIR 背景：向当前值靠 1/8
            if (y_q > bg_q) bg_new = bg_q + ((y_q - bg_q) >> 3);
            else            bg_new = bg_q - ((bg_q - y_q) >> 3);
            bg[ci_q] <= bg_new;
            mask_line[ci_q] <= (d > thr);
        end else begin
            m0_v <= 1'b0;
        end
    end

    //------------------------------------------------------------------
    // 2) 形态学：开运算 → 梯度
    //------------------------------------------------------------------
    wire e1_v, e1_b, d1_v, d1_b, e2_v, e2_b, d2_v, d2_b;
    wire [XW-1:0] e1_x, d1_x, e2_x, d2_x;

    bin_op3 #(.WDS(WDS), .XW(XW), .IS_ERODE(1)) u_er1 (
        .clk(clk), .rst_n(rst_n), .v(m0_v), .b(m0_b), .x(m0_x),
        .out_v(e1_v), .out_b(e1_b), .out_x(e1_x));

    bin_op3 #(.WDS(WDS), .XW(XW), .IS_ERODE(0)) u_di1 (
        .clk(clk), .rst_n(rst_n), .v(e1_v), .b(e1_b), .x(e1_x),
        .out_v(d1_v), .out_b(d1_b), .out_x(d1_x));

    bin_op3 #(.WDS(WDS), .XW(XW), .IS_ERODE(0)) u_di2 (
        .clk(clk), .rst_n(rst_n), .v(d1_v), .b(d1_b), .x(d1_x),
        .out_v(d2_v), .out_b(d2_b), .out_x(d2_x));

    bin_op3 #(.WDS(WDS), .XW(XW), .IS_ERODE(1)) u_er2 (
        .clk(clk), .rst_n(rst_n), .v(d1_v), .b(d1_b), .x(d1_x),
        .out_v(e2_v), .out_b(e2_b), .out_x(e2_x));

    // 梯度 = 膨胀 − 腐蚀；只在膨胀有效时写
    wire ctr = d2_v && d2_b && !e2_b;
    wire [XW-1:0] ctr_x = d2_x;
    // 四级形态学各延迟 1 行，行号要跟着走
    reg [15:0] ypos_d1, ypos_d2, ypos_d3, ypos_d4;
    always @(posedge clk) begin
        ypos_d1 <= ypos; ypos_d2 <= ypos_d1; ypos_d3 <= ypos_d2; ypos_d4 <= ypos_d3;
    end
    // 形态学链的延迟是"cell 行"，不是像素行：4 级各延迟 1 个 cell 行（=2 像素行）
    wire [XW-1:0] ctr_y = ypos_d4[15:1] - 4;

    always @(posedge clk) begin
        if (ctr) begin
            if (ctr_y < HDS && dbg_cnt < 5) begin
                $display("        [ctr] x=%0d y=%0d idx=%0d", ctr_x, ctr_y, ctr_y * WDS + ctr_x);
                dbg_cnt <= dbg_cnt + 1;
            end
            ct[ctr_y * WDS + ctr_x]   <= 1'b1;
            ctag[ctr_y * WDS + ctr_x] <= frame_id;
            contour_pixels <= contour_pixels + 1'b1;
            motion_any     <= 1'b1;
        end
        if (frame_end) begin
            contour_pixels <= 20'd0;
            motion_any     <= 1'b0;
            frame_id       <= frame_id + 2'd1;
        end
    end

    //------------------------------------------------------------------
    // 3) 查询口（OSD 用）
    //------------------------------------------------------------------
    wire [31:0] qi = (qy[15:1]) * WDS + qx[15:1];
    // 显示侧用"上一帧"的轮廓：本帧的轮廓要等形态学 4 级流水走完才写得进来，
    // 直接读当前帧会读到还没写的格子（这就是之前轮廓残缺、位置偏的根因）。
    reg [3:0] dbg_q = 0;
    always @(posedge clk) if (contour_q && dbg_q < 5 && qx < WIDTH) begin
        $display("        [q] x=%0d y=%0d qi=%0d", qx, qy, qi);
        dbg_q <= dbg_q + 1;
    end
    // 视频已延迟 8 行，写与读同属一帧：读"本帧"即可
    assign contour_q = ct[qi] && (ctag[qi] == frame_id);

    integer i;
    initial begin
        for (i = 0; i < NC; i = i + 1) begin bg[i] = 0; ct[i] = 0; ctag[i] = 0; mask_line[i] = 0; end
        contour_pixels = 0;
        motion_any = 0;
    end
endmodule
