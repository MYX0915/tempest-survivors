extends SceneTree

const SCENE := preload("res://game/arena.tscn")
const PixelUi = preload("res://game/pixel_ui.gd")
const RING := preload("res://assets/hud/danger-ring.png")
const DangerRing = preload("res://game/hazards/danger_ring.gd")
const Build = preload("res://game/run_build.gd")
const Economy = preload("res://game/run_economy.gd")
const CriticalNumbers = preload("res://game/critical_numbers.gd")
const Actor = preload("res://game/actor.gd")
const PlayerSilhouette = preload("res://game/player_silhouette.gd")
const PixelFx = preload("res://game/fx.gd")

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var arena := SCENE.instantiate()
	arena.profile_path = "user://test-run-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	current_scene = arena
	arena.set_physics_process(false)
	await physics_frame
	_check(root.get_visible_rect().size == Vector2(480, 270), "UI layout retains a 480 x 270 logical canvas")
	_check(arena._world_view.size == Vector2i(480, 270) and arena._camera.get_viewport() == arena._world_view, "the 3D world retains its own 480 x 270 buffer")
	_check(root.content_scale_mode == Window.CONTENT_SCALE_MODE_CANVAS_ITEMS and root.disable_3d, "the root draws UI without redrawing the 3D world")
	_check(root.content_scale_stretch == Window.CONTENT_SCALE_STRETCH_INTEGER, "viewport uses integer scaling")
	_check(root.canvas_item_default_texture_filter == Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST, "global canvas textures use nearest")
	_check(root.msaa_2d == Viewport.MSAA_DISABLED and root.msaa_3d == Viewport.MSAA_DISABLED, "2D and 3D MSAA are disabled")
	_test_camera(arena)
	_test_fx_orientation(arena)
	_test_assets(arena)
	_test_critical_feedback(arena)
	await _test_hit_flash(arena)
	var args := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless":
		var source_dir := ProjectSettings.globalize_path("res://game")
		var explicit_source := false
		for arg in args:
			if arg.begins_with("--ui-source="):
				source_dir = arg.trim_prefix("--ui-source=")
				explicit_source = true
		# Exported PCKs omit source text; pass the matching source tree to audit them.
		if explicit_source or FileAccess.file_exists(source_dir.path_join("hud.gd")):
			_check_authored_glyphs(source_dir)
		await _verify_layout_without_rendering(arena)
		await _verify_result_panel(arena)
		await _verify_settlement_feedback()
	elif not args.is_empty():
		await _verify_window_and_capture(arena, args[0])
	for failure in _failures:
		printerr("FAIL: ", failure)
	if _failures.is_empty():
		print("PASS: separate pixel world and native UI, centered integer resizing, pixel snap, orthographic FX orientation, player outline, CJK text and hit feedback.")
	root.get_node("DesktopShutdown").request_close(0 if _failures.is_empty() else 1)


func _test_camera(arena: Node) -> void:
	arena._player.position = Vector3(0.1274, 0, 0.4817)
	var original: Vector3 = arena._player.position
	arena._update_camera(1.0)
	var camera: Camera3D = arena._camera
	var units: float = arena._camera.world_units_per_pixel()
	var view := camera.global_basis.transposed() * camera.global_position / units
	_check(is_equal_approx(view.x, roundf(view.x)) and is_equal_approx(view.y, roundf(view.y)), "camera position lands on the projected pixel grid")
	var sprite: Sprite3D = arena._player.sprite
	var anchor := camera.unproject_position(sprite.global_position)
	var silhouette: Sprite2D = arena._hud.player_silhouette
	_check(silhouette.position == anchor.round(), "player sprite visual anchor is aligned")
	_check(not sprite.visible and silhouette.texture == sprite.texture, "only the projected player sprite is drawn")
	_check(is_equal_approx(silhouette.scale.x, sprite.pixel_size / units), "projected player preserves its apparent size")
	_check(arena._player.position == original, "render snapping leaves collision coordinates unmodified")
	var origin_x := camera.position.x
	var previous_x := origin_x
	for i in range(60):
		arena._player.position.x += units * 0.11
		arena._update_camera(0.14)
		var current_x := camera.position.x
		_check(current_x + 0.00001 >= previous_x, "slow camera motion does not backtrack across pixel boundaries")
		previous_x = current_x
	_check(previous_x - origin_x >= units * 5.0, "fractional camera input accumulates without sticking")


