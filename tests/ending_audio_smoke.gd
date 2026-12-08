extends SceneTree

const ARENA = preload("res://game/arena.tscn")
const LOBBY = preload("res://game/expedition_menu.tscn")
const Soundscape = preload("res://game/soundscape.gd")
const Biomes = preload("res://game/biomes.gd")
const Storm = preload("res://game/storm.gd")
const Profile = preload("res://game/profile.gd")

var failures: Array[String] = []
var path: String


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	path = "user://ending-smoke-%d.cfg" % OS.get_process_id()
	_clear_test_profile(path)
	await _audio_settings()
	await _audio_settings_recovery()
	await _audio_unavailable_during_scene_change()
	await _map_ambience()
	await _weather_fade_reversal()
	await _overlapping_warning_audio()
	await _first_storm_outlook()
	await _first_ending()
	await _replay_and_repeat()
	await _ending_blocks_settlement_shortcuts()
	_clear_test_profile(path)
	# The saturation fixture enables audio even in headless mode. Fixed FPS
	# advances game time faster than the mixer, so drain against wall time.
	var release_at := Time.get_ticks_msec() + maxi(200, ceili(AudioServer.get_output_latency() * 1000.0) + 80)
	while Time.get_ticks_msec() < release_at:
		OS.delay_msec(5)
		await process_frame
	for failure in failures:
		printerr("FAIL: ", failure)
	if failures.is_empty():
		print("PASS: saved ending, modal input, paused replay, map score and ambience loops, saturated warning audio, and volume persistence.")
	quit(0 if failures.is_empty() else 1)


func _clear_test_profile(base: String) -> void:
	for suffix in ["", Profile.BACKUP_SUFFIX, Profile.DAMAGED_SUFFIX, ".tmp", Profile.BACKUP_SUFFIX + ".tmp"]:
		var file := base + String(suffix)
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)


func _audio_settings() -> void:
	var previous := Soundscape.settings_path
	Soundscape.settings_path = "user://sound-smoke-%d.cfg" % OS.get_process_id()
	DirAccess.remove_absolute(Soundscape.settings_path)
	_check(Soundscape.level() == 0 and Soundscape.cycle_level() == "轻声", "sound settings start at normal and save reduced volume")
	_check(Soundscape.level() == 1 and Soundscape.cycle_level() == "静音", "mute is available")
	for name in Soundscape.BUSES:
		_check(AudioServer.is_bus_mute(AudioServer.get_bus_index(name)), "entire sound mix is muted")
	_check(Soundscape.cycle_level() == "正常", "volume can return from mute")
	for table in [Soundscape.MUSIC, Soundscape.AIR, Soundscape.CUES]:
		for wave in table.values():
			_check(wave.get_length() > 0.15 and not wave.data.is_empty(), "every local audio asset has actual waveform data")
	DirAccess.remove_absolute(Soundscape.settings_path)
	Soundscape.settings_path = previous


func _audio_settings_recovery() -> void:
	var directory := DirAccess.create_temp("tempest-audio-settings")
	var previous := Soundscape.settings_path
	var file_path := directory.get_current_dir().path_join("audio.cfg")
	Soundscape.settings_path = file_path
	var file := ConfigFile.new()
	file.set_value("sound", "unread", {"device": "保留"})
	for broken: Variant in [{}, [], "bad", -1, 99, 1.5]:
		file.set_value("sound", "level", broken)
		_check(file.save(file_path) == OK and Soundscape.level() == 0, "invalid audio settings fall back to normal: %s" % str(broken))
	_check(Soundscape.cycle_level() == "轻声" and file.load(file_path) == OK, "a volume change repairs the bad level")
	_check(file.get_value("sound", "unread", {}) == {"device": "保留"}, "cycling volume preserves unread settings")
	var current := FileAccess.get_file_as_bytes(file_path)
	var temporary := file_path + ".tmp"
	_check(DirAccess.make_dir_absolute(temporary) == OK, "a directory blocks the temporary settings write")
	_check(Soundscape.cycle_level() == "轻声" and FileAccess.get_file_as_bytes(file_path) == current, "write failure leaves visible volume and persisted bytes unchanged")
	for bus: StringName in Soundscape.BUSES:
		_check(not AudioServer.is_bus_mute(AudioServer.get_bus_index(bus)), "failed mute write never mutes the live buses")
	DirAccess.remove_absolute(temporary)
	_check(Soundscape.cycle_level() == "静音" and not FileAccess.file_exists(temporary), "a subsequent successful write persists mute without a staging file")
	Soundscape._apply_level(0)
	Soundscape._applied_settings_path = ""
	var sound := Soundscape.new()
	root.add_child(sound)
	for bus: StringName in Soundscape.BUSES:
		_check(AudioServer.is_bus_mute(AudioServer.get_bus_index(bus)), "a new soundscape reads and applies persisted mute")
	await _cleanup(sound)
	Soundscape.settings_path = previous
	Soundscape._apply_level(Soundscape.level())


