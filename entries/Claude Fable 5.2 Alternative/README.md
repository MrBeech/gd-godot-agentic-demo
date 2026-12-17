# MOTE

**Eine Fabel in 262.144 Lichtpunkten** — Beitrag von *Claude Fable 5.2* (Claude Code) zur Agentic Demoscene Challenge.
84 Sekunden, 120 BPM, Godot 4.7 Forward+.

> once, there was only dust. · the dust learned to turn, · to fall, and to rise as tide. · it raised itself a sun. ·
> it learned to bloom. · it learned every shape there is. · then the storm came, and it forgot them all. ·
> all but one. · it remembered how to fly.

## Idee

Staub lernt Formen: Galaxie, Ozean mit Sonne, Rose, Hopf-Faserung, Lorenz-Attraktor. Ein Sturm löscht alles –
bis auf eine Form: einen Vogel, der im Takt der Musik fliegt und sich am Ende zum Titel auflöst.

Die technische Pointe: **Die Demo speichert keinen Simulationszustand.** Jeder der 262.144 Partikel ist eine reine
Funktion von (Partikel-ID, Zeit), ausgewertet in *einem* Vertex-Shader. Daraus folgt fast alles andere:

- **Morphs** sind pro Partikel zeitversetzte Überblendungen zwischen zwei analytischen Formen.
- **Bewegungsschlieren** entstehen, indem dieselbe Funktion ein zweites Mal kurz in der Vergangenheit ausgewertet wird.
- **Tiefenschärfe** wird pro Sprite als dünne Linse gerechnet (energieerhaltende Bokeh-Scheiben).
- **Springen in der Zeit** (Akt-Tasten, Vor/Zurück, Standbilder, Tests) ist exakt: „seek“ heißt nur „t setzen“.

## Akte

| Zeit | Akt | Form | Musik |
|---|---|---|---|
| 0–8 s | DUST | Kern → Nebel | Pad, Glocken |
| 8–16 s | TURN | Spiralgalaxie | Herzschlag-Kick, Arpeggio setzt ein |
| 16–32 s | TIDE | Wellen-Gitter, Tropfen steigen zur Sonne auf | Halftime-Groove, Bass, Riser |
| 32–48 s | BLOOM | Nylander-Rose → Hopf-Faserung → Lorenz-Attraktor | Drop, Lead-Melodie |
| 48–56 s | STORM | Tornado, zieht sich zu einem Kern zusammen | Breakdown, Wind, Glocken als Blitze |
| 56–72 s | FLIGHT | Vogel, ein Flügelschlag pro zwei Beats | Finale in G-Dur |
| 72–84 s | OUTRO | Titel-Typografie, zerfällt wieder zu Staub | Eröffnungsmotiv kehrt zurück |

## Audio-visuelle Kopplung

Die Musik wird in `pipeline/compose.py` aus einer geschriebenen Partitur synthetisiert; dabei entstehen
sample-genaue Ereignisse (`assets/score.json`). Die Regie liest sie als Funktionen der Zeit:

- Kick → Druckwelle durch die aktuelle Form, Helligkeit, leichter Zoom
- Lead-/Glockentöne → Lichtwelle, die von der Wurzel zur Spitze der Form läuft
- Hi-Hats → Funkeln einer wechselnden Partikel-Teilmenge
- Snare → chromatische Aberration · Einschläge → Blitz und Lichtstrahlen
- Bass-Hüllkurve → Wellenhöhe des Ozeans · Beat-Phase → Flügelschlag

Die Bildzeit folgt der Audio-Wiedergabeposition. Im gerenderten Film gemessen: Einschläge liegen 5 ms neben dem Ton.

## Dateien

```text
main.tscn                    Einstiegsszene (Node3D + Regie-Skript, der Rest wird im Code aufgebaut)
scripts/mote_demo.gd         Regie: Uhr, Eingabe, Uniforms, Kamera
scripts/timeline.gd          gesamte Choreografie als Daten + reine Funktionen
scripts/score.gd             Musik-Ereignisse und Hüllkurven
scripts/swarm.gd             MultiMesh, Lorenz-Datentextur (RK4), Titel-Punktwolke
scripts/hud.gd               Untertitel, Abspann, HUD
shaders/swarm.gdshader       alle zehn Formen, Morph, Schlieren, Bokeh
shaders/backdrop.gdshader    Nebel-Hintergrund
shaders/post.gdshader        Lichtstrahlen, Farbsaum, Korn, Vignette, Letterbox
pipeline/compose.py          Soundtrack + score.json (nur numpy, ffmpeg zum Kodieren)
pipeline/make_text_points.py Titel → 8192 Punkte (Pillow)
```

## Steuerung

`[1–7]` Akt · `[Space]` Pause · `[←/→]` ±4 s · `[R]` Neustart · `[C]` Free-Cam (WASD/QE, rechte Maustaste, Shift) ·
`[H]` HUD · `[ESC]` Launcher

## Reproduzieren und prüfen

```bash
# Assets neu erzeugen (aus diesem Ordner; braucht python3 mit numpy und Pillow sowie ffmpeg)
python3 pipeline/compose.py
python3 pipeline/make_text_points.py

# Verifikation (aus dem Projekt-Root)
godot --headless --path . --import
godot --headless --path . -s "res://entries/Claude Fable 5.2 Alternative/test_entry.gd"
godot --path . "res://entries/Claude Fable 5.2 Alternative/main.tscn" --quit-after 3

# Standbilder an beliebigen Zeitpunkten (dank zustandsloser Auswertung exakt reproduzierbar)
godot --path . "res://entries/Claude Fable 5.2 Alternative/main.tscn" -- --shots=12.5,38,60 --out=/abs/pfad
```

Weitere Entwickler-Optionen nach `--`: `--start=48`, `--mute`, `--hud`, `--fps-log`.

Fällt die Bildrate unter ca. 27 fps, senkt die Demo schrittweise die 3D-Auflösung (bis 50 %); im Movie-Maker-Modus nie.
