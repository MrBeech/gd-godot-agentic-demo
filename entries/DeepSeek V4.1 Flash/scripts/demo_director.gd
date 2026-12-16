extends Node3D

## HANAMI // NOCTURNE -- a 75 second audio-visual nocturne in four acts.
## Everything on screen is a pure function of demo_time fed by the
## sample-accurate timeline from pipeline/compose_hanami.py.

const BASE := "res://entries/DeepSeek V4.1 Flash/"
const DURATION_SEC := 75.0
const ACT_LENGTH_SEC := 18.75
const ACT_COUNT := 4
const TIMELINE_PATH := BASE + "assets/audio/timeline.json"
const SCORE_PATH := BASE + "assets/audio/hanami_score.wav"
const SKY_SHADER_PATH := BASE + "shaders/night_sky.gdshader"
const POST_SHADER_PATH := BASE + "shaders/post_hanami.gdshader"

const TimelineScript := preload(BASE + "scripts/timeline.gd")
const WorldBuilder := preload(BASE + "scripts/world_builder.gd")
const PetalFieldScript := preload(BASE + "scripts/petal_field.gd")
const HudScript := preload(BASE + "scripts/hud.gd")

const ACT_NAMES := ["MOONRISE", "BLOOM", "PETAL STORM", "REQUIEM"]
const ACT_SUBTITLES := [
	"the moon wakes over still water",
	"every branch remembers the light",
	"ten thousand petals take the wind",
	"one last blossom settles on the sea",
]

const PALETTES := [
	{
		"zenith": Color(0.018, 0.028, 0.085), "horizon": Color(0.070, 0.110, 0.240),
		"glow": Color(0.18, 0.28, 0.48), "moon": Color(0.95, 0.92, 0.82),
		"accent": Color(0.55, 0.72, 1.0), "accent_b": Color(1.0, 0.80, 0.62),
		"nadir": Color(0.012, 0.028, 0.060), "water_horizon": Color(0.080, 0.130, 0.280),
		"fog": Color(0.050, 0.075, 0.160), "lantern_a": Color(1.0, 0.66, 0.34),
		"lantern_b": Color(1.0, 0.44, 0.40), "tint": Color(1.0, 1.0, 1.0),
		"flash": Color(0.85, 0.90, 1.0), "petal_glow": 0.42, "aurora": 0.10,
		"clouds": 0.55, "fog_density": 0.0055,
	},
	{
		"zenith": Color(0.036, 0.022, 0.105), "horizon": Color(0.160, 0.085, 0.250),
		"glow": Color(0.42, 0.20, 0.46), "moon": Color(1.0, 0.88, 0.87),
		"accent": Color(1.0, 0.52, 0.72), "accent_b": Color(1.0, 0.82, 0.68),
		"nadir": Color(0.020, 0.022, 0.065), "water_horizon": Color(0.150, 0.085, 0.240),
		"fog": Color(0.080, 0.055, 0.150), "lantern_a": Color(1.0, 0.68, 0.38),
		"lantern_b": Color(1.0, 0.42, 0.58), "tint": Color(1.0, 0.985, 1.0),
		"flash": Color(1.0, 0.86, 0.92), "petal_glow": 0.72, "aurora": 0.52,
		"clouds": 0.50, "fog_density": 0.0060,
	},
	{
		"zenith": Color(0.048, 0.010, 0.082), "horizon": Color(0.210, 0.040, 0.180),
		"glow": Color(0.52, 0.10, 0.32), "moon": Color(1.0, 0.66, 0.62),
		"accent": Color(1.0, 0.36, 0.60), "accent_b": Color(0.45, 0.95, 0.90),
		"nadir": Color(0.026, 0.010, 0.048), "water_horizon": Color(0.190, 0.045, 0.150),
		"fog": Color(0.095, 0.028, 0.090), "lantern_a": Color(1.0, 0.58, 0.34),
		"lantern_b": Color(1.0, 0.30, 0.52), "tint": Color(1.0, 0.98, 1.0),
		"flash": Color(1.0, 0.74, 0.84), "petal_glow": 0.60, "aurora": 0.82,
		"clouds": 0.45, "fog_density": 0.0058,
	},
	{
		"zenith": Color(0.020, 0.030, 0.078), "horizon": Color(0.100, 0.125, 0.245),
		"glow": Color(0.24, 0.30, 0.46), "moon": Color(1.0, 0.95, 0.88),
		"accent": Color(0.62, 0.78, 1.0), "accent_b": Color(1.0, 0.86, 0.70),
		"nadir": Color(0.013, 0.024, 0.055), "water_horizon": Color(0.100, 0.130, 0.260),
		"fog": Color(0.050, 0.065, 0.145), "lantern_a": Color(1.0, 0.72, 0.46),
		"lantern_b": Color(1.0, 0.55, 0.60), "tint": Color(0.98, 0.99, 1.03),
		"flash": Color(0.90, 0.94, 1.0), "petal_glow": 0.55, "aurora": 0.26,
		"clouds": 0.60, "fog_density": 0.0058,
	},
]

