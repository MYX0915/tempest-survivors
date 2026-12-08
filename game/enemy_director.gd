extends RefCounted

const ActorRef = preload("res://game/actor_ref.gd")
const Actor = preload("res://game/actor.gd")
const Catalog = preload("res://game/enemy_catalog.gd")
const Journal = preload("res://game/run_journal.gd")
const Ring = preload("res://game/hazards/danger_ring.gd")
const Storm = preload("res://game/storm.gd")
const Biomes = preload("res://game/biomes.gd")
const EVADE_FOLLOW_THROUGH := 0.25
const GOBLIN_ACID_SPEED := 1.20
const WOLF_CHARGE_SECONDS := 0.82
const WOLF_CHARGE_SPEED_FACTOR := 1.5
const ELITE_CHARGE_SECONDS := 0.65
const ELITE_CHARGE_SPEED := 8.4
const CHARGE_RADIUS := 0.65
const GARGOYLE_DIVE_SECONDS := 0.55
const GARGOYLE_DIVE_SPEED := 7.6
const GARGOYLE_DIVE_RADIUS := 0.68
const TROLL_HEAL_INTERVAL := 5.0
const GROUND_ATTACK_EPSILON := 0.0001
const RESISTANCE_TINTS := {
	Storm.METEOR: Color("#ff7562"), Storm.THUNDER: Color("#fce686"),
	Storm.ACID: Color("#d68bf3"), Storm.MAGMA: Color("#ffaf50"),
	Storm.BLIZZARD: Color("#b0e8ff"), Storm.QUAKE: Color("#c6a884"),
	Storm.TORNADO: Color("#e0f1dc"), Storm.FLOOD: Color("#6db4ff"),
}
const SNOW := 1 << 0
const MASTERED_SNOW := 1 << 1
const ACID := 1 << 2
const THUNDER := 1 << 3
const SLOW_GROUND := 1 << 4
const EVASION := 1 << 5
const BLIND := 1 << 6
const STEAM := 1 << 7

class Attack:
	var center: Vector3
	var due: float
	var expires: float
	var damage: int
	var radius: float
	var view: Ring
	var flame := false
	var source: ActorRef
	var source_id: StringName

	func warned_rock(now: float) -> bool:
		return not flame and now < due

class Bolt:
	var view: Node3D
	var direction: Vector3
	var damage: int
	var remaining: float
	var speed := 6.5
	var ignores_blizzard := false
	var source: ActorRef
	var source_id: StringName

var spawning := true
var charge_warnings: Array[Actor] = []
var resistant_elites: Array[ActorRef] = []
var _next_wave: Dictionary[StringName, float] = {}
var _elite_wave := 0
var _attacks: Array[Attack] = []
var _bolts: Array[Bolt] = []
var _free_bolts: Array[Bolt] = []
var _reserved_bolts := 0


static func pending_charge_motion(actor: Actor, mage_speed: float, now := INF) -> Vector3:
	if not _can_telegraph(actor, now):
		return Vector3.ZERO
	if actor.elite_stage == 1:
		return actor.elite_aim.slide(Vector3.UP) * (ELITE_CHARGE_SPEED * ELITE_CHARGE_SECONDS)
	if actor.kind == &"werewolf" and actor.ai_mode == &"windup":
		return actor.aim_direction.slide(Vector3.UP) * (mage_speed * WOLF_CHARGE_SPEED_FACTOR * WOLF_CHARGE_SECONDS)
	return Vector3.ZERO


static func pending_dive_motion(actor: Actor, now := INF) -> Vector3:
	if not _can_telegraph(actor, now):
		return Vector3.ZERO
	if actor.kind != &"gargoyle" or actor.ai_mode != &"dive_windup" or actor.elite_stage != 0:
		return Vector3.ZERO
	return actor.aim_direction.slide(Vector3.UP) * (GARGOYLE_DIVE_SPEED * GARGOYLE_DIVE_SECONDS)


