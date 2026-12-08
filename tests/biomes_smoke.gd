extends SceneTree

const ARENA := preload("res://game/arena.tscn")
const LOBBY := preload("res://game/expedition_menu.tscn")
const Biomes = preload("res://game/biomes.gd")
const Profile = preload("res://game/profile.gd")
const Storm = preload("res://game/storm.gd")
const Actor = preload("res://game/actor.gd")
const Soundscape = preload("res://game/soundscape.gd")

var failures: Array[String] = []
var captures: Array[Image] = []
var _capture_path := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and DisplayServer.get_name() != "headless":
		_capture_path = args[0]
	await _test_lobby_and_profile()
	await _test_woods()
	await _test_shelter_outline()
	await _test_shelter_rejects_blocked_approach()
	await _test_shelter_checks_body_clearance()
	await _test_shelter_uses_new_tide()
	await _test_shelter_rejects_live_hazard(Storm.FLOOD)
	await _test_shelter_rejects_live_hazard(Storm.MAGMA)
	await _test_shelter_defers_unsafe_refresh()
	await _test_ward_crossing(Biomes.WOODS)
	await _test_ward_crossing(Biomes.WASTES)
	for ward_map in [Biomes.WOODS, Biomes.WASTES]:
		await _test_ward_recovery_clock(ward_map, 0.016)
		await _test_ward_recovery_clock(ward_map, 0.0)
	await _test_ward_overlaps_recovery_landmark()
	await _test_statue_crossing()
	await _test_wastes()
	await _test_frost()
	await _test_king()
	if not _capture_path.is_empty() and captures.size() == 4:
		var montage := Image.create_empty(960, 540, false, Image.FORMAT_RGBA8)
		for i in range(4):
			montage.blit_rect(captures[i], Rect2i(0, 0, 480, 270), Vector2i(i % 2 * 480, int(i >= 2) * 270))
		montage.resize(1920, 1080, Image.INTERPOLATE_NEAREST)
		_check(montage.save_png(_capture_path) == OK, "four-map preview saved")
	for issue in failures:
		printerr("FAIL: ", issue)
	if failures.is_empty():
		print("PASS: four maps, unlock ledger, recovery landmark direction and limits, sanctuary and shelter, magma, oasis and sandstorm, ice and blizzard, tide and quake, throne chest.")
	root.get_node("DesktopShutdown").request_close(0 if failures.is_empty() else 1)


func _test_lobby_and_profile() -> void:
	var scratch := DirAccess.create_temp("tempest-biomes-smoke")
	if scratch == null:
		_check(false, "create an isolated map profile directory")
		return
	var path := scratch.get_current_dir().path_join("profile.cfg")
	var profile := Profile.new()
	profile.load_from(path)
	_check(profile.unlocked_maps == [Biomes.WOODS], "new player starts with woods only")
	_check(profile.unlock_map(Biomes.WASTES) == ERR_UNAVAILABLE, "map does not unlock with insufficient funds")
	_check(profile.credit_stardust(6500) == OK, "fund temporary profile")
	_check(profile.unlock_map(Biomes.WASTES) == OK and profile.stardust == 5500, "Wastes costs 1000")
	_check(profile.unlock_map(Biomes.WASTES) == OK and profile.stardust == 5500, "unlock cannot charge twice")
	_check(profile.unlock_map(Biomes.FROST) == OK and profile.stardust == 3500, "Frost costs 2000")
	_check(profile.unlock_map(Biomes.KING) == OK and profile.stardust == 0, "King costs 3500")
	var lobby := LOBBY.instantiate()
	lobby.profile_path = path
	root.add_child(lobby)
	current_scene = lobby
	await process_frame
	_check(lobby._buttons.size() == 4 and lobby._profile.unlocked_maps.size() == 4, "the lobby loads four persistent buttons")
	if not _capture_path.is_empty():
		await RenderingServer.frame_post_draw
		var preview := root.get_texture().get_image()
		preview.resize(1440, 810, Image.INTERPOLATE_NEAREST)
		_check(preview.save_png(_capture_path.get_basename() + "-lobby.png") == OK, "map selector preview saved")
	var mode_key := InputEventKey.new()
	mode_key.physical_keycode = KEY_M
	mode_key.pressed = true
	lobby._unhandled_key_input(mode_key)
	_check(lobby._abyss and lobby._mode.text.contains("30:00"), "map selector toggles the abyss mode")
	lobby._buttons[2].pressed.emit()
	await scene_changed
	var selected := current_scene
	_check(selected.biome == Biomes.FROST and selected.abyss and selected.profile_path == path and selected._storm.next_kind == Storm.BLIZZARD, "selection routes to the actual frost arena")
	Input.action_press(&"restart")
	await scene_changed
	Input.action_release(&"restart")
	_check(current_scene.biome == Biomes.FROST and current_scene.abyss and current_scene != selected, "R reload preserves the selected map")
	Input.action_press(&"map_menu")
	await scene_changed
	Input.action_release(&"map_menu")
	_check(current_scene.scene_file_path == "res://game/expedition_menu.tscn", "F10 returns to the map selector")
	current_scene.queue_free()
	await process_frame


