extends Node3D
## Builds the swarm: one MultiMesh of camera-facing quads (the shader does the
## rest), a dimmer mirrored twin for the black-glass floor, and the two tiny
## data textures the shader samples (Lorenz trajectory, title point cloud).

const BASE := "res://entries/Claude Fable 5.2 Alternative/"
const COUNT := 262144
const ATTRACTOR_POINTS := 16384

var material: ShaderMaterial
var mirror_material: ShaderMaterial
var main_instance: MultiMeshInstance3D
var mirror_instance: MultiMeshInstance3D
var attractor_texture: ImageTexture
var text_texture: ImageTexture
var text_point_count := 0


func build() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = COUNT
	mm.custom_aabb = AABB(Vector3(-500, -500, -500), Vector3(1000, 1000, 1000))

	attractor_texture = make_attractor_texture()
	text_texture = make_text_texture(BASE + "assets/text_points.json")

	var shader: Shader = load(BASE + "shaders/swarm.gdshader")
	material = ShaderMaterial.new()
	material.shader = shader
	mirror_material = ShaderMaterial.new()
	mirror_material.shader = shader
	for m: ShaderMaterial in [material, mirror_material]:
		m.set_shader_parameter("attractor_tex", attractor_texture)
		m.set_shader_parameter("text_tex", text_texture)
	mirror_material.set_shader_parameter("mirror", 1.0)
	mirror_material.set_shader_parameter("id_stride", 2)

	main_instance = _instance("Motes", mm, material)
	mirror_instance = _instance("MotesMirror", mm, mirror_material)
	mirror_instance.visible = false


func _instance(node_name: String, mm: MultiMesh, mat: ShaderMaterial) -> MultiMeshInstance3D:
	var inst := MultiMeshInstance3D.new()
	inst.name = node_name
	inst.multimesh = mm
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.extra_cull_margin = 16384.0
	inst.ignore_occlusion_culling = true
	add_child(inst)
	return inst


func set_param(param: StringName, value: Variant) -> void:
	material.set_shader_parameter(param, value)
	mirror_material.set_shader_parameter(param, value)


## Lorenz attractor, RK4, stored as RGBA32F (xyz = position, a = speed 0..1).
static func make_attractor_texture() -> ImageTexture:
	var data := PackedFloat32Array()
	data.resize(ATTRACTOR_POINTS * 4)
	var p := Vector3(0.9, 1.3, 20.0)
	var h := 0.0055
	var speeds := PackedFloat32Array()
	speeds.resize(ATTRACTOR_POINTS)
	var top := 0.0
	for i in ATTRACTOR_POINTS + 1500:
		var k1 := _lorenz(p)
		var k2 := _lorenz(p + k1 * (h * 0.5))
		var k3 := _lorenz(p + k2 * (h * 0.5))
		var k4 := _lorenz(p + k3 * h)
		p += (k1 + 2.0 * k2 + 2.0 * k3 + k4) * (h / 6.0)
		var j := i - 1500
		if j >= 0:
			data[j * 4] = p.x * 0.16
			data[j * 4 + 1] = (p.z - 25.0) * 0.16
			data[j * 4 + 2] = p.y * 0.16
			speeds[j] = k1.length()
			top = maxf(top, speeds[j])
	for j in ATTRACTOR_POINTS:
		data[j * 4 + 3] = clampf(speeds[j] / top * 1.6, 0.0, 1.0)
	var img := Image.create_from_data(128, 128, false, Image.FORMAT_RGBAF, data.to_byte_array())
	return ImageTexture.create_from_image(img)


static func _lorenz(p: Vector3) -> Vector3:
	return Vector3(10.0 * (p.y - p.x), p.x * (28.0 - p.z) - p.y, p.x * p.y - (8.0 / 3.0) * p.z)


func make_text_texture(path: String) -> ImageTexture:
	var data := PackedFloat32Array()
	data.resize(128 * 64 * 4)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if typeof(parsed) == TYPE_DICTIONARY:
		var pts: Array = parsed.get("points", [])
		text_point_count = mini(pts.size() / 2, 8192)
		for i in text_point_count:
			data[i * 4] = float(pts[i * 2])
			data[i * 4 + 1] = float(pts[i * 2 + 1])
	var img := Image.create_from_data(128, 64, false, Image.FORMAT_RGBAF, data.to_byte_array())
	return ImageTexture.create_from_image(img)
