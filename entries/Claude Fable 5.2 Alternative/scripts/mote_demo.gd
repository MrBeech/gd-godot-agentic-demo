extends Node3D
## MOTE -- director.
##
## Owns the clock (locked to the audio stream), evaluates the timeline for the
## current instant and pushes the result into the swarm / backdrop / lens
## shaders and the camera.  Because the timeline and the shaders are pure
## functions of time, "seek" is just "set t".
##
## Dev options (after `--` on the command line):
##   --shots=12.5,33,60 --out=/abs/dir   render stills at these times and quit
##   --start=48                          start at a given time
##   --mute  --hud

const BASE := "res://entries/Claude Fable 5.2 Alternative/"
const Timeline := preload("res://entries/Claude Fable 5.2 Alternative/scripts/timeline.gd")
const Score := preload("res://entries/Claude Fable 5.2 Alternative/scripts/score.gd")
const Swarm := preload("res://entries/Claude Fable 5.2 Alternative/scripts/swarm.gd")
const Hud := preload("res://entries/Claude Fable 5.2 Alternative/scripts/hud.gd")
const SHAPE_NAMES: Array[String] = ["CLOUD", "GALAXY", "OCEAN", "ROSE", "HOPF", "LORENZ", "STORM", "BIRD", "TEXT", "CORE"]
const STREAK_DT := 0.022

var t := 0.0
var playing := true
var free_cam := false
var muted := false

var score: RefCounted
var swarm: Node3D
var hud: Control
var camera: Camera3D
var audio: AudioStreamPlayer
var environment: Environment
var post_material: ShaderMaterial
var backdrop_material: ShaderMaterial
var last_state: Dictionary = {}

var _capture_times := PackedFloat32Array()
var _capture_dir := ""
var _capturing := false
var _look := Vector2.ZERO
var _slow_frames := 0
var _frame_count := 0
var _preroll := 4   # frames: let pipelines compile before the clock (and the music) start


func _ready() -> void:
	score = Score.new()
	score.load_file(BASE + "assets/score.json")
	_build_world()
	_build_lens()
	_build_ui()
	_build_audio()
	_parse_args()
	apply_time(t)
	if _capturing:
		playing = false
		_preroll = 0
		_run_capture.call_deferred()


# ------------------------------------------------------------------ building
func _build_world() -> void:
	environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color.BLACK
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_white = 5.0
	environment.glow_enabled = true
	environment.glow_intensity = 0.4
	environment.glow_strength = 1.0
	environment.glow_bloom = 0.0
	environment.glow_hdr_threshold = 0.9
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	for i in range(1, 7):
		environment.set_glow_level(i, 1.0 if i >= 2 else 0.6)
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = environment
	add_child(we)

	camera = Camera3D.new()
	camera.name = "Camera"
	camera.near = 0.05
	camera.far = 500.0
	camera.current = true
	add_child(camera)

	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	backdrop_material = ShaderMaterial.new()
	backdrop_material.shader = load(BASE + "shaders/backdrop.gdshader")
	var backdrop := MeshInstance3D.new()
	backdrop.name = "Backdrop"
	backdrop.mesh = quad
	backdrop_material.render_priority = -100
	backdrop.material_override = backdrop_material
	backdrop.extra_cull_margin = 16384.0
	backdrop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(backdrop)

	swarm = Swarm.new()
	swarm.name = "Swarm"
	add_child(swarm)
	swarm.build()


func _build_lens() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Lens"
	layer.layer = 1
	add_child(layer)
	var rect := ColorRect.new()
	rect.name = "Post"
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post_material = ShaderMaterial.new()
	post_material.shader = load(BASE + "shaders/post.gdshader")
	rect.material = post_material
	layer.add_child(rect)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "UI"
	layer.layer = 2
	add_child(layer)
	hud = Hud.new()
	hud.name = "Hud"
	layer.add_child(hud)
	hud.build()


func _build_audio() -> void:
	audio = AudioStreamPlayer.new()
	audio.name = "Audio"
	audio.stream = load(BASE + "assets/mote.ogg")
	add_child(audio)


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			for s in a.trim_prefix("--shots=").split(",", false):
				_capture_times.append(s.to_float())
			_capturing = _capture_times.size() > 0
		elif a.begins_with("--out="):
			_capture_dir = a.trim_prefix("--out=")
		elif a.begins_with("--start="):
			t = clampf(a.trim_prefix("--start=").to_float(), 0.0, Timeline.DURATION - 1.0)
		elif a == "--mute":
			muted = true
		elif a == "--hud":
			hud.toggle_hud()
		elif a == "--fps-log":
			var timer := Timer.new()
			timer.wait_time = 2.0
			timer.autostart = true
			timer.timeout.connect(func() -> void: print("t=%5.1f fps=%d scale=%.2f" % [t, Engine.get_frames_per_second(), get_viewport().scaling_3d_scale]))
			add_child(timer)


