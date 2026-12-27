# Pengujian Papan DE1-SoC (Demo Fisik)

Penanggung jawab: Mahesa Aria Sadiwa (101032400233). Bitstream yang digunakan adalah `fpga/output_files/de1_soc_ecg.sof`, dibangun dari `fpga/de1_soc_ecg.qpf` tanpa mengubah berkas apa pun di `src/`.

## 1. Memprogram papan

1. Hubungkan port **USB-Blaster II** DE1-SoC (konektor USB-B di samping soket daya) ke PC. Sambungkan catu daya 12 V lalu nyalakan papan (tombol daya merah).
2. Buka Quartus Prime Lite 25.1 → **Tools → Programmer**.
3. **Hardware Setup…** → pilih **DE-SoC [USB-1]** → Close. Jika belum muncul, pasang driver USB-Blaster II dari `D:\altera_lite\25.1std\quartus\drivers` (Device Manager → Update driver → Browse).
4. Klik **Auto Detect**. Rantai JTAG menampilkan dua perangkat: `5CSEMA5` (FPGA) dan `SOCVHPS` (ARM HPS). Jika Quartus meminta pilihan, pilih **5CSEMA5**.
5. Pilih baris `5CSEMA5` → **Change File…** → `fpga/output_files/de1_soc_ecg.sof`. Centang **Program/Configure** → **Start**. Progres harus mencapai **100% (Successful)**.

Perintah terminal yang setara (dari direktori `fpga/`):

```bash
quartus_pgm -l                                              # menampilkan daftar kabel, mis. "DE-SoC [USB-1]"
quartus_pgm -c "DE-SoC [USB-1]" -m jtag -o "p;output_files/de1_soc_ecg.sof@2"
```

Catatan: konfigurasi FPGA bersifat volatil; setelah daya dimatikan, program ulang bitstream `.sof`.

## 2. Prosedur pengujian (per detak)

1. Turunkan semua sakelar, lalu tekan dan lepaskan **KEY[0]** (reset). Pastikan `LEDR[6]` (kunci PLL) **menyala**, `HEX3..HEX0` = `----`, dan `HEX5..HEX4` = `00`.
2. Atur **SW[3:0]** sesuai nomor detak (biner). `HEX5..HEX4` menampilkannya dalam desimal.
3. Tekan **KEY[1]**. Inferensi berlangsung 628 siklus (12,56 µs), sehingga hasilnya tampil seketika.
4. Baca dan catat:
   - `HEX3..HEX0`: `nor` = Normal, `Arr` = Aritmia.
   - `LEDR[9]`: menyala = Aritmia.
   - `LEDR[8]`: selesai (`done`).
   - `LEDR[5]`: prediksi cocok dengan label acuan.
   - `LEDR[4:0]`: harus menunjukkan `11111` (sampel 31).
5. *(Opsional)* Naikkan **SW[9]**. `HEX3..HEX0` harus menampilkan `0274` (628 dalam heksadesimal = `cycle_count`). Turunkan kembali setelah selesai.

## 3. Hasil harapan (model acuan) dan hasil papan fisik

`SW[3:0]` ditulis sebagai `SW3 SW2 SW1 SW0` (1 = atas). Nilai harapan berasal dari `tb/golden/out/demo16_info.csv` dan direproduksi *bit-exact* oleh `fpga/sim/tb_de1_soc_wrapper.sv` bersama inti asli.

