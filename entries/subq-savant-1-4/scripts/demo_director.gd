extends Node3D

## PHONON BLOOM -- demo director.
##
## Every visual parameter is a pure function of demo time t and the score
## timeline (see compute_state / camera_pose), so seeking, act jumps, pausing
## and the headless test are trivial. The clock is nudged towards the audio
## clock when music is actually playing, keeping image and sound locked.
##
## Dev flags (after "--"):
##   --start=<sec>      start at a given time
##   --shot=<png path>  render a frame and save it, then quit

const TimelineScript := preload("res://entries/subq-savant-1-4/scripts/timeline.gd")
const SKY_SHADER := preload("res://entries/subq-savant-1-4/shaders/sky.gdshader")
const POST_SHADER := preload("res://entries/subq-savant-1-4/shaders/post.gdshader")

const MUSIC_PATH := "res://entries/subq-savant-1-4/assets/audio/bloom.wav"
const TIMELINE_PATH := "res://entries/subq-savant-1-4/assets/audio/timeline.json"
const DURATION := 60.0
const ACT_STARTS: Array[float] = [0.0, 16.0, 32.0, 48.0]

var timeline: RefCounted
var demo_time := 0.0
var paused := false
var free_cam := false
var hud_visible := true
var audio_sync := true
var last_state: Dictionary = {}

@onready var camera: Camera3D = $Camera
@onready var music: AudioStreamPlayer = $Music
@onready var world_env: WorldEnvironment = $WorldEnv
@onready var organism: MeshInstance3D = $Organism
@onready var halo: MultiMeshInstance3D = $Halo
@onready var ground: MeshInstance3D = $Ground
@onready var hud: CanvasLayer = $HUD
@onready var post_rect: ColorRect = $PostFX/Post

var env: Environment
var sky_mat: ShaderMaterial
var post_mat: ShaderMaterial

# free camera
var _fc_yaw := 0.0
var _fc_pitch := 0.0
var _fc_speed := 7.0

# dev flags
var _start := 0.0
var _shot_path := ""
var _shot_frames := 0


func _ready() -> void:
	timeline = TimelineScript.new()
	timeline.load_file(TIMELINE_PATH)
	audio_sync = DisplayServer.get_name() != "headless"
	_build_world()
	_parse_user_args()
	seek(_start)
	if audio_sync and not paused and music.stream:
		music.play(demo_time)


func _build_world() -> void:
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = SKY_SHADER
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.10, 0.12, 0.20)
	env.ambient_light_energy = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 1.05
	env.glow_strength = 1.0
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 0.8
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	var levels := [0.0, 1.0, 1.0, 0.8, 0.6, 0.4, 0.0]
	for lvl in range(7):
		env.set_glow_level(lvl, levels[lvl])
	env.fog_enabled = true
	env.fog_density = 0.006
	env.fog_sky_affect = 0.0
	env.fog_light_color = Color(0.03, 0.10, 0.20)
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.05
	env.adjustment_saturation = 1.15
	world_env.environment = env

	post_mat = ShaderMaterial.new()
	post_mat.shader = POST_SHADER
	post_rect.material = post_mat

	music.stream = load(MUSIC_PATH) if ResourceLoader.exists(MUSIC_PATH) else null
	camera.current = true


func _exit_tree() -> void:
	# release the audio playback before the stream is freed, so shutdown is clean
	if music:
		music.stop()
		music.stream = null


func _parse_user_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--start="):
			_start = arg.trim_prefix("--start=").to_float()
		elif arg.begins_with("--shot="):
			_shot_path = arg.trim_prefix("--shot=")
			paused = true


# ------------------------------------------------------------------ time control
func seek(t: float) -> void:
	demo_time = clampf(t, 0.0, DURATION - 0.001)
	if music and music.stream and audio_sync:
		music.play(demo_time)
		music.stream_paused = paused
	apply_time(demo_time)


func jump_to_act(i: int) -> void:
	seek(ACT_STARTS[clampi(i, 0, ACT_STARTS.size() - 1)] + 0.001)


func set_paused(p: bool) -> void:
	paused = p
	if music:
		music.stream_paused = p


func act_index_at(t: float) -> int:
	var idx := 0
	for i in ACT_STARTS.size():
		if t >= ACT_STARTS[i]:
			idx = i
	return idx


func get_act_index() -> int:
	return act_index_at(demo_time)


func _process(delta: float) -> void:
	if not paused:
		demo_time += delta
		if audio_sync and music.playing:
			var pos := music.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
			if pos > 0.05 and absf(pos - demo_time) < 1.0 and absf(pos - demo_time) > 0.05:
				demo_time = lerpf(demo_time, pos, 0.15)
		if demo_time >= DURATION:
			demo_time = fmod(demo_time, DURATION)
			if audio_sync and music.stream:
				music.play(0.0)
	apply_time(demo_time)
	if free_cam:
		_update_free_cam(delta)
	_take_shot_if_requested()


