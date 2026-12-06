# Akselerator 1D-CNN INT8 untuk Klasifikasi Detak Jantung EKG

Tugas Besar mata kuliah **ACK3DAB3 - Aplikasi Sistem Digital**, S1 Teknik Komputer, Universitas Telkom.

## Tentang Proyek

Proyek ini merancang sebuah **akselerator hardware 1D-CNN berdaya rendah** dengan aritmetika **INT8** untuk membedakan detak jantung EKG **Normal** dan **Aritmia**.

Seluruh logika inti ditulis sebagai satu **portable core** dalam bahasa SystemVerilog tanpa bergantung pada fitur khusus vendor (tanpa PLL, Block RAM, maupun SRAM macro di dalam core). Dengan cara ini, kode inti yang sama persis dapat langsung dipakai untuk dua target sekaligus:

1. **Prototipe FPGA fisik** pada board **Intel DE1-SoC** (Cyclone V `5CSEMA5F31C6`) menggunakan Quartus Prime Lite.
2. **Desain ASIC RTL-to-GDSII** menggunakan LibreLane pada open PDK **Sky130**.

### Tautan Ruang Kerja Tim

- **Notion Project Hub** (Tracker Tugas, Log Progress Harian, Dokumen `D01`–`D06`, dan embed Google Drive): [APSISDIG — Notion Hub](https://app.notion.com/p/42ef9660f77681249179c028b90f8f2c)
- **Peta Pikiran & Pemetaan Materi (Figma Design):** [APSISDIG — Figma Mind Map](https://www.figma.com/design/YNjErnFLzXUMuzdYVesD94)
- **Daftar Referensi Zotero (IEEE):** [`docs/references.bib`](docs/references.bib)
- **Panduan Kontribusi & Aturan Git:** [`CONTRIBUTING.md`](CONTRIBUTING.md)

---

## Cara Kerja Sistem

### 1. Alur Inferensi 1D-CNN di Dalam Core

Setiap satu siklus detak jantung direpresentasikan oleh **32 sampel sinyal EKG** dalam format bilangan bulat bertanda 8-bit (`INT8`). Core memproses data tersebut secara bertahap:

1. **Pemuatan Sampel (`LOAD`)**  
   Core menerima 32 sampel sinyal EKG satu per satu melalui antarmuka streaming sederhana.
2. **Konvolusi 1D, Aktivasi ReLU, dan Max-Pooling (`CONV_POOL`)**  
   Datapath menghitung operasi *Multiply-Accumulate* (MAC) INT8 menggunakan satu unit MAC sekuensial dan bobot konstanta (`localparam` atau `case`). Hasil konvolusi langsung melewati aktivasi ReLU dan *max-pooling* secara terpadu (*fused*) agar jumlah register perantara tetap kecil.
3. **Lapisan Fully Connected (`FC`)**  
   Fitur hasil pooling dikalikan dengan bobot lapisan akhir untuk menghasilkan skor bagi kelas **Normal** dan **Aritmia**.
4. **Penentuan Kelas (`ARGMAX` dan `DONE`)**  
   Core membandingkan skor kedua kelas, menetapkan hasil prediksi, mencatat jumlah siklus clock yang dibutuhkan, lalu menyalakan sinyal `done`.

Secara keseluruhan, kendali sistem diatur oleh sebuah *Finite State Machine* (FSM) bertipe `enum` dengan 6 state: `IDLE`, `LOAD`, `CONV_POOL`, `FC`, `ARGMAX`, dan `DONE`.

### 2. Rencana Demo pada Board FPGA Intel DE1-SoC

Semua kode khusus board (PLL clock dari `CLOCK_50`, pemetaan pin, *debouncer* tombol, driver 7-segment, dan ROM sampel uji) ditempatkan terpisah di dalam folder `fpga/` sebagai *wrapper* agar kode inti tetap 100% portabel.

Untuk demo langsung di board fisik DE1-SoC (dan tetap kompatibel jika diuji di emulator DESim saat latihan di rumah), wrapper menyimpan ROM kecil berisi 16 sampel uji EKG nyata (campuran detak Normal dan Aritmia):

- **Switch `SW[3:0]`** digunakan untuk memilih sampel uji nomor 0 hingga 15.
- **Tombol `KEY[0]`** berfungsi sebagai reset sistem, sedangkan **tombol `KEY[1]`** memulai proses klasifikasi.
- **Tampilan 7-Segment (`HEX5` sampai `HEX0`)** menampilkan hasil klasifikasi (Normal atau Aritmia).
- **Lampu LED (`LEDR`)** menunjukkan status proses (`BUSY`, `DONE`, dan indikator peringatan jika terdeteksi Aritmia).

---

## Struktur Folder

Struktur repositori mengikuti standar deliverables mata kuliah:

| Folder | Isi | Target Selesai |
| :--- | :--- | :--- |
| `src/` | Kode RTL inti (*portable core*) dalam SystemVerilog tanpa vendor primitive | Hari 1–3 |
| `tb/` | Golden Model Python (dataset EKG MIT-BIH), *self-checking testbench*, dan waveform `.vcd` | Hari 3–4 |
| `fpga/` | Wrapper board DE1-SoC (PLL dan I/O), constraint pin dan timing, bitstream `.sof`, laporan Quartus, serta video demo board | Hari 5–6 |
| `librelane/` | Berkas `config.json` dan hasil run LibreLane terbaru (GDSII serta log Yosys, OpenSTA, OpenROAD) | Hari 7–9 |
| `docs/` | Laporan akhir (minimal 30 halaman), slide presentasi, analisis log, dan tabel perbandingan FPGA vs ASIC | Hari 10–14 |

---

## Anggota Kelompok dan Pembagian Peran

Setiap anggota memegang satu area utama agar alur kerja jelas, sambil tetap saling meninjau pekerjaan satu sama lain (rotasi peran RTL, verifikasi, dan *physical design*):

### 1. Firdaus Arif Ramadhani (`101032300131`)
**Peran Utama:** Physical Design dan Core Datapath Lead
- **Teknis:** Merancang datapath MAC serta blok konvolusi-pooling di `src/`, menjalankan alur ASIC LibreLane pada PDK Sky130 (beserta perbandingan Cross-PDK jika waktu memungkinkan), memastikan hasil signoff bebas DRC dan LVS, serta membuka layout GDS di KLayout.
- **Laporan dan Presentasi:** Bab III (Spesifikasi dan target PPA), Bab V (Implementasi Datapath dan konfigurasi LibreLane), Bab VI (Analisis log Yosys, OpenSTA, OpenROAD serta perbandingan FPGA vs ASIC), dan demo layout GDS saat presentasi.

### 2. Dio La Iqbal Framoko (`101032400060`)
**Peran Utama:** Verification, Golden Model, dan FSM Lead
- **Teknis:** Menyiapkan dataset EKG MIT-BIH dan Golden Model Python INT8 di `tb/golden/`, mengekspor bobot konstanta ke SystemVerilog, merancang modul Control FSM di `src/`, serta menyusun *self-checking testbench*, pemeriksaan Verilator lint, dan perekaman waveform `.vcd` di `tb/`.
- **Laporan dan Presentasi:** Bab I (Pendahuluan), Bab IV (State Diagram, tabel transisi FSM, dan Golden Model), Bab VI (Hasil verifikasi testbench dan akurasi model), serta penjelasan simulasi dan waveform saat presentasi.

### 3. Mahesa Aria Sadiwa (`101032400233`)
**Peran Utama:** FPGA Integration dan System Documentation Lead
- **Teknis:** Membuat wrapper board DE1-SoC (PLL, *debouncer*, driver 7-segment, dan ROM sampel uji) di `fpga/`, mengatur pin dan timing constraint, menjalankan kompilasi dan pemrograman bitstream `.sof` di Quartus Prime Lite untuk mengambil laporan resource dan Fmax, melakukan demo live dan perekaman video pada board fisik, serta menyusun diagram blok dan tabel antarmuka modul.
- **Laporan dan Presentasi:** Bab II (Landasan Teori), Bab IV (Diagram blok sistem dan tabel antarmuka core vs wrapper), Bab V (Implementasi wrapper FPGA), Bab VI (Laporan resource dan Fmax FPGA), Bab VII (Kesimpulan dan saran), serta membawakan demo live board DE1-SoC saat presentasi.

---

## Rencana Kerja Sprint 2 Minggu (6–20 Desember)

| Periode | Fokus Utama | Pembagian Kerja |
| :--- | :--- | :--- |
| **Hari 1–3** *(6–8 Des)* | Setup tools, spesifikasi, Golden Model, dan RTL Core | Firdaus menyiapkan tools dan menyusun datapath RTL; Dio menyiapkan Golden Model Python INT8 dan FSM RTL; Mahesa menyiapkan Quartus, diagram blok, tabel antarmuka, dan kerangka wrapper DE1-SoC. |
| **Hari 4–6** *(9–11 Des)* | Verifikasi RTL dan demo board FPGA DE1-SoC | Dio menyelesaikan *self-checking testbench*, Verilator lint, dan waveform `.vcd`; Mahesa menjalankan kompilasi Quartus (Fmax, resource, `.sof`) serta uji live pada board fisik DE1-SoC; Firdaus meninjau hasil verifikasi dan menyiapkan `config.json` LibreLane. |
| **Hari 7–9** *(12–14 Des)* | Alur ASIC LibreLane dan analisis log | Firdaus menyelesaikan signoff LibreLane Sky130 (`0 DRC`, LVS bersih), screenshot KLayout, dan opsional Cross-PDK; Dio memeriksa ulang laporan timing STA dan akurasi; Mahesa menyusun tabel perbandingan FPGA vs ASIC. |
| **Hari 10–13** *(15–18 Des)* | Penulisan laporan akhir dan slide | Seluruh anggota menulis bab bagiannya masing-masing secara paralel hingga memenuhi standar format (minimal 30 halaman) beserta seluruh diagram dan tabel wajib. |
| **Hari 14** *(19–20 Des)* | Finalisasi repo dan gladi bersih | Pemeriksaan akhir kelengkapan seluruh folder GitHub, uji ulang demo board DE1-SoC dan KLayout, serta latihan presentasi per anggota. |

---

## Checklist Target Proyek

- [ ] Spesifikasi teknis (target clock, antarmuka I/O, prioritas PPA, diagram blok, dan state diagram)
- [ ] Kode SystemVerilog *portable core* (`always_ff`, `always_comb`, `enum` FSM, bebas latch, Verilator lint bersih)
- [ ] Golden Model Python (bit-exact INT8) dan *self-checking testbench* lulus (`PASS`) dengan bukti `.vcd`
- [ ] Wrapper FPGA DE1-SoC (berisi PLL dan pemetaan pin), laporan resource dan Fmax dari Quartus, serta demo live pada board fisik
- [ ] Hasil LibreLane Sky130 lulus signoff (`0 DRC`, LVS bersih, timing terpenuhi) dan tampilan GDS di KLayout
- [ ] Analisis lengkap log Yosys, OpenSTA, OpenROAD, serta tabel perbandingan FPGA vs ASIC
- [ ] *(Opsional / Nilai Tambah)* Perbandingan lintas PDK (Sky130 dibandingkan dengan IHP SG13G2)

---

## Aturan Kontribusi Tim

Ringkasan aturan kerja sama di repositori ini (detail lengkap ada di [`CONTRIBUTING.md`](CONTRIBUTING.md)):

- **Branch & PR:** kerjakan fitur pada branch terpisah (`feat/<nama>-<topik>`, `fix/<nama>-<topik>`, `docs/<nama>-<topik>`) sebelum di-*merge* ke `main`.
- **Portabilitas `src/`:** dilarang menaruh PLL, BRAM, SRAM macro, maupun *vendor primitive* di `src/`; wajib `always_ff` (`<=`), `always_comb` (`=`), `enum` FSM, nol *latch*, dan lolos `verilator --lint-only -Wall`.
- **Log & Bukti:** setiap tahapan selesai wajib dicatat di **Log Progress Harian (Notion)** beserta metrik, tangkapan layar eksekusi (`docs/images/`), dan hash commit.
- **Sitasi Laporan:** seluruh sitasi dan Daftar Pustaka di Google Docs dikelola otomatis memakai **Zotero (IEEE)** melalui [`docs/references.bib`](docs/references.bib), bukan penomoran manual.
