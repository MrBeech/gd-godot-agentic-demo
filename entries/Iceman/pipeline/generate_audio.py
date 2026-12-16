#!/usr/bin/env python3
"""Generate a 60s demoscene audio track (WAV) for GLACIER // PULSE."""
import wave, math, struct, random

SR = 44100
DUR = 60.0
N = int(SR * DUR)
BPM = 120.0
BEAT = 60.0 / BPM  # 0.5s per beat

random.seed(42)

def env(t, attack, decay, sustain, release, length):
    if t < 0 or t >= length:
        return 0.0
    if t < attack:
        return t / max(attack, 1e-6)
    t -= attack
    if t < decay:
        return 1.0 - (1.0 - sustain) * (t / max(decay, 1e-6))
    t -= decay
    sustain_len = max(length - attack - decay - release, 0.0)
    if t < sustain_len:
        return sustain
    t -= sustain_len
    if t < release:
        return sustain * (1.0 - t / max(release, 1e-6))
    return 0.0

def clamp(x, lo=-1.0, hi=1.0):
    return max(lo, min(hi, x))

# Pre-render notes for arp
arp_notes = [48, 51, 55, 58, 60, 58, 55, 51]  # C minor-ish
arp_notes2 = [48, 55, 60, 63, 67, 63, 60, 55]  # higher

def midi_to_freq(m):
    return 440.0 * (2.0 ** ((m - 69) / 12.0))

left = [0.0] * N
right = [0.0] * N

for i in range(N):
    t = i / SR
    # Act structure intensity
    act1 = clamp(t / 8.0)  # fade in
    act2 = clamp((t - 20.0) / 4.0)
    act3 = clamp((t - 40.0) / 4.0)
    fadeout = 1.0 - clamp((t - 55.0) / 4.5)

    # Drone (always, grows)
    drone_freq = 65.41  # C2
    drone = math.sin(2 * math.pi * drone_freq * t) * 0.18
    drone += math.sin(2 * math.pi * drone_freq * 2.01 * t) * 0.06 * (0.3 + 0.7 * act2)
    drone += math.sin(2 * math.pi * drone_freq * 0.5 * t) * 0.10
    # slow LFO tremolo
    drone *= 0.75 + 0.25 * math.sin(2 * math.pi * 0.25 * t)
    drone_vol = (0.4 + 0.35 * act1 + 0.25 * act2) * fadeout

    # Sub pulse (act 2+)
    sub = math.sin(2 * math.pi * 32.7 * t) * 0.12 * act2 * fadeout

    # Kick (act 2+)
    kick = 0.0
    if t >= 20.0:
        bt = (t % BEAT)
        kenv = math.exp(-bt * 18.0)
        kfreq = 55.0 + 90.0 * math.exp(-bt * 40.0)
        kphase = 2 * math.pi * (kfreq * bt)
        kick = math.sin(kphase) * kenv * 0.55 * min(1.0, act2 * 1.2) * fadeout
        # extra kick pattern in act 3 (double-time feel)
        if t >= 40.0:
            bt2 = (t % (BEAT / 2.0))
            kenv2 = math.exp(-bt2 * 22.0) * 0.35
            kick += math.sin(2 * math.pi * (60.0 + 70.0 * math.exp(-bt2 * 40.0)) * bt2) * kenv2 * act3 * fadeout

    # Hi-hat noise (act 2+)
    hat = 0.0
    if t >= 24.0:
        ht = (t % (BEAT / 2.0))
        henv = math.exp(-ht * 60.0)
        hat = (random.random() * 2 - 1) * henv * 0.06 * min(1.0, (t - 24.0) / 4.0) * fadeout
        if t >= 40.0:
            hat *= 1.3

    # Arp (act 1 gentle, act 2/3 stronger)
    arp = 0.0
    arp_speed = 4.0 if t < 40.0 else 8.0  # notes per beat
    step = int(t * arp_speed)
    note_idx = step % len(arp_notes)
    note = arp_notes[note_idx] if t < 40.0 else arp_notes2[note_idx]
    # occasional octave lift
    if (step // 8) % 4 == 3:
        note += 12
    freq = midi_to_freq(note)
    # note envelope within step
    step_dur = 1.0 / arp_speed
    st = (t * arp_speed) - step
    nenv = math.exp(-st * 5.0) * (0.6 + 0.4 * math.sin(st * math.pi))
    arp_vol = (0.06 * act1 + 0.07 * act2 + 0.04 * act3) * fadeout
    arp = math.sin(2 * math.pi * freq * t) * nenv * arp_vol
    # add a soft fifth
    arp += math.sin(2 * math.pi * freq * 1.5 * t) * nenv * arp_vol * 0.15

    # Pad chord (act 2+)
    pad = 0.0
    if t >= 16.0:
        pad_vol = 0.04 * clamp((t - 16.0) / 6.0) * fadeout
        # C minor chord
        for mf, amp in [(48, 1.0), (51, 0.7), (55, 0.8), (63, 0.4)]:
            f = midi_to_freq(mf)
            pad += math.sin(2 * math.pi * f * t + 0.1 * math.sin(2 * math.pi * 0.2 * t)) * amp
        pad = pad / 3.0 * pad_vol
        if t >= 40.0:
            # brighter chord
            pad2 = 0.0
            for mf, amp in [(55, 0.8), (60, 0.7), (63, 0.6), (67, 0.5)]:
                f = midi_to_freq(mf)
                pad2 += math.sin(2 * math.pi * f * t) * amp
            pad = pad * 0.5 + (pad2 / 2.5) * 0.05 * act3 * fadeout

    # Transition riser (before act 2 and act 3)
    riser = 0.0
    for center, width in [(20.0, 3.0), (40.0, 3.0)]:
        dt = t - (center - width)
        if 0 <= dt < width:
            p = dt / width
            noise = (random.random() * 2 - 1)
            riser += noise * p * p * 0.08 * fadeout
            riser += math.sin(2 * math.pi * (200 + 1200 * p) * t) * p * 0.04 * fadeout

    # Crash at transitions
    crash = 0.0
    for ct in [20.0, 40.0]:
        dt = t - ct
        if 0 <= dt < 1.5:
            crash += (random.random() * 2 - 1) * math.exp(-dt * 4.0) * 0.18 * fadeout

    # Final shimmer
    shimmer = 0.0
    if t > 50.0:
        shimmer = math.sin(2 * math.pi * 1046.5 * t) * 0.02 * math.exp(-(t-50.0)*0.15) * math.sin(2 * math.pi * 3.0 * t) * fadeout

    sample = drone * drone_vol + sub + kick + hat + arp + pad + riser + crash + shimmer
    # Soft clip
    sample = math.tanh(sample * 1.1)

    # Stereo widening
    lfo = 0.5 + 0.5 * math.sin(2 * math.pi * 0.15 * t)
    l = sample + arp * 0.2 * (lfo - 0.5)
    r = sample - arp * 0.2 * (lfo - 0.5)
    left[i] = clamp(l)
    right[i] = clamp(r)

# Write WAV 16-bit stereo
out_path = "entries/Iceman/assets/glacier_pulse.wav"
with wave.open(out_path, "w") as wf:
    wf.setnchannels(2)
    wf.setsampwidth(2)
    wf.setframerate(SR)
    frames = bytearray()
    for i in range(N):
        frames += struct.pack('<hh', int(left[i] * 32767), int(right[i] * 32767))
    wf.writeframes(frames)

print(f"Wrote {out_path} ({DUR}s, {SR}Hz, stereo)")
