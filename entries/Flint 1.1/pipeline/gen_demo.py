#!/usr/bin/env python3
"""Reproducible audio + timeline generator for NEON FORGE (Flint 1.1).

128 BPM, 32 bars = 60.0 s. Three acts at t=0 / 20.0 / 45.0.
Writes ../assets/audio/track.wav and ../assets/audio/timeline.json
(float curves kick/bass/hat/melody/rms sampled at 60 fps).
Run:  python3 gen_demo.py
"""
import json
import pathlib
import wave

import numpy as np

SR = 32000
BPM = 128.0
BEAT = 60.0 / BPM
BAR = 4 * BEAT
BARS = 32
DUR = BARS * BAR
FPS = 60
ACT1_END = 20.0
ACT2_END = 45.0
N = int(SR * DUR)
frames = int(DUR * FPS)
rng = np.random.default_rng(4711)
out = pathlib.Path(__file__).resolve().parent.parent / "assets" / "audio"
out.mkdir(parents=True, exist_ok=True)

mix = np.zeros(N)
kick_env = np.zeros(N)
bass_env = np.zeros(N)
hat_env = np.zeros(N)
melody_env = np.zeros(N)


def add(buf, start, sig, gain=1.0):
    i = int(round(start * SR))
    if i >= len(buf) or i < 0:
        return
    j = min(len(buf), i + len(sig))
    buf[i:j] += sig[: j - i] * gain


def decay_env(n, rate, attack=0.003):
    t = np.arange(n) / SR
    return np.minimum(1.0, t / max(attack, 1e-6)) * np.exp(-t * rate)


def midi_to_freq(m):
    return 440.0 * 2.0 ** ((m - 69) / 12.0)


def kick():
    n = int(0.32 * SR)
    t = np.arange(n) / SR
    f = 42.0 + 125.0 * np.exp(-t * 26.0)
    ph = 2 * np.pi * np.cumsum(f) / SR
    return np.sin(ph) * np.exp(-t * 8.0) + 0.25 * np.sin(2 * np.pi * 90 * t) * np.exp(-t * 30)


def hat(open_=False):
    dur = 0.28 if open_ else 0.045
    n = int(dur * SR)
    x = rng.standard_normal(n)
    x = np.diff(x, prepend=0.0)
    x = np.diff(x, prepend=0.0)  # crude double high-pass
    return x * np.exp(-np.arange(n) / SR * (10 if open_ else 65))


def sub_bass(freq, dur):
    n = int(dur * SR)
    t = np.arange(n) / SR
    env = np.minimum(1.0, t * 120.0) * np.exp(-t * 3.2)
    return (np.sin(2 * np.pi * freq * t)
            + 0.35 * np.sin(2 * np.pi * freq * 2 * t)
            + 0.12 * np.sin(2 * np.pi * freq * 3.01 * t)) * env


def pad(freqs, dur):
    n = int(dur * SR)
    t = np.arange(n) / SR
    s = np.zeros(n)
    for f in freqs:
        s += np.sin(2 * np.pi * f * t) + 0.45 * np.sin(2 * np.pi * f * 1.003 * t)
        s += 0.3 * np.sin(2 * np.pi * f * 2.0 * t)
    env = np.minimum(1.0, t * 1.5) * np.minimum(1.0, np.maximum(0.0, dur - t) * 1.5)
    return s / len(freqs) * env


def fm_bell(f, dur=0.34):
    n = int(dur * SR)
    t = np.arange(n) / SR
    mod = np.sin(2 * np.pi * f * 2.76 * t) * np.exp(-t * 14.0)
    s = np.sin(2 * np.pi * f * t + 3.2 * mod)
    return s * np.exp(-t * 7.0)


def pluck(f, dur=0.42):
    n = int(dur * SR)
    t = np.arange(n) / SR
    s = (np.sin(2 * np.pi * f * t)
         + 0.55 * np.sin(2 * np.pi * f * 2.0 * t)
         + 0.28 * np.sin(2 * np.pi * f * 3.0 * t)
         + 0.12 * np.sin(2 * np.pi * f * 4.2 * t))
    return s * np.exp(-t * 6.5)


def riser(dur):
    n = int(dur * SR)
    t = np.arange(n) / SR
    x = np.diff(rng.standard_normal(n), prepend=0.0)
    sweep = np.sin(2 * np.pi * (300 + 2400 * (t / dur) ** 2) * t)
    return (x * 0.4 + sweep * 0.18) * (t / dur) ** 2


# Am - F - C - G, one chord per bar (roots and chord tones, MIDI)
prog = [(45, [57, 60, 64]), (41, [53, 57, 60]), (48, [55, 60, 64]), (43, [55, 59, 62])]
lead_motif = [12, 16, 19, 16, 21, 19, 16, 12]

