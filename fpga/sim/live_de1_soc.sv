// fpga/sim/live_de1_soc.sv — Simulasi interaktif tingkat pin untuk wrapper DE1-SoC dan inti RTL asli.
// Penulis: Mahesa Aria Sadiwa (101032400233)

`timescale 1ns/1ps
module live_de1_soc;
    logic CLOCK_50 = 0;
    logic [1:0] KEY = 2'b11;
    logic [9:0] SW = 0;
    wire [9:0] LEDR;
    wire [6:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5;
    always #10 CLOCK_50 = ~CLOCK_50;

    // Instansiasi wrapper asli dengan debounce diperpendek agar simulasi cepat
    de1_soc_wrapper #(.DEBOUNCE_CYCLES(8),
        .ROM_FILE("fpga/ecg_demo_rom.hex"),
        .LABEL_FILE("fpga/ecg_demo_labels.mem")) dut (.*);

    // Dekode kembali pola segmen aktif-rendah ke karakter ASCII untuk dicetak di terminal
    function automatic byte digit(input logic [6:0] segments);
        string symbols;
        symbols = "0123456789ABCDEF -norA";
        for (int i = 0; i < 22; i++)
            if (de1_soc_seg7_pkg::seg7_encode(i[4:0]) === segments)
                return symbols[i];
        return "?";
    endfunction

    // Cetak status LEDR dan enam digit HEX saat ini
    task automatic panel();
        $display("  LEDR %010b     HEX %c%c  %c%c%c%c", LEDR,
                 digit(HEX5), digit(HEX4), digit(HEX3), digit(HEX2), digit(HEX1), digit(HEX0));
    endtask

    // Tekan KEY[0] untuk mereset papan dan menunggu PLL terkunci kembali
    task automatic reset_board();
        KEY[0] = 0;
        repeat (28) @(negedge CLOCK_50);
        KEY[0] = 1;
        repeat (48) @(negedge CLOCK_50);
        if (!LEDR[6] || !dut.rst_n || dut.done) $fatal(1, "reset / PLL failure");
        SW[9] = 0;
        #1; panel();
    endtask

    // Atur SW[3:0] ke indeks detak, tekan KEY[1], lalu tunggu inferensi 628 siklus selesai
    task automatic classify(input int index);
        SW = index[9:0];
        repeat (8) @(negedge CLOCK_50);
        KEY[1] = 0;
        repeat (16) @(negedge CLOCK_50);
        KEY[1] = 1;
        if (dut.busy !== 1) $fatal(1, "start rejected");
        panel();
        repeat (650) @(negedge CLOCK_50);
        if (dut.done !== 1 || dut.cycle_count !== 628 || LEDR[5] !== 1)
            $fatal(1, "unexpected result or latency");
        panel();
        $display("  Normal %0d     Arrhythmia %0d     Cycles %0d",
                 dut.score_normal, dut.score_arrhythmia, dut.cycle_count);
    endtask

    // Kalang menu interaktif (0..15 detak, 16 balik SW9, 17 reset, 99 keluar)
    initial begin
        integer choice;
        reg [255:0] line;
        $display("DE1-SoC / live RTL simulation / 50 MHz");
        reset_board();
        forever begin
            $write("Beat 0..15 + KEY1 | 16 toggle SW9 | 17 reset | 99 quit > ");
            $fflush();
            if (!$fgets(line, 32'h8000_0000)) $finish;
            if ($sscanf(line, "%d", choice) != 1) choice = -1;
            if (choice == 99) $finish;
            if (choice == 17) reset_board();
            else if (choice == 16) begin SW[9] = ~SW[9]; #1; panel(); end
            else if (choice >= 0 && choice < 16) classify(choice);
            else $display("Enter a number from the menu.");
        end
    end
endmodule
