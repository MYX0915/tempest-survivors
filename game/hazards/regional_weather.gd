extends RefCounted

const Painted = preload("res://game/painted_world.gd")

const Storm = preload("res://game/storm.gd")
const IceCollapse = preload("res://game/hazards/ice_collapse.gd")
const QUAKE_SHEET := preload("res://assets/fx/quake.png")
const FLAME_SHEET := preload("res://assets/fx/flame-pillar.png")
const MAGMA_WARNING := preload("res://game/hazards/magma_warning.gdshader")
const FISSURE_LEAD := 2.0
const FISSURE_Y := 0.044
const EVADE_LEAD := 0.75
const SNOW_HANDOFF_EPSILON := 0.0001

class Event:
	var kind: StringName
	var starts: float
	var ends: float
	var tick_at: float
	var width: float
	var depth: float
	var lines: Array[MeshInstance3D] = []
	var warning_vein: MeshInstance3D
	var live := false
	var spent_water_contacts := 0
	var sustained := false
	var cancelled := false

	func has_unspent_water_contacts() -> bool:
		return spent_water_contacts != (1 << lines.size()) - 1

var _events: Array[Event] = []
var _effect_metadata: Dictionary[String, Dictionary] = {}
var _next_cold_tick := INF
var _cold_damaging := false
var ice_collapse := IceCollapse.new()


func start(arena: Node, kind: StringName, origin: Vector3, sustained := false, radial := false) -> Event:
	if kind == Storm.QUAKE:
		arena._sound.cue(&"quake_warning")
	elif kind != Storm.BLIZZARD:
		arena._sound.cue(&"warning")
	elif not has_kind(Storm.BLIZZARD):
		arena._sound.cue(&"blizzard_warning")
	var event := Event.new()
	event.kind = kind
	event.sustained = sustained
	var lead := 3.0 if kind == Storm.BLIZZARD else FISSURE_LEAD
	var duration := 30.0 if kind == Storm.BLIZZARD else (8.0 if kind == Storm.MAGMA else 5.0)
	event.starts = arena._time + lead
	event.ends = INF if sustained else event.starts + duration * arena._hero.disaster_duration()
	event.tick_at = event.starts + 1.0
	if kind == Storm.QUAKE:
		arena._shake_until = maxf(arena._shake_until, arena._time + lead + 0.22)
	if kind != Storm.BLIZZARD:
		_line_markers(arena, event, origin, radial)
	_events.append(event)
	return event


func _line_markers(arena: Node, event: Event, at: Vector3, radial: bool) -> void:
	var size := fissure_size(event.kind)
	event.width = size.x
	event.depth = size.y
	var count := fissure_count(event.kind)
	for i in range(count):
		var angle := fissure_angle(i)
		var center := at + fissure_offset(i, count) + Vector3.UP * FISSURE_Y
		if radial:
			angle = 0.27 + TAU * i / count
			center = at + Vector3.UP * FISSURE_Y + Vector3.BACK.rotated(Vector3.UP, angle) * event.depth * 0.5
		var plane := PlaneMesh.new()
		plane.size = Vector2(event.width, event.depth)
		var line := MeshInstance3D.new()
		line.mesh = plane
		line.position = center
		line.rotation.y = angle
		line.layers = 0
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var paint := StandardMaterial3D.new()
		paint.albedo_color = Color(1, 0.38, 0.17, 0.54)
		if arena._art_preview != null:
			Painted.coat(paint, &"lava" if event.kind == Storm.MAGMA else &"masonry", Vector3(1.0, 3.0, 1.0))
		line.material_override = paint
		arena.add_child(line)
		event.lines.append(line)
		if event.kind == Storm.MAGMA:
			_add_warning_vein(event, line)


func _add_warning_vein(event: Event, line: MeshInstance3D) -> void:
	var glow := ShaderMaterial.new()
	glow.shader = MAGMA_WARNING
	glow.render_priority = 9
	event.warning_vein = MeshInstance3D.new()
	event.warning_vein.mesh = line.mesh
	event.warning_vein.material_override = glow
	event.warning_vein.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	line.add_child(event.warning_vein)


func clear_battle_effects() -> void:
	for event in _events:
		_clear_warning_vein(event)
		for line in event.lines:
			line.hide()
			line.queue_free()
	_events.clear()
	_next_cold_tick = INF
	_cold_damaging = false
	ice_collapse.reset()