static func _can_telegraph(actor: Actor, now: float) -> bool:
	return is_instance_valid(actor) and not actor.is_queued_for_deletion() and actor.hp > 0 \
		and actor.stun_time <= 0.0 and now >= actor.frozen_until


func collect_ground_attacks(now: float, warnings: Array[MeshInstance3D], active: Array[MeshInstance3D]) -> void:
	for event in _attacks:
		if event.flame:
			active.append(event.view)
		elif event.warned_rock(now):
			warnings.append(event.view)


func clear_ground_attacks() -> void:
	for index in range(_attacks.size() - 1, -1, -1):
		_remove_ground_attack(index)


func clear_projectiles() -> void:
	for index in range(_bolts.size() - 1, -1, -1):
		_recycle_bolt(index)


func spawn_waves(arena: Node, capacity: int) -> void:
	if not spawning:
		return
	for kind in Catalog.WAVES:
		var at: float = _next_wave.get(kind, Catalog.PROFILES[kind][4])
		var minimum := 3 if kind == &"bat" else 1
		if arena._time < at or capacity < minimum:
			continue
		var amount: int = arena._rng.randi_range(3, 5) if kind == &"bat" else 1
		var count := mini(amount, capacity)
		_next_wave[kind] = arena._time + float(Catalog.INTERVAL[kind]) / Catalog.band(arena._time).z
		_spawn_group(arena, kind, count)
		capacity -= count
	while _elite_wave < Catalog.ELITE_WAVES.size() and arena._time >= Catalog.ELITE_WAVES[_elite_wave][0]:
		# Milestone elites have reserved spawn slots, so a saturated basic wave cannot suppress them.
		var wave: Array = Catalog.ELITE_WAVES[_elite_wave]
		for kind: StringName in wave[1]:
			var enemy: Actor = arena._spawn(kind, arena._spawn_edge())
			make_elite(arena, enemy, Catalog.ELITE_TAGS[arena._rng.randi_range(0, Catalog.ELITE_TAGS.size() - 1)])
			enemy.wave_chest = wave[2]
		_elite_wave += 1


func _spawn_group(arena: Node, kind: StringName, count: int) -> void:
	arena._spawn_wave(kind, arena._spawn_edge(), count, 0.95)


func configure_spawn(enemy: Actor, time: float) -> void:
	var scaling := Catalog.band(time)
	enemy.max_hp = roundi(enemy.max_hp * scaling.x)
	enemy.hp = enemy.max_hp
	enemy.xp_reward = roundi(int(Catalog.PROFILES[enemy.kind][3]) * scaling.x)
	enemy.attack_scale = scaling.y
	enemy.ai_ready = time
	enemy.ai_secondary = time + TROLL_HEAL_INTERVAL


func make_elite(arena: Node, enemy: Actor, tag: StringName) -> void:
	enemy.elite = tag
	enemy.sprite.texture = Catalog.split_sprite(enemy.kind) if tag == &"split" else Catalog.PROFILES[enemy.kind][5]
	enemy.base_tint = Catalog.ELITE_TINT[tag]
	enemy.sprite.pixel_size *= 1.17
	enemy.max_hp = roundi(enemy.max_hp * 2.0)
	enemy.hp = enemy.max_hp
	enemy.elite_ready = arena._time + (10.0 if tag == &"summon" else 1.0)
	enemy.immunity = &""
	if tag == &"resistant":
		var active: StringName = arena._active_disaster_at(enemy.position)
		enemy.immunity = arena._storm.next_kind if active == &"" else active
		enemy.base_tint = RESISTANCE_TINTS.get(enemy.immunity, enemy.base_tint)
		resistant_elites.append(ActorRef.new(enemy))
	enemy.sprite.modulate = enemy.base_tint
	enemy.set_summon_smoke(tag == &"summon", arena._art_preview != null)


