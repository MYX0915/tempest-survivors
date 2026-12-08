extends RefCounted

const ActorRef = preload("res://game/actor_ref.gd")
const Actor = preload("res://game/actor.gd")
const Characters = preload("res://game/characters.gd")
const RunBuild = preload("res://game/run_build.gd")
const PixelFx = preload("res://game/fx.gd")
const Lightning = preload("res://game/hazards/lightning.gd")
const Ruins = preload("res://game/ruins.gd")

const LANCE := preload("res://assets/fx/ice-lance.png")
const SHATTER := preload("res://assets/fx/ice-shatter.png")
const WATER_ORB := preload("res://assets/fx/water-orb.png")
const WAVE := preload("res://assets/fx/wave-crash.png")
const SPIKE := preload("res://assets/fx/earth-spike.png")
const QUAKE := preload("res://assets/fx/quake.png")
const PILLAR := preload("res://assets/fx/holy-pillar.png")
const VOID := preload("res://assets/fx/void-orb.png")

const ACTIVE: Array[StringName] = [RunBuild.ICE, RunBuild.CHAIN, RunBuild.WATER, RunBuild.BONE, RunBuild.HOLY]
const RANGE := 8.2
const SHATTER_DELAY := 2.0
const BLEED_DURATION := 3.0
const BLEED_TICK_SECONDS := 1.0
const BLEED_CLOCK_EPSILON := 0.0001
const WAVE_REACH := 7.0
const WAVE_ART_FIRST_FRAME := 12
# Crest anchors within the eight active frames of the PixelFX atlas.
const WAVE_CREST_X := [86, 89, 88, 100, 102, 101, 100, 96]
const WAVE_ART_PIVOT_X := 112

class Frozen:
	var target: ActorRef
	var at: Vector3
	var until: float

class Wave:
	var start: Vector3
	var direction: Vector3
	var travel := 0.0
	var drop_at := 0.0
	var hit: Dictionary[int, bool] = {}
	var wet_body: int
	var damage: int
	var radius: float
	var view: PixelFx

class Field:
	var center: Vector3
	var radius: float
	var starts: float
	var until: float
	var body := -1
	var damage := 0
	var tick_at := 0.0
	var view: MeshInstance3D
	var pillar: PixelFx

	func expired(now: float) -> bool:
		return now + 0.0001 >= until

	func is_water_at_time(at: float) -> bool:
		return body >= 0 and starts <= at and not expired(at)

var _metadata: Dictionary[String, Dictionary] = {}
var _ready_at: Dictionary[StringName, float] = {}
var _frozen: Array[Frozen] = []
var _waves: Array[Wave] = []
var _fields: Array[Field] = []
var _retired_water: Array[Field] = []
var _water_retired_at := -INF
var _bolts: Array[Lightning] = []
var _curses: Array[PixelFx] = []
var _next_curse := 0.0
var _next_water_body := 100


func paint_ready_at(id: StringName, limit: int) -> float:
	if id == RunBuild.CURSE:
		return _next_curse if _curses.size() < limit else INF
	return float(_ready_at.get(id, INF))


func cast_ready(arena: Node) -> void:
	var build: RunBuild = arena._build
	var time: float = arena._time
	for id in ACTIVE:
		if not build.weapons.has(id) or time < _ready_at.get(id, 0.0):
			continue
		if _cast(arena, id):
			if arena._run_finished:
				return
			arena._journal.cast(time)
			arena.present_weapon_cast(id)
			_ready_at[id] = time + build.cooldown(id)
	_cast_curses(arena)


func advance(arena: Node, delta: float) -> void:
	_advance_freeze(arena)
	if not arena._run_finished:
		_advance_bleed(arena)
	if not arena._run_finished:
		_advance_bolts(arena)
	if not arena._run_finished:
		_advance_waves(arena, delta)
	if not arena._run_finished:
		_advance_fields(arena)
	if not arena._run_finished:
		_advance_curses(arena)