func _clear_warning_vein(event: Event) -> void:
	if event.warning_vein == null:
		return
	event.warning_vein.hide()
	event.warning_vein.queue_free()
	event.warning_vein = null


func sync_fissure_presentation(now: float) -> void:
	for event in _events:
		if not event.live:
			_update_fissure_presentation(event, now)


func _update_fissure_presentation(event: Event, now: float) -> void:
	if event.lines.is_empty():
		return
	if event.cancelled or now >= event.ends:
		_clear_warning_vein(event)
	elif now >= event.starts:
		_clear_warning_vein(event)
		for line in event.lines:
			line.material_override.albedo_color = Color(0.97, 0.31, 0.12, 0.81) if event.kind == Storm.MAGMA else Color(0.78, 0.57, 0.37, 0.88)
	elif event.warning_vein != null:
		var buildup := 1.0 - clampf((event.starts - now) / FISSURE_LEAD, 0.0, 1.0)
		(event.warning_vein.material_override as ShaderMaterial).set_shader_parameter(&"buildup", buildup)


static func fissure_size(kind: StringName) -> Vector2:
	return Vector2(1.0, 9.0) if kind == Storm.MAGMA else Vector2(0.85, 6.8)


static func fissure_count(kind: StringName) -> int:
	return 1 if kind == Storm.MAGMA else 3


static func fissure_offset(index: int, count: int) -> Vector3:
	return Vector3((index - (count - 1) * 0.5) * 2.2, 0.0, 0.0)


static func fissure_angle(index: int) -> float:
	return 0.27 + index * 0.48


func has_ground_outlines() -> bool:
	for event in _events:
		if not event.lines.is_empty():
			return true
	return false


func collect_strip_outlines(now: float, pending: Array[MeshInstance3D], active: Array[MeshInstance3D]) -> void:
	for event in _events:
		if event.cancelled or now >= event.ends:
			continue
		if now >= event.starts:
			active.append_array(event.lines)
		else:
			pending.append_array(event.lines)


func advance(arena: Node) -> void:
	var snow_start := INF
	var snow_end := -INF
	var snow_removed := -INF
	var ongoing_snow_start := INF
	for i in range(_events.size() - 1, -1, -1):
		var event := _events[i]
		if event.cancelled:
			if event.live and event.kind == Storm.BLIZZARD:
				snow_removed = arena._time
			_clear_warning_vein(event)
			for line in event.lines:
				line.queue_free()
			_events.remove_at(i)
			continue
		var just_started: bool = not event.live and arena._time >= event.starts
		if not event.live:
			_update_fissure_presentation(event, arena._time)
		if just_started:
			event.live = true
			_eruption_effects(arena, event)
			if event.kind == Storm.QUAKE:
				arena._sound.cue(&"quake")
				_damage(arena, event, true)
				if arena._run_finished:
					return
		var damage_due: bool = event.tick_at <= minf(arena._time, event.ends)
		if just_started and event.has_unspent_water_contacts():
			_react_to_water(arena, event, event.starts)
		# The final scheduled tick can be resolved on the first frame past expiry.
		if damage_due and event.has_unspent_water_contacts():
			_react_to_water(arena, event, event.tick_at)
		if event.kind == Storm.BLIZZARD and event.live:
			snow_start = minf(snow_start, event.starts)
			snow_end = maxf(snow_end, event.ends)
			if arena._time < event.ends:
				ongoing_snow_start = minf(ongoing_snow_start, event.starts)
		elif damage_due:
			event.tick_at += 1.0
			_damage(arena, event, false)
			if arena._run_finished:
				return
		if arena._time >= event.ends:
			if event.kind == Storm.BLIZZARD:
				snow_removed = maxf(snow_removed, event.ends)
			for line in event.lines:
				line.queue_free()
			_events.remove_at(i)
	var snow_continues := ongoing_snow_start < INF
	# Two disjoint storms can be sampled in the same physics step.
	if snow_continues and snow_removed > -INF and snow_removed + SNOW_HANDOFF_EPSILON < ongoing_snow_start:
		_advance_cold(arena, snow_start, snow_removed, snow_removed, false)
		if arena._run_finished:
			return
		ice_collapse.end_snow(arena, snow_removed)
		if arena._run_finished:
			return
		snow_start = ongoing_snow_start
		snow_removed = -INF
	_advance_cold(arena, snow_start, snow_end, snow_removed, snow_continues)
	if arena._run_finished:
		return
	if snow_continues:
		ice_collapse.advance(arena, snow_start)
	else:
		ice_collapse.end_snow(arena, snow_removed)


