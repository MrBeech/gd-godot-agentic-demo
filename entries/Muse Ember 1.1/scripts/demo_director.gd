extends Node3D
## EMBER ORBIT — three-act orbital demo (Muse Ember 1.1).
## A plasma core, three dashed energy rings, a reactive grid floor and
## 2400 MultiMesh orbital embers, all choreographed by the kick/bass/hat/
## melody curves in assets/audio/timeline.json (see pipeline/gen_audio.py).
## Acts: I IGNITION (0-18.75s) -> II ORBITAL BLOOM (18.75-41.25s)
##       -> III EMBERFALL (41.25-60s).

const BASE := "res://entries/Muse Ember 1.1/"
const PARTICLE_COUNT := 2400
const CORE_POS := Vector3(0.0, 0.4, 0.0)
const SCROLL_TEXT := "   ///  MUSE EMBER 1.1 PRESENTS  ///  EMBER ORBIT  ///  2400 EMBERS IN ORBIT  ///  PROCEDURAL PLASMA CORE + NUMPY SYNTH  ///  GREETINGS TO THE C64 AND AMIGA SCENE  ///  CODE IS CHOREOGRAPHY  ///   "
const SUBTITLES := [
	"2400 embers wake around a cooling star",
	"the ring ignites — orbit becomes bloom",
	"emberfall: the star gives its light back",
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
var halo: MeshInstance3D
var core_light: OmniLight3D
var rim_light: OmniLight3D
var rings: Array[MeshInstance3D] = []
var ring_mats: Array[ShaderMaterial] = []
var sky_dome: MeshInstance3D
var monoliths: Node3D
var particles_mm: MultiMesh
var music: AudioStreamPlayer

var core_mat: ShaderMaterial
var grid_mat: ShaderMaterial
var particle_mat: ShaderMaterial
var sky_mat: ShaderMaterial
var post_mat: ShaderMaterial

var hud: Label
var title_label: Label
var subtitle_label: Label
var scroller: RichTextLabel

# Per-particle orbital data (filled once in _build_particles).
var p_radius := PackedFloat32Array()
var p_angle0 := PackedFloat32Array()
var p_speed := PackedFloat32Array()
var p_ybase := PackedFloat32Array()
var p_phase := PackedFloat32Array()
var p_size := PackedFloat32Array()
var p_flash := PackedFloat32Array()
var p_fall := PackedFloat32Array()


func _shader_mat(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(BASE + path)
	return m


func _ready() -> void:
	timeline = JSON.parse_string(FileAccess.get_file_as_string(BASE + "assets/audio/timeline.json"))
	duration = float(timeline.get("duration", 60.0))

	_build_environment()
	_build_sky_and_grid()
	_build_core_and_rings()
	_build_particles()
	_build_monoliths()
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


func _build_sky_and_grid() -> void:
	sky_mat = _shader_mat("shaders/skydome.gdshader")
	var sky_mesh := SphereMesh.new()
	sky_mesh.radius = 85.0
	sky_mesh.height = 170.0
	sky_mesh.radial_segments = 32
	sky_mesh.rings = 16
	sky_mesh.material = sky_mat
	sky_dome = MeshInstance3D.new()
	sky_dome.name = "SkyDome"
	sky_dome.mesh = sky_mesh
	sky_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sky_dome)

	grid_mat = _shader_mat("shaders/grid.gdshader")
	var grid_mesh := PlaneMesh.new()
	grid_mesh.size = Vector2(180.0, 180.0)
	grid_mesh.material = grid_mat
	var grid := MeshInstance3D.new()
	grid.name = "Grid"
	grid.mesh = grid_mesh
	grid.position = Vector3(0.0, -5.2, 0.0)
	grid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(grid)


func _build_core_and_rings() -> void:
	core_mat = _shader_mat("shaders/core.gdshader")
	var core_mesh := SphereMesh.new()
	core_mesh.radius = 2.0
	core_mesh.height = 4.0
	core_mesh.radial_segments = 48
	core_mesh.rings = 24
	core_mesh.material = core_mat
	core = MeshInstance3D.new()
	core.name = "Core"
	core.mesh = core_mesh
	core.position = CORE_POS
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(core)

	var halo_mat := StandardMaterial3D.new()
	halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	halo_mat.albedo_color = Color(1.0, 0.4, 0.08, 0.055)
	halo_mat.cull_mode = BaseMaterial3D.CULL_BACK
	var halo_mesh := SphereMesh.new()
	halo_mesh.radius = 2.6
	halo_mesh.height = 5.2
	halo_mesh.radial_segments = 32
	halo_mesh.rings = 16
	halo_mesh.material = halo_mat
	halo = MeshInstance3D.new()
	halo.name = "Halo"
	halo.mesh = halo_mesh
	halo.position = CORE_POS
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(halo)

	var ring_defs := [
		{"name": "RingInner", "inner": 3.05, "outer": 3.3, "tint": Color(1.0, 0.45, 0.1), "speed": 1.6},
		{"name": "RingMid", "inner": 4.4, "outer": 4.72, "tint": Color(1.0, 0.2, 0.75), "speed": -1.1},
		{"name": "RingOuter", "inner": 5.95, "outer": 6.35, "tint": Color(0.25, 0.8, 1.0), "speed": 0.7},
	]
	for def in ring_defs:
		var mat := _shader_mat("shaders/ring.gdshader")
		mat.set_shader_parameter("tint", def["tint"])
		mat.set_shader_parameter("dash_speed", float(def["speed"]))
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


func _build_particles() -> void:
	particle_mat = _shader_mat("shaders/particles.gdshader")
	var pmesh := SphereMesh.new()
	pmesh.radius = 0.045
	pmesh.height = 0.09
	pmesh.radial_segments = 6
	pmesh.rings = 3
	pmesh.material = particle_mat

	particles_mm = MultiMesh.new()
	particles_mm.transform_format = MultiMesh.TRANSFORM_3D
	particles_mm.use_colors = true
	particles_mm.mesh = pmesh
	particles_mm.instance_count = PARTICLE_COUNT

	var rng := RandomNumberGenerator.new()
	rng.seed = 1101
	var palette: Array[Color] = [
		Color(1.0, 0.42, 0.06), Color(1.0, 0.68, 0.12), Color(1.0, 0.22, 0.65),
		Color(0.62, 0.3, 1.0), Color(0.3, 0.8, 1.0), Color(1.0, 0.9, 0.7),
	]
	for i in range(PARTICLE_COUNT):
		var radius := 2.7 + pow(rng.randf(), 1.35) * 9.6
		var ang_speed := (2.4 / radius) * rng.randf_range(0.7, 1.3)
		if rng.randf() < 0.14:
			ang_speed = -ang_speed
		p_radius.append(radius)
		p_angle0.append(rng.randf() * TAU)
		p_speed.append(ang_speed)
		p_ybase.append(rng.randf_range(-1.0, 1.0) * (0.35 + radius * 0.17))
		p_phase.append(rng.randf() * TAU)
		p_size.append(0.4 + pow(rng.randf(), 2.0) * 1.25)
		p_flash.append(rng.randf())
		p_fall.append(rng.randf())
		var col: Color = palette[rng.randi_range(0, palette.size() - 1)]
		var bright := rng.randf_range(0.55, 1.25)
		particles_mm.set_instance_color(i, Color(col.r * bright, col.g * bright, col.b * bright, 1.0))
		particles_mm.set_instance_transform(i, Transform3D(Basis(), CORE_POS))

	var inst := MultiMeshInstance3D.new()
	inst.name = "ParticleField"
	inst.multimesh = particles_mm
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)


