extends SceneTree

const Actor = preload("res://game/actor.gd")
const BossActor = preload("res://game/boss_actor.gd")
const Biomes = preload("res://game/biomes.gd")
const Characters = preload("res://game/characters.gd")
const CharacterTraits = preload("res://game/character_traits.gd")
const Build = preload("res://game/run_build.gd")
const Profile = preload("res://game/profile.gd")
const Meta = preload("res://game/meta_progression.gd")
const Daily = preload("res://game/daily_challenge.gd")
const Expedition = preload("res://game/expedition.gd")
const Storm = preload("res://game/storm.gd")
const Economy = preload("res://game/run_economy.gd")
const Wrath = preload("res://game/wild_wrath.gd")
const Director = preload("res://game/enemy_director.gd")
const Colossus = preload("res://game/bosses/earth_colossus.gd")
const Dragon = preload("res://game/bosses/storm_dragon.gd")
const Demon = preload("res://game/bosses/scorch_demon.gd")
const Witch = preload("res://game/bosses/plague_witch.gd")
const Poison = preload("res://game/bosses/poison_bottle.gd")
const GargoyleLord = preload("res://game/gargoyle_lord.gd")
const Terrain = preload("res://game/terrain_rules.gd")

const UPGRADES: Array[StringName] = [&"upgrade_1", &"upgrade_2", &"upgrade_3"]
const AXES: Array[Vector3] = [Vector3.ZERO, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK, Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(-1, 0, 1), Vector3(1, 0, 1)]
const WITCH_RECORD := "seen.boss.plague_witch"
const DAMAGE_WINDOW_SECONDS := 60
const XP_CHECKPOINTS := [60, 600, 1200]
const WEAPON_PROBE_AT := 540.0
const WEAPON_PROBE_END := 600
const TERMINAL_WINDOW_END := 1200
const TRACE_RANGE := 8.2
const EXPEDITION_MODES := ["standard", "rush", "abyss"]
const MAX_OTHER_SECONDS := 1800
const MAX_STANDARD_SECONDS := 3600
const EXPECTED_ABYSS_BOUNTY := 3000
const EXPECTED_ABYSS_BOUNTY_KILLS := 5000
const EXPECTED_RICH_GOLD := 5000
enum TargetState { OPEN, COVERED, EMPTY }

class EarlyCountBuild extends "res://game/run_build.gd":
	func shot_count(id: StringName, rank := 0) -> int:
		var base := super.shot_count(id, 1)
		var cap := super.shot_count(id, WEAPON_CAP)
		var level_at_rank: int = rank if rank > 0 else weapons.get(id, 1)
		if level_at_rank <= 1 or level_at_rank >= WEAPON_CAP or cap - base < 2:
			return super.shot_count(id, rank)
		var fraction := float(level_at_rank - 2) / float(WEAPON_CAP - 3)
		return base + 1 + roundi((cap - base - 2) * fraction)

class HealthWindow:
	var opening := 0
	var admitted := 0
	var restored := 0
	var withdrawn := 0
	var damage := 0
	var known: Dictionary[int, int] = {}

	func begin(enemies: Array) -> void:
		for enemy: Actor in enemies:
			if enemy.hp > 0:
				known[enemy.combat_id()] = enemy.hp
				opening += enemy.hp

	func observe(id: int, hp: int) -> void:
		if not known.has(id):
			admitted += hp
		else:
			var change := hp - known[id]
			restored += maxi(0, change)
			withdrawn += maxi(0, -change)
		known[id] = hp

	func hit(id: int, before: int, after: int) -> void:
		observe(id, before)
		damage += before - after
		known[id] = after

	func sync(enemies: Array) -> void:
		var live: Dictionary[int, bool] = {}
		for enemy: Actor in enemies:
			if enemy.hp > 0:
				var id := enemy.combat_id()
				live[id] = true
				observe(id, enemy.hp)
		for id: int in known.keys():
			if not live.has(id):
				withdrawn += known[id]
				known.erase(id)

	func remaining() -> int:
		var amount := 0
		for hp: int in known.values():
			amount += hp
		return amount

class ObservedArena extends "res://game/arena.gd":
	# Effective damage by window end: weapon, disaster, other.
	var damage_windows: Dictionary[int, Vector3i] = {}
	var trace_weapon_damage := false
	var target_window_end := WEAPON_PROBE_END
	var weapon_window_hits: Dictionary[StringName, Vector2i] = {}
	var progress_trace_until := 0
	var trace_xp := false
	var xp_dropped := 0
	var xp_picked := 0
	var trace_mastery := false
	var mastery_kills: Dictionary[StringName, int] = {}
	var observed_evolutions: Array[StringName] = []
	var trace_passive_collection := false
	var passive_discards := 0
	var trace_health := false
	var health_window_end := WEAPON_PROBE_END
	var health_window: HealthWindow
	var bounty_payment_calls := 0
	var bounty_paid_before_settlement := false

	func _credit_coins(base: int) -> int:
		if base == EXPECTED_ABYSS_BOUNTY:
			bounty_payment_calls += 1
			bounty_paid_before_settlement = bounty_paid_before_settlement or not _run_finished
		return super._credit_coins(base)

	func _physics_process(delta: float) -> void:
		super._physics_process(delta)
		_sync_health_window()

	func _tick_player(delta: float, terrain_tick := false) -> void:
		if trace_health and health_window == null and _time >= health_window_end - DAMAGE_WINDOW_SECONDS and _time < health_window_end:
			# Deferred weather from the preceding step has run; this step's attacks have not.
			health_window = HealthWindow.new()
			health_window.begin(_enemies)
		super._tick_player(delta, terrain_tick)

	func _tick_storm(delta: float) -> void:
		super._tick_storm(delta)
		_sync_health_window()

	func _sync_health_window() -> void:
		if health_window != null and _time < health_window_end:
			health_window.sync(_enemies)

	func _defeat(enemy: Actor) -> void:
		if trace_xp:
			# Count the expected reward before any gem is allocated or banked.
			if enemy is BossActor:
				xp_dropped += 60
			elif enemy is WrathElement:
				xp_dropped += 10
			elif not enemy is EncounterPart:
				xp_dropped += enemy.xp_reward
		super._defeat(enemy)

	func _start_scheduled_disaster() -> void:
		var kind := _storm.next_kind
		var impact := _storm.next_impact
		var suppressed := bool(call("_natural_slot_busy", kind)) if has_method("_natural_slot_busy") else _has_disaster(kind)
		var pending := _storm.guide_offset
		var guides := int(_journal.values.get("total.guides", 0))
		super._start_scheduled_disaster()
		print("EVENT natural_warning=%.2f kind=%s planned_impact=%.2f next_impact=%.2f suppressed=%s" % [
			_time, kind, impact, _storm.next_impact, suppressed,
		])
		if int(_journal.values.get("total.guides", 0)) > guides:
			print("EVENT guide_applied=%.2f kind=%s dx=%.2f dz=%.2f" % [_time, kind, pending.x, pending.z])

	func _schedule_rain_rite() -> void:
		var previous := _ritual_index
		super._schedule_rain_rite()
		if _ritual_index > previous:
			print("EVENT rain_rite=%.2f index=%d radius=%.1f" % [_time, _ritual_index, _ritual_rain.radius])

	func _hurt_player(amount: int, attacker: Actor = null, source: StringName = &"") -> int:
		var before := _player.hp
		var dealt := super._hurt_player(amount, attacker, source)
		if dealt > 0 and _tracing_progress():
			_trace_player_damage(before, false)
		return dealt

	func _apply_disaster_damage(damage: int, kind: StringName = &"", source: StringName = &"") -> void:
		var before := _player.hp
		super._apply_disaster_damage(damage, kind, source)
		if _player.hp < before and _tracing_progress():
			_trace_player_damage(before, true)

	func _trace_player_damage(before: int, disaster: bool) -> void:
		_progress_event("injury", {"source": _journal.last_hit, "disaster": disaster,
			"x": snappedf(_player.position.x, 0.001), "z": snappedf(_player.position.z, 0.001),
			"before": before, "after": _player.hp})

	func _apply_enemy_damage(enemy: Actor, damage: int, hazard: StringName = &"", weapon: StringName = &"", hit_cap := 0) -> void:
		var edge := (floori(_time / DAMAGE_WINDOW_SECONDS) + 1) * DAMAGE_WINDOW_SECONDS
		var hp := enemy.hp
		var tracing := _tracing_progress()
		var at := enemy.position if tracing else Vector3.ZERO
		super._apply_enemy_damage(enemy, damage, hazard, weapon, hit_cap)
		if health_window != null and edge == health_window_end:
			health_window.hit(enemy.combat_id(), hp, enemy.hp)
		if enemy.hp >= hp:
			return
		if trace_mastery and enemy.hp <= 0 and Meta.CODEX.has(hazard):
			mastery_kills[hazard] = mastery_kills.get(hazard, 0) + 1
		var channel := 1 if hazard != &"" else (0 if weapon != &"" else 2)
		var totals: Vector3i = damage_windows.get(edge, Vector3i.ZERO)
		totals[channel] += hp - enemy.hp
		damage_windows[edge] = totals
		if trace_weapon_damage and edge == target_window_end and channel == 0:
			var hits: Vector2i = weapon_window_hits.get(weapon, Vector2i.ZERO)
			weapon_window_hits[weapon] = hits + Vector2i(hp - enemy.hp, 1)
		if tracing:
			_progress_event("hit", {"weapon": weapon, "hazard": hazard, "target": enemy.kind,
				"x": snappedf(at.x, 0.001), "z": snappedf(at.z, 0.001), "before": hp, "after": enemy.hp, "kills": _kills})

	func _award_xp(amount: int) -> void:
		var before := _build.total_xp
		super._award_xp(amount)
		if trace_xp:
			xp_picked += amount
		if _tracing_progress() and _build.total_xp > before:
			_progress_event("xp", {"gained": _build.total_xp - before, "xp": _build.total_xp,
				"kills": _kills, "level": _build.level, "offers": _build.choices})

	func print_xp_trace(point: String) -> bool:
		var visible := 0
		var cached := 0
		var near := 0
		var blocked := 0
		var goal := _player.position + Vector3.UP * 0.24
		var reach := _xp_pickup_reach()
		var reach_squared := reach * reach
		for orb in _orbs:
			var amount := int(orb.get_meta("xp"))
			visible += amount
			if orb.position.distance_squared_to(goal) < reach_squared:
				near += amount
				if not orb.has_meta("magnetized") and _wall_ray(orb.position, goal):
					blocked += amount
		for cell in _xp_cache._cells.values():
			for gem: Vector4 in cell:
				var amount := int(gem.w)
				cached += amount
				var at := Vector3(gem.x, gem.y, gem.z)
				if at.distance_squared_to(_player.position) < reach_squared:
					near += amount
					if not _xp_path_open(at, goal):
						blocked += amount
		print("XP_TRACE point=%s dropped=%d picked=%d credited=%d visible=%d cached=%d near=%d blocked=%d" % [
			point, xp_dropped, xp_picked, _build.total_xp, visible, cached, near, blocked,
		])
		return (xp_dropped == xp_picked + visible + cached
			and _build.total_xp >= xp_picked and _build.total_xp <= xp_picked * 2)

	func _choose_upgrade(index: int) -> void:
		if not _tracing_progress() or index < 0 or index >= _build.choices.size() or _player.hp <= 0:
			super._choose_upgrade(index)
			return
		var offers := _build.choices.duplicate()
		var level := _build.level
		super._choose_upgrade(index)
		_progress_event("choice", {"offers": offers, "picked": offers[index], "level": level, "xp": _build.total_xp})

	func _tracing_progress() -> bool:
		return progress_trace_until > 0 and _time < progress_trace_until

	func _progress_event(kind: String, fields: Dictionary) -> void:
		fields["kind"] = kind
		fields["time"] = snappedf(_time, 0.000001)
		fields["frame"] = Engine.get_physics_frames()
		print("PROGRESS ", JSON.stringify(fields))

	func _announce_evolution(previous: Array[StringName]) -> void:
		super._announce_evolution(previous)
		for id in _current_evolutions():
			if id not in previous:
				if id not in observed_evolutions:
					observed_evolutions.append(id)
				print("EVENT evolution=%.2f weapon=%s level=%d" % [_time, id, _build.level])

	func _discard_passive(index: int) -> bool:
		var changed := super._discard_passive(index)
		if trace_passive_collection and changed:
			passive_discards += 1
		return changed