func water_at(at: Vector3, now: float) -> int:
	var natural := Ruins.water_at(at)
	if natural >= 0:
		return natural
	return _spell_water_body(at, now)


func is_spell_water(at: Vector3, now: float) -> bool:
	return _spell_water_body(at, now) >= 0


func spell_water_at(at: Vector3, sample_at: float, now: float) -> bool:
	for field in _fields:
		if field.is_water_at_time(sample_at) and field.center.distance_squared_to(at) <= field.radius * field.radius:
			return true
	# During the weather phase, a field may already have expired in the same step.
	if _water_retired_at == now and sample_at < now:
		for field in _retired_water:
			if field.is_water_at_time(sample_at) and field.center.distance_squared_to(at) <= field.radius * field.radius:
				return true
	return false


func _spell_water_body(at: Vector3, now: float) -> int:
	for field in _fields:
		if field.body >= 0 and not field.expired(now) and field.center.distance_squared_to(at) <= field.radius * field.radius:
			return field.body
	return -1


func append_spell_water_regions(regions: Array[Vector3], now: float, sample_at := INF) -> void:
	var at := now if sample_at == INF else sample_at
	for field in _fields:
		if field.is_water_at_time(at):
			regions.append(Vector3(field.center.x, field.center.z, field.radius))
	if _water_retired_at == now and at < now:
		for field in _retired_water:
			if field.is_water_at_time(at):
				regions.append(Vector3(field.center.x, field.center.z, field.radius))


func decorate_projectile(arena: Node, id: StringName, at: Vector3, direction: Vector3) -> PixelFx:
	if id == RunBuild.ICE:
		return _visual(arena, LANCE, "ice-lance", 0.016, at, direction, true)
	if id == RunBuild.WATER:
		var arrow := _visual(arena, WATER_ORB, "water-orb", 0.013, at, direction, true)
		arrow.scale.x = 1.45
		return arrow
	return null


func _cast(arena: Node, id: StringName) -> bool:
	var build: RunBuild = arena._build
	if id == RunBuild.BONE:
		return _cast_bone(arena)
	if id == RunBuild.ICE and build.evolved(id):
		return _freeze_screen(arena)
	if id == RunBuild.CHAIN and build.evolved(id):
		return _cast_judgment_bolt(arena)
	var target: Actor = arena._spell_target(arena._player.position, RANGE)
	if id == RunBuild.CHAIN and target != null and (not arena._accepts_spell_status(target)
		or arena._combos.occludes_aim(arena._player.position, target.position, arena._time, 0.0)):
		target = _chain_target(arena, arena._player.position, {}, RANGE)
	if target == null:
		return false
	match id:
		RunBuild.CHAIN:
			_cast_chain(arena, target)
		RunBuild.WATER:
			if build.evolved(id):
				_cast_wave(arena, target)
			else:
				return _projectile_fan(arena, id, target, 0.16)
		RunBuild.ICE:
			return _projectile_fan(arena, id, target, 0.20)
		RunBuild.HOLY:
			if build.evolved(id):
				_cast_holy_zone(arena, target.position)
			else:
				return _projectile_fan(arena, id, target, 0.17)
	return true


func _projectile_fan(arena: Node, id: StringName, target: Actor, spread: float) -> bool:
	var count: int = arena._build.shot_count(id)
	var launches := mini(count, arena._enemy_director.available_projectile_slots(arena))
	if launches <= 0:
		return false
	var toward: Vector3 = arena._player.position.direction_to(target.position)
	for i in range(launches):
		var direction := toward.rotated(Vector3.UP, (i - (launches - 1) * 0.5) * spread)
		arena._spawn_shot(id, target, direction)
	return true


