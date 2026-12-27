# Paket Verifikasi & Model Acuan Python INT8 (`tb/`)

Direktori ini memuat testbench SystemVerilog otomatis, pipeline pelatihan dan kuantisasi Python INT8, vektor uji tersimpan, artefak gelombang `.vcd`, serta skrip regresi untuk `ecg_cnn_core`.

## Isi Direktori

| Jalur | Fungsi |
|---|---|
| [`verify.py`](verify.py) | Skrip regresi utama (berjalan di direktori sementara terisolasi): meregenerasi dan membandingkan seluruh 6 fixture tersimpan, melint modul mandiri + inti lengkap, menjalankan uji unit (`755/755`) dan integrasi (`289/289` + `+overflow` + 4 uji negatif) di Icarus Verilog maupun Verilator, serta menguji wrapper DE1-SoC (inti asli + stub + uji siklus negatif). |
| [`tb_datapath_unit.sv`](tb_datapath_unit.sv) | Testbench unit jalur data mandiri (`755` pemeriksaan pada `ecg_mac`, `ecg_input_buf`, `ecg_conv_pool`, dan `ecg_fc_argmax`). |
| [`tb_ecg_cnn_core.sv`](tb_ecg_cnn_core.sv) | Testbench integrasi *bit-exact* inti lengkap (`289` detak: 19 terarah, 150 acak berbenih, 120 detak MIT-BIH DS2), memeriksa `pred_class`, `score_normal`, `score_arrhythmia`, jeda masukan (*stall*), abaikan `start` saat sibuk, mulai ulang dari `ST_DONE`, pemulihan reset asinkron, dan limpahan `+overflow` modulo 65.536. |
| [`tb_asic_netlist.sv`](tb_asic_netlist.sv) | Harness ekuivalensi netlist gate-level pasca-perutean yang dipanggil oleh [`librelane/verify_netlist.py`](../librelane/verify_netlist.py) untuk membandingkan netlist hasil perutean Sky130a dan IHP SG13G2 terhadap RTL pada seluruh 289 detak (184.904 siklus, 0 galat, tanpa SDF). |
| [`verify_ds2.py`](verify_ds2.py) / [`verify_ds2.cpp`](verify_ds2.cpp) | Harness Verilator tambahan yang mengalirkan seluruh **49.696** detak MIT-BIH DS2 (22 rekaman) melalui `ecg_cnn_core` dan memeriksa kecocokan *bit-exact* kelas, kedua skor `INT32`, serta latensi 628 siklus terhadap NumPy. |
| [`golden/`](golden/) | Skrip prapemrosesan MIT-BIH, pelatihan PyTorch, kuantisasi INT8, dan ekspor (`train_golden.py`, `ecg_ref_model.py`, `gen_core_vectors.py`), beserta keluaran tersimpan di `golden/out/` (`metrics.json`, `test_beats.csv`, `demo16.csv`, `demo16_info.csv`). |
| [`vectors/`](vectors/) | Vektor integrasi 289 detak yang tersimpan di repositori (`core_inputs.hex`, `core_expected.hex`, `core_meta.txt`). |
| [`datapath_unit.vcd`](datapath_unit.vcd) & [`tb_ecg_cnn_core.vcd`](tb_ecg_cnn_core.vcd) | Rekaman gelombang untuk diperiksa di Surfer (lihat cap waktu di [`docs/evidence/README.md`](../docs/evidence/README.md)). |
| [`requirements.txt`](requirements.txt) | Dependensi Python untuk pelatihan MIT-BIH dan verifikasi seluruh DS2 (`wfdb`, `torch`, `numpy`, `scipy`, `matplotlib`, dll.). |

## Perintah Cepat

Jalankan dari akar repositori:

```bash
# Regresi penuh RTL + wrapper (tanpa perlu mengunduh MIT-BIH)
python3 tb/verify.py

# Bangkitkan ulang gelombang VCD ke direktori bersih
python3 tb/verify.py --waves /tmp/apsisdig-waves

# Uji Verilator tambahan pada seluruh 49.696 detak DS2 (perlu MIT-BIH v1.0.0 di $MITDB)
python3 tb/verify_ds2.py --data "$MITDB"
```

Untuk melatih ulang model *floating-point*/INT8 dari rekaman mentah MIT-BIH dan membangkitkan ulang `src/ecg_weights_pkg.sv`, `tb/vectors/`, serta ROM FPGA 16 detak, lihat [`docs/spec.md#regenerasi-fixture-final`](../docs/spec.md#regenerasi-fixture-final).
