extends RefCounted

const ActorRef = preload("res://game/actor_ref.gd")
const Painted = preload("res://game/painted_world.gd")
const Actor = preload("res://game/actor.gd")
const Storm = preload("res://game/storm.gd")
const AcidRain = preload("res://game/hazards/acid_rain.gd")
const RunBuild = preload("res://game/run_build.gd")
const Biomes = preload("res://game/biomes.gd")
const Ring = preload("res://game/hazards/danger_ring.gd")
const Ruins = preload("res://game/ruins.gd")
const PixelFx = preload("res://game/fx.gd")
const TORNADO_ATLAS := preload("res://assets/fx/tornado.png")
const FIRE_ATLAS := preload("res://assets/fx/fire-tornado.png")
const TRAIL_FLAME := preload("res://assets/fx/campfire.png")
const RADIUS := 3.0
const MASTERY_RADIUS := 3.65
const RECAPTURE_DELAY := 1.25
const PULL_CLOCK_EPSILON := 0.0001
const SCORCH_CLOCK_EPSILON := 0.0001
const MAP_EDGE := 15.5
const FLOOD_FRONT_Y := 0.074
const MAX_FLOOD := 31.0 / 3.0
const FLOOD_LEAD := 3.0
const FLOOD_FRONT := Color(0.46, 0.83, 0.93, 0.91)
const FLOOD_HIT_INTERVAL := 1.0
const FLOOD_PLAYER_DAMAGE := 4
const FLOOD_ENEMY_DAMAGE := 8

class Link:
	var actor: ActorRef
	var release_at: float

class Twister:
	var at: Vector3
	var angle: float
	var turn: float
	var starts: float
	var ends: float
	var tick_at: float
	var ring: Ring
	var fx: Sprite3D
	var links: Dictionary[int, Link] = {}
	var extra_link := 0
	var fire := false
	var was_lava := false
	var next_trail := 0.0
	var next_debris := 0.0
	var next_warning_dust := 0.0

class PendingThrow:
	var actor: ActorRef
	var twister: Twister

class Inundation:
	var origin: Vector3
	var starts: float
	var ends: float
	var side: float
	var width := 0.0
	var surface: MeshInstance3D
	var front: MeshInstance3D

class Scorch:
	var center: Vector3
	var starts: float
	var until: float
	var ring: Ring
	var flame: PixelFx

var _twisters: Array[Twister] = []
var _pending_throws: Dictionary[int, PendingThrow] = {}
var _thrown: Dictionary[int, ActorRef] = {}
var _same_step_releases: Dictionary[int, bool] = {}
var _floods: Array[Inundation] = []
var _retired_floods: Array[Inundation] = []
var _flood_retired_at := -INF
var _scorches: Array[Scorch] = []
var _due_retired_scorches: Array[Vector3] = []
var _metadata: Dictionary[String, Dictionary] = {}
var _scorch_tick := 0.0
var _throws_active_until := -INF
var _next_flood_player_hit := INF
var _flood_fronts_at := -INF
var _flood_sample := 0


func start(arena: Node, kind: StringName, at: Vector3, flood_side := 0.0) -> void:
	if kind == Storm.TORNADO:
		_warn_twister(arena, at)
	elif kind == Storm.FLOOD:
		_warn_flood(arena, at, flood_side)


func has(kind: StringName, now := -INF) -> bool:
	if kind != Storm.TORNADO and kind != Storm.FLOOD:
		return false
	var events: Array = _twisters if kind == Storm.TORNADO else _floods
	if now == -INF:
		return not events.is_empty()
	for event in events:
		if now < event.ends:
			return true
	return false


func warning_left(kind: StringName, now: float) -> float:
	var next := INF
	var events: Array = _twisters if kind == Storm.TORNADO else _floods
	for event in events:
		if event.starts > now:
			next = minf(next, event.starts - now)
	return 0.0 if next == INF else next


func has_ground_outlines() -> bool:
	return not (_twisters.is_empty() and _scorches.is_empty() and _floods.is_empty())


func collect_outlines(now: float, pending: Array[MeshInstance3D], active: Array[MeshInstance3D], fronts: Array[MeshInstance3D]) -> void:
	for event in _twisters:
		if now < event.starts:
			pending.append(event.ring)
		elif now < event.ends:
			active.append(event.ring)
	for spot in _scorches:
		if now < spot.until:
			active.append(spot.ring)
	for event in _floods:
		if now < event.ends:
			fronts.append(event.front)


