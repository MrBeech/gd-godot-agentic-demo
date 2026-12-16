extends Node3D

@export var duration_sec: float = 60.0

@onready var camera: Camera3D = $CameraRig/Camera3D
@onready var camera_rig: Node3D = $CameraRig
@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var sun: DirectionalLight3D = $Sun
@onready var audio: AudioStreamPlayer = $AudioStreamPlayer
@onready var crystals_root: Node3D = $Crystals
@onready var ground: MeshInstance3D = $Ground
@onready var hud: CanvasLayer = $HUD
@onready var title_label: Label = $HUD/Root/Title
@onready var info_label: Label = $HUD/Root/Info
@onready var act_label: Label = $HUD/Root/Act
@onready var time_label: Label = $HUD/Root/Time
@onready var progress_bar: ProgressBar = $HUD/Root/ProgressBar
@onready var flash_rect: ColorRect = $HUD/Root/Flash

var t: float = 0.0
var paused_demo: bool = false
var free_cam: bool = false
var hud_visible: bool = true
var act_index: int = 0
var flash: float = 0.0
var crystals: Array[MeshInstance3D] = []
var crystal_base: Array[Transform3D] = []
var crystal_phase: Array[float] = []
var crystal_axis: Array[Vector3] = []

const ACTS = [
	{"name": "ACT I  //  FORMATION", "start": 0.0},
	{"name": "ACT II //  FRACTURE", "start": 20.0},
	{"name": "ACT III//  AURORA COLLAPSE", "start": 40.0}
]

func _ready() -> void:
	randomize()
	_build_crystals()
	_apply_act(0, true)
	_update_hud()
	audio.play()

func _build_crystals() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	var crystal_shader: Shader = load("res://entries/Iceman/shaders/crystal.gdshader")
	var palette := [
		Color(0.25, 0.75, 1.0),
		Color(0.15, 0.95, 0.75),
		Color(0.55, 0.45, 1.0),
		Color(0.7, 0.9, 1.0)
	]

	for i in range(28):
		var mesh := _make_crystal_mesh(rng.randf_range(0.35, 0.9), rng.randf_range(1.2, 3.8), rng.randi_range(5, 7))
		var mi := MeshInstance3D.new()
		mi.name = "Crystal_%02d" % i
		mi.mesh = mesh
		var mat := ShaderMaterial.new()
		mat.shader = crystal_shader
		var col: Color = palette[i % palette.size()]
		mat.set_shader_parameter("albedo", Color(col.r * 0.5, col.g * 0.6, col.b * 0.7, 1.0))
		mat.set_shader_parameter("emission_color", col)
		mat.set_shader_parameter("emission_strength", 1.2 + rng.randf() * 0.8)
		mat.set_shader_parameter("pulse_speed", 0.8 + rng.randf() * 1.8)
		mat.set_shader_parameter("pulse_amount", 0.35)
		mat.set_shader_parameter("roughness", 0.06 + rng.randf() * 0.08)
		mi.material_override = mat

		var radius := rng.randf_range(1.5, 9.0)
		var ang := rng.randf() * TAU
		var x := cos(ang) * radius
		var z := sin(ang) * radius
		var y := rng.randf_range(-0.2, 0.6)
		var basis := Basis.IDENTITY
		basis = basis.rotated(Vector3.UP, rng.randf() * TAU)
		basis = basis.rotated(Vector3.RIGHT, rng.randf_range(-0.35, 0.35))
		basis = basis.rotated(Vector3.FORWARD, rng.randf_range(-0.35, 0.35))
		var sc := rng.randf_range(0.7, 1.4)
		basis = basis.scaled(Vector3(sc, sc, sc))
		mi.transform = Transform3D(basis, Vector3(x, y, z))

		crystals_root.add_child(mi)
		crystals.append(mi)
		crystal_base.append(mi.transform)
		crystal_phase.append(rng.randf() * TAU)
		crystal_axis.append(Vector3(rng.randf_range(-0.2, 0.2), 1.0, rng.randf_range(-0.2, 0.2)).normalized())

	# Hero crystal in center
	var hero_mesh := _make_crystal_mesh(1.1, 5.2, 6)
	var hero := MeshInstance3D.new()
	hero.name = "CrystalHero"
	hero.mesh = hero_mesh
	var hmat := ShaderMaterial.new()
	hmat.shader = crystal_shader
	hmat.set_shader_parameter("albedo", Color(0.18, 0.35, 0.5, 1.0))
	hmat.set_shader_parameter("emission_color", Color(0.5, 0.9, 1.0))
	hmat.set_shader_parameter("emission_strength", 2.2)
	hmat.set_shader_parameter("pulse_speed", 1.0)
	hmat.set_shader_parameter("pulse_amount", 0.25)
	hero.material_override = hmat
	hero.transform = Transform3D(Basis.IDENTITY.scaled(Vector3(1.2, 1.2, 1.2)), Vector3(0.0, -0.1, 0.0))
	crystals_root.add_child(hero)
	crystals.append(hero)
	crystal_base.append(hero.transform)
	crystal_phase.append(0.0)
	crystal_axis.append(Vector3.UP)

