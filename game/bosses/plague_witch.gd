extends "res://game/boss_actor.gd"

const CAT := preload("res://assets/actors/witch-cat.svg")
const ART := preload("res://assets/actors/plague-witch.svg")
const RAT := preload("res://assets/actors/plague-rat.svg")
const Poison = preload("res://game/bosses/poison_bottle.gd")
const SPEED := 3.07
const RAT_LIMIT := 16
const BLINK_DISTANCE := 1.8
const AMBUSH_RADIUS := 1.95
const CURSE_PENALTY := 30
const BLINK_ANGLES := [0.0, PI / 6.0, -PI / 6.0, PI / 3.0, -PI / 3.0]

var _cat: Sprite3D
var _bottle_at: float
var _rats_at: float
var _blink_at := INF
var _fog_at := INF
var _ambush_at := INF
var _ambush: Telegraph
var _rats: Array[Part] = []


func setup(arena: Node) -> void:
	_arena = arena
	wear_portrait(ART, 4000, 0.078, 1.63)
	encounter_id = &"plague_witch"
	title = "瘟疫女巫"
	dust_reward = 150
	character_reward = &"veyl"
	chest_items.assign([RunBuild.MASK])
	collision_mask = 0
	_bottle_at = arena._time + 2.0
	_rats_at = arena._time + 4.0


func _ready() -> void:
	_cat = Sprite3D.new()
	_cat.texture = CAT
	_cat.billboard = StandardMaterial3D.BILLBOARD_ENABLED
	_cat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_cat.pixel_size = 0.031
	if _arena._art_preview != null:
		Painted.style_sprite(_cat, Painted.part(&"witch_cat"), 0.48)
	add_child(_cat)
	_cat.top_level = true
	# Place the cat on a reachable side of the player's current field.
	var origin: Vector3 = _arena._player.position
	var site: Vector3 = origin + Vector3(3.5, 0, 0)
	for i in range(8):
		var point := origin + Vector3.BACK.rotated(Vector3.UP, i * TAU / 8.0) * 4.25
		if not _arena._world.crowd_walls.contains(point) and not _arena._wall_between(origin, point):
			site = point
			break
	_cat.global_position = site.slide(Vector3.UP) + Vector3.UP * 0.27


func airborne() -> bool:
	return true


func incoming_limit(amount: int) -> int:
	return mini(amount, maxi(0, hp - 2000)) if phase == 1 else amount


func after_damage() -> void:
	if hp <= 0:
		for rat in _rats:
			rat.hp = 0
			_arena._enemies.erase(rat)
			rat.queue_free()
		_rats.clear()
		return
	if phase == 1 and hp <= 2000:
		phase = 2
		_blink_at = _arena._time + 3.0
		_fog_at = _arena._time + 1.0


func objective_hint() -> String:
	if ambush_warning(_arena._time) != null:
		return "闪现伏击 · 离开警示圈"
	return "毒雾持续掉血" if phase == 2 else ""


func ambush_warning(now: float) -> Telegraph:
	return _ambush if is_instance_valid(_ambush) and now < _ambush_at else null


func tick(delta: float, target: Vector3) -> void:
	if is_instance_valid(_cat) and not _cat.is_queued_for_deletion() and _cat.global_position.slide(Vector3.UP).distance_squared_to(target) < 0.72 * 0.72:
		_arena._journal.add("total.witch_cat")
		_arena._hud.show_notice("找到了女巫的黑猫", _arena._time)
		_cat.queue_free()
	_tick_rats(delta, target)
	var frozen: bool = _arena._time < frozen_until
	var can_act := not frozen and stun_time <= 0.0
	if phase == 2:
		if _arena._time >= _fog_at:
			_fog_at += 1.0
			_arena._hurt_player(4, null, &"witch_fog")
		if is_instance_valid(_ambush) and _arena._time >= _ambush_at:
			paint_release_at = _arena._time
			_arena._on_boss_hit(_ambush.global_position.slide(Vector3.UP), AMBUSH_RADIUS, 30, self, &"witch_ambush")
			clear_ground_attacks()
		if can_act and _arena._time >= _blink_at:
			_blink_behind(target)
	elif can_act:
		if _arena._time >= _rats_at:
			_summon_rats()
		if _arena._time >= _bottle_at:
			_throw_bottle(target)
	if frozen:
		advance(Vector3.ZERO, 0.0, delta)
		return
	var to := position.direction_to(target)
	var adjustment := clampf((position.distance_to(target) - 5.2) * 0.55, -1.15, 1.0)
	advance((to.cross(Vector3.UP) + to * adjustment).normalized(), SPEED, delta)


