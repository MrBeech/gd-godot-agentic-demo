extends Node3D

const BASE := "res://entries/Big Pickle/"
const DURATION := 72.0
const ACT_LENGTH := 18.0

var demo_time: float = 0.0
var current_act: int = 0
var paused: bool = false
var free_cam: bool = false
var hud_visible: bool = true

var _timeline: RefCounted
var _audio: AudioStreamPlayer
var _camera: Camera3D
var _cam_pivot: Node3D
var _hud: CanvasLayer
var _hud_label: Label
var _hud_bar: ColorRect
var _hud_bar_bg: ColorRect
var _sea: MeshInstance3D
var _sea_mat: ShaderMaterial
var _sun: MeshInstance3D
var _sun_mat: ShaderMaterial
var _sky: MeshInstance3D
var _sky_mat: ShaderMaterial
var _post_mat: ShaderMaterial
var _spray: MultiMeshInstance3D
var _spray_mat: ShaderMaterial
var _spray_count: int = 500
var _spray_data: Array[Vector3] = [] # base positions
var _spray_phase: Array[float] = []
var _env: WorldEnvironment

# camera state for free cam
var _cam_yaw: float = 0.0
var _cam_pitch: float = -0.15
var _cam_pos: Vector3 = Vector3(0, 3.5, 12)
var _mouse_look: bool = false

# expose for tests
var spray: MultiMeshInstance3D:
	get: return _spray
var sea_mesh: MeshInstance3D:
	get: return _sea
var sun_mesh: MeshInstance3D:
	get: return _sun
var camera: Camera3D:
	get: return _camera
var hud: CanvasLayer:
	get: return _hud


func _ready() -> void:
	_load_timeline()
	_build_world()
	_build_camera()
	_build_hud()
	_build_post()
	_setup_audio()
	seek_to(0.0)


func _load_timeline() -> void:
	var script: Script = load(BASE + "scripts/timeline.gd")
	_timeline = script.new() as RefCounted
	_timeline.call("load_file", BASE + "assets/audio/timeline.json")


func _build_world() -> void:
	# Environment
	_env = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.0, 0.05)
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_strength = 0.9
	env.glow_bloom = 0.15
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.fog_enabled = true
	env.fog_light_color = Color(0.25, 0.05, 0.25)
	env.fog_density = 0.002
	_env.environment = env
	add_child(_env)

	# Sky dome
	_sky = MeshInstance3D.new()
	_sky.name = "SkyDome"
	var sphere := SphereMesh.new()
	sphere.radius = 80.0
	sphere.height = 80.0
	sphere.radial_segments = 32
	sphere.rings = 16
	_sky.mesh = sphere
	_sky.position = Vector3(0, 10, -10)
	_sky_mat = ShaderMaterial.new()
	_sky_mat.shader = load(BASE + "shaders/sky.gdshader")
	_sky.material_override = _sky_mat
	add_child(_sky)

	# Sun
	var wb: Script = load(BASE + "scripts/world_builder.gd")
	_sun = wb.call("build_sun", 5.5, 64) as MeshInstance3D
	_sun.name = "Sun"
	_sun.position = Vector3(0.0, 4.5, -30.0)
	_sun_mat = ShaderMaterial.new()
	_sun_mat.shader = load(BASE + "shaders/sun.gdshader")
	_sun.material_override = _sun_mat
	add_child(_sun)

	# Sun stripes (cutout bars)
	var stripes: Node3D = wb.call("build_sun_stripes", 8) as Node3D
	stripes.position = _sun.position + Vector3(0, 0, 0.1)
	add_child(stripes)

	# Horizon glow
	var glow := wb.call("build_horizon_glow") as MeshInstance3D
	glow.position = Vector3(0.0, 2.0, -29.0)
	var glow_mat := StandardMaterial3D.new()
	glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow_mat.albedo_color = Color(1.0, 0.25, 0.4, 1.0)
	glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow_mat.albedo_color.a = 0.18
	var glow_tex := GradientTexture2D.new()
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.25, 0.4, 0.0))
	grad.add_point(0.5, Color(1.0, 0.25, 0.4, 1.0))
	grad.set_color(grad.get_point_count() - 1, Color(1.0, 0.25, 0.4, 0.0))
	glow_tex.gradient = grad
	glow_tex.fill_from = Vector2(0.5, 0.0)
	glow_tex.fill_to = Vector2(0.5, 1.0)
	glow_mat.albedo_texture = glow_tex
	glow.material_override = glow_mat
	add_child(glow)

	# Mountains
	var mountains: MeshInstance3D = wb.call("build_mountains", 42) as MeshInstance3D
	add_child(mountains)

	# Sea
	_sea = wb.call("build_sea", 140.0, 140.0, 140) as MeshInstance3D
	_sea.position = Vector3(0.0, -0.2, -10.0)
	_sea_mat = ShaderMaterial.new()
	_sea_mat.shader = load(BASE + "shaders/sea.gdshader")
	_sea.material_override = _sea_mat
	add_child(_sea)

	# Backdrop light
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-20, 0, 0)
	light.light_color = Color(1.0, 0.5, 0.7)
	light.light_energy = 0.25
	add_child(light)

	_build_spray()


