extends RefCounted

const PixelFx = preload("res://game/fx.gd")
const Actor = preload("res://game/actor.gd")
const Build = preload("res://game/run_build.gd")
const Storm = preload("res://game/storm.gd")
const Ring = preload("res://game/hazards/danger_ring.gd")
const SMOKE := preload("res://assets/fx/smoke-bomb.png")
const STEAM_PLUME := preload("res://game/hazards/steam_plume.tres")
const TOXIC := preload("res://assets/fx/poison-cloud.png")
const SHATTER := preload("res://assets/fx/ice-shatter.png")
const GEYSER := preload("res://assets/fx/geyser.png")
const CLOUD_SECONDS := 3.0
const STEAM_EMISSION_OFFSET := 1.125
const GEYSER_ERUPTION_OFFSET := 1.28
const THERMAL_RADIUS := 2.45
const THERMAL_WARNING := 0.65
const THERMAL_TINT := Color("#2472a3")

class Cloud:
	var center: Vector3
	var radius: float
	var steam: bool
	var parent_disaster := &""
	var tick_at: float
	var ends: float
	var view: Node3D
	var ring: Ring

	func expired(now: float) -> bool:
		return now + 0.0001 >= ends

class Splinters:
	var center: Vector3
	var source: int

class ThermalShock:
	var center: Vector3
	var due: float
	var ring: Ring

var sand_until := 0.0
var snow_ended_at := -999.0
var _clouds: Array[Cloud] = []
var _splinters: Array[Splinters] = []
var _thermal_shocks: Array[ThermalShock] = []
var _metadata: Dictionary[String, Dictionary] = {}


func touched_fire_and_water(arena: Node, at: Vector3, parent_disaster: StringName = &"") -> bool:
	if not arena._is_water_at(at) and not arena._rain_at(at):
		return false
	return steam_at_contact(arena, at, parent_disaster)


func steam_at_contact(arena: Node, at: Vector3, parent_disaster: StringName = &"") -> bool:
	if not _try_cloud(arena, at, true, parent_disaster):
		return false
	arena._homing_cache.clear()
	return true


func extinguished_fire(arena: Node, at: Vector3) -> bool:
	return _try_cloud(arena, at, false, Storm.ACID)


func after_snow(arena: Node, at: Vector3, landed_at: float) -> bool:
	# Weather upkeep can retire a storm that was still active at the impact deadline.
	if arena._run_finished or landed_at < snow_ended_at or landed_at > snow_ended_at + 5.0:
		return false
	if arena._regional_weather.blizzard_live(landed_at):
		return false
	if not arena._build.combo_allowed(Build.THERMAL_SHOCK, arena._rng):
		return false
	var shock := ThermalShock.new()
	shock.center = _plane(at)
	shock.due = arena._time + THERMAL_WARNING
	shock.ring = Ring.new()
	shock.ring.configure(THERMAL_RADIUS, THERMAL_TINT)
	shock.ring.layers = 0
	shock.ring.position = shock.center + Vector3.UP * 0.05
	shock.ring.material_override.render_priority = 11
	arena.add_child(shock.ring)
	_cracked_ice(shock.ring)
	_thermal_shocks.append(shock)
	arena._journal.combo("冰火两重")
	arena._hud.show_notice("冰火两重 · 离开冰蓝圈", arena._time, THERMAL_WARNING)
	return true


func thermal_damage_pending() -> bool:
	return not _thermal_shocks.is_empty()


func has_ground_outlines() -> bool:
	return not _clouds.is_empty() or thermal_damage_pending()


func collect_thermal_warnings(now: float, rings: Array[MeshInstance3D]) -> void:
	for shock in _thermal_shocks:
		if now < shock.due:
			rings.append(shock.ring)
		else:
			# Hide the world-space cracks as well, without taking the queued hit out of combat.
			shock.ring.hide()


func clear_battle_effects() -> void:
	for shock in _thermal_shocks:
		_remove_thermal_ring(shock)
	_thermal_shocks.clear()
	_splinters.clear()
	for cloud in _clouds:
		cloud.view.hide()
		cloud.view.queue_free()
	_clouds.clear()
	sand_until = -INF


func _cracked_ice(ring: Ring) -> void:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in range(5):
		var axis := Vector3.FORWARD.rotated(Vector3.UP, 0.24 + TAU * i / 5.0)
		var fork := axis.cross(Vector3.UP) * (0.23 if i % 2 == 0 else -0.23)
		var bend := axis * 0.74 + fork
		mesh.surface_add_vertex(Vector3.ZERO)
		mesh.surface_add_vertex(bend)
		mesh.surface_add_vertex(bend)
		mesh.surface_add_vertex(axis * (1.54 + 0.16 * (i % 3)))
		mesh.surface_add_vertex(bend)
		mesh.surface_add_vertex(axis * 1.25 + fork * 2.8)
	mesh.surface_end()
	var cracks := MeshInstance3D.new()
	cracks.mesh = mesh
	cracks.material_override = ring.material_override.duplicate()
	cracks.material_override.albedo_texture = null
	cracks.material_override.albedo_color = Color("#b4edffc7")
	cracks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.add_child(cracks)


