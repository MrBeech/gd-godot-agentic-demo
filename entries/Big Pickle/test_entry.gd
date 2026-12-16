extends SceneTree

## Headless verification for entries/Big Pickle (NEON // TIDE).
## Run:
##   godot --headless --path <project> -s "res://entries/Big Pickle/test_entry.gd"

const BASE := "res://entries/Big Pickle/"
const EXPECTED_DURATION := 72.0

var _failures: Array[String] = []
var _checks := 0


func _initialize() -> void:
	call_deferred("_run_tests")


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("  ok   " + message)
	else:
		_failures.append(message)
		push_error("TEST FAILED: " + message)


func _run_tests() -> void:
	print("[test_entry] NEON // TIDE // Big Pickle -- headless verification")

	# 1. required files -------------------------------------------------------
	for path in [
			"entry.json", "main.tscn", "test_entry.gd",
			"pipeline/compose_neon_tide.py",
			"assets/audio/neon_tide.wav", "assets/audio/timeline.json",
			"scripts/demo_director.gd", "scripts/timeline.gd", "scripts/world_builder.gd",
			"shaders/sky.gdshader", "shaders/sun.gdshader", "shaders/sea.gdshader",
			"shaders/particle.gdshader", "shaders/post.gdshader"]:
		_check(FileAccess.file_exists(BASE + path), "file exists: " + path)

	# 2. shaders load ---------------------------------------------------------
	for shader_name in ["sky", "sun", "sea", "particle", "post"]:
		var shader: Shader = load(BASE + "shaders/" + shader_name + ".gdshader") as Shader
		_check(shader != null and shader.code.length() > 80, "shader loads: " + shader_name)

	# 3. entry.json schema ----------------------------------------------------
	var entry: Variant = JSON.parse_string(FileAccess.get_file_as_string(BASE + "entry.json"))
	_check(entry is Dictionary, "entry.json parses as an object")
	if entry is Dictionary:
		for key in ["slug", "title", "agent", "duration_sec", "concept", "pipeline_tools", "controls"]:
			_check(entry.has(key), "entry.json has key: " + key)
		_check(str(entry.get("slug", "")) == "Big Pickle", "entry.json slug matches agent slug")
		var duration := float(entry.get("duration_sec", 0.0))
		_check(is_equal_approx(duration, EXPECTED_DURATION), "entry.json duration is 72 s")
		_check(duration >= 45.0 and duration <= 90.0, "duration within the 45-90 s brief")
		var tools: Variant = entry.get("pipeline_tools", [])
		_check(tools is Array and (tools as Array).size() > 0, "pipeline_tools is a non-empty array")
		_check(str(entry.get("concept", "")).length() > 20, "concept is filled in")

	# 4. launcher discovery (read-only) ---------------------------------------
	var launcher_script: Script = load("res://scripts/launcher.gd") as Script
	if launcher_script:
		var found: Array = launcher_script.call("discover_entries")
		var listed := false
		for item in found:
			if str(item.get("scene_path", "")) == BASE + "main.tscn":
				listed = true
		_check(listed, "shared showcase launcher discovers this entry")

	# 5. audio stream ---------------------------------------------------------
	var stream: AudioStream = load(BASE + "assets/audio/neon_tide.wav") as AudioStream
	_check(stream != null, "soundtrack imports as an audio stream")
	if stream:
		_check(absf(stream.get_length() - EXPECTED_DURATION) < 0.05,
			"soundtrack length is 72 s (%.3f)" % stream.get_length())
		_check(stream is AudioStreamWAV, "soundtrack is an uncompressed WAV stream")

	# 6. timeline -------------------------------------------------------------
	var timeline_script: Script = load(BASE + "scripts/timeline.gd") as Script
	var tl: RefCounted = timeline_script.new()
	_check(bool(tl.call("load_file", BASE + "assets/audio/timeline.json")), "timeline loads")
	_check(is_equal_approx(float(tl.get("duration")), EXPECTED_DURATION), "timeline duration 72 s")
	_check(is_equal_approx(float(tl.get("bpm")), 110.0), "timeline bpm 110")
	_check(is_equal_approx(float(tl.get("fps")), 60.0), "timeline fps 60")
	_check(is_equal_approx(float(tl.get("act_length")), 18.0), "timeline act length 18 s")
	var acts: Array = tl.get("acts")
	_check(acts.size() == 4, "timeline defines four acts")
	if acts.size() == 4:
		_check(str(acts[0].get("name", "")) == "HORIZON" and str(acts[3].get("name", "")) == "AFTERGLOW",
			"act names are HORIZON .. AFTERGLOW")
		_check(is_equal_approx(float(acts[1].get("start", 0.0)), 18.0)
			and is_equal_approx(float(acts[3].get("end", 0.0)), 72.0), "act boundaries sit on the 18 s grid")
	for curve_name in ["rms", "low", "mid", "high"]:
		var curve: PackedFloat32Array = tl.get(curve_name)
		_check(curve.size() == 4320, "%s envelope has 4320 frames @60 fps (%d)" % [curve_name, curve.size()])
	var kicks: PackedFloat32Array = tl.get("kicks")
	var impacts: PackedFloat32Array = tl.get("impacts")
	_check(kicks.size() >= 40, "kick events present (%d)" % kicks.size())
	for boundary in [0.0, 18.0, 36.0, 54.0]:
		var has_boundary := false
		for value in impacts:
			if absf(value - boundary) < 0.01:
				has_boundary = true
		_check(has_boundary, "impact marker at %.1f s" % boundary)
	_check(int(tl.call("act_index", 0.0)) == 0 and int(tl.call("act_index", 18.0)) == 1
		and int(tl.call("act_index", 36.1)) == 2 and int(tl.call("act_index", 71.9)) == 3,
		"act_index maps times onto the four acts")
	_check(float(tl.call("rms_at", 45.0)) > 0.05, "act 3 has audible RMS energy (%.3f)" % float(tl.call("rms_at", 45.0)))
	_check(float(tl.call("low_at", 45.0)) > 0.05, "act 3 carries low-band energy (%.3f)" % float(tl.call("low_at", 45.0)))
	var first_kick := kicks[0] if kicks.size() > 0 else 0.0
	var early := float(tl.call("pulse", kicks, first_kick + 0.01, 7.5))
	var late := float(tl.call("pulse", kicks, first_kick + 0.50, 7.5))
	_check(early > late and early <= 1.0 and late > 0.0, "kick pulse decays over time")

	# 7. scene instantiation --------------------------------------------------
	var packed_scene: PackedScene = load(BASE + "main.tscn") as PackedScene
	_check(packed_scene != null, "main.tscn loads as PackedScene")
	if packed_scene:
		var demo: Node3D = packed_scene.instantiate() as Node3D
		_check(demo != null, "main.tscn root instantiates as Node3D")
		if demo:
			root.add_child(demo)
			await process_frame
			_check(int(demo.get("current_act")) == 0, "first act initializes")
			var spray_node: Node3D = demo.get("spray")
			_check(spray_node != null and spray_node is MultiMeshInstance3D
				and (spray_node as MultiMeshInstance3D).multimesh.instance_count == 500,
				"500 spray particles are instanced")
			var sea: MeshInstance3D = demo.get("sea_mesh")
			_check(sea != null and sea.material_override is ShaderMaterial, "sea uses the procedural shader")
			var sun: MeshInstance3D = demo.get("sun_mesh")
			_check(sun != null and sun.material_override is ShaderMaterial, "sun uses the procedural shader")
			var camera: Camera3D = demo.get("camera")
			_check(camera != null and camera.current, "camera is active")
			var hud_node: CanvasLayer = demo.get("hud")
			_check(hud_node != null, "HUD layer is present")
			var audio: AudioStreamPlayer = demo.get("_audio")
			_check(audio == null or not audio.playing, "no unexpected audio playback in headless mode")

			# act navigation
			for act_index in range(4):
				demo.call("jump_to_act", act_index)
				_check(int(demo.get("current_act")) == act_index
					and absf(float(demo.get("demo_time")) - float(act_index) * 18.0) < 0.001,
					"act %d can be selected" % (act_index + 1))

			# timeline-driven behavior
			demo.call("seek_to", 45.0)
			_check(int(demo.get("current_act")) == 2, "seek_to 45s lands in act 3")
			demo.call("seek_to", 0.0)
			_check(int(demo.get("current_act")) == 0, "seek_to 0s resets to act 1")

			demo.queue_free()
			await process_frame

	# report ------------------------------------------------------------------
	print("")
	print("[test_entry] %d checks, %d failures" % [_checks, _failures.size()])
	if _failures.is_empty():
		print("[test_entry] PASS")
		quit(0)
	else:
		for failure in _failures:
			print("  - " + failure)
		quit(1)
