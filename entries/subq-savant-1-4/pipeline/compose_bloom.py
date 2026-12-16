#!/usr/bin/env python3
"""PHONON BLOOM -- procedural score, synthesis and timeline analysis.

Single source of truth for the demo's sound track and its visual timeline:

    assets/audio/bloom.wav      60 s, 48 kHz, stereo (16-bit PCM)
    assets/audio/timeline.json  score events + 60 fps band envelopes

Everything is deterministic (fixed RNG seed). Run from anywhere:

    python3 pipeline/compose_bloom.py

Requires only numpy (no scipy / no soundfile): filters are FFT based and the
WAV file is written with the standard library `wave` module.
"""

import json
import math
import wave
from pathlib import Path

import numpy as np

# --------------------------------------------------------------------------- constants
SR = 48000
BPM = 120.0
BEAT = 60.0 / BPM
BAR = 4.0 * BEAT
BARS = 30
DURATION = BARS * BAR            # 60.0 s
N = int(round(DURATION * SR))
FPS = 60
HOP = SR // FPS                  # 800 samples per timeline frame
FRAMES = int(DURATION * FPS)     # 3600

HOME = Path(__file__).resolve().parents[1]
OUT_AUDIO = HOME / "assets" / "audio"

rng = np.random.default_rng(20260214)

TWO_PI = 2.0 * math.pi


# --------------------------------------------------------------------------- dsp helpers
def tline(dur):
    return np.arange(int(round(dur * SR))) / SR


def midi_hz(m):
    return 440.0 * 2.0 ** ((m - 69.0) / 12.0)


def fft_filter(x, lo=None, hi=None, slope=2.0):
    """Static high/low pass with a smooth (Butterworth-like) magnitude."""
    n = len(x)
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1.0 / SR)
    resp = np.ones_like(f)
    if hi:
        resp *= 1.0 / np.sqrt(1.0 + (f / hi) ** (2.0 * slope))
    if lo:
        resp *= 1.0 / np.sqrt(1.0 + (np.maximum(lo, 1e-6) / np.maximum(f, 1e-6)) ** (2.0 * slope))
    return np.fft.irfft(X * resp, n)


def stft_filter(x, gain_fn, nfft=2048, hop=512):
    """Time varying spectral filter: gain_fn(time_sec, freqs)->gain."""
    win = np.hanning(nfft)
    out = np.zeros(len(x) + nfft)
    norm = np.zeros(len(x) + nfft)
    freqs = np.fft.rfftfreq(nfft, 1.0 / SR)
    for i in range(0, max(1, len(x) - nfft), hop):
        seg = x[i:i + nfft]
        if len(seg) < nfft:
            seg = np.pad(seg, (0, nfft - len(seg)))
        X = np.fft.rfft(seg * win)
        X *= gain_fn(i / SR, freqs)
        out[i:i + nfft] += np.fft.irfft(X) * win
        norm[i:i + nfft] += win * win
    return (out[:len(x)] / np.maximum(norm[:len(x)], 1e-4))


def adsr(n, a, d, s, r):
    """Simple ADSR in seconds; returns envelope of length n."""
    a_n, d_n, r_n = int(a * SR), int(d * SR), int(r * SR)
    sus_n = max(0, n - a_n - d_n - r_n)
    env = np.concatenate([
        np.linspace(0.0, 1.0, max(a_n, 1)),
        np.linspace(1.0, s, max(d_n, 1)),
        np.full(sus_n, s),
        np.linspace(s, 0.0, max(r_n, 1)),
    ])
    if len(env) < n:
        env = np.pad(env, (0, n - len(env)))
    return env[:n]


def saw_add(f, n, phase=0.0, harmonics=None, bright=1.0):
    """Band limited saw via additive synthesis (numpy friendly, no aliasing)."""
    t = np.arange(n) / SR
    out = np.zeros(n)
    hmax = harmonics if harmonics is not None else int(min(48, 18000.0 / max(f, 20.0)))
    for h in range(1, max(hmax, 1) + 1):
        amp = (1.0 / h) * (bright ** (h - 1))
        out += amp * np.sin(TWO_PI * f * h * t + phase * h)
    return out * (2.0 / math.pi)


