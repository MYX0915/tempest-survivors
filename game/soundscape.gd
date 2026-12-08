extends Node

const Biomes = preload("res://game/biomes.gd")
const MUSIC := {
	Biomes.WOODS: preload("res://assets/audio/woods.wav"),
	Biomes.WASTES: preload("res://assets/audio/wastes.wav"),
	Biomes.FROST: preload("res://assets/audio/frost.wav"),
	Biomes.KING: preload("res://assets/audio/ruins.wav"),
	&"boss": preload("res://assets/audio/boss.wav"),
	&"ending": preload("res://assets/audio/ending.wav"),
}
const AIR := {
	Biomes.WOODS: preload("res://assets/audio/woods_air.wav"),
	Biomes.WASTES: preload("res://assets/audio/wastes_air.wav"),
	Biomes.FROST: preload("res://assets/audio/frost_air.wav"),
	Biomes.KING: preload("res://assets/audio/ruins_air.wav"),
	&"rain": preload("res://assets/audio/rain.wav"),
	&"snow": preload("res://assets/audio/snow.wav"),
	&"sand": preload("res://assets/audio/sand.wav"),
	&"outlook": preload("res://assets/audio/storm_outlook.wav"),
}
const CUES := {
	&"warning": preload("res://assets/audio/warning.wav"),
	&"meteor_countdown": preload("res://assets/audio/meteor_countdown.wav"),
	&"horn": preload("res://assets/audio/horn.wav"),
	&"tornado_warning": preload("res://assets/audio/horn.wav"),
	&"impact": preload("res://assets/audio/impact.wav"),
	&"thunder": preload("res://assets/audio/thunder.wav"),
	&"thunder_warning": preload("res://assets/audio/thunder_warning.wav"),
	&"blizzard_warning": preload("res://assets/audio/blizzard_warning.wav"),
	&"flood_warning": preload("res://assets/audio/flood_warning.wav"),
	&"acid_warning": preload("res://assets/audio/acid_warning.wav"),
	&"quake_warning": preload("res://assets/audio/quake_warning.wav"),
	&"quake": preload("res://assets/audio/quake.wav"),
	&"ice": preload("res://assets/audio/ice.wav"),
	&"roar": preload("res://assets/audio/roar.wav"),
	&"hurt": preload("res://assets/audio/hurt.wav"),
	&"pickup": preload("res://assets/audio/pickup.wav"),
	&"upgrade": preload("res://assets/audio/upgrade.wav"),
	&"coin": preload("res://assets/audio/coin.wav"),
	&"ending_chime": preload("res://assets/audio/ending_chime.wav"),
}
const BUSES := [&"Music", &"Ambience", &"Effects"]
const LEVELS := ["正常", "轻声", "静音"]
const POOL_SIZE := 10
enum CuePriority { ROUTINE, MILESTONE, WARNING }
const WARNINGS := [&"warning", &"meteor_countdown", &"thunder_warning", &"blizzard_warning", &"flood_warning", &"acid_warning", &"quake_warning", &"tornado_warning"]
const MILESTONES := [&"horn", &"roar", &"upgrade", &"ending_chime"]
static var settings_path := "user://audio.cfg"
static var _applied_settings_path := ""
static var _applied_level := 0

class Layers:
	var players: Array[AudioStreamPlayer] = []
	var index := 0
	var selection: StringName = &""
	var fade: Tween

var _music := Layers.new()
var _air := Layers.new()
var _pool: Array[AudioStreamPlayer] = []
var _cue_priorities := PackedInt32Array()
var _cue_order := PackedInt64Array()
var _cue_serial := 0
var _last_cue: Dictionary = {}
var _loop_cache: Dictionary[AudioStreamWAV, AudioStreamWAV] = {}
var _biome := Biomes.WOODS
var _output := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_output = DisplayServer.get_name() != "headless"
	_apply_level(level())
	for _i in range(2):
		_music.players.append(_player(BUSES[0]))
		_air.players.append(_player(BUSES[1]))
	for _i in range(POOL_SIZE):
		_pool.append(_player(BUSES[2]))
	_cue_priorities.resize(POOL_SIZE)
	_cue_order.resize(POOL_SIZE)


static func level() -> int:
	if _applied_settings_path == settings_path:
		return _applied_level
	return _saved_level(_load_settings())


static func _load_settings() -> ConfigFile:
	var file := ConfigFile.new()
	if FileAccess.file_exists(settings_path) and file.load(settings_path) != OK:
		file.clear()
	return file


static func _saved_level(file: ConfigFile) -> int:
	var stored: Variant = file.get_value("sound", "level", 0)
	return stored if stored is int and stored >= 0 and stored < LEVELS.size() else 0


