#!/usr/bin/env python3
"""
SIGNALKATHEDRALE - Audio-Pipeline (MiMo-V2.6-Flash)

Erzeugt rein prozedural (numpy, kein Sampling, keine Fremdsamples):
  assets/audio/signal_kathedrale.ogg   - 60s Stereo-Track, 126 BPM, A-Moll
  assets/audio/timeline.json           - Beat-/Bar-/Akt-Timeline + Impact-Zeiten
  assets/analysis.json                 - RMS-Energie + FFT-Bandkuren (low/mid/high)

Aufruf:
  python3 entries/MiMo-V2.6-Flash/pipeline/generate_audio.py
"""

import json
import os
import shutil
import subprocess
import sys
import wave

import numpy as np

# ----------------------------------------------------------------------------
# Pfade & Konstanten
# ----------------------------------------------------------------------------
HERE = os.path.dirname(os.path.abspath(__file__))
ENTRY = os.path.dirname(HERE)
ASSETS = os.path.join(ENTRY, "assets")
AUDIO_DIR = os.path.join(ASSETS, "audio")
BUILD_DIR = os.path.join(HERE, "build")

SR = 44100
BPM = 126.0
BEAT = 60.0 / BPM              # 0.476190476 s
BAR = 4.0 * BEAT               # 1.904761905 s
DUR = 60.0
N = int(round(SR * DUR))
RNG = np.random.default_rng(20261217)

ACTS = [
    {"index": 0, "name": "SIGNAL",        "start": 0.0 * BAR,   "end": 4.0 * BAR},
    {"index": 1, "name": "AUFBAU",        "start": 4.0 * BAR,   "end": 16.0 * BAR},
    {"index": 2, "name": "KOLLEKTIV",     "start": 16.0 * BAR,  "end": 24.0 * BAR},
    {"index": 3, "name": "SINGULARITAET", "start": 24.0 * BAR,  "end": DUR},
]

os.makedirs(AUDIO_DIR, exist_ok=True)
os.makedirs(BUILD_DIR, exist_ok=True)


# ----------------------------------------------------------------------------
# DSP-Helfer (rein numpy - kein scipy auf dem Zielsystem)
# ----------------------------------------------------------------------------
def lowpass(x, fc, order=3):
    n = len(x)
    if n < 8:
        return x.copy()
    f = np.fft.rfftfreq(n, 1.0 / SR)
    h = 1.0 / np.sqrt(1.0 + (f / max(fc, 1.0)) ** (2 * order))
    return np.fft.irfft(np.fft.rfft(x) * h, n)


def highpass(x, fc, order=3):
    n = len(x)
    if n < 8:
        return x.copy()
    f = np.maximum(np.fft.rfftfreq(n, 1.0 / SR), 1e-3)
    h = 1.0 / np.sqrt(1.0 + (max(fc, 1.0) / f) ** (2 * order))
    return np.fft.irfft(np.fft.rfft(x) * h, n)


def bandpass(x, lo, hi):
    return lowpass(highpass(x, lo), hi)


def convolve(a, b):
    n = len(a) + len(b) - 1
    nfft = 1 << (n - 1).bit_length()
    y = np.fft.irfft(np.fft.rfft(a, nfft) * np.fft.rfft(b, nfft), nfft)
    return y[:len(a)]


def make_ir(decay, lo, hi, seed):
    r = np.random.default_rng(seed)
    n = max(int(SR * decay), 64)
    t = np.arange(n) / SR
    ir = r.standard_normal(n) * np.exp(-t * (5.5 / decay))
    ir = bandpass(ir, lo, hi)
    head = max(int(SR * 0.006), 4)
    ir[:head] *= np.linspace(0.0, 1.0, head)
    peak = float(np.max(np.abs(ir)))
    return ir / (peak if peak > 1e-9 else 1.0)


