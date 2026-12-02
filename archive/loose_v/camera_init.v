module camera_init #(
    parameter CAMERA_TYPE     = "ov5640",
    parameter IMAGE_TYPE      = 0,        
    parameter IMAGE_WIDTH     = 640,
    parameter IMAGE_HEIGHT    = 480,
    parameter IMAGE_FLIP_EN   = 0,
    parameter IMAGE_MIRROR_EN = 0
)
( input      Clk,
  input      Rst_n,
  output  reg Init_Done,
  output    camera_rst_n,
  output     camera_pwdn,
  output     i2c_sclk,
  inout      i2c_sdat
);

localparam RGB = 0;
localparam JPEG = 1;
localparam [7:0] lut_size = 8'd252;
// I2C / 初始化表相关信号声明
reg  [7:0]  cnt;              // 初始化表项计数
wire [23:0] lut;              // ov5640_init_table_rgb 输出：{addr[15:0], wrdata[7:0]}
wire [15:0] addr;             // I2C 寄存器地址
wire [7:0]  wrdata;           // I2C 写数据

reg         wrreg_req;        // I2C 写请求
reg  [31:0] i2c_dly_cnt_max;  // I2C 延时计数上限

wire        RW_Done;          // I2C 读写完成
wire        ack;              // I2C ACK 状态
wire [7:0]  rddata;           // I2C 读数据，当前未使用

assign addr=lut[23:8];
assign wrdata=lut[7:0];
assign camera_pwdn = 0;

ov5640_init_table_rgb#(
        .IMAGE_WIDTH     (IMAGE_WIDTH     ),
        .IMAGE_HEIGHT    (IMAGE_HEIGHT    ),
        .IMAGE_FLIP_EN   (IMAGE_FLIP_EN   ),
        .IMAGE_MIRROR_EN (IMAGE_MIRROR_EN )

) ov5640_init_table_rgb_inst(
    .addr (cnt ),
    .clk  (Clk ),
    .q    (lut )
);

i2c_control i2c_control(
    .Clk         (Clk             ),
    .Rst_n       (Rst_n           ),
    .wrreg_req   (wrreg_req       ),
    .rdreg_req   (0               ),
    .addr        (addr            ),
    .addr_mode   (1'b1      ),
    .wrdata      (wrdata          ),
    .rddata      (rddata          ),
    .device_id   (8'h78      ),
    .RW_Done     (RW_Done         ),
    .ack         (ack             ),
    .dly_cnt_max (i2c_dly_cnt_max ),
    .i2c_sclk    (i2c_sclk        ),
    .i2c_sdat    (i2c_sdat        )
  );

wire go;
reg [20:0] delay_cnt;

always @(posedge Clk or negedge Rst_n)
begin
    if(!Rst_n)
        delay_cnt <= 0;
    else if(delay_cnt == 21'h100800)
        delay_cnt <= 21'h100800;
    else
        delay_cnt <= delay_cnt + 1;
end

assign go  = (delay_cnt == 21'h1007ff);

assign camera_rst_n = 1'b1;

always @(posedge Clk or negedge Rst_n)
begin
    if(!Rst_n)
        cnt<=0;
    else if(go)
        cnt<=0;
    else if(cnt<lut_size)
    begin
    if(RW_Done && (!ack))
        begin
        cnt<=cnt+1;
        end
    else
    cnt<=cnt;
    end



end

always@(posedge Clk or negedge Rst_n)
if (!Rst_n)
   Init_Done <= 1'b0;

else if(go)
    Init_Done <= 1'b0;
else if(cnt==lut_size)
 Init_Done <= 1'b1;

reg[1:0] state;

always@(posedge Clk or negedge Rst_n)
if (!Rst_n)
begin
    state <= 0;
    wrreg_req<=0;
    i2c_dly_cnt_max<=0;
end
else if(cnt<lut_size)
begin
   case(state)
0:if(go)
state<=1;
else
state<=0;
1:

begin
wrreg_req<=1;
state<=2;
if (cnt==1)
i2c_dly_cnt_max<=32'h40000;
else
i2c_dly_cnt_max<=32'h0;
end
2:
begin
wrreg_req<=0;
if (RW_Done)
state<=1;
else
state<=2;
end
 default:state <= 0;
    endcase
end
else begin
    state     <= 2'd0;
    wrreg_req <= 1'b0;
end








endmodule