# ------------------------------------------------------------------ choreography
static func _ss(e0: float, e1: float, x: float) -> float:
	return smoothstep(e0, e1, x)


func _hue_at(t: float) -> float:
	var keys := [
		[0.0, 0.58], [16.0, 0.50], [26.0, 0.72], [32.0, 0.86], [40.0, 0.94],
		[48.0, 0.08], [56.0, 0.12], [60.0, 0.60],
	]
	for i in range(keys.size() - 1):
		var a: Array = keys[i]
		var b: Array = keys[i + 1]
		if t < float(b[0]):
			var u := _ss(float(a[0]), float(b[0]), t)
			var d := float(b[1]) - float(a[1])
			if d > 0.5:
				d -= 1.0
			elif d < -0.5:
				d += 1.0
			return fposmod(float(a[1]) + d * u, 1.0)
	return 0.6


func compute_state(t: float) -> Dictionary:
	var s := {"t": t}
	var act := act_index_at(t)
	s["act"] = act
	s["local_t"] = t - ACT_STARTS[act]

	var rms: float = timeline.env_at(timeline.rms, t)
	var low: float = timeline.env_at(timeline.low, t)
	var mid: float = timeline.env_at(timeline.mid, t)
	var high: float = timeline.env_at(timeline.high, t)
	var kick: float = timeline.pulse(timeline.kicks, t, 4.5)
	var snare: float = timeline.pulse(timeline.snares, t, 6.0)
	var hat: float = timeline.pulse(timeline.hats, t, 9.0)
	var bell: float = timeline.pulse(timeline.bells, t, 1.6)
	var impact: float = timeline.pulse(timeline.impacts, t, 2.0)
	var lead: float = timeline.density(timeline.lead_times, t, 1.5)
	s["rms"] = rms
	s["bass"] = low
	s["mid"] = mid
	s["treble"] = high
	s["kick"] = kick
	s["snare"] = snare
	s["hat"] = hat
	s["bell"] = bell
	s["impact"] = impact
	s["lead"] = lead
	s["energy"] = clampf(rms * 1.1 + kick * 0.35 + impact * 0.5, 0.0, 1.5)

	var bloom := 0.06
	if t < 16.0:
		bloom = lerpf(0.06, 0.20, _ss(1.5, 16.0, t))
	elif t < 32.0:
		bloom = lerpf(0.20, 0.80, _ss(16.0, 30.0, t))
	elif t < 48.0:
		bloom = lerpf(0.80, 1.0, _ss(32.0, 36.0, t))
	else:
		bloom = lerpf(1.0, 0.18, _ss(48.0, 57.0, t))
	s["bloom"] = bloom
	s["dissolve"] = _ss(48.5, 57.0, t) * 0.85 if t >= 48.0 else 0.0

	var hue := _hue_at(t)
	s["color_a"] = Color.from_hsv(hue, 0.72, 1.0)
	s["color_b"] = Color.from_hsv(fposmod(hue + 0.13, 1.0), 0.85, 1.0)

	s["flash"] = clampf(impact * 0.85 + 0.25 * _ss(31.8, 32.2, t) * (1.0 - _ss(32.2, 33.4, t)), 0.0, 1.0)
	s["fade"] = _ss(0.0, 1.4, t) * (1.0 - _ss(58.4, 60.0, t))
	s["hud_alpha"] = clampf(_ss(0.2, 1.2, t) * (1.0 - _ss(57.4, 58.8, t)), 0.0, 1.0)

	var pose := camera_pose(t, kick)
	s["cam_pos"] = pose["pos"]
	s["cam_target"] = pose["target"]
	s["cam_fov"] = pose["fov"]
	return s


func camera_pose(t: float, kick: float) -> Dictionary:
	var pos := Vector3.ZERO
	var target := Vector3(0.0, 0.15, 0.0)
	var fov := 55.0

	if t < 16.0:
		var u := _ss(0.0, 16.0, t)
		var ang := 0.6 + u * 0.5
		var r := lerpf(11.0, 7.4, u)
		pos = Vector3(cos(ang) * r, lerpf(3.4, 1.5, u), sin(ang) * r)
		target = Vector3(0.0, lerpf(0.5, 0.1, u), 0.0)
		fov = lerpf(52.0, 58.0, u)
	elif t < 32.0:
		var u := _ss(16.0, 32.0, t)
		var ang := 1.1 + u * 1.5
		var r := lerpf(7.4, 5.7, u)
		pos = Vector3(cos(ang) * r, lerpf(1.5, 2.4, u), sin(ang) * r)
		fov = lerpf(58.0, 50.0, u)
	elif t < 48.0:
		var u := _ss(32.0, 48.0, t)
		var ang := 2.6 + u * 1.8
		var r := lerpf(5.3, 4.5, u)
		pos = Vector3(cos(ang) * r, lerpf(2.1, 1.15, u), sin(ang) * r)
		fov = lerpf(50.0, 64.0, u)
	else:
		var u := _ss(48.0, 60.0, t)
		var ang := 4.4 + u * 0.9
		var r := lerpf(4.9, 10.5, u)
		pos = Vector3(cos(ang) * r, lerpf(1.2, 3.8, u), sin(ang) * r)
		fov = lerpf(64.0, 56.0, u)

	pos.y += sin(t * 0.31) * 0.16
	var shake := kick * 0.05
	pos += Vector3(sin(t * 77.0), cos(t * 61.0), sin(t * 53.0)) * shake
	return {"pos": pos, "target": target, "fov": fov}


