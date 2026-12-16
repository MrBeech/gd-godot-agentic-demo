extends SceneTree

## Headless verification for entries/subq-savant-1-4 (PHONON BLOOM).
## Run: godot --headless --path <project> -s res://entries/subq-savant-1-4/test_entry.gd

const BASE := "res://entries/subq-savant-1-4/"
const SLUG := "subq-savant-1-4"

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("  ok   ", msg)
	else:
		failures += 1
		push_error("TEST FAILED: " + msg)


func _run() -> void:
	print("[test_entry] PHONON BLOOM // SubQ Savant 1.4 -- headless verification")

	# 1. required files
	for p in ["entry.json", "main.tscn", "test_entry.gd", "pipeline/compose_bloom.py",
			"assets/audio/bloom.wav", "assets/audio/timeline.json",
			"scripts/demo_director.gd", "scripts/timeline.gd", "scripts/bloom_organism.gd",
			"scripts/particle_halo.gd", "scripts/ground_grid.gd", "scripts/hud.gd"]:
		_check(FileAccess.file_exists(BASE + p), "file exists: " + p)

	# 2. shaders load and are non-empty
	for sh in ["sky", "post", "petal", "core", "halo", "ground"]:
		var shader: Shader = load(BASE + "shaders/" + sh + ".gdshader")
		_check(shader != null and shader.code.length() > 100, "shader loads: " + sh)

	# 3. entry.json schema
	var entry: Variant = JSON.parse_string(FileAccess.get_file_as_string(BASE + "entry.json"))
	_check(entry is Dictionary, "entry.json parses")
	if entry is Dictionary:
		for k in ["slug", "title", "agent", "duration_sec", "concept", "pipeline_tools", "controls"]:
			_check(entry.has(k), "entry.json has key " + k)
		_check(str(entry.get("slug", "")) == SLUG, "entry.json slug matches folder")
		var dur := float(entry.get("duration_sec", 0.0))
		_check(dur >= 45.0 and dur <= 90.0, "duration within 45-90 s (%.1f)" % dur)
		_check(entry.get("pipeline_tools", []) is Array and entry["pipeline_tools"].size() > 0, "pipeline_tools non-empty")

	# 4. launcher discovery (read-only use of the shared launcher)
	var launcher_script: Script = load("res://scripts/launcher.gd")
	if launcher_script:
		var found: Array = launcher_script.call("discover_entries")
		var listed := false
		for e in found:
			if str(e.get("scene_path", "")) == BASE + "main.tscn":
				listed = true
		_check(listed, "launcher discovers this entry")

	# 5. audio stream
	var stream: AudioStream = load(BASE + "assets/audio/bloom.wav")
	_check(stream != null, "music stream imports")
	if stream:
		_check(absf(stream.get_length() - 60.0) < 0.5, "music length ~60 s (%.2f)" % stream.get_length())

	# 6. timeline
	var TL: Script = load(BASE + "scripts/timeline.gd")
	var tl: RefCounted = TL.new()
	_check(tl.call("load_file", BASE + "assets/audio/timeline.json"), "timeline loads")
	_check(absf(float(tl.get("duration")) - 60.0) < 0.01, "timeline duration 60 s")
	_check(float(tl.get("bpm")) == 120.0, "timeline bpm 120")
	var rms: PackedFloat32Array = tl.get("rms")
	_check(rms.size() == 3600, "3600 envelope frames @60 fps (%d)" % rms.size())
	var kicks: PackedFloat32Array = tl.get("kicks")
	_check(kicks.size() >= 48, "kick events present (%d)" % kicks.size())
	var on_grid := true
	for k in kicks:
		if absf(fmod(k, 0.5)) > 0.002 and absf(fmod(k, 0.5) - 0.5) > 0.002:
			on_grid = false
	_check(on_grid, "all kicks sit on the 120 BPM beat grid")
	_check(float(tl.call("pulse", kicks, 32.0, 4.5)) > 0.99, "kick pulse peaks on the drop")
	_check(float(tl.call("env_at", rms, 30.0)) > float(tl.call("env_at", rms, 1.0)), "act II louder than intro")
	_check(int(tl.call("bar_at", 20.0)) == 10, "bar counter (t=20 s -> bar 10)")
	_check(int(tl.call("section_index", 40.0)) == 2, "section index at 40 s is act III")

	# 7. scene instantiation
	var packed: PackedScene = load(BASE + "main.tscn")
	_check(packed != null, "main.tscn loads")
	if packed == null:
		_finish()
		return
	var director: Node = packed.instantiate()
	_check(director is Node3D, "root node is Node3D")
	root.add_child(director)
	await process_frame
	await process_frame

	var organism: MeshInstance3D = director.get_node_or_null("Organism")
	_check(organism != null and organism.mesh != null, "Organism mesh built")
	if organism and organism.mesh:
		var arrays: Array = organism.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		_check(verts.size() > 10000, "petal shell vertex count (%d)" % verts.size())
		_check(organism.get_node_or_null("Core") != null, "plasma core present")
		_check(organism.get_node_or_null("InnerPetals") != null, "inner petal shell present")
	var halo: MultiMeshInstance3D = director.get_node_or_null("Halo")
	_check(halo != null and halo.multimesh != null and halo.multimesh.instance_count == 8192, "Halo 8192 instances")
	_check(halo != null and halo.multimesh != null and halo.multimesh.use_custom_data, "Halo uses per-instance custom data")
	var cam: Camera3D = director.get_node_or_null("Camera")
	_check(cam != null and cam.current, "Camera active")
	var music: AudioStreamPlayer = director.get_node_or_null("Music")
	_check(music != null and music.stream != null, "Music player has stream")
	_check(director.get_node_or_null("WorldEnv") != null and director.get_node_or_null("PostFX/Post") != null and director.get_node_or_null("HUD") != null, "WorldEnv / PostFX / HUD present")
	var ground: MeshInstance3D = director.get_node_or_null("Ground")
	_check(ground != null and ground.mesh != null, "Ground plane present")

	# 8. deterministic seek + act jumps
	director.call("seek", 20.0)
	var pose_a := cam.transform
	var state_a: Dictionary = director.call("compute_state", 20.0)
	director.call("seek", 5.0)
	director.call("seek", 20.0)
	var pose_b := cam.transform
	var state_b: Dictionary = director.call("compute_state", 20.0)
	_check(pose_a.is_equal_approx(pose_b), "camera pose is a pure function of time")
	_check(state_a["bloom"] == state_b["bloom"] and state_a["color_a"] == state_b["color_a"], "state is deterministic")

	director.call("jump_to_act", 2)
	var t: float = director.get("demo_time")
	_check(t >= 32.0 and t < 48.0, "act jump lands in act III (%.2f)" % t)
	_check(int(director.call("get_act_index")) == 2, "act index reports III")

	# 9. dramaturgy + shader wiring
	var b1 := float((director.call("compute_state", 4.0) as Dictionary)["bloom"])
	var b3 := float((director.call("compute_state", 40.0) as Dictionary)["bloom"])
	var b4 := float((director.call("compute_state", 58.0) as Dictionary)["bloom"])
	_check(b3 > b1 and b3 > b4, "bloom opens in act III and closes in act IV")
	var petal_mat := organism.material_override as ShaderMaterial
	_check(petal_mat != null and petal_mat.get_shader_parameter("bloom") != null, "petal shader receives bloom uniform")
	var post_mat := (director.get_node("PostFX/Post") as ColorRect).material as ShaderMaterial
	_check(post_mat != null and post_mat.get_shader_parameter("fade") != null, "post shader receives fade uniform")

	director.queue_free()
	await process_frame
	_finish()


func _finish() -> void:
	if failures == 0:
		print("[test_entry] all checks passed")
	else:
		print("[test_entry] %d check(s) FAILED" % failures)
	quit(0 if failures == 0 else 1)
