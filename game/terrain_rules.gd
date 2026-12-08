extends RefCounted

const Biomes = preload("res://game/biomes.gd")
const Ruins = preload("res://game/ruins.gd")
const Ring = preload("res://game/hazards/danger_ring.gd")
const CAMPFIRE := preload("res://assets/fx/campfire.png")
const FROST_STEP := 0.65
const SHELTER_INTERVAL := 300.0
const SHELTER_RETRY_SECONDS := 1.0
const SHELTER_SECONDS := 3.0
const SHELTER_RADIUS := 1.55
const SHELTER_MIN_DISTANCE := SHELTER_RADIUS + 0.3
const SHELTER_HINT_RANGE := 24.0
const WARM_RADIUS := 1.45
const WARM_SECONDS := 5.0
const WARM_GUIDANCE_RANGE := 24.0
const WARM_CLEAR_APPROACH_MARGIN := 4.0
const TIDE_FIRST := 90.0
const TIDE_CYCLE := 100.0
const TIDE_DURATION := 30.0

var biome: StringName = Biomes.WOODS
var _world: Ruins
var _next_fire := SHELTER_INTERVAL
var _shelter_retry_at := 0.0
var _shelter: Node3D
var _shelter_ring: Ring
var _shelter_start := -1.0
var _oasis_start := -1.0
var _campfire_metadata: Dictionary
var _thin_stress: Array[float] = [0.0, 0.0]
var _ice_broken: Array[bool] = [false, false]
var _frontier_ice_cell := Vector2i.ZERO
var _frontier_ice_stress := 0.0
var _warm_until := 0.0
var _tide := false
var _tick_at := 1.0
var _sandstorm := false
var _sand_gust_token := -1
var _heal_fraction := 0.0


func tide_survival(now: float, alive_since: float) -> float:
	if biome != Biomes.KING or now < TIDE_FIRST:
		return 0.0
	var start := TIDE_FIRST + floorf((now - TIDE_FIRST) / TIDE_CYCLE) * TIDE_CYCLE
	return maxf(0.0, minf(now, start + TIDE_DURATION) - maxf(start, alive_since))


func configure(id: StringName, world: Ruins) -> void:
	biome = id
	_world = world


func step(arena: Node) -> void:
	var now: float = arena._time
	if biome == Biomes.KING:
		_tide = _tide_at(now)
		_world.set_tide(_tide)
	if now >= _next_fire and now >= _shelter_retry_at:
		if _spawn_shelter(arena):
			_next_fire = (floorf(now / SHELTER_INTERVAL) + 1.0) * SHELTER_INTERVAL
		else:
			_shelter_retry_at = now + SHELTER_RETRY_SECONDS
	if biome == Biomes.WASTES:
		_sandstorm = now >= 120.0 and fposmod(now - 120.0, 105.0) < 17.0
		if _sandstorm:
			var storm_index := floori((now - 120.0) / 105.0)
			var gust := floori(fposmod(now - 120.0, 105.0) / 5.0)
			var gust_token := storm_index * 4 + gust
			if gust > 0 and gust_token != _sand_gust_token:
				_sand_gust_token = gust_token
				arena._combos.wind_changed(arena)


func consume_damage_tick(now: float) -> bool:
	if (biome != Biomes.WASTES and biome != Biomes.KING) or now < _tick_at:
		return false
	_tick_at = floorf(now) + 1.0
	return true


func resolve_recovery(arena: Node, delta: float) -> void:
	var now: float = arena._time
	var at: Vector3 = arena._player.position
	if is_instance_valid(_shelter) and _shelter_start < 0.0 and Biomes.circle_at(at, _shelter.position, SHELTER_RADIUS):
		_shelter_start = now
	if is_instance_valid(_shelter_ring) and _shelter_start >= 0.0 and now >= _shelter_start + SHELTER_SECONDS:
		_shelter_ring.hide()
	if biome == Biomes.WASTES:
		if _oasis_start < 0.0 and _inside_oasis(at):
			_oasis_start = now
		if not oasis_available(now) and is_instance_valid(_world.recovery_ring):
			_world.recovery_ring.hide()
	_heal(arena, delta)


func sheltered(point: Vector3, time: float) -> bool:
	var refreshed_fire := is_instance_valid(_shelter) and _shelter_start >= 0.0 and time < _shelter_start + SHELTER_SECONDS
	if refreshed_fire and Biomes.circle_at(point, _shelter.position, SHELTER_RADIUS):
		return true
	return biome == Biomes.WASTES and _oasis_start >= 0.0 and time < _oasis_start + SHELTER_SECONDS and _inside_oasis(point)


