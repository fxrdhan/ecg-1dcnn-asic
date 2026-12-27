#!/usr/bin/env python3
"""Pelatihan 1D-CNN MIT-BIH, kuantisasi INT8 bit-exact, dan ekspor bobot/vektor RTL & FPGA.

Penulis: Dio Al Iqbal Framoko (101032400060)
"""

from __future__ import annotations

import argparse
import csv
import json
import re
from pathlib import Path

import numpy as np
import torch
import wfdb
from scipy.signal import butter, filtfilt

REPO = Path(__file__).resolve().parents[2]
PKG = REPO / "src" / "ecg_weights_pkg.sv"
OUT = REPO / "tb" / "golden" / "out"
IMG = REPO / "docs" / "images"

FS_IN, DECIM = 360, 4                 # Desimasi 360 Hz -> 90 Hz
PRE, POST = 12, 20                    # Jendela [c-12, c+20) = 32 sampel (~356 ms)
INPUT_LEN, FILTERS, KERNEL, POOL, CLASSES = 32, 4, 5, 7, 2

# Pembagian rekaman DS1/DS2 (de Chazal et al., 2004; 4 rekaman pacu dikecualikan)
DS1 = [101, 106, 108, 109, 112, 114, 115, 116, 118, 119, 122, 124, 201, 203,
       205, 207, 208, 209, 215, 220, 223, 230]
DS2 = [100, 103, 105, 111, 113, 117, 121, 123, 200, 202, 210, 212, 213, 214,
       219, 221, 222, 228, 231, 232, 233, 234]

# Pemetaan kelas AAMI: N -> 0 (Normal), S/V/F -> 1 (Aritmia), Q dibuang
AAMI = {**{s: 0 for s in "NLRej"}, **{s: 1 for s in "AaJS"}, **{s: 1 for s in "VE"}, "F": 1}


def read_atr(stem: str):
    """Baca anotasi WFDB dengan dukungan API versi lama maupun baru."""
    if hasattr(wfdb, "read_annotations"):
        return wfdb.read_annotations(stem, annotator="atr")
    return wfdb.rdann(stem, "atr")


# --- Prapemrosesan data MIT-BIH ---
def load_record(data_dir: Path, rec: int) -> tuple[np.ndarray, np.ndarray, list[int]]:
    """Muat satu rekaman MLII MIT-BIH, tapis lolos-pita, turunkan ke 90 Hz, lalu kuantisasi ke INT8."""
    stem = str(data_dir / str(rec))
    if hasattr(wfdb, "read_record"):
        r = wfdb.read_record(stem, layout="uniform")
        names = [ch.logical.name for ch in r.metadata.channels]
        samples = r.signals.values
    else:
        r = wfdb.rdrecord(stem)
        names, samples = r.sig_name, r.p_signal
    ann = read_atr(stem)
    ch = names.index("MLII")
    b, a = butter(2, [0.5, 35.0], btype="band", fs=FS_IN)
    sig = filtfilt(b, a, samples[:, ch])[::DECIM]

    beats, labels, idx = [], [], []
    for k, (pos, sym) in enumerate(zip(ann.sample, ann.symbol)):
        if sym not in AAMI:
            continue
        c = int(round(pos / DECIM))
        if c - PRE < 0 or c + POST > len(sig):
            continue
        w = sig[c - PRE:c + POST]
        peak = np.max(np.abs(w))
        if peak <= 0:
            continue
        beats.append(np.clip(np.round(w * 127.0 / peak), -128, 127).astype(np.int8))
        labels.append(AAMI[sym])
        idx.append(k)
    return np.array(beats), np.array(labels, dtype=np.int64), idx


def load_split(data_dir: Path, recs: list[int]):
    xs, ys, meta = [], [], []
    for rec in recs:
        x, y, idx = load_record(data_dir, rec)
        xs.append(x)
        ys.append(y)
        meta += [(rec, i) for i in idx]
    return np.concatenate(xs), np.concatenate(ys), meta


