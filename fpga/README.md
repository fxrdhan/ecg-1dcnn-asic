# Wrapper Intel DE1-SoC (`fpga/`)

Wrapper papan yang menjalankan inti portabel `ecg_cnn_core` dari `src/` pada Terasic DE1-SoC (Cyclone V `5CSEMA5F31C6`). Seluruh elemen khusus papan (PLL, debouncer, ROM demo, logika 7-segmen, dan LED) berada sepenuhnya di `fpga/`. **Tidak ada satu pun berkas di `src/` yang diubah** (`git diff main -- src` kosong).

Penanggung jawab: Mahesa Aria Sadiwa (101032400233), Penanggung Jawab Integrasi FPGA & Dokumentasi.

## Daftar Berkas

| Berkas | Fungsi |
| :--- | :--- |
| `de1_soc_wrapper.sv` | Tingkat atas: PLL, reset `KEY[0]`, pemicu `KEY[1]`, pengumpan sampel 16 detak, LED, 7-segmen |
| `de1_soc_pll.sv` | `altera_pll` 50 MHz → 50 MHz (model *pass-through* saat `SIMULATION`) |
| `de1_soc_debounce.sv` | Sinkronisasi 2-FF + debouncer 20 ms → level ter-debounce + pulsa tekan 1 siklus |
| `de1_soc_seg7_pkg.sv` | Enkoder 7-segmen aktif-rendah (digit heksadesimal, `n o r A -`) |
| `ecg_demo_rom.sv` | ROM 16 × 32 detak INT8 (`$readmemh`, pembacaan teregister → 1 blok M10K) + ROM label |
| `ecg_demo_rom.hex`, `ecg_demo_labels.mem` | Isi ROM dari set demo MIT-BIH terlatih (`scripts/gen_demo_rom.py`) |
| `de1_soc_ecg.qpf`, `.qsf`, `.sdc` | Proyek Quartus, pemetaan perangkat & pin, kendala pewaktuan 50 MHz |
| `output_files/de1_soc_ecg.sof` | Bitstream siap program ke papan |
| `reports/` | Laporan flow, fitter, timing, dan jalur kritis Quartus untuk `.sof` yang tersimpan |
| `sim/tb_de1_soc_wrapper.sv` | Testbench wrapper otomatis (inti asli maupun stub) |
| `sim/ecg_demo_expected.hex` | Prediksi dan skor model acuan untuk 16 detak demo, dipakai oleh testbench |
| `sim/ecg_cnn_core_stub.sv` | Pengganti simulasi saja untuk `ecg_cnn_core` (fase hitung panjang) |
| `board_test.md` | Panduan pemrograman, prosedur uji, dan tabel hasil uji papan 16 detak |

## Arsitektur

```
CLOCK_50 ─► altera_pll (50 MHz) ─► clk ──────────────────────────────┐
KEY[0] ─► debounce (CLOCK_50) ─► reset PLL, ─► sink. reset 2-FF ─► rst_n
                                  & pll_locked                         │
KEY[1] ─► debounce ─► pulsa tekan ─► start (hanya saat idle)           ▼
SW[3:0] ─► pilih detak ─► ROM demo (M10K, 16 × 32 INT8) ─► sample_in ─► ecg_cnn_core (src/, utuh)
                                                           sample_valid      │ pred_class, scores,
LEDR[9:0], HEX5..HEX0 ◄── status / dekode 7-segmen ◄─────────────────────────┘ busy, done, cycle_count
```

- **Reset:** `KEY[0]` di-debounce pada domain `CLOCK_50` yang tetap berjalan saat PLL ditahan dalam reset. Level hasil debounce mereset PLL. Reset inti diaktifkan asinkron dan dilepaskan secara sinkron hanya setelah PLL terkunci.
- **Mulai (`start`):** `KEY[1]` di-debounce menjadi pulsa 1 siklus. Pulsa diabaikan selama inti sibuk atau sedang menerima sampel.
- **Pengumpan sampel:** Saat `start`, mengalirkan 32 sampel detak terpilih dengan `sample_valid` tinggi, satu per siklus tanpa jeda. Alamat ROM diambil dari pencacah keadaan-berikutnya sehingga pembacaan M10K teregister sudah siap pada siklus berikutnya.
- **Waktu inferensi:** 628 siklus dari `start` ke `done`, setara 12,56 µs pada 50 MHz.

## Kendali Papan

