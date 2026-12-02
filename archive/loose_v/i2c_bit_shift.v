module i2c_bit_shift #(
    parameter SYS_CLOCK = 50_000_000,
    parameter SCL_CLOCK = 400_000
)
(
    input           Clk,
    input           Rst_n,
    input     [5:0] Cmd,
    input           Go,
    output reg[7:0] Rx_DATA,
    input     [7:0] Tx_DATA,
    output reg      Trans_Done,
    output reg      ack_o,
    output reg      i2c_sclk,
    inout           i2c_sdat


);

localparam SCL_CNT_M = SYS_CLOCK/SCL_CLOCK/4 - 1;

localparam 
WR=6'b000001,
STA=6'b000010,
RD=6'b000100,
STO=6'b001000,
ACK=6'b010000,
NACK=6'b100000;







reg i2c_sdat_oe;
reg i2c_sdat_o;
reg [19:0]div_cnt;
reg en_div_cnt;
reg [7:0]state;
localparam
    IDLE      = 8'b00000001,    
    GEN_STA   = 8'b00000010,    
    WR_DATA   = 8'b00000100,    
    RD_DATA   = 8'b00001000,   
    CHECK_ACK = 8'b00010000,    
    GEN_ACK   = 8'b00100000,    
    GEN_STO   = 8'b01000000;    


always @(posedge Clk or negedge Rst_n)

begin
    if(!Rst_n)
        div_cnt <= 20'd0;
        else if(en_div_cnt&&(div_cnt <SCL_CNT_M))

        div_cnt <= div_cnt + 1'b1;
    else
        div_cnt <= 20'd0;
end
wire sclk_plus=(div_cnt == SCL_CNT_M);


assign i2c_sdat = (!i2c_sdat_o)&&i2c_sdat_oe?1'b0 :1'bz;

reg [4:0]cnt;


always @(posedge Clk or negedge Rst_n)
    if (!Rst_n)
    begin
     Rx_DATA<=0;
i2c_sdat_o<=1;
i2c_sdat_oe<=0;
en_div_cnt<=0;
Trans_Done<=0;
i2c_sclk <= 1'b1;
    state<=IDLE;
    cnt<=0;
    ack_o<=0;
    end
    else 
    case(state)
    IDLE:
    begin
Trans_Done<=0;
i2c_sdat_oe<=1;
i2c_sdat_o<=1;
 i2c_sclk <= 1'b1;
        if(Go)
begin
    en_div_cnt<=1;
    if (Cmd&STA)
state<=GEN_STA;
else if (Cmd&WR)
state<=WR_DATA;
else if (Cmd&RD)
state<=RD_DATA;
else
state<=IDLE;

end

        else begin
          en_div_cnt <= 1'b0;
          state <= IDLE;
        end
    end

    GEN_STA:
  begin
if(sclk_plus)begin
if (cnt==3)
cnt<=0;
else
cnt<=cnt+1;

        case(cnt[1:0])
0:begin  i2c_sdat_o <= 1; i2c_sdat_oe <= 1'd1;  end
1:begin  i2c_sclk <= 1;  end
2:begin  i2c_sdat_o <= 0; i2c_sclk <= 1;  end
3:begin  i2c_sclk <= 0;  end
default  begin i2c_sdat_o <= 1; i2c_sdat_oe <= 1'd1;end
        endcase
if(cnt == 3)begin
              if(Cmd & WR)
                state <= WR_DATA;
              else if(Cmd & RD)
                state <= RD_DATA;
               else if(Cmd & STO)
    state <= GEN_STO;
else begin
    state <= IDLE;
    Trans_Done <= 1'b1;
end
            end
end
end
    WR_DATA:
        begin
if(sclk_plus)begin
if (cnt==31)
cnt<=0;
else
cnt<=cnt+1;

        case(cnt[1:0])
0:begin i2c_sdat_o <= Tx_DATA[7-cnt[4:2]]; i2c_sdat_oe <= 1'd1;end
1:begin  i2c_sclk <= 1;  end
2:begin  i2c_sclk <= 1;  end
3:begin  i2c_sclk <= 0;  end
default  begin i2c_sdat_o <= 1; i2c_sclk <= 1;end
        endcase
if(cnt == 31)begin
              state <= CHECK_ACK;
            end
end
        end
RD_DATA:
        begin
if(sclk_plus)begin
if (cnt==31)
cnt<=0;
else
cnt<=cnt+1;

        case(cnt[1:0])
0:begin  i2c_sdat_oe <= 1'd0; i2c_sclk <= 0;end
1:begin  i2c_sclk <= 1;  end
2:begin  i2c_sclk <= 1; Rx_DATA <= {Rx_DATA[6:0],i2c_sdat}; end
3:begin  i2c_sclk <= 0;  end
default  begin i2c_sdat_o <= 1; i2c_sclk <= 1;end
        endcase
if(cnt == 31)begin
              state <= GEN_ACK;
            end
end
        end
    CHECK_ACK:
        begin
if(sclk_plus)begin
if (cnt==3)
cnt<=0;
else
cnt<=cnt+1;

        case(cnt[1:0])
0:begin  i2c_sclk <= 0; i2c_sdat_oe <= 1'd0;  end
1:begin  i2c_sclk <= 1;  end
2:begin  i2c_sclk <= 1; ack_o <= i2c_sdat; end
3:begin  i2c_sclk <= 0;  end
default  begin i2c_sclk <= 0; i2c_sdat_oe <= 1'd0;end
        endcase
 if(cnt == 3)begin
              if(Cmd & STO)
                state <= GEN_STO;
              else begin
                state <= IDLE;
                Trans_Done <= 1'b1;
              end
            end
end
end
    GEN_ACK:
       begin
if(sclk_plus)begin
if (cnt==3)
cnt<=0;
else
cnt<=cnt+1;

        case(cnt[1:0])
0:begin         
     i2c_sdat_oe <= 1'd1;
                  i2c_sclk <= 0;
                  if(Cmd & ACK)
                    i2c_sdat_o <= 1'b0;
                  else 
                    i2c_sdat_o <= 1'b1;
                     end
1:begin  i2c_sclk <= 1;  end
2:begin  i2c_sclk <= 1;  end
3:begin  i2c_sclk <= 0;  end
default  begin i2c_sdat_o <= 1; i2c_sdat_oe <= 1'd1;end
        endcase
if(cnt == 3)begin
              if(Cmd & STO)
                state <= GEN_STO;
              else begin
                state <= IDLE;
                Trans_Done <= 1'b1;
              end
            end
end
end
    GEN_STO:
            begin
          if(sclk_plus)begin
            if(cnt == 3)
              cnt <= 0;
            else
              cnt <= cnt + 1'b1;
            case(cnt)
              0:begin i2c_sdat_o <= 0; i2c_sdat_oe <= 1'd1;end
              1:begin i2c_sclk <= 1;end
              2:begin i2c_sdat_o <= 1; i2c_sclk <= 1;end
              3:begin i2c_sclk <= 1;end
              default:begin i2c_sdat_o <= 1; i2c_sclk <= 1;end
            endcase
            if(cnt == 3)begin
              Trans_Done <= 1'b1;
              state <= IDLE;
            end
          end
        end
      default:state <= IDLE;
    endcase


endmodule