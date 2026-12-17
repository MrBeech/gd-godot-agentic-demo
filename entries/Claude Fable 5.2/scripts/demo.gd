extends Node3D
## TESSERACT TIDE -- realtime demo director (Claude Fable 5.2).
##
## Everything on screen is procedural: the scene graph is built here in code,
## geometry lives in shaders, and every animated value is a pure function of
## the demo clock `time` (see `_apply`). That makes seeking, pausing, act jumps
## and the headless test-suite exact and deterministic.
##
## Sync: `assets/timeline.json` (written by pipeline/make_audio.py together with
## the soundtrack) provides note/drum events and STFT band envelopes.

const BASE := "res://entries/Claude Fable 5.2/"
const DURATION := 84.0
const ACT_STARTS: Array[float] = [0.0, 8.0, 28.0, 52.0, 76.0]
const ACT_NAMES: Array[String] = ["SIGNAL", "LATTICE", "SWARM", "TIDE", "AFTERGLOW"]
const ACT_CAPTIONS: Array[String] = ["", "I  ·  LATTICE", "II  ·  SWARM", "III  ·  TIDE", ""]
const SWARM_COUNT := 32768
const PORTAL := Vector3(0.0, 7.5, -22.0)

enum Shape { CLOUD, SPHERE, KNOT, TESSERACT, GALAXY, WAVE, RING }

## [start time, target shape, morph duration]
const SWARM_SCHEDULE := [
	[0.0, Shape.CLOUD, 0.01],
	[3.2, Shape.SPHERE, 4.4],
	[8.0, Shape.CLOUD, 0.01],
	[28.4, Shape.GALAXY, 3.3],
	[32.0, Shape.KNOT, 1.0],
	[36.0, Shape.SPHERE, 1.0],
	[40.0, Shape.TESSERACT, 1.0],
	[44.0, Shape.WAVE, 1.0],
	[48.0, Shape.GALAXY, 1.0],
	[51.0, Shape.CLOUD, 1.0],
	[52.4, Shape.RING, 3.4],
	[64.0, Shape.TESSERACT, 1.1],
	[68.0, Shape.SPHERE, 1.1],
	[72.0, Shape.RING, 1.1],
	[76.0, Shape.CLOUD, 6.0],
]

var time := 0.0
var paused := false
var free_cam := false
var hud_visible := true

var timeline: Dictionary = {}
var _kicks := PackedFloat32Array()
var _snares := PackedFloat32Array()
var _impacts := PackedFloat32Array()
var _env_low := PackedFloat32Array()
var _env_mid := PackedFloat32Array()
var _env_high := PackedFloat32Array()
var _env_fps := 30.0

var _camera: Camera3D
var _env: Environment
var _sun_light: DirectionalLight3D
var _core_light: OmniLight3D
var _lattice: MeshInstance3D
var _swarm: MultiMeshInstance3D
var _ocean: MeshInstance3D
var _audio: AudioStreamPlayer

var _sky_mat: ShaderMaterial
var _lattice_mat: ShaderMaterial
var _swarm_mat: ShaderMaterial
var _ocean_mat: ShaderMaterial
var _post_mat: ShaderMaterial
var _shared: Array[ShaderMaterial] = []

var _title: Label
var _subtitle: Label
var _caption: Label
var _credits: Label
var _hud: Label
var _progress: ColorRect

var _state: Dictionary = {}
var _headless := false
var _shot_mode := false
var _warmup := 4
var _bench := false
var _bench_next := 0.0
var _fc_yaw := 0.0
var _fc_pitch := 0.0


# ------------------------------------------------------------------ lifecycle
func _ready() -> void:
	_headless = DisplayServer.get_name() == "headless"
	_load_timeline()
	_build_world()
	_build_overlay()
	_apply(0.0)

	var shots_dir := ""
	var shot_times := PackedFloat32Array()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots_dir = a.trim_prefix("--shots=")
		elif a.begins_with("--shot-times="):
			for s in a.trim_prefix("--shot-times=").split(","):
				shot_times.append(s.to_float())
		elif a.begins_with("--start="):
			time = a.trim_prefix("--start=").to_float()
		elif a == "--bench":
			_bench = true
	if shots_dir != "":
		_shot_mode = true
		_run_shots(shots_dir, shot_times)


