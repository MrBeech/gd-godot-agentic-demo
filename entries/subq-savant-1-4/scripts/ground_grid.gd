extends MeshInstance3D

## PHONON BLOOM -- resonant floor: one big quad, polar grid and shock rings
## are drawn procedurally in world space by shaders/ground.gdshader.

const GROUND_SHADER := preload("res://entries/subq-savant-1-4/shaders/ground.gdshader")

var mat: ShaderMaterial


func _ready() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(54.0, 54.0)
	mesh = plane

	mat = ShaderMaterial.new()
	mat.shader = GROUND_SHADER
	material_override = mat


func apply(s: Dictionary) -> void:
	if mat == null:
		return
	mat.set_shader_parameter("time", s["t"])
	mat.set_shader_parameter("energy", s["energy"])
	mat.set_shader_parameter("kick", s["kick"])
	mat.set_shader_parameter("bell", s["bell"])
	mat.set_shader_parameter("color_a", s["color_a"])
	mat.set_shader_parameter("color_b", s["color_b"])