const CAM_POS_KEYS := [
	[0.0, Vector3(3.4, 1.15, 15.0)],
	[9.0, Vector3(1.2, 1.55, 8.5)],
	[18.75, Vector3(-0.4, 2.10, 1.0)],
	[22.0, Vector3(0.4, 2.55, -5.0)],
	[25.0, Vector3(1.8, 2.95, -9.0)],
	[27.8, Vector3(2.6, 3.35, -11.4)],
	[30.8, Vector3(0.8, 3.95, -12.2)],
	[34.0, Vector3(-1.6, 4.80, -12.4)],
	[37.5, Vector3(-1.0, 5.60, -14.5)],
	[41.0, Vector3(2.6, 6.80, -12.2)],
	[44.5, Vector3(3.4, 8.20, -6.0)],
	[48.0, Vector3(-0.8, 9.40, -0.2)],
	[51.5, Vector3(-8.0, 10.40, 2.4)],
	[54.5, Vector3(-16.5, 10.20, 2.2)],
	[56.25, Vector3(-23.0, 9.80, -3.0)],
	[60.5, Vector3(-17.0, 9.40, 8.5)],
	[65.5, Vector3(-5.0, 8.00, 17.5)],
	[70.5, Vector3(2.8, 6.40, 22.5)],
	[75.0, Vector3(3.6, 6.80, 24.0)],
]
const CAM_TARGET_KEYS := [
	[0.0, Vector3(0.0, 5.6, -16.0)],
	[9.0, Vector3(0.0, 5.8, -16.0)],
	[18.75, Vector3(-1.0, 5.9, -16.5)],
	[22.0, Vector3(0.0, 5.5, -16.0)],
	[25.0, Vector3(-1.0, 5.6, -16.2)],
	[27.8, Vector3(-5.5, 7.2, -13.0)],
	[30.8, Vector3(-9.8, 8.8, -9.6)],
	[34.0, Vector3(-10.6, 9.2, -8.2)],
	[37.5, Vector3(-10.6, 9.4, -8.0)],
	[41.0, Vector3(-10.6, 9.4, -8.0)],
	[44.5, Vector3(-10.6, 9.4, -8.0)],
	[48.0, Vector3(-10.6, 9.5, -8.1)],
	[51.5, Vector3(-10.8, 9.4, -8.0)],
	[54.5, Vector3(-10.8, 9.2, -8.0)],
	[56.25, Vector3(-10.8, 9.2, -8.2)],
	[60.5, Vector3(-6.5, 7.6, -12.0)],
	[65.5, Vector3(0.0, 5.6, -16.0)],
	[70.5, Vector3(0.0, 5.4, -16.0)],
	[75.0, Vector3(0.0, 5.5, -16.0)],
]
const CAM_FOV_KEYS := [
	[0.0, Vector3(58.0, 0.0, 0.0)],
	[18.75, Vector3(55.0, 0.0, 0.0)],
	[26.0, Vector3(60.0, 0.0, 0.0)],
	[28.5, Vector3(62.0, 0.0, 0.0)],
	[37.5, Vector3(56.0, 0.0, 0.0)],
	[56.25, Vector3(58.0, 0.0, 0.0)],
	[65.5, Vector3(63.0, 0.0, 0.0)],
	[75.0, Vector3(64.0, 0.0, 0.0)],
]