func flood_live(now: float) -> bool:
	for event in _floods:
		if now >= event.starts and now < event.ends:
			return true
	return false


func flood_survival(now: float, alive_since: float) -> float:
	var longest := 0.0
	for event in _floods:
		longest = maxf(longest, minf(now, event.ends) - maxf(alive_since, event.starts))
	return longest


func tornado_damage_live(arena: Node) -> bool:
	var now: float = arena._time
	if not _due_retired_scorches.is_empty():
		return true
	for event in _twisters:
		if now >= event.starts and now < event.ends:
			return true
	for spot in _scorches:
		if now < spot.until:
			return true
	if now >= _throws_active_until:
		return false
	# An earlier collision or death can clear the real throw before its limit.
	if arena._player.hp > 0 and now < arena._player.wind_throw_until:
		return true
	for actor in arena._enemies:
		if actor.hp > 0 and now < actor.wind_throw_until:
			return true
	return false


func fire_glow_at(point: Vector3, now: float) -> float:
	var glow := 0.0
	for event in _twisters:
		if event.fire and now >= event.starts and now < event.ends:
			glow = maxf(glow, 1.0 - smoothstep(9.0, 100.0, point.distance_squared_to(event.at)))
	return glow


func flooded(at: Vector3) -> bool:
	for event in _floods:
		if _underwater(event, at, event.width):
			return true
	return false


func flooded_at(at: Vector3, sample_at: float, now: float) -> bool:
	for event in _floods:
		if _flood_covers_at(event, at, sample_at):
			return true
	if _flood_retired_at == now and sample_at < now:
		for event in _retired_floods:
			if _flood_covers_at(event, at, sample_at):
				return true
	return false


func _flood_covers_at(event: Inundation, at: Vector3, sample_at: float) -> bool:
	return event.starts < sample_at and sample_at < event.ends and _flood_arrival_at(event, at) <= sample_at


func append_flood_water_rects(rects: Array[Rect2], now := INF, sample_at := INF) -> void:
	for event in _floods:
		_append_flood_rect(rects, event, event.width if sample_at == INF else _flood_width_at(event, sample_at))
	if _flood_retired_at == now and sample_at < now:
		for event in _retired_floods:
			_append_flood_rect(rects, event, _flood_width_at(event, sample_at))


func _append_flood_rect(rects: Array[Rect2], event: Inundation, width: float) -> void:
	if width > 0.0:
		var edge := event.origin.x + event.side * MAP_EDGE
		var inner := edge - event.side * width
		rects.append(Rect2(minf(edge, inner), event.origin.z - MAP_EDGE, width, MAP_EDGE * 2.0))


func sync_flood_fronts(now: float) -> void:
	if _floods.is_empty() or _flood_fronts_at == now:
		return
	_flood_fronts_at = now
	for event in _floods:
		_sync_flood_front(event, now)


func holds(actor: Actor, now := -INF) -> bool:
	if _twisters.is_empty():
		return false
	var id := actor.combat_id()
	for event in _twisters:
		var link := event.links.get(id) as Link
		if link != null and now < minf(event.ends, link.release_at):
			return true
	return false


func escape(arena: Node) -> bool:
	var actor: Actor = arena._player
	if not holds(actor, arena._time):
		return false
	var id := actor.combat_id()
	for event in _twisters:
		event.links.erase(id)
	actor.spell_push = Vector3.ZERO
	actor.wind_immune_until = arena._time + RECAPTURE_DELAY
	# The escape damage can reflect and settle the run immediately.
	arena._journal.add("total.escapes")
	arena._hit_player_with_disaster(5, false, Storm.TORNADO, &"tornado_escape")
	return true


func retire_expired_visuals(arena: Node) -> void:
	# The upgrade can defer release and damage, but expired effects must not freeze on screen.
	var now: float = arena._time
	for event in _twisters:
		if now >= event.ends:
			event.ring.hide()
			if is_instance_valid(event.fx):
				event.fx.hide()
	for i in range(_scorches.size() - 1, -1, -1):
		var spot := _scorches[i]
		if now >= spot.until:
			_queue_final_scorch_pulse(spot, now)
			_retire_scorch(arena, spot)
			_scorches.remove_at(i)


