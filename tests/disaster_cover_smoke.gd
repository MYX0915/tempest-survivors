extends SceneTree

const Arena = preload("res://game/arena.tscn")
const Storm = preload("res://game/storm.gd")
const SnowMaiden = preload("res://game/bosses/snow_maiden.gd")
const EnemyGrid = preload("res://game/enemy_grid.gd")
const ORIGIN := Vector3(14.7, 0, -10.0)
const START := 100.0

enum Cover { NONE, TERRAIN, ICE }

var _failed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for kind: StringName in Storm.NAMES:
		var open: Array[Vector2i] = await _sample(kind, Cover.NONE)
		var terrain: Array[Vector2i] = await _sample(kind, Cover.TERRAIN)
		var ice: Array[Vector2i] = await _sample(kind, Cover.ICE)
		_check(not open.is_empty(), "%s has a damage sample" % kind)
		for damage: Vector2i in open:
			_check(damage.x > 0 and damage.y > 0, "%s hits player and enemy without a wall: %s" % [kind, damage])
		_check(terrain == open and ice == open, "%s: terrain=%s and ice=%s match open damage %s" % [kind, terrain, ice, open])
		print("%s player/enemy damage: open=%s terrain=%s ice=%s" % [kind, open, terrain, ice])
	if not _failed:
		print("PASS: all eight natural disasters damage both sides identically in the open, across static terrain and across a live ice wall.")
	quit(1 if _failed else 0)


func _sample(kind: StringName, cover: Cover) -> Array[Vector2i]:
	var arena := Arena.instantiate()
	arena.profile_path = "user://qa-disaster-cover-%s-%d-%d.cfg" % [kind, cover, OS.get_process_id()]
	arena.run_seed_override = 90221
	root.add_child(arena)
	arena.set_physics_process(false)
	arena._time = START
	var axis := Vector3.BACK.rotated(Vector3.UP, 0.5)
	var across := Vector3.UP.cross(axis)
	arena._player.position = ORIGIN + axis * 0.75 - across * 0.13
	var enemy: Node = arena._spawn(&"troll", ORIGIN + axis * 0.75 + across * 0.13)
	# Keep the production dense-crowd path eligible without adding targets near the test ring.
	while arena._enemies.size() < EnemyGrid.BUILDS_AT:
		arena._spawn(&"skeleton", Vector3(-12, 0, 13) + Vector3.RIGHT * arena._enemies.size() * 0.1)
	if cover == Cover.TERRAIN:
		arena._world.block(ORIGIN + axis * 0.34 + Vector3.UP * 0.65, Vector3(1.30, 1.30, 0.12), Color.WHITE, true)
	elif cover == Cover.ICE:
		var snow := SnowMaiden.new()
		snow.setup(arena)
		arena._register_boss(snow, ORIGIN + axis * 5.0)
		snow._build_wall(ORIGIN - axis * 1.21)
		# All samples evaluate a wall already in place when harm occurs, including late cold ticks.
		snow._wall_end = START + 20.0
	await physics_frame
	for dense in [false, true]:
		arena.crowd_motion_enabled = dense
		arena._tick_enemies(0.0)
		_check(arena._crowd_static_rays == (dense and cover != Cover.ICE), "%s: expected active collision path (cover=%d, dense=%s)" % [kind, cover, dense])
		for at: Vector3 in [arena._player.position, enemy.position]:
			_check(arena._wall_between(ORIGIN, at) == (cover != Cover.NONE), "%s: movement ray confirms cover (cover=%d, dense=%s)" % [kind, cover, dense])
			var contact: Vector3 = arena._wall_contact(ORIGIN + Vector3.UP * 0.58, at + Vector3.UP * 0.58)
			_check(contact.is_finite() == (cover != Cover.NONE), "%s: projectile ray confirms cover (cover=%d, dense=%s)" % [kind, cover, dense])
	var damage: Array[Vector2i] = _damage_samples(arena, kind, enemy)
	arena.queue_free()
	await process_frame
	return damage


func _damage_samples(arena: Node, kind: StringName, enemy: Node) -> Array[Vector2i]:
	var before := _health(arena, enemy)
	var target: Vector3 = enemy.position
	match kind:
		Storm.METEOR:
			var meteor: Node = arena._add_meteor(ORIGIN)
			arena._time = START + 3.0
			meteor.advance(arena._time)
			var impact := before - _health(arena, enemy)
			enemy = arena._spawn(&"troll", target)
			before = _health(arena, enemy)
			arena._player.hurt_time = 0.0
			arena._time = START + 4.0
			# Sample after landing at the same point, independently of displacement.
			arena._player.advance(Vector3.ZERO, 0.0, 0.21)
			meteor.advance(arena._time)
			return [impact, before - _health(arena, enemy)]
		Storm.THUNDER:
			var bolt: Node = arena._add_lightning(ORIGIN, true)
			arena._time = START + 0.76
			bolt.advance(arena._time)
		Storm.ACID:
			var acid: Node = arena._add_acid(ORIGIN, true)
			for elapsed in [2.0, 3.0]:
				arena._time = START + elapsed
				acid.advance(arena._time)
		Storm.QUAKE, Storm.MAGMA, Storm.BLIZZARD:
			var event: RefCounted = arena._regional_weather.start(arena, kind, ORIGIN)
			arena._time = event.starts
			arena._regional_weather.advance(arena)
			if kind == Storm.QUAKE:
				_check(arena._player.lift_time > 0.0 and enemy.hp == 0, "quake eruption affects both sides")
				# Use a fresh enemy in the same strip to check the first periodic damage.
				enemy = arena._spawn(&"troll", target)
				before = _health(arena, enemy)
			arena._time = event.starts + (11.0 if kind == Storm.BLIZZARD else 1.0)
			arena._regional_weather.advance(arena)
		Storm.TORNADO, Storm.FLOOD:
			arena._volumes.start(arena, kind, ORIGIN, 1.0)
			for elapsed in ([2.0, 3.0] if kind == Storm.TORNADO else [10.0, 11.0]):
				arena._time = START + elapsed
				arena._volumes.advance(arena, 0.0)
		_:
			return []
	return [before - _health(arena, enemy)]


func _health(arena: Node, enemy: Node) -> Vector2i:
	return Vector2i(arena._player.hp, enemy.hp)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		printerr("FAIL: ", message)