# --- public state (also inspected by test_entry.gd) --------------------------
var demo_time := 0.0
var paused := false
var free_cam := false
var ended := false
var current_act := 0
var petals: Node3D
var motes: Node3D
var torii_gate: Node3D
var blossom_tree: Node3D
var water_mesh: MeshInstance3D
var hud: CanvasLayer
var camera: Camera3D

# --- internals ---------------------------------------------------------------
var _timeline
var _audio: AudioStreamPlayer
var _audio_started := false
var _audio_warmup := 0
var _env: Environment
var _sky_mat: ShaderMaterial
var _water_mat: ShaderMaterial
var _petal_mat: ShaderMaterial
var _mote_mat: ShaderMaterial
var _post_mat: ShaderMaterial
var _lantern_mat: ShaderMaterial
var _world: Dictionary
var _torii: Dictionary
var _tree: Dictionary
var _toro: Dictionary
var _lanterns: Dictionary
var _petal_field: Node3D
var _post_layer: CanvasLayer
var _post_rect: ColorRect
var _moon_light: DirectionalLight3D
var _fill_light: DirectionalLight3D
var _canopy_light: OmniLight3D
var _free_pos := Vector3.ZERO
var _free_yaw := 0.0
var _free_pitch := 0.0
var _storm := 0.0
var _calm := 0.0


func _ready() -> void:
	_timeline = TimelineScript.new()
	if not _timeline.load_file(TIMELINE_PATH):
		push_error("HANAMI: could not load timeline: " + TIMELINE_PATH)
	_build_world()
	_build_camera()
	_build_post()
	_build_hud()
	_build_audio()
	_apply_time(0.0)


func _exit_tree() -> void:
	if _audio and _audio.playing:
		_audio.stop()


# ----------------------------------------------------------------------------
# construction
# ----------------------------------------------------------------------------

func _build_world() -> void:
	_world = WorldBuilder.build_environment(self, load(SKY_SHADER_PATH))
	_env = _world["environment"]
	_sky_mat = _world["sky_material"]
	_moon_light = _world["moon_light"]
	_fill_light = _world["fill_light"]

	WorldBuilder.build_mountains(self)

	var water := WorldBuilder.build_water(self)
	_water_mat = water["material"]
	water_mesh = water["mesh"]

	_torii = WorldBuilder.build_torii(self)
	torii_gate = _torii["gate"]

	_tree = WorldBuilder.build_tree(self)
	blossom_tree = _tree["tree"]
	_canopy_light = _tree["canopy_light"]

	_toro = WorldBuilder.build_toro(self)
	WorldBuilder.build_rocks(self)

	_lanterns = WorldBuilder.build_floating_lanterns(self)
	_lantern_mat = _lanterns["material"]

	_petal_field = PetalFieldScript.new()
	_petal_field.name = "ParticleLayers"
	add_child(_petal_field)
	_petal_field.build()
	petals = _petal_field.petals
	motes = _petal_field.motes
	_petal_mat = _petal_field.petal_material
	_mote_mat = _petal_field.mote_material


func _build_camera() -> void:
	camera = Camera3D.new()
	camera.name = "NocturneCamera"
	camera.current = true
	camera.fov = 58.0
	camera.near = 0.08
	camera.far = 700.0
	add_child(camera)
	_apply_camera_time(0.0, 0.0)


func _build_post() -> void:
	_post_layer = CanvasLayer.new()
	_post_layer.name = "PostLayer"
	_post_layer.layer = 30
	add_child(_post_layer)
	_post_rect = ColorRect.new()
	_post_rect.name = "PostProcess"
	_post_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_post_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_post_mat = ShaderMaterial.new()
	_post_mat.shader = load(POST_SHADER_PATH)
	_post_mat.set_shader_parameter("u_fade", 0.0)
	_post_mat.set_shader_parameter("u_flash", 0.0)
	_post_rect.material = _post_mat
	_post_layer.add_child(_post_rect)