func _test_woods() -> void:
	var arena := await _fixture(Biomes.WOODS)
	await _capture()
	var hint: Label = arena._hud._recovery_hint
	_check(not hint.visible, "healthy player outside the healing area is not distracted by its hint")
	arena._player.hp = 50
	arena._player.position = Biomes.HEAL_STATUE - Vector3.RIGHT * 6
	arena._update_hud()
	_check(hint.visible and hint.text == "回血圣像 · 东 6 米", "injured player sees the statue's actual direction and distance")
	arena._player.position = Biomes.HEAL_STATUE - Vector3.RIGHT * 25
	arena._update_hud()
	_check(not hint.visible, "local landmark guidance has a 24m limit")
	arena._player.position = Biomes.HEAL_STATUE + Vector3.BACK * (Biomes.HEAL_STATUE_RADIUS + 0.10)
	arena._terrain.resolve_recovery(arena, 1.0)
	_check(arena._player.hp == 50, "standing outside the marked statue boundary grants no recovery")
	arena._player.position = Biomes.HEAL_STATUE + Vector3.BACK * 1.45
	arena._terrain.resolve_recovery(arena, 1.0)
	_check(arena._player.hp == 53, "monastery statue heals within its field")
	arena._update_camera(1.0)
	arena._update_hud()
	var boundary: MeshInstance3D = arena._world.recovery_ring
	var recovery_layer := arena._hud.get("_recovery_rings") as Node2D
	_check(boundary.layers == 0 and recovery_layer != null and recovery_layer.is_visible_in_tree(), "the statue uses one projected recovery ring in clear weather")
	_check(hint.visible and hint.text.contains("每秒恢复 3") and hint.get_minimum_size().x <= 134.0, "healing guidance fits the sidebar")
	_check(is_equal_approx((boundary.mesh as PlaneMesh).size.x, Biomes.HEAL_STATUE_RADIUS * 2), "green ring shows the exact healing radius")
	_check(not arena._terrain.sheltered(arena._player.position, arena._time), "statue recovery does not grant disaster immunity")
	await _capture_recovery(1)
	arena._time = 299
	arena._terrain.step(arena)
	arena._update_hud()
	_check(arena._terrain._shelter == null, "shelter waits until five minutes")
	_check(not arena._hud._shelter_panel.visible, "no navigation before the campfire spawns")
	arena._time = 300.0
	arena._terrain.step(arena)
	_check(is_instance_valid(arena._terrain._shelter), "five-minute campfire shelter appears")
	var fire: Vector3 = arena._terrain._shelter.position
	_check(arena._terrain.shelter_hint(fire - Vector3.RIGHT * 25.0, 300.0).is_empty(), "distant shelter hint is hidden")
	arena._player.position = fire + Vector3(-3, 0, 4)
	arena._update_hud()
	_check(arena._hud._shelter_panel.visible and arena._hud._shelter_detail.text == "东北 5 米", "campfire HUD shows bearing and ground distance")
	arena._player.position = fire
	arena._time = 300.01
	arena._terrain.resolve_recovery(arena, 0.0)
	arena._hit_player_with_disaster(40)
	_check(arena._player.hp == 53, "entry provides immediate protection")
	arena._update_hud()
	_check(arena._hud._shelter_detail.text == "庇护中 · 3 秒", "entry starts the HUD countdown")
	arena._time = 301.01
	arena._terrain.resolve_recovery(arena, 1.0)
	_check(arena._player.hp == 58, "one elapsed second of protection heals five percent")
	arena._player.position = fire + Vector3.RIGHT * 4.0
	arena._time = 301.5
	arena._terrain.resolve_recovery(arena, 0.0)
	arena._update_hud()
	_check(not arena._terrain.sheltered(arena._player.position, 301.5) and arena._hud._shelter_detail.text == "西 4 米 · 剩 2 秒", "leaving the ring loses protection but does not reset the timer")
	arena._player.position = fire
	arena._time = 302.5
	arena._terrain.resolve_recovery(arena, 0.0)
	arena._update_hud()
	_check(arena._terrain.sheltered(fire, 302.5) and arena._hud._shelter_detail.text == "庇护中 · 1 秒", "returning within the window uses the original expiry")
	arena._time = 303.02
	arena._terrain.resolve_recovery(arena, 0.0)
	arena._hit_player_with_disaster(20)
	_check(arena._player.hp == 40, "shelter loses ward after three seconds")
	arena._update_hud()
	_check(not arena._hud._shelter_panel.visible and not arena._terrain._shelter_ring.visible, "expired shelter loses both directions and the ground ring")
	arena._time = 600.0
	arena._terrain.step(arena)
	arena._update_hud()
	_check(arena._hud._shelter_panel.visible, "the next five-minute refresh restores the hint")
	arena.queue_free()
	await process_frame


