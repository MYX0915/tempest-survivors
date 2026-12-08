extends "res://tests/expedition_replay.gd"


func _initialize() -> void:
	call_deferred("_test")


func _test() -> void:
	var midgame := await _check_window(600)
	var terminal := await _check_window(1200)
	var valid := midgame and terminal
	if valid:
		print("PASS: HP ledger includes healing, same-step kills and retirement, and excludes both out-of-window hits.")
	else:
		printerr("FAIL: unexpected enemy HP ledger")
	quit(0 if valid else 1)


func _check_window(through: int) -> bool:
	_profile_path = "user://replay-health-window-%d.cfg" % OS.get_process_id()
	_remove_replay_profile()
	arena = ObservedArena.new()
	arena.profile_path = _profile_path
	arena.run_seed_override = 71342
	arena.trace_health = true
	arena.health_window_end = through
	root.add_child(arena)
	arena.set_physics_process(false)
	var starters := 0
	for enemy: Actor in arena._enemies:
		starters += enemy.hp
	var troll: Actor = arena._spawn(&"troll", Vector3(4, 0, 3))
	troll.hp = 20
	arena._time = through - 60.01
	arena._apply_enemy_damage(troll, 2, &"", Build.ARCANE)
	arena._time = through - 60.0
	arena._tick_player(1.0 / 60.0)
	troll.hp += 5
	arena._apply_enemy_damage(troll, 8, &"", Build.ARCANE)
	var goblin: Actor = arena._spawn(&"goblin", Vector3(4, 0, -3))
	goblin.hp = 5
	arena._apply_enemy_damage(goblin, 40, Storm.THUNDER)
	var distant: Actor = arena._spawn(&"skeleton", Vector3(196, 0, 196))
	distant.hp = 9
	arena._sync_health_window()
	arena._retire_distant_enemies()
	arena._sync_health_window()
	arena._time = float(through)
	arena._apply_enemy_damage(troll, 3, &"", Build.FIRE)
	arena._sync_health_window()

	var ledger: HealthWindow = arena.health_window
	var valid := _report_health_window()
	valid = valid and ledger.opening == starters + 18 and ledger.admitted == 14 and ledger.restored == 5
	valid = valid and ledger.withdrawn == 9 and ledger.remaining() == starters + 15 and ledger.damage == 13
	arena.queue_free()
	await process_frame
	_remove_replay_profile()
	return valid
