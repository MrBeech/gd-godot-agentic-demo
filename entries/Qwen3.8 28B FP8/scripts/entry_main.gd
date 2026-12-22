extends Node3D

const TIMELINE_PATH := "res://entries/Qwen3.8 28B FP8/assets/data/timeline.json"
const TITLE := "AFTERSHINE // Qwen3.8 28B FP8"
const CONTROLS_HUD := "[1/2/3] Akt   [Space] Pause   [C] Free-Cam (WASD/Q/E)   [H] HUD   [ESC] Menu"
const CAM_SETS: Array[Vector3] = [
	Vector3(11.5, 3.4, 0.05),
	Vector3(9.0, 5.2, 0.085),
	Vector3(7.0, 2.6, 0.13),
]

@onready var core: MeshInstance3D = $Core
@onready var ring_a: MeshInstance3D = $RingA
@onready var ring_b: MeshInstance3D = $RingB
@onready var ring_c: MeshInstance3D = $RingC
@onready var floor_inst: MeshInstance3D = $Floor
@onready var camera: Camera3D = $Camera
@onready var music: AudioStreamPlayer = $Music
@onready var hud_label: Label = $HUD/Label

var duration: float = 75.0
var acts: Array = [[0.0, 25.0], [25.0, 50.0], [50.0, 75.0]]
var beats: Array = []
var energy_curve: PackedFloat32Array = PackedFloat32Array()

var t: float = 0.0
var paused: bool = false
var cam_free: bool = false
var hud_on: bool = true

var flash: float = 0.0
var energy: float = 0.0
var act_f: float = 0.0
var beat_idx: int = 0
var cam_angle: float = 0.0
var cam_params: Vector3 = CAM_SETS[0]
var cam_free_pos: Vector3 = Vector3.ZERO

var _hud_acc: float = 0.0
var _mats: Array = []


func _ready() -> void:
	_load_timeline()
	_mats = [
		core.get_surface_override_material(0),
		ring_a.get_surface_override_material(0),
		ring_b.get_surface_override_material(0),
		ring_c.get_surface_override_material(0),
		floor_inst.get_surface_override_material(0),
	]
	var env: Environment = $WorldEnvironment.environment
	if env != null and env.sky != null:
		_mats.append(env.sky.sky_material)
	cam_free_pos = camera.position
	music.play()
	_update_hud()


func _exit_tree() -> void:
	if music != null:
		music.stop()
		music.stream = null


func _load_timeline() -> void:
	if not FileAccess.file_exists(TIMELINE_PATH):
		push_error("AFTERSHINE: Timeline fehlt: %s" % TIMELINE_PATH)
		return
	var f := FileAccess.open(TIMELINE_PATH, FileAccess.READ)
	var data: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(data) != TYPE_DICTIONARY:
		push_error("AFTERSHINE: Timeline nicht lesbar")
		return
	duration = float(data.get("duration_sec", 75.0))
	if data.has("acts") and (data["acts"] as Array).size() == 3:
		acts = data["acts"]
	for b in data.get("beats", []):
		beats.append([float(b[0]), float(b[1])])
	energy_curve = PackedFloat32Array(data.get("energy_per_sec", []))


func current_act() -> int:
	for i in acts.size():
		if t < float(acts[i][1]):
			return i
	return acts.size() - 1


func _process(delta: float) -> void:
	if paused:
		return
	t += delta
	if t >= duration:
		_loop()
	act_f = lerpf(act_f, float(current_act()), 1.0 - exp(-delta * 1.1))
	_update_envelopes(delta)
	_update_uniforms()
	_update_rings()
	if cam_free:
		_update_free_cam(delta)
	else:
		_update_cine_cam(delta)
	_hud_acc += delta
	if _hud_acc >= 0.1:
		_hud_acc = 0.0
		_update_hud()


func _loop() -> void:
	t = fmod(t, duration)
	beat_idx = 0
	if not music.playing:
		music.play()
	else:
		music.seek(0.0)


func _update_envelopes(delta: float) -> void:
	while beat_idx < beats.size() and float(beats[beat_idx][0]) <= t:
		flash = maxf(flash, float(beats[beat_idx][1]))
		beat_idx += 1
	flash = maxf(0.0, flash - 2.4 * delta)
	if energy_curve.size() >= 2:
		var i := clampi(int(floorf(t)), 0, energy_curve.size() - 2)
		var target: float = lerpf(energy_curve[i], energy_curve[i + 1], t - float(i))
		energy = lerpf(energy, target, 1.0 - exp(-delta * 5.0))


