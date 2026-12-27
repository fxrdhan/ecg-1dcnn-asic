# Analisis Log Signoff ASIC Awal & Perbandingan FPGA vs. ASIC

Analisis ini mendokumentasikan hasil implementasi awal sebelum optimasi penutupan. [Tata letak revisi 50 MHz](../librelane/closure/README.md) mencatat hasil pewaktuan, kelistrikan, dan daya terbaru secara terpisah.

Prototipe DE1-SoC dan kedua alur ASIC menggunakan enam sumber SystemVerilog yang sama. Angka FPGA sudah mencakup wrapper papan. Angka LibreLane v3.0.17 hanya mencakup inti portabel. Pada implementasi awal ini, rancangan memenuhi setup dan hold pada 50 MHz di 4 kondisi FPGA, 6 dari 9 kondisi Sky130a, dan seluruh 3 kondisi IHP. Kedua ASIC awal masih melampaui batas fanout.

- [Bukti Sky130a awal](../librelane/signoff_sky130a/) dan [bukti IHP SG13G2 awal](../librelane/signoff_ihp_sg13g2/)
- Basis implementasi fisik `6984e23`. Perubahan komentar sumber dan skrip verifikasi tidak mengubah logika hasil sintesis.
- **Target Clock:** `50 MHz` (periode `20,0 ns`, seragam antara `librelane/constraints.sdc` dan `CLOCK_50` Quartus DE1-SoC)
- [Tata letak penuh Sky130a](images/asic_klayout_gdsii_sky130.png), [detail baris dan jalur Sky130a](images/sky130a_detail.png), dan [tata letak penuh IHP](images/asic_klayout_gdsii_ihp_sg13g2.png)

---

## 1. Statistik Sintesis & Rincian Sel Standar (Yosys 0.62 + `slang`)

Log sumber: [`librelane/signoff_sky130a/yosys_stat.rpt`](../librelane/signoff_sky130a/yosys_stat.rpt) & [`librelane/signoff_sky130a/cell_function.rpt`](../librelane/signoff_sky130a/cell_function.rpt).

- **Frontend RTL:** `Yosys 0.62` + `slang` (`USE_SLANG: true`), `SYNTH_STRATEGY: "DELAY 4"`, `0` galat pemeriksaan sintesis, `0` *inferred latch*, `0` makro BRAM/SRAM/vendor.
- **Jumlah Gerbang Sintesis:** **`6.021` sel** (`5.949` kawat, `12` port tingkat atas / `96` bit port).
- **Luas Cip Sintesis:** **`65.686,75 µm²`** (`0,0657 mm²`), dengan **`14.346,26 µm²` (`21,84%`)** berupa penyimpanan sekuensial.
- **Elemen Sekuensial:** **`546` Flip-Flop** (`545 × sky130_fd_sc_hd__dfrtp_2` + `1 × sky130_fd_sc_hd__dfstp_2`) mencakup:
  - `ecg_input_buf`: `256` DFF (penyangga masukan EKG `32 × 8-bit`)
  - `ecg_conv_pool`: `128` DFF untuk fitur tersimpan (`896 / 128 = 7×`) ditambah 8 DFF untuk nilai maksimum berjalan, total `136` DFF
  - `ecg_fc_argmax`: `65` DFF (`2 × 32-bit` logit kelas `INT32` + `1-bit` `pred_class`)
  - `ecg_mac`: `32` DFF (akumulator bertanda `32-bit`)
  - FSM kendali & pencacah `ecg_cnn_core`: `57` DFF (`state_q[2:0]`, `cycle_count[15:0]`, pencacah kalang, dan kendali pipeline rekuantisasi/pooling)

### Keluarga Sel Standar Sintesis Terbesar (`sky130_fd_sc_hd`)

