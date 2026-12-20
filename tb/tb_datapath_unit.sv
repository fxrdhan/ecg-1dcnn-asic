// =============================================================================
// File        : tb/tb_datapath_unit.sv
// Project     : Low-Power INT8 1D-CNN ECG Heartbeat Classification Accelerator
// Author      : Firdaus Arif Ramadhani (101032300131) - Datapath Lead
// Description : Self-checking unit testbench verifying all datapath blocks
//               (ecg_weights_pkg, ecg_mac, ecg_input_buf, ecg_conv_pool,
//               ecg_fc_argmax) bit-exact against reference integer arithmetic.
//               Note: Full top-level core TB is tb/tb_ecg_cnn_core.sv.
// =============================================================================

`timescale 1ns/1ps

module tb_datapath_unit;

    import ecg_weights_pkg::*;

    // Clock & Reset (50 MHz -> 20 ns period)
    logic clk;
    logic rst_n;

    initial clk = 1'b0;
    always #10 clk = ~clk;

    // -------------------------------------------------------------------------
    // DUT 1: ecg_mac
    // -------------------------------------------------------------------------
    logic                     mac_acc_clear;
    logic                     mac_acc_load;
    logic signed [ACC_W-1:0]  mac_bias_in;
    logic                     mac_en;
    logic signed [DATA_W-1:0] mac_a_in;
    logic signed [DATA_W-1:0] mac_b_in;
    logic                     mac_req_en;
    logic                     mac_relu_en;
    logic [MULT_W-1:0]        mac_mult_in;
    logic [SHIFT_W-1:0]       mac_shift_in;
    logic signed [ACC_W-1:0]  mac_acc_out;
    logic signed [DATA_W-1:0] mac_q_out;

    ecg_mac #(
        .DATA_W  (DATA_W),
        .ACC_W   (ACC_W),
        .MULT_W  (MULT_W),
        .SHIFT_W (SHIFT_W)
    ) u_mac (
        .clk       (clk),
        .rst_n     (rst_n),
        .acc_clear (mac_acc_clear),
        .acc_load  (mac_acc_load),
        .bias_in   (mac_bias_in),
        .mac_en    (mac_en),
        .a_in      (mac_a_in),
        .b_in      (mac_b_in),
        .req_en    (mac_req_en),
        .relu_en   (mac_relu_en),
        .mult_in   (mac_mult_in),
        .shift_in  (mac_shift_in),
        .acc_out   (mac_acc_out),
        .q_out     (mac_q_out)
    );

    // -------------------------------------------------------------------------
    // DUT 2: ecg_input_buf
    // -------------------------------------------------------------------------
    logic                     ibuf_clr_en;
    logic                     ibuf_wr_en;
    logic [IN_ADDR_W-1:0]     ibuf_wr_addr;
    logic signed [DATA_W-1:0] ibuf_wr_data;
    logic [IN_ADDR_W-1:0]     ibuf_rd_addr;
    logic signed [DATA_W-1:0] ibuf_rd_data;

    ecg_input_buf #(
        .INPUT_LEN (INPUT_LEN),
        .DATA_W    (DATA_W),
        .ADDR_W    (IN_ADDR_W)
    ) u_ibuf (
        .clk     (clk),
        .rst_n   (rst_n),
        .clr_en  (ibuf_clr_en),
        .wr_en   (ibuf_wr_en),
        .wr_addr (ibuf_wr_addr),
        .wr_data (ibuf_wr_data),
        .rd_addr (ibuf_rd_addr),
        .rd_data (ibuf_rd_data)
    );

    // -------------------------------------------------------------------------
    // DUT 3: ecg_conv_pool
    // -------------------------------------------------------------------------
    logic                     pool_clr_en;
    logic                     pool_init;
    logic                     pool_update;
    logic                     pool_commit;
    logic [FC_ADDR_W-1:0]     pool_wr_idx;
    logic signed [DATA_W-1:0] pool_conv_val;
    logic [FC_ADDR_W-1:0]     pool_rd_idx;
    logic signed [DATA_W-1:0] pool_rd_data;
    logic signed [DATA_W-1:0] pool_max_dbg;

    ecg_conv_pool #(
        .FC_IN_LEN (FC_IN_LEN),
        .DATA_W    (DATA_W),
        .ADDR_W    (FC_ADDR_W)
    ) u_pool (
        .clk          (clk),
        .rst_n        (rst_n),
        .clr_en       (pool_clr_en),
        .pool_init    (pool_init),
        .pool_update  (pool_update),
        .pool_commit  (pool_commit),
        .wr_idx       (pool_wr_idx),
        .conv_val_in  (pool_conv_val),
        .rd_idx       (pool_rd_idx),
        .rd_data      (pool_rd_data),
        .pool_max_dbg (pool_max_dbg)
    );

    // -------------------------------------------------------------------------
    // DUT 4: ecg_fc_argmax
    // -------------------------------------------------------------------------
    logic                    fc_score_clear;
    logic                    fc_latch_en;
    logic                    fc_class_sel;
    logic signed [ACC_W-1:0] fc_acc_in;
    logic                    fc_argmax_en;
    logic signed [ACC_W-1:0] fc_score_normal;
    logic signed [ACC_W-1:0] fc_score_arrh;
    logic                    fc_pred_class;
    logic signed [ACC_W-1:0] fc_score_margin;

    ecg_fc_argmax #(
        .ACC_W (ACC_W)
    ) u_fc_argmax (
        .clk              (clk),
        .rst_n            (rst_n),
        .score_clear      (fc_score_clear),
        .latch_en         (fc_latch_en),
        .class_sel        (fc_class_sel),
        .acc_in           (fc_acc_in),
        .argmax_en        (fc_argmax_en),
        .score_normal     (fc_score_normal),
        .score_arrhythmia (fc_score_arrh),
        .pred_class       (fc_pred_class),
        .score_margin     (fc_score_margin)
    );

    // -------------------------------------------------------------------------
    // Reference Golden Integer Requantizer (matches Jacob et al., CVPR 2018)
    // -------------------------------------------------------------------------
    function automatic logic signed [7:0] ref_requant(
        input logic signed [31:0] acc,
        input logic [15:0]        mult,
        input logic [4:0]         shift,
        input logic               relu
    );
        logic signed [63:0] prod;
        logic signed [63:0] rb;
        logic signed [63:0] sh;
        prod = 64'(acc) * 64'($signed({1'b0, mult}));
        if (shift == 5'd0) begin
            sh = prod;
        end else begin
            rb = 64'sd1 <<< (shift - 5'd1);
            sh = (prod + rb) >>> shift;
        end
        if (relu && (sh < 64'sd0))      return 8'sd0;
        else if (sh > 64'sd127)         return 8'sd127;
        else if (sh < -64'sd128)        return -8'sd128;
        else                            return sh[7:0];
    endfunction

    // Tracking counters
    int err_cnt;
    int check_cnt;

    task automatic check_int32(
        input string              label,
        input logic signed [31:0] got,
        input logic signed [31:0] exp
    );
        check_cnt++;
        if (got !== exp) begin
            $display("[FAIL] %s: got=%0d exp=%0d", label, got, exp);
            err_cnt++;
        end
    endtask

    task automatic check_int8(
        input string             label,
        input logic signed [7:0] got,
        input logic signed [7:0] exp
    );
        check_cnt++;
        if (got !== exp) begin
            $display("[FAIL] %s: got=%0d exp=%0d", label, got, exp);
            err_cnt++;
        end
    endtask

    task automatic check_bit(
        input string label,
        input logic  got,
        input logic  exp
    );
        check_cnt++;
        if (got !== exp) begin
            $display("[FAIL] %s: got=%0b exp=%0b", label, got, exp);
            err_cnt++;
        end
    endtask

    task automatic idle_all();
        mac_acc_clear  = 1'b0;
        mac_acc_load   = 1'b0;
        mac_bias_in    = 32'sd0;
        mac_en         = 1'b0;
        mac_a_in       = 8'sd0;
        mac_b_in       = 8'sd0;
        mac_req_en     = 1'b0;
        mac_relu_en    = 1'b1;
        mac_mult_in    = CONV_MULT;
        mac_shift_in   = CONV_SHIFT;
        ibuf_clr_en    = 1'b0;
        ibuf_wr_en     = 1'b0;
        ibuf_wr_addr   = '0;
        ibuf_wr_data   = 8'sd0;
        ibuf_rd_addr   = '0;
        pool_clr_en    = 1'b0;
        pool_init      = 1'b0;
        pool_update    = 1'b0;
        pool_commit    = 1'b0;
        pool_wr_idx    = '0;
        pool_conv_val  = 8'sd0;
        pool_rd_idx    = '0;
        fc_score_clear = 1'b0;
        fc_latch_en    = 1'b0;
        fc_class_sel   = 1'b0;
        fc_acc_in      = 32'sd0;
        fc_argmax_en   = 1'b0;
    endtask

    // Module-level beat buffer (portable across both Verilator and Icarus Verilog)
    logic signed [7:0] beat_buf [0:INPUT_LEN-1];

    // Helper: run full bit-exact datapath pipeline on beat_buf[0:INPUT_LEN-1]
    task automatic run_pipeline_beat(
        input string beat_name
    );
        logic signed [7:0]  ref_fmap [0:FC_IN_LEN-1];
        logic signed [31:0] ref_acc;
        logic signed [7:0]  ref_q;
        logic signed [7:0]  ref_max;
        logic signed [31:0] ref_score [0:1];
        logic               ref_pred;
        int f, p, j, k, pos, feat_idx, c;

        // Clear all buffers
        @(negedge clk);
        ibuf_clr_en    = 1'b1;
        pool_clr_en    = 1'b1;
        fc_score_clear = 1'b1;
        mac_acc_clear  = 1'b1;
        @(posedge clk); #1;
        idle_all();

        // 1. Load 32 samples into ecg_input_buf
        for (int i = 0; i < INPUT_LEN; i++) begin
            @(negedge clk);
            ibuf_wr_en   = 1'b1;
            ibuf_wr_addr = IN_ADDR_W'(i);
            ibuf_wr_data = beat_buf[i];
            @(posedge clk); #1;
        end
        ibuf_wr_en = 1'b0;

        // 2. Run Layer 1 Conv1D + ReLU + Fused MaxPool1D
        for (f = 0; f < CONV_FILTERS; f++) begin
            for (p = 0; p < POOL_OUT_LEN; p++) begin
                ref_max = 8'sd0;
                for (j = 0; j < POOL_SIZE; j++) begin
                    pos = p * POOL_SIZE + j;

                    // Reference Conv1D dot product + bias
                    ref_acc = get_conv_bias(FILT_W'(f));
                    for (k = 0; k < KERNEL_SIZE; k++) begin
                        ref_acc = ref_acc + 32'(beat_buf[pos + k]) * 32'(get_conv_weight(FILT_W'(f), KERN_W'(k)));
                    end
                    ref_q = ref_requant(ref_acc, CONV_MULT, CONV_SHIFT, 1'b1);
                    if (j == 0) begin
                        ref_max = ref_q;
                    end else if ($signed(ref_q) > $signed(ref_max)) begin
                        ref_max = ref_q;
                    end

                    // Hardware: bias load fused with tap k=0, then taps k=1..KERNEL_SIZE-1
                    for (k = 0; k < KERNEL_SIZE; k++) begin
                        @(negedge clk);
                        ibuf_rd_addr = IN_ADDR_W'(pos + k);
                        #1;
                        mac_acc_load = (k == 0);
                        mac_bias_in  = get_conv_bias(FILT_W'(f));
                        mac_en       = 1'b1;
                        mac_a_in     = ibuf_rd_data;
                        mac_b_in     = get_conv_weight(FILT_W'(f), KERN_W'(k));
                        mac_req_en   = 1'b0;
                        @(posedge clk); #1;
                    end

                    // Requantize + Fused MaxPool update/commit cycle
                    @(negedge clk);
                    mac_acc_load  = 1'b0;
                    mac_en        = 1'b0;
                    mac_req_en    = 1'b1;
                    mac_relu_en   = 1'b1;
                    mac_mult_in   = CONV_MULT;
                    mac_shift_in  = CONV_SHIFT;
                    #1;
                    check_int32({beat_name, " conv acc"}, mac_acc_out, ref_acc);
                    check_int8({beat_name, " conv q"}, mac_q_out, ref_q);

                    pool_conv_val = mac_q_out;
                    pool_init     = (j == 0);
                    pool_update   = (j != 0);
                    pool_commit   = (j == POOL_SIZE - 1);
                    pool_wr_idx   = FC_ADDR_W'(f * POOL_OUT_LEN + p);
                    @(posedge clk); #1;
                    mac_req_en  = 1'b0;
                    pool_init   = 1'b0;
                    pool_update = 1'b0;
                    pool_commit = 1'b0;
                    if (j < POOL_SIZE - 1) begin
                        check_int8({beat_name, " pool running max"}, pool_max_dbg, ref_max);
                    end else begin
                        check_int8({beat_name, " pool max reset"}, pool_max_dbg, 8'sd0);
                    end
                end
                ref_fmap[f * POOL_OUT_LEN + p] = ref_max;
            end
        end

        // Verify all 16 pooled features in ecg_conv_pool
        for (feat_idx = 0; feat_idx < FC_IN_LEN; feat_idx++) begin
            @(negedge clk);
            pool_rd_idx = FC_ADDR_W'(feat_idx);
            #1;
            check_int8({beat_name, " pooled fmap"}, pool_rd_data, ref_fmap[feat_idx]);
        end

        // 3. Run Layer 2 Fully Connected + Argmax
        for (c = 0; c < NUM_CLASSES; c++) begin
            ref_score[c] = get_fc_bias(c[0]);
            for (feat_idx = 0; feat_idx < FC_IN_LEN; feat_idx++) begin
                ref_score[c] = ref_score[c] + 32'(ref_fmap[feat_idx]) * 32'(get_fc_weight(c[0], FC_ADDR_W'(feat_idx)));

                @(negedge clk);
                pool_rd_idx  = FC_ADDR_W'(feat_idx);
                #1;
                mac_acc_load = (feat_idx == 0);
                mac_bias_in  = get_fc_bias(c[0]);
                mac_en       = 1'b1;
                mac_a_in     = pool_rd_data;
                mac_b_in     = get_fc_weight(c[0], FC_ADDR_W'(feat_idx));
                @(posedge clk); #1;
            end

            // Latch INT32 score into ecg_fc_argmax
            @(negedge clk);
            mac_acc_load = 1'b0;
            mac_en       = 1'b0;
            fc_latch_en  = 1'b1;
            fc_class_sel = c[0];
            fc_acc_in    = mac_acc_out;
            @(posedge clk); #1;
            fc_latch_en = 1'b0;
        end

        // Trigger Argmax
        @(negedge clk);
        fc_argmax_en = 1'b1;
        @(posedge clk); #1;
        fc_argmax_en = 1'b0;

        ref_pred = ($signed(ref_score[1]) > $signed(ref_score[0]));
        check_int32({beat_name, " score_normal"},     fc_score_normal, ref_score[0]);
        check_int32({beat_name, " score_arrhythmia"}, fc_score_arrh,   ref_score[1]);
        check_bit  ({beat_name, " pred_class"},       fc_pred_class,   ref_pred);
        check_int32({beat_name, " score_margin"},     fc_score_margin, ref_score[1] - ref_score[0]);

        $display("[INFO] Pipeline '%s': score_normal=%0d, score_arrh=%0d, pred=%0d (%s)",
                 beat_name, fc_score_normal, fc_score_arrh, fc_pred_class,
                 fc_pred_class ? "ARRHYTHMIA" : "NORMAL");
    endtask

    // -------------------------------------------------------------------------
    // Main Verification Sequence
    // -------------------------------------------------------------------------
    initial begin
        $dumpfile("tb/datapath_unit.vcd");
        $dumpvars(0, tb_datapath_unit);

        err_cnt   = 0;
        check_cnt = 0;
        rst_n     = 1'b0;
        idle_all();
        repeat (2) @(posedge clk);
        #1;
        rst_n = 1'b1;

        // ---------------------------------------------------------------------
        // SUITE 1: ecg_mac unit tests (MAC, operand isolation, rounding, clamp)
        // ---------------------------------------------------------------------
        @(negedge clk);
        mac_acc_load = 1'b1;
        mac_bias_in  = 32'sd100;
        mac_en       = 1'b1;
        mac_a_in     = -8'sd10;
        mac_b_in     =  8'sd5;     // 100 + (-50) = 50
        @(posedge clk); #1;
        check_int32("MAC fused load+mul", mac_acc_out, 32'sd50);

        @(negedge clk);
        mac_acc_load = 1'b0;
        mac_en       = 1'b1;
        mac_a_in     = -8'sd128;
        mac_b_in     = -8'sd128;   // 50 + 16384 = 16434
        @(posedge clk); #1;
        check_int32("MAC -128*-128", mac_acc_out, 32'sd16434);

        // Operand isolation check: req_en=0 -> q_out must be 0
        mac_en     = 1'b0;
        mac_req_en = 1'b0;
        #1;
        check_int8("MAC req_en=0 gated", mac_q_out, 8'sd0);

        // Overflow saturation check: 16434 * 1 >> 0 -> clamp +127
        mac_req_en   = 1'b1;
        mac_relu_en  = 1'b1;
        mac_mult_in  = 16'd1;
        mac_shift_in = 5'd0;
        #1;
        check_int8("MAC saturate +127", mac_q_out, 8'sd127);

        // Round-to-nearest check: acc=50 -> load 5, M0=1, shift=1 => (5+1)>>1 = 3
        @(negedge clk);
        mac_acc_load = 1'b1;
        mac_bias_in  = 32'sd5;
        mac_en       = 1'b0;
        @(posedge clk); #1;
        mac_acc_load = 1'b0;
        mac_req_en   = 1'b1;
        mac_relu_en  = 1'b1;
        mac_mult_in  = 16'd1;
        mac_shift_in = 5'd1;
        #1;
        check_int8("MAC round (5+1)>>1=3", mac_q_out, 8'sd3);

        // Negative ReLU clamp & signed underflow clamp
        @(negedge clk);
        mac_acc_load = 1'b1;
        mac_bias_in  = -32'sd500;
        @(posedge clk); #1;
        mac_acc_load = 1'b0;
        mac_req_en   = 1'b1;
        mac_relu_en  = 1'b1;
        mac_mult_in  = 16'd1;
        mac_shift_in = 5'd0;
        #1;
        check_int8("MAC ReLU clamp 0", mac_q_out, 8'sd0);
        mac_relu_en  = 1'b0;
        #1;
        check_int8("MAC signed clamp -128", mac_q_out, -8'sd128);
        mac_req_en   = 1'b0;

        // ---------------------------------------------------------------------
        // SUITE 2: ecg_input_buf extreme values & clear
        // ---------------------------------------------------------------------
        for (int i = 0; i < INPUT_LEN; i++) begin
            @(negedge clk);
            ibuf_wr_en   = 1'b1;
            ibuf_wr_addr = IN_ADDR_W'(i);
            ibuf_wr_data = (i == 0) ? -8'sd128 : (i == 31) ? 8'sd127 : 8'(i * 3 - 40);
            @(posedge clk); #1;
        end
        ibuf_wr_en = 1'b0;
        for (int i = 0; i < INPUT_LEN; i++) begin
            ibuf_rd_addr = IN_ADDR_W'(i);
            #1;
            check_int8("IBUF readback", ibuf_rd_data,
                       (i == 0) ? -8'sd128 : (i == 31) ? 8'sd127 : 8'(i * 3 - 40));
        end
        @(negedge clk);
        ibuf_clr_en = 1'b1;
        @(posedge clk); #1;
        ibuf_clr_en = 1'b0;
        ibuf_rd_addr = 5'd0;
        #1;
        check_int8("IBUF clear", ibuf_rd_data, 8'sd0);

        // ---------------------------------------------------------------------
        // SUITE 3: ecg_fc_argmax edge cases (normal, arrhythmia, negative, tie)
        // ---------------------------------------------------------------------
        // Case A: Tie (-42 == -42) -> must pick Normal (0) matching np.argmax
        @(negedge clk); fc_latch_en = 1'b1; fc_class_sel = 1'b0; fc_acc_in = -32'sd42; @(posedge clk); #1;
        @(negedge clk); fc_latch_en = 1'b1; fc_class_sel = 1'b1; fc_acc_in = -32'sd42; @(posedge clk); #1;
        @(negedge clk); fc_latch_en = 1'b0; fc_argmax_en = 1'b1; @(posedge clk); #1;
        fc_argmax_en = 1'b0;
        check_bit("ARGMAX tie -> 0", fc_pred_class, 1'b0);

        // Case B: Negative winner (-10 > -50) -> Arrhythmia (1)
        @(negedge clk); fc_latch_en = 1'b1; fc_class_sel = 1'b0; fc_acc_in = -32'sd50; @(posedge clk); #1;
        @(negedge clk); fc_latch_en = 1'b1; fc_class_sel = 1'b1; fc_acc_in = -32'sd10; @(posedge clk); #1;
        @(negedge clk); fc_latch_en = 1'b0; fc_argmax_en = 1'b1; @(posedge clk); #1;
        fc_argmax_en = 1'b0;
        check_bit("ARGMAX -10 > -50 -> 1", fc_pred_class, 1'b1);
        check_int32("ARGMAX margin", fc_score_margin, 32'sd40);

        // ---------------------------------------------------------------------
        // SUITE 4: End-to-End Datapath Pipeline (Normal-like & Arrhythmia-like)
        // ---------------------------------------------------------------------
        // Synthetic sharp upright QRS (Normal-like)
        for (int i = 0; i < INPUT_LEN; i++) begin
            beat_buf[i] = 8'sd0;
        end
        beat_buf[8]  =  8'sd10; beat_buf[9]  =  8'sd15; beat_buf[10] = 8'sd8;   // P wave
        beat_buf[13] = -8'sd12; beat_buf[14] =  8'sd95; beat_buf[15] = 8'sd110; // sharp R peak
        beat_buf[16] =  8'sd70; beat_buf[17] = -8'sd20;                         // S dip
        beat_buf[22] =  8'sd18; beat_buf[23] =  8'sd25; beat_buf[24] = 8'sd15;  // T wave
        run_pipeline_beat("Normal_Synth");

        // Synthetic wide inverted PVC beat (Arrhythmia-like)
        for (int i = 0; i < INPUT_LEN; i++) begin
            beat_buf[i] = 8'sd0;
        end
        beat_buf[10] = -8'sd35; beat_buf[11] = -8'sd75; beat_buf[12] = -8'sd110;
        beat_buf[13] = -8'sd120; beat_buf[14] = -8'sd95; beat_buf[15] = -8'sd60;
        beat_buf[16] = -8'sd25; beat_buf[17] =  8'sd15; beat_buf[18] =  8'sd30;
        beat_buf[19] =  8'sd20;
        run_pipeline_beat("Arrh_Synth");

        // Final Summary
        $display("============================================================");
        if (check_cnt != 755) $fatal(1, "expected 755 checks, got %0d", check_cnt);
        if (err_cnt == 0) begin
            $display("PASS: All %0d datapath bit-exact checks passed (0 errors).", check_cnt);
        end else begin
            $fatal(1, "FAIL: %0d errors out of %0d checks.", err_cnt, check_cnt);
        end
        $display("============================================================");
        $finish;
    end

    initial #5ms $fatal(1, "datapath timeout");
endmodule