func _update_uniforms() -> void:
	for m in _mats:
		if m == null:
			continue
		m.set_shader_parameter("u_time", t)
		m.set_shader_parameter("u_energy", energy)
		m.set_shader_parameter("u_act", act_f)
		m.set_shader_parameter("u_flash", flash)


func _update_rings() -> void:
	core.position = Vector3(0.0, 2.3 + sin(t * 0.5) * 0.15, 0.0)
	core.scale = Vector3.ONE * (1.0 + energy * 0.06 + flash * 0.05 + 0.01 * sin(t * 2.2))
	var rs := 1.0 + energy * 0.04 + flash * 0.03
	ring_a.position = core.position
	ring_b.position = core.position
	ring_c.position = core.position
	ring_a.rotation = Vector3(1.25 + 0.25 * sin(t * 0.31), t * 0.42, 0.1 * sin(t * 0.23))
	ring_b.rotation = Vector3(0.0, -t * 0.3, 1.9 + 0.3 * cos(t * 0.22))
	ring_c.rotation = Vector3(-1.05 + 0.3 * sin(t * 0.18), t * 0.18, 0.2 * cos(t * 0.29))
	ring_a.scale = Vector3.ONE * rs
	ring_b.scale = Vector3.ONE * (rs + 0.01)
	ring_c.scale = Vector3.ONE * (rs + 0.02)


func _update_cine_cam(delta: float) -> void:
	var target: Vector3 = CAM_SETS[clampi(current_act(), 0, CAM_SETS.size() - 1)]
	cam_params = cam_params.lerp(target, 1.0 - exp(-delta * 0.7))
	cam_angle += cam_params.z * delta
	camera.position = Vector3(
		sin(cam_angle) * cam_params.x,
		cam_params.y + 0.25 * sin(t * 0.4),
		cos(cam_angle) * cam_params.x
	)
	camera.look_at(core.position + Vector3(0.0, 0.3, 0.0), Vector3.UP)


func _update_free_cam(delta: float) -> void:
	var dir := Vector3.ZERO
	var basis := camera.transform.basis
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		dir += basis * Vector3.BACK
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		dir -= basis * Vector3.BACK
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		dir -= basis * Vector3.RIGHT
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		dir += basis * Vector3.RIGHT
	if Input.is_key_pressed(KEY_E):
		dir += Vector3.UP
	if Input.is_key_pressed(KEY_Q):
		dir -= Vector3.UP
	if dir != Vector3.ZERO:
		cam_free_pos += dir.normalized() * 7.0 * delta
	camera.position = cam_free_pos


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1:
				jump_to_act(0)
			KEY_2:
				jump_to_act(1)
			KEY_3:
				jump_to_act(2)
			KEY_SPACE:
				toggle_pause()
			KEY_C:
				toggle_free_cam()
			KEY_H:
				toggle_hud()


func jump_to_act(i: int) -> void:
	if acts.is_empty():
		return
	i = clampi(i, 0, acts.size() - 1)
	t = float(acts[i][0]) + 0.001
	beat_idx = 0
	for b in beats:
		if float(b[0]) <= t:
			beat_idx += 1
	flash = 0.0
	energy = 0.0
	if not music.playing and not paused:
		music.play()
	music.seek(t)
	_update_hud()


func toggle_pause() -> void:
	paused = not paused
	music.set_stream_paused(paused)
	_update_hud()


func toggle_free_cam() -> void:
	cam_free = not cam_free
	if cam_free:
		cam_free_pos = camera.position
	_update_hud()


func toggle_hud() -> void:
	hud_on = not hud_on
	hud_label.visible = hud_on
	_update_hud()


func _update_hud() -> void:
	if not hud_on:
		return
	hud_label.text = "%s\nAkt %d/3   %02d:%02d / %02d:%02d%s\n%s" % [
		TITLE,
		current_act() + 1,
		int(t) / 60,
		int(t) % 60,
		int(duration) / 60,
		int(duration) % 60,
		"   (Pause)" if paused else "",
		CONTROLS_HUD,
	]
