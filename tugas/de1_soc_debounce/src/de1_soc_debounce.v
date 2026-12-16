// =============================================================================
// File        : src/de1_soc_debounce.v
// Project     : Low-Power INT8 1D-CNN ECG Heartbeat Classification Accelerator
// Course      : ACK3DAB3 - Digital System Applications (Telkom University)
// Author      : Mahesa Aria Sadiwa (101032400233)
// Description : Standalone Verilog-2001 (IEEE 1364-2001) push-button debouncer
//               derived from fpga/de1_soc_debounce.sv.
//               2-FF synchronizer -> counter debouncer (input must stay stable
//               for STABLE_CYCLES consecutive clocks) -> debounced level and
//               1-cycle rising-edge press pulse.
//
// Portability : Pure synthesizable Verilog-2001, zero vendor primitives,
//               zero latches, active-low async reset. Inline register power-up
//               initializers from the FPGA .sv version are omitted for clean
//               ASIC RTL-to-GDSII synthesis; all registers reset via rst_n.
// =============================================================================

`timescale 1ns/1ps

module de1_soc_debounce #(
    parameter STABLE_CYCLES = 1_000_000  // 20 ms at 50 MHz (override in TB)
) (
    input  wire clk,
    input  wire rst_n,
    input  wire btn_n,    // Raw, asynchronous, active-low button input
    output wire level,    // Debounced level (1 = pressed, 0 = released)
    output wire press     // 1-cycle pulse when a debounced press begins
);

    // Verilog-2001 constant ceil(log2(value)) helper ($clog2 is Verilog-2005)
    function integer clog2;
        input integer value;
        integer v;
        begin
            v = value - 1;
            for (clog2 = 0; v > 0; clog2 = clog2 + 1) begin
                v = v >> 1;
            end
        end
    endfunction

    localparam CNT_W = (STABLE_CYCLES > 1) ? clog2(STABLE_CYCLES) : 1;
    localparam [CNT_W-1:0] STABLE_MAX = STABLE_CYCLES - 1;
    localparam [CNT_W-1:0] CNT_ONE    = 1;

    reg [1:0]       sync_q;
    reg             stable_q;
    reg [CNT_W-1:0] cnt_q;
    reg             press_q;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sync_q   <= 2'b00;
            stable_q <= 1'b0;
            cnt_q    <= {CNT_W{1'b0}};
            press_q  <= 1'b0;
        end else begin
            sync_q  <= {sync_q[0], ~btn_n};
            press_q <= 1'b0;

            if (sync_q[1] == stable_q) begin
                cnt_q <= {CNT_W{1'b0}};
            end else if (cnt_q == STABLE_MAX) begin
                cnt_q    <= {CNT_W{1'b0}};
                stable_q <= sync_q[1];
                press_q  <= sync_q[1];  // Pulse only on 0 -> 1 (press)
            end else begin
                cnt_q <= cnt_q + CNT_ONE;
            end
        end
    end

    assign level = stable_q;
    assign press = press_q;

endmodule
