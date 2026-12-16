#!/usr/bin/env python3
"""Deterministic synth score + timeline for NEON // TIDE (Big Pickle).
Outputs:
  ../assets/audio/neon_tide.wav
  ../assets/audio/timeline.json
"""
from __future__ import annotations
import json, math, os, wave
import numpy as np

SR = 44100
BPM = 110.0
DURATION = 72.0
FPS = 60.0
BEAT = 60.0 / BPM
BAR = BEAT * 4.0
ACT_LEN = 18.0
TOTAL = int(SR * DURATION)

rng = np.random.default_rng(1337)

def env_ar(n, a=0.01, r=0.1, sr=SR):
    t = np.arange(n) / sr
    attack = np.clip(t / max(a, 1e-5), 0, 1)
    release = np.clip(1 - (t - (n/sr - r)) / max(r, 1e-5), 0, 1)
    release = np.where(t > (n/sr - r), release, 1.0)
    return attack * release

def sine(freq, n, sr=SR):
    t = np.arange(n) / sr
    return np.sin(2 * np.pi * freq * t)

def saw(freq, n, sr=SR):
    t = np.arange(n) / sr
    phase = (freq * t) % 1.0
    return 2.0 * phase - 1.0

def noise(n):
    return rng.standard_normal(n).astype(np.float32) * 0.6

def place(buf, sig, start_s, amp=1.0):
    i = int(start_s * SR)
    if i >= len(buf):
        return
    end = min(len(buf), i + len(sig))
    n = end - i
    if n > 0:
        buf[i:end] += sig[:n] * amp

def kick():
    n = int(SR * 0.35)
    t = np.arange(n) / SR
    f = 90 * np.exp(-t * 35) + 40
    phase = 2 * np.pi * np.cumsum(f) / SR
    body = np.sin(phase) * np.exp(-t * 8)
    click = np.exp(-t * 120) * 0.5
    return (body + click) * 0.9

def snare():
    n = int(SR * 0.22)
    t = np.arange(n) / SR
    tone = np.sin(2 * np.pi * 180 * t) * np.exp(-t * 18)
    nse = noise(n) * np.exp(-t * 14)
    return tone * 0.4 + nse * 0.5

def hat():
    n = int(SR * 0.06)
    t = np.arange(n) / SR
    return noise(n) * np.exp(-t * 60) * 0.25

def bass_note(freq, dur, amp=0.35):
    n = int(SR * dur)
    t = np.arange(n) / SR
    sig = saw(freq, n) * 0.6 + sine(freq, n) * 0.4
    # simple lowpass via one-pole
    out = np.zeros(n, dtype=np.float32)
    alpha = 0.08
    y = 0.0
    for i in range(n):
        y += alpha * (sig[i] - y)
        out[i] = y
    return out * env_ar(n, 0.005, 0.05) * amp

