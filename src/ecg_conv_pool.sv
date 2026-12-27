// src/ecg_conv_pool.sv — MaxPool1D terpadu on-the-fly dan register peta fitur ringkas (16 x 8-bit).
// Penulis: Firdaus Arif Ramadhani (101032300131)

`timescale 1ns/1ps

module ecg_conv_pool #(
    parameter int FC_IN_LEN = 16,
    parameter int DATA_W    = 8,
    parameter int ADDR_W    = $clog2(FC_IN_LEN)
) (
    input  logic                     clk,
    input  logic                     rst_n,

    // Kendali MaxPool1D terpadu (dipakai pada ST_CONV_POOL)
    input  logic                     clr_en,       // Kosongkan peta fitur dan maksimum berjalan
    input  logic                     pool_init,    // Sampel pertama jendela: mulai maksimum baru
    input  logic                     pool_update,  // Sampel berikutnya: bandingkan dengan maksimum berjalan
    input  logic                     pool_commit,  // Sampel terakhir jendela: simpan maksimum ke fmap_mem[wr_idx]
    input  logic [ADDR_W-1:0]        wr_idx,       // Indeks fitur hasil pooling (0..FC_IN_LEN-1)
    input  logic signed [DATA_W-1:0] conv_val_in,  // Keluaran INT8 pasca-ReLU dari ecg_mac.q_out

    // Port baca kombinasional (dipakai pada ST_FC)
    input  logic [ADDR_W-1:0]        rd_idx,
    output logic signed [DATA_W-1:0] rd_data,
    output logic signed [DATA_W-1:0] pool_max_dbg  // Nilai maksimum berjalan (untuk verifikasi)
);

    logic signed [DATA_W-1:0] pool_max_reg;
    logic signed [DATA_W-1:0] next_max;
    logic signed [DATA_W-1:0] fmap_mem [0:FC_IN_LEN-1];

    // Pilih nilai maksimum secara kombinasional agar sampel terakhir langsung tersimpan tanpa siklus ekstra
    always_comb begin
        if (pool_init) begin
            next_max = conv_val_in;
        end else if (pool_update) begin
            next_max = ($signed(conv_val_in) > $signed(pool_max_reg)) ? conv_val_in : pool_max_reg;
        end else begin
            next_max = pool_max_reg;
        end
    end

    // Perbarui maksimum berjalan atau simpan hasil akhir jendela ke register peta fitur (reduksi 7x FF)
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pool_max_reg <= '0;
            for (int i = 0; i < FC_IN_LEN; i++) begin
                fmap_mem[i] <= '0;
            end
        end else if (clr_en) begin
            pool_max_reg <= '0;
            for (int i = 0; i < FC_IN_LEN; i++) begin
                fmap_mem[i] <= '0;
            end
        end else begin
            if (pool_commit) begin
                if (int'(wr_idx) < FC_IN_LEN) begin
                    fmap_mem[wr_idx] <= next_max;
                end
                pool_max_reg <= '0;
            end else if (pool_init || pool_update) begin
                pool_max_reg <= next_max;
            end
        end
    end

    // Baca fitur hasil pooling untuk lapisan Fully Connected
    always_comb begin
        if (int'(rd_idx) < FC_IN_LEN) begin
            rd_data = fmap_mem[rd_idx];
        end else begin
            rd_data = '0;
        end
    end

    assign pool_max_dbg = pool_max_reg;

endmodule
