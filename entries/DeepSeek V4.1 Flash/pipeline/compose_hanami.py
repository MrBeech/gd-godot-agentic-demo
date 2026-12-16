#!/usr/bin/env python3
"""Deterministic score + timeline generator for HANAMI // NOCTURNE.

Synthesizes the complete 75 s stereo soundtrack from scratch with numpy
(additive pads, plucked koto, taiko/kick, shaker, FM temple bells, risers,
FFT convolution reverb, sidechain ducking) and analyses the finished mix
into a 60 fps envelope timeline with sample-accurate event markers.

Usage:  python3 pipeline/compose_hanami.py
Output: assets/audio/hanami_score.wav, assets/audio/timeline.json
"""
import json
import math
import wave
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
AUDIO_OUT = ROOT / "assets" / "audio" / "hanami_score.wav"
TIMELINE_OUT = ROOT / "assets" / "audio" / "timeline.json"

SR = 44100
DURATION = 75.0
BPM = 96.0
BEAT = 60.0 / BPM          # 0.625 s
ACT_LEN = 18.75            # 30 beats
FPS = 60

TAU = math.tau
N = int(round(SR * DURATION))
T = np.arange(N, dtype=np.float64) / SR

rng = np.random.default_rng(20261216)

# ----------------------------------------------------------------------------
# helpers
# ----------------------------------------------------------------------------

_SEMI = {"C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3, "E": 4, "F": 5,
         "F#": 6, "Gb": 6, "G": 7, "G#": 8, "Ab": 8, "A": 9, "A#": 10, "Bb": 10, "B": 11}


def freq(name):
    if name[1] in ("#", "b"):
        semi = _SEMI[name[:2]]
        octave = int(name[2:])
    else:
        semi = _SEMI[name[0]]
        octave = int(name[1:])
    midi = 12 * (octave + 1) + semi
    return 440.0 * (2.0 ** ((midi - 69) / 12.0))


def b2t(beat):
    return beat * BEAT


BUS = {name: [np.zeros(N, dtype=np.float32), np.zeros(N, dtype=np.float32)]
       for name in ("pad", "bass", "drum", "koto", "bell", "air")}


def add(bus, start_sec, signal, gain=1.0, pan=0.0):
    i0 = int(round(start_sec * SR))
    n_sig = len(signal)
    if i0 >= N:
        return
    n = min(n_sig, N - i0)
    if n <= 0:
        return
    if i0 < 0:
        signal = signal[-i0:]
        n = min(len(signal), N)
        i0 = 0
    angle = (pan + 1.0) * 0.25 * math.pi
    gl = math.cos(angle) * gain * 1.41421356 * 0.70710678
    gr = math.sin(angle) * gain * 1.41421356 * 0.70710678
    left, right = BUS[bus]
    left[i0:i0 + n] += (signal[:n] * gl).astype(np.float32)
    right[i0:i0 + n] += (signal[:n] * gr).astype(np.float32)


def spectral_filter(signal, gain_fn):
    n = len(signal)
    spec = np.fft.rfft(signal)
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    spec *= gain_fn(freqs)
    return np.fft.irfft(spec, n=n)


def lowpass_fn(cutoff, order=4):
    return lambda f: 1.0 / np.sqrt(1.0 + (f / cutoff) ** (2 * order))


def highpass_fn(cutoff, order=2):
    return lambda f: (f / cutoff) ** order / (1.0 + (f / cutoff) ** (2 * order)) ** 0.5


def bandpass_fn(center, width=0.45):
    def fn(f):
        safe = np.maximum(f, 1.0)
        return np.exp(-0.5 * ((np.log(safe / center)) / width) ** 2)
    return fn


# ----------------------------------------------------------------------------
# instruments
# ----------------------------------------------------------------------------

def synth_pad(notes, dur, attack=0.9, release=1.4, cutoff=900.0, voices=2, detune_cents=7.0):
    n = int(round((dur + release) * SR))
    tt = np.arange(n, dtype=np.float64) / SR
    out = np.zeros(n, dtype=np.float64)
    for note in notes:
        f0 = freq(note) if isinstance(note, str) else float(note)
        for v in range(voices):
            cents = detune_cents * ((v - (voices - 1) / 2.0) / max(1.0, (voices - 1) / 2.0))
            f = f0 * (2.0 ** (cents / 1200.0))
            phase = TAU * f * tt + rng.uniform(0.0, TAU)
            sig = np.zeros(n, dtype=np.float64)
            for k in range(1, 8):
                harmonic_cut = 1.0 / math.sqrt(1.0 + (k * f0 / cutoff) ** 4)
                amp = (1.0 / k) * harmonic_cut
                if amp < 0.015:
                    break
                sig += amp * np.sin(k * phase + k * 0.7)
            out += sig
    env = np.ones(n, dtype=np.float64)
    na = min(n, max(1, int(attack * SR)))
    nr = min(n, max(1, int(release * SR)))
    env[:na] = 0.5 - 0.5 * np.cos(np.linspace(0.0, math.pi, na))
    env[n - nr:] = 0.5 + 0.5 * np.cos(np.linspace(0.0, math.pi, nr))
    out *= env * (0.16 / max(1, len(notes) * voices))
    return out