func wind_changed(arena: Node) -> bool:
	if sand_blind(arena._time) or not arena._build.combo_allowed(Build.SAND_BLIND, arena._rng):
		return false
	sand_until = arena._time + 3.0
	var smoke := _visual(arena, SMOKE, "smoke-bomb", arena._player.position, 0.029)
	smoke.modulate = Color(0.94, 0.71, 0.41, 0.60)
	_notice(arena, "沙暴盲")
	return true


func sand_blind(time: float) -> bool:
	return time < sand_until


func sand_blind_left(time: float) -> float:
	return maxf(0.0, sand_until - time)


func steam_at(at: Vector3, now: float) -> bool:
	for cloud in _clouds:
		if cloud.steam and not cloud.expired(now) and _contains(cloud, at):
			return true
	return false


func residual_damage_live(kind: StringName, now: float) -> bool:
	for cloud in _clouds:
		if cloud.parent_disaster == kind and not cloud.expired(now):
			return true
	return false


func occludes_aim(a: Vector3, b: Vector3, now: float, ignore_within := 1.25) -> bool:
	if _clouds.is_empty():
		return false
	var start := _plane(a)
	var segment := _plane(b) - start
	var length := segment.length_squared()
	if length <= ignore_within * ignore_within:
		return false
	for cloud in _clouds:
		if not cloud.steam or cloud.expired(now):
			continue
		var fraction := clampf((cloud.center - start).dot(segment) / length, 0.0, 1.0)
		if _contains(cloud, start + segment * fraction):
			return true
	return false


func collect_active_outlines(now: float, rings: Array[MeshInstance3D]) -> void:
	for cloud in _clouds:
		if not cloud.expired(now):
			rings.append(cloud.ring)


func hide_expired_clouds(now: float) -> void:
	# A newly opened upgrade screen can defer the hazard damage update.
	for cloud in _clouds:
		if cloud.expired(now):
			cloud.view.hide()


func ice_resonance(arena: Node, enemy: Actor, damage: int) -> int:
	if arena._run_finished or enemy.frozen_until <= arena._time or not arena._accepts_spell_status(enemy):
		return damage
	if not arena._build.combo_allowed(Build.ICE_RESONANCE, arena._rng):
		return damage
	enemy.frozen_until = 0
	arena._elemental.cancel_frozen_payload(enemy)
	var burst := Splinters.new()
	burst.center = enemy.position
	burst.source = enemy.combat_id()
	_splinters.append(burst)
	_visual(arena, SHATTER, "ice-shatter", enemy.position, 0.021)
	_notice(arena, "冰雷共振")
	return damage * 2


func quake_water(arena: Node, centers: Array[Vector3]) -> bool:
	if centers.is_empty() or not arena._build.combo_allowed(Build.EARTH_SURGE, arena._rng):
		return false
	for location in centers:
		var at := _plane(location)
		var jet := _visual(arena, GEYSER, "geyser", at, 0.027)
		jet.render_priority = 11
		jet.seek(GEYSER_ERUPTION_OFFSET)
		for enemy: Actor in arena._enemies:
			if enemy.immunity != Storm.QUAKE and enemy.position.distance_squared_to(at) <= 1.85 * 1.85 and arena._accepts_spell_status(enemy):
				enemy.stun_time = maxf(1.5, enemy.stun_time)
	_notice(arena, "大地涌动")
	return true


func advance(arena: Node) -> void:
	_advance_thermal(arena)
	if arena._run_finished:
		return
	for i in range(_clouds.size() - 1, -1, -1):
		var cloud := _clouds[i]
		while cloud.tick_at <= minf(arena._time, cloud.ends) + 0.0001:
			cloud.tick_at += 1.0
			_area_damage(arena, cloud.center, cloud.radius, 5 if cloud.steam else 10, Storm.MAGMA if cloud.steam else Storm.ACID, &"steam" if cloud.steam else &"acid_fume")
			if arena._run_finished:
				return
		if cloud.expired(arena._time):
			cloud.view.hide()
			cloud.view.queue_free()
			_clouds.remove_at(i)
	for burst in _splinters:
		_scatter_splinters(arena, burst)
		if arena._run_finished:
			return
	_splinters.clear()


func _advance_thermal(arena: Node) -> void:
	while not _thermal_shocks.is_empty() and arena._time >= _thermal_shocks[0].due:
		var shock: ThermalShock = _thermal_shocks.pop_front()
		_remove_thermal_ring(shock)
		_visual(arena, SHATTER, "ice-shatter", shock.center, 0.027)
		_area_damage(arena, shock.center, THERMAL_RADIUS, 30, Storm.METEOR, &"ice_fire")


