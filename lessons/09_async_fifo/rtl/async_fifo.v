//=============================================================================
// 第 9 课：手写异步 FIFO（双时钟、格雷码指针、两级同步）
//
// 端口和 Xilinx FIFO Generator 的"标准 FIFO"一致：
//   wr_en 之后 din 被写入；rd_en 之后**下一拍** dout 才有效（不是 FWFT）。
//
// 四个关键点（README 里有推导）：
//   1. 指针用格雷码跨域：一次只变 1 位，配合两级同步，最多读到"旧值"，不会读到乱值
//   2. 满判断：写格雷码 == 读格雷码的**最高两位取反**
//   3. 空判断：读格雷码 == 同步过来的写格雷码
//   4. 存储用双口 RAM，写用 wclk、读用 rclk，互不干扰
//=============================================================================
module async_fifo #(
    parameter DW = 16,          // 数据位宽
    parameter AW = 4            // 地址位宽 → 深度 = 2^AW
)(
    // ---------------- 写侧 ----------------
    input  wire          wclk,
    input  wire          wrst_n,
    input  wire          wen,
    input  wire [DW-1:0] din,
    output wire          wfull,
    // ---------------- 读侧 ----------------
    input  wire          rclk,
    input  wire          rrst_n,
    input  wire          ren,
    output reg  [DW-1:0] dout,
    output wire          rempty
);

    localparam DEPTH = 1 << AW;

    reg [DW-1:0] mem [0:DEPTH-1];

    // 二进制指针和格雷码指针各多一位（用来区分"装满"和"空"）
    reg [AW:0] wbin, wgray;
    reg [AW:0] rbin, rgray;

    //------------------------------------------------------------------
    // 指针的"下一拍值"
    //------------------------------------------------------------------
    wire [AW:0] wbin_nxt  = wbin + (wen && !wfull);
    wire [AW:0] wgray_nxt = (wbin_nxt >> 1) ^ wbin_nxt;

    wire [AW:0] rbin_nxt  = rbin + (ren && !rempty);
    wire [AW:0] rgray_nxt = (rbin_nxt >> 1) ^ rbin_nxt;

    //------------------------------------------------------------------
    // 跨域同步：两级触发器（每级都在目的时钟域）
    //------------------------------------------------------------------
    reg [AW:0] rgray_w1, rgray_w2;      // 读指针 → 写域
    reg [AW:0] wgray_r1, wgray_r2;      // 写指针 → 读域

    always @(posedge wclk or negedge wrst_n)
        if (!wrst_n) {rgray_w1, rgray_w2} <= 0;
        else         {rgray_w1, rgray_w2} <= {rgray, rgray_w1};

    always @(posedge rclk or negedge rrst_n)
        if (!rrst_n) {wgray_r1, wgray_r2} <= 0;
        else         {wgray_r1, wgray_r2} <= {wgray, wgray_r1};

    //------------------------------------------------------------------
    // 空 / 满
    //------------------------------------------------------------------
    assign wfull  = (wgray == {~rgray_w2[AW:AW-1], rgray_w2[AW-2:0]});
    assign rempty = (rgray == wgray_r2);

    //------------------------------------------------------------------
    // 写
    //------------------------------------------------------------------
    always @(posedge wclk or negedge wrst_n)
        if (!wrst_n) begin
            wbin  <= 0;
            wgray <= 0;
        end else begin
            wbin  <= wbin_nxt;
            wgray <= wgray_nxt;
        end

    always @(posedge wclk)
        if (wen && !wfull) mem[wbin[AW-1:0]] <= din;

    //------------------------------------------------------------------
    // 读
    //------------------------------------------------------------------
    always @(posedge rclk or negedge rrst_n)
        if (!rrst_n) begin
            rbin  <= 0;
            rgray <= 0;
            dout  <= 0;
        end else begin
            rbin  <= rbin_nxt;
            rgray <= rgray_nxt;
            if (ren && !rempty) dout <= mem[rbin[AW-1:0]];
        end

endmodule
