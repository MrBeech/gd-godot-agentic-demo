#!/usr/bin/env python3
"""MOTE -- score synthesis.

Synthesises the complete 84 s soundtrack (120 BPM, E minor -> G major) from a
written score with nothing but numpy, and exports

  assets/mote.ogg      the stereo master
  assets/score.json    sample-exact musical events + 60 fps band envelopes

Every oscillator is additive (band-limited by construction); filters are
per-harmonic gain curves, so "filter sweeps" never alias and need no IIR code.
Reverb is an FFT convolution with a synthetic stereo impulse response.

Usage:  python3 pipeline/compose.py            (run from the entry folder)
"""
from __future__ import annotations

import json
import os
import subprocess
import sys
import tempfile
import wave

import numpy as np

SR = 44100
BPM = 120.0
BEAT = 60.0 / BPM
BAR = 4 * BEAT
BARS = 40
TAIL = 4.0
TOTAL = BARS * BAR + TAIL
N = int(TOTAL * SR)
PI2 = 2.0 * np.pi
rng = np.random.default_rng(52)

HERE = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.normpath(os.path.join(HERE, "..", "assets"))


def hz(m: float) -> float:
    return 440.0 * 2.0 ** ((m - 69.0) / 12.0)


def at(bar: float, beat: float = 0.0) -> float:
    return bar * BAR + beat * BEAT


# ----------------------------------------------------------------- primitives
def bus() -> np.ndarray:
    return np.zeros((N, 2))


def put(dst: np.ndarray, t0: float, sig: np.ndarray, gain: float = 1.0, pan: float = 0.0) -> None:
    i = int(round(t0 * SR))
    if i >= N or i < 0:
        return
    n = min(len(sig), N - i)
    a = (pan + 1.0) * np.pi / 4.0
    dst[i:i + n, 0] += sig[:n] * (gain * np.cos(a) * 1.4142)
    dst[i:i + n, 1] += sig[:n] * (gain * np.sin(a) * 1.4142)


def adsr(n: int, a: float, d: float, s: float, r: float) -> np.ndarray:
    e = np.full(n, s)
    na, nd, nr = max(1, int(a * SR)), max(1, int(d * SR)), max(1, int(r * SR))
    na = min(na, n)
    e[:na] = np.linspace(0.0, 1.0, na)
    nd = min(nd, n - na)
    if nd > 0:
        e[na:na + nd] = np.linspace(1.0, s, nd)
    nr = min(nr, n)
    e[n - nr:] *= np.linspace(1.0, 0.0, nr)
    return e