func _test_shelter_outline() -> void:
	var arena := await _fixture(Biomes.FROST)
	arena._time = 297.0
	arena._regional_weather.start(arena, Storm.BLIZZARD, Vector3.ZERO, true)
	arena._time = 300.0
	arena._regional_weather.advance(arena)
	arena._terrain.step(arena)
	if not is_instance_valid(arena._terrain._shelter):
		_check(false, "fixture spawns a portable shelter during snow")
		arena.queue_free()
		await process_frame
		return
	var source: MeshInstance3D = arena._terrain._shelter_ring
	var center: Vector3 = source.global_position
	arena._player.position = center.slide(Vector3.UP) + Vector3.RIGHT * 4.0
	arena._update_camera(1.0)
	arena._update_hud()
	var hud: CanvasLayer = arena._hud
	var layer := hud.get("_recovery_rings") as Node2D
	_check(hud._field_mask.visible and source.layers == 0 and layer != null and layer.is_visible_in_tree() and layer.get_child_count() == 1, "snow cannot cover the only portable sanctuary circle")
	if layer != null and layer.get_child_count() == 1:
		var marker := layer.get_child(0) as Sprite2D
		var camera: Camera3D = arena._camera
		var point := camera.unproject_position(center)
		var edge := camera.unproject_position(center + Vector3.RIGHT * arena._terrain.SHELTER_RADIUS)
		_check(marker.position == point.round() and absf(marker.scale.x * marker.texture.get_width() - absf(edge.x - point.x) * 2.0) <= 1.0, "the visible shelter circle matches the real protection radius")
		_check(hud._field_mask.get_index() < layer.get_index() and layer.get_index() < hud._ground_warnings.get_index(), "protection is above the mask but does not cover warnings")
		arena._player.position = center.slide(Vector3.UP)
		arena._terrain.resolve_recovery(arena, 0.0)
		arena._update_hud()
		_check(marker.is_visible_in_tree() and arena._terrain.sheltered(arena._player.position, 300.0), "entering a shelter keeps its marker until protection ends")
		arena._time = 303.0
		arena._terrain.resolve_recovery(arena, 0.0)
		arena._update_hud()
		_check(not marker.is_visible_in_tree() and not arena._terrain.sheltered(arena._player.position, 303.0), "the shelter ring disappears at the exact expiry without removing the campfire")
		_check(is_instance_valid(arena._terrain._shelter), "the shelter decoration remains after expiry")
	arena.queue_free()
	await process_frame