func _cast_chain(arena: Node, first: Actor) -> void:
	var build: RunBuild = arena._build
	var seen: Dictionary[int, bool] = {}
	var center: Vector3 = arena._player.position
	var target := first
	var count := build.shot_count(RunBuild.CHAIN)
	if arena.character == Characters.ROLAND and arena._rng.randf() < 0.30:
		count += 1
	for i in range(count):
		if target == null:
			break
		var at := target.position
		_draw_arc(arena, center, at)
		seen[target.combat_id()] = true
		if build.at_max(RunBuild.CHAIN) and arena._accepts_spell_status(target):
			target.stun_time = maxf(0.5, target.stun_time)
		arena._deal_spell_damage(target, build.weapon_damage(RunBuild.CHAIN), RunBuild.CHAIN, center)
		if arena._run_finished:
			return
		center = at
		if i + 1 < count:
			target = _chain_target(arena, center, seen)


func _chain_target(arena: Node, center: Vector3, seen: Dictionary[int, bool], reach := 4.8) -> Actor:
	var best := reach * reach
	var target: Actor
	var candidates: Array[Actor] = arena._enemies_near(center, reach)
	var indexed: bool = arena._enemy_grid.ready
	for enemy in candidates:
		if enemy.hp <= 0:
			continue
		var distance := center.distance_squared_to(enemy.position)
		if distance > best or (distance == best and (target == null or not indexed or enemy.grid_order >= target.grid_order)):
			continue
		if seen.has(enemy.combat_id()) or not arena._accepts_spell_status(enemy):
			continue
		if center != enemy.position and arena._wall_between(center, enemy.position):
			continue
		if arena._combos.occludes_aim(center, enemy.position, arena._time, 0.0):
			continue
		target = enemy
		best = distance
	return target


func _cast_judgment_bolt(arena: Node) -> bool:
	var enemies := _screen_targets(arena)
	if enemies.is_empty():
		return false
	var bolt := Lightning.new()
	var target: Actor = enemies[arena._rng.randi_range(0, enemies.size() - 1)]
	bolt.position = target.position
	arena.add_child(bolt)
	bolt.start(arena._camera, arena._lightning_data, arena._time, true, arena._art_preview != null)
	var amount: int = arena._build.elemental_damage(RunBuild.CHAIN, 40)
	bolt.strike_at.connect(func(at: Vector3) -> void: arena._damage_area(at, Lightning.RADIUS, amount, RunBuild.CHAIN))
	_bolts.append(bolt)
	return true


func _advance_bolts(arena: Node) -> void:
	for i in range(_bolts.size() - 1, -1, -1):
		_bolts[i].advance(arena._time)
		if arena._run_finished:
			return
		if _bolts[i].is_queued_for_deletion():
			_bolts.remove_at(i)


func clear_battle_effects(arena: Node) -> void:
	for bolt in _bolts:
		bolt.cancel()
	_bolts.clear()
	for wave in _waves:
		arena._fx_pool.recycle(wave.view)
	_waves.clear()
	for field in _fields:
		_retire_field(field)
	_fields.clear()
	_retired_water.clear()
	for orb in _curses:
		orb.hide()
		orb.queue_free()
	_curses.clear()
	_frozen.clear()


func _freeze_screen(arena: Node) -> bool:
	var targets := _screen_targets(arena)
	if targets.is_empty():
		return false
	for enemy in targets:
		enemy.stun_time = maxf(SHATTER_DELAY, enemy.stun_time)
		enemy.frozen_until = maxf(enemy.frozen_until, arena._time + SHATTER_DELAY)
		var freeze := Frozen.new()
		freeze.target = ActorRef.new(enemy)
		freeze.at = enemy.position
		freeze.until = arena._time + SHATTER_DELAY
		_frozen.append(freeze)
	return true


func cancel_frozen_payload(enemy: Actor) -> void:
	for i in range(_frozen.size() - 1, -1, -1):
		if _frozen[i].target.get_ref() == enemy:
			_frozen.remove_at(i)


