extends SceneTree

const ARENA := preload("res://game/arena.tscn")
const Biomes = preload("res://game/biomes.gd")
const Ruins = preload("res://game/ruins.gd")
const Build = preload("res://game/run_build.gd")
const Storm = preload("res://game/storm.gd")

const FIELD := Vector3(-160, 0, 128)

var _failures: Array[String] = []
var _preview: Image
var _preview_path := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and DisplayServer.get_name() != "headless":
		_preview_path = args[0]
		_preview = Image.create_empty(960, 540, false, Image.FORMAT_RGBA8)
	await _test_woods()
	await _test_wastes()
	await _test_lava_footing()
	for kind: StringName in [&"lava", Storm.MAGMA, Storm.TORNADO]:
		await _test_lifted_ground_fire(kind)
	await _test_enemy_footing(Biomes.WASTES)
	await _test_enemy_footing(Biomes.KING)
	await _test_tide_landing(false)
	await _test_tide_landing(true)
	await _test_frost()
	await _test_king()
	if _preview != null:
		_preview.resize(1920, 1080, Image.INTERPOLATE_NEAREST)
		_check(_preview.save_png(_preview_path) == OK, "four-biome terrain preview saved")
	for message in _failures:
		printerr("FAIL: ", message)
	if _failures.is_empty():
		print("PASS: frontier conductivity, lava and tide footing, lifted and grounded fire contacts, fire tornado, persistent broken ice, and rising banks.")
	quit(0 if _failures.is_empty() else 1)


func _test_woods() -> void:
	var arena := await _fixture(Biomes.WOODS)
	var site: Ruins.FrontierSite = arena._world.frontier_site_at(FIELD)
	arena._player.position = site.at + Vector3.RIGHT * 1.5
	var foe: Node = arena._spawn(&"troll", site.at - Vector3.RIGHT * 1.5)
	_check(arena._is_water_at(arena._player.position), "frontier pond is classified as water")
	arena._on_lightning(site.at)
	_check(arena._player.hp < 100 and foe.hp == 285, "pond conducts lightning beyond the direct hit radius for both factions")
	await _capture(arena, site.at, Vector2i.ZERO)
	await _dispose(arena)


func _test_wastes() -> void:
	var arena := await _fixture(Biomes.WASTES)
	var site: Ruins.FrontierSite = arena._world.frontier_site_at(FIELD)
	arena._player.position = site.at
	var foe: Node = arena._spawn(&"troll", site.at + Vector3.RIGHT * 0.6)
	var flyer: Node = arena._spawn(&"bat", site.at)
	arena._time = 1.0
	arena._terrain.apply_player_damage(arena)
	arena._terrain.apply_enemy_damage(arena)
	_check(arena._player.hp == 89 and foe.hp == 275 and flyer.hp == 15, "frontier lava harms both sides on the ground and spares flying units")
	_check(not arena._is_water_at(site.at), "lava is not a conductive pool")
	arena._build.perks.append(Build.FIRE_TWISTER)
	arena._volumes.start(arena, Storm.TORNADO, site.at)
	arena._time += 2.0
	arena._volumes.advance(arena, 0.0)
	_check(arena._volumes._twisters[0].fire, "frontier lava ignites a real tornado")
	await _capture(arena, site.at, Vector2i(480, 0))
	await _dispose(arena)


func _test_lava_footing() -> void:
	var arena := await _fixture(Biomes.WASTES)
	var site: Ruins.FrontierSite = arena._world.frontier_site_at(FIELD)
	var edge := site.at + Vector3.RIGHT * site.radius
	arena._player.position = edge - Vector3.RIGHT * 0.03
	arena._time = 0.99
	Input.action_press(&"move_east")
	arena._physics_process(1.0 / 60.0)
	Input.action_release(&"move_east")
	_check(not arena._terrain.lava_at(arena._player.position) and arena._player.hp == 100, "stepping out before the lava tick avoids it")
	arena._player.position = edge + Vector3.RIGHT * 0.03
	arena._player.hp = 10
	arena._time = 1.99
	arena._build.weapons.assign({Build.ICE: 1})
	arena._spawn(&"troll", edge + Vector3.RIGHT * 2.0)
	var wet_enemy: Node = arena._spawn(&"troll", site.at)
	await physics_frame
	Input.action_press(&"move_west")
	arena._physics_process(1.0 / 60.0)
	Input.action_release(&"move_west")
	_check(arena._terrain.lava_at(arena._player.position) and arena._player.hp == 0 and arena._journal.last_hit == Storm.MAGMA, "entering on the lava tick takes damage at the new position")
	_check(arena._shots.is_empty(), "a lethal lava tick prevents that frame's new spell")
	_check(wet_enemy.hp == wet_enemy.max_hp - 25, "a lethal lava tick still damages the enemy in the same lava")
	_check(is_equal_approx(wet_enemy.burning_until, arena._time + 5.0), "natural terrain lava still sets five seconds of burning")
	await _dispose(arena)


