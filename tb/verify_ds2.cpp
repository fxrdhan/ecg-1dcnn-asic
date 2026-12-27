// tb/verify_ds2.cpp — Driver C++ Verilator untuk menguji 49.696 detak DS2 tanpa jeda masukan.
// Penulis: Dio Al Iqbal Framoko (101032400060)

#include "Vecg_cnn_core.h"
#include <array>
#include <cstdint>
#include <iostream>

int main(int argc, char **argv) {
    Verilated::commandArgs(argc, argv);
    Vecg_cnn_core dut;
    auto tick = [&]() {
        dut.clk = 0;
        dut.eval();
        dut.clk = 1;
        dut.eval();
        dut.clk = 0;
        dut.eval();
    };

    // Reset inti selama 2 siklus sebelum mengalirkan detak dari stdin
    dut.start = dut.sample_valid = dut.sample_in = dut.rst_n = 0;
    tick();
    tick();
    dut.rst_n = 1;
    tick();

    // Baca 32 byte INT8 per detak dari stdin, cek latensi tepat 628 siklus, lalu cetak skor ke stdout
    std::array<char, 32> beat{};
    unsigned row = 0;
    while (std::cin.read(beat.data(), beat.size())) {
        ++row;
        dut.start = 1;
        tick();
        dut.start = 0;
        unsigned edges = 1;
        for (const char sample : beat) {
            if (!dut.sample_ready || !dut.busy || dut.done) {
                std::cerr << "Invalid LOAD handshake at beat " << row << '\n';
                return 1;
            }
            dut.sample_in = static_cast<uint8_t>(sample);
            dut.sample_valid = 1;
            tick();
            ++edges;
        }
        dut.sample_in = dut.sample_valid = 0;
        while (!dut.done && edges < 628) {
            tick();
            ++edges;
        }
        if (!dut.done || dut.busy || edges != 628 || dut.cycle_count != 628) {
            std::cerr << "Latency mismatch at beat " << row << ", edges=" << edges
                      << ", counter=" << dut.cycle_count << '\n';
            return 1;
        }
        std::cout << int(dut.pred_class) << ' ' << int32_t(dut.score_normal)
                  << ' ' << int32_t(dut.score_arrhythmia) << '\n';
    }
    dut.final();
    if (!std::cin.eof() || std::cin.gcount() || !row) {
        std::cerr << "Missing or incomplete INT8 beat\n";
        return 1;
    }
}
