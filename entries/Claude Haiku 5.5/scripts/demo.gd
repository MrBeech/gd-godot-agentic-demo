extends Node3D

const DEMO_LENGTH := 60.0
const ACT_STARTS: Array[float] = [0.0, 20.0, 40.0]
const SAMPLE_RATE := 22050.0
const BUFFER_LENGTH := 0.1
const KNOT_COUNT := 2000
const BEAT := 0.5
const SIXTEENTH := 0.25
const BASS_NOTES: Array[float] = [110.0, 130.81, 146.83, 164.81, 196.0, 164.81, 146.83, 130.81]
const METABALLS_SHADER := preload("res://entries/Claude Haiku 5.5/shaders/metaballs.gdshader")
const PLASMA_SHADER := preload("res://entries/Claude Haiku 5.5/shaders/plasma_tunnel.gdshader")
const SCROLL_TEXT := "   AGENTIC DEMOSCENE  |  Pulse Vector  |  Claude Haiku 5.5, KI-Assistent via Copilot SDK in VS Code  |  Godot 4.7 Forward+  |  alles prozedural, alles in Echtzeit   "

@onready var camera: Camera3D = $Camera3D
@onready var knot: MultiMeshInstance3D = $Knot
@onready var effects: ColorRect = $Shade/Effects
@onready var hud: CanvasLayer = $HUD
@onready var info_label: Label = $HUD/Info
@onready var scroller: Label = $Titles/Scroller
@onready var audio_player: AudioStreamPlayer = $Audio

var demo_time := 0.0
var audio_time := 0.0
var paused := false
var free_cam := false
var orbit_yaw := 0.0
var orbit_pitch := 0.25
var knot_base := PackedVector3Array()
var playback: AudioStreamGeneratorPlayback
var metaball_material: ShaderMaterial
var plasma_material: ShaderMaterial


func _ready() -> void:
	_setup_knot()
	_setup_materials()
	_setup_audio()
	scroller.text = SCROLL_TEXT


func _process(delta: float) -> void:
	if not paused:
		if playback == null:
			demo_time = fposmod(demo_time + delta, DEMO_LENGTH)
		else:
			_fill_audio()
			_update_clock()
	_update_visuals(demo_time)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1:
				seek(ACT_STARTS[0])
			KEY_2:
				seek(ACT_STARTS[1])
			KEY_3:
				seek(ACT_STARTS[2])
			KEY_SPACE:
				paused = not paused
			KEY_C:
				free_cam = not free_cam
			KEY_H:
				hud.visible = not hud.visible
	elif event is InputEventMouseMotion and free_cam and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		orbit_yaw -= event.relative.x * 0.005
		orbit_pitch = clampf(orbit_pitch - event.relative.y * 0.005, -1.2, 1.2)


func seek(t: float) -> void:
	demo_time = fposmod(t, DEMO_LENGTH)
	audio_time = demo_time
	# clear_buffer() ist nur im gestoppten Zustand erlaubt; Neustart leert den Puffer.
	audio_player.stop()
	audio_player.play()
	playback = audio_player.get_stream_playback() as AudioStreamGeneratorPlayback


func act_for_time(t: float) -> int:
	var act := 0
	for i in ACT_STARTS.size():
		if t >= ACT_STARTS[i]:
			act = i
	return act


## Synthesizes one mono sample at demo time t (wraps every DEMO_LENGTH seconds).
func synth_sample(t: float) -> float:
	# Kick: pitch sweep from 155 Hz down to 55 Hz, phase is the integral of the frequency.
	var beat_t := fposmod(t, BEAT)
	var kick_phase := TAU * (55.0 * beat_t + 100.0 * (1.0 - exp(-30.0 * beat_t)) / 30.0)
	var kick := sin(kick_phase) * exp(-beat_t * 9.0) * 0.6
	# Sawtooth bass on sixteenth notes in A minor.
	var step_t := fposmod(t, SIXTEENTH)
	var note_index := int(floor(t / SIXTEENTH)) % BASS_NOTES.size()
	var freq: float = BASS_NOTES[note_index]
	var saw := fposmod(freq * t, 1.0) * 2.0 - 1.0
	var bass := saw * exp(-step_t * 5.0) * 0.18
	# Hi-hat noise on the offbeat sixteenths.
	var hat_t := fposmod(t + SIXTEENTH * 0.5, SIXTEENTH)
	var hat := (randf() * 2.0 - 1.0) * exp(-hat_t * 60.0) * 0.12
	return clampf(kick + bass + hat, -1.0, 1.0)