func shelter_hint(at: Vector3, time: float) -> String:
	if not is_instance_valid(_shelter):
		return ""
	var offset := (_shelter.position - at).slide(Vector3.UP)
	var distance := offset.length()
	if distance > SHELTER_HINT_RANGE:
		return ""
	if _shelter_start < 0.0:
		return "走入亮环开启庇护" if distance <= SHELTER_RADIUS else Biomes.bearing_text(offset, distance)
	var remaining := _shelter_start + SHELTER_SECONDS - time
	if remaining <= 0.0:
		return ""
	if distance <= SHELTER_RADIUS:
		return "庇护中 · %d 秒" % ceili(remaining)
	return "%s · 剩 %d 秒" % [Biomes.bearing_text(offset, distance), ceili(remaining)]


func oasis_available(time: float) -> bool:
	return _oasis_start < 0.0 or time < _oasis_start + SHELTER_SECONDS


func recovery_hint(at: Vector3, time: float, injured: bool) -> String:
	if biome == Biomes.WOODS:
		if Biomes.circle_at(at, Biomes.HEAL_STATUE, Biomes.HEAL_STATUE_RADIUS):
			return "回血圣像 · 每秒恢复 3 生命"
		return _recovery_bearing("回血圣像", at, Biomes.HEAL_STATUE) if injured else ""
	if biome == Biomes.WASTES and oasis_available(time):
		if _oasis_start >= 0.0 and _inside_oasis(at):
			return "绿洲庇护 · 剩 %d 秒" % ceili(_oasis_start + SHELTER_SECONDS - time)
		return _recovery_bearing("绿洲", at, Biomes.OASIS) if injured or _oasis_start >= 0.0 else ""
	return ""


func recovery_outlines(at: Vector3, time: float) -> Array[MeshInstance3D]:
	var rings: Array[MeshInstance3D] = []
	var landmark := _world.recovery_ring
	if is_instance_valid(landmark) and landmark.visible and (biome != Biomes.WASTES or oasis_available(time)):
		if Biomes.circle_at(at, landmark.global_position, SHELTER_HINT_RANGE):
			rings.append(landmark)
	if is_instance_valid(_shelter_ring) and _shelter_ring.visible and (_shelter_start < 0.0 or time < _shelter_start + SHELTER_SECONDS):
		if Biomes.circle_at(at, _shelter_ring.global_position, SHELTER_HINT_RANGE):
			rings.append(_shelter_ring)
	return rings


func _recovery_bearing(title: String, at: Vector3, landmark: Vector3) -> String:
	var offset := (landmark - at).slide(Vector3.UP)
	var distance := offset.length()
	return "%s · %s" % [title, Biomes.bearing_text(offset, distance)] if distance <= SHELTER_HINT_RANGE else ""


func movement(point: Vector3) -> float:
	if biome == Biomes.KING and _wet_king(point, _tide):
		return 0.6
	if biome == Biomes.FROST and _wet_ice(point):
		return 0.6
	return 1.0


func natural_water_at(point: Vector3, sample_at := INF) -> bool:
	var include_unloaded := sample_at != INF
	match biome:
		Biomes.WOODS: return Ruins.water_at(point) >= 0 or _touches_frontier(point, 0.0, include_unloaded)
		Biomes.WASTES: return _inside_oasis(point)
		Biomes.FROST: return _wet_ice(point, include_unloaded)
		Biomes.KING: return _wet_king(point, _tide_at(sample_at), include_unloaded)
	return false


func water_regions(sample_at := INF) -> Array[Vector3]:
	var output: Array[Vector3] = []
	match biome:
		Biomes.WOODS:
			for puddle: Vector3 in Ruins.PUDDLES:
				output.append(Vector3(puddle.x, puddle.z, 1.38))
		Biomes.WASTES:
			output.append(Vector3(Biomes.OASIS.x, Biomes.OASIS.z, Biomes.OASIS_RADIUS))
		Biomes.FROST:
			for i in range(_ice_broken.size()):
				if _ice_broken[i]:
					output.append(Vector3(Biomes.THIN_ICE[i].x, Biomes.THIN_ICE[i].z, Biomes.THIN_RADIUS))
	if biome != Biomes.WASTES:
		var extra := Ruins.FRONTIER_TIDE_EXTENSION if biome == Biomes.KING and _tide_at(sample_at) else 0.0
		for site: Ruins.FrontierSite in _world.frontier_sites():
			if biome == Biomes.FROST and not site.broken:
				continue
			output.append(Vector3(site.at.x, site.at.z, site.radius + extra))
	return output


