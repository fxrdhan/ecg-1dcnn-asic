// fpga/de1_soc_pll.sv — Pembangkit clock inti 50 MHz dari CLOCK_50 (altera_pll Cyclone V).
// Penulis: Mahesa Aria Sadiwa (101032400233)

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

    // Model simulasi: teruskan refclk langsung dan aktifkan locked setelah 15 siklus
    logic [3:0] lock_cnt = '0;

    assign outclk = refclk;
    assign locked = (lock_cnt == 4'hF);

    always @(posedge refclk or posedge rst) begin
        if (rst)                  lock_cnt <= '0;
        else if (lock_cnt != 4'hF) lock_cnt <= lock_cnt + 4'd1;
    end

`else

    // Primitif PLL Cyclone V langsung (sama dengan Quartus IP Catalog tanpa folder IP terpisah)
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
