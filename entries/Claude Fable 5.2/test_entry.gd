extends SceneTree
## Headless test-suite for TESSERACT TIDE (entries/Claude Fable 5.2).
##   godot --headless --path <project> -s "res://entries/Claude Fable 5.2/test_entry.gd"
## Exit code 0 = all checks passed, 1 = at least one failure.

const BASE := "res://entries/Claude Fable 5.2/"
const SLUG := "Claude Fable 5.2"

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_run()


func check(cond: bool, what: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(what)
		print("  FAIL  ", what)


func _finite(v: Variant) -> bool:
	match typeof(v):
		TYPE_FLOAT:
			return is_finite(v)
		TYPE_VECTOR3:
			return (v as Vector3).is_finite()
		_:
			return true


func _run() -> void:
	print("== TESSERACT TIDE test-suite ==")
	_test_files_and_metadata()
	var tl := _test_timeline()
	_test_resources()
	await _test_scene(tl)

	print("== %d checks, %d failed ==" % [_checks, _failures.size()])
	if _failures.is_empty():
		print("ALL TESTS PASSED")
		quit(0)
	else:
		for f in _failures:
			print(" - ", f)
		quit(1)


# ---------------------------------------------------------------- files / entry.json
func _test_files_and_metadata() -> void:
	print("[1] files & entry.json")
	for f in ["entry.json", "main.tscn", "test_entry.gd", "scripts/demo.gd", "pipeline/make_audio.py",
			"assets/music.ogg", "assets/timeline.json", "shaders/common.gdshaderinc",
			"shaders/sky.gdshader", "shaders/lattice.gdshader", "shaders/swarm.gdshader",
			"shaders/ocean.gdshader", "shaders/post.gdshader"]:
		check(FileAccess.file_exists(BASE + f), "file exists: " + f)

	var entry: Variant = JSON.parse_string(FileAccess.get_file_as_string(BASE + "entry.json"))
	check(typeof(entry) == TYPE_DICTIONARY, "entry.json parses to a dictionary")
	if typeof(entry) != TYPE_DICTIONARY:
		return
	for key in ["slug", "title", "agent", "duration_sec", "concept", "pipeline_tools", "controls"]:
		check(entry.has(key), "entry.json has key '%s'" % key)
	check(entry.get("slug", "") == SLUG, "entry.json slug matches folder")
	check(BASE.trim_suffix("/").get_file() == SLUG, "folder name equals slug")
	var dur := float(entry.get("duration_sec", 0.0))
	check(dur >= 45.0 and dur <= 90.0, "duration within 45..90 s (is %.1f)" % dur)
	check(typeof(entry.get("pipeline_tools")) == TYPE_ARRAY and entry["pipeline_tools"].size() > 0,
			"pipeline_tools is a non-empty array")
	check(str(entry.get("title", "")).length() > 0 and str(entry.get("concept", "")).length() > 20,
			"title/concept filled in")

	# isolation: every res:// path used by this entry stays inside its own folder
	for f in ["main.tscn", "scripts/demo.gd"]:
		var src := FileAccess.get_file_as_string(BASE + f)
		var pos := src.find("res://")
		var ok := true
		while pos != -1:
			if not src.substr(pos).begins_with(BASE):
				ok = false
			pos = src.find("res://", pos + 6)
		check(ok, "all res:// paths in %s are inside entries/%s/" % [f, SLUG])
	var demo_src := FileAccess.get_file_as_string(BASE + "scripts/demo.gd")
	check(demo_src.find("KEY_ESCAPE") == -1 and demo_src.find("ui_cancel") == -1,
			"[ESC] is left to the launcher")


# ---------------------------------------------------------------- timeline.json
func _test_timeline() -> Dictionary:
	print("[2] timeline.json")
	var tl: Variant = JSON.parse_string(FileAccess.get_file_as_string(BASE + "assets/timeline.json"))
	check(typeof(tl) == TYPE_DICTIONARY, "timeline.json parses")
	if typeof(tl) != TYPE_DICTIONARY:
		return {}
	check(is_equal_approx(float(tl.get("bpm", 0)), 120.0), "bpm == 120")
	check(is_equal_approx(float(tl.get("duration", 0)), 84.0), "timeline duration == 84 s")
	var ev: Dictionary = tl.get("events", {})
	for name in ["kick", "snare", "hat", "impact"]:
		var arr: Array = ev.get(name, [])
		check(arr.size() > 4, "events.%s populated (%d)" % [name, arr.size()])
		var sorted := true
		for i in range(1, arr.size()):
			if float(arr[i]) < float(arr[i - 1]):
				sorted = false
		check(sorted, "events.%s sorted" % name)
		if arr.size() > 0:
			check(float(arr[0]) >= 0.0 and float(arr[-1]) < 84.0, "events.%s within track" % name)
	var kicks: Array = ev.get("kick", [])
	if kicks.size() > 1:
		# four-on-the-floor: kicks sit on the 0.5 s beat grid (fills may add 16ths)
		var on_grid := 0
		for k in kicks:
			if absf(fposmod(float(k) + 0.001, 0.5)) < 0.01:
				on_grid += 1
		check(on_grid >= kicks.size() - 6, "kicks on the beat grid (%d/%d)" % [on_grid, kicks.size()])
	var env: Dictionary = tl.get("env", {})
	var fps := float(tl.get("env_fps", 0))
	for band in ["low", "mid", "high"]:
		var arr: Array = env.get(band, [])
		check(arr.size() == int(84.0 * fps), "env.%s has duration*fps samples" % band)
		var lo := 1e9
		var hi := -1e9
		for v in arr:
			lo = minf(lo, float(v))
			hi = maxf(hi, float(v))
		check(lo >= 0.0 and hi <= 1.0 and hi > 0.5, "env.%s normalised 0..1" % band)
	check((tl.get("acts", []) as Array).size() == 5, "five acts declared")
	return tl


# ---------------------------------------------------------------- resources
func _test_resources() -> void:
	print("[3] resources")
	for s in ["sky", "lattice", "swarm", "ocean", "post"]:
		var sh := load(BASE + "shaders/%s.gdshader" % s) as Shader
		check(sh != null and sh.code.length() > 100, "shader loads: %s" % s)
	var sky := load(BASE + "shaders/sky.gdshader") as Shader
	check(sky != null and sky.get_mode() == Shader.MODE_SKY, "sky shader is a sky shader")
	var post := load(BASE + "shaders/post.gdshader") as Shader
	check(post != null and post.get_mode() == Shader.MODE_CANVAS_ITEM, "post shader is a canvas_item shader")
	var music := load(BASE + "assets/music.ogg") as AudioStream
	check(music != null, "music.ogg imports as AudioStream")
	if music != null:
		check(absf(music.get_length() - 84.0) < 0.5, "music length ~84 s (is %.2f)" % music.get_length())
	var packed := load(BASE + "main.tscn") as PackedScene
	check(packed != null and packed.can_instantiate(), "main.tscn loads")


# ---------------------------------------------------------------- scene + logic
func _test_scene(tl: Dictionary) -> void:
	print("[4] scene & director logic")
	var packed := load(BASE + "main.tscn") as PackedScene
	if packed == null:
		return
	var demo: Node = packed.instantiate()
	check(demo is Node3D, "root node is Node3D")
	root.add_child(demo)
	await process_frame
	await process_frame

	for n in ["WorldEnvironment", "Camera", "Lattice", "Swarm", "Ocean", "Music", "Post/PostRect", "HUD", "Titles"]:
		check(demo.get_node_or_null(n) != null, "node exists: " + n)
	var swarm := demo.get_node_or_null("Swarm") as MultiMeshInstance3D
	check(swarm != null and swarm.multimesh.instance_count == 32768, "swarm has 32768 instances")
	var mats: Array = demo.get_materials()
	check(mats.size() == 5, "five shader materials")
	for m in mats:
		check(m is ShaderMaterial and m.shader != null, "material has a shader")
	var music := demo.get_node_or_null("Music") as AudioStreamPlayer
	check(music != null and music.stream != null, "music player has a stream")
	check(float(demo.DURATION) == 84.0, "DURATION constant matches entry.json")
	check((demo.timeline as Dictionary).size() > 0, "director loaded the timeline")

	# act boundaries
	var expect := {0.0: 0, 4.0: 0, 7.99: 0, 8.0: 1, 20.0: 1, 28.0: 2, 40.0: 2, 51.9: 2, 52.0: 3, 70.0: 3, 76.0: 4, 83.9: 4}
	for t in expect:
		check(demo.act_at(t) == expect[t], "act_at(%.2f) == %d" % [t, expect[t]])

	# visibility + choreography per act
	demo.set_time(12.0)
	var st: Dictionary = demo.get_state()
	check(st["lattice_visible"] and not st["swarm_visible"] and not st["ocean_visible"], "act I shows only the lattice")
	demo.set_time(42.5)
	st = demo.get_state()
	check(not st["lattice_visible"] and st["swarm_visible"] and not st["ocean_visible"], "act II shows the swarm")
	check(st["shape_b"] == demo.Shape.TESSERACT and is_equal_approx(st["morph"], 1.0), "tesseract fully formed at 42.5 s")
	demo.set_time(40.5)
	st = demo.get_state()
	check(st["shape_a"] == demo.Shape.SPHERE and st["morph"] > 0.0 and st["morph"] < 1.0, "sphere -> tesseract morph in flight at 40.5 s")
	demo.set_time(60.0)
	st = demo.get_state()
	check(st["swarm_visible"] and st["ocean_visible"] and st["shape_b"] == demo.Shape.RING, "act III: ocean + portal ring")
	check(st["sun"] > 0.9 and st["day"] > 0.2, "sun has risen by 60 s")
	demo.set_time(30.0)
	check(demo.get_state()["sun"] == 0.0 and demo.get_state()["day"] == 0.0, "no sun in deep space")

	# audio sync data: kick envelope peaks exactly on kicks and decays in between
	var kicks: Array = (tl.get("events", {}) as Dictionary).get("kick", [])
	if kicks.size() > 10:
		var k := float(kicks[10])
		demo.set_time(k + 0.002)
		var on: float = demo.get_state()["kick"]
		demo.set_time(k + 0.3)
		var off: float = demo.get_state()["kick"]
		check(on > 0.95 and off < 0.3 and off > 0.0, "kick envelope peaks on the beat (%.2f -> %.2f)" % [on, off])
	demo.set_time(2.0)
	check(demo.get_state()["kick"] < 0.01, "no kick during the intro")
	demo.set_time(0.0)
	check(demo.get_state()["fade"] == 0.0, "starts from black")
	demo.set_time(84.0)
	check(demo.get_state()["fade"] == 0.0, "ends in black")

	# camera rides the tunnel centre line of the SDF (mirrors tpath() in the shader)
	for t in [8.5, 13.0, 19.0, 27.5]:
		demo.set_time(t)
		var p: Vector3 = demo.get_state()["camera_position"]
		var c: Vector2 = demo.tunnel_path(p.z)
		check(Vector2(p.x, p.y).distance_to(c) < 0.001, "camera on tunnel axis at %.1f s" % t)

	# determinism + numeric sanity over the whole run
	demo.set_time(33.3)
	var a: Dictionary = demo.get_state().duplicate(true)
	demo.set_time(70.0)
	demo.set_time(33.3)
	check(a == demo.get_state(), "state is a pure function of time")
	var all_finite := true
	var above_water := true
	var prev_act := 0
	var monotonic := true
	var t := 0.0
	while t <= 84.0:
		demo.set_time(t)
		st = demo.get_state()
		for key in st:
			if not _finite(st[key]):
				all_finite = false
		for key in ["kick", "snare", "low", "mid", "high", "morph", "fade", "day", "sun"]:
			if st[key] < 0.0 or st[key] > 1.0001:
				all_finite = false
		if st["ocean_visible"] and (st["camera_position"] as Vector3).y < 2.6:
			above_water = false
		if st["act"] < prev_act:
			monotonic = false
		prev_act = st["act"]
		var cam := demo.get_node("Camera") as Camera3D
		if not cam.global_transform.is_finite() or cam.fov < 30.0 or cam.fov > 110.0:
			all_finite = false
		t += 0.125
	check(all_finite, "all state values finite and in range for t = 0..84 s")
	check(above_water, "camera never dips into the ocean")
	check(monotonic, "acts advance monotonically")

	# controls API
	demo.seek(28.0)
	check(is_equal_approx(demo.time, 28.0) and demo.get_state()["act"] == 2, "seek(28) jumps to act II")
	demo.set_paused(true)
	var before: float = demo.time
	for i in 5:
		await process_frame
	check(is_equal_approx(demo.time, before), "pause freezes the clock")
	demo.set_paused(false)
	for i in 5:
		await process_frame
	check(demo.time > before, "clock advances when running")
	demo.set_free_cam(true)
	var cam3 := demo.get_node("Camera") as Camera3D
	var held := cam3.global_position
	for i in 3:
		await process_frame
	check(cam3.global_position.is_equal_approx(held), "free-cam detaches the camera from the director")
	demo.set_free_cam(false)
	await process_frame
	check(not cam3.global_position.is_equal_approx(held), "director takes the camera back")
	demo.set_free_cam(false)
	var key := InputEventKey.new()
	key.keycode = KEY_H
	key.pressed = true
	var hud_before: bool = demo.hud_visible
	demo._unhandled_input(key)
	check(demo.hud_visible != hud_before, "[H] toggles the HUD")
	key.keycode = KEY_3
	demo._unhandled_input(key)
	check(demo.get_state()["act"] == 3, "[3] jumps to act III")
	demo.seek(83.95)
	for i in 12:
		await process_frame
	check(demo.time < 10.0, "demo loops back to the start after the end")

	demo.queue_free()
	await process_frame