func _advance_cold(arena: Node, starts: float, ends: float, removed: float, continues: bool) -> void:
	if starts < INF:
		if _next_cold_tick == INF:
			_next_cold_tick = starts + 11.0
		if _next_cold_tick <= minf(arena._time, ends) + 0.0001:
			_next_cold_tick += maxf(1.0, floorf(arena._time - _next_cold_tick) + 1.0)
			_cold_damaging = true
			_damage_blizzard(arena)
			if arena._run_finished:
				return
	if not continues:
		_next_cold_tick = INF
		_cold_damaging = false
		if removed > -INF:
			arena._combos.snow_ended_at = removed


func cold_damage_left(now: float) -> float:
	return 0.0 if _cold_damaging else maxf(0.0, _next_cold_tick - now)


func _react_to_water(arena: Node, event: Event, sample_at: float) -> void:
	var crossings := _fissure_water_contacts(arena, event, sample_at)
	if crossings.is_empty():
		return
	# A wet strip spends its one attempt even if the natural combo roll fails.
	for index in crossings:
		event.spent_water_contacts |= 1 << index
	if event.kind == Storm.QUAKE:
		var centers: Array[Vector3] = []
		centers.assign(crossings.values())
		arena._combos.quake_water(arena, centers)
	else:
		arena._combos.steam_at_contact(arena, crossings[0], event.kind)


func _fissure_water_contacts(arena: Node, event: Event, sample_at := INF) -> Dictionary[int, Vector3]:
	var crossings: Dictionary[int, Vector3] = {}
	if not event.has_unspent_water_contacts():
		return crossings
	var pools: Array[Vector3] = arena._terrain.water_regions(sample_at)
	if event.kind == Storm.MAGMA and _append_rain_pools(arena, pools, sample_at):
		crossings[0] = event.lines[0].global_position.slide(Vector3.UP)
		return crossings
	arena._elemental.append_spell_water_regions(pools, arena._time, sample_at)
	var rects: Array[Rect2] = []
	var channel: Rect2 = arena._terrain.channel_water_rect(sample_at)
	if channel.has_area():
		rects.append(channel)
	arena._volumes.append_flood_water_rects(rects, arena._time, sample_at)
	var half := Vector2(event.width, event.depth) * 0.5
	var reach := Vector2.ONE * half.length()
	var seen: Dictionary[Vector2i, bool] = {}
	for index in range(event.lines.size()):
		if (event.spent_water_contacts & (1 << index)) == 0:
			var at := event.lines[index].global_position
			arena._terrain.append_unloaded_water(pools, Rect2(Vector2(at.x, at.z) - reach, reach * 2.0), seen, sample_at)
	var corners := [Vector2(-half.x, -half.y), Vector2(half.x, -half.y), half, Vector2(-half.x, half.y)]
	for index in range(event.lines.size()):
		if (event.spent_water_contacts & (1 << index)) != 0:
			continue
		var line := event.lines[index]
		var best := Vector3.INF
		for pool in pools:
			var local := line.to_local(Vector3(pool.x, 0, pool.y))
			var contact := Vector2(local.x, local.z).clamp(-half, half)
			if contact.distance_squared_to(Vector2(local.x, local.z)) <= pool.z * pool.z:
				best = _nearer_contact(best, line.to_global(Vector3(contact.x, 0, contact.y)), line.global_position)
		if not rects.is_empty():
			var strip := PackedVector2Array()
			for corner: Vector2 in corners:
				var world := line.to_global(Vector3(corner.x, 0, corner.y))
				strip.append(Vector2(world.x, world.z))
			for rect in rects:
				best = _rect_contact(best, rect, strip, line.global_position)
		if best.is_finite():
			crossings[index] = best.slide(Vector3.UP)
	return crossings


func _append_rain_pools(arena: Node, pools: Array[Vector3], sample_at: float) -> bool:
	var timestamp: float = arena._time if sample_at == INF else sample_at
	if arena._ambient_weather.raining_at(arena.biome, timestamp):
		return true
	for rain in arena._rains:
		if not rain.active_at(timestamp):
			continue
		if rain.radius < 0.0:
			return true
		var center: Vector3 = rain.global_position
		pools.append(Vector3(center.x, center.z, rain.radius))
	return false