func _test_fx_orientation(arena: Node) -> void:
	var effect := PixelFx.new()
	arena.add_child(effect)
	var camera: Camera3D = arena._camera
	var player: Node3D = arena._player
	var original := player.position
	var camera_size := camera.size
	for anchor: Vector3 in [Vector3.ZERO, Vector3(192, 0, -160), Vector3(-256, 0, 224)]:
		player.position = anchor
		arena._update_camera(1.0)
		for zoom in [17.5, 21.0]:
			camera.size = zoom
			for offset: Vector3 in [Vector3.ZERO, Vector3(2.2, 0.55, -1.6)]:
				effect.global_position = anchor + offset
				for direction: Vector3 in [Vector3.RIGHT, Vector3.BACK, Vector3(-0.7, 0, 0.4), Vector3(0.2, 0.45, -1.0)]:
					var projected := camera.unproject_position(effect.global_position + direction) - camera.unproject_position(effect.global_position)
					var reference := camera.global_basis * Basis(Vector3.BACK, -projected.angle())
					effect.face_camera(camera, direction)
					_check(effect.global_basis.x.dot(reference.x) > 0.999999 and effect.global_basis.y.dot(reference.y) > 0.999999, "orthographic effect direction matches camera projection at %s" % anchor)
	player.position = original
	arena._update_camera(1.0)
	camera.size = camera_size
	var perspective := Camera3D.new()
	arena._world_view.add_child(perspective)
	perspective.global_transform = camera.global_transform
	effect.global_position = Vector3(2.2, 0.55, -1.6)
	var direction := Vector3(-0.3, 0.5, 0.7)
	var projected := perspective.unproject_position(effect.global_position + direction) - perspective.unproject_position(effect.global_position)
	var reference := perspective.global_basis * Basis(Vector3.BACK, -projected.angle())
	effect.face_camera(perspective, direction)
	_check(effect.global_basis.is_equal_approx(reference), "perspective retains two-point projection")
	perspective.free()
	effect.free()


func _test_assets(arena: Node) -> void:
	var ring := DangerRing.new()
	ring.configure(4.25, Color.WHITE)
	var material := ring.material_override as StandardMaterial3D
	_check(material.albedo_texture == RING and material.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST, "3D danger ring uses the pixel bitmap and nearest filtering")
	_check(material.no_depth_test, "danger warning remains visible through terrain")
	ring.free()
	_check(arena._hud.player_silhouette.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "projected player uses nearest filtering")
	var order: int = arena._hud.player_silhouette.get_index()
	_check(order > arena._hud._rain.get_index() and order > arena._hud._snow.get_index() and order > arena._hud._field_mask.get_index(), "weather is drawn beneath the player")
	_check(arena._hud._ice_warning.get_index() < order and order < arena._upgrade_menu.get_index(), "the player stays above the ice warning and below upgrade UI")
	var image := RING.get_image()
	_check(image.get_size() == Vector2i(32, 32) and not image.has_mipmaps(), "ring is a 32 x 32 unmipped bitmap")
	var ink := 0
	var mixed := 0
	for y in range(32):
		for x in range(32):
			var alpha := image.get_pixel(x, y).a
			ink += int(alpha == 1)
			mixed += int(alpha != 0 and alpha != 1)
	_check(ink > 0 and mixed == 0 and image.get_pixel(16, 16).a == 0, "ring has an empty center and a hard alpha edge")
	_check(PixelUi.FONT.antialiasing == TextServer.FONT_ANTIALIASING_GRAY, "UI uses grayscale font antialiasing")
	var sample := "天灾幸存者酸雨雷暴枯萎林地茉德选择升级石像鬼领主奥术飞弹诅咒法球"
	_check(_covers(PixelUi.FONT, sample), "Chinese UI glyph coverage")
	_check(arena._hud.status.get_theme_font("font") == PixelUi.FONT and arena._hud.status.get_theme_font_size("font_size") >= 10, "HUD uses the bundled non-pixel font at a readable size")