var arena: Node
var _next_sample := DAMAGE_WINDOW_SECONDS
var _direction := Vector3.ZERO
var _frames := 0
var _choices := 0
var _guide_enabled := true
var _guide_until := 0.0
var _last_chunk := Vector2i.ZERO
var _crossings := 0
var _first_merchant := 0
var _first_hazard := ""
var _boss_phases: Dictionary[StringName, int] = {}
var _elements_defeated := 0
var _peak_enemies := 0
var _held: Dictionary = {}
var _profile_path: String
var _career_mode := false
var _starting_profile: Profile
var _starting_mode_records: Dictionary = {}
var _daily_day := ""
var _upgrade_path := "default"
var _evolution_target := &""
var _solo_weapon := false
var _collect_passives := false
var _passives_seen: Dictionary[StringName, bool] = {}
var _discard_frame := -2
var _discard_slot := -1
var _merchant_policy := "chance"
var _last_xp_purchase_until := 0.0
var _escape_after_clear := false
var _saw_abyss_clear := false
var _weapon_probe := "off"
var _weapon_probe_applied := false
var _trace_targets := false
var _trace_weapon_stats := false
var _xp_trace_valid := true
var _trace_state := TargetState.EMPTY
var _trace_at := -INF
var _trace_time := PackedFloat64Array([0.0, 0.0, 0.0])
var _trace_loadout: Array[StringName] = []
var _trace_equipped: Dictionary[StringName, float] = {}
var _read_wrath_cues := false
var _read_enemy_cues := false
var _read_dive_cues := false
var _read_dragon_cues := false
var _read_scorch_cues := false
var _duel_witch := false
var _seek_recovery := false
var _dodge_with_shadow_step := false
var _last_shadow_step_ready_at := 0.0
var _ritual_mode := "ignore"
var _observed_ritual := 0
var _ritual_open := false
var _witch_gate_seen := false
var _witch_kill_seen := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var options := _options()
	var mode := String(options.get("mode", "standard"))
	if mode not in EXPEDITION_MODES:
		printerr("FAIL: unknown expedition mode: ", mode)
		quit(2)
		return
	var biome := StringName(options.get("biome", "woods"))
	var hero := StringName(options.get("hero", Characters.MAUD))
	var seed_value := int(options.get("seed", "71342"))
	if options.has("daily"):
		_daily_day = String(options["daily"])
		if not _valid_daily_route(options):
			printerr("FAIL: daily replay requires a career directory and valid ISO date; map, seed, hero and mode are fixed")
			quit(2)
			return
		biome = Daily.map_for(_daily_day)
		seed_value = Daily.seed_for(_daily_day)
	var seconds := String(options.get("seconds", "1800" if mode == "abyss" else "1500"))
	var limit := int(seconds)
	var max_limit := MAX_STANDARD_SECONDS if mode == "standard" and _daily_day.is_empty() else MAX_OTHER_SECONDS
	if not seconds.is_valid_int() or limit < 1 or limit > max_limit:
		printerr("FAIL: --seconds must be an integer between 1 and %d for this route" % max_limit)
		quit(2)
		return
	var trace_seconds := String(options.get("progress-trace", "0"))
	if not trace_seconds.is_valid_int() or int(trace_seconds) < 0 or int(trace_seconds) > limit:
		printerr("FAIL: --progress-trace must be an integer between 0 and the replay duration")
		quit(2)
		return
	var policy := String(options.get("policy", "scout"))
	var upgrade_path := String(options.get("upgrade-path", "default"))
	var merchant_policy := String(options.get("merchant", "chance"))
	var wrath_cues := String(options.get("wrath-cues", "ignore"))
	var enemy_cues := String(options.get("enemy-cues", "ignore"))
	var dive_cues := String(options.get("dive-cues", "ignore"))
	var dragon_cues := String(options.get("dragon-cues", "ignore"))
	var scorch_cues := String(options.get("scorch-cues", "ignore"))
	var witch_policy := String(options.get("witch", "ignore"))
	var landmarks := String(options.get("landmarks", "ignore"))
	var shadow_step := String(options.get("shadow-step", "ignore"))
	var guide := String(options.get("guide", "auto"))
	if guide not in ["auto", "off"]:
		printerr("FAIL: --guide must be auto or off")
		quit(2)
		return
	_guide_enabled = guide == "auto"
	var after_clear := String(options.get("abyss-after-clear", "default"))
	if after_clear not in ["default", "escape"] or (after_clear == "escape" and (mode != "abyss" or policy == "idle")):
		printerr("FAIL: --abyss-after-clear=escape requires an active Abyss replay")
		quit(2)
		return
	_escape_after_clear = after_clear == "escape"
	_weapon_probe = String(options.get("weapon-probe", "off"))
	_evolution_target = StringName(options.get("evolve", ""))
	var solo := String(options.get("solo-weapon", "off"))
	if solo not in ["off", "on"] or (solo == "on" and _weapon_probe != "off"):
		printerr("FAIL: --solo-weapon must be off or on and cannot be combined with an equipment probe")
		quit(2)
		return
	_solo_weapon = solo == "on"
	var collect := String(options.get("collect-passives", "off"))
	if collect not in ["off", "on"] or (collect == "on" and _weapon_probe != "off"):
		printerr("FAIL: --collect-passives must be off or on and cannot be combined with an equipment probe")
		quit(2)
		return
	_collect_passives = collect == "on"
	if _evolution_target != &"" and (not Build.WEAPONS.has(_evolution_target) or _weapon_probe != "off"):
		printerr("FAIL: --evolve requires a known weapon and cannot be combined with an equipment probe")
		quit(2)
		return
	var target_trace := String(options.get("target-trace", "off"))
	var target_end := TERMINAL_WINDOW_END if target_trace == "terminal" else WEAPON_PROBE_END
	if target_trace not in ["off", "on", "terminal"] or (target_trace != "off" and limit < target_end):
		printerr("FAIL: target tracing needs a replay running to the selected window end")
		quit(2)
		return
	_trace_targets = target_trace != "off"
	var weapon_trace := String(options.get("weapon-trace", "off"))
	if weapon_trace not in ["off", "on"] or (weapon_trace == "on" and not _trace_targets):
		printerr("FAIL: per-weapon tracing requires an enabled target trace")
		quit(2)
		return
	_trace_weapon_stats = weapon_trace == "on"
	var health_trace := String(options.get("health-trace", "off"))
	if health_trace not in ["off", "on", "terminal"] or (health_trace == "on" and target_trace != "on") or (health_trace == "terminal" and limit < TERMINAL_WINDOW_END):
		printerr("FAIL: --health-trace=on needs --target-trace=on; terminal needs at least 20:00")
		quit(2)
		return
	var xp_trace := String(options.get("xp-trace", "off"))
	if xp_trace not in ["off", "on"]:
		printerr("FAIL: --xp-trace must be off or on")
		quit(2)
		return
	var count_curve := String(options.get("count-curve", "default"))
	if count_curve not in ["default", "early"] or (count_curve == "early" and (_weapon_probe != "off" or not _daily_day.is_empty() or options.has("career-dir"))):
		printerr("FAIL: --count-curve=early is a standalone balance comparison, not a career, daily, or weapon probe")
		quit(2)
		return
	if _weapon_probe not in ["off", "ranks", "full", "ice", "except-ice"] or (_weapon_probe != "off" and (mode != "standard" or limit != WEAPON_PROBE_END)):
		printerr("FAIL: a weapon probe requires a standard replay ending at 10:00")
		quit(2)
		return
	_ritual_mode = String(options.get("ritual", "ignore"))
	if hero not in Characters.ORDER:
		printerr("FAIL: unknown replay hero: ", hero)
		quit(2)
		return
	if _solo_weapon and _evolution_target != &"" and _evolution_target != Characters.DATA[hero]["weapon"]:
		printerr("FAIL: a solo evolution target must be the starting weapon")
		quit(2)
		return
	if biome not in Biomes.ORDER or seed_value == 0 or policy not in ["scout", "idle", "winter", "winter-dry"] or upgrade_path not in ["default", "focus", "slots", "early-weapons"] or merchant_policy not in ["chance", "seek", "xp", "revival"] or wrath_cues not in ["ignore", "dodge"] or enemy_cues not in ["ignore", "dodge"] or dive_cues not in ["ignore", "dodge"] or dragon_cues not in ["ignore", "dodge"] or scorch_cues not in ["ignore", "dodge"] or landmarks not in ["ignore", "seek"] or _ritual_mode not in ["ignore", "observe", "hunt"] or witch_policy not in ["ignore", "duel"] or shadow_step not in ["ignore", "dodge"]:
		printerr("Usage: -- --biome=woods --seed=71342 --seconds=1500 --policy=scout|idle|winter|winter-dry --upgrade-path=default|focus|slots --merchant=chance|seek|xp|revival --wrath-cues=ignore|dodge --enemy-cues=ignore|dodge --dive-cues=ignore|dodge --dragon-cues=ignore|dodge --scorch-cues=ignore|dodge --landmarks=ignore|seek --ritual=ignore|observe|hunt --witch=ignore|duel --shadow-step=ignore|dodge")
		quit(2)
		return
	_upgrade_path = upgrade_path
	_merchant_policy = merchant_policy
	_read_wrath_cues = wrath_cues == "dodge"
	_read_enemy_cues = enemy_cues == "dodge"
	_read_dive_cues = dive_cues == "dodge"
	_read_dragon_cues = dragon_cues == "dodge"
	_read_scorch_cues = scorch_cues == "dodge"
	_duel_witch = witch_policy == "duel"
	_seek_recovery = landmarks == "seek"
	_dodge_with_shadow_step = shadow_step == "dodge" and hero == Characters.VEYL
	if not _prepare_replay_profile(options, biome, hero):
		quit(1)
		return
	arena = ObservedArena.new()
	if count_curve == "early":
		arena._build = EarlyCountBuild.new()
	arena.progress_trace_until = int(trace_seconds)
	arena.trace_weapon_damage = _trace_weapon_stats
	arena.target_window_end = target_end
	arena.trace_health = health_trace != "off"
	if health_trace == "terminal":
		arena.health_window_end = TERMINAL_WINDOW_END
	arena.trace_xp = xp_trace == "on"
	arena.trace_mastery = _career_mode
	arena.trace_passive_collection = _collect_passives
	arena.biome = biome
	arena.character = hero
	arena.run_seed_override = seed_value
	arena.profile_path = _profile_path
	if mode != "standard" or not _daily_day.is_empty():
		# Inject only the lobby's route; the real arena still handles startup and settlement.
		Expedition._pending = {"abyss": mode == "abyss", "rush": mode == "rush", "daily_day": _daily_day}
	root.add_child(arena)
	if (not _verify_mode(mode, options.has("mode")) or not _verify_roster(hero, options.has("hero"))
		or (not _daily_day.is_empty() and not _verify_daily_start(biome, seed_value))):
		arena.free()
		_remove_replay_profile()
		quit(1)
		return
	print("REPLAY biome=%s seed=%d seconds=%d policy=%s upgrade_path=%s" % [biome, seed_value, limit, policy, upgrade_path])
	if arena.progress_trace_until > 0:
		print("PROGRESS_TRACE until=%d" % arena.progress_trace_until)
	if _career_mode:
		print("CAREER_START ", JSON.stringify(_career_snapshot(_starting_profile)))
	if _merchant_policy != "chance":
		print("REPLAY_OPTION merchant=" + _merchant_policy)
	if not _guide_enabled:
		print("REPLAY_OPTION guide=off")
	if _evolution_target != &"":
		print("REPLAY_OPTION evolve=" + String(_evolution_target))
	if _solo_weapon:
		print("REPLAY_OPTION solo_weapon=on")
	if _collect_passives:
		print("REPLAY_OPTION collect_passives=on")
	if _escape_after_clear:
		print("REPLAY_OPTION abyss_after_clear=escape")
	if _weapon_probe != "off":
		print("REPLAY_OPTION weapon_probe=" + _weapon_probe)
	if _trace_targets:
		print("REPLAY_OPTION target_trace=" + target_trace)
	if _trace_weapon_stats:
		print("REPLAY_OPTION weapon_trace=on")
	if arena.trace_health:
		print("REPLAY_OPTION health_trace=" + health_trace)
	if arena.trace_xp:
		print("REPLAY_OPTION xp_trace=on")
	if count_curve == "early":
		print("REPLAY_OPTION count_curve=early")
	if _read_wrath_cues:
		print("REPLAY_OPTION wrath_cues=dodge")
	if _read_enemy_cues:
		print("REPLAY_OPTION enemy_cues=dodge")
	if _read_dive_cues:
		print("REPLAY_OPTION dive_cues=dodge")
	if _read_dragon_cues:
		print("REPLAY_OPTION dragon_cues=dodge")
	if _read_scorch_cues:
		print("REPLAY_OPTION scorch_cues=dodge")
	if _duel_witch:
		print("REPLAY_OPTION witch=duel")
	if _seek_recovery:
		print("REPLAY_OPTION landmarks=seek")
	if _ritual_mode != "ignore":
		print("REPLAY_OPTION ritual=" + _ritual_mode)
	if _dodge_with_shadow_step:
		print("REPLAY_OPTION shadow_step=dodge")
	while not arena._run_finished and arena._time < limit and _frames < (limit + 30) * Engine.physics_ticks_per_second:
		await physics_frame
		_frames += 1
		_observe()
		_apply_weapon_probe()
		_drive(policy)
	var finished: bool = arena._run_finished
	var stalled: bool = not finished and arena._time < limit
	var valid := _report(finished, stalled)
	if arena.trace_xp and not (arena.print_xp_trace("end") and _xp_trace_valid):
		printerr("FAIL: XP drop, pickup and remaining inventory do not reconcile")
		valid = false
	if arena.trace_health and arena._time >= arena.health_window_end and not _report_health_window():
		printerr("FAIL: enemy health window does not reconcile with measured damage")
		valid = false
	if _weapon_probe != "off" and arena._time >= WEAPON_PROBE_END and not _weapon_probe_applied:
		printerr("FAIL: the complete 10-minute run did not apply its test loadout")
		valid = false
	if finished and not _daily_day.is_empty():
		valid = _verify_daily_settlement() and valid
	elif finished and (options.has("mode") or _career_mode):
		valid = _verify_mode_settlement(mode) and valid
	if _career_mode and not finished:
		printerr("FAIL: career replay did not settle; write may already contain immediate boss rewards")
		valid = false
	_set_actions([])
	paused = false
	arena.free()
	await process_frame
	_remove_replay_profile()
	quit(1 if stalled or not valid else 0)


