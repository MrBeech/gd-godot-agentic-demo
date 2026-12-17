#!/usr/bin/env python3
"""TESSERACT TIDE -- procedural soundtrack + sync timeline.

Synthesises the complete 84 s track from scratch (no samples) with numpy/scipy,
analyses the finished mix (STFT band envelopes) and writes

    assets/music.ogg       (via ffmpeg / libvorbis)
    assets/timeline.json   (events + 30 Hz band envelopes used for A/V sync)

Run from anywhere:  python3 pipeline/make_audio.py
Deterministic: fixed RNG seed.
"""
import json
import os
import subprocess
import sys
import tempfile
import wave

import numpy as np
from scipy import signal

SR = 44100
BPM = 120.0
BEAT = 60.0 / BPM
BAR = 4 * BEAT
BARS = 42
DUR = BARS * BAR  # 84 s
N = int(DUR * SR)
rng = np.random.default_rng(52)

HERE = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.join(os.path.dirname(HERE), "assets")

# Acts (seconds) -- mirrored by the visual director in scripts/demo.gd
ACTS = [
    {"name": "SIGNAL", "start": 0.0, "end": 8.0},
    {"name": "LATTICE", "start": 8.0, "end": 28.0},
    {"name": "SWARM", "start": 28.0, "end": 52.0},
    {"name": "TIDE", "start": 52.0, "end": 76.0},
    {"name": "AFTERGLOW", "start": 76.0, "end": 84.0},
]

buses = {k: np.zeros((N, 2)) for k in ("drums", "bass", "pad", "arp", "lead", "fx")}
events = {"kick": [], "snare": [], "hat": [], "arp": [], "chord": [], "impact": [], "lead": []}


def midi(n):
    return 440.0 * 2.0 ** ((n - 69) / 12.0)


def add(bus, t, sig, pan=0.0, gain=1.0):
    i = int(round(t * SR))
    if i >= N or i < 0:
        return
    sig = sig[: N - i]
    a = (pan + 1.0) * np.pi / 4.0
    buses[bus][i : i + len(sig), 0] += sig * np.cos(a) * gain
    buses[bus][i : i + len(sig), 1] += sig * np.sin(a) * gain


def tt(d):
    return np.arange(int(d * SR)) / SR


def saw(f, t, ph=0.0):
    return 2.0 * ((f * t + ph) % 1.0) - 1.0


def lp(x, fc, order=2):
    sos = signal.butter(order, min(fc, SR * 0.45), "low", fs=SR, output="sos")
    return signal.sosfilt(sos, x, axis=0)


def hp(x, fc, order=2):
    sos = signal.butter(order, fc, "high", fs=SR, output="sos")
    return signal.sosfilt(sos, x, axis=0)


def bp(x, f1, f2, order=2):
    sos = signal.butter(order, [f1, f2], "band", fs=SR, output="sos")
    return signal.sosfilt(sos, x, axis=0)


def fade(x, a=0.003, r=0.01):
    na, nr = int(a * SR), int(r * SR)
    y = x.copy()
    if na > 0:
        y[:na] *= np.linspace(0, 1, na)
    if nr > 0:
        y[-nr:] *= np.linspace(1, 0, nr)
    return y


# ----------------------------------------------------------------- instruments
def kick(t0, gain=1.0):
    t = tt(0.42)
    f = 46.0 + 120.0 * np.exp(-t * 28.0)
    ph = 2 * np.pi * np.cumsum(f) / SR
    s = np.sin(ph) * np.exp(-t * 7.5)
    s += 0.35 * hp(rng.standard_normal(len(t)), 3000) * np.exp(-t * 180.0)
    add("drums", t0, fade(np.tanh(s * 1.8), 0.0005, 0.02), 0.0, 0.95 * gain)
    events["kick"].append(round(t0, 4))


def snare(t0, gain=1.0, log=True):
    t = tt(0.3)
    n = bp(rng.standard_normal(len(t)), 900, 7000) * np.exp(-t * 17.0)
    # clap-like triple burst
    burst = np.zeros_like(t)
    for d in (0.0, 0.011, 0.023):
        burst += np.exp(-np.clip(t - d, 0, None) * 90.0) * (t >= d)
    n *= 0.55 + 0.45 * np.clip(burst, 0, 1.5)
    body = np.sin(2 * np.pi * 190 * t) * np.exp(-t * 30.0) * 0.4
    add("drums", t0, fade(n + body), 0.05, 0.5 * gain)
    if log:
        events["snare"].append(round(t0, 4))