func frame_conditions(arena: Node) -> int:
	var flags := 0
	if arena._regional_weather.blizzard_live(arena._time):
		flags |= SNOW
		if arena._hero.meta.mastered(Storm.BLIZZARD):
			flags |= MASTERED_SNOW
	if not arena._rains.is_empty():
		flags |= ACID
	if arena._has_disaster(Storm.THUNDER):
		flags |= THUNDER
	if arena._terrain.biome == Biomes.KING or arena._terrain.biome == Biomes.FROST or arena._volumes.has(Storm.FLOOD):
		flags |= SLOW_GROUND
	if not arena._meteors.is_empty() or not arena._regional_weather._events.is_empty():
		flags |= EVASION
	if arena._combos.sand_blind(arena._time):
		flags |= BLIND
	if not arena._combos._clouds.is_empty():
		flags |= STEAM
	return flags


func step(arena: Node, enemy: Actor, delta: float, conditions := -1) -> void:
	if enemy.kind == &"troll" and arena._time >= enemy.ai_secondary:
		var heal_at := enemy.ai_secondary
		enemy.ai_secondary += TROLL_HEAL_INTERVAL
		# Burn eligibility belongs to the scheduled tick, not to the frame that observes it.
		if heal_at >= enemy.burning_until:
			enemy.hp = mini(enemy.max_hp, enemy.hp + 10)
	if enemy.stun_time > 0.0 or arena._time < enemy.frozen_until:
		if enemy.kind == &"troll":
			arena._journal.troll_follow(enemy, false, 0.0)
		if enemy.ai_mode == &"charge" or enemy.ai_mode == &"windup" or enemy.ai_mode == &"dive_windup":
			enemy.ai_mode = &"pursuit"
			enemy.ai_ready = arena._time + 2.0
		if enemy.elite_stage != 0:
			enemy.elite_stage = 0
			enemy.elite_ready = arena._time + 3.0
		enemy.advance(Vector3.ZERO, 0.0, delta)
		return
	if conditions < 0:
		conditions = frame_conditions(arena)
	var profile: Array = Catalog.PROFILES[enemy.kind]
	var speed: float = arena.MAGE_SPEED * float(profile[2]) / 100.0
	if enemy.elite == &"swift":
		speed *= 1.5
	if conditions & SLOW_GROUND and not arena._is_airborne(enemy):
		speed *= arena._ground_speed(enemy.position)
	if enemy.kind == &"goblin":
		if conditions & SNOW:
			speed *= 0.5
		elif conditions & ACID and arena._in_active_acid(enemy.position):
			speed *= GOBLIN_ACID_SPEED
	elif enemy.kind == &"werewolf" and conditions & THUNDER:
		speed *= 1.2
	if conditions & MASTERED_SNOW:
		speed *= 0.90
	if (conditions & EVASION or enemy.ai_mode == &"evade") and _evade_disaster(arena, enemy, delta, speed):
		if enemy.kind == &"troll":
			arena._journal.troll_follow(enemy, false, 0.0)
		return
	if enemy.ai_mode == &"pursuit" and (conditions & BLIND or (conditions & STEAM and arena._combos.steam_at(enemy.position, arena._time))):
		var stumble := Vector3(cos(arena._time * 2.45 + enemy.turn_side), 0, sin(arena._time * 2.45 + enemy.turn_side))
		enemy.advance(arena._steer(enemy, stumble), speed * 0.63, delta)
		if enemy.kind == &"troll":
			arena._journal.troll_follow(enemy, false, 0.0)
		return
	if _tick_elite(arena, enemy, delta):
		if enemy.kind == &"troll":
			arena._journal.troll_follow(enemy, false, 0.0)
		return
	var direction := enemy.position.direction_to(arena._player.position)
	var distance := enemy.position.distance_to(arena._player.position)
	match enemy.kind:
		&"bat": _bat(arena, enemy, delta, direction, distance, speed)
		&"werewolf": _wolf(arena, enemy, delta, direction, distance, speed)
		&"cultist": _cultist(arena, enemy, delta, direction, distance, speed)
		&"gargoyle": _gargoyle(arena, enemy, delta, direction, distance, speed)
		&"troll": _troll(arena, enemy, delta, direction, distance, speed)
		_: _pursue(arena, enemy, delta, direction, distance, speed)