func _prepare_replay_profile(options: Dictionary, biome: StringName, hero: StringName) -> bool:
	_career_mode = options.has("career-dir")
	_starting_profile = Profile.new()
	if (options.has("career-buy") or options.has("career-claim")) and not _career_mode:
		printerr("FAIL: career purchases and claims require a career directory")
		return false
	if not _career_mode:
		_profile_path = "user://expedition-replay-%d.cfg" % OS.get_process_id()
		_remove_replay_profile()
		_starting_profile.load_from(_profile_path)
		if hero != Characters.MAUD and _starting_profile.unlock_character(hero) != OK:
			printerr("FAIL: cannot seed the isolated replay roster")
			return false
		return true
	var out: String = options["career-dir"]
	if (DisplayServer.get_name() != "headless" or not out.is_absolute_path() or out.begins_with("res://")
		or out.begins_with("user://") or not DirAccess.dir_exists_absolute(out) or _weapon_probe != "off"):
		printerr("FAIL: career replay requires headless play, no weapon probe, and an existing absolute output directory")
		return false
	_profile_path = out.path_join("qa-career-profile.cfg")
	var directory := DirAccess.open(out)
	if directory == null:
		printerr("FAIL: cannot open the career output directory")
		return false
	for suffix in ["", ".bak", ".tmp", ".bak.tmp", ".damaged"]:
		if directory.is_link("qa-career-profile.cfg" + suffix):
			printerr("FAIL: career replay requires an isolated regular QA profile")
			return false
	_starting_profile.load_from(_profile_path)
	if _starting_profile.load_error != OK or hero not in _starting_profile.unlocked_characters:
		printerr("FAIL: the QA profile is unreadable or the requested character is locked")
		return false
	_starting_mode_records.clear()
	var source := _profile_path + (Profile.BACKUP_SUFFIX if _starting_profile.recovered_from_backup else "")
	if FileAccess.file_exists(source):
		var saved := ConfigFile.new()
		if saved.load(source) != OK:
			printerr("FAIL: cannot read the starting mode records")
			return false
		_starting_mode_records = _mode_records(saved)
	return _apply_career_transactions(options, biome)