func _audio_unavailable_during_scene_change() -> void:
	var directory := DirAccess.create_temp("tempest-audio-unavailable")
	var previous := Soundscape.settings_path
	var file_path := directory.get_current_dir().path_join("audio.cfg")
	Soundscape.settings_path = file_path
	var file := ConfigFile.new()
	file.set_value("sound", "level", 2)
	file.set_value("sound", "unread", "保持扩展设置")
	_check(file.save(file_path) == OK, "the initial isolated settings file specifies mute")
	var sound := Soundscape.new()
	root.add_child(sound)
	_check(Soundscape.level() == 2, "the first scene loads mute from disk")
	var archived := file_path + ".offline"
	_check(DirAccess.rename_absolute(file_path, archived) == OK and DirAccess.make_dir_absolute(file_path) == OK,
		"make the current settings path unavailable without changing the saved bytes")
	_check(Soundscape.cycle_level() == "静音" and Soundscape.level() == 2, "a failed write reports the live mute level rather than the disk fallback")
	var lobby := LOBBY.instantiate()
	lobby.profile_path = path
	root.add_child(lobby)
	_check(lobby._audio_control.text.ends_with("静音"), "the new scene displays the still-active mute setting")
	for bus: StringName in Soundscape.BUSES:
		_check(AudioServer.is_bus_mute(AudioServer.get_bus_index(bus)), "changing scenes does not silently unmute " + bus)
	_check(DirAccess.remove_absolute(file_path) == OK and DirAccess.rename_absolute(archived, file_path) == OK,
		"restore the writable settings file")
	lobby._change_sound()
	_check(lobby._audio_control.text.ends_with("正常") and file.load(file_path) == OK and file.get_value("sound", "level") == 0,
		"a successful retry advances and persists the setting")
	_check(file.get_value("sound", "unread") == "保持扩展设置", "recovery preserves unrelated settings")
	await _cleanup(lobby)
	await _cleanup(sound)
	Soundscape.settings_path = previous
	Soundscape._apply_level(Soundscape.level())


func _map_ambience() -> void:
	var sound := Soundscape.new()
	root.add_child(sound)
	var maps: Array[StringName] = [Biomes.WOODS, Biomes.WASTES, Biomes.FROST, Biomes.KING]
	for biome in maps:
		sound.start_map(biome)
		var track: AudioStreamWAV = Soundscape.AIR[biome]
		_check(sound._air.selection == biome and is_equal_approx(track.get_length(), 12.0), "map provides its full ambient loop: " + biome)
		var music_track: AudioStreamWAV = Soundscape.MUSIC[biome]
		var revised_length := 20.48 if biome == Biomes.FROST else (17.92 if biome == Biomes.KING else 0.0)
		_check(sound._music.selection == biome and (revised_length == 0.0 or is_equal_approx(music_track.get_length(), revised_length)), "map selects its complete score: " + biome)
		if DisplayServer.get_name() == "headless":
			continue
		var player: AudioStreamPlayer = sound._air.players[sound._air.index]
		var playing_track := player.stream as AudioStreamWAV
		_check(playing_track != null and playing_track.data == track.data and playing_track.loop_mode == AudioStreamWAV.LOOP_FORWARD and playing_track.loop_end == roundi(track.get_length() * track.mix_rate), "native map mixer loops the right waveform: " + biome)
		var music_player: AudioStreamPlayer = sound._music.players[sound._music.index]
		var music := music_player.stream as AudioStreamWAV
		_check(music != null and music != playing_track and music.data == music_track.data, "music and ambience do not share cached audio: " + biome)
		_check(await _crosses_audio_seam(player, track.get_length()), "native ambience playback crosses the loop seam: " + biome)
		if revised_length > 0.0 and music != null:
			_check(music.loop_mode == AudioStreamWAV.LOOP_FORWARD and music.loop_end == roundi(music_track.get_length() * music.mix_rate), "native score loop covers every beat: " + biome)
			_check(await _crosses_audio_seam(music_player, music_track.get_length()), "native score playback crosses the loop seam: " + biome)
	var music_index := sound._music.index
	sound.set_weather(&"rain")
	_check(sound._air.selection == &"rain", "weather still selects its dedicated loop")
	sound.set_weather(&"")
	_check(sound._air.selection == Biomes.KING, "weather clears back to the active map ambience")
	_check(sound._music.index == music_index and sound._music.selection == Biomes.KING, "weather changes never switch or restart the score")
	if DisplayServer.get_name() != "headless":
		var restored := sound._air.players[sound._air.index].stream as AudioStreamWAV
		_check(restored != null and restored.data == Soundscape.AIR[Biomes.KING].data, "weather restores the map waveform, not the score")
	await _cleanup(sound)


