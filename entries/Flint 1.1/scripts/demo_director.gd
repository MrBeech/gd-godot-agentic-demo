extends Node3D
## NEON FORGE — three-act audio-visual demo (Flint 1.1).
## A NumPy-synthesised 60 s kick/bass/hat/melody track drives a plasma
## core, three dashed energy rings, a reactive grid floor and 900
## instanced spark particles; a canvas post pass adds chromatic
## aberration, vignette, scanlines, a finale flash and master fade.

const BASE := "res://entries/Flint 1.1/"
const PARTICLE_COUNT := 900
const CORE_POS := Vector3(0.0, 0.4, 0.0)
const SCROLL_TEXT := "   ///  FLINT 1.1 PRESENTS  ///  NEON FORGE  ///  THREE ACTS // KICK DRIVES THE GRID  ///  PROCEDURAL SYNTH (NUMPY) + SHADER CHOREOGRAPHY  ///  GREETINGS TO THE C64 AND AMIGA SCENE  ///  "
const SUBTITLES := [
	"sparks rise from the forge",
	"the grid pulses with every beat",
	"release: the forge empties",
]

var timeline: Dictionary = {}
var duration := 60.0
var t := 0.0
var paused := false
var hud_visible := true
var free_cam := false
var cam_angles := Vector2.ZERO

var camera: Camera3D
var core: MeshInstance3D
var core_light: OmniLight3D
var rim_light: OmniLight3D
var rings: Array[MeshInstance3D] = []
var ring_mats: Array[ShaderMaterial] = []
var grid: MeshInstance3D
var particle_mm: MultiMesh
var spark_field: MultiMeshInstance3D
var music: AudioStreamPlayer

var core_mat: ShaderMaterial
var grid_mat: ShaderMaterial
var spark_mat: ShaderMaterial
var post_mat: ShaderMaterial

var p_radius := PackedFloat32Array()
var p_angle0 := PackedFloat32Array()
var p_speed := PackedFloat32Array()
var p_phase := PackedFloat32Array()
var p_size := PackedFloat32Array()
var p_ybase := PackedFloat32Array()
var p_flash := PackedFloat32Array()
var p_fall := PackedFloat32Array()

var hud: Label
var title_label: Label
var subtitle_label: Label
var scroller: RichTextLabel


func _shader_mat(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(BASE + path)
	return m


func _ready() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(BASE + "assets/audio/timeline.json"))
	if not (parsed is Dictionary):
		push_error("FLINT 1.1: timeline.json konnte nicht gelesen werden")
		return
	timeline = parsed
	duration = float(timeline.get("duration", 60.0))
	_build_environment()
	_build_core_and_rings()
	_build_grid()
	_build_sparks()
	_build_post_and_hud()
	music = AudioStreamPlayer.new()
	music.name = "MusicPlayer"
	music.stream = load(BASE + "assets/audio/track.wav")
	add_child(music)
	restart()


func _build_environment() -> void:
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.008, 0.006, 0.03)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.15, 0.12, 0.3)
	env.ambient_light_energy = 0.6
	env.glow_enabled = true
	we.environment = env
	add_child(we)

	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.fov = 62.0
	camera.far = 400.0
	camera.current = true
	add_child(camera)

	core_light = OmniLight3D.new()
	core_light.name = "CoreLight"
	core_light.position = CORE_POS + Vector3(0, 0.4, 0)
	core_light.light_color = Color(1.0, 0.45, 0.12)
	core_light.light_energy = 2.0
	core_light.omni_range = 34.0
	add_child(core_light)

	rim_light = OmniLight3D.new()
	rim_light.name = "RimLight"
	rim_light.position = Vector3(-10.0, 5.0, -7.0)
	rim_light.light_color = Color(0.55, 0.25, 1.0)
	rim_light.light_energy = 1.2
	rim_light.omni_range = 40.0
	add_child(rim_light)

	var sun := DirectionalLight3D.new()
	sun.name = "SunLight"
	sun.rotation_degrees = Vector3(-38.0, -30.0, 0.0)
	sun.light_color = Color(0.45, 0.55, 0.9)
	sun.light_energy = 0.35
	add_child(sun)


