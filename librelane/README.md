# Alur ASIC RTL-to-GDSII LibreLane

Direktori ini memuat konfigurasi **LibreLane v3.0.17** tervalidasi untuk sintesis, penempatan, dan perutean inti tingkat atas portabel `ecg_cnn_core` (enam berkas berurutan paket-pertama) pada PDK terbuka **SkyWater `sky130A`** (`sky130_fd_sc_hd`), dilengkapi implementasi kedua pada **IHP SG13G2**.

---

## 1. Berkas Konfigurasi

- **`librelane/config.json`** — Konfigurasi alur *Classic* LibreLane (`USE_SLANG: true`, `CLOCK_PORT: clk`, `CLOCK_PERIOD: 20.0 ns` / 50 MHz, `SYNTH_STRATEGY: DELAY 4`, `FP_CORE_UTIL: 45%`, `PL_TARGET_DENSITY_PCT: 55%`, Magic & KLayout DRC aktif, Netgen LVS aktif).
- **`librelane/constraints.sdc`** — Kendala pewaktuan OpenSTA dengan `create_clock` 20 ns (50 MHz), tunda masukan/keluaran proporsional, ketidakpastian clock, *timing derating*, serta `set_false_path` pada reset asinkron `rst_n`.
- **`librelane/closure.json`** — Profil optimasi fisik dan pemeriksaan untuk run penutupan 50 MHz. Terapkan **setelah** `config.json` dalam satu perintah yang sama.

---

## 2. Membangun dan memverifikasi tata letak 50 MHz

Lihat [hasil pasca-perutean dan perbandingan dengan tata letak awal](closure/README.md).

Gunakan LibreLane 3.0.17 dengan PDK terkait terpasang. Jalankan perintah berikut dari akar repositori. Pilih tag baru bila mengulang run dan berikan direktori yang sama ke skrip pemeriksa. Untuk PDK yang dipasang manual, tambahkan `--manual-pdk --pdk-root <PDK_ROOT>`.

```bash
python3 tb/verify.py
librelane -j 4 --pdk sky130A --run-tag sky_50mhz_v3 librelane/config.json librelane/closure.json
librelane -j 4 --pdk ihp-sg13g2 --run-tag ihp_50mhz_v2 librelane/config.json librelane/closure.json
python3 librelane/check_signoff.py librelane/runs/sky_50mhz_v3 librelane/runs/ihp_50mhz_v2
python3 librelane/verify_netlist.py librelane/runs/sky_50mhz_v3 librelane/runs/ihp_50mhz_v2
```

Profil penutupan memecah pohon clock menjadi kelompok sink lebih kecil dan memberi jarak penyangga 70 µm. Profil mengaktifkan perbaikan rancangan setelah perutean global (`RUN_POST_GRT_DESIGN_REPAIR`). OpenROAD tetap memeriksa dan memperbaiki pelanggaran antena pada jalur terdampak, sementara tahap heuristik ekstra yang memasang ribuan dioda dilewati.

Pada Sky130a, *resizer* memakai sudut lambat, tipikal, dan cepat. Sudut lambat memakai estimasi RC kawat konservatif pada `LAYERS_RC` (kΩ/µm dan pF/µm) karena estimasi awal mengecilkan beban jalur panjang. Nilai tersebut hanya memandu optimasi; STA pasca-perutean tetap memakai berkas parasitik SPEF hasil ekstraksi pada seluruh sembilan kondisi asli. Margin setup tambahan dan pengecualian sel tunda hanya memengaruhi penempatan serta ukuran sel. Kedua teknologi mempertahankan RTL, periode clock 20 ns, SDC, dan batas pustaka asli.

Pastikan alur selesai tanpa galat dan `check_signoff.py` lulus untuk kedua teknologi. Skrip pemeriksa membaca metrik akhir termasuk fanout dan jumlah net tak teranotasi tersaring di setiap kondisi, serta memeriksa setelan clock/desain, keberadaan GDS, hasil perutean, antena, DRC, LVS, dan XOR.