def synth_pluck(f0, dur=1.8, decay=2.4, bright=0.9, amp=1.0):
    n = int(round(dur * SR))
    tt = np.arange(n, dtype=np.float64) / SR
    bend = 1.0 + 0.004 * np.exp(-tt * 35.0)
    phase = TAU * f0 * np.cumsum(bend) / SR
    out = np.zeros(n, dtype=np.float64)
    k = 1
    while k <= 14:
        inharm = 1.0 + 0.00045 * k * k
        ak = (1.0 / (k ** 1.15)) * math.exp(-k * (1.0 - bright) * 0.28)
        if ak < 0.004:
            break
        out += ak * np.sin(k * inharm * phase) * np.exp(-tt * (decay + 0.32 * k))
        k += 1
    # plectrum transient
    pick = rng.standard_normal(n) * np.exp(-tt * 260.0) * 0.18
    attack = np.minimum(1.0, tt / 0.0025)
    out = (out + pick) * attack
    return out * amp * 0.42


def synth_bell(f0, dur=5.5, amp=1.0):
    n = int(round(dur * SR))
    tt = np.arange(n, dtype=np.float64) / SR
    partials = ((1.0, 1.0, 0.55), (2.0, 0.52, 0.8), (2.76, 0.38, 1.1),
                (4.07, 0.22, 1.6), (5.4, 0.18, 2.1), (8.93, 0.09, 2.9))
    out = np.zeros(n, dtype=np.float64)
    for ratio, a, d in partials:
        out += a * np.sin(TAU * f0 * ratio * tt + ratio) * np.exp(-tt * d)
    beat = 0.5 + 0.5 * np.cos(TAU * 0.9 * tt)
    out *= (1.0 + 0.12 * beat) * np.minimum(1.0, tt / 0.004)
    return out * amp * 0.24


def synth_flute(f0, dur, amp=1.0):
    n = int(round(dur * SR))
    tt = np.arange(n, dtype=np.float64) / SR
    vib = 1.0 + 0.0055 * np.sin(TAU * 5.1 * tt) * np.minimum(1.0, tt / 0.8)
    phase = TAU * f0 * np.cumsum(vib) / SR
    sig = np.sin(phase) + 0.28 * np.sin(2.0 * phase) + 0.12 * np.sin(3.0 * phase)
    breath = rng.standard_normal(n)
    breath = spectral_filter(breath, bandpass_fn(f0 * 2.0, 0.7))
    breath *= 0.35
    env = np.ones(n, dtype=np.float64)
    na = min(n, int(0.55 * SR))
    nr = min(n, int(0.7 * SR))
    env[:na] = 0.5 - 0.5 * np.cos(np.linspace(0.0, math.pi, na))
    env[n - nr:] = 0.5 + 0.5 * np.cos(np.linspace(0.0, math.pi, nr))
    return (sig + breath) * env * amp * 0.075


def synth_kick(amp=1.0, f_start=118.0, f_end=46.0, decay=9.5, length=0.62, click=0.28):
    n = int(round(length * SR))
    tt = np.arange(n, dtype=np.float64) / SR
    f = f_end + (f_start - f_end) * np.exp(-tt * 26.0)
    phase = TAU * np.cumsum(f) / SR
    body = np.sin(phase) * np.exp(-tt * decay)
    body += 0.32 * np.sin(TAU * f_end * tt) * np.exp(-tt * decay * 0.42)
    transient = click * rng.standard_normal(n) * np.exp(-tt * 190.0)
    out = (body + transient) * np.minimum(1.0, tt / 0.0018)
    return out * amp


def _shaped_noise(kind, length=0.6):
    n = int(round(length * SR))
    w = rng.standard_normal(n)
    if kind == "hat":
        w = spectral_filter(w, highpass_fn(7200.0, 3))
    elif kind == "shaker":
        w = spectral_filter(w, bandpass_fn(6200.0, 0.35))
    elif kind == "clap":
        w = spectral_filter(w, bandpass_fn(1700.0, 0.5))
    elif kind == "air":
        w = spectral_filter(w, highpass_fn(1400.0, 2))
    w /= max(1e-9, np.sqrt(np.mean(w * w)))
    return w