func _apply_career_transactions(options: Dictionary, biome: StringName) -> bool:
	var rank_plan: PackedStringArray = String(options.get("career-buy", "")).split(",", false)
	var claim := String(options.get("career-claim", "no"))
	if claim not in ["no", "yes"]:
		printerr("FAIL: career-claim must be yes or no")
		return false
	var map_price := 0 if not _daily_day.is_empty() or biome in _starting_profile.unlocked_maps else int(Biomes.DATA[biome]["price"])
	var spend := _planned_rank_cost(rank_plan)
	if spend < 0:
		printerr("FAIL: unknown permanent track or requested rank is already maxed")
		return false
	var claimable := _claimable_dust() if claim == "yes" else 0
	if map_price + spend > _starting_profile.stardust + claimable:
		printerr("FAIL: the QA profile cannot afford the requested map and upgrades")
		return false
	if claim == "yes":
		var claimed := _starting_profile.claim_achievements()
		if claimed != claimable:
			printerr("FAIL: could not claim the expected achievement dust")
			return false
		print("CAREER_CLAIM dust=%d" % claimed)
	if map_price > 0 and _starting_profile.unlock_map(biome) != OK:
		printerr("FAIL: could not persist the requested map purchase")
		return false
	for track in rank_plan:
		var id := StringName(track)
		if _starting_profile.buy_upgrade(id) != OK:
			printerr("FAIL: could not persist the requested rank: ", track)
			return false
		print("CAREER_BUY track=%s rank=%d" % [track, _starting_profile.upgrades[id]])
	return true


func _planned_rank_cost(rank_plan: PackedStringArray) -> int:
	var ranks := _starting_profile.upgrades.duplicate()
	var total := 0
	for track in rank_plan:
		var id := StringName(track)
		var rank := int(ranks.get(id, 0))
		var price := Meta.cost(id, rank)
		if price <= 0:
			return -1
		total += price
		ranks[id] = rank + 1
	return total


func _claimable_dust() -> int:
	var dust := 0
	for page in Profile.Achievements.pages():
		for entry in page:
			if _starting_profile.achievement_states.get(String(entry[0]), 0) == 1:
				dust += int(entry[3])
	return dust


func _career_snapshot(profile: Profile) -> Dictionary:
	return {"stardust_balance": profile.stardust, "earned_dust": profile.lifetime_stardust,
		"combat_seconds": profile.career.get("total.combat_seconds", 0.0),
		"total_kills": profile.career.get("total.kills", 0), "total_wins": profile.career.get("total.wins", 0),
		"revivals": profile.revivals,
		"maps": profile.unlocked_maps, "characters": profile.unlocked_characters,
		"permanent_ranks": profile.upgrades}


func _verify_mode(mode: String, log_identity: bool) -> bool:
	var actual := "rush" if arena._rush else ("abyss" if arena.abyss else "standard")
	if actual != mode:
		printerr("FAIL: the arena entered a different expedition mode")
		return false
	if log_identity:
		var boss_at: float = arena.RUSH_ARRIVAL if arena._rush else arena.FINAL_ARRIVAL
		print("REPLAY_MODE mode=%s boss_at=%d deadline=%d" % [actual, int(boss_at), int(_mode_deadline())])
	return true


func _mode_deadline() -> float:
	return arena.RUSH_LIMIT if arena._rush else (arena.ABYSS_LIMIT if arena.abyss else -1.0)


func _verify_mode_settlement(mode: String) -> bool:
	var deadline := _mode_deadline()
	var elapsed: float = arena._time
	var survived: bool = arena._player.hp > 0
	var reached: bool = deadline >= 0.0 and elapsed >= deadline
	var qualified: bool = survived and arena._final_cleared
	var expected_win: bool = qualified and (not arena.abyss or reached) and (not arena._rush or not reached)
	if (deadline >= 0.0 and elapsed > deadline) or arena._settlement_won != expected_win or (survived and not expected_win and not reached):
		printerr("FAIL: mode-specific settlement deadline or outcome did not match the arena")
		return false
	var data := ConfigFile.new()
	if data.load(_profile_path) != OK:
		printerr("FAIL: cannot reload the mode-specific result")
		return false
	var actual := _mode_records(data)
	var expected := _mode_records_after(mode, int(elapsed))
	if actual != expected:
		printerr("FAIL: mode-specific records differ: expected ", expected, ", got ", actual)
		return false
	if _career_mode:
		print("CAREER_MODE_RECORDS ", JSON.stringify(actual))
		var achievement := {"rush": "rush_win", "abyss": "abyss_win"}.get(mode, "") as String
		if expected_win and not achievement.is_empty() and int(data.get_value("achievements", achievement, 0)) <= 0:
			printerr("FAIL: mode victory did not unlock its achievement")
			return false
	return true


func _mode_records(data: ConfigFile) -> Dictionary:
	var records := {}
	for mode in EXPEDITION_MODES:
		var key := "best_%s_seconds" % mode
		if data.has_section_key(Profile.SECTION, key):
			records[mode] = int(data.get_value(Profile.SECTION, key))
	return records


func _mode_records_after(mode: String, elapsed: int) -> Dictionary:
	var expected := _starting_mode_records.duplicate()
	expected[mode] = maxi(int(expected.get(mode, 0)), elapsed)
	return expected


func _valid_daily_route(options: Dictionary) -> bool:
	if not options.has("career-dir"):
		return false
	for flag in ["mode", "hero", "seed", "biome"]:
		if options.has(flag):
			return false
	var parts := _daily_day.split("-")
	if parts.size() != 3 or parts[0].length() != 4 or parts[1].length() != 2 or parts[2].length() != 2:
		return false
	for part in parts:
		if not part.is_valid_int() or part.begins_with("+"):
			return false
	var date := {"year": int(parts[0]), "month": int(parts[1]), "day": int(parts[2])}
	if date["year"] < 1970 or date["month"] not in range(1, 13) or date["day"] not in range(1, 32):
		return false
	var day_offset := (int(date["day"]) - 1) * 86400
	# Convert only valid input to avoid an engine error for e.g. February 30.
	date["day"] = 1
	var first := Time.get_unix_time_from_datetime_dict(date)
	return _daily_day == Time.get_date_string_from_unix_time(first + day_offset)


func _verify_daily_start(biome: StringName, seed_value: int) -> bool:
	var active := false
	for id: StringName in Meta.TRACKS:
		active = active or arena._hero.meta.rank(id) > 0
	for id: StringName in Meta.CODEX:
		active = active or arena._hero.meta.mastered(id)
	if arena._daily_day != _daily_day or arena.biome != biome or arena._rng.seed != seed_value or active or arena._player.max_hp != 100:
		printerr("FAIL: daily arena did not use its fixed date, map, seed and unboosted Maud")
		return false
	print("CAREER_DAILY day=%s map=%s seed=%d max_hp=%d" % [_daily_day, biome, seed_value, arena._player.max_hp])
	return true


func _verify_daily_settlement() -> bool:
	var save := ConfigFile.new()
	if save.load(_profile_path) != OK or _mode_records(save) != _starting_mode_records:
		printerr("FAIL: daily settlement modified an independent mode record")
		return false
	var latest := Profile.new()
	latest.load_from(_profile_path)
	var centis := floori(arena._time * 100.0 + 0.00001)
	@warning_ignore("integer_division")
	var candidate := {"won": arena._settlement_won, "seconds": centis / 100, "elapsed_cs": centis, "kills": arena._kills}
	var expected := _starting_profile.daily_results.duplicate(true)
	var previous: Dictionary = expected.get(_daily_day, {})
	if Daily.better(candidate, previous):
		previous.merge(candidate, true)
		expected[_daily_day] = previous
	if latest.daily_results != expected or latest.unlocked_maps != _starting_profile.unlocked_maps:
		printerr("FAIL: daily best, unrelated dates or map ownership did not survive settlement")
		return false
	if arena._settlement_won and not latest.achievement_states.has("daily_win"):
		printerr("FAIL: daily victory did not unlock its achievement")
		return false
	print("CAREER_DAILY_ATTEMPT ", JSON.stringify(candidate))
	print("CAREER_DAILY_RECORD ", JSON.stringify(latest.daily_results[_daily_day]))
	return true


func _verify_roster(hero: StringName, log_identity: bool) -> bool:
	var starting_weapon: StringName = Characters.DATA[hero]["weapon"]
	var starting_hp: int = Characters.DATA[hero]["hp"]
	var upgraded: bool = arena._profile.upgrades.values().any(func(rank: int) -> bool: return rank > 0)
	var mastered: bool = arena._profile.hazard_kills.values().any(func(kills: int) -> bool: return kills > 0)
	if arena.character != hero or arena._build.weapons.size() != 1 or arena._build.weapons.get(starting_weapon) != 1:
		printerr("FAIL: unexpected replay character or starting weapon")
		return false
	if not _career_mode and (arena._player.max_hp != starting_hp or upgraded or mastered):
		printerr("FAIL: unexpected replay character, starting loadout or permanent upgrades")
		return false
	if _career_mode and _daily_day.is_empty() and arena._player.max_hp != starting_hp + int(_starting_profile.upgrades.get(Meta.HP, 0)) * 10:
		printerr("FAIL: the career character did not inherit permanent health")
		return false
	if _career_mode:
		for kind: StringName in Meta.CODEX:
			var expected := _daily_day.is_empty() and int(_starting_profile.hazard_kills.get(kind, 0)) >= Meta.KILL_GOAL
			if arena._hero.meta.mastered(kind) != expected:
				printerr("FAIL: active mastery does not match the starting career and mode: ", kind)
				return false
	if log_identity:
		print("REPLAY_HERO id=%s max_hp=%d starting_weapon=%s" % [arena.character, arena._player.max_hp, starting_weapon])
	return true


func _remove_replay_profile() -> void:
	if _career_mode:
		return
	for suffix in ["", Profile.BACKUP_SUFFIX, Profile.DAMAGED_SUFFIX, ".tmp", Profile.BACKUP_SUFFIX + ".tmp"]:
		DirAccess.remove_absolute(_profile_path + suffix)


func _options() -> Dictionary:
	var result := {}
	for entry in OS.get_cmdline_user_args():
		var split := entry.trim_prefix("--").split("=", true, 1)
		if split.size() == 2:
			result[split[0]] = split[1]
	return result