func _exit_tree() -> void:
	# release the stream playback before the tree goes away (clean shutdown)
	if _audio != null:
		_audio.stop()


func _process(delta: float) -> void:
	if _shot_mode:
		return
	if _warmup > 0:
		# Hold the clock for the first frames: pipelines compile on the first draws,
		# and the music should start together with the first presented picture.
		_warmup -= 1
		_apply(time)
		if _warmup == 0:
			_audio.play(time)
			_audio.stream_paused = paused
		return
	if not paused:
		time += delta
		_sync_to_audio()
		if time >= DURATION:
			seek(0.0)
	if free_cam:
		_update_free_cam(delta)
	_apply(time)
	if _bench and time >= _bench_next:
		_bench_next = floorf(time) + 1.0
		print("bench t=%.1f act=%d fps=%d" % [time, act_at(time), int(Engine.get_frames_per_second())])


func _unhandled_input(event: InputEvent) -> void:
	# [ESC] is reserved for the showcase launcher and deliberately not handled.
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1:
				seek(ACT_STARTS[1])
			KEY_2:
				seek(ACT_STARTS[2])
			KEY_3:
				seek(ACT_STARTS[3])
			KEY_0, KEY_R:
				seek(0.0)
			KEY_SPACE:
				set_paused(not paused)
			KEY_C:
				set_free_cam(not free_cam)
			KEY_H:
				hud_visible = not hud_visible
	elif event is InputEventMouseMotion and free_cam and event.button_mask != 0:
		_fc_yaw -= event.relative.x * 0.004
		_fc_pitch = clampf(_fc_pitch - event.relative.y * 0.004, -1.5, 1.5)


# ------------------------------------------------------------------ public API
func seek(t: float) -> void:
	time = clampf(t, 0.0, DURATION - 0.01)
	if _audio != null and _audio.stream != null and not _shot_mode:
		_audio.play(time)
		_audio.stream_paused = paused
	_apply(time)


func set_time(t: float) -> void:
	## Deterministic evaluation without touching audio (tests / screenshots).
	time = clampf(t, 0.0, DURATION)
	_apply(time)


func set_paused(p: bool) -> void:
	paused = p
	if _audio != null:
		_audio.stream_paused = p


func set_free_cam(on: bool) -> void:
	free_cam = on
	if on and _camera != null:
		var e := _camera.global_transform.basis.get_euler(EULER_ORDER_YXZ)
		_fc_yaw = e.y
		_fc_pitch = e.x


func act_at(t: float) -> int:
	var act := 0
	for i in ACT_STARTS.size():
		if t >= ACT_STARTS[i]:
			act = i
	return act


func get_state() -> Dictionary:
	return _state


func get_materials() -> Array[ShaderMaterial]:
	return [_sky_mat, _lattice_mat, _swarm_mat, _ocean_mat, _post_mat]


static func tunnel_path(z: float) -> Vector2:
	## Must mirror tpath() in shaders/lattice.gdshader.
	return Vector2(sin(z * 0.21) * 1.6 + sin(z * 0.083) * 1.1, cos(z * 0.17) * 1.2)


# ------------------------------------------------------------------ data
func _load_timeline() -> void:
	var f := FileAccess.open(BASE + "assets/timeline.json", FileAccess.READ)
	if f == null:
		push_warning("TESSERACT TIDE: timeline.json missing, running without sync data")
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("TESSERACT TIDE: timeline.json is not a dictionary")
		return
	timeline = parsed
	var ev: Dictionary = timeline.get("events", {})
	_kicks = PackedFloat32Array(ev.get("kick", []))
	_snares = PackedFloat32Array(ev.get("snare", []))
	_impacts = PackedFloat32Array(ev.get("impact", []))
	var env: Dictionary = timeline.get("env", {})
	_env_low = PackedFloat32Array(env.get("low", []))
	_env_mid = PackedFloat32Array(env.get("mid", []))
	_env_high = PackedFloat32Array(env.get("high", []))
	_env_fps = float(timeline.get("env_fps", 30.0))


func _age(events: PackedFloat32Array, t: float) -> float:
	## Seconds since the last event at or before t (large if none).
	var i := events.bsearch(t + 0.0001, true) - 1
	if i < 0:
		return 99.0
	return maxf(t - events[i], 0.0)


