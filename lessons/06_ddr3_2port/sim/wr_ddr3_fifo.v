//=============================================================================
// 第 6 课：行为级 FIFO（16 位进 → 128 位出）
//
// 真实工程里这个是 Xilinx FIFO Generator 生成的 wr_ddr3_fifo（异步、非对称位宽）。
// 这里用行为级模型代替，端口和语义保持一致：
//   * rst  ：同步复位（拉高期间 wr_rst_busy / rd_rst_busy 为高）
//   * wr_en：写 16 位；rd_en：读 128 位（一次 8 个 16 位字）
//   * rd_data_count 是"还能读到几个 128 位字"，wr_data_count 是"存了多少 16 位字"
//   * 标准 FIFO：rd_en 之后下一拍 dout 才有效
//=============================================================================
module wr_ddr3_fifo #(
    parameter DEPTH_BEATS = 64      // 64 个 128 位字 = 512 个 16 位字
)(
    input  wire         rst,
    input  wire         wr_clk,
    input  wire         rd_clk,
    input  wire [15:0]  din,
    input  wire         wr_en,
    input  wire         rd_en,
    output reg  [127:0] dout,
    output wire         full,
    output wire         empty,
    output wire [5:0]   rd_data_count,   // 单位：128 位字
    output wire [10:0]  wr_data_count,   // 单位：16 位字
    output wire         wr_rst_busy,
    output wire         rd_rst_busy
);

    localparam WORDS = DEPTH_BEATS * 8;

    reg [15:0] mem [0:WORDS-1];

    integer wp = 0;      // 已写入的 16 位字数
    integer rp = 0;      // 已读出的 128 位字数

    wire [11:0] used  = wp - rp * 8;     // 当前占用（16 位字）
    wire [11:0] beats = used >> 3;       // 折算成 128 位字

    assign full          = (used >= WORDS);
    assign empty         = (used < 8);
    assign rd_data_count = (beats > 63) ? 6'd63 : beats[5:0];
    assign wr_data_count = used[10:0];
    assign wr_rst_busy   = rst;
    assign rd_rst_busy   = rst;

    always @(posedge wr_clk) begin
        if (!rst && wr_en && !full) begin
            mem[wp[8:0]] <= din;
            wp <= wp + 1;
        end
    end

    always @(posedge rd_clk) begin
        if (!rst && rd_en && !empty) begin
            dout <= {mem[{rp[5:0],3'b111}], mem[{rp[5:0],3'b110}], mem[{rp[5:0],3'b101}], mem[{rp[5:0],3'b100}],
                     mem[{rp[5:0],3'b011}], mem[{rp[5:0],3'b010}], mem[{rp[5:0],3'b001}], mem[{rp[5:0],3'b000}]};
            rp <= rp + 1;
        end
    end

endmodule