func _build_spray() -> void:
	_spray = MultiMeshInstance3D.new()
	_spray.name = "Spray"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.instance_count = _spray_count
	var q := QuadMesh.new()
	q.size = Vector2(0.12, 0.12)
	mm.mesh = q
	_spray.multimesh = mm
	_spray_mat = ShaderMaterial.new()
	_spray_mat.shader = load(BASE + "shaders/particle.gdshader")
	_spray.material_override = _spray_mat
	add_child(_spray)

	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	_spray_data.resize(_spray_count)
	_spray_phase.resize(_spray_count)
	for i in range(_spray_count):
		var x := rng.randf_range(-30.0, 30.0)
		var z := rng.randf_range(-25.0, 10.0)
		var y := rng.randf_range(0.2, 3.0)
		_spray_data[i] = Vector3(x, y, z)
		_spray_phase[i] = rng.randf_range(0.0, TAU)
		# initialize transforms
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.2), Vector3(x, y, z)))
		mm.set_instance_color(i, Color(0.2, 0.9, 1.0, 0.6))


func _build_camera() -> void:
	_cam_pivot = Node3D.new()
	_cam_pivot.name = "CamPivot"
	add_child(_cam_pivot)
	_camera = Camera3D.new()
	_camera.name = "Camera"
	_camera.current = true
	_camera.fov = 60.0
	_camera.near = 0.05
	_camera.far = 200.0
	_cam_pivot.add_child(_camera)
	_camera.position = Vector3(0, 3.5, 12)
	_camera.look_at(Vector3(0, 3.0, -20), Vector3.UP)
	_cam_pos = _camera.global_position


func _build_hud() -> void:
	_hud = CanvasLayer.new()
	_hud.name = "HUD"
	add_child(_hud)

	_hud_bar_bg = ColorRect.new()
	_hud_bar_bg.name = "BarBG"
	_hud_bar_bg.color = Color(1, 1, 1, 0.15)
	_hud_bar_bg.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_hud_bar_bg.offset_top = -6
	_hud_bar_bg.offset_bottom = 0
	_hud.add_child(_hud_bar_bg)

	_hud_bar = ColorRect.new()
	_hud_bar.name = "Bar"
	_hud_bar.color = Color(1.0, 0.35, 0.8, 0.9)
	_hud_bar.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_hud_bar.offset_top = -6
	_hud_bar.offset_bottom = 0
	_hud_bar.offset_right = 0
	_hud.add_child(_hud_bar)

	_hud_label = Label.new()
	_hud_label.name = "Label"
	_hud_label.position = Vector2(16, 12)
	_hud_label.add_theme_font_size_override("font_size", 16)
	_hud_label.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0, 0.95))
	_hud_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_hud_label.add_theme_constant_override("shadow_offset_x", 1)
	_hud_label.add_theme_constant_override("shadow_offset_y", 1)
	_hud_label.text = "NEON // TIDE"
	_hud.add_child(_hud_label)


