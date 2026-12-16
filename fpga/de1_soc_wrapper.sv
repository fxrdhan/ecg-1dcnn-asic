// =============================================================================
// File        : fpga/de1_soc_wrapper.sv
// Project     : Low-Power INT8 1D-CNN ECG Heartbeat Classification Accelerator
// Course      : ACK3DAB3 - Digital System Applications (Telkom University)
// Author      : Mahesa Aria Sadiwa (101032400233) - FPGA Integration Lead
// Description : Intel DE1-SoC (Cyclone V 5CSEMA5F31C6) board wrapper for the
//               portable `ecg_cnn_core` (T08). All board-specific logic lives
//               here; nothing in `src/` is modified.
//
//   CLOCK_50 --> PLL (50 MHz) --> core clock
//   KEY[0]   --> debouncer --> PLL reset + active-low core reset
//                (gated by PLL lock, synchronised to the core clock)
//   KEY[1]   --> debouncer --> 1-cycle start pulse (ignored while running)
//   SW[3:0]  --> selects 1 of 16 ECG beats in the demo ROM (latched on start)
//   SW[9]    --> HEX3..HEX0 show cycle_count (hex) instead of the result
//
//   LEDR[9]    arrhythmia warning (done && pred_class == 1)
//   LEDR[8]    done
//   LEDR[7]    busy
//   LEDR[6]    PLL locked
//   LEDR[5]    prediction matches the ROM ground-truth label (when done)
//   LEDR[4:0]  index of the last sample accepted by the core
//
//   HEX5..HEX4 beat number currently selected on SW[3:0] (decimal 00..15)
//   HEX3..HEX0 "nor " (Normal) / "Arr " (Arrhythmia) once the selected beat
//              has been classified, otherwise "----"; with SW[9]=1 they show
//              cycle_count in hexadecimal.
// =============================================================================