func _advance_freeze(arena: Node) -> void:
	for i in range(_frozen.size() - 1, -1, -1):
		var freeze := _frozen[i]
		var victim := freeze.target.get_ref() as Actor
		if is_instance_valid(victim):
			freeze.at = victim.position
		if arena._time < freeze.until:
			continue
		_frozen.remove_at(i)
		_visual(arena, SHATTER, "ice-shatter", 0.016, freeze.at)
		arena._damage_area(freeze.at, 1.2, arena._build.elemental_damage(RunBuild.ICE, 30), RunBuild.ICE)
		if arena._run_finished:
			return


func _cast_bone(arena: Node) -> bool:
	var targets := _screen_targets(arena)
	if targets.is_empty():
		return false
	var build: RunBuild = arena._build
	if build.evolved(RunBuild.BONE):
		_visual(arena, QUAKE, "quake", 0.040, arena._player.position)
		for enemy in targets:
			if arena._accepts_spell_status(enemy):
				enemy.lift_time = 1.0
				enemy.stun_time = maxf(1.0, enemy.stun_time)
			arena._deal_spell_damage(enemy, build.weapon_damage(RunBuild.BONE), RunBuild.BONE, arena._player.position)
			if arena._run_finished:
				break
		return true
	for i in range(mini(build.shot_count(RunBuild.BONE), targets.size())):
		var index: int = arena._rng.randi_range(i, targets.size() - 1)
		var enemy := targets[index]
		targets[index] = targets[i]
		targets[i] = enemy
		_visual(arena, SPIKE, "earth-spike", 0.016, enemy.position)
		if build.at_max(RunBuild.BONE) and arena._accepts_spell_status(enemy):
			# A recast can land before that same frame's final scheduled tick.
			if enemy.bleed_tick_at > enemy.bleed_until + BLEED_CLOCK_EPSILON:
				enemy.bleed_tick_at = arena._time + BLEED_TICK_SECONDS
			enemy.bleed_until = arena._time + BLEED_DURATION
			enemy.bleed_damage = build.elemental_damage(RunBuild.BONE, 5)
		arena._deal_spell_damage(enemy, build.weapon_damage(RunBuild.BONE), RunBuild.BONE)
		if arena._run_finished:
			break
	return true


func _advance_bleed(arena: Node) -> void:
	var now: float = arena._time + BLEED_CLOCK_EPSILON
	for i in range(arena._enemies.size() - 1, -1, -1):
		var enemy: Actor = arena._enemies[i]
		if enemy.bleed_tick_at > now:
			continue
		var cutoff := minf(now, enemy.bleed_until + BLEED_CLOCK_EPSILON)
		while enemy.bleed_tick_at <= cutoff and enemy.hp > 0:
			enemy.bleed_tick_at += BLEED_TICK_SECONDS
			arena._deal_spell_damage(enemy, enemy.bleed_damage, RunBuild.BONE)
			if arena._run_finished:
				return
		if enemy.bleed_tick_at > enemy.bleed_until + BLEED_CLOCK_EPSILON:
			enemy.bleed_tick_at = INF


func _cast_wave(arena: Node, target: Actor) -> void:
	var wave := Wave.new()
	wave.start = arena._player.position
	wave.direction = wave.start.direction_to(target.position)
	if wave.direction.is_zero_approx():
		wave.direction = arena._move_direction
	wave.damage = arena._build.weapon_damage(RunBuild.WATER)
	wave.radius = 1.2 * (1.0 + arena._build.passive_rank(RunBuild.TIDE) * 0.20)
	wave.wet_body = _next_water_body
	_next_water_body += 1
	wave.view = _visual(arena, WAVE, "wave-crash", 0.021, wave.start, wave.direction, true)
	wave.view.set_process(false)
	_present_wave(wave, wave.start)
	_waves.append(wave)


func _present_wave(wave: Wave, at: Vector3) -> void:
	var slot := mini(WAVE_CREST_X.size() - 1, floori(wave.travel / WAVE_REACH * WAVE_CREST_X.size()))
	wave.view.position = at + Vector3.UP * 0.08
	wave.view.offset.x = WAVE_ART_PIVOT_X - WAVE_CREST_X[slot]
	wave.view.seek(float(WAVE_ART_FIRST_FRAME + slot) / float(_metadata["wave-crash"]["fps"]))


