extends SceneTree

const BASE := "res://entries/Muse Ember 1.1/"


func _init() -> void:
	call_deferred("_run_tests")


func _fail(msg: String) -> void:
	push_error("TEST FAILED: " + msg)
	quit(1)


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
	return cond


func _run_tests() -> void:
	print("[test_entry] Starting headless verification for Muse Ember 1.1...")
	for p in ["entry.json", "main.tscn", "assets/audio/track.wav", "assets/audio/timeline.json",
			"shaders/core.gdshader", "shaders/grid.gdshader", "shaders/ring.gdshader",
			"shaders/particles.gdshader", "shaders/skydome.gdshader", "shaders/post.gdshader",
			"scripts/demo_director.gd", "pipeline/gen_audio.py"]:
		if not _check(FileAccess.file_exists(BASE + p) or ResourceLoader.exists(BASE + p), "Missing file: " + p):
			return

	var entry: Variant = JSON.parse_string(FileAccess.get_file_as_string(BASE + "entry.json"))
	if not _check(entry is Dictionary, "entry.json invalid"):
		return
	for k in ["slug", "title", "agent", "duration_sec", "concept", "pipeline_tools", "controls"]:
		if not _check(entry.has(k), "entry.json missing key " + k):
			return
	if not _check(entry["slug"] == "Muse Ember 1.1", "slug mismatch"):
		return
	if not _check(float(entry["duration_sec"]) >= 45.0 and float(entry["duration_sec"]) <= 90.0, "duration out of range"):
		return

	var tl: Variant = JSON.parse_string(FileAccess.get_file_as_string(BASE + "assets/audio/timeline.json"))
	if not _check(tl is Dictionary, "timeline invalid"):
		return
	_check(int(tl["frames"]) == 3600, "timeline frames != 3600")
	for c in ["kick", "bass", "hat", "melody", "rms"]:
		if not _check(tl[c].size() == int(tl["frames"]), "curve size mismatch: " + c):
			return
	if not _check(tl["acts"].size() == 3, "timeline must have 3 acts"):
		return

	for sp in ["shaders/core.gdshader", "shaders/grid.gdshader", "shaders/ring.gdshader",
			"shaders/particles.gdshader", "shaders/skydome.gdshader", "shaders/post.gdshader"]:
		var sh: Shader = load(BASE + sp)
		if not _check(sh != null and sh.code.length() > 100, "Shader failed to load: " + sp):
			return
	var wav: AudioStream = load(BASE + "assets/audio/track.wav")
	if not _check(wav != null and wav.get_length() > 59.0 and wav.get_length() < 61.0, "audio missing / wrong length"):
		return

	var packed: PackedScene = load(BASE + "main.tscn")
	if not _check(packed != null, "main.tscn load failed"):
		return
	var node: Node = packed.instantiate()
	root.add_child(node)
	await process_frame
	await process_frame
	if not _check(node is Node3D, "root must be Node3D"):
		return
	for n in ["Camera3D", "Core", "Halo", "RingInner", "RingMid", "RingOuter",
			"ParticleField", "Grid", "SkyDome", "CoreLight", "RimLight", "Monoliths",
			"MusicPlayer", "PostLayer/Post", "HUDLayer/HUD", "HUDLayer/Title",
			"HUDLayer/Subtitle", "HUDLayer/Scroller"]:
		if not _check(node.get_node_or_null(n) != null, "node missing: " + n):
			return

	var pf := node.get_node("ParticleField") as MultiMeshInstance3D
	if not _check(pf != null and pf.multimesh != null and pf.multimesh.instance_count >= 2000,
			"particle field missing / too small"):
		return

	for i in range(3):
		node.call("jump_to_act", i)
		await process_frame
		var ts: float = float(tl["acts"][i]["start"]) + 1.0
		var s: Dictionary = node.call("sample_timeline", ts)
		if not _check(int(s["act_idx"]) == i, "act index mismatch for act %d" % i):
			return
		if not _check(float(s["kick"]) >= 0.0 and float(s["kick"]) <= 1.0, "kick range"):
			return
		if not _check(float(s["heat"]) >= 0.0 and float(s["heat"]) <= 1.0, "heat range"):
			return

	var kick_hits := 0
	for f in range(0, int(tl["frames"])):
		if float(tl["kick"][f]) > 0.9:
			kick_hits += 1
	if not _check(kick_hits > 20, "timeline has too few kick hits"):
		return

	var particle_count := pf.multimesh.instance_count
	(node.get_node("MusicPlayer") as AudioStreamPlayer).stop()
	await process_frame
	await process_frame
	node.queue_free()
	await process_frame
	await process_frame
	await process_frame
	print("[test_entry] ALL CHECKS PASSED (3 acts, 6 shaders, audio %.1fs, %d kick frames, %d particles)" % [
		wav.get_length(), kick_hits, particle_count])
	quit(0)