func _remove_thermal_ring(shock: ThermalShock) -> void:
	shock.ring.hide()
	shock.ring.queue_free()


func _try_cloud(arena: Node, at: Vector3, steam: bool, parent_disaster: StringName = &"") -> bool:
	var center := _plane(at)
	for cloud in _clouds:
		if cloud.steam == steam and not cloud.expired(arena._time) and cloud.center.distance_squared_to(center) < 0.95 * 0.95:
			return false
	var id := Build.STEAM_BURST if steam else Build.TOXIC_FUME
	if not arena._build.combo_allowed(id, arena._rng):
		return false
	var cloud := Cloud.new()
	cloud.center = center
	cloud.radius = 2.0 if steam else 1.72
	cloud.ends = arena._time + CLOUD_SECONDS
	cloud.tick_at = arena._time + 1.0
	cloud.steam = steam
	cloud.parent_disaster = parent_disaster
	cloud.view = _make_cloud_visual(arena, cloud)
	_clouds.append(cloud)
	if steam and arena._camera.is_position_in_frustum(center):
		arena._hud.flash_combo(Color("#f3fcff"), arena._time)
	_notice(arena, "蒸汽爆" if steam else "酸雨蚀火")
	return true


func _make_cloud_visual(arena: Node, cloud: Cloud) -> Node3D:
	cloud.ring = Ring.new()
	cloud.ring.configure(cloud.radius, Color("#e1ede9") if cloud.steam else Color("#c484de"))
	# Project the outline on the HUD while leaving the plume in the world.
	cloud.ring.layers = 0
	var holder := Node3D.new()
	holder.position = cloud.center
	arena.add_child(holder)
	holder.add_child(cloud.ring)
	var smoke := _visual(arena, SMOKE if cloud.steam else TOXIC, "smoke-bomb" if cloud.steam else "poison-cloud", cloud.center, 0.024)
	if cloud.steam:
		smoke.material_override = STEAM_PLUME
		smoke.seek(STEAM_EMISSION_OFFSET)
	else:
		smoke.modulate = Color(0.91, 0.42, 1.0, 0.88)
	smoke.reparent(holder, true)
	return holder


func _area_damage(arena: Node, center: Vector3, radius: float, damage: int, kind: StringName, source: StringName) -> void:
	var radius_squared := radius * radius
	if _plane(arena._player.position).distance_squared_to(center) <= radius_squared:
		arena._hit_player_with_disaster(damage, false, kind, source)
	for i in range(arena._enemies.size() - 1, -1, -1):
		if arena._run_finished:
			return
		var victim: Actor = arena._enemies[i]
		if _plane(victim.position).distance_squared_to(center) <= radius_squared:
			arena._damage_enemy(victim, damage, true, kind)


func _scatter_splinters(arena: Node, burst: Splinters) -> void:
	var first: Actor
	var second: Actor
	var nearest := INF
	var next_nearest := INF
	for enemy: Actor in arena._enemies:
		var distance := enemy.position.distance_squared_to(burst.center)
		if distance > 3.0 * 3.0 or distance >= next_nearest or enemy.combat_id() == burst.source or not arena._can_take_lightning(enemy):
			continue
		# Strict comparisons keep earlier spawns ahead when distances tie.
		if distance < nearest:
			second = first
			next_nearest = nearest
			first = enemy
			nearest = distance
		else:
			second = enemy
			next_nearest = distance
	var hits := PackedVector3Array()
	for target: Actor in [first, second]:
		if target == null:
			break
		hits.append(target.position)
		_visual(arena, SHATTER, "ice-shatter", target.position, 0.012)
		arena._damage_enemy(target, arena._lightning_after_resistance(target, 15), true, Storm.THUNDER)
		if arena._run_finished:
			return
	if not hits.is_empty():
		arena._hud.ice_resonance_arcs.emit_strike(burst.center, hits, arena._time)


func _contains(cloud: Cloud, at: Vector3) -> bool:
	return _plane(at).distance_squared_to(cloud.center) <= cloud.radius * cloud.radius


func _plane(at: Vector3) -> Vector3:
	return Vector3(at.x, 0, at.z)


func _notice(arena: Node, title: String) -> void:
	arena._journal.combo(title)
	arena._hud.show_notice("天象联动 · " + title, arena._time)


func _visual(arena: Node, sheet: Texture2D, name: String, at: Vector3, pixel: float) -> PixelFx:
	if not _metadata.has(name):
		_metadata[name] = arena._read_metadata(name)
	var view: PixelFx = arena._make_fx(sheet, _metadata[name], pixel, at + Vector3.UP * 0.04)
	view.global_basis = arena._camera.global_basis
	view.no_depth_test = true
	view.render_priority = 5
	return view