func _test_shelter_rejects_blocked_approach() -> void:
	var arena := await _fixture(Biomes.WOODS)
	var origin := Vector3(96, 0, 96)
	arena._player.position = origin
	var rng := RandomNumberGenerator.new()
	rng.state = arena._rng.state
	var first_roll := origin + Vector3(rng.randf_range(-12.0, 12.0), 0, rng.randf_range(-12.0, 12.0))
	arena._world.block(origin.lerp(first_roll, 0.5) + Vector3.UP, Vector3(1.1, 2.0, 1.1), Color.WHITE, true)
	_check(not arena._world.crowd_walls.contains(first_roll) and not arena._world.crowd_walls.clear_path(origin, first_roll), "fixture blocks only the approach to the first rolled point")
	arena._time = 300.0
	arena._terrain.step(arena)
	var shelter: Node3D = arena._terrain._shelter
	_check(is_instance_valid(shelter) and shelter.position != first_roll and arena._world.crowd_walls.clear_path(origin, shelter.position), "a standable point beyond a wall is skipped in favor of an open approach")
	arena.queue_free()
	await process_frame


func _test_shelter_checks_body_clearance() -> void:
	var arena := await _fixture(Biomes.FROST)
	var player: CharacterBody3D = arena._player
	var origin := Vector3(960, 0, 960)
	player.position = origin
	var rng := RandomNumberGenerator.new()
	rng.state = arena._rng.state
	var offset := Vector3(rng.randf_range(-12.0, 12.0), 0, rng.randf_range(-12.0, 12.0))
	var heading := offset.normalized()
	var first := origin + offset
	var wall := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.0, 2.0, 0.20)
	collider.shape = box
	wall.add_child(collider)
	wall.position = origin.lerp(first, 0.5) + heading.cross(Vector3.UP) * 1.70 + Vector3.UP
	wall.rotation.y = atan2(heading.x, heading.z)
	arena.add_child(wall)
	await physics_frame
	await physics_frame
	_check(not arena._wall_between(origin, first) and player.test_move(player.global_transform, offset), "a dynamic wall edge clips the player but not the center ray")
	arena._time = 300.0
	arena._terrain.step(arena)
	var shelter: Node3D = arena._terrain._shelter
	_check(is_instance_valid(shelter) and not shelter.position.is_equal_approx(first) and not player.test_move(player.global_transform, shelter.position - origin), "campfire chooses a roll reachable by the actual player collider")
	arena.queue_free()
	await process_frame


func _test_shelter_uses_new_tide() -> void:
	var arena := await _fixture(Biomes.KING)
	var terrain = arena._terrain
	var first := Vector3(Biomes.CHANNEL_X + Biomes.CHANNEL_WIDTH * 0.5 + 0.20, 0, 9.0)
	var rng := RandomNumberGenerator.new()
	var seed_state: int = arena._rng.state
	rng.state = seed_state
	var origin := first - Vector3(rng.randf_range(-12.0, 12.0), 0, rng.randf_range(-12.0, 12.0))
	arena._player.position = origin
	terrain._shelter_retry_at = 390.0
	arena._time = 389.99
	terrain.step(arena)
	_check(terrain.movement(first) == 1.0 and terrain._find_shelter_point(arena, origin).is_equal_approx(first), "the first roll is otherwise valid at low tide")
	arena._rng.state = seed_state
	arena._time = 390.0
	terrain.step(arena)
	var shelter: Node3D = terrain._shelter
	_check(terrain.movement(first) < 1.0 and is_instance_valid(shelter) and terrain.movement(shelter.position) == 1.0, "a retry on the rising-tide frame uses the new bank instead of spawning in water")
	arena.queue_free()
	await process_frame


