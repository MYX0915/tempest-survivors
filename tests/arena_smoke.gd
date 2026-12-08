extends SceneTree

const SCENE := preload("res://game/arena.tscn")
const LOBBY := preload("res://game/expedition_menu.tscn")
const Meteor = preload("res://game/meteor.gd")
const Storm = preload("res://game/storm.gd")
const Soundscape = preload("res://game/soundscape.gd")
const RunBuild = preload("res://game/run_build.gd")
const Meta = preload("res://game/meta_progression.gd")
const TEST_JOYPAD := 7

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_lobby_stick_navigation()
	var arena := SCENE.instantiate()
	arena.profile_path = "user://test-run-%d.cfg" % OS.get_process_id()
	root.add_child(arena)
	current_scene = arena
	await _ticks(15)
	_check(arena._camera.projection == Camera3D.PROJECTION_ORTHOGONAL, "orthographic camera")
	_check(arena._enemies.size() == 2 and arena._enemies[0].hp == 20, "skeletons start with 20 HP")
	_check(arena._shots.size() == 1 and is_instance_valid(arena._shots[0].target), "automatic homing shot")
	arena.set_physics_process(false)
	_test_gamepad_bindings(arena)
	await _ticks(2)
	arena.set_physics_process(true)
	await _test_controls(arena)
	await _test_combat(arena)
	await _test_disaster(arena)
	await _test_restart(arena)
	await _test_gamepad(current_scene)
	for failure in _failures:
		printerr("FAIL: ", failure)
	if _failures.is_empty():
		print("PASS: movement, combat, disasters, input-aware hints, restart, and keyboard/controller focus from battle to the lobby.")
	root.get_node("DesktopShutdown").request_close(0 if _failures.is_empty() else 1)


func _test_lobby_stick_navigation() -> void:
	var lobby := LOBBY.instantiate()
	lobby.profile_path = "user://test-stick-lobby-%d.cfg" % OS.get_process_id()
	root.add_child(lobby)
	await _ticks(2)
	_lobby_key(KEY_RIGHT)
	_check(root.gui_get_focus_owner() == lobby._buttons[1], "start-up map selection still supports keyboard arrows")
	_lobby_key(KEY_LEFT)
	_pad_axis(JOY_AXIS_LEFT_X, 0.15)
	await process_frame
	_check(root.gui_get_focus_owner() == lobby._buttons[0], "left stick drift cannot move lobby focus")
	await _tap_stick(JOY_AXIS_LEFT_X, 0.9)
	_check(root.gui_get_focus_owner() == lobby._buttons[1], "left stick moves right between map cards in a fresh lobby")
	await _tap_stick(JOY_AXIS_LEFT_Y, 0.9)
	_check(root.gui_get_focus_owner() == lobby._buttons[3], "left stick moves down between map rows")
	await _tap_stick(JOY_AXIS_LEFT_X, -0.9)
	_check(root.gui_get_focus_owner() == lobby._buttons[2], "left stick moves left between map cards")
	await _tap_stick(JOY_AXIS_LEFT_Y, -0.9)
	_check(root.gui_get_focus_owner() == lobby._buttons[0], "left stick moves up between map rows")
	var daily_button := _lobby_button(lobby, "每日挑战")
	daily_button.grab_focus()
	await _tap_pad(JOY_BUTTON_A)
	await process_frame
	await _tap_stick(JOY_AXIS_LEFT_X, -0.9)
	var focused := root.gui_get_focus_owner() as Button
	_check(focused != null and focused.text == "返回" and lobby._daily.is_ancestor_of(focused), "the left stick stays within the daily modal and reaches Back")
	await _tap_pad(JOY_BUTTON_B)
	_check(not lobby._daily.visible and root.gui_get_focus_owner() == daily_button, "B closes the preview and restores its lobby button")
	lobby.queue_free()
	await process_frame


func _tap_stick(axis: JoyAxis, value: float) -> void:
	_pad_axis(axis, value)
	await process_frame
	_pad_axis(axis, 0.0)
	await process_frame


func _test_gamepad_bindings(arena: Node) -> void:
	for device in [0, TEST_JOYPAD]:
		for action: StringName in arena.GAMEPAD_AXES:
			var definition: Array = arena.GAMEPAD_AXES[action]
			_pad_axis(definition[0], definition[1], device)
			_check(Input.is_action_pressed(action), "%s responds on gamepad device %d" % [action, device])
			_pad_axis(definition[0], 0.0, device)
			_check(not Input.is_action_pressed(action), "%s releases on gamepad device %d" % [action, device])
		for action: StringName in arena.GAMEPAD_BUTTONS:
			var button: JoyButton = arena.GAMEPAD_BUTTONS[action]
			_pad_button(button, true, device)
			_check(Input.is_action_pressed(action), "%s responds on gamepad device %d" % [action, device])
			_pad_button(button, false, device)
			_check(not Input.is_action_pressed(action), "%s releases on gamepad device %d" % [action, device])