| Kendali | Fungsi |
| :--- | :--- |
| `KEY[0]` | Reset (aktif-rendah, ber-debouncer) |
| `KEY[1]` | Jalankan inferensi pada detak terpilih (ber-debouncer, diabaikan saat sibuk) |
| `SW[3:0]` | Pilih detak 0–15 (detak 0–7 Normal, 8–15 Aritmia) |
| `SW[9]` | `HEX3..HEX0` menampilkan `cycle_count` dalam heksadesimal (`0274` = 628) alih-alih hasil kelas |
| `LEDR[9]` | Peringatan Aritmia (`pred_class == 1`) |
| `LEDR[8]` / `LEDR[7]` | `done` / `busy` |
| `LEDR[6]` | PLL terkunci (`pll_locked`) |
| `LEDR[5]` | Prediksi cocok dengan label acuan ROM |
| `LEDR[4:0]` | Indeks sampel terakhir yang diterima inti (`11111` setelah selesai) |
| `HEX5..HEX4` | Nomor detak terpilih (00–15 desimal) |
| `HEX3..HEX0` | `nor` (Normal) / `Arr` (Aritmia) untuk detak yang sudah diklasifikasi, `----` bila belum/berubah |

Hasil hanya ditampilkan selama `SW[3:0]` masih menunjuk detak yang barusan diklasifikasi, sehingga hasil lama tidak pernah tampil untuk detak lain.

## ROM Demo

ROM menyimpan set demo 16 detak hasil ekspor model acuan: `tb/golden/out/demo16.csv`, dengan label, rekaman MIT-BIH, dan skor acuan di `tb/golden/out/demo16_info.csv`. Isinya 8 detak Normal dan 8 detak Aritmia dari 14 rekaman MIT-BIH (rekaman 213 dan 221 masing-masing menyumbang satu Normal dan satu Aritmia), semuanya terklasifikasi benar oleh model INT8. Tiap detak di `ecg_demo_rom.hex` diawali komentar berisi nama rekaman dan skor acuannya. Untuk membangkitkan ulang:

```bash
python fpga/scripts/gen_demo_rom.py --csv tb/golden/out/demo16.csv --info tb/golden/out/demo16_info.csv
```

Tanpa argumen, generator memakai kedua berkas CSV tersimpan dan membuat direktori keluarannya. Untuk eksperimen saja, gunakan `--synthetic --out-dir build/stub`; opsi sintetis tidak diizinkan menimpa ROM papan.

## Demonstrasi Simulasi Interaktif

Dari akar repositori jalankan `bash fpga/sim/demo.sh` dengan Icarus Verilog 13. Terminal menjalankan wrapper papan dan inti CNN asli dalam simulasi (PLL *pass-through* dan debounce diperpendek). Setiap pilihan menstabilkan `SW`, menekan `KEY[1]`, dan menampilkan pin LED serta HEX. Skor diambil dari sinyal internal. Latihan ini tidak memprogram ulang papan fisik.

1. Tunggu `LEDR[6]` aktif. Masukkan `0` untuk melihat `00 nor` dan skor 3701 / −2509.
2. Masukkan `15` untuk melihat `15 Arr` dan skor −211 / 105.
3. Masukkan `16` untuk membalik `SW[9]` dan melihat `0274` (628 desimal). Masukkan `17` untuk reset `KEY[0]` dan `99` untuk keluar.
4. Pada perangkat keras fisik, lepaskan `KEY[0]`, tunggu kunci PLL, turunkan `SW[9]`, atur `SW[3:0]` dan biarkan sakelar stabil **sebelum** menekan `KEY[1]`. Tahan pilihan hingga selesai. Debounce tombol tidak menyinkronkan pemilih multi-bit; kendala pewaktuan mengecualikan `SW`, sehingga transisi sakelar tepat saat mulai dapat merusak pembacaan ROM pertama. Antarmuka eksternal umum akan memerlukan masukan tersinkronisasi dan tervalidasi bersama antara alamat dan indeks.

## Simulasi (Icarus Verilog ≥ 12)

Dari akar repositori:

```bash
mkdir -p build
iverilog -g2012 -DSIMULATION -o build/tb_wrap.vvp \
    src/ecg_weights_pkg.sv src/ecg_mac.sv src/ecg_input_buf.sv src/ecg_conv_pool.sv \
    src/ecg_fc_argmax.sv src/ecg_cnn_core.sv \
    fpga/de1_soc_seg7_pkg.sv fpga/de1_soc_pll.sv fpga/de1_soc_debounce.sv \
    fpga/ecg_demo_rom.sv fpga/de1_soc_wrapper.sv fpga/sim/tb_de1_soc_wrapper.sv
vvp build/tb_wrap.vvp          # tambahkan +vcd untuk merekam tb_de1_soc_wrapper.vcd
```

