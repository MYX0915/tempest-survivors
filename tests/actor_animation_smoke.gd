extends SceneTree

const Actor = preload("res://game/actor.gd")
const Crowd = preload("res://game/enemy_crowd_visuals.gd")
const Walls = preload("res://game/crowd_walls.gd")
const Characters = preload("res://game/characters.gd")
const MAUD_SKIN := preload("res://assets/actors/maud-gold.svg")
const STEP := 1.0 / 60.0

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var player := _actor(&"mage")
	var base := player.sprite.texture
	for i in range(66):
		player.advance(Vector3.ZERO, 4.0, STEP)
	_check(player.position == Vector3.ZERO and player.sprite.texture == Actor.IDLE_ART, "idle changes only the visual pose")
	player.advance(Vector3.RIGHT, 4.0, STEP)
	_check(player.sprite.texture == Actor.STRIDE_ART[base][0] and player.position.x > 0.0, "movement starts a visible step")
	player.advance(Vector3.LEFT, 4.0, STEP)
	_check(player.sprite.flip_h, "turning mirrors the actual stride")
	player.take_hit(1)
	player.advance(Vector3.RIGHT, 8.8, STEP, false)
	_check(player.sprite.texture == Actor.HURT_ART and player.portrait_art() == base, "hurt overrides strides without replacing portrait art")
	for i in range(16):
		player.advance(Vector3.ZERO, 4.0, STEP)
	_check(player.sprite.texture != Actor.HURT_ART and player.hp == 99, "hit pose clears without touching damage")
	player.sprite.texture = MAUD_SKIN
	player.advance(Vector3.RIGHT, 4.0, STEP)
	_check(player.sprite.texture == MAUD_SKIN and player.portrait_art() == MAUD_SKIN, "unknown skin keeps its own art")
	_test_stride_distance()
	_test_remaining_heroes()
	_test_telegraphed_poses()
	_test_crowd()
	for issue in failures:
		printerr("FAIL: ", issue)
	if failures.is_empty():
		print("PASS: idle, step and hurt poses; distance cadence; mirrored motion, elite art, crowd frames and pool reset.")
	quit(int(not failures.is_empty()))


func _test_stride_distance() -> void:
	var slow := _actor(&"skeleton")
	var fast := _actor(&"skeleton")
	for i in range(35):
		slow.advance(Vector3.RIGHT, 2.0, STEP)
	for i in range(17):
		fast.advance(Vector3.RIGHT, 4.0, STEP)
	_check(absf(slow.position.x - fast.position.x) < 0.05 and slow.sprite.texture == fast.sprite.texture,
		"equal distance produces the same stride frame across movement speeds")
	var blocked := _actor(&"skeleton")
	blocked.crowd_walls.add_box(Vector3(0.40, 0.0, 0.0), Vector3(0.26, 1.0, 2.0))
	var base := blocked.sprite.texture
	for i in range(30):
		blocked.advance(Vector3.RIGHT, 4.0, STEP)
	_check(blocked.position == Vector3.ZERO and blocked.sprite.texture == base, "pushing into a wall does not play footsteps")


func _test_remaining_heroes() -> void:
	for id: StringName in Characters.ORDER:
		var player := _actor(&"mage")
		var base: Texture2D = Characters.DATA[id]["art"]
		player.sprite.texture = base
		var seen := {}
		for i in range(24):
			player.advance(Vector3.RIGHT, 4.0, STEP)
			seen[player.sprite.texture] = true
		_check(seen.size() == 3 and player.portrait_art() == base, "all default heroes have distinct steps and their original portrait")
		var image := base.get_image()
		for frame: Texture2D in Actor.STRIDE_ART[base]:
			var pixels := frame.get_image()
			_check(pixels.get_size() == image.get_size() and not pixels.has_mipmaps(), "hero frame has the original canvas")
			_check(pixels.get_pixel(15, 19).is_equal_approx(image.get_pixel(15, 19)), "armour and face pixels stay on the original anchors")


func _test_telegraphed_poses() -> void:
	var wolf := _actor(&"werewolf")
	wolf.ai_mode = &"windup"
	wolf.aim_direction = Vector3.LEFT
	wolf.refresh_combat_pose()
	_check(wolf.sprite.texture == Actor.WOLF_WINDUP and wolf.sprite.flip_h and wolf.position == Vector3.ZERO,
		"stationary wolf immediately crouches toward its locked charge")
	wolf.ai_mode = &"pursuit"
	wolf.refresh_combat_pose()
	_check(wolf.sprite.texture == Actor.WOLF_ART, "cancelling a windup clears the visual pose")
	var gargoyle := _actor(&"gargoyle")
	gargoyle.ai_mode = &"dive"
	gargoyle.refresh_combat_pose()
	_check(gargoyle.sprite.texture == Actor.GARGOYLE_DIVE, "the dive starts with tucked wings")
	gargoyle.ai_mode = &"stone"
	gargoyle.refresh_combat_pose()
	_check(gargoyle.sprite.texture == Actor.GARGOYLE_ART, "landing clears the dive pose in the same step")
	var lord := _actor(&"gargoyle_lord")
	lord.advance(Vector3.RIGHT, 4.0, STEP)
	_check(lord.sprite.texture == Actor.GARGOYLE_ART, "bosses keep their own art and don't borrow the common enemy clip")


func _test_crowd() -> void:
	var crowd := Crowd.new()
	root.add_child(crowd)
	for kind: StringName in Actor.EnemyCatalog.PROFILES:
		var enemy := _actor(kind)
		var base := enemy.sprite.texture
		var seen := {}
		var actors: Array[Actor] = [enemy]
		for i in range(38):
			enemy.advance(Vector3.RIGHT, 3.4, STEP)
			seen[enemy.sprite.texture] = true
		_check(seen.size() == 3 and seen.has(base), "base and both animated phases are reached for " + kind)
		for frame: Texture2D in seen:
			_check(frame.get_size() == base.get_size() and not frame.get_image().has_mipmaps(),
				"frames preserve the nearest sampled sprite footprint for " + kind)
		crowd.sync(actors, Basis.IDENTITY, true)
		var band = crowd._bands[enemy.sprite.texture]
		_check(not enemy.sprite.visible and band.view.multimesh.visible_instance_count == 1, "dense path draws the current frame for " + kind)
		crowd.sync(actors, Basis.IDENTITY, false)
		_check(enemy.sprite.visible, "sparse path restores the same sprite")
		enemy.reset_life(Vector3.ZERO)
		_check(enemy.sprite.texture == base, "recycled actor does not inherit its old frame")
		enemy.stun_time = 0.5
		enemy.advance(Vector3.RIGHT, 4.0, STEP)
		_check(enemy.sprite.texture == base and enemy.position == Vector3.ZERO, "stun prevents stepping without travel")
		enemy.sprite.texture = Actor.EnemyCatalog.split_sprite(kind)
		var elite_art := enemy.sprite.texture
		enemy.stun_time = 0.0
		enemy.advance(Vector3.RIGHT, 4.0, STEP)
		_check(enemy.sprite.texture == elite_art, "split elite preserves its original sprite for " + kind)


func _actor(kind: StringName) -> Actor:
	var actor := Actor.new()
	actor.configure(kind)
	root.add_child(actor)
	actor.crowd_walls = Walls.new()
	actor.set_physics_process(false)
	return actor


func _check(ok: bool, context: String) -> void:
	if not ok:
		failures.append(context)