func _test_controls(arena: Node) -> void:
	_clear_fight(arena)
	var player: CharacterBody3D = arena._player
	Input.action_press(&"move_west")
	await _ticks(12)
	Input.action_release(&"move_west")
	_check(player.position.x < -0.6, "movement responds to input")
	player.position = Vector3(3.8, 0, 4.5)
	Input.action_press(&"move_north")
	await _ticks(38)
	Input.action_release(&"move_north")
	_check(player.position.z > 3.10 and player.position.z < 3.4, "wall blocks movement")

	Input.action_press(&"guide")
	await _ticks(60)
	Input.action_release(&"guide")
	await _ticks(2)
	_check(arena._storm.guide_charge == 0.0 and arena._storm.guide_offset == Vector3.ZERO, "early release cancels guide")
	Input.action_press(&"guide")
	await _ticks(91)
	Input.action_release(&"guide")
	_check(arena._storm.guide_offset.is_equal_approx(Vector3.FORWARD * 5.0), "guide shifts the next pattern by five meters")
	_check(arena._storm.guide_ready_at - arena._time > 44.9, "guide starts a 45s cooldown")

	Input.action_press(&"pause")
	await _ticks(1)
	Input.action_release(&"pause")
	await _ticks(2)
	var time: float = arena._time
	await _ticks(3)
	_check(paused and is_equal_approx(arena._time, time), "pause freezes the run clock")
	Input.action_press(&"pause")
	await _ticks(1)
	Input.action_release(&"pause")
	await _ticks(2)
	_check(not paused, "pause toggles back")


func _test_combat(arena: Node) -> void:
	arena._player.position = Vector3.ZERO
	arena._spawn(&"skeleton", Vector3(2.8, 0, 0))
	await _ticks(70)
	_check(arena._enemies.size() == 1 and arena._enemies[0].hp == 5, "arcane missile deals 15 damage")
	await _ticks(110)
	_check(arena._kills == 1 and arena._build.total_xp == 1, "skeleton kill produces collectible XP")
	arena._time = 30.0
	await _ticks(2)
	var goblins: int = arena._enemies.size()
	_check(goblins >= 5 and goblins <= 10, "first goblin group spawns at 00:30")
	_check(arena._enemies.all(func(enemy: Variant) -> bool: return enemy.kind == &"goblin" and enemy.hp == 12), "goblin stats and role")


