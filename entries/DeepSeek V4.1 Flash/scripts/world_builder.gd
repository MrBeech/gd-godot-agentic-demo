extends RefCounted

## Procedural scenery builder for HANAMI // NOCTURNE.
## Everything is generated deterministically from code: sky + fog environment,
## layered mountain silhouettes, stylised water, a myojin-style torii gate,
## an ancient blossom tree on a rock island, stone lanterns, foreground rocks
## and a MultiMesh fleet of floating paper lanterns.

const BASE := "res://entries/DeepSeek V4.1 Flash/"
const WATER_SHADER := BASE + "shaders/water.gdshader"
const LANTERN_SHADER := BASE + "shaders/floating_lantern.gdshader"
const MOON_DIR := Vector3(-0.02, 0.36, -0.93)

const TREE_ORIGIN := Vector3(-11.0, 0.0, -8.0)
const GATE_ORIGIN := Vector3(0.0, 0.0, -16.0)
const CANOPY_CLUSTERS := [
	[Vector3(0.0, 10.6, 0.0), 4.4],
	[Vector3(4.3, 9.9, 1.5), 3.2],
	[Vector3(-4.5, 9.9, -0.8), 3.4],
	[Vector3(1.5, 10.8, -3.4), 3.0],
	[Vector3(-1.6, 10.7, 3.2), 3.1],
	[Vector3(5.6, 9.0, 2.6), 2.2],
	[Vector3(-5.8, 9.0, -2.2), 2.4],
	[Vector3(2.6, 12.0, -5.0), 1.9],
	[Vector3(-2.8, 12.2, 5.0), 2.0],
]


