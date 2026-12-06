# Alur ASIC RTL-to-GDSII LibreLane (`T10` & `T11`)

Folder ini menyimpan konfigurasi resmi **LibreLane v3.0.17** untuk menyintesis dan melakukan *place-and-route* modul top-level portabel `ecg_cnn_core` (`src/*.sv`) ke PDK terbuka **SkyWater `sky130A`** (`sky130_fd_sc_hd`), serta dukungan opsional lintas PDK **IHP SG13G2** (`T13`).

---

## 1. Berkas Konfigurasi

- **`librelane/config.json`** — konfigurasi alur *Classic* LibreLane (`USE_SLANG: true`, `CLOCK_PORT: clk`, `CLOCK_PERIOD: 20.0 ns` / 50 MHz, `SYNTH_STRATEGY: AREA 0`, `FP_CORE_UTIL: 45%`, `PL_TARGET_DENSITY_PCT: 55%`, DRC Magic & KLayout aktif, LVS Netgen aktif).
- **`librelane/constraints.sdc`** — *timing constraints* OpenSTA dengan `create_clock` 20 ns (50 MHz), *input/output delay* proporsional, *clock uncertainty*, *derating*, serta `set_false_path` pada *async reset* `rst_n`.

---

## 2. Perintah Eksekusi (macOS Apple Silicon via Nix)

Pastikan `src/ecg_cnn_core.sv` (`T06`, Dio) dan bobot final `src/ecg_weights_pkg.sv` (`T04`, Dio) sudah ter-merge di `main` serta lulus verifikasi `T07`:

### Jalankan Signoff Penuh Sky130a (`T10`)

```bash
nix develop ~/librelane --command librelane --pdk sky130A librelane/config.json
```

### Buka Layout GDSII di KLayout

```bash
nix develop ~/librelane --command librelane --pdk sky130A --last-run --flow OpenInKLayout librelane/config.json
```

### Opsional: Perbandingan Lintas PDK IHP SG13G2 (`T13`)

```bash
nix develop ~/librelane --command librelane --pdk ihp-sg13g2 librelane/config.json
```

---

## 3. Peta Log Penting untuk Analisis Bab VI (`T11` & `D05`)

Setelah run selesai di `librelane/runs/RUN_<timestamp>/`:

| Sumber Analisis | Lokasi Berkas Log / Laporan | Metrik yang Diambil |
| --- | --- | --- |
| **Ringkasan Otomatis** | `final/metrics.json` | Total sel, area die/core, utilisasi, WNS/TNS, total daya, jumlah DRC/LVS |
| **Yosys Synthesis** | `06-yosys-synthesis/reports/stat.rpt` | Rincian jumlah tiap tipe *standard cell* (`nand2`, `nor2`, `inv`, `dfrtp_1`) |
| **OpenSTA Signoff** | `54-openroad-stapostpnr/` | Setup/Hold WNS & TNS, daftar *standard cell* pada *critical path*, Fmax aktual |
| **OpenROAD Power** | `54-openroad-stapostpnr/` & `metrics.json` | *Internal power*, *switching power*, *leakage power*, *total power* (mW) |
| **Magic & KLayout DRC** | `64-magic-drc/` & `66-klayout-drc/` | Verifikasi `0` pelanggaran aturan manufaktur DRC |
| **Netgen LVS** | `70-netgen-lvs/` | Verifikasi kesesuaian netlist skematik terhadap layout fisik GDSII |
| **Hasil Akhir GDSII** | `final/gds/ecg_cnn_core.gds` | Dibuka langsung di KLayout untuk tangkapan layar laporan & demo presentasi |