Hasil: `PASS: DE1-SoC wrapper, 16 beats, 0 errors.` Untuk tiap detak, testbench memeriksa:

- **Pulsa mulai:** tepat satu pulsa masuk ke inti meski tombol memantul (*bounce*) dan ditekan lagi saat sibuk.
- **Sampel:** seluruh 32 sampel mengalir berurutan tanpa siklus jeda.
- **Model acuan:** `pred_class`, `score_normal`, dan `score_arrhythmia` cocok *bit-exact* dengan `fpga/sim/ecg_demo_expected.hex`, dan prediksi cocok dengan label (16/16). Jumlah tepi clock serta `cycle_count` diperiksa terpisah terhadap 628.
- **Keluaran papan:** LED, tampilan `nor`/`Arr`, tampilan pencacah siklus `SW[9]`, dan penyembunyian hasil lama.

Setelah 16 detak, testbench juga menguji `KEY[0]`:

- Gangguan (*glitch*) yang lebih singkat dari jendela debounce tidak boleh mengganggu inferensi yang berjalan (uji gagal bila debouncer `KEY[0]` dihapus).
- Penekanan `KEY[0]` yang memantul di tengah inferensi harus mengembalikan seluruh sistem ke `IDLE`.
- Inferensi berikutnya tetap cocok dengan model acuan.

Untuk memakai inti stub, tambahkan `-DSTUB_CORE` dan ganti enam berkas `src/` dengan `src/ecg_weights_pkg.sv fpga/sim/ecg_cnn_core_stub.sv`.

## Hasil Kompilasi Quartus

Buka `fpga/de1_soc_ecg.qpf` di Quartus Prime Lite lalu jalankan **Compile Design**, atau dari direktori `fpga/`:

```bash
quartus_sh --flow compile de1_soc_ecg
```

Proyek membaca langsung enam berkas inti dari `../src/` dengan `ecg_weights_pkg.sv` paling awal, diikuti berkas wrapper.

Hasil bitstream yang tersimpan, diambil dari `reports/`:

- Perangkat: **Quartus Prime Lite 25.1std.0 Build 1129**.
- Chip: `5CSEMA5F31C6`.
- Alur: **0 galat**, 21 peringatan (dirinci di bawah).

| Metrik | Nilai | Sumber |
| :--- | :--- | :--- |
| Utilisasi logika | **419 / 32.070 ALM (1%)** | `de1_soc_ecg.fit.summary` |
| Total register | **634** | `de1_soc_ecg.fit.summary` |
| Bit memori blok | **4.096 / 4.065.280 (< 1%)**, 1 / 397 blok RAM (M10K) | `de1_soc_ecg.fit.summary` |
| Blok DSP | **3 / 87 (3%)** | `de1_soc_ecg.fit.summary` |
| PLL | 1 / 6 (17%) | `de1_soc_ecg.fit.summary` |
| Pin | 65 / 457 (14%) | `de1_soc_ecg.fit.summary` |
| **Fmax, Slow 1100mV 85C** (clock inti) | **60,96 MHz** (kendala 50 MHz) | `de1_soc_ecg.sta.rpt` |
| Fmax, Slow 1100mV 0C (clock inti) | 60,61 MHz | `de1_soc_ecg.sta.rpt` |
| **Setup slack, Slow 1100mV 85C** | **+3,596 ns** (TNS 0,000) | `de1_soc_ecg.sta.summary` |
| Setup slack, kondisi terburuk (Slow 1100mV 0C) | +3,502 ns | `de1_soc_ecg.sta.summary` |
| **Hold slack, Slow 1100mV 85C** | **+0,321 ns** (TNS 0,000) | `de1_soc_ecg.sta.summary` |
| Hold slack, kondisi terburuk (Fast 1100mV 0C) | +0,172 ns | `de1_soc_ecg.sta.summary` |
| Recovery / removal slack, Slow 85C | +13,141 ns / +0,825 ns | `de1_soc_ecg.sta.summary` |

Seluruh target pewaktuan terpenuhi di semua kondisi.

**Jalur kritis** (Slow 1100mV 85C; `reports/de1_soc_ecg.critical_path_slow85c.rpt`):

