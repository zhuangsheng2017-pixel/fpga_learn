//=============================================================================
// 第 6 课：行为级 FIFO（128 位进 → 16 位出）
// 对应真实工程里的 rd_ddr3_fifo
//=============================================================================
module rd_ddr3_fifo #(
    parameter DEPTH_BEATS = 64      // 64 个 128 位字 = 512 个 16 位字
)(
    input  wire         rst,
    input  wire         wr_clk,
    input  wire         rd_clk,
    input  wire [127:0] din,
    input  wire         wr_en,
    input  wire         rd_en,
    output reg  [15:0]  dout,
    output wire         full,
    output wire         empty,
    output wire [10:0]  rd_data_count,   // 单位：16 位字
    output wire [5:0]   wr_data_count,   // 单位：128 位字
    output wire         wr_rst_busy,
    output wire         rd_rst_busy
);

    localparam WORDS = DEPTH_BEATS * 8;

    reg [127:0] mem [0:DEPTH_BEATS-1];

    integer wp = 0;      // 已写入的 128 位字数
    integer rp = 0;      // 已读出的 16 位字数

    wire [11:0] used  = wp * 8 - rp;     // 当前占用（16 位字）
    wire [11:0] beats = used >> 3;       // 折算成 128 位字

    assign full          = (used >= WORDS);
    assign empty         = (used == 0);
    assign rd_data_count = used[10:0];
    assign wr_data_count = (beats > 63) ? 6'd63 : beats[5:0];
    assign wr_rst_busy   = rst;
    assign rd_rst_busy   = rst;

    always @(posedge wr_clk) begin
        if (!rst && wr_en && !full) begin
            mem[wp[5:0]] <= din;
            wp <= wp + 1;
        end
    end

    always @(posedge rd_clk) begin
        if (!rst && rd_en && !empty) begin
            dout <= mem[rp[8:3]][(rp[2:0]) * 16 +: 16];
            rp <= rp + 1;
        end
    end

endmodule
