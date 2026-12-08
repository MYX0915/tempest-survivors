extends RefCounted

const Meta = preload("res://game/meta_progression.gd")
const Storm = preload("res://game/storm.gd")
const Characters = preload("res://game/characters.gd")
const Build = preload("res://game/run_build.gd")
const Actor = preload("res://game/actor.gd")
const Ring = preload("res://game/hazards/danger_ring.gd")
const SHADOW_STEP_DISTANCE := 3.0
const SHADOW_STEP_COOLDOWN := 6.0
const SHADOW_STEP_CONTACT_MARGIN := 0.001
const ECHO_DURATION := 1.0
const ECHO_TINT := Color(0.64, 0.46, 0.83, 0.55)

class Echo:
	var view: Sprite3D
	var center: Vector3
	var detonates: float

var id := Characters.MAUD
var data: Dictionary = Characters.DATA[Characters.MAUD]
var meta := Meta.new()
var _regen := 0.0
var _echo_at := 0.0
var _step_ready := 0.0
var _burst_at := 0.0
var _echoes: Array[Echo] = []
var _battle_effects: Node3D


func select(character: StringName) -> void:
	id = character
	data = Characters.DATA[id]


func apply_start(player: Actor, build: Build) -> void:
	player.max_hp = int(data["hp"]) + meta.rank(Meta.HP) * 10
	player.hp = player.max_hp
	player.sprite.texture = data["art"]
	build.weapons.clear()
	build.weapons[data["weapon"]] = 1
	build.character_luck = float(data["luck"]) + meta.rank(Meta.LUCK) * 0.05
	build.character_cdr = data["cdr"]


func disaster_duration() -> float:
	return (1.15 if id == Characters.MAUD else 1.0) * (1.0 + meta.rank(Meta.DURATION) * 0.10)


func disaster_damage() -> float:
	return (0.90 if id == Characters.MAUD else 1.0) * (1.0 - meta.rank(Meta.RESISTANCE) * 0.05)


func mitigate(amount: int) -> int:
	return maxi(1, roundi(amount * (1.0 - clampf((int(data["armor"]) + meta.rank(Meta.ARMOR)) * 0.01, 0.0, 0.40)))) if amount > 0 else 0


func attack_scale(arena: Node, weapon: StringName) -> float:
	var factor: float = data["attack"]
	if id == Characters.NYSSA and arena._rain_at(arena._player.position):
		factor *= 2.0
	elif id == Characters.KANE:
		if weapon == Build.FIRE:
			factor *= 1.25
		if arena._is_grounded(arena._player) and arena._in_meteor_fire(arena._player.position):
			factor *= 2.0
	if (weapon == Build.FIRE and meta.mastered(Storm.MAGMA)) or (weapon == Build.WATER and meta.mastered(Storm.FLOOD)):
		factor *= 1.05
	return factor * (1.0 + meta.rank(Meta.ATTACK) * 0.05)


func frost_reaction(arena: Node, attacker: Actor) -> void:
	if id != Characters.AISHA or not is_instance_valid(attacker) or attacker.hp <= 0:
		return
	if arena._accepts_spell_status(attacker) and arena._rng.randf() < 0.15:
		attacker.stun_time = maxf(attacker.stun_time, 1.0)
		attacker.frozen_until = maxf(attacker.frozen_until, arena._time + 1.0)


func shadow_step(arena: Node, heading: Vector3) -> bool:
	var player: Actor = arena._player
	if id != Characters.VEYL or arena._run_finished or arena._time < _step_ready or player.hp <= 0 or shadow_step_blocked(arena):
		return false
	var direction := heading.slide(Vector3.UP).normalized()
	if direction.is_zero_approx():
		return false
	var start := player.position
	player.move_and_collide(direction * SHADOW_STEP_DISTANCE, false, SHADOW_STEP_CONTACT_MARGIN)
	# Contact can nudge the body by the collision margin without a usable step.
	if (player.position - start).dot(direction) <= SHADOW_STEP_CONTACT_MARGIN:
		return false
	_step_ready = arena._time + SHADOW_STEP_COOLDOWN
	_echo_at = arena._time + 0.65
	_leave_echo(arena, player, start)
	return true


