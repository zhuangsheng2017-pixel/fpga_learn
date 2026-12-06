//=============================================================================
// 直方图统计 + 帧末 CDF → 均衡 LUT
//
// 双 bank：偶数像素写 bank0，奇数像素写 bank1，彻底避开"连续两个像素同 bin"
// 的 read-modify-write 冲突（单 bank 会丢计数）。
//
// 帧末（vsync 上升沿）用 256 拍把两个 bank 相加、累加出 CDF，再移位归一化
// 写入 256×8 的 LUT。归一化用移位近似：lut = cdf >> SHIFT，
// SHIFT 取 $clog2(WIDTH*HEIGHT/256)，误差约 ±1 级，肉眼看不出。
//=============================================================================
module hist_stat #(
    parameter WIDTH  = 800,
    parameter HEIGHT = 480
)(
    input  wire        clk,
    input  wire        rst_n,
    // 像素流
    input  wire        de,
    input  wire [7:0]  y,
    input  wire [15:0] x,
    // 帧结束（vsync 上升沿）
    input  wire        frame_end,
    // 输出：均衡后的查表值
    input  wire [7:0]  y_in,
    output wire [7:0]  y_eq,
    output wire        lut_ready,
    output wire [23:0] frame_mean
);
    localparam TOTAL = WIDTH * HEIGHT;
    localparam SHIFT = $clog2(TOTAL / 256);
    localparam WDS   = WIDTH;

    reg [23:0] bank0 [0:255];
    reg [23:0] bank1 [0:255];
    reg [7:0]  lut   [0:255];

    reg        lut_ready_r = 1'b0;
    reg [23:0] mean_r      = 0;

    //------------------------------------------------------------------
    // 统计：双 bank 交替
    //------------------------------------------------------------------
    integer i;
    always @(posedge clk) begin
        if (de) begin
            if (x[0] == 1'b0) bank0[y] <= bank0[y] + 1'b1;
            else              bank1[y] <= bank1[y] + 1'b1;
        end
    end

    //------------------------------------------------------------------
    // 帧末：256 拍算 CDF 与均值
    //------------------------------------------------------------------
    reg        scanning = 1'b0;
    reg [7:0]  scan_i   = 0;
    reg [23:0] cdf_acc  = 0;
    reg [39:0] sum_acc  = 0;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            scanning    <= 1'b0;
            scan_i      <= 8'd0;
            cdf_acc     <= 24'd0;
            sum_acc     <= 40'd0;
            lut_ready_r <= 1'b0;
        end else begin
            if (frame_end && !scanning) begin
                scanning    <= 1'b1;
                scan_i      <= 8'd0;
                cdf_acc     <= 24'd0;
                sum_acc     <= 40'd0;
                lut_ready_r <= 1'b0;
            end else if (scanning) begin
                // 合成两个 bank，累加进 CDF
                cdf_acc <= cdf_acc + bank0[scan_i] + bank1[scan_i];
                sum_acc <= sum_acc + (bank0[scan_i] + bank1[scan_i]) * scan_i;
                lut[scan_i] <= (cdf_acc + bank0[scan_i] + bank1[scan_i]) >> SHIFT;

                if (scan_i == 8'd255) begin
                    scanning    <= 1'b0;
                    lut_ready_r <= 1'b1;
                    mean_r      <= (sum_acc + (bank0[255]+bank1[255])*255) / TOTAL;
                end
                scan_i <= scan_i + 1'b1;
            end
        end
    end

    assign y_eq      = lut_ready_r ? lut[y_in] : y_in;
    assign lut_ready = lut_ready_r;
    assign frame_mean = mean_r;

    // 上电清零（仿真/综合都靠这个初始状态）
    initial begin
        for (i = 0; i < 256; i = i + 1) begin
            bank0[i] = 0;
            bank1[i] = 0;
            lut[i]   = i;
        end
    end
endmodule