- Dari `ecg_cnn_core|tap_q[2]` (pencacah tap FSM) ke `ecg_conv_pool|fmap_mem[10][6]`.
- 10 tingkat logika, tunda data 16,203 ns, skew clock −0,121 ns, slack +3,596 ns.
- Jalur melewati:
  1. pengaktif rekuantisasi MAC (`mac_req_en`);
  2. perkalian rekuantisasi `acc × CONV_MULT` yang terbagi ke dua blok DSP (`Mult1~mult_llmac` → `Mult1~mult_hlmac`, sekitar 5,2 ns);
  3. penjumlah pembulatan serta logika ReLU/saturasi (`q_out`);
  4. komparator MaxPool (`next_max`) menuju register peta fitur.

Ini adalah langkah tumpang tindih rekuantisasi → pooling di dalam inti. Logika wrapper tidak berada di jalur kritis: domain `CLOCK_50` tempat debouncer `KEY[0]` berjalan memiliki setup slack 16,3 ns.

**Peringatan (21):**

| Peringatan | Penyebab | Dampak |
| :--- | :--- | :--- |
| 6 × 10030 | Port tulis ROM tidak memiliki penggerak | Normal untuk ROM `$readmemh` |
| 1 × 10259 | Luapan konstanta `-8'sd128` di `src/ecg_mac.sv` (baris 122 saat kompilasi Quartus) | Berada di `src/`, dibiarkan utuh |
| 13024 | Segmen HEX tetap pada VCC | Segmen kosong |
| 21074 | `SW[8:4]` tidak digunakan | — |
| 15714 | Keluaran memakai kekuatan penggerak & slew bawaan | Bawaan memadai untuk LED dan 7-segmen |
| 177007 | Mode kompensasi PLL tidak disetel eksplisit | Quartus mengompensasi clock PLL secara bawaan |
| 12241 | Keluaran debug/tak terhubung (`score_margin`, `level`/`press` debouncer) | Dihilangkan oleh sintesis |
| 292013 | LogicLock adalah fitur berlisensi | — |

Tidak satu pun memengaruhi fungsi atau pewaktuan.

## Pemrograman papan

Lihat [`board_test.md`](board_test.md). Ringkasnya, dari direktori `fpga/`:

```bash
quartus_pgm -c "DE-SoC [USB-1]" -m jtag -o "p;output_files/de1_soc_ecg.sof@2"   # perangkat 2 = FPGA pada rantai JTAG DE1-SoC
```

Pemetaan pin di `de1_soc_ecg.qsf` (65 pin: `CLOCK_50`, `KEY`, `SW`, `LEDR`, `HEX0–HEX5`, 3,3 V LVTTL) mengikuti Terasic DE1-SoC User Manual / *golden top*.

## Hasil Pengujian Papan Fisik

Terverifikasi langsung pada papan DE1-SoC fisik (`de1_soc_ecg.sof` diprogram lewat USB-Blaster II, perangkat `5CSEMA5` urutan ke-2):

- **Ketepatan klasifikasi:** **16/16 (100%)** — 8/8 Normal (`nor`, `LEDR[9]` padam) dan 8/8 Aritmia (`Arr`, `LEDR[9]` menyala), cocok dengan model acuan INT8 dan label ROM (`LEDR[5]` menyala untuk semua 16 detak).
- **Latensi pada perangkat keras:** `SW[9]` menampilkan `0274` heksadesimal (**628 siklus**, **12,56 µs** pada 50 MHz).
- **Uji kendali:** Kunci PLL (`LEDR[6]` menyala setelah reset), penyembunyian hasil lama (`HEX3..HEX0` menampilkan `----` saat `SW[3:0]` diubah sebelum `KEY[1]`), debounce `KEY[1]` saat ditekan cepat (tanpa *glitch*), serta reset `KEY[0]` (`----`, hanya `LEDR[6]` menyala) seluruhnya lulus.
- **Bukti:** [`docs/images/fpga_quartus_summary.png`](../docs/images/fpga_quartus_summary.png), [`docs/images/fpga_de1soc_normal.jpg`](../docs/images/fpga_de1soc_normal.jpg), [`docs/images/fpga_de1soc_arrhythmia.jpg`](../docs/images/fpga_de1soc_arrhythmia.jpg), dan [video demo (Google Drive)](https://drive.google.com/file/d/1JAcKSCy6k9pi_OWTX4WOh_tJd5i2KiVL/view).

Tabel lengkap 16 detak dan catatan pengujian tersedia di [`board_test.md`](board_test.md).
