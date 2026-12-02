//=============================================================================
// 【参考文件，不参与编译】
// 这是 SVA（SystemVerilog 断言）的写法，供换仿真器时参考。
// Vivado 2018.3 的 xsim 会报：
//   WARNING: [XSIM 43-4127] The "System Verilog Assertion" is not supported yet
//            for simulation. The statement will be ignored.
// 也就是说断言会**静默失效**——所以本课的正式检查用 sim/fifo_checker.v（纯 Verilog）。
// 换成 Questa / Verilator 时，把本文件加入编译即可。
//=============================================================================module fifo_sva #(
    parameter AW = 4
)(
    input  wire          wclk,
    input  wire          wrst_n,
    input  wire          wen,
    input  wire          wfull,
    input  wire [AW:0]   wbin,
    input  wire          rclk,
    input  wire          rrst_n,
    input  wire          ren,
    input  wire          rempty,
    input  wire [AW:0]   rbin
);

    localparam DEPTH = 1 << AW;

    //------------------------------------------------------------------
    // P1：满了就不能再写进数据 —— 表现就是写指针不动
    //------------------------------------------------------------------
    property p_wptr_stable_when_full;
        @(posedge wclk) disable iff (!wrst_n)
        wfull |=> (wbin == $past(wbin));
    endproperty

    //------------------------------------------------------------------
    // P2：空了就不能再读出数据 —— 读指针不动
    //------------------------------------------------------------------
    property p_rptr_stable_when_empty;
        @(posedge rclk) disable iff (!rrst_n)
        rempty |=> (rbin == $past(rbin));
    endproperty

    //------------------------------------------------------------------
    // P3：写指针永远领先读指针 0..DEPTH（多出来的那一位保证 wrap 也成立）
    //------------------------------------------------------------------
    property p_not_overflow;
        @(posedge wclk) disable iff (!wrst_n)
        ((wbin - rbin) <= DEPTH);
    endproperty

    //------------------------------------------------------------------
    // P4：满的下一拍不可能"凭空"不满 —— 要么还满，要么读指针变了
    //------------------------------------------------------------------
    property p_full_progress;
        @(posedge wclk) disable iff (!wrst_n)
        wfull |=> (wfull || (rbin != $past(rbin)));
    endproperty

    //------------------------------------------------------------------
    // 覆盖率：三个关键边界各被压到过没有
    //------------------------------------------------------------------
    cover_full : cover property (@(posedge wclk) disable iff (!wrst_n) wfull);
    cover_empty: cover property (@(posedge rclk) disable iff (!rrst_n) rempty);
    cover_rw   : cover property (@(posedge wclk) disable iff (!wrst_n) wen && !wfull);

    assert_wptr : assert property (p_wptr_stable_when_full)  else $error("P1 违反：满的时候写指针动了");
    assert_rptr : assert property (p_rptr_stable_when_empty) else $error("P2 违反：空的时候读指针动了");
    assert_ovf  : assert property (p_not_overflow)           else $error("P3 违反：占用超过深度");
    assert_full : assert property (p_full_progress)          else $error("P4 违反：满状态凭空跳变");

endmodule
