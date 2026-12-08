extends SceneTree

const ARENA := preload("res://game/arena.tscn")
const Actor := preload("res://game/actor.gd")
const Biomes = preload("res://game/biomes.gd")
const Build = preload("res://game/run_build.gd")
const Characters = preload("res://game/characters.gd")
const Storm = preload("res://game/storm.gd")
const Ruins = preload("res://game/ruins.gd")
const FireZone = preload("res://game/spell_fire_zone.gd")
const FirePatch = preload("res://game/bosses/fire_patch.gd")
const Demon = preload("res://game/bosses/scorch_demon.gd")

var failures: Array[String] = []
var previews: Array[Image] = []
var path := ""
var toxin_path := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and DisplayServer.get_name() != "headless":
		path = args[0]
		toxin_path = args[1] if args.size() > 1 else ""
	_test_pool()
	await _test_steam()
	await _test_steam_does_not_burn()
	await _test_steam_fissure_edge(args[7] if args.size() > 7 else "")
	await _test_steam_local_rain()
	for source: String in ["acid-start", "acid-end", "flood-start", "flood-end", "spell-start", "spell-end", "drizzle", "tide"]:
		for offset: float in [-0.004, 0.0, 0.004]:
			await _test_meteor_steam_clock(source, offset)
	await _test_meteor_steam_clock("flood-end", 0.004, true)
	await _test_toxin()
	await _test_cloud_boundaries(args[2] if args.size() > 2 else "")
	await _test_fire_during_acid()
	await _test_acid_during_upgrade_pause()
	for offset in [-0.004, 0.0, 0.004]:
		await _test_acid_at_first_elite_fire_hit(offset)
		await _test_acid_and_fire_expiry(offset)
	await _test_thermal(args[5] if args.size() > 5 else "")
	await _test_thermal_impact_clock()
	await _test_thermal_snow_restart()
	await _test_thermal_swarm(args[8] if args.size() > 8 else "")
	await _test_thermal_upgrade_boundary(false)
	await _test_thermal_upgrade_boundary(true)
	await _test_sand()
	await _test_sand_projectile_recovery()
	await _test_sand_boss_targeting(args[3] if args.size() > 3 else "")
	await _test_ice()
	await _test_roland_ice_arc()
	await _test_ice_shard_targets(args[4] if args.size() > 4 else "")
	await _test_ice_shard_ties()
	await _test_geyser()
	await _test_geyser_shore()
	await _test_geyser_flood_and_spell(args[6] if args.size() > 6 else "")
	await _test_delayed_fissure_contacts()
	await _test_geyser_exact_water_boundary()
	await _test_flood_fissure_frame_order()
	for kind in [Storm.QUAKE, Storm.MAGMA]:
		await _test_fissure_water_on_expiry(kind, true)
		await _test_fissure_water_on_expiry(kind, true, true)
		await _test_fissure_water_on_expiry(kind, false)
		for offset: float in [-0.004, 0.0, 0.004]:
			await _test_fissure_contact_clock(kind, "flood-end", false, offset)
			await _test_fissure_contact_clock(kind, "spell-start", true, offset)
			await _test_fissure_contact_clock(kind, "tide-end", false, offset)
	for offset: float in [-0.004, 0.0, 0.004]:
		await _test_fissure_contact_clock(Storm.MAGMA, "acid-start", false, offset)
		await _test_fissure_contact_clock(Storm.MAGMA, "acid-end", false, offset)
	await _test_fissure_contact_clock(Storm.QUAKE, "flood-end", false, 0.004, true)
	if not path.is_empty():
		_check(previews.size() == 3, "all three effects are captured")
		var sheet := Image.create_empty(480 * previews.size(), 270, false, Image.FORMAT_RGBA8)
		for i in range(previews.size()):
			sheet.blit_rect(previews[i], Rect2i(0, 0, 480, 270), Vector2i(480 * i, 0))
		sheet.resize(2 * sheet.get_width(), 540, Image.INTERPOLATE_NEAREST)
		_check(sheet.save_png(path) == OK, "combined visual is exported")
	for issue in failures:
		printerr("FAIL: ", issue)
	if failures.is_empty():
		print("PASS: eight fusion perks, natural probability, steam obscuration, acid extinguish/toxin, snow-to-meteor window, sand targeting, electric shatter and tie order, water geyser.")
	root.get_node("DesktopShutdown").request_close(0 if failures.is_empty() else 1)


func _test_pool() -> void:
	var build := Build.new()
	var fusions := build.eligible().filter(func(id: StringName) -> bool: return str(id).begins_with("fusion_"))
	_check(fusions.size() == 8, "all eight fusion perks are available without using equipment slots")
	var rng := RandomNumberGenerator.new()
	rng.seed = 534
	var natural := 0
	for i in range(1000):
		natural += int(build.combo_allowed(Build.STEAM_BURST, rng))
	_check(natural >= 150 and natural <= 250, "20 percent natural gate is neither always on nor always off")
	build.perks.append(Build.STEAM_BURST)
	_check(not build.eligible().has(Build.STEAM_BURST) and build.combo_allowed(Build.STEAM_BURST, rng), "learned fusion is guaranteed and no longer offered")


func _test_steam() -> void:
	var arena := await _fixture(Biomes.WOODS, Build.STEAM_BURST)
	var water: Vector3 = Ruins.PUDDLES[0]
	arena._player.position = water + Vector3.LEFT * 0.8
	var troll: Actor = arena._spawn(&"troll", water + Vector3.RIGHT * 0.7)
	for i in range(40):
		arena._spawn(&"skeleton", Vector3(64 + i, 0, 64))
	arena._enemy_grid.rebuild(arena._enemies)
	_check(arena._homing_target(arena._player.position) == troll, "dense aiming caches the visible troll before steam")
	arena._build.weapons[Build.FIRE] = 1
	arena._spawn_shot(Build.FIRE, troll, Vector3.RIGHT)
	arena._explode(arena._shots[0], water)
	arena._remove_shot(0)
	arena._update_hud()
	_check(arena._hud._combo_tint.visible and arena._hud._combo_tint.color.is_equal_approx(Color(Color("#f3fcff"), 0.13)), "new steam flashes white")
	_check(arena._combos._clouds.size() == 1 and troll.hp == 275 and arena._player.hp == 100, "weapon fire hitting water creates steam without instant steam damage")
	_check(not arena._combos.touched_fire_and_water(arena, water) and arena._combos._clouds.size() == 1, "nearby steam contact does not stack identical zones")
	_check(arena._combos.steam_at(arena._player.position, arena._time) and arena._nearest_enemy(arena._player.position, 8.0, true) == null, "steam blocks target acquisition")
	_check(arena._homing_target(arena._player.position) == null, "same-origin homing refreshes immediately when another shot creates steam")
	_check(arena._nearest_enemy(arena._player.position, 8.0) == troll, "steam does not block collision or damage queries")
	arena._time = 1.0
	arena._combos.advance(arena)
	arena._update_hud()
	_check(not arena._hud._combo_tint.visible, "white flash ends before the steam cloud")
	_check(arena._player.hp == 95 and troll.hp == 270, "steam deals 5 base damage to both factions")
	await _capture(arena)
	var old_cloud: Variant = arena._combos._clouds[0]
	arena._time = old_cloud.ends - 0.001
	_check(arena._nearest_enemy(arena._player.position, 8.0, true) == null, "steam still blocks aim just before expiration")
	arena._time = old_cloud.ends
	# Weapon and AI queries happen before the hazard damage update on this tick.
	_check(arena._nearest_enemy(arena._player.position, 8.0, true) == troll, "dense aim is no longer blocked on the expiry tick")
	arena._enemy_grid.ready = false
	_check(arena._nearest_enemy(arena._player.position, 8.0, true) == troll, "linear aim is no longer blocked on the expiry tick")
	arena._update_hud()
	_check(not arena._hud._field_mask.visible and not old_cloud.view.visible, "the vision mask and original plume clear without waiting for damage cleanup")
	troll.ai_ready = 0.0
	arena._enemy_director.step(arena, troll, 0.0)
	_check(arena._enemy_director._attacks.size() == 1, "enemy pursuit and attacks resume before hazard cleanup")
	_check(arena._combos.touched_fire_and_water(arena, water), "a new steam event at the same place can start on the expiry tick")
	arena._combos.advance(arena)
	_check(arena._combos._clouds.size() == 1 and arena._combos._clouds[0] != old_cloud and not old_cloud.view.visible, "the ending plume is hidden immediately and only new steam remains")
	_check(arena._player.hp == 85 and troll.hp == 260, "the original three damage ticks are kept and the replacement has no instant hit")
	arena.queue_free()
	await process_frame


func _test_steam_does_not_burn() -> void:
	for parent: StringName in [&"", Storm.MAGMA]:
		var arena := await _fixture(Biomes.WOODS, Build.STEAM_BURST, 71342)
		var water: Vector3 = Ruins.PUDDLES[0]
		arena._player.position = water + Vector3.LEFT * 0.8
		var troll: Actor = arena._spawn(&"troll", water + Vector3.RIGHT * 0.7)
		troll.hp = 250
		var skeleton: Actor = arena._spawn(&"skeleton", water)
		skeleton.hp = 5
		_check(arena._combos.touched_fire_and_water(arena, water, parent), "normal and fissure steam create the real damaging cloud")
		arena._time = 1.0
		arena._combos.advance(arena)
		_check(arena._player.hp == 95 and troll.hp == 245 and skeleton.hp == 0, "steam still damages both sides and can finish a skeleton")
		_check(troll.burning_until == 0.0, "steam does not refresh the troll's burning timer")
		var bones: Array[Node] = arena._fx_pool.get_children().filter(func(effect: Sprite3D) -> bool:
			var atlas := effect.texture as AtlasTexture
			return effect.visible and atlas != null and atlas.atlas.resource_path.ends_with("/scorched-bones.svg")
		)
		_check(bones.is_empty(), "a steam kill does not create scorched bones")
		arena._time = 3.0
		arena._combos.advance(arena)
		arena._player.position = water + Vector3.LEFT * 10.0
		arena._time = 5.0
		arena._enemy_director.step(arena, troll, 0.0)
		_check(troll.hp == 245, "troll recovers 10 HP on schedule after taking three steam ticks")
		arena.queue_free()
		await process_frame