def reverb_stereo(x, decay=2.2, mix=0.3, lo=250.0, hi=7500.0, seed=1):
    wl = convolve(x, make_ir(decay, lo, hi, seed))
    wr = convolve(x, make_ir(decay, lo, hi, seed + 991))
    dp = float(np.max(np.abs(x))) or 1e-9
    wp = max(float(np.max(np.abs(wl))), float(np.max(np.abs(wr)))) or 1e-9
    wl *= dp / wp
    wr *= dp / wp
    return x * (1.0 - mix) + wl * mix, x * (1.0 - mix) + wr * mix


def add(buf, sig, t, gain=1.0):
    s = int(round(t * SR))
    if s >= len(buf) or s + len(sig) <= 0:
        return
    if s < 0:
        sig = sig[-s:]
        s = 0
    e = min(len(buf), s + len(sig))
    buf[s:e] += sig[:e - s] * gain


def normalize(x):
    peak = float(np.max(np.abs(x)))
    return x / peak if peak > 1e-9 else x


# ----------------------------------------------------------------------------
# Instrumente
# ----------------------------------------------------------------------------
def kick(vel=1.0, dur=0.55):
    n = int(SR * dur)
    t = np.arange(n) / SR
    f = 46.0 + 150.0 * np.exp(-t / 0.022)
    ph = 2.0 * np.pi * np.cumsum(f) / SR
    body = np.sin(ph) * np.exp(-t / 0.14)
    sub = np.sin(2.0 * np.pi * 44.0 * t) * np.exp(-t / 0.20) * 0.5
    click = highpass(RNG.standard_normal(n) * np.exp(-t / 0.003), 1500.0) * 0.35
    x = np.tanh((body + sub + click) * 1.6) / np.tanh(1.6)
    return x * vel


def hat(open_=False, vel=1.0):
    dur = 0.32 if open_ else 0.08
    n = int(SR * dur)
    x = highpass(RNG.standard_normal(n), 7500.0, order=4)
    tau = 0.10 if open_ else 0.014
    x *= np.exp(-np.arange(n) / (SR * tau))
    return x * vel * 0.6


def clap(vel=1.0):
    n = int(SR * 0.40)
    x = np.zeros(n)
    for i, d in enumerate((0.0, 0.011, 0.023)):
        s = int(d * SR)
        m = n - s
        seg = bandpass(RNG.standard_normal(m), 900.0, 5200.0)
        seg *= np.exp(-np.arange(m) / (SR * 0.010)) * (1.0 - 0.18 * i)
        x[s:] += seg
    tail = bandpass(RNG.standard_normal(n), 900.0, 4200.0)
    tail *= np.exp(-np.arange(n) / (SR * 0.085)) * 0.35
    x += tail
    return normalize(x) * vel * 0.9


def snare(vel=1.0):
    n = int(SR * 0.24)
    t = np.arange(n) / SR
    tone = (np.sin(2 * np.pi * 190 * t) * np.exp(-t / 0.030) * 0.5
            + np.sin(2 * np.pi * 278 * t) * np.exp(-t / 0.025) * 0.3)
    noise = bandpass(RNG.standard_normal(n), 1400.0, 9000.0) * np.exp(-t / 0.075)
    return normalize(tone + noise) * vel * 0.8


def bass_note(freq, dur, vel=1.0):
    n = int(SR * dur)
    t = np.arange(n) / SR
    x = (np.sin(2 * np.pi * freq * t)
         + 0.35 * np.sin(4 * np.pi * freq * t)
         + 0.12 * np.sin(6 * np.pi * freq * t))
    a = np.minimum(t / 0.005, 1.0)
    r = np.clip((dur - t) / 0.02, 0.0, 1.0)
    x *= a * r * np.exp(-t / max(dur * 1.2, 1e-6))
    return np.tanh(x * 1.3) * vel * 0.8


def saw(freq, dur, harms=22, vel=1.0):
    n = int(SR * dur)
    t = np.arange(n) / SR
    x = np.zeros(n)
    for k in range(1, harms + 1):
        if freq * k > 17000.0:
            break
        x += np.sin(2 * np.pi * freq * k * t) / k
    return x * 0.5 * vel