func _build_post() -> void:
	var layer := CanvasLayer.new()
	layer.name = "PostLayer"
	add_child(layer)
	var rect := ColorRect.new()
	rect.name = "PostRect"
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_post_mat = ShaderMaterial.new()
	_post_mat.shader = load(BASE + "shaders/post.gdshader")
	rect.material = _post_mat
	layer.add_child(rect)


func _setup_audio() -> void:
	var stream: AudioStream = load(BASE + "assets/audio/neon_tide.wav") as AudioStream
	if stream == null:
		return
	# Don't auto-play in headless; demo still runs.
	if DisplayServer.get_name() == "headless":
		return
	_audio = AudioStreamPlayer.new()
	_audio.name = "Audio"
	_audio.stream = stream
	_audio.volume_db = -2.0
	add_child(_audio)
	_audio.play(0.0)


func _process(delta: float) -> void:
	if not paused:
		demo_time += delta
		if demo_time >= DURATION:
			demo_time = DURATION
			paused = true
	_update_state()
	_update_visuals()
	_update_hud()


func _update_state() -> void:
	if _timeline == null:
		current_act = clampi(int(floor(demo_time / ACT_LENGTH)), 0, 3)
		return
	current_act = int(_timeline.call("act_index", demo_time))


func _update_visuals() -> void:
	var t := clampf(demo_time, 0.0, DURATION)
	var rms := _sample("rms_at", t)
	var low := _sample("low_at", t)
	var mid := _sample("mid_at", t)
	var high := _sample("high_at", t)
	var kick_p := _pulse("kicks", t, 0.18)
	var snare_p := _pulse("snares", t, 0.12)
	var impact_p := _pulse("impacts", t, 0.8)

	# Sea
	if _sea_mat:
		_sea_mat.set_shader_parameter("time", t)
		_sea_mat.set_shader_parameter("beat_pulse", maxf(kick_p, impact_p * 0.8))
		_sea_mat.set_shader_parameter("wave_amp", 0.18 + low * 0.45 + kick_p * 0.15)
		_sea_mat.set_shader_parameter("speed", 0.8 + float(current_act) * 0.25 + mid * 0.3)

	# Sun
	if _sun:
		var sun_y := 4.5 + sin(t * 0.08) * 0.4 + float(current_act) * 0.05
		_sun.position.y = sun_y
		_sun.scale = Vector3.ONE * (1.0 + kick_p * 0.03 + low * 0.02)
	if _sun_mat:
		_sun_mat.set_shader_parameter("pulse", kick_p * 0.8 + impact_p)
		_sun_mat.set_shader_parameter("stripe_speed", 0.12 + mid * 0.2)

	# Sky
	if _sky_mat:
		_sky_mat.set_shader_parameter("time", t)
		_sky_mat.set_shader_parameter("glow_strength", 0.8 + rms * 0.8 + impact_p * 0.5)

	# Environment
	if _env and _env.environment:
		_env.environment.glow_intensity = 0.75 + rms * 0.7 + kick_p * 0.25
		_env.environment.glow_strength = 0.85 + mid * 0.3
		_env.environment.fog_density = 0.0015 + (1.0 - float(current_act) / 3.0) * 0.001

	# Spray particles
	_update_spray(t, low, high, kick_p)

	# Camera
	if not free_cam:
		_apply_camera(t, kick_p, impact_p)
	else:
		_apply_free_cam()

	# Post
	if _post_mat:
		_post_mat.set_shader_parameter("beat", kick_p * 0.7 + snare_p * 0.2)
		_post_mat.set_shader_parameter("aberration", 0.6 + high * 0.8 + impact_p * 0.8)
		_post_mat.set_shader_parameter("vignette", 0.4 + (1.0 - rms) * 0.2)