func _test_shelter_rejects_live_hazard(kind: StringName) -> void:
	var arena := await _fixture(Biomes.WOODS)
	var terrain = arena._terrain
	var first := Vector3(972, 0, 960)
	var rng := RandomNumberGenerator.new()
	var seed_state: int = arena._rng.state
	rng.state = seed_state
	var offset := Vector3(rng.randf_range(-12.0, 12.0), 0, rng.randf_range(-12.0, 12.0))
	var origin := first - offset
	arena._player.position = origin
	arena._time = 298.0
	if kind == Storm.FLOOD:
		arena._time = 275.0
		arena._volumes.start(arena, kind, first, 1.0)
	else:
		arena._regional_weather.start(arena, kind, first)
	_check(terrain._find_shelter_point(arena, origin).is_equal_approx(first), "%s warning does not block an otherwise safe roll" % kind)
	arena._rng.state = seed_state
	arena._time = 300.0
	arena._volumes.sync_flood_fronts(arena._time)
	_check(not terrain.lava_at(first) and terrain.movement(first) == 1.0, "static terrain alone sees a dry, walkable point")
	if kind == Storm.FLOOD:
		_check(arena._volumes.flooded(first), "the first roll is inside the current flood front")
	else:
		var event: Variant = arena._regional_weather._events.back()
		_check(event.starts == arena._time and not event.live and arena._regional_weather._inside(event, first), "the first roll is inside the fissure on its exact activation frame")
	terrain.step(arena)
	var shelter: Node3D = terrain._shelter
	_check(is_instance_valid(shelter) and not shelter.position.is_equal_approx(first), "%s moves the five-minute campfire to another valid roll" % kind)
	if is_instance_valid(shelter):
		_check(not arena._volumes.flooded(shelter.position) and (kind != Storm.MAGMA or not arena._regional_weather._inside(arena._regional_weather._events.back(), shelter.position)), "%s replacement is outside the actual danger area" % kind)
	arena._rng.state = seed_state
	arena._time = 330.0
	arena._volumes.sync_flood_fronts(arena._time)
	_check(terrain._find_shelter_point(arena, origin).is_equal_approx(first), "%s expiration makes the same point eligible again before cleanup" % kind)
	arena.queue_free()
	await process_frame


func _test_shelter_defers_unsafe_refresh() -> void:
	var arena := await _fixture(Biomes.WOODS)
	var terrain = arena._terrain
	var blocked := Vector3(96, 0, 96)
	arena._world.block(blocked + Vector3.UP, Vector3(26, 2, 26), Color.WHITE, true)
	arena._player.position = blocked
	arena._time = 300.0
	terrain.step(arena)
	arena._update_hud()
	_check(terrain._shelter == null and not arena._hud._shelter_panel.visible, "no campfire or guidance when every landing point is blocked")
	_check(not terrain.sheltered(blocked, 300.0), "an invalid fallback cannot grant protection inside the obstacle")
	arena._player.position = Vector3.ZERO
	var rng_state: int = arena._rng.state
	arena._time = 300.99
	terrain.step(arena)
	_check(arena._rng.state == rng_state and terrain._shelter == null, "unsafe placement does not search again before the retry time")
	arena._time = 301.0
	terrain.step(arena)
	var first: Node3D = terrain._shelter
	_check(is_instance_valid(first), "retry creates a shelter once the player reaches open ground")
	if is_instance_valid(first):
		_check(terrain._next_fire == 600.0, "retry keeps the next absolute five-minute slot")
		_check(arena._world.crowd_walls.clear_path(Vector3.ZERO, first.position) and not arena._wall_between(Vector3.ZERO, first.position), "the chosen shelter has an open approach")
		_check(not terrain.sheltered(Vector3.ZERO, 301.0) and terrain._shelter_start < 0.0, "landing outside the player leaves the campfire unused")
		arena._player.position = blocked
		arena._time = 600.0
		terrain.step(arena)
		_check(terrain._shelter == first and not first.is_queued_for_deletion(), "unavailable replacement preserves the previous shelter")
		arena._player.position = Vector3.ZERO
		arena._time = 601.0
		terrain.step(arena)
		_check(is_instance_valid(terrain._shelter) and terrain._shelter != first and first.is_queued_for_deletion(), "valid refresh replaces the old shelter once")
		_check(terrain._next_fire == 900.0, "replacement does not shift the schedule")
	arena.queue_free()
	await process_frame


func _test_ward_crossing(map_id: StringName) -> void:
	var arena := await _fixture(map_id)
	var terrain = arena._terrain
	var center := Biomes.OASIS
	var radius := Biomes.OASIS_RADIUS
	if map_id == Biomes.WOODS:
		if not terrain._spawn_shelter(arena):
			_check(false, "fixture spawns the standard portable shelter")
			arena.queue_free()
			await process_frame
			return
		center = Vector3.ZERO
		terrain._shelter.position = center
		radius = terrain.SHELTER_RADIUS
	arena._enemy_director.spawning = false
	arena._spawn_wait = INF
	arena._goblin_at = INF
	arena._time = 10.0
	arena._player.position = center + Vector3.RIGHT * (radius + 0.03)
	await _move_on_lightning(arena, &"move_west")
	var began: float = terrain._shelter_start if map_id == Biomes.WOODS else terrain._oasis_start
	_check(arena._player.position.distance_to(center) < radius, "%s entry physically crosses the ward boundary" % map_id)
	_check(arena._player.hp == 100 and arena._player.stun_time == 0.0 and is_equal_approx(began, arena._time), "%s ward prevents all effects of the same-frame lightning" % map_id)
	arena._player.position = center + Vector3.RIGHT * (radius - 0.02)
	await _move_on_lightning(arena, &"move_east")
	_check(arena._player.position.distance_to(center) > radius and arena._player.hp < 100, "%s exit immediately restores lightning exposure" % map_id)
	_check((terrain._shelter_start if map_id == Biomes.WOODS else terrain._oasis_start) == began, "%s crossing does not reset the ward duration" % map_id)
	arena.queue_free()
	await process_frame