def pluck(freq, dur, vel=1.0, ratio=2.0, index=5.0):
    n = int(SR * dur)
    t = np.arange(n) / SR
    mod = np.sin(2 * np.pi * freq * ratio * t) * index * np.exp(-t / max(dur * 0.15, 1e-6))
    x = np.sin(2 * np.pi * freq * t + mod) * np.exp(-t / max(dur * 0.35, 1e-6))
    return x * vel * 0.5


def riser(dur, vel=1.0):
    n = int(SR * dur)
    u = np.arange(n) / max(n - 1, 1)
    noise = RNG.standard_normal(n)
    a = lowpass(noise, 400.0)
    b = lowpass(noise, 2500.0)
    c = lowpass(noise, 9000.0)
    w1 = np.clip(u / 0.5, 0.0, 1.0)
    w2 = np.clip((u - 0.5) / 0.5, 0.0, 1.0)
    x = a * (1.0 - w1) + b * w1 * (1.0 - w2) + c * w2
    x = highpass(x, 200.0) * (u ** 2.2)
    f = 300.0 * np.exp(np.log(10.0) * u)
    x += np.sin(2 * np.pi * np.cumsum(f) / SR) * 0.16 * (u ** 2)
    return x * vel * 0.5


def crash(vel=1.0, dur=2.6):
    n = int(SR * dur)
    t = np.arange(n) / SR
    x = highpass(RNG.standard_normal(n), 3000.0, order=2) * np.exp(-t / 0.9)
    x += lowpass(RNG.standard_normal(n), 900.0) * np.exp(-t / 0.25) * 0.5
    return normalize(x) * vel * 0.7


def impact(vel=1.0, dur=3.2):
    n = int(SR * dur)
    t = np.arange(n) / SR
    f = 70.0 * np.exp(-t / 0.35) + 28.0
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.55)
    x += lowpass(RNG.standard_normal(n), 400.0) * np.exp(-t / 0.18) * 0.6
    return normalize(x) * vel


# ----------------------------------------------------------------------------
# Arrangement
# ----------------------------------------------------------------------------
CHORD_ROOTS = [55.00, 43.65, 65.41, 49.00]                     # Am / F / C / G
CHORD_TONES = [[220.00, 261.63, 329.63],
               [174.61, 220.00, 261.63],
               [261.63, 329.63, 392.00],
               [196.00, 246.94, 293.66]]
ARP_SEQ = [0, 1, 2, 1, 0, 2, 1, 2, 0, 1, 2, 0, 1, 2, 1, 0]


def bar_t(b):
    return b * BAR