func _update_spray(t: float, low: float, high: float, kick_p: float) -> void:
	if _spray == null or _spray.multimesh == null:
		return
	var mm := _spray.multimesh
	var visible_count := int(lerpf(80.0, float(_spray_count), clampf((t / 10.0), 0.0, 1.0)))
	# Act 4 fades out
	if current_act == 3:
		var act_t := (t - 54.0) / 18.0
		visible_count = int(lerpf(float(_spray_count), 120.0, clampf(act_t, 0.0, 1.0)))
	for i in range(_spray_count):
		var base := _spray_data[i]
		var phase := _spray_phase[i]
		var y := base.y + sin(t * 1.2 + phase) * (0.25 + low * 0.5) + kick_p * 0.3
		var x := base.x + sin(t * 0.25 + phase * 1.3) * 0.6
		var z := base.z + cos(t * 0.18 + phase) * 0.4
		var s := 0.08 + high * 0.06 + (0.04 if i < visible_count else 0.0)
		if i >= visible_count:
			s = 0.001
		var tr := Transform3D(Basis.IDENTITY.scaled(Vector3(s, s, s)), Vector3(x, y, z))
		mm.set_instance_transform(i, tr)
		var alpha := clampf(0.25 + high * 0.7, 0.0, 1.0)
		if i >= visible_count:
			alpha = 0.0
		var col := Color(0.2 + high * 0.3, 0.8, 1.0, alpha)
		if i % 3 == 0:
			col = Color(1.0, 0.35, 0.8, alpha)
		mm.set_instance_color(i, col)
	if _spray_mat:
		_spray_mat.set_shader_parameter("intensity", 1.0 + high * 1.2 + kick_p * 0.8)


func _apply_camera(t: float, kick_p: float, impact_p: float) -> void:
	# Camera paths per act
	var p := Vector3.ZERO
	var look := Vector3(0, 3.0, -20)
	if t < 18.0:
		var a := t / 18.0
		p = _catmull(a, [
			Vector3(-10.0, 2.2, 14.0),
			Vector3(-4.0, 2.8, 10.0),
			Vector3(3.0, 3.2, 9.0),
			Vector3(7.0, 2.6, 12.0)
		])
		look = Vector3(0.0, 3.5, -24.0)
	elif t < 36.0:
		var a := (t - 18.0) / 18.0
		p = _catmull(a, [
			Vector3(6.0, 2.0, 8.0),
			Vector3(2.0, 2.4, 6.5),
			Vector3(-2.0, 1.8, 7.0),
			Vector3(-6.0, 2.6, 9.0)
		])
		look = Vector3(0.0, 3.5, -22.0)
	elif t < 54.0:
		var a := (t - 36.0) / 18.0
		p = _catmull(a, [
			Vector3(-5.0, 1.6, 6.0),
			Vector3(0.0, 2.2, 4.5),
			Vector3(5.0, 1.5, 6.0),
			Vector3(0.0, 3.5, 10.0)
		])
		look = Vector3(0.0, 4.0 + sin(t * 0.6) * 0.3, -20.0)
	else:
		var a := (t - 54.0) / 18.0
		p = _catmull(a, [
			Vector3(0.0, 3.2, 10.0),
			Vector3(1.5, 4.0, 13.0),
			Vector3(-1.0, 5.0, 16.0),
			Vector3(0.0, 6.0, 20.0)
		])
		look = Vector3(0.0, 4.5, -24.0)

	# beat shake
	var shake := kick_p * 0.06 + impact_p * 0.08
	p += Vector3(sin(t * 27.0) * shake, cos(t * 31.0) * shake * 0.6, 0.0)
	_camera.global_position = p
	_camera.look_at(look, Vector3.UP)
	_cam_pos = p
	# update yaw/pitch for free-cam continuity
	var forward := (look - p).normalized()
	_cam_yaw = atan2(-forward.x, -forward.z)
	_cam_pitch = asin(clampf(forward.y, -0.99, 0.99))


func _catmull(a: float, pts: Array) -> Vector3:
	# 4-point Catmull-Rom, a in 0..1
	var p0: Vector3 = pts[0]
	var p1: Vector3 = pts[1]
	var p2: Vector3 = pts[2]
	var p3: Vector3 = pts[3]
	var t := clampf(a, 0.0, 1.0)
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)