func _test_disaster(arena: Node) -> void:
	_clear_fight(arena)
	arena._goblin_at = 9999.0
	arena._enemy_director.spawning = false
	arena._player.position = Vector3.ZERO
	arena._player.hp = 100
	arena._storm.next_kind = Storm.METEOR
	arena._time = 150.1
	await _ticks(1)
	_check(arena._hud.warning.visible and arena._meteors.is_empty(), "02:30 outlook precedes local warnings")
	arena._time = 177.01
	await _ticks(1)
	_check(arena._meteors.size() == 3 and arena._storm.next_impact == 270.0, "first meteor rain warns at 02:57 and schedules next rain")
	_check(arena._meteor_countdown == 3 and arena._hud._meteor_warning_shade.visible and "3 秒" in arena._hud.warning.text, "one wave-level countdown begins with a red warning")
	_check(Soundscape.CUES[&"meteor_countdown"].get_length() > 0.20, "countdown has a dedicated playable cue")
	var remaining: float = arena._meteors[0].warning_left(arena._time)
	paused = true
	await _ticks(5)
	_check(arena._meteors[0].warning_left(arena._time) == remaining and arena._meteor_countdown == 3, "pause does not advance or restart a meteor countdown")
	paused = false
	_check(arena._meteors[0].position.is_equal_approx(Vector3.FORWARD * 5.0), "guide is consumed for the announced pattern")
	_check(arena._storm.guide_offset == Vector3.ZERO and arena._player.hp == 100, "telegraph is harmless")
	for meteor: Meteor in arena._meteors:
		meteor.queue_free()
	arena._meteors.clear()

	arena._player.position = Vector3(3.8, 0, 3.55)
	arena._player.cooldown = 999
	arena._spawn(&"skeleton", Vector3(3.8, 0, 1.75))
	var target: Vector3 = arena._enemies[0].position
	_check(arena._wall_between(arena._player.position, target), "targets are really separated by a wall")
	var center := Vector3(3.8, 0, 2.6)
	arena._time = 177.0
	var meteor: Meteor = arena._add_meteor(center)
	_check(meteor._ring.material_override.no_depth_test, "danger contour ignores terrain depth")
	arena.set_physics_process(false)
	arena._time = meteor.started_at + 1.01
	meteor.advance(arena._time)
	arena._update_hud()
	_check(arena._meteor_countdown == 2 and "2 秒" in arena._hud.warning.text, "countdown tracks warning age")
	arena._time = meteor.started_at + 2.50
	meteor.advance(arena._time)
	arena._update_hud()
	_check(arena._meteor_countdown == 1 and "1 秒" in arena._hud.warning.text, "final second stays visible during flight")
	_check(arena._player.hp == 100 and arena._enemies.size() == 1, "no damage before impact")
	_check(meteor._wave == null and not arena._hud._meteor_flash.visible, "warning has no impact feedback before landing")
	_check(meteor.get_child(1).no_depth_test, "main meteor FX ignores terrain depth")
	await _write_preview(arena, meteor)
	arena._time = meteor.started_at + 3.0
	arena._update_camera(1.0)
	meteor.advance(arena._time)
	_check(arena._player.hp == 73 and arena._enemies.is_empty(), "impact hits mage and kills monster through wall")
	_check(arena._knockback_time > 0.0, "impact schedules knockback")
	await _test_meteor_feedback(arena, meteor)
	# The effect clock was moved forward manually; settle the player movement clock too.
	arena._player.advance(Vector3.ZERO, 0.0, 0.21)
	arena._spawn(&"skeleton", target)
	meteor.advance(meteor.started_at + meteor._age + 1.0)
	_check(arena._player.hp == 66 and arena._enemies[0].hp == 12, "burn ticks hit both sides with Maud resistance")
	arena._player.position = Vector3(3.8, 0, 7.5)
	meteor.advance(meteor.started_at + meteor._age + 1.0)
	_check(arena._player.hp == 66 and arena._enemies[0].hp == 4, "exiting burn stops player damage")
	meteor.advance(meteor.started_at + 8.70)
	_check(not meteor.is_queued_for_deletion(), "Maud extends the fire zone")
	meteor.advance(meteor.started_at + meteor._age + 0.10)
	_check(meteor.is_queued_for_deletion(), "extended burn zone expires")
	arena._meteors.clear()
	arena.set_physics_process(true)


func _test_meteor_feedback(arena: Node, meteor: Meteor) -> void:
	var impact_at: float = arena._time
	var shake_until: float = arena._shake_until
	_check(is_equal_approx(shake_until - impact_at, Meteor.IMPACT_SECONDS), "visible impact schedules a 0.30 second shake")
	var wave = meteor._wave
	_check(wave != null and wave.material_override.no_depth_test, "shockwave starts only upon impact and draws through terrain")
	if wave == null:
		return
	_check(wave.material_override.render_priority < meteor._ring.material_override.render_priority, "shockwave draws below danger contours")
	arena._update_hud()
	var flash: ColorRect = arena._hud._meteor_flash
	_check(arena._meteor_countdown == 0 and not arena._hud._meteor_warning_shade.visible, "burning craters no longer show a countdown or red tint")
	_check(flash.visible and is_equal_approx(flash.color.a, 0.15), "impact fades from a capped white flash")
	arena._hud.flash_meteor(impact_at + 0.04)
	_check(arena._hud._meteor_flash_at == impact_at, "rapid follow-up impact cannot stack or extend the white pulse")
	var initial_scale: float = wave.scale.x
	var camera_before: Vector3 = arena._camera.position
	var player_before: Vector3 = arena._player.position
	meteor.advance(meteor.started_at + meteor._age + 0.07)
	arena._time = impact_at + 0.07
	arena._update_camera(1.0)
	arena._update_hud()
	_check(wave.scale.x > initial_scale and flash.visible and flash.color.a < 0.10, "shockwave expands while the flash fades")
	var shake_pixels: float = (arena._camera.position - camera_before).length() / arena._camera.world_units_per_pixel()
	_check(absf(shake_pixels - 2.0) < 0.001 and arena._player.position == player_before, "camera shake moves by two pixels without moving the player")
	await _write_impact_preview()
	arena._time = shake_until
	meteor.advance(meteor.started_at + meteor._age + 0.24)
	arena._update_camera(1.0)
	arena._update_hud()
	_check(not flash.visible and meteor._wave == null, "feedback has expired while the fire still burns")
	_check(arena._camera.position.is_equal_approx(camera_before), "camera returns to the original framing when the shake ends")
	_check(meteor.is_burning(), "visual expiry does not end burning")