_NOISE = {kind: _shaped_noise(kind, 1.0) for kind in ("hat", "shaker", "clap")}
_NOISE_CACHE = {}


def noise_of(kind, n):
    key = (kind, n)
    if key not in _NOISE_CACHE:
        _NOISE_CACHE[key] = _shaped_noise(kind, n / SR)
    return _NOISE_CACHE[key]


def synth_noise_hit(kind, amp=1.0, decay=40.0, length=0.35, flam=False):
    n = int(round(length * SR))
    tt = np.arange(n, dtype=np.float64) / SR
    base = _NOISE[kind][:n].copy()
    env = np.exp(-tt * decay)
    if flam:
        env = np.exp(-tt * decay) * 0.7 + np.exp(-np.abs(tt - 0.018) * 70.0) * 0.5
    return base * env * amp


def synth_taiko(amp=1.0, f_end=58.0, length=0.9, decay=6.5):
    n = int(round(length * SR))
    tt = np.arange(n, dtype=np.float64) / SR
    f = f_end + 85.0 * np.exp(-tt * 22.0)
    phase = TAU * np.cumsum(f) / SR
    body = np.sin(phase) * np.exp(-tt * decay)
    skin = noise_of("clap", n) * np.exp(-tt * 55.0) * 0.45
    out = (body + skin) * np.minimum(1.0, tt / 0.002)
    return out * amp


def synth_riser(dur, amp=1.0):
    n = int(round(dur * SR))
    tt = np.arange(n, dtype=np.float64) / SR
    f = 180.0 * (2.0 ** (3.6 * tt / dur))
    tone = np.sin(TAU * np.cumsum(f) / SR) * 0.35
    noise = noise_of("air", n) * 0.65
    rise = (tt / dur) ** 2.4
    fade_out = np.minimum(1.0, (dur - tt) / 0.05)
    return (tone + noise) * rise * fade_out * amp * 0.3


def synth_sweep_down(dur, amp=1.0):
    n = int(round(dur * SR))
    tt = np.arange(n, dtype=np.float64) / SR
    env = np.exp(-tt * (4.2 / dur))
    fire = noise_of("air", n) * env
    sub = np.sin(TAU * 55.0 * tt) * env * 0.5
    return (fire * 0.7 + sub) * amp * 0.35


# ----------------------------------------------------------------------------
# composition
# ----------------------------------------------------------------------------

KICKS = []
IMPACTS = []
BELLS = []
PLUCKS = []
CLAPS = []
TAIKOS = []

# Chord timeline: (start_beat, end_beat, bass_note, pad_notes, arp_notes)
CHORDS = [
    (0, 16, "D2", ["D2", "A2", "D3", "F3", "A3"], ["D4", "A4", "D5", "F5"]),
    (16, 30, "Bb1", ["Bb1", "F2", "Bb2", "D3", "F3"], ["Bb3", "D4", "F4", "Bb4"]),
    (30, 38, "D2", ["D2", "A2", "D3", "F3", "A3"], ["D4", "A4", "D5", "F5"]),
    (38, 46, "F2", ["F2", "C3", "F3", "A3", "C4"], ["F4", "A4", "C5", "F5"]),
    (46, 54, "Bb1", ["Bb1", "F2", "Bb2", "D3", "F3"], ["Bb3", "D4", "F4", "Bb4"]),
    (54, 60, "C2", ["C2", "G2", "C3", "E3", "G3"], ["C4", "E4", "G4", "C5"]),
    (60, 68, "D2", ["D2", "A2", "D3", "F3", "A3"], ["D4", "A4", "D5", "F5"]),
    (68, 76, "Bb1", ["Bb1", "F2", "Bb2", "D3", "F3"], ["Bb3", "D4", "F4", "Bb4"]),
    (76, 84, "F2", ["F2", "C3", "F3", "A3", "C4"], ["F4", "A4", "C5", "F5"]),
    (84, 90, "C2", ["C2", "G2", "C3", "E3", "G3"], ["C4", "E4", "G4", "C5"]),
    (90, 98, "Bb1", ["Bb1", "F2", "Bb2", "D3", "F3"], ["Bb3", "D4", "F4", "Bb4"]),
    (98, 106, "F2", ["F2", "C3", "F3", "A3", "C4"], ["F4", "A4", "C5", "F5"]),
    (106, 120, "D2", ["D2", "A2", "D3", "F3", "A3"], ["D4", "A4", "D5", "F5"]),
]


