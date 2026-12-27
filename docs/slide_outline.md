# Panduan presentasi dan demo

Panduan ini mengikuti slide asli. Untuk presentasi setelah optimasi ASIC, gunakan [catatan revisi slide 10–14 dan A9–A10](slide_50mhz.md).

[Google Slides](https://docs.google.com/presentation/d/1Zo-T_9ZlMG2FJzepob8oXaZ7cLwUAEZvT7X6-gWyAmU/edit) memuat 14 slide utama dan 10 slide cadangan untuk tanya jawab. Alokasi 14 menit mencakup demonstrasi. Waktu tanya jawab terpisah.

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

Kami memakai EKG satu kanal dari MIT-BIH. Anotasi tersedia per detak sehingga kami dapat menilai model terhadap label acuan. Lima baris di kanan sesuai Tabel 1.1. Kami memilih menggunakan satu unit MAC dan menyimpan fitur dalam register. Komponen khusus papan berada di luar inti agar sumber RTL yang sama dapat digunakan kembali.

### 3. Target inferensi pada segmen siap pakai

**Mahesa · 45 detik**

Satu segmen berisi 32 sampel INT8 yang sudah siap. Beban akuisisi, pencarian puncak R, penyaringan dan normalisasi belum termasuk. Pada 200 detak per menit, interval 300 ms setara dengan sekitar 23.885 kali anggaran inti 12,56 mikrodetik. Target FR-05 menggabungkan akurasi model 90% dan kesesuaian RTL dengan acuan INT8 pada semua vektor.

### 4. Akurasi INT8 mencapai 86,37% dari target 90%

**Dio · 90 detik**

Sinyal MLII 360 Hz difilter lalu didesimasi ke 90 Hz. Ambil 12 sampel sebelum indeks anotasi yang dibulatkan, satu di indeks, dan 19 sesudahnya. Pembagian mengikuti de Chazal dkk. (2004), DOI 10.1109/TBME.2004.827359. Rekaman 201 dan 202 berasal dari satu orang. Jika 202 dikeluarkan dari DS2, akurasi menjadi 85,87% dan sensitivitas 54,36% pada 47.560 detak.

Akurasi FP32 86,27%. Strategi selalu Normal mencapai 89,04% tetapi sensitivitasnya nol. INT8 mendeteksi 2.946 aritmia dengan 4.274 alarm salah. Recall S pada FP32 pun hanya 6,48%. Paket RTL berisi parameter arsitektur, bobot, bias dan konstanta skala. Berkas uji berada di tb/vectors. ROM berasal dari demo16.csv dan pasangannya demo16_info.csv.

A7 memisahkan uji kesesuaian RTL dari akurasi DS2.

### 5. Satu MAC menghitung konvolusi dan skor kelas

**Firdaus · 60 detik**

Ikuti lintasan dari buffer masukan ke MAC, penskalaan, lalu pooling. Satu MAC melayani empat filter dengan lima tap. Faktor skala riil 0,005701464 didekati 47.827 dibagi dua pangkat 23. Setelah pembulatan dan ReLU, nilai terbatas pada 0 sampai 127. Penyimpanan fitur turun dari 896 ke 128 bit. Tambahan 8 bit dipakai untuk maksimum berjalan. Lapisan akhir memakai kembali MAC dan membandingkan dua skor INT32.

### 6. Enam state mengatur 628 siklus tanpa jeda

**Dio · 60 detik**

Sinyal ready, busy, dan done ditentukan oleh state. LOAD hanya menerima data saat valid. Start saat busy diabaikan, sedangkan DONE dapat langsung kembali ke LOAD. Setelah MAC terakhir, satu siklus menyelesaikan pooling dan satu siklus terakhir FC menyimpan skor. Hitungan 628 mencakup tepi start. Selang antartepi adalah 627 periode atau 12,54 mikrodetik. Uji 64.907 dan 64.908 jeda menunjukkan nilai 65.535 lalu nol tanpa perubahan skor.

### 7. Kelas dan kedua skor cocok pada 289 vektor

**Dio · 60 detik**

Icarus 13.0 dan Verilator 5.054 meluluskan 755 pemeriksaan unit dan 289 vektor integrasi. Tujuh kasus batas, 12 sintetis, 150 acak, dan 120 MIT-BIH menghasilkan 77 prediksi Normal dan 212 Aritmia. Dari 120 detak beranotasi, 31 kesalahan model ikut direproduksi. Verilator memantau 184.982 siklus dan Icarus 184.904 akibat jeda acak. Jejak menunjukkan enam state, 11 transisi normal, serta reset dan pemulihan. Lint nol peringatan hanya untuk inti. LibreLane mencatat 446 dan 106 pesan TIMESCALEMOD pada stub pustaka Sky130a dan IHP.

Buka A1–A2 untuk kedua kelas. A3–A6 menunjukkan mulai ulang, perintah saat sibuk, jeda masukan dan reset.

### 8. Wrapper DE1-SoC mengirim 32 sampel per detak

**Mahesa · 45 detik**

ROM berisi 16 detak × 32 sampel. Pengirim menyiapkan alamat satu siklus lebih awal. Setelah debounce, KEY[0] mereset PLL. Setelah dilepas, tunggu PLL terkunci dan pelepasan reset inti melewati dua register. SW[3:0] asinkron dan dikecualikan dari analisis waktu. Stabilkan sebelum KEY[1] dan pertahankan sampai selesai. Perubahan pilihan menyembunyikan hasil yang lama pada mode kelas.

### 9. DE1-SoC memenuhi 50 MHz di empat kondisi

**Mahesa · 45 detik**

Pada Slow 85 °C, Fmax 60,96 MHz. Pada Slow 0 °C hasilnya 60,61 MHz. Jalur dari tap_q[2] ke fmap_mem[10][6] memiliki tunda 16,203 ns, termasuk interkoneksi 7,930 ns. Foto memperlihatkan dua keluaran papan. Enam belas detak dari 14 rekaman dipilih karena telah diklasifikasikan benar. Angka ini membuktikan integrasi demo. Akurasi tetap mengacu pada DS2.

A8 menampilkan urutan keluaran simulasi. Dua nilai Fmax dibahas di Subbab 6.2. Gambar 6.2(b) memperlihatkan hasil pada 85 °C.

### 10. Optimasi Sky130a menurunkan daya maksimum

**Firdaus · 60 detik**

Pada Sky130a, 78 dari 80 tahap dijalankan. RepairDesignPostGRT dan EQY tidak dijalankan. Dua perubahan diterapkan bersama, yaitu strategi DELAY 4 dan optimasi pewaktuan. Riwayat memperlihatkan daya maksimum 21,57 ke 5,34 mW, turun 75,2%. Luas die naik dari 0,119 ke 0,159 mm². Daya tipikal akhir 4,536236 mW dibahas terpisah. Riwayat ini tidak mengisolasi aktivitas glitch. Porsi 21,84% dihitung dari luas sel sekuensial.

### 11. Sky130a memenuhi setup dan hold di 6 dari 9 kondisi

**Firdaus · 60 detik**

Periksa tiga kondisi lambat pada 100 °C dan 1,60 V. Pada max_ss, TNS setup −207,541 ns, 140 pelanggaran setup dan 2.149 slew. Fanout 400 per kondisi. Pada kondisi tipikal, tunda CLK ke D 10,951 ns mencakup sekitar 0,562 ns CLK ke Q dan 10,390 ns Q ke D. Slack +8,548 ns setara 87,32 MHz. Daya tipikal dikali 12,56 mikrodetik memberi 56,98 nJ. Daya saat menunggu belum diukur. Isolasi operand tetap membiarkan clock berjalan.

A9 merinci sembilan kondisi Sky130a.

### 12. Hasil pada target 50 MHz

**Firdaus · 60 detik**

Setup dan hold memenuhi 50 MHz pada empat kondisi FPGA, enam dari sembilan Sky130a, dan tiga IHP. Nilai Fmax pada kondisi tipikal dan lambat tidak langsung sebanding. Pada IHP, 77 dari 80 tahap dijalankan. RepairDesignPostGRT, EQY, dan ResizerTimingPostGRT tidak dijalankan. Pada kondisi cepat, 464 pelanggaran hold sebelum penempatan dan perutean hilang setelahnya. Jalur lambat dari tap_q[1] ke fmap_mem[5] mencapai +2,8351 ns. IHP mencatat 521 pelanggaran fanout per kondisi dengan batas efektif 8 pada laporan tipikal. Luas die Sky130a 0,159 mm² dan IHP 0,238 mm².

A10 merinci tiga kondisi IHP dan contoh pelanggaran fanout.

### 13. Demo langsung dan pembacaan hasil fisik

**Mahesa dan Firdaus · 150 detik**

Mahesa, 75 detik. Gunakan papan dengan berkas SOF yang disertakan. Jika memakai simulasi langsung, jalankan bash fpga/sim/demo.sh dari akar repo. Masukkan 0, 15, 16, 17, lalu 99. Tunjukkan nor, Arr, 0274 dan reset. Simulasi menjalankan wrapper dan inti RTL, dengan model PLL dan debounce lebih singkat. Rekaman MP4 adalah cadangan.

Firdaus, 75 detik. Buka librelane/signoff_sky130a/ecg_cnn_core.gds dan perbesar sel serta jaringan catu. Tunjukkan manufacturability.rpt, metrics.json, sta_postpnr_summary.rpt dan checks_nom.rpt. Bandingkan dengan signoff_ihp_sg13g2. Jelaskan mengapa DRC dan LVS bisa lulus saat setup, slew atau fanout melampaui batas.

Buka A8 jika papan tidak tersedia. Jelaskan bahwa hasil penghitung di sana berasal dari simulasi.

### 14. Hasil utama dan batas rancangan

**Firdaus · 45 detik**

Inti yang sama bekerja pada tiga implementasi. Target akurasi belum tercapai. Prioritas model adalah sensitivitas kelompok S. Prioritas fisik adalah setup dan slew Sky130a serta fanout kedua teknologi. Pipeline dan penyangga tambahan masih perlu diuji.

Jika ditanya tentang 289/289, bandingkan acuan INT8 dengan anotasi. Jika ditanya tentang baterai, jelaskan bahwa energi aktif adalah estimasi tanpa pengukuran idle. ROM memuat 16 detak × 32 sampel. Validasi klinis dan sensor kontinu berada di luar cakupan.

Akhiri presentasi utama di sini. Gunakan A1–A10 hanya untuk menjawab pertanyaan.

## Slide cadangan untuk tanya jawab

A1–A10 terdapat pada halaman 15–24 PDF presentasi. Buka halaman yang sesuai dengan pertanyaan penguji. Seluruh cuplikan dapat ditelusuri lewat [galeri bukti](evidence/README.md) dan Lampiran F pada laporan.

### [A1. Keluaran Normal pada siklus ke-628](https://docs.google.com/presentation/d/1Zo-T_9ZlMG2FJzepob8oXaZ7cLwUAEZvT7X6-gWyAmU/edit#slide=id.aps_back_01)

**Dio · Tanya jawab · Gambar F.5**

Baca kursor merah di Surfer pada 2.191.690 ns. Ketika done aktif, pred_class bernilai 0. Vektor 171 berasal dari rekaman 117. Skor dibaca sebagai INT32 bertanda.

### [A2. Keluaran Aritmia pada siklus ke-628](https://docs.google.com/presentation/d/1Zo-T_9ZlMG2FJzepob8oXaZ7cLwUAEZvT7X6-gWyAmU/edit#slide=id.aps_back_02)

**Dio · Tanya jawab · Gambar F.6**

Vektor 229 berasal dari rekaman 221. Pada 2.930.890 ns, pred_class berubah menjadi 1 saat done aktif. Kedua kelas membutuhkan jumlah siklus yang sama tanpa jeda.

### [A3. Perintah baru setelah inferensi selesai](https://docs.google.com/presentation/d/1Zo-T_9ZlMG2FJzepob8oXaZ7cLwUAEZvT7X6-gWyAmU/edit#slide=id.aps_back_03)

**Dio · Tanya jawab · Gambar F.7**

Pada 12.870 ns, pengendali berpindah dari DONE (5) ke LOAD (1) setelah menerima start. Tunjukkan perubahan done, busy dan sample_ready, lalu lihat pencacah mulai lagi dari 1.

### [A4. Inti mengabaikan perintah saat sibuk](https://docs.google.com/presentation/d/1Zo-T_9ZlMG2FJzepob8oXaZ7cLwUAEZvT7X6-gWyAmU/edit#slide=id.aps_back_04)

**Dio · Tanya jawab · Gambar F.8**

Pada 15.550 ns, start aktif ketika busy bernilai satu. Pengendali tetap di CONV_POOL (2). Bandingkan dengan transisi pada A3.

### [A5. Sembilan siklus jeda memperpanjang inferensi](https://docs.google.com/presentation/d/1Zo-T_9ZlMG2FJzepob8oXaZ7cLwUAEZvT7X6-gWyAmU/edit#slide=id.aps_back_05)

**Dio · Tanya jawab · Gambar F.9**

Pada 25.630 ns, kursor merah menunjukkan sample_ready aktif dan sample_valid rendah. Nilai accepted tetap 2 saat pencacah siklus bertambah. Testbench mencatat sembilan siklus jeda pada vektor 2.

### [A6. Inferensi selesai setelah reset asinkron](https://docs.google.com/presentation/d/1Zo-T_9ZlMG2FJzepob8oXaZ7cLwUAEZvT7X6-gWyAmU/edit#slide=id.aps_back_06)

**Dio · Tanya jawab · Gambar F.10**

Lihat awal reset pada Gambar 6.1(b) di laporan. Inti menerima perintah baru pada 3.685.630 ns. Pada 3.698.170 ns, accepted bernilai 32, cycle_count mencapai 628, done aktif dan errors bernilai nol.

### [A7. Verifikasi RTL pada 49.696 detak DS2](https://docs.google.com/presentation/d/1Zo-T_9ZlMG2FJzepob8oXaZ7cLwUAEZvT7X6-gWyAmU/edit#slide=id.aps_back_07)

**Dio · Tanya jawab · Gambar F.4**

Verilator dan NumPy menghasilkan kelas serta dua skor INT32 yang identik untuk 49.696 detak dari 22 rekaman. Pada slide 4, pembandingnya adalah anotasi DS2. Sebanyak 2.499 detak Aritmia terlewat dan 4.274 detak Normal salah ditandai. Sensitivitasnya 54,10%.

### [A8. Simulasi tampilan penghitung DE1-SoC](https://docs.google.com/presentation/d/1Zo-T_9ZlMG2FJzepob8oXaZ7cLwUAEZvT7X6-gWyAmU/edit#slide=id.aps_back_08)

**Mahesa · Tanya jawab · Gambar F.13**

Jalankan bash fpga/sim/demo.sh. Masukkan 0, 15, 16, 17, lalu 99. Tunjukkan urutan nor, Arr, 0274 dan ---- pada simulasi. Foto papan ada di slide 9. Lihat hasil TimeQuest pada 85 °C di Gambar 6.2(b).

### [A9. Tiga kondisi lambat Sky130a gagal memenuhi setup](https://docs.google.com/presentation/d/1Zo-T_9ZlMG2FJzepob8oXaZ7cLwUAEZvT7X6-gWyAmU/edit#slide=id.aps_back_09)

**Firdaus · Tanya jawab · Gambar F.16**

Baca baris nom_ss, min_ss dan max_ss pada kolom Setup Worst Slack. Kondisi max_ss mencatat 140 pelanggaran setup dan 2.149 pelanggaran slew. Semua kondisi memenuhi hold. Sky130a menjalankan 78 dari 80 tahap.

### [A10. IHP memenuhi pewaktuan di tiga kondisi](https://docs.google.com/presentation/d/1Zo-T_9ZlMG2FJzepob8oXaZ7cLwUAEZvT7X6-gWyAmU/edit#slide=id.aps_back_10)

**Firdaus · Tanya jawab · Gambar F.18**

Kelonggaran setup terendah IHP adalah +2,8351 ns. Pin clkbuf_leaf_20_clk/X menggerakkan 31 beban dengan batas 8. DRC dan LVS lulus pada kedua teknologi. IHP menjalankan 77 dari 80 tahap.
