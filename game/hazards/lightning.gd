extends Node3D

signal strike_at(center: Vector3)

const DangerRing = preload("res://game/hazards/danger_ring.gd")
const PixelFx = preload("res://game/fx.gd")
const SHEET := preload("res://assets/fx/lightning-strike.png")
const RADIUS := 1.0
const LEAD := 0.76
const IMPACT_EPSILON := 0.0001
const DURATION := 3.0
const WARNING_TINT := Color("#baa7ff")

var _ring: DangerRing
var _fx: PixelFx
var natural_volley := false
var started_at: float
var _hit := false


func has_struck() -> bool:
	return _hit


func warning_active(now: float) -> bool:
	return not _hit and not is_queued_for_deletion() and now - started_at + IMPACT_EPSILON < LEAD


func start(camera: Camera3D, metadata: Dictionary, now: float, friendly := false, painted := false) -> void:
	started_at = now
	_fx = PixelFx.new()
	_fx.configure(SHEET, metadata, 0.024, painted)
	_fx.no_depth_test = true
	_fx.render_priority = 5
	if friendly:
		_fx.modulate = Color("#aaffec")
	add_child(_fx)
	_fx.set_process(false)
	_fx.global_basis = camera.global_basis
	# Hostile strikes get their single warning in the HUD, above weather.
	if friendly:
		_ring = DangerRing.new()
		_ring.configure(RADIUS, Color("#9effdf"))
		add_child(_ring)


func advance(now: float) -> void:
	if is_queued_for_deletion():
		return
	var age := now - started_at + IMPACT_EPSILON
	_fx.seek(minf(age, DURATION))
	if not _hit and age >= LEAD:
		_hit = true
		if _ring != null:
			_ring.hide()
		strike_at.emit(global_position)
	if age >= DURATION:
		cancel()


func cancel() -> void:
	hide()
	queue_free()