func _envelope(arr: PackedFloat32Array, t: float) -> float:
	if arr.is_empty():
		return 0.0
	var x := clampf(t * _env_fps, 0.0, float(arr.size() - 1))
	var i := int(x)
	var j := mini(i + 1, arr.size() - 1)
	return lerpf(arr[i], arr[j], x - float(i))


# ------------------------------------------------------------------ scene construction
func _shader_mat(file: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(BASE + "shaders/" + file) as Shader
	return m


func _build_world() -> void:
	_sky_mat = _shader_mat("sky.gdshader")
	_lattice_mat = _shader_mat("lattice.gdshader")
	_swarm_mat = _shader_mat("swarm.gdshader")
	_ocean_mat = _shader_mat("ocean.gdshader")
	_post_mat = _shader_mat("post.gdshader")
	_shared = [_sky_mat, _lattice_mat, _swarm_mat, _ocean_mat]

	# --- environment
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.10, 0.14, 0.28)
	_env.ambient_light_energy = 0.6
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_white = 6.0
	_env.glow_enabled = true
	_env.glow_intensity = 0.9
	_env.glow_strength = 1.05
	_env.glow_bloom = 0.04
	_env.glow_hdr_threshold = 0.9
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = _env
	add_child(we)

	# --- camera + lights
	_camera = Camera3D.new()
	_camera.name = "Camera"
	_camera.near = 0.05
	_camera.far = 3000.0
	_camera.fov = 62.0
	add_child(_camera)
	_camera.make_current()

	_sun_light = DirectionalLight3D.new()
	_sun_light.name = "KeyLight"
	_sun_light.shadow_enabled = false
	add_child(_sun_light)

	_core_light = OmniLight3D.new()
	_core_light.name = "CoreLight"
	_core_light.omni_range = 26.0
	_core_light.shadow_enabled = false
	add_child(_core_light)

	var huge := AABB(Vector3(-5000, -5000, -5000), Vector3(10000, 10000, 10000))

	# --- Act I: raymarch quad (clip-space, see lattice.gdshader)
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	_lattice = MeshInstance3D.new()
	_lattice.name = "Lattice"
	_lattice.mesh = quad
	_lattice.material_override = _lattice_mat
	_lattice.custom_aabb = huge
	_lattice.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_lattice)

	# --- swarm: positions are computed per INSTANCE_ID in the vertex shader
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = box
	mm.instance_count = SWARM_COUNT
	var buf := PackedFloat32Array()
	buf.resize(SWARM_COUNT * 12)
	buf.fill(0.0)
	for i in SWARM_COUNT:
		buf[i * 12] = 1.0
		buf[i * 12 + 5] = 1.0
		buf[i * 12 + 10] = 1.0
	mm.buffer = buf
	_swarm = MultiMeshInstance3D.new()
	_swarm.name = "Swarm"
	_swarm.multimesh = mm
	_swarm.material_override = _swarm_mat
	_swarm.custom_aabb = huge
	_swarm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_swarm)
	_swarm_mat.set_shader_parameter("u_count", float(SWARM_COUNT))

	# --- Act III: ocean
	var plane := PlaneMesh.new()
	plane.size = Vector2(900, 900)
	plane.subdivide_width = 449
	plane.subdivide_depth = 449
	_ocean = MeshInstance3D.new()
	_ocean.name = "Ocean"
	_ocean.mesh = plane
	_ocean.material_override = _ocean_mat
	_ocean.custom_aabb = huge
	_ocean.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ocean)
	_ocean_mat.set_shader_parameter("u_portal", PORTAL)

	# --- audio
	_audio = AudioStreamPlayer.new()
	_audio.name = "Music"
	_audio.stream = load(BASE + "assets/music.ogg") as AudioStream
	add_child(_audio)