func _covers(font: FontFile, sample: String) -> bool:
	for index in range(sample.length()):
		if not font.has_char(sample.unicode_at(index)):
			return false
	return true


func _check_authored_glyphs(directory: String) -> void:
	if not directory.is_absolute_path() or not FileAccess.file_exists(directory.path_join("hud.gd")):
		_check(false, "glyph audit requires the matching game source directory")
		return
	var files: Array[String] = []
	_collect_ui_sources(directory, files)
	var points := {}
	for path in files:
		var source := FileAccess.get_file_as_string(path)
		for i in range(source.length()):
			var codepoint := source.unicode_at(i)
			if codepoint > 127:
				points[codepoint] = true
	_check(not points.is_empty(), "glyph audit scans authored non-ASCII text")
	var missing := PackedStringArray()
	for codepoint: int in points:
		if not PixelUi.FONT.has_char(codepoint):
			missing.append("U+%04X" % codepoint)
	missing.sort()
	_check(missing.is_empty(), "bundled UI font lacks glyphs: " + ", ".join(missing))
	print("UI_GLYPHS files=%d codepoints=%d covered=%d" % [files.size(), points.size(), points.size() - missing.size()])


func _collect_ui_sources(directory: String, files: Array[String]) -> void:
	for path in DirAccess.get_files_at(directory):
		if path.get_extension() in ["gd", "tscn"]:
			files.append(directory.path_join(path))
	for child in DirAccess.get_directories_at(directory):
		_collect_ui_sources(directory.path_join(child), files)


func _test_critical_feedback(arena: Node) -> void:
	var display: Node2D = arena._hud.critical_numbers
	var target: Node3D = arena._spawn(&"troll", Vector3(1.25, 0, 0.75))
	var impact: Vector3 = target.sprite.global_position + Vector3.UP * 0.55
	arena._deal_spell_damage(target, 1, Build.ARCANE)
	_check(display._hits.is_empty(), "ordinary damage does not create a critical number")
	arena._build.passives[Build.MASK] = 6
	var seed := 0
	arena._rng.seed = seed
	while arena._rng.randf() >= 0.30:
		seed += 1
		arena._rng.seed = seed
	arena._rng.seed = seed
	arena._deal_spell_damage(target, 0, Build.ARCANE)
	_check(display._hits.is_empty(), "zero damage produces no critical number")
	target.hp = 10
	arena._rng.seed = seed
	arena._deal_spell_damage(target, 30, Build.ARCANE)
	_check(display._hits.size() == 1 and target.hp == 0, "lethal critical hit creates exactly one number")
	if not display._hits.is_empty():
		var hit: CriticalNumbers.Hit = display._hits[0]
		_check(hit.amount == "10" and hit.at == impact, "critical shows actual HP lost at the pre-recycle position")
		_check(target.sprite.global_position + Vector3.UP * 0.55 != impact, "pooled enemy has left the impact position")
	for value in range(CriticalNumbers.CAPACITY):
		display.show_hit(arena._camera, impact, 100 + value)
	_check(display._hits.size() == CriticalNumbers.CAPACITY and display._hits[0].amount == "100", "overflow replaces the oldest number")
	display.advance(CriticalNumbers.LIFETIME + 0.01)
	_check(display._hits.is_empty(), "expired numbers are cleared")
	arena._build.passives.erase(Build.MASK)


func _test_hit_flash(arena: Node) -> void:
	var enemy: Actor = arena._spawn(&"troll", Vector3(3.75, 0, 1.75))
	arena._damage_enemy(enemy, 7)
	arena._sync_crowd_visuals()
	_check(enemy.sprite.material_override != null, "surviving ordinary enemy flashes on damage")
	arena._defeat(enemy)
	await process_frame
	var reused: Actor = arena._spawn(&"troll", Vector3(3.75, 0, 1.75))
	_check(enemy == reused and reused.hit_flash_until == 0.0 and reused.sprite.material_override == null, "pooled enemy does not inherit hit flash")
	arena._defeat(reused)
	arena._spawn_boss(Vector3(7, 0, 2.5))
	var boss: Actor = arena._boss
	arena._damage_enemy(boss, 7)
	arena._sync_crowd_visuals()
	_check(boss.sprite.material_override != null, "boss outside the crowd array flashes on damage")
	arena._time += Actor.HIT_FLASH_DURATION
	arena._sync_crowd_visuals()
	_check(boss.sprite.material_override == null, "hit flash expires without moving the boss")
	arena._active_bosses.erase(boss)
	arena._boss = null
	arena._boss_started = false
	boss.free()
	arena._time = 0.0


