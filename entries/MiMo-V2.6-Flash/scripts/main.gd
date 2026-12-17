# SIGNALKATHEDRALE - Hauptsteuerung (MiMo-V2.6-Flash)
#
# Baut die komplette Szene prozedural auf, orchestriert die vier Akte,
# palettet die Farbwelt, loest Blicke/Blitze aus und leitet das HUD.
extends Node3D

const ENTRY := "res://entries/MiMo-V2.6-Flash"

const ACT_SUBS := [
	"Der Grundton erwacht im Dunkeln",
	"Das Gitter baut sich auf",
	"Volle Lautstaerke - der Beat zerreisst die Stille",
	"Alles faellt in sich zusammen",
]

var world
var rig
var audio
var hud
var post_layer: CanvasLayer
var post_rect: ColorRect
var post_mat: ShaderMaterial

var paused := false
var hud_on := true
var flash := 0.0
var started := false

var _prev_act := -1
var _prev_time := 0.0
var _pal_from: Array = []
var _pal_to: Array = []
var _pal_t := 10.0

var _palettes: Array = [
	[Color(0.04, 0.72, 1.0), Color(0.10, 0.32, 1.0), Color(0.85, 0.96, 1.0),
			Color(0.005, 0.010, 0.030)],
	[Color(0.05, 0.92, 1.0), Color(0.45, 0.30, 1.0), Color(0.92, 0.98, 1.0),
			Color(0.007, 0.014, 0.042)],
	[Color(1.00, 0.28, 0.78), Color(1.00, 0.45, 0.05), Color(1.00, 0.93, 0.82),
			Color(0.030, 0.010, 0.030)],
	[Color(0.78, 0.96, 1.0), Color(0.55, 0.78, 1.0), Color(1.00, 1.00, 1.00),
			Color(0.045, 0.065, 0.100)],
]


func _ready() -> void:
	_bind_actions()

	world = _spawn("/scripts/world.gd", "World")
	rig = _spawn("/scripts/camera_rig.gd", "CameraRig")
	audio = _spawn("/scripts/audio_engine.gd", "AudioEngine")
	hud = _spawn("/scripts/hud.gd", "HUD")

	_build_post()

	_pal_from = _palette(0).duplicate()
	_pal_to = _palette(0).duplicate()
	_pal_t = 10.0

	audio.restart()
	started = true


## Kindknoten anlegen und dessen Initialisierung garantieren - unabhaengig
## davon, ob der Baum in einem Headless-Lauf bereits als "ready" markiert ist.
func _spawn(script_rel: String, node_name: String):
	var n = load(ENTRY + script_rel).new()
	n.name = node_name
	add_child(n)
	if n.has_method("setup"):
		n.setup()
	return n


func _build_post() -> void:
	post_layer = CanvasLayer.new()
	post_layer.name = "PostFX"
	post_layer.layer = 5
	add_child(post_layer)

	post_rect = ColorRect.new()
	post_rect.name = "PostQuad"
	post_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post_layer.add_child(post_rect)
	post_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	post_mat = ShaderMaterial.new()
	post_mat.shader = load(ENTRY + "/shaders/post.gdshader")
	post_rect.material = post_mat


func _bind_actions() -> void:
	_bind("mk_act1", KEY_1)
	_bind("mk_act2", KEY_2)
	_bind("mk_act3", KEY_3)
	_bind("mk_act4", KEY_4)
	_bind("mk_pause", KEY_SPACE)
	_bind("mk_free", KEY_C)
	_bind("mk_hud", KEY_H)
	_bind("mk_restart", KEY_R)


func _bind(action: String, key: Key) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	var ev := InputEventKey.new()
	ev.keycode = key
	InputMap.action_add_event(action, ev)


# ---------------------------------------------------------------------------
# Oeffentliche Steuerung (auch fuer die Testsuite)
# ---------------------------------------------------------------------------
func jump_to_act(idx: int) -> void:
	if audio == null:
		return
	audio.play_from(audio.act_start(idx))


func toggle_pause() -> void:
	paused = not paused
	if audio != null:
		audio.set_paused(paused)


func toggle_hud() -> void:
	hud_on = not hud_on
	if hud != null:
		hud.set_visible_flag(hud_on)


func toggle_free() -> void:
	if rig != null:
		rig.toggle_free()


func restart() -> void:
	paused = false
	if audio != null:
		audio.set_paused(false)
		audio.restart()
	flash = 0.6
	_prev_act = -1


