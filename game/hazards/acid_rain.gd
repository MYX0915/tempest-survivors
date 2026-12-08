extends Node3D

signal began(zone: Node3D)
signal damage_tick(zone: Node3D)

const DangerRing = preload("res://game/hazards/danger_ring.gd")
const WARNING := 2.0
const DURATION := 20.0
const LOCAL_RADIUS := 4.25
const TICK_DAMAGE_FRACTION := 0.03
const DROP_COUNT := 44
const CLOCK_EPSILON := 0.0001

var radius := -1.0
var live := false
var started_at: float
var _age := 0.0
var _next_tick := WARNING + 1.0
var _ends := WARNING + DURATION
var _ring: DangerRing
var _drops: MultiMeshInstance3D
var _seeds: PackedVector3Array


func configure(localized: bool, duration_scale: float, now: float, local_radius := LOCAL_RADIUS) -> void:
	radius = local_radius if localized else -1.0
	started_at = now
	_ends = WARNING + DURATION * duration_scale


func _ready() -> void:
	if radius > 0.0:
		_ring = DangerRing.new()
		_ring.configure(radius, Color("#e18cf1"))
		# The HUD projects the local circle in both clear and masked weather.
		_ring.layers = 0
		add_child(_ring)


func contains(point: Vector3) -> bool:
	var offset := point - global_position
	return radius < 0.0 or Vector2(offset.x, offset.z).length_squared() <= radius * radius


func warning_left() -> float:
	return 0.0 if live else maxf(0.0, WARNING - _age)


func warning_ring() -> DangerRing:
	return _ring if not live and not is_queued_for_deletion() else null


func active_ring() -> DangerRing:
	return _ring if active_left() > 0.0 else null


func active_left() -> float:
	return _ends - _age if live and _age + CLOCK_EPSILON < _ends and not is_queued_for_deletion() else 0.0


func activation_at() -> float:
	return started_at + WARNING


func expiry_at() -> float:
	return started_at + _ends


func active_at(sample_at: float) -> bool:
	return not is_queued_for_deletion() and activation_at() <= sample_at and sample_at < expiry_at()


func begin_now(now: float) -> void:
	# The compass skips the warning, not the active lifetime.
	started_at = now - WARNING
	prepare_combat_frame(now)


func prepare_combat_frame(now: float) -> void:
	# Continuous rain effects expire before combat; the last periodic tick still settles later.
	if is_queued_for_deletion():
		return
	var age := now - started_at
	var changed := _age != age
	_age = age
	if not live:
		if _age + CLOCK_EPSILON < WARNING:
			return
		live = true
		if _ring != null:
			_ring.set_tint(Color("#a760d8"))
			_start_local_effect()
		changed = true
		began.emit(self)
	if _drops != null:
		if _age + CLOCK_EPSILON >= _ends:
			_drops.hide()
		elif changed:
			_animate_drops()


func stop_damage() -> void:
	_next_tick = INF


func cancel() -> void:
	stop_damage()
	hide()
	queue_free()


func advance(now: float) -> void:
	prepare_combat_frame(now)
	if is_queued_for_deletion():
		return
	while _next_tick <= minf(_age + CLOCK_EPSILON, _ends):
		_next_tick += 1.0
		damage_tick.emit(self)
	if _age + CLOCK_EPSILON >= _ends:
		cancel()


func _start_local_effect() -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.044, 0.27, 0.044)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0.83, 0.53, 1.0, 0.63)
	material.no_depth_test = true
	material.render_priority = 4
	mesh.material = material
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = DROP_COUNT
	_drops = MultiMeshInstance3D.new()
	_drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_drops.multimesh = batch
	add_child(_drops)
	var rng := RandomNumberGenerator.new()
	rng.seed = 19839
	for index in range(DROP_COUNT):
		var angle := rng.randf() * TAU
		var radial := sqrt(rng.randf()) * (radius - 0.28)
		_seeds.append(Vector3(cos(angle) * radial, rng.randf() * 4.3, sin(angle) * radial))


func _animate_drops() -> void:
	var slant := Basis(Vector3.BACK, -0.20)
	for i in range(DROP_COUNT):
		var seed := _seeds[i]
		var height := fposmod(seed.y - (_age - WARNING) * 7.7, 4.3)
		var drift := height * 0.06
		_drops.multimesh.set_instance_transform(i, Transform3D(slant, Vector3(seed.x - drift, 0.16 + height, seed.z)))
