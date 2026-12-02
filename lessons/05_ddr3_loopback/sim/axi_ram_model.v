//=============================================================================
// 第 5 课：行为级 AXI4 从机（"假 DDR3"）
//
// 只实现 AXI4 里这个设计真正用到的那一小撮：
//   * AW/W/B 三个通道（写地址、写数据、写响应）
//   * AR/R 两个通道（读地址、读数据）
//   * 突发传输（burst）：awlen/arlen 表示"还有几拍"，wlast/rlast 标最后一拍
//   * 每拍 16 字节（AXI_DATA_WIDTH=128），地址按字节递增
//
// 不做的事（真实 MIG 会做）：DDR3 初始化、刷新、时序参数、ECC、地址映射……
// 这里只要"写进去的能原样读出来"，就足够验证上层的搬运逻辑了。
//=============================================================================
module axi_ram_model #(
    parameter ADDR_WIDTH = 28,
    parameter DATA_WIDTH = 128,
    parameter ID_WIDTH   = 4,
    parameter MEM_WORDS  = 4096          // 4096 × 16 B = 64 KB
)(
    input  wire                     clk,
    input  wire                     rst,        // 高有效

    // ---- 写地址 ----
    input  wire [ID_WIDTH-1:0]      awid,
    input  wire [ADDR_WIDTH-1:0]    awaddr,
    input  wire [7:0]               awlen,
    input  wire                     awvalid,
    output wire                     awready,
    // ---- 写数据 ----
    input  wire [DATA_WIDTH-1:0]    wdata,
    input  wire [DATA_WIDTH/8-1:0]  wstrb,
    input  wire                     wlast,
    input  wire                     wvalid,
    output wire                     wready,
    // ---- 写响应 ----
    output reg  [ID_WIDTH-1:0]      bid,
    output reg  [1:0]               bresp,
    output reg                      bvalid,
    input  wire                     bready,
    // ---- 读地址 ----
    input  wire [ID_WIDTH-1:0]      arid,
    input  wire [ADDR_WIDTH-1:0]    araddr,
    input  wire [7:0]               arlen,
    input  wire                     arvalid,
    output wire                     arready,
    // ---- 读数据 ----
    output reg  [ID_WIDTH-1:0]      rid,
    output reg  [DATA_WIDTH-1:0]    rdata,
    output reg  [1:0]               rresp,
    output reg                      rlast,
    output reg                      rvalid,
    input  wire                     rready
);

    localparam WORDS_PER_BEAT = DATA_WIDTH / 8;

    reg [DATA_WIDTH-1:0] mem [0:MEM_WORDS-1];

    assign awready = 1'b1;      // 永远能收地址
    assign wready  = 1'b1;      // 永远能收数据
    assign arready = 1'b1;      // 永远能收读地址

    //------------------------------------------------------------------
    // 写通道
    //------------------------------------------------------------------
    reg [ADDR_WIDTH-1:0] wr_base;
    reg [7:0]            wr_cnt;

    always @(posedge clk) begin
        if (rst) begin
            bvalid <= 1'b0;
            wr_cnt <= 8'd0;
            bid    <= {ID_WIDTH{1'b0}};
            bresp  <= 2'b00;
        end else begin
            if (awvalid && awready) begin
                wr_base <= awaddr;
                wr_cnt  <= 8'd0;
            end
            if (wvalid && wready) begin
                mem[(wr_base >> 4) + wr_cnt] <= wdata;
                wr_cnt <= wr_cnt + 8'd1;
                if (wlast) begin
                    bvalid <= 1'b1;          // 一拍之后回写响应
                    bid    <= awid;
                    bresp  <= 2'b00;
                end
            end
            if (bvalid && bready)
                bvalid <= 1'b0;
        end
    end

    //------------------------------------------------------------------
    // 读通道
    //------------------------------------------------------------------
    reg [ADDR_WIDTH-1:0] rd_base;
    reg [7:0]            rd_len;
    reg [7:0]            rd_cnt;
    reg                  rd_busy;

    always @(posedge clk) begin
        if (rst) begin
            rvalid  <= 1'b0;
            rlast   <= 1'b0;
            rd_busy <= 1'b0;
            rd_cnt  <= 8'd0;
            rid     <= {ID_WIDTH{1'b0}};
            rresp   <= 2'b00;
        end else if (arvalid && arready && !rd_busy) begin
            rd_base <= araddr;
            rd_len  <= arlen;
            rd_cnt  <= 8'd0;
            rd_busy <= 1'b1;
            rid     <= arid;
            rvalid  <= 1'b1;
            rdata   <= mem[(araddr >> 4)];
            rlast   <= (arlen == 8'd0);
        end else if (rd_busy) begin
            if (rvalid && rready) begin
                if (rd_cnt == rd_len) begin
                    rvalid  <= 1'b0;         // 最后一拍送完
                    rd_busy <= 1'b0;
                end else begin
                    rd_cnt <= rd_cnt + 8'd1;
                    rdata  <= mem[(rd_base >> 4) + rd_cnt + 8'd1];
                    rlast  <= (rd_cnt + 8'd1 == rd_len);
                    rvalid <= 1'b1;
                end
            end
        end
    end

    //------------------------------------------------------------------
    // 调试用：数一数收到了多少拍
    //------------------------------------------------------------------
    integer wr_beats = 0;
    integer rd_beats = 0;

    always @(posedge clk) begin
        if (wvalid && wready) wr_beats = wr_beats + 1;
        if (rvalid && rready) rd_beats = rd_beats + 1;
    end

endmodule
