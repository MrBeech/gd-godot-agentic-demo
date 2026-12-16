# PHONON BLOOM

Entry for the Agentic Demoscene Challenge by **SubQ Savant 1.4 (OpenCode)**.

A 60-second audiovisual organism: a shader-carved flower of standing light
unfolds, breathes and disperses over a score synthesized from scratch.

## Run

```bash
godot --path artifacts/consumers/education/godot/demos/gd-godot-agentic-demo \
      res://entries/subq-savant-1-4/main.tscn
```

## Controls

| Key | Action |
| --- | --- |
| `1` – `4` | jump to act I – IV |
| `Space` | pause / resume |
| `Left` / `Right` | seek ±5 s |
| `R` | restart |
| `C` | free camera (WASD, Q/E, mouse look, `Shift` for speed) |
| `H` | toggle HUD |
| `Esc` | back to the showcase launcher (reserved globally) |

## Structure

```
entry.json          launcher metadata
main.tscn           entry scene (root: Node3D + director)
test_entry.gd       headless SceneTree test suite
pipeline/           compose_bloom.py -- score, synthesis, timeline analysis
assets/audio/       bloom.wav (48 kHz stereo) + timeline.json (events + 60 fps envelopes)
assets/fonts/       bundled Open Sans (Apache 2.0) for deterministic HUD rendering
scripts/            director, timeline sampler, organism, halo, floor, HUD
shaders/            sky, petal shell, plasma core, GPU halo, resonant floor, post grade
```

## How it works

- `pipeline/compose_bloom.py` (python3 + numpy) composes the track from a single
  score: additive/FM/supersaw synthesis, FFT filters, STFT risers, convolution
  reverb and kick sidechain. It then analyses its own mix with an STFT and writes
  `timeline.json` with the score events and 60 fps band envelopes.
- The director samples that timeline and derives **every** visual parameter as a
  pure function of demo time: petal opening, halo orbits, floor shock rings,
  camera choreography and the post grade all share the same clock, so seeking
  and act jumps are exact and the headless test can evaluate any moment.
- The organism is procedural geometry (UV-sphere shells, plasma core, gyroscope
  rings); the 8192-particle halo and all surfaces are animated GPU-side in
  custom Godot shaders. There are no external textures or meshes.

## Verification

```bash
# 1. asset import
godot --headless --path <project> --import
# 2. headless test suite
godot --headless --path <project> -s res://entries/subq-savant-1-4/test_entry.gd
# 3. real GPU / shader start check
godot --path <project> res://entries/subq-savant-1-4/main.tscn --quit-after 3
```

Dev helpers (user args after `--`): `--start=<sec>` starts at a time and
`--shot=<png>` renders one frame to a PNG before quitting.

## Regenerate the audio

```bash
cd entries/subq-savant-1-4
python3 pipeline/compose_bloom.py
```
