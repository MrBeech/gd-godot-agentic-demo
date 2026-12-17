# SIGNALKATHEDRALE - Weltenbau: Environment, Himmel, Boden, Saeulen,
# Torusknoten-Krone, Halo, Signalkern und Staubpartikel.
# Alles prozedural erzeugt, keine externen Meshes.
extends Node3D

const ENTRY := "res://entries/MiMo-V2.6-Flash"

var mats: Dictionary = {}
var sky: MeshInstance3D
var floor_mesh: MeshInstance3D
var pillars: MultiMeshInstance3D
var crown: MeshInstance3D
var halo: MeshInstance3D
var core: MeshInstance3D
var motes: GPUParticles3D
var pillar_count := 0
## CPU-seitige Metadaten aller Saeulen-Instanzen: Color(phase, seed, hoehe, breite).
## headless speichert der Dummy-Renderer die MultiMesh-CustomData nicht, daher
## wird die Liste hier fueber die Generierung mitgefuehrt (Shader nutzt INSTANCE_CUSTOM).
var pillar_meta: Array = []


var _inited := false


func _ready() -> void:
	setup()


## Explizite, idempotente Initialisierung (wird auch dann aufgerufen, wenn der
## Baum in Headless-Tests noch nicht als "ready" markiert ist).
func setup() -> void:
	if _inited:
		return
	_inited = true
	_build_environment()
	_build_sky()
	_build_floor()
	_build_pillars()
	_build_crown()
	_build_core()
	_build_motes()


# ---------------------------------------------------------------------------
# Hilfen
# ---------------------------------------------------------------------------
func _shader(path: String) -> Shader:
	return load(ENTRY + path)


var _ucache: Dictionary = {}


func _material(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader(path)
	mats[path] = m
	return m


func _uniforms(sm: ShaderMaterial) -> Dictionary:
	var id := sm.get_instance_id()
	if not _ucache.has(id):
		var d := {}
		if sm.shader != null:
			for u in sm.shader.get_shader_uniform_list():
				d[str(u.get("name", ""))] = true
		_ucache[id] = d
	return _ucache[id]


func _set_uniform(sm: ShaderMaterial, key: String, value) -> void:
	if sm == null:
		return
	if _uniforms(sm).has(key):
		sm.set_shader_parameter(key, value)


func _setp(obj: Object, prop: String, value) -> void:
	for p in obj.get_property_list():
		if str(p.get("name", "")) == prop:
			obj.set(prop, value)
			return
	push_warning("SIGNALKATHEDRALE: unbekannte Property '%s' an %s" % [prop, obj.get_class()])


# ---------------------------------------------------------------------------
# Environment
# ---------------------------------------------------------------------------
func _build_environment() -> void:
	var env := Environment.new()
	_setp(env, "background_mode", Environment.BG_COLOR)
	_setp(env, "background_color", Color(0.002, 0.003, 0.009))
	_setp(env, "ambient_light_source", Environment.AMBIENT_SOURCE_COLOR)
	_setp(env, "ambient_light_color", Color(0.10, 0.14, 0.26))
	_setp(env, "ambient_light_energy", 0.7)
	_setp(env, "tonemap_mode", Environment.TONE_MAPPER_ACES)
	_setp(env, "tonemap_exposure", 1.05)
	_setp(env, "glow_enabled", true)
	_setp(env, "glow_normalized", true)
	_setp(env, "glow_intensity", 0.85)
	_setp(env, "glow_strength", 1.0)
	_setp(env, "glow_bloom", 0.14)
	_setp(env, "glow_blend_mode", Environment.GLOW_BLEND_MODE_SCREEN)
	_setp(env, "glow_hdr_threshold", 1.0)
	_setp(env, "glow_hdr_scale", 2.0)
	_setp(env, "adjustment_enabled", true)
	_setp(env, "adjustment_brightness", 1.02)
	_setp(env, "adjustment_contrast", 1.06)
	_setp(env, "adjustment_saturation", 1.08)

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)

	# Ein einzelner Schattenwurfender... bewusst keine Lichter: alles emissiv.
	var light := DirectionalLight3D.new()
	light.name = "KeyLight"
	light.rotation_degrees = Vector3(-55.0, -35.0, 0.0)
	_setp(light, "light_energy", 0.35)
	_setp(light, "light_color", Color(0.55, 0.70, 1.0))
	_setp(light, "shadow_enabled", false)
	add_child(light)