func _build_core_and_rings() -> void:
	core_mat = _shader_mat("shaders/core.gdshader")
	var core_mesh := SphereMesh.new()
	core_mesh.radius = 2.2
	core_mesh.height = 4.4
	core_mesh.radial_segments = 48
	core_mesh.rings = 24
	core_mesh.material = core_mat
	core = MeshInstance3D.new()
	core.name = "Core"
	core.mesh = core_mesh
	core.position = CORE_POS
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(core)

	var ring_defs := [
		{"name": "RingInner", "inner": 3.4, "outer": 3.7, "tint": Color(0.2, 0.8, 1.0), "dash": 1.4},
		{"name": "RingMid", "inner": 5.2, "outer": 5.5, "tint": Color(1.0, 0.45, 0.1), "dash": -0.9},
		{"name": "RingOuter", "inner": 7.0, "outer": 7.35, "tint": Color(0.6, 0.25, 1.0), "dash": 0.6},
	]
	for def in ring_defs:
		var mat := _shader_mat("shaders/ring.gdshader")
		mat.set_shader_parameter("tint", def["tint"])
		mat.set_shader_parameter("dash_speed", float(def["dash"]))
		ring_mats.append(mat)
		var torus := TorusMesh.new()
		torus.inner_radius = float(def["inner"])
		torus.outer_radius = float(def["outer"])
		torus.rings = 128
		torus.ring_segments = 10
		torus.material = mat
		var ring := MeshInstance3D.new()
		ring.name = str(def["name"])
		ring.mesh = torus
		ring.position = CORE_POS
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)
		rings.append(ring)


func _build_grid() -> void:
	grid_mat = _shader_mat("shaders/grid.gdshader")
	var grid_mesh := PlaneMesh.new()
	grid_mesh.size = Vector2(180.0, 180.0)
	grid_mesh.material = grid_mat
	var grid_inst := MeshInstance3D.new()
	grid_inst.name = "Grid"
	grid_inst.mesh = grid_mesh
	grid_inst.position = Vector3(0.0, -5.2, 0.0)
	grid_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(grid_inst)
	grid = grid_inst


func _build_sparks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var palette: Array[Color] = [
		Color(0.2, 0.8, 1.0),
		Color(1.0, 0.45, 0.1),
		Color(0.6, 0.25, 1.0),
		Color(1.0, 0.9, 0.7),
	]
	for i in range(PARTICLE_COUNT):
		var radius := 2.8 + pow(rng.randf(), 1.3) * 8.0
		p_radius.append(radius)
		p_angle0.append(rng.randf() * TAU)
		p_speed.append(rng.randf_range(0.4, 1.1))
		p_phase.append(rng.randf() * TAU)
		p_size.append(0.5 + pow(rng.randf(), 2.0) * 1.2)
		p_ybase.append(rng.randf_range(-1.0, 1.0) * (0.3 + radius * 0.2))
		p_flash.append(rng.randf())
		p_fall.append(rng.randf())

	spark_mat = _shader_mat("shaders/spark.gdshader")
	var pmesh := SphereMesh.new()
	pmesh.radius = 0.05
	pmesh.height = 0.1
	pmesh.radial_segments = 6
	pmesh.rings = 3
	pmesh.material = spark_mat

	particle_mm = MultiMesh.new()
	particle_mm.transform_format = MultiMesh.TRANSFORM_3D
	particle_mm.use_colors = true
	particle_mm.mesh = pmesh
	particle_mm.instance_count = PARTICLE_COUNT
	for i in range(PARTICLE_COUNT):
		particle_mm.set_instance_color(i, palette[i % palette.size()])
		var pos := Vector3(p_radius[i], 0.0, 0.0)
		particle_mm.set_instance_transform(i, Transform3D(Basis(), pos))

	var inst := MultiMeshInstance3D.new()
	inst.name = "SparkField"
	inst.multimesh = particle_mm
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)
	spark_field = inst


func _build_post_and_hud() -> void:
	var post_layer := CanvasLayer.new()
	post_layer.name = "PostLayer"
	post_layer.layer = 5
	add_child(post_layer)
	post_mat = _shader_mat("shaders/post.gdshader")
	var post_rect := ColorRect.new()
	post_rect.name = "Post"
	post_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	post_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post_rect.material = post_mat
	post_layer.add_child(post_rect)

	var hud_layer := CanvasLayer.new()
	hud_layer.name = "HUDLayer"
	hud_layer.layer = 10
	add_child(hud_layer)

	title_label = Label.new()
	title_label.name = "Title"
	title_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	title_label.position = Vector2(-640, 52)
	title_label.size = Vector2(1280, 72)
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.add_theme_font_size_override("font_size", 46)
	title_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.55))
	title_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	title_label.add_theme_constant_override("outline_size", 10)
	hud_layer.add_child(title_label)

	subtitle_label = Label.new()
	subtitle_label.name = "Subtitle"
	subtitle_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	subtitle_label.position = Vector2(-640, 128)
	subtitle_label.size = Vector2(1280, 40)
	subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle_label.add_theme_font_size_override("font_size", 20)
	subtitle_label.add_theme_color_override("font_color", Color(0.75, 0.85, 1.0))
	subtitle_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	subtitle_label.add_theme_constant_override("outline_size", 6)
	hud_layer.add_child(subtitle_label)

	hud = Label.new()
	hud.name = "HUD"
	hud.position = Vector2(14, 10)
	hud.add_theme_font_size_override("font_size", 15)
	hud.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	hud.add_theme_constant_override("outline_size", 4)
	hud_layer.add_child(hud)

	scroller = RichTextLabel.new()
	scroller.name = "Scroller"
	scroller.bbcode_enabled = true
	scroller.fit_content = false
	scroller.scroll_active = false
	scroller.autowrap_mode = TextServer.AUTOWRAP_OFF
	scroller.position = Vector2(0, 648)
	scroller.size = Vector2(4200, 44)
	scroller.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroller.add_theme_font_size_override("normal_font_size", 27)
	scroller.text = "[wave amp=38 freq=6][rainbow freq=0.14 sat=0.75 val=1.0]%s[/rainbow][/wave]" % SCROLL_TEXT
	hud_layer.add_child(scroller)


