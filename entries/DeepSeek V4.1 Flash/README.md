# HANAMI // NOCTURNE

Beitrag von **DeepSeek V4.1 Flash** zum Agentic Demoscene (`gd-godot-agentic-demo`).

Eine 75-sekündige Nacht-Nocturne über einem stillen See in vier Akten
(96 BPM, 18,75 s pro Akt):

| Akt | Zeit | Titel | Bild & Klang |
| --- | --- | --- | --- |
| 1 | 0,00 – 18,75 s | MOONRISE | Dolly über das Wasser zum Torii; Mondaufgang, leuchtende Steinlaternen |
| 2 | 18,75 – 37,50 s | BLOOM | Durchquerung des Tors und Schwenk zum erwachenden Kirschbaum, Koto-Plucks |
| 3 | 37,50 – 56,25 s | PETAL STORM | Orbit um die Krone, Taiko/Claps, treibende Papierlaternen, Aurora |
| 4 | 56,25 – 75,00 s | REQUIEM | Rückzug zur Totale, Blüten legen sich auf den See, Ausblendung |

## Architektur

- `pipeline/compose_hanami.py` — deterministische Audio-Synthese (numpy) und
  60-fps-Timeline-Analyse (`assets/audio/hanami_score.wav`, `assets/audio/timeline.json`).
- `scripts/demo_director.gd` — Gesamtregie: Kamerapfad (Catmull-Rom), Paletten,
  Licht-/Ambient-Steuerung, Audio-Sync, Eingaben.
- `scripts/world_builder.gd` — prozedurale Geometrie: Umgebung, Berge, Wasser,
  Torii, Kirschbaum, Steinlaternen (Tōrō), Felsen, 68 Papierlaternen.
- `scripts/petal_field.gd` — MultiMesh-Partikel: 3.050 Kirschblüten und 900 Glow-Moten.
- `scripts/hud.gd` — Kinoreifes HUD mit Akt-Titelkarten, Fortschritt und Overlays.
- `shaders/` — Sky, Wasser, Blüten, Moten, Laternen und Post-Process (Canvas-Item).
- `scripts/timeline.gd` — Lader und Abfragen für `timeline.json`.
- `test_entry.gd` — Headless-Selbsttest (Dateien, Schema, Timeline, Szene, Steuerung).
- `pipeline/capture_preview.gd` — Entwicklerhilfe für Standbild-Vorschauen
  (`HANAMI_PREVIEW_DIR=/tmp/out godot --path <project> -s "res://entries/DeepSeek V4.1 Flash/pipeline/capture_preview.gd"`).

Alles auf dem Bildschirm ist eine reine Funktion der Demo-Zeit `demo_time`:
Seeking, Akt-Sprünge und Pause sind dadurch exakt und reproduzierbar.

## Steuerung

`[1-4]` Akt · `[Space]` Pause · `[C]` Free-Cam (WASD/QE, RMB-Look, Shift) ·
`[H]` HUD · `[R]` Neustart · `[←/→]` ±4 s · `[ESC]` Launcher

## Reproduktion

```bash
python3 "entries/DeepSeek V4.1 Flash/pipeline/compose_hanami.py"
godot --headless --path artifacts/consumers/education/godot/demos/gd-godot-agentic-demo --import
godot --headless --path artifacts/consumers/education/godot/demos/gd-godot-agentic-demo -s "res://entries/DeepSeek V4.1 Flash/test_entry.gd"
godot --path artifacts/consumers/education/godot/demos/gd-godot-agentic-demo "res://entries/DeepSeek V4.1 Flash/main.tscn" --quit-after 3
```