func _build_hud() -> void:
	hud = HudScript.new()
	hud.name = "HanamiHud"
	add_child(hud)


func _build_audio() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if not ResourceLoader.exists(SCORE_PATH):
		return
	_audio = AudioStreamPlayer.new()
	_audio.name = "HanamiScore"
	_audio.stream = load(SCORE_PATH)
	_audio.volume_db = -1.0
	add_child(_audio)


# ----------------------------------------------------------------------------
# frame loop
# ----------------------------------------------------------------------------

func _process(delta: float) -> void:
	if free_cam:
		_process_free_camera(delta)
	if paused:
		return
	if not ended:
		demo_time = minf(DURATION_SEC, demo_time + delta)
		if demo_time >= DURATION_SEC:
			ended = true
	_apply_time(demo_time)
	if _audio:
		if not _audio_started:
			_audio_warmup += 1
			if _audio_warmup >= 20:
				_audio.play(demo_time)
				_audio_started = true
		elif ended:
			_audio.stop()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE:
				toggle_pause()
			KEY_C:
				toggle_free_cam()
			KEY_H:
				toggle_hud()
			KEY_R:
				restart_demo()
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
	elif event is InputEventMouseMotion and free_cam:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_free_yaw -= event.relative.x * 0.0022
			_free_pitch = clampf(_free_pitch - event.relative.y * 0.0022, -1.45, 1.45)


# ----------------------------------------------------------------------------
# controls (public so the headless test suite can drive them)
# ----------------------------------------------------------------------------

func toggle_pause() -> void:
	paused = not paused
	if _audio:
		_audio.stream_paused = paused
	_refresh_hud()


func jump_to_act(index: int) -> void:
	if index < 0 or index >= ACT_COUNT:
		push_error("Act index out of range: %d" % index)
		return
	seek_to(float(index) * ACT_LENGTH_SEC)


func seek_to(target: float) -> void:
	demo_time = clampf(target, 0.0, DURATION_SEC)
	ended = demo_time >= DURATION_SEC
	if _audio:
		if _audio.playing:
			_audio.seek(demo_time)
		else:
			_audio.play(demo_time)
		_audio.stream_paused = paused
		_audio_started = true
	_apply_time(demo_time)


func restart_demo() -> void:
	paused = false
	ended = false
	demo_time = 0.0
	if _audio:
		_audio.stop()
		_audio.stream_paused = false
		_audio.play(0.0)
		_audio_started = true
	_apply_time(0.0)


func toggle_free_cam() -> void:
	free_cam = not free_cam
	if free_cam:
		_free_pos = camera.position
		var euler := camera.rotation
		_free_yaw = euler.y
		_free_pitch = euler.x
		if DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		if DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_apply_camera_time(demo_time, 0.0)
	_refresh_hud()


func toggle_hud() -> void:
	if hud:
		hud.toggle_hud()


func _refresh_hud() -> void:
	_apply_time(demo_time)


# ----------------------------------------------------------------------------
# choreography: a pure function of demo_time
# ----------------------------------------------------------------------------

