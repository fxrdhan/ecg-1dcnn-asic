// =============================================================================
// File        : src/ecg_conv_pool.v
// Project     : Low-Power INT8 1D-CNN ECG Heartbeat Classification Accelerator
// Course      : ACK3DAB3 - Digital System Applications (Telkom University)
// Author      : Firdaus Arif Ramadhani (101032300131)
// Description : Standalone Verilog-2001 (IEEE 1364-2001) fused MaxPool1D
//               running comparator and pooled feature-map register file
//               (FC_IN_LEN x DATA_W), derived from src/ecg_conv_pool.sv.
//               Eliminates storing raw pre-pooling Conv1D feature maps
//               (7x flip-flop reduction for POOL_SIZE = 7: 16 vs 112 INT8).
//
// Pooling Protocol (driven by ecg_cnn_core FSM):
//   - First sample of window (idx 0)   : pool_init=1, pool_update=0, pool_commit=0
//   - Middle samples (idx 1..P-2)      : pool_init=0, pool_update=1, pool_commit=0
//   - Last sample of window (idx P-1)  : pool_init=0, pool_update=1, pool_commit=1
//   - Degenerate POOL_SIZE = 1         : pool_init=1, pool_update=0, pool_commit=1
//
// Portability : Pure synthesizable Verilog-2001, zero vendor primitives,
//               zero latches, active-low async reset.
// =============================================================================

`timescale 1ns/1ps

module ecg_conv_pool #(
    parameter FC_IN_LEN = 16,  // Number of pooled feature-map entries
    parameter DATA_W    = 8,   // Signed INT8 feature width
    parameter ADDR_W    = 4    // ceil(log2(FC_IN_LEN))
) (
    input  wire                     clk,
    input  wire                     rst_n,

    // Fused MaxPool1D control (driven during ST_CONV_POOL)
    input  wire                     clr_en,       // Clear fmap_mem & running max
    input  wire                     pool_init,    // Seed running max with conv_val_in
    input  wire                     pool_update,  // Compare conv_val_in vs running max
    input  wire                     pool_commit,  // Commit window max to fmap_mem[wr_idx]
    input  wire [ADDR_W-1:0]        wr_idx,       // Pooled feature index (0..FC_IN_LEN-1)
    input  wire signed [DATA_W-1:0] conv_val_in,  // Post-ReLU INT8 input from ecg_mac

    // Combinational read port (driven during ST_FC)
    input  wire [ADDR_W-1:0]        rd_idx,
    output wire signed [DATA_W-1:0] rd_data,
    output wire signed [DATA_W-1:0] pool_max_dbg  // Current running max (debug)
);

    localparam [ADDR_W:0] FC_IN_LEN_U = FC_IN_LEN;

    reg signed [DATA_W-1:0] pool_max_reg;
    reg signed [DATA_W-1:0] next_max;
    reg signed [DATA_W-1:0] fmap_mem [0:FC_IN_LEN-1];

    integer i;

    // Combinational max selection for zero-cycle-overhead commit on final sample
    always @(*) begin
        if (pool_init) begin
            next_max = conv_val_in;
        end else if (pool_update) begin
            next_max = ($signed(conv_val_in) > $signed(pool_max_reg)) ? conv_val_in : pool_max_reg;
        end else begin
            next_max = pool_max_reg;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pool_max_reg <= {DATA_W{1'b0}};
            for (i = 0; i < FC_IN_LEN; i = i + 1) begin
                fmap_mem[i] <= {DATA_W{1'b0}};
            end
        end else if (clr_en) begin
            pool_max_reg <= {DATA_W{1'b0}};
            for (i = 0; i < FC_IN_LEN; i = i + 1) begin
                fmap_mem[i] <= {DATA_W{1'b0}};
            end
        end else begin
            if (pool_commit) begin
                if ({1'b0, wr_idx} < FC_IN_LEN_U) begin
                    fmap_mem[wr_idx] <= next_max;
                end
                pool_max_reg <= {DATA_W{1'b0}};
            end else if (pool_init || pool_update) begin
                pool_max_reg <= next_max;
            end
        end
    end

    // Continuous assign avoids Verilog-2001 @(*) unpacked-array sensitivity quirks
    assign rd_data      = ({1'b0, rd_idx} < FC_IN_LEN_U) ? fmap_mem[rd_idx] : {DATA_W{1'b0}};
    assign pool_max_dbg = pool_max_reg;

endmodule
