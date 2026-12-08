extends RefCounted

const FIRST_OUTLOOK := 150.0
const FIRST_IMPACT := 180.0
const GUIDE_SECONDS := 1.5
const GUIDE_COOLDOWN := 45.0
const GUIDE_DISTANCE := 5.0
const PREVIEW_SECONDS := 3.0
const CLOCK_EPSILON := 0.0001
const METEOR := &"meteor"
const THUNDER := &"thunder"
const ACID := &"acid"
const MAGMA := &"magma"
const BLIZZARD := &"blizzard"
const QUAKE := &"quake"
const TORNADO := &"tornado"
const FLOOD := &"flood"
const NAMES := {METEOR: "陨石雨", THUNDER: "雷暴", ACID: "酸雨", MAGMA: "熔岩裂隙", BLIZZARD: "暴风雪", QUAKE: "地震", TORNADO: "龙卷风", FLOOD: "洪水"}

var _first: Array[StringName] = [METEOR, THUNDER]
var _pool: Array[StringName] = [METEOR, THUNDER, ACID]

var next_impact := FIRST_IMPACT
var next_kind := METEOR
var _previous_impact := 0.0
var _last_kind := &""
var _streak := 0
var guide_charge := 0.0
var guide_ready_at := 0.0
var guide_offset := Vector3.ZERO
var _guide_completed_at := -INF
var _guide_before_warning := Vector3.ZERO


func charge(delta: float, time: float, held: bool, direction: Vector3) -> void:
	if not held or time < guide_ready_at:
		guide_charge = 0.0
		return
	# A step can straddle the end of cooldown; only its ready portion can charge.
	guide_charge += minf(delta, time - guide_ready_at)
	if guide_charge + CLOCK_EPSILON >= GUIDE_SECONDS:
		var completed_at := time - maxf(0.0, guide_charge - GUIDE_SECONDS)
		var lock_at := warning_at() + CLOCK_EPSILON
		# A late completion must not replace an earlier direction already eligible for this warning.
		if completed_at > lock_at and _guide_completed_at <= lock_at:
			_guide_before_warning = guide_offset
		else:
			_guide_before_warning = Vector3.ZERO
		_guide_completed_at = completed_at
		guide_offset = direction.normalized() * GUIDE_DISTANCE
		guide_ready_at = completed_at + GUIDE_COOLDOWN
		guide_charge = 0.0


func should_warn(time: float) -> bool:
	return time + CLOCK_EPSILON >= warning_at()


func warning_at() -> float:
	return next_impact - warning_lead()


func first_outlook(time: float) -> bool:
	return time >= FIRST_OUTLOOK and time < FIRST_IMPACT


func warning_lead() -> float:
	return PREVIEW_SECONDS if next_kind == METEOR or next_kind == BLIZZARD or next_kind == FLOOD else 2.0


func configure(first: Array, pool: Array) -> void:
	_first.assign(first)
	_pool.assign(pool)


func pick_first(rng: RandomNumberGenerator) -> void:
	next_kind = _first[rng.randi_range(0, _first.size() - 1)]


func open_kind(kind: StringName) -> void:
	if kind not in _pool:
		_pool.append(kind)


func roll_successor(rng: RandomNumberGenerator, emitted := true) -> void:
	if emitted:
		if _last_kind == next_kind:
			_streak += 1
		else:
			_last_kind = next_kind
			_streak = 1
	var pool: Array[StringName] = _pool.duplicate()
	if pool.size() > 1 and _streak >= 2:
		pool.erase(_last_kind)
	next_kind = pool[rng.randi_range(0, pool.size() - 1)]


func take_offset(time: float, frequency_multiplier := 1.0, targeted := true) -> Vector3:
	var offset := Vector3.ZERO
	if targeted:
		if _guide_completed_at <= warning_at() + CLOCK_EPSILON:
			offset = guide_offset
			guide_offset = Vector3.ZERO
		else:
			offset = _guide_before_warning
	_guide_before_warning = Vector3.ZERO
	_previous_impact = next_impact
	next_impact += interval(time) / frequency_multiplier
	return offset


func buildup(time: float) -> float:
	if time < _previous_impact:
		return 1.0
	return clampf((time - _previous_impact) / maxf(0.001, next_impact - _previous_impact), 0.0, 1.0)


func interval(time: float) -> float:
	if time < 300.0:
		return 90.0
	if time < 600.0:
		return 70.0
	if time < 900.0:
		return 55.0
	if time < 1200.0:
		return 40.0
	return 30.0