func _test_steam_fissure_edge(preview_path: String) -> void:
	var arena := await _fixture(Biomes.WASTES, Build.STEAM_BURST, 71342)
	var water := Biomes.OASIS
	var fissure: Variant = arena._regional_weather.start(arena, Storm.MAGMA, water)
	var strip: MeshInstance3D = fissure.lines[0]
	strip.position += strip.basis.x * (Biomes.OASIS_RADIUS + 0.42)
	arena._player.position = strip.position.slide(Vector3.UP) + Vector3.RIGHT * 2.5
	_check(not arena._is_water_at(strip.position) and arena._is_water_at(strip.position - strip.basis.x * 0.50), "the lava strip overlaps the oasis by its edge only")
	arena._time = fissure.starts - 0.01
	arena._regional_weather.advance(arena)
	_check(arena._combos._clouds.is_empty(), "the wet edge does not spawn steam during the warning")
	arena._time = fissure.starts
	arena._regional_weather.advance(arena)
	var clouds: Array = arena._combos._clouds
	_check(fissure.spent_water_contacts == 1 and clouds.size() == 1 and clouds[0].steam and arena._is_water_at(clouds[0].center), "steam forms at the actual wet edge when lava begins")
	if clouds.size() == 1:
		var plume := clouds[0].view.get_child(1) as Sprite3D
		_check(plume.get("_frame_index") == 18, "steam starts at the plume rather than showing a thrown smoke bomb")
		var palette := plume.material_override as ShaderMaterial
		_check(palette != null and palette.get_shader_parameter("art") == plume.texture.atlas, "steam recolors the original animation atlas")
		if not preview_path.is_empty() and DisplayServer.get_name() != "headless":
			await _capture_steam_palette(arena, plume, preview_path)
	arena._time = fissure.starts + 1.0
	arena._regional_weather.advance(arena)
	_check(clouds.size() == 1, "the same lava fissure does not create a second steam cloud")
	arena.queue_free()
	await process_frame


func _capture_steam_palette(arena: Node, plume: Sprite3D, preview_path: String) -> void:
	arena._update_camera(1.0)
	arena._update_hud()
	plume.call("seek", 1.875)
	paused = true
	await process_frame
	await RenderingServer.frame_post_draw
	var colored := root.get_texture().get_image()
	var palette := plume.material_override
	plume.material_override = null
	plume.modulate.a = 0.83
	await process_frame
	await RenderingServer.frame_post_draw
	var baseline := root.get_texture().get_image()
	plume.material_override = palette
	plume.modulate.a = 1.0
	paused = false
	_check(colored.save_png(preview_path) == OK and baseline.save_png(preview_path.get_basename() + "-original.png") == OK, "saved matched steam palette and original atlas frames")
	var brighter := 0
	var changed := 0
	for y in range(0, colored.get_height(), 4):
		for x in range(0, colored.get_width(), 4):
			var after := colored.get_pixel(x, y)
			var before := baseline.get_pixel(x, y)
			if after.is_equal_approx(before):
				continue
			changed += 1
			if after.g - before.g > 0.14 and after.b - before.b > 0.14 and after.b >= after.r:
				brighter += 1
	print("STEAM_PALETTE brighter_samples=%d changed_samples=%d stride=4" % [brighter, changed])
	_check(brighter > 40 and changed < colored.get_width() * colored.get_height() / 200, "same-frame comparison shows lighter local steam without recoloring the scene")


func _test_steam_local_rain() -> void:
	var arena := await _fixture(Biomes.WASTES, Build.STEAM_BURST)
	var at := Vector3(3, 0, -8)
	var fissure: Variant = arena._regional_weather.start(arena, Storm.MAGMA, at)
	var strip: MeshInstance3D = fissure.lines[0]
	var rain_at := at + strip.basis.x * 0.72
	arena._time += 0.01
	var rain: Node3D = arena._add_acid(rain_at, true, 0.3)
	arena._time = fissure.starts
	rain.advance(arena._time)
	arena._regional_weather.advance(arena)
	_check(fissure.spent_water_contacts == 0 and arena._combos._clouds.is_empty(), "acid warning does not wet a dry fissure")
	rain.advance(rain.started_at + rain._age + 0.02)
	_check(not arena._rain_at(at) and arena._rain_at(rain_at), "the live local rain does not reach the fissure center")
	arena._time = fissure.starts + 1.0
	arena._regional_weather.advance(arena)
	var clouds: Array = arena._combos._clouds
	_check(fissure.spent_water_contacts == 1 and clouds.size() == 1 and arena._rain_at(clouds[0].center), "live rain touching only the lava edge can trigger steam on its next damage tick")
	arena._build.perks.append(Build.EARTH_SURGE)
	var quake: Variant = arena._regional_weather.start(arena, Storm.QUAKE, rain_at)
	arena._time = quake.starts
	arena._regional_weather.advance(arena)
	_check(quake.spent_water_contacts == 0, "rain alone is not a standing water body for earth surge")
	arena.queue_free()
	await process_frame


func _test_meteor_steam_clock(source: String, offset: float, upgrade := false) -> void:
	var biome := Biomes.KING if source == "tide" else (Biomes.WOODS if source == "drizzle" else Biomes.WASTES)
	var arena := await _fixture(biome, Build.STEAM_BURST, 71342)
	var impact := 65.0
	var center := Vector3(14.7, 0.0, -10.0)
	if source == "tide":
		impact = 120.0 - offset
		center = Vector3(10.0, 0.0, -10.0)
	elif source == "drizzle":
		impact = 130.0 - offset
	elif source == "flood-start":
		center.x = 12.5
	if source.begins_with("acid-"):
		arena._build.perks.append(Build.TOXIC_FUME)
	arena._storm.next_impact = INF
	arena._spawn_wait = INF
	arena._goblin_at = INF
	arena._enemy_director.spawning = false
	arena._time = impact - 3.0
	var meteor: Node3D = arena._add_meteor(center)
	_set_contact_water_boundary(arena, source, center, impact + offset)
	var target: Actor = arena._spawn(&"troll", center)
	target.stun_time = 5.0
	if upgrade:
		arena._spawn_xp_orb(arena._player.position, 5)
	arena._time = impact - 0.008
	arena._physics_process(0.016)
	if upgrade:
		_check(paused and not meteor.has_landed() and arena._combos._clouds.is_empty(), "upgrade defers impact and steam together")
		arena._choose_upgrade(0)
		arena._physics_process(0.0)
	var closing := not source.ends_with("-start")
	var steam: Array = arena._combos._clouds.filter(func(cloud: Variant) -> bool: return cloud.steam)
	var expected := int(offset > 0.0 if closing else offset <= 0.0)
	_check(meteor.has_landed() and steam.size() == expected and target.hp == 0,
		"meteor steam uses wetness at impact without changing direct damage (%s offset=%s upgrade=%s)" % [source, offset, upgrade])
	if not steam.is_empty():
		_check(steam[0].center == center and absf(steam[0].ends - arena._time - 3.0) < 0.000001,
			"steam stays at the landing point for the full three seconds")
	if source.begins_with("acid-"):
		var quenched := source == "acid-start" or offset > 0.0
		var toxins: Array = arena._combos._clouds.filter(func(cloud: Variant) -> bool: return not cloud.steam)
		_check(meteor.is_burning() != quenched and toxins.size() == int(quenched), "acid at impact or starting afterward puts out the fire once")
	paused = false
	arena.queue_free()
	await process_frame


func _set_contact_water_boundary(arena: Node, source: String, center: Vector3, boundary: float) -> void:
	match source:
		"acid-start":
			arena._time = boundary - 2.0
			arena._add_acid(center, true)
		"acid-end":
			arena._time = boundary - 2.0 - 20.0 * arena._hero.disaster_duration()
			arena._add_acid(center, true)
		"flood-end":
			arena._time = boundary - 22.0
			arena._volumes.start(arena, Storm.FLOOD, Vector3.ZERO, 1.0)
			arena._volumes._floods[0].ends = boundary
		"flood-start":
			arena._time = boundary - 10.0
			arena._volumes.start(arena, Storm.FLOOD, Vector3.ZERO, 1.0)
			arena._volumes._floods[0].starts = boundary - 30.0 * (15.5 - center.x) / (31.0 / 3.0)
		"spell-start":
			arena._time = boundary
			arena._elemental._add_field(arena, center, 1.0, 1.0, 0, 100)
		"spell-end":
			arena._time = boundary - 1.0
			arena._elemental._add_field(arena, center, 1.0, 1.0, 0, 100)


