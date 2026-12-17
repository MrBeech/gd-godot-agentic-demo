# SIGNALKATHEDRALE - Headless-Testsuite (MiMo-V2.6-Flash)
#
#   godot --headless --path <projekt> -s res://entries/MiMo-V2.6-Flash/test_entry.gd
#
# Prueft Dateien, Metadaten, Shader-Parsing, Ressourcen und die gesamte
# Zeit-Choreografie ueber 60 Simulationsschritte-Sekunden.
extends SceneTree

const ENTRY := "res://entries/MiMo-V2.6-Flash"

const FILES := [
	"entry.json",
	"main.tscn",
	"test_entry.gd",
	"pipeline/generate_audio.py",
	"scripts/main.gd",
	"scripts/world.gd",
	"scripts/camera_rig.gd",
	"scripts/audio_engine.gd",
	"scripts/hud.gd",
	"shaders/sky.gdshader",
	"shaders/floor.gdshader",
	"shaders/pillar.gdshader",
	"shaders/crown.gdshader",
	"shaders/core.gdshader",
	"shaders/motes.gdshader",
	"shaders/post.gdshader",
	"assets/audio/timeline.json",
	"assets/analysis.json",
]

const SHADERS := [
	"shaders/sky.gdshader",
	"shaders/floor.gdshader",
	"shaders/pillar.gdshader",
	"shaders/crown.gdshader",
	"shaders/core.gdshader",
	"shaders/motes.gdshader",
	"shaders/post.gdshader",
]

const REQUIRED_UNIFORMS := {
	"shaders/sky.gdshader": ["u_time", "u_energy", "u_col_star"],
	"shaders/floor.gdshader": ["u_time", "u_pulse", "u_beat_age", "u_col_a"],
	"shaders/pillar.gdshader": ["u_time", "u_reveal", "u_collapse", "u_col_hot"],
	"shaders/crown.gdshader": ["u_time", "u_energy", "u_collapse", "u_band_count"],
	"shaders/core.gdshader": ["u_time", "u_collapse", "u_col_hot"],
	"shaders/motes.gdshader": ["u_energy", "u_col_a"],
	"shaders/post.gdshader": ["u_time", "u_energy", "u_flash", "u_aberration"],
}

var _passed := 0
var _failed := 0


func _init() -> void:
	print("==================================================")
	print("  TEST SUITE: SIGNALKATHEDRALE  (MiMo-V2.6-Flash)")
	print("==================================================")
	# In SceneTree._init ist der Baum noch nicht "inside tree" (kein Audio-Play,
	# keine Global-Transforms). Die Tests laufen deshalb deferred, sobald die
	# MainLoop gestartet ist.
	call_deferred("_run")


func _run() -> void:
	_check("01  Pflicht-Dateien vorhanden", _t_files())
	_check("02  entry.json Schema & Slug", _t_entry_json())
	_check("03  Shader laden und parsen fehlerfrei", _t_shaders())
	_check("04  main.tscn: Node3D-Root mit Script", _t_scene_file())
	_check("05  Timeline & FFT-Analyse vollstaendig", _t_timeline())

	var scene = load(ENTRY + "/main.tscn").instantiate()
	if scene == null:
		_check("06  Szene instanziert", false)
		_finish()
		return
	root.add_child(scene)
	if not scene.is_node_ready():
		scene._ready()

	_check("06  Szene baut alle Subsysteme auf", _t_structure(scene))
	_check("07  Audio-Track, MultiMesh & Partikel befuellt", _t_assets(scene))
	_check("08  Choreografie ueber 60 s (4 Akte)", _t_choreo(scene))
	_check("09  Akt-Sprung / Pause / HUD / Free-Cam", _t_controls(scene))
	_check("10  Shader-Parameter werden geschrieben", _t_uniforms(scene))
	_check("11  Alle Ressourcenpfade isoliert", _t_isolation(scene))

	# Audio-Player vor dem Freigeben stoppen, sonst leaken die Playback-Objekte
	# und die MP3-Resource beim Beenden des Laufs.
	if scene.audio != null and scene.audio.player != null:
		scene.audio.player.stop()
		scene.audio.player.stream = null
	scene.free()
	_finish()


func _finish() -> void:
	print("==================================================")
	print("  ERGEBNIS: %d / %d Tests erfolgreich!" % [_passed, _passed + _failed])
	print("==================================================")
	quit(0 if _failed == 0 else 1)