func _make_label(parent: Node, size: int, spacing: int, embolden: float) -> Label:
	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.spacing_glyph = spacing
	font.variation_embolden = embolden
	var l := Label.new()
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_constant_override("outline_size", maxi(size / 6, 3))
	l.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.02, 0.45))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _build_overlay() -> void:
	# layer 1: titles (below the post pass, so they receive aberration/glitch)
	var text_layer := CanvasLayer.new()
	text_layer.name = "Titles"
	text_layer.layer = 1
	add_child(text_layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_layer.add_child(root)

	_title = _make_label(root, 78, 22, 0.9)
	_title.text = "TESSERACT TIDE"
	_title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.offset_bottom = -40

	_subtitle = _make_label(root, 19, 9, 0.0)
	_subtitle.text = "A REALTIME STUDY IN FOUR DIMENSIONS"
	_subtitle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_subtitle.offset_top = 90

	_caption = _make_label(root, 26, 12, 0.4)
	_caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_caption.offset_left = 64
	_caption.offset_bottom = -84

	var credit_layer := CanvasLayer.new()
	credit_layer.name = "Credits"
	credit_layer.layer = 3
	add_child(credit_layer)
	_credits = _make_label(credit_layer, 22, 7, 0.0)
	_credits.text = "TESSERACT TIDE\n\ncode  ·  shaders  ·  sound\nCLAUDE FABLE 5.2\n\nno meshes  ·  no textures  ·  no samples\nGodot 4.7 Forward+"
	_credits.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_credits.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_credits.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	# layer 2: post-processing
	var post_layer := CanvasLayer.new()
	post_layer.name = "Post"
	post_layer.layer = 2
	add_child(post_layer)
	var post := ColorRect.new()
	post.name = "PostRect"
	post.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post.material = _post_mat
	post_layer.add_child(post)

	# layer 3: HUD
	var hud_layer := CanvasLayer.new()
	hud_layer.name = "HUD"
	hud_layer.layer = 4
	add_child(hud_layer)
	var hud_root := Control.new()
	hud_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(hud_root)
	_hud = _make_label(hud_root, 13, 1, 0.0)
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_hud.offset_left = 16
	_hud.offset_bottom = -14
	_hud.modulate = Color(0.8, 0.9, 1.0, 0.62)
	_progress = ColorRect.new()
	_progress.color = Color(0.6, 0.85, 1.0, 0.55)
	_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_progress.offset_top = -3
	_progress.offset_bottom = 0
	hud_root.add_child(_progress)


# ------------------------------------------------------------------ helpers
static func _ss(a: float, b: float, x: float) -> float:
	return smoothstep(a, b, x)


static func _pulse(t: float, start: float, fade_in: float, hold_end: float, fade_out: float) -> float:
	return smoothstep(start, start + fade_in, t) * (1.0 - smoothstep(hold_end, hold_end + fade_out, t))


func _set_shared(param: StringName, value: Variant) -> void:
	for m in _shared:
		m.set_shader_parameter(param, value)


func _swarm_state(t: float) -> Array:
	var idx := 0
	for i in SWARM_SCHEDULE.size():
		if t >= float(SWARM_SCHEDULE[i][0]):
			idx = i
	var cur: Array = SWARM_SCHEDULE[idx]
	var prev: Array = SWARM_SCHEDULE[maxi(idx - 1, 0)]
	var m := clampf((t - float(cur[0])) / float(cur[2]), 0.0, 1.0)
	return [int(prev[1]), int(cur[1]), m]


func _look(pos: Vector3, target: Vector3, roll: float) -> Transform3D:
	var dir := target - pos
	if dir.length_squared() < 1e-8:
		dir = Vector3.FORWARD
	var up := Vector3.UP
	if absf(dir.normalized().dot(up)) > 0.995:
		up = Vector3.BACK
	var xf := Transform3D(Basis.looking_at(dir, up), pos)
	return xf.rotated_local(Vector3.FORWARD, roll)


func _camera_for(t: float, act: int, kick: float) -> Array:
	## Returns [Transform3D, fov]
	var pos := Vector3.ZERO
	var target := Vector3.ZERO
	var roll := 0.0
	var fov := 62.0
	match act:
		0:
			pos = Vector3(sin(t * 0.21) * 2.5, 0.8 + t * 0.12, 21.0 - t * 1.0)
			target = Vector3(0, 0, 0)
			roll = sin(t * 0.3) * 0.08
			fov = 58.0
		1:
			var tau := t - ACT_STARTS[1]
			var z := 4.6 * tau + 0.13 * tau * tau
			var p := tunnel_path(z)
			var q := tunnel_path(z + 3.0)
			pos = Vector3(p.x, p.y, z)
			target = Vector3(q.x, q.y, z + 3.0)
			roll = sin(t * 0.45) * 0.45 + (q.x - p.x) * 0.25
			fov = 78.0 + 8.0 * kick + 10.0 * _ss(24.0, 28.0, t)
		2:
			var seg := int(floor((t - 28.0) / 4.0))
			var st := t - (28.0 + 4.0 * seg)
			var ang := t * 0.32 + float(seg) * 1.9
			var radius := 15.0
			var height := 3.0
			match seg:
				0:  # break: galaxy assembles, slow push-in from far
					radius = 30.0 - st * 3.2
					height = 9.0 - st * 0.8
				1:
					radius = 15.5 - st * 0.6
					height = 2.5
				2:
					radius = 11.5 + st * 0.5
					height = -3.5 + st * 1.2
				3:
					radius = 12.5 - st * 0.4
					height = 1.0 + sin(st) * 2.0
				4:
					radius = 19.0 - st * 1.1
					height = 6.5 - st * 0.5
				_:
					radius = 13.0 + st * 2.4
					height = 7.0 + st * 0.6
			pos = Vector3(cos(ang) * radius, height, sin(ang) * radius)
			target = Vector3(0, -0.4 if seg == 4 else 0.0, 0)
			roll = sin(t * 0.37) * 0.12
			fov = 60.0 + 5.0 * kick
		3:
			if t < 64.0:
				var st := t - 52.0
				pos = Vector3(sin(t * 0.17) * 5.0, 3.4 + 0.8 * sin(t * 0.23), 17.0 - st * 0.55)
				target = PORTAL + Vector3(0, -2.2, 0)
				roll = sin(t * 0.21) * 0.035
				fov = 60.0 + 3.0 * kick
			elif t < 72.0:
				var st := t - 64.0
				var ang := 1.05 - st * 0.21
				pos = PORTAL + Vector3(sin(ang) * 17.0, -3.6 + st * 0.35, cos(ang) * 17.0)
				target = PORTAL + Vector3(0, -0.6, 0)
				roll = -0.06 + st * 0.012
				fov = 58.0 + 4.0 * kick
			else:
				var st := t - 72.0
				pos = Vector3(-2.5 + st * 0.6, 3.6 + st * 0.9, 12.0 + st * 2.2)
				target = PORTAL + Vector3(0, -1.0, 0)
				fov = 62.0 + 4.0 * kick
		_:
			var st := t - 76.0
			pos = Vector3(-0.1 + st * 0.35, 7.2 + st * 1.5, 20.8 + st * 2.6)
			target = PORTAL + Vector3(0, -1.0 + st * 0.6, 0)
			fov = 62.0
	return [_look(pos, target, roll), fov]


func _update_free_cam(delta: float) -> void:
	var b := Basis.from_euler(Vector3(_fc_pitch, _fc_yaw, 0.0), EULER_ORDER_YXZ)
	var v := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W):
		v -= b.z
	if Input.is_physical_key_pressed(KEY_S):
		v += b.z
	if Input.is_physical_key_pressed(KEY_A):
		v -= b.x
	if Input.is_physical_key_pressed(KEY_D):
		v += b.x
	if Input.is_physical_key_pressed(KEY_E):
		v += Vector3.UP
	if Input.is_physical_key_pressed(KEY_Q):
		v -= Vector3.UP
	var speed := 14.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 4.5
	_camera.global_transform = Transform3D(b, _camera.global_position + v * speed * delta)


