# Bukti visual pengujian

Gambar di bawah merangkum keluaran yang bisa diperiksa di repositori. Grafik sinyal dibaca dari VCD. Cuplikan teks menampilkan baris terpilih dari berkas sumber, dengan kolom dan spasi yang disesuaikan agar muat di laporan. Tabel pewaktuan memakai satu baris per kondisi. Angka pelanggaran dari kondisi yang berbeda tidak dijumlahkan.

## Model dan verifikasi RTL

- [Contoh masukan dua kelas](../images/golden_example_beats.png), [kurva pelatihan](../images/golden_training_curve.png) dan [matriks DS2](../images/golden_confusion_int8_ds2.png) dapat dicocokkan dengan [metrik model](../../tb/golden/out/metrics.json) dan [pelatihan ulang](training.txt).
- [Regresi Icarus dan Verilator](../images/t07_07_regression.png) dan [uji negatif](../images/t07_08_controls.png) bersumber dari [regression.txt](regression.txt). Status REJECT berarti pengujian berhasil mendeteksi kesalahan yang sengaja dimasukkan.
- [Uji seluruh DS2](../images/t07_09_ds2.png) merujuk pada [ds2_rtl.txt](ds2_rtl.txt). Kecocokan RTL dengan NumPy pada 49.696 detak menguji implementasi. Akurasi terhadap anotasi sebesar 86,37%.

Jalankan `python3 tb/verify.py --waves /tmp/apsisdig-waves` dari akar proyek. Buka [rekaman inti](../../tb/tb_ecg_cnn_core.vcd) atau hasil baru dengan penampil VCD. Baca kedua skor sebagai bilangan bertanda 32 bit. Indeks vektor dimulai dari nol. Garis vertikal jingga menandai waktu pada tabel. Perekaman dinonaktifkan di antara kelompok pengujian untuk membatasi ukuran berkas.

| Panel | Waktu (ns) | Sinyal yang diperiksa |
|---|---:|---|
| [A · Normal](../images/t07_01_normal.png) | 2.191.690 | Vektor 171, rekaman 117. Skor Normal 4.276 dan Aritmia −4.849, kelas 0. |
| [B · Aritmia](../images/t07_02_arrhythmia.png) | 2.930.890 | Vektor 229, rekaman 221. Skor Normal −11.490 dan Aritmia 7.208, kelas 1. |
| [C · Mulai ulang](../images/t07_03_restart.png) | 12.870 | Perintah baru memindahkan pengendali dari DONE ke LOAD. |
| [D · Perintah saat sibuk](../images/t07_04_busy.png) | 15.550 | Pengendali tetap di CONV_POOL. Pencacah terus bertambah. |
| [E · Jeda masukan](../images/t07_05_stall.png) | 25.630 | Tidak ada sampel yang diterima pada tepi ini. Sembilan siklus jeda membuat totalnya 637 siklus. |
| [F · Reset asinkron](../images/t07_06_reset.png) | 3.685.540 | Pengendali kembali ke IDLE dan menerima perintah pada 3.685.630 ns. |

## FPGA

[Cuplikan simulasi dan Fmax](../images/t09_01_demo.png) menggunakan `printf '0\n15\n16\n17\n99\n' | bash fpga/sim/demo.sh` serta [laporan TimeQuest](../../fpga/reports/de1_soc_ecg.sta.rpt). Tampilan 0274 dalam heksadesimal setara dengan 628 siklus. Bukti fisik tersendiri tersedia untuk [Normal](../images/fpga_de1soc_normal.jpg) dan [Aritmia](../images/fpga_de1soc_arrhythmia.jpg). [Ringkasan Quartus](../images/fpga_quartus_summary.png) menyembunyikan bilah judul yang memuat lokasi direktori.

## Implementasi fisik

| Cuplikan | Sumber |
|---|---|
| [Konfigurasi 50 MHz](../images/t04_01_config.png) dan [aritmetika MAC](../images/t05_01_mac.png) | [Konfigurasi](../../librelane/config.json), [SDC](../../librelane/constraints.sdc) dan [RTL](../../src/ecg_mac.sv) |
| [Luas sel dan daya](../images/t10_01_synthesis_power.png) | [Yosys](../../librelane/signoff_sky130a/yosys_stat.rpt) dan [estimasi nominal](../../librelane/signoff_sky130a/power_nom_tt.rpt) |
| [Sembilan kondisi Sky130a](../images/t10_02_sta.png) dan [jalur nominal](../images/t10_04_path.png) | [STA](../../librelane/signoff_sky130a/sta_postpnr_summary.rpt), [jalur register](../../librelane/signoff_sky130a/sta_nom_tt_top5.rpt) dan [batas kelistrikan](../../librelane/signoff_sky130a/checks_nom.rpt) |
| [Tiga kondisi IHP SG13G2](../images/t13_01_ihp.png) | [STA](../../librelane/signoff_ihp_sg13g2/sta_postpnr_summary.rpt) dan [batas kelistrikan](../../librelane/signoff_ihp_sg13g2/checks_nom.rpt) |
| [DRC, LVS, XOR dan fanout](../images/t10_03_signoff.png) | Berkas `metrics.json` dan `netgen_lvs.rpt` di [Sky130a](../../librelane/signoff_sky130a/) dan [IHP](../../librelane/signoff_ihp_sg13g2/) |
| [Detail Sky130a](../images/sky130a_detail.png) dan [IHP SG13G2](../images/asic_klayout_gdsii_ihp_sg13g2.png) | [Peta berkas dan batas verifikasi](../../librelane/README.md) |

Sky130a menjalankan 78 dari 80 tahap, IHP 77 dari 80. DRC dan LVS lulus pada keduanya. Tiga kondisi lambat Sky130a gagal memenuhi setup dan slew. Pelanggaran fanout per kondisi masih berjumlah 400 pada Sky130a dan 521 pada IHP.
