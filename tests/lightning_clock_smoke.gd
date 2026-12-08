extends SceneTree

const Arena = preload("res://game/arena.tscn")
const Build = preload("res://game/run_build.gd")
const Foresight = preload("res://game/storm_foresight.gd")
const STEP := 1.0 / 60.0
const STRIKE_STEP := 46 # First 60 Hz update after the 0.76-second warning.
const END_STEP := 180
var _failed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_bolt("dragon")
	await _test_bolt("natural")
	await _test_bolt("judgment")
	await _test_wave_countdown(true)
	await _test_wave_countdown(false)
	for source in ["natural", "dragon", "locked"]:
		await _test_warning_on_upgrade(source)
	if not _failed:
		print("PASS: lightning warnings, volley countdowns, impact frames and damage share the battle clock.")
	quit(1 if _failed else 0)


func _test_bolt(source: String) -> void:
	var arena := Arena.instantiate()
	arena.profile_path = "user://qa-lightning-clock-%s-%d.cfg" % [source, OS.get_process_id()]
	arena.run_seed_override = 90221
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	arena._time = 950.0
	var cast_at: float = arena._time
	var at: Vector3 = arena._player.position
	var enemy: Node
	var bolt: Node
	if source == "judgment":
		for actor: Node in arena._enemies:
			actor.queue_free()
		arena._enemies.clear()
		enemy = arena._spawn(&"troll", at + Vector3.RIGHT * 2)
		arena._build.weapons[Build.CHAIN] = 8
		arena._build.passives[Build.STORM_EYE] = 6
		_check(arena._elemental._cast_judgment_bolt(arena), "Judgment can cast at the fixture target")
		bolt = arena._elemental._bolts[0]
	else:
		bolt = arena._add_lightning(at, source == "natural", &"dragon_lightning" if source == "dragon" else &"")
	var fx: Node = bolt.get_child(0)
	var hp_before: int = enemy.hp if enemy != null else arena._player.hp
	for frame in range(1 if source == "natural" else 0, END_STEP + 1):
		arena._time = cast_at + STEP * frame
		_advance(arena, source)
		if frame in [STRIKE_STEP - 1, STRIKE_STEP, END_STEP]:
			var struck: bool = bolt.has_struck()
			_check(struck == (frame >= STRIKE_STEP), "%s warning ends on step %d, observed struck=%s at step %d" % [source, STRIKE_STEP, struck, frame])
			var hp: int = enemy.hp if enemy != null else arena._player.hp
			_check((hp == hp_before) == (frame < STRIKE_STEP), "%s damage matches warning at step %d" % [source, frame])
		if frame == STRIKE_STEP:
			_check(fx._frame_index == 19, "%s impact uses atlas frame 19 on its damage step" % source)
			var hp_after: int = enemy.hp if enemy != null else arena._player.hp
			arena._player.hurt_time = 0.0
			_advance(arena, source)
			_check((enemy.hp if enemy != null else arena._player.hp) == hp_after, "%s cannot strike twice at one battle time" % source)
	_check(bolt.is_queued_for_deletion() and not bolt.is_visible_in_tree(), "%s lightning hides at 3 seconds" % source)
	arena.queue_free()
	await process_frame