func _drive(policy: String) -> void:
	if not arena._build.choices.is_empty():
		var action := UPGRADES[_upgrade_index()]
		if _held.has(action):
			_set_actions([])
		else:
			_set_actions([action])
			_choices += 1
		return
	if policy == "idle":
		_set_actions([])
		return
	if arena._shop.visible:
		var action := _shop_action()
		var shop_actions: Array[StringName] = []
		if not _held.has(action):
			shop_actions.append(action)
		_set_actions(shop_actions)
		return
	var dash := Vector3.ZERO
	if _frames % 9 == 1:
		_direction = _choose_direction(policy.begins_with("winter"), policy == "winter-dry")
		if _dodge_with_shadow_step:
			dash = _shadow_step_direction(policy == "winter-dry")
			if not dash.is_zero_approx():
				_direction = dash
	var actions: Array[StringName] = []
	if _direction.x < 0:
		actions.append(&"move_west")
	if _direction.x > 0:
		actions.append(&"move_east")
	if _direction.z < 0:
		actions.append(&"move_north")
	if _direction.z > 0:
		actions.append(&"move_south")
	if not dash.is_zero_approx():
		actions.append(&"shadow_step")
	if _wants_guide():
		actions.append(&"guide")
	_append_collection_input(actions)
	if arena._economy.nearby(arena) == &"merchant" and _shop_action() != &"pause":
		actions.append(&"interact")
	_set_actions(actions)


func _append_collection_input(actions: Array[StringName]) -> void:
	var slot := _collection_discard_index()
	if slot >= 0:
		_discard_slot = slot
		_discard_frame = _frames
	# Hold through the next physics frame so the hotkey's just-pressed edge is delivered.
	if _frames <= _discard_frame + 1 and arena._build.passives.size() == Build.MAX_SLOTS:
		actions.append(&"build")
		actions.append(StringName("shop_%d" % _discard_slot))


func _collection_discard_index() -> int:
	var build: Build = arena._build
	if not _collect_passives or _frames % 9 != 1 or _passives_seen.size() == Build.PASSIVES.size() or build.passives.size() < Build.MAX_SLOTS:
		return -1
	var weakest := INF
	var selected := -1
	var keys := build.passives.keys()
	for index in range(keys.size()):
		var id: StringName = keys[index]
		var importance := int(build.passives[id]) + (20 if build.evolution_using(id) != &"" else 0)
		if importance < weakest:
			weakest = importance
			selected = index
	return selected


func _wants_guide() -> bool:
	if not _guide_enabled:
		return false
	if arena._time >= arena._storm.guide_ready_at and arena._storm.next_impact - arena._time < 9.0:
		_guide_until = maxf(_guide_until, arena._time + 0.1)
	return arena._time < _guide_until


func _shop_action() -> StringName:
	if _merchant_policy == "revival":
		return &"shop_5" if arena._economy.refusal(arena, Economy.REVIVAL).is_empty() else &"pause"
	if arena._player.hp <= arena._player.max_hp * 0.50 and arena._economy.refusal(arena, Economy.HEAL).is_empty():
		return &"shop_0"
	if (_collect_passives and _passives_seen.size() < Build.PASSIVES.size() and arena._build.passives.size() < Build.MAX_SLOTS
			and arena._economy.refusal(arena, Economy.PASSIVE).is_empty()):
		return &"shop_3"
	if _merchant_policy == "xp" and not (_escape_after_clear and arena._final_cleared) and arena._economy.refusal(arena, Economy.DOUBLE_XP).is_empty():
		return &"shop_1"
	return &"pause"


func _shadow_step_direction(avoid_ice_water: bool) -> Vector3:
	var player: Actor = arena._player
	if player.hp <= 0 or arena._hero.shadow_step_left(arena._time) > 0.0 or arena._hero.shadow_step_blocked(arena):
		return Vector3.ZERO
	var origin := player.position
	var current := _shadow_step_risk(origin, avoid_ice_water)
	if current < 12.0:
		return Vector3.ZERO
	var walking := _shadow_step_risk(origin + _direction.normalized() * 1.16, avoid_ice_water)
	var best := minf(current, walking) - 4.0
	var chosen := Vector3.ZERO
	for axis in AXES:
		if axis.is_zero_approx():
			continue
		var offset := axis.normalized() * CharacterTraits.SHADOW_STEP_DISTANCE
		var risk := _shadow_step_risk(origin + offset, avoid_ice_water)
		if risk < best and not player.test_move(player.global_transform, offset):
			best = risk
			chosen = axis
	return chosen


func _shadow_step_risk(at: Vector3, avoid_ice_water: bool) -> float:
	var risk := _danger(at, _hunted_rite())
	if avoid_ice_water and arena.biome == Biomes.FROST and arena._terrain.natural_water_at(at):
		risk += 2.5
	return risk


func _set_actions(next: Array[StringName]) -> void:
	for action in _held.keys():
		if action not in next:
			Input.action_release(action)
			_held.erase(action)
	for action in next:
		if not _held.has(action):
			Input.action_press(action)
			_held[action] = true


func _upgrade_index() -> int:
	var build: Build = arena._build
	var targeting := _evolution_target != &"" and not build.evolved(_evolution_target)
	var collecting := _collect_passives and _passives_seen.size() < Build.PASSIVES.size()
	var preserve_solo := _solo_weapon and build.weapons.size() == 1 and build.choices.any(
		func(id: StringName) -> bool: return not Build.WEAPONS.has(id) or build.weapons.has(id))
	if not targeting and not collecting and _upgrade_path == "focus" and build.focused_choice != &"":
		var recommended := build.choices.find(build.focused_choice)
		if recommended >= 0:
			return recommended
	var order := [Build.AFFINITY, Build.FANG, Build.TOME, Build.FIRE, Build.CHAIN, Build.ICE, Build.ARCANE, Build.WATER, Build.HOLY, Build.BOOTS, Build.MAGNET]
	var early_weapons := _upgrade_path == "early-weapons" and build.level <= 4
	var best := -100
	var selected := 0
	for i in range(build.choices.size()):
		var id := build.choices[i]
		if preserve_solo and Build.WEAPONS.has(id) and not build.weapons.has(id):
			continue
		var rank := order.find(id)
		var score := 60 - rank * 3 if rank >= 0 else 0
		if id == Build.HEAL:
			score = 200 if arena._player.hp <= arena._player.max_hp * 0.43 else -5
		if Build.WEAPONS.has(id) and not build.weapons.has(id):
			score = 99 if _upgrade_path == "slots" else score + 20
		if early_weapons and Build.WEAPONS.has(id):
			score += 100
		if targeting:
			score = _evolution_choice_score(build, id, score)
		if collecting and Build.PASSIVES.has(id) and not _passives_seen.has(id):
			score = 280
		elif collecting and id == Build.HEAL and arena._player.hp <= arena._player.max_hp * 0.43:
			score = 300
		if score > best:
			best = score
			selected = i
	return selected


func _evolution_choice_score(build: Build, id: StringName, score: int) -> int:
	var passive: StringName = Build.WEAPONS[_evolution_target][1]
	if id == Build.HEAL and arena._player.hp <= arena._player.max_hp * 0.43:
		return 300
	if id == _evolution_target:
		return 240
	if id == passive:
		return 230
	# Avoid raising a competing recommendation before the target evolves.
	if Build.WEAPONS.has(id):
		return -10 if build.weapons.has(id) else -20
	if Build.PERKS.has(id):
		return maxi(score, 80)
	# Keep the final passive slot available for the matching item.
	if not build.passives.has(passive) and Build.PASSIVES.has(id) and not build.passives.has(id) and build.passives.size() == Build.MAX_SLOTS - 1:
		return -20
	return score


func _apply_weapon_probe() -> void:
	if _weapon_probe == "off" or _weapon_probe_applied or arena._time < WEAPON_PROBE_AT or arena._time >= WEAPON_PROBE_END:
		return
	var build: Build = arena._build
	if arena._run_finished or arena._player.hp <= 0 or not build.choices.is_empty() or arena._shop.visible:
		return
	_weapon_probe_applied = true
	var before := build.weapons.duplicate()
	for id in build.weapons:
		if (_weapon_probe == "ice" and id != Build.ICE) or (_weapon_probe == "except-ice" and id == Build.ICE):
			continue
		build.weapons[id] = Build.WEAPON_CAP
	if _weapon_probe == "full":
		for id: StringName in Build.WEAPONS:
			if build.weapons.size() >= Build.MAX_SLOTS:
				break
			if not build.weapons.has(id):
				build.weapons[id] = Build.WEAPON_CAP
	print("EVENT weapon_probe=%.2f slots_before=%d slots_after=%d before=%s after=%s" % [
		arena._time, before.size(), build.weapons.size(), before, build.weapons,
	])
	if _trace_weapon_stats:
		_trace_loadout.assign(build.weapons.keys())


func _choose_direction(seek_warmth: bool, avoid_ice_water: bool) -> Vector3:
	if _escape_after_clear and arena._final_cleared:
		return _escape_direction(seek_warmth, avoid_ice_water)
	var origin: Vector3 = arena._player.position
	var target := _pickup_target(origin)
	if seek_warmth and arena.biome == Biomes.FROST and arena._regional_weather.has_kind(Storm.BLIZZARD) and not arena._terrain.warm(arena._time + 1.6):
		target = arena._terrain.closest_hearth(arena, origin, arena.CAMPFIRE_AT)
	else:
		if _seek_recovery:
			target = _recovery_target(origin, target)
		if _merchant_policy != "chance" or _collect_passives:
			target = _merchant_target(origin, target)
	var best := -INF
	var direction := Vector3.ZERO
	var rite: Node3D = _hunted_rite()
	var dueling := _duel_witch and is_instance_valid(arena._witch)
	var demon := arena._boss as Demon if _read_scorch_cues else null
	for axis in AXES:
		var candidate := origin + axis.normalized() * 1.16
		if not axis.is_zero_approx() and not arena._world.crowd_walls.clear_path(origin, candidate):
			continue
		var score := -candidate.distance_to(target) * 1.35
		score += 0.16 if axis == _direction else 0.0
		score -= _danger(candidate, rite, 2.8 if dueling else 1.9)
		if rite != null:
			var radius: float = 6.4 if arena._player.hp > arena._player.max_hp * 0.55 else 8.4
			var gap := candidate.distance_to(rite.position)
			score -= absf(gap - radius) * 2.5 + maxf(0.0, gap - 11.0) * 9.0
		if _read_wrath_cues:
			score -= _wrath_warning_cost(candidate)
		if _read_enemy_cues:
			score -= _enemy_warning_cost(candidate)
		if _read_dive_cues:
			score -= _gargoyle_dive_cost(candidate)
		if _read_dragon_cues:
			score -= _dragon_warning_cost(candidate)
		if is_instance_valid(demon):
			score -= demon.flame_exposure(candidate, arena._time) * 45.0
		if dueling:
			score -= _witch_duel_cost(candidate)
		if avoid_ice_water and arena.biome == Biomes.FROST and arena._terrain.natural_water_at(candidate):
			score -= 2.5
		if score > best:
			best = score
			direction = axis
	return direction


