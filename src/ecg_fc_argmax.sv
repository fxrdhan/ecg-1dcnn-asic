// =============================================================================
// File        : src/ecg_fc_argmax.sv
// Project     : Low-Power INT8 1D-CNN ECG Heartbeat Classification Accelerator
// Author      : Firdaus Arif Ramadhani (101032300131) - T05 Datapath Lead
// Description : Binary class logit register bank (Normal vs Arrhythmia, INT32)
//               and bit-exact Argmax comparator (matches Python np.argmax tie
//               behavior: strict '>' selects Arrhythmia class 1).
//
// Portability : Pure synthesizable SystemVerilog, zero vendor primitives,
//               zero latches, active-low async reset.
// =============================================================================

`timescale 1ns/1ps

module ecg_fc_argmax #(
    parameter int ACC_W = 32
) (
    input  logic                    clk,
    input  logic                    rst_n,

    // Control signals (driven by T06 Control FSM)
    input  logic                    score_clear,  // Reset score registers & prediction
    input  logic                    latch_en,     // Latch acc_in into selected class register
    input  logic                    class_sel,    // 1'b0: Normal, 1'b1: Arrhythmia
    input  logic signed [ACC_W-1:0] acc_in,       // INT32 FC output from ecg_mac.acc_out
    input  logic                    argmax_en,    // Evaluate and latch final pred_class

    // Outputs
    output logic signed [ACC_W-1:0] score_normal,
    output logic signed [ACC_W-1:0] score_arrhythmia,
    output logic                    pred_class,   // 1'b0: Normal, 1'b1: Arrhythmia
    output logic signed [ACC_W-1:0] score_margin  // score_arrhythmia - score_normal
);

    logic signed [ACC_W-1:0] score_norm_reg;
    logic signed [ACC_W-1:0] score_arrh_reg;
    logic                    pred_class_reg;
    logic                    cmp_arrhythmia;

    always_comb begin
        // Strict '>' matches Python np.argmax([score_normal, score_arrhythmia])
        cmp_arrhythmia = ($signed(score_arrh_reg) > $signed(score_norm_reg));
        score_margin   = score_arrh_reg - score_norm_reg;
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            score_norm_reg <= '0;
            score_arrh_reg <= '0;
            pred_class_reg <= 1'b0;
        end else if (score_clear) begin
            score_norm_reg <= '0;
            score_arrh_reg <= '0;
            pred_class_reg <= 1'b0;
        end else begin
            if (latch_en) begin
                if (!class_sel) begin
                    score_norm_reg <= acc_in;
                end else begin
                    score_arrh_reg <= acc_in;
                end
            end

            if (argmax_en) begin
                pred_class_reg <= cmp_arrhythmia;
            end
        end
    end

    assign score_normal     = score_norm_reg;
    assign score_arrhythmia = score_arrh_reg;
    assign pred_class       = pred_class_reg;

endmodule