func _test_lifted_ground_fire(kind: StringName) -> void:
	var arena := await _fixture(Biomes.WASTES)
	var site: Ruins.FrontierSite = arena._world.frontier_site_at(FIELD)
	var center := site.at
	var event: Variant
	if kind == Storm.MAGMA:
		event = arena._regional_weather.start(arena, kind, center)
		center = event.lines[0].position.slide(Vector3.UP)
	elif kind == Storm.TORNADO:
		arena._volumes._leave_scorch(arena, center)
	var player: Node = arena._player
	player.position = center
	var foe: Node = arena._spawn(&"troll", center)
	var flyer: Node = arena._spawn(&"bat", center)
	player.lift_time = 0.25
	foe.lift_time = 0.25
	arena._time = event.tick_at if kind == Storm.MAGMA else 0.99
	_tick_ground_fire(arena, kind)
	_check(player.hp == player.max_hp and foe.hp == foe.max_hp and foe.burning_until <= arena._time, "%s does not damage or ignite lifted actors" % kind)
	_check(flyer.hp == flyer.max_hp, "%s does not damage a flying monster" % kind)
	player.advance(Vector3.ZERO, 0.0, 0.25)
	foe.advance(Vector3.ZERO, 0.0, 0.25)
	arena._time += 1.0
	_tick_ground_fire(arena, kind)
	var amount := 23 if kind == Storm.TORNADO else 11
	_check(player.hp == player.max_hp - amount and foe.hp == foe.max_hp - 25 and foe.burning_until > arena._time, "%s resumes normal damage and burning on landing" % kind)
	if kind == &"lava":
		player.lift_time = 0.25
		foe.lift_time = 0.25
		arena._on_lightning(center)
		_check(player.hp == player.max_hp - amount - 23 and foe.hp == foe.max_hp - 50, "a lightning strike still damages both lifted actors")
	await _dispose(arena)


func _tick_ground_fire(arena: Node, kind: StringName) -> void:
	match kind:
		&"lava":
			arena._terrain.apply_player_damage(arena)
			arena._terrain.apply_enemy_damage(arena)
		Storm.MAGMA:
			arena._regional_weather.advance(arena)
		Storm.TORNADO:
			arena._volumes._tick_scorches(arena)


func _test_enemy_footing(biome: StringName) -> void:
	var arena := await _fixture(biome)
	var site: Ruins.FrontierSite = arena._world.frontier_site_at(FIELD)
	var tide := biome == Biomes.KING
	var radius := site.radius + (Ruins.FRONTIER_TIDE_EXTENSION if tide else 0.0)
	var edge := site.at + Vector3.RIGHT * radius
	arena._player.position = edge + Vector3.RIGHT * 4.0
	arena._build.weapons.clear()
	var entering: Node = arena._spawn(&"troll", edge + Vector3.RIGHT * 0.02)
	var leaving: Node = arena._spawn(&"troll", edge - Vector3.RIGHT * 0.02)
	entering.stun_time = 1.0
	leaving.stun_time = 1.0
	entering.spell_push = Vector3.LEFT * 4.0
	leaving.spell_push = Vector3.RIGHT * 4.0
	arena._time = (90.0 if tide else 1.0) - 0.01
	arena._physics_process(1.0 / 60.0)
	_check(entering.position.x < edge.x and leaving.position.x > edge.x, "both enemies cross the actual terrain boundary (%s)" % biome)
	_check(entering.hp == entering.max_hp - (8 if tide else 25) and leaving.hp == leaving.max_hp, "only the enemy that ends its movement in the terrain takes damage (%s)" % biome)
	await _dispose(arena)


