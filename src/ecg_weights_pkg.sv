// src/ecg_weights_pkg.sv — Parameter arsitektur, enum FSM, skala kuantisasi, dan bobot konstanta 1D-CNN.
// Penulis: Firdaus Arif Ramadhani (101032300131) & Dio Al Iqbal Framoko (101032400060)

`timescale 1ns/1ps

package ecg_weights_pkg;

    // Dimensi arsitektur (disesuaikan untuk target tanpa SRAM)
    localparam int DATA_W       = 8;                                   // Sampel dan bobot INT8 bertanda
    localparam int ACC_W        = 32;                                  // Akumulator dan bias INT32 bertanda
    localparam int MULT_W       = 16;                                  // Pengali tak bertanda, geser terpisah
    localparam int SHIFT_W      = 5;                                   // Jumlah geser kanan (0..31)

    localparam int INPUT_LEN    = 32;                                  // 32 sampel EKG INT8 per detak
    localparam int CONV_FILTERS = 4;                                   // Jumlah filter Conv1D lapisan 1
    localparam int KERNEL_SIZE  = 5;                                   // Panjang kernel Conv1D lapisan 1
    localparam int CONV_OUT_LEN = INPUT_LEN - KERNEL_SIZE + 1;         // 28 posisi keluaran konvolusi valid
    localparam int POOL_SIZE    = 7;                                   // Lebar jendela MaxPool1D terpadu
    localparam int POOL_OUT_LEN = CONV_OUT_LEN / POOL_SIZE;            // 4 bin waktu per filter
    localparam int FC_IN_LEN    = CONV_FILTERS * POOL_OUT_LEN;         // 16 fitur ter-pool menuju FC
    localparam int NUM_CLASSES  = 2;                                   // 0: Normal, 1: Aritmia

    // Lebar alamat turunan
    localparam int IN_ADDR_W    = $clog2(INPUT_LEN);                   // 5 bit (0..31)
    localparam int FILT_W       = (CONV_FILTERS > 1) ? $clog2(CONV_FILTERS) : 1; // 2 bit
    localparam int KERN_W       = $clog2(KERNEL_SIZE);                 // 3 bit (0..4)
    localparam int FC_ADDR_W    = $clog2(FC_IN_LEN);                   // 4 bit (0..15)

    // Pengkodean 6 keadaan FSM kendali
    typedef enum logic [2:0] {
        ST_IDLE      = 3'd0,
        ST_LOAD      = 3'd1,
        ST_CONV_POOL = 3'd2,
        ST_FC        = 3'd3,
        ST_ARGMAX    = 3'd4,
        ST_DONE      = 3'd5
    } ecg_state_t;

    // Parameter skala rekuantisasi M = CONV_MULT / 2^CONV_SHIFT (ekspor tb/golden/train_golden.py):
    //   Real scale 0.005701464, RTL scale 47827 / 2^23 = 0.005701423 (rounded)
    localparam logic [MULT_W-1:0]  CONV_MULT  = 16'd47827;
    localparam logic [SHIFT_W-1:0] CONV_SHIFT = 5'd23;

    // Bobot konstanta Conv1D lapisan 1: [filter 0..3][tap kernel 0..4] (disintesis ke logika kombinasional)
    function automatic logic signed [DATA_W-1:0] get_conv_weight(
        input logic [FILT_W-1:0] filter_idx,
        input logic [KERN_W-1:0] kernel_idx
    );
        logic [FILT_W+KERN_W-1:0] key;
        key = {filter_idx, kernel_idx};
        unique case (key)
            // Filter 0 (terlatih MIT-BIH DS1)
            5'b00_000: get_conv_weight =  -8'sd36;
            5'b00_001: get_conv_weight =   -8'sd9;
            5'b00_010: get_conv_weight =  -8'sd22;
            5'b00_011: get_conv_weight =  -8'sd43;
            5'b00_100: get_conv_weight =  -8'sd38;
            // Filter 1 (terlatih MIT-BIH DS1)
            5'b01_000: get_conv_weight =   -8'sd8;
            5'b01_001: get_conv_weight =   -8'sd1;
            5'b01_010: get_conv_weight =  -8'sd20;
            5'b01_011: get_conv_weight =  -8'sd40;
            5'b01_100: get_conv_weight = -8'sd127;
            // Filter 2 (terlatih MIT-BIH DS1)
            5'b10_000: get_conv_weight =   8'sd69;
            5'b10_001: get_conv_weight =   8'sd26;
            5'b10_010: get_conv_weight =   8'sd45;
            5'b10_011: get_conv_weight =   8'sd29;
            5'b10_100: get_conv_weight =    8'sd2;
            // Filter 3 (terlatih MIT-BIH DS1)
            5'b11_000: get_conv_weight =  -8'sd49;
            5'b11_001: get_conv_weight =   8'sd54;
            5'b11_010: get_conv_weight =   8'sd53;
            5'b11_011: get_conv_weight =   8'sd30;
            5'b11_100: get_conv_weight =   8'sd31;
            default:   get_conv_weight =    8'sd0;
        endcase
    endfunction

    // Bias konstanta Conv1D lapisan 1 (INT32): [filter 0..3]
    function automatic logic signed [ACC_W-1:0] get_conv_bias(
        input logic [FILT_W-1:0] filter_idx
    );
        unique case (filter_idx)
            2'd0:    get_conv_bias =  32'sd1342;
            2'd1:    get_conv_bias = -32'sd2203;
            2'd2:    get_conv_bias =  32'sd1223;
            2'd3:    get_conv_bias =   32'sd294;
            default: get_conv_bias =     32'sd0;
        endcase
    endfunction

    // Bobot konstanta Fully Connected lapisan 2: [kelas 0..1][fitur 0..15]
    // Tata letak indeks fitur: {filter_idx[1:0], pool_bin[1:0]}
    function automatic logic signed [DATA_W-1:0] get_fc_weight(
        input logic                 class_idx,
        input logic [FC_ADDR_W-1:0] feat_idx
    );
        logic [FC_ADDR_W:0] key;
        key = {class_idx, feat_idx};
        unique case (key)
            // Kelas 0: Normal (terlatih MIT-BIH DS1)
            5'b0_0000: get_fc_weight =   -8'sd1;
            5'b0_0001: get_fc_weight =  -8'sd62;
            5'b0_0010: get_fc_weight =  -8'sd50;
            5'b0_0011: get_fc_weight =  -8'sd92;
            5'b0_0100: get_fc_weight =   8'sd19;
            5'b0_0101: get_fc_weight =   8'sd84;
            5'b0_0110: get_fc_weight =  -8'sd36;
            5'b0_0111: get_fc_weight =  -8'sd18;
            5'b0_1000: get_fc_weight =   8'sd41;
            5'b0_1001: get_fc_weight =   8'sd69;
            5'b0_1010: get_fc_weight = -8'sd113;
            5'b0_1011: get_fc_weight =   -8'sd8;
            5'b0_1100: get_fc_weight = -8'sd100;
            5'b0_1101: get_fc_weight =   8'sd62;
            5'b0_1110: get_fc_weight =  -8'sd53;
            5'b0_1111: get_fc_weight =  -8'sd83;
            // Kelas 1: Aritmia (terlatih MIT-BIH DS1)
            5'b1_0000: get_fc_weight =   8'sd34;
            5'b1_0001: get_fc_weight =   8'sd55;
            5'b1_0010: get_fc_weight =   8'sd48;
            5'b1_0011: get_fc_weight =   8'sd76;
            5'b1_0100: get_fc_weight =  -8'sd36;
            5'b1_0101: get_fc_weight = -8'sd127;
            5'b1_0110: get_fc_weight =   8'sd64;
            5'b1_0111: get_fc_weight =   8'sd33;
            5'b1_1000: get_fc_weight =  -8'sd28;
            5'b1_1001: get_fc_weight =  -8'sd50;
            5'b1_1010: get_fc_weight =   8'sd93;
            5'b1_1011: get_fc_weight =   8'sd23;
            5'b1_1100: get_fc_weight =   8'sd98;
            5'b1_1101: get_fc_weight =  -8'sd64;
            5'b1_1110: get_fc_weight =   8'sd19;
            5'b1_1111: get_fc_weight =   8'sd78;
            default:   get_fc_weight =    8'sd0;
        endcase
    endfunction

    // Bias konstanta Fully Connected lapisan 2 (INT32): [kelas 0..1]
    function automatic logic signed [ACC_W-1:0] get_fc_bias(
        input logic class_idx
    );
        unique case (class_idx)
            1'b0:    get_fc_bias = -32'sd1877;
            1'b1:    get_fc_bias =  32'sd1842;
            default: get_fc_bias =     32'sd0;
        endcase
    endfunction

endpackage
