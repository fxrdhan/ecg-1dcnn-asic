// =============================================================================
// File        : tb/tb_ecg_input_buf.v
// Project     : Low-Power INT8 1D-CNN ECG Heartbeat Classification Accelerator
// Course      : ACK3DAB3 - Digital System Applications (Telkom University)
// Author      : Dio Al Iqbal Framoko (101032400060)
// Description : Self-checking Verilog-2001 testbench for ecg_input_buf.v.
//               Validates async reset, write-enable gating, full 32-entry
//               signed INT8 write/read, INT8 extremes, same-address combinational
//               read update, overwrite isolation, clr_en priority, mid-run async
//               reset, and out-of-range bounds on INPUT_LEN = 20.
// =============================================================================

`timescale 1ns/1ps

module tb_ecg_input_buf;

    localparam CLK_PERIOD = 20;  // 50 MHz

    reg               clk;
    reg               rst_n;
    reg               clr_en;
    reg               wr_en;
    reg  [4:0]        wr_addr;
    reg  signed [7:0] wr_data;
    reg  [4:0]        rd_addr;
    wire signed [7:0] rd_data;

    // Second instance with non-power-of-two depth (INPUT_LEN = 20, ADDR_W = 5)
    reg               b_clr_en;
    reg               b_wr_en;
    reg  [4:0]        b_wr_addr;
    reg  signed [7:0] b_wr_data;
    reg  [4:0]        b_rd_addr;
    wire signed [7:0] b_rd_data;

    reg signed [7:0] exp_mem [0:31];
    reg signed [7:0] val;

    integer check_cnt;
    integer err_cnt;
    integer idx;

    ecg_input_buf #(
        .INPUT_LEN(32),
        .DATA_W   (8),
        .ADDR_W   (5)
    ) dut (
        .clk    (clk),
        .rst_n  (rst_n),
        .clr_en (clr_en),
        .wr_en  (wr_en),
        .wr_addr(wr_addr),
        .wr_data(wr_data),
        .rd_addr(rd_addr),
        .rd_data(rd_data)
    );

    ecg_input_buf #(
        .INPUT_LEN(20),
        .DATA_W   (8),
        .ADDR_W   (5)
    ) dut_bounds (
        .clk    (clk),
        .rst_n  (rst_n),
        .clr_en (b_clr_en),
        .wr_en  (b_wr_en),
        .wr_addr(b_wr_addr),
        .wr_data(b_wr_data),
        .rd_addr(b_rd_addr),
        .rd_data(b_rd_data)
    );

    initial clk = 1'b0;
    always #(CLK_PERIOD / 2) clk = ~clk;

    task check_s8;
        input signed [7:0] actual;
        input signed [7:0] expected;
        input [255:0]      label;
        begin
            check_cnt = check_cnt + 1;
            if (actual !== expected) begin
                $display("FAIL [%0t ps] %0s: got=%0d expected=%0d",
                         $time, label, actual, expected);
                err_cnt = err_cnt + 1;
            end
        end
    endtask

    task do_write;
        input [4:0]        addr;
        input signed [7:0] data;
        begin
            @(negedge clk);
            clr_en  = 1'b0;
            wr_en   = 1'b1;
            wr_addr = addr;
            wr_data = data;
            @(posedge clk);
            #1;
            @(negedge clk);
            wr_en = 1'b0;
        end
    endtask

    task check_all_mem;
        input [255:0] label;
        integer j;
        begin
            for (j = 0; j < 32; j = j + 1) begin
                rd_addr = j[4:0];
                #1;
                check_s8(rd_data, exp_mem[j], label);
            end
        end
    endtask

    initial begin
        $dumpfile("tb_ecg_input_buf.vcd");
        $dumpvars(0, tb_ecg_input_buf);

        check_cnt = 0;
        err_cnt   = 0;
        clr_en    = 1'b0;
        wr_en     = 1'b0;
        wr_addr   = 5'd0;
        wr_data   = 8'sd0;
        rd_addr   = 5'd0;

        b_clr_en  = 1'b0;
        b_wr_en   = 1'b0;
        b_wr_addr = 5'd0;
        b_wr_data = 8'sd0;
        b_rd_addr = 5'd0;

        for (idx = 0; idx < 32; idx = idx + 1) exp_mem[idx] = 8'sd0;

        // ---------------------------------------------------------------------
        // 1. Async reset while wr_en = 1 must keep all 32 entries at 0
        // ---------------------------------------------------------------------
        rst_n   = 1'b0;
        wr_en   = 1'b1;
        wr_addr = 5'd7;
        wr_data = 8'sd127;
        #2;
        check_all_mem("T1_rst_mem");
        @(negedge clk);
        wr_en = 1'b0;
        rst_n = 1'b1;

        // ---------------------------------------------------------------------
        // 2. Write disabled (wr_en = 0) ignores data
        // ---------------------------------------------------------------------
        for (idx = 0; idx < 32; idx = idx + 1) begin
            @(negedge clk);
            wr_en   = 1'b0;
            wr_addr = idx[4:0];
            wr_data = 8'sd99;
            @(posedge clk);
            #1;
        end
        check_all_mem("T2_wr_disabled");

        // ---------------------------------------------------------------------
        // 3. Write & read all 32 entries including INT8 extremes (-128, -1, 0, 127)
        // ---------------------------------------------------------------------
        for (idx = 0; idx < 32; idx = idx + 1) begin
            case (idx)
                0:       val = -8'sd128;
                1:       val = -8'sd1;
                2:       val =  8'sd0;
                3:       val =  8'sd1;
                31:      val =  8'sd127;
                default: val = ((idx * 19 + 5) & 8'hFF) - 8'sd128;
            endcase
            do_write(idx[4:0], val);
            exp_mem[idx] = val;
        end
        check_all_mem("T3_full_32_write");

        // ---------------------------------------------------------------------
        // 4. Same-address read-while-write (rd_addr held constant)
        // ---------------------------------------------------------------------
        rd_addr = 5'd10;
        #1;
        check_s8(rd_data, exp_mem[10], "T4_before_wr");
        @(negedge clk);
        wr_en   = 1'b1;
        wr_addr = 5'd10;
        wr_data = -8'sd73;
        #1;
        check_s8(rd_data, exp_mem[10], "T4_pre_edge");
        @(posedge clk);
        #1;
        exp_mem[10] = -8'sd73;
        check_s8(rd_data, -8'sd73, "T4_post_edge");
        @(negedge clk);
        wr_en = 1'b0;

        // ---------------------------------------------------------------------
        // 5. Overwrite isolation (write addr 15 while reading addr 14)
        // ---------------------------------------------------------------------
        rd_addr = 5'd14;
        do_write(5'd15, 8'sd55);
        exp_mem[15] = 8'sd55;
        #1;
        check_s8(rd_data, exp_mem[14], "T5_neighbor_unchanged");
        check_all_mem("T5_all_after_overwrite");

        // ---------------------------------------------------------------------
        // 6. clr_en clears all 32 entries and overrides wr_en = 1
        // ---------------------------------------------------------------------
        @(negedge clk);
        clr_en  = 1'b1;
        wr_en   = 1'b1;
        wr_addr = 5'd3;
        wr_data = 8'sd111;
        @(posedge clk);
        #1;
        @(negedge clk);
        clr_en = 1'b0;
        wr_en  = 1'b0;
        for (idx = 0; idx < 32; idx = idx + 1) exp_mem[idx] = 8'sd0;
        check_all_mem("T6_clr_priority");

        // ---------------------------------------------------------------------
        // 7. Write after clear, then mid-run async reset
        // ---------------------------------------------------------------------
        do_write(5'd0,  8'sd42);
        do_write(5'd31, -8'sd42);
        #3;
        rst_n = 1'b0;
        #1;
        check_all_mem("T7_mid_rst");
        @(negedge clk);
        rst_n = 1'b1;

        // ---------------------------------------------------------------------
        // 8. Out-of-range bounds check on INPUT_LEN = 20 (valid 0..19, OOR 20..31)
        // ---------------------------------------------------------------------
        for (idx = 0; idx < 32; idx = idx + 1) begin
            @(negedge clk);
            b_wr_en   = 1'b1;
            b_wr_addr = idx[4:0];
            b_wr_data = idx[7:0] + 8'sd10;
            @(posedge clk);
            #1;
        end
        @(negedge clk);
        b_wr_en = 1'b0;

        for (idx = 0; idx < 32; idx = idx + 1) begin
            b_rd_addr = idx[4:0];
            #1;
            if (idx < 20) begin
                check_s8(b_rd_data, idx[7:0] + 8'sd10, "T8_bounds_valid");
            end else begin
                check_s8(b_rd_data, 8'sd0, "T8_bounds_oor");
            end
        end

        // ---------------------------------------------------------------------
        // Summary
        // ---------------------------------------------------------------------
        if (err_cnt == 0) begin
            $display("PASS: tb_ecg_input_buf (%0d/%0d checks, 0 errors)",
                     check_cnt, check_cnt);
        end else begin
            $display("FAIL: tb_ecg_input_buf (%0d errors out of %0d checks)",
                     err_cnt, check_cnt);
        end
        $finish;
    end

endmodule
