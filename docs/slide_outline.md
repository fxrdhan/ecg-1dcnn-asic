# Panduan presentasi dan demo

[Google Slides](https://docs.google.com/presentation/d/1Zo-T_9ZlMG2FJzepob8oXaZ7cLwUAEZvT7X6-gWyAmU/edit) memuat 14 slide. Alokasi 14 menit mencakup demonstrasi. Waktu tanya jawab terpisah.

| Slide | Mulai | Durasi | Pemateri | Pokok bahasan |
|---:|---:|---:|---|---|
| 1 | 00:00 | 00:20 | Mahesa | Pertanyaan pembuka |
| 2 | 00:20 | 00:40 | Mahesa | Satu inti untuk FPGA dan dua teknologi ASIC |
| 3 | 01:00 | 00:45 | Mahesa | Target inferensi pada segmen siap pakai |
| 4 | 01:45 | 01:30 | Dio | Akurasi INT8 mencapai 86,37% dari target 90% |
| 5 | 03:15 | 01:00 | Firdaus | Satu MAC menghitung konvolusi dan skor kelas |
| 6 | 04:15 | 01:00 | Dio | Enam state mengatur 628 siklus tanpa jeda |
| 7 | 05:15 | 01:00 | Dio | Kelas dan kedua skor cocok pada 289 vektor |
| 8 | 06:15 | 00:45 | Mahesa | Wrapper DE1-SoC mengirim 32 sampel per detak |
| 9 | 07:00 | 00:45 | Mahesa | DE1-SoC memenuhi 50 MHz di empat kondisi |
| 10 | 07:45 | 01:00 | Firdaus | Optimasi Sky130a menurunkan daya maksimum |
| 11 | 08:45 | 01:00 | Firdaus | Sky130a memenuhi setup dan hold di 6 dari 9 kondisi |
| 12 | 09:45 | 01:00 | Firdaus | Hasil pada target 50 MHz |
| 13 | 10:45 | 02:30 | Mahesa dan Firdaus | Demo langsung dan pembacaan hasil fisik |
| 14 | 13:15 | 00:45 | Firdaus | Hasil utama dan batas rancangan |

## Sebelum memulai

- Muat [bitstream DE1-SoC](../fpga/output_files/de1_soc_ecg.sof) dan ikuti [langkah pengujian](../fpga/board_test.md). Untuk simulasi interaktif, jalankan `bash fpga/sim/demo.sh` dari akar repo.
- Buka [GDSII Sky130a](../librelane/signoff_sky130a/ecg_cnn_core.gds) di KLayout, [detail sel](images/sky130a_detail.png), [ringkasan STA](../librelane/signoff_sky130a/sta_postpnr_summary.rpt), [batas fanout Sky130a](../librelane/signoff_sky130a/checks_nom.rpt) dan [batas fanout IHP](../librelane/signoff_ihp_sg13g2/checks_nom.rpt).
- Siapkan video cadangan lokal dari paket penyerahan dan [hasil verifikasi](evidence/regression.txt). Tekan KEY1 hanya setelah pilihan detak stabil.

## Catatan pemateri

### 1. Pertanyaan pembuka

**Mahesa · 20 detik**

Bisakah satu inti yang sama memproses segmen EKG pada FPGA dan dua teknologi ASIC? Kami menguji DE1-SoC, Sky130a sebagai target utama dan IHP SG13G2 sebagai pembanding. Kami membedakan kinerja model dari kesesuaian hasil perangkat keras.

### 2. Satu inti untuk FPGA dan dua teknologi ASIC

**Mahesa · 40 detik**

Kami memakai EKG satu kanal dari MIT-BIH. Anotasi tersedia per detak sehingga kami dapat menilai model terhadap label acuan. Lima baris di kanan sesuai Tabel 1.1. Pilihan satu MAC dan penyimpanan fitur dalam register adalah keputusan tim. Komponen khusus papan berada di luar inti agar sumber RTL yang sama dapat digunakan kembali.

### 3. Target inferensi pada segmen siap pakai

**Mahesa · 45 detik**

Satu segmen berisi 32 sampel INT8 yang sudah siap. Beban akuisisi, pencarian puncak R, penyaringan dan normalisasi belum termasuk. Pada 200 detak per menit, interval 300 ms setara dengan sekitar 23.885 kali anggaran inti 12,56 mikrodetik. Target FR-05 menggabungkan akurasi model 90% dan kesesuaian RTL dengan acuan INT8 pada semua vektor.

### 4. Akurasi INT8 mencapai 86,37% dari target 90%

**Dio · 90 detik**

Sinyal MLII 360 Hz difilter lalu didesimasi ke 90 Hz. Ambil 12 sampel sebelum indeks anotasi yang dibulatkan, satu di indeks, dan 19 sesudahnya. Pembagian mengikuti de Chazal dkk. (2004), DOI 10.1109/TBME.2004.827359. Rekaman 201 dan 202 berasal dari satu orang. Jika 202 dikeluarkan dari DS2, akurasi menjadi 85,87% dan sensitivitas 54,36% pada 47.560 detak.

Akurasi FP32 86,27%. Strategi selalu Normal mencapai 89,04% tetapi sensitivitasnya nol. INT8 mendeteksi 2.946 aritmia dengan 4.274 alarm salah. Recall S pada FP32 pun hanya 6,48%. Paket RTL berisi parameter arsitektur, bobot, bias dan konstanta skala. Berkas uji berada di tb/vectors. ROM berasal dari demo16.csv dan pasangannya demo16_info.csv.

### 5. Satu MAC menghitung konvolusi dan skor kelas

**Firdaus · 60 detik**

Ikuti lintasan dari buffer masukan ke MAC, penskalaan, lalu pooling. Satu MAC melayani empat filter dengan lima tap. Faktor skala riil 0,005701464 didekati 47.827 dibagi dua pangkat 23. Setelah pembulatan dan ReLU, nilai terbatas pada 0 sampai 127. Penyimpanan fitur turun dari 896 ke 128 bit. Tambahan 8 bit dipakai untuk maksimum berjalan. Lapisan akhir memakai kembali MAC dan membandingkan dua skor INT32.

### 6. Enam state mengatur 628 siklus tanpa jeda

**Dio · 60 detik**

Sinyal ready, busy, dan done ditentukan oleh state. LOAD hanya menerima data saat valid. Start saat busy diabaikan, sedangkan DONE dapat langsung kembali ke LOAD. Setelah MAC terakhir, satu siklus menyelesaikan pooling dan satu siklus terakhir FC menyimpan skor. Hitungan 628 mencakup tepi start. Selang antartepi adalah 627 periode atau 12,54 mikrodetik. Uji 64.907 dan 64.908 jeda menunjukkan nilai 65.535 lalu nol tanpa perubahan skor.

### 7. Kelas dan kedua skor cocok pada 289 vektor

**Dio · 60 detik**

Icarus 13.0 dan Verilator 5.054 meluluskan 755 pemeriksaan unit dan 289 vektor integrasi. Tujuh kasus batas, 12 sintetis, 150 acak, dan 120 MIT-BIH menghasilkan 77 prediksi Normal dan 212 Aritmia. Dari 120 detak beranotasi, 31 kesalahan model ikut direproduksi. Verilator memantau 184.982 siklus dan Icarus 184.904 akibat jeda acak. Jejak menunjukkan enam state, 11 transisi normal, serta reset dan pemulihan. Lint nol peringatan hanya untuk inti. LibreLane mencatat 446 dan 106 pesan TIMESCALEMOD pada stub pustaka Sky130a dan IHP.

### 8. Wrapper DE1-SoC mengirim 32 sampel per detak

**Mahesa · 45 detik**

ROM berisi 16 detak × 32 sampel. Pengirim menyiapkan alamat satu siklus lebih awal. Setelah debounce, KEY[0] mereset PLL. Setelah dilepas, tunggu PLL terkunci dan pelepasan reset inti melewati dua register. SW[3:0] asinkron dan dikecualikan dari analisis waktu. Stabilkan sebelum KEY[1] dan pertahankan sampai selesai. Perubahan pilihan menyembunyikan hasil yang lama pada mode kelas.

### 9. DE1-SoC memenuhi 50 MHz di empat kondisi

**Mahesa · 45 detik**

Pada Slow 85 °C, Fmax 60,96 MHz. Pada Slow 0 °C hasilnya 60,61 MHz. Jalur dari tap_q[2] ke fmap_mem[10][6] memiliki tunda 16,203 ns, termasuk interkoneksi 7,930 ns. Foto memperlihatkan dua keluaran papan. Enam belas detak dari 14 rekaman dipilih karena telah diklasifikasikan benar. Angka ini membuktikan integrasi demo. Akurasi tetap mengacu pada DS2.

### 10. Optimasi Sky130a menurunkan daya maksimum

**Firdaus · 60 detik**

Pada Sky130a, 78 dari 80 tahap dijalankan. RepairDesignPostGRT dan EQY tidak dijalankan. Dua perubahan diterapkan bersama, yaitu strategi DELAY 4 dan optimasi pewaktuan. Riwayat memperlihatkan daya maksimum 21,57 ke 5,34 mW, turun 75,2%. Luas die naik dari 0,119 ke 0,159 mm². Daya tipikal akhir 4,536236 mW dibahas terpisah. Riwayat ini tidak mengisolasi aktivitas glitch. Porsi 21,84% dihitung dari luas sel sekuensial.

### 11. Sky130a memenuhi setup dan hold di 6 dari 9 kondisi

**Firdaus · 60 detik**

Periksa tiga kondisi lambat pada 100 °C dan 1,60 V. Pada max_ss, TNS setup −207,541 ns, 140 pelanggaran setup dan 2.149 slew. Fanout 400 per kondisi. Pada kondisi tipikal, tunda CLK ke D 10,951 ns mencakup sekitar 0,562 ns CLK ke Q dan 10,390 ns Q ke D. Slack +8,548 ns setara 87,32 MHz. Daya tipikal dikali 12,56 mikrodetik memberi 56,98 nJ. Daya saat menunggu belum diukur. Isolasi operand tetap membiarkan clock berjalan.

### 12. Hasil pada target 50 MHz

**Firdaus · 60 detik**

Setup dan hold memenuhi 50 MHz pada empat kondisi FPGA, enam dari sembilan Sky130a, dan tiga IHP. Nilai Fmax pada kondisi tipikal dan lambat tidak langsung sebanding. Pada IHP, 77 dari 80 tahap dijalankan. RepairDesignPostGRT, EQY, dan ResizerTimingPostGRT tidak dijalankan. Pada kondisi cepat, 464 pelanggaran hold sebelum penempatan dan perutean hilang setelahnya. Jalur lambat dari tap_q[1] ke fmap_mem[5] mencapai +2,8351 ns. IHP mencatat 521 pelanggaran fanout per kondisi dengan batas efektif 8 pada laporan tipikal. Luas die Sky130a 0,159 mm² dan IHP 0,238 mm².

### 13. Demo langsung dan pembacaan hasil fisik

**Mahesa dan Firdaus · 150 detik**

Mahesa, 75 detik. Gunakan papan dengan berkas SOF yang disertakan. Jika memakai simulasi langsung, jalankan bash fpga/sim/demo.sh dari akar repo. Masukkan 0, 15, 16, 17, lalu 99. Tunjukkan nor, Arr, 0274 dan reset. Simulasi menjalankan wrapper dan inti RTL, dengan model PLL dan debounce lebih singkat. Rekaman MP4 adalah cadangan.

Firdaus, 75 detik. Buka librelane/signoff_sky130a/ecg_cnn_core.gds dan perbesar sel serta jaringan catu. Tunjukkan manufacturability.rpt, metrics.json, sta_postpnr_summary.rpt dan checks_nom.rpt. Bandingkan dengan signoff_ihp_sg13g2. Jelaskan mengapa DRC dan LVS bisa lulus saat setup, slew atau fanout melampaui batas.

### 14. Hasil utama dan batas rancangan

**Firdaus · 45 detik**

Inti yang sama bekerja pada tiga implementasi. Target akurasi belum tercapai. Prioritas model adalah sensitivitas kelompok S. Prioritas fisik adalah setup dan slew Sky130a serta fanout kedua teknologi. Pipeline dan penyangga tambahan masih perlu diuji.

Jika ditanya tentang 289/289, bandingkan acuan INT8 dengan anotasi. Jika ditanya tentang baterai, jelaskan bahwa energi aktif adalah estimasi tanpa pengukuran idle. ROM memuat 16 detak × 32 sampel. Validasi klinis dan sensor kontinu berada di luar cakupan.
