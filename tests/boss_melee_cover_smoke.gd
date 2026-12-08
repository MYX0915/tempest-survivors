extends SceneTree

const ARENA = preload("res://game/arena.tscn")
const Biomes = preload("res://game/biomes.gd")
const Witch = preload("res://game/bosses/plague_witch.gd")
const CENTER := Vector3(160, 0, 160)

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for kind: StringName in [&"lord", &"ember", &"rat"]:
		await _check_attack(kind)
	for failure in _failures:
		printerr("FAIL: ", failure)
	if _failures.is_empty():
		print("PASS: boss melee cover protects against bites and strikes, but not natural lightning.")
	quit(0 if _failures.is_empty() else 1)


func _check_attack(kind: StringName) -> void:
	var arena := ARENA.instantiate()
	arena.biome = Biomes.WASTES if kind == &"ember" else Biomes.WOODS
	arena.run_seed_override = 71342
	arena.profile_path = "user://qa-melee-cover-%s-%d.cfg" % [kind, OS.get_process_id()]
	root.add_child(arena)
	arena.set_physics_process(false)
	arena._world.follow(CENTER)
	var attacker := _prepare_attack(arena, kind)
	arena._world.block(CENTER + Vector3.UP * 0.65, Vector3(0.018, 1.3, 2.4), Color.WHITE, true)
	await physics_frame
	await physics_frame
	for dense in [false, true]:
		arena._crowd_static_rays = dense
		arena._player.hp = 100
		arena._player.hurt_time = 0.0
		attacker.cooldown = 0.0
		attacker.position = CENTER + Vector3.LEFT * 0.275
		arena._player.position = CENTER + Vector3.RIGHT * 0.275
		_check(arena._wall_between(attacker.position, arena._player.position), "%s fixture has low-profile cover (dense=%s)" % [kind, dense])
		arena._boss.tick(0.0, arena._player.position)
		_check(arena._player.hp == 100 and attacker.cooldown == 0.0, "%s does not hit or spend cooldown through the wall (dense=%s)" % [kind, dense])
		arena._player.hurt_time = 0.0
		attacker.cooldown = 0.0
		attacker.position += Vector3.BACK * 3.0
		arena._player.position += Vector3.BACK * 3.0
		var before: int = arena._player.hp
		arena._boss.tick(0.0, arena._player.position)
		var damage := 22 if kind == &"lord" else (13 if kind == &"ember" else 5)
		_check(arena._player.hp == before - damage and attacker.cooldown > 0.0, "%s still hits in the open (dense=%s)" % [kind, dense])
	arena._player.hp = 100
	arena._player.hurt_time = 0.0
	arena._player.position = CENTER + Vector3.RIGHT * 0.275
	arena._on_lightning(CENTER + Vector3.LEFT * 0.275)
	_check(arena._player.hp < 100 and arena._journal.last_hit == &"thunder", "natural lightning crosses the same cover")
	arena.free()
	await process_frame


func _prepare_attack(arena: Node, kind: StringName) -> Node3D:
	if kind == &"rat":
		var witch := Witch.new()
		witch.setup(arena)
		arena._register_boss(witch, CENTER + Vector3.BACK * 8.0)
		witch._summon_rats()
		return witch._rats[0]
	arena._spawn_boss(CENTER)
	var boss: Node = arena._boss
	if kind == &"ember":
		arena._damage_enemy(boss, 1250)
		for ember in boss._embers:
			ember.position = CENTER + Vector3.BACK * 9.0
		return boss._embers[0]
	arena._damage_enemy(boss, 1000)
	boss.tick(0.0, CENTER + Vector3.RIGHT * 4.0)
	return boss


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