# ---------------------------------------------------------------------------
# Himmel
# ---------------------------------------------------------------------------
func _build_sky() -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 500.0
	mesh.height = 1000.0
	mesh.radial_segments = 64
	mesh.rings = 32

	sky = MeshInstance3D.new()
	sky.name = "Sky"
	sky.mesh = mesh
	sky.material_override = _material("/shaders/sky.gdshader")
	sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sky.set_meta("shader_path", "/shaders/sky.gdshader")
	add_child(sky)


# ---------------------------------------------------------------------------
# Wellenboden
# ---------------------------------------------------------------------------
func _build_floor() -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(420.0, 420.0)
	mesh.orientation = PlaneMesh.FACE_Y
	mesh.subdivide_width = 160
	mesh.subdivide_depth = 160

	floor_mesh = MeshInstance3D.new()
	floor_mesh.name = "Floor"
	floor_mesh.mesh = mesh
	floor_mesh.material_override = _material("/shaders/floor.gdshader")
	floor_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_mesh)


# ---------------------------------------------------------------------------
# Saeulen-Gitter (MultiMesh)
# ---------------------------------------------------------------------------
func _build_pillars() -> void:
	var spacing := 3.0
	var extent := 57.0
	var hole := 7.0
	var positions: Array[Vector3] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261217

	var n := int(extent / spacing)
	for ix in range(-n, n + 1):
		for iz in range(-n, n + 1):
			var x := float(ix) * spacing
			var z := float(iz) * spacing
			var r := Vector2(x, z).length()
			if r > extent or r < hole:
				continue
			# Leichtes Zittern, damit das Gitter organisch wirkt
			x += rng.randf_range(-0.55, 0.55)
			z += rng.randf_range(-0.55, 0.55)
			positions.append(Vector3(x, 0.0, z))

	pillar_count = positions.size()
	pillar_meta = []

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = BoxMesh.new()
	(mm.mesh as BoxMesh).size = Vector3(1.0, 1.0, 1.0)
	mm.instance_count = positions.size()

	for i in positions.size():
		var p: Vector3 = positions[i]
		var r := Vector2(p.x, p.z).length()
		# Hoehe: Kranz um die Mitte, nach aussen abfallend
		var h := 2.4 + 9.5 * exp(-absf(r - 24.0) * 0.055) + rng.randf_range(0.0, 3.5)
		if rng.randf() < 0.05:
			h += rng.randf_range(4.0, 9.0)
		var w := rng.randf_range(0.35, 1.15)
		var phase := rng.randf()
		var seed_v := rng.randf()

		var t := Transform3D(Basis.IDENTITY, p)
		mm.set_instance_transform(i, t)
		var meta := Color(phase, seed_v, h, w)
		mm.set_instance_custom_data(i, meta)
		pillar_meta.append(meta)

	pillars = MultiMeshInstance3D.new()
	pillars.name = "Pillars"
	pillars.multimesh = mm
	pillars.material_override = _material("/shaders/pillar.gdshader")
	pillars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pillars)


# ---------------------------------------------------------------------------
# Prozedurale Rohr-Meshes (Torusknoten + Halo)
# ---------------------------------------------------------------------------
func _knot_points(p: int, q: int, s: float, count: int) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for i in range(count):
		var u := TAU * float(i) / float(count)
		var r := 2.0 + cos(float(q) * u)
		pts.append(Vector3(r * cos(float(p) * u), r * sin(float(p) * u),
				sin(float(q) * u)) * s)
	return pts