func _run_capture() -> void:
	for ct in _capture_times:
		t = ct
		for i in 5:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s/shot_%06.2f.png" % [_capture_dir, ct])
	get_tree().quit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and audio:
		audio.stop()


# ---------------------------------------------------------------------- clock
func _process(delta: float) -> void:
	if _preroll > 0:
		_preroll -= 1
		if _preroll == 0 and playing and not muted:
			audio.play(t)
		apply_time(t)
		return
	if playing:
		t += delta
		if audio.playing:
			var at := audio.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
			var err := at - t
			if absf(err) < 0.4:
				t += err * 0.12          # the picture follows the sound
			elif t < audio.stream.get_length():
				audio.seek(t)
		if t >= Timeline.DURATION:
			seek(0.0)
	if free_cam:
		_fly(delta)
	apply_time(t)
	_adapt_resolution(delta)


func seek(new_t: float) -> void:
	t = clampf(new_t, 0.0, Timeline.DURATION - 0.05)
	if playing and not muted and not _capturing and audio.stream and t < audio.stream.get_length():
		audio.play(t)


func set_playing(p: bool) -> void:
	playing = p
	if muted or _capturing:
		return
	if p:
		audio.play(t)
	else:
		audio.stop()


## Drop the 3D resolution if the machine cannot keep up (never in movie mode).
func _adapt_resolution(delta: float) -> void:
	_frame_count += 1
	if _capturing or OS.has_feature("movie") or _frame_count < 90:
		return
	_slow_frames = _slow_frames + 1 if delta > 1.0 / 27.0 else maxi(_slow_frames - 2, 0)
	if _slow_frames > 45:
		_slow_frames = 0
		var vp := get_viewport()
		vp.scaling_3d_scale = maxf(0.5, vp.scaling_3d_scale - 0.15)


