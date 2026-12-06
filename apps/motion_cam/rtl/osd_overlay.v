//=============================================================================
// osd_overlay：把灰度/均衡、绿色边缘、红色运动轮廓合成 RGB565
//
//   mode 0：纯灰度（原图）
//   mode 1：均衡灰度 + 绿色边缘
//   mode 2：均衡灰度 + 绿色边缘 + 红色轮廓
//   左上角 3 个 12×12 方块指示当前模式
//=============================================================================
module osd_overlay #(
    parameter WIDTH  = 800,
    parameter HEIGHT = 480
)(
    input  wire [7:0]  y,          // 均衡后的灰度
    input  wire        edge_in,    // Sobel 边
    input  wire        contour,    // 运动轮廓
    input  wire [1:0]  mode,
    input  wire [15:0] x,
    input  wire [15:0] ypos,
    output reg  [15:0] rgb
);
    localparam [15:0] RED   = 16'hF800;
    localparam [15:0] GREEN = 16'h07E0;
    localparam [15:0] WHITE = 16'hFFFF;
    localparam [15:0] DARK  = 16'h0000;

    function [15:0] gray2rgb(input [7:0] g);
        gray2rgb = {g[7:3], g[7:2], g[7:3]};
    endfunction

    wire in_swatch = (ypos < 16) && (x < 56);

    always @(*) begin
        rgb = gray2rgb(y);

        if (mode >= 1 && edge_in) rgb = GREEN;
        if (mode == 2 && contour) rgb = RED;

        // 模式指示：左上角三个方块，当前模式用白色，其余深灰
        if (in_swatch) begin
            if (x < 16)       rgb = (mode == 2'd0) ? WHITE : DARK;
            else if (x < 32)  rgb = (mode == 2'd1) ? WHITE : DARK;
            else if (x < 48)  rgb = (mode == 2'd2) ? WHITE : DARK;
        end
    end
endmodule
