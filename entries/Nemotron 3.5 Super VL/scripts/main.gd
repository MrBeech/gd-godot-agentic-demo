extends Node3D

# ---------------------------------------------------------------
# SYNTH//CORE — Nemotron 3.5 Super VL
# Procedurales Audio-Visual-Demo für Godot 4.7 (Forward Plus).
# Alles wird zur Laufzeit generiert: Geometrie (ArrayMesh),
# Shader-Uniforms und eine 44,1-kHz-Push-Synthese.
# Keine importierten Assets; alle Pfade zeigen auf res://entries/Nemotron 3.5 Super VL/.
# ---------------------------------------------------------------

const MIX_RATE = 44100.0
const BPM = 128.0
const BEAT_DUR = 60.0 / BPM
const TAU = 2.0 * PI
const ACT_DUR = 15.0

var main_cam: Camera3D
var free_cam: Camera3D
var music: AudioStreamPlayer
var tunnel: Node3D
var environment
var hud_node: CanvasLayer
var hud_label: Label
var hud_panel: ColorRect

var core: MeshInstance3D
var ring_a: MeshInstance3D
var ring_b: MeshInstance3D
var grid: MeshInstance3D
var mat_core: ShaderMaterial
var mat_ring_a: ShaderMaterial
var mat_ring_b: ShaderMaterial
var mat_grid: ShaderMaterial
var tunnel_mats: Array = []

var generator: AudioStreamGenerator
var playback: AudioStreamGeneratorPlayback
var audio_cursor = 0.0

var song_time = 0.0
var paused = false
var free_cam_active = false
var hud_visible = true

var synth_last_t = 0.0
var kick_phase = 0.0
var bass_phase = 0.0
var lead_phase = 0.0
var noise_seed = 12345.0
var snare_env = 0.0
var hihat_env = 0.0
var bass_env = 0.0
var lead_env = 0.0

func _ready() -> void:
	randomize()
	_setup_nodes()
	_build_geometry()
	_setup_audio()
	_build_tunnel()
	_setup_hud()
	_update_hud()
	main_cam.make_current()

# Ermittelt die eigenen Knoten per Typ (robust, da "godot main.tscn" die
# Kindknoten mit dem Szenenwurzelnamen praefixiert, der Launcher das nicht tut).
func _setup_nodes() -> void:
	var cams = []
	var mesh_children = []
	hud_node = null
	for c in get_children():
		match c.get_class():
			"Camera3D":
				cams.append(c)
			"MeshInstance3D":
				mesh_children.append(c)
			"AudioStreamPlayer":
				music = c
			"WorldEnvironment":
				var env_res = Environment.new()
				env_res.background_mode = 1 # BG_COLOR
				env_res.background_color = Color(0.02, 0.02, 0.04)
				env_res.ambient_light_color = Color(0.25, 0.25, 0.35)
				env_res.ambient_light_energy = 0.6
				c.environment = env_res
				environment = env_res
			"Node3D":
				tunnel = c
			"CanvasLayer":
				hud_node = c
	if cams.size() >= 1:
		main_cam = cams[0]
	if cams.size() >= 2:
		free_cam = cams[1]
	if mesh_children.size() >= 4:
		core = mesh_children[0]
		ring_a = mesh_children[1]
		ring_b = mesh_children[2]
		grid = mesh_children[3]


