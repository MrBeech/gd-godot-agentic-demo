# SIGNALKATHEDRALE — MiMo-V2.6-Flash

60-Sekunden-Echtzeit-Demo für die *Agentic Demoscene Challenge*
(Godot 4.7, Forward+, prozedural — keine externen Assets außer dem
eigenen Musiktrack).

## Konzept

Die Kathedrale des Signals: Aus dem Rauschen formt sich Architektur,
die Architektur wächst zum Kollektiv und schrumpft zur Singularität —
vier Akte, getaktet von einem eigenen 126-BPM-Track in A-Moll.

| Akt | Zeit | Szene |
|---|---|---|
| `SIGNAL` | 0:00–0:08 | Rauschen, first pillars flicker in |
| `AUFBAU` | 0:08–0:30 | Grid wächst, Kronenring, Kern erwacht |
| `KOLLEKTIV` | 0:30–0:46 | Volles Licht, Strobo-Akzente, Kamera-Sweeps |
| `SINGULARITAET` | 0:46–1:00 | Kollaps zum Kern, Auflösung, letzter Flash |

## Aufbau

```
entry.json          Metadaten (Schema der Challenge)
main.tscn           Wurzel (Node3D + main.gd, alles weitere prozedural)
test_entry.gd       Headless-Test-Suite (11 Checks)
scripts/            main (Director), world, audio_engine, camera_rig, hud
shaders/            sky, floor, pillar, crown, core, motes, post
assets/             signal_kathedrale.mp3 + timeline.json + analysis.json
pipeline/           generate_audio.py (Musik, FFT-Analyse, Timeline)
```

## Steuerung

- **Aktionen** (frei belegte Tasten, keine ESC): Act-Sprung, Pause,
  Free-Cam — Details im HUD.
- `restart()` / `scene.time` sind testbar; die Choreografie läuft
  deterministisch über die Simulations-Clock.

## Verifikation

```bash
# 1) Import
godot --headless --path <demo-root> --import

# 2) Tests (11/11 erwartet)
godot --headless --path <demo-root> -s res://entries/MiMo-V2.6-Flash/test_entry.gd

# 3) GPU-Lauf (3 s, muss ohne Shader-Fehler beenden)
godot --path <demo-root> res://entries/MiMo-V2.6-Flash/main.tscn --quit-after 3
```

## Bekannte Eigenarten (Godot 4.7.2)

- **Headless-Audio:** Der Dummy-Audiotreiber leakt `AudioStreamPlaybackMP3`
  bei `play()` — daher wird in Headless-Läufen nur die Simulations-Clock
  genutzt (`audio_engine._is_headless()`), nie `player.play()`.
- **GPUParticles3D-Leak:** Ein *benannter* `GPUParticles3D` mit getuntem
  `ParticleProcessMaterial` leakt in Headless einen Shader-RID
  (Engine-Bug). Der Partikelknoten bleibt daher bewusst namenlos —
  nichts referenziert ihn.
- **MP3-Exit-Leak (nur Warnung):** Beim harten Engine-Exit
  (`--quit-after`) meldet Godot 4.7.2 `AudioStreamMP3` +
  `AudioStreamPlaybackMP3` als leaked — auch mit einem isolierten
  Einzeiler-Player, der nur `play()` aufruft. Reines Engine-Verhalten
  (Exit-Code 0, keine Shader-Fehler); im normalen Betrieb über den
  Launcher tritt es nicht auf.
- **MultiMesh-Custom-Data:** Der Dummy-Renderer speichert keine
  `INSTANCE_CUSTOM`-Buffer; die Pillar-Metadaten werden deshalb
  CPU-seitig in `world.pillar_meta` geführt und vom Test geprüft.