func _test_toxin() -> void:
	var arena := await _fixture(Biomes.WOODS, Build.TOXIC_FUME)
	var fire_at := Vector3(3.8, 0, 2.0)
	arena._player.position = fire_at + Vector3.LEFT
	var troll: Actor = arena._spawn(&"troll", fire_at + Vector3.BACK * 1.3)
	_check(arena._wall_between(fire_at, troll.position), "toxin fixture has a physics wall between the fire and enemy")
	var spell := FireZone.new()
	spell.position = fire_at
	spell.configure(8.0, 15, arena._time)
	arena.add_child(spell)
	arena._fire_zones.append(spell)
	var acid: Node3D = arena._add_acid(Vector3.ZERO, false)
	acid.advance(acid.started_at + acid._age + 1.99)
	_check(arena._combos._clouds.is_empty(), "warning doesn't convert fire")
	acid.advance(acid.started_at + acid._age + 0.02)
	_check(arena._fire_zones.is_empty() and arena._combos._clouds.size() == 1 and not arena._combos._clouds[0].steam, "acid onset extinguishes active fire and creates one toxic cloud")
	if arena._combos._clouds.size() == 1:
		var plume := arena._combos._clouds[0].view.get_child(1) as Sprite3D
		_check(plume.material_override == null and plume.modulate.is_equal_approx(Color(0.91, 0.42, 1.0, 0.88)), "toxic fumes keep their original purple tint")
	arena._time = 1.0
	arena._combos.advance(arena)
	_check(arena._player.hp == 91 and troll.hp == 290, "poison deals 10 base damage to both factions regardless of cover")
	arena._on_acid_start(acid)
	_check(arena._combos._clouds.size() == 1, "no duplicate poison without another fire zone")
	await _capture(arena, toxin_path)
	var old_cloud: Variant = arena._combos._clouds[0]
	arena._time = old_cloud.ends
	_check(arena._combos.extinguished_fire(arena, fire_at), "another extinguished fire can form toxin at the previous cloud's expiry")
	arena._combos.advance(arena)
	_check(arena._combos._clouds.size() == 1 and not old_cloud.view.visible and arena._player.hp == 73 and troll.hp == 270, "poison preserves its final ticks but removes its expired visuals")
	arena.queue_free()
	await process_frame


func _test_cloud_boundaries(preview_path: String) -> void:
	var arena := await _fixture(Biomes.WOODS, Build.STEAM_BURST)
	arena._build.perks.append(Build.TOXIC_FUME)
	arena._player.position = Vector3.ZERO
	arena._time = 96.0
	arena._ambient_weather.advance(arena.biome, arena._time)
	arena._regional_weather.start(arena, Storm.BLIZZARD, Vector3.ZERO)
	arena._time = 98.5
	var steam := Vector3(-4.4, 0, 0.7)
	var toxin := Vector3(4.2, 0, 1.0)
	_check(arena._combos.touched_fire_and_water(arena, steam) and arena._combos.extinguished_fire(arena, toxin), "two remote fusion zones form without masking the player")
	arena._update_camera(1.0)
	arena._update_hud()
	var hud: CanvasLayer = arena._hud
	var rings: Node2D = hud._ground_active_rings
	_check(not hud._field_mask.visible and hud._ground_warnings.visible and rings.get_child_count() == 2, "both distant cloud boundaries are projected even before the player is obscured")
	for cloud in arena._combos._clouds:
		_check(cloud.ring.layers == 0 and cloud.view.get_child_count() == 2 and cloud.view.get_child(1).layers != 0, "a cloud keeps its world plume, not a duplicate boundary")
	var clear_markers := rings.get_children()
	arena._time = 99.1
	arena._regional_weather.advance(arena)
	arena._add_meteor(Vector3(4.0, 0, -2.0))
	arena._update_hud()
	_check(hud._field_mask.visible and hud._ground_warnings.get_index() > hud._field_mask.get_index() and hud._ground_warnings.get_index() < hud.player_silhouette.get_index(), "cloud boundaries are presented above snow but behind the player")
	_check(rings.get_child_count() == 2 and rings.get_children() == clear_markers, "steam and toxin reuse the same active markers above the mask")
	if rings.get_child_count() == 2:
		var camera: Camera3D = arena._camera
		var pale := rings.get_child(0) as Sprite2D
		var violet := rings.get_child(1) as Sprite2D
		_check(pale.visible and pale.position == camera.unproject_position(steam + Vector3.UP * 0.034).round() and absf(pale.modulate.r - pale.modulate.g) < 0.07, "steam projects at its damage center with a pale outline")
		_check(violet.visible and violet.position == camera.unproject_position(toxin + Vector3.UP * 0.034).round() and violet.modulate.b > violet.modulate.g, "toxin projects at its damage center with a violet outline")
		_check(pale.scale.x > violet.scale.x and hud._ground_rings.get_index() > rings.get_index() and (hud._ground_rings.get_child(0) as Sprite2D).modulate.a > violet.modulate.a, "live boundaries retain their different radii and stay below new warnings")
	if not preview_path.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(preview_path) == OK, "cloud boundary preview exported")
	arena._time += 3.01
	arena._combos.advance(arena)
	arena._update_hud()
	_check(arena._combos._clouds.is_empty() and hud._field_mask.visible, "clouds expire independently of the snow")
	for marker: CanvasItem in rings.get_children():
		_check(not marker.visible, "the HUD removes each expired cloud boundary")
	arena.queue_free()
	await process_frame


func _test_fire_during_acid() -> void:
	var arena := await _fixture(Biomes.WASTES, Build.TOXIC_FUME)
	var boss := Demon.new()
	boss.setup(arena)
	arena._register_boss(boss, Vector3(-12, 0, -4))
	var footprint := Vector3(-6, 0, -4)
	var wet_meteor := Vector3(-2, 0, -4)
	var wet_spell := Vector3(2, 0, -4)
	var wet_ember := Vector3(6, 0, -4)
	var dry := Vector3(12, 0, -4)
	arena._player.position = Vector3.ZERO
	boss._make_fire(footprint, 0.62, 4.0, 8)
	boss._make_fire(dry, 0.62, 4.0, 8)
	var meteor: Node3D = arena._add_meteor(wet_meteor)
	arena._time = meteor.started_at + 1.0
	meteor.advance(arena._time)
	var acid: Node3D = arena._add_acid(Vector3(0, 0, -4), true, 8.0)
	meteor.impact_at.connect(func(_at: Vector3) -> void: _check(acid.live, "rain is already active when the same-frame impact resolves"))
	arena._time += 1.99
	arena._tick_storm(1.99)
	_check(arena._boss_fires.size() == 2 and arena._combos._clouds.is_empty(), "acid warning leaves both boss fires alone")
	arena._player.position = wet_meteor
	arena._spawn(&"skeleton", wet_meteor + Vector3.LEFT)
	var before: int = arena._player.hp
	var kills: int = arena._kills
	arena._time += 0.02
	arena._tick_storm(0.02)
	_check(arena._boss_fires.size() == 1 and arena._boss_fires[0].position == dry and _has_toxin(arena, footprint), "live acid converts the existing footprint once and leaves dry fire alone")
	_check(arena._player.hp == before - 27 and arena._kills == kills + 1, "acid never cancels the meteor impact on either faction")
	_check(not meteor.is_burning() and _has_toxin(arena, wet_meteor), "meteor landing in live acid leaves poison rather than fire")

	arena._build.weapons[Build.FIRE] = 8
	arena._build.passives[Build.CORE] = 6
	arena._spawn_shot(Build.FIRE, null, Vector3.RIGHT)
	arena._explode(arena._shots[0], wet_spell)
	_check(arena._fire_zones.is_empty() and _has_toxin(arena, wet_spell), "a lingering fire spell in live acid converts on impact")
	boss._make_fire(wet_ember, 1.15, 5.0, 9)
	_check(arena._boss_fires.size() == 1 and _has_toxin(arena, wet_ember), "ember fire does not get a damage tick in live acid")
	var poison_count: int = arena._combos._clouds.filter(func(cloud: Variant) -> bool: return not cloud.steam).size()
	arena._time += 0.02
	arena._tick_storm(0.02)
	_check(poison_count == 4 and arena._combos._clouds.filter(func(cloud: Variant) -> bool: return not cloud.steam).size() == 4, "separated extinguished fires create distinct clouds without duplicates")
	arena._build.perks.erase(Build.TOXIC_FUME)
	# Select a fixed RNG state where a natural fusion roll fails.
	arena._rng.seed = 314
	var rejected_state: int = arena._rng.state
	while arena._rng.randf() < 0.2:
		rejected_state = arena._rng.state
	arena._rng.state = rejected_state
	var isolated_wet := Vector3(0, 0, -7)
	_check(arena._acid_extinguishes_fire(isolated_wet) and not _has_toxin(arena, isolated_wet), "live acid extinguishes fire even when the natural toxin roll fails")
	arena.queue_free()
	await process_frame


func _has_toxin(arena: Node, at: Vector3) -> bool:
	for cloud: Variant in arena._combos._clouds:
		if not cloud.steam and cloud.center == at:
			return true
	return false


func _test_acid_during_upgrade_pause() -> void:
	var arena := await _fixture(Biomes.WASTES, Build.TOXIC_FUME)
	const STEP := 1.0 / 60.0
	var player_at: Vector3 = arena._player.position
	var wet_footprint := player_at + Vector3.LEFT * 3.0
	var wet_trail := player_at + Vector3.RIGHT * 3.0
	var dry := player_at + Vector3.BACK * 10.0
	var expired := player_at + Vector3.FORWARD * 3.0
	arena._time = 10.0
	var boss := Demon.new()
	boss.setup(arena)
	arena._register_boss(boss, dry)
	arena._boss_intro = 0.0
	boss._make_fire(wet_footprint, 0.62, 4.0, 8)
	var footprint: Node3D = arena._boss_fires.front()
	boss._make_fire(dry, 0.62, 4.0, 8)
	arena._volumes._leave_scorch(arena, wet_trail)
	var trail = arena._volumes._scorches.front()
	arena._volumes._leave_scorch(arena, dry)
	boss._make_fire(expired, 0.62, 2.0, 8)
	var rain: Node = arena._add_acid(player_at, true)
	arena._time = rain.started_at + rain.WARNING - STEP
	arena._prepare_acid()
	_check(not rain.live and footprint.visible and trail.ring.visible, "acid warning does not remove footprints or tornado fire")
	arena._drop_xp(player_at, 5)
	arena._physics_process(STEP)
	_check(paused and not arena._build.choices.is_empty() and arena._pending_weather_step > 0.0, "a real XP pickup opens the upgrade menu before the weather damage phase")
	_check(rain.live and not footprint.visible and arena._boss_fires.size() == 1, "activating rain hides the covered footprint before the upgrade pause")
	_check(not trail.ring.visible and arena._volumes._scorches.size() == 1, "activating rain retires only the covered tornado trail before the upgrade pause")
	_check(_has_toxin(arena, wet_footprint) and _has_toxin(arena, wet_trail) and not _has_toxin(arena, dry) and not _has_toxin(arena, expired),
		"both live covered fires have converted to poison, with no effect outside the local rain or from an expired footprint")
	arena._choose_upgrade(0)
	arena._physics_process(STEP)
	_check(not paused and arena._pending_weather_step == 0.0 and arena._combos._clouds.size() == 2,
		"resuming processes the deferred weather step without duplicate poison clouds")
	arena.queue_free()
	paused = false
	await process_frame