| Keluarga Sel | Jumlah | Porsi (%) | Luas (µm²) | Porsi Luas (%) | Peran Arsitektur Utama |
| :--- | ---: | ---: | ---: | ---: | :--- |
| `buf` | 718 | 11,9% | 3.172,38 | 4,8% | Penyangga fanout pada pohon aritmetika teroptimasi tunda |
| `dfrtp` (+ 1 `dfstp`) | 546 | 9,1% | 14.346,26 | 21,8% | Seluruh state sekuensial, penyangga sampel, peta fitur pooling, logit, akumulator |
| `mux2` | 522 | 8,7% | 5.881,32 | 9,0% | Pembacaan berindeks (`ecg_input_buf`, `ecg_conv_pool`), seleksi saturasi/ReLU |
| `nor2` | 425 | 7,1% | 2.658,80 | 4,0% | Dekode kendali & reduksi aritmetika kombinasional |
| `xnor2` / `xor2` | 543 | 9,0% | 8.898,61 | 13,5% | Penjumlahan produk parsial pada pengali INT8×INT8 `ecg_mac` & rekuantiser 49-bit |
| `nand2` | 352 | 5,8% | 2.200,00 | 3,4% | Pencarian bobot terlipat konstanta (*constant-folded*) & pohon aritmetika |
| `a21o` / `a21oi` | 447 | 7,4% | 3.931,28 | 6,0% | Pembangkit carry & kerucut kombinasional kompleks (sel AOI/OAI) |
| `and2` / `or2` / `o21a` | 506 | 8,4% | 3.768,83 | 5,7% | Gerbang isolasi operan (`req_en`, `mac_en`) dan logika komparator |
| Keluarga lainnya | 1.962 | 32,6% | 20.829,27 | 31,7% | Sisa logika terpetakan |
| **Total Sintesis** | **6.021** | **100,0%** | **65.686,75** | **100,0%** | **0 latch, 0 makro** |

### Rincian Instans Fisik Pasca-PnR (`metrics.json`)

Setelah *Clock Tree Synthesis* (CTS), perbaikan pewaktuan/slew, penyisipan dioda antena, penyisipan sel tap, serta sel decap/filler:
- **Sel Standar Aktif (`design__instance__count__stdcell`):** `12.851` sel (`84.901,4 µm²`), terdiri atas `4.656` sel kombinasional multi-masukan, `546` sel sekuensial, `718` buffer sintesis, `101` inverter, `573` buffer perbaikan pewaktuan, `86` clock buffer + `7` clock inverter, `2.059` sel well-tap (`tapvpwrvgnd`), dan `4.105` dioda antena (`diode_2`).
- **Sel Pengisi / Decap Fisik:** `18.381` sel (`14.119` decap + `4.262` filler, `60.488 µm²`).
- **Total Instans Die:** `31.232` instans mengisi `100%` luas inti `145.389 µm²`.

---

## 2. Analisis Pewaktuan Statis (OpenSTA 2.7.0 — Pra-Perutean vs. Pasca-Perutean)

Log sumber: [`librelane/signoff_sky130a/sta_prepnr_summary.rpt`](../librelane/signoff_sky130a/sta_prepnr_summary.rpt), [`librelane/signoff_sky130a/sta_postpnr_summary.rpt`](../librelane/signoff_sky130a/sta_postpnr_summary.rpt), [`librelane/signoff_sky130a/sta_nom_tt_top5.rpt`](../librelane/signoff_sky130a/sta_nom_tt_top5.rpt), [`librelane/signoff_sky130a/sta_nom_ss_top5.rpt`](../librelane/signoff_sky130a/sta_nom_ss_top5.rpt).

### Setup dan hold pada 20 ns

WS adalah *slack* terkecil yang dilaporkan dan bisa bernilai positif. TNS menjumlahkan *slack* negatif saja pada satu kondisi. Estimasi frekuensi dalam MHz dihitung dari `1000 / (20 − setup WS dalam ns)`. Setiap kondisi menggabungkan proses, tegangan, suhu, dan model parasitik.

