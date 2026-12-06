//=============================================================================
// delay8：把像素流延迟 8 行（用于"轮廓看得见"的坐标对齐）
//
// 为什么需要：运动轮廓由形态学 4 级流水产生，本身滞后 4 个 cell 行（= 8 像素行）。
// 显示时如果拿"当前行"去查轮廓，查到的是还没写进去的格子。把视频整体延迟 8 行，
// 让"显示的行"和"轮廓写好的行"对齐，红框才会正好套在物体上。
//
// 用循环缓冲实现：地址 = (y % 8) * WIDTH + x。
// 同一地址"先读旧值、再写新值"，读到的正好是 8 行前的像素 —— 1 个 BRAM 口即可。
//=============================================================================
module delay8 #(
    parameter WIDTH = 800
)(
    input  wire        clk,
    input  wire        de,
    input  wire [15:0] din,
    input  wire [15:0] x,
    input  wire [15:0] y,
    output reg  [15:0] dout,
    output reg         dv,
    output reg  [15:0] dx,
    output reg  [15:0] dy
);
    reg [15:0] mem8 [0:WIDTH*8-1];
    reg [15:0] x_d, y_d;
    reg        v_d;

    wire [31:0] addr_w = (y[2:0]) * WIDTH + x;
    wire [31:0] addr_r = (y_d[2:0]) * WIDTH + x_d;

    // 读（上一拍寄存的坐标），写（当前拍）
    always @(posedge clk) begin
        dout <= mem8[addr_r];
        dv   <= v_d;
        dx   <= x_d;
        dy   <= y_d;
        if (de) mem8[addr_w] <= din;
        x_d <= x;
        y_d <= y;
        v_d <= de;
    end
endmodule
