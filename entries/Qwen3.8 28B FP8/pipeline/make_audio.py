#!/usr/bin/env python3
"""Reproduzierbare Audio-Generierung fuer den Qwen3.8 28B FP8-Entry 'Aftershine'.

Erzeugt:
  ../assets/audio/track.wav    (Mono, 44.1 kHz, 16-bit PCM)
  ../assets/data/timeline.json (Beats, RMS-Energie je Sekunde, Akt-Grenzen)

Nur numpy + stdlib, deterministisch (fixer Seed).
"""
import json
import math
import os
import wave

import numpy as np

SR = 44100
BPM = 122.0
BEAT = 60.0 / BPM
BAR = 4.0 * BEAT
BARS = 38
DUR = BARS * BAR
HERE = os.path.dirname(os.path.abspath(__file__))
OUT_WAV = os.path.join(HERE, "..", "assets", "audio", "track.wav")
OUT_TL = os.path.join(HERE, "..", "assets", "data", "timeline.json")
RNG = np.random.default_rng(20261218)

N = int(math.ceil(DUR * SR))
MIX = np.zeros(N)

ACTS = [[0.0, 25.0], [25.0, 50.0], [50.0, round(DUR, 3)]]
BEAT_EVENTS = []

# Am, F, C, G (root freq + Arp-Tonhoehe 4ter bis 7te Stufe)
PROG = [
    (110.00, [220.00, 261.63, 329.63, 440.00]),
    (87.31, [174.61, 220.00, 261.63, 349.23]),
    (130.81, [261.63, 329.63, 392.00, 523.25]),
    (98.00, [196.00, 246.94, 293.66, 392.00]),
]


def add(sig: np.ndarray, t0: float) -> None:
    i0 = int(t0 * SR)
    if i0 >= N:
        return
    i1 = min(N, i0 + len(sig))
    MIX[i0:i1] += sig[: i1 - i0]


def lp(x: np.ndarray, fc: float) -> np.ndarray:
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    g = np.clip(1.0 - (f / max(fc, 1.0)) ** 2, 0.0, 1.0)
    g *= g
    return np.fft.irfft(X * g, len(x))


def hp(x: np.ndarray, fc: float) -> np.ndarray:
    return x - lp(x, fc)