func _move_on_lightning(arena: Node, action: StringName) -> void:
	var bolt: Node = arena._add_lightning(arena._player.position)
	arena._time = bolt.started_at + bolt.LEAD - 0.005
	bolt.advance(arena._time)
	await _move_one_frame(arena, action)
	_check(bolt.has_struck(), "lightning resolves on the crossed frame")


func _move_one_frame(arena: Node, action: StringName) -> void:
	await process_frame
	Input.action_press(action)
	arena.set_physics_process(true)
	await physics_frame
	await physics_frame
	arena.set_physics_process(false)
	Input.action_release(action)


func _test_ward_recovery_clock(map_id: StringName, entry_delta: float) -> void:
	var arena := await _fixture(map_id)
	var terrain = arena._terrain
	var label := "%s (entry step %.3f)" % [map_id, entry_delta]
	var center := Biomes.OASIS
	if map_id == Biomes.WOODS:
		_check(terrain._spawn_shelter(arena), "fixture creates the portable shelter")
		if not is_instance_valid(terrain._shelter):
			arena.queue_free()
			await process_frame
			return
		center = Vector3.ZERO
		terrain._shelter.position = center
	arena._player.position = center
	arena._player.hp = 50
	arena._time = 300.0
	terrain.resolve_recovery(arena, entry_delta)
	_check(arena._player.hp == 50 and terrain.sheltered(center, 300.0), "%s protects on entry without healing for time before entry" % label)
	var sample := 0
	while arena._time < 302.998:
		var delta := minf(0.016 if sample % 2 == 0 else 0.011, 302.998 - arena._time)
		arena._time += delta
		terrain.resolve_recovery(arena, delta)
		sample += 1
	_check(arena._player.hp == 64, "%s has not yet credited the fifteenth point" % label)
	arena._time = 303.013
	terrain.resolve_recovery(arena, 0.015)
	_check(arena._player.hp == 65 and not terrain.sheltered(center, 303.013), "%s credits the remaining 2 ms without extending immunity" % label)
	arena._time = 304.0
	terrain.resolve_recovery(arena, 0.987)
	_check(arena._player.hp == 65, "%s does not heal past three seconds" % label)
	arena.queue_free()
	await process_frame


func _test_ward_overlaps_recovery_landmark() -> void:
	var arena := await _fixture(Biomes.WOODS)
	var terrain = arena._terrain
	if not terrain._spawn_shelter(arena):
		_check(false, "fixture creates a shelter near the statue")
		arena.queue_free()
		await process_frame
		return
	terrain._shelter.position = Biomes.HEAL_STATUE
	arena._player.position = Biomes.HEAL_STATUE
	arena._player.hp = 50
	arena._time = 300.0
	terrain.resolve_recovery(arena, 0.0)
	arena._time = 302.9
	terrain.resolve_recovery(arena, 2.9)
	_check(arena._player.hp == 64, "the statue does not stack its healing with the active shelter")
	arena._time = 303.4
	terrain.resolve_recovery(arena, 0.5)
	_check(arena._player.hp == 66 and not terrain.sheltered(arena._player.position, 303.4),
		"the expiry step heals the remaining ward fraction and then uses the statue rate")
	arena.queue_free()
	await process_frame