def hat(t0, gain=1.0, open_=False):
    t = tt(0.32 if open_ else 0.07)
    n = hp(rng.standard_normal(len(t)), 7500, 4) * np.exp(-t * (11.0 if open_ else 70.0))
    add("drums", t0, fade(n, 0.0005, 0.005), rng.uniform(-0.35, 0.35), 0.2 * gain)
    events["hat"].append(round(t0, 4))


def bass(t0, note, dur, gain=1.0, bright=0.5):
    t = tt(dur)
    f = midi(note)
    o = saw(f, t) + saw(f * 1.006, t, 0.3) + 0.8 * np.sin(2 * np.pi * f * 0.5 * t)
    e = np.exp(-t * 16.0)
    y = lp(o, 240, 2) * (1 - e) + lp(o, 600 + 2600 * bright, 2) * e
    y *= np.exp(-t * 2.5)
    add("bass", t0, fade(np.tanh(y * 0.9), 0.003, 0.02), 0.0, 0.42 * gain)


def pad(t0, notes, dur, cutoff=1200.0, gain=1.0):
    t = tt(dur + 1.6)
    for k, note in enumerate(notes):
        f = midi(note)
        for ch, pan in ((0, -0.7), (1, 0.7)):
            o = np.zeros_like(t)
            for det in (-0.011, -0.004, 0.0, 0.005, 0.012):
                o += saw(f * (1 + det + ch * 0.0015), t, rng.random())
            lfo = 1.0 + 0.25 * np.sin(2 * np.pi * 0.21 * (t0 + t) + k + ch)
            y = lp(o, cutoff * 0.6, 2) * (2 - lfo) * 0.5 + lp(o, cutoff * 1.7, 2) * lfo * 0.5
            env = np.clip(t / 0.7, 0, 1) * np.clip((dur + 1.6 - t) / 1.5, 0, 1)
            add("pad", t0, y * env, pan, 0.045 * gain)


def pluck(t0, note, gain=1.0, pan=0.0, decay=11.0, bus="arp"):
    t = tt(0.55)
    f = midi(note)
    o = np.sin(2 * np.pi * f * t) + 0.45 * np.sin(2 * np.pi * 2 * f * t + 0.5) * np.exp(-t * 20)
    o += 0.3 * saw(f * 1.003, t) * np.exp(-t * 26)
    add(bus, t0, fade(o * np.exp(-t * decay), 0.002, 0.03), pan, 0.16 * gain)


def lead(t0, note, dur, gain=1.0):
    t = tt(dur + 0.25)
    f = midi(note) * (1 + 0.006 * np.sin(2 * np.pi * 5.3 * t) * np.clip(t / 0.25, 0, 1))
    ph = np.cumsum(f) / SR
    o = (2 * (ph % 1.0) - 1) * 0.55 + (2 * ((ph * 1.007) % 1.0) - 1) * 0.45
    o = lp(o, 3400, 2) + 0.5 * np.sin(2 * np.pi * ph)
    env = np.clip(t / 0.02, 0, 1) * np.clip((dur + 0.25 - t) / 0.22, 0, 1) * (0.7 + 0.3 * np.exp(-t * 5))
    add("lead", t0, o * env, 0.1, 0.15 * gain)
    events["lead"].append({"t": round(t0, 4), "note": int(note), "dur": round(dur, 3)})


def riser(t0, dur, gain=1.0):
    t = tt(dur)
    n = rng.standard_normal((len(t), 2))
    x = t / dur
    out = np.zeros_like(n)
    # crude sweeping band-pass: crossfade through a filter bank
    centers = np.geomspace(350, 9000, 9)
    for k, fc in enumerate(centers):
        w = np.clip(1 - np.abs(x * (len(centers) - 1) - k), 0, 1)
        out += bp(n, fc * 0.7, min(fc * 1.4, 18000)) * w[:, None]
    out *= (x**2.2)[:, None]
    tone = np.sin(2 * np.pi * np.cumsum(110 * 2 ** (x * 2.0)) / SR) * x**3 * 0.25
    i = int(t0 * SR)
    seg = (out * 0.5 + tone[:, None]) * gain * 0.32
    seg[-200:] *= np.linspace(1, 0, 200)[:, None]
    buses["fx"][i : i + len(seg)] += seg[: N - i]