func clear_player_wind(player: Actor, now: float) -> void:
	var id := player.combat_id()
	var had_wind := _pending_throws.erase(id) or player.wind_throw_until > now
	for event in _twisters:
		if event.links.erase(id):
			had_wind = true
	player.wind_throw_until = 0.0
	player.wind_wall_hit = false
	_thrown.erase(id)
	if had_wind:
		player.wind_immune_until = maxf(now + RECAPTURE_DELAY, player.wind_immune_until)


func expire_throws(now: float) -> void:
	if _thrown.is_empty():
		return
	for id in _thrown.keys():
		var actor := _thrown[id].get_ref()
		if actor != null:
			if now < actor.wind_throw_until:
				continue
			actor.wind_throw_until = 0.0
			actor.wind_wall_hit = false
		_thrown.erase(id)


func advance(arena: Node, delta: float) -> void:
	var step_started_at: float = arena._time - delta
	sync_flood_fronts(arena._time)
	if arena._time < _throws_active_until and not _thrown.is_empty():
		_check_throws(arena)
		if arena._run_finished:
			return
	_mark_same_step_releases(arena, delta)
	for i in range(_twisters.size() - 1, -1, -1):
		var event := _twisters[i]
		if arena._time >= event.ends:
			_finish_twister_pull(arena, event, step_started_at)
			if arena._run_finished:
				return
			for id: int in event.links:
				_queue_throw(id, event.links[id], event)
			event.ring.queue_free()
			if is_instance_valid(event.fx):
				event.fx.queue_free()
			_twisters.remove_at(i)
		elif arena._time >= event.starts:
			_tick_twister(arena, event, delta)
			if arena._run_finished:
				return
		elif arena._time >= event.next_warning_dust:
			_spin_warning_dust(arena, event)
			event.next_warning_dust = arena._time + 0.11
	if not _pending_throws.is_empty():
		_resolve_throws(arena)
	_same_step_releases.clear()
	_flood_sample += 1
	if _flood_retired_at != arena._time:
		_retired_floods.clear()
		_flood_retired_at = arena._time
	var water_live := false
	for i in range(_floods.size() - 1, -1, -1):
		var event := _floods[i]
		if arena._time >= event.ends:
			_retired_floods.append(event)
			event.surface.queue_free()
			event.front.queue_free()
			_floods.remove_at(i)
		elif event.width > 0.0:
			water_live = true
	if water_live or not _retired_floods.is_empty():
		_tick_flood_enemies(arena, step_started_at)
		if arena._run_finished:
			return
	_tick_flood_player(arena, step_started_at)
	if arena._run_finished:
		return
	_tick_scorches(arena)


func _warn_twister(arena: Node, point: Vector3) -> void:
	arena._sound.cue(&"tornado_warning")
	var event := Twister.new()
	event.at = point.slide(Vector3.UP)
	event.angle = arena._rng.randf() * TAU
	event.turn = arena._rng.randf_range(-0.52, 0.52)
	event.starts = arena._time + 2.0
	event.ends = event.starts + 15.0 * arena._hero.disaster_duration()
	event.tick_at = event.starts + 1.0
	event.ring = _ring(arena, event.at, RADIUS, Color("#d7c295"))
	_twisters.append(event)


func _spin_warning_dust(arena: Node, event: Twister) -> void:
	var phase := event.angle + float(arena._time) * 3.1
	for index in range(6):
		var angle := phase + TAU * index / 6.0
		var radial := Vector3(cos(angle), 0.0, sin(angle))
		var at := event.at + radial * (1.55 + 0.14 * (index % 3)) + Vector3.UP * 0.16
		var velocity := Vector3.UP.cross(radial) * 2.7 + Vector3.UP * 0.12
		arena._particles.debris(at, velocity, Color("#d9c59d"), 0.17)


