extends SceneTree

const Arena = preload("res://game/arena.tscn")
const Witch = preload("res://game/bosses/plague_witch.gd")
const STEP := 1.0 / 60.0
const THROWN_AT := 1080.0
const LAND_FRAME := 60
const FIRST_TICK := 120
const END_FRAME := 660

var _failed := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var arena := Arena.instantiate()
	arena.profile_path = "user://qa-poison-clock-%d.cfg" % OS.get_process_id()
	arena.run_seed_override = 90221
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	arena._time = THROWN_AT
	var witch := Witch.new()
	witch.setup(arena)
	arena._witch = witch
	arena._register_boss(witch, Vector3(6, 0, 0))
	var landing: Vector3 = arena._player.position
	arena._player.max_hp = 200
	arena._player.hp = 200
	witch._throw_bottle(landing)
	var bottle: Node = arena._poison_bottles[0]
	_check(bottle._bottle.position.is_equal_approx(witch.position + Vector3.UP * 1.55 - landing), "the newly thrown bottle starts at the witch before the hazard update")
	for frame in range(END_FRAME + 1):
		arena._time = THROWN_AT + frame * STEP
		arena._player.hurt_time = 0.0
		arena._advance_hazards(arena._poison_bottles, STEP)
		if frame in [LAND_FRAME - 1, LAND_FRAME, END_FRAME - 1, END_FRAME]:
			_check_outlines(bottle, frame)
		if frame in [FIRST_TICK - 1, FIRST_TICK, END_FRAME - 1, END_FRAME]:
			var ticks := clampi(floori(frame / 60.0) - 1, 0, 10)
			_check(arena._player.hp == 200 - ticks * 10, "poison damage at step %d: expected HP %d, got %d" % [frame, 200 - ticks * 10, arena._player.hp])
		if frame == FIRST_TICK:
			arena._player.hurt_time = 0.0
			arena._advance_hazards(arena._poison_bottles, STEP)
			_check(arena._player.hp == 190, "a second update at the same battle time cannot repeat a poison tick")
			arena._damage_enemy(witch, 2000)
			arena._damage_enemy(witch, 2000)
			_check(arena._witch == null, "the poison patch outlives its defeated caster")
	_check(arena._poison_bottles.is_empty() and not bottle.is_visible_in_tree(), "expired poison is hidden and removed on its last tick")
	arena.queue_free()
	await process_frame
	if not _failed:
		print("PASS: the bottle lands after 60 steps; poison ticks from step 120 through 660 and hides on expiration.")
	quit(1 if _failed else 0)


func _check_outlines(bottle: Node, frame: int) -> void:
	var warning: Array[MeshInstance3D] = []
	var active: Array[MeshInstance3D] = []
	bottle.collect_outlines(warning, active)
	_check(warning.size() == int(frame < LAND_FRAME)
		and active.size() == int(frame >= LAND_FRAME and frame < END_FRAME), "poison outlines match the landing and expiration at step %d" % frame)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		printerr("FAIL: ", message)