func restart() -> void:
	t = 0.0
	paused = false
	if music:
		music.play(0.0)


func jump_to_act(i: int) -> void:
	var acts: Array = timeline.get("acts", [])
	if acts.is_empty():
		return
	i = clampi(i, 0, acts.size() - 1)
	t = float(acts[i]["start"])
	paused = false
	if music:
		music.play(t)


func _curve(curve_name: String, time_s: float) -> float:
	var arr: Array = timeline.get(curve_name, [])
	if arr.is_empty():
		return 0.0
	var fps := float(timeline.get("fps", 60))
	var idx := clampi(int(time_s * fps), 0, arr.size() - 1)
	return float(arr[idx])


func sample_timeline(ts: float) -> Dictionary:
	var acts: Array = timeline.get("acts", [])
	if acts.is_empty():
		return {"act_idx": 0, "act_pos": 0.0, "act_name": "", "kick": 0.0, "bass": 0.0, "hat": 0.0, "melody": 0.0, "rms": 0.0, "heat": 0.0}
	var act_idx := 0
	for i in range(acts.size()):
		if ts >= float(acts[i]["start"]):
			act_idx = i
	var pos := 1.0
	if act_idx + 1 < acts.size():
		var span := float(acts[act_idx + 1]["start"]) - float(acts[act_idx]["start"])
		pos = clampf((ts - float(acts[act_idx]["start"])) / span, 0.0, 1.0)
	return {
		"act_idx": act_idx,
		"act_pos": pos,
		"act_name": str(acts[act_idx]["name"]),
		"kick": _curve("kick", ts),
		"bass": _curve("bass", ts),
		"hat": _curve("hat", ts),
		"melody": _curve("melody", ts),
		"rms": _curve("rms", ts),
		"heat": clampf(pos, 0.0, 1.0),
	}


func _update_particles(time_s: float, s: Dictionary) -> void:
	var kick := float(s["kick"])
	var bass := float(s["bass"])
	var heat := float(s["heat"])
	var emberfall := smoothstep(45.0, 60.0, time_s)
	for i in range(PARTICLE_COUNT):
		var angle := p_angle0[i] + time_s * p_speed[i] * (1.0 + bass * 0.25)
		var radius := p_radius[i] * (1.0 + heat * 0.25)
		radius += emberfall * (1.0 + p_fall[i] * 4.0)
		var y := p_ybase[i] * (1.0 + 0.2 * sin(time_s * 0.5 + p_phase[i] * 2.0))
		y += 0.2 * sin(angle * 3.0 + p_phase[i] * 1.7) - emberfall * p_fall[i] * 2.0
		var flash_scale := 1.0
		if p_flash[i] < kick:
			flash_scale = 1.55
		var sc := p_size[i] * (0.7 + kick * 0.3) * flash_scale
		var pos := Vector3(cos(angle) * radius, y, sin(angle) * radius)
		particle_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * sc), pos))


func _camera_path(time_s: float) -> Vector3:
	var angle := time_s * 0.15
	var f := clampf(time_s / 20.0, 0.0, 1.0)
	var radius := 26.0 + (14.0 - 26.0) * f
	return Vector3(cos(angle) * radius, 6.0, sin(angle) * radius)