func _test_restart(arena: Node) -> void:
	arena._player.take_hit(200)
	await _ticks(3)
	_check(arena._hud._result.visible, "defeat result")
	Input.action_press(&"restart")
	await _ticks(1)
	Input.action_release(&"restart")
	DirAccess.remove_absolute("user://test-run-%d.cfg" % OS.get_process_id())
	await process_frame
	await _ticks(2)
	_check(is_instance_valid(current_scene) and current_scene._player.hp == 100, "restart restores initial state")


func _test_gamepad(arena: Node) -> void:
	_clear_fight(arena)
	arena._enemy_director.spawning = false
	arena._storm.next_impact = INF
	_key_event(KEY_W, true)
	_key_event(KEY_W, false)
	var origin: Vector3 = arena._player.position
	_pad_axis(JOY_AXIS_LEFT_X, 1.0)
	await _ticks(13)
	_pad_axis(JOY_AXIS_LEFT_X, 0.0)
	_check(arena._player.position.x > origin.x + 0.5, "left stick moves the actual player")
	_check(arena._hud._control_hint.text.begins_with("左摇杆"), "using the left stick switches the combat legend to gamepad")
	await _test_input_prompt_switch(arena)
	_pad_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await _ticks(92)
	_pad_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_check(arena._storm.guide_offset.is_equal_approx(Vector3.RIGHT * 5.0), "right trigger completes the real guide charge")
	await _tap_pad(JOY_BUTTON_START)
	_check(paused, "Menu pauses the run")
	await _tap_pad(JOY_BUTTON_START)
	_check(not paused, "Menu resumes the run")
	await _test_gamepad_chest(arena)
	arena._build.passives.clear()
	_pad_button(JOY_BUTTON_LEFT_SHOULDER, true)
	await _ticks(2)
	_check(arena._hud.equipment.visible, "LB shows equipped weapons")
	_pad_button(JOY_BUTTON_LEFT_SHOULDER, false)
	await _ticks(2)
	_check(not arena._hud.equipment.visible, "release LB hides equipment")
	arena._build.choices.assign([RunBuild.HEAL, RunBuild.FIRE])
	arena._upgrade_menu.display(arena._build)
	paused = true
	await _tap_pad(JOY_BUTTON_DPAD_RIGHT)
	_check(root.gui_get_focus_owner() == arena._upgrade_menu._buttons[1], "D-pad navigates upgrade cards")
	await _tap_pad(JOY_BUTTON_A)
	_check(not paused and arena._build.weapons.has(RunBuild.FIRE), "A confirms the focused upgrade")
	arena._time = 300.0
	arena._economy.advance(arena)
	arena._player.position = arena._economy.merchant.position.slide(Vector3.UP)
	await _tap_pad(JOY_BUTTON_X)
	_check(paused and arena._shop.visible and root.gui_get_focus_owner() == arena._shop._close_button, "X opens the merchant; an unaffordable shop focuses its exit")
	await _tap_pad(JOY_BUTTON_DPAD_UP)
	_check(root.gui_get_focus_owner() == arena._shop._close_button, "an unaffordable shop cannot trap directional focus on a disabled item")
	await _tap_pad(JOY_BUTTON_B)
	_check(not paused and not arena._shop.visible, "B closes the merchant")
	arena._coins = 100
	arena._player.hp = 40
	await _tap_pad(JOY_BUTTON_X)
	await _tap_pad(JOY_BUTTON_DPAD_DOWN)
	_check(root.gui_get_focus_owner() == arena._shop._close_button, "D-pad skips unavailable products and reaches the exit")
	await process_frame
	await _tap_stick(JOY_AXIS_LEFT_Y, -0.9)
	_check(root.gui_get_focus_owner() == arena._shop._buttons[0], "the stick can navigate back from Exit directly to the only purchasable item")
	await _tap_pad(JOY_BUTTON_A)
	_check(arena._shop.visible and arena._coins == 0 and arena._player.hp == 90, "A purchases the focused blood potion")
	_check(root.gui_get_focus_owner() == arena._shop._close_button, "when the last affordable item is sold, focus moves to the exit")
	await _tap_pad(JOY_BUTTON_A)
	_check(not paused and not arena._shop.visible, "A confirms the focused exit")
	arena._economy.compasses = 2
	await _tap_pad(JOY_BUTTON_Y)
	_check(arena._economy.compasses == 1 and not arena._rain_at(arena._player.position), "Y stops the current drizzle")
	await _tap_pad(JOY_BUTTON_Y)
	_check(arena._economy.compasses == 0 and arena._in_active_acid(arena._player.position), "Y in dry weather starts acid rain")
	var pending_acid: Node = arena._add_acid(arena._player.position, true)
	arena._economy.compasses = 2
	await _tap_pad(JOY_BUTTON_Y)
	_check(not arena._in_active_acid(arena._player.position) and arena._economy.compasses == 1, "Y ends active rain without spending an extra charge")
	await _tap_pad(JOY_BUTTON_Y)
	_check(pending_acid in arena._rains and pending_acid.warning_left() > 0.0 and arena._economy.compasses == 1, "Y keeps a pending local warning and does not spend the retained compass")
	# A random chest drop must not intercept the death used to test the retry button.
	arena._has_revival = false
	arena._player.take_hit(200)
	await _ticks(3)
	_check(arena._hud._result.visible, "the run is settled before using X to retry")
	var result_hint: Label = arena._hud._result.get_child(0).get_child(-1)
	_check(result_hint.text.begins_with("X ") and not result_hint.text.contains("F10"), "the settled run shows the current gamepad shortcuts")
	_key_event(KEY_W, true)
	_key_event(KEY_W, false)
	_check(result_hint.text.begins_with("R ") and not result_hint.text.contains("View"), "switching to keyboard also updates the visible settlement")
	await _tap_pad(JOY_BUTTON_X)
	await _ticks(2)
	_check(is_instance_valid(current_scene) and current_scene != arena and current_scene._player.hp == 100, "X restarts a finished run")
	_check(current_scene._hud._control_hint.text.begins_with("左摇杆"), "the restarted arena retains the device that initiated the restart")
	await _tap_pad(JOY_BUTTON_BACK)
	await _ticks(2)
	_check(is_instance_valid(current_scene) and current_scene.scene_file_path == "res://game/expedition_menu.tscn", "View returns to the map selector")
	if not is_instance_valid(current_scene) or current_scene.scene_file_path != "res://game/expedition_menu.tscn":
		return
	var lobby := current_scene
	await _tap_pad(JOY_BUTTON_DPAD_RIGHT)
	_check(root.gui_get_focus_owner() == lobby._buttons[1], "D-pad moves between map cards")
	await _tap_pad(JOY_BUTTON_DPAD_LEFT)
	await _test_gamepad_lobby(lobby)
	lobby._buttons[0].grab_focus()
	await _tap_pad(JOY_BUTTON_A)
	await _ticks(2)
	_check(is_instance_valid(current_scene) and current_scene.scene_file_path == "res://game/arena.tscn" and current_scene.abyss, "A starts the focused map in the selected gamepad difficulty")
	var path := "user://test-run-%d.cfg" % OS.get_process_id()
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path + ".bak")