func _apply_time(time: float) -> void:
	demo_time = clampf(time, 0.0, DURATION_SEC)
	var t := demo_time
	var act: int = _timeline.act_index(t)
	current_act = act
	var act_elapsed: float = _timeline.act_time(t)

	var rms: float = _timeline.rms_at(t)
	var low: float = _timeline.low_at(t)
	var mid: float = _timeline.mid_at(t)
	var high: float = _timeline.high_at(t)
	var kick: float = _timeline.pulse(_timeline.kicks, t, 7.5)
	var pluck: float = _timeline.pulse(_timeline.plucks, t, 4.0)
	var impact: float = _timeline.pulse(_timeline.impacts, t, 3.0)

	var storm := smoothstep(37.5, 43.5, t) * (1.0 - smoothstep(55.0, 61.5, t))
	var calm := smoothstep(58.0, 68.0, t)
	_storm = storm
	_calm = calm
	var palette := _palette_at(t)

	# --- envelope driven visibility curves ----------------------------------
	var petal_visible := 0.05 + 0.29 * smoothstep(1.0, 18.75, t) + 0.66 * smoothstep(18.75, 32.0, t)
	var petal_scale := 0.54 + 0.32 * smoothstep(18.0, 27.0, t) + 0.10 * storm - 0.10 * calm
	var mote_visible := 0.06 + 0.34 * smoothstep(2.0, 18.0, t) + 0.55 * smoothstep(18.75, 30.0, t)
	var lantern_appear := smoothstep(19.5, 43.0, t)
	var fade := smoothstep(0.0, 2.2, t) * (1.0 - smoothstep(71.2, 74.8, t))
	var flash := impact * 0.42

	# --- sky + environment ---------------------------------------------------
	_sky_mat.set_shader_parameter("u_time", t)
	_sky_mat.set_shader_parameter("u_energy", rms)
	_sky_mat.set_shader_parameter("u_impact", impact)
	_sky_mat.set_shader_parameter("u_aurora", float(palette["aurora"]) + 0.16 * mid)
	_sky_mat.set_shader_parameter("u_clouds", float(palette["clouds"]) + 0.1 * storm)
	_sky_mat.set_shader_parameter("u_zenith", palette["zenith"])
	_sky_mat.set_shader_parameter("u_horizon", palette["horizon"])
	_sky_mat.set_shader_parameter("u_glow", palette["glow"])
	_sky_mat.set_shader_parameter("u_moon_color", palette["moon"])
	_sky_mat.set_shader_parameter("u_accent", palette["accent"])

	_env.fog_light_color = palette["fog"]
	_env.fog_density = float(palette["fog_density"]) * (1.0 + 0.28 * storm + 0.12 * high)
	_env.glow_intensity = 0.50 + 0.16 * mid + 0.03 * storm + 0.16 * impact
	_env.tonemap_exposure = 0.98 + 0.045 * rms
	_env.ambient_light_energy = 0.50 + 0.12 * rms + 0.06 * storm

	# --- lights ---------------------------------------------------------------
	_moon_light.light_color = Color(0.62, 0.72, 0.98).lerp(palette["moon"], 0.45)
	_moon_light.light_energy = 0.36 + 0.20 * rms + 0.16 * impact
	_fill_light.light_color = palette["accent"]
	_fill_light.light_energy = 0.16 + 0.22 * mid + 0.18 * storm
	_canopy_light.light_color = palette["accent"].lerp(palette["moon"], 0.25)
	var canopy_base: float = [0.45, 1.4, 1.5, 1.1][act]
	_canopy_light.light_energy = canopy_base * (0.75 + 0.40 * rms + 0.30 * kick) * (1.0 - 0.45 * calm)

	var torii_lights: Array = _torii["lights"]
	for i in range(torii_lights.size()):
		var light: OmniLight3D = torii_lights[i]
		light.light_color = palette["lantern_a"]
		light.light_energy = (1.5 + 0.5 * low + 0.45 * kick) * (0.90 + 0.10 * sin(t * 7.3 + float(i) * 1.9))

	var toro_lights: Array = _toro["lights"]
	for i in range(toro_lights.size()):
		var light2: OmniLight3D = toro_lights[i]
		light2.light_color = palette["lantern_a"]
		light2.light_energy = (0.95 + 0.35 * low + 0.22 * kick) * (0.88 + 0.12 * sin(t * 5.1 + float(i) * 2.3))

	var gold_mat: StandardMaterial3D = _torii["gold_material"]
	gold_mat.emission = Color(1.0, 0.64, 0.24).lerp(palette["accent_b"], 0.35)
	gold_mat.emission_energy_multiplier = 1.0 + 1.1 * mid + 1.5 * kick

	var paper_mat: StandardMaterial3D = _torii["paper_material"]
	paper_mat.albedo_color = palette["lantern_a"]
	paper_mat.emission = palette["lantern_a"]
	paper_mat.emission_energy_multiplier = 2.2 + 0.7 * low + 0.5 * mid + 0.4 * kick

	var trim_mat: StandardMaterial3D = _torii["trim_material"]
	trim_mat.emission = Color(1.0, 0.18, 0.10).lerp(palette["accent"], 0.42)
	trim_mat.emission_energy_multiplier = 1.0 + 0.8 * mid + 1.2 * kick + 0.8 * storm

	var toro_paper: StandardMaterial3D = _toro["paper_material"]
	toro_paper.albedo_color = palette["lantern_a"]
	toro_paper.emission = palette["lantern_a"]
	toro_paper.emission_energy_multiplier = 1.9 + 0.6 * mid + 0.35 * kick

	# --- shader uniforms ------------------------------------------------------
	_water_mat.set_shader_parameter("u_time", t)
	_water_mat.set_shader_parameter("u_energy", rms)
	_water_mat.set_shader_parameter("u_kick", kick)
	_water_mat.set_shader_parameter("u_pluck", pluck)
	_water_mat.set_shader_parameter("u_storm", storm)
	_water_mat.set_shader_parameter("u_impact", impact)
	_water_mat.set_shader_parameter("u_nadir", palette["nadir"])
	_water_mat.set_shader_parameter("u_horizon", palette["water_horizon"])
	_water_mat.set_shader_parameter("u_moon_color", palette["moon"])
	_water_mat.set_shader_parameter("u_accent", palette["accent"])
	_water_mat.set_shader_parameter("u_fog", palette["fog"])

	_petal_mat.set_shader_parameter("u_time", t)
	_petal_mat.set_shader_parameter("u_energy", rms)
	_petal_mat.set_shader_parameter("u_kick", kick)
	_petal_mat.set_shader_parameter("u_storm", storm)
	_petal_mat.set_shader_parameter("u_calm", calm)
	_petal_mat.set_shader_parameter("u_visible", petal_visible)
	_petal_mat.set_shader_parameter("u_scale", petal_scale)
	_petal_mat.set_shader_parameter("u_glow", float(palette["petal_glow"]) * (1.0 + 0.08 * mid + 0.05 * storm))

	_mote_mat.set_shader_parameter("u_time", t)
	_mote_mat.set_shader_parameter("u_energy", rms)
	_mote_mat.set_shader_parameter("u_kick", kick)
	_mote_mat.set_shader_parameter("u_visible", mote_visible)
	_mote_mat.set_shader_parameter("u_storm", storm)
	_mote_mat.set_shader_parameter("u_color_a", palette["accent_b"])
	_mote_mat.set_shader_parameter("u_color_b", palette["accent"])

	_lantern_mat.set_shader_parameter("u_time", t)
	_lantern_mat.set_shader_parameter("u_energy", rms)
	_lantern_mat.set_shader_parameter("u_kick", kick)
	_lantern_mat.set_shader_parameter("u_appear", lantern_appear)
	_lantern_mat.set_shader_parameter("u_storm", storm)
	_lantern_mat.set_shader_parameter("u_color_a", palette["lantern_a"])
	_lantern_mat.set_shader_parameter("u_color_b", palette["lantern_b"])

	_post_mat.set_shader_parameter("u_time", t)
	_post_mat.set_shader_parameter("u_energy", rms)
	_post_mat.set_shader_parameter("u_fade", fade)
	_post_mat.set_shader_parameter("u_flash", flash)
	_post_mat.set_shader_parameter("u_tint", palette["tint"])
	_post_mat.set_shader_parameter("u_flash_color", palette["flash"])
	_post_mat.set_shader_parameter("u_aberration", 1.0 + 0.45 * storm + 0.20 * kick + 0.6 * impact)

	# --- camera + HUD ---------------------------------------------------------
	if not free_cam:
		_apply_camera_time(t, impact)
	if hud:
		hud.update_state(t, DURATION_SEC, act, ACT_COUNT, ACT_NAMES[act], ACT_SUBTITLES[act],
			act_elapsed, paused, free_cam, ended, palette["accent"])