func _tick_twister(arena: Node, event: Twister, delta: float) -> void:
	event.angle = _twister_next_angle(event, arena._time, delta)
	event.at = _twister_next_center(event, event.angle, delta)
	event.ring.position = event.at + Vector3.UP * 0.036
	var on_lava: bool = arena._terrain.lava_at(event.at, true) or arena._regional_weather.contains_live(Storm.MAGMA, event.at)
	if on_lava and not event.was_lava and not event.fire and arena._build.combo_allowed(RunBuild.FIRE_TWISTER, arena._rng):
		event.fire = true
		event.next_trail = arena._time
		if is_instance_valid(event.fx):
			event.fx.queue_free()
			event.fx = null
		event.ring.set_tint(Color("#ff9a4d"))
		arena._journal.combo("真空火龙卷")
		arena._hud.show_notice("天象联动 · 真空火龙卷", arena._time)
	event.was_lava = on_lava
	if not is_instance_valid(event.fx):
		if not event.fire:
			event.ring.set_tint(Color("#ac946e"))
		event.fx = _twister_fx(arena, event)
	event.fx.position = event.at
	if arena._time >= event.next_debris:
		_pull_debris(arena, event)
		event.next_debris = arena._time + 0.10
	if event.fire and arena._time >= event.next_trail and not arena._in_active_acid(event.at):
		_leave_scorch(arena, event.at)
		event.next_trail = arena._time + 0.55
	var hit: bool = arena._time + PULL_CLOCK_EPSILON >= event.tick_at
	var hit_at := event.tick_at if hit and event.tick_at + PULL_CLOCK_EPSILON >= arena._time - delta else INF
	if hit:
		event.tick_at += 1.0
	_apply_twister(arena, event, arena._player, hit, hit_at)
	if arena._run_finished:
		return
	for i in range(arena._enemies.size() - 1, -1, -1):
		_apply_twister(arena, event, arena._enemies[i], hit, hit_at)
		if arena._run_finished:
			return


func _twister_next_angle(event: Twister, now: float, delta: float) -> float:
	return event.angle + (event.turn + sin(now * 0.66) * 0.22) * delta


func _twister_next_center(event: Twister, angle: float, delta: float) -> Vector3:
	return event.at + Vector3(cos(angle), 0, sin(angle)) * (1.55 * delta)


func _mark_same_step_releases(arena: Node, delta: float) -> void:
	_same_step_releases.clear()
	if _twisters.size() < 2:
		return
	# Determine natural releases before any overlapping vortex can acquire a new link.
	# Use the actual centers for this step, not the positions left by the last one.
	var now: float = arena._time
	var mastered: bool = arena._hero.meta.mastered(Storm.TORNADO)
	for event in _twisters:
		if event.links.is_empty() or now < event.starts:
			continue
		var ending := now >= event.ends
		var center := event.at if ending else _twister_next_center(event, _twister_next_angle(event, now, delta), delta)
		for id: int in event.links:
			var link := event.links[id]
			var actor := link.actor.get_ref()
			if actor == null:
				continue
			var radius := MASTERY_RADIUS if mastered and id == event.extra_link and actor != arena._player else RADIUS
			if ending or now >= link.release_at or actor.position.distance_squared_to(center) > radius * radius:
				_same_step_releases[id] = true


func _pull_debris(arena: Node, event: Twister) -> void:
	var phase := event.angle + float(arena._time) * 4.0
	var tint := Color("#ffb46b") if event.fire else Color("#cbbb94")
	for index in range(5):
		var angle := phase + TAU * index / 5.0
		var radial := Vector3(cos(angle), 0.0, sin(angle))
		var at := event.at + radial * (2.1 + 0.12 * index) + Vector3.UP * 0.16
		var velocity := -radial * 4.4 + radial.cross(Vector3.UP) * 1.7 + Vector3.UP * 1.55
		arena._particles.debris(at, velocity, tint, 0.35)


func _apply_twister(arena: Node, event: Twister, actor: Actor, hit: bool, hit_at := INF) -> void:
	var distance := actor.position.distance_squared_to(event.at)
	var far := distance > MASTERY_RADIUS * MASTERY_RADIUS
	# An actor outside even the mastery ring only matters if it must be released.
	if far and event.links.is_empty():
		return
	var id := actor.combat_id()
	var has_link := event.links.has(id)
	if far and not has_link:
		return
	if actor.hp <= 0 or actor.immunity == Storm.TORNADO or not arena._accepts_spell_status(actor):
		if event.links.erase(id):
			actor.spell_push = Vector3.ZERO
		return
	if actor == arena._player and arena._terrain.sheltered(actor.position, arena._time):
		if event.links.erase(id):
			actor.spell_push = Vector3.ZERO
		return
	var within := distance <= RADIUS * RADIUS
	var extra_range: bool = not within and not far and actor != arena._player and arena._hero.meta.mastered(Storm.TORNADO)
	var extra := extra_range and (not event.links.has(event.extra_link) or id == event.extra_link)
	if not has_link:
		if (not within and not extra) or arena._time < actor.wind_immune_until or _same_step_releases.has(id):
			return
		if not within:
			event.extra_link = id
		var entry := Link.new()
		entry.actor = ActorRef.new(actor)
		entry.release_at = arena._time + (2.0 if actor == arena._player else 2.6)
		event.links[id] = entry
	var link := event.links[id]
	var in_capture := within or (extra_range and id == event.extra_link)
	if arena._time >= link.release_at or not in_capture:
		if in_capture and hit_at < link.release_at - PULL_CLOCK_EPSILON:
			_damage_twister_actor(arena, event, actor)
			if arena._run_finished:
				return
		_queue_throw(id, link, event)
		event.links.erase(id)
		return
	var pull := actor.position.direction_to(event.at)
	var spin := pull.rotated(Vector3.UP, 0.65) if not pull.is_zero_approx() else Vector3.RIGHT
	actor.spell_push = spin * 6.2
	if hit:
		_damage_twister_actor(arena, event, actor)
	elif actor == arena._player:
		arena._journal.contact(Storm.TORNADO)