def supersaw(f, n, detune=0.12, voices=5, phase0=0.0):
    out = np.zeros(n)
    for v in range(voices):
        dt = (v - (voices - 1) / 2.0) / max((voices - 1) / 2.0, 1.0)
        out += saw_add(f * (1.0 + detune * 0.01 * dt), n, phase=phase0 + v * 1.7, harmonics=18)
    return out / voices


def noise(n):
    return rng.standard_normal(n)


def stereo(left, right, pan=0.0):
    """Equal-power pan, pan in [-1, 1]."""
    ang = (pan + 1.0) * 0.25 * math.pi
    return left * math.cos(ang), right * math.sin(ang)


def add_to(buf_l, buf_r, start, sig_l, sig_r, gain=1.0):
    i = int(round(start * SR))
    if i >= len(buf_l):
        return
    n = min(len(sig_l), len(buf_l) - i)
    if n <= 0:
        return
    buf_l[i:i + n] += sig_l[:n] * gain
    buf_r[i:i + n] += sig_r[:n] * gain


def add_mono(buf_l, buf_r, start, sig, gain=1.0, pan=0.0):
    l, r = stereo(sig, sig, pan)
    add_to(buf_l, buf_r, start, l, r, gain)


# --------------------------------------------------------------------------- score
CHORDS = [
    {"name": "Am9", "root": 33, "pad": [57, 60, 64, 67, 71], "arp": [69, 72, 76, 79, 81, 84]},
    {"name": "Fmaj7", "root": 29, "pad": [53, 57, 60, 64], "arp": [65, 69, 72, 76, 77, 81]},
    {"name": "Cmaj7", "root": 36, "pad": [60, 64, 67, 71], "arp": [72, 76, 79, 83, 84, 88]},
    {"name": "G6", "root": 31, "pad": [55, 59, 62, 64], "arp": [67, 71, 74, 76, 79, 83]},
]
ARP_PATTERN = [0, 2, 4, 3, 1, 3, 5, 4, 0, 2, 4, 5, 3, 1, 2, 4]
BASS_PATTERN = [0, 0, 12, 0, 0, 7, 12, 7]

SECTIONS = [
    {"t": 0.0, "act": 1, "name": "I . SEED", "sub": "a single phonon in the dark"},
    {"t": 16.0, "act": 2, "name": "II . GERMINATION", "sub": "the lattice remembers a shape"},
    {"t": 32.0, "act": 3, "name": "III . BLOOM", "sub": "eight petals of standing light"},
    {"t": 48.0, "act": 4, "name": "IV . DISPERSAL", "sub": "the bloom exhales and lets go"},
]

events = {"kicks": [], "snares": [], "hats": [], "open_hats": [], "bells": [],
          "arp": [], "bass": [], "lead": [], "impacts": [], "risers": []}


def chord_at(bar):
    return CHORDS[bar % len(CHORDS)]


