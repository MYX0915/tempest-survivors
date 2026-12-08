extends SceneTree

const World = preload("res://game/painted_world.gd")
const ArtStyle = preload("res://game/art_style_catalog.gd")
const Characters = preload("res://game/characters.gd")
const Arena = preload("res://game/arena.gd")
const Art = preload("res://game/art_preview.gd")
const Biomes = preload("res://game/biomes.gd")
const Wrath = preload("res://game/wild_wrath.gd")
const Camera = preload("res://game/camera_snap.gd")
const Catalog = preload("res://game/enemy_catalog.gd")
const Lobby = preload("res://game/expedition_menu.gd")
const Profile = preload("res://game/profile.gd")

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var lobby := Lobby.new()
	root.add_child(lobby)
	_check(lobby.profile_path == (Art.PROFILE_PATH if Art.requested() else Profile.DEFAULT_PATH), "only the preview launcher redirects profile data")
	lobby.free()
	if not Art.requested():
		var pixel := _arena(false)
		_check(pixel._art_preview == null and pixel._world_view.size == Vector2i(480, 270)
			and pixel._hud.player_silhouette.visible, "default launcher keeps the original pixel presentation")
		pixel.free()
	_test_coverage()
	var arena := _arena(true)
	var art := arena._art_preview
	if art == null:
		_check(false, "Woods with Maud enables preview")
		_finish()
		return
	_check(arena._world_view.size == Vector2i(960, 540) and not arena._hud.player_silhouette.visible, "only the 3D buffer grows")
	_check(is_equal_approx(arena._camera.world_units_per_ui_pixel(), 17.5 / 270.0), "logical hazard scale is unchanged")
	var in_front := arena._camera.global_position - arena._camera.global_basis.z * 5.0
	_check(Camera.project_ui(arena._camera, in_front).distance_to(Vector2(240.0, 135.0)) < 0.01, "HUD markers stay in the logical viewport")
	_check(arena._world._ground_mesh.material.get_shader_parameter(&"woodland_floor") == ArtStyle.WOODLAND and arena._world._frontier_mesh == arena._world._ground_mesh,
		"central ground and streamed terrain share the selected material")
	_check(Catalog.WAVES.has(&"werewolf"), "ordinary expedition can spawn werewolves")
	_test_sheets(art._maud_frames)
	_test_sheets(art._wolf_frames)
	_test_cast(arena, art)
	_test_wolf(arena, art)
	_finish()


func _arena(preview: bool, biome := Biomes.WOODS, hero := Characters.MAUD) -> Arena:
	var arena := Arena.new()
	arena.art_preview_requested = preview
	arena.biome = biome
	arena.character = hero
	arena.run_seed_override = 67449
	arena.profile_path = "user://style-preview-test.cfg"
	if hero != Characters.MAUD:
		var profile := Profile.new()
		profile.load_from(arena.profile_path)
		_check(profile.unlock_character(hero) == OK, "fixture unlocks selected hero")
	root.add_child(arena)
	arena.set_physics_process(false)
	return arena


func _test_coverage() -> void:
	for hero in Characters.ORDER:
		var art := ArtStyle.hero(hero)
		_check(art != null and art.get_height() > 200, "every default hero has an imported high-resolution cutout")
	for prop in ArtStyle.SCENERY:
		var art := ArtStyle.scenery(prop)
		_check(art != null and art.get_height() > 180, "every repeating prop has transparent painted art")
	for boss in ArtStyle.BOSSES:
		var art := ArtStyle.boss(boss)
		_check(art != null and art.get_height() > 200, "every regional and optional boss has painted art")
	for id in Biomes.ORDER:
		var arena := _arena(true, id, Characters.KANE)
		var material: Variant = arena._world._ground_mesh.material
		var floor_texture: Texture2D = material.get_shader_parameter(&"woodland_floor") if id == Biomes.WOODS else material.albedo_texture
		_check(floor_texture == ArtStyle.floor_for(id)
			and arena._world._frontier_mesh == arena._world._ground_mesh, "every map uses the same new floor through its streamed chunks")
		_check(arena.character == Characters.KANE and is_instance_valid(arena._art_preview._other_hero)
			and not arena._hud.player_silhouette.visible, "a non-Maud hero enters a playable high-resolution battle")
		var frontier := arena._world._chunks[Vector2i(1, 0)] as Node3D
		var painted_prop := false
		var solid_count := 0
		for node in frontier.get_children():
			if node is Sprite3D:
				painted_prop = true
			if node.has_meta("solid_size"):
				solid_count += 1
				_check(not node.visible and node.get_child(0) is StaticBody3D,
					"new scenery does not remove physics blockers")
		_check(painted_prop and solid_count > 0, "new scenery reaches streamed chunks")
		arena._spawn_boss(Vector3(5.0, 0.0, 3.0))
		_check(arena._boss.sprite.texture == ArtStyle.boss(arena._boss.encounter_id), "existing boss state machine uses the new portrait")
		arena.free()
	_test_wrath()
	var crowd := _arena(true)
	for enemy in ArtStyle.ENEMIES:
		crowd._spawn(enemy, Vector3(2.0, 0.0, 2.0))
	var batch := crowd._crowd_visuals
	batch.sync(crowd._enemies, crowd._camera.global_basis, true, crowd._time, true)
	for id in ArtStyle.ENEMIES:
		var texture := ArtStyle.enemy(id)
		_check(texture != null and batch._bands.has(texture) and batch._bands[texture].used >= 1,
			"ordinary enemies use the painted MultiMesh even in dense fights")
	crowd.free()