def act_of_beat(beat):
    return min(3, int(beat // 30.0))


def build_pads():
    for start, end, _bass, notes, arp in CHORDS:
        act = act_of_beat(start)
        cutoff = [520.0, 900.0, 1650.0, 620.0][act]
        attack = [1.6, 0.7, 0.35, 1.2][act]
        release = [1.8, 1.0, 0.8, 2.2][act]
        dur = b2t(end - start)
        pad = synth_pad(notes, dur, attack=attack, release=release, cutoff=cutoff)
        add("pad", b2t(start), pad, gain=1.0)
        if act == 2:
            high = [freq(n) * 2.0 for n in notes[1:]]
            shimmer = synth_pad(high, dur, attack=0.5, release=0.9, cutoff=3400.0,
                                voices=2, detune_cents=11.0)
            add("pad", b2t(start), shimmer, gain=0.42)


def build_bass():
    for start, end, bass, _notes, _arp in CHORDS:
        act = act_of_beat(start)
        f = freq(bass)
        if f < 62.0:
            f *= 2.0
        if act == 0:
            # long sub swell underneath the pad
            dur = b2t(end - start)
            n = int(dur * SR)
            tt = np.arange(n) / SR
            env = np.minimum(1.0, tt / 1.8) * np.minimum(1.0, (dur - tt) / 1.2)
            sig = np.sin(TAU * f * tt) * env * 0.14
            add("bass", b2t(start), sig)
        elif act == 3:
            dur = b2t(end - start)
            n = int(dur * SR)
            tt = np.arange(n) / SR
            env = np.minimum(1.0, tt / 0.6) * np.minimum(1.0, (dur - tt) / 0.8)
            sig = (np.sin(TAU * f * tt) + 0.25 * np.sin(TAU * 2 * f * tt)) * env * 0.2
            add("bass", b2t(start), sig)
        else:
            step = 0.5 if act == 1 else 0.25
            beat = start
            idx = 0
            while beat < end - 0.01:
                # syncopated 8th pattern in act 2, driving 16ths with octave lift in act 3
                if act == 1:
                    play = (idx % 8) in (0, 1, 2, 4, 5, 6, 7)
                else:
                    play = True
                if play:
                    dur = BEAT * (0.40 if act == 1 else 0.21)
                    n = int(dur * SR)
                    tt = np.arange(n) / SR
                    oct_f = f * (2.0 if (act == 2 and (idx % 8) in (3, 7)) else 1.0)
                    sig = np.sin(TAU * oct_f * tt) + 0.34 * np.sin(TAU * 2 * oct_f * tt)
                    sig += 0.12 * np.sin(TAU * 3 * oct_f * tt)
                    env = np.minimum(1.0, tt / 0.008) * np.exp(-tt * (9.0 if act == 1 else 12.0))
                    amp = 0.5 if act == 1 else 0.62
                    if act == 2 and idx % 4 == 0:
                        amp = 0.72
                    add("bass", b2t(beat), sig * env * amp)
                beat += step
                idx += 1


def build_drums():
    # --- Act 1: distant heartbeat ---
    for beat, amp in ((0.0, 0.85), (16.0, 0.55)):
        sig = synth_taiko(amp, f_end=44.0, length=1.6, decay=3.2)
        add("drum", b2t(beat), sig, gain=0.8)
        TAIKOS.append(round(b2t(beat), 4))
        IMPACTS.append(round(b2t(beat), 4))
    # soft shaker pulse in the second half of act 1
    beat = 16.0
    while beat < 29.0:
        amp = 0.045 + 0.04 * ((beat - 16.0) / 13.0)
        add("drum", b2t(beat), synth_noise_hit("shaker", amp, decay=34.0, length=0.16),
            pan=0.35)
        beat += 0.5

    # --- Act 2 & 3: grooves ---
    for beat in np.arange(30.0, 90.0, 1.0):
        act = 2 if beat >= 60.0 else 1
        amp = 0.78 if act == 1 else 0.92
        accent = 1.0 if (int(beat) % 4 == 0) else 0.86
        kick = synth_kick(amp * accent, decay=10.5 if act == 1 else 9.0)
        add("drum", b2t(beat), kick, gain=0.9)
        KICKS.append(round(b2t(beat), 4))
        if act == 2:
            # syncopated ghost kick before beats 2 and 4
            if int(beat) % 4 in (1, 3):
                gk = synth_kick(0.45, f_start=95.0, f_end=44.0, decay=14.0, length=0.35, click=0.16)
                add("drum", b2t(beat + 0.75), gk, gain=0.8)
                KICKS.append(round(b2t(beat + 0.75), 4))

    # act 2 backbeat clap on 2 and 4
    for beat in np.arange(30.0, 60.0, 1.0):
        if int(beat) % 2 == 1:
            add("drum", b2t(beat), synth_noise_hit("clap", 0.22, decay=26.0, length=0.32, flam=True), pan=-0.08)
            CLAPS.append(round(b2t(beat), 4))
    # act 2 offbeat hats, act 3 sixteenth hats
    beat = 30.0
    while beat < 60.0:
        add("drum", b2t(beat + 0.5), synth_noise_hit("hat", 0.085, decay=58.0, length=0.14), pan=0.28)
        if beat >= 46.0:
            add("drum", b2t(beat + 0.25), synth_noise_hit("hat", 0.035, decay=80.0, length=0.09), pan=-0.3)
        beat += 1.0
    beat = 60.0
    while beat < 90.0:
        for sub, amp in ((0.0, 0.06), (0.25, 0.035), (0.5, 0.095), (0.75, 0.04)):
            add("drum", b2t(beat + sub),
                synth_noise_hit("hat", amp, decay=62.0, length=0.13),
                pan=0.3 if sub in (0.0, 0.5) else -0.32)
        if beat >= 76.0:
            add("drum", b2t(beat + 0.5), synth_noise_hit("hat", 0.07, decay=13.0, length=0.4), pan=0.1)
        beat += 1.0
    # act 3 claps
    for beat in np.arange(60.0, 90.0, 1.0):
        if int(beat) % 2 == 1:
            add("drum", b2t(beat), synth_noise_hit("clap", 0.3, decay=24.0, length=0.35, flam=True))
            CLAPS.append(round(b2t(beat), 4))

    # taiko accents every other bar in act 2, every bar start in act 3
    for beat in np.arange(30.0, 60.0, 4.0):
        sig = synth_taiko(0.5, f_end=52.0, length=0.8, decay=8.0)
        add("drum", b2t(beat), sig, gain=0.75)
        TAIKOS.append(round(b2t(beat), 4))
    for beat in np.arange(60.0, 90.0, 4.0):
        sig = synth_taiko(0.68, f_end=50.0, length=0.9, decay=7.0)
        add("drum", b2t(beat), sig, gain=0.85)
        TAIKOS.append(round(b2t(beat), 4))

    # fill into act 3 (beats 88 .. 90) and into act 4 (beats 119..120 not needed)
    fill_idx = 0
    for beat in np.arange(88.0, 90.0, 0.25):
        amp = 0.35 + 0.5 * (fill_idx / 7.0)
        sig = synth_taiko(amp, f_end=68.0 + fill_idx * 3.0, length=0.45, decay=14.0)
        add("drum", b2t(beat), sig, gain=0.9, pan=(-0.3 + 0.1 * fill_idx))
        TAIKOS.append(round(b2t(beat), 4))
        fill_idx += 1

    # --- Act 4: fading heartbeat ---
    for beat, amp in ((90.0, 0.8), (94.0, 0.55), (98.0, 0.48), (102.0, 0.4),
                      (106.0, 0.34), (110.0, 0.26), (114.0, 0.18)):
        sig = synth_kick(amp, f_start=100.0, f_end=42.0, decay=7.5, length=0.7, click=0.12)
        add("drum", b2t(beat), sig, gain=0.8)
        KICKS.append(round(b2t(beat), 4))
    beat = 90.0
    while beat < 112.0:
        amp = 0.05 * (1.0 - (beat - 90.0) / 24.0)
        add("drum", b2t(beat), synth_noise_hit("shaker", amp, decay=30.0, length=0.18), pan=0.38)
        beat += 1.0

    # impacts at the act boundaries + down-sweeps
    for beat, amp in ((0.0, 0.9), (30.0, 1.0), (60.0, 1.0), (90.0, 0.95)):
        add("air", b2t(beat), synth_sweep_down(3.2, amp), gain=0.8)
        IMPACTS.append(round(b2t(beat), 4))
    # risers into acts 2, 3 and 4
    for end_beat, dur in ((30.0, 7.5), (60.0, 7.5), (90.0, 5.0)):
        add("air", b2t(end_beat) - dur, synth_riser(dur, 0.8), gain=0.8)


def build_koto():
    # --- Act 1: sparse hirajoshi phrases over the drone ---
    act1 = [
        (1.5, "A4", 0.62), (3.0, "D5", 0.55), (5.5, "Bb4", 0.55), (8.0, "A4", 0.5),
        (10.0, "G4", 0.45), (11.5, "Eb4", 0.42), (13.0, "D4", 0.55),
        (16.5, "D5", 0.6), (18.0, "Bb4", 0.5), (19.5, "G4", 0.46), (21.0, "A4", 0.5),
        (22.5, "Bb4", 0.55), (24.0, "D5", 0.6), (25.5, "Eb5", 0.5), (27.0, "D5", 0.48),
        (28.5, "A4", 0.45),
    ]
    for beat, note, amp in act1:
        pan = -0.35 + 0.7 * ((beat * 0.37) % 1.0)
        add("koto", b2t(beat), synth_pluck(freq(note), 2.2, decay=1.9, bright=0.82, amp=amp), pan=pan)
        PLUCKS.append(round(b2t(beat), 4))

    # --- Act 2 & 3: arpeggios locked to the chord progression ---
    arp_pattern_a2 = (0, 1, 2, 3, 2, 1, 2, 3)
    arp_pattern_a3 = (0, 2, 1, 3, 2, 1, 3, 2, 0, 3, 2, 1, 3, 2, 1, 2)
    for start, end, _bass, _notes, arp in CHORDS:
        act = act_of_beat(start)
        if act == 1:
            beat = start
            idx = 0
            while beat < end - 0.01:
                note = arp[arp_pattern_a2[idx % len(arp_pattern_a2)]]
                vel = 0.34 if idx % 4 != 0 else 0.46
                pan = -0.45 + 0.9 * ((idx % 8) / 7.0)
                add("koto", b2t(beat),
                    synth_pluck(freq(note), 1.4, decay=3.4, bright=0.88, amp=vel), pan=pan)
                PLUCKS.append(round(b2t(beat), 4))
                beat += 0.5
                idx += 1
        elif act == 2:
            beat = start
            idx = 0
            while beat < end - 0.01:
                note = arp[arp_pattern_a3[idx % len(arp_pattern_a3)]]
                octave_up = 2.0 if idx % 16 in (7, 15) else 1.0
                vel = 0.24 if idx % 4 != 0 else 0.34
                pan = -0.5 + 1.0 * ((idx % 16) / 15.0)
                add("koto", b2t(beat),
                    synth_pluck(freq(note) * octave_up, 0.9, decay=5.2, bright=0.95, amp=vel), pan=pan)
                PLUCKS.append(round(b2t(beat), 4))
                beat += 0.25
                idx += 1

    # --- Act 3 lead melody (hirajoshi, long plucks + octave echo) ---
    lead = [
        (60.0, "D5", 0.62), (62.0, "F5", 0.56), (63.5, "A5", 0.62), (65.0, "G5", 0.5),
        (66.0, "F5", 0.5), (67.5, "Eb5", 0.48),
        (68.0, "F5", 0.6), (69.5, "D5", 0.54), (71.0, "Bb4", 0.5), (72.0, "D5", 0.5),
        (73.5, "F5", 0.56), (75.0, "G5", 0.5),
        (76.0, "A5", 0.62), (77.5, "C6", 0.5), (79.0, "A5", 0.52), (80.5, "G5", 0.46),
        (82.0, "F5", 0.5), (83.5, "A5", 0.54),
        (84.0, "G5", 0.56), (85.0, "E5", 0.5), (86.0, "G5", 0.52), (87.0, "A5", 0.56),
        (88.0, "C6", 0.6), (89.0, "D6", 0.62),
    ]
    for beat, note, amp in lead:
        f = freq(note)
        add("koto", b2t(beat), synth_pluck(f, 2.4, decay=1.7, bright=1.0, amp=amp), pan=-0.1)
        add("koto", b2t(beat) + BEAT * 0.75, synth_pluck(f * 2.0, 1.6, decay=2.2, bright=1.0, amp=amp * 0.24), pan=0.45)
        PLUCKS.append(round(b2t(beat), 4))

    # --- Act 4: descending requiem ---
    act4 = [
        (91.0, "D5", 0.55), (93.5, "A4", 0.48), (96.0, "Bb4", 0.5), (98.5, "F4", 0.44),
        (101.0, "A4", 0.46), (103.5, "G4", 0.42), (106.0, "D5", 0.5), (108.5, "A4", 0.43),
        (111.0, "D4", 0.46), (113.5, "D5", 0.5),
    ]
    for beat, note, amp in act4:
        pan = -0.3 + 0.6 * ((beat * 0.41) % 1.0)
        add("koto", b2t(beat), synth_pluck(freq(note), 3.2, decay=1.3, bright=0.8, amp=amp), pan=pan)
        PLUCKS.append(round(b2t(beat), 4))


def build_bells_and_air():
    # airy flute lines in acts 1 and 4
    for beat, dur, note, amp in ((6.0, 7.5, "D4", 0.9), (14.5, 6.0, "A4", 0.78),
                                 (21.0, 8.0, "D5", 0.82), (92.0, 8.0, "A4", 0.75),
                                 (100.5, 8.5, "D5", 0.78), (109.0, 9.5, "A4", 0.68)):
        add("air", b2t(beat), synth_flute(freq(note), b2t(dur), amp), pan=rng.uniform(-0.3, 0.3))

    # temple bells at the threshold of each act
    for beat, note, amp in ((0.0, "D4", 1.0), (30.0, "D4", 0.9), (60.0, "A4", 0.85),
                            (90.0, "D4", 1.0), (112.0, "D4", 0.9)):
        add("bell", b2t(beat), synth_bell(freq(note), 6.5, amp), pan=-0.15)
        add("bell", b2t(beat) + 0.012, synth_bell(freq(note) * 2.0, 5.0, amp * 0.45), pan=0.3)
        BELLS.append(round(b2t(beat), 4))


# ----------------------------------------------------------------------------
# mixing
# ----------------------------------------------------------------------------

def make_ir(seed_offset, length=3.0, decay=2.4, cutoff=5200.0):
    local_rng = np.random.default_rng(4711 + seed_offset)
    n = int(length * SR)
    tt = np.arange(n) / SR
    ir = local_rng.standard_normal(n) * np.exp(-tt * decay)
    ir = spectral_filter(ir, lowpass_fn(cutoff, 2))
    ir[:int(0.012 * SR)] *= np.linspace(0.0, 1.0, int(0.012 * SR))
    ir /= np.sqrt(np.sum(ir * ir))
    return ir


def convolve_fft(signal, ir):
    total = len(signal) + len(ir) - 1
    nfft = 1 << int(math.ceil(math.log2(total)))
    out = np.fft.irfft(np.fft.rfft(signal, nfft) * np.fft.rfft(ir, nfft), n=nfft)
    return out[:len(signal)]


def build_duck_envelope():
    env = np.zeros(N, dtype=np.float64)
    for tk in KICKS:
        i0 = int(round(tk * SR))
        if i0 >= N:
            continue
        n = min(N - i0, int(0.45 * SR))
        tt = np.arange(n) / SR
        env[i0:i0 + n] = np.maximum(env[i0:i0 + n], np.exp(-tt * 9.0))
    return env


def mixdown():
    duck = build_duck_envelope()
    duck_pad = 1.0 - 0.42 * duck
    duck_bass = 1.0 - 0.58 * duck

    pad_l = BUS["pad"][0] * duck_pad
    pad_r = BUS["pad"][1] * duck_pad
    bass_l = BUS["bass"][0] * duck_bass
    bass_r = BUS["bass"][1] * duck_bass
    koto_l = BUS["koto"][0].astype(np.float64)
    koto_r = BUS["koto"][1].astype(np.float64)
    drum_l = BUS["drum"][0].astype(np.float64)
    drum_r = BUS["drum"][1].astype(np.float64)
    bell_l = BUS["bell"][0].astype(np.float64)
    bell_r = BUS["bell"][1].astype(np.float64)
    air_l = BUS["air"][0].astype(np.float64)
    air_r = BUS["air"][1].astype(np.float64)

    # gentle highpass on the reverb send to keep the lows tight
    reverb_l = convolve_fft(koto_l * 0.9 + bell_l * 1.0 + air_l * 0.9 + pad_l * 0.42 + drum_l * 0.16,
                            make_ir(0))
    reverb_r = convolve_fft(koto_r * 0.9 + bell_r * 1.0 + air_r * 0.9 + pad_r * 0.42 + drum_r * 0.16,
                            make_ir(1))
    reverb_l = spectral_filter(reverb_l, highpass_fn(180.0, 2))
    reverb_r = spectral_filter(reverb_r, highpass_fn(180.0, 2))

    left = (pad_l * 0.95 + bass_l * 0.9 + koto_l * 1.0 + drum_l * 1.0 + bell_l * 0.95
            + air_l * 0.85 + reverb_l * 0.34)
    right = (pad_r * 0.95 + bass_r * 0.9 + koto_r * 1.0 + drum_r * 1.0 + bell_r * 0.95
             + air_r * 0.85 + reverb_r * 0.34)

    # master: highpass, slow glue, fades, soft clip
    left = spectral_filter(left, highpass_fn(28.0, 2))
    right = spectral_filter(right, highpass_fn(28.0, 2))

    fade_in = np.minimum(1.0, T / 1.1)
    fade_out = np.clip((DURATION - T) / 4.2, 0.0, 1.0) ** 1.4
    master = fade_in * fade_out
    left *= master
    right *= master

    peak = max(np.max(np.abs(left)), np.max(np.abs(right)))
    drive = 1.28 / max(1e-9, peak)
    left = np.tanh(left * drive) * 0.93
    right = np.tanh(right * drive) * 0.93
    return left.astype(np.float32), right.astype(np.float32)


def write_wav(path, left, right):
    path.parent.mkdir(parents=True, exist_ok=True)
    interleaved = np.empty(len(left) * 2, dtype=np.int16)
    interleaved[0::2] = np.clip(left, -1.0, 1.0) * 32767.0
    interleaved[1::2] = np.clip(right, -1.0, 1.0) * 32767.0
    with wave.open(str(path), "w") as wav:
        wav.setnchannels(2)
        wav.setsampwidth(2)
        wav.setframerate(SR)
        wav.writeframes(interleaved.tobytes())


# ----------------------------------------------------------------------------
# timeline analysis
# ----------------------------------------------------------------------------

def frame_rms(signal):
    frame = SR // FPS
    n_frames = len(signal) // frame
    usable = signal[:n_frames * frame].astype(np.float64)
    blocks = usable.reshape(n_frames, frame)
    return np.sqrt(np.mean(blocks * blocks, axis=1))


def normalized(curve, percentile=99.5):
    ref = float(np.percentile(curve, percentile))
    if ref <= 1e-9:
        return np.zeros_like(curve)
    out = np.clip(curve / ref, 0.0, 1.0)
    # 3-frame box smooth so shaders receive silk instead of steps
    kernel = np.array([0.25, 0.5, 0.25])
    out = np.convolve(out, kernel, mode="same")
    return np.round(np.clip(out, 0.0, 1.0), 3)


def build_timeline(left, right):
    mono = (left.astype(np.float64) + right.astype(np.float64)) * 0.5
    rms = frame_rms(mono)
    low = spectral_filter(mono, lowpass_fn(140.0, 3))
    mid = spectral_filter(spectral_filter(mono, highpass_fn(140.0, 2)), lowpass_fn(2400.0, 3))
    high = spectral_filter(mono, highpass_fn(2400.0, 2))
    data = {
        "title": "HANAMI // NOCTURNE",
        "duration": DURATION,
        "bpm": BPM,
        "beat": BEAT,
        "fps": FPS,
        "act_length": ACT_LEN,
        "acts": [
            {"name": "MOONRISE", "start": 0.0, "end": 18.75},
            {"name": "BLOOM", "start": 18.75, "end": 37.5},
            {"name": "PETAL STORM", "start": 37.5, "end": 56.25},
            {"name": "REQUIEM", "start": 56.25, "end": 75.0},
        ],
        "rms": normalized(rms).tolist(),
        "low": normalized(frame_rms(low)).tolist(),
        "mid": normalized(frame_rms(mid)).tolist(),
        "high": normalized(frame_rms(high)).tolist(),
        "kicks": sorted(set(KICKS)),
        "taikos": sorted(set(TAIKOS)),
        "claps": sorted(set(CLAPS)),
        "impacts": sorted(set(IMPACTS)),
        "bells": sorted(set(BELLS)),
        "plucks": sorted(set(PLUCKS)),
    }
    return data


def main():
    print("[hanami] synthesizing 75 s score @ %d Hz ..." % SR)
    build_pads()
    build_bass()
    build_drums()
    build_koto()
    build_bells_and_air()
    left, right = mixdown()
    write_wav(AUDIO_OUT, left, right)
    print("[hanami] wrote %s (%.1f MB)" % (AUDIO_OUT, AUDIO_OUT.stat().st_size / 1e6))
    timeline = build_timeline(left, right)
    TIMELINE_OUT.parent.mkdir(parents=True, exist_ok=True)
    TIMELINE_OUT.write_text(json.dumps(timeline, separators=(",", ":")))
    print("[hanami] wrote %s (%d frames, %d kicks, %d plucks)" % (
        TIMELINE_OUT, len(timeline["rms"]), len(timeline["kicks"]), len(timeline["plucks"])))


if __name__ == "__main__":
    main()
