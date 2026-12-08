extends SceneTree

const Arena = preload("res://game/arena.gd")
const Motion = preload("res://game/painted_motion.gd")
const Gait = preload("res://game/painted_gait.gd")
const Actor = preload("res://game/actor.gd")
const HZ := 60.0
const WALKERS := [
	&"maud", &"werewolf", &"nyssa", &"kane", &"aisha", &"veyl", &"gareth", &"roland",
	&"skeleton", &"goblin", &"cultist", &"troll",
]
var _errors: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_drawings()
	_check_split_drawings()
	_check_playback()
	_check_battle_wiring()
	for issue in _errors:
		printerr("FAIL: ", issue)
	if _errors.is_empty():
		print("PASS: four distinct planted/contact and crossing poses, constant scale, split-elite gait and charge timing.")
	quit(int(not _errors.is_empty()))


func _check_drawings() -> void:
	for id: StringName in Gait.ROSTER:
		var signatures := {}
		var normalized_size := -1.0
		var widths: Array[float] = []
		for pose in Motion.GAIT_ORDER:
			var art := Motion.frame(id, pose)
			_check(Motion.is_gait(art), "%s uses the corrected clip instead of silently falling back" % id)
			if art == null:
				continue
			var picture := art.get_image()
			signatures[hash(picture.get_data())] = true
			widths.append(_foot_width(picture))
			var unit := Motion.units(art)
			_check(normalized_size < 0 or unit == normalized_size, "%s never rescales between gait phases" % id)
			normalized_size = unit
		_check(signatures.size() == 4, "%s has four different drawings" % id)
		if id in WALKERS and widths.size() == 4:
			_check(widths[0] - widths[1] > normalized_size * 0.12
				and widths[2] - widths[3] > normalized_size * 0.12,
				"%s has a genuinely narrower overlap of the feet on both passing frames" % id)


func _check_split_drawings() -> void:
	for id: StringName in Gait.SPLIT_ROSTER:
		var signatures := {}
		var units := -1.0
		for pose in Motion.GAIT_ORDER:
			var art := Motion.split_frame(id, pose)
			_check(Motion.is_gait(art), "split variant %s has all four dedicated gait drawings" % id)
			if art == null:
				continue
			_check(art != Motion.frame(id, pose), "split variant %s does not borrow the one-headed sprite" % id)
			signatures[hash(art.get_image().get_data())] = true
			_check(units < 0 or Motion.units(art) == units, "split variant %s holds drawing scale across steps" % id)
			units = Motion.units(art)
		_check(signatures.size() == 4, "split variant %s has four distinct drawings" % id)
	var charge := {}
	for phase in range(4):
		var art := Gait.split_wolf_charge(phase)
		if art != null:
			charge[hash(art.get_image().get_data())] = true
	_check(charge.size() == 4, "three-headed wolf has four distinct charge drawings")
	var dash := Gait.split_wolf_charge(2)
	var crouch := Gait.split_wolf_charge(0)
	var walk := Motion.split_frame(&"werewolf", Motion.STEP_A)
	if dash != null and crouch != null and walk != null:
		_check(Motion.units(dash) == Motion.units(walk)
			and Motion.body_padding(dash) > Motion.body_padding(crouch) + 16.0,
			"three-headed wolf keeps scale and has a real rise during takeoff")


func _foot_width(picture: Image) -> float:
	var left := picture.get_width()
	var right := 0
	for y in range(floori(picture.get_height() * 5.0 / 6.0), picture.get_height(), 2):
		for x in range(0, picture.get_width(), 2):
			if picture.get_pixel(x, y).a >= 0.61:
				left = mini(left, x)
				right = maxi(right, x)
	return maxf(0.0, right - left)


func _check_playback() -> void:
	var runner := Actor.new()
	runner.configure(&"mage")
	root.add_child(runner)
	var order: Array[int] = []
	var previous := Motion.IDLE
	for _i in range(int(HZ)):
		runner._track_painted_stride(4.7 / HZ, 4.7 / HZ, 1.0 / HZ)
		var pose := Motion.locomotion(runner)
		if pose != previous:
			order.append(pose)
			previous = pose
	_check(order.size() >= 8 and order.size() <= 10, "normal game speed no longer rapidly alternates two poses")
	for i in range(order.size()):
		_check(order[i] == Motion.GAIT_ORDER[i % 4], "one complete step occurs before changing support legs")
	var saved := runner.paint_distance
	var planted := Motion.locomotion(runner)
	runner._track_painted_stride(0.0, 0.0, 1.0 / HZ)
	_check(Motion.locomotion(runner) == planted and runner.paint_distance == saved,
		"a blocked tick holds the foot still instead of flashing idle")
	for i in range(7):
		runner._track_painted_stride(0.08, -0.002 if i % 2 == 0 else 0.002, 1.0 / HZ)
	_check(not runner.paint_left, "minor lateral oscillation cannot repeatedly mirror the character")
	runner._track_painted_stride(0.08, -0.08, 1.0 / HZ)
	_check(runner.paint_left, "a deliberate turn updates the animation facing promptly")
	for _i in range(10):
		runner._track_painted_stride(0.0, 0.0, 1.0 / HZ)
	_check(runner.paint_distance == 0.0 and Motion.locomotion(runner) == Motion.IDLE,
		"a genuine stop clears the completed step without stepping in place")
	runner.free()