func _tick_rats(delta: float, target: Vector3) -> void:
	for rat in _rats:
		var can_attack: bool = rat.stun_time <= 0.0 and _arena._time >= rat.frozen_until
		var toward: Vector3 = _arena._steer(rat, rat.position.direction_to(target)) if can_attack else Vector3.ZERO
		rat.advance(toward, 5.5, delta)
		if (can_attack and rat.cooldown <= 0.0 and target.distance_squared_to(rat.position) < 0.56 * 0.56
			and not _arena._wall_between(rat.position, target)):
			rat.cooldown = 0.8
			_arena._hurt_player(5, rat)


func _summon_rats() -> void:
	_rats_at = _arena._time + 9.0
	var count := mini(mini(8, RAT_LIMIT - _rats.size()), _arena._ordinary_enemy_slots())
	for i in range(count):
		var angle := TAU * i / count + 0.42
		var offset := Vector3(cos(angle), 0, sin(angle)) * 1.45
		var at: Vector3 = _arena._open_wave_position(position, offset)
		var rat := Part.new()
		rat.setup(&"plague_rat", RAT, 5, 0.042, false)
		if _arena._art_preview != null:
			Painted.style_sprite(rat.sprite, Painted.part(&"plague_rat"), 0.42)
		rat.position = at.slide(Vector3.UP)
		rat.broken.connect(_on_rat_broken)
		_arena.add_child(rat)
		_arena._enemies.append(rat)
		_rats.append(rat)


func _on_rat_broken(rat: Node3D) -> void:
	_rats.erase(rat)


func _throw_bottle(target: Vector3) -> void:
	paint_release_at = _arena._time
	_bottle_at = _arena._time + 5.0
	var bottle := Poison.new()
	bottle.position = target
	bottle.configure(position + Vector3.UP * 1.55, _arena._time, _arena._art_preview != null)
	_arena.add_child(bottle)
	_arena._poison_bottles.append(bottle)


func clear_ground_attacks() -> void:
	if is_instance_valid(_ambush):
		_ambush.hide()
		_ambush.queue_free()
	_ambush = null


func _blink_behind(target: Vector3) -> void:
	_blink_at = _arena._time + 3.0
	var behind: Vector3 = -_arena._move_direction
	for angle: float in BLINK_ANGLES:
		var destination := (target + behind.rotated(Vector3.UP, angle) * BLINK_DISTANCE).slide(Vector3.UP)
		if _arena._world.crowd_walls.contains(destination) or _arena._wall_between(target, destination):
			continue
		_arena._show_spell_impact(position, Vector3.UP)
		position = destination
		_arena._show_spell_impact(position, Vector3.UP)
		_ambush = make_marker(position, AMBUSH_RADIUS, Color("#d1d782"))
		_ambush_at = _arena._time + 0.52
		return


func painted_telegraph(now: float) -> String:
	if ambush_warning(now) != null:
		return "瘟疫女巫 · 伏击｜离开毒圈"
	if phase == 1 and stun_time <= 0.0 and now >= frozen_until and now < _bottle_at and _bottle_at - now <= 0.36:
		return "瘟疫女巫 · 毒瓶｜保持移动"
	return ""