for bar in range(BARS):
    t0 = bar * BAR
    root, chord = prog[bar % 4]
    act = 0 if t0 < ACT1_END else (1 if t0 < ACT2_END else 2)

    # pad bed (all acts, quieter under the full band)
    add(mix, t0, pad([midi_to_freq(m) for m in chord], BAR), 0.17 if act == 0 else 0.11)

    # risers into Acts II and III
    if t0 >= ACT1_END - BAR and t0 <= ACT1_END:
        add(mix, t0, riser(2 * BAR), 0.6)
    if t0 >= ACT2_END - BAR and t0 <= ACT2_END:
        add(mix, t0, riser(2 * BAR), 0.6)

    # kick: four on the floor from bar 2
    if bar >= 2:
        for b in range(4):
            tb = t0 + b * BEAT
            k = kick()
            add(mix, tb, k, 0.95)
            add(kick_env, tb, decay_env(len(k), 7.0), 1.0)

    # hats: 8ths in Act I, 16ths later, open offbeats in Act III
    steps = 8 if act == 0 else 16
    step_dur = BAR / steps
    for s in range(steps):
        th = t0 + s * step_dur
        open_ = act == 2 and s % 4 == 2
        hs = hat(open_)
        accent = 1.0 if s % (steps // 4) == 0 else 0.55
        add(mix, th, hs, (0.16 if open_ else 0.11) * accent)
        add(hat_env, th, decay_env(len(hs), 18 if open_ else 40), accent)

    # sub bass: sparse in Act I, driving offbeats in II, octaves in III
    if bar >= 2:
        if act == 0:
            notes = [(q * BEAT / 2, root) for q in (1, 3, 5, 7)]
        elif act == 1:
            notes = [(q * BEAT / 2, root + (12 if q % 4 == 3 else 0)) for q in range(8)]
        else:
            notes = [(q * BEAT / 2, root + (12 if q % 2 else 0)) for q in range(8)]
        for offset, midi_note in notes:
            bn = sub_bass(midi_to_freq(midi_note), BEAT / 2 * 0.92)
            add(mix, t0 + offset, bn, 0.6 if act < 2 else 0.68)
            add(bass_env, t0 + offset, decay_env(len(bn), 5.0), 1.0)

    # FM bell arpeggio: 8ths in Act I, 16ths later
    arp_tones = [chord[0] + 12, chord[1] + 12, chord[2] + 12, chord[1] + 24]
    for s in range(steps):
        bell = fm_bell(midi_to_freq(arp_tones[s % 4]))
        gain = 0.13 if act == 0 else (0.15 if act == 1 else 0.17)
        add(mix, t0 + s * step_dur, bell, gain)
        add(melody_env, t0 + s * step_dur, decay_env(len(bell), 8.0), 0.8)

    # Act-III lead pluck motif
    if act == 2:
        for s, off in enumerate(lead_motif):
            sig = pluck(midi_to_freq(root + off))
            add(mix, t0 + s * BEAT / 2, sig, 0.20)
            add(melody_env, t0 + s * BEAT / 2, decay_env(len(sig), 6.0), 1.0)

# master: gentle fade-out over the last 1.5 s, soft clip, normalise
tt = np.arange(N) / SR
mix *= np.minimum(1.0, (DUR - tt) / 1.5)
mix = np.tanh(mix * 1.15)
peak = float(np.max(np.abs(mix))) if N else 0.0
if peak > 0.0:
    mix = mix / peak * 0.92

with wave.open(str(out / "track.wav"), "wb") as w:
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes((mix * 32767).astype(np.int16).tobytes())


def sample(env):
    idx = (np.arange(frames) / FPS * SR).astype(int)
    return [round(float(v), 3) for v in np.clip(env[np.minimum(idx, N - 1)], 0, 1)]


chunk = int(SR / FPS)
rms = []
for i in range(frames):
    seg = mix[i * chunk:(i + 1) * chunk]
    rms.append(min(1.0, round(float(np.sqrt(np.mean(seg ** 2))) * 2.4, 3)))

tl = {
    "bpm": BPM, "fps": FPS, "duration": DUR, "frames": frames,
    "acts": [
        {"name": "I // IGNITION", "start": 0.0},
        {"name": "II // BLOOM", "start": ACT1_END},
        {"name": "III // RELEASE", "start": ACT2_END},
    ],
    "kick": sample(kick_env), "bass": sample(bass_env),
    "hat": sample(hat_env), "melody": sample(melody_env), "rms": rms,
}
(out / "timeline.json").write_text(json.dumps(tl, separators=(",", ":")))
kick_hits = sum(1 for v in tl["kick"] if v > 0.9)
print("wrote track.wav (%.1fs) and timeline.json (%d frames, %d kick hits, rms peak %.2f)"
      % (DUR, frames, kick_hits, max(rms)))