func _apply_free_cam() -> void:
	var dir := Vector3(
		-sin(_cam_yaw) * cos(_cam_pitch),
		sin(_cam_pitch),
		-cos(_cam_yaw) * cos(_cam_pitch)
	)
	_camera.global_position = _cam_pos
	_camera.look_at(_cam_pos + dir, Vector3.UP)


func _sample(method_name: String, t: float) -> float:
	if _timeline == null:
		return 0.0
	return float(_timeline.call(method_name, t))


func _pulse(field: String, t: float, decay: float) -> float:
	if _timeline == null:
		return 0.0
	var events: PackedFloat32Array = _timeline.get(field)
	return float(_timeline.call("pulse", events, t, decay))


func seek_to(t: float) -> void:
	demo_time = clampf(t, 0.0, DURATION)
	_update_state()
	_update_visuals()
	_update_hud()
	if _audio and _audio.playing:
		_audio.seek(demo_time)


func jump_to_act(idx: int) -> void:
	var target := clampi(idx, 0, 3) * ACT_LENGTH
	seek_to(target)


func _update_hud() -> void:
	if _hud_label:
		var name := "ACT"
		if _timeline:
			name = str(_timeline.call("act_name", demo_time))
		_hud_label.text = "NEON // TIDE  |  %s  |  %05.2fs / %02ds  |  [1-4] Act  [Space] Pause  [C] Free-Cam  [H] HUD  [R] Restart" % [name, demo_time, int(DURATION)]
		_hud_label.visible = hud_visible
	if _hud_bar:
		_hud_bar.visible = hud_visible
		var w := get_viewport().get_visible_rect().size.x
		_hud_bar.offset_right = w * clampf(demo_time / DURATION, 0.0, 1.0)
	if _hud_bar_bg:
		_hud_bar_bg.visible = hud_visible


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE:
				paused = not paused
				if _audio:
					_audio.stream_paused = paused
			KEY_H:
				hud_visible = not hud_visible
				_update_hud()
			KEY_C:
				free_cam = not free_cam
				if free_cam:
					_cam_pos = _camera.global_position
			KEY_R:
				paused = false
				seek_to(0.0)
				if _audio:
					_audio.stop()
					_audio.play(0.0)
			KEY_1:
				jump_to_act(0)
			KEY_2:
				jump_to_act(1)
			KEY_3:
				jump_to_act(2)
			KEY_4:
				jump_to_act(3)
			KEY_LEFT:
				seek_to(demo_time - 4.0)
			KEY_RIGHT:
				seek_to(demo_time + 4.0)
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_mouse_look = event.pressed
	if event is InputEventMouseMotion and _mouse_look and free_cam:
		_cam_yaw -= event.relative.x * 0.0035
		_cam_pitch = clampf(_cam_pitch - event.relative.y * 0.0035, -1.4, 1.4)

	# free cam movement
	if free_cam and event is InputEventKey:
		# handled in process via Input; nothing here
		pass


func _physics_process(delta: float) -> void:
	if not free_cam:
		return
	var speed := 8.0
	if Input.is_key_pressed(KEY_SHIFT):
		speed = 18.0
	var forward := Vector3(-sin(_cam_yaw), 0.0, -cos(_cam_yaw))
	var right := Vector3(cos(_cam_yaw), 0.0, -sin(_cam_yaw))
	var move := Vector3.ZERO
	if Input.is_key_pressed(KEY_W):
		move += forward
	if Input.is_key_pressed(KEY_S):
		move -= forward
	if Input.is_key_pressed(KEY_D):
		move += right
	if Input.is_key_pressed(KEY_A):
		move -= right
	if Input.is_key_pressed(KEY_E):
		move += Vector3.UP
	if Input.is_key_pressed(KEY_Q):
		move -= Vector3.UP
	if move.length() > 0.001:
		_cam_pos += move.normalized() * speed * delta