func _build_monoliths() -> void:
	monoliths = Node3D.new()
	monoliths.name = "Monoliths"
	add_child(monoliths)
	var mats: Array[StandardMaterial3D] = []
	for c in [Color(0.5, 0.2, 0.95), Color(0.15, 0.6, 0.9)]:
		var m := StandardMaterial3D.new()
		m.albedo_color = c.darkened(0.55)
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 0.9
		mats.append(m)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in range(14):
		var h := rng.randf_range(4.0, 11.0)
		var box := BoxMesh.new()
		box.size = Vector3(0.65, h, 0.65)
		box.material = mats[i % 2]
		var mi := MeshInstance3D.new()
		mi.mesh = box
		var ang := TAU * float(i) / 14.0 + rng.randf_range(-0.08, 0.08)
		var rad := rng.randf_range(16.0, 24.0)
		mi.position = Vector3(cos(ang) * rad, -5.2 + h * 0.5, sin(ang) * rad)
		mi.rotation.y = -ang
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		monoliths.add_child(mi)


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
	if music and (music.playing or music.stream_paused):
		music.stream_paused = false
		music.play(t)


func _curve(curve_name: String, time_s: float) -> float:
	var arr: Array = timeline.get(curve_name, [])
	if arr.is_empty():
		return 0.0
	var idx := clampi(int(time_s * float(timeline.get("fps", 60))), 0, arr.size() - 1)
	return float(arr[idx])


## Returns reactive values + act info for time `ts`.
func sample_timeline(ts: float) -> Dictionary:
	var acts: Array = timeline.get("acts", [])
	var act_idx := 0
	for i in range(acts.size()):
		if ts >= float(acts[i]["start"]):
			act_idx = i
	var pos := float(act_idx)
	if act_idx + 1 < acts.size():
		var nxt := float(acts[act_idx + 1]["start"])
		pos += smoothstep(nxt - 2.0, nxt, ts)
	return {
		"act_idx": act_idx,
		"act_pos": pos,
		"act_name": str(acts[act_idx]["name"]) if not acts.is_empty() else "",
		"kick": _curve("kick", ts), "bass": _curve("bass", ts),
		"hat": _curve("hat", ts), "melody": _curve("melody", ts),
		"rms": _curve("rms", ts),
		"heat": clampf(0.25 + pos * 0.375, 0.0, 1.0),
	}


