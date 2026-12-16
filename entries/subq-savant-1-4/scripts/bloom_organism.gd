extends MeshInstance3D

## PHONON BLOOM -- the organism: outer petal shell (this node), an inner
## counter-rotating petal shell, a plasma core and three gyroscope rings.
## Geometry is built procedurally; all animation lives in the shaders and is
## driven by `apply(state)` from the director.

const PETAL_SHADER := preload("res://entries/subq-savant-1-4/shaders/petal.gdshader")
const CORE_SHADER := preload("res://entries/subq-savant-1-4/shaders/core.gdshader")

var petal_mat: ShaderMaterial
var inner_mat: ShaderMaterial
var core_mat: ShaderMaterial
var core: MeshInstance3D
var inner_petals: MeshInstance3D
var rings: Array[MeshInstance3D] = []
var ring_mats: Array[StandardMaterial3D] = []
var ring_bases: Array[Vector3] = []


func _ready() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 1.12
	sphere.height = 2.24
	sphere.radial_segments = 160
	sphere.rings = 80
	mesh = sphere

	petal_mat = ShaderMaterial.new()
	petal_mat.shader = PETAL_SHADER
	petal_mat.set_shader_parameter("petal_count", 7.0)
	petal_mat.set_shader_parameter("sharpness", 2.6)
	petal_mat.set_shader_parameter("twist", 1.0)
	material_override = petal_mat

	inner_petals = MeshInstance3D.new()
	inner_petals.name = "InnerPetals"
	var inner_sphere := SphereMesh.new()
	inner_sphere.radius = 0.82
	inner_sphere.height = 1.64
	inner_sphere.radial_segments = 128
	inner_sphere.rings = 64
	inner_petals.mesh = inner_sphere
	inner_mat = ShaderMaterial.new()
	inner_mat.shader = PETAL_SHADER
	inner_mat.set_shader_parameter("petal_count", 11.0)
	inner_mat.set_shader_parameter("sharpness", 3.4)
	inner_mat.set_shader_parameter("twist", -1.5)
	inner_petals.material_override = inner_mat
	add_child(inner_petals)

	core = MeshInstance3D.new()
	core.name = "Core"
	var core_sphere := SphereMesh.new()
	core_sphere.radius = 0.56
	core_sphere.height = 1.12
	core_sphere.radial_segments = 96
	core_sphere.rings = 48
	core.mesh = core_sphere
	core_mat = ShaderMaterial.new()
	core_mat.shader = CORE_SHADER
	core.material_override = core_mat
	add_child(core)

	for i in 3:
		var torus := TorusMesh.new()
		torus.inner_radius = 1.02 + 0.14 * float(i)
		torus.outer_radius = 1.07 + 0.14 * float(i)
		torus.rings = 128
		torus.ring_segments = 8
		var ring := MeshInstance3D.new()
		ring.name = "Ring%d" % i
		ring.mesh = torus
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.01, 0.015, 0.03)
		mat.emission_enabled = true
		mat.emission = Color(0.3, 0.8, 1.0)
		mat.emission_energy_multiplier = 2.0
		mat.metallic = 0.4
		mat.roughness = 0.3
		ring.material_override = mat
		var base := Vector3(64.0 + 17.0 * float(i), 43.0 * float(i), 11.0 * float(i))
		ring.rotation_degrees = base
		add_child(ring)
		rings.append(ring)
		ring_mats.append(mat)
		ring_bases.append(base)


func apply(s: Dictionary) -> void:
	var params := {
		"time": s["t"],
		"bloom": s["bloom"],
		"energy": s["energy"],
		"kick": s["kick"],
		"treble": s["treble"],
		"lead": s["lead"],
		"dissolve": s["dissolve"],
		"color_a": s["color_a"],
		"color_b": s["color_b"],
	}
	for mat in [petal_mat, inner_mat]:
		if mat:
			for k in params:
				mat.set_shader_parameter(k, params[k])
	if core_mat:
		for k in params:
			core_mat.set_shader_parameter(k, params[k])
		core_mat.set_shader_parameter("bass", s["bass"])

	var scale_k := 0.72 + 0.42 * float(s["bloom"]) + 0.03 * float(s["kick"])
	scale = Vector3.ONE * scale_k

	if inner_petals:
		inner_petals.rotation.y = -float(s["t"]) * 0.22
		inner_petals.rotation.x = 0.18 * sin(float(s["t"]) * 0.31)

	var energy := float(s["energy"])
	for i in rings.size():
		var ring := rings[i]
		var spin := float(s["t"]) * (7.0 + 5.0 * float(i)) * (0.4 + energy)
		ring.rotation_degrees = ring_bases[i] + Vector3(0.0, spin, spin * 0.27)
		var mat := ring_mats[i]
		mat.emission = (s["color_a"] as Color).lerp(s["color_b"], 0.35 + 0.2 * float(i))
		mat.emission_energy_multiplier = 0.7 + energy * 1.4 + float(s["kick"]) * 1.4