func _crosses_audio_seam(player: AudioStreamPlayer, length: float) -> bool:
	player.play(length - 0.16)
	var deadline := Time.get_ticks_msec() + 850
	var reached_end := false
	while Time.get_ticks_msec() < deadline:
		var position := player.get_playback_position()
		reached_end = reached_end or position >= length - 0.2
		if reached_end and position > 0.015 and position < 1.0:
			return player.playing
		await process_frame
	return false


func _weather_fade_reversal() -> void:
	var sound := Soundscape.new()
	root.add_child(sound)
	# Dummy output exercises the real mixer commands without any device or window.
	sound._output = true
	sound.start_map(Biomes.FROST)
	var ambient: AudioStreamPlayer = sound._air.players[sound._air.index]
	var music: AudioStreamPlayer = sound._music.players[sound._music.index]
	sound.set_weather(&"snow")
	var snow: AudioStreamPlayer = sound._air.players[sound._air.index]
	sound._air.fade.custom_step(0.10)
	var fading_gain := ambient.volume_db
	var music_playback := music.get_stream_playback().get_instance_id()
	var ambient_playback := ambient.get_stream_playback().get_instance_id()
	_check(ambient.playing and snow.playing and fading_gain < 0.0 and fading_gain > -45.0, "weather fixture is between the ends of a real crossfade")
	sound.set_weather(&"")
	_check(sound._air.players[sound._air.index] == ambient and ambient.playing, "ending weather selects the original map layer")
	_check(is_equal_approx(ambient.volume_db, fading_gain), "reversing a live crossfade keeps the map ambience at its current gain")
	_check(ambient.get_stream_playback().get_instance_id() == ambient_playback, "reversing a live crossfade does not restart still-playing map ambience")
	_check(music.get_stream_playback().get_instance_id() == music_playback, "a rapid weather transition leaves the score playing uninterrupted")
	sound._air.fade.custom_step(0.36)
	_check(not snow.playing and ambient.playing and is_zero_approx(ambient.volume_db), "the reversed fade retires only the outgoing weather layer")
	await _cleanup(sound)