# -------------------------------------------------------------------- the frame
func apply_time(time: float) -> void:
	var st: Dictionary = Timeline.swarm_state(time, STREAK_DT)
	var pr: Dictionary = Timeline.params(time)
	var pal: Array = Timeline.palette(time)

	var kick: float = Score.pulse(score.kick_t, score.kick_g, time, 7.0)
	var kick_age: float = Score.age(score.kick_t, time)
	var snare: float = Score.pulse(score.snare_t, score.snare_g, time, 9.0)
	var hat: float = Score.pulse(score.hat_t, score.hat_g, time, 16.0)
	var hat_seed := float(Score.last_index(score.hat_t, time))
	var impact := exp(-Score.age(score.impact_t, time) * 2.2)
	var bass: float = score.envelope("low", time)
	var level: float = score.envelope("rms", time)
	var notes: Array[Vector4] = score.recent_notes(time)
	# in the storm the lost bell notes are lightning
	var lightning := 0.0
	if time >= 48.0 and time < 56.0:
		lightning = exp(-notes[0].x * 7.0) * (1.0 - notes[0].w)

	var cam: Dictionary = Timeline.camera(time)
	var exposure := float(st["exposure"]) * (1.0 + 0.2 * level) * (1.0 + 0.9 * impact + 1.0 * lightning)

	swarm.set_param(&"u_time", time)
	swarm.set_param(&"u_dt", STREAK_DT)
	swarm.set_param(&"shape_a", st["shape_a"])
	swarm.set_param(&"shape_b", st["shape_b"])
	swarm.set_param(&"morph", st["morph"])
	swarm.set_param(&"morph_prev", st["morph_prev"])
	swarm.set_param(&"morph_seed", st["seed"])
	swarm.set_param(&"turb", st["turb"])
	swarm.set_param(&"burst", st["burst"])
	swarm.set_param(&"p_sun", pr["p_sun"])
	swarm.set_param(&"p_bloom", pr["p_bloom"])
	swarm.set_param(&"p_core", pr["p_core"])
	swarm.set_param(&"p_flap", pr["p_flap"])
	swarm.set_param(&"dust_shift", pr["dust_shift"])
	swarm.set_param(&"dust_shift_prev", Timeline.dust_shift(time - STREAK_DT))
	swarm.set_param(&"dust_gain", 1.0 + 9.0 * smoothstep(56.0, 58.0, time) * (1.0 - smoothstep(71.0, 73.5, time)))
	swarm.set_param(&"kick", kick)
	swarm.set_param(&"kick_age", kick_age)
	swarm.set_param(&"hat", hat)
	swarm.set_param(&"hat_seed", hat_seed)
	swarm.set_param(&"bass", bass)
	swarm.set_param(&"notes", notes)
	swarm.set_param(&"col_a", pal[0])
	swarm.set_param(&"col_b", pal[1])
	swarm.set_param(&"col_c", pal[2])
	swarm.set_param(&"focus", cam["focus"])
	swarm.set_param(&"aperture", cam["aperture"])
	swarm.material.set_shader_parameter(&"exposure", exposure)
	swarm.mirror_material.set_shader_parameter(&"exposure", exposure * float(st["mirror"]))
	swarm.mirror_instance.visible = float(st["mirror"]) > 0.01
	swarm.set_param(&"floor_y", st["floor"])

	if not free_cam:
		# a little hand-held life, and the kick leans on the lens
		var wob := Vector3(sin(time * 0.83) + 0.5 * sin(time * 2.1), sin(time * 1.07 + 1.3), sin(time * 0.61 + 2.2)) * 0.035
		camera.look_at_from_position((cam["pos"] as Vector3) + wob, cam["target"], Vector3.UP)
		camera.rotate_object_local(Vector3.FORWARD, 0.012 * sin(time * 0.37))
		camera.fov = float(cam["fov"]) + 0.7 * kick + 5.0 * impact

	var horizon := Vector3.ZERO
	if time > 15.4 and time < 33.0:
		horizon = (pal[2] as Vector3) * 0.07 * float(pr["p_sun"]) * (1.0 - smoothstep(31.5, 33.0, time))
	backdrop_material.set_shader_parameter(&"tint_a", pal[3])
	backdrop_material.set_shader_parameter(&"tint_b", pal[4])
	backdrop_material.set_shader_parameter(&"horizon", horizon)
	backdrop_material.set_shader_parameter(&"u_time", time)
	backdrop_material.set_shader_parameter(&"amount", 1.0 + 0.4 * level + 0.1 * lightning)

	var anchor: Vector3 = Timeline.light_anchor(time)
	var rays := 0.0
	var light_uv := Vector2(0.5, 0.5)
	if not camera.is_position_behind(anchor):
		var size := get_viewport().get_visible_rect().size
		light_uv = camera.unproject_position(anchor) / size
		rays = 0.32 + 0.25 * float(pr["p_sun"]) * (1.0 - smoothstep(31.0, 33.0, time)) + 0.3 * impact
	post_material.set_shader_parameter(&"u_time", time)
	post_material.set_shader_parameter(&"fade", Timeline.fade(time))
	post_material.set_shader_parameter(&"flash", 0.22 * impact * impact + 0.06 * lightning)
	post_material.set_shader_parameter(&"fringe", 0.0012 + 0.0035 * snare + 0.007 * impact)
	post_material.set_shader_parameter(&"rays", rays)
	post_material.set_shader_parameter(&"light_uv", light_uv)

	var act: int = Timeline.act_index(time)
	var bb: Vector2i = score.bar_beat(time)
	last_state = {
		"t": time, "act": act, "act_name": Timeline.ACTS[act]["name"], "bar": bb.x, "beat": bb.y,
		"duration": Timeline.DURATION, "paused": not playing, "fps": Engine.get_frames_per_second(),
		"motes": Swarm.COUNT, "shape_a": SHAPE_NAMES[st["shape_a"]], "shape_b": SHAPE_NAMES[st["shape_b"]],
		"morph": st["morph"], "kick": kick, "snare": snare, "hat": hat, "exposure": exposure,
		"env": [bass, score.envelope("mid", time), score.envelope("high", time), level],
	}
	hud.update_view(time, Timeline.caption(time), last_state)


# ------------------------------------------------------------------------ input
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and free_cam and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_look -= event.relative * 0.004
		_look.y = clampf(_look.y, -1.5, 1.5)
		camera.rotation = Vector3(_look.y, _look.x, 0.0)
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key: int = event.keycode
	if key >= KEY_1 and key <= KEY_7:
		seek(float(Timeline.ACTS[key - KEY_1]["t"]))
	elif key == KEY_SPACE:
		set_playing(not playing)
	elif key == KEY_LEFT:
		seek(t - 4.0)
	elif key == KEY_RIGHT:
		seek(t + 4.0)
	elif key == KEY_R:
		seek(0.0)
	elif key == KEY_H:
		hud.toggle_hud()
	elif key == KEY_C:
		free_cam = not free_cam
		_look = Vector2(camera.rotation.y, camera.rotation.x)


func _fly(delta: float) -> void:
	var v := Vector3.ZERO
	if Input.is_key_pressed(KEY_W): v.z -= 1.0
	if Input.is_key_pressed(KEY_S): v.z += 1.0
	if Input.is_key_pressed(KEY_A): v.x -= 1.0
	if Input.is_key_pressed(KEY_D): v.x += 1.0
	if Input.is_key_pressed(KEY_Q): v.y -= 1.0
	if Input.is_key_pressed(KEY_E): v.y += 1.0
	var speed := 18.0 if Input.is_key_pressed(KEY_SHIFT) else 6.0
	camera.translate_object_local(v * speed * delta)
