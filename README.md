# Akselerator 1D-CNN INT8 untuk Klasifikasi Detak Jantung EKG (FPGA & ASIC LibreLane)

**Final Project — ACK3DAB3 Aplikasi Sistem Digital**  
S1 Teknik Komputer, Universitas Telkom

Perancangan satu **portable digital core** akselerator **1D-CNN INT8 berdaya rendah** untuk klasifikasi detak jantung EKG (*Normal* vs *Aritmia*) menggunakan SystemVerilog yang dapat disintesis tanpa mengubah kode inti baik pada target **FPGA (Intel DE1-SoC / DESim)** maupun alur **ASIC RTL-to-GDSII (LibreLane — PDK Sky130)**.

---

## Ringkasan Arsitektur

- **Input**: Stream 32 sampel sinyal EKG INT8 per detak jantung
- **Model 1D-CNN**: `Conv1D (INT8) + ReLU + Fused MaxPool1D` → `Fully Connected` → `Argmax`
- **Datapath**: Unit MAC INT8 sekuensial dengan bobot konstanta (`localparam`/`case`) — tanpa Block RAM, SRAM macro, PLL, atau vendor primitive di dalam core
- **Control Path**: `enum`-encoded FSM (≥ 4 state: `IDLE → LOAD → CONV_POOL → FC → ARGMAX → DONE`)
- **FPGA Wrapper**: Target Intel DE1-SoC (`5CSEMA5F31C6`) — Quartus Prime Lite (Resource & Fmax) + demo live di **DESim** (`SW`, `KEY`, `HEX`, `LEDR`)
- **ASIC Flow**: LibreLane pada open PDK **Sky130** (DRC 0, LVS clean, setup/hold timing met)

---

## Struktur Repositori

Mengikuti standar deliverables mata kuliah:

| Folder | Isi | Target Selesai |
| :--- | :--- | :--- |
| `src/` | Portable core RTL (`.sv` / `.v`) bebas vendor primitive | W11–W12 |
| `tb/` | Self-checking testbench, Golden Model Python (MIT-BIH), waveform (`.vcd`) | W12 |
| `fpga/` | Vendor wrapper (DE1-SoC / DESim), pin & timing constraints, bitstream, video demo | W12 |
| `librelane/` | `config.json` dan folder `runs/` terbaru (GDSII, laporan Yosys/OpenSTA/OpenROAD) | W13 |
| `docs/` | Laporan akhir (≥ 30 hal), slide presentasi, analisis log, tabel perbandingan FPGA vs ASIC | W14–W16 |

---

## Minimum Pass Checklist

- [ ] Spesifikasi & arsitektur (target clock, I/O, prioritas PPA, diagram blok & state)
- [ ] Portable SystemVerilog core (`always_ff`, `always_comb`, `enum` FSM ≥ 4 state, Verilator lint clean)
- [ ] Golden Model Python (bit-exact INT8) & self-checking testbench (`PASS`, `.vcd` tersimpan)
- [ ] FPGA wrapper (DE1-SoC), sintesis Quartus (Resource + Fmax), dan live demo DESim
- [ ] LibreLane Sky130 signoff (`0 DRC`, `LVS clean`, timing met) & tampilan GDS di KLayout
- [ ] Analisis log (Yosys, OpenSTA, OpenROAD) & tabel perbandingan FPGA vs ASIC
- [ ] *(Opsional / Extra Credit)* Perbandingan Cross-PDK (`Sky130` vs `IHP SG13G2`)

---

## Anggota Kelompok & Pembagian Peran

| Nama | NIM | Peran |
| :--- | :--- | :--- |
| Firdaus Arif Ramadhani | 101032300131 | Rotating (RTL / Verification / FPGA & LibreLane) |
| Dio La Iqbal Framoko | 101032400060 | Rotating (RTL / Verification / FPGA & LibreLane) |
| Mahesa Aria Sadiwa | 101032400233 | Rotating (RTL / Verification / FPGA & LibreLane) |