func _evade_disaster(arena: Node, enemy: Actor, delta: float, speed: float) -> bool:
	if enemy.elite_stage != 0 or (enemy.ai_mode != &"pursuit" and enemy.ai_mode != &"evade"):
		return false
	var escape: Vector3 = arena._disaster_escape(enemy)
	if not escape.is_zero_approx():
		enemy.ai_mode = &"evade"
		enemy.ai_until = arena._time + EVADE_FOLLOW_THROUGH
		enemy.aim_direction = escape
	elif enemy.ai_mode == &"evade" and arena._time >= enemy.ai_until:
		enemy.ai_mode = &"pursuit"
	if enemy.ai_mode != &"evade":
		return false
	var direction: Vector3 = arena._steer(enemy, enemy.aim_direction) if enemy.collision_mask != 0 else enemy.aim_direction
	enemy.advance(direction, speed, delta)
	return true


func _pursue(arena: Node, enemy: Actor, delta: float, toward: Vector3, distance: float, speed: float) -> void:
	if enemy.kind == &"goblin" and distance > 1.6:
		toward = toward.rotated(Vector3.UP, enemy.turn_side * 0.33)
	var axis: Vector3 = arena._steer(enemy, toward) if distance > 0.52 else Vector3.ZERO
	enemy.advance(axis, speed, delta)
	# Contact attacks have no locked windup; show preparation only on an imminent approach.
	if enemy.kind in [&"skeleton", &"goblin", &"troll"] and distance >= 0.68 and distance < 1.25 and enemy.cooldown <= 0.16:
		enemy.paint_windup_until = maxf(enemy.paint_windup_until, arena._time + 0.12)
	if distance < 0.68 and enemy.cooldown <= 0.0 and not arena._wall_between(enemy.position, arena._player.position):
		enemy.cooldown = 0.85
		_hit(arena, enemy, int(Catalog.PROFILES[enemy.kind][1]))


func _bat(arena: Node, enemy: Actor, delta: float, toward: Vector3, distance: float, speed: float) -> void:
	if enemy.ai_mode == &"retreat" and arena._time < enemy.ai_until:
		enemy.advance(enemy.aim_direction, speed, delta)
		return
	enemy.ai_mode = &"pursuit"
	var curve := sin(float(arena._time) * 7.5 + enemy.turn_side * 2.0) * 0.42
	enemy.advance(toward.rotated(Vector3.UP, curve), speed, delta)
	if distance >= 0.72 and distance <= 1.45:
		enemy.paint_windup_until = arena._time + 0.12
	if distance < 0.72 and not arena._wall_between(enemy.position, arena._player.position):
		_hit(arena, enemy, 5)
		enemy.ai_mode = &"retreat"
		enemy.ai_until = arena._time + 1.0
		enemy.aim_direction = -toward if not toward.is_zero_approx() else Vector3.RIGHT