func _test_statue_crossing() -> void:
	var arena := await _fixture(Biomes.WOODS)
	arena._enemy_director.spawning = false
	arena._spawn_wait = INF
	arena._goblin_at = INF
	var center := Biomes.HEAL_STATUE
	var radius := Biomes.HEAL_STATUE_RADIUS
	arena._player.hp = 50
	arena._player.position = center + Vector3.BACK * (radius + 0.03)
	arena._terrain._heal_fraction = 0.98
	await _move_one_frame(arena, &"move_north")
	_check(arena._player.position.distance_to(center) < radius and arena._player.hp == 51, "statue healing samples the new position after entering")
	arena._player.position = center + Vector3.BACK * (radius - 0.02)
	arena._terrain._heal_fraction = 0.98
	await _move_one_frame(arena, &"move_south")
	_check(arena._player.position.distance_to(center) > radius and arena._player.hp == 51, "statue healing stops as soon as movement leaves the ring")
	arena.queue_free()
	await process_frame


func _test_wastes() -> void:
	var arena := await _fixture(Biomes.WASTES)
	await _capture()
	var lava := Vector3(Biomes.lava_x(10), 0, Biomes.lava_z(10))
	arena._player.position = lava
	var bat: Actor = arena._spawn(&"bat", lava)
	var walker: Actor = arena._spawn(&"troll", lava + Vector3(0.0, 0, 0.1))
	arena._time = 1.0
	arena._terrain.apply_player_damage(arena)
	arena._terrain.apply_enemy_damage(arena)
	_check(arena._player.hp == 89 and bat.hp == 15 and walker.hp == 275, "lava hurts both ground factions; fliers are immune")
	arena._player.position = Biomes.OASIS + Vector3.RIGHT * 5.0
	arena._update_hud()
	_check(arena._hud._recovery_hint.text == "绿洲 · 西 5 米", "injured player gets a direction before oasis activation")
	arena._player.position = Biomes.OASIS
	arena._time = 1.0
	arena._terrain.resolve_recovery(arena, 0.0)
	arena._time = 2.0
	arena._terrain.resolve_recovery(arena, 1.0)
	_check(arena._player.hp == 94 and arena._terrain.sheltered(arena._player.position, 2.0), "oasis heals for time inside and protects from disasters")
	arena._update_camera(1.0)
	arena._update_hud()
	_check(arena._hud._recovery_hint.text == "绿洲庇护 · 剩 2 秒" and arena._world.recovery_ring.visible, "oasis shows the actual first-entry timer")
	await _capture_recovery(2)
	arena._time = 5.01
	arena._terrain.resolve_recovery(arena, 0.0)
	arena._update_hud()
	_check(not arena._hud._recovery_hint.visible and not arena._world.recovery_ring.visible and not arena._terrain.sheltered(arena._player.position, 5.01), "expired oasis no longer looks protective")
	arena._time = 120.0
	arena._terrain.step(arena)
	arena._update_hud()
	_check(arena._terrain.sandstorm() and arena._hud._field_mask.visible, "sandstorm applies visibility reduction")
	var clear := Vector3.ZERO
	arena._player.position = clear
	arena._player.hp = 100
	var fissure: Variant = arena._regional_weather.start(arena, Storm.MAGMA, clear)
	arena._time = 121.9
	arena._regional_weather.advance(arena)
	_check(arena._player.hp == 100, "magma does not damage before eruption")
	var vein: MeshInstance3D = fissure.warning_vein
	var glow := vein.material_override as ShaderMaterial
	_check(vein.visible and glow.get_shader_parameter(&"buildup") > 0.90 and not arena._regional_weather.contains_live(Storm.MAGMA, clear), "magma seam brightens but is not yet a live hazard")
	arena._time = 122.0
	arena._regional_weather.advance(arena)
	_check(not vein.visible and arena._regional_weather.contains_live(Storm.MAGMA, clear), "eruption ends the warning glow without moving the live magma band")
	arena._time = 123.0
	arena._regional_weather.advance(arena)
	_check(arena._player.hp == 89, "magma fissure ticks even away from the lava river")
	arena.queue_free()
	await process_frame


