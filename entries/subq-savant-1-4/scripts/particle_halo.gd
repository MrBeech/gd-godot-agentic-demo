extends MultiMeshInstance3D

## PHONON BLOOM -- GPU halo swarm. Every one of the 8192 quads carries four
## random seeds as MultiMesh custom data; the vertex shader derives the full
## orbit from them and the director uniforms, so no transform is ever
## uploaded per frame.

const HALO_SHADER := preload("res://entries/subq-savant-1-4/shaders/halo.gdshader")
const COUNT := 8192

var mat: ShaderMaterial


func _ready() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = COUNT

	var rng := RandomNumberGenerator.new()
	rng.seed = 424242
	for i in COUNT:
		mm.set_instance_transform(i, Transform3D())
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	multimesh = mm

	mat = ShaderMaterial.new()
	mat.shader = HALO_SHADER
	material_override = mat
	custom_aabb = AABB(Vector3(-18.0, -12.0, -18.0), Vector3(36.0, 24.0, 36.0))


func apply(s: Dictionary) -> void:
	if mat == null:
		return
	var energy := float(s["energy"])
	mat.set_shader_parameter("time", s["t"])
	mat.set_shader_parameter("speed", 0.18 + energy * 0.55)
	mat.set_shader_parameter("radius", 2.7 + float(s["bloom"]) * 1.8 + float(s["kick"]) * 0.45)
	mat.set_shader_parameter("spread", 1.0 + float(s["dissolve"]) * 2.5)
	mat.set_shader_parameter("brightness", 0.5 + energy * 1.25)
	mat.set_shader_parameter("kick", s["kick"])
	mat.set_shader_parameter("bloom", s["bloom"])
	mat.set_shader_parameter("color_a", s["color_a"])
	mat.set_shader_parameter("color_b", s["color_b"])