func _finish_twister_pull(arena: Node, event: Twister, step_started_at: float) -> void:
	if event.links.is_empty() or event.tick_at < step_started_at - PULL_CLOCK_EPSILON or event.tick_at >= event.ends - PULL_CLOCK_EPSILON:
		return
	# The vortex is retiring: sample the due pulse without starting a new capture or effect.
	var travel := maxf(0.0, event.tick_at - step_started_at)
	var center := _twister_next_center(event, _twister_next_angle(event, event.tick_at, travel), travel)
	_damage_ending_capture(arena, event, arena._player, center, false)
	var mastered: bool = arena._hero.meta.mastered(Storm.TORNADO)
	for i in range(arena._enemies.size() - 1, -1, -1):
		if arena._run_finished:
			return
		if i < arena._enemies.size():
			_damage_ending_capture(arena, event, arena._enemies[i], center, mastered)


func _damage_ending_capture(arena: Node, event: Twister, actor: Actor, center: Vector3, mastered: bool) -> void:
	var id := actor.combat_id()
	var link := event.links.get(id) as Link
	if link == null or event.tick_at >= link.release_at - PULL_CLOCK_EPSILON or link.actor.get_ref() != actor:
		return
	if actor.immunity == Storm.TORNADO or not arena._accepts_spell_status(actor):
		return
	var radius := MASTERY_RADIUS if mastered and id == event.extra_link else RADIUS
	if actor.position.distance_squared_to(center) <= radius * radius:
		_damage_twister_actor(arena, event, actor)


func _damage_twister_actor(arena: Node, event: Twister, actor: Actor) -> void:
	var amount := 25 if event.fire else 20
	if actor == arena._player:
		var source := &"fire_tornado_pull" if event.fire else &"tornado_pull"
		arena._hit_player_with_disaster(amount, false, Storm.TORNADO, source)
	else:
		arena._damage_enemy(actor, amount, true, Storm.TORNADO, &"", 0, event.fire)


func _queue_throw(id: int, link: Link, event: Twister) -> void:
	var pending := _pending_throws.get(id) as PendingThrow
	if pending == null:
		pending = PendingThrow.new()
		pending.actor = link.actor
		_pending_throws[id] = pending
	pending.twister = event


func _resolve_throws(arena: Node) -> void:
	# A release is only a throw if no other vortex still holds this actor after the weather step.
	for pending: PendingThrow in _pending_throws.values():
		var actor := pending.actor.get_ref()
		if actor == null or not arena._accepts_spell_status(actor):
			continue
		if actor == arena._player and arena._terrain.sheltered(actor.position, arena._time):
			actor.spell_push = Vector3.ZERO
			continue
		# Briefly block new captures without cancelling any holds that survived this step.
		actor.wind_immune_until = arena._time + RECAPTURE_DELAY
		if holds(actor):
			continue
		_throw(arena, pending.twister, actor)
	_pending_throws.clear()


func _throw(arena: Node, event: Twister, actor: Actor) -> void:
	var axis := event.at.direction_to(actor.position)
	if axis.is_zero_approx():
		axis = Vector3(cos(event.angle), 0, sin(event.angle))
	actor.spell_push = axis * 11.0
	actor.wind_throw_until = arena._time + 0.55
	actor.wind_wall_hit = false
	_thrown[actor.combat_id()] = ActorRef.new(actor)
	_throws_active_until = maxf(_throws_active_until, actor.wind_throw_until)


func _check_throws(arena: Node) -> void:
	_check_collision(arena, arena._player)
	for i in range(arena._enemies.size() - 1, -1, -1):
		if arena._run_finished:
			return
		if i < arena._enemies.size():
			_check_collision(arena, arena._enemies[i])