func _test_frost() -> void:
	var arena := await _fixture(Biomes.FROST)
	await _capture()
	arena._player.position = Biomes.THIN_ICE[0]
	arena._terrain.resolve_ice_footing(arena, 0.4)
	_check(arena._terrain.movement(Biomes.THIN_ICE[0]) == 1.0, "thin ice supports a brief crossing")
	arena._terrain.resolve_ice_footing(arena, 0.26)
	_check(arena._player.hp == 88 and arena._terrain.movement(Biomes.THIN_ICE[0]) == 0.6, "ice breaks, player falls and then wades")
	_check(arena._terrain.water_regions().size() == 1, "only broken ice becomes water")
	arena._time = 1.0
	arena._player.position = arena.CAMPFIRE_AT
	arena._terrain.refresh_warmth(arena)
	_check(arena._terrain.warm(5.99) and not arena._terrain.warm(6.0), "campfire warmth lasts five seconds")
	arena._time = 177
	arena._tick_storm(0.0)
	_check(arena._regional_weather.active_kind() == Storm.BLIZZARD and not arena._regional_weather.blizzard_live(arena._time), "frost starts with a real blizzard warning")
	arena._time = 180.0
	arena._tick_storm(0.0)
	arena._update_hud()
	_check(arena._regional_weather.blizzard_live(arena._time) and arena._hud._field_mask.visible, "blizzard starts narrowing visibility at 3:00")
	arena._time = 191.0
	arena._tick_storm(0.0)
	_check(arena._player.hp == 83, "blizzard drains health after its ten-second grace period")
	arena.queue_free()
	await process_frame


func _test_king() -> void:
	var arena := await _fixture(Biomes.KING)
	await _capture()
	_check(arena._boss_treasures.size() == 1, "true throne chest present")
	arena._player.position = Biomes.THRONE_LOOT
	arena._tick_treasures()
	_check(arena._boss_treasures.is_empty() and arena._build.passives.size() == 1, "throne chest has a real reward")
	var shoreline := Vector3(10.65, 0, 0)
	_check(arena._terrain.movement(shoreline) == 1.0, "shoreline initially dry")
	var troll: Actor = arena._spawn(&"troll", shoreline)
	arena._time = 90.0
	arena._terrain.step(arena)
	arena._terrain.apply_enemy_damage(arena)
	_check(arena._world.flooded_bank.visible and arena._terrain.movement(shoreline) == 0.6 and troll.hp == 292, "tide shows additional water, slows and hurts land monsters")
	arena._time = 120.0
	arena._terrain.step(arena)
	_check(not arena._world.flooded_bank.visible and arena._terrain.movement(shoreline) == 1.0, "flooded bank recedes")
	arena._player.position = Vector3.ZERO
	arena._regional_weather.start(arena, Storm.QUAKE, Vector3.ZERO)
	var bat: Actor = arena._spawn(&"bat", Vector3.ZERO)
	var skeleton: Actor = arena._spawn(&"skeleton", Vector3.ZERO)
	arena._time = 121.99
	arena._regional_weather.advance(arena)
	_check(arena._shake_until > arena._time and skeleton.hp == 20 and arena._player.lift_time == 0.0, "quake warning shakes before any hit or launch")
	_check(Soundscape.CUES[&"quake_warning"].get_length() > 1.80, "quake has a dedicated early crack cue")
	arena._time = 122.0
	arena._regional_weather.advance(arena)
	_check(arena._player.lift_time == 1.0 and bat.hp == 15 and skeleton.hp == 0, "quake erupts independently of walls, launches player and spares fliers")
	arena._time = 480
	arena._tick_boss(0.0)
	_check(arena._boss.encounter_id == &"earth_colossus", "the ruins spawn their own boss")
	arena.queue_free()
	await process_frame


func _fixture(id: StringName) -> Node:
	var arena := ARENA.instantiate()
	arena.profile_path = "user://test-run-%d.cfg" % OS.get_process_id()
	arena.biome = id
	root.add_child(arena)
	arena.set_physics_process(false)
	await physics_frame
	await physics_frame
	for enemy: Actor in arena._enemies:
		enemy.queue_free()
	arena._enemies.clear()
	arena._rng.seed = 97
	arena._update_hud()
	_check(arena._hud._map_label.text.begins_with(Biomes.DATA[id]["name"]), "HUD shows correct map")
	return arena


func _capture() -> void:
	if _capture_path.is_empty():
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	frame.resize(480, 270, Image.INTERPOLATE_NEAREST)
	captures.append(frame)
	await physics_frame


func _capture_recovery(index: int) -> void:
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or args.size() <= index:
		return
	await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(args[index]) == OK, "recovery landmark preview saved")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