static func cycle_level() -> String:
	var file := _load_settings()
	var current := _applied_level if _applied_settings_path == settings_path else _saved_level(file)
	var next := (current + 1) % LEVELS.size()
	var temporary := settings_path + ".tmp"
	if DirAccess.dir_exists_absolute(settings_path) or DirAccess.dir_exists_absolute(temporary):
		return LEVELS[current]
	file.set_value("sound", "level", next)
	if file.save(temporary) != OK or FileAccess.get_file_as_string(temporary) != file.encode_to_text() \
			or DirAccess.rename_absolute(temporary, settings_path) != OK:
		if FileAccess.file_exists(temporary):
			DirAccess.remove_absolute(temporary)
		return LEVELS[current]
	_apply_level(next)
	return LEVELS[next]


static func _apply_level(value: int) -> void:
	_applied_settings_path = settings_path
	_applied_level = value
	for i in range(BUSES.size()):
		var bus := AudioServer.get_bus_index(BUSES[i])
		if bus == -1:
			bus = AudioServer.bus_count
			AudioServer.add_bus()
			AudioServer.set_bus_name(bus, BUSES[i])
		AudioServer.set_bus_mute(bus, value == 2)
		var base: float = [-11.0, -17.0, -8.0][i]
		AudioServer.set_bus_volume_db(bus, base - (12.0 if value == 1 else 0.0))


func start_map(biome: StringName) -> void:
	_biome = biome
	set_boss(false)
	set_weather(&"")


func set_boss(active: bool) -> void:
	var key := &"boss" if active else _biome
	_mix(_music, key, MUSIC[key], 0.7)


func set_weather(kind: StringName) -> void:
	var key := kind if AIR.has(kind) else _biome
	_mix(_air, key, AIR[key], 4.0 if key == &"outlook" else 0.35)


func ending() -> void:
	_mix(_music, &"ending", MUSIC[&"ending"], 0.6)
	_mix(_air, &"silent", null, 0.35)
	cue(&"ending_chime")


func cue(id: StringName) -> void:
	if not _output or not CUES.has(id):
		return
	var now := Time.get_ticks_msec()
	var interval := 650 if id in [&"warning", &"horn", &"tornado_warning", &"roar", &"acid_warning"] else 95
	if now - int(_last_cue.get(id, -100000)) < interval:
		return
	var priority := CuePriority.WARNING if id in WARNINGS else (CuePriority.MILESTONE if id in MILESTONES else CuePriority.ROUTINE)
	var slot := _cue_slot(priority)
	if slot < 0:
		return
	var target := _pool[slot]
	target.stop()
	_cue_serial += 1
	_cue_priorities[slot] = priority
	_cue_order[slot] = _cue_serial
	_last_cue[id] = now
	target.stream = CUES[id]
	target.play()


func _cue_slot(priority: int) -> int:
	var victim := -1
	for i in range(1 if priority == CuePriority.ROUTINE else 0, _pool.size()):
		if not _pool[i].playing:
			return i
		var current := _cue_priorities[i]
		if current >= priority:
			continue
		if victim < 0 or current < _cue_priorities[victim] or (current == _cue_priorities[victim] and _cue_order[i] < _cue_order[victim]):
			victim = i
	return victim


func _player(bus: StringName) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = bus
	add_child(player)
	return player


func _mix(layer: Layers, key: StringName, stream: AudioStreamWAV, seconds: float) -> void:
	if layer.selection == key:
		return
	layer.selection = key
	if not _output:
		return
	if layer.fade != null and layer.fade.is_valid():
		layer.fade.kill()
	var previous := layer.players[layer.index]
	layer.index = 1 - layer.index
	var next := layer.players[layer.index]
	if stream == null:
		next.stop()
	else:
		# Music and ambience use the same biome IDs but are different streams.
		var loop := _loop_cache.get(stream) as AudioStreamWAV
		if loop == null:
			loop = stream.duplicate() as AudioStreamWAV
			loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
			loop.loop_end = roundi(loop.get_length() * loop.mix_rate)
			_loop_cache[stream] = loop
		# Reversing a fade can reuse the still-playing outgoing stream.
		if next.stream != loop or not next.playing:
			next.stop()
			next.stream = loop
			next.volume_db = -45.0 if previous.playing else 0.0
			next.play()
	layer.fade = create_tween().set_parallel(true)
	layer.fade.tween_property(previous, "volume_db", -48.0, seconds)
	if stream != null:
		layer.fade.tween_property(next, "volume_db", 0.0, seconds)
	layer.fade.chain().tween_callback(previous.stop)


func _exit_tree() -> void:
	for layer in [_music, _air]:
		if layer.fade != null and layer.fade.is_valid():
			layer.fade.kill()
	for player in _music.players + _air.players + _pool:
		if is_instance_valid(player):
			player.stop()
			player.stream = null