func _test_tide_landing(frontier: bool) -> void:
	var arena := await _fixture(Biomes.KING)
	var bank := Vector3(10.65, 0, 0)
	if frontier:
		var site: Ruins.FrontierSite = arena._world.frontier_site_at(FIELD)
		bank = site.at + Vector3.RIGHT * (site.radius + 0.35)
	else:
		arena._world.follow(Vector3.ZERO)
	var label := "frontier" if frontier else "authored"
	var delta := 1.0 / 60.0
	arena._player.position = bank + Vector3.FORWARD * 3.0
	arena._update_camera(1.0)
	arena._time = 89.99
	var target: Node = arena._spawn(&"troll", bank)
	_check(not arena._is_water_at(bank), "%s bank starts dry" % label)
	arena._build.weapons[Build.BONE] = Build.WEAPON_CAP
	arena._build.passives[Build.TATTOO] = 6
	_check(arena._elemental._cast_bone(arena) and target.lift_time == 1.0, "%s target lifted by a real cast before the tide" % label)
	arena._build.weapons.clear()
	var lifted_hp: int = target.hp
	arena._physics_process(delta)
	_check(arena._is_water_at(bank) and target.lift_time > 0.0 and target.hp == lifted_hp, "%s rising tide does not damage the lifted enemy (time=%s wet=%s lift=%s hp=%s starting_hp=%s)" % [label, arena._time, arena._is_water_at(bank), target.lift_time, target.hp, lifted_hp])
	# Land during the next terrain damage step; the check must use the new footing.
	target.lift_time = delta * 0.5
	arena._time = 90.99
	arena._physics_process(delta)
	_check(target.lift_time == 0.0 and target.hp == lifted_hp - 8, "%s tide damages the enemy once it lands in the wet bank (time=%s at=%s lift=%s hp=%s starting_hp=%s)" % [label, arena._time, target.position, target.lift_time, target.hp, lifted_hp])
	await _dispose(arena)


func _test_frost() -> void:
	var arena := await _fixture(Biomes.FROST)
	var site: Ruins.FrontierSite = arena._world.frontier_site_at(FIELD)
	var center := site.at
	arena._player.position = center
	arena._terrain.resolve_ice_footing(arena, 0.40)
	_check(not arena._is_water_at(center) and arena._terrain.movement(center) == 1.0, "unbroken frontier ice is not water")
	arena._player.position = center + Vector3.RIGHT * 3
	arena._terrain.resolve_ice_footing(arena, 0.10)
	arena._player.position = center
	arena._terrain.resolve_ice_footing(arena, 0.30)
	_check(not site.broken, "leaving the thin ice resets its stress")
	arena._terrain.resolve_ice_footing(arena, 0.36)
	_check(site.broken and arena._player.hp == 88 and arena._terrain.movement(center) == 0.6, "continuous exposure breaks ice and slows the player")
	arena._world.follow(-FIELD)
	_check(arena._world.frontier_site_at(center) == null and not arena._is_water_at(center), "unloading clears inactive terrain and water queries")
	arena._world.follow(FIELD)
	var returned: Ruins.FrontierSite = arena._world.frontier_site_at(center)
	_check(returned != site and returned.at == center and returned.broken, "reloading recreates the same site without regrowing ice")
	_check(arena._is_water_at(center) and returned.surface.material_override.albedo_color == Ruins.BROKEN_ICE_TINT, "visual and collision/water rules agree after reload")
	await _capture(arena, center, Vector2i(0, 270))
	await _dispose(arena)


func _test_king() -> void:
	var arena := await _fixture(Biomes.KING)
	var site: Ruins.FrontierSite = arena._world.frontier_site_at(FIELD)
	var at := site.at + Vector3.RIGHT * (site.radius + 0.35)
	arena._player.position = at
	var foe: Node = arena._spawn(&"troll", at)
	_check(not arena._is_water_at(at) and not site.bank.visible, "outer bank is dry at low tide")
	arena._time = 90.0
	arena._terrain.step(arena)
	arena._terrain.apply_enemy_damage(arena)
	_check(arena._is_water_at(at) and site.bank.visible and arena._terrain.movement(at) == 0.6 and foe.hp == 292, "high tide expands the water, slows movement and damages land enemies")
	arena._world.follow(-FIELD)
	arena._world.follow(FIELD)
	var returned: Ruins.FrontierSite = arena._world.frontier_site_at(at)
	_check(returned.bank.visible and arena._is_water_at(at), "chunks reloaded during high tide show the current waterline")
	await _capture(arena, site.at, Vector2i(480, 270))
	arena._time = 120.0
	arena._terrain.step(arena)
	_check(not returned.bank.visible and arena._terrain.movement(at) == 1.0 and not arena._is_water_at(at), "tide recedes in rendering and gameplay")
	await _dispose(arena)


func _fixture(biome: StringName) -> Node:
	var arena := ARENA.instantiate()
	arena.biome = biome
	arena.run_seed_override = 21304
	arena.profile_path = "user://frontier-terrain-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	arena._world.follow(FIELD)
	return arena


func _dispose(arena: Node) -> void:
	arena.queue_free()
	await process_frame


func _capture(arena: Node, site: Vector3, corner: Vector2i) -> void:
	if _preview == null:
		return
	arena._player.position = site + Vector3.LEFT * 2.75
	arena._update_camera(1.0)
	arena._update_hud()
	await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	frame.resize(480, 270, Image.INTERPOLATE_NEAREST)
	_preview.blit_rect(frame, Rect2i(0, 0, 480, 270), corner)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
