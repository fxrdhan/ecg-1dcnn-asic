// =============================================================================
// File        : fpga/de1_soc_debounce.sv
// Project     : Low-Power INT8 1D-CNN ECG Heartbeat Classification Accelerator
// Author      : Mahesa Aria Sadiwa (101032400233) - FPGA Integration Lead
// Description : Push-button conditioner for the DE1-SoC KEY inputs (active-low).
//               2-FF synchroniser -> counter debouncer (level must be stable
//               for STABLE_CYCLES) -> single-cycle pulse on each press.
// =============================================================================

`timescale 1ns/1ps

module de1_soc_debounce #(
    parameter int STABLE_CYCLES = 1_000_000   // 20 ms at 50 MHz
) (
    input  logic clk,
    input  logic rst_n,
    input  logic btn_n,    // raw, asynchronous, active-low button
    output logic press     // 1-cycle pulse when a debounced press begins
);

    localparam int CNT_W = (STABLE_CYCLES > 1) ? $clog2(STABLE_CYCLES) : 1;

    logic [1:0]       sync_q;
    logic             stable_q;      // debounced level (1 = pressed)
    logic [CNT_W-1:0] cnt_q;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sync_q   <= 2'b00;
            stable_q <= 1'b0;
            cnt_q    <= '0;
            press    <= 1'b0;
        end else begin
            sync_q <= {sync_q[0], ~btn_n};
            press  <= 1'b0;

            if (sync_q[1] == stable_q) begin
                cnt_q <= '0;
            end else if (cnt_q == CNT_W'(STABLE_CYCLES - 1)) begin
                cnt_q    <= '0;
                stable_q <= sync_q[1];
                press    <= sync_q[1];      // rising edge of "pressed"
            end else begin
                cnt_q <= cnt_q + 1'b1;
            end
        end
    end

endmodule