func _sync_to_audio() -> void:
	if _headless or _audio == null or not _audio.playing or _audio.stream_paused:
		return
	var at := _audio.get_playback_position() + AudioServer.get_time_since_last_mix() \
			- AudioServer.get_output_latency()
	if at <= 0.0:
		return
	var err := at - time
	if absf(err) > 0.25:
		time = at
	else:
		time += err * 0.08


# ------------------------------------------------------------------ the demo, as a function of t
func _apply(t: float) -> void:
	var act := act_at(t)
	var kick_age := _age(_kicks, t)
	var snare_age := _age(_snares, t)
	var impact_age := _age(_impacts, t)
	var kick := exp(-kick_age * 5.5)
	var snare := exp(-snare_age * 7.0)
	var low := _envelope(_env_low, t)
	var high := _envelope(_env_high, t)
	var mid := _envelope(_env_mid, t)

	# --- palette drift: cool lattice, magenta swarm, golden tide
	var hue := 0.62
	match act:
		0:
			hue = 0.62
		1:
			hue = 0.60 + 0.012 * (t - 8.0) + 0.22 * _ss(15.5, 16.5, t)
		2:
			hue = 0.78 + 0.07 * floorf((t - 28.0) / 4.0) + 0.03 * sin(t * 0.7)
		3:
			hue = lerpf(0.60, 0.04, _ss(55.0, 66.0, t))
		_:
			hue = 0.04

	# --- sky / sun
	var day := 0.0
	var sun := 0.0
	var nebula := 1.0
	var elev := -4.0
	if act >= 3:
		day = 0.2 * _ss(52.0, 56.0, t) + 0.65 * _ss(56.0, 70.0, t)
		sun = _ss(55.6, 57.0, t)
		nebula = 1.0 - 0.8 * _ss(54.0, 68.0, t)
		elev = lerpf(-3.0, 1.2, _ss(52.0, 56.5, t)) + 9.5 * _ss(56.0, 76.0, t) + (t - 56.0) * 0.12
	var er := deg_to_rad(elev)
	var sun_dir := Vector3(0.0, sin(er), -cos(er)).normalized()

	_set_shared(&"u_time", t)
	_set_shared(&"u_hue", hue)
	_set_shared(&"u_sun_dir", sun_dir)
	_set_shared(&"u_sun", sun)
	_set_shared(&"u_day", day)
	_set_shared(&"u_nebula", nebula)
	_set_shared(&"u_kick_age", kick_age)
	_set_shared(&"u_low", low)
	_set_shared(&"u_high", high)

	# --- visibility per act
	_lattice.visible = act == 1
	_swarm.visible = act != 1
	_ocean.visible = act >= 3

	# --- lattice
	_lattice_mat.set_shader_parameter("u_snare", snare)
	_lattice_mat.set_shader_parameter("u_progress", clampf((t - 8.0) / 20.0, 0.0, 1.0))
	_lattice_mat.set_shader_parameter("u_twist", t * 0.13)

	# --- swarm
	var sw := _swarm_state(t)
	var origin := PORTAL if act >= 3 else Vector3.ZERO
	var size := 1.0
	var glow := 1.0
	if act == 0:
		size = 1.0 + 0.25 * _ss(3.0, 8.0, t)
		glow = 0.8 + 1.0 * _ss(6.0, 8.0, t)
	elif act == 2:
		glow = 0.9 + 0.5 * low
	elif act == 3:
		size = 1.25
		glow = 1.1 + 0.7 * low
	elif act == 4:
		size = 1.25 + 0.5 * _ss(76.0, 82.0, t)
		glow = 1.4
	_swarm_mat.set_shader_parameter("u_shape_a", sw[0])
	_swarm_mat.set_shader_parameter("u_shape_b", sw[1])
	_swarm_mat.set_shader_parameter("u_morph", sw[2])
	_swarm_mat.set_shader_parameter("u_kick", kick)
	_swarm_mat.set_shader_parameter("u_size", size)
	_swarm_mat.set_shader_parameter("u_glow", glow)
	_swarm_mat.set_shader_parameter("u_origin", origin)

	# --- ocean
	var pc := Color.from_hsv(fposmod(0.55 - 0.5 * _ss(56.0, 68.0, t), 1.0), 0.55, 1.0)
	_ocean_mat.set_shader_parameter("u_amp", 0.45 + 0.25 * _ss(56.0, 70.0, t))
	_ocean_mat.set_shader_parameter("u_portal_col", Vector3(pc.r, pc.g, pc.b))
	_ocean_mat.set_shader_parameter("u_portal_glow",
			_ss(53.0, 56.0, t) * (0.7 + 0.5 * low) * (1.0 - _ss(76.0, 80.0, t)))

	# --- lights
	_core_light.position = origin
	_core_light.light_color = Color.from_hsv(fposmod(hue + 0.1, 1.0), 0.6, 1.0)
	_core_light.light_energy = 1.5 + 5.0 * kick
	if act >= 3:
		_sun_light.transform = _look(Vector3.ZERO, -sun_dir - Vector3(0, 0.25, 0), 0.0)
		_sun_light.light_color = Color(1.0, 0.72, 0.45)
		_sun_light.light_energy = 0.3 + 2.2 * sun
	else:
		_sun_light.transform = _look(Vector3.ZERO, Vector3(-0.5, -0.8, -0.4), 0.0)
		_sun_light.light_color = Color(0.6, 0.75, 1.0)
		_sun_light.light_energy = 1.1

	# --- camera
	var cam := _camera_for(t, act, kick)
	if not free_cam:
		_camera.global_transform = cam[0]
		_camera.fov = cam[1]

	# --- post
	var next_act_in := 99.0
	for s in ACT_STARTS:
		if s > t:
			next_act_in = minf(next_act_in, s - t)
	var glitch := _ss(0.55, 0.0, next_act_in) * 0.9 if t > 4.0 else 0.0
	glitch = maxf(glitch, exp(-impact_age * 9.0) * 0.5 if impact_age < 1.0 else 0.0)
	var fade := _ss(0.0, 1.6, t) * (1.0 - 0.72 * _ss(76.8, 79.0, t)) * (1.0 - _ss(81.4, 83.6, t))
	var flash := exp(-impact_age * 3.2) * 0.75 if impact_age < 3.0 else 0.0
	_post_mat.set_shader_parameter("u_time", t)
	_post_mat.set_shader_parameter("u_kick", kick)
	_post_mat.set_shader_parameter("u_fade", fade)
	_post_mat.set_shader_parameter("u_flash", flash)
	_post_mat.set_shader_parameter("u_glitch", glitch)
	_post_mat.set_shader_parameter("u_aberr", 0.02 + 0.03 * mid)
	_post_mat.set_shader_parameter("u_bars", 0.115)
	_env.glow_intensity = (0.55 if act == 1 else 0.85) + 0.25 * kick

	# --- titles
	_title.modulate.a = _pulse(t, 1.4, 1.2, 6.6, 0.9)
	_title.visible_ratio = clampf((t - 1.4) / 1.8, 0.0, 1.0)
	_subtitle.modulate.a = 0.8 * _pulse(t, 3.4, 1.0, 6.4, 0.9)
	var cap_a := 0.0
	if act >= 1 and act <= 3:
		var s0 := ACT_STARTS[act]
		cap_a = _pulse(t, s0 + 0.3, 0.5, s0 + 3.4, 0.8)
		_caption.text = ACT_CAPTIONS[act]
		_caption.visible_ratio = clampf((t - s0 - 0.3) / 0.9, 0.0, 1.0)
	_caption.modulate.a = cap_a * 0.9
	_credits.modulate.a = _pulse(t, 77.4, 1.2, 81.2, 1.8)

	# --- HUD
	_hud.visible = hud_visible
	_progress.visible = hud_visible
	if hud_visible:
		_hud.text = "TESSERACT TIDE · Claude Fable 5.2   %05.2f / %.0f s   ACT %d %s   %d fps%s%s\n[1/2/3] Akt | [Space] Pause | [C] Free-Cam (WASD/QE + Maus ziehen) | [H] HUD | [ESC] Menü" % [
			t, DURATION, act, ACT_NAMES[act], int(Engine.get_frames_per_second()),
			"   PAUSE" if paused else "", "   FREE-CAM" if free_cam else ""]
		_progress.offset_right = get_viewport().get_visible_rect().size.x * t / DURATION

	_state = {
		"time": t, "act": act, "act_name": ACT_NAMES[act],
		"kick": kick, "kick_age": kick_age, "snare": snare, "low": low, "mid": mid, "high": high,
		"shape_a": sw[0], "shape_b": sw[1], "morph": sw[2],
		"hue": hue, "day": day, "sun": sun, "fade": fade, "flash": flash, "glitch": glitch,
		"camera_position": cam[0].origin, "camera_fov": cam[1],
		"lattice_visible": _lattice.visible, "swarm_visible": _swarm.visible, "ocean_visible": _ocean.visible,
	}


# ------------------------------------------------------------------ dev: deterministic screenshots
func _run_shots(dir: String, times: PackedFloat32Array) -> void:
	## godot --path <project> "res://entries/Claude Fable 5.2/main.tscn" -- --shots=/abs/dir [--shot-times=1,5,9]
	if times.is_empty():
		times = PackedFloat32Array([2.0, 5.0, 7.5, 10.0, 16.1, 22.0, 27.0, 30.0, 33.0, 37.0, 41.0, 45.0, 49.0,
				54.0, 57.0, 62.0, 66.0, 70.0, 74.0, 78.0, 81.0])
	DirAccess.make_dir_recursive_absolute(dir)
	for t in times:
		set_time(t)
		for i in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png(dir.path_join("shot_%05.1f.png" % t))
	get_tree().quit()
