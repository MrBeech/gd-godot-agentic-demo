extends RefCounted
class_name NeonTideWorldBuilder


static func build_mountains(rng_seed: int = 42) -> MeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var layers: Array[Dictionary] = [
		{"z": -38.0, "y": 0.0, "scale": 10.0, "color": Color(0.08, 0.02, 0.18, 1.0), "xstep": 2.2},
		{"z": -28.0, "y": 0.0, "scale": 7.0, "color": Color(0.12, 0.03, 0.25, 1.0), "xstep": 1.8},
		{"z": -20.0, "y": 0.0, "scale": 4.8, "color": Color(0.18, 0.04, 0.32, 1.0), "xstep": 1.4},
	]

	for layer in layers:
		var z := float(layer["z"])
		var ybase := float(layer["y"])
		var sc := float(layer["scale"])
		var col: Color = layer["color"]
		var xstep := float(layer["xstep"])
		var x := -60.0
		while x < 60.0:
			var x2 := x + xstep
			var h1 := _ridge(x, sc, rng_seed)
			var h2 := _ridge(x2, sc, rng_seed)
			# quad as two triangles: (x,0)-(x2,0)-(x2,h2) and (x,0)-(x2,h2)-(x,h1)
			_add_tri(st, Vector3(x, ybase, z), Vector3(x2, ybase, z), Vector3(x2, ybase + h2, z), col)
			_add_tri(st, Vector3(x, ybase, z), Vector3(x2, ybase + h2, z), Vector3(x, ybase + h1, z), col)
			x = x2

	st.index()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.name = "Mountains"
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	return mi


static func _ridge(x: float, scale: float, seed: int) -> float:
	var h := 0.0
	h += sin(x * 0.11 + 0.3) * 0.55
	h += sin(x * 0.23 + 1.7) * 0.30
	h += sin(x * 0.57 + float(seed) * 0.01) * 0.15
	h = absf(h)
	return maxf(0.2, h * scale)


static func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var normal := (b - a).cross(c - a).normalized()
	if normal.length() < 0.001:
		normal = Vector3.BACK
	for p in [a, b, c]:
		st.set_color(color)
		st.set_normal(normal)
		st.add_vertex(p)


static func build_sun(radius: float = 6.0, segments: int = 48) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center := Vector3.ZERO
	for i in range(segments):
		var a0 := TAU * float(i) / float(segments)
		var a1 := TAU * float(i + 1) / float(segments)
		var p0 := Vector3(cos(a0) * radius, sin(a0) * radius, 0.0)
		var p1 := Vector3(cos(a1) * radius, sin(a1) * radius, 0.0)
		# UV.y encodes vertical position for gradient in shader (0 bottom .. 1 top)
		st.set_uv(Vector2(0.5, 0.5))
		st.set_normal(Vector3.BACK)
		st.add_vertex(center)
		st.set_uv(Vector2(0.5 + p0.x / (radius * 2.0), 0.5 + p0.y / (radius * 2.0)))
		st.set_normal(Vector3.BACK)
		st.add_vertex(p0)
		st.set_uv(Vector2(0.5 + p1.x / (radius * 2.0), 0.5 + p1.y / (radius * 2.0)))
		st.set_normal(Vector3.BACK)
		st.add_vertex(p1)
	st.index()
	var mi := MeshInstance3D.new()
	mi.name = "Sun"
	mi.mesh = st.commit()
	return mi


static func build_sea(size_x: float = 120.0, size_z: float = 120.0, subdiv: int = 120) -> MeshInstance3D:
	var plane := PlaneMesh.new()
	plane.size = Vector2(size_x, size_z)
	plane.subdivide_width = subdiv
	plane.subdivide_depth = subdiv
	var mi := MeshInstance3D.new()
	mi.name = "Sea"
	mi.mesh = plane
	mi.position = Vector3(0.0, 0.0, 0.0)
	return mi


static func build_sun_stripes(count: int = 7) -> Node3D:
	var node := Node3D.new()
	node.name = "SunStripes"
	for i in range(count):
		var box := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		var y := -4.5 + float(i) * 0.75
		var width := 9.0 - absf(y) * 0.9
		var h := 0.08 + float(i) * 0.015
		mesh.size = Vector3(maxf(1.0, width), h, 0.2)
		box.mesh = mesh
		box.position = Vector3(0.0, y, 0.05)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.01, 0.0, 0.03, 1.0)
		box.material_override = mat
		node.add_child(box)
	return node


static func build_horizon_glow() -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(60.0, 8.0)
	var mi := MeshInstance3D.new()
	mi.name = "HorizonGlow"
	mi.mesh = quad
	mi.position = Vector3(0.0, 0.0, -18.0)
	return mi