func _make_crystal_mesh(radius: float, height: float, sides: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var top := Vector3(0.0, height * 0.55, 0.0)
	var bottom := Vector3(0.0, -height * 0.45, 0.0)
	var ring: Array[Vector3] = []
	for i in range(sides):
		var a := float(i) / float(sides) * TAU
		var r := radius * (0.85 + 0.15 * sin(float(i) * 1.7))
		ring.append(Vector3(cos(a) * r, 0.0, sin(a) * r))

	# top cap
	for i in range(sides):
		var a := ring[i]
		var b := ring[(i + 1) % sides]
		var n := ((b - a).cross(top - a)).normalized()
		st.set_normal(n)
		st.add_vertex(a)
		st.set_normal(n)
		st.add_vertex(b)
		st.set_normal(n)
		st.add_vertex(top)

	# bottom cap
	for i in range(sides):
		var a := ring[(i + 1) % sides]
		var b := ring[i]
		var n := ((b - a).cross(bottom - a)).normalized()
		st.set_normal(n)
		st.add_vertex(a)
		st.set_normal(n)
		st.add_vertex(b)
		st.set_normal(n)
		st.add_vertex(bottom)

	st.index()
	return st.commit()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE:
				_toggle_pause()
			KEY_C:
				free_cam = not free_cam
				_update_hud()
			KEY_H:
				hud_visible = not hud_visible
				hud.visible = hud_visible
			KEY_1:
				_jump_to_act(0)
			KEY_2:
				_jump_to_act(1)
			KEY_3:
				_jump_to_act(2)

func _toggle_pause() -> void:
	paused_demo = not paused_demo
	audio.stream_paused = paused_demo
	_update_hud()

func _jump_to_act(index: int) -> void:
	index = clampi(index, 0, ACTS.size() - 1)
	t = float(ACTS[index]["start"])
	audio.seek(t)
	audio.stream_paused = paused_demo
	if not audio.playing:
		audio.play()
		audio.seek(t)
	_apply_act(index, true)
	flash = 0.6
	_update_hud()

func _process(delta: float) -> void:
	if paused_demo:
		_update_flash(delta)
		return

	t += delta
	if t >= duration_sec:
		t = duration_sec
		_update_scene(0.0)
		_update_hud()
		# hold final frame
		return

	_update_act()
	_update_scene(delta)
	_update_flash(delta)
	_update_hud()

func _update_act() -> void:
	var new_act := 0
	for i in range(ACTS.size()):
		if t >= float(ACTS[i]["start"]):
			new_act = i
	if new_act != act_index:
		_apply_act(new_act, false)

func _apply_act(index: int, immediate: bool) -> void:
	act_index = index
	flash = 0.35 if not immediate else 0.15

	var env := world_env.environment
	match act_index:
		0:
			sun.light_energy = 0.6
			sun.light_color = Color(0.7, 0.85, 1.0)
			env.glow_intensity = 0.6
			env.fog_density = 0.015
			_set_aurora(0.5, Color(0.1, 0.8, 0.7), Color(0.2, 0.4, 1.0))
		1:
			sun.light_energy = 1.2
			sun.light_color = Color(0.75, 0.9, 1.0)
			env.glow_intensity = 1.0
			env.fog_density = 0.010
			_set_aurora(1.1, Color(0.2, 1.0, 0.7), Color(0.8, 0.3, 1.0))
		2:
			sun.light_energy = 1.6
			sun.light_color = Color(0.9, 0.95, 1.0)
			env.glow_intensity = 1.5
			env.fog_density = 0.006
			_set_aurora(1.8, Color(0.4, 1.0, 0.8), Color(1.0, 0.4, 0.9))

	# push crystal intensity
	for i in range(crystals.size()):
		var mat := crystals[i].material_override as ShaderMaterial
		if mat:
			var base_strength := 1.0
			var speed := 1.0
			if act_index == 0:
				base_strength = 0.9
				speed = 0.8
			elif act_index == 1:
				base_strength = 1.8
				speed = 1.8
			else:
				base_strength = 2.8
				speed = 2.6
			mat.set_shader_parameter("emission_strength", base_strength + fmod(float(i), 3.0) * 0.2)
			mat.set_shader_parameter("pulse_speed", speed + fmod(float(i), 5.0) * 0.1)

func _set_aurora(intensity: float, col_a: Color, col_b: Color) -> void:
	var sky_mat := world_env.environment.sky.sky_material as ShaderMaterial
	if sky_mat:
		sky_mat.set_shader_parameter("aurora_intensity", intensity)
		sky_mat.set_shader_parameter("aurora_color_a", col_a)
		sky_mat.set_shader_parameter("aurora_color_b", col_b)

func _update_scene(delta: float) -> void:
	var env := world_env.environment

	# camera choreography
	if not free_cam:
		var cam_pos := Vector3.ZERO
		var look_at := Vector3(0.0, 1.5, 0.0)
		if act_index == 0:
			var a := t * 0.18
			var r := 11.0 - t * 0.05
			cam_pos = Vector3(cos(a) * r, 2.8 + sin(t * 0.2) * 0.6, sin(a) * r)
			look_at = Vector3(0.0, 1.8 + sin(t * 0.3) * 0.2, 0.0)
		elif act_index == 1:
			var tt := t - 20.0
			var a := 1.2 + tt * 0.35
			var r := 8.5 - sin(tt * 0.25) * 1.5
			cam_pos = Vector3(cos(a) * r, 2.2 + sin(tt * 0.6) * 1.2, sin(a) * r)
			look_at = Vector3(0.0, 2.0, 0.0)
		else:
			var tt := t - 40.0
			var a := 2.5 + tt * 0.45
			var r := 7.0 + sin(tt * 0.3) * 1.0
			cam_pos = Vector3(cos(a) * r, 3.5 + sin(tt * 0.4) * 1.5, sin(a) * r)
			look_at = Vector3(sin(tt * 0.2) * 1.5, 2.2 + cos(tt * 0.3) * 0.5, 0.0)
		camera_rig.global_position = camera_rig.global_position.lerp(cam_pos, 1.0) if delta <= 0.0 else camera_rig.global_position.lerp(cam_pos, clamp(delta * 2.5, 0.0, 1.0))
		camera.look_at(look_at, Vector3.UP)
	else:
		# simple free cam drift control
		var speed := 4.0 * delta
		var move := Vector3.ZERO
		if Input.is_key_pressed(KEY_W): move.z -= speed
		if Input.is_key_pressed(KEY_S): move.z += speed
		if Input.is_key_pressed(KEY_A): move.x -= speed
		if Input.is_key_pressed(KEY_D): move.x += speed
		if Input.is_key_pressed(KEY_Q): move.y -= speed
		if Input.is_key_pressed(KEY_E): move.y += speed
		camera_rig.translate(move)

	# animate crystals
	var beat := 0.0
	if act_index >= 1:
		var bpm := 120.0
		var beat_phase := fmod(t * bpm / 60.0, 1.0)
		beat = exp(-beat_phase * 6.0)

	for i in range(crystals.size()):
		var mi := crystals[i]
		var base := crystal_base[i]
		var phase := crystal_phase[i]
		var axis := crystal_axis[i]
		var sway := sin(t * 0.7 + phase) * 0.08
		var bob := sin(t * (0.6 + fmod(float(i), 4.0) * 0.05) + phase) * 0.15

		var pos := base.origin + Vector3(0.0, bob, 0.0)
		var rot_basis := base.basis.rotated(axis, t * (0.08 + fmod(float(i), 3.0) * 0.02) + sway * 0.1)

		# Act 2 fracture/pulse
		if act_index == 1:
			var pulse := 1.0 + beat * 0.08 * (1.0 + fmod(float(i), 5.0) * 0.02)
			rot_basis = rot_basis.scaled(Vector3(pulse, 1.0 + beat * 0.12, pulse))
			pos.y += beat * 0.12 * sin(phase)
		elif act_index == 2:
			var pulse := 1.0 + beat * 0.14 * (1.0 + fmod(float(i), 4.0) * 0.03)
			var spread := 1.0 + (t - 40.0) * 0.008 * (0.3 + fmod(float(i), 7.0) * 0.1)
			pos = Vector3(base.origin.x * spread, base.origin.y + bob * 1.5, base.origin.z * spread)
			rot_basis = rot_basis.scaled(Vector3(pulse, 1.0 + beat * 0.2, pulse))

		mi.transform = Transform3D(rot_basis, pos)

	# ground pulse
	var ground_mat := ground.get_active_material(0) as ShaderMaterial
	if ground_mat:
		var ground_glow := 0.6 + (0.4 if act_index == 0 else (0.9 if act_index == 1 else 1.4)) * (0.6 + 0.4 * beat)
		ground_mat.set_shader_parameter("emission_strength", ground_glow)

	# fog / glow breathing
	env.glow_strength = 0.9 + 0.2 * sin(t * 0.5) + (0.3 if act_index == 2 else 0.0)
	var sky_mat := env.sky.sky_material as ShaderMaterial
	if sky_mat:
		var base_aurora := 0.5
		if act_index == 1:
			base_aurora = 1.1
		elif act_index == 2:
			base_aurora = 1.8
		sky_mat.set_shader_parameter("aurora_intensity", base_aurora + beat * 0.6)

func _update_flash(delta: float) -> void:
	if flash > 0.0:
		flash = max(0.0, flash - delta * 1.5)
	flash_rect.color = Color(0.8, 0.95, 1.0, flash * 0.35)

func _update_hud() -> void:
	act_label.text = ACTS[act_index]["name"]
	var state := "PAUSED" if paused_demo else "PLAYING"
	var cam := "FREE CAM" if free_cam else "CINEMATIC"
	info_label.text = "%s  |  %s  |  [1/2/3] Act  [Space] Pause  [C] Cam  [H] HUD" % [state, cam]
	var mins := int(t) / 60
	var secs := int(t) % 60
	var dmins := int(duration_sec) / 60
	var dsecs := int(duration_sec) % 60
	time_label.text = "%02d:%02d / %02d:%02d" % [mins, secs, dmins, dsecs]
	progress_bar.max_value = duration_sec
	progress_bar.value = t