static func standard_material(albedo: Color, roughness: float = 0.7,
		emission: Color = Color(0.0, 0.0, 0.0), emission_energy: float = 0.0,
		metallic: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.roughness = roughness
	mat.metallic = metallic
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = emission_energy
	return mat


static func add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material,
		rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	parent.add_child(mi)
	return mi


static func add_cylinder(parent: Node3D, r_top: float, r_bottom: float, height: float,
		pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO, sides: int = 24) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = r_top
	mesh.bottom_radius = r_bottom
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 2
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	parent.add_child(mi)
	return mi


static func add_sphere(parent: Node3D, radius: float, height: float, pos: Vector3,
		mat: Material, scale: Vector3 = Vector3.ONE, sides: int = 28) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = int(sides / 2)
	mi.mesh = mesh
	mi.position = pos
	mi.scale = scale
	mi.material_override = mat
	parent.add_child(mi)
	return mi


static func add_limb(parent: Node3D, from: Vector3, to: Vector3, r_from: float, r_to: float,
		mat: Material, sides: int = 12) -> MeshInstance3D:
	var delta := to - from
	var length := delta.length()
	if length < 0.001:
		return null
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = r_to
	mesh.bottom_radius = r_from
	mesh.height = length
	mesh.radial_segments = sides
	mesh.rings = 2
	mi.mesh = mesh
	var y_axis := delta / length
	var x_ref := Vector3.FORWARD if absf(y_axis.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var x_axis := y_axis.cross(x_ref).normalized()
	var z_axis := x_axis.cross(y_axis).normalized()
	mi.transform = Transform3D(Basis(x_axis, y_axis, z_axis), (from + to) * 0.5)
	mi.material_override = mat
	parent.add_child(mi)
	return mi


# ----------------------------------------------------------------------------
# environment + lights
# ----------------------------------------------------------------------------

static func build_environment(root: Node3D, sky_shader: Shader) -> Dictionary:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = sky_shader
	sky_mat.set_shader_parameter("u_moon_dir", MOON_DIR.normalized())
	sky_mat.set_shader_parameter("u_moon_color", Color(0.95, 0.92, 0.82))
	sky_mat.set_shader_parameter("u_zenith", Color(0.018, 0.028, 0.085))
	sky_mat.set_shader_parameter("u_horizon", Color(0.07, 0.11, 0.24))
	sky_mat.set_shader_parameter("u_glow", Color(0.18, 0.28, 0.48))
	sky_mat.set_shader_parameter("u_accent", Color(0.55, 0.72, 1.0))
	sky_mat.set_shader_parameter("u_clouds", 0.55)
	sky.sky_material = sky_mat
	env.sky = sky

	env.background_energy_multiplier = 1.0
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.65
	env.ambient_light_sky_contribution = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.tonemap_white = 1.45

	env.glow_enabled = true
	env.glow_intensity = 0.62
	env.glow_strength = 1.0
	env.glow_bloom = 0.12
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_hdr_threshold = 1.0
	env.glow_hdr_scale = 2.0

	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.05, 0.075, 0.16)
	env.fog_light_energy = 0.55
	env.fog_density = 0.0055
	env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = 0.0

	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.05
	env.adjustment_saturation = 1.08

	var world_env := WorldEnvironment.new()
	world_env.name = "HanamiEnvironment"
	world_env.environment = env
	root.add_child(world_env)

	var moon_light := DirectionalLight3D.new()
	moon_light.name = "MoonLight"
	moon_light.light_color = Color(0.62, 0.72, 0.98)
	moon_light.light_energy = 0.5
	moon_light.shadow_enabled = false
	moon_light.transform = Transform3D(Basis.looking_at(-MOON_DIR.normalized(), Vector3.UP), Vector3(0.0, 30.0, 0.0))
	root.add_child(moon_light)

	var fill_light := DirectionalLight3D.new()
	fill_light.name = "HorizonFill"
	fill_light.light_color = Color(0.85, 0.55, 0.75)
	fill_light.light_energy = 0.25
	fill_light.shadow_enabled = false
	fill_light.transform = Transform3D(Basis.looking_at(Vector3(0.35, -0.45, -0.82).normalized(), Vector3.UP), Vector3(0.0, 18.0, 10.0))
	root.add_child(fill_light)

	return {
		"environment": env,
		"sky_material": sky_mat,
		"moon_light": moon_light,
		"fill_light": fill_light,
	}


# ----------------------------------------------------------------------------
# distant mountains
# ----------------------------------------------------------------------------

static func _build_ridge(parent: Node3D, z: float, max_height: float, half_width: float,
		seed_value: float, color: Color, unlit: bool = true) -> MeshInstance3D:
	var segments := 88
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var points: Array = []
	for i in range(segments + 1):
		var u := float(i) / float(segments)
		var x := lerpf(-half_width, half_width, u)
		var taper := pow(sin(PI * clampf(u, 0.0, 1.0)), 0.45)
		var h := 0.52 + 0.26 * sin(u * 8.3 + seed_value) + 0.15 * sin(u * 19.7 + seed_value * 2.3)
		h += 0.08 * sin(u * 43.0 + seed_value * 4.1)
		var top := maxf(0.6, h * max_height * taper)
		points.append(Vector2(x, top))
	for i in range(segments):
		var a: Vector2 = points[i]
		var b: Vector2 = points[i + 1]
		var bl := Vector3(a.x, -8.0, z)
		var br := Vector3(b.x, -8.0, z)
		var tr := Vector3(b.x, b.y, z)
		var tl := Vector3(a.x, a.y, z)
		for v in [bl, br, tr, bl, tr, tl]:
			st.set_normal(Vector3(0.0, 0.0, 1.0))
			st.set_uv(Vector2(v.x, v.y))
			st.add_vertex(v)
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if unlit:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.roughness = 1.0
	mi.material_override = mat
	mi.name = "Ridge_%d" % int(absf(z))
	parent.add_child(mi)
	return mi


static func build_mountains(root: Node3D) -> Node3D:
	var holder := Node3D.new()
	holder.name = "MountainRidges"
	root.add_child(holder)
	_build_ridge(holder, -235.0, 46.0, 210.0, 1.7, Color(0.050, 0.068, 0.130))
	_build_ridge(holder, -190.0, 30.0, 170.0, 4.2, Color(0.036, 0.052, 0.105))
	_build_ridge(holder, -145.0, 17.0, 140.0, 7.9, Color(0.026, 0.040, 0.082))
	return holder


# ----------------------------------------------------------------------------
# water
# ----------------------------------------------------------------------------

static func build_water(root: Node3D) -> Dictionary:
	var water := MeshInstance3D.new()
	water.name = "NightWater"
	var plane := PlaneMesh.new()
	plane.size = Vector2(560.0, 560.0)
	water.mesh = plane
	water.position = Vector3(0.0, 0.0, -40.0)
	var mat := ShaderMaterial.new()
	mat.shader = load(WATER_SHADER)
	mat.set_shader_parameter("u_gate", Vector2(GATE_ORIGIN.x, GATE_ORIGIN.z))
	mat.set_shader_parameter("u_tree", Vector2(TREE_ORIGIN.x, TREE_ORIGIN.z))
	water.material_override = mat
	root.add_child(water)
	return {"mesh": water, "material": mat}


# ----------------------------------------------------------------------------
# torii gate
# ----------------------------------------------------------------------------

static func build_torii(root: Node3D) -> Dictionary:
	var gate := Node3D.new()
	gate.name = "ToriiGate"
	gate.position = GATE_ORIGIN
	root.add_child(gate)

	var vermillion := standard_material(Color(0.46, 0.06, 0.045), 0.62, Color(0.36, 0.028, 0.022), 0.55)
	var trim := standard_material(Color(0.95, 0.16, 0.09), 0.4, Color(1.0, 0.18, 0.1), 1.1)
	var charcoal := standard_material(Color(0.028, 0.028, 0.04), 0.5, Color(0.02, 0.03, 0.06), 0.5, 0.25)
	var stone := standard_material(Color(0.09, 0.10, 0.125), 0.88, Color(0.01, 0.015, 0.025), 0.3)
	var gold := standard_material(Color(0.85, 0.6, 0.22), 0.32, Color(1.0, 0.64, 0.24), 1.3, 0.8)
	var paper := standard_material(Color(1.0, 0.78, 0.48), 0.5, Color(1.0, 0.64, 0.32), 2.6)

	# pillars with a slight inward lean
	for side in [-1.0, 1.0]:
		var x: float = 3.1 * side
		add_cylinder(gate, 0.40, 0.50, 8.5, Vector3(x, 3.85, 0.0), vermillion,
			Vector3(0.0, 0.0, -1.8 * side), 24)
		add_cylinder(gate, 0.63, 0.66, 0.5, Vector3(x, 0.22, 0.0), charcoal, Vector3.ZERO, 24)
		add_box(gate, Vector3(1.4, 0.42, 1.4), Vector3(x, 0.1, 0.0), stone)
		# glowing lacquer strips on the pillar faces
		add_box(gate, Vector3(0.12, 3.6, 0.08), Vector3(x, 4.15, 0.47), trim)
		# hanging paper lantern with cord and caps
		add_cylinder(gate, 0.02, 0.02, 0.62, Vector3(x - 0.95 * side, 6.16, 0.0), charcoal, Vector3.ZERO, 8)
		add_sphere(gate, 0.30, 0.60, Vector3(x - 0.95 * side, 5.66, 0.0), paper, Vector3(1.0, 1.38, 1.0), 20)
		add_cylinder(gate, 0.17, 0.17, 0.08, Vector3(x - 0.95 * side, 6.08, 0.0), charcoal, Vector3.ZERO, 16)
		add_cylinder(gate, 0.17, 0.17, 0.08, Vector3(x - 0.95 * side, 5.24, 0.0), charcoal, Vector3.ZERO, 16)

	# nuki (lower crossbeam)
	add_box(gate, Vector3(9.6, 0.5, 0.52), Vector3(0.0, 6.55, 0.0), vermillion)
	# gakuzuka plaque frame + golden tablet
	add_box(gate, Vector3(0.82, 1.06, 0.18), Vector3(0.0, 7.38, 0.16), charcoal)
	add_box(gate, Vector3(0.58, 0.80, 0.08), Vector3(0.0, 7.38, 0.27), gold)
	# shimaki (upper beam)
	add_box(gate, Vector3(10.4, 0.42, 0.72), Vector3(0.0, 8.18, 0.0), vermillion)
	# glowing trim strip under the curved kasagi
	add_box(gate, Vector3(8.9, 0.09, 0.94), Vector3(0.0, 8.52, 0.0), trim)
	# kasagi (curved top lintel): centre + two raised wings
	add_box(gate, Vector3(8.6, 0.56, 0.9), Vector3(0.0, 8.84, 0.0), charcoal)
	add_box(gate, Vector3(1.9, 0.56, 0.9), Vector3(5.1, 8.98, 0.0), charcoal, Vector3(0.0, 0.0, 8.6))
	add_box(gate, Vector3(1.9, 0.56, 0.9), Vector3(-5.1, 8.98, 0.0), charcoal, Vector3(0.0, 0.0, -8.6))
	# vermilion end caps
	add_box(gate, Vector3(0.14, 0.62, 0.96), Vector3(6.05, 9.12, 0.0), trim, Vector3(0.0, 0.0, 8.6))
	add_box(gate, Vector3(0.14, 0.62, 0.96), Vector3(-6.05, 9.12, 0.0), trim, Vector3(0.0, 0.0, -8.6))

	var lights: Array[OmniLight3D] = []
	for side in [-1.0, 1.0]:
		var light := OmniLight3D.new()
		light.name = "HangingLanternLight_%s" % ("L" if side < 0.0 else "R")
		light.position = Vector3(3.1 * side - 0.95 * side, 5.55, 0.9)
		light.light_color = Color(1.0, 0.66, 0.36)
		light.light_energy = 1.8
		light.omni_range = 10.0
		light.omni_attenuation = 1.5
		light.shadow_enabled = false
		gate.add_child(light)
		lights.append(light)

	return {
		"gate": gate,
		"gold_material": gold,
		"paper_material": paper,
		"trim_material": trim,
		"lights": lights,
	}


# ----------------------------------------------------------------------------
# blossom tree + island
# ----------------------------------------------------------------------------

static func build_tree(root: Node3D) -> Dictionary:
	var tree := Node3D.new()
	tree.name = "BlossomTree"
	tree.position = TREE_ORIGIN
	root.add_child(tree)

	var bark := standard_material(Color(0.075, 0.05, 0.065), 0.92, Color(0.055, 0.018, 0.038), 0.28)
	var moss := standard_material(Color(0.032, 0.048, 0.055), 0.95, Color(0.012, 0.02, 0.028), 0.35)

	# trunk
	add_limb(tree, Vector3(0.0, -0.3, 0.0), Vector3(0.55, 7.3, 0.2), 1.35, 0.6, bark, 18)
	# main limbs
	add_limb(tree, Vector3(0.3, 5.5, 0.1), Vector3(4.8, 9.3, 1.4), 0.44, 0.16, bark, 12)
	add_limb(tree, Vector3(0.25, 6.1, 0.0), Vector3(-4.6, 9.6, -0.6), 0.42, 0.15, bark, 12)
	add_limb(tree, Vector3(0.4, 6.4, 0.1), Vector3(1.6, 10.2, -3.6), 0.36, 0.14, bark, 12)
	add_limb(tree, Vector3(0.35, 6.7, 0.2), Vector3(-1.8, 10.4, 3.3), 0.34, 0.14, bark, 12)
	add_limb(tree, Vector3(0.45, 6.0, 0.2), Vector3(2.6, 9.2, 3.8), 0.3, 0.12, bark, 12)
	# twigs
	add_limb(tree, Vector3(2.6, 7.8, 0.8), Vector3(5.9, 9.0, 2.6), 0.2, 0.08, bark, 10)
	add_limb(tree, Vector3(-2.4, 8.2, -0.3), Vector3(-6.2, 8.8, -2.4), 0.2, 0.08, bark, 10)
	add_limb(tree, Vector3(1.2, 8.6, -2.0), Vector3(2.4, 11.4, -5.0), 0.18, 0.07, bark, 10)
	add_limb(tree, Vector3(-1.0, 8.8, 2.0), Vector3(-2.6, 11.6, 5.2), 0.18, 0.07, bark, 10)
	# roots
	add_limb(tree, Vector3(-0.2, 0.85, 0.0), Vector3(-2.9, 0.05, 1.8), 0.55, 0.2, bark, 12)
	add_limb(tree, Vector3(0.1, 0.85, 0.1), Vector3(2.7, 0.05, -1.4), 0.5, 0.2, bark, 12)
	add_limb(tree, Vector3(-0.1, 0.9, -0.1), Vector3(-1.4, 0.05, -2.7), 0.45, 0.18, bark, 12)

	# rock island holding the tree
	var island := Node3D.new()
	island.name = "TreeIsland"
	root.add_child(island)
	add_sphere(island, 1.0, 2.0, TREE_ORIGIN + Vector3(0.0, -0.2, 0.0), moss, Vector3(5.6, 0.8, 4.9), 32)
	add_sphere(island, 1.0, 2.0, TREE_ORIGIN + Vector3(-4.8, -0.35, 1.4), moss, Vector3(3.2, 0.75, 2.9), 28)
	add_sphere(island, 1.0, 2.0, TREE_ORIGIN + Vector3(3.5, -0.28, -2.6), moss, Vector3(3.0, 0.62, 2.7), 28)
	add_sphere(island, 1.0, 2.0, TREE_ORIGIN + Vector3(1.2, -0.25, 4.6), moss, Vector3(2.2, 0.55, 1.9), 24)

	var canopy_light := OmniLight3D.new()
	canopy_light.name = "CanopyGlow"
	canopy_light.position = TREE_ORIGIN + Vector3(0.0, 10.0, 0.0)
	canopy_light.light_color = Color(1.0, 0.46, 0.66)
	canopy_light.light_energy = 1.2
	canopy_light.omni_range = 22.0
	canopy_light.omni_attenuation = 1.25
	canopy_light.shadow_enabled = false
	root.add_child(canopy_light)

	return {"tree": tree, "island": island, "canopy_light": canopy_light}


## World-space centres of the blossom clusters (used by the petal field).
static func canopy_centers() -> Array:
	var out: Array = []
	for cluster in CANOPY_CLUSTERS:
		var center: Vector3 = cluster[0]
		out.append([TREE_ORIGIN + center, float(cluster[1])])
	return out


# ----------------------------------------------------------------------------
# stone lanterns (toro) + foreground rocks
# ----------------------------------------------------------------------------

static func _build_toro(parent: Node3D, pos: Vector3, scale_factor: float, with_light: bool,
		stone: Material, paper_material: Material) -> Dictionary:
	var toro := Node3D.new()
	toro.name = "StoneLantern"
	toro.position = pos
	toro.scale = Vector3.ONE * scale_factor
	parent.add_child(toro)
	add_box(toro, Vector3(0.95, 0.26, 0.95), Vector3(0.0, 0.13, 0.0), stone)
	add_cylinder(toro, 0.16, 0.22, 1.15, Vector3(0.0, 0.83, 0.0), stone, Vector3.ZERO, 12)
	add_box(toro, Vector3(0.74, 0.14, 0.74), Vector3(0.0, 1.48, 0.0), stone)
	add_box(toro, Vector3(0.56, 0.5, 0.56), Vector3(0.0, 1.80, 0.0), paper_material)
	# pyramid roof (4-sided cone)
	add_cylinder(toro, 0.04, 0.62, 0.42, Vector3(0.0, 2.27, 0.0), stone, Vector3.ZERO, 4)
	add_sphere(toro, 0.1, 0.2, Vector3(0.0, 2.55, 0.0), stone, Vector3.ONE, 10)
	var light: OmniLight3D = null
	if with_light:
		light = OmniLight3D.new()
		light.position = Vector3(0.0, 1.85, 0.35)
		light.light_color = Color(1.0, 0.68, 0.38)
		light.light_energy = 1.15
		light.omni_range = 7.5
		light.omni_attenuation = 1.6
		light.shadow_enabled = false
		toro.add_child(light)
	return {"node": toro, "light": light}


static func build_toro(root: Node3D) -> Dictionary:
	var holder := Node3D.new()
	holder.name = "StoneLanterns"
	root.add_child(holder)
	var stone := standard_material(Color(0.11, 0.12, 0.155), 0.88, Color(0.012, 0.016, 0.03), 0.3)
	var paper := standard_material(Color(1.0, 0.8, 0.5), 0.5, Color(1.0, 0.66, 0.34), 2.8)
	var specs := [
		[Vector3(7.8, 0.0, -6.6), 1.0, true],
		[Vector3(11.2, 0.0, -15.5), 1.1, true],
		[Vector3(-2.9, 0.0, -2.4), 0.9, true],
		[Vector3(-19.0, 0.0, -13.5), 1.0, false],
		[Vector3(4.2, 0.0, -22.5), 1.05, false],
	]
	var lights: Array[OmniLight3D] = []
	for spec in specs:
		var result := _build_toro(holder, spec[0], float(spec[1]), bool(spec[2]), stone, paper)
		if result["light"] != null:
			lights.append(result["light"])
	return {"holder": holder, "lights": lights, "paper_material": paper}


static func build_rocks(root: Node3D) -> Node3D:
	var holder := Node3D.new()
	holder.name = "WaterRocks"
	root.add_child(holder)
	var rock_mat := standard_material(Color(0.04, 0.048, 0.065), 0.95, Color(0.008, 0.012, 0.02), 0.3)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77411
	for i in range(16):
		var angle := rng.randf_range(0.0, TAU)
		var dist := rng.randf_range(6.0, 26.0)
		var x := 4.0 + cos(angle) * dist
		var z := 4.0 + sin(angle) * dist
		if Vector2(x - TREE_ORIGIN.x, z - TREE_ORIGIN.z).length() < 7.0:
			continue
		if absf(x) < 4.6 and absf(z + 16.0) < 2.2:
			continue
		var size := rng.randf_range(0.35, 1.15)
		add_sphere(holder, 1.0, 2.0, Vector3(x, -size * 0.45, z), rock_mat,
			Vector3(size * rng.randf_range(0.9, 1.5), size * rng.randf_range(0.5, 0.85), size * rng.randf_range(0.9, 1.4)), 14)
	return holder


# ----------------------------------------------------------------------------
# floating paper lanterns (MultiMesh)
# ----------------------------------------------------------------------------

static func build_floating_lanterns(root: Node3D) -> Dictionary:
	var material := ShaderMaterial.new()
	material.shader = load(LANTERN_SHADER)
	material.set_shader_parameter("u_color_a", Color(1.0, 0.66, 0.34))
	material.set_shader_parameter("u_color_b", Color(1.0, 0.40, 0.55))

	var box := BoxMesh.new()
	box.size = Vector3(0.40, 0.32, 0.40)

	var count := 68
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = box
	multimesh.instance_count = count

	var rng := RandomNumberGenerator.new()
	rng.seed = 91123
	for i in range(count):
		var x := rng.randf_range(-30.0, 26.0)
		var z := rng.randf_range(-36.0, 12.0)
		# keep clear of the tree island and the gate footing
		if Vector2(x - TREE_ORIGIN.x, z - TREE_ORIGIN.z).length() < 8.5:
			x += 12.0
		if absf(x) < 4.4 and absf(z + 16.0) < 2.4:
			z += 5.0
		var scale_factor := rng.randf_range(0.70, 1.15)
		var rot := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * scale_factor)
		multimesh.set_instance_transform(i, Transform3D(rot, Vector3(x, 0.12, z)))
		var rank := float(i) / float(count - 1)
		multimesh.set_instance_custom_data(i, Color(rng.randf(), rank, rng.randf_range(0.6, 1.4), 0.0))

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "FloatingLanterns"
	mmi.multimesh = multimesh
	mmi.material_override = material
	root.add_child(mmi)
	return {"instance": mmi, "material": material}