def edge(sig: np.ndarray, ms: float = 4.0) -> np.ndarray:
    k = min(len(sig) // 2, int(ms * 0.001 * SR))
    if k > 0:
        sig[-k:] *= np.linspace(1.0, 0.0, k)
    return sig


def saw(freq: float, dur: float, fc, res: float = 0.0, cents: float = 0.0,
        odd: bool = False, rand_phase: bool = True, vib: float = 0.0, kmax: int = 64) -> np.ndarray:
    """Additive sawtooth through a 24 dB/oct 'filter' expressed as harmonic gains."""
    n = int(dur * SR)
    t = np.arange(n) / SR
    f = freq * 2.0 ** (cents / 1200.0)
    ph = PI2 * f * t
    if vib > 0.0:
        ph = ph - (f * vib / 5.3) * np.cos(PI2 * 5.3 * t) * np.clip(t / 0.25, 0.0, 1.0)
    fc = np.broadcast_to(np.asarray(fc, dtype=float), (n,)) if np.ndim(fc) else float(fc)
    fc_top = float(np.max(fc))
    out = np.zeros(n)
    kmax = min(kmax, int(SR * 0.45 / f))
    for k in range(1, kmax + 1):
        if odd and k % 2 == 0:
            continue
        fk = k * f
        if fk > 3.4 * fc_top and k > 1:
            break
        g = 1.0 / (1.0 + (fk / fc) ** 4)
        if res > 0.0:
            g = g + res * np.exp(-(((fk - fc) / (0.22 * fc)) ** 2))
        p0 = rng.uniform(0, PI2) if rand_phase else 0.0
        out += np.sin(k * ph + p0) * (g / k)
    return out


def band_noise(n: int, lo: float, hi: float, slope: float = 0.25) -> np.ndarray:
    x = rng.standard_normal(n)
    X = np.fft.rfft(x)
    fr = np.fft.rfftfreq(n, 1.0 / SR)
    g = 1.0 / (1.0 + (lo / np.maximum(fr, 1.0)) ** 6) / (1.0 + (fr / hi) ** 6)
    y = np.fft.irfft(X * g, n)
    return y / (np.max(np.abs(y)) + 1e-9)


def stft_filter(x: np.ndarray, gain_fn, win: int = 2048, hop: int = 512) -> np.ndarray:
    """Time-varying filter: gain_fn(time_sec, freqs) -> spectral gain."""
    w = np.hanning(win)
    pad = np.concatenate([np.zeros(win), x, np.zeros(win)])
    out = np.zeros_like(pad)
    fr = np.fft.rfftfreq(win, 1.0 / SR)
    for i in range(0, len(pad) - win, hop):
        tt = (i - win / 2) / SR
        seg = np.fft.rfft(pad[i:i + win] * w)
        out[i:i + win] += np.fft.irfft(seg * gain_fn(tt, fr), win) * w
    return out[win:win + len(x)] * (hop / (win * 0.375))


# ---------------------------------------------------------------- instruments
def kick(dur=0.5, f0=46.0, f1=165.0, tp=0.032, ta=0.17, click=0.45, drive=1.7) -> np.ndarray:
    n = int(dur * SR)
    t = np.arange(n) / SR
    f = f0 + (f1 - f0) * np.exp(-t / tp)
    s = np.sin(PI2 * np.cumsum(f) / SR) * np.exp(-t / ta)
    s += click * band_noise(n, 1800, 9000) * np.exp(-t / 0.004)
    return edge(np.tanh(s * drive) / np.tanh(drive), 8)


def snare(dur=0.4, clap=True) -> np.ndarray:
    n = int(dur * SR)
    t = np.arange(n) / SR
    tone = np.sin(PI2 * (186 * t + 0.9 * (1 - np.exp(-t / 0.018)))) * np.exp(-t / 0.075) * 0.55
    nz = band_noise(n, 1100, 9500) * np.exp(-t / 0.115)
    if clap:
        for d in (0.011, 0.023):
            k = int(d * SR)
            nz[k:] += 0.5 * band_noise(n - k, 1300, 6000) * np.exp(-t[:n - k] / 0.03)
    return edge(np.tanh((tone + 0.85 * nz) * 1.4), 6)


def hat(tau=0.028, dur=0.12) -> np.ndarray:
    n = int(dur * SR)
    return edge(band_noise(n, 7500, 17000) * np.exp(-np.arange(n) / (tau * SR)))


def rim() -> np.ndarray:
    n = int(0.09 * SR)
    t = np.arange(n) / SR
    s = (np.sin(PI2 * 830 * t) + 0.6 * np.sin(PI2 * 1730 * t)) * np.exp(-t / 0.016)
    return edge(s + 0.5 * band_noise(n, 3000, 9000) * np.exp(-t / 0.003))


def crash(dur=2.6, tau=0.85) -> np.ndarray:
    n = int(dur * SR)
    t = np.arange(n) / SR
    s = band_noise(n, 3200, 16000) * np.exp(-t / tau)
    for f in (3170.0, 4410.0, 5230.0, 6890.0, 8120.0):
        s += 0.06 * np.sin(PI2 * f * t + rng.uniform(0, 6)) * np.exp(-t / (tau * 0.6))
    return edge(s, 20)


def impact(dur=3.0) -> np.ndarray:
    n = int(dur * SR)
    t = np.arange(n) / SR
    f = 31.0 + 60.0 * np.exp(-t / 0.09)
    s = np.sin(PI2 * np.cumsum(f) / SR) * np.exp(-t / 0.7)
    s += 0.35 * band_noise(n, 200, 3000) * np.exp(-t / 0.12)
    return edge(np.tanh(s * 1.5), 30)


def riser(dur: float, f_lo=250.0, f_hi=9000.0) -> np.ndarray:
    n = int(dur * SR)
    x = rng.standard_normal(n)

    def g(tt, fr):
        u = np.clip(tt / dur, 0.0, 1.0)
        fc = f_lo * (f_hi / f_lo) ** u
        return np.exp(-(np.log2(np.maximum(fr, 20.0) / fc) / 0.55) ** 2)

    y = stft_filter(x, g)
    u = np.arange(n) / n
    y *= u ** 2.2
    # pitched layer
    f = 110.0 * 2.0 ** (u * 3.0)
    ph = PI2 * np.cumsum(f) / SR
    tone = sum(np.sin(k * ph) / k for k in (1, 2, 3, 4)) * u ** 3 * 0.12
    y = y / (np.max(np.abs(y)) + 1e-9) + tone
    return edge(y, 12)


def reverse_swell(dur=2.0) -> np.ndarray:
    c = crash(dur, tau=dur * 0.45)
    return edge(c[::-1].copy() * np.linspace(0, 1, len(c)) ** 0.5, 15)


def bell(f: float, dur=3.0, bright=1.0) -> np.ndarray:
    n = int(dur * SR)
    t = np.arange(n) / SR
    idx = (2.6 * np.exp(-t / 0.22) + 0.25) * bright
    s = np.sin(PI2 * f * t + idx * np.sin(PI2 * f * 3.007 * t)) * np.exp(-t / 0.75)
    s += 0.28 * np.sin(PI2 * f * 2.002 * t) * np.exp(-t / 0.45)
    s += 0.10 * np.sin(PI2 * f * 5.41 * t) * np.exp(-t / 0.12)
    a = int(0.002 * SR)
    s[:a] *= np.linspace(0, 1, a)
    return edge(s, 30)


def pluck(f: float, cut: float, dur=0.42) -> np.ndarray:
    n = int(dur * SR)
    t = np.arange(n) / SR
    fc = 320.0 + cut * np.exp(-t / 0.075)
    s = saw(f, dur, fc, res=0.35) + 0.5 * saw(f, dur, fc, cents=9.0)
    return edge(s * np.exp(-t / 0.17) * np.clip(t / 0.002, 0, 1), 8)


def lead(f: float, dur: float) -> np.ndarray:
    d = dur + 0.14
    n = int(d * SR)
    t = np.arange(n) / SR
    fc = 1500.0 + 3600.0 * np.exp(-t / 0.22)
    s = saw(f, d, fc, res=0.2, cents=-6, vib=0.004) + saw(f, d, fc, res=0.2, cents=6, vib=0.004)
    s += 0.5 * np.sin(PI2 * f * 0.5 * t)
    return s * adsr(n, 0.008, 0.16, 0.72, 0.14)


def bass(f: float, dur: float, open_: float = 700.0, tau: float = 0.11) -> np.ndarray:
    d = dur + 0.03
    n = int(d * SR)
    t = np.arange(n) / SR
    fc = 170.0 + open_ * np.exp(-t / tau)
    s = 0.95 * np.sin(PI2 * f * t) + 0.55 * saw(f, d, fc, res=0.25, rand_phase=False)
    return s * adsr(n, 0.004, 0.08, 0.85, 0.03)


def pad_note(f: float, dur: float, fc0: float, attack: float, release: float, lfo_ph: float):
    d = dur + release
    n = int(d * SR)
    t = np.arange(n) / SR
    fc = fc0 * (1.0 + 0.32 * np.sin(PI2 * 0.21 * t + lfo_ph))
    e = adsr(n, attack, 0.3, 0.9, release)
    return saw(f, d, fc, cents=-8) * e, saw(f, d, fc, cents=8) * e


# ---------------------------------------------------------------------- score
CH = {  # name: (bass midi, pad voicing)
    "Em9": (40, [52, 59, 66, 67]),
    "Cmaj7": (36, [48, 55, 59, 64]),
    "G": (43, [55, 59, 62, 67]),
    "D": (38, [50, 57, 62, 66]),
    "Am9": (45, [57, 60, 64, 71]),
    "Em/G": (43, [55, 59, 64, 71]),
    "D/F#": (42, [54, 57, 62, 69]),
    "C": (36, [48, 55, 60, 64]),
    "G/B": (35, [47, 55, 62, 67]),
}

chords_by_bar = (
    ["Em9", "Em9", "Cmaj7", "Cmaj7", "G", "G", "D", "D"]                 # 0-7   DUST / TURN
    + ["Em9", "Cmaj7", "G", "D"] * 2                                     # 8-15  TIDE
    + ["Em9", "Cmaj7", "G", "D"] * 2                                     # 16-23 BLOOM
    + ["Am9", "Em/G", "D/F#", "D"]                                       # 24-27 STORM
    + ["C", "D", "Em9", "G/B"] * 2                                       # 28-35 FLIGHT
    + ["Em9", "Em9", "Cmaj7", "Em9"]                                     # 36-39 OUTRO
)
assert len(chords_by_bar) == BARS

SECTIONS = [
    ("DUST", 0), ("TURN", 4), ("TIDE", 8), ("BLOOM", 16),
    ("STORM", 24), ("FLIGHT", 28), ("OUTRO", 36),
]

ev = {"kick": [], "snare": [], "hat": [], "lead": [], "bell": [], "bass": [], "impact": []}

drums, drums_wet, bassb, padb, arpb, leadb, bellb, fxb = (bus() for _ in range(8))

K_MAIN = kick()
K_SOFT = kick(f1=110.0, ta=0.2, click=0.08, drive=1.1)
SN = snare()
SN_SOFT = snare(clap=False)
HH = hat()
HH_OPEN = hat(tau=0.16, dur=0.5)
RIM = rim()
sidechain_times: list[float] = []


def do_kick(t, g=1.0, soft=False, duck=True):
    put(drums, t, K_SOFT if soft else K_MAIN, 0.9 * g)
    ev["kick"].append([round(t, 4), round(g * (0.55 if soft else 1.0), 3)])
    if duck and not soft:
        sidechain_times.append(t)


def do_snare(t, g=1.0, soft=False):
    s = SN_SOFT if soft else SN
    put(drums, t, s, 0.62 * g)
    put(drums_wet, t, s, 0.62 * g)
    ev["snare"].append([round(t, 4), round(g, 3)])


def do_hat(t, g=1.0, open_=False, pan=0.0):
    put(drums, t, HH_OPEN if open_ else HH, (0.2 if open_ else 0.17) * g, pan)
    ev["hat"].append([round(t, 4), round(g, 3)])


def do_bell(t, m, g=1.0, pan=0.0):
    put(bellb, t, bell(hz(m)), 0.3 * g, pan)
    ev["bell"].append([round(t, 4), m])


def do_lead(t, m, beats, g=1.0):
    d = beats * BEAT * 0.94
    put(leadb, t, lead(hz(m), d), 0.19 * g, 0.0)
    ev["lead"].append([round(t, 4), m, round(d, 4)])


def do_bass(t, m, d, g=1.0, open_=700.0, tau=0.11):
    put(bassb, t, bass(hz(m), d, open_, tau), 0.42 * g)
    ev["bass"].append([round(t, 4), m, round(d, 4)])


# ---- pads ------------------------------------------------------------------
print("pads ...", flush=True)
PAD_LEVEL = {"DUST": 0.5, "TURN": 0.62, "TIDE": 0.7, "BLOOM": 0.85, "STORM": 0.75, "FLIGHT": 1.0, "OUTRO": 0.7}
PAD_CUT = {"DUST": 650, "TURN": 900, "TIDE": 1250, "BLOOM": 2100, "STORM": 800, "FLIGHT": 2700, "OUTRO": 1000}


def section_of(b: int) -> str:
    name = SECTIONS[0][0]
    for nm, start in SECTIONS:
        if b >= start:
            name = nm
    return name


b = 0
while b < BARS:
    name = chords_by_bar[b]
    length = 1
    while b + length < BARS and chords_by_bar[b + length] == name and section_of(b + length) == section_of(b):
        length += 1
    sec = section_of(b)
    cut = PAD_CUT[sec]
    if sec == "STORM":
        cut = 500 + 450 * (b - 24)
    att = 1.6 if b == 0 else (0.9 if sec in ("DUST", "TURN", "OUTRO", "STORM") else 0.25)
    rel = 1.6 if sec in ("DUST", "TURN", "OUTRO") else 0.7
    if b + length == 28:
        rel = 0.05
    dur = length * BAR - (0.3 if b + length == 28 else 0.0)
    for i, m in enumerate(CH[name][1]):
        l, r = pad_note(hz(m), dur, cut, att, rel, lfo_ph=i * 1.7 + b)
        g = 0.085 * PAD_LEVEL[sec]
        put(padb, at(b), l, g, -0.75 + 0.2 * i)
        put(padb, at(b), r, g, 0.75 - 0.2 * i)
    b += length

# ---- sub drone + air (intro / outro) --------------------------------------
t_all = np.arange(N) / SR
drone = np.sin(PI2 * hz(28) * t_all) * 0.5 + 0.22 * np.sin(PI2 * hz(40) * t_all)
drone_env = np.clip(t_all / 6.0, 0, 1) * np.clip((17.0 - t_all) / 3.0, 0, 1)
drone_env += np.clip((t_all - 72.0) / 2.0, 0, 1) * np.clip((82.0 - t_all) / 4.0, 0, 1)
put(bassb, 0.0, drone * drone_env, 0.2)

# ---- bells (intro motif, echoes, outro) -------------------------------------
intro_bells = [
    (0, 1.0, 71), (1, 0.0, 76), (1, 3.0, 78), (2, 1.0, 79), (2, 3.0, 76), (3, 1.0, 74), (3, 2.5, 71),
    (4, 0.0, 74), (4, 1.5, 79), (4, 3.0, 83), (5, 1.0, 81), (5, 2.5, 79), (6, 0.0, 78), (6, 1.5, 81),
    (6, 3.0, 86), (7, 1.0, 81), (7, 2.0, 78), (7, 3.0, 74),
]
for bb, be, m in intro_bells:
    do_bell(at(bb, be), m, 1.0 if bb < 4 else 0.85, pan=((m * 37) % 11 - 5) / 9.0)
# TIDE: pre-echo of the lead motif, far away
for bb, be, m in [(12, 0, 83), (12, 2, 81), (13, 0, 88), (13, 2, 84), (14, 0, 83), (14, 2, 86), (15, 0, 90), (15, 1.5, 86)]:
    do_bell(at(bb, be), m, 0.6, pan=0.4 if be else -0.4)
# STORM: lost notes
for bb, be, m in [(24, 0.5, 88), (24, 2.5, 84), (25, 1.0, 86), (25, 3.0, 81), (26, 0.5, 83), (26, 2.0, 79), (27, 0.0, 78)]:
    do_bell(at(bb, be), m, 0.7, pan=-0.6 if int(be * 2) % 2 else 0.6)
# OUTRO: the opening motif returns and resolves
for bb, be, m in [(36, 1.0, 71), (37, 0.0, 76), (37, 2.0, 78), (38, 0.0, 79), (38, 2.0, 83), (39, 0.0, 88), (39, 0.0, 76)]:
    do_bell(at(bb, be), m, 0.95, pan=((m * 37) % 11 - 5) / 9.0)

# ---- arp ---------------------------------------------------------------------
print("arp ...", flush=True)
ARP_PAT = [0, 2, 1, 3, 4, 3, 1, 2, 0, 2, 3, 4, 5, 4, 3, 1]
for b in range(6, 36):
    sec = section_of(b)
    if sec == "STORM":
        continue
    tones = CH[chords_by_bar[b]][1]
    tones = tones + [tones[0] + 12, tones[1] + 12]
    if sec == "TURN":
        lvl, cut = 0.25 + 0.2 * (b - 6), 700 + 300 * (b - 6)
    elif sec == "TIDE":
        lvl, cut = 0.62 + 0.03 * (b - 8), 1500 + 260 * (b - 8)
    elif sec == "BLOOM":
        lvl, cut = 0.9, 4200
    else:
        lvl, cut = 1.0, 5600
    for s in range(16):
        if sec == "TURN" and s % 2 == 1:
            continue
        if b == 35 and s >= 12:
            continue
        m = tones[ARP_PAT[s]] + (12 if sec == "FLIGHT" and s % 4 == 2 else 0)
        acc = 1.0 if s % 4 == 0 else (0.8 if s % 2 == 0 else 0.62)
        put(arpb, at(b, s * 0.25), pluck(hz(m), cut * (0.75 + 0.5 * acc)), 0.2 * lvl * acc,
            pan=0.55 * (1 if s % 2 else -1))

# ---- bass ----------------------------------------------------------------------
for b in range(8, 36):
    sec = section_of(b)
    root = CH[chords_by_bar[b]][0]
    if sec == "TIDE":
        do_bass(at(b), root, BAR * 0.96, 0.66, open_=260 + 40 * (b - 8), tau=0.6)
        if b >= 12:
            do_bass(at(b, 2.5), root + 12, BEAT * 0.45, 0.5, open_=600)
    elif sec in ("BLOOM", "FLIGHT"):
        if b in (23, 35):
            for s in (1, 3):
                do_bass(at(b, s * 0.5), root, BEAT * 0.42, 1.0, open_=900)
            do_bass(at(b, 2.0), root, BEAT * 1.9, 1.0, open_=500, tau=0.5)
            continue
        op = 850 if sec == "BLOOM" else 1250
        for s in range(8):
            if s % 2 == 0 and sec == "BLOOM":
                continue  # leave the downbeats to the kick
            m = root + (12 if s in (3, 7) else 0)
            g = 1.0 if s % 2 else 0.7
            do_bass(at(b, s * 0.5), m, BEAT * 0.42, g, open_=op)
    elif sec == "STORM":
        do_bass(at(b), root, BAR * 0.98, 0.5, open_=150 + 60 * (b - 24), tau=0.8)

# ---- lead ------------------------------------------------------------------------
BLOOM_A = [
    [(0, 1.5, 71), (1.5, 0.5, 67), (2, 1, 69), (3, 1, 71)],
    [(0, 1.5, 76), (1.5, 0.5, 74), (2, 1, 72), (3, 1, 67)],
    [(0, 1.5, 71), (1.5, 0.5, 74), (2, 1.5, 79), (3.5, 0.5, 78)],
    [(0, 1, 78), (1, 1, 76), (2, 1, 74), (3, 1, 69)],
]
BLOOM_B = BLOOM_A[:3] + [[(0, 1.5, 78), (1.5, 0.5, 81), (2, 1, 78), (3, 0.75, 74)]]
for i, phrase in enumerate(BLOOM_A + BLOOM_B):
    for be, d, m in phrase:
        do_lead(at(16 + i, be), m, d)

FLIGHT_A = [
    [(0, 1, 79), (1, 0.5, 76), (1.5, 0.5, 79), (2, 1.5, 84), (3.5, 0.5, 83)],
    [(0, 1, 81), (1, 0.5, 78), (1.5, 0.5, 81), (2, 1.5, 86), (3.5, 0.5, 84)],
    [(0, 1.5, 83), (1.5, 0.5, 79), (2, 1, 76), (3, 1, 79)],
    [(0, 1.5, 86), (1.5, 0.5, 83), (2, 1, 79), (3, 1, 81)],
]
FLIGHT_B = FLIGHT_A[:2] + [
    [(0, 1.5, 88), (1.5, 0.5, 86), (2, 1, 83), (3, 1, 79)],
    [(0, 1, 86), (1, 1, 83), (2, 2, 91)],
]
for i, phrase in enumerate(FLIGHT_A + FLIGHT_B):
    for be, d, m in phrase:
        do_lead(at(28 + i, be), m, d, 1.05)
        put(bellb, at(28 + i, be), bell(hz(m), 1.6, bright=0.7), 0.12, 0.3 if int(be) % 2 else -0.3)

# ---- drums -----------------------------------------------------------------------
# TURN: heartbeat
for b in range(4, 8):
    do_kick(at(b, 0.0), 0.8, soft=True)
    do_kick(at(b, 0.75), 0.55, soft=True)
# TIDE: half-time
for b in range(8, 16):
    do_kick(at(b, 0.0), 0.85)
    do_kick(at(b, 2.5), 0.7)
    if b >= 12:
        do_kick(at(b, 1.5), 0.6)
    if b >= 10 and b < 15:
        put(drums, at(b, 2.0), RIM, 0.3, 0.2)
        put(drums_wet, at(b, 2.0), RIM, 0.5, 0.2)
        ev["snare"].append([round(at(b, 2.0), 4), 0.45])
    for s in range(8):
        if b == 15 and s >= 4:
            break
        do_hat(at(b, s * 0.5), 0.55 if s % 2 else 0.35, pan=0.3 if s % 2 else -0.3)
# bar 15: roll into the drop
for s, g in zip([2.0, 2.25, 2.5, 2.75, 3.0, 3.125, 3.25, 3.375, 3.5, 3.625, 3.75, 3.875],
                np.linspace(0.35, 1.0, 12)):
    do_snare(at(15, s), float(g), soft=True)
put(fxb, at(14), riser(2 * BAR), 0.26)


def full_bar(b: int, energy: float, fill: bool = False):
    for q in range(4):
        if fill and q >= 2:
            break
        do_kick(at(b, q), 1.0)
    for q in (1, 3):
        if fill and q == 3:
            break
        do_snare(at(b, q), 0.95)
    for s in range(16):
        if fill and s >= 8:
            break
        if s % 4 == 2:
            do_hat(at(b, s * 0.25), 0.9 * energy, open_=(energy > 0.8), pan=0.25)
        elif s % 2 == 1:
            do_hat(at(b, s * 0.25), 0.42 * energy, pan=-0.35)
        elif energy > 0.9:
            do_hat(at(b, s * 0.25), 0.3, pan=0.1)
    if fill:
        for s, g in zip([2.0, 2.5, 2.75, 3.0, 3.25, 3.5, 3.75], [0.7, 0.75, 0.8, 0.85, 0.9, 0.95, 1.0]):
            do_snare(at(b, s), g)
        do_kick(at(b, 2.0), 1.0)
        do_kick(at(b, 3.0), 1.0)


for b in range(16, 24):
    full_bar(b, 0.7 if b < 20 else 0.9, fill=(b == 23))
for b in range(28, 36):
    full_bar(b, 1.0, fill=(b == 35))
for b in (16, 20, 28, 32, 36):
    put(fxb, at(b), crash(), 0.3, 0.0)
for b in (16, 28, 36):
    put(drums, at(b), impact(), 0.55)
    ev["impact"].append(round(at(b), 4))
put(fxb, at(7), reverse_swell(BAR), 0.2)
put(fxb, at(35), reverse_swell(BAR), 0.14)

# STORM: wind, returning heartbeat, riser, roll, one breath of silence
print("storm fx ...", flush=True)
for ch, seed in ((0, 0.0), (1, 2.1)):
    x = rng.standard_normal(int(8.6 * SR))

    def wind(tt, fr, seed=seed):
        fc = 520.0 * 2.0 ** (1.3 * np.sin(PI2 * 0.31 * tt + seed) + 0.7 * np.sin(PI2 * 0.83 * tt + seed * 2))
        return np.exp(-(np.log2(np.maximum(fr, 20.0) / fc) / 0.5) ** 2)

    y = stft_filter(x, wind)
    y /= np.max(np.abs(y))
    tt = np.arange(len(y)) / SR
    y *= np.clip(tt / 1.5, 0, 1) * np.clip((8.2 - tt) / 0.6, 0, 1) * (0.6 + 0.4 * np.sin(PI2 * 0.4 * tt + seed))
    i0 = int(at(24) * SR)
    fxb[i0:i0 + len(y), ch] += y * 0.2
for i, be in enumerate([0, 2, 4, 5.5, 7, 8, 9, 10, 11, 12, 13, 14]):
    do_kick(at(24, be), 0.55 + 0.035 * i, soft=True)
put(fxb, at(26), riser(2 * BAR - 0.25, 200, 11000), 0.33)
for s, g in zip(np.arange(0, 3.5, 0.25), np.linspace(0.2, 1.0, 14)):
    do_snare(at(27, float(s)), float(g), soft=True)
# OUTRO: heartbeat and a last, soft detonation
for b in (36, 37, 38):
    do_kick(at(b, 0.0) + (0.0 if b > 36 else 1e-4), 0.7, soft=True)
    do_kick(at(b, 0.75), 0.45, soft=True)
put(drums, at(39), impact(3.5), 0.45)
ev["impact"].append(round(at(39), 4))
ev["kick"].append([round(at(39), 4), 0.8])

for k in ev:
    ev[k].sort(key=lambda e: e[0] if isinstance(e, list) else e)

# ------------------------------------------------------------------------ mixdown
print("mix ...", flush=True)


def pingpong(x: np.ndarray, d: float, fb: float, taps: int = 6) -> np.ndarray:
    mono = x.mean(axis=1)
    out = np.zeros_like(x)
    for k in range(1, taps + 1):
        sh = int(k * d * SR)
        out[sh:, k % 2] += mono[:N - sh] * fb ** k
    return out


sc = np.ones(N)
dk = int(0.3 * SR)
curve = 1.0 - 0.62 * (1.0 - np.clip(np.arange(dk) / dk, 0, 1) ** 0.7)
for tk in sidechain_times:
    i = int(tk * SR)
    n = min(dk, N - i)
    sc[i:i + n] = np.minimum(sc[i:i + n], curve[:n])
sc2 = sc[:, None]

arp_m = arpb + 0.38 * pingpong(arpb, 0.375, 0.5)
lead_m = leadb + 0.3 * pingpong(leadb, 0.5, 0.42)
bell_m = bellb + 0.45 * pingpong(bellb, 0.75, 0.55)

# reverb impulse: frequency dependent decay, decorrelated stereo
ir_n = int(3.4 * SR)
ti = np.arange(ir_n) / SR
ir = np.zeros((ir_n, 2))
for c in range(2):
    lo = band_noise(ir_n, 120, 1800) * np.exp(-ti / 0.62)
    hi = band_noise(ir_n, 1800, 9000) * np.exp(-ti / 0.3)
    ir[:, c] = lo + 0.8 * hi
    ir[: int(0.012 * SR), c] = 0.0
ir /= np.sqrt((ir ** 2).sum(axis=0))[None, :]

rev_in = 0.3 * padb + 0.34 * arp_m + 0.42 * lead_m + 0.7 * bell_m + 0.16 * drums_wet + 0.55 * fxb
L = 1 << int(np.ceil(np.log2(N + ir_n)))
rev = np.zeros((N, 2))
for c in range(2):
    rev[:, c] = np.fft.irfft(np.fft.rfft(rev_in[:, c], L) * np.fft.rfft(ir[:, c], L), L)[:N]
rev *= 0.34

stems = {
    "drums": drums,
    "bass": bassb * (0.35 + 0.65 * sc2),
    "pad": padb * sc2,
    "arp": arp_m * (0.5 + 0.5 * sc2),
    "lead": lead_m * (0.8 + 0.2 * sc2),
    "bell": bell_m,
    "fx": fxb,
    "reverb": rev * (0.6 + 0.4 * sc2),
}
mix = sum(stems.values())

# the breath before FLIGHT
i0, i1 = int((at(28) - 0.22) * SR), int(at(28) * SR)
mix[i0:i1] *= np.linspace(1.0, 0.0, i1 - i0)[:, None] ** 2


def db(x):
    return 20 * np.log10(max(float(x), 1e-9))


print("stem RMS (dB) per section:")
for name, s in stems.items():
    row = []
    for nm, start in SECTIONS:
        end = next((b2 for n2, b2 in SECTIONS if b2 > start), BARS)
        seg = s[int(at(start) * SR):int(at(end) * SR)]
        row.append(f"{nm}:{db(np.sqrt((seg ** 2).mean())):6.1f}")
    print(f"  {name:7s}", "  ".join(row))

# master: 25 Hz high-pass, gentle saturation, normalise, fade
for c in range(2):
    X = np.fft.rfft(mix[:, c])
    fr = np.fft.rfftfreq(N, 1.0 / SR)
    X *= 1.0 / (1.0 + (25.0 / np.maximum(fr, 0.1)) ** 4)
    mix[:, c] = np.fft.irfft(X, N)
ref = np.percentile(np.abs(mix), 99.9)
mix = np.tanh(mix / ref * 0.95)
mix /= np.max(np.abs(mix)) / 0.97
fade = np.clip((TOTAL - 0.05 - t_all) / 3.0, 0, 1)
mix *= fade[:, None]

print(f"master: peak {db(np.max(np.abs(mix))):.1f} dBFS, rms {db(np.sqrt((mix ** 2).mean())):.1f} dBFS")
for nm, start in SECTIONS:
    end = next((b2 for n2, b2 in SECTIONS if b2 > start), BARS)
    seg = mix[int(at(start) * SR):int(at(end) * SR)]
    print(f"  {nm:7s} rms {db(np.sqrt((seg ** 2).mean())):6.1f} dBFS")

# ------------------------------------------------------------- analysis + export
FPS = 60
win = 2048
w = np.hanning(win)
mono = mix.mean(axis=1)
fr = np.fft.rfftfreq(win, 1.0 / SR)
frames = int(TOTAL * FPS)
bands = {"low": (20, 150), "mid": (150, 2000), "high": (4000, 16000)}
envs = {k: np.zeros(frames) for k in bands}
envs["rms"] = np.zeros(frames)
padded = np.concatenate([np.zeros(win), mono, np.zeros(win)])
for i in range(frames):
    c = int(i / FPS * SR) + win
    seg = padded[c - win // 2:c + win // 2] * w
    P = np.abs(np.fft.rfft(seg)) ** 2
    for k, (lo, hi) in bands.items():
        envs[k][i] = np.sqrt(P[(fr >= lo) & (fr < hi)].sum())
    envs["rms"][i] = np.sqrt((seg ** 2).mean())
for k in envs:
    envs[k] = np.clip(envs[k] / (np.percentile(envs[k], 99.0) + 1e-9), 0, 1.5)

os.makedirs(ASSETS, exist_ok=True)
score = {
    "bpm": BPM,
    "bar_sec": BAR,
    "bars": BARS,
    "duration": TOTAL,
    "sections": [{"name": nm, "bar": start, "time": at(start)} for nm, start in SECTIONS],
    "chords": [[at(i), c] for i, c in enumerate(chords_by_bar)],
    "events": ev,
    "env_fps": FPS,
    "env": {k: [round(float(v), 3) for v in envs[k]] for k in envs},
}
with open(os.path.join(ASSETS, "score.json"), "w") as f:
    json.dump(score, f, separators=(",", ":"))
print("events:", {k: len(v) for k, v in ev.items()})

tmp = os.path.join(tempfile.gettempdir(), "mote_master.wav") if len(sys.argv) < 2 else sys.argv[1]
with wave.open(tmp, "wb") as wf:
    wf.setnchannels(2)
    wf.setsampwidth(2)
    wf.setframerate(SR)
    wf.writeframes((np.clip(mix, -1, 1) * 32767.0).astype("<i2").tobytes())
out = os.path.join(ASSETS, "mote.ogg")
subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", "6", out], check=True)
print("wrote", out, f"({os.path.getsize(out) / 1e6:.2f} MB)")