func _test_acid_at_first_elite_fire_hit(onset_offset: float) -> void:
	const STEP := 1.0 / 60.0
	const FIRST_HIT := 41.0
	var arena := await _fixture(Biomes.WOODS, Build.TOXIC_FUME)
	arena._spawn_wait = INF
	arena._goblin_at = INF
	arena._enemy_director.spawning = false
	arena._storm.next_impact = INF
	var player_at: Vector3 = arena._player.position
	arena._time = FIRST_HIT - 1.0
	arena._enemy_director._add_attack(arena, player_at, 0.62, 0.0, 2.0, 8, true)
	var trail: Node = arena._enemy_director._attacks[0].view
	if onset_offset < 0.0:
		# Put a later overlapping rain first in the collection.
		arena._time = FIRST_HIT + 0.004 - 2.0
		arena._add_acid(player_at, false)
	arena._time = FIRST_HIT + onset_offset - 2.0
	var rain: Node = arena._add_acid(player_at, false)
	arena._time = FIRST_HIT - STEP * 0.5
	arena._spawn_xp_orb(player_at, 5)
	arena._physics_process(STEP)
	var damage := 8 if onset_offset > 0.0 else 0
	var detail := " (first fire tick offset %.3f)" % onset_offset
	_check(paused and rain.live, "both deadlines occur on the step that opens a real XP upgrade" + detail)
	_check(arena._player.hp == 100 - damage, "rain arriving after the first fire tick preserves that hit" + detail)
	_check(arena._enemy_director._attacks.is_empty() and not trail.is_visible_in_tree()
		and arena._combos._clouds.size() == 1 and _has_toxin(arena, player_at),
		"the rain extinguishes the rest of the fire and adds one toxin cloud before the pause" + detail)
	arena._choose_upgrade(0)
	arena._physics_process(STEP)
	arena._time = FIRST_HIT + 1.0
	arena._enemy_director.advance_attacks(arena, STEP)
	_check(arena._journal.damage_taken.get(&"elite_fire", 0) == damage,
		"the quenched flame deals no second hit after the upgrade" + detail)
	arena.queue_free()
	await process_frame


func _test_acid_and_fire_expiry(onset_offset: float) -> void:
	const STEP := 1.0 / 60.0
	const END := 18.0
	var arena := await _fixture(Biomes.WOODS, Build.TOXIC_FUME)
	arena._spawn_wait = INF
	arena._goblin_at = INF
	arena._enemy_director.spawning = false
	arena._storm.next_impact = INF
	var crater := Vector3(20, 0, 20)
	var field := crater + Vector3.RIGHT * 5.0
	var footprint_at := crater + Vector3.BACK * 5.0
	var trail_at := field + Vector3.BACK * 5.0
	var player_at: Vector3 = arena._player.position
	arena._time = 10.0
	var meteor: Node = arena._add_meteor(crater)
	meteor._burn_ends = 8.0
	var fire := FireZone.new()
	fire.configure(8.0, 15, arena._time)
	fire.position = field + Vector3.UP * 0.028
	arena.add_child(fire)
	arena._fire_zones.append(fire)
	var footprint := FirePatch.new()
	footprint.position = footprint_at
	footprint.configure(0.62, 4.0, 8, END - 4.0)
	arena.add_child(footprint)
	arena._boss_fires.append(footprint)
	arena._time = END - 2.3
	arena._volumes._leave_scorch(arena, trail_at)
	var trail = arena._volumes._scorches[0]
	arena._time = END - 2.0
	arena._enemy_director._add_attack(arena, player_at, 0.62, 0.0, 2.0, 8, true)
	arena._enemy_director._attacks[0].due = END
	arena._time = END + onset_offset - 2.0
	var rain: Node = arena._add_acid(crater, false)
	var later: Node
	if onset_offset < 0.0:
		arena._time = END + 0.004 - 2.0
		later = arena._add_acid(crater, false)
	arena._time = END - STEP * 0.5
	meteor.advance(arena._time)
	arena._tick_fire_zones()
	var meteor_target: Actor = arena._spawn(&"troll", crater)
	var spell_target: Actor = arena._spawn(&"troll", field)
	meteor_target.stun_time = 1.0
	spell_target.stun_time = 1.0
	arena._spawn_xp_orb(arena._player.position, 5)
	arena._physics_process(STEP)
	var quenched := onset_offset < 0.0
	var detail := " (rain onset offset %.3f)" % onset_offset
	_check(paused and rain.live and (later == null or later.live) and meteor_target.hp == 300,
		"the step reaches the deadlines, including overlapping rain onsets, and pauses before late weather" + detail)
	_check(_has_toxin(arena, crater) == quenched and _has_toxin(arena, field) == quenched,
		"only acid that begins before a fire expires creates toxic clouds" + detail)
	_check(_has_toxin(arena, footprint_at) == quenched and _has_toxin(arena, trail_at) == quenched
		and not footprint.is_visible_in_tree() and not trail.ring.is_visible_in_tree(),
		"the boss patch and fire trail retire, but only real quenching leaves toxin" + detail)
	var elite_quenched := onset_offset <= 0.0
	_check(_has_toxin(arena, player_at) == elite_quenched and arena._player.hp == (100 if elite_quenched else 92),
		"the elite fire's exact tie still favors rain, but late rain cannot undo its last hit" + detail)
	_check(spell_target.hp == (300 if quenched else 285), "an expired spell fire retains its scheduled last tick" + detail)
	arena._choose_upgrade(0)
	arena._physics_process(STEP)
	_check(meteor_target.hp == (300 if quenched else 292) and not paused,
		"the scheduled meteor burn survives expiration at or before rain onset, but not prior quenching" + detail)
	arena._tick_storm(0.0)
	_check(meteor_target.hp == (300 if quenched else 292) and spell_target.hp == (300 if quenched else 285),
		"weather resampling does not pay the last tick twice" + detail)
	arena.queue_free()
	await process_frame


func _test_thermal(preview_path: String) -> void:
	var arena := await _fixture(Biomes.FROST, Build.THERMAL_SHOCK)
	var troll: Actor = arena._spawn(&"troll", Vector3.RIGHT * 2.25)
	arena._player.position = Vector3(-8, 0, 4)
	arena._regional_weather.start(arena, Storm.BLIZZARD, Vector3.ZERO)
	var snow: Variant = arena._regional_weather._events[0]
	arena._time = snow.starts + 0.1
	arena._regional_weather.advance(arena)
	_check(not arena._combos.after_snow(arena, Vector3.ZERO, arena._time), "thermal shock never fires while snow is still falling")
	arena._time = snow.ends
	arena._regional_weather.advance(arena)
	troll.hp = 300
	arena._player.position = Vector3.LEFT * 2.25
	arena._player.hp = 100
	arena._time = snow.ends + 1.9
	var meteor: Node3D = arena._add_meteor(Vector3.ZERO)
	arena._world.block(Vector3(1.0, 0.75, 0), Vector3(0.4, 1.5, 1.8), Color("#4e6d82"), true)
	_check(arena._wall_between(Vector3.ZERO, troll.position), "a wall separates the fissure center and the monster")
	arena._time = snow.ends + 4.9
	meteor.advance(arena._time)
	_check(troll.hp == 300 and arena._player.hp == 100, "meteor impact does not immediately damage targets outside its red circle")
	var warnings: Array[MeshInstance3D] = []
	arena._combos.collect_thermal_warnings(arena._time, warnings)
	_check(warnings.size() == 1 and is_equal_approx(warnings[0].mesh.size.x, 4.90), "ice blast has a separate radius-matched warning")
	arena._update_camera(1.0)
	arena._update_hud()
	var hud: CanvasLayer = arena._hud
	_check(not hud._field_mask.visible and hud._ground_warnings.visible and hud._ground_rings.get_child_count() == 1, "the ice blast shows its own projected warning after snowfall ends")
	if warnings.size() == 1:
		_check(warnings[0].layers == 0 and warnings[0].get_child(0).layers != 0, "only the ice blast ring is projected; cracks remain on the ground")
	if not preview_path.is_empty() and DisplayServer.get_name() != "headless":
		arena._update_camera(1.0)
		arena._update_hud()
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(preview_path) == OK, "captured thermal shock warning")
	arena._time = snow.ends + 5.1
	_check(not arena._combos.after_snow(arena, Vector3.ZERO, arena._time), "a new blast cannot arm after the five-second window")
	arena._time = snow.ends + 5.54
	arena._combos.advance(arena)
	_check(troll.hp == 300 and arena._player.hp == 100, "the warning remains harmless until its own deadline")
	arena._player.position = Vector3.LEFT * 2.7
	arena._time = snow.ends + 5.56
	arena._combos.advance(arena)
	_check(troll.hp == 270 and arena._player.hp == 100, "the locked blast hits past the wall but can be dodged")
	arena._update_hud()
	if hud._ground_rings.get_child_count() == 1:
		_check(not hud._ground_rings.get_child(0).visible, "the blast removes its projected warning without removing the meteor fire")
	warnings.clear()
	arena._combos.collect_thermal_warnings(arena._time, warnings)
	arena._time += 0.1
	arena._combos.advance(arena)
	_check(warnings.is_empty() and troll.hp == 270, "the blast clears its warning and damages once")
	arena._combos.snow_ended_at = arena._time
	_check(arena._combos.after_snow(arena, Vector3.ZERO, arena._time), "a new recent snow permits another warning")
	arena._player.position = Vector3.LEFT * 2.25
	arena._time += 0.66
	arena._combos.advance(arena)
	_check(arena._player.hp == 73 and troll.hp == 240, "staying inside the warning hits both factions, with normal player resistance")
	_check(arena._combos.after_snow(arena, Vector3.ZERO, arena._time), "another impact in the window can arm a blast")
	arena._combos.collect_thermal_warnings(arena._time, warnings)
	if warnings.size() == 1:
		arena._finish_run()
		_check(not warnings[0].visible, "settlement immediately hides a still-armed ice blast")
		arena._time += 1.0
		arena._combos.advance(arena)
		_check(troll.hp == 240 and arena._player.hp == 73, "a cancelled blast never damages after settlement")
		paused = false
	arena.queue_free()
	await process_frame