func _verify_window_and_capture(arena: Node, path: String) -> void:
	await _verify_window(Vector2i(1210, 750), 2, Vector2(125, 105))
	await _verify_letterbox_input()
	arena._player.position = Vector3(3.8, 0, 4.18)
	arena._spawn_boss(Vector3(6.3, 0, 3.4))
	arena._boss.hp = 1000
	arena._boss._enter_phase_two()
	arena._boss_intro = 0
	arena._time = 480.0
	var acid: Node3D = arena._add_acid(arena._player.position, true)
	acid.advance(acid.started_at + acid._age + 2.24)
	arena._update_camera(1.0)
	var impact: Vector3 = arena._boss.sprite.global_position + Vector3.UP * 0.55
	arena._hud.critical_numbers.show_hit(arena._camera, impact, 48)
	arena._damage_enemy(arena._boss, 48)
	arena._sync_crowd_visuals()
	arena._terrain._spawn_shelter(arena)
	arena._terrain._shelter.global_position = arena._player.global_position + Vector3(-5, 0, 3)
	arena._update_hud()
	await _verify_window(Vector2i(1920, 1080), 4, Vector2.ZERO)
	await _verify_player_outline(arena)
	await _verify_world_pixels(arena)
	await _verify_text_pixels()
	_check(arena._hud._shelter_panel.is_visible_in_tree() and arena._hud._shelter_detail.text == "西南 6 米", "campfire navigation remains visible during combat")
	_check(arena._hud._shelter_panel.get_global_rect().encloses(arena._hud._shelter_detail.get_global_rect()), "campfire text fits its background")
	var frame := root.get_texture().get_image()
	var anchor: Vector2i = Vector2i(arena._camera.unproject_position(impact).round())
	var gold_pixels := 0
	for y in range((anchor.y - 14) * 4, anchor.y * 4):
		for x in range((anchor.x - 10) * 4, (anchor.x + 11) * 4):
			var tint := frame.get_pixel(x, y)
			if absf(tint.r - CriticalNumbers.GOLD.r) < 0.02 and absf(tint.g - CriticalNumbers.GOLD.g) < 0.02 and absf(tint.b - CriticalNumbers.GOLD.b) < 0.02:
				gold_pixels += 1
	_check(gold_pixels > 0, "critical number draws gold pixels in the rendered viewport")
	_check(frame.save_png(path) == OK, "native 1080p preview is saved")


func _verify_player_outline(arena: Node) -> void:
	var view: Sprite2D = arena._hud.player_silhouette
	var shader := view.material as ShaderMaterial
	var center := Vector2i(view.position)
	view.hide()
	var background := await _logical_frame()
	view.show()
	shader.set_shader_parameter(&"outline", Color.TRANSPARENT)
	var body := await _logical_frame()
	shader.set_shader_parameter(&"outline", PlayerSilhouette.OUTLINE)
	var outlined := await _logical_frame()
	var changed := 0
	var valid := true
	var neighbors := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
	for y in range(center.y - 20, center.y + 20):
		for x in range(center.x - 20, center.x + 20):
			var pixel := Vector2i(x, y)
			if body.get_pixelv(pixel) == outlined.get_pixelv(pixel):
				continue
			changed += 1
			var edge := false
			for step: Vector2i in neighbors:
				edge = edge or body.get_pixelv(pixel + step) != background.get_pixelv(pixel + step)
			valid = valid and edge and body.get_pixelv(pixel) == background.get_pixelv(pixel)
	_check(valid and changed >= 30, "player outline is a one-internal-pixel outer edge, not a thick halo")