def impact(t0, gain=1.0):
    t = tt(3.0)
    f = 38 + 60 * np.exp(-t * 9)
    boom = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 1.9)
    crash = hp(rng.standard_normal((len(t), 2)), 4200, 2) * np.exp(-t * 2.3)[:, None] * 0.24
    i = int(t0 * SR)
    seg = (np.tanh(boom * 1.5)[:, None] * 0.6 + crash) * gain
    seg = seg[: N - i]
    buses["fx"][i : i + len(seg)] += seg
    events["impact"].append(round(t0, 4))


# ----------------------------------------------------------------- composition
# chords: (root for bass, pad voicing)
Am = (33, [57, 60, 64, 71])
F = (29, [53, 57, 60, 64])
C = (36, [55, 60, 64, 67])
G = (31, [55, 59, 62, 69])
Em = (28, [52, 55, 59, 66])
PROG_A = [Am, F, C, G]
PROG_B = [F, G, Am, C]
ARP_PAT = [0, 2, 1, 3, 2, 1, 3, 2, 0, 2, 3, 1, 2, 3, 1, 2]
BASS_PAT = [0, 0, 1, 0, 0, 1, 0, 1, 0, 0, 1, 0, 1, 0, 1, 1]  # 16th gate (off-beat drive)


def chord_at(bar):
    if bar < 26:
        return PROG_A[(bar // 2) % 4]
    if bar < 28:
        return Em
    if bar < 38:
        return PROG_B[((bar - 28) // 2) % 4]
    return Am


for bar in range(BARS):
    t0 = bar * BAR
    root, voicing = chord_at(bar)
    intro = bar < 4
    act1a = 4 <= bar < 8
    act1b = 8 <= bar < 14
    brk2 = 14 <= bar < 16
    act2 = 16 <= bar < 26
    brk3 = 26 <= bar < 28
    act3 = 28 <= bar < 38
    outro = bar >= 38
    drums_on = act1a or act1b or act2 or act3

    # --- pad (every 2 bars)
    if bar % 2 == 0:
        cut = 520 if intro else 800 if act1a else 1100 if act1b else 1500 if (brk2 or act2) else 2300
        if outro:
            cut = 900
        g = 1.0 if not outro else (1.0 if bar == 38 else 0.6)
        pad(t0, voicing, 2 * BAR, cut, g)
        pad(t0, [root + 12], 2 * BAR, cut * 0.6, 0.9 * g)
        events["chord"].append({"t": round(t0, 4), "root": int(root % 12)})

    # --- drums
    if drums_on:
        last_bar_of_block = bar in (13, 25, 37)
        for b in range(4):
            if not (last_bar_of_block and b == 3):
                kick(t0 + b * BEAT)
        if not act1a:
            snare(t0 + 1 * BEAT)
            snare(t0 + 3 * BEAT)
            for s in range(8):
                if s % 2 == 1:
                    hat(t0 + s * BEAT / 2, 1.0, open_=(act3 and s == 7) or (act2 and s == 7 and bar % 2 == 1))
            if act2 or act3:
                for s in range(16):
                    if s % 4 in (1, 3):
                        hat(t0 + s * BEAT / 4, 0.45)
        else:
            for s in (1, 3, 5, 7):
                hat(t0 + s * BEAT / 2, 0.5)
        if last_bar_of_block:  # snare roll fill
            for k in range(8):
                snare(t0 + 2 * BEAT + k * BEAT / 4, 0.35 + 0.08 * k, log=(k % 2 == 0))
        if act3 and bar % 4 == 3:
            snare(t0 + 3.5 * BEAT, 0.6)
            kick(t0 + 3.75 * BEAT, 0.7)

    # --- bass
    if drums_on:
        for s in range(16):
            if BASS_PAT[s]:
                octave = 12 if s in (10, 15) else 0
                bass(t0 + s * BEAT / 4, root + 12 + octave, BEAT / 4 * 1.15, 1.0,
                     0.25 if act1a else 0.45 if act1b else 0.65 if act2 else 0.85)
    elif brk2 or brk3:
        bass(t0, root + 12, BAR * 0.95, 0.7, 0.1)

    # --- arp
    tones = voicing + [voicing[0] + 12]
    if intro or outro:
        for b in range(4):
            if intro and bar == 0 and b < 2:
                continue
            n = tones[(b * 3 + bar) % 4] + 12
            g = 0.55 if intro else 0.5 * max(0.0, 1 - (bar - 38) / 3.5)
            pluck(t0 + b * BEAT, n, g, pan=(-0.5 if b % 2 else 0.5), decay=6.0)
            events["arp"].append({"t": round(t0 + b * BEAT, 4), "note": int(n)})
    else:
        dens = 8 if act1a else 16
        for s in range(dens):
            ts = t0 + s * (BAR / dens)
            idx = ARP_PAT[(s * (16 // dens) + (bar % 2) * 5) % 16]
            n = tones[idx % len(tones)] + (24 if (act3 and s % 4 == 2) else 12)
            g = 0.5 if act1a else 0.72 if act1b else 0.8
            if brk2 or brk3:
                g = 0.65
            pluck(ts, n, g, pan=0.6 * np.sin(s * 1.3 + bar))
            events["arp"].append({"t": round(ts, 4), "note": int(n)})

# --- lead melody (act 3: bars 28..37, plus a pickup in the break)
MEL = [  # (beat offset in 8 beat phrase, dur beats, midi) over F G Am C (2 bars each)
    # F
    [(0, 1.5, 69), (1.5, 0.5, 72), (2, 1.5, 76), (3.5, 0.5, 74), (4, 1, 72), (5, 1, 69), (6, 2, 72)],
    # G
    [(0, 1.5, 74), (1.5, 0.5, 71), (2, 1.5, 79), (3.5, 0.5, 76), (4, 1, 74), (5, 1, 71), (6, 2, 67)],
    # Am
    [(0, 1.5, 76), (1.5, 0.5, 72), (2, 1.5, 81), (3.5, 0.5, 79), (4, 1, 76), (5, 1, 72), (6, 1, 76), (7, 1, 79)],
    # C
    [(0, 2, 84), (2, 1, 79), (3, 1, 76), (4, 1.5, 79), (5.5, 0.5, 76), (6, 1, 74), (7, 1, 71)],
]
for rep, start_bar in enumerate((28, 36)):
    for ph in range(4):
        b0 = start_bar + ph * 2
        if b0 >= 38:
            break
        for (off, d, n) in MEL[ph]:
            lead((b0 * 4 + off) * BEAT, n, d * BEAT * 0.92, 1.0)
# break pickup: slow statement of the motif, an octave down
for (off, d, n) in [(0, 3, 57), (3, 1, 60), (4, 3, 64), (7, 1, 62)]:
    lead((26 * 4 + off) * BEAT, n + 12, d * BEAT * 0.95, 0.7)

# --- transitions
riser(3 * BAR, BAR, 0.8)
impact(4 * BAR, 0.9)
riser(13 * BAR, BAR, 0.7)
impact(14 * BAR, 0.6)
riser(15 * BAR, BAR, 1.0)
impact(16 * BAR, 1.0)
riser(25 * BAR, BAR, 0.8)
impact(26 * BAR, 0.6)
riser(27 * BAR, BAR, 1.1)
impact(28 * BAR, 1.0)
riser(37 * BAR, BAR, 1.0)
impact(38 * BAR, 1.1)

# ----------------------------------------------------------------- mix
# side-chain envelope from kicks
duck = np.ones(N)
for kt in events["kick"]:
    i = int(kt * SR)
    L = int(0.32 * SR)
    seg = 1.0 - 0.72 * np.exp(-np.arange(L) / SR * 11.0)
    duck[i : i + L] = np.minimum(duck[i : i + L], seg[: N - i])
duck = lp(duck, 60, 1)


def ping_pong(x, delay, fb=0.45, mix=0.4, taps=6):
    y = x.copy()
    d = int(delay * SR)
    g = mix
    for k in range(1, taps + 1):
        sh = np.zeros_like(x)
        if k * d >= len(x):
            break
        src = x[: len(x) - k * d]
        if k % 2:
            sh[k * d :, 0] = src[:, 1]
            sh[k * d :, 1] = src[:, 0]
        else:
            sh[k * d :] = src
        y += sh * g
        g *= fb
    return y


def reverb(x, secs=2.6, bright=5000.0):
    L = int(secs * SR)
    t = np.arange(L) / SR
    out = np.zeros((len(x) + L - 1, 2))
    for ch in range(2):
        ir = rng.standard_normal(L) * np.exp(-t * (6.9 / secs))
        ir = lp(ir, bright, 1)
        ir[: int(0.012 * SR)] *= 0.0
        ir /= np.sqrt(np.sum(ir**2))
        out[:, ch] = signal.fftconvolve(x[:, ch], ir)
    return out[: len(x)]


arp = ping_pong(buses["arp"], BEAT * 0.75, 0.5, 0.42)
ld = ping_pong(buses["lead"], BEAT * 0.5, 0.4, 0.3)
padb = hp(buses["pad"], 110) * duck[:, None] ** 1.2
bassb = buses["bass"] * duck[:, None]
drums = buses["drums"]
fx = buses["fx"]

send = arp * 0.5 + ld * 0.55 + padb * 0.5 + fx * 0.35 + hp(drums, 500) * 0.12
wet = reverb(send) * 0.55

mix = drums * 1.0 + bassb * 1.0 + padb * 0.95 + arp * 0.9 + ld * 0.95 + fx * 0.9 + wet
# master: gentle glue + soft clip + fades
mix = hp(mix, 28)
mix /= np.percentile(np.abs(mix), 99.9) + 1e-9
mix = np.tanh(mix * 1.25)
env = np.ones(N)
fi = int(0.4 * SR)
env[:fi] = np.linspace(0, 1, fi) ** 2
fo = int(5.0 * SR)
env[-fo:] = np.linspace(1, 0, fo) ** 1.6
mix *= env[:, None] * 0.92

# ----------------------------------------------------------------- analysis
ENV_FPS = 30
mono = mix.mean(axis=1)
hop = SR // ENV_FPS
f, _t, Z = signal.stft(mono, fs=SR, nperseg=2048, noverlap=2048 - hop, boundary="zeros", padded=True)
mag = np.abs(Z)


def band(lo, hi):
    e = np.sqrt((mag[(f >= lo) & (f < hi)] ** 2).sum(axis=0))
    e = e / (np.percentile(e, 99.5) + 1e-9)
    return np.clip(e, 0, 1)


n_env = int(DUR * ENV_FPS)
low = band(30, 140)[:n_env]
mid = band(250, 2500)[:n_env]
high = band(5000, 16000)[:n_env]
rms = np.sqrt(np.convolve(mono**2, np.ones(hop * 2) / (hop * 2), "same"))[::hop][:n_env]
rms = np.clip(rms / (rms.max() + 1e-9), 0, 1)

timeline = {
    "title": "TESSERACT TIDE",
    "bpm": BPM,
    "beat": BEAT,
    "bar": BAR,
    "duration": DUR,
    "sample_rate": SR,
    "acts": ACTS,
    "events": {k: (sorted(v) if v and not isinstance(v[0], dict) else sorted(v, key=lambda e: e["t"]))
               for k, v in events.items()},
    "env_fps": ENV_FPS,
    "env": {
        "low": [round(float(x), 3) for x in low],
        "mid": [round(float(x), 3) for x in mid],
        "high": [round(float(x), 3) for x in high],
        "rms": [round(float(x), 3) for x in rms],
    },
}

os.makedirs(ASSETS, exist_ok=True)
with open(os.path.join(ASSETS, "timeline.json"), "w") as fh:
    json.dump(timeline, fh, separators=(",", ":"))

pcm = (np.clip(mix, -1, 1) * 32767).astype("<i2")
with tempfile.TemporaryDirectory() as td:
    wav_path = os.path.join(td, "music.wav")
    with wave.open(wav_path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    ogg = os.path.join(ASSETS, "music.ogg")
    r = subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav_path, "-c:a", "libvorbis",
                        "-q:a", "6", "-map_metadata", "-1", "-bitexact", ogg])
    if r.returncode != 0:
        sys.exit("ffmpeg failed")

print(f"ok: {DUR:.1f}s, kicks={len(events['kick'])}, snares={len(events['snare'])}, "
      f"arp={len(events['arp'])}, lead={len(events['lead'])}, peak={np.abs(mix).max():.3f}, "
      f"rms={np.sqrt((mix**2).mean()):.3f}")