func _check(label: String, ok: bool) -> void:
	if ok:
		_passed += 1
		print("  [PASS] " + label)
	else:
		_failed += 1
		printerr("  [FAIL] " + label)


# ---------------------------------------------------------------------------
func _t_files() -> bool:
	var ok := true
	for rel in FILES:
		if not FileAccess.file_exists(ENTRY + "/" + rel):
			printerr("    fehlt: " + rel)
			ok = false
	var audio_ok := false
	for ext in ["mp3", "ogg", "wav"]:
		if ResourceLoader.exists(ENTRY + "/assets/audio/signal_kathedrale." + ext):
			audio_ok = true
	if not audio_ok:
		printerr("    fehlt: assets/audio/signal_kathedrale.*")
		ok = false
	return ok


func _t_entry_json() -> bool:
	var f := FileAccess.open(ENTRY + "/entry.json", FileAccess.READ)
	if f == null:
		return false
	var data = JSON.parse_string(f.get_as_text())
	if typeof(data) != TYPE_DICTIONARY:
		printerr("    entry.json ist kein JSON-Objekt")
		return false
	var d: Dictionary = data
	for key in ["slug", "title", "agent", "duration_sec", "concept",
			"pipeline_tools", "controls"]:
		if not d.has(key):
			printerr("    fehlender Schlüssel: " + key)
			return false
	if str(d["slug"]) != "MiMo-V2.6-Flash":
		printerr("    slug mismatch: " + str(d["slug"]))
		return false
	if float(d["duration_sec"]) < 45.0 or float(d["duration_sec"]) > 90.0:
		printerr("    duration_sec ausserhalb 45-90 s")
		return false
	if (d["pipeline_tools"] as Array).is_empty():
		return false
	return true


func _t_shaders() -> bool:
	var ok := true
	for rel in SHADERS:
		var res = load(ENTRY + "/" + rel)
		if not (res is Shader):
			printerr("    kein Shader: " + rel)
			ok = false
			continue
		var sh: Shader = res
		var uniforms := sh.get_shader_uniform_list()
		if uniforms.size() < 3:
			printerr("    Shader ohne Uniforms (Parse-Fehler?): " + rel)
			ok = false
			continue
		var names := {}
		for u in uniforms:
			names[str(u.get("name", ""))] = true
		for want in REQUIRED_UNIFORMS[rel]:
			if not names.has(want):
				printerr("    %s: Uniform '%s' fehlt" % [rel, want])
				ok = false
	return ok


func _t_scene_file() -> bool:
	var packed = load(ENTRY + "/main.tscn")
	if not (packed is PackedScene):
		printerr("    main.tscn ist keine PackedScene")
		return false
	var s = (packed as PackedScene).instantiate()
	var ok := s is Node3D and s.get_script() != null
	if not ok:
		printerr("    Root ist kein Node3D mit Script")
	s.free()
	return ok


func _t_timeline() -> bool:
	var tl = _load_json(ENTRY + "/assets/audio/timeline.json")
	var an = _load_json(ENTRY + "/assets/analysis.json")
	if tl.is_empty() or an.is_empty():
		return false
	if int(tl.get("acts", []).size()) != 4:
		printerr("    erwartet 4 Akte")
		return false
	if (tl.get("beats", []) as Array).size() < 120:
		printerr("    zu wenige Beats")
		return false
	if not is_equal_approx(float(tl.get("duration", 0.0)), 60.0):
		printerr("    duration != 60")
		return false
	var acts: Array = tl["acts"]
	if not is_equal_approx(float(acts[0]["start"]), 0.0):
		return false
	if not is_equal_approx(float(acts[3]["end"]), 60.0):
		printerr("    letzter Akt endet nicht bei 60 s")
		return false
	var rate := float(an.get("rate", 0.0))
	var energy: Array = an.get("energy", [])
	if rate <= 0.0 or energy.size() != int(60.0 * rate):
		printerr("    Energiekurve unvollstaendig (%d)" % energy.size())
		return false
	for key in ["low", "mid", "high"]:
		if (an.get(key, []) as Array).size() != energy.size():
			printerr("    Bandkurve " + key + " hat andere Laenge")
			return false
	return true