func _overlapping_warning_audio() -> void:
	var arena := await _fixture(Biomes.WOODS)
	var sound: Node = arena._sound
	sound._output = true
	# Bypass repetition throttling only to create a saturated routine-effects mix.
	for i in range(Soundscape.POOL_SIZE - 1):
		sound._last_cue.erase(&"pickup")
		sound.cue(&"pickup")
	_check(_playing_cues(sound, &"pickup").size() == Soundscape.POOL_SIZE - 1, "routine effects occupy the shared pool but not its reserve")
	for kind: StringName in Storm.NAMES:
		arena._start_disaster(kind)
	arena._update_hud()
	var alerts: Array[StringName] = [&"warning", &"meteor_countdown", &"thunder_warning", &"blizzard_warning", &"flood_warning", &"acid_warning", &"quake_warning", &"tornado_warning"]
	for id in alerts:
		_check(_playing_cues(sound, id).size() == 1, "loaded mix keeps alert playing: " + id)
	var flood := _playing_cues(sound, &"flood_warning")
	sound.cue(&"horn")
	sound.cue(&"upgrade")
	_check(sound._last_cue.has(&"horn") and _playing_cues(sound, &"upgrade").size() == 1, "boss entrance is independent of the tornado horn and does not consume an alert")
	sound.cue(&"ending_chime")
	sound.cue(&"thunder")
	sound.cue(&"blizzard_warning")
	_check(not sound._last_cue.has(&"ending_chime") and not sound._last_cue.has(&"thunder"), "a saturated pool never interrupts an equal or higher priority cue")
	for id in alerts:
		var expected := 2 if id == &"tornado_warning" else 1 # Boss and tornado share the same horn sample.
		_check(_playing_cues(sound, id).size() == expected, "lower priorities and duplicate requests leave alert intact: " + id)
	sound._last_cue.erase(&"thunder_warning")
	sound.cue(&"thunder_warning")
	_check(_playing_cues(sound, &"thunder_warning").size() == 2 and _playing_cues(sound, &"horn").size() == 1 and _playing_cues(sound, &"upgrade").size() == 1, "an urgent cue replaces the oldest milestone before any active warning")
	if DisplayServer.get_name() != "headless" and not flood.is_empty():
		var player := flood[0]
		var deadline := Time.get_ticks_msec() + 500
		while player.get_playback_position() < 0.03 and Time.get_ticks_msec() < deadline:
			await process_frame
		_check(player.playing and player.get_playback_position() >= 0.03, "the preserved flood warning advances on the actual sound driver")
	await _cleanup(arena)


func _playing_cues(sound: Node, id: StringName) -> Array[AudioStreamPlayer]:
	var playing: Array[AudioStreamPlayer] = []
	for player: AudioStreamPlayer in sound._pool:
		if player.playing and player.stream == Soundscape.CUES.get(id):
			playing.append(player)
	return playing


func _first_storm_outlook() -> void:
	var arena := await _fixture(Biomes.WOODS)
	arena._storm.next_kind = Storm.METEOR
	arena._time = 149.90
	arena._tick_storm(0.0)
	arena._update_hud()
	var clear: float = arena._sun.light_energy
	_check(arena._sound._air.selection == Biomes.WOODS and not arena._hud.warning.visible, "first outlook stays off until 2:30")
	arena._time = 150.0
	arena._tick_storm(0.0)
	arena._update_hud()
	_check(arena._sound._air.selection == &"outlook" and arena._hud.warning.text == "天灾预告 · 陨石雨 30 秒", "at 2:30 the wind and long forecast start together")
	if DisplayServer.get_name() != "headless":
		var wind: AudioStreamPlayer = arena._sound._air.players[arena._sound._air.index]
		_check(wind.playing and wind.stream.data == Soundscape.AIR[&"outlook"].data and wind.stream.loop_mode == AudioStreamWAV.LOOP_FORWARD, "outlook selects and plays the actual looping wind data")
	arena._time = 152.0
	arena._tick_storm(0.0)
	arena._update_hud()
	_check(arena._sun.light_energy < clear and arena._sun.light_energy > 0.57, "forecast lighting dims gradually")
	_check(arena._meteors.is_empty() and arena._player.hp == 100 and arena._hud.warning.text.contains("28 秒"), "outlook has no combat or positional warning effects")
	var args := OS.get_cmdline_user_args()
	if args.size() > 1 and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(args[1]) == OK, "outlook screenshot captured")
	arena._time = 177.0
	arena._tick_storm(0.0)
	arena._update_hud()
	_check(arena._meteors.size() == 3 and arena._hud.warning.text.contains("3 秒") and arena._player.hp == 100, "the normal warning takes over with its original lead")
	arena._time = 180.0
	arena._tick_storm(3.0)
	_check(arena._sound._air.selection == Biomes.WOODS and not arena._storm.first_outlook(arena._time), "the outlook ambience ends at the first impact")
	await _cleanup(arena)