func _palette_at(time: float) -> Dictionary:
	var act := clampi(int(floor(time / ACT_LENGTH_SEC)), 0, PALETTES.size() - 1)
	var act_t := fmod(time, ACT_LENGTH_SEC)
	var current: Dictionary = PALETTES[act]
	if act < PALETTES.size() - 1 and act_t > ACT_LENGTH_SEC - 1.1:
		var blend := smoothstep(ACT_LENGTH_SEC - 1.1, ACT_LENGTH_SEC, act_t)
		return _mix_palette(current, PALETTES[act + 1], blend)
	return current


func _mix_palette(a: Dictionary, b: Dictionary, weight: float) -> Dictionary:
	var out := {}
	for key in a.keys():
		var va: Variant = a[key]
		var vb: Variant = b.get(key, va)
		if va is Color:
			out[key] = (va as Color).lerp(vb as Color, weight)
		elif va is float:
			out[key] = lerpf(float(va), float(vb), weight)
		else:
			out[key] = va
	return out


func _apply_camera_time(time: float, impact: float) -> void:
	var pos: Vector3 = sample_keys(CAM_POS_KEYS, time)
	var target: Vector3 = sample_keys(CAM_TARGET_KEYS, time)
	var fov: float = sample_keys(CAM_FOV_KEYS, time).x
	var breath_scale := 1.0 if time < 56.0 else 0.35
	var breath := Vector3(sin(time * 0.31) * 0.20, sin(time * 0.47 + 1.2) * 0.13, sin(time * 0.27 + 0.4) * 0.16) * breath_scale
	var shake := Vector3(sin(time * 53.0), cos(time * 47.0), sin(time * 41.0 + 0.7)) * (0.06 * impact)
	camera.position = pos + breath + shake
	camera.look_at(target + shake * 0.6, Vector3.UP)
	camera.fov = fov