func _wolf(arena: Node, enemy: Actor, delta: float, toward: Vector3, distance: float, speed: float) -> void:
	if enemy.ai_mode == &"stagger":
		enemy.advance(Vector3.ZERO, 0.0, delta)
		if arena._time >= enemy.ai_until:
			enemy.ai_mode = &"pursuit"
		return
	if enemy.ai_mode == &"windup":
		var launch := clampf(arena._time - enemy.ai_until, 0.0, delta)
		if arena._time >= enemy.ai_until:
			enemy.ai_mode = &"charge"
			enemy.ai_until += WOLF_CHARGE_SECONDS
		else:
			charge_warnings.append(enemy)
		if launch <= 0.000001:
			enemy.advance(Vector3.ZERO, 0.0, delta)
			enemy.sprite.modulate = Color("#ffaf71")
			return
		delta = launch
	if enemy.ai_mode == &"charge":
		# The arena clock is already at the end of this step.
		var travel := clampf(enemy.ai_until - float(arena._time) + delta, 0.0, delta)
		var moving := travel > 0.000001
		var start := enemy.position
		enemy.advance(enemy.aim_direction if moving else Vector3.ZERO, arena.MAGE_SPEED * WOLF_CHARGE_SPEED_FACTOR, travel if moving else delta)
		var hit := moving and charge_contact(arena, enemy, start, enemy.aim_direction, CHARGE_RADIUS).is_finite()
		if hit:
			_hit(arena, enemy, 15)
		if moving and enemy.get_slide_collision_count() > 0:
			enemy.ai_mode = &"stagger"
			enemy.ai_until = arena._time + 2.0
		elif hit or arena._time >= enemy.ai_until:
			enemy.ai_mode = &"pursuit"
			enemy.ai_ready = arena._time + 4.0
		return
	if distance <= 5.0 and distance > 0.75 and arena._time >= enemy.ai_ready:
		enemy.aim_direction = toward
		enemy.ai_until = arena._time + 1.0
		enemy.ai_mode = &"windup"
		enemy.refresh_combat_pose()
		charge_warnings.append(enemy)
		return
	_pursue(arena, enemy, delta, toward, distance, speed)


func _cultist(arena: Node, enemy: Actor, delta: float, toward: Vector3, distance: float, speed: float) -> void:
	var line_open: bool = not arena._wall_between(enemy.position, arena._player.position)
	var axis := -toward if distance < 6.0 else (toward if distance > 8.0 or not line_open else Vector3.ZERO)
	enemy.advance(Vector3.ZERO if axis.is_zero_approx() else arena._steer(enemy, axis), speed, delta)
	if distance <= 8.0 and line_open and arena._time < enemy.ai_ready and enemy.ai_ready - arena._time <= 0.25 and not arena._regional_weather.blizzard_live(arena._time):
		enemy.paint_windup_until = enemy.ai_ready
	if distance > 8.0 or not line_open or arena._time < enemy.ai_ready or arena._regional_weather.blizzard_live(arena._time):
		return
	var wet: bool = arena._rain_at(enemy.position)
	if launch_bolt(arena, enemy.position, toward, roundi(12.0 * enemy.attack_scale * (1.2 if wet else 1.0)), Color("#bd83f2"), 6.5, 2.0, false, enemy):
		enemy.paint_release_at = arena._time
		enemy.ai_ready = arena._time + 2.5


func available_projectile_slots(arena: Node) -> int:
	return arena.MAX_PROJECTILES - _bolts.size() - arena._shots.size() - _reserved_bolts


func reserve_bolts(arena: Node, count: int) -> bool:
	if available_projectile_slots(arena) < count:
		return false
	_reserved_bolts += count
	return true


func release_bolts(count: int) -> void:
	_reserved_bolts -= count


func launch_bolt(arena: Node, at: Vector3, direction: Vector3, damage: int, tint: Color, speed := 6.5, lifetime := 2.0, ignores_blizzard := false, source: Actor = null, attack: StringName = &"") -> bool:
	if available_projectile_slots(arena) <= 0:
		return false
	var bolt := _free_bolts.pop_back() as Bolt if not _free_bolts.is_empty() else Bolt.new()
	if is_instance_valid(bolt.view) and not bolt.view.is_queued_for_deletion():
		bolt.view.position = at + Vector3.UP * 0.60
		bolt.view.mesh.material.albedo_color = tint
		bolt.view.show()
	else:
		bolt.view = arena._gem(at + Vector3.UP * 0.60, tint, 0.24)
	bolt.direction = direction if not direction.is_zero_approx() else Vector3.BACK
	bolt.damage = damage
	bolt.speed = speed
	bolt.ignores_blizzard = ignores_blizzard
	bolt.source = ActorRef.new(source) if source != null else null
	bolt.source_id = attack if attack != &"" else Journal.actor_source(source)
	bolt.remaining = lifetime
	_bolts.append(bolt)
	return true