Perintah terakhir memakai Icarus Verilog beserta model sel PDK dari masing-masing run lokal. Testbench menggerakkan netlist hasil perutean dan RTL dengan 289 vektor yang sama lalu mencocokkan setiap keluaran pada tepi turun clock. Testbench RTL sekaligus mencocokkan prediksi dan skor dengan model acuan. Simulasi ini bersifat fungsional tanpa waktu tunda SDF; gunakan STA pasca-perutean untuk hasil pewaktuan.

## 3. Memeriksa atau mereproduksi implementasi awal

Jalankan dari akar repositori. Dengan KLayout di `PATH`, buka langsung tata letak tersimpan. [Detail Sky130a](../docs/images/sky130a_detail.png) menampilkan area 31,2 × 32 µm.

```bash
klayout librelane/signoff_sky130a/ecg_cnn_core.gds
klayout librelane/signoff_ihp_sg13g2/ecg_cnn_core.gds
```

Untuk run awal baru, gunakan lingkungan LibreLane v3.0.17 dengan PDK terkait dan biarkan LibreLane membuat direktori keluaran baru (tag awal: `t10_sky130a_final` dan `t13_ihp_sg13g2_v1`):

```bash
python3 tb/verify.py
librelane --pdk sky130A librelane/config.json
librelane --pdk ihp-sg13g2 librelane/config.json
```

## 4. Peta bukti signoff awal

Jalur di bawah relatif terhadap `librelane/runs/<tag>/`. Nomor langkah bisa bergeser; STA pasca-perutean berada di langkah 57 untuk Sky130a dan langkah 56 untuk IHP. Arsip penyerahan menyertakan direktori keluaran `final/`. Repositori menyimpan [pilihan bukti Sky130a awal](signoff_sky130a/) dan [pilihan bukti IHP awal](signoff_ihp_sg13g2/) dari kedua run tersebut.

| Pertanyaan | Keluaran run | Salinan repositori |
|---|---|---|
| Berapa jumlah sel hasil sintesis? | `*-yosys-synthesis/reports/stat.rpt` | `yosys_stat.rpt` |
| Apa yang berubah setelah penempatan & perutean? | `*-openroad-staprepnr/`, `*-openroad-stapostpnr/` | `sta_prepnr_summary.rpt`, `sta_postpnr_summary.rpt` |
| Net mana yang melanggar batas fanout? | `*-openroad-stapostpnr/<corner>/checks.rpt` | `checks_nom.rpt` di tiap folder |
| Apa yang membatasi setup pada 50 MHz? | `*-openroad-stapostpnr/<corner>/max.rpt` | `sta_nom_ss_top5.rpt`, `sta_nom_slow_top1.rpt`, ringkasan semua kondisi |
| Berapa estimasi daya aktif? | `*-openroad-stapostpnr/<corner>/power.rpt` | `power_nom_tt.rpt`, `power_nom_typ.rpt` |
| Apakah geometri dan konektivitas lulus? | `*-magic-drc/`, `*-klayout-drc/`, `*-netgen-lvs/`, `*-klayout-xor/` | `manufacturability.rpt`, `klayout_drc.json`, `netgen_lvs.rpt`, `metrics.json` |
| Tata letak dan angka mana yang dibandingkan? | `final/gds/ecg_cnn_core.gds`, `final/metrics.json` | `ecg_cnn_core.gds`, `metrics.json` |

[Analisis log](../docs/log_analysis.md) memisahkan pemeriksaan geometri, pewaktuan, dan batas kelistrikan. Alur awal menyelesaikan 78 tahap aktif pada Sky130a dan 77 pada IHP. Selalu periksa semua kondisi STA serta laporan fanout sebelum menarik kesimpulan dari run yang selesai.