func _check_collision(arena: Node, actor: Actor) -> void:
	if actor.wind_throw_until <= arena._time or actor.hp <= 0:
		return
	var wall_hit := actor.wind_wall_hit
	var victim: Actor
	if not wall_hit:
		if actor != arena._player and _near_contact(arena, actor, arena._player):
			victim = arena._player
		else:
			for other: Actor in arena._enemies:
				if other != actor and _near_contact(arena, actor, other):
					victim = other
					break
	if not wall_hit and victim == null:
		return
	actor.wind_throw_until = 0.0
	actor.wind_wall_hit = false
	_thrown.erase(actor.combat_id())
	actor.spell_push *= 0.24
	_impact_damage(arena, actor)
	if not arena._run_finished and is_instance_valid(victim) and victim.hp > 0:
		_impact_damage(arena, victim)


func _near_contact(arena: Node, a: Actor, b: Actor) -> bool:
	return b.hp > 0 and a.position.distance_squared_to(b.position) < 0.69 * 0.69 and not arena._wall_between(a.position, b.position)


func _impact_damage(arena: Node, actor: Actor) -> void:
	if actor == arena._player:
		arena._hit_player_with_disaster(30, false, Storm.TORNADO, &"tornado_collision")
	else:
		arena._damage_enemy(actor, 30, true, Storm.TORNADO)


func _twister_fx(arena: Node, event: Twister) -> Sprite3D:
	var name := "fire-tornado" if event.fire else "tornado"
	var atlas := FIRE_ATLAS if event.fire else TORNADO_ATLAS
	if not _metadata.has(name):
		_metadata[name] = arena._read_metadata(name)
	var fx: Sprite3D = arena._make_fx(atlas, _metadata[name], 0.036, event.at)
	fx.global_basis = arena._camera.global_basis
	fx.no_depth_test = true
	fx.render_priority = 5
	return fx


func choose_flood_side(arena: Node) -> float:
	return 1.0 if arena.biome == Biomes.KING else (-1.0 if arena._rng.randi_range(0, 1) == 0 else 1.0)


func _warn_flood(arena: Node, at: Vector3, flood_side: float) -> void:
	arena._sound.cue(&"flood_warning")
	var event := Inundation.new()
	event.origin = Ruins.chunk_center(at)
	event.side = choose_flood_side(arena) if flood_side == 0.0 else flood_side
	event.starts = arena._time + FLOOD_LEAD
	event.ends = event.starts + 30.0 * arena._hero.disaster_duration()
	event.surface = _surface(arena, Color(0.30, 0.62, 0.75, 0.68), false, 1.0)
	event.front = _surface(arena, Color(FLOOD_FRONT, 0.66), true, 0.18)
	event.front.layers = 0
	event.surface.hide()
	event.front.position += event.origin + Vector3.RIGHT * event.side * MAP_EDGE
	event.surface.position += event.origin
	_floods.append(event)
	_flood_fronts_at = -INF


func _flood_width_at(event: Inundation, now: float) -> float:
	return clampf((now - event.starts) / 30.0, 0.0, 1.0) * MAX_FLOOD if now < event.ends else 0.0


func _sync_flood_front(event: Inundation, now: float) -> void:
	event.width = _flood_width_at(event, now)
	event.surface.visible = event.width > 0.0
	event.front.visible = now < event.ends
	if now < event.starts:
		var progress: float = (now - event.starts + FLOOD_LEAD) / FLOOD_LEAD
		var breath := 0.5 - 0.5 * cos(progress * TAU * 2.0)
		event.front.material_override.albedo_color = Color(FLOOD_FRONT, 0.66 + 0.29 * breath)
	elif event.front.material_override.albedo_color != FLOOD_FRONT:
		event.front.material_override.albedo_color = FLOOD_FRONT
	event.surface.scale.x = maxf(0.01, event.width)
	event.surface.position.x = event.origin.x + event.side * (MAP_EDGE - event.width * 0.5)
	event.front.position.x = event.origin.x + event.side * (MAP_EDGE - event.width)


