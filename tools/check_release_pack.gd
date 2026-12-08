extends SceneTree

const FONT_PATH := "res://assets/fonts/NotoSansCJKsc-Regular.otf"
const REQUIRED_FX := [
	"acid-rain", "arcane-orb", "blizzard", "campfire", "earth-spike", "fire-tornado",
	"fireball", "flame-pillar", "geyser", "hit-spark", "holy-pillar", "ice-lance",
	"ice-shatter", "lightning-strike", "meteor", "poison-cloud", "quake", "smoke-bomb",
	"tornado", "void-orb", "water-orb", "wave-crash",
]

var _errors: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	print("QA version=%s platform=%s display=%s" % [
		ProjectSettings.get_setting("application/config/version"), OS.get_name(), DisplayServer.get_name(),
	])
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--expected-version="):
			_check(ProjectSettings.get_setting("application/config/version") == arg.trim_prefix("--expected-version="), "pack has the expected game version")
	_check(not ResourceLoader.exists("res://tests/arena_smoke.gd"), "test scripts must not ship")
	_check_fx()
	if not _errors.is_empty():
		_finish()
		return
	var lobby_scene := load("res://game/expedition_menu.tscn") as PackedScene
	if lobby_scene == null:
		_check(false, "packed lobby scene missing")
		_finish()
		return
	var lobby := lobby_scene.instantiate()
	lobby.profile_path = "user://desktop-pack-check-%d.cfg" % OS.get_process_id()
	_clear_test_profile(lobby.profile_path)
	root.add_child(lobby)
	current_scene = lobby
	_check(lobby._buttons.size() == 4, "four maps appear in the packed lobby")
	_check_backup_recovery(lobby)
	lobby._open_meta()
	lobby._meta_menu.handle_key(KEY_Q)
	_check(lobby._meta_menu._status.text.contains("0/7") and lobby._meta_menu._rows[5].text.contains("未知首领"), "packed lobby opens the boss codex on a fresh profile")
	lobby._meta_menu.handle_key(KEY_ESCAPE)
	lobby._buttons[0].pressed.emit()
	await scene_changed
	var arena := current_scene
	_check(arena.scene_file_path == "res://game/arena.tscn" and arena._player.hp == 100, "selecting the first map starts a fresh expedition")
	var chronicle: bool = arena.chronicle_requested
	var expected_world := Vector2i(960, 540) if chronicle else Vector2i(480, 270)
	_check(root.content_scale_mode == Window.CONTENT_SCALE_MODE_CANVAS_ITEMS and arena._world_view.size == expected_world and arena._camera.get_viewport() == arena._world_view, "pack uses the selected world buffer and a separate native UI canvas")
	var before: Vector3 = arena._player.position
	for _step in range(24):
		await physics_frame
		Input.action_press(&"move_east")
	Input.action_release(&"move_east")
	_check(arena._player.position.x > before.x + 0.8, "movement input reaches the packaged arena")
	_check(arena._arcane_data["frames"] > 0 and arena._hud.status.get_theme_font("font") != null, "arena loaded PixelFX and the HUD font")
	var font := arena._hud.status.get_theme_font("font") as FontFile
	_check(font != null and font.resource_path == FONT_PATH and font.antialiasing == TextServer.FONT_ANTIALIASING_GRAY and font.has_char("灾".unicode_at(0)), "pack renders Chinese HUD text with the bundled smooth font")
	_check(ProjectSettings.get_setting("gui/theme/custom_font") == FONT_PATH, "pack defaults menus to the same smooth font as the HUD")
	for size in [8, 12]:
		var pixel_font := "res://assets/fonts/fusion-pixel-%dpx-zh_hans.otf" % size
		_check(not ResourceLoader.exists(pixel_font), "unused pixel font does not ship: " + pixel_font)
	_check(load("res://assets/audio/woods.wav") is AudioStreamWAV, "packed game contains its map soundtrack")
	var wind := load("res://assets/audio/storm_outlook.wav") as AudioStreamWAV
	_check(wind != null and wind.get_length() >= 4.0, "packed game contains the first storm's wind ambience")
	var countdown := load("res://assets/audio/meteor_countdown.wav") as AudioStreamWAV
	_check(countdown != null and countdown.get_length() > 0.20, "packed game contains the meteor countdown cue")
	for name in ["thunder_warning", "blizzard_warning", "flood_warning", "acid_warning", "quake_warning"]:
		var forecast := load("res://assets/audio/%s.wav" % name) as AudioStreamWAV
		_check(forecast != null and forecast.get_length() > 1.50, "packed forecast audio: " + name)
	var silhouette: Sprite2D = arena._hud.player_silhouette
	if chronicle:
		_check(not silhouette.visible and arena._art_preview._maud.visible and arena._art_preview._maud.texture != null,
			"pack uses the animated chronicle artwork instead of the legacy silhouette")
	else:
		_check(silhouette.material is ShaderMaterial and silhouette.texture == arena._player.sprite.texture and not arena._player.sprite.visible,
			"classic art still renders the player through its silhouette shader")
	arena.set_physics_process(false)
	var xp: int = arena._build.total_xp
	var particles: int = arena._particles.active
	arena._drop_xp(arena._player.position, 1)
	arena._tick_orbs(0.0)
	_check(arena._build.total_xp == xp + 1 and arena._particles.active > particles, "packed XP collection emits a sparkle")
	arena._build.weapons[&"arcane"] = 8
	arena._build.passives[&"tome"] = 5
	_check(arena._apply_shop_rank(&"tome", false), "packed matching passive reaches its evolution rank")
	arena._update_hud()
	_check(arena._hud._evolution_burst.visible and arena._hud._evolution_burst.material is ShaderMaterial, "packed weapon evolution activates the glow shader")
	var target: Node = arena._spawn(&"troll", arena._player.position + Vector3.RIGHT * 2.0)
	arena._damage_enemy(target, 1)
	arena._sync_crowd_visuals()
	if chronicle:
		var band_count: int = arena._crowd_visuals._bands.size()
		_check(band_count > 0 and arena._time < target.hit_flash_until, "packed enemy enters the painted hit-flash batch after damage")
	else:
		_check(target.sprite.material_override is ShaderMaterial, "packed enemy uses the hit-flash shader after damage")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--render-evidence="):
			await _capture_render_evidence(arena, arg.trim_prefix("--render-evidence="))
	if "--verify-audio-mix" in OS.get_cmdline_user_args():
		await _verify_audio_mix(arena)
	_finish()