func _test_wrath() -> void:
	var arena := _arena(true)
	var wrath := Wrath.new()
	wrath.setup(arena)
	arena._register_boss(wrath, Vector3(4.0, 0.0, 2.0))
	arena._sync_crowd_visuals()
	var spirit := arena._art_preview._wrath
	_check(is_instance_valid(spirit) and spirit.texture == ArtStyle.wrath() and spirit.visible,
		"final boss has a high-resolution body alongside original particles")
	wrath.hp = Wrath.SPLIT_AT
	wrath.after_damage()
	arena._sync_crowd_visuals()
	_check(wrath.invulnerable() and wrath._elements.size() == 4 and not spirit.visible,
		"new final boss body does not mask the four existing phase objectives")
	arena.free()


func _test_sheets(frames: Array[AtlasTexture]) -> void:
	_check(frames.size() == 4, "each strip supplies four poses")
	for frame in frames:
		var r := Rect2i(frame.region)
		_check(Rect2i(Vector2i.ZERO, Vector2i(frame.atlas.get_size())).encloses(r), "pose lies inside the source sheet")
		# Source runs check alpha bytes; exported headless rendering can use dummy textures.
		if not Art.requested():
			var source := frame.atlas.get_image()
			var opaque_samples := 0
			for y in range(r.position.y, r.end.y, 24):
				for x in range(r.position.x, r.end.x, 24):
					opaque_samples += int(source.get_pixel(x, y).a > 0.8)
			_check(opaque_samples > 45 and source.get_pixelv(r.position).a < 0.1, "pose has artwork and a transparent corner")


func _test_cast(arena: Arena, art: Art) -> void:
	var target := arena._enemies[0]
	var shots := arena._shots.size()
	arena._player.cooldown = 0.0
	arena._tick_weapons(0.0)
	arena._sync_crowd_visuals()
	_check(arena._shots.size() == shots + 1 and art._maud.texture == art._maud_frames[Art.RELEASE],
		"actual arcane shot triggers authored release without adding another projectile")
	arena._time += 0.10
	arena._sync_crowd_visuals()
	_check(art._maud.texture == art._maud_frames[Art.RECOVERY], "release advances to recovery")
	arena._time += 0.12
	arena._player.cooldown = 0.15
	arena._sync_crowd_visuals()
	_check(art._maud.texture == art._maud_frames[0], "an eligible follow-up starts anticipation")
	arena._player.cooldown = 0.05
	arena._sync_crowd_visuals()
	_check(art._maud.texture == art._maud_frames[1], "final preparation switches to the gather pose")
	target.hp = 0
	for enemy in arena._enemies:
		enemy.hp = 0
	arena._sync_crowd_visuals()
	_check(art._maud.texture == art._maud_frames[Art.STAND], "invalid targets do not advertise a new cast")


func _test_wolf(arena: Arena, art: Art) -> void:
	var wolf := arena._spawn(&"werewolf", Vector3(-3.0, 0.0, 0.0))
	wolf.ai_ready = 0.0
	arena._enemy_director._wolf(arena, wolf, 0.016, Vector3.RIGHT, 3.0, 1.0)
	arena._sync_crowd_visuals()
	var view: Art.WolfView = wolf.get_meta(&"art_preview_view")
	_check(wolf.ai_mode == &"windup" and view.sprite.texture == art._wolf_frames[Art.CROUCH]
		and view.sprite.flip_h and not wolf.sprite.visible, "windup mirrors towards aim and draws exactly one actor")
	_check(absf(view.sprite.position.y - Art.FOOT_CLEARANCE) < 0.05 and absf(art._maud.position.y - Art.FOOT_CLEARANCE) < 0.05,
		"authored poses are anchored near the actors' feet")
	var warning: Vector3 = arena._enemy_director.pending_charge_motion(wolf, arena.MAGE_SPEED, arena._time)
	_check(warning.x > 0.0, "original charge warning follows the same aim")
	arena._time = wolf.ai_until + 0.001
	arena._enemy_director._wolf(arena, wolf, 0.016, Vector3.RIGHT, 3.0, 1.0)
	arena._sync_crowd_visuals()
	_check(wolf.ai_mode == &"charge" and view.sprite.texture == art._wolf_frames[Art.LAUNCH], "takeoff is driven by the combat transition")
	arena._time += 0.10
	arena._sync_crowd_visuals()
	_check(view.sprite.texture == art._wolf_frames[Art.DASH], "charge advances to the airborne pose")
	arena._time = wolf.ai_until
	arena._enemy_director._wolf(arena, wolf, 0.0, Vector3.RIGHT, 3.0, 1.0)
	arena._sync_crowd_visuals()
	_check(wolf.ai_mode == &"pursuit" and view.sprite.texture == art._wolf_frames[Art.BRAKE], "charge recovery does not extend attack time")
	wolf.reset_life(Vector3(-3.0, 0.0, 0.0))
	arena._sync_crowd_visuals()
	_check(view.sprite.texture == art._wolf_frames[Art.LAUNCH], "recycling clears recovery and facing state")
	wolf.elite = &"split"
	arena._sync_crowd_visuals()
	_check(view.sprite.visible and not wolf.sprite.visible and view.sprite.texture == World.elite(&"werewolf"), "split elites use the new three-headed silhouette")


func _check(condition: bool, description: String) -> void:
	if not condition:
		_failures.append(description)


func _finish() -> void:
	for issue in _failures:
		printerr("FAIL: ", issue)
	if _failures.is_empty():
		print("PASS: four streamed biomes, hero and boss assets, crowd batching, isolated profile, combat projections and authored actions.")
	quit(int(not _failures.is_empty()))