func channel_water_rect(sample_at := INF) -> Rect2:
	if biome != Biomes.KING:
		return Rect2()
	var tide := _tide_at(sample_at)
	var width := Biomes.TIDE_WIDTH if tide else Biomes.CHANNEL_WIDTH
	var center := Biomes.CHANNEL_X - 0.6 if tide else Biomes.CHANNEL_X
	return Rect2(center - width * 0.5, -Biomes.RIVER_DEPTH * 0.5, width, Biomes.RIVER_DEPTH)


func append_unloaded_water(pools: Array[Vector3], bounds: Rect2, seen: Dictionary[Vector2i, bool], sample_at: float) -> void:
	if biome == Biomes.WASTES:
		return
	var lo := Ruins.chunk_at(Vector3(bounds.position.x, 0, bounds.position.y))
	var hi := Ruins.chunk_at(Vector3(bounds.end.x, 0, bounds.end.y))
	var extra := Ruins.FRONTIER_TIDE_EXTENSION if biome == Biomes.KING and _tide_at(sample_at) else 0.0
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var key := Vector2i(x, z)
			if seen.has(key):
				continue
			seen[key] = true
			var center := Vector3(x, 0, z) * Ruins.CHUNK_SIZE
			if _world.is_chunk_loaded(center):
				continue
			var site := _world.frontier_site_at(center, true)
			if biome != Biomes.FROST or site.broken:
				pools.append(Vector3(site.at.x, site.at.z, site.radius + extra))


func sandstorm() -> bool:
	return _sandstorm


func warm(time: float) -> bool:
	return time < _warm_until


func refresh_warmth(arena: Node) -> void:
	if biome != Biomes.FROST:
		return
	if near_campfire(arena._player.position, arena.CAMPFIRE_AT, WARM_RADIUS):
		_warm_until = arena._time + WARM_SECONDS


func near_campfire(at: Vector3, starting_fire: Vector3, radius: float) -> bool:
	if Biomes.circle_at(at, starting_fire, radius):
		return true
	if is_instance_valid(_shelter) and Biomes.circle_at(at, _shelter.position, radius):
		return true
	if biome != Biomes.FROST:
		return false
	var site := _world.frontier_site_at(at)
	return site != null and is_instance_valid(site.hearth) and Biomes.circle_at(at, site.hearth.position, radius)


func closest_hearth(arena: Node, at: Vector3, starting_fire: Vector3) -> Vector3:
	var points: Array[Vector3] = [starting_fire.slide(Vector3.UP)]
	if is_instance_valid(_shelter):
		points.append(_shelter.position.slide(Vector3.UP))
	for site: Ruins.FrontierSite in _world.frontier_sites():
		if site.hearth != null:
			points.append(site.hearth.position.slide(Vector3.UP))
	var nearest := points[0]
	var best := at.distance_squared_to(nearest)
	for point in points:
		var distance := at.distance_squared_to(point)
		if distance < best:
			best = distance
			nearest = point
	if best <= WARM_RADIUS * WARM_RADIUS or best >= WARM_GUIDANCE_RANGE * WARM_GUIDANCE_RANGE:
		return nearest
	if _clear_walk_path(arena, at, nearest):
		return nearest
	# A small detour around a tree can be shorter than crossing to a faraway fire.
	var direct_limit := minf(WARM_GUIDANCE_RANGE, sqrt(best) + WARM_CLEAR_APPROACH_MARGIN)
	var limit_squared := direct_limit * direct_limit
	var direct_best := INF
	var direct := nearest
	for point in points:
		var distance := at.distance_squared_to(point)
		if point == nearest or distance > limit_squared or distance >= direct_best:
			continue
		if _clear_walk_path(arena, at, point):
			direct_best = distance
			direct = point
	return direct


func _clear_walk_path(arena: Node, from: Vector3, to: Vector3) -> bool:
	if not _world.crowd_walls.clear_path(from, to):
		return false
	var player: CharacterBody3D = arena._player
	var start := player.global_transform
	start.origin = arena.to_global(from)
	return not player.test_move(start, arena.to_global(to) - start.origin)