func _advance_waves(arena: Node, delta: float) -> void:
	var lift: Vector3 = arena.COVER_RAY_OFFSET
	for i in range(_waves.size() - 1, -1, -1):
		var wave := _waves[i]
		var previous := wave.start + wave.direction * wave.travel
		wave.travel = minf(WAVE_REACH, wave.travel + 12.5 * delta)
		var at := wave.start + wave.direction * wave.travel
		var wall: Vector3 = arena._wall_contact(previous + lift, at + lift)
		var blocked := wall.is_finite()
		if blocked:
			at = (wall - lift).move_toward(previous, arena.WALL_CONTACT_INSET)
			wave.travel = wave.start.distance_to(at)
		while wave.drop_at <= wave.travel:
			_add_field(arena, wave.start + wave.direction * wave.drop_at, wave.radius, 4.0, 0, wave.wet_body)
			wave.drop_at += 2.0
		_hit_wave(arena, wave, at)
		if arena._run_finished:
			return
		if blocked or wave.travel >= WAVE_REACH:
			arena._fx_pool.recycle(wave.view)
			_waves.remove_at(i)
		else:
			_present_wave(wave, at)


func _hit_wave(arena: Node, wave: Wave, center: Vector3) -> void:
	for i in range(arena._enemies.size() - 1, -1, -1):
		var enemy: Actor = arena._enemies[i]
		var id := enemy.combat_id()
		var distance := center.distance_squared_to(enemy.position)
		if wave.hit.has(id) or distance > wave.radius * wave.radius:
			continue
		if center != enemy.position and arena._wall_between(center, enemy.position):
			continue
		wave.hit[id] = true
		if arena._accepts_spell_status(enemy):
			enemy.spell_push = wave.direction * 8.0
		arena._deal_spell_damage(enemy, wave.damage, RunBuild.WATER, enemy.position - wave.direction)
		if arena._run_finished:
			return


func _cast_holy_zone(arena: Node, at: Vector3) -> void:
	var damage: int = arena._build.elemental_damage(RunBuild.HOLY, 22)
	var field := _add_field(arena, at, 1.8, 3.0, damage)
	field.pillar = _visual(arena, PILLAR, "holy-pillar", 0.023, at)


func _add_field(arena: Node, at: Vector3, radius: float, duration: float, damage: int, body := -1) -> Field:
	var field := Field.new()
	field.center = at
	field.radius = radius
	field.starts = arena._time
	field.until = arena._time + duration
	field.tick_at = arena._time + 1.0
	field.damage = damage
	field.body = body
	field.view = _field_view(arena, at, radius, Color(0.24, 0.57, 0.78, 0.43) if body >= 0 else Color(0.98, 0.80, 0.40, 0.29))
	_fields.append(field)
	return field


func _advance_fields(arena: Node) -> void:
	if _water_retired_at != arena._time:
		_retired_water.clear()
		_water_retired_at = arena._time
	for i in range(_fields.size() - 1, -1, -1):
		var field := _fields[i]
		while field.damage > 0 and field.tick_at <= minf(field.until, arena._time) + 0.0001:
			arena._damage_area(field.center, field.radius, field.damage, RunBuild.HOLY)
			field.tick_at += 1.0
			if arena._run_finished:
				return
		if field.expired(arena._time):
			# A bolt resolved later this step may have struck before the field expired.
			if field.body >= 0:
				_retired_water.append(field)
			_retire_field(field)
			_fields.remove_at(i)


func _retire_field(field: Field) -> void:
	field.view.hide()
	field.view.queue_free()
	if is_instance_valid(field.pillar):
		field.pillar.hide()
		field.pillar.queue_free()