func _t_structure(scene) -> bool:
	var ok := true
	if scene.world == null or scene.rig == null or scene.audio == null \
			or scene.hud == null or scene.post_mat == null:
		printerr("    Subsystem fehlt (world/rig/audio/hud/post)")
		return false
	if not (scene.rig.cam is Camera3D) or not scene.rig.cam.current:
		printerr("    keine aktive Camera3D")
		ok = false
	if scene.world.pillars == null or scene.world.pillars.multimesh == null:
		printerr("    MultiMesh fehlt")
		ok = false
	for m in [scene.world.sky, scene.world.floor_mesh, scene.world.crown,
			scene.world.halo, scene.world.core]:
		if m == null or m.mesh == null or m.material_override == null:
			printerr("    Mesh/Material fehlt")
			ok = false
	if scene.world.motes == null or scene.world.motes.process_material == null:
		printerr("    Partikel fehlen")
		ok = false
	return ok


func _t_assets(scene) -> bool:
	var ok := true
	if not scene.audio.has_track():
		printerr("    Audiospur nicht geladen")
		ok = false
	if not is_equal_approx(float(scene.audio.duration), 60.0):
		printerr("    Audio-Duration != 60")
		ok = false
	if int(scene.audio.acts.size()) != 4:
		printerr("    Acts nicht geladen")
		ok = false
	var count := int(scene.world.pillars.multimesh.instance_count)
	if count < 500:
		printerr("    nur %d Saeulen" % count)
		ok = false
	# Custom Data: headless speichert der Dummy-Renderer nicht (buffer.size()==0),
	# deshalb die CPU-seitige Metadatenliste pruefen (Phase, Seed, Hoehe, Breite).
	var mm: MultiMesh = scene.world.pillars.multimesh
	if not mm.use_custom_data:
		printerr("    MultiMesh.use_custom_data ist nicht gesetzt")
		ok = false
	var meta: Array = scene.world.pillar_meta
	if meta.size() != int(mm.instance_count):
		printerr("    pillar_meta unvollstaendig (%d/%d)" % [meta.size(), mm.instance_count])
		ok = false
	elif not meta.is_empty():
		var cd: Color = meta[0]
		if cd.b <= 0.5 or cd.a <= 0.05:
			printerr("    Metadaten der Instanz 0 unplausibel: %s" % str(cd))
			ok = false
	if int(scene.world.motes.amount) < 400:
		printerr("    zu wenige Partikel")
		ok = false
	if scene.world.core.mesh.get_surface_count() != 1:
		printerr("    Kern-Mesh ohne Flaechen")
		ok = false
	return ok


func _t_choreo(scene) -> bool:
	# Audio-Clock anhalten -> Zeit wird deterministisch simuliert
	scene.restart()
	scene.audio.player.stop()
	scene.flash = 0.0

	var seen: Array = []
	var cam_start: Vector3 = scene.rig.cam.global_position
	var max_cam_dist := 0.0
	var max_time := 0.0
	var max_collapse := 0.0
	var max_flash := 0.0
	var palette_start: Color = scene.build_state(0.0)["col_a"]
	var palette_mid: Color = palette_start
	var wrapped := false
	var prev_act := -1

	var dt := 1.0 / 30.0
	for i in range(1900):
		scene._process(dt)
		var t: float = scene.audio.time
		max_time = maxf(max_time, t)
		# Abbruch erst, wenn die 60 s tatsaechlich durchlaufen sind und die
		# Zeit wieder auf den Anfang zurueckgelaufen ist.
		if scene.audio.wrapped and max_time > 55.0:
			wrapped = true
			break
		var act := int(scene.audio.act_index)
		if act != prev_act:
			seen.append(act)
			prev_act = act
		max_cam_dist = maxf(max_cam_dist,
				cam_start.distance_to(scene.rig.cam.global_position))
		var st: Dictionary = scene.build_state(0.0)
		max_collapse = maxf(max_collapse, float(st["collapse"]))
		max_flash = maxf(max_flash, float(scene.flash))
		if act == 2 and t > 36.0:
			palette_mid = st["col_a"]

	var ok := true
	if seen != [0, 1, 2, 3]:
		printerr("    Akt-Folge falsch: %s" % str(seen))
		ok = false
	if max_collapse < 0.9:
		printerr("    Kollaps erreicht nur %.2f" % max_collapse)
		ok = false
	if max_flash <= 0.05:
		printerr("    kein Akt-/Impact-Blitz ausgeloest")
		ok = false
	if max_cam_dist < 5.0:
		printerr("    Kamera bewegt sich nicht (%.2f)" % max_cam_dist)
		ok = false
	if palette_start.is_equal_approx(palette_mid):
		printerr("    Palette wechselt nicht")
		ok = false
	if not wrapped and scene.audio.time < 55.0:
		printerr("    Zeit laeuft nicht bis Ende (%.2f)" % scene.audio.time)
		ok = false
	return ok