| Kondisi PVT | Tahap | Setup WS (ns) | Setup TNS (ns) | Pel. Setup | Estimasi $F_{\max}$ (MHz) | Hold WS (ns) | Pel. Hold | Pel. Max Cap / Slew |
| :--- | :---: | ---: | ---: | ---: | ---: | ---: | ---: | :---: |
| `nom_tt_025C_1v80` | Pra-PnR | `+10,8286` | `0,0000` | `0` | `109,04` | `+0,2129` | `0` | `1 / 0` |
| **`nom_tt_025C_1v80`** | **Pasca-PnR** | **`+8,5482`** | **`0,0000`** | **`0`** | **`87,32`** | **`+0,3101`** | **`0`** | **`0 / 0`** |
| `min_tt_025C_1v80` | Pasca-PnR | `+8,8199` | `0,0000` | `0` | `89,44` | `+0,3082` | `0` | `0 / 0` |
| `max_tt_025C_1v80` | Pasca-PnR | `+8,3290` | `0,0000` | `0` | `85,68` | `+0,3121` | `0` | `0 / 0` |
| `nom_ff_n40C_1v95` | Pasca-PnR | `+12,8596` | `0,0000` | `0` | `140,05` | `+0,1054` | `0` | `0 / 0` |
| `min_ff_n40C_1v95` | Pasca-PnR | `+13,0254` | `0,0000` | `0` | `143,38` | **`+0,1041`** | **`0`** | `0 / 0` |
| `max_ff_n40C_1v95` | Pasca-PnR | `+12,7177` | `0,0000` | `0` | `137,32` | `+0,1069` | `0` | `0 / 0` |
| `nom_ss_100C_1v60` | Pra-PnR | `+1,6686` | `0,0000` | `0` | `54,55` | `+0,6644` | `0` | `1 / 325` |
| `nom_ss_100C_1v60` | Pasca-PnR | `-1,5741` | `-153,31` | `140` | `46,35` | `+0,8841` | `0` | `0 / 1559` |
| `min_ss_100C_1v60` | Pasca-PnR | `-1,1115` | `-90,60` | `132` | `47,37` | `+0,8826` | `0` | `0 / 1108` |
| `max_ss_100C_1v60` | Pasca-PnR | `-1,9607` | `-207,54` | `140` | `45,54` | `+0,8878` | `0` | `0 / 2149` |

- **Seluruh 6 kondisi nominal/cepat (`tt` & `ff`):** **`0` pelanggaran setup, `0` pelanggaran hold, `0` pelanggaran max-cap, `0` pelanggaran max-slew**.
- **Seluruh 9 kondisi PVT:** **`0` pelanggaran hold** (slack hold terburuk `+0,1041 ns` pada `min_ff_n40C_1v95`) dan **`0` pelanggaran max-cap**.
- **Perubahan slack.** Setup WS tipikal turun 2,2804 ns dari +10,8286 ns menjadi +8,5482 ns karena penempatan, distribusi clock, ukuran sel, perutean, dan parasitik terekstrak berubah di antara kedua laporan.
- **Kondisi lambat.** Ketiga kasus 100 °C / 1,60 V awal gagal setup dan slew. Kasus terburuk mencatat 140 pelanggaran setup, TNS −207,541 ns, dan 2.149 pelanggaran slew. Pemeriksa pewaktuan bawaan Sky130a hanya menyaring `*tt*`, sehingga ringkasan STA penuh harus selalu diperiksa. Masalah ini diselesaikan pada [implementasi revisi 50 MHz](../librelane/closure/README.md).

### Penelusuran Jalur Kritis Sel Standar (`nom_tt_025C_1v80`)