func _verify_world_pixels(arena: Node) -> void:
	arena._hud.hide()
	await process_frame
	await RenderingServer.frame_post_draw
	var source: Image = arena._world_view.get_texture().get_image()
	var frame := root.get_texture().get_image()
	var valid := true
	var colors := {}
	for y in range(67, 204, 13):
		for x in range(53, 441, 17):
			var pixel := Vector2i(x, y) * 4
			var color := frame.get_pixelv(pixel)
			colors[color] = true
			valid = valid and color.is_equal_approx(source.get_pixel(x, y))
			valid = valid and color == frame.get_pixelv(pixel + Vector2i(3, 3))
	_check(valid and colors.size() > 8, "world colors reach the window undistorted as exact integer texel blocks")
	arena._hud.show()


func _verify_text_pixels() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 30
	root.add_child(layer)
	var backdrop := ColorRect.new()
	backdrop.color = Color.BLACK
	backdrop.size = Vector2(180, 32)
	layer.add_child(backdrop)
	var text := Label.new()
	text.text = "防灾预警 · 火山"
	PixelUi.style(text, 16)
	backdrop.add_child(text)
	await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var subpixels := 0
	for y in range(0, 32 * 4, 4):
		for x in range(0, 180 * 4, 4):
			if frame.get_pixel(x, y) != frame.get_pixel(x + 3, y + 3):
				subpixels += 1
	_check(subpixels > 40, "Chinese glyph edges vary within world pixel blocks instead of being enlarged with the world")
	layer.free()
	await process_frame
	await RenderingServer.frame_post_draw


func _verify_letterbox_input() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 30
	root.add_child(layer)
	var button := Button.new()
	button.position = Vector2(100, 100)
	button.size = Vector2(70, 24)
	button.text = "测试"
	button.toggle_mode = true
	layer.add_child(button)
	await process_frame
	var point := root.get_final_transform() * button.get_rect().get_center()
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = point
		root.push_input(event)
	_check(button.button_pressed, "mouse input maps from the window through the integer letterbox to the UI")
	layer.free()


func _logical_frame() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	frame.resize(480, 270, Image.INTERPOLATE_NEAREST)
	return frame


func _verify_layout_without_rendering(arena: Node) -> void:
	var original := root.size
	for sample in [
		[Vector2i(960, 540), 2, Vector2.ZERO],
		[Vector2i(1600, 900), 3, Vector2(80, 45)],
		[Vector2i(1601, 901), 3, Vector2(81, 46)],
		[Vector2i(1280, 1024), 2, Vector2(160, 242)],
		[Vector2i(1920, 1080), 4, Vector2.ZERO],
	]:
		root.size = sample[0]
		await process_frame
		_check_window_transform(sample[0], sample[1], sample[2])
		_check(arena._world_view.size == Vector2i(480, 270) and root.get_visible_rect().size == Vector2(480, 270),
			"%s retains the fixed world buffer and UI layout" % sample[0])
	root.size = original
	await process_frame


func _verify_result_panel(arena: Node) -> void:
	var previous := root.size
	root.size = Vector2i(480, 270)
	await process_frame
	var hud: CanvasLayer = arena._hud
	var victory := Economy.stardust_reward(1800.0, 5000, 4, 150, true, true, 10)
	hud.show_run_result(true, true, 1800, 5000, 4, victory, 10, true, true, "", "", "", true, 3900)
	hud.show_result_backup_warning()
	await _check_result_panel_layout(hud, "Abyss victory with full rewards and backup warning")
	_check(hud._result_award.text.contains("深渊赏金 +3900 金币"), "the saved, boosted Abyss bounty fits in the reward area")

	var loss := Economy.stardust_reward(1790.0, 4170, 4, 150, false, true, 9)
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_A
	pad.pressed = true
	hud._input(pad)
	hud.show_run_result(false, true, 1790, 4170, 4, loss, 9, true, true, "", "龙卷甩飞碰撞")
	hud.show_result_backup_warning()
	await _check_result_panel_layout(hud, "Abyss loss with cause, retained rewards and backup warning")
	_check(hud._result_controls.text.contains("View"), "the whole controller hint fits after the panel expands")
	var tall_height: float = hud._result.size.y

	root.size = Vector2i(1601, 901)
	hud.show_run_result(false, true, 1790, 4170, 4, loss, 9, true, false)
	await _check_result_panel_layout(hud, "save failure after a taller result on an odd-sized window")
	_check(hud._result.size.y < tall_height and not hud._result_award.text.contains("获得"), "replacing rewards with a save error shrinks the panel")
	hud._result.hide()
	root.size = previous