func apply_time(t: float) -> void:
	var s := compute_state(t)
	last_state = s

	if sky_mat:
		sky_mat.set_shader_parameter("time", t)
		sky_mat.set_shader_parameter("nebula_energy", 0.32 + float(s["energy"]) * 0.42)
		sky_mat.set_shader_parameter("nebula_color_a", (s["color_a"] as Color).darkened(0.30))
		sky_mat.set_shader_parameter("nebula_color_b", (s["color_b"] as Color).darkened(0.22))

	if post_mat:
		post_mat.set_shader_parameter("time", t)
		post_mat.set_shader_parameter("aberration", 0.0012 + float(s["kick"]) * 0.004 + float(s["impact"]) * 0.008)
		post_mat.set_shader_parameter("flash", s["flash"])
		post_mat.set_shader_parameter("fade", s["fade"])
		post_mat.set_shader_parameter("energy", s["energy"])

	if camera and not free_cam:
		camera.position = s["cam_pos"]
		var target: Vector3 = s["cam_target"]
		if camera.position.distance_to(target) > 0.01:
			camera.look_at(target, Vector3.UP)
		camera.fov = s["cam_fov"]

	if organism and organism.has_method("apply"):
		organism.apply(s)
	if halo and halo.has_method("apply"):
		halo.apply(s)
	if ground and ground.has_method("apply"):
		ground.apply(s)
	if hud and hud.has_method("apply"):
		hud.apply(t, s, timeline)
	if hud:
		hud.visible = hud_visible


# ------------------------------------------------------------------ input
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.keycode
		if key == KEY_1 or key == KEY_KP_1:
			jump_to_act(0)
		elif key == KEY_2 or key == KEY_KP_2:
			jump_to_act(1)
		elif key == KEY_3 or key == KEY_KP_3:
			jump_to_act(2)
		elif key == KEY_4 or key == KEY_KP_4:
			jump_to_act(3)
		elif key == KEY_SPACE:
			set_paused(not paused)
		elif key == KEY_H:
			hud_visible = not hud_visible
		elif key == KEY_R:
			seek(0.0)
		elif key == KEY_C:
			set_free_cam(not free_cam)
		elif key == KEY_LEFT:
			seek(demo_time - 5.0)
		elif key == KEY_RIGHT:
			seek(demo_time + 5.0)
	elif event is InputEventMouseMotion and free_cam and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_fc_yaw -= event.relative.x * 0.0025
		_fc_pitch = clampf(_fc_pitch - event.relative.y * 0.0025, -1.45, 1.45)


func set_free_cam(on: bool) -> void:
	free_cam = on
	if on:
		var target: Vector3 = last_state.get("cam_target", Vector3.ZERO)
		var dir := (target - camera.position).normalized()
		_fc_yaw = atan2(-dir.x, -dir.z)
		_fc_pitch = asin(clampf(dir.y, -1.0, 1.0))
		if DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		if DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _update_free_cam(delta: float) -> void:
	var basis := Basis.from_euler(Vector3(_fc_pitch, _fc_yaw, 0.0))
	var move := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W):
		move -= basis.z
	if Input.is_physical_key_pressed(KEY_S):
		move += basis.z
	if Input.is_physical_key_pressed(KEY_A):
		move -= basis.x
	if Input.is_physical_key_pressed(KEY_D):
		move += basis.x
	if Input.is_physical_key_pressed(KEY_E):
		move += basis.y
	if Input.is_physical_key_pressed(KEY_Q):
		move -= basis.y
	var speed := _fc_speed
	if Input.is_physical_key_pressed(KEY_SHIFT):
		speed *= 3.0
	if move.length() > 0.001:
		camera.position += move.normalized() * speed * delta
	camera.rotation = Vector3(_fc_pitch, _fc_yaw, 0.0)


# ------------------------------------------------------------------ dev screenshots
func _take_shot_if_requested() -> void:
	if _shot_path == "":
		return
	_shot_frames += 1
	if _shot_frames == 14:
		_capture_shot()
	elif _shot_frames == 24:
		get_tree().quit(0)


func _capture_shot() -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img:
		img.save_png(_shot_path)