func warmth_hint(arena: Node, at: Vector3, starting_fire: Vector3, time: float) -> String:
	if biome != Biomes.FROST:
		return ""
	if warm(time):
		return "篝火余温 %d 秒" % ceili(_warm_until - time)
	var offset := closest_hearth(arena, at, starting_fire) - at
	var distance := offset.length()
	if distance <= WARM_RADIUS:
		return "篝火 · 靠近取暖"
	return "篝火 · " + Biomes.bearing_text(offset, distance)


func resolve_ice_footing(arena: Node, delta: float) -> void:
	if biome != Biomes.FROST:
		return
	if not arena._is_grounded(arena._player):
		_thin_stress.fill(0.0)
		_frontier_ice_stress = 0.0
		return
	var at: Vector3 = arena._player.position
	var site := _world.frontier_site_at(at)
	for i in range(_thin_stress.size()):
		if _ice_broken[i]:
			continue
		if Biomes.circle_at(at, Biomes.THIN_ICE[i], Biomes.THIN_RADIUS):
			_thin_stress[i] += delta
			if _thin_stress[i] >= FROST_STEP and break_ice_at(Biomes.THIN_ICE[i]):
				_apply_ice_break(arena, Biomes.THIN_ICE[i])
		else:
			_thin_stress[i] = 0.0
	if site == null or site.broken or not site.contains(at):
		_frontier_ice_stress = 0.0
		return
	if _frontier_ice_cell != site.cell:
		_frontier_ice_cell = site.cell
		_frontier_ice_stress = 0.0
	_frontier_ice_stress += delta
	if _frontier_ice_stress >= FROST_STEP and break_ice_at(site.at):
		_apply_ice_break(arena, site.at)


func intact_ice_regions(origin: Vector3, reach: float) -> Array[Vector3]:
	var regions: Array[Vector3] = []
	if biome != Biomes.FROST:
		return regions
	for i in range(_ice_broken.size()):
		var at: Vector3 = Biomes.THIN_ICE[i]
		if not _ice_broken[i] and Biomes.circle_at(origin, at, reach):
			regions.append(Vector3(at.x, at.z, Biomes.THIN_RADIUS))
	for site: Ruins.FrontierSite in _world.frontier_sites():
		if not site.broken and Biomes.circle_at(origin, site.at, reach):
			regions.append(Vector3(site.at.x, site.at.z, site.radius))
	return regions


func break_ice_at(center: Vector3, locked_collapse := false) -> bool:
	if biome != Biomes.FROST:
		return false
	var authored := Biomes.THIN_ICE.find(center)
	if authored >= 0:
		if _ice_broken[authored]:
			return false
		_ice_broken[authored] = true
		_world.break_ice(authored)
		return true
	var site := _world.frontier_site_at(center)
	if site == null:
		# Only a collapse marked while the sheet was loaded may fracture an unloaded chunk.
		return locked_collapse and _world.break_frontier_ice(Ruins.chunk_at(center))
	return site.at == center and _world.break_frontier_ice(site.cell)


func _apply_ice_break(arena: Node, center: Vector3) -> void:
	arena._regional_weather.ice_collapse.cancel_at(center)
	arena._sound.cue(&"ice")
	arena._hurt_player(12, null, &"thin_ice")
	arena._hud.show_notice("薄冰破裂 · 离开冰水", arena._time)


func lava_at(point: Vector3, include_unloaded := false) -> bool:
	return biome == Biomes.WASTES and (Biomes.lava_at(point) or _touches_frontier(point, 0.0, include_unloaded))


func apply_player_damage(arena: Node) -> void:
	if lava_at(arena._player.position) and arena._is_grounded(arena._player):
		arena._hit_player_with_disaster(12, true, &"magma")


func apply_enemy_damage(arena: Node) -> void:
	var lava := biome == Biomes.WASTES
	if not lava and not _tide:
		return
	for i in range(arena._enemies.size() - 1, -1, -1):
		if arena._run_finished:
			return
		var enemy: Node3D = arena._enemies[i]
		if not arena._is_grounded(enemy):
			continue
		if lava and lava_at(enemy.position):
			arena._damage_enemy(enemy, 25, true, &"magma", &"", 0, true)
		elif not lava and _wet_king(enemy.position, _tide):
			arena._damage_enemy(enemy, 8, true, &"flood")


