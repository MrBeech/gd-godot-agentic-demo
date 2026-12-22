extends SceneTree

const ROOT := "res://entries/Qwen3.8 28B FP8"

var failures: int = 0
var frame: int = 0
var node: Node3D = null
var t_frozen: float = 0.0


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok    ", msg)
	else:
		failures += 1
		printerr("  FAIL  ", msg)


func _read(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var s := f.get_as_text()
	f.close()
	return s


func _initialize() -> void:
	print("=== AFTERSHINE (Qwen3.8 28B FP8) - Headless-Entry-Test ===")
	print("[1] entry.json")
	var j := JSON.new()
	var ok := j.parse(_read(ROOT + "/entry.json")) == OK and j.data is Dictionary
	_check(ok, "entry.json existiert und parst")
	if ok:
		for k in ["slug", "title", "agent", "duration_sec", "concept", "pipeline_tools", "controls"]:
			_check(j.data.has(k), "Feld '%s' vorhanden" % k)
		_check(String(j.data["slug"]) == "Qwen3.8 28B FP8", "slug passt zum Ordner")

	print("[2] Szene + Assets")
	var ps: PackedScene = load(ROOT + "/main.tscn")
	_check(ps != null, "main.tscn laedt")
	_check(ResourceLoader.exists(ROOT + "/assets/audio/track.wav"), "track.wav existiert")
	_check(ResourceLoader.exists(ROOT + "/assets/data/timeline.json"), "timeline.json existiert")
	var wav: AudioStream = load(ROOT + "/assets/audio/track.wav")
	_check(wav != null, "track.wav laedt als AudioStream")

	print("[3] Timeline")
	var tj := JSON.new()
	var tok := tj.parse(_read(ROOT + "/assets/data/timeline.json")) == OK and tj.data is Dictionary
	_check(tok, "timeline.json parst")
	if tok:
		var beats: Array = tj.data.get("beats", [])
		var dur := float(tj.data.get("duration_sec", 1.0))
		_check(beats.size() >= 20, "genuegend Beats (%d)" % beats.size())
		var sorted_ok := true
		var last := -1.0
		for b in beats:
			if float(b[0]) < last or float(b[0]) > dur:
				sorted_ok = false
			last = maxf(last, float(b[0]))
		_check(sorted_ok, "Beats sortiert und im Zeitfenster")
		var e: Array = tj.data.get("energy_per_sec", [])
		_check(e.size() >= int(dur), "Energiekurve deckt Dauer ab")
		_check((tj.data.get("acts", []) as Array).size() == 3, "drei Akte")

	print("[4] Runtime (Szeneninstanz + Frames)")
	node = ps.instantiate()
	root.add_child(node)
	_check(node != null, "Szene instantiiert")


func _process(_delta: float) -> bool:
	frame += 1
	match frame:
		6:
			_check(node.t > 0.0, "Choreografie-Zeit laeuft (t=%.3f)" % node.t)
			var mat: ShaderMaterial = node.get_node("Core").get_surface_override_material(0)
			_check(mat != null, "Core-Material gefunden")
			if mat != null:
				_check(
					absf(float(mat.get_shader_parameter("u_time")) - node.t) < 0.1,
					"Shader u_time synchron zur Timeline"
				)
		8:
			node.toggle_pause()
			t_frozen = node.t
			_check(node.paused, "Pause an")
		11:
			_check(is_equal_approx(node.t, t_frozen), "Zeit steht in Pause")
		13:
			node.toggle_pause()
			_check(not node.paused, "Pause aus")
		15:
			_check(node.t > t_frozen, "Zeit setzt sich fort")
		17:
			node.jump_to_act(2)
			_check(node.t >= 49.9, "Sprung auf Akt 3 (t=%.2f)" % node.t)
			_check(node.current_act() == 2, "current_act() == 2")
		19:
			_check(node.energy >= 0.0 and node.energy <= 1.2, "Energie in Bereich (%.3f)" % node.energy)
			node.toggle_free_cam()
			node.toggle_hud()
			_check(node.cam_free and not node.hud_on, "Free-Cam + HUD-Toggle")
		22:
			node.get_node("Music").stop()
			node.free()
			node = null
		90:
			if failures > 0:
				printerr("ERGEBNIS: FEHLGESCHLAGEN (%d Fehler)" % failures)
				quit(1)
			else:
				print("ERGEBNIS: ALLE TESTS BESTANDEN")
				quit(0)
			return true
	return false