func _setup_knot() -> void:
	knot_base.resize(KNOT_COUNT)
	for i in KNOT_COUNT:
		knot_base[i] = _knot_point(TAU * float(i) / KNOT_COUNT)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.14, 0.14, 0.14)
	mesh.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = KNOT_COUNT
	knot.multimesh = mm


static func _knot_point(u: float) -> Vector3:
	var r := 2.0 + cos(3.0 * u)
	return Vector3(r * cos(2.0 * u), r * sin(2.0 * u), sin(3.0 * u)) * 1.3


func _update_knot(t: float) -> void:
	var mm: MultiMesh = knot.multimesh
	var spin := t * 0.5
	var spread := 0.5 + 0.5 * sin(t * 1.3)
	for i in KNOT_COUNT:
		var u := TAU * float(i) / KNOT_COUNT
		var pos := knot_base[i].rotated(Vector3.UP, spin)
		pos *= 1.0 + 0.25 * spread * sin(u * 5.0 + t * 3.0)
		var s := 0.6 + 0.4 * sin(u * 7.0 + t * 4.0)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * s), pos))
		mm.set_instance_color(i, Color.from_hsv(fposmod(float(i) / KNOT_COUNT + t * 0.05, 1.0), 0.75, 1.0))


func _setup_materials() -> void:
	metaball_material = ShaderMaterial.new()
	metaball_material.shader = METABALLS_SHADER
	plasma_material = ShaderMaterial.new()
	plasma_material.shader = PLASMA_SHADER
	effects.material = metaball_material


func _setup_audio() -> void:
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = SAMPLE_RATE
	generator.buffer_length = BUFFER_LENGTH
	audio_player.stream = generator
	audio_player.play()
	playback = audio_player.get_stream_playback() as AudioStreamGeneratorPlayback


func _fill_audio() -> void:
	var frames := playback.get_frames_available()
	if frames <= 0:
		return
	var buffer := PackedVector2Array()
	buffer.resize(frames)
	for i in frames:
		var s := synth_sample(fposmod(audio_time, DEMO_LENGTH))
		buffer[i] = Vector2(s, s)
		audio_time += 1.0 / SAMPLE_RATE
	playback.push_buffer(buffer)


## Demo time is the audio time minus the samples still queued in the generator, so visuals match what is heard.
func _update_clock() -> void:
	var capacity := BUFFER_LENGTH * SAMPLE_RATE
	var queued := capacity - playback.get_frames_available()
	demo_time = fposmod(maxf(audio_time - queued / SAMPLE_RATE, 0.0), DEMO_LENGTH)


func _update_visuals(t: float) -> void:
	var act := act_for_time(t)
	var pulse := exp(-fposmod(t, BEAT) * 8.0)
	var resolution := get_viewport().get_visible_rect().size

	# Act 1: torus knot. It crossfades into the shader effects between 19 s and 20.5 s.
	knot.visible = t < 20.5
	if knot.visible:
		_update_knot(t)
		knot.scale = Vector3.ONE * (1.0 + 0.08 * pulse)

	var opacity := clampf(t - 19.0, 0.0, 1.0)
	var active_material := plasma_material if act == 2 else metaball_material
	if effects.material != active_material:
		effects.material = active_material
	active_material.set_shader_parameter("demo_time", t)
	active_material.set_shader_parameter("resolution", resolution)
	active_material.set_shader_parameter("opacity", opacity)
	if act == 2:
		plasma_material.set_shader_parameter("pulse", pulse)

	# Act 3: scroller runs from right to left.
	scroller.visible = act == 2 and opacity > 0.0
	if scroller.visible:
		scroller.position = Vector2(resolution.x - (t - ACT_STARTS[2]) * 180.0, resolution.y - 120.0)

	# Camera: orbit in act 1, free-cam on [C], and kick-driven shake everywhere.
	if free_cam:
		camera.position = Vector3(0, 0, 12.0).rotated(Vector3.RIGHT, orbit_pitch).rotated(Vector3.UP, orbit_yaw)
	elif act == 0:
		camera.position = Vector3(sin(t * 0.3) * 10.0, 3.0 + sin(t * 0.5), cos(t * 0.3) * 10.0)
	else:
		camera.position = Vector3(0, 0, 12.0)
	camera.position += Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * 0.06 * pulse
	camera.look_at(Vector3.ZERO)

	info_label.text = "Akt %d/3 | t = %5.1f s | %s%s\n[1/2/3] Akt | [Space] Pause | [C] Free-Cam (Maus ziehen) | [H] HUD" % [
		act + 1,
		t,
		"PAUSE " if paused else "",
		"FREE-CAM " if free_cam else "",
	]
