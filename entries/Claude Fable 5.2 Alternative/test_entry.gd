extends SceneTree
## Headless test suite for MOTE.
##   godot --headless --path <project> -s "res://entries/Claude Fable 5.2 Alternative/test_entry.gd"
## Exit code 0 = all checks passed.

const BASE := "res://entries/Claude Fable 5.2 Alternative/"
const Timeline := preload("res://entries/Claude Fable 5.2 Alternative/scripts/timeline.gd")
const Score := preload("res://entries/Claude Fable 5.2 Alternative/scripts/score.gd")
const Swarm := preload("res://entries/Claude Fable 5.2 Alternative/scripts/swarm.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run()


func check(cond: bool, what: String) -> void:
	if cond:
		_passed += 1
		print("  [ OK ] ", what)
	else:
		_failed += 1
		print("  [FAIL] ", what)
		push_error("MOTE test failed: " + what)


func _finite3(v: Vector3) -> bool:
	return is_finite(v.x) and is_finite(v.y) and is_finite(v.z)


func _run() -> void:
	print("\n== MOTE // Claude Fable 5.2 // headless test suite ==")
	_test_files()
	_test_entry_json()
	var score := _test_score()
	_test_timeline(score)
	_test_resources()
	await _test_scene()
	print("\n== %d passed, %d failed ==" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _test_files() -> void:
	print("\n-- files")
	for f in ["entry.json", "main.tscn", "test_entry.gd", "assets/mote.ogg", "assets/score.json",
			"assets/text_points.json", "scripts/mote_demo.gd", "scripts/timeline.gd", "scripts/score.gd",
			"scripts/swarm.gd", "scripts/hud.gd", "shaders/swarm.gdshader", "shaders/backdrop.gdshader",
			"shaders/post.gdshader", "pipeline/compose.py", "pipeline/make_text_points.py"]:
		check(FileAccess.file_exists(BASE + f), "exists: " + f)


func _test_entry_json() -> void:
	print("\n-- entry.json")
	var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(BASE + "entry.json"))
	check(typeof(meta) == TYPE_DICTIONARY, "entry.json parses to a dictionary")
	if typeof(meta) != TYPE_DICTIONARY:
		return
	for key in ["slug", "title", "agent", "duration_sec", "concept", "pipeline_tools", "controls"]:
		check(meta.has(key), "entry.json has '%s'" % key)
	check(str(meta.get("slug", "")) == "Claude Fable 5.2 Alternative", "slug matches the folder name")
	check(BASE.ends_with(str(meta.get("slug", "?")) + "/"), "slug matches the resource base path")
	var dur := float(meta.get("duration_sec", 0.0))
	check(dur >= 45.0 and dur <= 90.0, "duration within the 45-90 s brief (%.1f s)" % dur)
	check(is_equal_approx(dur, Timeline.DURATION), "duration_sec equals the timeline duration")
	check(meta.get("pipeline_tools", []).size() >= 5, "pipeline tools documented")


func _test_score() -> RefCounted:
	print("\n-- score (synthesised events)")
	var score: RefCounted = Score.new()
	check(score.load_file(BASE + "assets/score.json"), "score.json loads")
	check(is_equal_approx(score.bpm, 120.0), "tempo is 120 BPM")
	check(score.duration >= Timeline.DURATION - 0.01, "score covers the whole timeline")
	check(score.kick_t.size() > 80 and score.snare_t.size() > 40 and score.hat_t.size() > 150, "drum events present (%d kicks, %d snares, %d hats)" % [score.kick_t.size(), score.snare_t.size(), score.hat_t.size()])
	check(score.note_t.size() > 80, "melodic events present (%d notes)" % score.note_t.size())
	var sorted_ok := true
	for arr: PackedFloat32Array in [score.kick_t, score.snare_t, score.hat_t, score.note_t, score.impact_t]:
		for i in range(1, arr.size()):
			if arr[i] < arr[i - 1]:
				sorted_ok = false
	check(sorted_ok, "all event streams are sorted in time")
	var grid_ok := true
	for k in score.kick_t:
		var steps: float = k / 0.0625
		if absf(steps - roundf(steps)) > 0.02:
			grid_ok = false
	check(grid_ok, "every kick sits on the 32nd-note grid")
	check(Score.pulse(score.kick_t, score.kick_g, 32.001, 7.0) > 0.8, "kick pulse is hot right on the drop (t=32)")
	check(Score.pulse(score.kick_t, score.kick_g, 2.0, 7.0) == 0.0, "no kick pulse before the first kick")
	check(Score.age(score.impact_t, 32.5) < 0.6 and Score.age(score.impact_t, 10.0) > 50.0, "impact ages are evaluated statelessly")
	check(score.bar_beat(0.0) == Vector2i(1, 1) and score.bar_beat(32.6) == Vector2i(17, 2), "bar/beat arithmetic")
	var env_ok := true
	for band in ["low", "mid", "high", "rms"]:
		if not score.env.has(band) or score.env[band].size() < int(Timeline.DURATION * 59.0):
			env_ok = false
	check(env_ok, "60 fps envelopes for low/mid/high/rms")
	check(score.envelope("rms", 60.0) > score.envelope("rms", 2.0), "the finale is louder than the opening")
	var notes: Array[Vector4] = score.recent_notes(34.0)
	check(notes.size() == 4 and notes[0].x >= 0.0 and notes[0].x < 1.0, "recent_notes() returns the latest four notes")
	return score


func _test_timeline(score: RefCounted) -> void:
	print("\n-- timeline (pure functions of time)")
	var cue_ok := true
	for i in range(1, Timeline.CUES.size()):
		var prev: Dictionary = Timeline.CUES[i - 1]
		var cur: Dictionary = Timeline.CUES[i]
		if float(cur["t"]) < float(prev["t"]) + float(prev["dur"]) - 0.001:
			cue_ok = false
	check(cue_ok, "morph cues never overlap")
	check(Timeline.ACTS.size() == 7, "seven acts")
	var sec_ok: bool = score.sections.size() == Timeline.ACTS.size()
	if sec_ok:
		for i in Timeline.ACTS.size():
			# musical sections and visual acts share their names; BLOOM..OUTRO share their times
			if str(score.sections[i]["name"]) != str(Timeline.ACTS[i]["name"]):
				sec_ok = false
	check(sec_ok, "visual acts mirror the musical sections")

	var state_ok := true
	var cam_ok := true
	var pal_ok := true
	var steps := int(Timeline.DURATION * 30.0)
	var prev_pos := Vector3.ZERO
	var max_step := 0.0
	var cuts := 0
	var prev_shift := 0.0
	var shift_ok := true
	for i in steps + 1:
		var t := float(i) / 30.0
		var st: Dictionary = Timeline.swarm_state(t, 0.02)
		if float(st["morph"]) < 0.0 or float(st["morph"]) > 1.0 or int(st["shape_a"]) < 0 or int(st["shape_b"]) > 9 or float(st["exposure"]) <= 0.0:
			state_ok = false
		var cam: Dictionary = Timeline.camera(t)
		var pos: Vector3 = cam["pos"]
		if not _finite3(pos) or not _finite3(cam["target"]) or float(cam["fov"]) < 20.0 or float(cam["fov"]) > 90.0 or pos.distance_to(cam["target"]) < 0.4:
			cam_ok = false
		if i > 0:
			var d := pos.distance_to(prev_pos)
			if d > 1.5:
				cuts += 1
			else:
				max_step = maxf(max_step, d)
		prev_pos = pos
		for c: Vector3 in Timeline.palette(t):
			if not _finite3(c) or c.x < 0.0 or c.y < 0.0 or c.z < 0.0:
				pal_ok = false
		var z: float = Timeline.dust_shift(t).z
		if z < prev_shift or z - prev_shift > 0.6:
			shift_ok = false
		prev_shift = z
	check(state_ok, "swarm state valid at every 30 fps sample")
	check(cam_ok, "camera finite and sane at every sample")
	check(cuts == Timeline.CAMERA.size() - 1, "exactly %d hard cuts (found %d)" % [Timeline.CAMERA.size() - 1, cuts])
	check(max_step < 0.5, "camera glides between cuts (max step %.3f units/frame)" % max_step)
	check(pal_ok, "palettes finite and non-negative")
	check(shift_ok, "dust wind integral is monotonic and continuous")
	var a: Dictionary = Timeline.swarm_state(33.3, 0.02)
	var b: Dictionary = Timeline.swarm_state(33.3, 0.02)
	check(a == b and Timeline.camera(61.7)["pos"] == Timeline.camera(61.7)["pos"], "evaluation is deterministic (same t, same answer)")
	check(int(Timeline.swarm_state(12.9, 0.02)["shape_b"]) == Timeline.Shape.GALAXY, "t=12.9 is the galaxy")
	check(int(Timeline.swarm_state(60.0, 0.02)["shape_b"]) == Timeline.Shape.BIRD, "t=60 is the bird")
	check(int(Timeline.swarm_state(76.0, 0.02)["shape_b"]) == Timeline.Shape.TEXT, "t=76 is the title")
	check(Timeline.fade(0.0) == 0.0 and Timeline.fade(40.0) == 1.0 and Timeline.fade(83.5) == 0.0, "fade in / out")
	check(str(Timeline.caption(4.0)["text"]) != "" and str(Timeline.caption(7.5)["text"]) == "", "captions switch on and off")
	var cap_ok := true
	for i in range(1, Timeline.CAPTIONS.size()):
		if float(Timeline.CAPTIONS[i][0]) < float(Timeline.CAPTIONS[i - 1][1]):
			cap_ok = false
	check(cap_ok, "captions never overlap")
	# the wing beat: power stroke (phase == PI mod TAU) exactly on beats 1 and 3
	var flap: float = Timeline.params(58.0)["p_flap"]
	check(absf(fposmod(flap, TAU) - PI) < 1e-3, "wing down-stroke is centred on the kick")


func _test_resources() -> void:
	print("\n-- resources")
	for sh in ["swarm", "backdrop", "post"]:
		var shader: Shader = load(BASE + "shaders/%s.gdshader" % sh)
		check(shader != null and shader.code.length() > 200, "shader loads: %s" % sh)
	var swarm_code: String = (load(BASE + "shaders/swarm.gdshader") as Shader).code
	for u in ["u_time", "shape_a", "shape_b", "morph", "kick", "notes", "focus", "aperture", "attractor_tex", "text_tex"]:
		check(swarm_code.contains("uniform") and swarm_code.contains(" " + u), "swarm shader declares '%s'" % u)
	check(not swarm_code.contains("res://") or swarm_code.contains(BASE), "no foreign resource paths in the shader")
	var stream: AudioStream = load(BASE + "assets/mote.ogg")
	check(stream != null, "soundtrack loads")
	if stream:
		check(absf(stream.get_length() - Timeline.DURATION) < 0.6, "soundtrack length matches the timeline (%.2f s)" % stream.get_length())
	var tex: ImageTexture = Swarm.make_attractor_texture()
	var img := tex.get_image()
	var bounded := true
	var spread := 0.0
	for i in range(0, 16384, 61):
		var c := img.get_pixel(i % 128, i / 128)
		var v := Vector3(c.r, c.g, c.b)
		if not _finite3(v) or v.length() > 9.0:
			bounded = false
		spread = maxf(spread, v.length())
	check(img.get_width() == 128 and img.get_height() == 128, "Lorenz data texture is 128x128 RGBA32F")
	check(bounded and spread > 2.0, "Lorenz trajectory is finite, bounded and non-degenerate (extent %.2f)" % spread)
	var scripts_ok := true
	for s in ["mote_demo", "timeline", "score", "swarm", "hud"]:
		var src := FileAccess.get_file_as_string(BASE + "scripts/%s.gd" % s)
		var from := 0
		while true:
			var at := src.find("res://", from)
			if at < 0:
				break
			if not src.substr(at).begins_with(BASE):
				scripts_ok = false
			from = at + 6
	check(scripts_ok, "isolation: every res:// path in the scripts points into the entry folder")


func _test_scene() -> void:
	print("\n-- scene")
	var packed: PackedScene = load(BASE + "main.tscn")
	check(packed != null, "main.tscn loads")
	if packed == null:
		return
	var demo: Node = packed.instantiate()
	check(demo is Node3D, "root node is a Node3D")
	root.add_child(demo)
	current_scene = demo
	await process_frame
	await process_frame
	check(demo.get_node_or_null("Camera") is Camera3D, "camera built")
	check(demo.get_node_or_null("WorldEnvironment") is WorldEnvironment, "environment built")
	check(demo.get_node_or_null("Audio") is AudioStreamPlayer, "audio player built")
	check(demo.get_node_or_null("Lens/Post") is ColorRect, "lens (post) layer built")
	check(demo.get_node_or_null("UI/Hud") is Control, "caption/HUD layer built")
	var motes: MultiMeshInstance3D = demo.get_node_or_null("Swarm/Motes")
	check(motes != null and motes.multimesh.instance_count == 262144, "swarm has 262,144 motes")
	check(demo.swarm.text_point_count == 8192, "title point cloud has 8192 points")
	check(demo.score.ok, "director loaded the score")

	var t0: float = demo.t
	for i in 12:
		await process_frame
	check(demo.t > t0, "the clock runs (%.3f -> %.3f)" % [t0, demo.t])

	for i in Timeline.ACTS.size():
		var at := float(Timeline.ACTS[i]["t"])
		demo.seek(at + 0.5)
		await process_frame
		await process_frame
		var cam: Camera3D = demo.camera
		check(int(demo.last_state["act"]) == i and _finite3(cam.global_position) and cam.fov > 20.0,
			"act %d %-6s seek ok (shape %s, exposure %.2f)" % [i + 1, Timeline.ACTS[i]["name"], demo.last_state["shape_b"], demo.last_state["exposure"]])

	demo.set_playing(false)
	demo.seek(41.0)
	await process_frame
	var held: float = demo.t
	var xf: Transform3D = demo.camera.global_transform
	for i in 5:
		await process_frame
	check(is_equal_approx(demo.t, held), "pause holds the clock")
	demo.apply_time(41.0)
	check(demo.camera.global_transform.is_equal_approx(xf), "re-applying the same instant reproduces the same frame")
	demo.apply_time(32.0005)
	check(float(demo.last_state["kick"]) > 0.8, "kick reaches the shaders on the drop")
	check(str(demo.get_node("UI/Hud").caption.text) == "", "no caption during the drop")
	demo.apply_time(35.0)
	check(str(demo.get_node("UI/Hud").caption.text) == "it learned to bloom.", "caption at t=35")
	check(demo.swarm.mirror_instance.visible, "black-glass reflection is on for the rose")
	demo.apply_time(60.0)
	check(not demo.swarm.mirror_instance.visible, "reflection is off in flight")

	demo.set_playing(true)
	demo.seek(Timeline.DURATION - 0.06)
	for i in 30:
		await process_frame
	check(demo.t < 10.0, "the demo loops after the last frame (t=%.2f)" % demo.t)
	# let the audio server release the stream playback before the tree goes away
	demo.set_playing(false)
	await create_timer(0.25).timeout
	demo.queue_free()
	await create_timer(0.25).timeout