func _process(delta: float) -> void:
	if not paused:
		t += delta
		if t >= duration:
			t = 0.0
			if music:
				music.play(0.0)
	var s := sample_timeline(t)
	var kick := float(s["kick"])
	var bass := float(s["bass"])
	var hat := float(s["hat"])
	var melody := float(s["melody"])
	var heat := float(s["heat"])
	var act_idx := int(s["act_idx"])

	# shader uniforms
	core_mat.set_shader_parameter("u_time", t)
	core_mat.set_shader_parameter("kick", kick)
	core_mat.set_shader_parameter("bass", bass)
	core_mat.set_shader_parameter("melody", melody)
	core_mat.set_shader_parameter("heat", heat)
	grid_mat.set_shader_parameter("u_time", t)
	grid_mat.set_shader_parameter("kick", kick)
	grid_mat.set_shader_parameter("bass", bass)
	grid_mat.set_shader_parameter("heat", heat)
	for rm in ring_mats:
		rm.set_shader_parameter("u_time", t)
		rm.set_shader_parameter("intensity", 0.65 + heat * 0.8 + kick * 0.5)
	spark_mat.set_shader_parameter("kick", kick)
	spark_mat.set_shader_parameter("intensity", 0.65 + heat * 0.4 + hat * 0.15)

	var fade := clampf(minf(t / 1.5, (duration - t) / 1.5), 0.0, 1.0)
	var flash := clampf((t - (duration - 1.5)) / 1.5, 0.0, 1.0) * (0.7 + kick * 0.3)
	post_mat.set_shader_parameter("kick", kick)
	post_mat.set_shader_parameter("melody", melody)
	post_mat.set_shader_parameter("u_time", t)
	post_mat.set_shader_parameter("fade", fade)
	post_mat.set_shader_parameter("flash", flash)

	# core, rings and lights
	var core_scale := 0.92 + heat * 0.22 + kick * 0.15 + bass * 0.05
	core.scale = Vector3(core_scale, core_scale * (0.94 + 0.06 * sin(t * 1.7)), core_scale)
	core.rotation.y = t * (0.15 + heat * 0.3)
	var ring_speeds := [0.5, -0.34, 0.22]
	var ring_tilts := [0.42, 1.15, 0.85]
	for ri in range(rings.size()):
		rings[ri].rotation = Vector3(
			ring_tilts[ri] + sin(t * ring_speeds[ri]) * 0.35,
			t * ring_speeds[ri] * 1.7,
			ring_tilts[ri] * 0.6 + cos(t * ring_speeds[ri] * 0.8) * 0.3)
	core_light.light_energy = 1.8 + kick * 1.6 + heat * 1.2 + flash * 2.0
	rim_light.light_energy = 0.9 + melody * 1.4 + hat * 0.5

	# particles, camera
	_update_particles(t, s)
	var cam_pos := _camera_path(t)
	camera.global_position = cam_pos
	camera.look_at(CORE_POS + Vector3(0.0, 0.25 * sin(t * 0.6), 0.0), Vector3.UP)
	if free_cam:
		camera.rotate_y(cam_angles.x)
		camera.rotate_x(cam_angles.y)
	camera.fov = 60.0 + kick * 2.5 + heat * 4.0

	# titles, HUD, scroller
	var acts: Array = timeline.get("acts", [])
	var act_start := 0.0
	if not acts.is_empty():
		act_start = float(acts[act_idx]["start"])
	var since := t - act_start
	if title_label:
		title_label.text = str(s["act_name"])
		title_label.modulate.a = clampf(1.0 - absf(since - 2.2) / 2.2, 0.0, 1.0)
		title_label.scale = Vector2.ONE * (1.0 + kick * 0.04)
	if subtitle_label:
		subtitle_label.text = SUBTITLES[act_idx] if act_idx < SUBTITLES.size() else ""
		subtitle_label.modulate.a = clampf(1.0 - absf(since - 2.8) / 2.8, 0.0, 0.95)
	var view_w := get_viewport().get_visible_rect().size.x
	if view_w < 10.0:
		view_w = 1280.0
	var scroll_w := scroller.size.x * 0.5
	if scroller:
		scroller.position.x = view_w - fmod(t * 170.0, view_w + scroll_w)
	if hud:
		hud.text = "NEON FORGE (Flint 1.1)  |  %s  |  t=%05.1f/%.0f s  |  %s\n[1/2/3] Akt  [Space] Pause  [C] Free-Cam  [H] HUD  [R] Restart  [ESC] Launcher" % [
			str(s["act_name"]), t, duration, "PAUSED" if paused else "PLAY"]
		var hud_layer := get_node_or_null("HUDLayer") as CanvasLayer
		if hud_layer:
			hud_layer.visible = hud_visible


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
				paused = not paused
				if music:
					music.stream_paused = paused
			KEY_C:
				free_cam = not free_cam
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if free_cam else Input.MOUSE_MODE_VISIBLE
				if not free_cam:
					cam_angles = Vector2.ZERO
			KEY_H:
				hud_visible = not hud_visible
			KEY_R:
				restart()
	elif event is InputEventMouseMotion and free_cam:
		cam_angles += event.relative * 0.003


func _exit_tree() -> void:
	if music:
		music.stop()
	if free_cam:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