Dari [`librelane/signoff_sky130a/sta_nom_tt_top5.rpt`](../librelane/signoff_sky130a/sta_nom_tt_top5.rpt):
- **Titik awal:** `_10977_` (`tap_q[1]`, `sky130_fd_sc_hd__dfrtp_2`) — register pencacah tap kernel di `ecg_cnn_core`
- **Titik akhir:** `_11055_` (`u_conv_pool.fmap_mem[16]`, `sky130_fd_sc_hd__dfrtp_2`) — bit peta fitur pooling di `ecg_conv_pool`
- **Jalur clock peluncur:** `clk` → `clkbuf_0_clk (clkbuf_16)` → `clkbuf_3_2__f_clk (clkbuf_16)` → `clkbuf_leaf_45_clk (clkbuf_8)` → `_10977_/CLK` (`0,959 ns`)
- **Dari CLK peluncur ke D penangkap:** Total jalur 10,951 ns, mencakup 0,562 ns *clock-to-Q* dan sekitar 10,390 ns dari Q ke D (komponen dibulatkan terpisah):
  1. Keluaran Q `tap_q[1]` (`0,562 ns`) → dekode `rq_fire` / `mac_req_en` (`nor3_4` → `o211ai_4`)
  2. Distribusi buffer isolasi operan ber-fanout tinggi (`clkbuf_4` → `clkbuf_4` → `clkbuf_2` → `clkbuf_8` → `clkbuf_2` → `buf_6`) yang menggerbangi `req_acc` masuk ke `ecg_mac`
  3. Reduksi produk parsial `acc_reg × 47827` (`0xBAD3`, 10 bit aktif) terlipat konstanta, geser pembulatan 49-bit (`>>> 23`), ReLU, dan saturasi INT8 (`xor2`/`xnor2`/`o21ai_2` → `o31a_2` → `o211ai_2` → `a31oi_4` → `a31o_2` → `a221o_2` → `a21o_4`)
  4. Komparator MaxPool terpadu `ecg_conv_pool` & mux *write-enable* (`nand2_2` → `buf_4` → `a31oi_4`) → `_11055_/D`
- **Kedatangan vs. Kebutuhan:** Kedatangan data `11,910 ns` vs. waktu wajib `20,458 ns` (clock penangkap `20,800 ns` − `0,250 ns` ketidakpastian + `0,045 ns` CRPR − `0,137 ns` setup pustaka) → **Slack = `+8,548 ns` (TERPENUHI)**.

---

## 3. Floorplan, Geometri Die/Inti, Perutean & Integritas Jaringan Daya (OpenROAD)

- **Kotak Batas & Luas Die:** `393,10 µm × 403,82 µm` = **`158.742 µm²` (`0,159 mm²`)**
- **Kotak Batas & Luas Inti:** `381,80 µm × 380,80 µm` (`[5,52, 10,88]` hingga `[387,32, 391,68]`) = **`145.389 µm²` (`0,145 mm²`)**
- **Utilisasi:** Target awal 45%. Luas sel standar terpasang dibagi luas inti menjadi 58,40% setelah perutean.
- **Skew Pohon Clock:** Skew setup terburuk `0,389 ns`, skew hold terburuk `-0,476 ns` (`nom_tt_025C_1v80`) pada `546` sink yang dikemudikan `86` clock buffer dan `7` clock inverter.
- **Konvergensi Perutean Detail:** Konvergen bersih dalam `4` iterasi (`2.082 → 769 → 589 → 45 → 0` galat DRC DRT), total panjang kabel akhir **`226.815 µm`** (net terpanjang `627,85 µm`).
- **Jatuh Tegangan IR Jaringan Daya (`nom_tt_025C_1v80`, `1,80 V`):**
  - `VPWR`: Rata-rata `0,0695 mV`, terburuk **`0,288 mV` (`0,02%` drop)** — seluruh bentuk PDN terhubung (`PSM-0040`).
  - `VGND`: Rata-rata `0,0679 mV`, terburuk **`0,273 mV` (`0,02%` bounce)**.

---

## 4. Analisis Daya (OpenSTA / OpenROAD — 50 MHz)