func _camera_path(time_s: float) -> Vector3:
	var angle: float
	if time_s < 18.75:
		angle = -0.9 + time_s * 0.07
	elif time_s < 41.25:
		angle = 0.4125 + (time_s - 18.75) * 0.24
	else:
		angle = 5.8125 + (time_s - 41.25) * 0.38
	var r0 := lerpf(23.0, 13.5, clampf(time_s / 18.75, 0.0, 1.0))
	var r1 := 13.0 + sin(maxf(0.0, time_s - 18.75) * 0.45) * 1.7
	var r2 := 11.81 - clampf((time_s - 41.25) / 18.75, 0.0, 1.0) * 4.6 + sin(maxf(0.0, time_s - 41.25) * 0.8) * 0.7
	var radius: float
	if time_s < 16.75:
		radius = r0
	elif time_s < 18.75:
		radius = lerpf(r0, r1, smoothstep(16.75, 18.75, time_s))
	elif time_s < 39.25:
		radius = r1
	elif time_s < 41.25:
		radius = lerpf(r1, r2, smoothstep(39.25, 41.25, time_s))
	else:
		radius = r2
	var h0 := lerpf(7.5, 3.4, clampf(time_s / 18.75, 0.0, 1.0)) + sin(time_s * 0.4) * 0.6
	var h1 := 3.4 + sin(maxf(0.0, time_s - 18.75) * 0.55) * 2.3
	var h2 := 3.3 - clampf((time_s - 41.25) / 18.75, 0.0, 1.0) * 1.6 + sin(maxf(0.0, time_s - 41.25) * 0.7) * 0.9
	var height: float
	if time_s < 16.75:
		height = h0
	elif time_s < 18.75:
		height = lerpf(h0, h1, smoothstep(16.75, 18.75, time_s))
	elif time_s < 39.25:
		height = h1
	elif time_s < 41.25:
		height = lerpf(h1, h2, smoothstep(39.25, 41.25, time_s))
	else:
		height = h2
	return Vector3(cos(angle) * radius, height, sin(angle) * radius)


func _update_particles(time_s: float, s: Dictionary) -> void:
	var kick := float(s["kick"])
	var bass := float(s["bass"])
	var bloom := smoothstep(18.75, 23.5, time_s) * (1.0 - smoothstep(38.0, 41.25, time_s) * 0.35)
	var emberfall := smoothstep(41.25, 57.0, time_s)
	for i in range(PARTICLE_COUNT):
		var radius := p_radius[i]
		var angle := p_angle0[i] + time_s * p_speed[i] * (1.0 + bass * 0.18)
		angle += bloom * 0.55 * sin(radius * 0.45 - time_s * 0.7 + p_phase[i] * 0.3)
		var rad := radius * (1.0 + 0.1 * sin(time_s * 0.6 + p_phase[i]) + kick * 0.05)
		rad *= 1.0 + bloom * 0.16 * sin(angle * 2.0 + p_phase[i])
		rad += emberfall * (1.2 + p_fall[i] * 5.5)
		var y := CORE_POS.y + p_ybase[i] * (1.0 + 0.3 * sin(time_s * 0.5 + p_phase[i] * 2.0))
		y += 0.35 * sin(angle * 3.0 + p_phase[i])
		y -= emberfall * emberfall * p_fall[i] * 5.0
		var flash_scale := 1.0
		if p_flash[i] < kick:
			flash_scale = 1.55
		var sc := p_size[i] * (0.8 + kick * 0.25) * flash_scale
		var pos := Vector3(cos(angle) * rad, y, sin(angle) * rad)
		particles_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * sc), pos))