# --- Model floating-point (PyTorch) ---
class EcgCnn(torch.nn.Module):
    """Arsitektur 1D-CNN ringkas: Conv1d(1->4, k=5) -> ReLU -> MaxPool1d(7) -> Linear(16->2)."""

    def __init__(self) -> None:
        super().__init__()
        self.conv = torch.nn.Conv1d(1, FILTERS, KERNEL)
        self.pool = torch.nn.MaxPool1d(POOL)
        self.fc = torch.nn.Linear(FILTERS * (INPUT_LEN - KERNEL + 1) // POOL, CLASSES)

    def forward(self, x: torch.Tensor) -> torch.Tensor:
        h = self.pool(torch.relu(self.conv(x)))          # Bentuk (N, 4, 4)
        return self.fc(h.flatten(1))                     # Urutan fitur = filter*4 + bin (sesuai RTL)


def train(xtr, ytr, xva, yva, epochs: int, seed: int):
    """Latih 1D-CNN float dengan cross-entropy berbobot kelas dan simpan akurasi berimbang validasi terbaik."""
    torch.manual_seed(seed)
    model = EcgCnn()
    counts = np.bincount(ytr, minlength=2)
    weight = torch.tensor(counts.sum() / (2.0 * counts), dtype=torch.float32)
    loss_fn = torch.nn.CrossEntropyLoss(weight=weight)
    opt = torch.optim.Adam(model.parameters(), lr=1e-2)
    sched = torch.optim.lr_scheduler.CosineAnnealingLR(opt, epochs)

    xt = torch.tensor(xtr[:, None, :] / 127.0, dtype=torch.float32)
    yt = torch.tensor(ytr)
    xv = torch.tensor(xva[:, None, :] / 127.0, dtype=torch.float32)

    best, best_state, hist = -1.0, None, []
    for ep in range(epochs):
        model.train()
        perm = torch.randperm(len(xt))
        tot = 0.0
        for i in range(0, len(xt), 256):
            b = perm[i:i + 256]
            opt.zero_grad()
            loss = loss_fn(model(xt[b]), yt[b])
            loss.backward()
            opt.step()
            tot += loss.item() * len(b)
        sched.step()
        model.eval()
        with torch.no_grad():
            pv = model(xv).argmax(1).numpy()
        bal = balanced_acc(yva, pv)
        hist.append((ep + 1, tot / len(xt), bal))
        if bal > best:
            best, best_state = bal, {k: v.clone() for k, v in model.state_dict().items()}
    model.load_state_dict(best_state)
    return model, hist


# --- Kuantisasi dan inferensi integer bit-exact (Jacob et al., CVPR 2018) ---
def quantize(model: EcgCnn, xcal: np.ndarray) -> dict:
    """Kalibrasi bobot simetris INT8 serta skala fixed-point (CONV_MULT, CONV_SHIFT)."""
    w1 = model.conv.weight.detach().numpy()[:, 0, :]      # (4, 5)
    b1 = model.conv.bias.detach().numpy()
    w2 = model.fc.weight.detach().numpy()                 # (2, 16)
    b2 = model.fc.bias.detach().numpy()

    s_x = 1.0 / 127.0
    s_w1 = np.abs(w1).max() / 127.0
    w1_q = np.clip(np.round(w1 / s_w1), -127, 127).astype(np.int64)
    b1_q = np.round(b1 / (s_x * s_w1)).astype(np.int64)

    # Skala aktivasi dari himpunan kalibrasi DS1 (persentil 99,9%)
    acc = conv_acc(xcal, w1_q, b1_q)
    a = np.maximum(acc * s_x * s_w1, 0.0)
    s_a = max(np.percentile(a.max(axis=(1, 2)), 99.9), 1e-6) / 127.0

    m = s_x * s_w1 / s_a
    shift = 0
    while shift < 31 and round(m * 2 ** (shift + 1)) <= 0xFFFF:
        shift += 1
    mult = int(round(m * 2 ** shift))
    assert 0 < mult <= 0xFFFF, "requantizer scale out of range"

    s_w2 = np.abs(w2).max() / 127.0
    w2_q = np.clip(np.round(w2 / s_w2), -127, 127).astype(np.int64)
    b2_q = np.round(b2 / (s_a * s_w2)).astype(np.int64)
    return dict(w1_q=w1_q, b1_q=b1_q, w2_q=w2_q, b2_q=b2_q, mult=mult, shift=shift,
                s_x=s_x, s_w1=float(s_w1), s_a=float(s_a), s_w2=float(s_w2), m=float(m))


def conv_acc(x: np.ndarray, w1_q: np.ndarray, b1_q: np.ndarray) -> np.ndarray:
    win = np.lib.stride_tricks.sliding_window_view(x.astype(np.int64), KERNEL, axis=1)  # (N, 28, 5)
    return np.einsum("npk,fk->nfp", win, w1_q) + b1_q[None, :, None]                   # (N, 4, 28)


def int_infer(x: np.ndarray, q: dict) -> tuple[np.ndarray, np.ndarray]:
    """Jalankan inferensi vektor INT8/INT32 yang identik bit-exact dengan src/ecg_cnn_core.sv."""
    acc = conv_acc(x, q["w1_q"], q["b1_q"])
    prod = acc * q["mult"]
    sh = (prod + (1 << (q["shift"] - 1))) >> q["shift"] if q["shift"] else prod
    a_q = np.clip(sh, 0, 127)                                        # ReLU + INT8 saturation
    n = len(x)
    feats = a_q.reshape(n, FILTERS, -1, POOL).max(axis=3).reshape(n, -1)   # (N, 16)
    scores = feats @ q["w2_q"].T + q["b2_q"][None, :]
    assert np.abs(scores).max() < 2 ** 31
    pred = (scores[:, 1] > scores[:, 0]).astype(np.int64)
    return pred, scores


# --- Metrik evaluasi ---
def confusion(y, p):
    """Hitung matriks kebingungan 2x2 [[TN, FP], [FN, TP]]."""
    return [[int(np.sum((y == a) & (p == b))) for b in (0, 1)] for a in (0, 1)]


def balanced_acc(y, p):
    """Hitung akurasi berimbang (rata-rata sensitivitas dan spesifisitas)."""
    (tn, fp), (fn, tp) = confusion(y, p)
    return 0.5 * (tp / max(tp + fn, 1) + tn / max(tn + fp, 1))


def report(y, p, sym_groups=None) -> dict:
    """Susun ringkasan akurasi, sensitivitas, spesifisitas, PPV, dan recall per kelas AAMI."""
    (tn, fp), (fn, tp) = confusion(y, p)
    d = dict(accuracy=(tp + tn) / len(y), sensitivity=tp / max(tp + fn, 1),
             specificity=tn / max(tn + fp, 1), ppv=tp / max(tp + fp, 1),
             balanced_accuracy=balanced_acc(y, p), confusion=[[tn, fp], [fn, tp]])
    if sym_groups is not None:
        d["recall_by_aami"] = {k: float(np.mean(p[m] == (0 if k == "N" else 1))) if m.any() else None
                               for k, m in sym_groups.items()}
    return {k: (round(v, 4) if isinstance(v, float) else v) for k, v in d.items()}


def aami_groups(data_dir: Path, meta) -> dict:
    groups = {"N": [], "S": [], "V": [], "F": []}
    cache = {}
    for rec, i in meta:
        if rec not in cache:
            cache[rec] = read_atr(str(data_dir / str(rec))).symbol
        s = cache[rec][i]
        g = "N" if s in "NLRej" else "S" if s in "AaJS" else "V" if s in "VE" else "F"
        for k in groups:
            groups[k].append(g == k)
    return {k: np.array(v) for k, v in groups.items()}


# --- Ekspor bobot RTL, CSV uji, dan grafik ---
def sv_lit(v: int, width: int) -> str:
    """Format bilangan bulat ke literal bertanda SystemVerilog."""
    return f"{'-' if v < 0 else ' '}{width}'sd{abs(int(v))}"


def export_pkg(q: dict) -> None:
    """Tulis skala kuantisasi, bobot, dan bias terlatih ke src/ecg_weights_pkg.sv."""
    text = PKG.read_text()

    def sub_line(pattern: str, value: str, text: str) -> str:
        new, n = re.subn(pattern, lambda m: m.group(1) + value + ";", text, count=1, flags=re.M)
        assert n == 1, pattern
        return new

    text = sub_line(r"^(\s*localparam\s+logic\s*\[MULT_W-1:0\]\s+CONV_MULT\s*=\s*)[^;]+;", f"16'd{q['mult']}", text)
    text = sub_line(r"^(\s*localparam\s+logic\s*\[SHIFT_W-1:0\]\s+CONV_SHIFT\s*=\s*)[^;]+;", f"5'd{q['shift']}", text)
    for f in range(FILTERS):
        for k in range(KERNEL):
            text = sub_line(rf"^(\s*5'b{f:02b}_{k:03b}:\s*get_conv_weight\s*=\s*)[^;]+;", sv_lit(q["w1_q"][f, k], 8), text)
        text = sub_line(rf"^(\s*2'd{f}:\s*get_conv_bias\s*=\s*)[^;]+;", sv_lit(q["b1_q"][f], 32), text)
    for c in range(CLASSES):
        for i in range(16):
            text = sub_line(rf"^(\s*5'b{c}_{i:04b}:\s*get_fc_weight\s*=\s*)[^;]+;", sv_lit(q["w2_q"][c, i], 8), text)
        text = sub_line(rf"^(\s*1'b{c}:\s*get_fc_bias\s*=\s*)[^;]+;", sv_lit(q["b2_q"][c], 32), text)

    scale = q["mult"] / (1 << q["shift"])
    text = re.sub(r"//   Real scale .*",
                  f"//   Real scale {q['m']:.9f}, RTL scale {q['mult']} / 2^{q['shift']} = {scale:.9f} (rounded)",
                  text)
    PKG.write_text(align_cases(text), newline="\n")   # Akhiran LF agar konsisten lintas OS


def align_cases(text: str) -> str:
    """Ratakan kanan literal di setiap tabel get_* agar tanda minus sejajar rapi."""
    pat = re.compile(r"^(\s*\S+:\s*(get_\w+)\s*=)\s*([^;]+);", re.M)
    width: dict = {}
    for m in pat.finditer(text):
        width[m.group(2)] = max(width.get(m.group(2), 0), len(m.group(3).strip()))
    return pat.sub(lambda m: f"{m.group(1)} {m.group(3).strip().rjust(width[m.group(2)])};", text)


def write_csv(path: Path, rows) -> None:
    with path.open("w", newline="") as f:
        csv.writer(f, lineterminator="\n").writerows(rows)


def plots(hist, cm, xte, yte, _pred=None) -> None:
    """Simpan kurva pelatihan, matriks kebingungan INT8 DS2, dan contoh detak ke docs/images/."""
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    IMG.mkdir(parents=True, exist_ok=True)
    ep, loss, bal = zip(*hist)
    fig, ax = plt.subplots(figsize=(6, 3.2))
    ax.plot(ep, loss, label="train loss")
    ax2 = ax.twinx()
    ax2.plot(ep, bal, color="tab:orange", label="val balanced acc")
    ax.set_xlabel("epoch")
    ax.set_ylabel("loss")
    ax2.set_ylabel("balanced accuracy")
    h1, l1 = ax.get_legend_handles_labels()
    h2, l2 = ax2.get_legend_handles_labels()
    ax2.legend(h1 + h2, l1 + l2, loc="upper right")
    fig.tight_layout()
    fig.savefig(IMG / "golden_training_curve.png", dpi=150)
    plt.close(fig)

    fig, ax = plt.subplots(figsize=(3.6, 3.2))
    ax.imshow(cm, cmap="Blues")
    for i in range(2):
        for j in range(2):
            ax.text(j, i, f"{cm[i][j]:,}", ha="center", va="center",
                    color="white" if cm[i][j] > np.max(cm) / 2 else "#102940",
                    fontsize=15, fontweight="bold")
    ax.set_xticks([0, 1], ["Normal", "Arrhythmia"])
    ax.set_yticks([0, 1], ["Normal", "Arrhythmia"])
    ax.set_xlabel("INT8 prediction")
    ax.set_ylabel("ground truth")
    ax.set_title("DS2 (22 test records)")
    fig.tight_layout()
    fig.savefig(IMG / "golden_confusion_int8_ds2.png", dpi=150)
    plt.close(fig)

    fig, axs = plt.subplots(1, 2, figsize=(7, 2.8), sharey=True)
    for lab, a in zip((0, 1), axs):
        for i in np.where(yte == lab)[0][:40]:
            a.plot(xte[i], alpha=0.25, color="tab:blue" if lab == 0 else "tab:red")
        a.set_title("Normal" if lab == 0 else "Arrhythmia")
        a.set_xlabel("sample (90 Hz)")
    axs[0].set_ylabel("INT8 amplitude")
    fig.tight_layout()
    fig.savefig(IMG / "golden_example_beats.png", dpi=150)
    plt.close(fig)


# --- Alur utama pelatihan, kuantisasi, dan ekspor ---
def main() -> None:
    """Jalankan pelatihan DS1, evaluasi float vs INT8 pada DS2, dan ekspor artefak proyek."""
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--data", type=Path, required=True, help="Folder rekaman MIT-BIH (.dat/.hea/.atr)")
    ap.add_argument("--epochs", type=int, default=40)
    ap.add_argument("--seed", type=int, default=2026)
    ap.add_argument("--no-export", action="store_true", help="Cetak metrik saja tanpa menimpa berkas proyek")
    args = ap.parse_args()

    rng = np.random.default_rng(args.seed)
    x1, y1, m1 = load_split(args.data, DS1)
    x2, y2, m2 = load_split(args.data, DS2)
    print(f"DS1: {len(y1)} beats ({y1.sum()} arrhythmia) | DS2: {len(y2)} beats ({y2.sum()} arrhythmia)")

    # Validasi menggunakan 4 rekaman terpisah dari DS1
    val_recs = {207, 215, 220, 223}
    vm = np.array([r in val_recs for r, _ in m1])
    model, hist = train(x1[~vm], y1[~vm], x1[vm], y1[vm], args.epochs, args.seed)

    with torch.no_grad():
        pf = model(torch.tensor(x2[:, None, :] / 127.0, dtype=torch.float32)).argmax(1).numpy()
    q = quantize(model, x1)
    pi, scores = int_infer(x2, q)
    groups = aami_groups(args.data, m2)
    pi_tr, _ = int_infer(x1, q)

    metrics = {
        "dataset": "MIT-BIH Arrhythmia (mitdb), lead MLII, DS1->DS2 record split (201 and 202 share a subject), paced records excluded",
        "classes": "0 = Normal (AAMI N), 1 = Arrhythmia (AAMI S+V+F)",
        "beats": {"ds1": int(len(y1)), "ds1_arrhythmia": int(y1.sum()), "ds2": int(len(y2)), "ds2_arrhythmia": int(y2.sum())},
        "float_ds2": report(y2, pf, groups),
        "int8_ds2": report(y2, pi, groups),
        "int8_ds1": report(y1, pi_tr),
        "float_int8_agreement_ds2": round(float(np.mean(pf == pi)), 4),
        "quant": {k: (v.tolist() if isinstance(v, np.ndarray) else v) for k, v in q.items()},
        "epochs": args.epochs, "seed": args.seed,
    }
    print(json.dumps({k: metrics[k] for k in ("float_ds2", "int8_ds2", "float_int8_agreement_ds2")}, indent=2))
    print(f"CONV_MULT={q['mult']} CONV_SHIFT={q['shift']} (M={q['m']:.6e})")

    if args.no_export:
        return
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / "metrics.json").write_text(json.dumps(metrics, indent=2) + "\n", newline="\n")

    # Pilih 120 detak DS2 seimbang (60 Normal + 60 Aritmia) untuk testbench RTL
    sel = np.concatenate([rng.choice(np.where(y2 == c)[0], 60, replace=False) for c in (0, 1)])
    write_csv(OUT / "test_beats.csv",
              [["# label", "record", "s0..s31 (INT8)"]] +
              [[int(y2[i]), m2[i][0], *map(int, x2[i])] for i in sel])

    # Pilih 16 detak demo FPGA (8 Normal + 8 Aritmia terklasifikasi benar, sebisa mungkin beda rekaman)
    demo, info = [], [["label", "record", "ann_index", "pred", "score_normal", "score_arrhythmia"]]
    for c in (0, 1):
        ok = np.where((y2 == c) & (pi == c))[0]
        rng.shuffle(ok)
        used, picked = set(), []
        for i in ok:
            if m2[i][0] not in used:
                used.add(m2[i][0])
                picked.append(i)
            if len(picked) == 8:
                break
        for i in ok:
            if len(picked) == 8:
                break
            if i not in picked:
                picked.append(i)
        for i in picked:
            demo.append([int(c), *map(int, x2[i])])
            info.append([int(c), m2[i][0], m2[i][1], int(pi[i]), int(scores[i, 0]), int(scores[i, 1])])
    write_csv(OUT / "demo16.csv", demo)
    write_csv(OUT / "demo16_info.csv", info)

    plots(hist, metrics["int8_ds2"]["confusion"], x2, y2, pi)

    export_pkg(q)
    # Cek silang paket RTL hasil ekspor memakai model acuan mandiri pada 3.000 detak DS2
    import sys
    sys.path.insert(0, str(Path(__file__).parent))
    from ecg_ref_model import Model
    ref = Model.from_pkg()
    chk = rng.choice(len(x2), 3000, replace=False)
    bad = sum(ref.infer(list(map(int, x2[i]))) != (int(pi[i]), int(scores[i, 0]), int(scores[i, 1])) for i in chk)
    print(f"exported {PKG.relative_to(REPO)}; ref-model cross-check on 3000 DS2 beats: {bad} mismatches")
    assert bad == 0


if __name__ == "__main__":
    main()