Log sumber: [`librelane/signoff_sky130a/power_nom_tt.rpt`](../librelane/signoff_sky130a/power_nom_tt.rpt) & [`librelane/signoff_sky130a/metrics.json`](../librelane/signoff_sky130a/metrics.json).

### Rincian Daya Menurut Kelompok Fungsional (`nom_tt_025C_1v80`, 25 °C, 1,80 V @ 50 MHz)

| Kelompok | Daya Internal (mW) | Daya Switching (mW) | Daya Bocor (µW) | Daya Total (mW) | Porsi (%) |
| :--- | ---: | ---: | ---: | ---: | ---: |
| **Kombinasional** | `1,0653` | `1,2242` | `0,0229` | **`2,2895`** | **50,5%** |
| **Sekuensial** | `1,2740` | `0,0990` | `0,0064` | **`1,3730`** | **30,3%** |
| **Pohon Clock** | `0,4131` | `0,4606` | `0,0464` | **`0,8737`** | **19,3%** |
| **Makro / Pad** | `0,0000` | `0,0000` | `0,0000` | **`0,0000`** | **0,0%** |
| **Total (`nom_tt_025C_1v80`)** | **`2,7524` (60,7%)** | **`1,7838` (39,3%)** | **`0,0758` (<0,01%)** | **`4,5362`** | **100,0%** |

### Daya lintas kondisi dan energi per inferensi

- **`nom_tt_025C_1v80` (25 °C, 1,80 V):** total `4,536 mW` (kebocoran `75,8 nW`).
- Pada 100 °C dan 1,60 V, `nom_ss` menghasilkan 3,633 mW termasuk 43,5 µW kebocoran (kondisi awal ini gagal setup pada periode target).
- **`max_ff_n40C_1v95` (−40 °C, 1,95 V, kondisi dinamis terburuk di `metrics.json`):** total `5,339 mW` (`3,149 mW` internal + `2,190 mW` switching + `138,7 nW` kebocoran).
- **Energi per Detak Jantung EKG (`628` siklus = `12,56 µs` @ 50 MHz):**
  **4,536236 mW × 12,56 µs = 56,98 nJ per detak** pada kondisi tipikal awal.
  Estimasi ini memakai anggaran waktu tanpa jeda dan asumsi aktivitas laporan daya. Daya diam, daya papan, dan umur baterai belum diukur.

---

## 5. Verifikasi Signoff Fisik & Riwayat Optimasi (`AREA 0` → `DELAY 4`)

### Daftar Periksa Signoff Fisik (`librelane/signoff_sky130a/`)

| Gerbang Signoff | Perangkat & Berkas Log | Hasil |
| :--- | :--- | :---: |
| **DRC Perutean Detail** | OpenROAD TritonRoute (`metrics.json`) | **`0` galat** (LULUS) |
| **Magic DRC (aturan penuh)** | Magic `8.3.623` ([`magic_drc.rpt`](../librelane/signoff_sky130a/magic_drc.rpt)) | **`0` pelanggaran** (LULUS) |
| **KLayout DRC (FEOL+BEOL)** | KLayout `0.30.7` ([`klayout_drc.json`](../librelane/signoff_sky130a/klayout_drc.json)) | **`0` pelanggaran** (LULUS) |
| **KLayout XOR** | Perbandingan GDS Magic dan KLayout di `metrics.json` | **0 perbedaan** |
| **Netgen LVS** | Netgen `1.5.316` ([`netgen_lvs.rpt`](../librelane/signoff_sky130a/netgen_lvs.rpt)) | **`Circuits match uniquely`** (LULUS) |
| **Pemeriksaan Antena** | OpenROAD + `4.105` dioda ([`manufacturability.rpt`](../librelane/signoff_sky130a/manufacturability.rpt)) | **`0` net / `0` pin** (LULUS) |

### Riwayat konfigurasi

Dua baris pertama di bawah adalah ringkasan historis. Repositori menyimpan laporan detail untuk konfigurasi akhir sebelum penutupan (`Run 3`), dan [folder `closure/`](../librelane/closure/README.md) menyimpan hasil penutupan 50 MHz terbaru.

