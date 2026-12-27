// src/ecg_cnn_core.sv — Inti 1D-CNN INT8 portabel dengan FSM kendali 6 keadaan (628 siklus tanpa jeda).
// Penulis: Dio Al Iqbal Framoko (101032400060)

`timescale 1ns/1ps

module ecg_cnn_core
    import ecg_weights_pkg::*;
(
    input  logic               clk,
    input  logic               rst_n,
    input  logic               start,
    input  logic signed [7:0]  sample_in,
    input  logic               sample_valid,
    output logic               sample_ready,
    output logic               busy,
    output logic               done,
    output logic               pred_class,
    output logic signed [31:0] score_normal,
    output logic signed [31:0] score_arrhythmia,
    output logic [15:0]        cycle_count
);

    localparam int POS_W  = $clog2(CONV_OUT_LEN);   // 5 bit (0..27)
    localparam int PJ_W   = $clog2(POOL_SIZE);      // 3 bit (0..6)
    localparam int PB_W   = $clog2(POOL_OUT_LEN);   // 2 bit (0..3)
    localparam int CLS_W  = $clog2(NUM_CLASSES);    // 1 bit (0..1)

    // --- State FSM dan pencacah kendali ---
    ecg_state_t state_q, state_d;

    logic [IN_ADDR_W-1:0] wr_addr_q;     // Indeks sampel saat ST_LOAD (0..31)
    logic [FILT_W-1:0]    filt_q;        // Indeks filter Conv1D (0..3)
    logic [POS_W-1:0]     pos_q;         // Posisi keluaran Conv1D (0..27)
    logic [KERN_W-1:0]    tap_q;         // Tap kernel Conv1D (0..4)
    logic [PJ_W-1:0]      pool_j_q;      // Posisi di dalam jendela pooling (0..6)
    logic [PB_W-1:0]      pool_bin_q;    // Indeks bin pooling (0..3)
    logic                 conv_last_q;   // Seluruh tap Conv1D selesai, menunggu 1 siklus akhir

    // Tahap rekuantisasi/pooling tunda untuk posisi yang tap terakhirnya baru selesai
    logic                 rq_valid_q;
    logic [PJ_W-1:0]      rq_j_q;
    logic [FC_ADDR_W-1:0] rq_idx_q;

    logic [FC_ADDR_W-1:0] feat_q;        // Indeks fitur saat ST_FC (0..15)
    logic                 cls_q;         // Kelas saat ST_FC (0: Normal, 1: Aritmia)
    logic                 fc_last_q;     // Menunggu 1 siklus penguncian akhir kelas Aritmia

    // --- Sinyal penghubung jalur data ---
    logic                     ib_wr_en;
    logic [IN_ADDR_W-1:0]     ib_rd_addr;
    logic signed [DATA_W-1:0] ib_rd_data;

    logic                     mac_acc_clear;
    logic                     mac_acc_load;
    logic signed [ACC_W-1:0]  mac_bias;
    logic                     mac_en;
    logic signed [DATA_W-1:0] mac_a;
    logic signed [DATA_W-1:0] mac_b;
    logic                     mac_req_en;
    logic signed [ACC_W-1:0]  mac_acc_out;
    logic signed [DATA_W-1:0] mac_q_out;

    logic                     pool_init;
    logic                     pool_update;
    logic                     pool_commit;
    logic [FC_ADDR_W-1:0]     pool_rd_idx;
    logic signed [DATA_W-1:0] pool_rd_data;

    logic                     fc_score_clear;
    logic                     fc_latch_en;
    logic                     fc_class_sel;
    logic                     fc_argmax_en;

    /* verilator lint_off UNUSEDSIGNAL */
    logic signed [DATA_W-1:0] pool_max_dbg;   // Sinyal debug jalur data
    logic signed [ACC_W-1:0]  score_margin;
    /* verilator lint_on UNUSEDSIGNAL */

    // --- Keluaran status inti ---
    logic start_accept;
    assign start_accept = start && ((state_q == ST_IDLE) || (state_q == ST_DONE));

    assign sample_ready = (state_q == ST_LOAD);
    assign busy         = (state_q == ST_LOAD) || (state_q == ST_CONV_POOL) ||
                          (state_q == ST_FC)   || (state_q == ST_ARGMAX);
    assign done         = (state_q == ST_DONE);

    // --- Logika keadaan berikutnya (total 628 siklus tanpa jeda: 1+32+561+33+1) ---
    logic conv_issue;      // Satu tap kernel sedang dijalankan pada siklus ini
    logic conv_tap_last;   // Tap terakhir untuk posisi konvolusi saat ini
    logic fc_issue;        // Satu operasi MAC FC sedang dijalankan pada siklus ini

    assign conv_issue    = (state_q == ST_CONV_POOL) && !conv_last_q;
    assign conv_tap_last = conv_issue && (tap_q == KERN_W'(KERNEL_SIZE - 1));
    assign fc_issue      = (state_q == ST_FC) && !fc_last_q;

    always_comb begin
        state_d = state_q;
        unique case (state_q)
            ST_IDLE:      if (start_accept) state_d = ST_LOAD;
            ST_LOAD:      if (sample_valid && (wr_addr_q == IN_ADDR_W'(INPUT_LEN - 1)))
                              state_d = ST_CONV_POOL;
            ST_CONV_POOL: if (conv_last_q) state_d = ST_FC;
            ST_FC:        if (fc_last_q)   state_d = ST_ARGMAX;
            ST_ARGMAX:    state_d = ST_DONE;
            ST_DONE:      if (start_accept) state_d = ST_LOAD;
            default:      state_d = ST_IDLE;
        endcase
    end

    // --- Kendali sekuensial dan pembaruan pencacah ---
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state_q     <= ST_IDLE;
            wr_addr_q   <= '0;
            filt_q      <= '0;
            pos_q       <= '0;
            tap_q       <= '0;
            pool_j_q    <= '0;
            pool_bin_q  <= '0;
            conv_last_q <= 1'b0;
            rq_valid_q  <= 1'b0;
            rq_j_q      <= '0;
            rq_idx_q    <= '0;
            feat_q      <= '0;
            cls_q       <= 1'b0;
            fc_last_q   <= 1'b0;
            cycle_count <= '0;
        end else begin
            state_q <= state_d;

            // Pencacah siklus inklusif sejak tepi penerimaan start hingga done
            if (start_accept)  cycle_count <= 16'd1;
            else if (busy)     cycle_count <= cycle_count + 16'd1;

            if (start_accept) begin
                wr_addr_q   <= '0;
                filt_q      <= '0;
                pos_q       <= '0;
                tap_q       <= '0;
                pool_j_q    <= '0;
                pool_bin_q  <= '0;
                conv_last_q <= 1'b0;
                rq_valid_q  <= 1'b0;
                feat_q      <= '0;
                cls_q       <= 1'b0;
                fc_last_q   <= 1'b0;
            end

            // ST_LOAD: majukan alamat tulis tiap sampel valid diterima
            if (ib_wr_en) wr_addr_q <= wr_addr_q + IN_ADDR_W'(1);

            // ST_CONV_POOL: urutkan tap (5), posisi (28), dan filter (4) = 560 siklus + 1 siklus akhir
            if (conv_issue) begin
                if (conv_tap_last) begin
                    tap_q      <= '0;
                    rq_valid_q <= 1'b1;
                    rq_j_q     <= pool_j_q;
                    rq_idx_q   <= {filt_q, pool_bin_q};

                    if (pos_q == POS_W'(CONV_OUT_LEN - 1)) begin
                        pos_q      <= '0;
                        pool_j_q   <= '0;
                        pool_bin_q <= '0;
                        if (filt_q == FILT_W'(CONV_FILTERS - 1)) conv_last_q <= 1'b1;
                        else                                     filt_q      <= filt_q + FILT_W'(1);
                    end else begin
                        pos_q <= pos_q + POS_W'(1);
                        if (pool_j_q == PJ_W'(POOL_SIZE - 1)) begin
                            pool_j_q   <= '0;
                            pool_bin_q <= pool_bin_q + PB_W'(1);
                        end else begin
                            pool_j_q <= pool_j_q + PJ_W'(1);
                        end
                    end
                end else begin
                    tap_q <= tap_q + KERN_W'(1);
                    if (tap_q == '0) rq_valid_q <= 1'b0;   // Tahap rekuantisasi/pool sudah selesai
                end
            end else if (state_q == ST_CONV_POOL) begin
                rq_valid_q  <= 1'b0;                       // Siklus pengosongan akhir Conv1D
                conv_last_q <= 1'b0;
            end

            // ST_FC: urutkan fitur (16) dan kelas (2) = 32 siklus + 1 siklus kunci akhir
            if (fc_issue) begin
                if (feat_q == FC_ADDR_W'(FC_IN_LEN - 1)) begin
                    feat_q <= '0;
                    if (cls_q == CLS_W'(NUM_CLASSES - 1)) fc_last_q <= 1'b1;
                    else                                  cls_q     <= 1'b1;
                end else begin
                    feat_q <= feat_q + FC_ADDR_W'(1);
                end
            end else if (state_q == ST_FC) begin
                fc_last_q <= 1'b0;
            end
        end
    end

    // --- Dekode kendali jalur data ---
    // Rekuantisasi + pooling posisi n tumpang tindih dengan tap 0 posisi n+1 (tanpa siklus ekstra)
    logic rq_fire;
    assign rq_fire = (state_q == ST_CONV_POOL) && rq_valid_q &&
                     (conv_last_q || (tap_q == '0));

    always_comb begin
        // Penyangga masukan (ecg_input_buf)
        ib_wr_en   = (state_q == ST_LOAD) && sample_valid;
        ib_rd_addr = IN_ADDR_W'(pos_q) + IN_ADDR_W'(tap_q);

        // Unit MAC bersama (ecg_mac)
        mac_acc_clear = start_accept;
        mac_acc_load  = 1'b0;
        mac_bias      = '0;
        mac_en        = 1'b0;
        mac_a         = '0;
        mac_b         = '0;
        mac_req_en    = rq_fire;

        if (conv_issue) begin
            mac_acc_load = (tap_q == '0);
            mac_bias     = get_conv_bias(filt_q);
            mac_en       = 1'b1;
            mac_a        = ib_rd_data;
            mac_b        = get_conv_weight(filt_q, tap_q);
        end else if (fc_issue) begin
            mac_acc_load = (feat_q == '0);
            mac_bias     = get_fc_bias(cls_q);
            mac_en       = 1'b1;
            mac_a        = pool_rd_data;
            mac_b        = get_fc_weight(cls_q, feat_q);
        end

        // MaxPool1D terpadu (ecg_conv_pool)
        pool_init   = rq_fire && (rq_j_q == '0);
        pool_update = rq_fire && (rq_j_q != '0);
        pool_commit = rq_fire && (rq_j_q == PJ_W'(POOL_SIZE - 1));
        pool_rd_idx = feat_q;

        // Kunci logit kelas pada siklus setelah fitur terakhir (siklus pertama Aritmia atau siklus akhir)
        fc_score_clear = start_accept;
        fc_latch_en    = (state_q == ST_FC) &&
                         ((fc_issue && cls_q && (feat_q == '0)) || fc_last_q);
        fc_class_sel   = fc_last_q;
        fc_argmax_en   = (state_q == ST_ARGMAX);
    end

    // --- Instansiasi blok jalur data ---
    ecg_input_buf #(
        .INPUT_LEN (INPUT_LEN),
        .DATA_W    (DATA_W)
    ) u_input_buf (
        .clk     (clk),
        .rst_n   (rst_n),
        .clr_en  (1'b0),
        .wr_en   (ib_wr_en),
        .wr_addr (wr_addr_q),
        .wr_data (sample_in),
        .rd_addr (ib_rd_addr),
        .rd_data (ib_rd_data)
    );

    // Ikat skala rekuantisasi sebagai konstanta lewat net lokal agar aman di Icarus 12
    // dan mengalami constant-folding saat sintesis
    logic [MULT_W-1:0]  conv_mult_c;
    logic [SHIFT_W-1:0] conv_shift_c;
    assign conv_mult_c  = CONV_MULT;
    assign conv_shift_c = CONV_SHIFT;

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
        .bias_in   (mac_bias),
        .mac_en    (mac_en),
        .a_in      (mac_a),
        .b_in      (mac_b),
        .req_en    (mac_req_en),
        .relu_en   (1'b1),
        .mult_in   (conv_mult_c),
        .shift_in  (conv_shift_c),
        .acc_out   (mac_acc_out),
        .q_out     (mac_q_out)
    );

    ecg_conv_pool #(
        .FC_IN_LEN (FC_IN_LEN),
        .DATA_W    (DATA_W)
    ) u_conv_pool (
        .clk          (clk),
        .rst_n        (rst_n),
        .clr_en       (1'b0),
        .pool_init    (pool_init),
        .pool_update  (pool_update),
        .pool_commit  (pool_commit),
        .wr_idx       (rq_idx_q),
        .conv_val_in  (mac_q_out),
        .rd_idx       (pool_rd_idx),
        .rd_data      (pool_rd_data),
        .pool_max_dbg (pool_max_dbg)
    );

    ecg_fc_argmax #(
        .ACC_W (ACC_W)
    ) u_fc_argmax (
        .clk              (clk),
        .rst_n            (rst_n),
        .score_clear      (fc_score_clear),
        .latch_en         (fc_latch_en),
        .class_sel        (fc_class_sel),
        .acc_in           (mac_acc_out),
        .argmax_en        (fc_argmax_en),
        .score_normal     (score_normal),
        .score_arrhythmia (score_arrhythmia),
        .pred_class       (pred_class),
        .score_margin     (score_margin)
    );

endmodule
