extends RefCounted

const SIDES := 40
const RADII := [0.73, 1.0, 1.13]


static func shape(seed_value: int, at: Vector3) -> Vector3:
	var random := RandomNumberGenerator.new()
	random.seed = seed_value ^ hash(Vector2i(roundi(at.x * 100.0), roundi(at.z * 100.0)))
	return Vector3(random.randf_range(0.0, TAU), random.randf_range(0.0, TAU), random.randf_range(0.55, 1.0))


static func surface(outline: Vector3, feather := false) -> ArrayMesh:
	var points := PackedVector3Array([Vector3(0, 0.01, 0)])
	var normals := PackedVector3Array([Vector3.UP])
	var uvs := PackedVector2Array([Vector2(0.5, 0.5)])
	var colors := PackedColorArray([Color.WHITE])
	var indices := PackedInt32Array()
	for band in range(RADII.size()):
		for step in range(SIDES):
			var heading := TAU * float(step) / SIDES
			var reach := _edge(heading, outline)
			var reach_weight := float([0.46, 0.0, 1.0][band])
			var radius := float(RADII[band]) + reach * reach_weight
			if band == 2:
				radius = maxf(1.025, radius)
			var plane := Vector2.from_angle(heading) * radius
			points.append(Vector3(plane.x, 0.01, plane.y))
			normals.append(Vector3.UP)
			uvs.append(Vector2(0.5, 0.5) + plane * 0.34)
			var tint: Color = [Color.WHITE, Color("#c7ccd0"), Color("#68727b")][band]
			if feather and band == 2:
				tint.a = 0.0
			colors.append(tint)
			var current := 1 + band * SIDES + step
			var following := 1 + band * SIDES + (step + 1) % SIDES
			if band == 0:
				indices.append_array([0, current, following])
			else:
				indices.append_array([current - SIDES, current, following, current - SIDES, following, following - SIDES])
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = points
	data[Mesh.ARRAY_NORMAL] = normals
	data[Mesh.ARRAY_TEX_UV] = uvs
	data[Mesh.ARRAY_COLOR] = colors
	data[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	return mesh


static func _edge(heading: float, outline: Vector3) -> float:
	var lobes := 0.115 * cos(2.0 * heading + outline.x) + 0.093 * sin(3.0 * heading + outline.y)
	var grain := 0.035 * cos(7.0 * heading + outline.x)
	return 0.11 + (lobes + grain) * outline.z