1. **Urutan Paket SystemVerilog (`Verilator.Lint`):** Ekspansi alfabetis `dir::../src/*.sv` memuat `ecg_cnn_core.sv` sebelum `ecg_weights_pkg.sv`, memicu galat *forward-typedef* IEEE 1800-2023 pada `ecg_state_t`. Mengganti glob dengan daftar eksplisit `VERILOG_FILES` berurutan paket-pertama menyelesaikannya secara deterministik.
2. **Tunda dan luas:** Pengali terlatih 47827 membutuhkan jaringan aritmetika konstanta. Strategi sintesis dan setelan *resizer* berubah selama optimasi. Estimasi daya maksimum turun dari 21,57 ke 5,34 mW (75,2%), sementara luas die naik dari 0,119 ke 0,159 mm².

| Run Eksperimen | Setelan `librelane/config.json` | Luas Die (µm²) | Sel Standar | Daya Terburuk (mW) | `nom_tt` WS (`Fmax`) | `max_ss` WS (`Fmax`) | DRC / LVS / Ant |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: | :---: |
| Run 1 (`AREA 0`) | `SYNTH_STRATEGY="AREA 0"`, RSZ bawaan `tt` | `118.793` (`0,119 mm²`) | `9.241` | `21,57` | `+5,78 ns` (`70,3 MHz`) | `-8,15 ns` (`35,5 MHz`) | `0 / 0 / 0` |
| Run 2 (`DELAY 4`) | `SYNTH_STRATEGY="DELAY 4"`, RSZ bawaan `tt` | `158.742` (`0,159 mm²`) | `12.853` | `5,34` | `+7,86 ns` (`82,4 MHz`) | `-3,50 ns` (`42,6 MHz`) | `0 / 0 / 0` |
| **Run 3 (Awal Final)** | `DELAY 4` + multi-corner `RSZ_CORNERS` + post-GRT RSZ | **`158.742` (`0,159 mm²`)** | **`12.851`** | **`5,34`** (`4,54` tt) | **`+8,55 ns` (`87,32 MHz`)** | **`-1,96 ns` (`45,54 MHz`)** | **`0 / 0 / 0`** |

---

## 6. Perbandingan Sistem FPGA Lengkap dengan Inti ASIC

[Laporan Quartus](../fpga/reports/) mencakup inti, PLL, ROM 4.096-bit, logika tombol, dan tampilan. Rancangan menggunakan 419 ALM, 634 register, 3 blok DSP, 1 M10K, dan 1 PLL. Estimasi lambat 85 °C mencapai 60,96 MHz dan lambat 0 °C mencapai 60,61 MHz. Di seluruh 4 kondisi teranalisis, slack setup dan hold minimum masing-masing +3,502 ns dan +0,172 ns. [Jalur kritis lambat 85 °C](../fpga/reports/de1_soc_ecg.critical_path_slow85c.rpt) berjalan dari `tap_q[2]` ke `fmap_mem[10][6]` dengan tunda data 16,203 ns (termasuk 7,930 ns interkoneksi).

Masukan sakelar asinkron dan indikator statis memiliki pengecualian pewaktuan. Stabilkan pemilih detak sebelum menekan `KEY[1]` dan tahan hingga selesai. [Pengujian papan](../fpga/board_test.md) mencakup 16 detak pilihan dan 5 uji kendali. Perbandingan daya kuantitatif terbatas pada kedua inti ASIC karena daya papan FPGA tidak diukur.

## 7. Perbandingan ASIC Awal pada Kendala 20 ns