def build_arrangement():
    drone_b = np.zeros(N)
    kick_b = np.zeros(N)
    bass_b = np.zeros(N)
    hat_b = np.zeros(N)
    clap_b = np.zeros(N)
    arp_b = np.zeros(N)
    chord_b = np.zeros(N)
    bell_b = np.zeros(N)
    rise_b = np.zeros(N)
    imp_b = np.zeros(N)

    tt = np.arange(N) / SR

    # --- Drone / Fundament -----------------------------------------------
    t_ = np.arange(N) / SR
    d = np.zeros(N)
    for f, a in ((55.0, 1.0), (82.41, 0.5), (110.0, 0.35), (164.81, 0.18), (220.0, 0.12)):
        d += a * np.sin(2 * np.pi * f * t_ + 0.3 * np.sin(2 * np.pi * 0.07 * t_))
    d *= 0.7 + 0.3 * np.sin(2 * np.pi * 0.11 * t_)
    d = d * 0.25 + lowpass(RNG.standard_normal(N), 700.0) * 0.15
    gain = np.interp(tt,
                     [0.0, 6.0, 8.0, 30.0, 46.0, 56.0, 57.143, 58.6, 60.0],
                     [0.95, 0.95, 0.55, 0.40, 0.55, 0.75, 0.95, 0.70, 0.05])
    drone_b += d * gain

    # --- Intro: leise Ticks ----------------------------------------------
    for i in range(8):
        add(drone_b, pluck(880.0, 0.5, 0.10), i * BEAT * 2 + BEAT)

    # --- Kick -------------------------------------------------------------
    for b in range(4, 28):
        for beat in range(4):
            add(kick_b, kick(1.0 if beat == 0 else 0.92), bar_t(b) + beat * BEAT)
    for b in (2, 3):
        add(kick_b, kick(0.65), bar_t(b))

    # --- Bass -------------------------------------------------------------
    for b in range(4, 28):
        root = CHORD_ROOTS[b % 4]
        if b < 16:
            for beat in (0, 2):
                add(bass_b, bass_note(root, BEAT * 1.7, 0.95), bar_t(b) + beat * BEAT)
        else:
            for off in (0.0, 0.75, 1.5, 2.0, 2.75, 3.5):
                add(bass_b, bass_note(root, BEAT * 0.5, 1.0), bar_t(b) + off * BEAT)

    # --- Hats -------------------------------------------------------------
    for b in range(2, 30):
        if b < 4:
            div = 4
        elif b < 12:
            div = 8
        else:
            div = 16
        for i in range(div):
            t = bar_t(b) + i * BAR / div
            onbeat = (i % max(div // 4, 1) == 0)
            v = 0.95 if onbeat else 0.45
            if b >= 16 and div == 16 and i % 4 == 2:
                add(hat_b, hat(True, 0.5), t)
            else:
                add(hat_b, hat(False, v * 0.8), t)

    # --- Claps / Snare ----------------------------------------------------
    for b in range(8, 28):
        for beat in (1, 3):
            add(clap_b, clap(0.9), bar_t(b) + beat * BEAT)
    for i in range(16):                      # Snare-Roll im letzten Build-Takt
        add(clap_b, snare(0.25 + 0.75 * (i / 15.0) * 0.8), bar_t(15) + i * BAR / 16)

    # --- Arp --------------------------------------------------------------
    for b in range(8, 28):
        tones = CHORD_TONES[b % 4]
        div = 8 if b < 16 else 16
        for i in range(div):
            t = bar_t(b) + i * BAR / div
            note = tones[ARP_SEQ[i % 16]] * (2.0 if (i % 16) in (4, 11) else 1.0)
            vel = 0.55 if b < 16 else 0.85
            add(arp_b, pluck(note, BAR / div * 2.2, vel, ratio=2.0, index=4.0), t)

    # --- Chord-Pad (Drop) -------------------------------------------------
    for b in range(16, 28):
        tones = CHORD_TONES[b % 4]
        for note in tones:
            v = saw(note, BAR * 1.05, 18, 0.22) + saw(note * 1.004, BAR * 1.05, 18, 0.18)
            add(chord_b, v, bar_t(b))

    # --- Bell-Motiv -------------------------------------------------------
    motif = [0, 2, 1, 2, 0, 1, 2, 0]
    for b in range(16, 26):
        tones = CHORD_TONES[b % 4]
        for k, off in enumerate((0.0, 1.5, 2.5, 3.5)):
            note = tones[motif[k % len(motif)]] * 2.0
            add(bell_b, pluck(note, 0.9, 0.5, ratio=3.0, index=6.0),
                bar_t(b) + off * BEAT)

    # --- Risers & Impacts -------------------------------------------------
    add(rise_b, riser(2 * BAR, 1.0), bar_t(14))
    add(rise_b, riser(BAR, 0.8), bar_t(30))
    add(imp_b, crash(1.0), bar_t(16))
    add(imp_b, impact(1.0), bar_t(16))
    add(imp_b, crash(0.7, 2.0), bar_t(24))
    add(imp_b, impact(0.8), bar_t(24))
    add(imp_b, impact(1.0, 3.4), bar_t(30))
    add(imp_b, crash(0.9, 3.0), bar_t(30))

    return dict(drone=drone_b, kick=kick_b, bass=bass_b, hats=hat_b, claps=clap_b,
                arp=arp_b, chords=chord_b, bells=bell_b, risers=rise_b, impacts=imp_b)


def sidechain(x, kick_times, depth=0.62, tau=0.13):
    duck = np.ones(len(x))
    for tk in kick_times:
        s = int(tk * SR)
        if s >= len(duck):
            continue
        m = min(len(duck) - s, int(SR * 0.45))
        u = np.arange(m) / SR
        duck[s:s + m] = np.minimum(duck[s:s + m], 1.0 - depth * np.exp(-u / tau))
    return x * duck


def mixdown(stems):
    kick_times = [bar_t(b) + beat * BEAT for b in range(4, 28) for beat in range(4)]

    drone = sidechain(stems["drone"], kick_times, 0.45)
    bass = sidechain(stems["bass"], kick_times, 0.70)
    chords = sidechain(stems["chords"], kick_times, 0.55)
    arp = sidechain(stems["arp"], kick_times, 0.40)

    # --- Stereo-Layout ----------------------------------------------------
    left = (0.55 * drone + 1.00 * stems["kick"] + 0.95 * bass
            + 0.55 * stems["hats"] * 1.00 + 0.60 * stems["claps"]
            + 0.55 * arp + 0.50 * chords + 0.50 * stems["bells"]
            + 0.65 * stems["risers"] + 0.85 * stems["impacts"])
    right = (0.55 * drone + 1.00 * stems["kick"] + 0.95 * bass
             + 0.55 * stems["hats"] * 0.75 + 0.60 * stems["claps"]
             + 0.55 * arp + 0.50 * chords + 0.50 * stems["bells"]
             + 0.65 * stems["risers"] + 0.85 * stems["impacts"])

    # Haas-Verbreitung fuer Arp & Bells
    haas = int(SR * 0.012)
    right[haas:] += (0.45 * arp[:-haas] + 0.35 * stems["bells"][:-haas])
    left[haas:] += 0.30 * stems["bells"][:-haas]

    # Hall
    wet_src = 0.45 * stems["claps"] + 0.40 * stems["bells"] + 0.35 * arp + 0.30 * chords
    wl, wr = reverb_stereo(wet_src, decay=2.4, mix=0.55, seed=7)
    left += wl * 0.55
    right += wr * 0.55

    return left, right, kick_times


# ----------------------------------------------------------------------------
# Analyse
# ----------------------------------------------------------------------------
def analyse(mono, rate=25.0):
    frame = int(SR / rate)
    nframes = int(np.ceil(len(mono) / frame))
    energy, low, mid, high = [], [], [], []
    freqs = np.fft.rfftfreq(frame, 1.0 / SR)
    lo_m = (freqs >= 25.0) & (freqs < 150.0)
    mid_m = (freqs >= 150.0) & (freqs < 2000.0)
    hi_m = (freqs >= 2000.0) & (freqs < 16000.0)
    for i in range(nframes):
        seg = mono[i * frame:(i + 1) * frame]
        if len(seg) < frame:
            seg = np.pad(seg, (0, frame - len(seg)))
        energy.append(float(np.sqrt(np.mean(seg ** 2))))
        mag = np.abs(np.fft.rfft(seg * np.hanning(frame)))
        low.append(float(np.sum(mag[lo_m])))
        mid.append(float(np.sum(mag[mid_m])))
        high.append(float(np.sum(mag[hi_m])))

    def norm(a):
        m = max(max(a), 1e-9)
        return [round(min(v / m, 1.0), 3) for v in a]

    return {
        "rate": rate,
        "duration": DUR,
        "energy": norm(energy),
        "low": norm(low),
        "mid": norm(mid),
        "high": norm(high),
    }


# ----------------------------------------------------------------------------
# Ausgabe
# ----------------------------------------------------------------------------
def write_wav(path, left, right):
    inter = np.empty(len(left) * 2, dtype=np.float64)
    inter[0::2] = left
    inter[1::2] = right
    pcm = np.clip(inter, -1.0, 1.0)
    pcm = (pcm * 32767.0).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def encode(wav_path):
    ogg = os.path.join(AUDIO_DIR, "signal_kathedrale.ogg")
    mp3 = os.path.join(AUDIO_DIR, "signal_kathedrale.mp3")
    ff = shutil.which("ffmpeg")
    if ff:
        try:
            subprocess.run([ff, "-y", "-loglevel", "error", "-i", wav_path,
                            "-c:a", "libvorbis", "-q:a", "5", ogg],
                           check=True, capture_output=True)
            return ogg
        except (subprocess.CalledProcessError, OSError):
            pass
        try:
            subprocess.run([ff, "-y", "-loglevel", "error", "-i", wav_path,
                            "-c:a", "libmp3lame", "-b:a", "256k", mp3],
                           check=True, capture_output=True)
            return mp3
        except (subprocess.CalledProcessError, OSError):
            pass
    # Fallback: WAV direkt (bitgenau, keine Codec-Verzoegerung)
    dst = os.path.join(AUDIO_DIR, "signal_kathedrale.wav")
    shutil.copyfile(wav_path, dst)
    return dst


def main():
    print("== SIGNALKATHEDRALE Audio-Pipeline ==")
    print(f"   {BPM:g} BPM | {BAR:.4f}s Bar | {DUR:g}s | SR {SR}")

    stems = build_arrangement()
    left, right, kick_times = mixdown(stems)

    # Master: Soft-Limit, Normalisierung, Fades
    left = np.tanh(left * 1.05) / np.tanh(1.05)
    right = np.tanh(right * 1.05) / np.tanh(1.05)
    peak = max(float(np.max(np.abs(left))), float(np.max(np.abs(right)))) or 1e-9
    left *= 0.94 / peak
    right *= 0.94 / peak

    t = np.arange(N) / SR
    fade = np.ones(N)
    fade *= np.clip(t / 0.35, 0.0, 1.0)
    fade *= np.clip((DUR - t) / 1.2, 0.0, 1.0)
    left *= fade
    right *= fade

    wav_path = os.path.join(BUILD_DIR, "signal_kathedrale.wav")
    write_wav(wav_path, left, right)
    print(f"   WAV  : {wav_path} ({os.path.getsize(wav_path) / 1e6:.2f} MB)")

    audio_path = encode(wav_path)
    print(f"   Audio: {audio_path} ({os.path.getsize(audio_path) / 1e6:.2f} MB)")

    # --- Timeline ---------------------------------------------------------
    beats = [round(i * BEAT, 6) for i in range(int(DUR / BEAT) + 1)]
    bars = [round(b * BAR, 6) for b in range(int(np.ceil(DUR / BAR)) + 1)]
    timeline = {
        "bpm": BPM,
        "beat_sec": BEAT,
        "bar_sec": BAR,
        "duration": DUR,
        "beats": beats,
        "bars": bars,
        "acts": [{**a, "start": round(a["start"], 6), "end": round(a["end"], 6)}
                 for a in ACTS],
        "drop": round(bar_t(16), 6),
        "impacts": [round(bar_t(16), 6), round(bar_t(24), 6), round(bar_t(30), 6)],
    }
    with open(os.path.join(AUDIO_DIR, "timeline.json"), "w") as f:
        json.dump(timeline, f, indent=1)

    # --- Analyse ----------------------------------------------------------
    mono = (left + right) * 0.5
    analysis = analyse(mono, rate=25.0)
    with open(os.path.join(ASSETS, "analysis.json"), "w") as f:
        json.dump(analysis, f)

    print(f"   Beats: {len(beats)} | Baeume: {len(bars)} | "
          f"Frames: {len(analysis['energy'])}")
    print("   Fertig.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