| Detak | SW[3:0] | Rekaman MIT-BIH (detak #) | Label | Skor Acuan N / A | Harapan HEX3..0 | Harapan LEDR[9] | Papan HEX3..0 | Papan LEDR[9] | Papan LEDR[5] | Lulus |
| :-: | :-: | :-: | :-: | :-: | :-: | :-: | :-: | :-: | :-: | :-: |
| 0 | 0000 | 100 (#1112) | Normal | 3701 / −2509 | `nor` | mati | `nor` | mati | nyala | ✅ |
| 1 | 0001 | 214 (#477) | Normal | 596 / 572 | `nor` | mati | `nor` | mati | nyala | ✅ |
| 2 | 0010 | 123 (#901) | Normal | 5658 / −4959 | `nor` | mati | `nor` | mati | nyala | ✅ |
| 3 | 0011 | 221 (#1569) | Normal | 4943 / −3491 | `nor` | mati | `nor` | mati | nyala | ✅ |
| 4 | 0100 | 219 (#1832) | Normal | 4788 / −3466 | `nor` | mati | `nor` | mati | nyala | ✅ |
| 5 | 0101 | 213 (#2669) | Normal | 1925 / −31 | `nor` | mati | `nor` | mati | nyala | ✅ |
| 6 | 0110 | 103 (#326) | Normal | 2510 / −1256 | `nor` | mati | `nor` | mati | nyala | ✅ |
| 7 | 0111 | 113 (#905) | Normal | 3223 / −1983 | `nor` | mati | `nor` | mati | nyala | ✅ |
| 8 | 1000 | 213 (#2501) | Aritmia | −4149 / 7926 | `Arr` | nyala | `Arr` | nyala | nyala | ✅ |
| 9 | 1001 | 221 (#1721) | Aritmia | −7213 / 9473 | `Arr` | nyala | `Arr` | nyala | nyala | ✅ |
| 10 | 1010 | 200 (#2427) | Aritmia | −7151 / 2017 | `Arr` | nyala | `Arr` | nyala | nyala | ✅ |
| 11 | 1011 | 233 (#2184) | Aritmia | −9328 / 4473 | `Arr` | nyala | `Arr` | nyala | nyala | ✅ |
| 12 | 1100 | 222 (#1666) | Aritmia | 568 / 1169 | `Arr` | nyala | `Arr` | nyala | nyala | ✅ |
| 13 | 1101 | 228 (#1759) | Aritmia | −8656 / 6952 | `Arr` | nyala | `Arr` | nyala | nyala | ✅ |
| 14 | 1110 | 210 (#1379) | Aritmia | −1567 / 652 | `Arr` | nyala | `Arr` | nyala | nyala | ✅ |
| 15 | 1111 | 232 (#1745) | Aritmia | −211 / 105 | `Arr` | nyala | `Arr` | nyala | nyala | ✅ |

**Hasil papan:** **16/16 detak terverifikasi benar (100%, 8/8 Normal + 8/8 Aritmia)**; pembacaan `cycle_count` pada `SW[9]` = `0274` (628 siklus, 12,56 µs pada 50 MHz).

Pemeriksaan tambahan:

| Pemeriksaan | Harapan | Hasil Papan |
| :--- | :--- | :--- |
| `LEDR[6]` setelah nyala / reset | menyala (PLL terkunci) | menyala ✅ |
| Tampilan `SW[9]` setelah inferensi mana pun | `0274` | `0274` ✅ |
| Ubah `SW[3:0]` setelah hasil muncul | `----` (hasil lama disembunyikan) | `01 ----` (LED dipertahankan dari detak 0) ✅ |
| Tekan `KEY[1]` berulang / cepat | satu hasil per tekan, tanpa *glitch* | stabil, tanpa *glitch* ✅ |
| Tekan `KEY[0]` | `----`, semua LED status padam kecuali `LEDR[6]` | `----`, hanya `LEDR[6]` menyala ✅ |

## 4. Bukti

| Berkas | Isi |
| :--- | :--- |
| `docs/images/fpga_quartus_summary.png` | Ringkasan Kompilasi Quartus dan Timing Analyzer (Fmax / slack) |
| `docs/images/fpga_de1soc_normal.jpg` | Foto papan untuk hasil Normal (`nor`, `LEDR[9]` mati), HEX dan LEDR terbaca jelas |
| `docs/images/fpga_de1soc_arrhythmia.jpg` | Foto papan untuk hasil Aritmia (`Arr`, `LEDR[9]` nyala), HEX dan LEDR terbaca jelas |
| Video demo (30 detik) | [Demo DE1-SoC dengan teks penjelas, tanpa audio (Google Drive)](https://drive.google.com/file/d/1x7ADrsTjnx8iPdVh_0Jkz-y0_eml9Ebf/view) |

### Cuplikan bingkai dari video demo

Video 30 detik di `fpga/Demo-DE1-SoC.mp4` memuat teks penjelas dan jeda baca. Tabel ini menunjukkan waktu setiap tampilan dalam video tersebut. Tautan pada kolom waktu membuka cuplikan dari rekaman asli.

| Waktu dalam video | Tampilan | Pengamatan |
|---|---|---|
| [1,17 detik](../docs/images/board_00_clear.png) | `00 ----` | Belum ada kelas yang ditampilkan. |
| [6,40 detik](../docs/images/board_01_normal.png) | `01 nor` | Detak 01 diklasifikasikan sebagai Normal. |
| [7,40 detik](../docs/images/board_02_change.png) | `02 ----` | Mengubah indeks langsung menyembunyikan kelas sebelumnya. |
| [14,13 detik](../docs/images/board_15_arrhythmia.png) | `15 Arr` | Detak 15 diklasifikasikan sebagai Aritmia. |

Pembacaan `SW[9]` di bagian 3 berasal dari catatan uji papan fisik. Video arsip tidak menyorot pencacah siklus secara dekat; [tangkapan simulasi terpisah](../docs/images/t09_01_demo.png) mereproduksi `0274` memakai wrapper asli, model PLL, dan selang debounce diperpendek.