func _check_backup_recovery(lobby: Node) -> void:
	var path: String = lobby.profile_path
	_check(lobby._profile.credit_stardust(42) == OK and FileAccess.file_exists(path + ".bak"), "pack writes a backup for a fresh test profile")
	var saved := FileAccess.get_file_as_string(path)
	var file := FileAccess.open(path, FileAccess.WRITE)
	_check(file != null, "pack check can modify the isolated save")
	if file != null:
		_check(file.store_string(saved.replace("stardust=42", "stardust=1")), "pack check writes a parseable but damaged save")
		file.close()
		lobby._profile.load_from(path)
		_check(lobby._profile.recovered_from_backup and lobby._profile.stardust == 42, "pack rejects a parseable save with a checksum mismatch")
	DirAccess.remove_absolute(path)
	lobby._profile.load_from(path)
	_check(lobby._profile.recovered_from_backup and lobby._profile.stardust == 42, "pack restores the saved value when the main file is missing")
	_clear_test_profile(path)
	lobby._profile.load_from(path)


func _clear_test_profile(path: String) -> void:
	for suffix in ["", ".bak", ".damaged", ".tmp", ".bak.tmp"]:
		DirAccess.remove_absolute(path + suffix)


func _capture_render_evidence(arena: Node, output: String) -> void:
	if DisplayServer.get_name() == "headless" or not output.is_absolute_path():
		_check(false, "render evidence requires a graphical executable and an absolute PNG path")
		return
	arena._update_camera(1.0)
	arena._update_hud()
	await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	if not _check_render_size(arena, frame):
		return
	_check(frame.save_png(output) == OK, "saving the rendered game frame failed")
	arena._hud.hide()
	await process_frame
	await RenderingServer.frame_post_draw
	if not arena.chronicle_requested:
		_check_world_pixels(arena)
	arena._hud.show()


func _check_render_size(arena: Node, frame: Image) -> bool:
	var size := frame.get_size()
	var world: Vector2i = arena._world_view.size
	var scale := root.get_final_transform().get_scale()
	var valid := size == root.size and size == Vector2i(Vector2(root.content_scale_size) * scale) and scale.x == scale.y and scale.x == floorf(scale.x) and scale.x >= 1.0
	_check(valid, "the frame must fill the requested window at an integer multiple of the world buffer")
	if valid:
		print("RENDER window=%dx%d output=%dx%d world=%dx%d scale=%d%s" % [
			root.size.x, root.size.y, size.x, size.y, world.x, world.y, int(scale.x),
			" art=chronicle" if arena.chronicle_requested else "",
		])
	return valid


func _check_world_pixels(arena: Node) -> void:
	var source: Image = arena._world_view.get_texture().get_image()
	var frame := root.get_texture().get_image()
	var scale := int(root.get_final_transform().get_scale().x)
	var last := Vector2i.ONE * (scale - 1)
	var colors := {}
	var valid := true
	for y in range(67, 204, 13):
		for x in range(53, 441, 17):
			var corner := Vector2i(x, y) * scale
			var color := frame.get_pixelv(corner)
			colors[color] = true
			valid = valid and color.is_equal_approx(source.get_pixel(x, y)) and color == frame.get_pixelv(corner + last)
	_check(valid and colors.size() > 8, "world pixels in the rendered frame do not match their nearest-neighbor blocks")