func _heal(arena: Node, delta: float) -> void:
	var player: Node3D = arena._player
	if player.hp <= 0 or player.hp >= player.max_hp:
		_heal_fraction = 0.0
		return
	var now: float = arena._time
	var ward_seconds := 0.0
	if is_instance_valid(_shelter) and Biomes.circle_at(player.position, _shelter.position, SHELTER_RADIUS):
		ward_seconds = _ward_overlap(_shelter_start, now, delta)
	if biome == Biomes.WASTES and _inside_oasis(player.position):
		ward_seconds = maxf(ward_seconds, _ward_overlap(_oasis_start, now, delta))
	var at_statue := biome == Biomes.WOODS and Biomes.circle_at(player.position, Biomes.HEAL_STATUE, Biomes.HEAL_STATUE_RADIUS)
	if ward_seconds <= 0.0 and not at_statue and not sheltered(player.position, now):
		_heal_fraction = 0.0
		return
	_heal_fraction += float(player.max_hp) * 0.05 * ward_seconds
	if at_statue:
		_heal_fraction += 3.0 * (delta - ward_seconds)
	var recovered := floori(_heal_fraction + 0.00001)
	_heal_fraction = maxf(0.0, _heal_fraction - recovered)
	player.hp = mini(player.max_hp, player.hp + recovered)


func _ward_overlap(start: float, now: float, delta: float) -> float:
	if start < 0.0:
		return 0.0
	return clampf(minf(now, start + SHELTER_SECONDS) - maxf(now - delta, start), 0.0, delta)


func _find_shelter_point(arena: Node, origin: Vector3) -> Vector3:
	for _i in range(24):
		var offset := Vector3(arena._rng.randf_range(-12.0, 12.0), 0, arena._rng.randf_range(-12.0, 12.0))
		if offset.length_squared() < SHELTER_MIN_DISTANCE * SHELTER_MIN_DISTANCE:
			continue
		var candidate := origin + offset
		if arena._ground_speed(candidate) < 1.0 or lava_at(candidate) or arena._regional_weather.magma_active_at(candidate, arena._time):
			continue
		if not _clear_walk_path(arena, origin, candidate):
			continue
		if not arena._wall_ray(candidate + Vector3.UP * 2.8, candidate + Vector3.UP * 0.01):
			return candidate
	return Vector3.INF


func _spawn_shelter(arena: Node) -> bool:
	var point := _find_shelter_point(arena, arena._player.position.slide(Vector3.UP))
	if not point.is_finite():
		return false
	if is_instance_valid(_shelter):
		_shelter.queue_free()
	_shelter_start = -1.0
	var root := Node3D.new()
	root.position = point
	arena.add_child(root)
	_shelter = root
	var ring := Ring.new()
	ring.configure(SHELTER_RADIUS, Color("#9fe3a8"))
	ring.layers = 0
	root.add_child(ring)
	_shelter_ring = ring
	if _campfire_metadata.is_empty():
		_campfire_metadata = arena._read_metadata("campfire")
	var fx: Sprite3D = arena._make_fx(CAMPFIRE, _campfire_metadata, 0.020, point)
	fx.reparent(root, true)
	fx.global_basis = arena._camera.global_basis
	arena._hud.show_notice("庇护篝火已刷新", arena._time)
	return true


func _inside_oasis(at: Vector3) -> bool:
	return Biomes.circle_at(at, Biomes.OASIS, Biomes.OASIS_RADIUS)


func _wet_ice(at: Vector3, include_unloaded := false) -> bool:
	for i in range(_ice_broken.size()):
		if _ice_broken[i] and Biomes.circle_at(at, Biomes.THIN_ICE[i], Biomes.THIN_RADIUS):
			return true
	var site := _world.frontier_site_at(at, include_unloaded)
	return site != null and site.broken and site.contains(at)


func _tide_at(now: float) -> bool:
	if now == INF:
		return _tide
	return now >= TIDE_FIRST and fposmod(now - TIDE_FIRST, TIDE_CYCLE) < TIDE_DURATION


func _wet_king(at: Vector3, tide: bool, include_unloaded := false) -> bool:
	var half := Biomes.TIDE_WIDTH * 0.5 if tide else Biomes.CHANNEL_WIDTH * 0.5
	var center := Biomes.CHANNEL_X - 0.6 if tide else Biomes.CHANNEL_X
	return (absf(at.x - center) <= half and absf(at.z) <= Biomes.RIVER_DEPTH * 0.5) \
		or _touches_frontier(at, Ruins.FRONTIER_TIDE_EXTENSION if tide else 0.0, include_unloaded)


func _touches_frontier(at: Vector3, extra := 0.0, include_unloaded := false) -> bool:
	var site := _world.frontier_site_at(at, include_unloaded)
	return site != null and site.contains(at, extra)
