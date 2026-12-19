#!/usr/bin/env python3
"""Bit-exact integer reference model of ecg_cnn_core (docs/spec.md).

Reads the architecture constants and the constant weight/bias lookup tables
straight from src/ecg_weights_pkg.sv, so the model always matches whatever the
RTL currently synthesizes (placeholder weights today, golden-model-exported weights
later). Pure Python, no third-party dependencies.

Pipeline (identical integer arithmetic to the RTL):
  Conv1D (4 filters, kernel 5, INT32 acc + bias)
  -> requantize: round_half_up(acc * CONV_MULT / 2^CONV_SHIFT), ReLU, INT8 sat
  -> MaxPool1D (window 7) -> 16 INT8 features
  -> FC (2 classes, INT32 acc + bias) -> argmax with strict '>' (np.argmax ties)
"""

from __future__ import annotations

import re
from dataclasses import dataclass
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
PKG = REPO / "src" / "ecg_weights_pkg.sv"


def _sv_int(tok: str) -> int:
    """Parse an SV integer literal such as -8'sd2, 32'sd10, 16'd16384, 5."""
    tok = tok.strip().replace("_", "")
    neg = tok.startswith("-")
    tok = tok.lstrip("-+")
    m = re.fullmatch(r"(?:\d+)?'s?([dhb])([0-9a-fA-F]+)", tok)
    if m:
        base = {"d": 10, "h": 16, "b": 2}[m.group(1)]
        val = int(m.group(2), base)
    else:
        val = int(tok)
    return -val if neg else val


def _function_body(text: str, name: str) -> str:
    m = re.search(rf"function\s+automatic[^;]*\b{name}\s*\((.*?)endfunction", text, re.S)
    if not m:
        raise ValueError(f"{name} not found in {PKG}")
    return m.group(1)


def _case_table(body: str, name: str) -> dict[int, int]:
    table = {}
    for key, val in re.findall(rf"^\s*([0-9]+'[bdh][0-9a-fA-F_]+)\s*:\s*{name}\s*=\s*([-+]?[0-9]+'s?[dhb][0-9a-fA-F_]+)\s*;",
                               body, re.M):
        table[_sv_int(key)] = _sv_int(val)
    return table


@dataclass
class Model:
    input_len: int
    conv_filters: int
    kernel_size: int
    pool_size: int
    num_classes: int
    conv_mult: int
    conv_shift: int
    conv_w: list[list[int]]   # [filter][tap]
    conv_b: list[int]         # [filter]
    fc_w: list[list[int]]     # [class][feature]
    fc_b: list[int]           # [class]

    @property
    def conv_out_len(self) -> int:
        return self.input_len - self.kernel_size + 1

    @property
    def pool_out_len(self) -> int:
        return self.conv_out_len // self.pool_size

    @property
    def fc_in_len(self) -> int:
        return self.conv_filters * self.pool_out_len

    @classmethod
    def from_pkg(cls, pkg: Path = PKG) -> "Model":
        text = pkg.read_text()
        p = {n: int(v) for n, v in re.findall(r"localparam\s+int\s+(\w+)\s*=\s*(\d+)\s*;", text)}
        mult = _sv_int(re.search(r"localparam\s+logic\s*\[[^\]]*\]\s*CONV_MULT\s*=\s*([^;]+);", text).group(1))
        shift = _sv_int(re.search(r"localparam\s+logic\s*\[[^\]]*\]\s*CONV_SHIFT\s*=\s*([^;]+);", text).group(1))

        kern_w = (p["KERNEL_SIZE"] - 1).bit_length()
        fc_addr_w = (p["CONV_FILTERS"] * ((p["INPUT_LEN"] - p["KERNEL_SIZE"] + 1) // p["POOL_SIZE"]) - 1).bit_length()

        cw = _case_table(_function_body(text, "get_conv_weight"), "get_conv_weight")
        cb = _case_table(_function_body(text, "get_conv_bias"), "get_conv_bias")
        fw = _case_table(_function_body(text, "get_fc_weight"), "get_fc_weight")
        fb = _case_table(_function_body(text, "get_fc_bias"), "get_fc_bias")

        m = cls(p["INPUT_LEN"], p["CONV_FILTERS"], p["KERNEL_SIZE"], p["POOL_SIZE"], p["NUM_CLASSES"],
                mult, shift, [], [], [], [])
        m.conv_w = [[cw.get((f << kern_w) | k, 0) for k in range(m.kernel_size)] for f in range(m.conv_filters)]
        m.conv_b = [cb.get(f, 0) for f in range(m.conv_filters)]
        m.fc_w = [[fw.get((c << fc_addr_w) | i, 0) for i in range(m.fc_in_len)] for c in range(m.num_classes)]
        m.fc_b = [fb.get(c, 0) for c in range(m.num_classes)]
        return m

    # ------------------------------------------------------------------
    def requant(self, acc: int, relu: bool = True) -> int:
        prod = acc * self.conv_mult
        if self.conv_shift == 0:
            sh = prod
        else:
            sh = (prod + (1 << (self.conv_shift - 1))) >> self.conv_shift   # arithmetic shift
        if relu and sh < 0:
            return 0
        return max(-128, min(127, sh))

    def features(self, x: list[int]) -> list[int]:
        assert len(x) == self.input_len and all(-128 <= v <= 127 for v in x)
        feats = []
        for f in range(self.conv_filters):
            q = []
            for pos in range(self.conv_out_len):
                acc = self.conv_b[f] + sum(x[pos + k] * self.conv_w[f][k] for k in range(self.kernel_size))
                q.append(self.requant(acc))
            for b in range(self.pool_out_len):
                feats.append(max(q[b * self.pool_size:(b + 1) * self.pool_size]))
        return feats

    def infer(self, x: list[int]) -> tuple[int, int, int]:
        """Returns (pred_class, score_normal, score_arrhythmia)."""
        feats = self.features(x)
        scores = [self.fc_b[c] + sum(a * w for a, w in zip(feats, self.fc_w[c])) for c in range(self.num_classes)]
        pred = 1 if scores[1] > scores[0] else 0
        return pred, scores[0], scores[1]


if __name__ == "__main__":
    m = Model.from_pkg()
    print(f"CONV_MULT={m.conv_mult} CONV_SHIFT={m.conv_shift}")
    print("conv_w", m.conv_w, "conv_b", m.conv_b)
    print("fc_w", m.fc_w, "fc_b", m.fc_b)
    print("zeros ->", m.infer([0] * m.input_len))
