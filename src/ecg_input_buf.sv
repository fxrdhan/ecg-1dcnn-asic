// =============================================================================
// File        : src/ecg_input_buf.sv
// Project     : Low-Power INT8 1D-CNN ECG Heartbeat Classification Accelerator
// Author      : Firdaus Arif Ramadhani (101032300131) - T05 Datapath Lead
// Description : Compact register-based 1D ECG sample buffer (INPUT_LEN x 8-bit).
//               Zero BRAM/SRAM macros; synthesizes directly to standard DFFs.
//
// Portability : Pure synthesizable SystemVerilog, zero vendor primitives,
//               zero latches, active-low async reset.
// =============================================================================

`timescale 1ns/1ps

module ecg_input_buf #(
    parameter int INPUT_LEN = 32,
    parameter int DATA_W    = 8,
    parameter int ADDR_W    = $clog2(INPUT_LEN)
) (
    input  logic                     clk,
    input  logic                     rst_n,

    // Write port (used during ST_LOAD)
    input  logic                     clr_en,
    input  logic                     wr_en,
    input  logic [ADDR_W-1:0]        wr_addr,
    input  logic signed [DATA_W-1:0] wr_data,

    // Combinational indexed read port (used during ST_CONV_POOL)
    input  logic [ADDR_W-1:0]        rd_addr,
    output logic signed [DATA_W-1:0] rd_data
);

    logic signed [DATA_W-1:0] sample_mem [0:INPUT_LEN-1];

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (int i = 0; i < INPUT_LEN; i++) begin
                sample_mem[i] <= '0;
            end
        end else if (clr_en) begin
            for (int i = 0; i < INPUT_LEN; i++) begin
                sample_mem[i] <= '0;
            end
        end else if (wr_en) begin
            if (int'(wr_addr) < INPUT_LEN) begin
                sample_mem[wr_addr] <= wr_data;
            end
        end
    end

    always_comb begin
        if (int'(rd_addr) < INPUT_LEN) begin
            rd_data = sample_mem[rd_addr];
        end else begin
            rd_data = '0;
        end
    end

endmodule