func _gargoyle(arena: Node, enemy: Actor, delta: float, toward: Vector3, distance: float, speed: float) -> void:
	if enemy.ai_mode == &"stone":
		enemy.advance(Vector3.ZERO, 0, delta)
		enemy.sprite.modulate = Color("#aaa9b2")
		if arena._time >= enemy.ai_until:
			enemy.ai_mode = &"pursuit"
			enemy.ai_ready = arena._time + 4.5
			enemy.collision_mask = 0
			enemy.set_sprite_height(1.2)
		return
	if enemy.ai_mode == &"pursuit" and distance < 3.4 and arena._time >= enemy.ai_ready:
		enemy.ai_mode = &"dive_windup"
		enemy.ai_until = arena._time + 0.50
		enemy.aim_direction = toward if not toward.is_zero_approx() else enemy.combat_facing
	var step_start: float = arena._time - delta
	if enemy.ai_mode == &"dive_windup":
		if arena._time < enemy.ai_until:
			enemy.advance(Vector3.ZERO, 0.0, delta)
			enemy.sprite.modulate = Color("#ffac81")
			charge_warnings.append(enemy)
			return
		enemy.ai_mode = &"dive"
		step_start = maxf(step_start, enemy.ai_until)
		enemy.ai_until += GARGOYLE_DIVE_SECONDS
	if enemy.ai_mode == &"dive":
		# Only sweep the intersection of this step and the locked flight window.
		var travel := minf(arena._time, enemy.ai_until) - step_start
		var expired: bool = arena._time >= enemy.ai_until
		var hit := false
		if travel > 0.000001:
			var start := enemy.position
			enemy.advance(enemy.aim_direction, GARGOYLE_DIVE_SPEED, travel)
			hit = _forward_contact(arena, start, enemy.position, enemy.aim_direction, GARGOYLE_DIVE_RADIUS).is_finite()
		else:
			enemy.advance(Vector3.ZERO, 0.0, delta)
		if hit or expired:
			if hit:
				_hit(arena, enemy, 18, &"gargoyle_dive")
			enemy.ai_mode = &"stone"
			enemy.ai_until = arena._time + 3.0
			enemy.stone_extended = false
			enemy.set_sprite_height(0.60)
			enemy.collision_mask = 1
			enemy.refresh_combat_pose()
		return
	enemy.advance(toward, speed, delta)


static func charge_contact(arena: Node, attacker: Actor, start: Vector3, heading: Vector3, radius: float) -> Vector3:
	var finish := attacker.position
	if attacker.get_slide_collision_count() > 0:
		# Use the path to the first wall, not any lateral slide after contact.
		finish = start + attacker.get_slide_collision(0).get_travel()
	return _forward_contact(arena, start, finish, heading, radius)


static func _forward_contact(arena: Node, start: Vector3, finish: Vector3, heading: Vector3, radius: float) -> Vector3:
	# Only the actual forward sweep can hit, not the space behind the attacker.
	var player: Vector3 = arena._player.position
	if (finish - start).dot(heading) <= 0.0 or (player - start).dot(heading) < 0.0:
		return Vector3.INF
	var contact := _closest_on_segment(start, finish, player)
	if contact.distance_squared_to(player) < radius * radius and (contact == player or not arena._wall_between(player, contact)):
		return contact
	return Vector3.INF


func _troll(arena: Node, enemy: Actor, delta: float, toward: Vector3, distance: float, speed: float) -> void:
	var at := enemy.position
	var following: bool = not enemy.player_attacked and arena._player.hp > 0 and distance > 1.4 and distance <= 8.0
	following = following and enemy.spell_push.length_squared() <= 0.04 and enemy.lift_time <= 0.0 and enemy.wind_throw_until <= arena._time
	if distance <= 8.0 and arena._time >= enemy.ai_ready:
		enemy.ai_ready = arena._time + 7.0
		_add_attack(arena, arena._player.position, 1.3, 2.0, 0.0, roundi(30.0 * enemy.attack_scale), false, enemy)
	if enemy.hp < enemy.max_hp * 0.30:
		speed *= 1.5
	_pursue(arena, enemy, delta, toward, distance, speed)
	arena._journal.troll_follow(enemy, following and enemy.position != at, delta)


