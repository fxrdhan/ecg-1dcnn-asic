// =============================================================================
// File        : src/ecg_mac.sv
// Project     : Low-Power INT8 1D-CNN ECG Heartbeat Classification Accelerator
// Author      : Firdaus Arif Ramadhani (101032300131) - T05 Datapath Lead
// Description : Single time-multiplexed INT8 x INT8 -> INT32 sequential MAC
//               with operand-isolated (low-power) fixed-point requantizer,
//               round-to-nearest arithmetic right-shift, optional ReLU, and
//               INT8 saturation (Jacob et al., CVPR 2018).
//
// Portability : Pure synthesizable SystemVerilog, zero vendor primitives,
//               zero latches, active-low async reset.
// =============================================================================

`timescale 1ns/1ps

module ecg_mac #(
    parameter int DATA_W  = 8,
    parameter int ACC_W   = 32,
    parameter int MULT_W  = 16,
    parameter int SHIFT_W = 5
) (
    input  logic                     clk,
    input  logic                     rst_n,

    // Accumulator control
    input  logic                     acc_clear,   // Reset accumulator to 0
    input  logic                     acc_load,    // Load bias_in into accumulator
    input  logic signed [ACC_W-1:0]  bias_in,     // INT32 bias value
    input  logic                     mac_en,      // Accumulate a_in * b_in (combinable with acc_load)
    input  logic signed [DATA_W-1:0] a_in,        // INT8 activation / input sample
    input  logic signed [DATA_W-1:0] b_in,        // INT8 weight

    // Low-power gated requantizer control
    input  logic                     req_en,      // Operand isolation enable for requantizer
    input  logic                     relu_en,     // 1: clamp negative to 0 (ReLU), 0: signed [-128,127]
    input  logic [MULT_W-1:0]        mult_in,     // Unsigned fixed-point multiplier M0
    input  logic [SHIFT_W-1:0]       shift_in,    // Right-shift exponent n (0..31)

    // Outputs
    output logic signed [ACC_W-1:0]  acc_out,     // Raw INT32 accumulator (used by FC/Argmax)
    output logic signed [DATA_W-1:0] q_out        // Requantized & saturated INT8 output
);

    localparam int PROD_W = 2 * DATA_W;               // 16-bit product
    localparam int SCAL_W = ACC_W + MULT_W + 1;       // 49-bit signed product (acc * unsigned M0)

    // -------------------------------------------------------------------------
    // 1. Sequential INT8 x INT8 -> INT32 Accumulator
    // -------------------------------------------------------------------------
    logic signed [ACC_W-1:0]  acc_reg;
    logic signed [PROD_W-1:0] mul_prod;
    logic signed [ACC_W-1:0]  mul_prod_ext;

    always_comb begin
        // Operand isolation on multiplier inputs when mac_en is low
        if (mac_en) begin
            mul_prod = $signed(a_in) * $signed(b_in);
        end else begin
            mul_prod = '0;
        end
        mul_prod_ext = {{(ACC_W - PROD_W){mul_prod[PROD_W-1]}}, mul_prod};
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            acc_reg <= '0;
        end else if (acc_clear) begin
            acc_reg <= '0;
        end else if (acc_load && mac_en) begin
            // Fused bias load + first MAC in a single cycle
            acc_reg <= bias_in + mul_prod_ext;
        end else if (acc_load) begin
            acc_reg <= bias_in;
        end else if (mac_en) begin
            acc_reg <= acc_reg + mul_prod_ext;
        end
    end

    assign acc_out = acc_reg;

    // -------------------------------------------------------------------------
    // 2. Operand-Isolated Fixed-Point Requantizer + ReLU + INT8 Saturation
    //    y = clamp(round_half_up((acc * M0) / 2^shift))
    // -------------------------------------------------------------------------
    logic signed [ACC_W-1:0]    req_acc;
    logic signed [MULT_W:0]     mult_signed;
    logic signed [SCAL_W-1:0]   scaled_prod;
    logic signed [SCAL_W-1:0]   round_bias;
    logic signed [SCAL_W-1:0]   shifted_val;

    localparam logic signed [SCAL_W-1:0] MAX_INT8 =  SCAL_W'(127);
    localparam logic signed [SCAL_W-1:0] MIN_INT8 = -(SCAL_W'(128));
    localparam logic signed [SCAL_W-1:0] ZERO_VAL = '0;
    localparam logic signed [SCAL_W-1:0] ONE_VAL  =  SCAL_W'(1);

    always_comb begin
        // Gate inputs to zero when requantizer is idle to reduce switching power
        if (req_en) begin
            req_acc     = acc_reg;
            mult_signed = $signed({1'b0, mult_in});
        end else begin
            req_acc     = '0;
            mult_signed = '0;
        end

        scaled_prod = $signed(req_acc) * $signed(mult_signed);

        if (shift_in == '0) begin
            round_bias  = '0;
            shifted_val = scaled_prod;
        end else begin
            round_bias  = ONE_VAL <<< (shift_in - SHIFT_W'(1));
            shifted_val = (scaled_prod + round_bias) >>> shift_in;
        end

        // Optional ReLU followed by INT8 saturation
        if (relu_en && (shifted_val < ZERO_VAL)) begin
            q_out = '0;
        end else if (shifted_val > MAX_INT8) begin
            q_out = 8'sd127;
        end else if (shifted_val < MIN_INT8) begin
            q_out = -8'sd128;
        end else begin
            q_out = shifted_val[DATA_W-1:0];
        end
    end

endmodule