func _tick_flood_enemies(arena: Node, step_started_at: float) -> void:
	var now: float = arena._time
	var handoff := not _retired_floods.is_empty()
	for i in range(arena._enemies.size() - 1, -1, -1):
		var actor: Actor = arena._enemies[i]
		if not arena._is_grounded(actor):
			continue
		var continuously_wet := actor.flood_sample == _flood_sample - 1
		var hit_due := false
		if not flooded(actor.position):
			hit_due = continuously_wet and _hit_before_recession(actor.position, actor.flood_hit_at, step_started_at, now)
		else:
			var dry_at := _flood_gap_at(actor.position, step_started_at) if continuously_wet and handoff else INF
			if not continuously_wet or dry_at < INF:
				hit_due = dry_at < INF and step_started_at <= actor.flood_hit_at and actor.flood_hit_at < dry_at
				actor.flood_hit_at = now + FLOOD_HIT_INTERVAL
			elif now + 0.0001 >= actor.flood_hit_at:
				# A late physics sample does not move the next deadline.
				hit_due = true
				actor.flood_hit_at += FLOOD_HIT_INTERVAL
			actor.flood_sample = _flood_sample
		if hit_due:
			arena._damage_enemy(actor, FLOOD_ENEMY_DAMAGE, true, Storm.FLOOD)
			if arena._run_finished:
				return


func _tick_flood_player(arena: Node, step_started_at: float) -> void:
	var player: Actor = arena._player
	var now: float = arena._time
	if not arena._is_grounded(player):
		_next_flood_player_hit = INF
		return
	if not flooded(player.position):
		var final_hit := _hit_before_recession(player.position, _next_flood_player_hit, step_started_at, now)
		_next_flood_player_hit = INF
		if final_hit:
			arena._hit_player_with_disaster(FLOOD_PLAYER_DAMAGE, false, Storm.FLOOD)
		return
	var dry_at := _flood_gap_at(player.position, step_started_at) if _next_flood_player_hit < INF else INF
	if _next_flood_player_hit == INF or dry_at < INF:
		var final_hit := dry_at < INF and step_started_at <= _next_flood_player_hit and _next_flood_player_hit < dry_at
		_next_flood_player_hit = now + FLOOD_HIT_INTERVAL
		if final_hit:
			arena._hit_player_with_disaster(FLOOD_PLAYER_DAMAGE, false, Storm.FLOOD)
	elif now + 0.0001 >= _next_flood_player_hit:
		_next_flood_player_hit += FLOOD_HIT_INTERVAL
		arena._hit_player_with_disaster(FLOOD_PLAYER_DAMAGE, false, Storm.FLOOD)


func _flood_gap_at(at: Vector3, step_started_at: float) -> float:
	if _retired_floods.is_empty():
		return INF
	var covered_until := _receding_coverage_until(at, step_started_at)
	if covered_until == step_started_at:
		return INF
	for event in _floods:
		if _flood_arrival_at(event, at) <= covered_until:
			return INF
	return covered_until


func _receding_coverage_until(at: Vector3, step_started_at: float) -> float:
	# Extend only connected coverage at the final foot position. An exact handoff has no dry interval.
	var covered_until := step_started_at
	while true:
		var extended := covered_until
		for event in _retired_floods:
			if event.ends > extended and _flood_arrival_at(event, at) <= covered_until:
				extended = event.ends
		if extended == covered_until:
			break
		covered_until = extended
	return covered_until


func _flood_arrival_at(event: Inundation, at: Vector3) -> float:
	var local := at - event.origin
	var distance_from_bank := MAP_EDGE - local.x * event.side
	if distance_from_bank < 0.0 or distance_from_bank > MAX_FLOOD or absf(local.z) > MAP_EDGE:
		return INF
	return event.starts + 30.0 * distance_from_bank / MAX_FLOOD


func _hit_before_recession(at: Vector3, hit_at: float, step_started_at: float, now: float) -> bool:
	# The surface is already dry this frame. Use its earlier coverage only for a due hit.
	if _retired_floods.is_empty() or hit_at < step_started_at or hit_at >= now:
		return false
	return hit_at < _receding_coverage_until(at, step_started_at)


func _underwater(event: Inundation, at: Vector3, width: float) -> bool:
	var local := at - event.origin
	var along := local.x * event.side
	return width > 0.0 and along >= MAP_EDGE - width and along <= MAP_EDGE and absf(local.z) <= MAP_EDGE


func _leave_scorch(arena: Node, at: Vector3) -> void:
	var spot := Scorch.new()
	spot.center = at
	spot.starts = arena._time
	spot.until = spot.starts + 2.3
	spot.ring = _ring(arena, at, 1.0, Color("#e77d35"))
	if not _metadata.has("campfire"):
		_metadata["campfire"] = arena._read_metadata("campfire")
	spot.flame = arena._fx_pool.take(TRAIL_FLAME, _metadata["campfire"], 0.019, at + Vector3.UP * 0.065, false, true)
	if spot.flame != null:
		spot.flame.global_basis = arena._camera.global_basis
		spot.flame.seek(fposmod(arena._time, 1.2))
	_scorches.append(spot)


