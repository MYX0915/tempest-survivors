extends MultiMeshInstance3D

const CAPACITY := 2000
const HALF_SIZE := 0.035
const COMBAT_RESERVE := 64

var _positions := PackedVector3Array()
var _velocities := PackedVector3Array()
var _life := PackedFloat32Array()
var _colors := PackedColorArray()
var painted := false
var active := 0
var _sequence := 0
var _centers: AABB


func _ready() -> void:
	var grain: PrimitiveMesh
	if painted:
		var spark := SphereMesh.new()
		spark.radius = HALF_SIZE * 0.72
		spark.height = HALF_SIZE * 3.0
		spark.radial_segments = 6
		spark.rings = 3
		grain = spark
	else:
		var cube := BoxMesh.new()
		cube.size = Vector3.ONE * HALF_SIZE * 2.0
		grain = cube
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	grain.material = mat
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = grain
	multimesh.instance_count = CAPACITY
	multimesh.visible_instance_count = 0
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	_positions.resize(CAPACITY)
	_velocities.resize(CAPACITY)
	_life.resize(CAPACITY)
	_colors.resize(CAPACITY)


func burst(at: Vector3, tint: Color, amount: int, seconds := 0.28) -> void:
	var added := mini(amount, CAPACITY - active)
	if added <= 0:
		return
	_centers = AABB(at, Vector3.ZERO) if active == 0 else _centers.expand(at)
	for _i in range(added):
		var phase := fmod(_sequence * 2.399963, TAU)
		_sequence += 1
		var velocity := Vector3(cos(phase), 0.40 + (_sequence % 7) * 0.16, sin(phase)) * (1.0 + (_sequence % 5) * 0.23)
		_add(at, velocity, tint, seconds)
	_update_bounds()


func trail(at: Vector3, tint: Color) -> void:
	debris(at, Vector3.UP * 0.55, tint, 0.15)


func debris(at: Vector3, velocity: Vector3, tint: Color, seconds: float) -> void:
	if active >= CAPACITY - COMBAT_RESERVE:
		return
	_centers = AABB(at, Vector3.ZERO) if active == 0 else _centers.expand(at)
	_add(at, velocity, tint, seconds)
	_update_bounds()


func sparkle(at: Vector3) -> void:
	var available := CAPACITY - COMBAT_RESERVE - active
	if available > 0:
		burst(at, Color("#ffedb7"), mini(6, available), 0.17)


func _add(at: Vector3, velocity: Vector3, tint: Color, seconds: float) -> void:
	_positions[active] = at
	_velocities[active] = velocity
	_life[active] = seconds
	_colors[active] = tint
	multimesh.set_instance_transform(active, Transform3D(Basis.IDENTITY, at))
	multimesh.set_instance_color(active, tint)
	active += 1


func advance(delta: float) -> void:
	var index := 0
	while index < active:
		_life[index] -= delta
		if _life[index] <= 0.0:
			active -= 1
			if index != active:
				_positions[index] = _positions[active]
				_velocities[index] = _velocities[active]
				_life[index] = _life[active]
				_colors[index] = _colors[active]
				multimesh.set_instance_color(index, _colors[index])
			continue
		_positions[index] += _velocities[index] * delta
		_velocities[index].y -= delta * 4.0
		var at := _positions[index]
		_centers = AABB(at, Vector3.ZERO) if index == 0 else _centers.expand(at)
		multimesh.set_instance_transform(index, Transform3D(Basis.IDENTITY, at))
		index += 1

	_update_bounds()


func clear() -> void:
	active = 0
	multimesh.visible_instance_count = 0


func _update_bounds() -> void:
	if active > 0:
		multimesh.custom_aabb = _centers.grow(HALF_SIZE)
	multimesh.visible_instance_count = active
