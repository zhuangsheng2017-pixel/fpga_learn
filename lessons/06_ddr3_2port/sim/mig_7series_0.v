//=============================================================================
// 第 6 课：行为级 MIG 替身（"假 DDR3 控制器"）
//
// 真实工程里 mig_7series_0 是 Xilinx MIG 生成的 DDR3 控制器：DDR3 初始化、
// 刷新、时序参数、PHY 训练……仿真一次要跑上百微秒，还要带上 DDR3 颗粒模型。
// 本课不验证 DDR3 颗粒，只验证"上层搬运逻辑"，所以做一个只有 AXI 从机行为的替身：
//
//   * ui_clk      = sys_clk_i / 2（真实 MIG 4:1 模式也是分频出来的）
//   * mmcm_locked / init_calib_complete：延迟若干拍后拉高
//   * s_axi_*     ：一个永远 ready 的 AXI4 从机 + 一块内存
//   * ddr3_* 引脚 ：全 0（本课不看）
//
// 端口名、位宽和真实 IP 完全一致，所以能直接替换。
//=============================================================================
module mig_7series_0 #(
    parameter MEM_WORDS = 8192          // 8192 × 16 B = 128 KB
)(
    // ---- DDR3 物理接口（本课不关心，全部拉 0）----
    output wire [13:0] ddr3_addr,
    output wire [2:0]  ddr3_ba,
    output wire        ddr3_cas_n,
    output wire [0:0]  ddr3_ck_n,
    output wire [0:0]  ddr3_ck_p,
    output wire [0:0]  ddr3_cke,
    output wire        ddr3_ras_n,
    output wire        ddr3_reset_n,
    output wire        ddr3_we_n,
    inout  wire [15:0] ddr3_dq,
    inout  wire [1:0]  ddr3_dqs_n,
    inout  wire [1:0]  ddr3_dqs_p,
    output wire        init_calib_complete,
    output wire [0:0]  ddr3_cs_n,
    output wire [1:0]  ddr3_dm,
    output wire [0:0]  ddr3_odt,

    // ---- 应用接口 ----
    output wire        ui_clk,
    output wire        ui_clk_sync_rst,
    output wire        mmcm_locked,
    input  wire        aresetn,
    input  wire        app_sr_req,
    input  wire        app_ref_req,
    input  wire        app_zq_req,
    output wire        app_sr_active,
    output wire        app_ref_ack,
    output wire        app_zq_ack,

    // ---- AXI4 从机：写地址 ----
    input  wire [3:0]   s_axi_awid,
    input  wire [27:0]  s_axi_awaddr,
    input  wire [7:0]   s_axi_awlen,
    input  wire [2:0]   s_axi_awsize,
    input  wire [1:0]   s_axi_awburst,
    input  wire         s_axi_awlock,
    input  wire [3:0]   s_axi_awcache,
    input  wire [2:0]   s_axi_awprot,
    input  wire [3:0]   s_axi_awqos,
    input  wire         s_axi_awvalid,
    output wire         s_axi_awready,
    // ---- 写数据 ----
    input  wire [127:0] s_axi_wdata,
    input  wire [15:0]  s_axi_wstrb,
    input  wire         s_axi_wlast,
    input  wire         s_axi_wvalid,
    output wire         s_axi_wready,
    // ---- 写响应 ----
    output wire [3:0]   s_axi_bid,
    output wire [1:0]   s_axi_bresp,
    output wire         s_axi_bvalid,
    input  wire         s_axi_bready,
    // ---- 读地址 ----
    input  wire [3:0]   s_axi_arid,
    input  wire [27:0]  s_axi_araddr,
    input  wire [7:0]   s_axi_arlen,
    input  wire [2:0]   s_axi_arsize,
    input  wire [1:0]   s_axi_arburst,
    input  wire         s_axi_arlock,
    input  wire [3:0]   s_axi_arcache,
    input  wire [2:0]   s_axi_arprot,
    input  wire [3:0]   s_axi_arqos,
    input  wire         s_axi_arvalid,
    output wire         s_axi_arready,
    // ---- 读数据 ----
    output wire [3:0]   s_axi_rid,
    output wire [127:0] s_axi_rdata,
    output wire [1:0]   s_axi_rresp,
    output wire         s_axi_rlast,
    output wire         s_axi_rvalid,
    input  wire         s_axi_rready,

    // ---- 系统时钟 ----
    input  wire         sys_clk_i,
    input  wire         sys_rst
);

    //------------------------------------------------------------------
    // 时钟与初始化
    //------------------------------------------------------------------
    reg ui_clk_r = 1'b0;
    always @(posedge sys_clk_i) ui_clk_r <= ~ui_clk_r;   // 200 MHz → 100 MHz

    assign ui_clk = ui_clk_r;

    reg [7:0] lock_cnt = 8'd0;
    reg       locked   = 1'b0;
    reg [9:0] calib_cnt = 10'd0;
    reg       calib_done = 1'b0;

    always @(posedge ui_clk_r) begin
        if (!sys_rst) begin
            lock_cnt  <= 8'd0;
            locked    <= 1'b0;
            calib_cnt <= 10'd0;
            calib_done<= 1'b0;
        end else begin
            if (lock_cnt != 8'hff) lock_cnt <= lock_cnt + 8'd1;
            else                   locked    <= 1'b1;

            if (locked && calib_cnt != 10'h3ff) calib_cnt <= calib_cnt + 10'd1;
            else if (locked)                    calib_done <= 1'b1;
        end
    end

    assign mmcm_locked         = locked;
    assign init_calib_complete = calib_done;
    assign ui_clk_sync_rst     = ~calib_done;

    // 物理接口全 0
    assign ddr3_addr    = 14'd0;
    assign ddr3_ba      = 3'd0;
    assign ddr3_cas_n   = 1'b0;
    assign ddr3_ck_n    = 1'b0;
    assign ddr3_ck_p    = 1'b0;
    assign ddr3_cke     = 1'b0;
    assign ddr3_ras_n   = 1'b0;
    assign ddr3_reset_n = 1'b1;
    assign ddr3_we_n    = 1'b0;
    assign ddr3_cs_n    = 1'b0;
    assign ddr3_dm      = 2'd0;
    assign ddr3_odt     = 1'b0;
    assign app_sr_active= 1'b0;
    assign app_ref_ack  = 1'b0;
    assign app_zq_ack   = 1'b0;

    //------------------------------------------------------------------
    // AXI4 从机：永远 ready + 一块内存
    //------------------------------------------------------------------
    reg [127:0] mem [0:MEM_WORDS-1];

    assign s_axi_awready = 1'b1;
    assign s_axi_wready  = 1'b1;
    assign s_axi_arready = 1'b1;

    reg [27:0]  aw_log [0:15];
    integer     aw_n = 0;

    reg [27:0]  wr_base;
    reg [7:0]   wr_cnt;
    reg [3:0]   b_id;
    reg [1:0]   b_resp;
    reg         b_valid;

    always @(posedge ui_clk_r) begin
        if (!calib_done) begin
            wr_cnt  <= 8'd0;
            b_valid <= 1'b0;
            b_id    <= 4'd0;
            b_resp  <= 2'b00;
        end else begin
            if (s_axi_awvalid && s_axi_awready) begin
                wr_base <= s_axi_awaddr;
                wr_cnt  <= 8'd0;
                if (aw_n < 16) aw_log[aw_n] = s_axi_awaddr;
                aw_n = aw_n + 1;
            end
            if (s_axi_wvalid && s_axi_wready) begin
                mem[(wr_base >> 4) + wr_cnt] <= s_axi_wdata;
                wr_cnt <= wr_cnt + 8'd1;
                if (s_axi_wlast) begin
                    b_valid <= 1'b1;
                    b_id    <= s_axi_awid;
                    b_resp  <= 2'b00;
                end
            end
            if (b_valid && s_axi_bready) b_valid <= 1'b0;
        end
    end

    assign s_axi_bid    = b_id;
    assign s_axi_bresp  = b_resp;
    assign s_axi_bvalid = b_valid;

    reg [27:0] rd_base;
    reg [7:0]  rd_len;
    reg [7:0]  rd_cnt;
    reg        rd_busy;
    reg [3:0]  r_id;
    reg [127:0] r_data;
    reg [1:0]  r_resp;
    reg        r_last;
    reg        r_valid;

    always @(posedge ui_clk_r) begin
        if (!calib_done) begin
            r_valid <= 1'b0;
            r_last  <= 1'b0;
            rd_busy <= 1'b0;
            rd_cnt  <= 8'd0;
            r_id    <= 4'd0;
            r_resp  <= 2'b00;
        end else if (s_axi_arvalid && s_axi_arready && !rd_busy) begin
            rd_base <= s_axi_araddr;
            rd_len  <= s_axi_arlen;
            rd_cnt  <= 8'd0;
            rd_busy <= 1'b1;
            r_valid <= 1'b1;
            r_id    <= s_axi_arid;
            r_data  <= mem[s_axi_araddr >> 4];
            r_last  <= (s_axi_arlen == 8'd0);
        end else if (rd_busy) begin
            if (r_valid && s_axi_rready) begin
                if (rd_cnt == rd_len) begin
                    r_valid <= 1'b0;
                    rd_busy <= 1'b0;
                end else begin
                    rd_cnt <= rd_cnt + 8'd1;
                    r_data <= mem[(rd_base >> 4) + rd_cnt + 8'd1];
                    r_last <= (rd_cnt + 8'd1 == rd_len);
                end
            end
        end
    end

    assign s_axi_rid    = r_id;
    assign s_axi_rdata  = r_data;
    assign s_axi_rresp  = r_resp;
    assign s_axi_rlast  = r_last;
    assign s_axi_rvalid = r_valid;

endmodule
