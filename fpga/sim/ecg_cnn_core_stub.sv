// fpga/sim/ecg_cnn_core_stub.sv — Stub khusus simulasi untuk menguji protokol wrapper DE1-SoC.
// Penulis: Mahesa Aria Sadiwa (101032400233)

`timescale 1ns/1ps

module ecg_cnn_core
    import ecg_weights_pkg::*;
#(
    parameter int COMPUTE_CYCLES = 40
) (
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

    ecg_state_t         state_q;
    logic [5:0]         wr_addr_q;
    logic [15:0]        wait_q;
    logic signed [31:0] acc_q;

    assign sample_ready = (state_q == ST_LOAD);
    assign busy         = (state_q != ST_IDLE) && (state_q != ST_DONE);
    assign done         = (state_q == ST_DONE);

    // FSM tiruan dengan checksum peka-urutan: score_normal = sum((i+1)*x_i), score_arrhythmia = -score_normal
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state_q          <= ST_IDLE;
            wr_addr_q        <= '0;
            wait_q           <= '0;
            acc_q            <= '0;
            pred_class       <= 1'b0;
            score_normal     <= '0;
            score_arrhythmia <= '0;
            cycle_count      <= '0;
        end else begin
            if (busy) cycle_count <= cycle_count + 16'd1;

            case (state_q)
                ST_IDLE, ST_DONE: if (start) begin
                    state_q     <= ST_LOAD;
                    wr_addr_q   <= '0;
                    acc_q       <= '0;
                    cycle_count <= 16'd1;
                end
                ST_LOAD: if (sample_valid) begin
                    acc_q     <= acc_q + sample_in * $signed({1'b0, wr_addr_q} + 7'd1);
                    wr_addr_q <= wr_addr_q + 6'd1;
                    if (wr_addr_q == 6'(INPUT_LEN - 1)) begin
                        state_q <= ST_CONV_POOL;
                        wait_q  <= '0;
                    end
                end
                ST_CONV_POOL: begin
                    wait_q <= wait_q + 16'd1;
                    if (wait_q == 16'(COMPUTE_CYCLES - 1)) state_q <= ST_FC;
                end
                ST_FC: begin
                    score_normal     <= acc_q;
                    score_arrhythmia <= -acc_q;
                    state_q          <= ST_ARGMAX;
                end
                ST_ARGMAX: begin
                    pred_class <= (score_arrhythmia > score_normal);
                    state_q    <= ST_DONE;
                end
                default: state_q <= ST_IDLE;
            endcase
        end
    end

endmodule