func _build_geometry() -> void:

	core.mesh = _make_sphere(1.0, 48, 48)
	ring_a.mesh = _make_torus(1.8, 0.45, 64, 24)
	ring_b.mesh = _make_torus(2.6, 0.30, 48, 16)
	grid.mesh = _make_grid(24, 24, 1.8)
	grid.transform = Transform3D(Basis(), Vector3(0, -1.2, 0))
	grid.rotate_object_local(Vector3(1, 0, 0), PI * 0.5)

	mat_core = _make_material(Color(0.8, 0.4, 1.0, 1.0), Color(0.2, 0.6, 1.0, 1.0))
	mat_ring_a = _make_material(Color(0.2, 1.0, 0.8, 1.0), Color(0.0, 0.6, 0.4, 1.0))
	mat_ring_b = _make_material(Color(1.0, 0.4, 0.6, 1.0), Color(0.7, 0.1, 0.4, 1.0))
	mat_grid = _make_material(Color(0.4, 0.4, 0.6, 1.0), Color(0.15, 0.15, 0.25, 1.0))

	core.material_override = mat_core
	ring_a.material_override = mat_ring_a
	ring_b.material_override = mat_ring_b
	grid.material_override = mat_grid

	environment.background_mode = 1 # BG_COLOR
	environment.background_color = Color(0.02, 0.02, 0.04)
	environment.ambient_light_color = Color(0.25, 0.25, 0.35)
	environment.ambient_light_energy = 0.6

func _setup_audio() -> void:
	generator = AudioStreamGenerator.new()
	generator.mix_rate = MIX_RATE
	music.stream = generator
	music.play()
	playback = music.get_stream_playback()
	if playback != null:
		_push_chunk(0.0, 0.25)
		audio_cursor = 0.25
		synth_last_t = 0.0

func _build_tunnel() -> void:
	var count = 32
	var spacing = 1.4
	for i in range(count):
		var mi = MeshInstance3D.new()
		var bm = BoxMesh.new()
		bm.size = Vector3(0.7, 0.7, 1.1)
		mi.mesh = bm
		var mat = _make_material(Color(0.0, 0.8, 1.0, 1.0), Color(0.1, 0.25, 0.7, 1.0))
		mi.material_override = mat
		tunnel_mats.append([mi, mat])
		var z = 2.0 - i * spacing
		var ox = sin(i * 1.3) * 1.1
		var oy = cos(i * 0.9) * 0.6
		mi.transform = Transform3D(Basis(), Vector3(ox, oy, z))
		mi.scale = Vector3(0, 0, 0)
		tunnel.add_child(mi)

func _setup_hud() -> void:
	if hud_node == null:
		return
	# Bestehende HUD-Elemente wiederverwenden, sonst im Code erzeugen.
	# Robust dagegen, dass direkte Szenenladung Geschwisterknoten zur Wurzel
	# verpflanzt (dann sind Panel/Label keine Kinder der CanvasLayer).
	var existing_panel = null
	var existing_label = null
	for c in hud_node.get_children():
		if c is ColorRect and existing_panel == null:
			existing_panel = c
		elif c is Label and existing_label == null:
			existing_label = c
	if existing_panel != null:
		hud_panel = existing_panel
	else:
		hud_panel = ColorRect.new()
		hud_node.add_child(hud_panel)
	if existing_label != null:
		hud_label = existing_label
	else:
		hud_label = Label.new()
		hud_node.add_child(hud_label)
	hud_panel.size = Vector2(720, 38)
	hud_panel.position = Vector2(12, 12)
	hud_panel.color = Color(0, 0, 0, 0.4)
	hud_label.position = Vector2(24, 18)
	hud_label.self_modulate = Color(0.9, 0.95, 1.0)

func _make_material(ca: Color, cb: Color) -> ShaderMaterial:
	var mat = ShaderMaterial.new()
	mat.shader = load("res://entries/Nemotron 3.5 Super VL/shaders/demo.gdshader")
	mat.set_shader_parameter("u_color_a", ca)
	mat.set_shader_parameter("u_color_b", cb)
	return mat

