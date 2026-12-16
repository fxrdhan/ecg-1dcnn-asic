// =============================================================================
// File        : fpga/de1_soc_seg7_pkg.sv
// Project     : Low-Power INT8 1D-CNN ECG Heartbeat Classification Accelerator
// Author      : Mahesa Aria Sadiwa (101032400233) - FPGA Integration Lead
// Description : Active-low 7-segment encoder for the DE1-SoC HEX displays.
//               Segment order matches the board: HEXn[0]=a ... HEXn[6]=g.
//
//                 --a--
//                |     |
//                f     b
//                |     |
//                 --g--
//                |     |
//                e     c
//                |     |
//                 --d--
// =============================================================================

`timescale 1ns/1ps

package de1_soc_seg7_pkg;

    typedef logic [4:0] seg_code_t;

    // Codes 0..15 are the hexadecimal digits 0..F.
    localparam seg_code_t SEG_0     = 5'd0;
    localparam seg_code_t SEG_1     = 5'd1;
    localparam seg_code_t SEG_BLANK = 5'd16;
    localparam seg_code_t SEG_DASH  = 5'd17;
    localparam seg_code_t SEG_N     = 5'd18;   // lower-case n
    localparam seg_code_t SEG_O     = 5'd19;   // lower-case o
    localparam seg_code_t SEG_R     = 5'd20;   // lower-case r
    localparam seg_code_t SEG_A     = 5'd21;   // upper-case A

    // Returns the active-low segment pattern {g,f,e,d,c,b,a}.
    function automatic logic [6:0] seg7_encode(input seg_code_t code);
        logic [6:0] on;   // active-high: 1 = segment lit
        case (code)
            5'd0:     on = 7'b0111111;
            5'd1:     on = 7'b0000110;
            5'd2:     on = 7'b1011011;
            5'd3:     on = 7'b1001111;
            5'd4:     on = 7'b1100110;
            5'd5:     on = 7'b1101101;
            5'd6:     on = 7'b1111101;
            5'd7:     on = 7'b0000111;
            5'd8:     on = 7'b1111111;
            5'd9:     on = 7'b1101111;
            5'd10:    on = 7'b1110111;   // A
            5'd11:    on = 7'b1111100;   // b
            5'd12:    on = 7'b0111001;   // C
            5'd13:    on = 7'b1011110;   // d
            5'd14:    on = 7'b1111001;   // E
            5'd15:    on = 7'b1110001;   // F
            SEG_DASH: on = 7'b1000000;
            SEG_N:    on = 7'b1010100;
            SEG_O:    on = 7'b1011100;
            SEG_R:    on = 7'b1010000;
            SEG_A:    on = 7'b1110111;
            default:  on = 7'b0000000;   // blank
        endcase
        return ~on;
    endfunction

endpackage