func _process(delta: float) -> void:
	if not paused:
		t += delta
		if t >= duration:
			t = 0.0
			music.play(0.0)
	var s := sample_timeline(t)
	var kick := float(s["kick"])
	var bass := float(s["bass"])
	var hat := float(s["hat"])
	var melody := float(s["melody"])
	var heat := float(s["heat"])
	var act_pos := float(s["act_pos"])
	var act_idx := int(s["act_idx"])

	# --- shader uniforms ---
	core_mat.set_shader_parameter("u_time", t)
	core_mat.set_shader_parameter("kick", kick)
	core_mat.set_shader_parameter("bass", bass)
	core_mat.set_shader_parameter("melody", melody)
	core_mat.set_shader_parameter("heat", heat)
	grid_mat.set_shader_parameter("u_time", t)
	grid_mat.set_shader_parameter("kick", kick)
	grid_mat.set_shader_parameter("bass", bass)
	grid_mat.set_shader_parameter("heat", heat)
	particle_mat.set_shader_parameter("kick", kick)
	particle_mat.set_shader_parameter("intensity", 0.65 + heat * 0.4 + hat * 0.15)
	sky_mat.set_shader_parameter("u_time", t)
	sky_mat.set_shader_parameter("heat", heat)
	var fade := clampf(minf(t / 1.5, (duration - t) / 1.5), 0.0, 1.0)
	var flash := clampf((t - 57.8) / 1.3, 0.0, 1.0) * (0.7 + kick * 0.3)
	post_mat.set_shader_parameter("kick", kick)
	post_mat.set_shader_parameter("melody", melody)
	post_mat.set_shader_parameter("u_time", t)
	post_mat.set_shader_parameter("fade", fade)
	post_mat.set_shader_parameter("flash", flash)
	for rm in ring_mats:
		rm.set_shader_parameter("u_time", t)
		rm.set_shader_parameter("intensity", 0.65 + heat * 0.8 + kick * 0.5)

	# --- core, halo, rings, lights ---
	var core_scale := 0.92 + heat * 0.22 + kick * 0.15 + bass * 0.05
	core.scale = Vector3(core_scale, core_scale * (0.94 + 0.06 * sin(t * 1.7)), core_scale)
	core.rotation.y = t * (0.15 + heat * 0.3)
	halo.scale = Vector3.ONE * (1.05 + kick * 0.35 + heat * 0.3 + flash * 0.5)
	halo.rotation.y = -t * 0.2
	var ring_speeds := [0.5, -0.34, 0.22]
	var ring_tilts := [0.42, 1.15, 0.85]
	for ri in range(rings.size()):
		rings[ri].rotation = Vector3(
			ring_tilts[ri] + sin(t * ring_speeds[ri]) * 0.35,
			t * ring_speeds[ri] * 1.7,
			ring_tilts[ri] * 0.6 + cos(t * ring_speeds[ri] * 0.8) * 0.3)
	core_light.light_energy = 1.8 + kick * 1.6 + heat * 1.2 + flash * 2.0
	core_light.light_color = Color(1.0, 0.45, 0.12).lerp(Color(1.0, 0.25, 0.7), clampf(act_pos - 1.0, 0.0, 1.0))
	rim_light.light_energy = 0.9 + melody * 1.4 + hat * 0.5

	# --- particles, sky, monoliths ---
	_update_particles(t, s)
	sky_dome.rotation.y = t * 0.006
	monoliths.rotation.y = t * 0.02

	# --- camera choreography ---
	var cam_pos := _camera_path(t)
	cam_pos.y += sin(t * 31.0) * kick * 0.05
	camera.global_position = cam_pos
	camera.look_at(CORE_POS + Vector3(0, 0.25 * sin(t * 0.6), 0), Vector3.UP)
	camera.rotate_z((sin(t * 9.0) * kick * 0.012) + (smoothstep(41.25, 60.0, t) * 0.1 * sin(t * 0.5)))
	if free_cam:
		camera.rotate_y(cam_angles.x)
		camera.rotate_x(cam_angles.y)
	camera.fov = 60.0 + kick * 2.5 + heat * 4.0

	# --- titles, HUD, scroller ---
	var acts: Array = timeline.get("acts", [])
	var act_start := float(acts[act_idx]["start"]) if not acts.is_empty() else 0.0
	var since := t - act_start
	title_label.text = str(s["act_name"])
	title_label.modulate.a = clampf(1.0 - absf(since - 2.2) / 2.2, 0.0, 1.0)
	title_label.scale = Vector2.ONE * (1.0 + kick * 0.04)
	title_label.pivot_offset = title_label.size * 0.5
	subtitle_label.text = SUBTITLES[act_idx] if act_idx < SUBTITLES.size() else ""
	subtitle_label.modulate.a = clampf(1.0 - absf(since - 2.8) / 2.8, 0.0, 1.0) * 0.95

	var view_w := get_viewport().get_visible_rect().size.x
	if view_w < 10.0:
		view_w = 1280.0
	var scroll_w := scroller.size.x * 0.5
	scroller.position.x = view_w - fmod(t * 170.0, view_w + scroll_w)

	var hud_layer := get_node("HUDLayer") as CanvasLayer
	hud_layer.visible = hud_visible
	hud.text = "EMBER ORBIT (Muse Ember 1.1)  |  %s  |  t=%05.1f/%.0f s  |  %s\n[1/2/3] Akt  [Space] Pause  [C] Free-Cam (Maus)  [H] HUD  [R] Restart  [ESC] Launcher" % [
		s["act_name"], t, duration, "PAUSED" if paused else "PLAY"]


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
