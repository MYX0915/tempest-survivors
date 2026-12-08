extends Node3D

signal impact_at(center: Vector3)
signal burn_at(center: Vector3)

const DangerRing = preload("res://game/hazards/danger_ring.gd")
const PixelFx = preload("res://game/fx.gd")
const SHEET := preload("res://assets/fx/meteor.png")
const RADIUS := 2.0
const BOSS_IMPACT_CAP := 200
const WARNING_SECONDS := 3.0
const FLIGHT_SECONDS := 0.62
const BURN_SECONDS := 5.0
const IMPACT_SECONDS := 0.30
const CLOCK_EPSILON := 0.0001

var _camera: Camera3D
var _metadata: Dictionary
var _ring: DangerRing
var _wave: DangerRing
var painted := false
var started_at: float
var _age := 0.0
var _burn_ends := WARNING_SECONDS + BURN_SECONDS
var _next_burn := WARNING_SECONDS + 1.0
var _flight_started := false
var _impacted := false
var _extinguished := false
var _cancelled := false
var _heat_expiring := false


func configure(camera: Camera3D, metadata: Dictionary, duration_multiplier: float, now: float) -> void:
	_camera = camera
	_metadata = metadata
	started_at = now
	_burn_ends = WARNING_SECONDS + BURN_SECONDS * duration_multiplier


func _ready() -> void:
	_ring = DangerRing.new()
	_ring.configure(RADIUS, Color("#fa5833"))
	# Keep the geometry for projection without drawing a second ring in the world.
	_ring.layers = 0
	add_child(_ring)


func advance(now: float) -> void:
	if _cancelled:
		return
	_age = now - started_at
	var ready_age := _age + CLOCK_EPSILON
	_heat_expiring = false
	if not _flight_started and ready_age >= WARNING_SECONDS - FLIGHT_SECONDS:
		_flight_started = true
		var sprite := PixelFx.new()
		sprite.configure(SHEET, _metadata, 0.026, painted)
		sprite.process_mode = Node.PROCESS_MODE_PAUSABLE
		sprite.no_depth_test = true
		sprite.render_priority = 5
		sprite.position.y = 0.03
		add_child(sprite)
		sprite.global_basis = _camera.global_basis
	if not _impacted and ready_age >= WARNING_SECONDS:
		_impacted = true
		if _age < WARNING_SECONDS + IMPACT_SECONDS:
			_wave = DangerRing.new()
			_wave.configure(RADIUS, Color.WHITE)
			(_wave.material_override as StandardMaterial3D).render_priority = 6
			add_child(_wave)
		impact_at.emit(global_position)
		if _cancelled:
			return
	_update_wave()
	while not _extinguished and _next_burn <= minf(ready_age, _burn_ends):
		_next_burn += 1.0
		burn_at.emit(global_position)
		if _cancelled:
			return
	if _extinguished and _impacted:
		_ring.hide()
	if ready_age >= _burn_ends or (_extinguished and ready_age >= WARNING_SECONDS + 0.4):
		cancel()
		queue_free()
		return
	var pulse := 0.65 + 0.35 * sin(_age * 9.0)
	_ring.set_tint(Color(1.0, 0.45, 0.16, 0.94) if _impacted else Color(1.0, 0.22, 0.10, pulse))


func _update_wave() -> void:
	if _wave == null:
		return
	if _age + CLOCK_EPSILON >= WARNING_SECONDS + IMPACT_SECONDS:
		_wave.hide()
		_wave.queue_free()
		_wave = null
		return
	var progress := clampf((_age - WARNING_SECONDS) / IMPACT_SECONDS, 0.0, 1.0)
	var expansion := lerpf(0.30, 1.35, 1.0 - pow(1.0 - progress, 2.0))
	_wave.scale = Vector3(expansion, 1.0, expansion)
	_wave.set_tint(Color(1.0, 0.87, 0.66, (1.0 - progress) * 0.76))


func is_burning() -> bool:
	return _impacted and not _extinguished and not _cancelled and _age < _burn_ends


func threatens_evasion(now: float, lead: float) -> bool:
	# Enemies move before advance() resolves the current step's damage.
	var age := now - started_at
	return not _extinguished and not _cancelled and age >= WARNING_SECONDS - lead and age + CLOCK_EPSILON < _burn_ends


func prepare_heat(now: float) -> void:
	# Spells resolve before the meteor's late-frame damage and teardown.
	_heat_expiring = burn_expired(now)


func landing_at() -> float:
	return started_at + WARNING_SECONDS


func burn_expired(now: float) -> bool:
	return now - started_at + CLOCK_EPSILON >= _burn_ends


func provides_heat() -> bool:
	return not _heat_expiring and is_burning()


func warning_left(now: float) -> float:
	if _impacted or _cancelled or is_queued_for_deletion():
		return 0.0
	var age := now - started_at
	return WARNING_SECONDS - age if age + CLOCK_EPSILON < WARNING_SECONDS else 0.0


func warning_ring(now: float) -> DangerRing:
	return _ring if warning_left(now) > 0.0 else null


func active_ring(now: float) -> DangerRing:
	return _ring if is_burning() and not burn_expired(now) and not is_queued_for_deletion() else null


func has_landed() -> bool:
	return _impacted


func extinguish() -> void:
	_extinguished = true
	if _impacted:
		_ring.hide()


func cancel() -> void:
	_cancelled = true
	hide()