def build_score():
    """Fill the event lists (musical decisions live here)."""
    # ---- drums
    for bar in range(BARS):
        b0 = bar * BAR
        if 4 <= bar < 8:            # heartbeat in the dark
            if bar % 2 == 0:
                events["kicks"].append(b0)
                events["kicks"].append(b0 + 2 * BEAT)
        elif 8 <= bar < 12:        # one kick per bar
            events["kicks"].append(b0)
        elif 12 <= bar < 16:       # half time + build
            events["kicks"] += [b0, b0 + 2 * BEAT]
        elif 16 <= bar < 24:       # four on the floor
            events["kicks"] += [b0 + i * BEAT for i in range(4)]
        elif 24 <= bar < 27:       # dying heartbeat
            events["kicks"].append(b0)

    for bar in range(12, 24):
        b0 = bar * BAR
        events["snares"] += [b0 + BEAT, b0 + 3 * BEAT]
    # snare roll into the drop
    roll_start = 14 * BAR + 2 * BEAT
    for i in range(8):
        events["snares"].append(roll_start + i * (BEAT / 2.0))
    for i in range(8):
        events["snares"].append(15 * BAR + 2 * BEAT + i * (BEAT / 4.0))

    for bar in range(8, 24):
        b0 = bar * BAR
        step = BEAT / 2.0 if bar < 16 else BEAT / 4.0
        k = 0
        x = b0
        while x < b0 + BAR - 1e-6:
            if bar >= 16 and k % 4 == 2:
                events["open_hats"].append(x)
            else:
                events["hats"].append(x)
            x += step
            k += 1
    for bar in range(24, 28):
        b0 = bar * BAR
        events["hats"] += [b0 + 2 * BEAT]

    for t in (0.5, 1.0, 8.5):
        events["hats"].append(t)

    # ---- bass
    for bar in range(8, 26):
        b0 = bar * BAR
        ch = chord_at(bar)
        for i, off in enumerate(BASS_PATTERN):
            if bar >= 24 and i % 2 == 1:
                continue
            events["bass"].append({"t": b0 + i * (BEAT / 2), "midi": ch["root"] + off,
                                   "vel": 0.9 if i % 2 == 0 else 0.65})

    # ---- arp
    for bar in range(6, 27):
        b0 = bar * BAR
        ch = chord_at(bar)
        tones = ch["arp"]
        for i in range(16):
            t = b0 + i * (BEAT / 4.0)
            if bar < 8 and i % 4 != 0:
                continue
            if bar >= 24 and i % 2 != 0:
                continue
            if bar >= 25 and i % 4 != 0:
                continue
            midi = tones[ARP_PATTERN[i] % len(tones)]
            vel = 0.75 if i % 4 == 0 else 0.5
            events["arp"].append({"t": t, "midi": midi, "vel": vel})

    # ---- bells (intro + coda)
    for t, m in [(2.0, 81), (4.0, 88), (6.0, 84), (10.0, 81), (12.0, 88),
                 (49.0, 81), (51.0, 88), (53.0, 84), (56.0, 81)]:
        events["bells"].append({"t": t, "midi": m})

    # ---- lead motif (climax)
    lead = [
        (20 * BAR, 1.5, 69), (20 * BAR + 1.5 * BEAT, 0.5, 72), (20 * BAR + 2 * BEAT, 1.0, 76),
        (21 * BAR, 1.5, 79), (21 * BAR + 1.5 * BEAT, 0.5, 76), (21 * BAR + 2 * BEAT, 1.0, 74),
        (22 * BAR, 1.0, 72), (22 * BAR + 1.0 * BEAT, 1.0, 76), (22 * BAR + 2 * BEAT, 2.0, 81),
        (23 * BAR, 2.0, 79), (23 * BAR + 2 * BEAT, 3.5, 76),
    ]
    for t, d, m in lead:
        events["lead"].append({"t": t, "dur": d * BEAT, "midi": m})

    # ---- impacts / risers
    for t in (0.0, 16.0, 32.0, 48.0):
        events["impacts"].append(t)
    events["risers"] += [{"t": 14.0, "dur": 2.0}, {"t": 28.0, "dur": 4.0},
                         {"t": 46.0, "dur": 2.0}]


# --------------------------------------------------------------------------- instruments
def kick_sig():
    t = tline(0.4)
    f = 44.0 + 110.0 * np.exp(-t * 30.0)
    body = np.sin(TWO_PI * np.cumsum(f) / SR) * np.exp(-t * 7.5)
    click = noise(len(t)) * np.exp(-t * 260.0) * 0.35
    return np.tanh((body + click) * 2.4)


def snare_sig():
    t = tline(0.3)
    n = fft_filter(noise(len(t)), lo=700, hi=9000)
    env = np.exp(-t * 16.0)
    tone = np.sin(TWO_PI * 185.0 * t) * np.exp(-t * 30.0) * 0.35
    return (n * env * 0.8 + tone) * 0.8


def hat_sig(open_hat=False):
    t = tline(0.35 if open_hat else 0.09)
    n = fft_filter(noise(len(t)), lo=7500, hi=16000)
    return n * np.exp(-t * (14.0 if open_hat else 55.0)) * 0.5


def bass_sig(midi, vel=0.8):
    f = midi_hz(midi)
    dur = 0.55
    n = int(dur * SR)
    t = np.arange(n) / SR
    raw = saw_add(f, n, harmonics=24, bright=0.92)
    raw += 0.55 * np.sin(TWO_PI * f * t)                    # sub reinforcement
    env = adsr(n, 0.004, 0.10, 0.55, 0.16) * vel
    cutoff = 260.0 + 900.0 * vel
    return fft_filter(raw * env, hi=cutoff, slope=2.0) * 0.8


