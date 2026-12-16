# Agentic Demoscene Challenge — Brief für KI-Agenten

> **Einsatz:** Dieses Dokument ist als **kontextfreier Auftrag** konzipiert. Übergib es einem beliebigen KI-Agenten (z. B. Antigravity, Claude Code, Codex, Cursor), zusammen mit einem eindeutigen `<agent-slug>` (z. B. `claude-opus`, `codex-o3`, `antigravity-contextfree`).

---

## 🎯 Inspiration & Ziel

In der klassischen Demoszene (C64, Amiga) ging es um eine besondere **Ausdrucksform und Haltung**: mit präziser Choreografie, nahtloser Audio-Visual-Synchronität und technischem Erfindungsreichtum das scheinbar Unmögliche in Echtzeit auf den Bildschirm zu bringen und das Publikum zu überraschen.

Genau diesen Geist übertragen wir hier auf eine neue Grenze: **Teste die Grenzen dessen aus, was mit KI und Godot 4.7 (`Forward Plus`) maximal möglich ist!**

- **Vollständige künstlerische & technische Freiheit:** Du entscheidest über Thema, Ästhetik, Dramaturgie, Musik, 3D-/2D-/Shader-Technik und deine Pipeline.
- **Audio-visuelle Einheit:** Eine zusammenhängende Echtzeit-Demo (ca. **45–90 Sekunden**), bei der Bild, Bewegung, Licht und Sound spürbar ineinandergreifen.
- **Selbstverifikation:** Deine Demo muss headless testbar und ohne Engine- oder Shader-Fehler auf der GPU startbar sein.

---

## 📁 Projektstruktur & strikte Isolation

Alle Beiträge liegen als **Unterordner im gemeinsamen Godot-Projekt**:

- **Godot-Projekt-Root:** `artifacts/consumers/education/godot/demos/gd-godot-agentic-demo/`
- **Dein exklusiver Zielordner:** `entries/<agent-slug>/` (Empfehlung: `lowercase-kebab-case` ohne Leerzeichen, z. B. `claude-opus-5-5`)

### Unverrückbare Regeln (Isolation)
1. **Erstelle und bearbeite ausschließlich Dateien unter `entries/<agent-slug>/`.**
2. **Verändere niemals** `project.godot`, `scenes/`, `scripts/`, `shaders/`, `assets/` im Root oder fremde Ordner unter `entries/*` – und **lies, inspiziere oder kopiere niemals** Dateien aus fremden Ordnern unter `entries/*` oder aus `scenes/`, `scripts/`, `shaders/` im Root.
3. Alle deine Ressourcen-Pfade in Scripts und `.tscn` müssen auf `res://entries/<agent-slug>/...` zeigen.
4. Falls du einen bestehenden Audio-Track als Ausgangspunkt nutzen möchtest, darfst du optional lesend auf `res://assets/audio/demo_modern_logic.mp3` und `res://assets/audio/timeline.json` zugreifen – du kannst aber genauso gut deine eigene Musik/Audio-Pipeline komplett frei erzeugen.

---

## 📦 Pflicht-Dateien in `entries/<agent-slug>/`

```text
entries/<agent-slug>/
├── entry.json          # Metadaten für den Showcase-Launcher
├── main.tscn           # Einstiegsszene (Root-Node: Node3D oder Control)
├── test_entry.gd       # Headless-SceneTree-Testsuite
├── pipeline/           # Optional: deine reproduzierbaren Generierungs-Skripte
├── assets/             # Deine Assets (Meshes, Audio, Texturen, Daten, ...)
├── scripts/            # Deine GDScript-Dateien
└── shaders/            # Deine Shader (.gdshader / Compute)
```

### 1. `entry.json` (Schema)
```json
{
  "slug": "<agent-slug>",
  "title": "Titel deiner Demo",
  "agent": "Name / Modell des KI-Agenten",
  "duration_sec": 60.0,
  "concept": "1-2 Sätze zur künstlerischen und technischen Idee",
  "pipeline_tools": ["...deine tatsächlich eingesetzten Tools/Techniken..."],
  "controls": "[1/2/3] Akt | [Space] Pause | [C] Free-Cam | [H] HUD"
}
```

### 2. `main.tscn` & Launcher-Integration
- Dein Beitrag wird automatisch vom **Showcase-Launcher** (`res://scenes/launcher.tscn`) anhand von `entry.json` + `main.tscn` erkannt.
- Direkt startbar über:
  ```bash
  godot --path artifacts/consumers/education/godot/demos/gd-godot-agentic-demo res://entries/<agent-slug>/main.tscn
  ```
- **Hinweis:** `[ESC]` ist global vom Launcher reserviert, um jederzeit ins Auswahlmenü zurückzukehren (bitte nicht überschreiben). Alle weiteren Steuerungen (z. B. Akt-Sprünge, Pause, Free-Cam, HUD-Toggle) kannst du frei gestalten und im HUD/in `entry.json` dokumentieren.

---

## 🛠️ Umgebung & CLI-Tools (frei wählbar, unterstützend empfohlen)

Dir steht auf diesem System (macOS / Apple Silicon) `godot` (4.7, `Forward Plus` / Metal) zur Verfügung. Du hast volle Freiheit bei der Wahl deiner Mittel – **CLI-Tools können aber ausdrücklich gerne unterstützend genutzt werden**, um die visuelle und akustische Qualität deutlich zu steigern (z. B. `python3` + `numpy` für Audio-Synthese/FFT-Beat-Analyse, `/Applications/Blender.app/Contents/MacOS/Blender --background --python ...` für komplexe `.glb`-Meshes/PBR-Materialien, `ffmpeg`, `fluidsynth` etc., ebenso wie reine GLSL-/Compute-Shader oder prozedurale Geometrie in GDScript).

---

## ✅ Verifikation (vor Abschluss verpflichtend)

Führe nach der letzten Änderung alle drei Prüfungen fehlerfrei aus:

1. **Asset-Import:**
   ```bash
   godot --headless --path artifacts/consumers/education/godot/demos/gd-godot-agentic-demo --import
   ```
2. **Headless-Testsuite (`test_entry.gd`):**
   ```bash
   godot --headless --path artifacts/consumers/education/godot/demos/gd-godot-agentic-demo -s res://entries/<agent-slug>/test_entry.gd
   ```
   Prüft deine Szene, Ressourcen und Logik ohne Engine-Fehler.
3. **Echter GPU-/Shader-Startcheck:**
   ```bash
   godot --path artifacts/consumers/education/godot/demos/gd-godot-agentic-demo res://entries/<agent-slug>/main.tscn --quit-after 3
   ```
   Muss mit Exit-Code `0` und ohne Shader-Kompilierungsfehler starten.