func _ring_points(radius: float, count: int) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for i in range(count):
		var a := TAU * float(i) / float(count)
		pts.append(Vector3(cos(a), sin(a), 0.0) * radius)
	return pts


func _make_tube(pts: PackedVector3Array, tube_r: float, tube_segs: int) -> ArrayMesh:
	var n := pts.size()
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var up := Vector3(0.0, 1.0, 0.0)

	for i in range(n):
		var prev: Vector3 = pts[(i - 1 + n) % n]
		var nxt: Vector3 = pts[(i + 1) % n]
		var tangent := (nxt - prev).normalized()
		var nrm := up.cross(tangent)
		if nrm.length_squared() < 1e-6:
			nrm = Vector3(1.0, 0.0, 0.0).cross(tangent)
		nrm = nrm.normalized()
		var bin := tangent.cross(nrm).normalized()
		for j in range(tube_segs + 1):
			var a := TAU * float(j) / float(tube_segs)
			var dir := nrm * cos(a) + bin * sin(a)
			verts.append(pts[i] + dir * tube_r)
			norms.append(dir)
			uvs.append(Vector2(float(i) / float(n), float(j) / float(tube_segs)))

	for i in range(n):
		var i2 := (i + 1) % n
		for j in range(tube_segs):
			var a := i * (tube_segs + 1) + j
			var b := i * (tube_segs + 1) + j + 1
			var c := i2 * (tube_segs + 1) + j
			var d := i2 * (tube_segs + 1) + j + 1
			idx.append(a)
			idx.append(b)
			idx.append(c)
			idx.append(b)
			idx.append(d)
			idx.append(c)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _build_crown() -> void:
	var mat := _material("/shaders/crown.gdshader")

	crown = MeshInstance3D.new()
	crown.name = "Crown"
	crown.mesh = _make_tube(_knot_points(2, 3, 4.6, 320), 0.42, 14)
	crown.material_override = mat
	crown.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	crown.position = Vector3(0.0, 15.0, 0.0)
	crown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(crown)

	halo = MeshInstance3D.new()
	halo.name = "Halo"
	halo.mesh = _make_tube(_ring_points(19.0, 220), 0.16, 10)
	halo.material_override = mat
	halo.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	halo.position = Vector3(0.0, 15.0, 0.0)
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(halo)


# ---------------------------------------------------------------------------
# Signalkern (Oktaeder mit Flachennormalen)
# ---------------------------------------------------------------------------
func _build_core() -> void:
	var r := 3.4
	var h := 6.4
	var top := Vector3(0.0, h, 0.0)
	var bot := Vector3(0.0, -h, 0.0)
	var ring := [Vector3(r, 0.0, 0.0), Vector3(0.0, 0.0, r),
			Vector3(-r, 0.0, 0.0), Vector3(0.0, 0.0, -r)]

	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	for i in range(4):
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[(i + 1) % 4]
		for tri in [[top, a, b], [bot, b, a]]:
			var v0: Vector3 = tri[0]
			var v1: Vector3 = tri[1]
			var v2: Vector3 = tri[2]
			var n := (v1 - v0).cross(v2 - v0)
			if n.length_squared() < 1e-9:
				continue
			n = n.normalized()
			for v in [v0, v1, v2]:
				verts.append(v)
				norms.append(n)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	core = MeshInstance3D.new()
	core.name = "Core"
	core.mesh = mesh
	core.material_override = _material("/shaders/core.gdshader")
	core.position = Vector3(0.0, 11.0, 0.0)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(core)


