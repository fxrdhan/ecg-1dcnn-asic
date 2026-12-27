# Panduan presentasi dan naskah (25 slide, 3 blok berurutan Dio → Firdaus → Mahesa)

[Google Slides](https://docs.google.com/presentation/d/1bpnGuKjPkrBaUMr4p_F2pF7cJDP-qxuwHCLTJeh4dDk/edit) memuat **14 slide utama** (disusun 3 blok berurutan tanpa selang-seling: **Dio Slide 1–5 → Firdaus Slide 6–10 → Mahesa Slide 11–14**) dan **11 slide cadangan** (Slide 15–25) untuk tanya jawab. Naskah di bawah selaras 100% dengan catatan pembicara di Google Slides dan `Naskah-APSISDIG.pdf`.

| Slide | Bagian | Pemateri | Judul slide |
|---:|---|---|---|
| 1 | Utama | Dio | Akselerator 1D-CNN INT8 untuk klasifikasi detak jantung dari sinyal EKG |
| 2 | Utama | Dio | Latar belakang dan tujuan |
| 3 | Utama | Dio | Spesifikasi dan batasan sistem |
| 4 | Utama | Dio | Data EKG dan model acuan |
| 5 | Utama | Dio | Kinerja 1D-CNN INT8 pada data uji DS2 |
| 6 | Utama | Firdaus | Arsitektur inti 1D-CNN |
| 7 | Utama | Firdaus | Kendali FSM dan waktu inferensi |
| 8 | Utama | Firdaus | Verifikasi rancangan RTL |
| 9 | Utama | Firdaus | Implementasi fisik ASIC |
| 10 | Utama | Firdaus | Perbaikan pewaktuan Sky130a |
| 11 | Utama | Mahesa | Implementasi pada FPGA DE1-SoC |
| 12 | Utama | Mahesa | Perbandingan FPGA dan ASIC |
| 13 | Utama | Mahesa | Demo dan pembagian tugas |
| 14 | Utama | Mahesa | Kesimpulan dan saran |
| 15 | Cadangan | Dio | Keluaran kelas Normal |
| 16 | Cadangan | Dio | Keluaran kelas Aritmia |
| 17 | Cadangan | Dio | Perintah baru setelah inferensi selesai |
| 18 | Cadangan | Dio | Perintah mulai saat inti sibuk |
| 19 | Cadangan | Dio | Jeda saat pemuatan sampel |
| 20 | Cadangan | Dio | Pemulihan setelah reset asinkron |
| 21 | Cadangan | Firdaus | Jalur kritis pada FPGA dan Sky130a |
| 22 | Cadangan | Mahesa | Pembacaan pencacah pada DE1-SoC |
| 23 | Cadangan | Firdaus | Pewaktuan Sky130a pada 50 MHz |
| 24 | Cadangan | Firdaus | Pewaktuan IHP dan daya kedua inti ASIC |
| 25 | Cadangan | Dio | Pelatihan dan validasi 1D-CNN |

## Naskah pembicara — Slide utama (1–14)

### 1. Akselerator 1D-CNN INT8 untuk klasifikasi detak jantung dari sinyal EKG

**Dio**

Assalamu’alaikum, Pak Hasbi. Saya Dio. Hari ini saya bersama Firdaus dan Mahesa akan mempresentasikan tugas besar kami tentang klasifikasi detak jantung dari sinyal EKG.

Kami membuat rangkaian digital untuk menjalankan model CNN satu dimensi. Kami mengujinya di papan FPGA, lalu membuat tata letaknya untuk dua teknologi ASIC, yaitu Sky130a dan IHP.

### 2. Latar belakang dan tujuan

**Dio**

Ini dua contoh detak yang nanti muncul di video. Yang biru adalah detak normal dan yang merah adalah aritmia. Coba kita lihat bagian setelah puncak. Di contoh ini, garis merah turun lebih dalam sebelum naik lagi. Model kami belajar mengenali pola seperti ini dari banyak contoh detak.

Kenapa kami ingin memprosesnya di perangkat? Kalau yang kita perlukan hanya hasil klasifikasi tiap detak, perangkat bisa mengirim hasilnya saja. Jadi, seluruh rekaman tidak harus dikirim setiap saat.

Tujuan kami adalah membuat satu inti yang bisa membedakan detak normal dan aritmia dengan sumber daya yang terbatas.

### 3. Spesifikasi dan batasan sistem

**Dio**

Kami mulai dari satu detak yang sudah dipotong menjadi tiga puluh dua sampel. Jadi, pengambilan sinyal dari sensor dan pencarian puncak detak masih di luar rangkaian ini.

Untuk satu detak, inti menghitung dua skor. Skor yang lebih tinggi menentukan kelas keluarannya. Kami punya dua target yang kami periksa secara terpisah. Pertama, akurasi model minimal sembilan puluh persen pada data uji. Kedua, rangkaian harus bekerja di lima puluh megahertz, atau dua puluh nanodetik per siklus. Karena sasarannya perangkat portabel, kami memprioritaskan daya rendah dan ukuran rangkaian yang kecil.

Selanjutnya, saya jelaskan bagaimana kami menyiapkan data dan model acuannya.

### 4. Data EKG dan model acuan

**Dio**

Kami memakai rekaman EKG dari MIT-BIH. Setiap detak sudah punya anotasi, jadi kami tahu posisi detak dan kelas acuannya. Setelah menyaring sinyal, kami turunkan laju sampelnya dari tiga ratus enam puluh menjadi sembilan puluh sampel per detik.

Kami ambil dua belas sampel sebelum titik anotasi, satu tepat di titik itu, dan sembilan belas sesudahnya. Jadi, ada tiga puluh dua sampel untuk satu detak.

Dari kelompok DS1, kami pakai delapan belas rekaman untuk melatih model dan empat untuk validasi. Setelah pelatihan, kami ubah bobotnya ke bilangan bulat delapan bit. Model Python versi ini menjadi acuan untuk mengecek perhitungan rangkaian. Akurasi kami uji pada rekaman di DS2.

Sebelum masuk ke perancangan rangkaian, mari kita lihat dulu hasil pengujian akurasi model INT8 ini pada data uji DS2.

### 5. Kinerja 1D-CNN INT8 pada data uji DS2

**Dio**

Dari hampir lima puluh ribu detak yang kami uji, model mengklasifikasikan delapan puluh enam koma tiga tujuh persen dengan benar. Target kami sembilan puluh persen.

Kenapa akurasinya bisa setinggi itu, padahal masih banyak aritmia yang terlewat? Hampir sembilan dari sepuluh detak di DS2 itu normal. Model mengenali sekitar sembilan puluh persen di antaranya. Itu yang ditunjukkan oleh spesifisitas.

Sekarang lihat batang merah dan baris aritmia di tabel. Dari lima ribu empat ratus empat puluh lima detak aritmia, model mengenali dua ribu sembilan ratus empat puluh enam. Jadi, sensitivitasnya sekitar lima puluh empat persen.

Kalau kita lihat dari sisi prediksi, dari seratus detak yang ditandai sebagai aritmia, hanya sekitar empat puluh satu yang memang aritmia. Itu yang disebut presisi. Kalau kita beri bobot yang sama untuk kedua kelas, akurasi berimbangnya tujuh puluh dua koma dua dua persen.

Setelah memahami kinerja model acuan INT8 pada DS2, selanjutnya Firdaus akan menjelaskan rancangan inti 1D-CNN, verifikasi RTL, hingga hasil implementasi dua teknologi ASIC.

### 6. Arsitektur inti 1D-CNN

**Firdaus**

Terima kasih, Dio. Kalau kita ikuti diagramnya dari kiri, sampel masuk ke penyangga, lalu diproses oleh satu unit MAC. Tugas MAC adalah mengalikan sampel dengan bobot, kemudian menjumlahkan hasilnya.

Sampel dan bobotnya delapan bit. Hasil penjumlahannya kami tampung dalam tiga puluh dua bit. Setelah penskalaan dan ReLU, nilainya berada di rentang nol sampai seratus dua puluh tujuh.

Kami memakai empat filter. Masing-masing menghasilkan dua puluh delapan nilai, jadi totalnya seratus dua belas. Supaya tidak perlu menyimpan semuanya, setiap tujuh nilai langsung kami bandingkan dan hanya nilai terbesarnya yang kami simpan. Dengan cara ini, ruang untuk menyimpan fitur turun dari delapan ratus sembilan puluh enam bit menjadi seratus dua puluh delapan bit.

Perhatikan jalur yang kembali ke MAC. Enam belas fitur hasil pooling masuk lagi ke unit yang sama untuk menghitung skor normal dan aritmia. Konsekuensinya, perhitungan harus bergantian, yang diatur oleh FSM pada slide berikutnya.

### 7. Kendali FSM dan waktu inferensi

**Firdaus**

Giliran kerja MAC tadi diatur oleh FSM dengan enam keadaan. Di bagian kiri atas diagram, inti menunggu perintah mulai. Begitu perintah masuk, pencacah mulai dari satu. Lalu inti menerima tiga puluh dua sampel, satu per siklus.

Bagian terlama ada di konvolusi. Empat filter, masing-masing dua puluh delapan posisi dan lima koefisien, memerlukan lima ratus enam puluh operasi. Kami perlu satu siklus lagi untuk menyimpan hasil terakhir.

Setelah dua skor dihitung dan dibandingkan, sinyal selesai aktif. Totalnya enam ratus dua puluh delapan siklus. Kalau data masuk tanpa jeda, satu detak selesai dalam dua belas koma lima enam mikrodetik pada lima puluh megahertz.

### 8. Verifikasi rancangan RTL

**Firdaus**

Bagaimana kami tahu kalau rangkaiannya menghitung dengan benar? Pertama, kami uji tiap bagian secara terpisah. Setelah itu, kami masukkan sampel yang sama ke model Python dan ke simulasi rangkaian yang kami tulis dalam SystemVerilog. Program uji membandingkan kedua skor sampai ke setiap bit, lalu membandingkan kelasnya.

Misalnya, kelasnya sama-sama normal, tetapi salah satu skornya berbeda satu angka. Kasus seperti itu tetap kami nyatakan gagal.

Seluruh dua ratus delapan puluh sembilan kasus integrasi cocok. Kami juga mengulang perbandingan ini untuk hampir lima puluh ribu detak di DS2 dengan Verilator. Hasilnya tetap sama. Artinya, seluruh hasil klasifikasi model Python pada DS2 tadi direproduksi secara identik oleh rangkaian RTL. Berikutnya kita lihat hasil implementasi fisiknya pada dua teknologi ASIC.

### 9. Implementasi fisik ASIC

**Firdaus**

Untuk ASIC, kami ambil enam berkas RTL inti yang sama, tanpa modul khusus papan. Kami jalankan LibreLane dua kali, masing-masing untuk Sky130a dan IHP.

Di sebelah kanan terlihat hasil tata letak yang kami buka di KLayout. Jumlah flip-flop keduanya sama karena data yang perlu disimpan juga sama. Sebagai contoh, tiga puluh dua sampel dengan lebar delapan bit sudah memakai dua ratus lima puluh enam flip-flop.

Jumlah sel totalnya berbeda karena tiap pustaka menyediakan pilihan gerbang yang berbeda. DRC memeriksa geometri jalur, sedangkan LVS memeriksa apakah sambungannya sesuai dengan rancangan. Keduanya lulus pada dua teknologi ini. Setelah itu kami periksa apakah datanya juga tiba tepat waktu.

### 10. Perbaikan pewaktuan Sky130a

**Firdaus**

Di tabel ini, coba kita lihat baris margin setup. Data harus sudah stabil sebelum tepi clock berikutnya. Pada percobaan pertama, data terlambat di tiga dari sembilan kondisi uji Sky130a. Di kondisi terburuk, keterlambatannya hampir dua nanodetik. Itu sebabnya marginnya negatif.

Masalah lainnya, ada keluaran yang terhubung ke terlalu banyak masukan sekaligus. Itu yang disebut pelanggaran fanout. Kami membagi beban clock ke beberapa cabang lewat penyangga dan memperkuat penggerak di jalur yang lambat. Kami juga membatasi pemasangan dioda pada jalur yang memerlukannya.

Setelah perbaikan, data tiba sekitar satu koma tiga nanodetik sebelum batas waktunya. Waktu transisi sinyal, atau slew, dan fanout juga sudah memenuhi batas di semua kondisi. Luas cip tetap sama, tetapi jaringan clock memakai lebih banyak daya. Estimasi daya total inti naik sekitar tujuh belas koma enam persen.

Selain dua rancangan ASIC tadi, inti RTL yang sama juga kami uji langsung pada papan FPGA. Selanjutnya, Mahesa akan memaparkan implementasi DE1-SoC, perbandingan ketiganya, video demo, dan kesimpulan.

### 11. Implementasi pada FPGA DE1-SoC

**Mahesa**

Terima kasih, Firdaus. Di papan DE1-SoC, kami menambahkan modul khusus untuk membaca sakelar dan tombol, mengambil data dari ROM, lalu menampilkan hasilnya. Bagian ini kami pisahkan supaya inti CNN tetap bisa kami gunakan untuk ASIC.

Foto kiri menunjukkan detak nomor nol dengan hasil normal. Di sebelah kanan, detak nomor lima belas menghasilkan aritmia. Enam belas detak di ROM sengaja kami pilih dari contoh yang prediksinya benar. Jadi, yang kami cek di papan adalah apakah data masuk dan hasilnya tampil sesuai acuan.

Semua contoh tadi tampil sesuai acuan dan kelima uji kendali juga lulus. Menurut laporan Quartus, di kondisi paling lambat pun rangkaian masih bisa bekerja di atas enam puluh megahertz. Mari kita bandingkan hasil FPGA ini dengan kedua rancangan ASIC pada target lima puluh megahertz.

### 12. Perbandingan FPGA dan ASIC

**Mahesa**

Kalau kita bandingkan pada frekuensi yang sama, ketiganya memenuhi target lima puluh megahertz. Jumlah kondisi ujinya berbeda karena model yang tersedia untuk setiap teknologi juga berbeda.

Pada FPGA, jalur kritis melewati dua blok DSP. Pada Sky130a, rangkaian memakai sel standar untuk menghitung penskalaan dan memilih nilai maksimum.

Setelah perutean, kami juga memeriksa fungsi kedua ASIC lewat simulasi tanpa memasukkan waktu tunda sel dan jalur. Kelas, skor, dan jumlah siklusnya sesuai dengan RTL untuk seluruh dua ratus delapan puluh sembilan kasus. Waktu tundanya kami periksa terpisah lewat analisis pewaktuan statis.

Untuk energi, kami kalikan estimasi daya tipikal inti dengan waktu satu inferensi tanpa jeda. Hasilnya sekitar enam puluh tujuh nanojoule per detak untuk Sky dan delapan puluh sembilan untuk IHP. Daya FPGA belum kami ukur, jadi belum bisa kami bandingkan.

Selanjutnya, saya akan memutar video pengujian langsung pada papan DE1-SoC.

### 13. Demo dan pembagian tugas

**Mahesa**

Di video ini, dua digit paling kiri menunjukkan nomor detak. Coba perhatikan tulisan di sebelah kanannya saat kami mengganti detak. Saya putar videonya dulu, Pak.

Tadi, saat kami memilih detak nomor satu, muncul tulisan nor untuk normal. Begitu pilihannya berubah, hasil sebelumnya hilang. Pada detak nomor lima belas, muncul tulisan Arr untuk aritmia.

Untuk pembagian tugas, saya menangani integrasi dan pengujian papan. Dio menyiapkan model acuan, merancang pengendali, dan menguji RTL. Firdaus merancang jalur data dan mengerjakan implementasi fisik kedua ASIC.

### 14. Kesimpulan dan saran

**Mahesa**

Dari tujuh kebutuhan yang kami tetapkan di laporan, enam sudah terpenuhi. Inti yang sama bisa kami gunakan di FPGA dan kedua rancangan ASIC. Ketiganya memenuhi target lima puluh megahertz, dan hasil perhitungan rangkaian cocok dengan model acuan.

Yang masih perlu kami perbaiki adalah kemampuan model mengenali aritmia. Langkah pertama yang ingin kami coba adalah membandingkan beberapa bobot untuk kelas aritmia saat pelatihan, lalu melihat apakah jumlah detak yang terlewat berkurang tanpa terlalu banyak menambah alarm palsu.

Kami juga ingin mengukur berapa banyak daya yang terpakai selama inti menunggu detak berikutnya.

Sekian presentasi dari kami. Terima kasih, Pak Hasbi. Kami siap menjawab pertanyaan.

## Naskah pembicara — Slide cadangan (15–25)

### 15. Keluaran kelas Normal

**Dio · Tanya jawab**

Garis merah menandai saat hasilnya bisa dibaca. Di sini pencacah menunjukkan enam ratus dua puluh delapan dan sinyal done sudah aktif.

Skor normal bernilai empat ribu dua ratus tujuh puluh enam, sedangkan skor aritmia negatif empat ribu delapan ratus empat puluh sembilan. Karena skor normal lebih besar, keluaran kelas bernilai nol. Kami juga memeriksa nilai kedua skor itu terhadap hasil Python.

### 16. Keluaran kelas Aritmia

**Dio · Tanya jawab**

Di contoh ini, skor aritmia lebih besar, yaitu tujuh ribu dua ratus delapan, sedangkan skor normalnya negatif. Jadi, keluaran kelas berubah menjadi satu.

Waktu selesainya tetap sama dengan contoh normal. Penyebabnya, kedua skor selalu dihitung sampai selesai, apa pun kelas yang akhirnya dipilih.

### 17. Perintah baru setelah inferensi selesai

**Dio · Tanya jawab**

Di sini kami mengirim perintah berikutnya saat pengendali sudah berada di keadaan selesai. Pada tepi clock berikutnya, pengendali langsung masuk ke tahap pemuatan data dan pencacah mulai lagi dari satu.

Jadi, dua detak bisa diproses berurutan tanpa harus mereset rangkaian di antaranya.

### 18. Perintah mulai saat inti sibuk

**Dio · Tanya jawab**

Pada bagian yang ditandai garis merah, sinyal start aktif saat inti masih menghitung konvolusi. Sinyal penerimaan perintah tetap rendah. Pencacah juga terus naik dan tidak kembali ke satu.

Dengan begitu, kalau tombol mulai ditekan lagi saat proses masih berjalan, perhitungan detak yang sedang berlangsung tetap selesai.

### 19. Jeda saat pemuatan sampel

**Dio · Tanya jawab**

Saat garis merah memotong sinyal, inti siap menerima data, tetapi pengirim belum menyediakan sampel yang valid. Jumlah sampel yang sudah diterima tetap dua, sementara pencacah waktu terus berjalan.

Di seluruh pengujian ini ada sembilan siklus jeda. Jadi, prosesnya selesai dalam enam ratus tiga puluh tujuh siklus. Kedua skor tetap sama karena urutan sampelnya tidak berubah.

### 20. Pemulihan setelah reset asinkron

**Dio · Tanya jawab**

Kami memberi reset saat inferensi masih berlangsung. Hasil sementara dibuang dan pengendali kembali menunggu perintah baru.

Gambar ini menunjukkan akhir proses setelah kami mulai lagi. Inti menerima tiga puluh dua sampel lengkap dan selesai dalam enam ratus dua puluh delapan siklus. Program uji tidak menemukan perbedaan skor ataupun kelas.

### 21. Jalur kritis pada FPGA dan Sky130a

**Firdaus · Tanya jawab**

Untuk FPGA, kami menelusuri jalur dari pencacah koefisien sampai ke register fitur pada suhu delapan puluh lima derajat Celsius. Dua blok DSP menangani perkalian dalam proses penskalaan. Hampir setengah tundanya berasal dari jalur penghubung.

Pada kondisi tipikal Sky130a, jalur terpanjang berawal di register akumulator dan berakhir di register fitur. OpenSTA mencatat tunda sekitar sembilan koma empat empat nanodetik dari clock register awal sampai masukan register akhir. Karena suhu dan kondisi analisisnya berbeda, kami memakai nilai ini untuk menelusuri sumber tunda di masing-masing rangkaian.

### 22. Pembacaan pencacah pada DE1-SoC

**Mahesa · Tanya jawab**

Angka nol dua tujuh empat di sini memakai heksadesimal. Kalau dikonversi ke desimal, dua kali dua ratus lima puluh enam, ditambah tujuh kali enam belas, ditambah empat, hasilnya enam ratus dua puluh delapan.

Ini cuplikan simulasi antarmuka. Pada pengujian papan, kami menggeser sakelar nomor sembilan untuk membaca pencacah yang sama. Video tadi memperlihatkan perubahan kelas, sedangkan angka pencacah kami periksa secara terpisah.

### 23. Pewaktuan Sky130a pada 50 MHz

**Firdaus · Tanya jawab**

Di tabel ini, tiap baris mewakili kombinasi kondisi transistor, tegangan, suhu, dan karakteristik jalur. Nilai setup terkecil ada pada kondisi lambat di seratus derajat Celsius. Artinya, data yang baru masih sempat stabil sekitar satu koma tiga nanodetik sebelum batasnya.

Untuk hold, nilai terkecil justru ada di kondisi cepat. Data lama harus bertahan cukup lama sesudah tepi clock. Margin keduanya positif, dan di sembilan kondisi tidak ada pelanggaran waktu transisi, kapasitansi, maupun jumlah beban.

### 24. Pewaktuan IHP dan daya kedua inti ASIC

**Firdaus · Tanya jawab**

Untuk IHP ada tiga kondisi uji. Pada kondisi cepat, sebelum penempatan dan perutean, ada empat ratus enam puluh empat pelanggaran hold. Setelah perutean, margin hold terendah menjadi positif sekitar nol koma empat belas nanodetik.

Komponen internal sel menyumbang lebih dari separuh daya pada kedua inti. Kalau kita kelompokkan menurut fungsi sel, logika kombinasional memakai daya paling besar. Tegangan tipikalnya berbeda, yaitu satu koma delapan volt untuk Sky dan satu koma dua volt untuk IHP. Karena itu, angka ini hanya menggambarkan kedua implementasi pada kondisi masing-masing.

### 25. Pelatihan dan validasi 1D-CNN

**Dio · Tanya jawab**

Kami membagi data DS1 menjadi delapan belas rekaman untuk melatih model dan empat rekaman untuk validasi. Satu epoch berarti model sudah memproses seluruh data latih satu kali.

Garis biru kita baca di sumbu kiri. Galat pada data latih turun cukup tajam di awal, lalu makin landai. Sekarang lihat garis jingga di sumbu kanan. Akurasi berimbang pada data validasi mencapai puncaknya sekitar epoch ketujuh, lalu berfluktuasi meskipun galat latih masih turun.

Itu sebabnya kami menyimpan bobot saat akurasi berimbang pada data validasi paling tinggi. Bobot itu kemudian kami ubah ke INT8 dan kami uji pada DS2.

Ada satu keterbatasan dalam pembagian datanya. Rekaman dua ratus satu di DS1 dan dua ratus dua di DS2 berasal dari orang yang sama. Saat kami keluarkan rekaman dua ratus dua dari pengujian, akurasi turun dari delapan puluh enam koma tiga tujuh menjadi delapan puluh lima koma delapan tujuh persen.