func _escape_direction(seek_warmth: bool, avoid_ice_water: bool) -> Vector3:
	var origin: Vector3 = arena._player.position
	var target := _pickup_target(origin, true)
	if seek_warmth and arena.biome == Biomes.FROST and arena._regional_weather.has_kind(Storm.BLIZZARD) and not arena._terrain.warm(arena._time + 1.6):
		target = arena._terrain.closest_hearth(arena, origin, arena.CAMPFIRE_AT)
	else:
		target = _recovery_target(origin, target)
		target = _merchant_target(origin, target)
	var best := -INF
	var direction := Vector3.ZERO
	for axis in AXES:
		var candidate := origin + axis.normalized() * 1.16
		if not axis.is_zero_approx() and not arena._world.crowd_walls.clear_path(origin, candidate):
			continue
		var score := -candidate.distance_to(target) * 1.35 if target != origin else (0.0 if axis.is_zero_approx() else 1.0)
		score += 0.16 if axis == _direction else 0.0
		score -= _danger(candidate, null, 2.8)
		score -= _enemy_warning_cost(candidate) + _gargoyle_dive_cost(candidate) + _dragon_warning_cost(candidate)
		if avoid_ice_water and arena.biome == Biomes.FROST and arena._terrain.natural_water_at(candidate):
			score -= 2.5
		if score > best:
			best = score
			direction = axis
	return direction


func _enemy_warning_cost(at: Vector3) -> float:
	var cost := 0.0
	# A warning can outlive its actor until the next combat update.
	for actor in arena._enemy_director.charge_warnings:
		if not is_instance_valid(actor):
			continue
		var motion := Director.pending_charge_motion(actor, arena.MAGE_SPEED, arena._time)
		if motion.is_zero_approx():
			continue
		var start: Vector3 = actor.position.slide(Vector3.UP)
		var near := Geometry3D.get_closest_point_to_segment(at, start, start + motion)
		cost = maxf(cost, maxf(0.0, 0.9 - at.distance_to(near)) * 22.0)
	for attack: Director.Attack in arena._enemy_director._attacks:
		if attack.warned_rock(arena._time):
			cost = maxf(cost, maxf(0.0, attack.radius + 0.25 - at.distance_to(attack.center)) * 22.0)
	for boss: BossActor in arena._active_bosses:
		if boss is Colossus:
			cost = maxf(cost, _impact_ring_cost(boss.impact_warning(arena._time), at))
	var released: Variant = arena.get("_colossus_rocks")
	if released != null:
		for flight in released:
			if not flight.has_live_source():
				cost = maxf(cost, _impact_ring_cost(flight.warning(arena._time), at))
	return cost


func _impact_ring_cost(mark: MeshInstance3D, at: Vector3) -> float:
	if mark == null:
		return 0.0
	var radius := (mark.mesh as PlaneMesh).size.x * 0.5
	return maxf(0.0, radius + 0.25 - at.distance_to(mark.global_position.slide(Vector3.UP))) * 22.0


func _wrath_warning_cost(at: Vector3) -> float:
	var boss: Wrath = arena._final_boss
	if not is_instance_valid(boss):
		return 0.0
	if is_instance_valid(boss._rage_strike):
		return maxf(0.0, Wrath.RAGE_STRIKE_RADIUS + 0.3 - at.distance_to(boss._rage_strike_center)) * 60.0
	if not is_instance_valid(boss._barrage):
		return 0.0
	var distance := INF
	for offset: float in Wrath.BARRAGE_OFFSETS:
		var end := boss._barrage_origin + boss._barrage_heading.rotated(Vector3.UP, offset) * Wrath.BARRAGE_SPEED * Wrath.BARRAGE_LIFETIME
		var near := Geometry3D.get_closest_point_to_segment(at, boss._barrage_origin, end)
		distance = minf(distance, at.distance_to(near))
	return maxf(0.0, 0.70 - distance) * 38.0


func _gargoyle_dive_cost(at: Vector3) -> float:
	var cost := 0.0
	for actor in arena._enemy_director.charge_warnings:
		if not is_instance_valid(actor):
			continue
		var motion := Director.pending_dive_motion(actor, arena._time)
		if motion.is_zero_approx():
			continue
		var start: Vector3 = actor.position.slide(Vector3.UP)
		var near := Geometry3D.get_closest_point_to_segment(at, start, start + motion)
		cost = maxf(cost, maxf(0.0, 0.9 - at.distance_to(near)) * 22.0)
	for boss: BossActor in arena._active_bosses:
		if boss is GargoyleLord:
			var ring: MeshInstance3D = boss.dive_warning()
			if ring != null:
				var center: Vector3 = ring.global_position.slide(Vector3.UP)
				cost = maxf(cost, maxf(0.0, GargoyleLord.DIVE_RADIUS + 0.25 - at.distance_to(center)) * 22.0)
	return cost


func _dragon_warning_cost(at: Vector3) -> float:
	for boss: BossActor in arena._active_bosses:
		var dragon := boss as Dragon
		if dragon == null:
			continue
		if is_instance_valid(dragon._dive_marker):
			return maxf(0.0, Dragon.DIVE_RADIUS + 0.35 - at.distance_to(dragon._dive_target)) * 32.0
		if is_instance_valid(dragon._beam):
			var offset := at - dragon._beam_start
			var along := offset.dot(dragon._beam_direction)
			if along >= -0.25 and along <= Dragon.BEAM_LENGTH + 0.25:
				return maxf(0.0, Dragon.BEAM_WIDTH * 0.5 + 0.35 - (offset - dragon._beam_direction * along).length()) * 40.0
	return 0.0


func _witch_duel_cost(at: Vector3) -> float:
	var witch: Witch = arena._witch
	var risk := 0.0
	var mark := witch.ambush_warning(arena._time)
	if mark != null:
		risk = maxf(0.0, Witch.AMBUSH_RADIUS + 0.45 - at.distance_to(mark.global_position.slide(Vector3.UP))) * 38.0
	for bottle: Node3D in arena._poison_bottles:
		risk = maxf(risk, maxf(0.0, Poison.RADIUS + 0.45 - at.distance_to(bottle.position)) * 20.0)
	if arena._player.hp > arena._player.max_hp * 0.60:
		var distance := at.distance_to(witch.position)
		risk += maxf(0.0, distance - 5.0) * 2.0
		if distance < 8.0 and arena._wall_between(at, witch.position):
			risk += 2.0
	return risk


func _recovery_target(origin: Vector3, fallback: Vector3) -> Vector3:
	var at: Vector3
	var radius: float
	match arena.biome:
		Biomes.WOODS:
			at = Biomes.HEAL_STATUE
			radius = Biomes.HEAL_STATUE_RADIUS
		Biomes.WASTES:
			if not arena._terrain.oasis_available(arena._time):
				return fallback
			at = Biomes.OASIS
			radius = Biomes.OASIS_RADIUS
		_:
			return fallback
	var hp_limit := 0.80 if Biomes.circle_at(origin, at, radius) else 0.55
	if arena._player.hp > arena._player.max_hp * hp_limit or not Biomes.circle_at(origin, at, Terrain.SHELTER_HINT_RANGE):
		return fallback
	return at


func _merchant_target(origin: Vector3, fallback: Vector3) -> Vector3:
	var merchant: Node3D = arena._economy.merchant
	if not is_instance_valid(merchant) or merchant.is_queued_for_deletion() or _shop_action() == &"pause":
		return fallback
	var point := merchant.position
	if not Biomes.circle_at(origin, point, Economy.MERCHANT_HINT_RANGE) or arena._wall_between(origin, point):
		return fallback
	return point


func _pickup_target(origin: Vector3, supplies_only := false) -> Vector3:
	var best := 11.0
	var target := origin
	var pickups := [arena._orbs, arena._field_items, arena._boss_treasures, arena._coin_drops]
	for index in range(pickups.size()):
		if supplies_only and index != 1:
			continue
		var list: Array = pickups[index]
		for pickup: Node3D in list:
			if index == 1 and not _useful_item(pickup):
				continue
			if supplies_only and pickup.get_meta("field_item") not in [&"heal_potion", &"revival_cross"]:
				continue
			var at := pickup.position.slide(Vector3.UP)
			var cost := at.distance_to(origin) * (1.65 if index == 3 else 1.0)
			if index == 1 and pickup.get_meta("field_item") == &"heal_potion" and arena._player.hp <= arena._player.max_hp * 0.55:
				cost *= 0.25
			if cost < best and not arena._wall_between(origin, at):
				best = cost
				target = at
	if not supplies_only and target == origin and is_instance_valid(arena._boss):
		var gap: float = origin.distance_to(arena._boss.position)
		if gap > 6.5:
			target = origin.move_toward(arena._boss.position, gap - 6.5)
	return target