func _make_sphere(radius: float, lat_segments: int, lon_segments: int) -> Mesh:
	var am = ArrayMesh.new()
	var verts = PackedVector3Array()
	var norms = PackedVector3Array()
	var uvs = PackedVector2Array()
	var indices = PackedInt32Array()
	for i in range(lat_segments + 1):
		var theta = PI * i / lat_segments
		var sin_t = sin(theta)
		var cos_t = cos(theta)
		for j in range(lon_segments + 1):
			var phi = TAU * j / lon_segments
			var x = sin_t * cos(phi)
			var y = cos_t
			var z = sin_t * sin(phi)
			verts.append(Vector3(x, y, z) * radius)
			norms.append(Vector3(x, y, z))
			uvs.append(Vector2(j / lon_segments, i / lat_segments))
	for i in range(lat_segments):
		for j in range(lon_segments):
			var first = i * (lon_segments + 1) + j
			var second = first + lon_segments + 1
			indices.append(first)
			indices.append(second)
			indices.append(first + 1)
			indices.append(second)
			indices.append(second + 1)
			indices.append(first + 1)
	var arr = []
	arr.resize(ArrayMesh.ARRAY_MAX)
	arr[ArrayMesh.ARRAY_VERTEX] = verts
	arr[ArrayMesh.ARRAY_NORMAL] = norms
	arr[ArrayMesh.ARRAY_TEX_UV] = uvs
	arr[ArrayMesh.ARRAY_INDEX] = indices
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am

func _make_torus(R: float, r: float, tubular: int, radial: int) -> Mesh:
	var am = ArrayMesh.new()
	var verts = PackedVector3Array()
	var norms = PackedVector3Array()
	var uvs = PackedVector2Array()
	var indices = PackedInt32Array()
	for i in range(tubular):
		var u = i / tubular * TAU
		var cu = cos(u)
		var su = sin(u)
		for j in range(radial):
			var v = j / radial * TAU
			var cv = cos(v)
			var sv = sin(v)
			verts.append(Vector3((R + r * cv) * cu, r * sv, (R + r * cv) * su))
			norms.append(Vector3(cv * cu, sv, cv * su))
			uvs.append(Vector2(i / tubular, j / radial))
	for i in range(tubular):
		var i2 = (i + 1) % tubular
		for j in range(radial):
			var j2 = (j + 1) % radial
			var a = i * radial + j
			var b = i2 * radial + j
			var c = i2 * radial + j2
			var d = i * radial + j2
			indices.append(a)
			indices.append(b)
			indices.append(c)
			indices.append(a)
			indices.append(c)
			indices.append(d)
	var arr = []
	arr.resize(ArrayMesh.ARRAY_MAX)
	arr[ArrayMesh.ARRAY_VERTEX] = verts
	arr[ArrayMesh.ARRAY_NORMAL] = norms
	arr[ArrayMesh.ARRAY_TEX_UV] = uvs
	arr[ArrayMesh.ARRAY_INDEX] = indices
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am

func _make_grid(lines: int, segments: int, spacing: float) -> Mesh:
	var am = ArrayMesh.new()
	var verts = PackedVector3Array()
	var indices = PackedInt32Array()
	var idx = 0
	var half = lines * spacing * 0.5
	for i in range(segments + 1):
		var y = -half + i * spacing
		verts.append(Vector3(-half, y, 0))
		verts.append(Vector3(half, y, 0))
		indices.append(idx)
		indices.append(idx + 1)
		idx += 2
	for i in range(segments + 1):
		var x = -half + i * spacing
		verts.append(Vector3(x, -half, 0))
		verts.append(Vector3(x, half, 0))
		indices.append(idx)
		indices.append(idx + 1)
		idx += 2
	var arr = []
	arr.resize(ArrayMesh.ARRAY_MAX)
	arr[ArrayMesh.ARRAY_VERTEX] = verts
	arr[ArrayMesh.ARRAY_INDEX] = indices
	am.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arr)
	return am

func _push_chunk(from: float, dur: float) -> void:
	if playback == null:
		return
	var frames = int(dur * MIX_RATE)
	for i in range(frames):
		var t = from + i / MIX_RATE
		var s = _synth(t)
		playback.push_frame(Vector2(s, s))