def saw_harmonics(freq: float, dur: float, n_harm: int, roll: float) -> np.ndarray:
    n = int(dur * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for k in range(1, n_harm + 1):
        w = 1.0 / (1.0 + (k / roll) ** 2)
        out += (np.sin(2.0 * math.pi * freq * k * t)) * (w / k)
    return out * (2.0 / math.pi)


def env_ad(n: int, a: float, d: float, s_level: float = 1.0, r: float = 0.0) -> np.ndarray:
    t = np.arange(n) / SR
    e = np.clip(t / a, 0.0, 1.0)
    body = s_level * np.exp(-np.clip(t - a, 0.0, None) / d)
    e = np.where(t < a, e, body)
    if r > 0.0:
        trel = (n - 1) - np.arange(n)
        e = np.minimum(e, np.clip(trel / (r * SR), 0.0, 1.0))
    return e


def kick(strength: float = 1.0) -> np.ndarray:
    n = int(0.32 * SR)
    t = np.arange(n) / SR
    f = 42.0 + (165.0 - 42.0) * np.exp(-t / 0.028)
    phase = 2.0 * math.pi * np.cumsum(f) / SR
    body = np.sin(phase) * np.exp(-t / 0.088)
    click = hp(RNG.standard_normal(n), 3000.0) * np.exp(-t / 0.004) * 0.35
    return (body + click) * strength


def hat(strength: float, dur: float) -> np.ndarray:
    n = int(dur * SR)
    t = np.arange(n) / SR
    return hp(RNG.standard_normal(n), 7000.0) * np.exp(-t / (dur * 0.28)) * strength


def clap(strength: float) -> np.ndarray:
    n = int(0.22 * SR)
    t = np.arange(n) / SR
    noise = lp(hp(RNG.standard_normal(n), 800.0), 5000.0)
    spikes = np.exp(-t / 0.022) + 0.65 * np.exp(-np.clip(t - 0.026, 0.0, None) / 0.022)
    tone = np.sin(2.0 * math.pi * 190.0 * t) * np.exp(-t / 0.055) * 0.5
    return (noise * spikes + tone) * strength * 0.8


def bass_note(freq: float, dur: float, strength: float) -> np.ndarray:
    n = int(dur * SR)
    wave = saw_harmonics(freq, dur, 10, 5.0)
    e = env_ad(n, 0.006, max(dur * 0.5, 0.08), 0.8, 0.05)
    return wave * e * strength * 0.6


def pluck(freq: float, strength: float) -> np.ndarray:
    n = int(0.30 * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for k, a in ((1, 1.0), (2, 0.5), (3, 0.3), (5, 0.15)):
        out += np.sin(2.0 * math.pi * freq * k * t) * a * np.exp(-t * k / 0.11)
    return out * strength * 0.5


def pad_chord(freqs, dur: float, strength: float, attack: float = 0.9) -> np.ndarray:
    n = int(dur * SR)
    out = np.zeros(n)
    for f in freqs:
        for det in (0.997, 1.004):
            out += saw_harmonics(f * det, dur, 12, 8.0) * 0.5
    e = np.clip(np.arange(n) / SR / attack, 0.0, 1.0) ** 2
    e *= np.clip((n - np.arange(n)) / SR / 1.1, 0.0, 1.0)
    return out * e * strength * 0.16


def riser(dur: float) -> np.ndarray:
    n = int(dur * SR)
    t = np.arange(n) / SR
    p = t / dur
    f = 240.0 + 900.0 * p * p
    phase = 2.0 * math.pi * np.cumsum(f) / SR
    tone = np.sin(phase) * (p**2) * 0.14
    noise = hp(RNG.standard_normal(n), 4000.0) * p * 0.10
    return tone + noise


def crash(strength: float) -> np.ndarray:
    n = int(1.8 * SR)
    t = np.arange(n) / SR
    return hp(RNG.standard_normal(n), 5000.0) * np.exp(-t / 0.5) * strength * 0.5


def main() -> None:
    sub = np.sin(2.0 * math.pi * 55.0 * np.arange(N) / SR) * (
        0.035 * (1.0 + 0.4 * np.sin(2.0 * math.pi * 0.11 * np.arange(N) / SR))
    )
    MIX[: len(sub)] += sub

    for bar in range(BARS):
        bar_t = bar * BAR
        root, arp_tones = PROG[bar % 4]
        if bar >= BARS - 2:
            root, arp_tones = PROG[0]

        add(pad_chord(arp_tones[:3], BAR * 1.02, 0.9 if bar >= BARS - 2 else 0.6), bar_t)

        for b in range(4):
            t = bar_t + b * BEAT
            if 4 <= bar <= 35:
                if (4 <= bar <= 11 and b % 2 == 0) or (12 <= bar <= 35):
                    if bar >= BARS - 2 and b > 0:
                        pass
                    else:
                        s = 0.85 if bar <= 11 else 1.0
                        add(kick(s), t)
                        BEAT_EVENTS.append([round(t, 3), round(s, 2)])
            if 16 <= bar <= 35 and b % 2 == 1:
                add(clap(0.9), t)
                BEAT_EVENTS.append([round(t, 3), 0.55])

            if bar <= 3:
                add(hat(0.16, 0.05), t + BEAT / 2)
            elif bar <= 11:
                add(hat(0.3, 0.05), t)
                add(hat(0.22, 0.04), t + BEAT / 2)
            elif bar <= 27:
                add(hat(0.32, 0.05), t)
                add(hat(0.34, 0.16), t + BEAT / 2)
            else:
                for s16 in range(4):
                    st = 0.30 if s16 % 2 == 0 else 0.20
                    add(hat(st, 0.05), t + s16 * BEAT / 4)

            if 4 <= bar <= 19 and b % 2 == 0:
                add(bass_note(root, BEAT * 0.9, 1.0), t)
            elif 20 <= bar <= 35:
                add(bass_note(root, BEAT * 0.42, 1.0), t)
                add(bass_note(root * (1.5 if bar >= 28 else 1.0), BEAT * 0.42, 0.7), t + BEAT / 2)
        if bar >= BARS - 2:
            add(bass_note(root, BAR * 0.95, 1.2), bar_t)

        if 8 <= bar <= 11:
            for e8 in range(8):
                tone = arp_tones[e8 % 4]
                add(pluck(tone, 0.5), bar_t + e8 * BEAT / 2)
        elif 12 <= bar <= 27:
            for e8 in range(8):
                tone = arp_tones[[0, 1, 2, 3, 2, 1, 2, 3][e8]] * (2.0 if e8 % 4 == 3 else 1.0)
                add(pluck(tone, 0.7), bar_t + e8 * BEAT / 2)
        elif 28 <= bar <= 35:
            for e16 in range(16):
                tone = arp_tones[e16 % 4] * (2.0 if e16 % 8 >= 4 else 1.0)
                add(pluck(tone, 1.0 if e16 % 4 == 0 else 0.8), bar_t + e16 * BEAT / 4)

    add(riser(BAR * 4), (BARS - 14) * BAR)
    for t_crash, s in ((4 * BAR, 0.5), (28 * BAR, 1.0), ((BARS - 2) * BAR, 0.7)):
        add(crash(s), t_crash)
        BEAT_EVENTS.append([round(t_crash, 3), s])

    mix = MIX
    fade_in = int(0.3 * SR)
    fade_out = int(1.4 * SR)
    mix[:fade_in] *= np.linspace(0.0, 1.0, fade_in)
    mix[-fade_out:] *= 0.5 * (1.0 + np.cos(np.linspace(0.0, math.pi, fade_out)))
    mix = np.tanh(mix / 0.7) * 0.92

    peak = float(np.max(np.abs(mix)))
    if peak > 0:
        mix *= 0.89 / peak

    os.makedirs(os.path.dirname(OUT_WAV), exist_ok=True)
    os.makedirs(os.path.dirname(OUT_TL), exist_ok=True)
    pcm = (mix * 32767.0).astype(np.int16)
    with wave.open(OUT_WAV, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())

    n_sec = int(math.ceil(DUR))
    energy = []
    for s in range(n_sec):
        seg = mix[s * SR : (s + 1) * SR]
        if len(seg) == 0:
            energy.append(0.0)
            continue
        rms = float(np.sqrt(np.mean(seg**2)))
        energy.append(rms)
    emax = max(energy) if energy else 1.0
    energy = [round(v / emax, 4) if emax > 0 else 0.0 for v in energy]

    BEAT_EVENTS.sort(key=lambda e: e[0])
    timeline = {
        "bpm": BPM,
        "duration_sec": round(DUR, 3),
        "acts": ACTS,
        "beats": BEAT_EVENTS,
        "energy_per_sec": energy,
    }
    with open(OUT_TL, "w") as f:
        json.dump(timeline, f)

    print(f"track: {os.path.relpath(OUT_WAV, HERE)}  {DUR:.3f}s  beats={len(BEAT_EVENTS)}")
    print(f"timeline: {os.path.relpath(OUT_TL, HERE)}")


if __name__ == "__main__":
    main()