func _test_thermal_impact_clock() -> void:
	for offset: float in [-0.004, 0.0, 0.004, 4.996, 5.0, 5.004]:
		var arena := await _fixture(Biomes.WOODS, Build.THERMAL_SHOCK, 71342)
		arena._storm.next_impact = INF
		arena._time = 100.0
		var snow: Variant = arena._regional_weather.start(arena, Storm.BLIZZARD, Vector3.ZERO)
		arena._time = snow.ends - 8.0
		arena._regional_weather.advance(arena)
		var impact: float = snow.ends + offset
		arena._time = impact - 3.0
		var center := Vector3(40.0, 0.0, 40.0)
		var meteor: Node3D = arena._add_meteor(center)
		# Both edge groups put eligibility and the sample on opposite sides of a deadline.
		arena._time = impact + 0.008
		arena._tick_storm(0.016)
		var expected := offset >= 0.0 and offset <= 5.0
		var shocks: Array = arena._combos._thermal_shocks
		_check(meteor.has_landed() and shocks.size() == int(expected),
			"thermal eligibility uses the meteor deadline, not the sample (offset=%s)" % offset)
		if not shocks.is_empty():
			_check(absf(shocks[0].due - arena._time - 0.65) < 0.000001,
				"the visible ice warning still lasts the full 0.65 seconds")
		arena.queue_free()
		await process_frame


func _test_thermal_snow_restart() -> void:
	for offset: float in [-0.004, 0.0, 0.004]:
		var arena := await _fixture(Biomes.WOODS, Build.THERMAL_SHOCK, 71342)
		arena._storm.next_impact = INF
		arena._time = 100.0
		var snow: Variant = arena._regional_weather.start(arena, Storm.BLIZZARD, Vector3.ZERO)
		arena._time = snow.ends - 3.0
		arena._regional_weather.advance(arena)
		arena._time = snow.ends
		arena._regional_weather.advance(arena)
		arena._time = snow.ends + 1.0
		var fresh: Variant = arena._regional_weather.start(arena, Storm.BLIZZARD, Vector3.ZERO)
		arena._time = fresh.starts + offset - 3.0
		var meteor: Node3D = arena._add_meteor(Vector3(40.0, 0.0, 40.0))
		arena._time = fresh.starts + 0.008
		arena._tick_storm(0.016)
		var expected := int(offset < 0.0)
		_check(meteor.has_landed() and arena._combos._thermal_shocks.size() == expected,
			"new snow blocks only impacts at or after its start (offset=%s)" % offset)
		arena.queue_free()
		await process_frame


func _test_thermal_swarm(preview_path: String) -> void:
	var arena := await _fixture(Biomes.FROST, Build.THERMAL_SHOCK)
	var offsets: Array[Vector3] = [Vector3.ZERO, Vector3.LEFT * 4.0, Vector3.RIGHT * 4.0]
	var targets: Array[Actor] = [
		arena._spawn(&"troll", Vector3.FORWARD * 2.25),
		arena._spawn(&"troll", Vector3.LEFT * 6.25),
		arena._spawn(&"troll", Vector3.RIGHT * 6.25),
	]
	arena._player.position = Vector3.BACK * 4.0
	arena._combos.snow_ended_at = arena._time
	arena._start_meteor_swarm(Vector3.ZERO, offsets)
	arena._time += 3.01
	arena._advance_hazards(arena._meteors, 3.01)
	var rings: Array[MeshInstance3D] = []
	arena._combos.collect_thermal_warnings(arena._time, rings)
	_check(rings.size() == offsets.size(), "every simultaneous impact gets its own ice warning with learned fusion")
	for offset in offsets:
		_check(rings.any(func(ring: MeshInstance3D) -> bool:
			return ring.position.slide(Vector3.UP).is_equal_approx(offset)
		), "each ice warning is anchored to its own impact")
	if not preview_path.is_empty() and DisplayServer.get_name() != "headless":
		arena._update_camera(1.0)
		arena._update_hud()
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(preview_path) == OK, "captured simultaneous ice warnings")
	arena._time += 0.64
	arena._combos.advance(arena)
	_check(targets.all(func(target: Actor) -> bool: return target.hp == 300), "no swarm blast damages before its warning expires")
	arena._time += 0.02
	arena._combos.advance(arena)
	_check(targets.all(func(target: Actor) -> bool: return target.hp == 270), "every ice blast independently damages targets beyond the red impact circle")
	_check(rings.all(func(ring: MeshInstance3D) -> bool: return not ring.visible), "all swarm warnings hide immediately after impact")
	arena.queue_free()
	await process_frame


func _test_thermal_upgrade_boundary(with_later: bool) -> void:
	const STEP := 1.0 / 60.0
	var arena := await _fixture(Biomes.WOODS, Build.THERMAL_SHOCK, 71342)
	arena._spawn_wait = INF
	arena._goblin_at = INF
	arena._enemy_director.spawning = false
	arena._storm.next_impact = INF
	arena._time = 40.0
	arena._combos.snow_ended_at = arena._time
	var center: Vector3 = arena._player.position
	var target: Actor = arena._spawn(&"troll", center + Vector3.RIGHT * 2.25)
	target.stun_time = 2.0
	_check(arena._combos.after_snow(arena, center, arena._time), "a thermal blast is armed on real ground")
	var first: Variant = arena._combos._thermal_shocks[0]
	var cracks: MeshInstance3D = first.ring.get_child(0)
	var later: Variant
	if with_later:
		arena._time += 0.48
		arena._combos.after_snow(arena, center + Vector3.LEFT * 5.0, arena._time)
		later = arena._combos._thermal_shocks[1]
	arena._time = first.due - STEP * 0.5
	arena._update_hud()
	var hud: CanvasLayer = arena._hud
	var layer: Node2D = hud._ground_rings
	_check(cracks.is_visible_in_tree() and hud.evolution.visible and hud._ground_warnings.visible,
		"the notice, ground cracks and projected ring are visible before the deadline")
	arena._spawn_xp_orb(center, 5)
	arena._physics_process(STEP)
	_check(paused and arena._combos.thermal_damage_pending() and arena._player.hp == 100 and target.hp == 300,
		"the upgrade pauses before the real thermal hit")
	_check(not cracks.is_visible_in_tree() and hud._ground_warnings.visible == with_later and hud.evolution.visible == with_later,
		"the expired thermal ring, cracks and dodge notice disappear without retiring a later warning")
	if with_later:
		_check(later.ring.is_visible_in_tree() and layer.get_child(0).position == arena._camera.unproject_position(later.ring.position).round(),
			"the later warning is still projected at its own center")
	else:
		_check(not layer.is_visible_in_tree(), "no projected thermal warning remains after the deadline")
	arena._choose_upgrade(0)
	arena._physics_process(STEP)
	_check(not paused and arena._player.hp == 73 and target.hp == 270 and arena._combos._thermal_shocks.size() == int(with_later),
		"resuming applies exactly the deferred thermal hit to both sides")
	arena._combos.advance(arena)
	_check(arena._player.hp == 73 and target.hp == 270, "rechecking the timestamp cannot repeat the expired thermal hit")
	arena.queue_free()
	await process_frame


func _test_sand() -> void:
	var arena := await _fixture(Biomes.WASTES, Build.SAND_BLIND)
	var cultist: Actor = arena._spawn(&"cultist", Vector3(7.0, 0, 0))
	arena._time = 120
	arena._terrain.step(arena)
	_check(not arena._combos.sand_blind(120), "sand alone does not cause blindness")
	arena._time = 125
	arena._terrain.step(arena)
	_check(arena._combos.sand_blind(125), "a wind shift during sand triggers the combo")
	arena._spawn_shot(Build.ARCANE, cultist, Vector3.RIGHT)
	var shot: Variant = arena._shots[0]
	_check(shot.direction.dot(Vector3.RIGHT) < 0.99, "player missiles launch with a scattered direction")
	arena._enemy_director.step(arena, cultist, 1.0 / 60.0)
	_check(arena._enemy_director._bolts.is_empty(), "enemy loses aimed casts in the gust")
	arena._time = 128.01
	arena._enemy_director.step(arena, cultist, 1.0 / 60.0)
	_check(not arena._combos.sand_blind(128.01) and arena._enemy_director._bolts.size() == 1, "enemy reacquires after three seconds")
	arena.queue_free()
	await process_frame


