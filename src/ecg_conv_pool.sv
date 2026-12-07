// =============================================================================
// File        : src/ecg_conv_pool.sv
// Project     : Low-Power INT8 1D-CNN ECG Heartbeat Classification Accelerator
// Author      : Firdaus Arif Ramadhani (101032300131) - T05 Datapath Lead
// Description : Fused MaxPool1D running comparator + compact pooled feature-map
//               register file (FC_IN_LEN x 8-bit). Eliminates storing raw
//               pre-pooling Conv1D feature maps (7x Flip-Flop reduction for
//               POOL_SIZE = 7).
//
// Pooling Protocol (driven by T06 Control FSM):
//   - First sample of pool window (idx 0): pool_init=1, pool_update=0, pool_commit=0
//   - Middle samples (idx 1..P-2)        : pool_init=0, pool_update=1, pool_commit=0
//   - Last sample of pool window (P-1)   : pool_init=0, pool_update=1, pool_commit=1
//   - Degenerate POOL_SIZE=1             : pool_init=1, pool_update=0, pool_commit=1
//
// Portability : Pure synthesizable SystemVerilog, zero vendor primitives,
//               zero latches, active-low async reset.
// =============================================================================

`timescale 1ns/1ps

module ecg_conv_pool #(
    parameter int FC_IN_LEN = 16,
    parameter int DATA_W    = 8,
    parameter int ADDR_W    = $clog2(FC_IN_LEN)
) (
    input  logic                     clk,
    input  logic                     rst_n,

    // Fused MaxPool1D control (driven during ST_CONV_POOL)
    input  logic                     clr_en,       // Clear pooled feature map & running max
    input  logic                     pool_init,    // Seed running max with conv_val_in
    input  logic                     pool_update,  // Compare conv_val_in against running max
    input  logic                     pool_commit,  // Commit window max into fmap_mem[wr_idx]
    input  logic [ADDR_W-1:0]        wr_idx,       // Pooled feature index (0..FC_IN_LEN-1)
    input  logic signed [DATA_W-1:0] conv_val_in,  // Post-ReLU INT8 output from ecg_mac.q_out

    // Combinational read port (driven during ST_FC)
    input  logic [ADDR_W-1:0]        rd_idx,
    output logic signed [DATA_W-1:0] rd_data,
    output logic signed [DATA_W-1:0] pool_max_dbg  // Current running max (debug/verification)
);

    logic signed [DATA_W-1:0] pool_max_reg;
    logic signed [DATA_W-1:0] next_max;
    logic signed [DATA_W-1:0] fmap_mem [0:FC_IN_LEN-1];

    // Combinational max selection for zero-cycle-overhead commit on final window sample
    always_comb begin
        if (pool_init) begin
            next_max = conv_val_in;
        end else if (pool_update) begin
            next_max = ($signed(conv_val_in) > $signed(pool_max_reg)) ? conv_val_in : pool_max_reg;
        end else begin
            next_max = pool_max_reg;
        end
    end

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

    always_comb begin
        if (int'(rd_idx) < FC_IN_LEN) begin
            rd_data = fmap_mem[rd_idx];
        end else begin
            rd_data = '0;
        end
    end

    assign pool_max_dbg = pool_max_reg;

endmodule
