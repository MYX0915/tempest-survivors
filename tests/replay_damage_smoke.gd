extends "res://tests/expedition_replay.gd"

class CapturedArena extends ObservedArena:
	var progress: Array[Dictionary] = []

	func _progress_event(kind: String, fields: Dictionary) -> void:
		var record := fields.duplicate(true)
		record["kind"] = kind
		progress.append(record)

var _observed: Dictionary[int, Vector3i] = {}


func _initialize() -> void:
	call_deferred("_test")


func _test() -> void:
	_profile_path = "user://replay-damage-smoke-%d.cfg" % OS.get_process_id()
	_remove_replay_profile()
	arena = CapturedArena.new()
	arena.profile_path = _profile_path
	arena.run_seed_override = 71342
	root.add_child(arena)
	arena.set_physics_process(false)
	var at := Vector3(96, 0, 96)
	var troll: Actor = arena._spawn(&"troll", at)
	var skeleton: Actor = arena._spawn(&"skeleton", at)
	skeleton.hp = 3
	arena.progress_trace_until = 60
	arena._time = 59.99
	arena._damage_enemy(skeleton, 100, false, &"", &"arcane")
	arena._damage_enemy(troll, 12, true, &"thunder")
	arena._damage_enemy(troll, 4)
	var need := Build.cost_for(2)
	arena._award_xp(need)
	var expected_pick: StringName = arena._build.choices[0]
	arena._choose_upgrade(0)
	arena._choose_upgrade(-1)
	arena._hurt_player(7, troll)
	arena._hurt_player(7, troll)
	arena._apply_disaster_damage(5, Storm.THUNDER)
	_observe()
	var incomplete := _observed.is_empty()
	arena._time = 60.0
	arena._apply_disaster_damage(1, Storm.THUNDER)
	arena._damage_enemy(troll, 20, false, &"", &"arcane")
	_observe()
	arena._time = 539.99
	arena._damage_enemy(troll, 1)
	arena._time = 540.0
	arena._damage_enemy(troll, 60, false, &"", &"arcane")
	arena._time = 600.0
	arena._damage_enemy(troll, 10, true, &"thunder")
	arena._time = 1199.99
	_observe()
	incomplete = incomplete and not _observed.has(1200)
	arena._time = 1200.01
	_observe()
	_observe()
	var valid := incomplete and _observed.size() == 20 and _next_sample == 1260
	valid = valid and _observed.get(60) == Vector3i(3, 12, 4)
	valid = valid and _observed.get(120) == Vector3i(20, 0, 0)
	valid = valid and _observed.get(540) == Vector3i(0, 0, 1)
	valid = valid and _observed.get(600) == Vector3i(60, 0, 0)
	valid = valid and _observed.get(660) == Vector3i(0, 10, 0)
	valid = valid and _observed.get(1200) == Vector3i.ZERO
	var progress: Array[Dictionary] = arena.progress
	valid = valid and progress.size() == 7
	if progress.size() == 7:
		valid = valid and progress[0]["kind"] == "hit" and progress[0]["before"] == 3 and progress[0]["after"] == 0 and progress[0]["kills"] == 1
		valid = valid and progress[3]["kind"] == "xp" and progress[3]["gained"] == need and progress[3]["level"] == 2
		valid = valid and progress[4]["kind"] == "choice" and progress[4]["picked"] == expected_pick and progress[4]["offers"][0] == expected_pick
		valid = valid and _injury_matches(progress[5], &"troll", false, 100, 93)
		valid = valid and _injury_matches(progress[6], Storm.THUNDER, true, 93, 88)
	arena.queue_free()
	await process_frame
	_remove_replay_profile()
	if valid:
		print("PASS: replay reports fixed damage windows, actual HP loss, and bounded hit, injury, XP and choice traces.")
	else:
		printerr("FAIL: unexpected replay damage windows: ", _observed)
	quit(0 if valid else 1)


func _injury_matches(event: Dictionary, source: StringName, disaster: bool, before: int, after: int) -> bool:
	return (event["kind"] == "injury" and event["source"] == source and event["disaster"] == disaster
		and event["before"] == before and event["after"] == after)


func _sample() -> void:
	_observed[_next_sample] = arena.damage_windows.get(_next_sample, Vector3i.ZERO)
	super._sample()
