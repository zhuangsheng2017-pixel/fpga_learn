//=============================================================================
// motion_cam_core：流式核心（不含 DDR3，便于独立仿真/验证）
//
//   写侧（原始 Y）：直方图统计、背景模型运动检测、形态学轮廓
//   读侧（显示）  ：均衡 LUT、Sobel、OSD 叠加
//
// 真实工程里，读侧接的是 DDR3 读出的"上一帧"，写侧接的是 DVP 采到的"当前帧"；
// 这里把两侧接成同一帧，是为了能在一个仿真里验证全部逻辑（差 1 帧不影响结论）。
//=============================================================================
module motion_cam_core #(
    parameter WIDTH  = 800,
    parameter HEIGHT = 480
)(
    input  wire        clk,
    input  wire        rst_n,
    input  wire        frame_start,     // vsync 上升沿
    input  wire        de,              // 像素有效
    input  wire [15:0] rgb_in,          // RGB565
    input  wire [1:0]  mode,
    input  wire [7:0]  thr,             // 运动阈值
    output wire [15:0] rgb_out,
    output wire        de_out,
    // 调试/断言
    output wire [19:0] contour_pixels,
    output wire        motion_any,
    output wire        lut_ready
);
    //------------------------------------------------------------------
    // 坐标计数
    //------------------------------------------------------------------
    reg [15:0] x_cnt, y_cnt;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            x_cnt <= 16'd0;
            y_cnt <= 16'd0;
        end else if (frame_start) begin
            x_cnt <= 16'd0;
            y_cnt <= 16'd0;
        end else if (de) begin
            if (x_cnt == WIDTH-1) begin
                x_cnt <= 16'd0;
                y_cnt <= y_cnt + 1'b1;
            end else begin
                x_cnt <= x_cnt + 1'b1;
            end
        end
    end

    //------------------------------------------------------------------
    // 8 行延迟：轮廓在形态学流水里滞后 4 个 cell 行，显示侧要等它
    //------------------------------------------------------------------
    wire [15:0] rgb_d, x_d8, y_d8;
    wire        de_d8;
    delay8 #(.WIDTH(WIDTH)) u_d8 (
        .clk(clk), .de(de), .din(rgb_in), .x(x_cnt), .y(y_cnt),
        .dout(rgb_d), .dv(de_d8), .dx(x_d8), .dy(y_d8)
    );

    //------------------------------------------------------------------
    // 灰度（两路：原始给运动检测，延迟后给显示）
    //------------------------------------------------------------------
    wire [7:0] y_raw, y_disp;
    rgb2y u_y (
        .r5(rgb_in[15:11]), .g6(rgb_in[10:5]), .b5(rgb_in[4:0]),
        .y(y_raw)
    );
    rgb2y u_yd (
        .r5(rgb_d[15:11]), .g6(rgb_d[10:5]), .b5(rgb_d[4:0]),
        .y(y_disp)
    );

    //------------------------------------------------------------------
    // 直方图 + 均衡 LUT
    //------------------------------------------------------------------
    wire [7:0] y_eq;
    hist_stat #(.WIDTH(WIDTH), .HEIGHT(HEIGHT)) u_hist (
        .clk(clk), .rst_n(rst_n),
        .de(de), .y(y_raw), .x(x_cnt),
        .frame_end(frame_start),
        .y_in(y_disp), .y_eq(y_eq),
        .lut_ready(lut_ready),
        .frame_mean()
    );

    //------------------------------------------------------------------
    // Sobel（在均衡后的灰度上做）
    //------------------------------------------------------------------
    wire        edge_px, edge_v;
    wire [15:0] edge_x;
    sobel3x3 #(.WIDTH(WIDTH)) u_sobel (
        .clk(clk), .rst_n(rst_n),
        .de(de_d8), .y(y_eq), .x(x_d8),
        .thr(8'd24),
        .edge_px(edge_px), .edge_v(edge_v), .edge_x(edge_x)
    );

    //------------------------------------------------------------------
    // 运动检测 + 轮廓（写侧，用原始 Y）
    //------------------------------------------------------------------
    wire contour_q;
    motion_detect #(.WIDTH(WIDTH), .HEIGHT(HEIGHT)) u_motion (
        .clk(clk), .rst_n(rst_n),
        .de(de), .y(y_raw), .x(x_cnt), .ypos(y_cnt),
        .thr(thr), .frame_end(frame_start),
        .qx(x_d8), .qy(y_d8),
        .contour_q(contour_q),
        .contour_pixels(contour_pixels),
        .motion_any(motion_any)
    );

    //------------------------------------------------------------------
    // OSD：Y 要延迟 3 拍与 Sobel 对齐
    //------------------------------------------------------------------
    reg [7:0]  y_d0, y_d1, y_d2;
    reg        de_d0, de_d1, de_d2;
    reg [15:0] x_d0, x_d1, x_d2, yp_d0, yp_d1, yp_d2;

    always @(posedge clk) begin
        y_d0 <= y_eq;    y_d1 <= y_d0;  y_d2 <= y_d1;
        de_d0 <= de_d8;  de_d1 <= de_d0; de_d2 <= de_d1;
        x_d0 <= x_d8;    x_d1 <= x_d0;  x_d2 <= x_d1;
        yp_d0 <= y_d8;   yp_d1 <= yp_d0; yp_d2 <= yp_d1;
    end

    osd_overlay #(.WIDTH(WIDTH), .HEIGHT(HEIGHT)) u_osd (
        .y(y_d2), .edge_in(edge_px), .contour(contour_q),
        .mode(mode), .x(x_d2), .ypos(yp_d2),
        .rgb(rgb_out)
    );

    assign de_out = de_d2;
endmodule
