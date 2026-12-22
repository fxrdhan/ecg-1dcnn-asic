# Indeks penyerahan APSISDIG

**Akselerator 1D-CNN INT8 untuk klasifikasi detak jantung dari sinyal EKG**
Tema 08 · Aplikasi Sistem Digital · S1 Teknik Komputer · Universitas Telkom

## Laporan, presentasi, dan demo

Arsip `APSISDIG-Siap-Kumpul.zip` memuat salinan final yang dapat dibuka tanpa koneksi. Tautan master di bawah mengikuti perubahan dokumen setelah ekspor. Gunakan PDF di arsip sebagai acuan penilaian.

| Berkas di dalam arsip | Isi | Sumber |
|---|---|---|
| `docs/Laporan-APSISDIG.pdf` | 130 halaman. Bab I–VII pada hlm. 11–54, daftar pustaka pada hlm. 55 dan lampiran pada hlm. 56–130. Lampiran F berisi 21 gambar pada hlm. 121–130. | [Google Docs](https://docs.google.com/document/d/1vpX1ymqf0efkonEVKApLWnMwP-ekSHtY8SGBUZSfCTI/edit?tab=t.0) |
| `docs/Slide-APSISDIG.pdf` | 14 slide utama untuk 14 menit termasuk demo dan 10 slide cadangan A1–A10 untuk tanya jawab | [Google Slides](https://docs.google.com/presentation/d/1Zo-T_9ZlMG2FJzepob8oXaZ7cLwUAEZvT7X6-gWyAmU/edit) dan [catatan pemateri](slide_outline.md) |
| `fpga/Demo-DE1-SoC.mp4` | Rekaman cadangan dalam H.264 | [Video papan](https://drive.google.com/file/d/1JAcKSCy6k9pi_OWTX4WOh_tJd5i2KiVL/view) |

Berkas `REVISION.txt` dalam arsip mencatat commit sumber. `SHA256SUMS.txt` memuat checksum seluruh berkas lain. Repositori menyimpan kode, hasil uji, gambar, bitstream dan laporan terpilih. PDF, video dan direktori keluaran lengkap `final/` disertakan di arsip.

## Peta bukti

[Galeri bukti](evidence/README.md) menghubungkan setiap cuplikan dengan rekaman sinyal atau laporan asalnya. [Empat cuplikan video papan](../fpga/board_test.md#frames-from-the-recorded-demo) memperlihatkan tampilan awal, dua kelas, dan penghapusan hasil saat indeks diubah.

[Catatan proyek di Notion](https://harmless-port-162.notion.site/APSISDIG-Akselerator-1D-CNN-INT8-EKG-FPGA-ASIC-42ef9660f77681249179c028b90f8f2c) memuat [literatur dan sumber persamaan](https://harmless-port-162.notion.site/42ef9660f776816bbcb8cb4bee112c06) serta [panduan demonstrasi](https://harmless-port-162.notion.site/42ef9660f77681648a14e0c7a6221f44). Seluruh hasil utama juga dapat diperiksa dari paket luring.

| Bagian | Berkas dan pemeriksaan |
|---|---|
| Arsitektur dan kendali | [Enam sumber RTL](../src/), [kontrak 12 port](spec.md), [FSM](images/fig_4_2_fsm_state_diagram.png), [jalur MAC](images/slide_datapath.png) |
| Model | [Hasil DS2](../tb/golden/out/metrics.json), [pelatihan ulang dan perbandingan skor pada 49.696 detak](evidence/training.txt), [referensi](references.bib) |
| Simulasi | [Regresi normal dan negatif](evidence/regression.txt), [VCD unit](../tb/datapath_unit.vcd), [VCD integrasi](../tb/tb_ecg_cnn_core.vcd), [reset dan pemulihan](images/fig_6_1_surfer_waveform.png) |
| FPGA | [Program papan](../fpga/output_files/de1_soc_ecg.sof), [pin](../fpga/de1_soc_ecg.qsf), [pewaktuan](../fpga/de1_soc_ecg.sdc), [Quartus](../fpga/reports/), [catatan pengujian](../fpga/board_test.md) |
| ASIC | [Konfigurasi](../librelane/config.json), [SDC](../librelane/constraints.sdc), [Sky130a](../librelane/signoff_sky130a/), [IHP](../librelane/signoff_ihp_sg13g2/), [peta log](../librelane/README.md) |
| Analisis | [Perbandingan FPGA dan ASIC](log_analysis.md), [detail GDSII](images/sky130a_detail.png), [jalur lambat IHP](../librelane/signoff_ihp_sg13g2/sta_nom_slow_top1.rpt) |
| Tugas terpisah | [Tiga modul Verilog-2001](../tugas/README.md) dengan pengujian dan metrik masing-masing |

## Reproduksi dan batas hasil

Jalankan perintah berikut dari akar proyek setelah memasang [perangkat simulasi](../README.md#reproduce-the-verification).

```bash
python3 tb/verify.py
bash fpga/sim/demo.sh
```

Masukkan `0` dan `15` untuk mengamati kelas Normal dan Aritmia, `16` untuk melihat `0274` (628 siklus), `17` untuk reset, dan `99` untuk keluar. Simulasi memakai inti dan wrapper asli, model PLL, serta waktu debounce yang dipersingkat. [Langkah pengujian papan](../fpga/README.md#programming) menjelaskan pemrograman dan kendali fisik.

Kecocokan 289/289 menyatakan kesamaan dua skor dan kelas RTL dengan acuan INT8. Pada DS2, akurasi INT8 sebesar 86,37% masih di bawah target 90% dan sensitivitasnya 54,10%. Uji papan menggunakan 16 detak pilihan. Waktu 12,56 µs berlaku untuk inti pada 50 MHz dengan data siap tanpa jeda.

### Verifikasi tambahan pada seluruh DS2

Subbab 6.5 melaporkan [pengujian Verilator pada seluruh DS2](evidence/ds2_rtl.txt) secara terpisah dari 289 kasus utama. Pada 49.696 detak, kelas dan kedua skor RTL cocok dengan acuan INT8. Setiap inferensi tanpa jeda membutuhkan 628 siklus. Matriks prediksi terhadap anotasi sama dengan Tabel 6.6. [Petunjuk reproduksi](../README.md#supplemental-full-ds2-check) menggunakan data MIT-BIH asli yang diperoleh terpisah.

## Hasil akhir LibreLane dalam arsip

- `librelane/runs/t10_sky130a_final/final/` memuat hasil Sky130a. Enam dari sembilan kondisi memenuhi setup dan hold. Tiga kondisi lambat gagal setup dan slew. Ada 400 pelanggaran fanout per kondisi.
- `librelane/runs/t13_ihp_sg13g2_v1/final/` memuat hasil IHP SG13G2. Ketiga kondisi memenuhi setup dan hold. Ada 521 pelanggaran fanout per kondisi.

Pada masing-masing run, bandingkan `final/metrics.json` dan `final/gds/ecg_cnn_core.gds` dengan salinan di folder `signoff_*`. Pemeriksaan DRC, LVS, antena dan XOR lulus pada kedua teknologi. Arsip tidak memuat direktori kerja sementara atau log mesin mentah.
