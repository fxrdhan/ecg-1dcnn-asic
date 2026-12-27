# Signoff Inti pada 50 MHz

Tata letak revisi Sky130a dan IHP SG13G2 lulus pemeriksaan setup, hold, dan kelistrikan di seluruh 12 kondisi analisis pasca-perutean. Kedua tata letak juga lulus DRC perutean, Magic DRC, KLayout DRC, LVS, pemeriksaan antena, serta perbandingan XOR Magic–KLayout.

## Kinerja dan biaya

| Metrik inti | Sky130a awal | Sky130a revisi | IHP awal | IHP revisi |
|---|---:|---:|---:|---:|
| Kondisi memenuhi setup & hold | 6/9 | 9/9 | 3/3 | 3/3 |
| Setup slack terburuk (ns) | −1,9607 | +1,2955 | +2,8351 | +3,6265 |
| Hold slack terburuk (ns) | +0,1041 | +0,1036 | +0,1124 | +0,1368 |
| Pelanggaran slew terbanyak di satu kondisi | 2.149 | 0 | 0 | 0 |
| Pelanggaran fanout per kondisi | 400 | 0 | 521 | 0 |
| Sel dioda antena pada tata letak | 4.105 | 7 | 5.247 | 1 |
| Luas die (µm²) | 158.742 | 158.742 | 238.125 | 238.125 |
| Daya pohon clock tipikal (mW) | 0,873721 | 1,189003 | 0,619737 | 1,119558 |
| Daya total tipikal (mW) | 4,536236 | 5,335744 | 6,708287 | 7,053290 |
| Estimasi energi per detak (nJ) | 56,98 | 67,02 | 84,26 | 88,59 |

Perbandingan pewaktuan memakai enam berkas RTL, strategi sintesis, periode 20 ns, tunda I/O, ketidakpastian, *derating*, dan pengecualian reset yang sama. Sudut setup paling lambat adalah `max_ss_100C_1v60` pada Sky130a dan `nom_slow_1p08V_125C` pada IHP. Margin hold terendah berada pada `min_ff_n40C_1v95` dan `nom_fast_1p32V_m40C`. Pada himpunan kendala tetap, membagi 1.000 dengan `(20 − setup slack terburuk dalam ns)` menghasilkan estimasi batas frekuensi 53,46 MHz dan 61,07 MHz.

Daya tipikal naik 17,6% pada Sky130a dan 5,1% pada IHP. Estimasi diambil dari baris **Total** tiap laporan daya kondisi tipikal (25 °C pada 1,80 V untuk Sky130a dan 1,20 V untuk IHP). Mengalikan mW dengan 12,56 µs menghasilkan nJ per inferensi 628 siklus tanpa jeda. Estimasi ini tidak mencakup wrapper FPGA, periode diam, maupun daya sistem; tidak satu pun chip yang telah diukur pada silikon fisik.

## Apa yang diubah

Alur awal Sky130a dan IHP masih menyisakan cabang pohon clock yang kelebihan beban setelah CTS, sementara tahap penyisipan dioda menyeluruh menambah ribuan beban ekstra. Kelompok sink clock lebih kecil, penyangga clock antara, perbaikan rancangan pasca-perutean, serta perbaikan antena terarah menurunkan pelanggaran fanout akhir menjadi nol. Kendala fanout rancangan tetap 10 (pustaka IHP dapat menerapkan batas lebih ketat sebesar 8).

Pada Sky130a, penempatan revisi pertama masih mengecilkan beban kapasitif pada jalur panjang. Profil final menambahkan estimasi RC kawat lebih konservatif untuk sudut lambat selama optimasi, margin setup tambahan, dan pembatasan sel tunda agar *resizer* dapat memperkuat penggerak serta menyisipkan penyangga sebelum perutean detail. Estimasi kawat tersebut hanya dipakai saat optimasi, terpisah dari berkas parasitik SPEF hasil ekstraksi pada signoff akhir. Seluruh sembilan kondisi Sky130a dan tiga kondisi IHP tetap dianalisis.

Beberapa setelan berubah secara bersamaan sehingga perbandingan ini mengukur efek gabungannya; perubahan jumlah sel saja tidak cukup menjelaskan perubahan daya.

## Bukti

| Run | STA pasca-perutean | Cek sudut lambat | Daya tipikal | Cek fisik | Seluruh metrik akhir |
|---|---|---|---|---|---|
| `sky_50mhz_v3` | [9 kondisi](sky130A/sta_postpnr_summary.rpt) | [max_ss](sky130A/checks_slow.rpt) | [nom_tt](sky130A/power_typical.rpt) | [Ringkasan](sky130A/manufacturability.rpt) | [JSON](sky130A/metrics.json) |
| `ihp_50mhz_v2` | [3 kondisi](ihp-sg13g2/sta_postpnr_summary.rpt) | [nom_slow](ihp-sg13g2/checks_slow.rpt) | [nom_typ](ihp-sg13g2/power_typical.rpt) | [Ringkasan](ihp-sg13g2/manufacturability.rpt) | [JSON](ihp-sg13g2/metrics.json) |

[Rekaman verifikasi](verification.txt) merinci setiap kondisi, termasuk fanout dan hasil simulasi fungsional netlist pasca-perutean 289/289. Reset asinkron `rst_n` tetap berada di luar kendala *input-delay* sinkron. Laporan mentah mencantumkan penggerak tanpa anotasi parasitik, sedangkan hitungan tersaring LibreLane bernilai nol di setiap kondisi. *Resizer* dapat melaporkan margin optimasi belum tercapai sebelum perutean; seluruh angka signoff di atas memakai jalur akhir hasil ekstraksi parasitik.

Untuk mereproduksi kedua run, ikuti [panduan LibreLane](../README.md) memakai LibreLane 3.0.17, revisi PDK SkyWater `8afc8346a57fe1ab7934ba5a6056ea8b43078e71`, dan revisi IHP `c4b8b4e5e7a05f375cca3815d51b3a37721fbf5c`. Direktori [Sky130a awal](../signoff_sky130a/) dan [IHP awal](../signoff_ihp_sg13g2/) tetap menyimpan bukti implementasi awal.