def pad_sig(chord, dur, vel=1.0):
    n = int(dur * SR)
    out = np.zeros(n)
    for j, m in enumerate(chord["pad"]):
        f = midi_hz(m)
        out += supersaw(f, n, detune=0.25, voices=5, phase0=j * 0.9) / (1.0 + 0.15 * j)
    env = adsr(n, 0.45, 0.4, 0.75, 1.1)
    lfo = 0.75 + 0.25 * np.sin(TWO_PI * 0.07 * np.arange(n) / SR)
    out = fft_filter(out * env * lfo, hi=1700, slope=2.0)
    return out * 0.24 * vel


def bell_sig(midi):
    f = midi_hz(midi)
    t = tline(3.0)
    out = np.zeros(len(t))
    for h, amp, dec in ((1.0, 1.0, 1.1), (2.01, 0.5, 1.8), (2.98, 0.28, 2.6), (4.21, 0.18, 3.6)):
        out += amp * np.sin(TWO_PI * f * h * t) * np.exp(-t * dec)
    return out * 0.18


def arp_sig(midi, vel=0.6):
    f = midi_hz(midi)
    t = tline(0.32)
    idx = 2.4 * np.exp(-t * 9.0)
    fm = np.sin(TWO_PI * f * t + idx * np.sin(TWO_PI * f * 2.01 * t))
    body = saw_add(f, len(t), harmonics=12) * np.exp(-t * 14.0)
    env = np.exp(-t * 9.0) * vel
    return (fm * 0.7 + body * 0.5) * env * 0.35


def lead_sig(midi, dur):
    f = midi_hz(midi)
    n = int((dur + 0.4) * SR)
    t = np.arange(n) / SR
    vib = 1.0 + 0.004 * np.sin(TWO_PI * 5.3 * t) * np.clip(t / 0.6, 0.0, 1.0)
    out = supersaw(f, n, detune=0.18, voices=3)
    out *= vib
    env = adsr(n, 0.03, 0.15, 0.8, 0.35)
    out = fft_filter(out * env, hi=3200, slope=2.0)
    return out * 0.3


def riser_sig(dur):
    n = int(dur * SR)
    x = noise(n)

    def gain(tt, freqs):
        prog = np.clip(tt / dur, 0.0, 1.0)
        center = 350.0 * (12.0 ** prog)
        width = 0.7 + 2.5 * prog
        band = np.exp(-0.5 * ((np.log2(np.maximum(freqs, 20.0)) - math.log2(center)) / width) ** 2)
        return band

    y = stft_filter(x, gain)
    env = np.linspace(0.0, 1.0, n) ** 2.2
    return y * env * 0.5


def impact_sig():
    t = tline(1.8)
    f = 30.0 + 140.0 * np.exp(-t * 9.0)
    boom = np.sin(TWO_PI * np.cumsum(f) / SR) * np.exp(-t * 2.4)
    n = fft_filter(noise(len(t)), hi=2500) * np.exp(-t * 3.2) * 0.4
    return np.tanh((boom + n) * 1.8) * 0.8