func _handle_input() -> void:
	if Input.is_action_just_pressed("mk_act1"):
		jump_to_act(0)
	elif Input.is_action_just_pressed("mk_act2"):
		jump_to_act(1)
	elif Input.is_action_just_pressed("mk_act3"):
		jump_to_act(2)
	elif Input.is_action_just_pressed("mk_act4"):
		jump_to_act(3)
	if Input.is_action_just_pressed("mk_pause"):
		toggle_pause()
	if Input.is_action_just_pressed("mk_free"):
		toggle_free()
	if Input.is_action_just_pressed("mk_hud"):
		toggle_hud()
	if Input.is_action_just_pressed("mk_restart"):
		restart()


# ---------------------------------------------------------------------------
# Frame
# ---------------------------------------------------------------------------
func _process(delta: float) -> void:
	if not started:
		return
	_handle_input()

	var step := 0.0 if paused else delta
	if step > 0.0:
		audio.update(step)

	var st := build_state(step)
	_detect_events(st)

	rig.update(st, step)
	st["cam_pos"] = rig.cam.global_position
	world.update(st)
	hud.update(st)
	_update_post(st)


func build_state(delta: float) -> Dictionary:
	var t: float = audio.time
	var act: int = audio.act_index

	# Reveal: das Gitter zueindert in Akt I
	var reveal := clampf(t / 7.0, 0.0, 1.0)
	if act > 0:
		reveal = 1.0

	# Kollaps: Akt IV zieht alles zur Mitte
	var collapse := clampf((t - 47.0) / 10.0, 0.0, 1.0)

	# Farbwelt weich ueberblaenden
	_pal_t += delta
	var k := clampf(_pal_t / 1.2, 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	var pal := []
	for i in range(4):
		pal.append((_pal_from[i] as Color).lerp(_pal_to[i] as Color, k))

	return {
		"time": t,
		"delta": delta,
		"duration": audio.duration,
		"energy": audio.energy,
		"low": audio.low,
		"mid": audio.mid,
		"high": audio.high,
		"pulse": audio.pulse,
		"beat_age": audio.beat_age,
		"beat_phase": audio.beat_phase,
		"act": act,
		"act_name": audio.act_name(act),
		"act_local": audio.act_local,
		"act_frac": audio.act_frac,
		"act_sub": ACT_SUBS[clampi(act, 0, ACT_SUBS.size() - 1)],
		"reveal": reveal,
		"collapse": collapse,
		"flash": flash,
		"col_a": pal[0],
		"col_b": pal[1],
		"col_hot": pal[2],
		"fog": pal[3],
		"cam_pos": Vector3.ZERO,
		"progress": audio.progress(),
		"time_text": audio.format_time(t),
		"paused": paused,
	}


func _detect_events(st: Dictionary) -> void:
	var act := int(st["act"])
	var t := float(st["time"])

	if act != _prev_act:
		if _prev_act != -1 or t < 1.0:
			flash = maxf(flash, 0.55)
		_prev_act = act
		_pal_from = _current_palette()
		_pal_to = _palette(act)
		_pal_t = 0.0

	# Einzelschlaege der Einschlaege/Impacts
	for it in audio.timeline.get("impacts", []):
		var it_t := float(it)
		if _prev_time < it_t and t >= it_t:
			flash = maxf(flash, 0.75)

	# Finaler Weiss-Blitz am Ende des Kollapses
	if _prev_time < 58.6 and t >= 58.6:
		flash = 1.0

	_prev_time = t
	if flash > 0.0:
		flash = maxf(0.0, flash - (float(st["delta"]) * 1.9))


func _update_post(st: Dictionary) -> void:
	if post_mat == null:
		return
	var t := float(st["time"])
	var energy := float(st["energy"])
	post_mat.set_shader_parameter("u_time", t)
	post_mat.set_shader_parameter("u_energy", energy)
	post_mat.set_shader_parameter("u_flash", flash)
	post_mat.set_shader_parameter("u_aberration", 0.18 + energy * 0.85)
	post_mat.set_shader_parameter("u_vignette", 0.85)
	post_mat.set_shader_parameter("u_grain", 0.045 + energy * 0.035)
	post_mat.set_shader_parameter("u_scan", 0.35)
	post_mat.set_shader_parameter("u_saturation", 1.14 + energy * 0.14)
	post_mat.set_shader_parameter("u_contrast", 1.08 + energy * 0.10)


func _palette(idx: int) -> Array:
	return _palettes[clampi(idx, 0, _palettes.size() - 1)]


func _current_palette() -> Array:
	if _pal_t >= 1.0:
		return _pal_to
	var k := clampf(_pal_t / 1.2, 0.0, 1.0)
	var out := []
	for i in range(4):
		out.append((_pal_from[i] as Color).lerp(_pal_to[i] as Color, k))
	return out