func retire_spent_scorches(arena: Node, onset: AcidRain = null) -> void:
	for i in range(_scorches.size() - 1, -1, -1):
		var spot := _scorches[i]
		if onset != null and not onset.contains(spot.center):
			continue
		var quenched: bool = arena._acid_extinguishes_fire(spot.center, spot.until - SCORCH_CLOCK_EPSILON)
		if not quenched and (onset != null or arena._time < spot.until):
			continue
		if not quenched:
			_queue_final_scorch_pulse(spot, arena._time)
		_retire_scorch(arena, spot)
		_scorches.remove_at(i)


func _queue_final_scorch_pulse(spot: Scorch, now: float) -> void:
	# The fire is already invisible, but a pulse that was due while it was live still belongs to this step.
	if spot.starts <= _scorch_tick and _scorch_tick < spot.until - SCORCH_CLOCK_EPSILON and _scorch_tick <= now:
		_due_retired_scorches.append(spot.center)


func _tick_scorches(arena: Node) -> void:
	retire_spent_scorches(arena)
	if (_scorches.is_empty() and _due_retired_scorches.is_empty()) or arena._time < _scorch_tick:
		return
	var centers := _due_retired_scorches
	_due_retired_scorches = []
	for spot in _scorches:
		centers.append(spot.center)
	if not _scorches.is_empty():
		_scorch_tick = arena._time + 1.0
	if arena._is_grounded(arena._player) and _in_scorch(arena._player, centers):
		arena._hit_player_with_disaster(25, true, Storm.TORNADO, &"fire_tornado_trail")
		if arena._run_finished:
			return
	for i in range(arena._enemies.size() - 1, -1, -1):
		var actor: Actor = arena._enemies[i]
		if arena._is_grounded(actor) and _in_scorch(actor, centers):
			arena._damage_enemy(actor, 25, true, Storm.TORNADO, &"", 0, true)
			if arena._run_finished:
				return


func clear_battle_effects(arena: Node) -> void:
	for event in _twisters:
		event.ring.hide()
		event.ring.queue_free()
		if is_instance_valid(event.fx):
			event.fx.hide()
			event.fx.queue_free()
		event.links.clear()
	_twisters.clear()
	_pending_throws.clear()
	expire_throws(INF)
	_same_step_releases.clear()
	_throws_active_until = -INF
	for event in _floods:
		event.surface.hide()
		event.surface.queue_free()
		event.front.hide()
		event.front.queue_free()
	_floods.clear()
	_retired_floods.clear()
	_next_flood_player_hit = INF
	for spot in _scorches:
		_retire_scorch(arena, spot)
	_scorches.clear()
	_due_retired_scorches.clear()


func _retire_scorch(arena: Node, spot: Scorch) -> void:
	spot.ring.hide()
	spot.ring.queue_free()
	if spot.flame != null:
		arena._fx_pool.recycle(spot.flame)


func _in_scorch(actor: Actor, centers: Array[Vector3]) -> bool:
	for center in centers:
		if center.distance_squared_to(actor.position) > 1.0:
			continue
		# Wind damage replaces trail damage only while the fire tornado actually holds this actor.
		var id := actor.combat_id()
		for event in _twisters:
			if event.fire and event.links.has(id):
				return false
		return true
	return false


func _ring(arena: Node, at: Vector3, radius: float, tint: Color) -> Ring:
	var ring := Ring.new()
	ring.configure(radius, tint)
	# Keep the bounds for the shared HUD projection, not a second world ring.
	ring.layers = 0
	ring.position = at + Vector3.UP * 0.037
	arena.add_child(ring)
	return ring


func _surface(arena: Node, tint: Color, boundary: bool, width: float) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(width, MAP_EDGE * 2.0)
	view.mesh = plane
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.no_depth_test = boundary
	material.render_priority = 7 if boundary else 0
	if arena._art_preview != null and not boundary:
		Painted.coat(material, &"flood", Vector3(2.0, 6.0, 1.0))
	view.material_override = material
	view.position.y = FLOOD_FRONT_Y if boundary else 0.064
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena.add_child(view)
	return view