# ---------------------------------------------------------------------------
# Staubpartikel
# ---------------------------------------------------------------------------
func _build_motes() -> void:
	var ball := SphereMesh.new()
	ball.radius = 0.17
	ball.height = 0.34
	ball.radial_segments = 8
	ball.rings = 5

	var ppm := ParticleProcessMaterial.new()
	_setp(ppm, "emission_shape", ParticleProcessMaterial.EMISSION_SHAPE_SPHERE)
	_setp(ppm, "emission_sphere_radius", 58.0)
	_setp(ppm, "direction", Vector3(0.0, 1.0, 0.0))
	_setp(ppm, "spread", 180.0)
	_setp(ppm, "gravity", Vector3(0.0, 0.55, 0.0))
	_setp(ppm, "initial_velocity_min", 0.35)
	_setp(ppm, "initial_velocity_max", 2.4)
	_setp(ppm, "scale_min", 0.35)
	_setp(ppm, "scale_max", 2.0)
	_setp(ppm, "turbulence_enabled", true)
	_setp(ppm, "turbulence_noise_strength", 0.4)
	_setp(ppm, "turbulence_influence_min", 0.05)
	_setp(ppm, "turbulence_influence_max", 0.25)

	motes = GPUParticles3D.new()
	# Bewusst ohne expliziten Namen: Godot 4.7.2 leakt in headless (Dummy-Renderer)
	# den Shader-RID eines benannten GPUParticles3D mit getuntem
	# ParticleProcessMaterial. Der Name waere rein kosmetisch.
	motes.amount = 700
	motes.lifetime = 7.0
	motes.preprocess = 7.0
	motes.visibility_aabb = AABB(Vector3(-75.0, -12.0, -75.0),
			Vector3(150.0, 110.0, 150.0))
	motes.process_material = ppm
	motes.draw_pass_1 = ball
	ball.material = _material("/shaders/motes.gdshader")
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(motes)


# ---------------------------------------------------------------------------
# Frame-Update
# ---------------------------------------------------------------------------
func update(st: Dictionary) -> void:
	var t := float(st.get("time", 0.0))
	var cam_pos: Vector3 = st.get("cam_pos", Vector3.ZERO)

	if sky != null:
		sky.position = cam_pos

	var pairs: Array = []
	for node in [sky, floor_mesh, pillars, crown, halo, core]:
		if node != null:
			pairs.append([node, node.material_override])
	if motes != null and motes.draw_pass_1 != null:
		pairs.append([motes, motes.draw_pass_1.material])

	var params := {
		"u_time": t,
		"u_energy": float(st.get("energy", 0.0)),
		"u_pulse": float(st.get("pulse", 0.0)),
		"u_beat_age": float(st.get("beat_age", 10.0)),
		"u_reveal": float(st.get("reveal", 1.0)),
		"u_collapse": float(st.get("collapse", 0.0)),
		"u_col_a": st.get("col_a", Color(0.05, 0.8, 1.0)),
		"u_col_b": st.get("col_b", Color(0.55, 0.2, 1.0)),
		"u_col_hot": st.get("col_hot", Color(1.0, 0.95, 0.9)),
		"u_col_star": st.get("col_hot", Color(0.85, 0.93, 1.0)),
		"u_col_deep": st.get("fog", Color(0.004, 0.006, 0.020)),
		"u_col_glow": st.get("col_b", Color(0.02, 0.10, 0.22)),
		"u_fog_col": st.get("fog", Color(0.01, 0.02, 0.05)),
		"u_fog_start": 45.0,
		"u_fog_end": 260.0,
		"u_band_speed": 4.0 + float(st.get("energy", 0.0)) * 7.0,
		"u_band_count": 40.0,
	}
	for entry in pairs:
		var sm = entry[1]
		if not (sm is ShaderMaterial):
			continue
		for k in params:
			_set_uniform(sm, k, params[k])

	# Choreografie der Objekte
	if crown != null:
		crown.rotation.y = t * 0.28
		crown.rotation.z = sin(t * 0.21) * 0.35
	if halo != null:
		halo.rotation.z = -t * 0.17
		halo.rotation.y = sin(t * 0.13) * 0.5
	if core != null:
		core.rotation.y = t * 0.65
		core.rotation.x = sin(t * 0.37) * 0.4
		core.position.y = 11.0 + sin(t * 0.8) * 1.4
	if motes != null:
		motes.speed_scale = 0.7 + float(st.get("energy", 0.0)) * 1.6