func _test_input_prompt_switch(arena: Node) -> void:
	var earlier: float = arena._time
	arena._time = Storm.FIRST_OUTLOOK
	arena._storm.next_kind = Storm.METEOR
	arena._storm.next_impact = Storm.FIRST_IMPACT
	_check(arena._first_guide_hint().begins_with("RT "), "first disaster hint uses the current gamepad trigger")
	_key_event(KEY_W, true)
	_key_event(KEY_W, false)
	_check(arena._first_guide_hint().begins_with("空格 ") and not arena._first_guide_hint().contains("RT"), "the same first disaster switches back to the keyboard binding")
	_pad_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_pad_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_check(arena._first_guide_hint().begins_with("RT "), "the guide trigger alone switches the binding back to gamepad")
	arena._time = earlier
	arena._storm.next_impact = INF
	await _tap_pad(JOY_BUTTON_START)
	_check(paused and arena._hud.pause_text.text.contains("Menu"), "paused combat shows the gamepad resume button")
	await _capture_prompt(2)
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(24, 6)
	Input.parse_input_event(motion)
	Input.flush_buffered_events()
	_check(arena._hud.pause_text.text.contains("Menu"), "moving the mouse does not interrupt gamepad prompts")
	_key_event(KEY_W, true, true)
	_check(arena._hud.pause_text.text.contains("Menu"), "keyboard repeat does not switch the active input")
	_key_event(KEY_W, false)
	_key_event(KEY_W, true)
	_key_event(KEY_W, false)
	_check(paused and arena._hud.pause_text.text.contains("Esc") and arena._hud._control_hint.text.begins_with("WASD"), "a fresh keyboard input switches both prompts while still paused")
	await _capture_prompt(3)
	_pad_axis(JOY_AXIS_LEFT_X, 0.12)
	_pad_axis(JOY_AXIS_LEFT_X, 0.0)
	_pad_button(JOY_BUTTON_A, false)
	_check(arena._hud.pause_text.text.contains("Esc"), "stick drift and a button release do not steal the keyboard prompts")
	await _tap_pad(JOY_BUTTON_DPAD_DOWN)
	_check(arena._hud.pause_text.text.contains("Menu"), "a deliberate gamepad button changes the paused prompt")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	Input.parse_input_event(click)
	click = click.duplicate()
	click.pressed = false
	Input.parse_input_event(click)
	Input.flush_buffered_events()
	_check(arena._hud.pause_text.text.contains("Esc"), "a deliberate mouse click selects the keyboard-and-mouse prompts")
	if Input.get_connected_joypads().is_empty():
		await _tap_pad(JOY_BUTTON_DPAD_DOWN)
		arena._time = Storm.FIRST_OUTLOOK
		arena._storm.next_impact = Storm.FIRST_IMPACT
		_check(arena._first_guide_hint().begins_with("RT "), "the pending outlook uses the gamepad before disconnect")
		Input.joy_connection_changed.emit(TEST_JOYPAD, false)
		_check(arena._hud.pause_text.text.contains("Esc"), "disconnecting the only gamepad falls back to keyboard hints")
		_check(arena._first_guide_hint().begins_with("空格 ") and not arena._first_guide_hint().contains("RT"), "disconnecting the only gamepad also restores keyboard-only first disaster guidance")
		_check(arena._hud._result_controls.text.begins_with("R "), "disconnecting the only gamepad also restores keyboard settlement controls")
		arena._time = earlier
		arena._storm.next_impact = INF
	await _tap_pad(JOY_BUTTON_START)
	_check(not paused, "switching input devices leaves pause controls functional")