`timescale 1ns/1ps

module de1_soc_wrapper
    import de1_soc_seg7_pkg::*;
#(
    parameter int    DEBOUNCE_CYCLES = 1_000_000,          // 20 ms at 50 MHz
    parameter ROM_FILE        = "ecg_demo_rom.hex",
    parameter LABEL_FILE      = "ecg_demo_labels.mem"
) (
    input  logic       CLOCK_50,
    input  logic [1:0] KEY,
    input  logic [9:0] SW,
    output logic [9:0] LEDR,
    output logic [6:0] HEX0,
    output logic [6:0] HEX1,
    output logic [6:0] HEX2,
    output logic [6:0] HEX3,
    output logic [6:0] HEX4,
    output logic [6:0] HEX5
);

    localparam int NUM_BEATS = 16;
    localparam int BEAT_LEN  = 32;   // ecg_weights_pkg::INPUT_LEN

    // -------------------------------------------------------------------------
    // Clock & reset
    // -------------------------------------------------------------------------
    logic clk;
    logic pll_locked;
    logic key0_pressed;

    // KEY[0] is debounced on CLOCK_50, which keeps running while the PLL is
    // held in reset. The debouncer starts from its power-up values, so it
    // needs no reset of its own.
    de1_soc_debounce #(
        .STABLE_CYCLES (DEBOUNCE_CYCLES)
    ) u_key0 (
        .clk     (CLOCK_50),
        .rst_n   (1'b1),
        .btn_n   (KEY[0]),
        .level   (key0_pressed),
        .press   ()
    );

    de1_soc_pll u_pll (
        .refclk (CLOCK_50),
        .rst    (key0_pressed),
        .outclk (clk),
        .locked (pll_locked)
    );

    // Asynchronous assert, synchronous de-assert (into the PLL clock domain).
    logic rst_raw_n;
    logic [1:0] rst_sync;
    logic rst_n;

    assign rst_raw_n = ~key0_pressed & pll_locked;

    always_ff @(posedge clk or negedge rst_raw_n) begin
        if (!rst_raw_n) rst_sync <= 2'b00;
        else            rst_sync <= {rst_sync[0], 1'b1};
    end
    assign rst_n = rst_sync[1];

    // -------------------------------------------------------------------------
    // Start button: synchronise + debounce + press-edge pulse
    // -------------------------------------------------------------------------
    logic start_press;

    de1_soc_debounce #(
        .STABLE_CYCLES (DEBOUNCE_CYCLES)
    ) u_key1 (
        .clk     (clk),
        .rst_n   (rst_n),
        .btn_n   (KEY[1]),
        .level   (),
        .press   (start_press)
    );

    // -------------------------------------------------------------------------
    // Core
    // -------------------------------------------------------------------------
    logic               core_start;
    logic signed [7:0]  sample_in;
    logic               sample_valid;
    logic               sample_ready;
    logic               busy;
    logic               done;
    logic               pred_class;
    logic signed [31:0] score_normal;
    logic signed [31:0] score_arrhythmia;
    logic [15:0]        cycle_count;

    ecg_cnn_core u_core (
        .clk              (clk),
        .rst_n            (rst_n),
        .start            (core_start),
        .sample_in        (sample_in),
        .sample_valid     (sample_valid),
        .sample_ready     (sample_ready),
        .busy             (busy),
        .done             (done),
        .pred_class       (pred_class),
        .score_normal     (score_normal),
        .score_arrhythmia (score_arrhythmia),
        .cycle_count      (cycle_count)
    );

    // -------------------------------------------------------------------------
    // Sample feeder: streams the 32 samples of the latched beat, one per
    // cycle while the core is in ST_LOAD. The ROM read is registered (M10K
    // friendly); its address uses next-state values so rom_q always holds
    // rom[{beat_q, idx_q}] with no stall cycles.
    // -------------------------------------------------------------------------
    logic [3:0] beat_q, beat_d;
    logic [5:0] idx_q,  idx_d;       // 0..32
    logic       feeding_q, feeding_d;
    logic [4:0] last_idx_q;
    logic       has_result_q;
    logic       accept;
    logic       label;
    logic signed [7:0] rom_q;

    // Start is accepted only when the core is idle/done and not mid-stream.
    assign core_start = start_press && !busy && !feeding_q;
    assign accept     = feeding_q && sample_ready;

    always_comb begin
        beat_d    = beat_q;
        idx_d     = idx_q;
        feeding_d = feeding_q;
        if (core_start) begin
            beat_d    = SW[3:0];
            idx_d     = '0;
            feeding_d = 1'b1;
        end else if (accept) begin
            idx_d = idx_q + 6'd1;
            if (idx_q == 6'(BEAT_LEN - 1)) feeding_d = 1'b0;
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            beat_q       <= '0;
            idx_q        <= '0;
            feeding_q    <= 1'b0;
            last_idx_q   <= '0;
            has_result_q <= 1'b0;
        end else begin
            beat_q    <= beat_d;
            idx_q     <= idx_d;
            feeding_q <= feeding_d;
            if (accept)     last_idx_q   <= idx_q[4:0];
            if (core_start) has_result_q <= 1'b1;
        end
    end

    ecg_demo_rom #(
        .NUM_BEATS  (NUM_BEATS),
        .BEAT_LEN   (BEAT_LEN),
        .ROM_FILE   (ROM_FILE),
        .LABEL_FILE (LABEL_FILE)
    ) u_rom (
        .clk       (clk),
        .addr      ({beat_d, idx_d[4:0]}),
        .sample_q  (rom_q),
        .beat_sel  (beat_q),
        .label     (label)
    );

    assign sample_in    = rom_q;
    assign sample_valid = feeding_q;

    // -------------------------------------------------------------------------
    // LEDs
    // -------------------------------------------------------------------------
    logic result_valid;
    assign result_valid = done && has_result_q;

    assign LEDR[9]   = result_valid && pred_class;
    assign LEDR[8]   = done;
    assign LEDR[7]   = busy;
    assign LEDR[6]   = pll_locked;
    assign LEDR[5]   = result_valid && (pred_class == label);
    assign LEDR[4:0] = last_idx_q;

    // -------------------------------------------------------------------------
    // 7-segment displays
    // -------------------------------------------------------------------------
    seg_code_t code [5:0];
    logic      show_result;

    // The result is shown only for the beat that was actually classified.
    assign show_result = result_valid && (SW[3:0] == beat_q);

    always_comb begin
        code[5] = (SW[3:0] >= 4'd10) ? SEG_1 : SEG_0;
        code[4] = seg_code_t'((SW[3:0] >= 4'd10) ? SW[3:0] - 4'd10 : SW[3:0]);

        if (SW[9]) begin
            code[3] = seg_code_t'(cycle_count[15:12]);
            code[2] = seg_code_t'(cycle_count[11:8]);
            code[1] = seg_code_t'(cycle_count[7:4]);
            code[0] = seg_code_t'(cycle_count[3:0]);
        end else if (show_result && pred_class) begin
            code[3] = SEG_A;  code[2] = SEG_R;  code[1] = SEG_R;  code[0] = SEG_BLANK;
        end else if (show_result) begin
            code[3] = SEG_N;  code[2] = SEG_O;  code[1] = SEG_R;  code[0] = SEG_BLANK;
        end else begin
            code[3] = SEG_DASH; code[2] = SEG_DASH; code[1] = SEG_DASH; code[0] = SEG_DASH;
        end
    end

    assign HEX5 = seg7_encode(code[5]);
    assign HEX4 = seg7_encode(code[4]);
    assign HEX3 = seg7_encode(code[3]);
    assign HEX2 = seg7_encode(code[2]);
    assign HEX1 = seg7_encode(code[1]);
    assign HEX0 = seg7_encode(code[0]);

endmodule