func _t_controls(scene) -> bool:
	var ok := true

	scene.jump_to_act(2)
	scene._process(0.016)
	if int(scene.audio.act_index) != 2:
		printerr("    Akt-Sprung auf 2 fehlgeschlagen (act=%d)" % int(scene.audio.act_index))
		ok = false

	scene.toggle_pause()
	if not scene.paused:
		printerr("    Pause schaltet nicht")
		ok = false
	var t0: float = scene.audio.time
	scene._process(0.5)
	if absf(scene.audio.time - t0) > 0.001:
		printerr("    Zeit laeuft trotz Pause (%.3f -> %.3f)" % [t0, scene.audio.time])
		ok = false
	scene.toggle_pause()

	scene.toggle_hud()
	if scene.hud.is_shown():
		printerr("    HUD laesst sich nicht ausblenden")
		ok = false
	scene.toggle_hud()
	if not scene.hud.is_shown():
		printerr("    HUD laesst sich nicht einschalten")
		ok = false

	scene.toggle_free()
	if not scene.rig.free_cam:
		printerr("    Free-Cam schaltet nicht")
		ok = false
	scene._process(0.016)
	scene.toggle_free()
	if scene.rig.free_cam:
		printerr("    Free-Cam laesst sich nicht abschalten")
		ok = false

	scene.restart()
	if scene.audio.time > 0.5:
		printerr("    Neustart setzt die Zeit nicht zurueck (%.2f)" % scene.audio.time)
		ok = false
	scene._process(0.016)
	return ok


func _t_uniforms(scene) -> bool:
	var ok := true
	var mats: Dictionary = scene.world.mats
	var checks := {
		"/shaders/floor.gdshader": ["u_time", "u_pulse", "u_col_a", "u_beat_age"],
		"/shaders/pillar.gdshader": ["u_reveal", "u_collapse", "u_col_hot"],
		"/shaders/crown.gdshader": ["u_band_speed", "u_collapse"],
		"/shaders/core.gdshader": ["u_collapse", "u_col_hot"],
		"/shaders/sky.gdshader": ["u_energy", "u_col_star"],
	}
	for path in checks:
		if not mats.has(path):
			printerr("    Material fehlt: " + path)
			ok = false
			continue
		var sm: ShaderMaterial = mats[path]
		for key in checks[path]:
			if sm.get_shader_parameter(key) == null:
				printerr("    %s: Parameter '%s' wurde nie gesetzt" % [path, key])
				ok = false
	if scene.post_mat.get_shader_parameter("u_flash") == null:
		printerr("    post: u_flash wurde nie gesetzt")
		ok = false
	return ok


func _t_isolation(_scene) -> bool:
	var prefix := ENTRY + "/"
	var re := RegEx.new()
	re.compile("res" + "://[^\"'\\s\\)]+")
	var ok := true
	for rel in _own_source_files():
		var f := FileAccess.open(ENTRY + "/" + rel, FileAccess.READ)
		if f == null:
			continue
		var text := f.get_as_text()
		for m in re.search_all(text):
			var p := m.get_string()
			if p == ENTRY or p.begins_with(prefix):
				continue
			printerr("    %s verweist auf fremden Pfad: %s" % [rel, p])
			ok = false
	return ok


func _own_source_files() -> Array:
	var out: Array = ["main.tscn", "entry.json", "test_entry.gd"]
	for rel in SHADERS:
		out.append(rel)
	for rel in ["main.gd", "world.gd", "camera_rig.gd", "audio_engine.gd", "hud.gd"]:
		out.append("scripts/" + rel)
	return out


func _load_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		printerr("    nicht lesbar: " + path)
		return {}
	var data = JSON.parse_string(f.get_as_text())
	if typeof(data) != TYPE_DICTIONARY:
		printerr("    kein Objekt: " + path)
		return {}
	return data