func _synth(t: float) -> float:
	var dt = t - synth_last_t
	synth_last_t = t
	var bar_pos = fmod(t / BEAT_DUR, 4.0)
	var beat = int(floor(bar_pos))
	var pb = bar_pos - beat
	var epb = fmod(t / (BEAT_DUR * 0.5), 1.0)

	# Kick — four on the floor mit Pitch-Slide
	var kick_env = exp(-pb * 40.0)
	var kick_freq = 50.0 + 40.0 * exp(-pb * 35.0)
	kick_phase = fmod(kick_phase + kick_freq * TAU * dt, TAU)
	var kick = sin(kick_phase) * kick_env

	# Snare auf den Schlägen 1 und 3
	var snare_hit = (beat == 1 or beat == 3) and pb < 0.015
	if snare_hit:
		snare_env = 1.0
	snare_env = snare_env * exp(-dt * 70.0)
	var snare = _noise() * snare_env * 0.5

	# Hihat auf Achteln
	var hat_hit = epb < 0.012
	if hat_hit:
		hihat_env = 1.0
	hihat_env = hihat_env * exp(-dt * 90.0)
	var hat = _noise() * hihat_env * 0.25

	# Bass — Root auf geraden, Quinte auf ungeraden Schlägen
	var bass_trig = pb < 0.02
	if bass_trig:
		bass_env = 1.0
	bass_env = bass_env * exp(-dt * 15.0)
	var bar_index = int(floor(t / (BEAT_DUR * 4.0))) % 4
	var roots = [110.0, 87.31, 65.41, 98.0]
	var root = roots[bar_index]
	var bass_freq = root if beat % 2 == 0 else root * 1.498
	bass_phase = fmod(bass_phase + bass_freq * TAU * dt, TAU)
	var bass = sin(bass_phase) * bass_env * 0.5

	# Lead — Off-Beat-Arpeggio
	var lead_trig = epb < 0.02 and (beat % 2 == 1)
	if lead_trig:
		lead_env = 1.0
	lead_env = lead_env * exp(-dt * 20.0)
	var lead_freq = 523.25 * pow(2.0, (bar_index % 3) * 4.0 / 12.0)
	lead_phase = fmod(lead_phase + lead_freq * TAU * dt, TAU)
	var lead = sin(lead_phase) * lead_env * 0.3

	var out = kick * 1.0 + snare + hat + bass + lead
	out = clamp(out, -1.0, 1.0)
	return out

func _noise() -> float:
	noise_seed = fmod(noise_seed * 9301.0 + 49297.0, 233280.0)
	return (noise_seed / 233280.0) * 2.0 - 1.0

func _process(delta: float) -> void:
	if paused:
		_update_hud()
		return
	song_time += delta
	var target = song_time + 0.15
	while audio_cursor < target - 0.001:
		var chunk = min(0.05, target - audio_cursor)
		_push_chunk(audio_cursor, chunk)
		audio_cursor += chunk
	_animate(song_time, delta)
	_update_hud()