func _capture_prompt(slot: int) -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() <= slot or DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(args[slot]) == OK, "active input prompt is captured")


func _test_gamepad_chest(arena: Node) -> void:
	for id: StringName in [RunBuild.TOME, RunBuild.FROST, RunBuild.TIDE, RunBuild.FANG, RunBuild.BOOTS, RunBuild.MAGNET]:
		arena._build.grant_passive(id)
	var reward: Array[StringName] = [RunBuild.CORE]
	arena._drop_chest(arena._player.position, reward)
	await _ticks(2)
	var chest_count: int = arena._boss_treasures.size()
	await _tap_pad(JOY_BUTTON_A)
	_check(arena._boss_treasures.size() == chest_count and arena._hud._waiting_chest_panel.visible, "A alone does not discard a passive")
	_pad_button(JOY_BUTTON_LEFT_SHOULDER, true)
	await _ticks(2)
	await _tap_pad(JOY_BUTTON_DPAD_RIGHT)
	_check(arena._passive_cursor == 1 and arena._hud.equipment.text.contains("【2 "), "LB and D-pad highlight the passive to discard")
	await _tap_pad(JOY_BUTTON_A)
	_check(not arena._build.passives.has(RunBuild.FROST) and arena._build.passives.has(RunBuild.CORE) and arena._boss_treasures.is_empty(), "LB and A free the selected slot and immediately collect the retained chest")
	_pad_button(JOY_BUTTON_LEFT_SHOULDER, false)
	await _ticks(2)


