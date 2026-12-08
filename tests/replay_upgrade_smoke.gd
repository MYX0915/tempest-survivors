extends "res://tests/expedition_replay.gd"


func _initialize() -> void:
	call_deferred("_test")


func _test() -> void:
	_profile_path = "user://replay-upgrade-smoke-%d.cfg" % OS.get_process_id()
	_remove_replay_profile()
	arena = ObservedArena.new()
	arena.profile_path = _profile_path
	arena.run_seed_override = 71342
	root.add_child(arena)
	arena.set_physics_process(false)
	var build: Build = arena._build
	build.choices.assign([Build.ARCANE, Build.CURSE, Build.HEAL])
	build.focused_choice = Build.ARCANE
	var valid := _upgrade_index() == 0
	_upgrade_path = "focus"
	valid = valid and _upgrade_index() == 0
	_upgrade_path = "slots"
	valid = valid and _upgrade_index() == 1
	arena._player.hp = 43
	valid = valid and _upgrade_index() == 2
	arena._player.hp = 44
	build.choices.assign([Build.ARCANE, Build.CURSE, Build.FIRE])
	valid = valid and _upgrade_index() == 1
	build.choices.assign([Build.TOME, Build.ARCANE])
	valid = valid and _upgrade_index() == 0
	_solo_weapon = true
	build.choices.assign([Build.CURSE, Build.ARCANE])
	valid = valid and _upgrade_index() == 1
	build.choices.assign([Build.CURSE, Build.FIRE])
	valid = valid and _upgrade_index() == 0
	_solo_weapon = false
	valid = valid and _test_evolution_target(build)
	valid = valid and _test_passive_collection(build)
	valid = valid and await _test_passive_collection_input(build)
	arena.queue_free()
	await process_frame
	_remove_replay_profile()
	if valid:
		print("PASS: replay upgrade strategies use only offered cards, keep the solo slot when possible, and preserve critical healing.")
	else:
		printerr("FAIL: unexpected replay upgrade selection")
	quit(0 if valid else 1)


func _test_evolution_target(build: Build) -> bool:
	_evolution_target = Build.BONE
	build.choices.assign([Build.CURSE, Build.BONE, Build.HEAL])
	var valid := _upgrade_index() == 1
	arena._player.hp = 43
	valid = valid and _upgrade_index() == 2
	arena._player.hp = 70
	build.choices.assign([Build.CURSE, Build.TATTOO, Build.ARCANE])
	valid = valid and _upgrade_index() == 1
	build.weapons[Build.BONE] = 2
	build.choices.assign([Build.ARCANE, Build.CURSE, Build.AFFINITY])
	valid = valid and _upgrade_index() == 2
	for id in [Build.TOME, Build.CORE, Build.FROST, Build.STORM_EYE, Build.TIDE]:
		build.passives[id] = 1
	build.choices.assign([Build.HOLY_BADGE, Build.ARCANE, Build.FIRE])
	valid = valid and _upgrade_index() == 1
	build.weapons[Build.BONE] = Build.WEAPON_CAP
	build.passives[Build.TATTOO] = Build.PASSIVES[Build.TATTOO][2]
	build.choices.assign([Build.TOME, Build.CURSE, Build.ARCANE])
	return valid and _upgrade_index() == 1


func _test_passive_collection(build: Build) -> bool:
	_evolution_target = &""
	_upgrade_path = "default"
	_collect_passives = true
	_frames = 1
	for id: StringName in build.passives:
		_passives_seen[id] = true
	var discarded := _collection_discard_index()
	if discarded < 0:
		return false
	var valid: bool = build.passives.keys()[discarded] != Build.TATTOO
	build.passives.erase(build.passives.keys()[discarded])
	build.choices.assign([Build.ARCANE, Build.HOLY_BADGE, Build.HEAL])
	valid = valid and _collection_discard_index() == -1 and _upgrade_index() == 1
	arena._player.hp = 40
	return valid and _upgrade_index() == 2


func _test_passive_collection_input(build: Build) -> bool:
	build.choices.clear()
	build.passives[Build.HOLY_BADGE] = 1
	arena._player.hp = 100
	arena.trace_passive_collection = true
	_frames = 0
	arena.set_physics_process(true)
	for tick in range(4):
		await physics_frame
		_frames += 1
		_drive("scout")
	arena.set_physics_process(false)
	_set_actions([])
	arena._coins = 300
	return arena.passive_discards == 1 and build.passives.size() == 5 and _shop_action() == &"shop_3"