func _useful_item(pickup: Node3D) -> bool:
	match pickup.get_meta("field_item"):
		&"heal_potion": return arena._player.hp <= arena._player.max_hp * 0.72
		&"revival_cross": return not arena._has_revival and not arena._revival_used
	return true


func _hunted_rite() -> Node3D:
	if _ritual_mode != "hunt" or arena._wet_cultist_kills >= arena.RAIN_HUNT_GOAL:
		return null
	if not is_instance_valid(arena._ritual_rain) or arena._ritual_rain.is_queued_for_deletion():
		return null
	return arena._ritual_rain


func _danger(at: Vector3, hunted_rite: Node3D = null, crowd_gap := 1.9) -> float:
	var cost := 0.0
	for enemy in arena._enemies:
		var gap := at.distance_to(enemy.position)
		var safe := 4.0 if enemy is BossActor else crowd_gap
		if gap < safe:
			cost += pow(safe - gap, 2.0) * 3.0
	for meteor in arena._meteors:
		cost += maxf(0.0, 2.45 - at.distance_to(meteor.position)) * 9.0
	for bolt in arena._strikes:
		if not bolt._hit:
			cost += maxf(0.0, 1.45 - at.distance_to(bolt.position)) * 12.0
	for twister in arena._volumes._twisters:
		cost += maxf(0.0, 3.35 - at.distance_to(twister.at)) * 8.0
	var fracture: Vector3 = arena._regional_weather.ice_collapse.warning_region()
	if fracture.z > 0.0:
		var distance := Vector2(at.x, at.z).distance_to(Vector2(fracture.x, fracture.y))
		cost += maxf(0.0, fracture.z + 0.45 - distance) * 9.0
	for rain in arena._rains:
		if rain.radius > 0.0 and rain != hunted_rite:
			cost += maxf(0.0, rain.radius + 0.4 - at.distance_to(rain.position)) * 4.0
	for bolt in arena._enemy_director._bolts:
		var from: Vector3 = bolt.view.position.slide(Vector3.UP)
		var ahead: Vector3 = from + bolt.direction * bolt.speed * 0.32
		var near := Geometry3D.get_closest_point_to_segment(at, from, ahead)
		cost += maxf(0.0, 1.0 - at.distance_to(near)) * 8.0
	if arena._volumes.flooded(at) or arena._terrain.lava_at(at):
		cost += 18.0
	return cost


func _observe() -> void:
	var at: float = arena._time
	if _collect_passives:
		for id: StringName in arena._build.passives:
			_passives_seen[id] = true
	if _trace_targets:
		_trace_target_window(at)
	if arena.abyss and arena._final_cleared and not _saw_abyss_clear:
		_saw_abyss_clear = true
		print("EVENT abyss_clear=%.2f hp=%d after_clear=%s" % [at, arena._player.hp, "escape" if _escape_after_clear else "default"])
	if _merchant_policy == "xp" and arena._economy.xp_bonus_until > _last_xp_purchase_until:
		_last_xp_purchase_until = arena._economy.xp_bonus_until
		print("EVENT shop_xp=%.2f expires=%.2f xp=%d" % [at, _last_xp_purchase_until, arena._build.total_xp])
	if _dodge_with_shadow_step and arena._hero._step_ready > _last_shadow_step_ready_at:
		_last_shadow_step_ready_at = arena._hero._step_ready
		print("EVENT shadow_step=%.2f" % (_last_shadow_step_ready_at - CharacterTraits.SHADOW_STEP_COOLDOWN))
	if _ritual_mode != "ignore":
		_observe_ritual(at)
	_peak_enemies = maxi(_peak_enemies, arena._enemies.size())
	var chunk: Vector2i = arena._world._focus
	if chunk != _last_chunk:
		_last_chunk = chunk
		_crossings += 1
	if _first_merchant == 0 and arena._economy.merchant != null:
		_first_merchant = int(at)
	if _first_hazard.is_empty():
		var kind: StringName = arena._active_disaster_at(arena._player.position)
		if not kind.is_empty():
			_first_hazard = kind
			print("EVENT first_telegraph=%.2f kind=%s" % [at, kind])
	for boss in arena._active_bosses:
		if not _boss_phases.has(boss.encounter_id):
			print("EVENT boss=%.2f id=%s" % [at, boss.encounter_id])
		if _boss_phases.get(boss.encounter_id, 1) != boss.phase:
			print("EVENT phase=%.2f id=%s phase_index=%d hp=%d" % [at, boss.encounter_id, boss.phase, boss.hp])
		_boss_phases[boss.encounter_id] = boss.phase
	if is_instance_valid(arena._final_boss) and arena._final_boss._cursor != _elements_defeated:
		_elements_defeated = arena._final_boss._cursor
		print("EVENT elements=%.2f defeated=%d/4" % [at, _elements_defeated])
	while at >= _next_sample:
		_sample()
		_next_sample += DAMAGE_WINDOW_SECONDS


func _trace_target_window(at: float) -> void:
	var through: int = arena.target_window_end
	var start := through - DAMAGE_WINDOW_SECONDS
	if at < start - 1.0 or at < _trace_at or _trace_at >= through:
		return
	if at == _trace_at:
		# An upgrade may be chosen while the combat clock is paused.
		if _trace_weapon_stats:
			_trace_loadout.assign(arena._build.weapons.keys())
		return
	if _trace_at > -INF:
		var elapsed := minf(at, through) - maxf(_trace_at, start)
		if elapsed > 0.0:
			_trace_time[_trace_state] += elapsed
			if _trace_weapon_stats:
				for weapon in _trace_loadout:
					_trace_equipped[weapon] = _trace_equipped.get(weapon, 0.0) + elapsed
	_trace_at = at
	if at < through:
		_trace_state = _ranged_target_state()
		if _trace_weapon_stats:
			_trace_loadout.assign(arena._build.weapons.keys())
		return
	var damage: Vector3i = arena.damage_windows.get(through, Vector3i.ZERO)
	print("TARGET_WINDOW from=%d through=%d open=%.6f covered=%.6f empty=%.6f weapon_damage=%d hazard_damage=%d other_damage=%d" % [
		start, through, _trace_time[TargetState.OPEN], _trace_time[TargetState.COVERED], _trace_time[TargetState.EMPTY], damage.x, damage.y, damage.z,
	])
	if _trace_weapon_stats:
		for weapon: StringName in Build.WEAPONS:
			var hits: Vector2i = arena.weapon_window_hits.get(weapon, Vector2i.ZERO)
			print("WEAPON_WINDOW id=%s equipped=%.6f damage=%d hits=%d" % [
				weapon, _trace_equipped.get(weapon, 0.0), hits.x, hits.y,
			])


func _ranged_target_state() -> TargetState:
	var origin: Vector3 = arena._player.position
	var blocked := false
	# Read the generic ranged targeting conditions without rebuilding the combat index.
	for enemy: Actor in arena._enemies:
		if enemy.hp <= 0 or enemy.is_queued_for_deletion() or origin.distance_squared_to(enemy.position) >= TRACE_RANGE * TRACE_RANGE:
			continue
		if not arena._accepts_spell_status(enemy):
			continue
		if not arena._wall_between(origin, enemy.position) and not arena._combos.occludes_aim(origin, enemy.position, arena._time):
			return TargetState.OPEN
		blocked = true
	return TargetState.COVERED if blocked else TargetState.EMPTY


func _observe_ritual(at: float) -> void:
	var index: int = arena._ritual_index
	var count: int = arena._wet_cultist_kills
	if index != _observed_ritual:
		_observed_ritual = index
		_ritual_open = true
		print("HUNT open=%.2f rite=%d wet_kills=%d" % [at, index, count])
	if _ritual_open and not is_instance_valid(arena._ritual_rain):
		_ritual_open = false
		print("HUNT end=%.2f rite=%d wet_kills=%d" % [at, index, count])
	if count >= arena.RAIN_HUNT_GOAL and not _witch_gate_seen:
		_witch_gate_seen = true
		print("HUNT qualified=%.2f wet_kills=%d" % [at, count])
	if not _witch_kill_seen and bool(arena._journal.values.get(WITCH_RECORD, false)):
		_witch_kill_seen = true
		print("HUNT witch_defeated=%.2f" % at)


func _report_health_window() -> bool:
	var ledger: HealthWindow = arena.health_window
	var through: int = arena.health_window_end
	var damage: Vector3i = arena.damage_windows.get(through, Vector3i.ZERO)
	if ledger == null or ledger.damage != damage.x + damage.y + damage.z:
		return false
	var remaining := ledger.remaining()
	print("HEALTH_WINDOW from=%d through=%d opening=%d admitted=%d restored=%d withdrawn=%d remaining=%d damage=%d" % [
		through - DAMAGE_WINDOW_SECONDS, through, ledger.opening, ledger.admitted, ledger.restored, ledger.withdrawn, remaining, ledger.damage])
	return ledger.opening + ledger.admitted + ledger.restored == ledger.withdrawn + remaining + ledger.damage


func _sample() -> void:
	var totals: Vector3i = arena.damage_windows.get(_next_sample, Vector3i.ZERO)
	var dps := Vector3(totals) / DAMAGE_WINDOW_SECONDS
	var total_dps := float(totals.x + totals.y + totals.z) / DAMAGE_WINDOW_SECONDS
	print("SAMPLE seconds=%d hp=%d level=%d kills=%d coins=%d gold_total=%d bosses=%d enemies=%d weapon_dps=%.2f hazard_dps=%.2f other_dps=%.2f total_dps=%.2f weapons=%s" % [
		_next_sample, arena._player.hp, arena._build.level, arena._kills, arena._coins, int(arena._journal.values.get("max.gold", 0)),
		arena._boss_kills, arena._enemies.size(), dps.x, dps.y, dps.z, total_dps, arena._build.weapons,
	])
	if arena.trace_xp and _next_sample in XP_CHECKPOINTS:
		_xp_trace_valid = arena.print_xp_trace(str(_next_sample)) and _xp_trace_valid