func _test_gamepad_lobby(lobby: Node) -> void:
	await _tap_pad(JOY_BUTTON_DPAD_DOWN)
	await _tap_pad(JOY_BUTTON_DPAD_DOWN)
	_check(root.gui_get_focus_owner() == lobby._mode, "D-pad can reach the difficulty button from the map cards")
	await _tap_pad(JOY_BUTTON_A)
	_check(lobby._abyss and lobby._mode.text.contains("深渊"), "A cycles difficulty without the keyboard")
	_check(lobby._mode.text.contains("击败最终首领并活到 30:00") and lobby._mode.get_global_rect().end.x < lobby._character_label.get_global_rect().position.x, "the full abyss requirement fits in the existing difficulty control")
	lobby._character_label.grab_focus()
	await _tap_pad(JOY_BUTTON_A)
	_check(lobby._character_select.visible and lobby._home.focus_behavior_recursive == Control.FOCUS_BEHAVIOR_DISABLED, "character overlay takes exclusive focus from the lobby")
	await _tap_pad(JOY_BUTTON_DPAD_DOWN)
	await _tap_pad(JOY_BUTTON_A)
	_check(lobby._character_select._preview != lobby._character and lobby._character_select._confirm.disabled, "controller can preview a locked character without selecting it")
	await _tap_pad(JOY_BUTTON_B)
	_check(not lobby._character_select.visible and root.gui_get_focus_owner() == lobby._character_label, "B restores focus to the opener")
	for pair in [["成就", lobby._achievements], ["永久成长", lobby._meta_menu], ["每日挑战", lobby._daily]]:
		var button := _lobby_button(lobby, pair[0])
		if button == null:
			_check(false, "lobby button is reachable: " + String(pair[0]))
			continue
		button.grab_focus()
		await _tap_pad(JOY_BUTTON_A)
		_check(pair[1].visible, "A opens " + String(pair[0]))
		if pair[1] == lobby._achievements:
			await _tap_pad(JOY_BUTTON_RIGHT_SHOULDER)
			_check(lobby._achievements._scroll.scroll_vertical > 0, "RB scrolls the achievements list")
		elif pair[1] == lobby._meta_menu:
			await _tap_pad(JOY_BUTTON_DPAD_RIGHT)
			await _tap_pad(JOY_BUTTON_A)
			_check(lobby._meta_menu._page == 1, "D-pad and A switch the permanent growth tab")
			for i in range(3):
				await _tap_pad(JOY_BUTTON_DPAD_RIGHT)
			await _tap_pad(JOY_BUTTON_A)
			_check(lobby._meta_menu._page == 4 and lobby._meta_menu._status.text.contains("0/7"), "controller can open the boss codex from the tab row")
		elif pair[1] == lobby._daily:
			var preview: Node = lobby._daily
			var title := preview.find_child("DailyTitle", true, false) as Label
			_check(preview is Control and title != null and title.text == "每日挑战", "daily title renders as a lobby label, not a scaled subwindow decoration")
			var focused := root.gui_get_focus_owner() as Button
			_check(focused != null and focused.text == "开始挑战" and preview.is_ancestor_of(focused), "the daily preview takes lobby-canvas focus")
			await _tap_pad(JOY_BUTTON_DPAD_LEFT)
			focused = root.gui_get_focus_owner() as Button
			_check(focused != null and focused.text == "返回" and preview.is_ancestor_of(focused), "D-pad reaches the daily preview return button")
		await _tap_pad(JOY_BUTTON_B)
		await process_frame
		_check(not pair[1].visible and root.gui_get_focus_owner() == button, "B closes and restores focus: " + String(pair[0]))
	await _test_daily_modal_input(lobby)
	lobby._profile.true_ending = true
	var ending_button := _lobby_button(lobby, "真结局")
	ending_button.show()
	ending_button.grab_focus()
	await _tap_pad(JOY_BUTTON_A)
	_check(lobby._ending.visible and lobby._ending.page == 0, "controller opens the unlocked ending")
	await _tap_pad(JOY_BUTTON_A)
	_check(lobby._ending.page == 1, "A advances the ending")
	await _tap_pad(JOY_BUTTON_B)
	_check(not lobby._ending.visible and root.gui_get_focus_owner() == ending_button, "B skips the ending and restores the lobby focus")
	await _test_lobby_shortcut_focus(lobby)
	await _test_lobby_reward_focus(lobby)


func _test_lobby_shortcut_focus(lobby: Node) -> void:
	for entry in [
		[KEY_A, "成就", lobby._achievements],
		[KEY_P, "永久成长", lobby._meta_menu],
		[KEY_C, "角色", lobby._character_select],
		[KEY_T, "真结局", lobby._ending],
	]:
		var opener := _lobby_button(lobby, entry[1])
		var panel: Control = entry[2]
		lobby._buttons[1].grab_focus()
		_lobby_key(entry[0])
		await process_frame
		var focused := root.gui_get_focus_owner()
		_check(panel.visible and focused != null and panel.is_ancestor_of(focused), "shortcut moves focus into " + String(entry[1]))
		_lobby_key(KEY_ESCAPE)
		_check(opener != null and not panel.visible and root.gui_get_focus_owner() == opener, "Escape returns to the shortcut's button: " + String(entry[1]))