func _test_sand_projectile_recovery() -> void:
	var arena := await _fixture(Biomes.WASTES, Build.SAND_BLIND)
	var origin := Vector3(160, 0, 160)
	arena._player.position = origin
	var target: Actor = arena._spawn(&"troll", origin + Vector3.RIGHT * 6.0)
	arena._time = 127.98
	arena._combos.sand_until = 128.0
	arena._spawn_shot(Build.ARCANE, target, Vector3.RIGHT)
	arena._spawn_shot(Build.HOLY, target, Vector3.RIGHT)
	arena._spawn_shot(Build.ICE, target, Vector3.RIGHT)
	var directions: Array[Vector3] = []
	for shot in arena._shots:
		directions.append(shot.direction)
		_check(shot.direction.dot(Vector3.RIGHT) < 0.99, "gust changes the launch direction")
	var step := 1.0 / 60.0
	arena._tick_shots(step)
	_check(arena._shots.size() == 3, "all three shots remain in flight before the gust expires")
	for i in range(arena._shots.size()):
		_check(arena._shots[i].direction == directions[i], "no shot homes while the gust is active")
	arena._time = 128.0
	arena._tick_shots(step)
	_check(arena._shots.size() == 3, "all three shots remain in flight across the gust boundary")
	for i in range(arena._shots.size()):
		var shot: Variant = arena._shots[i]
		if shot.type == Build.ICE:
			_check(shot.direction == directions[i], "ice is still ballistic after the gust")
		else:
			var turn := directions[i].angle_to(shot.direction)
			_check(is_equal_approx(turn, 9.0 * step) and shot.direction.dot(Vector3.RIGHT) > directions[i].dot(Vector3.RIGHT), "an in-flight homing spell turns toward its target at the normal rate when the gust ends: %s" % shot.type)
	arena.queue_free()
	await process_frame


func _test_sand_boss_targeting(preview_path: String) -> void:
	var arena := await _fixture(Biomes.WASTES, Build.SAND_BLIND)
	var origin := Vector3.ZERO
	arena._player.position = origin
	arena._time = 1275.0
	arena._tick_boss(0.0)
	arena._terrain.step(arena)
	var boss: Actor = arena._final_boss
	boss.position = Vector3(4, 0, 0)
	var near: Actor = arena._spawn(&"skeleton", Vector3(0, 0, 1.05))
	_check(arena._spell_target(origin, 8.2) == boss, "ordinary sandstorm does not override the final objective")
	arena._time = 1280.0
	arena._terrain.step(arena)
	arena._player.cooldown = 0.0
	arena._tick_weapons(0.0)
	_check(arena._shots.size() == 1 and arena._shots[0].target == near and arena._shots[0].direction.dot(Vector3.BACK) < 0.99, "new shots scatter toward the nearest enemy instead of forcing the boss target")
	arena._damage_enemy(boss, 3000)
	var exposed: Actor = boss.exposed_element()
	exposed.position = Vector3(4, 0, 0)
	var hidden: Actor = boss._elements[boss._order[1]]
	hidden.position = Vector3(0.3, 0, 0)
	_check(arena._spell_target(origin, 8.2) == near, "blindness does not target an invulnerable closer element")
	var wall: MeshInstance3D = arena._world.block(Vector3(0, 0.55, 0.55), Vector3(0.7, 1.1, 0.15), Color.WHITE, true)
	arena._crowd_static_rays = true
	_check(arena._spell_target(origin, 8.2) == exposed, "blind aiming still prefers targets with a clear path")
	arena._world.crowd_walls.remove_box(wall.position, wall.get_meta("solid_size"))
	wall.queue_free()
	arena._economy.compasses = 1
	arena._economy.xp_bonus_until = arena._time + 30.0
	arena._boss_intro = 0.0
	arena._update_camera(1.0)
	arena._update_hud()
	var status := arena._hud.get("_sand_blind_hint") as Label
	_check(status != null and status.visible and status.text == "沙暴盲 · 索敌受扰 3 秒", "the active gust has a persistent three-second status")
	if status != null:
		var hud: CanvasLayer = arena._hud
		_check(not status.get_global_rect().intersects(hud._inventory.get_global_rect()) and not status.get_global_rect().intersects(hud._foresight_hint.get_global_rect()), "blindness uses its own row between the inventory and foresight")
	if not preview_path.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(preview_path) == OK, "sand blindness and final objective screen captured")
	arena._time = 1282.1
	arena._update_hud()
	_check(status != null and status.visible and status.text.ends_with("1 秒"), "the status tracks the remaining blindness rather than the whole storm")
	arena._time = 1283.0
	arena._update_hud()
	_check(arena._terrain.sandstorm() and arena._spell_target(origin, 8.2) == exposed and status != null and not status.visible, "three seconds restores vulnerable-element priority even while sand continues")
	arena.queue_free()
	await process_frame


func _test_ice() -> void:
	var arena := await _fixture(Biomes.WOODS, Build.ICE_RESONANCE)
	var troll: Actor = arena._spawn(&"troll", Vector3(2.4, 0, 0))
	var adjacent: Actor = arena._spawn(&"troll", Vector3(4.1, 0, 0))
	var second: Actor = arena._spawn(&"troll", Vector3(2.4, 0, 1.45))
	arena._build.weapons[Build.ICE] = 8
	arena._build.passives[Build.FROST] = 6
	arena._tick_weapons(0.0)
	_check(troll.frozen_until > arena._time and troll.stun_time == 2.0, "freeze is tracked separately from ordinary stun")
	arena._sync_crowd_visuals()
	var frozen := troll.sprite.material_override as ShaderMaterial
	_check(frozen != null and frozen.get_shader_parameter(&"single_frozen") == true, "absolute zero uses the shared frost material")
	arena._on_lightning(troll.position)
	_check(troll.hp == 250 and troll.frozen_until == 0.0, "lightning doubles on frozen target and consumes its freeze payload")
	arena._time += Actor.HIT_FLASH_DURATION
	arena._sync_crowd_visuals()
	_check(troll.sprite.material_override == null, "ice resonance removes frost visuals before the original thaw deadline")
	arena._combos.advance(arena)
	_check(adjacent.hp == 285 and second.hp == 285 and arena._elemental._frozen.size() == 2, "shatter jumps to two neighbors without recursive lightning")
	arena.queue_free()
	await process_frame


func _test_roland_ice_arc() -> void:
	var arena := await _fixture(Biomes.WOODS, Build.ICE_RESONANCE, 71342)
	arena.character = Characters.ROLAND
	var center := Vector3(96, 0, 96)
	var primary: Actor = arena._spawn(&"troll", center)
	var secondary: Actor = arena._spawn(&"gargoyle", center + Vector3.RIGHT * 2.4)
	var neighbor: Actor = arena._spawn(&"troll", center + Vector3.RIGHT * 3.7)
	arena._build.weapons[Build.ICE] = Build.WEAPON_CAP
	arena._build.passives[Build.FROST] = 6
	arena._player.position = center
	arena._update_camera(1.0)
	arena._tick_weapons(0.0)
	primary.frozen_until = 0.0
	arena._elemental.cancel_frozen_payload(primary)
	arena._player.position = center + Vector3.BACK * 8.0
	_check(secondary.frozen_until > arena._time and neighbor.frozen_until > arena._time, "Roland fixture freezes both non-primary targets")
	for seed_value in range(100):
		arena._rng.seed = seed_value
		if arena._rng.randf() < 0.30:
			arena._rng.seed = seed_value
			break
	arena._on_lightning(center)
	_check(primary.hp == 275 and secondary.hp == 104 and secondary.frozen_until == 0.0,
		"Roland's extra lightning jump doubles the resistance-adjusted damage and thaws its frozen target")
	_check(arena._combos._splinters.size() == 1 and arena._elemental._frozen.size() == 1,
		"Roland's lightning jump creates one burst and cancels only the shattered ice payload")
	arena._combos.advance(arena)
	_check(neighbor.hp == 285 and neighbor.frozen_until > arena._time and arena._combos._splinters.is_empty(),
		"shards from Roland's extra jump damage a frozen neighbor without triggering another burst")
	arena.queue_free()
	await process_frame


func _test_ice_shard_targets(preview_path: String) -> void:
	var arena := await _fixture(Biomes.WOODS, Build.ICE_RESONANCE)
	var at := Vector3(2.4, 0, 0)
	var source: Actor = arena._spawn(&"troll", at)
	source.frozen_until = arena._time + 2.0
	var immune: Actor = arena._spawn(&"troll", at + Vector3.LEFT * 1.3)
	immune.immunity = Storm.THUNDER
	var stone: Actor = arena._spawn(&"gargoyle", at + Vector3.BACK * 1.4)
	stone.ai_mode = &"stone"
	var air: Actor = arena._spawn(&"gargoyle", at + Vector3.RIGHT * 1.65)
	var nearby: Actor = arena._spawn(&"troll", at + Vector3.FORWARD * 2.15)
	var spare: Actor = arena._spawn(&"troll", at + Vector3.BACK * 2.85)
	arena._on_lightning(at)
	arena._combos.advance(arena)
	_check(source.hp == 250 and immune.hp == 300 and stone.hp == 120, "the frozen target takes double damage and invalid neighbors remain unharmed")
	_check(air.hp == 112 and nearby.hp == 285 and spare.hp == 300, "shards find two eligible targets and respect airborne gargoyle lightning resistance")
	if arena._hud.get("ice_resonance_arcs") == null:
		_check(false, "ice shards show their own electric links")
	else:
		await _check_ice_links(arena, at, air.position, nearby.position, preview_path)
	arena.queue_free()
	await process_frame