# --------------------------------------------------------------------------- render
def render():
    build_score()
    L = np.zeros(N)
    R = np.zeros(N)

    # drum bus -----------------------------------------------------------------
    kick = kick_sig()
    for t in events["kicks"]:
        add_mono(L, R, t, kick, gain=0.78)
    snare = snare_sig()
    for t in events["snares"]:
        add_mono(L, R, t, snare, gain=0.55, pan=0.05)
    hat = hat_sig(False)
    for t in events["hats"]:
        add_mono(L, R, t, hat, gain=0.30, pan=0.25)
    ohat = hat_sig(True)
    for t in events["open_hats"]:
        add_mono(L, R, t, ohat, gain=0.22, pan=-0.25)

    # bass bus -----------------------------------------------------------------
    for e in events["bass"]:
        add_mono(L, R, e["t"], bass_sig(e["midi"], e["vel"]), gain=0.55, pan=0.0)

    # pad bus (with chord changes every bar) --------------------------------------
    pad_l = np.zeros(N)
    pad_r = np.zeros(N)
    for bar in range(BARS):
        ch = chord_at(bar)
        dur = BAR + 1.2
        sig = pad_sig(ch, dur)
        # stereo spread via a small delay on the right channel
        add_mono(pad_l, pad_r, bar * BAR, sig, gain=1.75, pan=0.0)
    delay = int(0.012 * SR)
    pad_r2 = np.copy(pad_r)
    pad_r2[delay:] = pad_r2[:-delay]
    pad_r = 0.5 * (pad_r + pad_r2)

    # arp bus --------------------------------------------------------------------
    arp_l = np.zeros(N)
    arp_r = np.zeros(N)
    for i, e in enumerate(events["arp"]):
        pan = 0.55 if i % 2 == 0 else -0.55
        add_mono(arp_l, arp_r, e["t"], arp_sig(e["midi"], e["vel"]), gain=1.6, pan=pan)

    # lead bus -------------------------------------------------------------------
    lead_l = np.zeros(N)
    lead_r = np.zeros(N)
    for e in events["lead"]:
        s = lead_sig(e["midi"], e["dur"])
        add_mono(lead_l, lead_r, e["t"], s, gain=1.25, pan=-0.1)

    # bells ----------------------------------------------------------------------
    bell_l = np.zeros(N)
    bell_r = np.zeros(N)
    for i, e in enumerate(events["bells"]):
        add_mono(bell_l, bell_r, e["t"], bell_sig(e["midi"]), gain=1.4, pan=0.35 if i % 2 else -0.35)

    # fx bus ---------------------------------------------------------------------
    fx_l = np.zeros(N)
    fx_r = np.zeros(N)
    for t in events["impacts"]:
        add_mono(fx_l, fx_r, max(t - 0.05, 0.0), impact_sig(), gain=0.55)
    for r in events["risers"]:
        add_mono(fx_l, fx_r, r["t"], riser_sig(r["dur"]), gain=0.42)

    # sidechain from kicks -------------------------------------------------------
    duck = np.ones(N)
    for t in events["kicks"]:
        i = int(t * SR)
        ln = int(0.30 * SR)
        k = np.arange(min(ln, N - i))
        curve = 1.0 - 0.42 * np.exp(-k / (0.075 * SR))
        duck[i:i + len(k)] = np.minimum(duck[i:i + len(k)], curve)

    pad_l *= duck
    pad_r *= duck
    L += pad_l
    R += pad_r

    # reverb send ------------------------------------------------------------------
    ir_t = np.arange(int(2.6 * SR)) / SR
    ir = noise(len(ir_t)) * np.exp(-ir_t / 0.55)
    ir = fft_filter(ir, hi=5200)
    ir[: int(0.012 * SR)] = 0.0
    ir /= np.sqrt(np.sum(ir ** 2))

    send_l = arp_l * 0.35 + lead_l * 0.4 + bell_l * 0.6 + pad_l * 0.25
    send_r = arp_r * 0.35 + lead_r * 0.4 + bell_r * 0.6 + pad_r * 0.25
    n_conv = len(send_l) + len(ir) - 1
    nfft = 1 << (n_conv - 1).bit_length()
    irL = np.fft.rfft(ir, nfft)
    irR = np.fft.rfft(np.roll(ir, 97), nfft)
    rev_l = np.fft.irfft(np.fft.rfft(send_l, nfft) * irL, nfft)[:N]
    rev_r = np.fft.irfft(np.fft.rfft(send_r, nfft) * irR, nfft)[:N]

    # ping-pong delay on the lead --------------------------------------------------
    dl = np.zeros(N)
    dr = np.zeros(N)
    d = int(3 * BEAT / 4 * SR)
    for i, e in enumerate(events["lead"]):
        s = lead_sig(e["midi"], e["dur"]) * 0.4
        for k in range(1, 4):
            off = k * d
            g = 0.45 ** k
            if i + off < len(s) + int(e["t"] * SR):
                if k % 2:
                    add_mono(dl, dr, e["t"] + off / SR, s, gain=g, pan=0.6)
                else:
                    add_mono(dl, dr, e["t"] + off / SR, s, gain=g, pan=-0.6)

    mix_l = L + arp_l + lead_l + bell_l + fx_l + rev_l * 0.5 + dl
    mix_r = R + arp_r + lead_r + bell_r + fx_r + rev_r * 0.5 + dr

    # master fade ------------------------------------------------------------------
    t = np.arange(N) / SR
    fade = np.clip(t / 1.2, 0, 1) * np.clip((DURATION - t) / 2.5, 0, 1) ** 1.3
    mix_l *= fade
    mix_r *= fade

    # gentle glue + soft clip ---------------------------------------------------------
    mix_l = np.tanh(mix_l * 1.15) / np.tanh(1.15)
    mix_r = np.tanh(mix_r * 1.15) / np.tanh(1.15)
    peak = max(np.max(np.abs(mix_l)), np.max(np.abs(mix_r)), 1e-9)
    g = 0.93 / peak
    mix_l *= g
    mix_r *= g
    return mix_l, mix_r


