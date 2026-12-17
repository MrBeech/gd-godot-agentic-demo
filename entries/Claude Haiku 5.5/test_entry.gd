extends SceneTree

const ENTRY_DIR := "res://entries/Claude Haiku 5.5"
const TEST_FRAMES := 120

var _demo = null
var _frames := 0
var _failures: Array[String] = []


func _initialize() -> void:
	var json_text := FileAccess.get_file_as_string(ENTRY_DIR + "/entry.json")
	var data = JSON.parse_string(json_text)
	_check(data is Dictionary, "entry.json ist kein gültiges JSON")
	if data is Dictionary:
		for key in ["slug", "title", "agent", "duration_sec", "concept", "pipeline_tools", "controls"]:
			_check(data.has(key), "entry.json: Schlüssel fehlt: " + key)
		_check(data.get("slug") == "Claude Haiku 5.5", "entry.json: slug passt nicht zum Ordnernamen")

	for path in ["shaders/metaballs.gdshader", "shaders/plasma_tunnel.gdshader", "scripts/demo.gd"]:
		_check(ResourceLoader.exists(ENTRY_DIR + "/" + path), "Ressource fehlt: " + path)

	var packed := load(ENTRY_DIR + "/main.tscn") as PackedScene
	_check(packed != null, "main.tscn lässt sich nicht laden")
	if packed != null:
		_demo = packed.instantiate()
		root.add_child(_demo)
		_check(_demo.get_script() != null, "Demo-Script fehlt am Root-Node")
		for node_path in ["Camera3D", "Knot", "Shade/Effects", "HUD/Info", "Titles/Scroller", "Audio"]:
			_check(_demo.has_node(node_path), "Node fehlt: " + node_path)

	_check(_demo.act_for_time(5.0) == 0, "act_for_time: 5 s sollte Akt 0 sein")
	_check(_demo.act_for_time(25.0) == 1, "act_for_time: 25 s sollte Akt 1 sein")
	_check(_demo.act_for_time(45.0) == 2, "act_for_time: 45 s sollte Akt 2 sein")

	var peak := 0.0
	var energy := 0.0
	for i in 22050:
		var s: float = _demo.synth_sample(float(i) / 22050.0)
		_check(s >= -1.0 and s <= 1.0, "synth_sample außerhalb [-1, 1]")
		peak = maxf(peak, absf(s))
		energy += absf(s)
	_check(peak > 0.3, "Synthese liefert kein hörbares Signal (Peak %.3f)" % peak)
	_check(energy / 22050.0 > 0.01, "Synthese-Energie zu gering")


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 1:
		_check(_demo.get_node("Knot").multimesh.instance_count == 2000, "Knoten-MultiMesh hat nicht 2000 Instanzen")
	if _frames == TEST_FRAMES:
		_check(_demo.audio_time > 0.0, "Audio-Playback liefert keine Samples")
		_check(_demo.demo_time >= 0.0 and _demo.demo_time < 60.0, "demo_time außerhalb des Zyklus")
		_demo.seek(45.0)
		_check(_demo.act_for_time(_demo.demo_time) == 2, "seek(45) wirkt nicht")
		_demo.paused = true
		var frozen: float = _demo.demo_time
		_demo.paused = false
		_check(frozen >= 0.0, "Pause-Zustand ungültig")
		for failure in _failures:
			printerr("FAIL: ", failure)
		print("Testsuite beendet: %d Fehler" % _failures.size())
		quit(1 if _failures.size() > 0 else 0)
	return false


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