func _verify_settlement_feedback() -> void:
	var directory := DirAccess.create_temp("tempest-settlement-hud")
	for abyss in [false, true]:
		var arena := SCENE.instantiate()
		arena.abyss = abyss
		arena.profile_path = directory.get_current_dir().path_join("outcome-%s.cfg" % abyss)
		root.add_child(arena)
		arena.set_physics_process(false)
		await physics_frame
		arena._time = 1799.99 if abyss else 1203.0
		var foe: Actor = arena._spawn(&"troll", Vector3.RIGHT * 2.0)
		var hp_before := foe.hp
		arena._damage_enemy(foe, 14)
		var surviving_hp := foe.hp
		arena._sync_crowd_visuals()
		var hud: CanvasLayer = arena._hud
		hud.critical_numbers.show_hit(arena._camera, foe.sprite.global_position, 14)
		hud.show_evolution("奥术风暴", arena._time)
		arena._update_hud()
		_check(hud._evolution_burst.visible and hud.evolution.visible and hud.critical_numbers._hits.size() == 1
			and foe.sprite.material_override != null, "settlement fixture really has three active forms of battle feedback")
		arena._confirm_final_clear(false)
		if abyss:
			_check(not arena._run_finished and hud._evolution_burst.visible and hud.critical_numbers._hits.size() == 1,
				"beating the final boss does not clear feedback while Abyss continues")
			arena._time = 1800.0
			arena._finish_run(false)
		_check(arena._run_finished and hud._result.visible and hud._result_title.text.contains("通关"),
			"the actual victory path shows the result while the player is alive")
		_check(not hud._evolution_burst.visible and not hud.evolution.visible and hud.critical_numbers._hits.is_empty(),
			"settlement clears the visual overlays even if battle time never moves again")
		_check(foe.hit_flash_until <= arena._time and foe.sprite.material_override == null
			and surviving_hp == hp_before - 14 and foe.hp == surviving_hp,
			"settlement removes the white hit flash without undoing damage")
		arena._update_hud()
		_check(not hud._evolution_burst.visible and hud.critical_numbers._hits.is_empty(),
			"refreshing the result never restores frozen battle feedback")
		paused = false
		arena.queue_free()
		await process_frame


func _check_result_panel_layout(hud: CanvasLayer, context: String) -> void:
	await process_frame
	await process_frame
	var viewport := root.get_visible_rect()
	var panel: Rect2 = hud._result.get_global_rect()
	_check(viewport.encloses(panel) and viewport.get_center().distance_to(panel.get_center()) <= 1.0,
		"result panel stays centered and inside the viewport: " + context)
	for label: Label in [hud._result_title, hud._result_stats, hud._result_award, hud._result_controls]:
		var text := label.get_global_rect()
		var minimum := label.get_minimum_size()
		_check(panel.encloses(text) and viewport.encloses(text) and text.size.x >= minimum.x and text.size.y >= minimum.y,
			"result text remains fully visible: " + context)


func _verify_window(window_size: Vector2i, scale: int, inset: Vector2) -> void:
	root.size = window_size
	await process_frame
	await RenderingServer.frame_post_draw
	var raster := root.get_texture().get_image().get_size()
	_check(raster == Vector2i(480, 270) * scale, "%s draws UI at the full output resolution, got %s" % [window_size, raster])
	_check_window_transform(window_size, scale, inset)


func _check_window_transform(window_size: Vector2i, scale: int, inset: Vector2) -> void:
	var transform := root.get_final_transform()
	_check(root.size == window_size, "window accepted target size %s" % window_size)
	_check(transform.x == Vector2(scale, 0) and transform.y == Vector2(0, scale), "%s displays at exactly %dx" % [window_size, scale])
	_check(transform.origin == inset, "%s centers the viewport at %s" % [window_size, inset])


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