func _process_free_camera(delta: float) -> void:
	var direction := Vector3.ZERO
	if Input.is_key_pressed(KEY_W):
		direction -= camera.global_basis.z
	if Input.is_key_pressed(KEY_S):
		direction += camera.global_basis.z
	if Input.is_key_pressed(KEY_A):
		direction -= camera.global_basis.x
	if Input.is_key_pressed(KEY_D):
		direction += camera.global_basis.x
	if Input.is_key_pressed(KEY_Q):
		direction -= Vector3.UP
	if Input.is_key_pressed(KEY_E):
		direction += Vector3.UP
	var speed := 14.0
	if Input.is_key_pressed(KEY_SHIFT):
		speed = 42.0
	if direction.length_squared() > 0.0:
		_free_pos += direction.normalized() * speed * delta
	_free_pos.y = maxf(_free_pos.y, 0.25)
	camera.position = _free_pos
	camera.rotation = Vector3(_free_pitch, _free_yaw, 0.0)


## Catmull-Rom style cubic Hermite interpolation over [time, Vector3] keys.
static func sample_keys(keys: Array, time: float) -> Vector3:
	var count := keys.size()
	if count == 0:
		return Vector3.ZERO
	if time <= float(keys[0][0]):
		return keys[0][1]
	if time >= float(keys[count - 1][0]):
		return keys[count - 1][1]
	var i := 0
	while i < count - 2 and time > float(keys[i + 1][0]):
		i += 1
	var t0 := float(keys[i][0])
	var t1 := float(keys[i + 1][0])
	var p0: Vector3 = keys[i][1]
	var p1: Vector3 = keys[i + 1][1]
	var m0: Vector3
	var m1: Vector3
	if i > 0:
		m0 = (p1 - keys[i - 1][1]) / maxf(0.0001, t1 - float(keys[i - 1][0]))
	else:
		m0 = (p1 - p0) / maxf(0.0001, t1 - t0)
	if i + 2 < count:
		m1 = (keys[i + 2][1] - p0) / maxf(0.0001, float(keys[i + 2][0]) - t0)
	else:
		m1 = (p1 - p0) / maxf(0.0001, t1 - t0)
	var h := t1 - t0
	var u := (time - t0) / h
	var u2 := u * u
	var u3 := u2 * u
	var h00 := 2.0 * u3 - 3.0 * u2 + 1.0
	var h10 := u3 - 2.0 * u2 + u
	var h01 := -2.0 * u3 + 3.0 * u2
	var h11 := u3 - u2
	return h00 * p0 + h10 * h * m0 + h01 * p1 + h11 * h * m1