func _rect_contact(best: Vector3, rect: Rect2, strip: PackedVector2Array, center: Vector3) -> Vector3:
	var polygon := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	var overlaps := Geometry2D.intersect_polygons(strip, polygon)
	for overlap in overlaps:
		var middle := Vector2.ZERO
		for point in overlap:
			middle += point
		middle /= overlap.size()
		best = _nearer_contact(best, Vector3(middle.x, center.y, middle.y), center)
	if overlaps.is_empty():
		# Polygon intersection discards shared edges and corner-only contact.
		var reference := Vector2(center.x, center.z)
		for i in range(strip.size()):
			var contact := _edge_water_contact(strip[i], strip[(i + 1) % strip.size()], rect, reference)
			if contact.is_finite():
				best = _nearer_contact(best, Vector3(contact.x, center.y, contact.y), center)
	return best


func _edge_water_contact(a: Vector2, b: Vector2, rect: Rect2, reference: Vector2) -> Vector2:
	var span := b - a
	var entry := 0.0
	var exit := 1.0
	var bounds := rect.grow(0.00001)
	for axis in range(2):
		if is_zero_approx(span[axis]):
			if a[axis] < bounds.position[axis] or a[axis] > bounds.end[axis]:
				return Vector2.INF
			continue
		var near := (bounds.position[axis] - a[axis]) / span[axis]
		var far := (bounds.end[axis] - a[axis]) / span[axis]
		entry = maxf(entry, minf(near, far))
		exit = minf(exit, maxf(near, far))
		if entry > exit:
			return Vector2.INF
	var closest := clampf((reference - a).dot(span) / span.length_squared(), entry, exit)
	return (a + span * closest).clamp(rect.position, rect.end)


func _nearer_contact(current: Vector3, candidate: Vector3, center: Vector3) -> Vector3:
	return candidate if not current.is_finite() or candidate.distance_squared_to(center) < current.distance_squared_to(center) else current


func _eruption_effects(arena: Node, event: Event) -> void:
	if event.kind == Storm.BLIZZARD:
		return
	var magma := event.kind == Storm.MAGMA
	var name := "flame-pillar" if magma else "quake"
	var sheet := FLAME_SHEET if magma else QUAKE_SHEET
	if not _effect_metadata.has(name):
		_effect_metadata[name] = arena._read_metadata(name)
	for line in event.lines:
		var fx: Sprite3D = arena._make_fx(sheet, _effect_metadata[name], 0.022, line.position)
		fx.no_depth_test = true
		fx.render_priority = 5
		fx.global_basis = arena._camera.global_basis
		if not magma:
			_crack_debris(arena, line, event.depth)


func _crack_debris(arena: Node, line: Node3D, depth: float) -> void:
	for index in range(12):
		var along := depth * (float(index) / 11.0 - 0.5) * 0.92
		var sideways := -1.0 if index % 2 == 0 else 1.0
		var at := line.to_global(Vector3(0.10 * sideways, 0.12, along))
		var velocity := line.global_basis.x * sideways * (0.9 + 0.25 * (index % 3))
		velocity.y = 1.25 + 0.19 * (index % 4)
		var tint := Color("#b99672") if index % 3 != 0 else Color("#d1b598")
		arena._particles.debris(at, velocity, tint, 0.43)


func active_kind() -> StringName:
	for event in _events:
		if not event.cancelled:
			return event.kind
	return &""


func has_kind(kind: StringName, now := -INF) -> bool:
	for event in _events:
		if event.kind == kind and not event.cancelled and now < event.ends:
			return true
	return false


func live_fissure(kind: StringName) -> bool:
	for event in _events:
		if event.kind == kind and event.live and not event.cancelled:
			return true
	return false


func fissure_escape(point: Vector3, time: float, immunity: StringName, fallback_side: float) -> Vector3:
	for event in _events:
		if event.kind == immunity or event.cancelled or time >= event.ends or time < event.starts - EVADE_LEAD:
			continue
		for line in event.lines:
			var local := line.to_local(point)
			if _inside_line(event, local):
				var side := fallback_side if is_zero_approx(local.x) else signf(local.x)
				return line.global_basis.x.normalized() * side
	return Vector3.ZERO


func contains_live(kind: StringName, point: Vector3) -> bool:
	for event in _events:
		if event.kind == kind and event.live and _inside(event, point):
			return true
	return false


