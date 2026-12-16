extends Node3D

## Builds the GPU-driven particle layers for HANAMI // NOCTURNE:
##  * 3,050 sakura petals (MultiMesh of quads, analytic petal shader)
##  *   900 additive glow motes (MultiMesh of quads, analytic radial shader)
## All motion happens in the vertex shaders as a pure function of u_time.

const WorldBuilder := preload("res://entries/DeepSeek V4.1 Flash/scripts/world_builder.gd")

const PETAL_COUNT := 3050
const CANOPY_PETAL_COUNT := 2600
const MOTE_COUNT := 900
const PETAL_SHADER := "res://entries/DeepSeek V4.1 Flash/shaders/petal.gdshader"
const MOTE_SHADER := "res://entries/DeepSeek V4.1 Flash/shaders/mote.gdshader"

const PETAL_TINTS := [
	Color(1.0, 0.62, 0.76),
	Color(1.0, 0.48, 0.66),
	Color(1.0, 0.78, 0.86),
	Color(1.0, 0.40, 0.60),
	Color(1.0, 0.90, 0.94),
]

var petals: MultiMeshInstance3D
var motes: MultiMeshInstance3D
var petal_material: ShaderMaterial
var mote_material: ShaderMaterial


func build() -> void:
	_build_petals()
	_build_motes()


func _build_petals() -> void:
	petal_material = ShaderMaterial.new()
	petal_material.shader = load(PETAL_SHADER)
	petal_material.set_shader_parameter("u_tree_center", WorldBuilder.TREE_ORIGIN + Vector3(0.0, 9.6, 0.0))
	petal_material.set_shader_parameter("u_wind", Vector3(0.85, 0.0, 0.45))
	petal_material.set_shader_parameter("u_glow", 0.6)
	petal_material.set_shader_parameter("u_visible", 0.05)

	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)

	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = PETAL_COUNT

	var rng := RandomNumberGenerator.new()
	rng.seed = 48271
	var centers: Array = WorldBuilder.canopy_centers()

	# shuffled visibility ranks so petals appear evenly across the whole crown
	var ranks: Array[int] = []
	for i in range(PETAL_COUNT):
		ranks.append(i)
	for i in range(PETAL_COUNT - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := ranks[i]
		ranks[i] = ranks[j]
		ranks[j] = tmp
	var inv_rank := 1.0 / float(PETAL_COUNT - 1)

	for i in range(PETAL_COUNT):
		var anchor := Vector3.ZERO
		if i < CANOPY_PETAL_COUNT:
			# pick a cluster proportional to its volume
			var pick := rng.randf()
			var cluster: Array = centers[0]
			var total := 0.0
			for c in centers:
				total += pow(float(c[1]), 3.0)
			var acc := 0.0
			for c in centers:
				acc += pow(float(c[1]), 3.0) / total
				if pick <= acc:
					cluster = c
					break
			var center: Vector3 = cluster[0]
			var radius: float = float(cluster[1])
			var dir := Vector3(rng.randfn(), rng.randfn() * 0.72, rng.randfn()).normalized()
			var dist := radius * pow(rng.randf(), 0.42)
			anchor = center + dir * dist
		else:
			# loose petals already adrift across the bay
			anchor = Vector3(rng.randf_range(-34.0, 24.0), rng.randf_range(0.4, 14.5), rng.randf_range(-34.0, 14.0))
		var size := rng.randf_range(0.22, 0.46)
		if i >= CANOPY_PETAL_COUNT:
			size = rng.randf_range(0.18, 0.32)
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), anchor))
		var tint: Color = PETAL_TINTS[rng.randi_range(0, PETAL_TINTS.size() - 1)]
		multimesh.set_instance_color(i, tint.lerp(Color(1.0, 0.88, 0.93), rng.randf_range(0.0, 0.22)))
		multimesh.set_instance_custom_data(i, Color(
			rng.randf(),
			rng.randf_range(0.45, 1.35),
			rng.randf_range(0.5, 1.6),
			float(ranks[i]) * inv_rank))

	petals = MultiMeshInstance3D.new()
	petals.name = "SakuraPetals"
	petals.multimesh = multimesh
	petals.material_override = petal_material
	add_child(petals)


func _build_motes() -> void:
	mote_material = ShaderMaterial.new()
	mote_material.shader = load(MOTE_SHADER)
	mote_material.set_shader_parameter("u_color_a", Color(1.0, 0.86, 0.62))
	mote_material.set_shader_parameter("u_color_b", Color(1.0, 0.56, 0.76))
	mote_material.set_shader_parameter("u_visible", 0.08)

	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)

	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = MOTE_COUNT

	var rng := RandomNumberGenerator.new()
	rng.seed = 13579
	var ranks: Array[int] = []
	for i in range(MOTE_COUNT):
		ranks.append(i)
	for i in range(MOTE_COUNT - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := ranks[i]
		ranks[i] = ranks[j]
		ranks[j] = tmp
	var inv_rank := 1.0 / float(MOTE_COUNT - 1)

	for i in range(MOTE_COUNT):
		var anchor: Vector3
		var roll := rng.randf()
		if roll < 0.52:
			anchor = Vector3(rng.randf_range(-22.0, 0.0), rng.randf_range(2.5, 16.0), rng.randf_range(-20.0, 4.0))
		elif roll < 0.78:
			anchor = Vector3(rng.randf_range(-30.0, 20.0), rng.randf_range(0.3, 3.2), rng.randf_range(-30.0, 14.0))
		else:
			anchor = Vector3(rng.randf_range(-9.0, 9.0), rng.randf_range(0.8, 12.0), rng.randf_range(-25.0, -8.0))
		var size := rng.randf_range(0.09, 0.24)
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), anchor))
		multimesh.set_instance_custom_data(i, Color(
			rng.randf(),
			rng.randf_range(0.35, 1.15),
			float(ranks[i]) * inv_rank,
			0.0))

	motes = MultiMeshInstance3D.new()
	motes.name = "GlowMotes"
	motes.multimesh = multimesh
	motes.material_override = mote_material
	add_child(motes)