func _report(finished: bool, stalled: bool) -> bool:
	var result := Profile.new()
	result.load_from(_profile_path)
	var won: bool = arena._settlement_won
	var persisted := finished and _verify_saved_result(result)
	if finished and arena.abyss:
		print("ABYSS_BOUNTY paid=%d gold_total=%d rich_before=%d rich_after=%d" % [arena._abyss_bounty_paid,
			int(arena._journal.values.get("max.gold", 0)), int(_starting_profile.achievement_states.get("rich", 0)),
			int(result.achievement_states.get("rich", 0))])
	if _career_mode:
		print("CAREER_END ", JSON.stringify(_career_snapshot(result)))
	if _solo_weapon:
		print("SOLO_ATTEMPT slots=%d" % arena._build.weapons.size())
	if _collect_passives:
		print("PASSIVE_ATTEMPT ", JSON.stringify({"count": _passives_seen.size(), "ids": _passives_seen.keys(),
			"discards": arena.passive_discards}))
	var final_hp: int = 0 if arena._final_defeated else (arena._final_boss.hp if is_instance_valid(arena._final_boss) else -1)
	print("RESULT status=%s seconds=%.2f frames=%d hp=%d level=%d xp=%d kills=%d bosses=%d coins=%d gold_total=%d dust=%d upgrades=%d crossings=%d merchant=%d purchases=%d guide_charges=%d guides_applied=%d peak_enemies=%d persisted=%s last_hit=%s final_hp=%d" % [
		("win" if won else "loss") if finished else ("stalled" if stalled else "horizon"),
		arena._time, _frames, arena._player.hp, arena._build.level, arena._build.total_xp, arena._kills, arena._boss_kills, arena._coins,
		int(arena._journal.values.get("max.gold", 0)), result.stardust, _choices, _crossings, _first_merchant,
		int(arena._journal.values.get("total.purchases", 0)), int(arena._journal.values.get("total.guide_charges", 0)),
		int(arena._journal.values.get("total.guides", 0)),
		_peak_enemies, persisted, arena._journal.last_hit, final_hp,
	])
	print("DAMAGE ", JSON.stringify(arena._journal.damage_taken))
	if _ritual_mode != "ignore":
		var defeated := bool(arena._journal.values.get(WITCH_RECORD, false))
		var recorded := bool(result.career.get(WITCH_RECORD, false))
		var veyl_unlocked := &"veyl" in result.unlocked_characters
		print("HUNT result wet_kills=%d rites=%d witch_started=%s witch_defeated=%s witch_in_codex=%s veyl_unlocked=%s" % [
			arena._wet_cultist_kills, arena._ritual_index, arena._witch_started,
			defeated, recorded, veyl_unlocked,
		])
		if (finished and (defeated or _starting_profile.career.has(WITCH_RECORD)) != recorded) or (defeated and not veyl_unlocked):
			printerr("FAIL: witch victory did not persist the expected rewards")
			return false
	return not finished or persisted


func _verify_saved_result(result: Profile) -> bool:
	if (not arena._journal.committed or result.load_error != OK or result.recovered_from_backup
		or not FileAccess.file_exists(_profile_path) or not FileAccess.file_exists(_profile_path + Profile.BACKUP_SUFFIX)
		or FileAccess.get_sha256(_profile_path) != FileAccess.get_sha256(_profile_path + Profile.BACKUP_SUFFIX)):
		printerr("FAIL: settlement must be readable from both the primary save and its matching backup")
		return false
	var qualified_clear: bool = arena._final_cleared
	if (int(result.career.get("total.kills", 0)) != int(_starting_profile.career.get("total.kills", 0)) + arena._kills
		or int(result.career.get("total.wins", 0)) != int(_starting_profile.career.get("total.wins", 0)) + int(arena._settlement_won)
		or result.true_ending != (qualified_clear or _starting_profile.true_ending)
		or result.gareth_armor != (qualified_clear or _starting_profile.gareth_armor)):
		printerr("FAIL: saved career or ending flags do not match the actual run")
		return false
	var expected := _expected_stardust()
	if result.stardust != _starting_profile.stardust + expected or result.lifetime_stardust != _starting_profile.lifetime_stardust + expected:
		printerr("FAIL: expected %d additional stardust but saved balance=%d lifetime=%d" % [expected, result.stardust, result.lifetime_stardust])
		return false
	if arena.abyss and not _abyss_bounty_matches(result):
		printerr("FAIL: Abyss bounty amount, one-time settlement credit or saved wealth did not reconcile")
		return false
	if _career_mode:
		var expected_time: float = float(_starting_profile.career.get("total.combat_seconds", 0.0)) + arena._time
		if absf(float(result.career.get("total.combat_seconds", -1.0)) - expected_time) > 0.00001:
			printerr("FAIL: career battle clock did not accrue exactly once")
			return false
		if not _verify_career_revival(result):
			return false
		if not _verify_career_mastery(result):
			return false
		if not _verify_career_evolutions(result):
			return false
		if not _guide_enabled and (arena._journal.values.get("total.guide_charges", 0) > 0 or arena._journal.values.get("total.guides", 0) > 0):
			printerr("FAIL: disabled guide input recorded a charge or offset")
			return false
		if not _guide_enabled and arena._settlement_won and not result.achievement_states.has("no_guide"):
			printerr("FAIL: victory without guide input did not unlock the achievement")
			return false
		if _solo_weapon and arena._settlement_won and arena._build.weapons.size() == 1 and not result.achievement_states.has("solo_weapon"):
			printerr("FAIL: single-weapon victory did not unlock the achievement")
			return false
		if _collect_passives and not _verify_passive_collection(result):
			return false
	return true


func _abyss_bounty_matches(result: Profile) -> bool:
	var qualified: bool = arena._time == 1800.0 and arena._final_cleared and arena._player.hp > 0 \
		and arena._kills >= EXPECTED_ABYSS_BOUNTY_KILLS
	var rank: int = arena._hero.meta.rank(Meta.GOLD)
	@warning_ignore("integer_division")
	var expected := EXPECTED_ABYSS_BOUNTY * (10 + rank) / 10 if qualified else 0
	var total := int(arena._journal.values.get("max.gold", 0))
	var best := maxi(total, _starting_profile.achievement_progress("max.gold"))
	var rich_before := int(_starting_profile.achievement_states.get("rich", 0))
	var rich_expected := maxi(rich_before, int(best >= EXPECTED_RICH_GOLD))
	return arena._abyss_bounty_paid == expected and arena.bounty_payment_calls == int(qualified) \
		and not arena.bounty_paid_before_settlement and total >= expected \
		and result.achievement_progress("max.gold") == best \
		and int(result.achievement_states.get("rich", 0)) == rich_expected


func _verify_passive_collection(result: Profile) -> bool:
	var expected := maxi(int(_starting_profile.career.get("max.passive_kinds", 0)), _passives_seen.size())
	if int(result.career.get("max.passive_kinds", 0)) != expected or (expected == Build.PASSIVES.size()
			and not result.achievement_states.has("passive_all")):
		printerr("FAIL: recorded passive collection differs from distinct passives observed in play")
		return false
	return true


func _verify_career_revival(result: Profile) -> bool:
	var expected := _starting_profile.revivals + int(arena._revival_used)
	var gareth_expected := expected >= 5 or Characters.GARETH in _starting_profile.unlocked_characters
	if result.revivals != expected or (Characters.GARETH in result.unlocked_characters) != gareth_expected:
		printerr("FAIL: using a revival must increment the career count once and unlock Gareth at five")
		return false
	return true


func _verify_career_mastery(result: Profile) -> bool:
	var summary := {}
	var total := 0
	for kind: StringName in Meta.CODEX:
		var before := int(_starting_profile.hazard_kills.get(kind, 0))
		var gained: int = arena.mastery_kills.get(kind, 0)
		var after := int(result.hazard_kills.get(kind, 0))
		var unlocked := before < Meta.KILL_GOAL and after >= Meta.KILL_GOAL
		if after != before + gained:
			printerr("FAIL: career mastery count differs from battle kills: ", kind)
			return false
		if unlocked and not result.achievement_states.has("master_" + String(kind)):
			printerr("FAIL: reaching a career mastery goal did not unlock its achievement: ", kind)
			return false
		total += gained
		summary[kind] = {"before": before, "gained": gained, "after": after, "unlocked": unlocked}
	if int(result.career.get("total.hazard", 0)) != int(_starting_profile.career.get("total.hazard", 0)) + total:
		printerr("FAIL: saved total hazard kills differ from the observed last hits")
		return false
	print("CAREER_HAZARDS ", JSON.stringify(summary))
	return true


func _verify_career_evolutions(result: Profile) -> bool:
	var newly_recorded: Array[StringName] = []
	for id: StringName in Build.WEAPONS:
		var key := "seen.evolution." + String(id)
		var known := bool(_starting_profile.career.get(key, false))
		var performed: bool = id in arena.observed_evolutions
		var saved := bool(result.career.get(key, false))
		if saved != (known or performed) or (performed and not result.achievement_states.has("evo_" + String(id))):
			printerr("FAIL: career evolution did not reconcile: ", id)
			return false
		if performed and not known:
			newly_recorded.append(id)
	print("CAREER_EVOLUTIONS ", JSON.stringify({"performed": arena.observed_evolutions, "newly_recorded": newly_recorded}))
	return true


func _expected_stardust() -> int:
	# Recompute from the replay's battle results, not the settlement's cached reward totals.
	var seen: Dictionary = arena._journal.values
	var base: float = arena._time / 60.0 * 5.0 + arena._kills * 0.1 + arena._boss_kills * 50
	base += 50 if seen.has("seen.boss.storm_dragon") else 0
	base += 100 if seen.has(WITCH_RECORD) else 0
	base += 100 if arena._settlement_won else 0
	base += 300 if arena._final_cleared else 0
	var abyss_minutes := floori(maxf(0.0, arena._time - 1200.0) / 60.0) if arena.abyss else 0
	return floori(base * (1.0 + 0.5 * abyss_minutes))