func _animate(t: float, delta: float) -> void:
	var act = int(floor(t / ACT_DUR)) % 4
	var pb = fmod(t, BEAT_DUR) / BEAT_DUR
	var kick = exp(-pb * 40.0)
	var level = clamp(kick * 1.4 + 0.3 + sin(t * 1.7) * 0.25, 0.0, 1.5)
	var beat = float(int(floor(fmod(t / BEAT_DUR, 4.0))))

	var uniforms = [
		["u_time", t],
		["u_beat", beat],
		["u_kick", kick],
		["u_level", level],
		["u_act", float(act)],
	]
	for mat in [mat_core, mat_ring_a, mat_ring_b, mat_grid]:
		for u in uniforms:
			mat.set_shader_parameter(u[0], u[1])
	for pair in tunnel_mats:
		var mat = pair[1] as ShaderMaterial
		mat.set_shader_parameter("u_time", t)
		mat.set_shader_parameter("u_kick", kick)
		mat.set_shader_parameter("u_level", level)
		mat.set_shader_parameter("u_act", float(act))

	var breath = 1.0 + sin(t * 3.0) * 0.15 + kick * 0.4
	core.scale = Vector3(breath, breath, breath)
	core.rotate_object_local(Vector3(0, 1, 0), delta * 0.8)
	core.rotate_object_local(Vector3(1, 0, 0), delta * 0.5)

	ring_a.rotate_object_local(Vector3(0, 1, 0), delta * (1.2 + act * 0.4))
	ring_a.rotate_object_local(Vector3(1, 0, 0), delta * 0.6)
	ring_b.rotate_object_local(Vector3(0, 1, 0), delta * -(0.9 + act * 0.3))
	ring_b.rotate_object_local(Vector3(0, 0, 1), delta * 0.7)

	grid.rotate_object_local(Vector3(0, 0, 1), delta * 0.2)

	var show_tunnel = act >= 2
	var progress = clamp((t - 30.0) / 15.0, 0.0, 1.0)
	for pair in tunnel_mats:
		var mi = pair[0] as MeshInstance3D
		if show_tunnel:
			mi.scale = Vector3(1.0, 1.0, 1.0) * (1.0 + kick * 0.5)
		else:
			mi.scale = Vector3(0, 0, 0)

	_update_camera(t, act, kick, progress)

func _update_camera(t: float, act: float, kick: float, progress: float) -> void:
	if free_cam_active:
		var ang = t * 0.15
		var pos = Vector3(sin(ang) * 7.0, 3.0, cos(ang) * 7.0)
		free_cam.global_transform.origin = pos
		free_cam.look_at(Vector3(0, 1, 0))
		return
	var cam = main_cam
	if act == 2:
		var z = 6.0 - progress * 48.0
		cam.global_transform.origin = Vector3(0, 2.2, z)
		cam.look_at(Vector3(0, 1.0, z - 2.0))
	elif act == 3:
		var ang = t * 0.5
		var z = -42.0 + sin(t * 0.7) * 2.0
		var pos = Vector3(sin(ang) * 4.0, 2.5, z)
		cam.global_transform.origin = pos
		cam.look_at(Vector3(0, 1.0, -40.0))
	else:
		var ang = t * 0.22 + act * 1.1
		var r = 5.5 + sin(t * 0.7) * 0.5 + kick * 1.0
		cam.global_transform.origin = Vector3(sin(ang) * r, 2.0 + kick * 0.5, cos(ang) * r)
		cam.look_at(Vector3(0, 0.5, 0))

func _update_hud() -> void:
	if not hud_visible:
		hud_label.visible = false
		hud_panel.visible = false
		return
	hud_label.visible = true
	hud_panel.visible = true
	var act = int(floor(song_time / ACT_DUR)) % 4
	var pb = fmod(song_time, BEAT_DUR) / BEAT_DUR
	var kick = exp(-pb * 40.0)
	var mode = "PAUSED" if paused else "LIVE"
	var cam_mode = "FREE-CAM" if free_cam_active else "FIXED"
	hud_label.text = "SYNTH//CORE  |  ACT %d / 4  |  %s  |  t = %.2fs  |  kick = %.2f  |  [%s]  [1/2/3] Act  [Space] Pause  [C] Free-Cam  [H] HUD" % [
		act + 1,
		mode,
		song_time,
		kick,
		cam_mode,
	]

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_1:
				song_time = 0.0
				synth_last_t = song_time
			KEY_2:
				song_time = ACT_DUR
				synth_last_t = song_time
			KEY_3:
				song_time = ACT_DUR * 2.0
				synth_last_t = song_time
			KEY_SPACE:
				paused = not paused
			KEY_C:
				free_cam_active = not free_cam_active
				if free_cam_active:
					free_cam.make_current()
				else:
					main_cam.make_current()
			KEY_H:
				hud_visible = not hud_visible