func shadow_step_left(time: float) -> float:
	return maxf(0.0, _step_ready - time)


func shadow_step_blocked(arena: Node) -> bool:
	var player: Actor = arena._player
	return player.stun_time > 0.0 or player.lift_time > 0.0 or arena._knockback_time > 0.0 or player.wind_throw_until > arena._time


func advance(arena: Node, delta: float) -> void:
	var player: Actor = arena._player
	if player.hp <= 0:
		return
	var burst_ready: bool = id == Characters.GARETH and player.hp < player.max_hp * 0.30 and arena._time >= _burst_at
	_tick_regen(arena, player, delta)
	if id == Characters.VEYL:
		_tick_echoes(arena, player)
	elif burst_ready:
		arena._journal.cast(arena._time)
		_burst_at = arena._time + 30.0
		_flash(arena, player.position, 2.55, Color("#ffe9ab"))
		arena._damage_area(player.position, 2.55, 60, Build.HOLY)
		if not arena._run_finished:
			arena._hud.show_notice("圣殿壁垒 · 圣光爆炸", arena._time)


func clear_battle_effects() -> void:
	_echoes.clear()
	if is_instance_valid(_battle_effects):
		_battle_effects.hide()
		_battle_effects.queue_free()
		_battle_effects = null


func _effects_parent(arena: Node) -> Node3D:
	if _battle_effects == null:
		_battle_effects = Node3D.new()
		arena.add_child(_battle_effects)
	return _battle_effects


func _tick_regen(arena: Node, player: Actor, delta: float) -> void:
	if player.hp >= player.max_hp:
		_regen = 0.0
		return
	var rate: float = data["regen"]
	if id == Characters.NYSSA and arena._is_grounded(player) and arena._is_water_at(player.position):
		rate += 0.02
	_regen += (player.max_hp * rate + meta.rank(Meta.REGEN) * 0.5) * delta
	var gain := floori(_regen + 0.00001)
	_regen -= gain
	player.hp = mini(player.max_hp, player.hp + gain)


func _tick_echoes(arena: Node, player: Actor) -> void:
	for i in range(_echoes.size() - 1, -1, -1):
		var echo := _echoes[i]
		if arena._time >= echo.detonates:
			_echoes.remove_at(i)
			echo.view.hide()
			echo.view.queue_free()
			_flash(arena, echo.center, 1.75, Color("#c98be4"))
			var amount: int = maxi(1, roundi(arena._build.weapon_damage(Build.CURSE) * 0.50))
			arena._damage_area(echo.center, 1.75, amount, Build.CURSE)
			if arena._run_finished:
				return
		else:
			var fraction := clampf((echo.detonates - arena._time) / ECHO_DURATION, 0.0, 1.0)
			echo.view.modulate.a = lerpf(0.28, ECHO_TINT.a, fraction)
	if not arena._run_finished and player.get_real_velocity().length_squared() > 0.36 and arena._time >= _echo_at:
		_echo_at = arena._time + 0.65
		_leave_echo(arena, player, player.position)


func _leave_echo(arena: Node, player: Actor, at: Vector3) -> void:
	var echo := Echo.new()
	echo.center = at
	echo.detonates = arena._time + ECHO_DURATION
	echo.view = player.sprite.duplicate() as Sprite3D
	echo.view.modulate = ECHO_TINT
	echo.view.render_priority = 7
	echo.view.position += at
	# The player uses the HUD silhouette and hides its source Sprite3D.
	echo.view.show()
	_effects_parent(arena).add_child(echo.view)
	_echoes.append(echo)


func _flash(arena: Node, at: Vector3, radius: float, tint: Color) -> void:
	var ring := Ring.new()
	ring.configure(radius, tint)
	ring.position = at + Vector3.UP * 0.055
	_effects_parent(arena).add_child(ring)
	arena._show_spell_impact(at, Vector3.UP)
	arena.get_tree().create_timer(0.22, false, true).timeout.connect(ring.queue_free)