func _test_ice_shard_ties() -> void:
	var arena := await _fixture(Biomes.WOODS, Build.ICE_RESONANCE)
	var center := Vector3(160, 0, 160)
	var frozen: Actor = arena._spawn(&"troll", center)
	frozen.frozen_until = arena._time + 2.0
	var directions := [Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD]
	var neighbors: Array[Actor] = []
	for i in range(24):
		neighbors.append(arena._spawn(&"troll", center + directions[i % 4] * 2.5))
	arena._on_lightning(center)
	arena._combos.advance(arena)
	var hit: Array[Actor] = neighbors.filter(func(enemy: Actor) -> bool: return enemy.hp == enemy.max_hp - 15)
	_check(hit.size() == 2 and hit[0] == neighbors[0] and hit[1] == neighbors[1], "equal-distance shards hit the first two generated enemies in a crowded ring")
	await _check_ice_links(arena, center, neighbors[0].position, neighbors[1].position, "")
	arena.queue_free()
	await process_frame


func _check_ice_links(arena: Node, origin: Vector3, first: Vector3, second: Vector3, preview_path: String) -> void:
	var arcs := arena._hud.get("ice_resonance_arcs") as Node2D
	arena._update_camera(1.0)
	arena._update_hud()
	_check(arcs.visible and arcs.get_child_count() == 2 and not arena._hud.water_net_arcs.visible, "ice links are independent of the water combo")
	if arcs.get_child_count() == 2:
		var a := arcs.get_child(0) as Line2D
		var b := arcs.get_child(1) as Line2D
		_check(a.get("origin") == origin and b.get("origin") == origin and a.get("target") == first and b.get("target") == second, "both links match the real jumps")
	if not preview_path.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(preview_path) == OK, "captured the ice and lightning chain")
	arena._time += 0.33
	arena._update_hud()
	_check(not arcs.visible, "the ice electric links disappear on time")


func _test_geyser() -> void:
	var arena := await _fixture(Biomes.WOODS, Build.EARTH_SURGE)
	var water: Vector3 = Ruins.PUDDLES[0]
	arena._player.position = water + Vector3.LEFT * 3.6
	var flying: Actor = arena._spawn(&"gargoyle", water)
	var outside: Actor = arena._spawn(&"gargoyle", water + Vector3.RIGHT * 6.0)
	arena._regional_weather.start(arena, Storm.QUAKE, water)
	arena._time = 1.99
	arena._regional_weather.advance(arena)
	_check(flying.stun_time == 0.0, "geyser is not active during quake warning")
	_check(arena._particles.active == 0, "quake warning has no stone spray")
	arena._time = 2.0
	arena._regional_weather.advance(arena)
	_check(flying.hp == 120 and flying.stun_time == 1.5 and outside.stun_time == 0.0, "lake creates local knock-up stun; dry ground is not affected")
	_check(arena._particles.active == 36, "quake ejects debris once along each of three fractures")
	if arena._particles.active == 36:
		var a: Vector3 = arena._particles._velocities[0]
		var b: Vector3 = arena._particles._velocities[1]
		_check(a.y > 0.0 and b.y > 0.0 and a.slide(Vector3.UP).dot(b.slide(Vector3.UP)) < 0.0, "fragments spread upward on opposite sides of the fracture")
	arena._particles.advance(0.08)
	await _capture(arena)
	arena._particles.advance(0.50)
	_check(arena._particles.active == 0, "fracture debris expires while the hazard is still active")
	arena.queue_free()
	await process_frame


func _test_geyser_shore() -> void:
	var arena := await _fixture(Biomes.WOODS, Build.EARTH_SURGE)
	var water: Vector3 = Ruins.PUDDLES[0]
	arena._player.position = water + Vector3.LEFT * 4.0
	var quake: Variant = arena._regional_weather.start(arena, Storm.QUAKE, water)
	var strip: MeshInstance3D = quake.lines[1]
	quake.lines[0].position += Vector3.LEFT * 32.0
	quake.lines[2].position += Vector3.RIGHT * 32.0
	var shore: Vector3 = strip.basis.x * (Ruins.PUDDLE_RADIUS + quake.width * 0.5 - 0.08)
	strip.position += shore
	var edge: Vector3 = strip.position - strip.basis.x * quake.width * 0.5
	_check(not arena._is_water_at(strip.position) and arena._is_water_at(edge), "only the strip edge reaches the pond")
	var foe: Actor = arena._spawn(&"gargoyle", edge.slide(Vector3.UP))
	var immune: Actor = arena._spawn(&"gargoyle", edge.slide(Vector3.UP))
	immune.immunity = Storm.QUAKE
	arena._time = quake.starts
	arena._regional_weather.advance(arena)
	_check(foe.stun_time == 1.5 and immune.stun_time == 0.0, "the wet edge triggers a geyser without bypassing quake immunity")
	var dry: Variant = arena._regional_weather.start(arena, Storm.QUAKE, Vector3(128, 0, 128))
	arena._time = dry.starts
	arena._regional_weather.advance(arena)
	_check(dry.spent_water_contacts == 0, "a truly dry fissure does not spawn a water jet")
	arena.queue_free()
	await process_frame


func _test_geyser_flood_and_spell(preview_path: String) -> void:
	var arena := await _fixture(Biomes.KING, Build.EARTH_SURGE, 71342)
	var flood_center := Vector3(32, 0, 0)
	arena._player.position = Vector3(40, 0, 0)
	arena._world.follow(arena._player.position)
	arena._volumes.start(arena, Storm.FLOOD, flood_center, 1.0)
	var flood: Variant = arena._volumes._floods[0]
	arena._time = 18.0
	arena._volumes.advance(arena, 0.0)
	var inner: float = flood_center.x + arena._volumes.MAP_EDGE - flood.width
	var quake: Variant = arena._regional_weather.start(arena, Storm.QUAKE, Vector3(inner - 0.32, 0, 0))
	var strip: MeshInstance3D = quake.lines[1]
	strip.rotation.y = 0.0
	quake.lines[0].position += Vector3.LEFT * 32.0
	quake.lines[2].position += Vector3.RIGHT * 32.0
	_check(not arena._volumes.flooded(strip.position), "the shallow flood is outside the fracture center")
	var intersections: Dictionary[int, Vector3] = arena._regional_weather._fissure_water_contacts(arena, quake)
	_check(intersections.size() == 1 and intersections.has(1) and arena._volumes.flooded(intersections[1]), "the water jet is inside the flood's true overlap")
	var foe: Actor = arena._spawn(&"gargoyle", Vector3(inner + 0.5, 0, 0))
	arena._time = quake.starts
	arena._regional_weather.advance(arena)
	_check(quake.spent_water_contacts == (1 << 1) and foe.stun_time == 1.5, "a flood grazing the edge reliably triggers earth surge")
	if not preview_path.is_empty() and DisplayServer.get_name() != "headless":
		arena._update_camera(1.0)
		arena._update_hud()
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(preview_path) == OK, "captured the flood edge geyser")
	var at := Vector3(-128, 0, -128)
	var spell_quake: Variant = arena._regional_weather.start(arena, Storm.QUAKE, at)
	var field: Vector3 = at + spell_quake.lines[1].basis.x * 0.51
	arena._elemental._add_field(arena, field, 0.12, 4.0, 0, 100)
	intersections = arena._regional_weather._fissure_water_contacts(arena, spell_quake)
	_check(intersections.values().any(func(point: Vector3) -> bool: return arena._elemental.is_spell_water(point, arena._time)), "a narrow temporary spell pool is also found")
	arena.queue_free()
	await process_frame


func _test_geyser_exact_water_boundary() -> void:
	var arena := await _fixture(Biomes.KING, Build.EARTH_SURGE, 71342)
	var channel: Rect2 = arena._terrain.channel_water_rect()
	var bank := Vector3(channel.position.x, 0, 0)
	var quake: Variant = arena._regional_weather.start(arena, Storm.QUAKE, bank)
	var strip: MeshInstance3D = quake.lines[1]
	strip.rotation.y = 0.0
	quake.lines[0].position = Vector3(-128, 0.044, 128)
	quake.lines[2].position = Vector3(128, 0.044, 128)
	strip.position.x = bank.x - quake.width * 0.5 - 0.02
	_check(arena._regional_weather._fissure_water_contacts(arena, quake).is_empty(), "a dry gap does not count as a water contact")
	strip.position.x = bank.x - quake.width * 0.5
	var contacts: Dictionary[int, Vector3] = arena._regional_weather._fissure_water_contacts(arena, quake)
	_check(contacts.size() == 1 and contacts.has(1), "a fissure sharing only the river edge records a contact")
	_check(contacts.get(1, Vector3.INF).is_equal_approx(bank), "the closest point on the shared edge aligns with the crack center")
	strip.position.z = channel.end.y + quake.depth * 0.5
	var corner := Vector3(bank.x, 0, channel.end.y)
	contacts = arena._regional_weather._fissure_water_contacts(arena, quake)
	_check(contacts.get(1, Vector3.INF).distance_to(corner) < 0.001, "a single shared corner is also a valid contact")
	if contacts.has(1):
		var foe: Actor = arena._spawn(&"gargoyle", contacts[1])
		arena._time = quake.starts
		arena._regional_weather.advance(arena)
		_check(quake.spent_water_contacts == 0b010 and foe.stun_time == 1.5, "boundary contact spends one attempt and applies the geyser stun")
	arena.queue_free()
	await process_frame