func _test_wave_countdown(natural: bool) -> void:
	var arena := Arena.instantiate()
	arena.profile_path = "user://qa-lightning-countdown-%d-%d.cfg" % [OS.get_process_id(), int(natural)]
	arena.run_seed_override = 90221
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	arena._storm.next_impact = INF
	var due := 322.0
	arena._time = due - 2.0
	if natural:
		arena._start_disaster(&"thunder", Vector3.RIGHT * 12.0, due)
	else:
		arena._queue_extra_thunder(due, Vector3.RIGHT * 12.0)
	_check(is_equal_approx(arena._pending_thunder_outlook().x, 2.0), "before its marker the first bolt uses the scheduled outlook")
	# This step reaches the marker deadline late, as a nonaligned physics tick can.
	var delay := 0.010
	arena._time = due - 0.76 + delay
	arena._tick_storm(0.0)
	var first: Node = arena._strikes.back()
	_check(is_equal_approx(first.started_at, arena._time) and not first.has_struck(), "a late ordinary bolt still starts a new full warning")
	arena._time = due + 0.004
	arena._tick_storm(0.0)
	arena._update_hud()
	_check(not first.has_struck() and arena._hud._lightning_warnings.visible, "the circle remains before the full lead elapses")
	_check(absf(arena._pending_thunder_outlook().x - 0.006) < 0.000001, "first-bolt countdown follows the real circle and does not disappear early (natural=%s)" % natural)
	var pending: Label = arena._hud._pending_weather
	_check(pending.visible and pending.text.ends_with("雷暴 1秒"), "HUD still displays the first-bolt countdown after the estimated deadline")
	arena._time = due + delay - 0.00005
	arena._tick_storm(0.0)
	arena._update_hud()
	_check(first.has_struck() and not arena._hud._lightning_warnings.visible and not pending.visible and arena._pending_thunder_outlook() == Vector2.ZERO,
		"countdown and circle end when the first bolt strikes")
	arena.queue_free()
	await process_frame


func _advance(arena: Node, source: String) -> void:
	if source == "judgment":
		arena._elemental.advance(arena, STEP)
	else:
		arena._advance_hazards(arena._strikes, STEP)


func _test_warning_on_upgrade(source: String) -> void:
	var arena := Arena.instantiate()
	arena.profile_path = "user://qa-lightning-upgrade-%d-%s.cfg" % [OS.get_process_id(), source]
	arena.run_seed_override = 90221
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	arena._spawn_wait = INF
	arena._goblin_at = INF
	arena._enemy_director.spawning = false
	arena._storm.next_impact = INF
	arena._time = 40.0
	var center: Vector3 = arena._player.position
	var due := 40.76
	var bolt: Node
	if source == "locked":
		var forecast := Foresight.new()
		forecast.anchor = center
		arena._start_disaster(&"thunder", Vector3.ZERO, due, forecast)
		forecast.free()
	else:
		bolt = arena._add_lightning(center, source == "natural", &"dragon_lightning" if source == "dragon" else &"")
	arena._time = due - (STEP + 0.00005 if source == "locked" else STEP * 0.5)
	var later: Node = arena._add_lightning(center + Vector3.RIGHT * 4.0)
	arena._update_hud()
	var warnings: Node2D = arena._hud._lightning_warnings
	_check(_visible_rings(warnings) == 2, "both the current and later strikes have real warnings: " + source)
	arena._spawn_xp_orb(center, 5)
	arena._physics_process(STEP)
	var paused_at: float = arena._time
	_check(paused and arena._pending_weather_step > 0.0 and arena._player.hp == 100,
		"XP pauses before the scheduled lightning damage: " + source)
	_check(_visible_rings(warnings) == 1 and warnings.get_child(0).position == arena._camera.unproject_position(later.position + Vector3.UP * 0.034).round(),
		"the due circle disappears without clearing the later warning: " + source)
	if source == "locked":
		_check(arena._pending_thunder_outlook() == Vector2.ZERO, "the locked countdown and circle use the same deadline tolerance")
	arena._choose_upgrade(0)
	arena._physics_process(STEP)
	if source == "locked":
		bolt = arena._strikes.back()
	_check(not paused and bolt != null and bolt.has_struck() and not later.has_struck() and arena._player.hp == 77,
		"resuming applies only the deferred strike: " + source)
	arena._time = paused_at
	arena._tick_storm(0.0)
	_check(arena._player.hp == 77, "the same scheduled strike cannot damage twice: " + source)
	arena.queue_free()
	await process_frame


func _visible_rings(warnings: Node2D) -> int:
	var count := 0
	for node in warnings.get_children():
		count += int(node.is_visible_in_tree())
	return count


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		printerr("FAIL: ", message)
