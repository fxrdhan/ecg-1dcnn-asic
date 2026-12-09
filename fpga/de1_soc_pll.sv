// =============================================================================
// File        : fpga/de1_soc_pll.sv
// Project     : Low-Power INT8 1D-CNN ECG Heartbeat Classification Accelerator
// Author      : Mahesa Aria Sadiwa (101032400233) - FPGA Integration Lead
// Description : Cyclone V fractional PLL: CLOCK_50 (50 MHz) -> core clock.
//               Instantiates `altera_pll` directly (the same primitive the
//               Quartus IP Catalog "PLL Intel FPGA IP" generates), so no
//               generated IP folder is needed. OUT_FREQ can be lowered to
//               "25.000000 MHz" if timing closure ever requires it; keep it in
//               step with librelane/constraints.sdc (docs/spec.md section 1).
//
//               Under simulation (`+define+SIMULATION`) the PLL is replaced by
//               a pass-through that reports lock after a few reference cycles.
// =============================================================================

`timescale 1ns/1ps

module de1_soc_pll #(
    parameter OUT_FREQ = "50.000000 MHz"
) (
    input  logic refclk,
    input  logic rst,
    output logic outclk,
    output logic locked
);

`ifdef SIMULATION

    logic [3:0] lock_cnt = '0;

    assign outclk = refclk;
    assign locked = (lock_cnt == 4'hF);

    always @(posedge refclk or posedge rst) begin
        if (rst)                  lock_cnt <= '0;
        else if (lock_cnt != 4'hF) lock_cnt <= lock_cnt + 4'd1;
    end

`else

    altera_pll #(
        .fractional_vco_multiplier ("false"),
        .reference_clock_frequency ("50.0 MHz"),
        .operation_mode            ("direct"),
        .number_of_clocks          (1),
        .output_clock_frequency0   (OUT_FREQ),
        .phase_shift0              ("0 ps"),
        .duty_cycle0               (50),
        .pll_type                  ("General"),
        .pll_subtype               ("General")
    ) altera_pll_i (
        .rst      (rst),
        .outclk   (outclk),
        .locked   (locked),
        .fboutclk (),
        .fbclk    (1'b0),
        .refclk   (refclk)
    );

`endif

endmodule
