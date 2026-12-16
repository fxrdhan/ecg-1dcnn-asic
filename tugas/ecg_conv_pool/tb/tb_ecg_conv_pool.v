// =============================================================================
// File        : tb/tb_ecg_conv_pool.v
// Project     : Low-Power INT8 1D-CNN ECG Heartbeat Classification Accelerator
// Course      : ACK3DAB3 - Digital System Applications (Telkom University)
// Author      : Firdaus Arif Ramadhani (101032300131)
// Description : Self-checking Verilog-2001 testbench for ecg_conv_pool.v.
//               Validates async reset, init/update/commit protocol, all-negative
//               windows, INT8 extremes, idle hold, same-index combinational read,
//               POOL_SIZE = 1, priority rules, clr_en, overwrite, and out-of-range
//               indices (on a second non-power-of-two instance).
// =============================================================================

`timescale 1ns/1ps

module tb_ecg_conv_pool;

    localparam CLK_PERIOD = 20;  // 50 MHz

    reg               clk;
    reg               rst_n;
    reg               clr_en;
    reg               pool_init;
    reg               pool_update;
    reg               pool_commit;
    reg  [3:0]        wr_idx;
    reg  signed [7:0] conv_val_in;
    reg  [3:0]        rd_idx;
    wire signed [7:0] rd_data;
    wire signed [7:0] pool_max_dbg;

    // Second instance with FC_IN_LEN = 12 (ADDR_W = 4) to test bounds check
    reg               b_clr_en;
    reg               b_init;
    reg               b_update;
    reg               b_commit;
    reg  [3:0]        b_wr_idx;
    reg  signed [7:0] b_val_in;
    reg  [3:0]        b_rd_idx;
    wire signed [7:0] b_rd_data;
    wire signed [7:0] b_max_dbg;

    reg signed [7:0] exp_mem [0:15];
    reg signed [7:0] win_max;
    reg signed [7:0] sample_val;

    integer check_cnt;
    integer err_cnt;
    integer idx;
    integer tap;

    ecg_conv_pool #(
        .FC_IN_LEN(16),
        .DATA_W   (8),
        .ADDR_W   (4)
    ) dut (
        .clk         (clk),
        .rst_n       (rst_n),
        .clr_en      (clr_en),
        .pool_init   (pool_init),
        .pool_update (pool_update),
        .pool_commit (pool_commit),
        .wr_idx      (wr_idx),
        .conv_val_in (conv_val_in),
        .rd_idx      (rd_idx),
        .rd_data     (rd_data),
        .pool_max_dbg(pool_max_dbg)
    );

    ecg_conv_pool #(
        .FC_IN_LEN(12),
        .DATA_W   (8),
        .ADDR_W   (4)
    ) dut_bounds (
        .clk         (clk),
        .rst_n       (rst_n),
        .clr_en      (b_clr_en),
        .pool_init   (b_init),
        .pool_update (b_update),
        .pool_commit (b_commit),
        .wr_idx      (b_wr_idx),
        .conv_val_in (b_val_in),
        .rd_idx      (b_rd_idx),
        .rd_data     (b_rd_data),
        .pool_max_dbg(b_max_dbg)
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

    task apply_cycle;
        input              c_clr;
        input              c_init;
        input              c_upd;
        input              c_com;
        input [3:0]        c_widx;
        input signed [7:0] c_val;
        begin
            @(negedge clk);
            clr_en      = c_clr;
            pool_init   = c_init;
            pool_update = c_upd;
            pool_commit = c_com;
            wr_idx      = c_widx;
            conv_val_in = c_val;
            @(posedge clk);
            #1;
        end
    endtask

    task check_all_mem;
        input [255:0] label;
        integer j;
        begin
            // Deassert control strobes before multi-ns combinational sweep
            @(negedge clk);
            clr_en      = 1'b0;
            pool_init   = 1'b0;
            pool_update = 1'b0;
            pool_commit = 1'b0;
            for (j = 0; j < 16; j = j + 1) begin
                rd_idx = j[3:0];
                #1;
                check_cnt = check_cnt + 1;
                if (rd_data !== exp_mem[j]) begin
                    $display("FAIL [%0t ps] %0s[%0d]: got=%0d expected=%0d",
                             $time, label, j, rd_data, exp_mem[j]);
                    err_cnt = err_cnt + 1;
                end
            end
        end
    endtask

    initial begin
        $dumpfile("tb_ecg_conv_pool.vcd");
        $dumpvars(0, tb_ecg_conv_pool);

        check_cnt   = 0;
        err_cnt     = 0;
        clr_en      = 1'b0;
        pool_init   = 1'b0;
        pool_update = 1'b0;
        pool_commit = 1'b0;
        wr_idx      = 4'd0;
        conv_val_in = 8'sd0;
        rd_idx      = 4'd0;

        b_clr_en = 1'b0;
        b_init   = 1'b0;
        b_update = 1'b0;
        b_commit = 1'b0;
        b_wr_idx = 4'd0;
        b_val_in = 8'sd0;
        b_rd_idx = 4'd0;

        for (idx = 0; idx < 16; idx = idx + 1) exp_mem[idx] = 8'sd0;

        // ---------------------------------------------------------------------
        // 1. Async reset clears pool_max_reg and all 16 fmap_mem entries
        // ---------------------------------------------------------------------
        rst_n = 1'b0;
        #2;
        check_s8(pool_max_dbg, 8'sd0, "T1_rst_max");
        check_all_mem("T1_rst_mem");
        @(negedge clk);
        rst_n = 1'b1;

        // ---------------------------------------------------------------------
        // 2. All-negative window (POOL_SIZE = 7) into index 0
        //    Verifies signed comparison (-1 > -3 > ... > -128)
        // ---------------------------------------------------------------------
        rd_idx = 4'd0;  // Keep rd_idx constant to test combinational update on commit
        apply_cycle(0, 1, 0, 0, 4'd0, -8'sd128);
        check_s8(pool_max_dbg, -8'sd128, "T2_neg_init");
        apply_cycle(0, 0, 1, 0, 4'd0, -8'sd50);
        check_s8(pool_max_dbg, -8'sd50, "T2_neg_upd1");
        apply_cycle(0, 0, 1, 0, 4'd0, -8'sd100);
        check_s8(pool_max_dbg, -8'sd50, "T2_neg_upd2");
        apply_cycle(0, 0, 1, 0, 4'd0, -8'sd50);   // Equal value
        check_s8(pool_max_dbg, -8'sd50, "T2_neg_upd3");
        apply_cycle(0, 0, 1, 0, 4'd0, -8'sd12);
        check_s8(pool_max_dbg, -8'sd12, "T2_neg_upd4");
        // Idle cycle must ignore conv_val_in = +127
        apply_cycle(0, 0, 0, 0, 4'd0,  8'sd127);
        check_s8(pool_max_dbg, -8'sd12, "T2_idle_hold");
        apply_cycle(0, 0, 1, 0, 4'd0, -8'sd80);
        check_s8(pool_max_dbg, -8'sd12, "T2_neg_upd5");
        check_s8(rd_data,       8'sd0,  "T2_pre_commit_rd");
        // Last sample wins (-1) and commits directly
        apply_cycle(0, 0, 1, 1, 4'd0, -8'sd1);
        exp_mem[0] = -8'sd1;
        check_s8(pool_max_dbg,  8'sd0,  "T2_post_commit_max");
        check_s8(rd_data,      -8'sd1,  "T2_post_commit_rd");

        // ---------------------------------------------------------------------
        // 3. Max at first sample, max = 0, and INT8 max = +127
        // ---------------------------------------------------------------------
        apply_cycle(0, 1, 0, 0, 4'd1,  8'sd99);
        apply_cycle(0, 0, 1, 0, 4'd1,  8'sd40);
        apply_cycle(0, 0, 1, 1, 4'd1, -8'sd128);
        exp_mem[1] = 8'sd99;

        apply_cycle(0, 1, 0, 0, 4'd2, -8'sd4);
        apply_cycle(0, 0, 1, 0, 4'd2,  8'sd0);
        apply_cycle(0, 0, 1, 1, 4'd2, -8'sd9);
        exp_mem[2] = 8'sd0;

        apply_cycle(0, 1, 0, 0, 4'd3,  8'sd10);
        apply_cycle(0, 0, 1, 0, 4'd3,  8'sd127);
        apply_cycle(0, 0, 1, 1, 4'd3,  8'sd126);
        exp_mem[3] = 8'sd127;

        // ---------------------------------------------------------------------
        // 4. Degenerate POOL_SIZE = 1 (pool_init=1 & pool_commit=1)
        // ---------------------------------------------------------------------
        apply_cycle(0, 1, 0, 1, 4'd4, -8'sd128);
        exp_mem[4] = -8'sd128;
        check_s8(pool_max_dbg, 8'sd0, "T4_deg1_max_reset");

        // ---------------------------------------------------------------------
        // 5. Priority: pool_init overrides pool_update when both asserted
        // ---------------------------------------------------------------------
        apply_cycle(0, 1, 0, 0, 4'd5, 8'sd120);
        apply_cycle(0, 1, 1, 0, 4'd5, 8'sd7);  // Must re-seed to 7, not keep 120
        check_s8(pool_max_dbg, 8'sd7, "T5_init_over_upd");
        // Commit alone (init=0, update=0, commit=1) commits current pool_max_reg
        apply_cycle(0, 0, 0, 1, 4'd5, 8'sd127);
        exp_mem[5] = 8'sd7;
        check_s8(pool_max_dbg, 8'sd0, "T5_commit_alone_max");

        // ---------------------------------------------------------------------
        // 6. Deterministic 7-sample windows across remaining indices 6..15
        // ---------------------------------------------------------------------
        for (idx = 6; idx < 16; idx = idx + 1) begin
            win_max = -8'sd128;
            for (tap = 0; tap < 7; tap = tap + 1) begin
                sample_val = ((idx * 37 + tap * 53) & 8'hFF) - 8'sd128;
                if (tap == 0) begin
                    win_max = sample_val;
                    apply_cycle(0, 1, 0, 0, idx[3:0], sample_val);
                end else if (tap == 6) begin
                    if (sample_val > win_max) win_max = sample_val;
                    apply_cycle(0, 0, 1, 1, idx[3:0], sample_val);
                end else begin
                    if (sample_val > win_max) win_max = sample_val;
                    apply_cycle(0, 0, 1, 0, idx[3:0], sample_val);
                end
            end
            exp_mem[idx] = win_max;
        end
        check_all_mem("T6_full_16_entries");

        // ---------------------------------------------------------------------
        // 7. Overwrite index 3 with a smaller value; neighbors stay intact
        // ---------------------------------------------------------------------
        apply_cycle(0, 1, 0, 1, 4'd3, 8'sd5);
        exp_mem[3] = 8'sd5;
        check_all_mem("T7_overwrite");

        // ---------------------------------------------------------------------
        // 8. clr_en has priority over init/update/commit and clears everything
        // ---------------------------------------------------------------------
        apply_cycle(0, 1, 0, 0, 4'd0, 8'sd77);
        apply_cycle(1, 1, 1, 1, 4'd0, 8'sd99);
        for (idx = 0; idx < 16; idx = idx + 1) exp_mem[idx] = 8'sd0;
        check_s8(pool_max_dbg, 8'sd0, "T8_clr_max");
        check_all_mem("T8_clr_mem");

        // ---------------------------------------------------------------------
        // 9. Mid-window async reset
        // ---------------------------------------------------------------------
        apply_cycle(0, 1, 0, 0, 4'd2, 8'sd64);
        apply_cycle(0, 1, 0, 1, 4'd2, 8'sd64);
        apply_cycle(0, 1, 0, 0, 4'd2, 8'sd33);
        #3;
        rst_n = 1'b0;
        #1;
        check_s8(pool_max_dbg, 8'sd0, "T9_mid_rst_max");
        check_all_mem("T9_mid_rst_mem");
        @(negedge clk);
        clr_en      = 1'b0;
        pool_init   = 1'b0;
        pool_update = 1'b0;
        pool_commit = 1'b0;
        rst_n       = 1'b1;

        // ---------------------------------------------------------------------
        // 10. Out-of-range bounds check on FC_IN_LEN = 12 instance
        // ---------------------------------------------------------------------
        @(negedge clk);
        b_init = 1'b1; b_commit = 1'b1; b_wr_idx = 4'd11; b_val_in = 8'sd42;
        @(posedge clk); #1;
        @(negedge clk);
        b_wr_idx = 4'd12; b_val_in = 8'sd88;  // Out of range
        @(posedge clk); #1;
        @(negedge clk);
        b_wr_idx = 4'd15; b_val_in = -8'sd15; // Out of range
        @(posedge clk); #1;
        @(negedge clk);
        b_init = 1'b0; b_commit = 1'b0;

        b_rd_idx = 4'd11; #1; check_s8(b_rd_data, 8'sd42, "T10_valid_11");
        b_rd_idx = 4'd12; #1; check_s8(b_rd_data, 8'sd0,  "T10_oor_12");
        b_rd_idx = 4'd15; #1; check_s8(b_rd_data, 8'sd0,  "T10_oor_15");

        // ---------------------------------------------------------------------
        // Summary
        // ---------------------------------------------------------------------
        if (err_cnt == 0) begin
            $display("PASS: tb_ecg_conv_pool (%0d/%0d checks, 0 errors)",
                     check_cnt, check_cnt);
        end else begin
            $display("FAIL: tb_ecg_conv_pool (%0d errors out of %0d checks)",
                     err_cnt, check_cnt);
        end
        $finish;
    end

endmodule