func _verify_audio_mix(arena: Node) -> void:
	if DisplayServer.get_name() == "headless":
		_check(false, "audio mix verification requires the graphical executable")
		return
	var layer: Variant = arena._sound._music
	var player: AudioStreamPlayer = layer.players[layer.index]
	var started := player.get_playback_position()
	var advanced := 0.0
	var deadline := Time.get_ticks_msec() + 700
	while Time.get_ticks_msec() < deadline and advanced < 0.08:
		await process_frame
		advanced = player.get_playback_position() - started
	print("AUDIO driver=%s playback_advance=%.5fs since_last_mix=%.5fs" % [
		AudioServer.get_driver_name(), advanced, AudioServer.get_time_since_last_mix(),
	])
	_check(advanced >= 0.08, "the packed map soundtrack did not advance; output is unverified")


func _check_fx() -> void:
	var names := REQUIRED_FX.duplicate()
	for name in DirAccess.get_files_at("res://assets/fx"):
		if name.ends_with(".json") and name.get_basename() not in names:
			names.append(name.get_basename())
	var passed := 0
	for name: String in names:
		var path := "res://assets/fx/" + name
		var json := JSON.new()
		var parsed := json.parse(FileAccess.get_file_as_string(path + ".json")) if FileAccess.file_exists(path + ".json") else ERR_FILE_NOT_FOUND
		var texture_path := path + ".png"
		var texture := load(texture_path) as Texture2D if ResourceLoader.exists(texture_path, "Texture2D") else null
		var problem := _fx_layout_problem(json.data if parsed == OK else null, texture)
		_check(problem.is_empty(), "PixelFX %s.json: %s" % [name, problem])
		passed += int(problem.is_empty())
	if passed == names.size():
		print("QA pixelfx_atlases=%d" % passed)


func _fx_layout_problem(document: Variant, texture: Texture2D) -> String:
	if texture == null or not document is Dictionary:
		return "missing texture or readable frame metadata"
	var header: Variant = document.get("meta")
	var data: Variant = header.get("pixelfx") if header is Dictionary else null
	if not data is Dictionary:
		return "missing PixelFX layout"
	var size: Variant = data.get("frameSize")
	var pivot: Variant = data.get("pivot")
	var columns: Variant = data.get("columns")
	var count: Variant = data.get("frames")
	var fps: Variant = data.get("fps")
	if not size is Array or size.size() != 2 or not _positive_whole(size[0]) or not _positive_whole(size[1]):
		return "invalid frame size"
	if not pivot is Array or pivot.size() != 2 or not _finite_number(pivot[0]) or not _finite_number(pivot[1]):
		return "invalid animation pivot"
	if not _finite_number(fps) or fps <= 0 or not data.get("loop") is bool:
		return "invalid animation playback settings"
	if not _positive_whole(columns) or not _positive_whole(count):
		return "invalid frame grid or count"
	var sheet := texture.get_size()
	# The renderer reads consecutive untrimmed cells in row-major order.
	var fits_columns := float(columns) * float(size[0]) <= sheet.x
	var available_cells := float(columns) * floorf(sheet.y / float(size[1]))
	if not fits_columns or float(count) > available_cells:
		return "frame grid exceeds the atlas dimensions"
	var frames: Variant = document.get("frames")
	if not frames is Array or frames.size() != int(count):
		return "frame records do not match the declared count"
	var cell := Vector2i(int(size[0]), int(size[1]))
	for index in range(frames.size()):
		@warning_ignore("integer_division")
		var origin := Vector2i(index % int(columns), index / int(columns)) * cell
		if _fx_record_matches(frames[index], origin, cell):
			continue
		return "frame %d does not match its untrimmed grid cell" % (index + 1)
	return ""


func _fx_record_matches(record: Variant, origin: Vector2i, size: Vector2i) -> bool:
	if not record is Dictionary or record.get("rotated") != false or record.get("trimmed") != false:
		return false
	var rect: Variant = record.get("frame")
	if not rect is Dictionary:
		return false
	return (rect.get("x") == origin.x and rect.get("y") == origin.y
		and rect.get("w") == size.x and rect.get("h") == size.y)


func _finite_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))


func _positive_whole(value: Variant) -> bool:
	return _finite_number(value) and value > 0 and float(value) == floorf(float(value))


func _check(condition: bool, description: String) -> void:
	if not condition:
		_errors.append(description)


func _finish() -> void:
	var shutdown := root.get_node_or_null("DesktopShutdown")
	if shutdown == null:
		printerr("FAIL: desktop shutdown controller missing")
		quit(1)
		return
	for error in _errors:
		printerr("FAIL: ", error)
	if _errors.is_empty():
		if "--paused-close" in OS.get_cmdline_user_args():
			paused = true
		shutdown.ready_to_quit.connect(_verify_shutdown, CONNECT_ONE_SHOT)
		root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
		root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	else:
		shutdown.request_close(1)


func _verify_shutdown() -> void:
	if current_scene != null:
		printerr("FAIL: closing still retains the active scene")
		return
	print("QA close=%s" % ("paused" if "--paused-close" in OS.get_cmdline_user_args() else "normal"))
	print("PASS: isolated pack lobby, scene change, input, assets, combat effects and staged desktop shutdown.")
