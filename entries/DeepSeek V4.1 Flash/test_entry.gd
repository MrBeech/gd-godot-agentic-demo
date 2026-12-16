extends SceneTree

## Headless verification for entries/DeepSeek V4.1 Flash (HANAMI // NOCTURNE).
## Run:
##   godot --headless --path <project> -s "res://entries/DeepSeek V4.1 Flash/test_entry.gd"

const BASE := "res://entries/DeepSeek V4.1 Flash/"
const EXPECTED_DURATION := 75.0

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
	print("[test_entry] HANAMI // NOCTURNE // DeepSeek V4.1 Flash -- headless verification")

	# 1. required files -------------------------------------------------------
	for path in [
			"entry.json", "main.tscn", "test_entry.gd",
			"pipeline/compose_hanami.py",
			"assets/audio/hanami_score.wav", "assets/audio/timeline.json",
			"scripts/demo_director.gd", "scripts/timeline.gd", "scripts/world_builder.gd",
			"scripts/petal_field.gd", "scripts/hud.gd",
			"shaders/night_sky.gdshader", "shaders/water.gdshader", "shaders/petal.gdshader",
			"shaders/mote.gdshader", "shaders/floating_lantern.gdshader", "shaders/post_hanami.gdshader"]:
		_check(FileAccess.file_exists(BASE + path), "file exists: " + path)

	# 2. shaders load ---------------------------------------------------------
	for shader_name in ["night_sky", "water", "petal", "mote", "floating_lantern", "post_hanami"]:
		var shader: Shader = load(BASE + "shaders/" + shader_name + ".gdshader") as Shader
		_check(shader != null and shader.code.length() > 100, "shader loads: " + shader_name)

	# 3. entry.json schema ----------------------------------------------------
	var entry: Variant = JSON.parse_string(FileAccess.get_file_as_string(BASE + "entry.json"))
	_check(entry is Dictionary, "entry.json parses as an object")
	if entry is Dictionary:
		for key in ["slug", "title", "agent", "duration_sec", "concept", "pipeline_tools", "controls"]:
			_check(entry.has(key), "entry.json has key: " + key)
		_check(str(entry.get("slug", "")) == "DeepSeek V4.1 Flash", "entry.json slug matches agent slug")
		var duration := float(entry.get("duration_sec", 0.0))
		_check(is_equal_approx(duration, EXPECTED_DURATION), "entry.json duration is 75 s")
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
	var stream: AudioStream = load(BASE + "assets/audio/hanami_score.wav") as AudioStream
	_check(stream != null, "soundtrack imports as an audio stream")
	if stream:
		_check(absf(stream.get_length() - EXPECTED_DURATION) < 0.05,
			"soundtrack length is 75 s (%.3f)" % stream.get_length())
		_check(stream is AudioStreamWAV, "soundtrack is an uncompressed WAV stream")

	# 6. timeline -------------------------------------------------------------
	var timeline_script: Script = load(BASE + "scripts/timeline.gd") as Script
	var tl: RefCounted = timeline_script.new()
	_check(bool(tl.call("load_file", BASE + "assets/audio/timeline.json")), "timeline loads")
	_check(is_equal_approx(float(tl.get("duration")), EXPECTED_DURATION), "timeline duration 75 s")
	_check(is_equal_approx(float(tl.get("bpm")), 96.0), "timeline bpm 96")
	_check(is_equal_approx(float(tl.get("fps")), 60.0), "timeline fps 60")
	_check(is_equal_approx(float(tl.get("act_length")), 18.75), "timeline act length 18.75 s")
	var acts: Array = tl.get("acts")
	_check(acts.size() == 4, "timeline defines four acts")
	if acts.size() == 4:
		_check(str(acts[0].get("name", "")) == "MOONRISE" and str(acts[3].get("name", "")) == "REQUIEM",
			"act names are MOONRISE .. REQUIEM")
		_check(is_equal_approx(float(acts[1].get("start", 0.0)), 18.75)
			and is_equal_approx(float(acts[3].get("end", 0.0)), 75.0), "act boundaries sit on the 18.75 s grid")
	for curve_name in ["rms", "low", "mid", "high"]:
		var curve: PackedFloat32Array = tl.get(curve_name)
		_check(curve.size() == 4500, "%s envelope has 4500 frames @60 fps (%d)" % [curve_name, curve.size()])
	var kicks: PackedFloat32Array = tl.get("kicks")
	var plucks: PackedFloat32Array = tl.get("plucks")
	var impacts: PackedFloat32Array = tl.get("impacts")
	_check(kicks.size() >= 80, "kick events present (%d)" % kicks.size())
	_check(plucks.size() >= 150, "koto pluck events present (%d)" % plucks.size())
	for boundary in [0.0, 18.75, 37.5, 56.25]:
		var has_boundary := false
		for value in impacts:
			if absf(value - boundary) < 0.01:
				has_boundary = true
		_check(has_boundary, "impact marker at %.2f s" % boundary)
	_check(int(tl.call("act_index", 0.0)) == 0 and int(tl.call("act_index", 18.75)) == 1
		and int(tl.call("act_index", 37.6)) == 2 and int(tl.call("act_index", 74.9)) == 3,
		"act_index maps times onto the four acts")
	_check(float(tl.call("rms_at", 45.0)) > 0.25, "act 3 sits at a high RMS level (%.3f)" % float(tl.call("rms_at", 45.0)))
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
			var petals: Node3D = demo.get("petals")
			var motes: Node3D = demo.get("motes")
			_check(petals != null and petals is MultiMeshInstance3D
				and (petals as MultiMeshInstance3D).multimesh.instance_count == 3050,
				"3,050 sakura petals are instanced")
			_check(motes != null and motes is MultiMeshInstance3D
				and (motes as MultiMeshInstance3D).multimesh.instance_count == 900,
				"900 glow motes are instanced")
			_check(demo.get("torii_gate") != null, "torii gate is built")
			_check(demo.get("blossom_tree") != null, "blossom tree is built")
			var water: MeshInstance3D = demo.get("water_mesh")
			_check(water != null and water.material_override is ShaderMaterial,
				"water plane uses the procedural water shader")
			var camera: Camera3D = demo.get("camera")
			_check(camera != null and camera.current, "nocturne camera is active")
			var hud: CanvasLayer = demo.get("hud")
			_check(hud != null, "HUD layer is present")
			var audio: AudioStreamPlayer = demo.get("_audio")
			_check(audio == null or not audio.playing, "no unexpected audio playback in headless mode")

			# act navigation
			for act_index in range(4):
				demo.call("jump_to_act", act_index)
				_check(int(demo.get("current_act")) == act_index
					and absf(float(demo.get("demo_time")) - float(act_index) * 18.75) < 0.001,
					"act %d can be selected" % (act_index + 1))

			# choreography responds to the timeline
			demo.call("seek_to", 45.0)
			_check(float(demo.get("_storm")) > 0.95, "petal storm peaks in act 3 (%.3f)" % float(demo.get("_storm")))
			var petal_mat: ShaderMaterial = demo.get("_petal_mat")
			var visible_amount := float(petal_mat.get_shader_parameter("u_visible"))
			_check(visible_amount > 0.99, "all petals are visible in act 3 (%.3f)" % visible_amount)
			_check(absf(float(petal_mat.get_shader_parameter("u_time")) - 45.0) < 0.001,
				"shader time tracks demo time exactly")

			demo.call("seek_to", 3.0)
			var post_mat: ShaderMaterial = demo.get("_post_mat")
			_check(float(post_mat.get_shader_parameter("u_fade")) > 0.99, "picture is fully faded in after the intro")
			_check(float(demo.get("_storm")) < 0.01, "no storm during the moonrise")

			demo.call("seek_to", 75.0)
			_check(bool(demo.get("ended")), "demo flags ended at 75 s")
			_check(float(post_mat.get_shader_parameter("u_fade")) < 0.001, "picture is black at the end")

			# sweep the whole timeline: choreography must stay finite
			var sweep_ok := true
			for step in range(0, 31):
				demo.call("seek_to", float(step) * 2.5)
				var cam_pos: Vector3 = camera.position
				if not (is_finite(cam_pos.x) and is_finite(cam_pos.y) and is_finite(cam_pos.z)):
					sweep_ok = false
				if not is_finite(float(demo.get("_storm"))) or not is_finite(float(demo.get("_calm"))):
					sweep_ok = false
			_check(sweep_ok, "camera and choreography stay finite across the whole timeline")

			# pause / resume
			demo.call("seek_to", 30.0)
			demo.call("toggle_pause")
			_check(bool(demo.get("paused")) and (audio == null or audio.stream_paused),
				"pause stops score and choreography")
			demo.call("toggle_pause")
			_check(not bool(demo.get("paused")) and (audio == null or not audio.stream_paused),
				"resume restores the score")

			# free camera toggle
			demo.call("toggle_free_cam")
			_check(bool(demo.get("free_cam")), "free camera can be enabled")
			demo.call("toggle_free_cam")
			_check(not bool(demo.get("free_cam")), "free camera can be disabled")

			# restart
			demo.call("restart_demo")
			_check(is_equal_approx(float(demo.get("demo_time")), 0.0) and int(demo.get("current_act")) == 0
				and not bool(demo.get("ended")), "restart returns to the moonrise")

			demo.queue_free()
			await process_frame

	# summary -----------------------------------------------------------------
	if _failures.is_empty():
		print("=== ALL TESTS PASSED (%d checks) ===" % _checks)
		call_deferred("_finish", 0)
	else:
		push_error("=== TEST SUITE FAILED: %d of %d check(s) failed ===" % [_failures.size(), _checks])
		call_deferred("_finish", 1)


func _finish(exit_code: int) -> void:
	quit(exit_code)