func _tick_elite(arena: Node, enemy: Actor, delta: float) -> bool:
	var time: float = arena._time
	if enemy.elite == &"charge":
		return _elite_charge(arena, enemy, delta)
	if time < enemy.elite_ready:
		return false
	if enemy.elite == &"flame":
		_add_attack(arena, enemy.position, 0.62, 0.0, 2.0, roundi(8.0 * enemy.attack_scale), true, enemy)
		enemy.elite_ready = time + 0.75
	elif enemy.elite == &"summon":
		enemy.elite_ready = time + 10.0
		if arena._ordinary_enemy_slots() >= 2:
			arena._spawn(&"skeleton", arena._open_wave_position(enemy.position, Vector3.RIGHT * 0.8))
			arena._spawn(&"skeleton", arena._open_wave_position(enemy.position, Vector3.LEFT * 0.8))
	return false


func _elite_charge(arena: Node, enemy: Actor, delta: float) -> bool:
	if enemy.ai_mode == &"stone":
		return false
	if enemy.elite_stage == 0:
		if arena._time < enemy.elite_ready or enemy.position.distance_to(arena._player.position) > 6.0:
			return false
		enemy.elite_aim = enemy.position.direction_to(arena._player.position)
		enemy.elite_stage = 1
		enemy.elite_ready = arena._time + ELITE_CHARGE_SECONDS
	if enemy.elite_stage == 1:
		var launch := clampf(arena._time - enemy.elite_ready, 0.0, delta)
		if arena._time >= enemy.elite_ready:
			enemy.elite_ready += ELITE_CHARGE_SECONDS
			enemy.elite_stage = 2
		else:
			charge_warnings.append(enemy)
		if launch <= 0.000001:
			enemy.advance(Vector3.ZERO, 0, delta)
			enemy.sprite.modulate = Color("#ffc29c")
			return true
		delta = launch
	# Flight ignores walls during pursuit, but a committed charge uses normal wall collision.
	var travel := clampf(enemy.elite_ready - float(arena._time) + delta, 0.0, delta)
	var moving := travel > 0.000001
	var normal_mask := enemy.collision_mask
	var start := enemy.position
	if moving:
		enemy.collision_mask = normal_mask | 1
	enemy.advance(enemy.elite_aim if moving else Vector3.ZERO, ELITE_CHARGE_SPEED, travel if moving else delta)
	enemy.collision_mask = normal_mask
	var blocked := moving and enemy.get_slide_collision_count() > 0
	var hit := moving and charge_contact(arena, enemy, start, enemy.elite_aim, CHARGE_RADIUS).is_finite()
	if hit:
		_hit(arena, enemy, int(Catalog.PROFILES[enemy.kind][1]))
	if blocked or hit or arena._time >= enemy.elite_ready:
		enemy.elite_stage = 0
		enemy.elite_ready = arena._time + 5.0
	return true


func _add_attack(arena: Node, at: Vector3, radius: float, delay: float, duration: float, damage: int, flame: bool, source: Actor = null) -> void:
	var attack := Attack.new()
	attack.center = at
	attack.radius = radius
	var starts: float = arena._time + delay
	attack.due = starts + 1.0 if flame else starts
	attack.expires = starts + duration
	attack.damage = damage
	attack.flame = flame
	attack.source = ActorRef.new(source) if source != null else null
	if source != null and not flame and delay > 0.0:
		source.paint_windup_until = minf(attack.due, arena._time + 0.50)
	attack.source_id = &"elite_fire" if flame else &"troll_rock"
	var view := Ring.new()
	view.configure(radius, Color("#e46a40") if flame else Color("#e6ac65"))
	view.position = at + Vector3.UP * 0.036
	arena.add_child(view)
	attack.view = view
	_attacks.append(attack)