func _check_battle_wiring() -> void:
	var arena := Arena.new()
	arena.art_preview_requested = true
	arena.profile_path = "user://gait-playback-check.cfg"
	root.add_child(arena)
	arena.set_physics_process(false)
	var walker := arena._spawn(&"skeleton", Vector3(4, 0, 3))
	var wolf := arena._spawn(&"werewolf", Vector3(5, 0, 3))
	walker.paint_moving = true
	walker.paint_distance = 0.54
	wolf.paint_moving = true
	wolf.paint_distance = 0.56
	arena._sync_crowd_visuals()
	var sketch := Motion.frame(&"skeleton", Motion.PASS_A)
	var bands := arena._crowd_visuals._bands
	_check(bands.has(sketch) and bands[sketch].used == 1 and not walker.sprite.visible,
		"ordinary enemies actually render the passing frame in combat batching")
	var view: Variant = wolf.get_meta(&"art_preview_view")
	_check(view.sprite.texture == Motion.frame(&"werewolf", Motion.PASS_A),
		"werewolf uses the new passing frame until its real charge starts")
	wolf.ai_mode = &"windup"
	arena._sync_crowd_visuals()
	_check(view.sprite.texture == arena._art_preview._wolf_frames[arena._art_preview.CROUCH],
		"the wolf does not walk over its deliberate charge preparation")
	arena._enemy_director.make_elite(arena, walker, &"split")
	arena._enemy_director.make_elite(arena, wolf, &"split")
	var health := walker.hp
	arena._sync_crowd_visuals()
	var drawn := Motion.split_frame(&"skeleton", Motion.PASS_A)
	_check(bands.has(drawn) and bands[drawn].used == 1 and walker.hp == health,
		"split skeletal gait uses crowd batching without changing enemy state")
	_check(view.sprite.texture == Gait.split_wolf_charge(arena._art_preview.CROUCH),
		"split wolf shows the three-headed crouch during the original warning window")
	wolf.ai_mode = &"charge"
	arena._sync_crowd_visuals()
	_check(view.sprite.texture == Gait.split_wolf_charge(arena._art_preview.LAUNCH),
		"locked charge starts with the three-headed launch pose")
	arena._time += 0.10
	arena._sync_crowd_visuals()
	_check(view.sprite.texture == Gait.split_wolf_charge(arena._art_preview.DASH),
		"charge advance uses the stretch pose within its existing timing")
	wolf.ai_mode = &"pursuit"
	arena._sync_crowd_visuals()
	_check(view.sprite.texture == Gait.split_wolf_charge(arena._art_preview.BRAKE),
		"the charge hands off to the three-headed braking pose")
	_check_flight_registration(arena)
	arena.free()


func _check_flight_registration(arena: Arena) -> void:
	var flier := arena._spawn(&"bat", Vector3(6, 0, 3))
	arena._enemy_director.make_elite(arena, flier, &"split")
	flier.paint_moving = true
	var axis := arena._camera.global_basis.y
	var prior := INF
	for i in range(Motion.GAIT_ORDER.size()):
		flier.paint_distance = 0.48 * (0.12 + i * 0.50)
		arena._sync_crowd_visuals()
		var art := Motion.split_frame(&"bat", Motion.GAIT_ORDER[i])
		var band: Variant = arena._crowd_visuals._bands.get(art)
		if band == null:
			_check(false, "split flight frame exists in the rendered batch")
			continue
		var unit := 1.05 * 1.15 / Motion.units(art)
		var contact: float = axis.dot(band.centers.position) + (Motion.body_padding(art) - art.get_height() * 0.5) * unit
		_check(prior == INF or absf(contact - prior) < 0.002, "wingtip motion leaves the body origin steady")
		prior = contact


func _check(condition: bool, label: String) -> void:
	if not condition:
		_errors.append(label)