func _first_ending() -> void:
	var arena := await _fixture(Biomes.FROST)
	_check(arena._sound._music.selection == Biomes.FROST and arena._sound._air.selection == Biomes.FROST, "map selects its distinct soundtrack and ambience")
	if DisplayServer.get_name() != "headless":
		var now: AudioStreamPlayer = arena._sound._music.players[arena._sound._music.index]
		_check(now.playing and now.stream.loop_mode == AudioStreamWAV.LOOP_FORWARD and now.stream.loop_end > 0, "graphical run plays an actual loop")
	arena._start_disaster(Storm.ACID)
	arena._rains[0].advance(arena._rains[0].started_at + arena._rains[0]._age + 2.0)
	arena._sync_weather_sound()
	_check(arena._sound._air.selection == &"rain", "active acid switches ambient loop")
	arena._time = 1200.0
	arena._tick_boss(0.0)
	_check(arena._sound._music.selection == &"boss", "boss registration selects combat music")
	var wrath: Node = arena._final_boss
	arena._damage_enemy(wrath, 100000)
	for id in wrath._order:
		arena._damage_enemy(wrath._elements[id], 800)
	arena._damage_enemy(wrath, 100000)
	arena._damage_enemy(wrath, 100000)
	_check(arena._profile.true_ending and paused and arena._ending.visible and arena._hud._result.visible, "true ending is persisted before showing overlay above paused result")
	_check(arena._sound._music.selection == &"ending" and arena._sound._air.selection == &"silent", "ending fades map ambience and selects its own track")
	_check(arena._ending._next.text.contains("A"), "ending shows the controller confirm binding")
	_push_pad(JOY_BUTTON_A)
	_check(arena._ending.page == 1, "A advances the first ending once")
	_push_key(KEY_ENTER)
	_check(arena._ending.page == 2 and arena._ending.visible and paused, "a single Enter reaches the last page without closing the ending")
	await _preview()
	_push_pad(JOY_BUTTON_B)
	_check(not arena._ending.visible and paused and arena._sound._music.selection == Biomes.FROST, "skip returns to paused results and map track")
	await _cleanup(arena)


func _replay_and_repeat() -> void:
	var again := await _fixture(Biomes.WOODS)
	again._time = 1200.0
	again._final_cleared = true
	again._finish_run()
	_check(not again._ending.visible and again._hud._result.visible, "subsequent wins do not force another viewing")
	await _cleanup(again)
	var menu := LOBBY.instantiate()
	menu.profile_path = path + ".new"
	_clear_test_profile(menu.profile_path)
	root.add_child(menu)
	menu._replay_ending()
	_check(not menu._ending.visible, "a new profile cannot replay the locked ending")
	await _cleanup(menu)
	var unlocked := LOBBY.instantiate()
	unlocked.profile_path = path
	root.add_child(unlocked)
	unlocked._replay_ending()
	_check(unlocked._ending.visible and unlocked._ending.page == 0 and unlocked._sound._music.selection == &"ending", "lobby replay uses saved unlock")
	for _step in range(3):
		_push_pad(JOY_BUTTON_A)
	_check(not unlocked._ending.visible and unlocked._sound._music.selection == Biomes.WOODS and root.gui_get_focus_owner() == unlocked._ending_button, "finishing replay restores lobby audio and focus")
	await _cleanup(unlocked)


func _ending_blocks_settlement_shortcuts() -> void:
	var arena := await _fixture(Biomes.WOODS)
	current_scene = arena
	arena._finish_run()
	arena._ending.present()
	arena.set_physics_process(true)
	for action: StringName in [&"restart", &"restart_settlement", &"map_menu"]:
		Input.action_press(action)
		await physics_frame
		await physics_frame
		Input.action_release(action)
		await process_frame
		var stayed := is_instance_valid(arena) and current_scene == arena and paused
		_check(stayed, "ending prevents settlement shortcut: " + action)
		if not stayed:
			if is_instance_valid(current_scene):
				await _cleanup(current_scene)
			return
	_push_key(KEY_ESCAPE)
	_check(not arena._ending.visible and paused, "Escape closes the ending without restarting")
	Input.action_press(&"restart_settlement")
	await physics_frame
	await physics_frame
	Input.action_release(&"restart_settlement")
	await process_frame
	_check(is_instance_valid(current_scene) and current_scene != arena and not paused, "settlement restart works again after closing the ending")
	if is_instance_valid(current_scene):
		await _cleanup(current_scene)


func _push_pad(button: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		root.push_input(event, true)


func _push_key(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		root.push_input(event, true)


func _fixture(biome: StringName) -> Node:
	var scene := ARENA.instantiate()
	scene.profile_path = path
	scene.biome = biome
	root.add_child(scene)
	scene.set_physics_process(false)
	await physics_frame
	return scene


func _preview() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(args[0]) == OK, "ending preview saved")


func _cleanup(node: Node) -> void:
	node.queue_free()
	paused = false
	await process_frame


func _check(condition: bool, title: String) -> void:
	if not condition:
		failures.append(title)