func advance_attacks(arena: Node, delta: float) -> void:
	_advance_bolts(arena, delta)
	for i in range(_attacks.size() - 1, -1, -1):
		var event := _attacks[i]
		var onset: float = arena._active_acid_onset_at(event.center) if event.flame else INF
		var quenched := onset < event.expires + GROUND_ATTACK_EPSILON
		var due: bool = arena._time + (GROUND_ATTACK_EPSILON if event.flame else 0.0) >= event.due
		# Rain wins a tie, but cannot undo a tick that preceded it in the same step.
		if due and onset >= event.due + GROUND_ATTACK_EPSILON:
			var actor := _source(event.source)
			if actor != null and not event.flame:
				actor.paint_release_at = arena._time
			if arena._player.position.distance_squared_to(event.center) <= event.radius * event.radius:
				if not event.flame or (arena._is_grounded(arena._player) and not arena._immune_to_ground_fire()):
					arena._hurt_player(event.damage, _source(event.source), event.source_id)
			event.due += 1.0
		if quenched:
			arena._combos.extinguished_fire(arena, event.center)
			_remove_ground_attack(i)
		elif event.due > event.expires + GROUND_ATTACK_EPSILON:
			if not event.flame:
				var rock: Node3D = arena._gem(event.center + Vector3.UP * 0.35, Color("#a99479"), 0.54)
				arena._expire_battle_visual(rock, 0.28)
			_remove_ground_attack(i)


func _remove_ground_attack(index: int) -> void:
	var view := _attacks[index].view
	view.hide()
	view.queue_free()
	_attacks.remove_at(index)


func _advance_bolts(arena: Node, delta: float) -> void:
	var player: Vector3 = arena._player.position + Vector3.UP * 0.60
	for i in range(_bolts.size() - 1, -1, -1):
		var bolt := _bolts[i]
		var travel_delta := minf(delta, bolt.remaining)
		var start := bolt.view.position
		var end := start + bolt.direction * bolt.speed * travel_delta
		bolt.remaining -= travel_delta
		var contact := _closest_on_segment(start, end, player)
		if contact.distance_squared_to(player) <= 0.34 * 0.34 and _bolt_reaches_player(arena, start, contact, player):
			if bolt.ignores_blizzard or not arena._regional_weather.blizzard_live(arena._time):
				arena._hurt_player(bolt.damage, _source(bolt.source), bolt.source_id)
			_recycle_bolt(i)
		elif bolt.remaining <= 0.0 or arena._wall_ray(start, end):
			_recycle_bolt(i)
		else:
			bolt.view.position = end


func _recycle_bolt(index: int) -> void:
	var bolt := _bolts[index]
	bolt.view.hide()
	bolt.source = null
	bolt.source_id = &""
	_free_bolts.append(bolt)
	_bolts.remove_at(index)


func _source(reference: ActorRef) -> Actor:
	return reference.get_ref() as Actor if reference != null else null


func _bolt_reaches_player(arena: Node, start: Vector3, contact: Vector3, player: Vector3) -> bool:
	if start != contact and arena._wall_ray(start, contact):
		return false
	# The player's hit radius can extend past a thin wall even while the player is in cover.
	return contact == player or not arena._wall_ray(contact, player)


static func _closest_on_segment(start: Vector3, finish: Vector3, point: Vector3) -> Vector3:
	var segment := finish - start
	var t := clampf((point - start).dot(segment) / maxf(segment.length_squared(), 0.00001), 0, 1)
	return start + segment * t


func _hit(arena: Node, enemy: Actor, damage: int, source: StringName = &"") -> void:
	enemy.paint_release_at = arena._time
	enemy.paint_windup_until = -INF
	arena._hurt_player(roundi(damage * enemy.attack_scale), enemy, source)
