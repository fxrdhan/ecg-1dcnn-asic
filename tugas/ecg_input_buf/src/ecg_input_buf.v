// =============================================================================
// File        : src/ecg_input_buf.v
// Project     : Low-Power INT8 1D-CNN ECG Heartbeat Classification Accelerator
// Course      : ACK3DAB3 - Digital System Applications (Telkom University)
// Author      : Dio Al Iqbal Framoko (101032400060)
// Description : Standalone Verilog-2001 (IEEE 1364-2001) register-based 1D ECG
//               sample buffer (INPUT_LEN x DATA_W), derived from
//               src/ecg_input_buf.sv. Zero BRAM/SRAM macros; synthesizes
//               directly to standard DFFs (256 DFFs for 32 x 8-bit).
//
// Portability : Pure synthesizable Verilog-2001, zero vendor primitives,
//               zero latches, active-low async reset.
// =============================================================================

`timescale 1ns/1ps

module ecg_input_buf #(
    parameter INPUT_LEN = 32,  // Number of ECG samples per heartbeat segment
    parameter DATA_W    = 8,   // Signed INT8 sample width
    parameter ADDR_W    = 5    // ceil(log2(INPUT_LEN))
) (
    input  wire                     clk,
    input  wire                     rst_n,

    // Write port (used during ST_LOAD)
    input  wire                     clr_en,
    input  wire                     wr_en,
    input  wire [ADDR_W-1:0]        wr_addr,
    input  wire signed [DATA_W-1:0] wr_data,

    // Combinational indexed read port (used during ST_CONV_POOL)
    input  wire [ADDR_W-1:0]        rd_addr,
    output wire signed [DATA_W-1:0] rd_data
);

    localparam [ADDR_W:0] INPUT_LEN_U = INPUT_LEN;

    reg signed [DATA_W-1:0] sample_mem [0:INPUT_LEN-1];

    integer i;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i = 0; i < INPUT_LEN; i = i + 1) begin
                sample_mem[i] <= {DATA_W{1'b0}};
            end
        end else if (clr_en) begin
            for (i = 0; i < INPUT_LEN; i = i + 1) begin
                sample_mem[i] <= {DATA_W{1'b0}};
            end
        end else if (wr_en) begin
            if ({1'b0, wr_addr} < INPUT_LEN_U) begin
                sample_mem[wr_addr] <= wr_data;
            end
        end
    end

    // Continuous assign avoids Verilog-2001 @(*) unpacked-array sensitivity quirks
    assign rd_data = ({1'b0, rd_addr} < INPUT_LEN_U) ? sample_mem[rd_addr] : {DATA_W{1'b0}};

endmodule
