extends "res://game/boss_actor.gd"

const ART := preload("res://assets/actors/earth-colossus.svg")
const CORE_ART := preload("res://assets/actors/wrath-element.svg")
const Storm = preload("res://game/storm.gd")
const ColossusRock = preload("res://game/bosses/colossus_rock.gd")
const STOMP_WAVE_SECONDS := 0.34

var _stomp_at: float
var _quake_at: float
var _rock_at := INF
var _impact_at := INF
var _marker: Telegraph
var _strike_center: Vector3
var _strike_radius := 0.0
var _shell: Sprite3D
var _rock: ColossusRock
var _stomp_wave: Telegraph
var _stomp_wave_at := 0.0
var _trolls_pending := false


func setup(arena: Node) -> void:
	_arena = arena
	wear_portrait(ART, 3000, 0.088, 1.62)
	encounter_id = &"earth_colossus"
	title = "地震巨像"
	chest_items.assign([RunBuild.TATTOO])
	_stomp_at = arena._time + 8.0
	_quake_at = arena._time + 4.0


func incoming_limit(amount: int) -> int:
	return mini(amount, maxi(0, hp - 1500)) if phase == 1 else amount * 2


func after_damage() -> void:
	if phase != 1 or hp > 1500:
		return
	phase = 2
	_clear_strike()
	_rock_at = _arena._time + 2.2
	_shell = sprite.duplicate() as Sprite3D
	_shell.modulate = Color("#806c5b")
	add_child(_shell)
	sprite.texture = CORE_ART
	sprite.pixel_size = 0.036
	if _arena._art_preview != null:
		Painted.style_sprite(sprite, Painted.part(&"wrath_element"), 0.82)
	sprite.position.z = 0.05
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	sprite.render_priority = 2
	sprite.no_depth_test = true
	base_tint = Color("#fff0a0")
	set_sprite_height(1.36)
	_trolls_pending = true
	if not _is_controlled():
		_summon_phase_trolls()


func _summon_phase_trolls() -> void:
	_trolls_pending = false
	for x in [-1.4, 1.4]:
		_arena._spawn(&"troll", _arena._open_wave_position(position, Vector3(x, 0, 0.0)))


func _is_controlled() -> bool:
	return _arena._time < frozen_until or not is_zero_approx(stun_time)


func objective_hint() -> String:
	if impact_warning(_arena._time) != null:
		return "重踏预警：移到圈外" if phase == 1 else "抛岩预警：离开落点"
	return "核心外露：受到双倍伤害" if phase == 2 else ""


func impact_warning(now: float) -> Telegraph:
	if is_instance_valid(_rock):
		return _rock.warning(now)
	return _marker if now < _impact_at and is_instance_valid(_marker) else null


func tick(delta: float, target: Vector3) -> void:
	_update_stomp_wave()
	var controlled := _is_controlled()
	if is_instance_valid(_rock):
		advance(Vector3.ZERO, 0.0, delta)
		if _rock.advance(_arena):
			_rock = null
		return
	if is_instance_valid(_marker):
		advance(Vector3.ZERO, 0.0, delta)
		if controlled:
			_clear_strike()
			return
		if _arena._time >= _impact_at:
			_impact_stomp()
		return
	if controlled:
		advance(Vector3.ZERO, 0.0, delta)
		return
	if _trolls_pending:
		_summon_phase_trolls()
	if phase == 1:
		if _arena._time >= _quake_at:
			_quake_at = _arena._time + 14.0
			_arena._regional_weather.start(_arena, Storm.QUAKE, position, false, true)
		if _arena._time >= _stomp_at:
			_stomp_at = _arena._time + 8.0
			_warn(position, 3.0, 0.85)
			return
	elif _arena._time >= _rock_at:
		paint_release_at = _arena._time
		_rock_at = _arena._time + 5.5
		_rock = _arena._throw_colossus_rock(self, position + Vector3.UP * 2.2, target)
		return
	var toward: Vector3 = _arena._steer(self, position.direction_to(target))
	var distance := position.distance_to(target)
	advance(toward if distance > 1.1 else Vector3.ZERO, 1.65, delta)
	if cooldown <= 0.0 and distance <= 1.35 and not _arena._wall_between(position, target):
		cooldown = 1.65
		_arena._on_boss_hit(position, 1.35, 40, self)


func _warn(at: Vector3, radius: float, delay: float) -> void:
	_strike_center = at
	_strike_radius = radius
	_impact_at = _arena._time + delay
	_marker = make_marker(at, radius, Color("#efbe78"))


func _impact_stomp() -> void:
	paint_release_at = _arena._time
	_arena._sound.cue(&"impact")
	_arena._shake_until = maxf(_arena._shake_until, _arena._time + 0.23)
	_arena._show_spell_impact(_strike_center, Vector3.UP)
	_stomp_wave = make_marker(_strike_center, _strike_radius, Color.WHITE)
	_stomp_wave.name = "StompWave"
	_stomp_wave.material_override.render_priority = 6
	_stomp_wave_at = _arena._time
	_update_stomp_wave()
	_arena._on_boss_hit(_strike_center, _strike_radius, 40, self, &"colossus_stomp")
	_clear_strike()


func _update_stomp_wave() -> void:
	if not is_instance_valid(_stomp_wave):
		return
	var elapsed: float = _arena._time - _stomp_wave_at
	if elapsed >= STOMP_WAVE_SECONDS:
		_clear_stomp_wave()
		return
	var progress := elapsed / STOMP_WAVE_SECONDS
	var expansion := lerpf(0.32, 1.0, 1.0 - pow(1.0 - progress, 2.0))
	_stomp_wave.scale = Vector3(expansion, 1.0, expansion)
	_stomp_wave.set_tint(Color(1.0, 0.77, 0.50, 0.9 * (1.0 - progress)))


func _clear_strike() -> void:
	if is_instance_valid(_marker):
		_marker.hide()
		_marker.queue_free()
	_marker = null


func _clear_stomp_wave() -> void:
	if is_instance_valid(_stomp_wave):
		_stomp_wave.hide()
		_stomp_wave.queue_free()
	_stomp_wave = null


func clear_ground_attacks() -> void:
	_clear_strike()
	_clear_stomp_wave()


func painted_telegraph(now: float) -> String:
	if is_instance_valid(_marker) and now < _impact_at:
		return "地震巨像 · 重踏｜离开震圈"
	if is_instance_valid(_rock) and _rock.warning(now) != null:
		return "地震巨像 · 抛岩｜离开落点"
	if phase == 1 and not _is_controlled() and now < _quake_at and _quake_at - now <= 0.36:
		return "地震巨像 · 地震｜避开裂隙"
	return ""
