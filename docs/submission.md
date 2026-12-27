# Indeks penyerahan APSISDIG

**Akselerator 1D-CNN INT8 untuk klasifikasi detak jantung dari sinyal EKG**
Tema 08 · Aplikasi Sistem Digital · S1 Teknik Komputer · Universitas Telkom

## Laporan, presentasi, dan demo

Arsip `APSISDIG-Siap-Kumpul.zip` memuat salinan final yang dapat dibuka tanpa koneksi. Tautan master di bawah mengikuti perubahan dokumen setelah ekspor. Gunakan PDF di arsip sebagai acuan penilaian.

| Berkas di dalam arsip | Isi | Sumber |
|---|---|---|
| `docs/Laporan-APSISDIG.pdf` | 118 halaman. Bab I–VII mencakup 40 halaman (hlm. 11–50), diikuti daftar pustaka pada hlm. 51 dan lampiran pada hlm. 52–118. Lampiran B memuat `closure.json` pada hlm. 75–76 dan Lampiran F berisi 21 gambar pada hlm. 109–118. | [Google Docs](https://docs.google.com/document/d/1uty-0-mS7tEc9WoGeL1TYBriQDCnAuWZUVodMrvVS8M/edit?tab=t.0) |
| `docs/Slide-APSISDIG.pdf` | 14 slide utama untuk presentasi termasuk video demo dan 11 slide cadangan pada slide 15–25 untuk tanya jawab | [Google Slides](https://docs.google.com/presentation/d/1bpnGuKjPkrBaUMr4p_F2pF7cJDP-qxuwHCLTJeh4dDk/edit) dan [catatan pemateri](slide_outline.md) |
| `fpga/Demo-DE1-SoC.mp4` | Demo 30 detik dengan teks penjelas, tanpa audio (H.264, 1080p) | [Video papan](https://drive.google.com/file/d/1x7ADrsTjnx8iPdVh_0Jkz-y0_eml9Ebf/view) |

Repositori ini menyimpan seluruh kode sumber, hasil uji, gambar laporan, bitstream FPGA, serta laporan terpilih FPGA dan ASIC. Dokumen Laporan PDF, Slide Presentasi PDF, dan rekaman video demo dapat diakses melalui tautan di tabel atas maupun salinan luring pada paket pengumpulan. Catatan pembicara tersimpan di master Google Slides dan [naskah presentasi](slide_outline.md).

## Peta bukti

[Galeri bukti](evidence/README.md) menghubungkan setiap cuplikan dengan rekaman sinyal atau laporan asalnya. [Empat cuplikan video papan](../fpga/board_test.md#cuplikan-bingkai-dari-video-demo) memperlihatkan tampilan awal, dua kelas, dan penghapusan hasil saat indeks diubah.

[Catatan proyek di Notion](https://harmless-port-162.notion.site/APSISDIG-Akselerator-1D-CNN-INT8-EKG-FPGA-ASIC-42ef9660f77681249179c028b90f8f2c) memuat [literatur dan sumber persamaan](https://harmless-port-162.notion.site/42ef9660f776816bbcb8cb4bee112c06) serta [panduan demonstrasi](https://harmless-port-162.notion.site/42ef9660f77681648a14e0c7a6221f44). Seluruh hasil utama juga dapat diperiksa dari paket luring.

| Bagian | Berkas dan pemeriksaan |
|---|---|
| Arsitektur dan kendali | [Enam sumber RTL](../src/), [kontrak 12 port](spec.md), [FSM](images/fig_4_2_fsm_state_diagram.png), [jalur MAC](images/slide_datapath.png) |
| Model | [Hasil DS2](../tb/golden/out/metrics.json), [pelatihan ulang dan perbandingan skor pada 49.696 detak](evidence/training.txt), [referensi](references.bib) |
| Simulasi | [Regresi normal dan negatif](evidence/regression.txt), [VCD unit](../tb/datapath_unit.vcd), [VCD integrasi](../tb/tb_ecg_cnn_core.vcd), [reset dan pemulihan](images/fig_6_1_surfer_waveform.png) |
| FPGA | [Program papan](../fpga/output_files/de1_soc_ecg.sof), [pin](../fpga/de1_soc_ecg.qsf), [pewaktuan](../fpga/de1_soc_ecg.sdc), [Quartus](../fpga/reports/), [catatan pengujian](../fpga/board_test.md) |
| ASIC | [Konfigurasi](../librelane/config.json), [profil 50 MHz](../librelane/closure.json), [SDC](../librelane/constraints.sdc), [penutupan 50 MHz](../librelane/closure/README.md), [Sky130a awal](../librelane/signoff_sky130a/), [IHP awal](../librelane/signoff_ihp_sg13g2/), [peta log](../librelane/README.md) |
| Analisis | [Ringkasan 50 MHz](../librelane/closure/README.md), [perbandingan awal FPGA dan ASIC](log_analysis.md), [detail GDSII](images/sky130a_detail.png), [verifikasi netlist](../librelane/closure/verification.txt) |
| Tugas terpisah | [Tiga modul Verilog-2001](../tugas/README.md) dengan pengujian dan metrik masing-masing |

## Reproduksi dan batas hasil

Jalankan perintah berikut dari akar proyek setelah memasang [perangkat simulasi](../README.md#reproduksi-verifikasi).

```bash
python3 tb/verify.py
bash fpga/sim/demo.sh
```

Masukkan `0` dan `15` untuk mengamati kelas Normal dan Aritmia, `16` untuk melihat `0274` (628 siklus), `17` untuk reset, dan `99` untuk keluar. Simulasi memakai inti dan wrapper asli, model PLL, serta waktu debounce yang dipersingkat. [Langkah pengujian papan](../fpga/README.md#pemrograman-papan) menjelaskan pemrograman dan kendali fisik.

Kecocokan 289/289 menyatakan kesamaan dua skor dan kelas RTL dengan acuan INT8. Pada DS2, akurasi INT8 sebesar 86,37% masih di bawah target 90% dan sensitivitasnya 54,10%. Uji papan menggunakan 16 detak pilihan. Waktu 12,56 µs berlaku untuk inti pada 50 MHz dengan data siap tanpa jeda.

### Verifikasi tambahan pada seluruh DS2

Subbab 6.5 melaporkan [pengujian Verilator pada seluruh DS2](evidence/ds2_rtl.txt) secara terpisah dari 289 kasus utama. Pada 49.696 detak, kelas dan kedua skor RTL cocok dengan acuan INT8. Setiap inferensi tanpa jeda membutuhkan 628 siklus. Matriks prediksi terhadap anotasi sama dengan Tabel 6.6. [Petunjuk reproduksi](../README.md#pengujian-tambahan-pada-seluruh-ds2) menggunakan data MIT-BIH asli yang diperoleh terpisah.

## Hasil akhir LibreLane dalam arsip

- `librelane/runs/sky_50mhz_v3/final/` memuat hasil revisi 50 MHz Sky130a. Seluruh sembilan kondisi memenuhi setup, hold, slew, kapasitansi, dan fanout (0 pelanggaran; worst setup +1,2955 ns, worst hold +0,1036 ns, daya tipikal 5,335744 mW).
- `librelane/runs/ihp_50mhz_v2/final/` memuat hasil revisi 50 MHz IHP SG13G2. Ketiga kondisi memenuhi setup, hold, slew, kapasitansi, dan fanout (0 pelanggaran; worst setup +3,6265 ns, worst hold +0,1368 ns, daya tipikal 7,053290 mW).

Pada masing-masing run, `final/metrics.json` cocok dengan salinan di `librelane/closure/`. Pemeriksaan DRC, LVS, antena, XOR, dan simulasi fungsional netlist pasca-perutean 289/289 tanpa anotasi SDF lulus pada kedua teknologi. Arsip tidak memuat direktori kerja sementara atau log mesin mentah.