func _cast_curses(arena: Node) -> void:
	var build: RunBuild = arena._build
	if not build.weapons.has(RunBuild.CURSE) or arena._time < _next_curse:
		return
	if _curses.size() >= build.shot_count(RunBuild.CURSE):
		return
	var sprite := _visual(arena, VOID, "void-orb", 0.013, arena._player.position)
	_curses.append(sprite)
	arena._journal.cast(arena._time)
	arena.present_weapon_cast(RunBuild.CURSE)
	_next_curse = arena._time + build.cooldown(RunBuild.CURSE)


func _advance_curses(arena: Node) -> void:
	if _curses.is_empty():
		return
	var build: RunBuild = arena._build
	var evolved := build.evolved(RunBuild.CURSE)
	var radius := 1.55 if evolved else 1.30
	var contact := 0.73 if evolved else 0.45
	for i in range(_curses.size()):
		var angle: float = arena._time * 2.35 + i * TAU / float(_curses.size())
		var at: Vector3 = arena._player.position + Vector3(cos(angle), 0, sin(angle)) * radius
		var sprite := _curses[i]
		sprite.position = at + Vector3.UP * 0.56
		sprite.pixel_size = 0.019 if evolved else 0.013
		if arena._wall_between(arena._player.position, at):
			continue
		if evolved:
			_void_pull(arena, at)
		var enemy: Actor = arena._orb_contact(at, contact, RunBuild.CURSE)
		if enemy == null:
			continue
		enemy.shadow_ready_at = arena._time + (0.33 if evolved else 0.58)
		if build.at_max(RunBuild.CURSE):
			enemy.curse_time = 2.5
		arena._deal_spell_damage(enemy, build.weapon_damage(RunBuild.CURSE), RunBuild.CURSE, at)
		if arena._run_finished:
			return


func _void_pull(arena: Node, center: Vector3) -> void:
	for enemy: Actor in arena._enemies_near(center, 4.8):
		if enemy.hp <= 0:
			continue
		var distance := center.distance_squared_to(enemy.position)
		if distance > 2.15 * 2.15 or distance < 0.06 or not arena._accepts_spell_status(enemy):
			continue
		if not arena._wall_between(center, enemy.position):
			enemy.spell_push = enemy.position.direction_to(center) * 3.1


func _screen_targets(arena: Node) -> Array[Actor]:
	var targets: Array[Actor] = []
	for enemy: Actor in arena._enemies:
		if enemy.hp <= 0 or not arena._camera.is_in_combat_view(enemy.position + Vector3.UP * 0.5):
			continue
		if arena._accepts_spell_status(enemy):
			targets.append(enemy)
	return targets


func _visual(arena: Node, sheet: Texture2D, asset: String, pixel: float, at: Vector3, direction := Vector3.ZERO, projectile := false) -> PixelFx:
	if not _metadata.has(asset):
		_metadata[asset] = arena._read_metadata(asset)
	var sprite: PixelFx = arena._fx_pool.take(sheet, _metadata[asset], pixel, at, true) if projectile else arena._make_fx(sheet, _metadata[asset], pixel, at)
	if direction.is_zero_approx():
		sprite.global_basis = arena._camera.global_basis
	else:
		sprite.face_camera(arena._camera, direction)
	return sprite


func _draw_arc(arena: Node, a: Vector3, b: Vector3) -> void:
	var distance := a.distance_to(b)
	if distance < 0.03:
		return
	var view := MeshInstance3D.new()
	var core := BoxMesh.new()
	core.size = Vector3(0.071, 0.071, distance)
	view.mesh = core
	view.material_override = _flat_material(Color("#b7b9ff"))
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.position = (a + b) * 0.5 + Vector3.UP * 0.72
	arena.add_child(view)
	view.look_at(b + Vector3.UP * 0.72)
	arena._expire_battle_visual(view, 0.16)


func _field_view(arena: Node, at: Vector3, radius: float, tint: Color) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.014
	disc.radial_segments = 24
	view.mesh = disc
	view.material_override = _flat_material(tint)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.position = at + Vector3.UP * 0.038
	arena.add_child(view)
	return view


func _flat_material(tint: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = tint
	if tint.a < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material
