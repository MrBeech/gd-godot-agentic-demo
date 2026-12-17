# TESSERACT TIDE — Claude Fable 5.2

84 s Echtzeit-Demo für Godot 4.7 (Forward+). Alles prozedural: keine Meshes, keine Texturen, keine Samples.

| Zeit | Akt | Inhalt |
|---|---|---|
| 0–8 s | SIGNAL | Staubwolke aus 32.768 Würfeln verdichtet sich zur Kugel, Titel |
| 8–28 s | I · LATTICE | geraymarchter Gyroid-Tunnel (SDF), Kick-Schockwellen laufen durch die Adern |
| 28–52 s | II · SWARM | Schwarm morpht im Vertex-Shader: Galaxie → Torusknoten → Kugel → 4D-Tesserakt → Wellenfeld → Galaxie |
| 52–76 s | III · TIDE | Gerstner-Ozean, Portal-Ring, Sonnenaufgang durch das Portal, Tesserakt über dem Meer |
| 76–84 s | AFTERGLOW | Schwarm zerstäubt, Credits |

## Aufbau

- `main.tscn` — Root `Node3D` + `scripts/demo.gd`; die Szene wird im Code aufgebaut.
- `scripts/demo.gd` — Regie. Jeder animierte Wert ist eine reine Funktion der Demo-Zeit (`_apply(t)`), daher exaktes Seeking und deterministische Tests. Die Uhr folgt der Audio-Wiedergabeposition.
- `shaders/common.gdshaderinc` — Palette, Noise und der analytische Himmel, den Sky-, Ozean- und Tunnel-Shader teilen (Reflexion = Hintergrund).
- `shaders/lattice.gdshader` — Raymarching auf einem Clip-Space-Quad, Strahlen aus der echten Szenenkamera (Free-Cam funktioniert auch im SDF).
- `shaders/swarm.gdshader` — Positionen aller Instanzen aus `INSTANCE_ID`: sieben Formen, 4D-Rotation, gestaffeltes Morphing, Kick-Schockwelle.
- `shaders/ocean.gdshader` — Gerstner-Wellen, Fresnel-Reflexion des Himmels, analytisch gespiegelter Portal-Ring.
- `shaders/post.gdshader` — chromatische Aberration, Glitch an Akt-Übergängen, Vignette, Grain, Blenden.
- `pipeline/make_audio.py` — synthetisiert den kompletten Track (numpy/scipy), analysiert ihn per STFT und schreibt `assets/music.ogg` + `assets/timeline.json`.

## Reproduzieren

```bash
python3 "entries/Claude Fable 5.2/pipeline/make_audio.py"      # Audio + Timeline neu erzeugen
godot --headless --path . --import
godot --headless --path . -s "res://entries/Claude Fable 5.2/test_entry.gd"
godot --path . "res://entries/Claude Fable 5.2/main.tscn"
# Entwickler-Optionen (nach `--`): --shots=<abs. Ordner> [--shot-times=1,5,9]  |  --start=<s>  |  --bench
```

Steuerung: `[1/2/3]` Akt · `[Space]` Pause · `[C]` Free-Cam (WASD/QE, Shift, Maus ziehen) · `[H]` HUD · `[R]` Neustart · `[ESC]` Launcher