| Besaran | Sky130a (awal) | IHP SG13G2 (awal) |
|---|---:|---:|
| Tahap yang dijalankan | 78 | 77 |
| Sel sintesis / flip-flop | 6.021 / 546 | 7.049 / 546 |
| Luas sintesis (µm²) | 65.686,75 | 98.215,32 |
| Luas die / inti (mm²) | 0,159 / 0,145 | 0,238 / 0,217 |
| Sel standar terpasang / utilisasi | 12.851 / 58,40% | 13.490 / 65,19% |
| Panjang kabel (µm) | 226.815 | 311.904 |
| Setup dan hold terpenuhi | 6/9 | 3/3 |
| Setup WS tipikal / estimasi frekuensi | +8,5482 ns / 87,32 MHz | +9,1158 ns / 91,88 MHz |
| Setup WS terburuk / estimasi frekuensi | −1,9607 ns / 45,54 MHz | +2,8351 ns / 58,26 MHz |
| Hold WS terburuk | +0,1041 ns | +0,1124 ns |
| Pelanggaran maksimum slew / kapasitansi | 2.149 / 0 | 0 / 0 |
| Pelanggaran fanout per kondisi | 400 | 521 |
| Tegangan tipikal pada 25 °C | 1,80 V | 1,20 V |
| Daya tipikal / energi per detak | 4,536236 mW / 56,98 nJ | 6,708287 mW / 84,26 nJ |
| Pelanggaran Magic / KLayout DRC | 0 / 0 (257 entri KLayout) | 0 / 0 (174 entri KLayout) |
| Pelanggaran antena / selisih XOR / LVS | 0 / 0 / cocok | 0 / 0 / cocok |

Kedua run awal melewatkan `RepairDesignPostGRT` dan `EQY`. IHP juga melewatkan `ResizerTimingPostGRT`. Perbandingan ini memakai pustaka, tegangan catu, dan kumpulan kondisi uji berbeda. Implementasi Sky130a yang lebih kecil memiliki estimasi energi tipikal lebih rendah, sedangkan IHP memiliki margin setup lebih longgar pada kondisi ujinya.

### Pewaktuan dan daya IHP awal

[Kondisi cepat pra-perutean](../librelane/signoff_ihp_sg13g2/sta_prepnr_summary.rpt) mencatat 464 pelanggaran hold (WS −0,0638 ns, TNS −17,1139 ns). [Ringkasan pasca-perutean](../librelane/signoff_ihp_sg13g2/sta_postpnr_summary.rpt) menunjukkan nol pelanggaran hold. Pada 1,08 V dan 125 °C, [jalur setup lambat](../librelane/signoff_ihp_sg13g2/sta_nom_slow_top1.rpt) berjalan dari `_13034_` (`tap_q[1]`) ke `_13131_` (`fmap_mem[5]`); data tiba pada 17,387 ns dengan slack +2,8351 ns.

[Laporan daya tipikal IHP awal](../librelane/signoff_ihp_sg13g2/power_nom_typ.rpt) mencatat 3,741890 mW internal, 2,960938 mW switching, dan 5,459 µW kebocoran, dengan sel kombinasional menyumbang 64,4% dari total.

### Batas kelistrikan awal & tindak lanjut

[Pemeriksaan Sky130a awal](../librelane/signoff_sky130a/checks_nom.rpt) menunjukkan 21 beban terhadap batas 10 pada `_05475_/X`. [Pemeriksaan IHP awal](../librelane/signoff_ihp_sg13g2/checks_nom.rpt) menunjukkan 31 beban terhadap batas 8 pada `clkbuf_leaf_20_clk/X`. Kendala rancangan adalah 10, tetapi pin IHP tersebut memiliki batas pustaka yang lebih ketat. Hitungan berulang di tiap kondisi dan tidak dapat dijumlahkan sebagai net unik.

Tindak lanjut pemisahan beban pohon clock, perbaikan pasca-perutean, serta penyetelan ulang *resizer* tanpa mengubah RTL sudah diterapkan dan terdokumentasi tuntas pada [ringkasan penutupan 50 MHz](../librelane/closure/README.md) (seluruh 12 kondisi lulus dengan 0 pelanggaran setup, hold, slew, kapasitansi, dan fanout).
