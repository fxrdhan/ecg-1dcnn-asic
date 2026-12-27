# Bukti visual pengujian

Gambar F.4–F.19 di Lampiran F merupakan tangkapan layar terminal, Surfer, dan Visual Studio Code. Perintah di layar memilih baris atau kolom langsung dari hasil uji dan laporan asli. Berkas lengkap tersedia di bawah. Jumlah pelanggaran dilaporkan per kondisi.

## Model dan verifikasi RTL

- [Contoh masukan dua kelas](../images/golden_example_beats.png), [kurva pelatihan](../images/golden_training_curve.png) dan [matriks DS2](../images/golden_confusion_int8_ds2.png) dapat dicocokkan dengan [metrik model](../../tb/golden/out/metrics.json) dan [pelatihan ulang](training.txt).
- [F.11 · Regresi Icarus dan Verilator](../images/t07_07_regression.png) dan [F.12 · Batas pencacah dan uji negatif](../images/t07_08_controls.png) bersumber dari [regression.txt](regression.txt). Status REJECT berarti pengujian berhasil mendeteksi kesalahan yang sengaja dimasukkan.
- [F.4 · Uji seluruh DS2](../images/t07_09_ds2.png) merujuk pada [ds2_rtl.txt](ds2_rtl.txt). Kecocokan RTL dengan NumPy pada 49.696 detak menguji implementasi. Akurasi terhadap anotasi sebesar 86,37%. Jalankan `python3 tb/verify_ds2.py --data "$MITDB"` dengan `MITDB` menunjuk ke direktori data MIT-BIH. Matriks kebingungan ada pada Gambar F.3.

Jalankan `python3 tb/verify.py --waves /tmp/apsisdig-waves` dari akar proyek. Buka [rekaman inti](../../tb/tb_ecg_cnn_core.vcd) atau hasil baru dengan Surfer. Baca kedua skor sebagai bilangan bertanda 32 bit. Indeks vektor dimulai dari nol. Kursor merah menandai waktu pada tabel. Nilai desimal `state_q` dari 0 hingga 5 berturut-turut berarti IDLE, LOAD, CONV_POOL, FC, ARGMAX, dan DONE. Perekaman dinonaktifkan di antara kelompok pengujian untuk membatasi ukuran berkas.

| Gambar | Waktu (ns) | Sinyal yang diperiksa |
|---|---:|---|
| [F.5 · Normal](../images/t07_01_normal.png) | 2.191.690 | Vektor 171, rekaman 117. Skor Normal 4.276 dan Aritmia −4.849, kelas 0. |
| [F.6 · Aritmia](../images/t07_02_arrhythmia.png) | 2.930.890 | Vektor 229, rekaman 221. Skor Normal −11.490 dan Aritmia 7.208, kelas 1. |
| [F.7 · Mulai ulang](../images/t07_03_restart.png) | 12.870 | Perintah baru memindahkan pengendali dari DONE ke LOAD. |
| [F.8 · Perintah saat sibuk](../images/t07_04_busy.png) | 15.550 | Pengendali tetap di CONV_POOL. Pencacah terus bertambah. |
| [F.9 · Jeda masukan](../images/t07_05_stall.png) | 25.630 | Nilai accepted tetap 2 saat sample_ready aktif dan sample_valid rendah. Sembilan siklus jeda membuat totalnya 637 siklus. |
| [F.10 · Pemulihan setelah reset](../images/t07_06_reset.png) | 3.698.170 | Setelah reset pada 3.685.540 ns dan perintah baru pada 3.685.630 ns, inferensi selesai dengan 32 sampel, 628 siklus dan nol galat. Awal reset terlihat di Gambar 6.1(b). |

## FPGA

[F.13 · Simulasi antarmuka DE1-SoC dan pencacah siklus](../images/t09_01_demo.png) menggunakan `printf '0\n15\n16\n17\n99\n' | bash fpga/sim/demo.sh`. Sumber Fmax pada 85 °C di Gambar 6.2(b) adalah [laporan TimeQuest](../../fpga/reports/de1_soc_ecg.sta.rpt). Tampilan 0274 dalam heksadesimal setara dengan 628 siklus. Bukti fisik tersendiri tersedia untuk [Normal](../images/fpga_de1soc_normal.jpg) dan [Aritmia](../images/fpga_de1soc_arrhythmia.jpg). [Ringkasan Quartus](../images/fpga_quartus_summary.png) menyembunyikan bilah judul yang memuat lokasi direktori.

## Implementasi fisik

F.14 menampilkan baris 15–23 `librelane/config.json` (profil optimasi 50 MHz tersimpan di [closure.json](../../librelane/closure.json)). Untuk F.15–F.19, sumber laporan berasal dari hasil final 50 MHz ([`sky_50mhz_v3`](../../librelane/closure/sky130A/) dan [`ihp_50mhz_v2`](../../librelane/closure/ihp-sg13g2/)). Arsip bukti awal sebelum optimasi tetap disimpan pada `librelane/signoff_sky130a/` dan `librelane/signoff_ihp_sg13g2/`.

| Cuplikan | Sumber |
|---|---|
| [F.14 · Konfigurasi 50 MHz](../images/t04_01_config.png) dan [aritmetika MAC](../images/t05_01_mac.png) | [Konfigurasi](../../librelane/config.json), [profil 50 MHz](../../librelane/closure.json), [SDC](../../librelane/constraints.sdc) dan [RTL](../../src/ecg_mac.sv) |
| [F.15 · Luas sel dan daya](../images/t10_01_synthesis_power.png) | [Yosys](../../librelane/signoff_sky130a/yosys_stat.rpt) dan [estimasi nominal 50 MHz](../../librelane/closure/sky130A/power_typical.rpt) |
| [F.16 · Sembilan kondisi Sky130a](../images/t10_02_sta.png) dan [F.17 · jalur nominal](../images/t10_04_path.png) | [STA 50 MHz](../../librelane/closure/sky130A/sta_postpnr_summary.rpt) dan [pemeriksaan kondisi lambat](../../librelane/closure/sky130A/checks_slow.rpt) |
| [F.18 · Tiga kondisi IHP SG13G2](../images/t13_01_ihp.png) | [STA 50 MHz](../../librelane/closure/ihp-sg13g2/sta_postpnr_summary.rpt) dan [estimasi daya nominal](../../librelane/closure/ihp-sg13g2/power_typical.rpt) |
| [F.19 · DRC, LVS, XOR dan fanout](../images/t10_03_signoff.png) | [Ringkasan penutupan 50 MHz](../../librelane/closure/README.md) dan [rekaman verifikasi](../../librelane/closure/verification.txt) |
| [Detail Sky130a](../images/sky130a_detail.png) dan [IHP SG13G2](../images/asic_klayout_gdsii_ihp_sg13g2.png) | [Peta berkas dan batas verifikasi](../../librelane/README.md) |

Sky130a menjalankan 78 dari 80 tahap, IHP 77 dari 80. Pada revisi 50 MHz (`sky_50mhz_v3` dan `ihp_50mhz_v2`), seluruh 9 kondisi Sky130a dan 3 kondisi IHP memenuhi batas setup, hold, slew, kapasitansi, dan fanout (0 pelanggaran), lulus DRC/LVS/antena/XOR, serta lolos simulasi fungsional netlist pasca-perutean 289/289 tanpa anotasi SDF.