# --------------------------------------------------------------------------- analysis
def band_envelopes(mix_l, mix_r):
    mono = 0.5 * (mix_l + mix_r)
    win = np.hanning(2048)
    freqs = np.fft.rfftfreq(2048, 1.0 / SR)
    rms = np.zeros(FRAMES)
    low = np.zeros(FRAMES)
    mid = np.zeros(FRAMES)
    high = np.zeros(FRAMES)
    for i in range(FRAMES):
        a = i * HOP
        seg = mono[a:a + 2048]
        if len(seg) < 2048:
            seg = np.pad(seg, (0, 2048 - len(seg)))
        rms[i] = np.sqrt(np.mean(seg ** 2))
        spec = np.abs(np.fft.rfft(seg * win)) ** 2
        low[i] = np.sum(spec[(freqs >= 25) & (freqs < 180)])
        mid[i] = np.sum(spec[(freqs >= 180) & (freqs < 2200)])
        high[i] = np.sum(spec[freqs >= 2200])

    def norm(x):
        x = np.sqrt(x)
        ref = np.percentile(x, 97)
        x = np.clip(x / max(ref, 1e-9), 0.0, 1.0)
        k = np.hanning(9)
        k /= k.sum()
        return np.convolve(x, k, mode="same")

    return (norm(rms), norm(low), norm(mid), norm(high))


def write_wav(path, left, right):
    data = np.stack([left, right], axis=1)
    data = np.clip(data, -1.0, 1.0)
    pcm = (data * 32767.0).astype(np.int16)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def write_timeline(path, envs):
    rms, low, mid, high = envs

    def r(x):
        return round(float(x), 3)

    def arr(x):
        return [round(float(v), 4) for v in x]

    tl = {
        "duration": DURATION,
        "bpm": BPM,
        "fps": FPS,
        "bar_sec": BAR,
        "sections": SECTIONS,
        "events": {
            "kicks": [r(t) for t in events["kicks"]],
            "snares": [r(t) for t in events["snares"]],
            "hats": [r(t) for t in events["hats"]],
            "open_hats": [r(t) for t in events["open_hats"]],
            "impacts": [r(t) for t in events["impacts"]],
            "risers": [{"t": r(e["t"]), "dur": r(e["dur"])} for e in events["risers"]],
            "bells": [{"t": r(e["t"]), "midi": e["midi"]} for e in events["bells"]],
            "arp": [{"t": r(e["t"]), "midi": e["midi"], "vel": r(e["vel"])} for e in events["arp"]],
            "bass": [{"t": r(e["t"]), "midi": e["midi"], "vel": r(e["vel"])} for e in events["bass"]],
            "lead": [{"t": r(e["t"]), "dur": r(e["dur"]), "midi": e["midi"]} for e in events["lead"]],
        },
        "env": {"rms": arr(rms), "low": arr(low), "mid": arr(mid), "high": arr(high)},
    }
    path.write_text(json.dumps(tl, separators=(",", ":")) + "\n")


def main():
    OUT_AUDIO.mkdir(parents=True, exist_ok=True)
    left, right = render()
    write_wav(OUT_AUDIO / "bloom.wav", left, right)
    envs = band_envelopes(left, right)
    write_timeline(OUT_AUDIO / "timeline.json", envs)

    mono = 0.5 * (left + right)
    print("PHONON BLOOM -- score rendered")
    print("  duration      : %.2f s" % DURATION)
    print("  peak          : %.3f" % np.max(np.abs(mono)))
    print("  rms           : %.3f" % np.sqrt(np.mean(mono ** 2)))
    for i, sec in enumerate(SECTIONS):
        a = int(sec["t"] * SR)
        b = int((SECTIONS[i + 1]["t"] if i + 1 < len(SECTIONS) else DURATION) * SR)
        seg = mono[a:b]
        print("  %-18s rms %.3f  peak %.3f" % (sec["name"], np.sqrt(np.mean(seg ** 2)), np.max(np.abs(seg))))


if __name__ == "__main__":
    main()
