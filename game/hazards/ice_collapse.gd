extends RefCounted

const Biomes = preload("res://game/biomes.gd")
const Storm = preload("res://game/storm.gd")
const SHATTER := preload("res://assets/fx/ice-shatter.png")
const WARNING := 1.6
const COUNTDOWN_ID := &"ice_collapse"
const FIRST_DELAY := 4.0
const INTERVAL := 14.0
const SEARCH_REACH := 14.0
const TINT := Color("#ffe378")
const CLOCK_EPSILON := 0.0001

var _rng := RandomNumberGenerator.new()
var _metadata: Dictionary
var _next_warning := INF
var _strike_at := INF
var _marked := Vector3.ZERO


func seed_from(run_seed: int) -> void:
	_rng.seed = run_seed ^ 0x494345


func warning_region() -> Vector3:
	return _marked if _strike_at < INF else Vector3.ZERO


func warning_left(now: float) -> float:
	return _strike_at - now if _strike_at < INF and now + CLOCK_EPSILON < _strike_at else 0.0


func cancel_at(center: Vector3) -> void:
	if _strike_at < INF and Vector2(center.x, center.z) == Vector2(_marked.x, _marked.y):
		_clear()


func reset() -> void:
	_clear()
	_next_warning = INF


func advance(arena: Node, snow_start: float) -> void:
	if arena.biome != Biomes.FROST:
		return
	if arena._time + CLOCK_EPSILON >= _strike_at:
		_clear()
		_collapse(arena)
		if arena._run_finished:
			return
	if _next_warning == INF:
		_next_warning = snow_start + FIRST_DELAY
	if _strike_at == INF and arena._time + CLOCK_EPSILON >= _next_warning:
		_warn(arena)


func end_snow(arena: Node, ended_at: float) -> void:
	if arena.biome != Biomes.FROST:
		return
	var strike_preceded_end := _strike_at < ended_at
	reset()
	if strike_preceded_end:
		_collapse(arena)


func _warn(arena: Node) -> void:
	var sites: Array[Vector3] = arena._terrain.intact_ice_regions(arena._player.position, SEARCH_REACH)
	if sites.is_empty():
		_next_warning = arena._time + 3.0
		return
	_marked = sites[_rng.randi_range(0, sites.size() - 1)]
	_strike_at = arena._time + WARNING
	_next_warning = arena._time + INTERVAL
	arena._sound.cue(&"warning")


func _collapse(arena: Node) -> void:
	var center := Vector3(_marked.x, 0.0, _marked.y)
	if not arena._terrain.break_ice_at(center, true):
		return
	arena._sound.cue(&"ice")
	if _metadata.is_empty():
		_metadata = arena._read_metadata("ice-shatter")
	var shards: Sprite3D = arena._make_fx(SHATTER, _metadata, 0.034, center + Vector3.UP * 0.24)
	shards.global_basis = arena._camera.global_basis
	shards.no_depth_test = true
	shards.render_priority = 5
	if Biomes.circle_at(arena._player.position, center, _marked.z):
		arena._hit_player_with_disaster(18, false, Storm.BLIZZARD, &"ice_collapse")
	for i in range(arena._enemies.size() - 1, -1, -1):
		if arena._run_finished:
			return
		var enemy: Node3D = arena._enemies[i]
		if arena._is_grounded(enemy) and Biomes.circle_at(enemy.position, center, _marked.z):
			arena._damage_enemy(enemy, 32, true, Storm.BLIZZARD)


func _clear() -> void:
	_strike_at = INF