func _test_lobby_reward_focus(lobby: Node) -> void:
	var achievements: Control = lobby._achievements
	var achievement_button := _lobby_button(lobby, "成就")
	_check(lobby._profile.record_wastes_kills(0, {}, {"max.title": 300}) == OK, "record a claimable achievement in the isolated profile")
	achievement_button.grab_focus()
	await _tap_pad(JOY_BUTTON_A)
	_check(not achievements._claim.disabled, "achievement reward is claimable")
	achievements._claim.grab_focus()
	await _tap_pad(JOY_BUTTON_A)
	var focused := root.gui_get_focus_owner() as Button
	_check(achievements._claim.disabled and focused != null and focused.text.contains("返回"), "claiming the last reward focuses the return button")
	await _tap_pad(JOY_BUTTON_A)
	_check(not achievements.visible and root.gui_get_focus_owner() == achievement_button, "A returns from achievements without directional input after claiming")
	if achievements.visible:
		await _tap_pad(JOY_BUTTON_B)

	var meta: Control = lobby._meta_menu
	var growth_button := _lobby_button(lobby, "永久成长")
	var max_rank := Meta.max_rank(Meta.HP)
	var budget := 0
	for rank in range(max_rank):
		budget += Meta.cost(Meta.HP, rank)
	_check(lobby._profile.credit_stardust(budget) == OK, "fund the base health upgrade levels in the isolated profile")
	growth_button.grab_focus()
	await _tap_pad(JOY_BUTTON_A)
	_lobby_key(KEY_E)
	_check(meta._page == 0 and not meta._rows[0].disabled, "base health upgrade is affordable")
	meta._rows[0].grab_focus()
	for rank in range(1, max_rank + 1):
		await _tap_pad(JOY_BUTTON_A)
		_check(int(lobby._profile.upgrades.get(Meta.HP, 0)) == rank, "A purchases base health rank %d" % rank)
		if rank < max_rank:
			_check(root.gui_get_focus_owner() == meta._rows[0], "an affordable row retains focus for the next purchase")
	_check(meta._rows[0].disabled, "the maxed growth row becomes unavailable")
	_check(root.gui_get_focus_owner() == meta._tabs[0], "a purchase that disables the row returns focus to the active growth tab")
	await _tap_pad(JOY_BUTTON_B)
	_check(not meta.visible and root.gui_get_focus_owner() == growth_button, "B returns from growth to its lobby button")


func _test_daily_modal_input(lobby: Node) -> void:
	var opener := _lobby_button(lobby, "每日挑战")
	lobby._buttons[1].grab_focus()
	_lobby_key(KEY_D)
	await process_frame
	_check(lobby._daily.visible, "D opens the daily preview")
	var prior_audio: String = lobby._audio_control.text
	_lobby_key(KEY_V)
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.pressed = pressed
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = lobby._audio_control.get_global_rect().get_center()
		root.push_input(click, true)
	_check(lobby._daily.visible and lobby._audio_control.text == prior_audio, "a daily modal blocks clicks and shortcuts aimed at the background")
	_lobby_key(KEY_ESCAPE)
	_check(not lobby._daily.visible and root.gui_get_focus_owner() == opener, "Escape closes the daily preview and restores the opener")


func _lobby_key(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		root.push_input(event, true)


func _lobby_button(lobby: Node, text: String) -> Button:
	for child in lobby._home.get_children():
		if child is Button and child.text.contains(text):
			return child
	return null


func _pad_axis(axis: JoyAxis, strength: float, device := TEST_JOYPAD) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = device
	event.axis = axis
	event.axis_value = strength
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _key_event(key: Key, pressed: bool, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = pressed
	event.echo = echo
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _pad_button(button: JoyButton, pressed: bool, device := TEST_JOYPAD) -> void:
	var event := InputEventJoypadButton.new()
	event.device = device
	event.button_index = button
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _tap_pad(button: JoyButton) -> void:
	_pad_button(button, true)
	await _ticks(2)
	_pad_button(button, false)
	await _ticks(2)


func _clear_fight(arena: Node) -> void:
	arena._spawn_wait = 999.0
	for enemy: Node in arena._enemies:
		enemy.queue_free()
	arena._enemies.clear()
	for shot: Variant in arena._shots:
		shot.view.queue_free()
	arena._shots.clear()


func _write_preview(arena: Node, meteor: Meteor) -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		return
	arena._player.position.x += 1.08
	arena._hud.update_status(100, arena._build, arena._kills, 179.5, arena._storm, Storm.METEOR)
	arena._update_meteor_countdown(false)
	arena._update_camera(1.0)
	await create_timer(0.45).timeout
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(args[0]) == OK, "preview PNG saved")
	arena._player.position.x -= 1.08
	_check(meteor._age < Meteor.WARNING_SECONDS, "rendering does not advance simulation fixture")


func _write_impact_preview() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	frame.resize(1920, 1080, Image.INTERPOLATE_NEAREST)
	_check(frame.save_png(args[1]) == OK, "impact preview PNG saved")


func _ticks(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