func _test_delayed_fissure_contacts() -> void:
	var arena := await _fixture(Biomes.WOODS, Build.EARTH_SURGE, 71342)
	var center := Vector3(128, 0, 128)
	var lake: Ruins.FrontierSite = arena._world.frontier_site_at(center, true)
	# Keep all three strips on the opposite side of the procedural lake.
	center.z += -6.0 if lake.at.z > center.z else 6.0
	var quake: Variant = arena._regional_weather.start(arena, Storm.QUAKE, center)
	var positions: Array[Vector3] = []
	var foes: Array[Actor] = []
	for i in range(quake.lines.size()):
		var at := center + Vector3.RIGHT * (float(i) - 1.0) * 6.0
		quake.lines[i].position = at + Vector3.UP * 0.044
		quake.lines[i].rotation.y = 0.0
		positions.append(at)
		foes.append(arena._spawn(&"gargoyle", at))
	arena._elemental._add_field(arena, positions[0], 0.30, 10.0, 0, 300)
	arena._time = quake.starts + 0.10
	arena._regional_weather.advance(arena)
	_check(quake.spent_water_contacts == 1 and foes[0].stun_time == 1.5 and foes[1].stun_time == 0.0 and foes[2].stun_time == 0.0,
		"only the first wet strip produces a jet and spends an attempt at eruption despite a late frame")
	foes[0].stun_time = 0.0
	arena._time = quake.starts + 0.5
	arena._elemental._add_field(arena, positions[1], 0.30, 10.0, 0, 301)
	arena._time = quake.starts + 1.0
	arena._regional_weather.advance(arena)
	_check(foes[0].stun_time == 0.0 and foes[1].stun_time == 1.5 and foes[2].stun_time == 0.0, "later water triggers the second strip without repeating the first")
	foes[1].stun_time = 0.0
	arena._build.perks.erase(Build.EARTH_SURGE)
	arena._time = quake.starts + 2.0
	arena._elemental._add_field(arena, positions[2], 0.30, 10.0, 0, 302)
	var roll := RandomNumberGenerator.new()
	roll.state = arena._rng.state
	while roll.randf() < 0.20:
		arena._rng.randf()
	var previous: int = arena._rng.state
	arena._regional_weather.advance(arena)
	_check(arena._rng.state == roll.state and arena._rng.state != previous and foes[2].stun_time == 0.0, "a newly wet strip gets exactly one natural roll even when it fails")
	var after: int = arena._rng.state
	foes[2].stun_time = 0.0
	arena._time = quake.starts + 3.0
	arena._regional_weather.advance(arena)
	_check(arena._rng.state == after and foes.all(func(enemy: Actor) -> bool: return enemy.stun_time == 0.0), "consumed contacts never roll again even while water remains")
	_check(quake.spent_water_contacts == 0b111 and not quake.has_unspent_water_contacts(), "all three strips spend one attempt and stop checking")
	arena.queue_free()
	await process_frame


func _test_flood_fissure_frame_order() -> void:
	var arena := await _fixture(Biomes.WOODS, Build.EARTH_SURGE, 71342)
	var center := Vector3(128, 0, 128)
	var volume: Variant = arena._volumes
	volume.start(arena, Storm.FLOOD, center, 1.0)
	var flood: Variant = volume._floods[0]
	arena._time = 16.05
	var quake: Variant = arena._regional_weather.start(arena, Storm.QUAKE, center)
	arena._time = 18.0
	volume.advance(arena, 0.0)
	var old_edge: float = flood.front.position.x
	var strip: MeshInstance3D = quake.lines[1]
	strip.position.x = old_edge - float(quake.width) * 0.5 - 0.008
	strip.rotation.y = 0.0
	for index in [0, 2]:
		quake.lines[index].position.x = center.x - 12.0
	_check(arena._regional_weather._fissure_water_contacts(arena, quake).is_empty(), "the previous flood snapshot cannot touch the earthquake strip")
	var foe: Actor = arena._spawn(&"gargoyle", Vector3(old_edge, 0, center.z))
	arena._time = quake.starts
	arena._tick_storm(0.05)
	_check(flood.front.position.x < old_edge and quake.spent_water_contacts == 0b010 and foe.stun_time == 1.5, "water entering on the eruption frame triggers only the newly wet strip")
	arena._time = flood.ends - 2.0
	var late: Variant = arena._regional_weather.start(arena, Storm.QUAKE, center + Vector3.RIGHT * 12.0)
	arena._time = flood.ends - 0.01
	volume.advance(arena, 0.0)
	_check(not arena._regional_weather._fissure_water_contacts(arena, late).is_empty(), "the outgoing flood touches the second quake before recession")
	foe.position = center + Vector3.RIGHT * 12.0
	foe.stun_time = 0.0
	arena._time = flood.ends
	arena._tick_storm(0.01)
	_check(late.spent_water_contacts == 0 and foe.stun_time == 0.0 and not volume.flooded(foe.position), "a quake erupting at recession cannot use stale flood water")
	arena.queue_free()
	await process_frame


func _test_fissure_water_on_expiry(kind: StringName, last_tick_due: bool, late_arrival := false) -> void:
	var perk := Build.EARTH_SURGE if kind == Storm.QUAKE else Build.STEAM_BURST
	var arena := await _fixture(Biomes.WOODS, perk, 71342)
	var center := Vector3(128, 0, 128)
	var fissure: Variant = arena._regional_weather.start(arena, kind, center)
	fissure.ends = fissure.starts + (2.0 if last_tick_due else 1.75)
	arena._time = fissure.starts
	arena._regional_weather.advance(arena)
	arena._time += 1.0
	arena._regional_weather.advance(arena)
	_check(fissure.spent_water_contacts == 0, "no water reaches the fissure in its earlier frames")
	var contact: Vector3 = fissure.lines[0].global_position.slide(Vector3.UP)
	var foe: Actor = arena._spawn(&"troll", contact)
	var initial_hp := foe.hp
	arena._time = fissure.ends + (0.004 if late_arrival else -0.004)
	arena._elemental._add_field(arena, contact, 0.25, 4.0, 0, 1)
	arena._time = fissure.ends + 0.008
	arena._regional_weather.advance(arena)
	_check((foe.hp < initial_hp) == last_tick_due and not arena._regional_weather.has_kind(kind),
		"expiry resolves only the already scheduled damage tick and removes the fissure")
	var reacted: bool = foe.stun_time == 1.5 if kind == Storm.QUAKE else not arena._combos._clouds.is_empty()
	var expected := last_tick_due and not late_arrival
	_check(reacted == expected and fissure.spent_water_contacts == int(expected),
		"the last scheduled tick uses water present at its time, and idle expiry does not check for water")
	arena.queue_free()
	await process_frame


func _test_fissure_contact_clock(kind: StringName, source: String, periodic: bool, offset: float, upgrade := false) -> void:
	var tide := source == "tide-end"
	var arena := await _fixture(Biomes.KING if tide else Biomes.WASTES, Build.EARTH_SURGE if kind == Storm.QUAKE else Build.STEAM_BURST, 71342)
	var at := Vector3(10.0 if tide else 14.0, 0, -10.0)
	var due := 120.0 - offset if tide else 65.0
	arena._time = due - (3.0 if periodic else 2.0)
	var fissure: Variant = arena._regional_weather.start(arena, kind, at)
	for i in range(fissure.lines.size()):
		fissure.lines[i].position = at + Vector3(-35.0 * i, 0.044, 0.0)
		fissure.lines[i].rotation.y = 0.0
	arena._storm.next_impact = INF
	arena._spawn_wait = INF
	arena._goblin_at = INF
	arena._enemy_director.spawning = false
	arena._build.weapons.clear()
	if periodic:
		arena._time = fissure.starts
		arena._regional_weather.advance(arena)
		_check(fissure.spent_water_contacts == 0, "the periodic fixture starts with a dry eruption")
	if not tide:
		_set_contact_water_boundary(arena, source, at, due + offset)
	var target: Actor = arena._spawn(&"gargoyle", at)
	target.ai_ready = INF
	if upgrade:
		arena._spawn_xp_orb(arena._player.position, 5)
	arena._time = due - 0.008
	arena._physics_process(0.016)
	if upgrade:
		_check(paused and fissure.spent_water_contacts == 0, "the real upgrade pause keeps a due eruption pending")
		arena._choose_upgrade(0)
		arena._physics_process(0.0)
	var wet := offset > 0.0 if source.ends_with("-end") else offset <= 0.0
	var reacted: bool = target.stun_time == 1.5 if kind == Storm.QUAKE else arena._combos._clouds.size() == 1
	_check(fissure.spent_water_contacts == int(wet) and reacted == wet,
		"fissure contact reads the scheduled time (kind=%s, source=%s, offset=%s, pause=%s)" % [kind, source, offset, upgrade])
	arena._tick_storm(0.0)
	_check(fissure.spent_water_contacts == int(wet), "an extra pass cannot spend a contact at the same time")
	arena.queue_free()
	paused = false
	await process_frame


func _fixture(id: StringName, fusion: StringName, seed_value := 0) -> Node:
	var arena := ARENA.instantiate()
	arena.profile_path = "user://test-run-%d.cfg" % OS.get_process_id()
	arena.biome = id
	arena.run_seed_override = seed_value
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	await physics_frame
	for enemy: Actor in arena._enemies:
		enemy.queue_free()
	arena._enemies.clear()
	arena._rng.seed = 314
	arena._build.perks.append(fusion)
	return arena


func _capture(arena: Node, full_resolution_path := "") -> void:
	if path.is_empty():
		return
	arena._update_camera(1.0)
	arena._update_hud()
	await create_timer(0.64).timeout
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if not full_resolution_path.is_empty():
		_check(image.save_png(full_resolution_path) == OK, "full-resolution effect is exported")
	image.resize(480, 270, Image.INTERPOLATE_NEAREST)
	image.convert(Image.FORMAT_RGBA8)
	previews.append(image)
	await physics_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