func magma_active_at(point: Vector3, now: float) -> bool:
	# Shelter placement and upgrade-pause exposure can precede hazard updates.
	for event in _events:
		if event.kind == Storm.MAGMA and not event.cancelled and now >= event.starts and now < event.ends and _inside(event, point):
			return true
	return false


func blizzard_live(now: float, sustained_only := false) -> bool:
	# Movement and attacks read the timeline before advance() settles cold damage.
	for event in _events:
		if event.kind == Storm.BLIZZARD and not event.cancelled and now >= event.starts and now < event.ends:
			if sustained_only and not event.sustained:
				continue
			return true
	return false


func blizzard_duration_between(from: float, to: float) -> float:
	if _events.is_empty() or to <= from:
		return 0.0
	var spans: Array[Event] = []
	for event in _events:
		if event.kind != Storm.BLIZZARD or event.cancelled or event.starts >= to or event.ends <= from:
			continue
		if event.starts <= from and event.ends >= to:
			return to - from
		spans.append(event)
	if spans.size() > 1:
		spans.sort_custom(func(a: Event, b: Event) -> bool: return a.starts < b.starts)
	var seconds := 0.0
	var covered_until := from
	for event in spans:
		var start := maxf(event.starts, covered_until)
		var end := minf(event.ends, to)
		if end > start:
			seconds += end - start
			covered_until = end
	return seconds


func blizzard_warning_left(now: float) -> float:
	return warning_left(Storm.BLIZZARD, now)


func ice_warning_left(now: float) -> float:
	var left := ice_collapse.warning_left(now)
	if left <= 0.0:
		return 0.0
	# The HUD can refresh before deferred weather upkeep on the upgrade frame.
	var ongoing_start := INF
	var removed_at := -INF
	for event in _events:
		if event.kind != Storm.BLIZZARD or event.starts > now:
			continue
		if event.cancelled:
			if event.live:
				removed_at = now
		elif now < event.ends:
			ongoing_start = minf(ongoing_start, event.starts)
		else:
			removed_at = maxf(removed_at, event.ends)
	if ongoing_start == INF or (removed_at > -INF and removed_at + SNOW_HANDOFF_EPSILON < ongoing_start):
		return 0.0
	return left


func warning_left(kind: StringName, now: float) -> float:
	var next := INF
	for event in _events:
		if event.kind == kind and not event.cancelled and now < event.starts and now < event.ends:
			next = minf(next, event.starts)
	return 0.0 if next == INF else next - now


func _damage(arena: Node, event: Event, eruption: bool) -> void:
	var player: Node3D = arena._player
	var magma := event.kind == Storm.MAGMA
	if _inside(event, player.position) and (not magma or arena._is_grounded(player)):
		if eruption:
			if not arena._terrain.sheltered(player.position, arena._time):
				player.stun_time = maxf(player.stun_time, 1.0)
				player.lift_time = 1.0
				arena._journal.contact(Storm.QUAKE)
		else:
			arena._hit_player_with_disaster(12 if magma else 15, magma, event.kind)
	for i in range(arena._enemies.size() - 1, -1, -1):
		if arena._run_finished:
			return
		var enemy: Node3D = arena._enemies[i]
		var exposed: bool = arena._is_grounded(enemy) if magma else not arena._is_airborne(enemy)
		if exposed and _inside(event, enemy.position):
			var amount := 25 if magma else 15
			if eruption and not arena._is_boss(enemy) and enemy.elite == &"":
				amount = enemy.hp
			arena._damage_enemy(enemy, amount, true, event.kind, &"", 0, magma)


func _damage_blizzard(arena: Node) -> void:
	if not arena._terrain.warm(arena._time):
		arena._hit_player_with_disaster(roundi(arena._player.max_hp * 0.05), false, Storm.BLIZZARD)
	for i in range(arena._enemies.size() - 1, -1, -1):
		if arena._run_finished:
			return
		var enemy: Node3D = arena._enemies[i]
		arena._damage_enemy(enemy, maxi(1, roundi(enemy.max_hp * 0.05)), true, Storm.BLIZZARD)


func _inside(event: Event, point: Vector3) -> bool:
	for line in event.lines:
		if _inside_line(event, line.to_local(point)):
			return true
	return false


func _inside_line(event: Event, point: Vector3) -> bool:
	return absf(point.x) <= event.width * 0.5 and absf(point.z) <= event.depth * 0.5
