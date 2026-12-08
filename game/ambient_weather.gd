extends RefCounted

const Biomes = preload("res://game/biomes.gd")
const CLEAR := &"clear"
const CLOUDY := &"cloudy"
const DRIZZLE := &"drizzle"
const FLURRY := &"flurry"
const DUST := &"dust"
const LOW_CLOUD := &"low_cloud"
const NAMES := {CLEAR: "晴", CLOUDY: "多云", DRIZZLE: "细雨", FLURRY: "飘雪", DUST: "扬尘", LOW_CLOUD: "低云"}
const LOCAL_WEATHER := {Biomes.WOODS: DRIZZLE, Biomes.WASTES: DUST, Biomes.FROST: FLURRY, Biomes.KING: LOW_CLOUD}
const CYCLE := 210.0
const CLOUD_IN := 60.0
const WEATHER_IN := 85.0
const WEATHER_OUT := 130.0
const CLEAR_IN := 145.0

var kind := CLEAR
var shade := 0.0
var precipitation := 0.0
var _muted_rain_cycle := -1


func advance(biome: StringName, elapsed: float) -> void:
	var cycle_time := fposmod(elapsed, CYCLE)
	shade = smoothstep(CLOUD_IN, CLOUD_IN + 6.0, cycle_time) * (1.0 - smoothstep(CLEAR_IN - 8.0, CLEAR_IN, cycle_time))
	precipitation = 0.0
	if cycle_time < CLOUD_IN or cycle_time >= CLEAR_IN:
		kind = CLEAR
		return
	kind = CLOUDY
	if cycle_time < WEATHER_IN or cycle_time >= WEATHER_OUT:
		return
	var local: StringName = LOCAL_WEATHER[biome]
	if local == DRIZZLE and _muted_rain_cycle == floori(elapsed / CYCLE):
		return
	kind = local
	var intensity := smoothstep(WEATHER_IN, WEATHER_IN + 4.0, cycle_time) * (1.0 - smoothstep(WEATHER_OUT - 5.0, WEATHER_OUT, cycle_time))
	if kind == LOW_CLOUD:
		shade += intensity * 0.45
	else:
		precipitation = intensity


func raining() -> bool:
	return kind == DRIZZLE


func raining_at(biome: StringName, elapsed: float) -> bool:
	if LOCAL_WEATHER[biome] != DRIZZLE or _muted_rain_cycle == floori(elapsed / CYCLE):
		return false
	var cycle_time := fposmod(elapsed, CYCLE)
	return cycle_time >= WEATHER_IN and cycle_time < WEATHER_OUT


func clear_rain(biome: StringName, elapsed: float) -> bool:
	if not raining():
		return false
	_muted_rain_cycle = floori(elapsed / CYCLE)
	advance(biome, elapsed)
	return true