def pad_chord(freqs, dur, amp=0.12):
    n = int(SR * dur)
    sig = np.zeros(n, dtype=np.float32)
    for f in freqs:
        sig += (sine(f, n) * 0.6 + sine(f*2, n) * 0.2 + saw(f, n) * 0.1)
        # detune
        sig += sine(f * 1.003, n) * 0.2
    sig /= max(len(freqs), 1)
    # slow attack/release
    a = min(int(SR*0.6), n//3)
    r = min(int(SR*0.8), n//3)
    env = np.ones(n, dtype=np.float32)
    env[:a] = np.linspace(0, 1, a)
    env[-r:] = np.linspace(1, 0, r)
    # gentle stereo-ish shimmer via mod
    t = np.arange(n) / SR
    sig *= (0.85 + 0.15 * np.sin(2*np.pi*0.25*t))
    return sig * env * amp

def arp_note(freq, dur, amp=0.12):
    n = int(SR * dur)
    t = np.arange(n) / SR
    sig = sine(freq, n) * 0.7 + sine(freq*2, n) * 0.2 + sine(freq*3, n) * 0.1
    return sig * np.exp(-t * 6) * amp

def lead(freq, dur, amp=0.12):
    n = int(SR * dur)
    t = np.arange(n) / SR
    vibr = 1.0 + 0.003 * np.sin(2*np.pi*5.2*t)
    phase = 2*np.pi*np.cumsum(freq*vibr)/SR
    sig = 0.6*np.sin(phase) + 0.25*np.sin(2*phase) + 0.15*saw(freq, n)
    return sig * env_ar(n, 0.02, 0.12) * amp

def riser(dur, amp=0.2):
    n = int(SR * dur)
    t = np.arange(n) / SR
    f = 200 + 3000 * (t / dur) ** 2
    phase = 2*np.pi*np.cumsum(f)/SR
    sig = saw(1, n) * 0 # placeholder
    sig = np.sin(phase) * 0.5 + noise(n) * 0.3
    env = (t / dur) ** 1.8
    return sig * env * amp

def impact():
    n = int(SR * 1.2)
    t = np.arange(n) / SR
    sig = np.sin(2*np.pi*55*np.exp(-t*4)*t*10) * np.exp(-t*2) * 0.3
    sig += noise(n) * np.exp(-t*6) * 0.4
    sig += np.sin(2*np.pi*40*t) * np.exp(-t*3) * 0.5
    return sig

# Musical data
# A minor / C major synthwave palette
A2, C3, D3, E3, G3, A3, C4, D4, E4, G4, A4, C5, D5, E5, G5 = 110.0,130.81,146.83,164.81,196.0,220.0,261.63,293.66,329.63,392.0,440.0,523.25,587.33,659.25,783.99
F3, F4 = 174.61, 349.23
B3, B4 = 246.94, 493.88

chords = [
    ([A2*2, C4, E4, A4], 0.0),   # Am
    ([F3, A3, C4, F4], 4.0),     # F
    ([C3, E3, G3, C4], 8.0),     # C
    ([G3, B3, D4, G4], 12.0),    # G
]

arp_seq = [A4, C5, E5, C5, A4, E4, C5, E5]
bass_seq = [A2, A2, A2, A2, F3/2*2, F3, C3, C3, G3/2*2, G3, G3, G3]

left = np.zeros(TOTAL, dtype=np.float32)
right = np.zeros(TOTAL, dtype=np.float32)

# Pads across all acts with evolving density
for act in range(4):
    act_start = act * ACT_LEN
    for i in range(4):
        chord, off = chords[i % len(chords)]
        t0 = act_start + (i * 4.5)
        if t0 < (act+1)*ACT_LEN:
            dur = 4.2
            amp = 0.07 + act * 0.02
            sig = pad_chord(chord, dur, amp=amp)
            place(left, sig, t0, 1.0)
            place(right, sig*0.98 + np.roll(sig, 30)*0.02, t0, 1.0)

# Bassline from act 2 onward
for act in range(1, 4):
    act_start = act * ACT_LEN
    steps = 16
    step_dur = ACT_LEN / steps
    for s in range(steps):
        note = bass_seq[(act*3 + s) % len(bass_seq)]
        if act == 1 and s % 2 == 1:
            continue
        t0 = act_start + s * step_dur
        dur = step_dur * 0.8
        amp = 0.18 if act >= 2 else 0.12
        sig = bass_note(note, dur, amp=amp)
        place(left, sig, t0, 1.0)
        place(right, sig, t0, 1.0)

# Arp from act 2 onward
for act in range(1, 4):
    act_start = act * ACT_LEN
    steps = 32
    step_dur = ACT_LEN / steps
    for s in range(steps):
        note = arp_seq[s % len(arp_seq)]
        if act == 3:
            note = arp_seq[(s + 2) % len(arp_seq)] * (2 if s % 8 == 0 else 1)
        t0 = act_start + s * step_dur
        sig = arp_note(note, step_dur * 0.6, amp=0.06 + 0.015*act)
        pan = 0.5 + 0.2 * math.sin(s * 0.5)
        place(left, sig, t0, 1.0 - pan*0.3)
        place(right, sig, t0, 0.7 + pan*0.3)

# Drums
kicks = []
snares = []
hats = []
impacts = [0.0, 18.0, 36.0, 54.0]
for act in range(4):
    act_start = act * ACT_LEN
    steps = int(ACT_LEN / BEAT)  # beats per act
    for b in range(steps):
        t0 = act_start + b * BEAT
        # kick pattern
        if act >= 1:
            if b % 2 == 0:
                place(left, kick(), t0, 0.9)
                place(right, kick(), t0, 0.9)
                kicks.append(t0)
        elif b % 4 == 0:
            place(left, kick(), t0, 0.5)
            place(right, kick(), t0, 0.5)
            kicks.append(t0)
        # snare
        if act >= 1 and b % 4 == 2:
            place(left, snare(), t0, 0.55)
            place(right, snare(), t0, 0.55)
            snares.append(t0)
        # hats
        if act >= 2:
            for h in range(2):
                tt = t0 + h * BEAT * 0.5
                place(left, hat(), tt, 0.7 if h==0 else 0.4)
                place(right, hat(), tt, 0.7 if h==0 else 0.4)
                hats.append(tt)
        elif act == 1 and b % 2 == 0:
            place(left, hat(), t0, 0.35)
            place(right, hat(), t0, 0.35)
            hats.append(t0)

# Lead melody in act 3 and 4
melody = [(A4,0),(C5,1),(D5,2),(E5,3),(D5,4),(C5,5),(A4,6),(G4,7),
          (A4,8),(C5,9),(E5,10),(G5,11),(E5,12),(D5,13),(C5,14),(A4,15)]
for act in range(2, 4):
    act_start = act * ACT_LEN
    step = BEAT
    for note, off in melody:
        t0 = act_start + off * step
        if t0 < act_start + ACT_LEN - 0.2:
            amp = 0.11 if act == 2 else 0.14
            sig = lead(note * (1 if act==2 else 1), step*0.9, amp=amp)
            place(left, sig, t0, 0.9)
            place(right, sig, t0, 1.0)

# Risers before act boundaries
for b in [18.0, 36.0, 54.0]:
    r = riser(2.5, amp=0.18)
    place(left, r, b-2.5, 1.0)
    place(right, r, b-2.5, 1.0)

# Impacts at boundaries
for t0 in impacts:
    sig = impact()
    place(left, sig, t0, 0.9)
    place(right, sig, t0, 0.9)

# Soft ending tail
fade_start = int(SR * (DURATION - 3.0))
fade_len = TOTAL - fade_start
if fade_len > 0:
    fade = np.linspace(1.0, 0.0, fade_len).astype(np.float32)
    left[fade_start:] *= fade
    right[fade_start:] *= fade

# Normalize
peak = max(float(np.max(np.abs(left))), float(np.max(np.abs(right))), 1e-5)
gain = 0.92 / peak
left *= gain
right *= gain

# Write WAV (16-bit stereo)
out_dir = os.path.join(os.path.dirname(__file__), "..", "assets", "audio")
os.makedirs(out_dir, exist_ok=True)
wav_path = os.path.join(out_dir, "neon_tide.wav")
interleaved = np.empty(TOTAL * 2, dtype=np.int16)
interleaved[0::2] = np.clip(left * 32767, -32768, 32767).astype(np.int16)
interleaved[1::2] = np.clip(right * 32767, -32768, 32767).astype(np.int16)
with wave.open(wav_path, 'w') as wf:
    wf.setnchannels(2)
    wf.setsampwidth(2)
    wf.setframerate(SR)
    wf.writeframes(interleaved.tobytes())
print(f"Wrote {wav_path} ({DURATION}s)")

# Timeline analysis
frame_count = int(DURATION * FPS)
frame_dur = 1.0 / FPS
# mono mix for analysis
mono = (left + right) * 0.5

def band_energy(signal, sr, lo, hi):
    # simple FFT-based band energy per frame
    n = len(signal)
    freqs = np.fft.rfftfreq(n, 1/sr)
    spec = np.abs(np.fft.rfft(signal)) ** 2
    mask = (freqs >= lo) & (freqs < hi)
    return float(np.sum(spec[mask]))

rms = []
low = []
mid = []
high = []
win = int(SR * 0.05)
for i in range(frame_count):
    center = int(i * frame_dur * SR)
    a = max(0, center - win//2)
    b = min(len(mono), center + win//2)
    chunk = mono[a:b]
    if len(chunk) == 0:
        rms.append(0.0); low.append(0.0); mid.append(0.0); high.append(0.0); continue
    r = float(np.sqrt(np.mean(chunk*chunk)))
    rms.append(r)
    # quick band split via FFT on small chunk
    spec = np.abs(np.fft.rfft(chunk.astype(np.float32)))
    freqs = np.fft.rfftfreq(len(chunk), 1/SR)
    def be(lo,hi):
        m = (freqs>=lo)&(freqs<hi)
        v = spec[m]
        return float(np.mean(v)) if len(v) else 0.0
    low.append(be(20,180))
    mid.append(be(180,2000))
    high.append(be(2000,8000))

# normalize envelopes to 0..1
def norm(arr):
    m = max(arr) if arr else 1.0
    if m <= 1e-9: return [0.0]*len(arr)
    return [round(x/m, 5) for x in arr]

timeline = {
    "bpm": BPM,
    "fps": FPS,
    "duration": DURATION,
    "act_length": ACT_LEN,
    "acts": [
        {"name": "HORIZON", "start": 0.0, "end": 18.0},
        {"name": "IGNITION", "start": 18.0, "end": 36.0},
        {"name": "OVERDRIVE", "start": 36.0, "end": 54.0},
        {"name": "AFTERGLOW", "start": 54.0, "end": 72.0},
    ],
    "rms": norm(rms),
    "low": norm(low),
    "mid": norm(mid),
    "high": norm(high),
    "kicks": [round(x,4) for x in kicks],
    "snares": [round(x,4) for x in snares],
    "hats": [round(x,4) for x in hats],
    "impacts": impacts,
}

json_path = os.path.join(out_dir, "timeline.json")
with open(json_path, "w") as f:
    json.dump(timeline, f)
print(f"Wrote {json_path} (frames={frame_count}, kicks={len(kicks)})")
