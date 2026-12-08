extends Node3D

const Soundscape = preload("res://game/soundscape.gd")
const EndingView = preload("res://game/ending_view.gd")
const Daily = preload("res://game/daily_challenge.gd")
const Journal = preload("res://game/run_journal.gd")
const GroundDropCache = preload("res://game/ground_drop_cache.gd")
const Meta = preload("res://game/meta_progression.gd")
const Characters = preload("res://game/characters.gd")
const CharacterTraits = preload("res://game/character_traits.gd")
const Economy = preload("res://game/run_economy.gd")
const MerchantMenu = preload("res://game/merchant_menu.gd")
const PixelCamera = preload("res://game/camera_snap.gd")
const WoodlandShadow = preload("res://game/woodland_shadow.gd")
const WOODLAND_GRADE := preload("res://game/woodland_grade.gdshader")
const Chronicle := preload("res://game/chronicle/palette.gd")
const ArtPreview = preload("res://game/art_preview.gd")
const Painted = preload("res://game/painted_world.gd")
const ArtStyle = preload("res://game/art_style_catalog.gd")
const EnemyDirector = preload("res://game/enemy_director.gd")
const EnemyCatalog = preload("res://game/enemy_catalog.gd")
const Expedition = preload("res://game/expedition.gd")
const Biomes = preload("res://game/biomes.gd")
const TerrainRules = preload("res://game/terrain_rules.gd")
const WeatherCombos = preload("res://game/hazards/weather_combos.gd")
const VolumeWeather = preload("res://game/hazards/volume_weather.gd")
const RegionalWeather = preload("res://game/hazards/regional_weather.gd")
const ConductiveWater = preload("res://game/hazards/conductive_water.gd")
const StormForesight = preload("res://game/storm_foresight.gd")
const CrowdVisuals = preload("res://game/enemy_crowd_visuals.gd")
const CrowdWalls = preload("res://game/crowd_walls.gd")
const FxPool = preload("res://game/fx_pool.gd")
const ImpactParticles = preload("res://game/impact_particles.gd")
const EnemyGrid = preload("res://game/enemy_grid.gd")
const ActorPool = preload("res://game/actor_pool.gd")
const Actor = preload("res://game/actor.gd")
const PixelFx = preload("res://game/fx.gd")
const Ruins = preload("res://game/ruins.gd")
const REWARD_RELOCATION_RADII := [0.75, 1.3, 2.0, 3.0, 4.5]
const TIMED_BATTLE_VISUAL := &"timed_battle_visual"
const Hud = preload("res://game/hud.gd")
const Storm = preload("res://game/storm.gd")
const TROLL_BURN_SECONDS := 5.0
const METEOR_EVASION_CELL := 4.0
const METEOR_KNOCKBACK_SECONDS := 0.20
const AmbientWeather = preload("res://game/ambient_weather.gd")
const Meteor = preload("res://game/meteor.gd")
const Lightning = preload("res://game/hazards/lightning.gd")
const AcidRain = preload("res://game/hazards/acid_rain.gd")
const IceCollapse = preload("res://game/hazards/ice_collapse.gd")
const BossActor = preload("res://game/boss_actor.gd")
const WildWrath = preload("res://game/wild_wrath.gd")
const WrathElement = preload("res://game/wrath_element.gd")
const EncounterPart = preload("res://game/bosses/encounter_part.gd")
const StormDragon = preload("res://game/bosses/storm_dragon.gd")
const PlagueWitch = preload("res://game/bosses/plague_witch.gd")
const PoisonBottle = preload("res://game/bosses/poison_bottle.gd")
const BossFire = preload("res://game/bosses/fire_patch.gd")
const ScorchDemon = preload("res://game/bosses/scorch_demon.gd")
const SnowMaiden = preload("res://game/bosses/snow_maiden.gd")
const EarthColossus = preload("res://game/bosses/earth_colossus.gd")
const ColossusRock = preload("res://game/bosses/colossus_rock.gd")
const GargoyleLord = preload("res://game/gargoyle_lord.gd")
const Profile = preload("res://game/profile.gd")
const RunBuild = preload("res://game/run_build.gd")
const ElementalSpells = preload("res://game/elemental_spells.gd")
const UpgradeMenu = preload("res://game/upgrade_menu.gd")
const SpellFireZone = preload("res://game/spell_fire_zone.gd")
const FIRE_SHEET := preload("res://assets/fx/fireball.png")
const SCORCHED_BONES := preload("res://assets/actors/scorched-bones.svg")
const SCORCHED_BONES_FRAME := {"frameSize": [36, 22], "pivot": [18, 11], "fps": 0.4, "loop": false, "columns": 1, "frames": 1}
const ARCANE_SHEET := preload("res://assets/fx/arcane-orb.png")
const CAMPFIRE_SHEET := preload("res://assets/fx/campfire.png")
const IMPACT_SHEET := preload("res://assets/fx/hit-spark.png")
const ICE_IMPACT_SHEET := preload("res://assets/fx/ice-shatter.png")
const FIRE_TRAIL_INTERVAL := 0.045
const COVER_RAY_OFFSET := EnemyGrid.COVER_RAY_OFFSET
const WALL_CONTACT_INSET := 0.002
const PROJECTILE_HIT_RADIUS := 0.44
const CAMERA_OFFSET := Vector3(0, 16, 13)
const WORLD_VIEW_SIZE := Vector2i(480, 270)
const MAGE_SPEED := 4.7
const CAMPFIRE_AT := Vector3(-1.55, 0.04, 0.2)
const GAMEPAD_AXES := {
	&"move_west": [JOY_AXIS_LEFT_X, -1.0], &"move_east": [JOY_AXIS_LEFT_X, 1.0],
	&"move_north": [JOY_AXIS_LEFT_Y, -1.0], &"move_south": [JOY_AXIS_LEFT_Y, 1.0],
	&"guide": [JOY_AXIS_TRIGGER_RIGHT, 1.0],
}
const ANY_JOYPAD := -1
const GAMEPAD_BUTTONS := {
	&"pause": JOY_BUTTON_START,
	&"build": JOY_BUTTON_LEFT_SHOULDER,
	&"build_previous": JOY_BUTTON_DPAD_LEFT,
	&"build_next": JOY_BUTTON_DPAD_RIGHT,
	&"build_discard": JOY_BUTTON_A,
	&"shadow_step": JOY_BUTTON_RIGHT_SHOULDER,
	&"interact": JOY_BUTTON_X,
	&"compass": JOY_BUTTON_Y,
	&"map_menu": JOY_BUTTON_BACK,
	&"restart_settlement": JOY_BUTTON_X,
}
const BOSS_ARRIVAL := 480.0
const DRAGON_ARRIVAL := 900.0
const WITCH_ARRIVAL := 1080.0
const RAIN_HUNT_GOAL := 100
const RITUAL_TIMES := [360.0, 660.0, 840.0]
const RITUAL_RADIUS := 7.0
const RITUAL_WAVE_RADII := [4.8, 3.6, 2.4]
const RITUAL_SPAWN_REACH := 12.0
const RUSH_ARRIVAL := 600.0
const RUSH_LIMIT := 900.0
const BOSS_GOLD := 100
const FINAL_ARRIVAL := 1200.0
const ABYSS_LIMIT := 1800.0
const BOLT_COUNT := 10
const BOLT_INTERVAL := 1.5
const BOLT_PLAYER_RECOVERY := 0.45
const MAX_ENEMIES := 500
# 8 milestone elites, 4 concurrent bosses, 4 final echoes, and up to 3 regional phase units.
const ENCOUNTER_ENEMY_RESERVE := 19
const RITUAL_ENEMY_RESERVE := 4
const MAX_PROJECTILES := 200
const MAX_DROPS := 160
const XP_COLORS := {1: Color("#9ef5bf"), 5: Color("#78d8fd"), 20: Color("#fcd488")}
const XP_DROP_FRAMES := {1: 0, 5: 1, 20: 2}
const DROP_ICONS := preload("res://assets/hud/battle-drops.svg")
const COIN_DROP_FRAME := 3
const COIN_PICKUP_REACH := 0.72
const COIN_RESTORE_REACH := 3.0
const COIN_CACHE_SCAN_INTERVAL := 0.20
const COIN_CACHE_RELEASE_LIMIT := 4
const XP_TRAIL_INTERVAL := 0.045
const XP_TRAIL_BUDGET := 12
const XP_CACHE_SCAN_INTERVAL := 0.20
const XP_CACHE_RELEASE_LIMIT := 4
const HEAL_POTION := &"heal_potion"
const REVIVAL_CROSS := &"revival_cross"
const WEATHER_COMPASS := &"weather_compass"
const MAGNET_FLOWER := &"magnet_flower"
const CHEST_ART := preload("res://assets/hud/treasure-chest.svg")
const ITEM_TEXTURES := {
	HEAL_POTION: preload("res://assets/hud/health-potion.svg"),
	REVIVAL_CROSS: preload("res://assets/hud/revival-cross.svg"),
	WEATHER_COMPASS: preload("res://assets/hud/weather-compass.svg"),
	MAGNET_FLOWER: preload("res://assets/hud/magnet-flower.svg"),
}
const LEVEL_CHOICES: Array[StringName] = [&"upgrade_1", &"upgrade_2", &"upgrade_3"]
const INPUT_BINDINGS := {
	&"move_west": [KEY_A, KEY_LEFT], &"move_east": [KEY_D, KEY_RIGHT],
	&"move_north": [KEY_W, KEY_UP], &"move_south": [KEY_S, KEY_DOWN],
	&"guide": [KEY_SPACE], &"restart": [KEY_R],
	&"shadow_step": [KEY_SHIFT],
	&"restart_settlement": [],
	&"sound": [KEY_V], &"interact": [KEY_E], &"compass": [KEY_Q],
	&"pause": [KEY_ESCAPE], &"build": [KEY_TAB], &"map_menu": [KEY_F10],
	&"build_previous": [], &"build_next": [], &"build_discard": [],
	&"upgrade_1": [KEY_1], &"upgrade_2": [KEY_2], &"upgrade_3": [KEY_3],
}

class Shot:
	var target_life := 0
	var view: Node3D
	var direction: Vector3
	var target: Actor
	var remaining := 1.35
	var type := RunBuild.ARCANE
	var damage := 15
	var burn_seconds := 0.0
	var burn_damage := 0
	var trail_wait := 0.0

class ExtraThunder:
	var warned_at: float
	var first_at: float
	var first_warning_impact_at := -INF
	var next_marker_at: float
	var interval: float
	var remaining: int
	var shift: Vector3

@export var biome: StringName = Biomes.WOODS
@export var abyss := false
@export var character := Characters.MAUD
@export var holy_armor := false
var _skin: StringName = &""
var _rush := false
@export var profile_path := Profile.DEFAULT_PATH
var art_preview_requested := false
var chronicle_requested := false
var _art_preview: ArtPreview
var _motion_lab := false
var _lab_mob := 0
var _lab_split_mob := 0
var _lab_boss := 0
var _lab_weather := 0

var _world: Ruins
var _terrain := TerrainRules.new()
var _regional_weather := RegionalWeather.new()
var _volumes := VolumeWeather.new()
var _combos := WeatherCombos.new()
var _companion_started := false
var _rage_opened := false
var _player: Actor
var _camera: PixelCamera
var _world_view: SubViewport
var _hud: Hud
var _enemies: Array[Actor] = []
var crowd_motion_enabled := true
var _crowd_static_rays := false
var _crowd_ice_rays := false
var _ice_ray_bounds := AABB()
var _wall_query := PhysicsRayQueryParameters3D.new()
var _enemy_grid := EnemyGrid.new()
var _enemy_grid_pending := false
var _homing_cache: Dictionary[Vector3, Actor] = {}
var _actor_pool := ActorPool.new()
var _crowd_visuals := CrowdVisuals.new()
var _fx_pool := FxPool.new()
var _particles := ImpactParticles.new()
var _campfire_fx: PixelFx
var _free_shots: Array[Shot] = []
var _enemy_director := EnemyDirector.new()
var _coins := 0
var _sound := Soundscape.new()
var _ending: EndingView
var _journal := Journal.new()
var _daily_day := ""
var _coin_fraction := 0.0
var _pending_hazard_kills: Dictionary = {}
var _economy := Economy.new()
var _shop: MerchantMenu
var _hero := CharacterTraits.new()
var _field_items: Array[Node3D] = []
var _healing_item_used := false
var _has_revival := false
var _revival_used := false
var _wastes_flushed := false
var _loot_rng := RandomNumberGenerator.new()
var _coin_drops: Array[Node3D] = []
var _coin_cache := GroundDropCache.new()
var _next_coin_cache_scan := 0.0
var _shots: Array[Shot] = []
var _orbs: Array[Node3D] = []
var _free_pickup_icons: Array[Sprite3D] = []
var _xp_cache := GroundDropCache.new()
var _next_xp_cache_scan := 0.0
var _next_xp_trail := 0.0
var _arcane_data: Dictionary
var _fire_data: Dictionary
var _meteor_data: Dictionary
var _lightning_data: Dictionary
var _acid_data: Dictionary
var _impact_data: Dictionary
var _ice_impact_data: Dictionary
var _move_direction := Vector3.BACK
var _time := 0.0
var _pending_weather_step := 0.0
var _step_unrecorded_rain_from := INF
var _step_unrecorded_snow := 0.0
var _storm := Storm.new()
var _ambient_weather := AmbientWeather.new()
var _meteors: Array[Meteor] = []
var _meteor_evasion_cells: Dictionary[Vector2i, PackedVector3Array] = {}
var _use_meteor_evasion_cells := false
var _meteor_countdown := 0
var _aftermath_live := 0
var _strikes: Array[Lightning] = []
var _rains: Array[AcidRain] = []
var _bolts_left := 0
var _extra_thunder: Array[ExtraThunder] = []
var _thunder_outlook_at := INF
var _thunder_first_at := -INF
var _thunder_first_warning_impact_at := -INF
var _thunder_control_ready := -INF
var _thunder_locked := false
var _thunder_locked_point := Vector3.ZERO
var _foresight: StormForesight
var _next_bolt_at := 0.0
var _thunder_interval := BOLT_INTERVAL
var _thunder_shift := Vector3.ZERO
var _profile := Profile.new()
var _boss: BossActor
var _active_bosses: Array[BossActor] = []
var _final_boss: WildWrath
var _final_spawned := false
var _final_defeated := false
var _final_cleared := false
var _run_finished := false
var _settlement_won := false
var _abyss_bounty_paid := 0
var _boss_kills := 0
var _paid_boss_dust := 0
var _deferred_rewards := Profile.DeferredRewards.new()
var _boss_started := false
var _dragon_started := false
var _witch_started := false
var _witch: PlagueWitch
var _wet_cultist_kills := 0
var _ritual_rain: AcidRain
var _ritual_index := 0
var _ritual_wave_at := INF
var _poison_bottles: Array[PoisonBottle] = []
var _boss_bonus_dust := 0
var _settlement_reward: Dictionary[StringName, int] = {}
var _boss_intro := 0.0
var _boss_arrivals: Array[BossActor] = []
var _boss_fires: Array[BossFire] = []
var _colossus_rocks: Array[ColossusRock] = []
var _boss_treasures: Array[Node3D] = []
var _waiting_chest: StringName = &""
var _passive_cursor := 0
var _knockback := Vector3.ZERO
var _knockback_time := 0.0
var _goblin_at := 30.0
var _sun: DirectionalLight3D
var _shake_until := 0.0
var _spawn_wait := 3.0
var _build := RunBuild.new()
var _elemental := ElementalSpells.new()
var _life_steal_fraction := 0.0
var _upgrade_menu: UpgradeMenu
var _fire_cooldown := 0.0
var _fire_burst: Array[float] = []
var _fire_zones: Array[SpellFireZone] = []
var _orbiters: Array[PixelFx] = []
var _kills := 0
var _rng := RandomNumberGenerator.new()
var run_seed_override := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bind_controls()
	get_window().min_size = WORLD_VIEW_SIZE
	var route := Expedition.take()
	_daily_day = route.get("daily_day", "")
	_rush = bool(route.get("rush", false)) and _daily_day.is_empty()
	if _daily_day.is_empty():
		if run_seed_override == 0:
			_rng.randomize()
			_loot_rng.randomize()
		else:
			_rng.seed = run_seed_override
			_loot_rng.seed = run_seed_override ^ 0x40b62e17
	else:
		_rng.seed = Daily.seed_for(_daily_day)
		_loot_rng.seed = _rng.seed ^ 0x40b62e17
	biome = route.get("biome", biome) if _daily_day.is_empty() else Daily.map_for(_daily_day)
	abyss = route.get("abyss", abyss) and _daily_day.is_empty() and not _rush
	profile_path = route.get("profile_path", profile_path)
	chronicle_requested = route.get("chronicle", chronicle_requested)
	var preview_requested := art_preview_requested or ArtPreview.requested()
	_motion_lab = ArtPreview.lab_requested()
	if _motion_lab:
		profile_path = ArtPreview.LAB_PROFILE_PATH
		_enemy_director.spawning = false
	elif preview_requested and profile_path == Profile.DEFAULT_PATH:
		profile_path = ArtPreview.PROFILE_PATH
	add_child(_sound)
	_sound.start_map(biome)
	_configure_biome_weather()
	_storm.pick_first(_rng)
	_profile.load_from(profile_path)
	if _motion_lab:
		_profile.unlocked_characters.assign(Characters.ORDER)
	character = route.get("character", character)
	if character not in _profile.unlocked_characters:
		character = Characters.MAUD
	var requested_skin: StringName = route.get("skin", &"")
	if requested_skin == &"" and route.get("holy_armor", holy_armor):
		requested_skin = &"holy_armor"
	_skin = requested_skin if _profile.valid_skin(character, requested_skin) else &""
	holy_armor = _skin == &"holy_armor"
	_hero.select(character)
	if _daily_day.is_empty():
		_hero.meta.configure(_profile.upgrades, _profile.hazard_kills)
	else:
		character = Characters.MAUD
		holy_armor = false
		_skin = &""
		_hero.select(character)
	_arcane_data = _read_metadata("arcane-orb")
	_fire_data = _read_metadata("fireball")
	_meteor_data = _read_metadata("meteor")
	_lightning_data = _read_metadata("lightning-strike")
	_acid_data = _read_metadata("acid-rain")
	_impact_data = _read_metadata("hit-spark")
	_ice_impact_data = _read_metadata("ice-shatter")
	_world = Ruins.new()
	if preview_requested or chronicle_requested:
		_art_preview = ArtPreview.new()
		add_to_group(Painted.GROUP)
		_world.preview_floor = ArtStyle.floor_for(biome)
		_world.chronicle = chronicle_requested
	_world.configure(biome, _rng.seed)
	_terrain.configure(biome, _world)
	_regional_weather.ice_collapse.seed_from(_rng.seed)
	add_child(_world)
	_add_lighting()
	if _art_preview != null and biome == Biomes.WOODS:
		_art_preview.woodland_sun = _sun
	_setup_world_view()
	add_child(_actor_pool)
	add_child(_crowd_visuals)
	_fx_pool.painted = _art_preview != null
	add_child(_fx_pool)
	_particles.painted = _art_preview != null
	add_child(_particles)
	_player = _make_actor(&"mage", Vector3.ZERO)
	_hero.apply_start(_player, _build)
	if _skin != &"":
		_player.sprite.texture = Characters.SKINS[_skin][2]
	_hud = Hud.new()
	_hud.painted_mode = _art_preview != null
	_hud.chronicle = chronicle_requested
	_hud.painted_woodland = _art_preview != null and biome == Biomes.WOODS
	_crowd_visuals.woodland_palette = _hud.painted_woodland
	_crowd_visuals.chronicle = chronicle_requested
	add_child(_hud)
	_player.sprite.hide()
	if _art_preview != null and _art_preview.attach(_player, character, _skin):
		_hud.player_silhouette.hide()
	_update_camera(1.0)
	_hud.configure_rain(_acid_data)
	if _art_preview != null:
		_hud.use_painted_weather()
	_hud.configure_snow(_read_metadata("blizzard"))
	var map_name := ("每日·" if _daily_day != "" else ("极速·" if _rush else "")) + String(Biomes.DATA[biome]["name"])
	if _art_preview != null and not chronicle_requested:
		map_name += " · 美术预览"
	_hud.set_map_name(map_name, abyss, _hero.data["name"], _player.max_hp, biome == Biomes.FROST, _hero.data["trait"])
	_upgrade_menu = UpgradeMenu.new()
	_hud.add_child(_upgrade_menu)
	_upgrade_menu.selected.connect(_choose_upgrade)
	_shop = MerchantMenu.new()
	_hud.add_child(_shop)
	_shop.requested.connect(_purchase)
	_shop.closed.connect(_close_shop)
	_ending = EndingView.new()
	_hud.add_child(_ending)
	if chronicle_requested:
		for overlay in [_upgrade_menu, _shop, _ending]:
			Chronicle.bind_overlay(overlay)
	_ending.closed.connect(_on_ending_closed)
	_update_hud()
	if not _motion_lab:
		_spawn(&"skeleton", Vector3(-4.4, 0, 1.8))
		_spawn(&"skeleton", Vector3(5.2, 0, -1.0))
	else:
		_hud.show_notice("F5 普通 · Shift+F5 分裂精英 · F6 首领 · F7 特殊 · F8 受击 · F9 换阶段", _time)
	_campfire_fx = _make_fx(CAMPFIRE_SHEET, _read_metadata("campfire"), 0.015, CAMPFIRE_AT)
	_campfire_fx.global_basis = _camera.global_basis
	if biome == Biomes.KING:
		_drop_chest(Biomes.THRONE_LOOT)
	get_tree().root.get_node("DesktopShutdown").closing.connect(_on_desktop_closing)


func _unhandled_key_input(event: InputEvent) -> void:
	if not _motion_lab or _run_finished or _player == null or get_tree().paused or not event.is_pressed() or event.is_echo():
		return
	var keyboard := event as InputEventKey
	var key := keyboard.physical_keycode
	if key < KEY_F5 or key > KEY_F12 or key == KEY_F10:
		return
	_lab_action(key, keyboard.shift_pressed)
	get_viewport().set_input_as_handled()


func _lab_action(key: Key, split := false) -> void:
	var at := _open_wave_position(_player.position, Vector3(3.2, 0.0, -1.0))
	match key:
		KEY_F5:
			var roster := [&"skeleton", &"goblin", &"bat", &"werewolf", &"cultist", &"gargoyle", &"troll"]
			if _ordinary_enemy_slots() > 0:
				if split:
					var elite := _spawn(roster[_lab_split_mob], at)
					_enemy_director.make_elite(self, elite, &"split")
					_lab_split_mob = (_lab_split_mob + 1) % roster.size()
				else:
					_spawn(roster[_lab_mob], at)
					_lab_mob = (_lab_mob + 1) % roster.size()
		KEY_F6:
			if not _boss_started:
				_spawn_boss(at)
		KEY_F7:
			_lab_spawn_optional_boss(at)
		KEY_F8:
			_hurt_player(1)
		KEY_F9:
			_lab_next_boss_phase()
		KEY_F11:
			_drop_chest(at)
			_drop_field_item(at + Vector3.BACK * 0.8, HEAL_POTION)
			_drop_field_item(at + Vector3.RIGHT * 0.8, WEATHER_COMPASS)
			_economy._try_arrive(self)
		KEY_F12:
			var sample := [Storm.THUNDER, Storm.METEOR, Storm.MAGMA, Storm.FLOOD, Storm.BLIZZARD, Storm.TORNADO, Storm.ACID, Storm.QUAKE]
			_start_disaster(sample[_lab_weather])
			_lab_weather = (_lab_weather + 1) % sample.size()


func _lab_next_boss_phase() -> void:
	if not is_instance_valid(_boss) or _boss.hp <= 0:
		return
	if _boss is WildWrath:
		var wrath := _boss as WildWrath
		var echo := wrath.exposed_element() if wrath.invulnerable() else null
		if echo != null:
			_damage_enemy(echo, echo.hp)
		elif wrath.phase < 3:
			var target_hp := WildWrath.SPLIT_AT if wrath.phase == 1 else WildWrath.RAGE_AT
			_damage_enemy(wrath, maxi(0, wrath.hp - target_hp))
	elif _boss.phase == 1:
		_damage_enemy(_boss, maxi(0, _boss.hp - floori(_boss.max_hp * 0.5)))


func _lab_spawn_optional_boss(at: Vector3) -> void:
	var id := [&"plague_witch", &"storm_dragon", &"wild_wrath"][_lab_boss] as StringName
	_lab_boss = (_lab_boss + 1) % 3
	for boss in _active_bosses:
		if boss.encounter_id == id and boss.hp > 0:
			return
	var boss: BossActor
	match id:
		&"plague_witch": boss = PlagueWitch.new()
		&"storm_dragon": boss = StormDragon.new()
		_: boss = WildWrath.new()
	if boss is PlagueWitch:
		_witch = boss
	elif boss is WildWrath:
		_final_boss = boss
	boss.setup(self)
	_register_boss(boss, at)


func _configure_biome_weather() -> void:
	match biome:
		Biomes.WASTES: _storm.configure([Storm.METEOR], [Storm.METEOR, Storm.MAGMA, Storm.QUAKE])
		Biomes.FROST: _storm.configure([Storm.BLIZZARD], [Storm.BLIZZARD, Storm.TORNADO])
		Biomes.KING: _storm.configure([Storm.QUAKE], [Storm.QUAKE, Storm.TORNADO, Storm.FLOOD])


func _physics_process(delta: float) -> void:
	if _ending.visible:
		return
	if Input.is_action_just_pressed(&"sound"):
		_hud.show_notice("音量：%s" % Soundscape.cycle_level(), _time)
	if Input.is_action_just_pressed(&"map_menu"):
		if not _save_before_leaving(true):
			return
		get_tree().paused = false
		Expedition.return_to_menu(get_tree(), abyss, profile_path, character, holy_armor, _skin, _rush)
		return
	if Input.is_action_just_pressed(&"restart") or (_run_finished and Input.is_action_just_pressed(&"restart_settlement")):
		if not _save_before_leaving(true):
			return
		get_tree().paused = false
		var result := Expedition.start(get_tree(), biome, abyss, profile_path, character, holy_armor, _daily_day, _skin, _rush, chronicle_requested)
		if result != OK:
			push_error("Cannot restart selected map: %s" % error_string(result))
		return
	if _run_finished:
		return
	if _shop.visible:
		_tick_shop_input()
		return
	if _player.hp <= 0 and _resolve_downed_player():
		return
	if not _build.choices.is_empty():
		for i in range(LEVEL_CHOICES.size()):
			if Input.is_action_just_pressed(LEVEL_CHOICES[i]):
				_choose_upgrade(i)
				break
		return
	if Input.is_action_just_pressed(&"pause") and _player.hp > 0:
		get_tree().paused = not get_tree().paused
	if get_tree().paused:
		_update_hud()
		return
	if _pending_weather_step > 0.0:
		var pending := _pending_weather_step
		_pending_weather_step = 0.0
		_tick_storm(pending)
		if _run_finished or _player.hp <= 0:
			_update_hud()
			return
	if Input.is_action_pressed(&"build"):
		_manage_passives()
	if Input.is_action_just_pressed(&"interact") and _interact_with_landmark():
		return
	if Input.is_action_just_pressed(&"compass"):
		_economy.use_compass(self)
	if _boss_intro > 0.0:
		_boss_intro = maxf(0.0, _boss_intro - delta)
		delta *= 0.34
	_advance_battle_step(delta)
	_step_unrecorded_rain_from = INF
	_step_unrecorded_snow = 0.0


func _advance_battle_step(delta: float) -> void:
	var time_limit := RUSH_LIMIT if _rush else (ABYSS_LIMIT if abyss else INF)
	var step_started_at := _time
	_time = minf(_time + delta, time_limit)
	# Keep the overlap before weather upkeep retires any expired events.
	if step_started_at < _time:
		_step_unrecorded_rain_from = step_started_at
		_step_unrecorded_snow = _regional_weather.blizzard_duration_between(step_started_at, _time)
	if _time >= time_limit:
		# Rush never reaches the 15:00 boss phase that normally awards this unlock.
		if _rush and biome == Biomes.FROST and _player.hp > 0:
			_defer_character_unlock(Characters.AISHA)
		_finish_run()
		return
	_ambient_weather.advance(biome, _time)
	_prepare_acid()
	for meteor in _meteors:
		meteor.prepare_heat(_time)
	_volumes.sync_flood_fronts(_time)
	if biome == Biomes.FROST:
		for boss in _active_bosses:
			if boss is SnowMaiden:
				boss.expire_wall(_time)
	_terrain.step(self)
	_economy.advance(self)
	if _player.hp <= 0:
		_update_hud()
		return
	var terrain_tick := _terrain.consume_damage_tick(_time)
	_volumes.expire_throws(_time)
	_enemy_grid_pending = true
	_tick_player(delta, terrain_tick)
	if not _run_finished:
		_hero.advance(self, delta)
	_enemy_grid_pending = false
	if _run_finished or _player.hp <= 0:
		_enemy_grid.ready = false
		if not _run_finished:
			# A lethal terrain tick still applies to enemies already standing in it.
			if terrain_tick:
				_terrain.apply_enemy_damage(self)
			_update_hud()
		return
	_tick_boss(delta)
	_tick_enemies(delta)
	if terrain_tick:
		_terrain.apply_enemy_damage(self)
		if _run_finished:
			return
	# Only make a post-movement snapshot if projectile or area work needs one.
	_enemy_grid_pending = true
	_enemy_director.advance_attacks(self, delta)
	if _player.hp <= 0:
		_enemy_grid_pending = false
		_enemy_grid.ready = false
		_update_hud()
		return
	_tick_shots(delta)
	if not _run_finished:
		_tick_fire_zones()
	if not _run_finished:
		_elemental.advance(self, delta)
	_enemy_grid_pending = false
	_enemy_grid.ready = false
	if _run_finished:
		return
	# A spell can burst an ember and down the player before the pickup stage.
	if _player.hp <= 0:
		_update_hud()
		return
	# Capture the clock before XP can pause this frame or weather retires an expired flood.
	_journal.track_flood_survival(self)
	_tick_treasures()
	_tick_field_items()
	_tick_coins()
	_tick_orbs(delta)
	_tick_spawn(delta)
	# Count survived rain before hazard upkeep retires expired rain zones.
	_record_step_rain()
	if get_tree().paused:
		# The pickup has paused future steps; this battle step has already elapsed.
		_record_step_snow()
		_journal.exposure(self, delta)
		_pending_weather_step = delta
		# An upgrade defers periodic damage, not the presentation of the current step.
		_volumes.retire_expired_visuals(self)
		_retire_expired_boss_fires()
		_regional_weather.sync_fissure_presentation(_time)
		for bottle in _poison_bottles:
			bottle.sync_presentation(_time)
		_sync_weather_sound()
		_update_storm_light()
		_update_hud()
		return
	_tick_storm(delta)
	if _run_finished:
		return
	_particles.advance(delta)
	if _player.hp > 0:
		_record_step_snow()
		_journal.exposure(self, delta)
	_update_camera(1.0 - exp(-delta * 9.0))
	_hud.critical_numbers.advance(delta)
	_update_hud()


func _record_step_rain() -> void:
	if _step_unrecorded_rain_from < _time:
		_journal.track_acid_survival(self, _step_unrecorded_rain_from, _time)
		_step_unrecorded_rain_from = INF


func _record_step_snow() -> void:
	_journal.track_blizzard_survival(_step_unrecorded_snow)
	_step_unrecorded_snow = 0.0


func _tick_shop_input() -> void:
	if Input.is_action_just_pressed(&"interact") or Input.is_action_just_pressed(&"pause") or Input.is_action_just_pressed(&"ui_cancel"):
		_close_shop()
		return
	for i in range(Economy.ORDER.size()):
		if Input.is_action_just_pressed(StringName("shop_%d" % i)):
			_purchase(Economy.ORDER[i])
			return


func _interact_with_landmark() -> bool:
	match _economy.nearby(self):
		&"merchant":
			get_tree().paused = true
			_shop.open_for(self)
			return true
		&"altar":
			_economy.activate_altar(self)
	return false


func _purchase(id: StringName) -> void:
	if _shop.visible:
		_shop.refresh(self, _economy.buy(self, id))


func _close_shop() -> void:
	_shop.hide()
	get_tree().paused = false
	_update_hud()


func _tick_player(delta: float, terrain_tick := false) -> void:
	var input := Input.get_vector(&"move_west", &"move_east", &"move_north", &"move_south")
	var axis := Vector3(input.x, 0, input.y)
	if axis.length_squared() > 0.01:
		_move_direction = axis.normalized()
	# Opposite presses cancel movement, not the new input used to break a tornado's pull.
	if Input.is_action_just_pressed(&"move_west") or Input.is_action_just_pressed(&"move_east") or Input.is_action_just_pressed(&"move_north") or Input.is_action_just_pressed(&"move_south"):
		if _volumes.escape(self) and (_player.hp <= 0 or _run_finished):
			return
	var stunned := _player.stun_time > 0.0
	if character == Characters.VEYL and Input.is_action_just_pressed(&"shadow_step"):
		_hero.shadow_step(self, _move_direction)
	var previous_guide := _storm.guide_ready_at
	_storm.charge(delta, _time, Input.is_action_pressed(&"guide") and not stunned, _move_direction)
	if _storm.guide_ready_at > previous_guide:
		_journal.add("total.guide_charges")
	if _knockback_time > 0.0:
		_player.advance(_knockback, 8.8, delta, false)
		_knockback_time = _knockback_time - delta if _knockback_time > delta + Actor.MOTION_CLOCK_EPSILON else 0.0
	else:
		var previous_distance := _player.paint_distance
		_player.advance(axis, _move_speed(), delta)
		if _hud.painted_woodland and _player.paint_moving and _player.paint_distance > previous_distance:
			_woodland_footstep(previous_distance, axis)
	if _world.follow(_player.position):
		_retire_distant_enemies()
	_terrain.resolve_ice_footing(self, delta)
	if _player.hp <= 0:
		return
	_terrain.resolve_recovery(self, delta)
	_terrain.refresh_warmth(self)
	if terrain_tick:
		_terrain.apply_player_damage(self)
		if _run_finished or _player.hp <= 0:
			return
	if not stunned:
		_tick_weapons(delta)


func _retire_distant_enemies() -> void:
	var focus := Ruins.chunk_at(_player.position)
	for i in range(_enemies.size() - 1, -1, -1):
		var enemy := _enemies[i]
		# Fixed chest waves are scheduled only once, so their rewards must stay in play.
		if enemy.wave_chest or enemy is BossActor or enemy is EncounterPart or enemy is WrathElement:
			continue
		var gap := (Ruins.chunk_at(enemy.position) - focus).abs()
		if gap.x <= 1 and gap.y <= 1:
			continue
		_enemy_grid.ready = false
		_enemies.remove_at(i)
		_actor_pool.recycle(enemy)


func _manage_passives() -> void:
	var count := _build.passives.size()
	if count == 0:
		_passive_cursor = 0
		return
	_passive_cursor = mini(_passive_cursor, count - 1)
	for index in range(count):
		if Input.is_action_just_pressed(StringName("shop_%d" % index)):
			_discard_passive(index)
			return
	if Input.is_action_just_pressed(&"build_previous"):
		_passive_cursor = posmod(_passive_cursor - 1, count)
	elif Input.is_action_just_pressed(&"build_next"):
		_passive_cursor = (_passive_cursor + 1) % count
	elif Input.is_action_just_pressed(&"build_discard"):
		_discard_passive(_passive_cursor)


func _discard_passive(index: int) -> bool:
	if index < 0 or index >= _build.passives.size():
		return false
	_journal.observe_passives(_build)
	var item: StringName = _build.passives.keys()[index]
	var evolution := _build.evolution_using(item)
	var advanced := _build.title(evolution) if evolution != &"" else ""
	_build.passives.erase(item)
	_passive_cursor = clampi(_passive_cursor, 0, maxi(0, _build.passives.size() - 1))
	var notice := "卸下%s" % _build.title(item)
	if evolution == RunBuild.ARCANE:
		_clear_arcane_orbiters()
	notice += " · %s退回%s" % [advanced, _build.title(evolution)] if evolution != &"" else " · 腾出被动槽位"
	_hud.show_notice(notice, _time)
	return true


func _woodland_footstep(previous_distance: float, axis: Vector3) -> void:
	var foot := floori(_player.paint_distance / 1.04)
	if foot <= floori(previous_distance / 1.04) or Ruins.water_at(_player.position) >= 0 or _rain_at(_player.position):
		return
	var heading := axis.normalized()
	var side := Vector3.UP.cross(heading)
	var landing := _player.position + Vector3.UP * 0.08 + side * (0.17 if foot % 2 == 0 else -0.17)
	for i in range(3):
		var drift := -heading * 0.43 + side * (float(i) - 1.0) * 0.36
		_particles.debris(landing + drift * 0.09, drift + Vector3.UP * 0.30, Color("#aca078"), 0.13)


func _move_speed() -> float:
	var weather_speed := 0.8 if character != Characters.AISHA and _regional_weather.blizzard_live(_time) else 1.0
	var footing_speed := _ground_speed(_player.position) if _is_grounded(_player) else 1.0
	return MAGE_SPEED * float(_hero.data["speed"]) * (1.0 + _hero.meta.rank(Meta.SPEED) * 0.03) * _build.move_multiplier() * footing_speed * weather_speed


func _tick_enemies(delta: float) -> void:
	_enemy_director.charge_warnings.clear()
	var dense := crowd_motion_enabled and _enemies.size() >= EnemyGrid.BUILDS_AT
	_crowd_ice_rays = false
	if dense:
		for boss in _active_bosses:
			if boss is SnowMaiden and is_instance_valid(boss._wall) and not boss._wall.is_queued_for_deletion():
				var bounds: AABB = boss._wall.global_transform * AABB(-SnowMaiden.ICE_WALL_SIZE * 0.5, SnowMaiden.ICE_WALL_SIZE)
				bounds = bounds.grow(0.01)
				_ice_ray_bounds = _ice_ray_bounds.merge(bounds) if _crowd_ice_rays else bounds
				_crowd_ice_rays = true
	_crowd_static_rays = dense and not _crowd_ice_rays
	var ice_motion_bounds := Rect2()
	if _crowd_ice_rays:
		var bounds := _ice_ray_bounds
		ice_motion_bounds = Rect2(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z).grow(Actor.BODY_RADIUS + Actor.CROWD_BODY_PADDING)
	# Weather does not advance inside the enemy movement phase; only region checks stay per actor.
	var conditions := _enemy_director.frame_conditions(self)
	_use_meteor_evasion_cells = _enemies.size() >= EnemyGrid.BUILDS_AT and _meteors.size() >= 4
	if _use_meteor_evasion_cells:
		_index_meteor_evasion()
	for enemy in _enemies.duplicate():
		if not (enemy is BossActor or enemy is WrathElement or enemy is EncounterPart):
			if enemy.wind_throw_until > 0.0 and _time >= enemy.wind_throw_until and enemy.spell_push.length_squared() < 0.04:
				enemy.wind_throw_until = 0.0
			enemy.crowd_walls = _world.crowd_walls if dense else null
			enemy.crowd_ice_bounds = ice_motion_bounds
			_enemy_director.step(self, enemy, delta, conditions)
	_use_meteor_evasion_cells = false


func _tick_shots(delta: float, homing_enabled := true) -> void:
	_homing_cache.clear()
	var homing := homing_enabled and not _combos.sand_blind(_time)
	for i in range(_shots.size() - 1, -1, -1):
		if _run_finished:
			return
		var shot := _shots[i]
		var start := shot.view.position
		var travel_delta := minf(delta, shot.remaining)
		if homing and (shot.type == RunBuild.ARCANE or shot.type == RunBuild.HOLY):
			_update_homing(shot, start, travel_delta)
		var end := start + shot.direction * 11.5 * travel_delta
		shot.remaining -= travel_delta
		var wall := _wall_contact(start, end)
		var blocked := wall.is_finite()
		var sample := (wall.move_toward(start, WALL_CONTACT_INSET) if blocked else end).slide(Vector3.UP)
		var enemy := _nearest_enemy(sample, PROJECTILE_HIT_RADIUS)
		if enemy == null and (blocked or shot.remaining <= 0.0):
			enemy = _terminal_projectile_target(start.slide(Vector3.UP), sample)
		if enemy != null or blocked or shot.remaining <= 0.0:
			if enemy != null:
				_on_projectile_hit(shot, enemy)
			elif shot.type == RunBuild.FIRE and (blocked or shot.burn_seconds == 8.0):
				_explode(shot, sample)
			# The hit can settle the run and recycle this exact projectile.
			if _run_finished:
				return
			_remove_shot(i)
		else:
			shot.view.position = end
			if shot.type == RunBuild.FIRE and delta > 0.0:
				_leave_fire_trail(shot, start, delta)


func _terminal_projectile_target(from: Vector3, to: Vector3) -> Actor:
	if from == to:
		return null
	# Recover grazing hits on the valid final segment without extending it past a wall or expiry.
	var center := from.lerp(to, 0.5)
	var reach := PROJECTILE_HIT_RADIUS + maxf(center.distance_to(from), center.distance_to(to))
	var nearest: Actor
	var best := PROJECTILE_HIT_RADIUS * PROJECTILE_HIT_RADIUS
	for enemy in _enemies_near(center, reach):
		if enemy.hp <= 0 or (enemy is BossActor and enemy.invulnerable()) or (enemy is WrathElement and not enemy.vulnerable):
			continue
		var contact := Geometry3D.get_closest_point_to_segment(enemy.position, from, to)
		var distance := contact.distance_squared_to(enemy.position)
		if distance > best or (distance == best and (nearest == null or not _enemy_grid.ready or enemy.grid_order >= nearest.grid_order)):
			continue
		if not _wall_between(contact, enemy.position):
			nearest = enemy
			best = distance
	return nearest


func _wall_contact(start: Vector3, end: Vector3) -> Vector3:
	if (_crowd_static_rays or (_crowd_ice_rays and _outside_ice_ray_bounds(start, end))) and start.distance_squared_to(end) <= Ruins.CHUNK_SIZE * Ruins.CHUNK_SIZE:
		return _world.crowd_walls.first_ray_hit(start, end)
	return _physics_wall_hit(start, end).get("position", Vector3.INF)


func _leave_fire_trail(shot: Shot, at: Vector3, delta: float) -> void:
	shot.trail_wait -= delta
	if shot.trail_wait > 0.0:
		return
	shot.trail_wait = FIRE_TRAIL_INTERVAL
	var drift := -shot.direction * 0.60 + Vector3.UP * 0.75
	var tint := Color("#ffd08b") if shot.burn_seconds == 8.0 else Color("#ff964c")
	_particles.debris(at, drift, tint, 0.16)
	_particles.debris(at - shot.direction * 0.19, drift * 0.55, tint.darkened(0.19), 0.12)


func _on_projectile_hit(shot: Shot, enemy: Actor) -> void:
	var approach := enemy.position - shot.direction
	if shot.type == RunBuild.FIRE:
		_explode(shot, enemy.position, approach)
		return
	_show_spell_impact(enemy.position, shot.direction, shot.type)
	if shot.type == RunBuild.ICE and _build.at_max(RunBuild.ICE) and _accepts_spell_status(enemy):
		enemy.slow_time = maxf(1.6, enemy.slow_time)
		enemy.slow_ratio = 0.30 * (1.0 + 0.10 * _build.passive_rank(RunBuild.FROST))
	if shot.type == RunBuild.WATER and _build.at_max(RunBuild.WATER):
		_damage_area(enemy.position, 0.83, shot.damage, RunBuild.WATER, approach)
	else:
		_deal_spell_damage(enemy, shot.damage, shot.type, approach)

func _update_homing(shot: Shot, start: Vector3, delta: float) -> void:
	var here := Vector3(start.x, 0, start.z)
	if not is_instance_valid(shot.target) or shot.target.combat_id() != shot.target_life or not _homing_lock_usable(shot.target) or _combos.occludes_aim(here, shot.target.position, _time):
		shot.target = _homing_target(here)
		shot.target_life = shot.target.combat_id() if shot.target != null else 0
	if shot.target == null:
		return
	var direction := here.direction_to(shot.target.position)
	if direction.is_zero_approx():
		return
	var turn := clampf(shot.direction.signed_angle_to(direction, Vector3.UP), -9.0 * delta, 9.0 * delta)
	shot.direction = shot.direction.rotated(Vector3.UP, turn)


func _homing_lock_usable(target: Actor) -> bool:
	return target.hp > 0 and not target.is_queued_for_deletion() and _accepts_spell_status(target)


func _homing_target(at: Vector3) -> Actor:
	# Several new projectiles can share an origin; only cache within an unchanged dense snapshot.
	_prepare_enemy_grid()
	if not _enemy_grid.ready:
		return _spell_target(at, 8.2)
	if _homing_cache.has(at):
		var existing := _homing_cache[at]
		if existing == null or (is_instance_valid(existing) and _homing_lock_usable(existing)):
			return existing
	var found := _spell_target(at, 8.2)
	_homing_cache[at] = found
	return found


func _tick_orbs(delta: float) -> void:
	if _orbs.is_empty() and _xp_cache.is_empty():
		return
	var goal := _player.position + Vector3.UP * 0.24
	var reach := _xp_pickup_reach()
	_restore_cached_xp(goal, reach)
	if _orbs.is_empty():
		return
	var trails := XP_TRAIL_BUDGET if delta > 0.0 and _time >= _next_xp_trail else 0
	var collected := false
	for i in range(_orbs.size() - 1, -1, -1):
		var orb := _orbs[i]
		var distance := orb.position.distance_to(goal)
		var magnetized: bool = orb.has_meta("magnetized")
		var in_reach := magnetized or (distance < reach and not _wall_ray(orb.position, goal))
		if distance <= 0.34 and in_reach:
			if orb.has_meta("magnet_far"):
				_journal.add("total.magnet_far")
			_award_xp(int(orb.get_meta("xp")))
			_orbs.remove_at(i)
			_recycle_pickup(orb)
			collected = true
		elif in_reach:
			if trails > 0:
				_particles.trail(orb.position, XP_COLORS[int(orb.get_meta("xp"))])
				trails -= 1
				_next_xp_trail = _time + XP_TRAIL_INTERVAL
			orb.position = orb.position.move_toward(goal, (30.0 if magnetized else 8.0) * delta)
	if collected:
		_particles.sparkle(goal + Vector3.UP * 0.26)


func _xp_pickup_reach() -> float:
	return 2.25 * (float(_hero.data["pickup"]) / 60.0) * (1.0 + _hero.meta.rank(Meta.PICKUP) * 0.15) * _build.pickup_multiplier()


func _restore_cached_xp(goal: Vector3, reach: float) -> void:
	if _xp_cache.is_empty() or _time < _next_xp_cache_scan:
		return
	_next_xp_cache_scan = _time + XP_CACHE_SCAN_INTERVAL
	var from := goal - Vector3.UP * 0.24
	# An older chunk's cache cannot displace nearby icons if its cells are out of reach.
	if _orbs.size() >= MAX_DROPS and not _xp_cache.has_nearby_cells(from, reach):
		return
	for i in range(XP_CACHE_RELEASE_LIMIT):
		var parked := -1
		var gem := Vector4.ZERO
		if _orbs.size() >= MAX_DROPS:
			parked = _distant_xp_slot(goal, reach)
			var allow_blocked := parked >= 0
			if parked < 0:
				parked = _blocked_xp_slot(goal)
			if parked < 0:
				return
			gem = _xp_cache.take_near(from, reach, _xp_path_open.bind(goal))
			if gem.w <= 0 and allow_blocked:
				gem = _xp_cache.take_near(from, reach)
		else:
			gem = _xp_cache.take_near(from, reach)
		if gem.w <= 0:
			return
		if parked >= 0:
			_cache_xp_orb(parked)
		_spawn_xp_orb(GroundDropCache.position(gem), int(gem.w))


func _distant_xp_slot(goal: Vector3, reach: float) -> int:
	var best := reach * reach
	var index := -1
	for i in range(_orbs.size()):
		var orb := _orbs[i]
		if orb.has_meta("magnetized"):
			continue
		var distance := goal.distance_squared_to(orb.position)
		if distance > best or (index < 0 and distance == best):
			best = distance
			index = i
	return index


func _blocked_xp_slot(goal: Vector3) -> int:
	for i in range(_orbs.size()):
		var orb := _orbs[i]
		if not orb.has_meta("magnetized") and _wall_ray(orb.position, goal):
			return i
	return -1


func _xp_path_open(at: Vector3, goal: Vector3) -> bool:
	return not _wall_ray(at + Vector3.UP * 0.24, goal)


func _tick_spawn(delta: float) -> void:
	_spawn_ritual_cultists()
	_enemy_director.spawn_waves(self, _ordinary_enemy_slots())
	var density := EnemyCatalog.band(_time).z
	var goblins_due := _time >= _goblin_at and _ordinary_enemy_slots() >= 5
	var wave_due := goblins_due or _spawn_wait <= delta
	var middle := _midgame_wave_strength() if wave_due else 0.0
	var terminal := _terminal_wave_strength() if wave_due else 0.0
	var rate := 1.0 + 1.7 * middle + 1.3 * terminal
	var health := 1.0 + 0.45 * middle + 0.35 * terminal
	if goblins_due:
		_goblin_at = _time + (12.0 / density) / rate
		var at := _spawn_edge()
		var count := mini(_rng.randi_range(5, 10), _ordinary_enemy_slots())
		_spawn_wave(&"goblin", at, count, 1.3, health)
	_spawn_wait -= delta
	if _spawn_wait > 0.0 or _ordinary_enemy_slots() == 0:
		return
	_spawn_wait = (2.45 / density) / rate / _opening_skeleton_rate()
	_raise_wave_health(_spawn(&"skeleton", _spawn_edge()), health)


func _uses_standard_wave_balance() -> bool:
	return not abyss and not _rush and _daily_day.is_empty()


func _opening_skeleton_rate() -> float:
	if not _uses_standard_wave_balance() or _time <= 4.0 or _time >= 54.0:
		return 1.0
	var weight := smoothstep(4.0, 14.0, _time) * (1.0 - smoothstep(33.0, 54.0, _time))
	return 1.0 + 1.35 * weight


func _midgame_wave_strength() -> float:
	if not _uses_standard_wave_balance() or _time <= 465.0 or _time >= 690.0:
		return 0.0
	var schedule := smoothstep(465.0, 540.0, _time) * (1.0 - smoothstep(615.0, 690.0, _time))
	return schedule * _wave_loadout_readiness()


func _terminal_wave_strength() -> float:
	if not _uses_standard_wave_balance() or _time <= 1065.0 or _time >= FINAL_ARRIVAL:
		return 0.0
	var schedule := smoothstep(1065.0, 1140.0, _time) * (1.0 - smoothstep(1175.0, FINAL_ARRIVAL, _time))
	return schedule * _wave_loadout_readiness()


func _wave_loadout_readiness() -> float:
	var ranks := 0
	for rank: int in _build.weapons.values():
		ranks += rank
	return smoothstep(24.0, 36.0, float(ranks))


func _ordinary_enemy_slots() -> int:
	return maxi(0, MAX_ENEMIES - ENCOUNTER_ENEMY_RESERVE - RITUAL_ENEMY_RESERVE - _enemies.size())


func _spawn_wave(kind: StringName, center: Vector3, count: int, spread: float, health := 1.0) -> void:
	for index in range(count):
		var angle := TAU * index / count
		var offset := Vector3(cos(angle), 0, sin(angle)) * spread if count > 1 else Vector3.ZERO
		var enemy := _spawn(kind, _open_wave_position(center, offset))
		_raise_wave_health(enemy, health)
		enemy.turn_side = 1 if index % 2 == 0 else -1


func _raise_wave_health(enemy: Actor, multiplier: float) -> void:
	if multiplier > 1.0:
		enemy.max_hp = roundi(enemy.max_hp * multiplier)
		enemy.hp = enemy.max_hp


func _open_wave_position(center: Vector3, offset: Vector3) -> Vector3:
	var point := center + offset
	var blocked := _spawn_geometry_blocked(point)
	if not blocked and _world.is_chunk_loaded(point):
		return point
	var unloaded := _world.unloaded_frontier_footprints(center, offset.length(), CrowdWalls.CLEARANCE)
	if not blocked and not _in_unloaded_obstacle(point, unloaded):
		return point
	# Pull blocked slots inward without consuming RNG.
	var inner := center + offset * 0.5
	if not _spawn_geometry_blocked(inner) and not _in_unloaded_obstacle(inner, unloaded):
		return inner
	# Flying bosses may split above a wall, so their center is not always usable.
	if _spawn_geometry_blocked(center) or _in_unloaded_obstacle(center, unloaded):
		return _reward_ground(point, true)
	return center


func _spawn_ritual_cultists() -> void:
	if not _enemy_director.spawning or not is_instance_valid(_ritual_rain) or _ritual_rain.active_left() <= 0.0:
		return
	if _time < _ritual_wave_at or _wet_cultist_kills >= RAIN_HUNT_GOAL:
		return
	var space := MAX_ENEMIES - ENCOUNTER_ENEMY_RESERVE - _enemies.size()
	if space <= 0:
		return
	var remaining := mini(9, space)
	var origin := _ritual_rain.position
	if not Biomes.circle_at(_player.position, origin, RITUAL_SPAWN_REACH):
		return
	var rotation := _rng.randf_range(0.0, TAU)
	_ritual_wave_at = _time + 4.0
	# Keep all valid outer slots before filling any missing places closer to the center.
	for radius: float in RITUAL_WAVE_RADII:
		for index in range(15):
			var angle := rotation + TAU * index / 15.0
			var at := origin + Vector3(cos(angle), 0, sin(angle)) * radius
			if _world.crowd_walls.contains(at) or _wall_between(origin, at):
				continue
			_spawn(&"cultist", at)
			remaining -= 1
			if remaining == 0:
				return


func _spawn_edge() -> Vector3:
	var angle := _rng.randf_range(0.0, TAU)
	var origin := _player.position
	var at := origin
	for step in range(12):
		var heading := angle + step * TAU / 12.0
		at = origin + Vector3(cos(heading), 0, sin(heading)) * _rng.randf_range(12.0, 15.0)
		if _spawn_ground_open(at):
			return at
	# Search between the blocked random headings without shifting the combat RNG.
	for radius: float in [13.5, 15.0, 12.0, 16.5, 10.5]:
		for step in range(24):
			var heading := angle + (step + 0.5) * TAU / 24.0
			var candidate := origin + Vector3(cos(heading), 0, sin(heading)) * radius
			if _spawn_ground_open(candidate):
				return candidate
	return _reward_ground(at, true)


func _spawn_ground_open(at: Vector3) -> bool:
	if _spawn_geometry_blocked(at):
		return false
	return _world.is_chunk_loaded(at) or not _in_unloaded_obstacle(at, _world.unloaded_frontier_footprints(at, 0.0, CrowdWalls.CLEARANCE))


func _spawn_geometry_blocked(at: Vector3) -> bool:
	return _world.crowd_walls.contains(at) or _active_ice_wall_blocks_spawn(at)


func _active_ice_wall_blocks_spawn(at: Vector3) -> bool:
	if biome == Biomes.FROST:
		for boss in _active_bosses:
			if boss is SnowMaiden and boss.ice_wall_blocks_spawn(at):
				return true
	return false


func _tick_weapons(delta: float) -> void:
	_elemental.cast_ready(self)
	if _run_finished:
		return
	if _build.evolved(RunBuild.ARCANE):
		_tick_orbiters()
	elif _player.cooldown <= 0.0 and _build.weapons.has(RunBuild.ARCANE) and _enemy_director.available_projectile_slots(self) > 0:
		var target := _spell_target(_player.position, 8.2)
		if target != null:
			_player.cooldown = _build.cooldown(RunBuild.ARCANE)
			_fire_arcane_volley(target)
	if _run_finished or not _build.weapons.has(RunBuild.FIRE):
		return
	_fire_cooldown = maxf(0.0, _fire_cooldown - delta)
	if _fire_cooldown <= 0.0 and _enemy_director.available_projectile_slots(self) > 0 and _spell_target(_player.position, 8.2) != null:
		_fire_cooldown = _build.cooldown(RunBuild.FIRE)
		for index in range(_build.shot_count(RunBuild.FIRE)):
			_fire_burst.append(_time + index * 0.11)
	while not _fire_burst.is_empty() and _time >= _fire_burst[0]:
		_fire_burst.pop_front()
		if _enemy_director.available_projectile_slots(self) <= 0:
			continue
		var target := _spell_target(_player.position, 8.2)
		if target != null:
			_spawn_shot(RunBuild.FIRE, target, _player.position.direction_to(target.position))


func _fire_arcane_volley(target: Actor) -> void:
	var count := mini(_build.shot_count(RunBuild.ARCANE), _enemy_director.available_projectile_slots(self))
	var forward := _player.position.direction_to(target.position)
	if _art_preview != null and count > 0:
		_art_preview.note_cast(target, forward, _time)
	for index in range(count):
		var spread := (index - (count - 1) * 0.5) * 0.24
		_spawn_shot(RunBuild.ARCANE, target, forward.rotated(Vector3.UP, spread))


func present_weapon_cast(id: StringName) -> void:
	if _art_preview != null and id == _hero.data["weapon"]:
		_art_preview.note_hero_release(_time)


func _spawn_shot(id: StringName, target: Actor, direction: Vector3) -> void:
	if _enemy_director.available_projectile_slots(self) <= 0:
		return
	_journal.cast(_time)
	present_weapon_cast(id)
	var shot := _free_shots.pop_back() as Shot if not _free_shots.is_empty() else Shot.new()
	shot.remaining = 1.35
	shot.burn_seconds = 0.0
	shot.burn_damage = 0
	shot.trail_wait = 0.0
	shot.type = id
	shot.target = target
	shot.target_life = target.combat_id() if target != null else 0
	shot.direction = direction if not direction.is_zero_approx() else _move_direction
	if _combos.sand_blind(_time):
		var offset := _rng.randf_range(0.18, 0.46) * (1 if _rng.randi_range(0, 1) == 0 else -1)
		shot.direction = shot.direction.rotated(Vector3.UP, offset)
	shot.damage = _build.weapon_damage(id)
	var at := _player.position + Vector3.UP * 0.57
	if id == RunBuild.FIRE:
		var sprite := _fx_pool.take(FIRE_SHEET, _fire_data, 0.018, at, true)
		sprite.face_camera(_camera, shot.direction)
		shot.view = sprite
		if _build.evolved(id):
			shot.burn_seconds = 8.0
			shot.burn_damage = _build.fire_damage(15)
			sprite.modulate = Color("#ffb486")
		elif _build.weapons[id] == RunBuild.WEAPON_CAP:
			shot.burn_seconds = 2.0
			shot.burn_damage = _build.fire_damage(8)
	else:
		var sprite := _elemental.decorate_projectile(self, id, at, shot.direction)
		if sprite == null:
			sprite = _fx_pool.take(ARCANE_SHEET, _arcane_data, 0.017, at, true)
			sprite.global_basis = _camera.global_basis
		if id == RunBuild.HOLY:
			sprite.modulate = Color("#ffe6a5")
		shot.view = sprite
	_shots.append(shot)


func _clear_arcane_orbiters() -> void:
	for orb in _orbiters:
		orb.hide()
		orb.queue_free()
	_orbiters.clear()


func _tick_orbiters() -> void:
	while _orbiters.size() < 8:
		var sprite := _make_fx(ARCANE_SHEET, _arcane_data, 0.015, _player.position)
		sprite.global_basis = _camera.global_basis
		sprite.modulate = Color("#e4b8ff")
		_orbiters.append(sprite)
	for index in range(8):
		var angle := _time * 2.8 + index * TAU / 8.0
		var at := _player.position + Vector3(cos(angle), 0, sin(angle)) * 1.8
		_orbiters[index].position = at + Vector3.UP * 0.58
		if _wall_between(_player.position, at):
			continue
		var enemy := _orb_contact(at, 0.48, RunBuild.ARCANE)
		if enemy != null:
			enemy.orbit_ready_at = _time + 0.38
			_journal.cast(_time)
			_deal_spell_damage(enemy, _build.weapon_damage(RunBuild.ARCANE), RunBuild.ARCANE, at)
			if _run_finished:
				return


func _show_spell_impact(at: Vector3, direction: Vector3, id: StringName = &"") -> void:
	var center := at + Vector3.UP * 0.58
	var ice := id == RunBuild.ICE
	var impact := _fx_pool.take(ICE_IMPACT_SHEET if ice else IMPACT_SHEET, _ice_impact_data if ice else _impact_data, 0.018, center)
	if impact != null:
		impact.face_camera(_camera, direction)
		if ice:
			impact.play_segment(12, 10)
	_particles.burst(center, Color("#91dbff") if ice else Color("#f2bb86"), 4)


func _explode(shot: Shot, at: Vector3, approach := Vector3.INF) -> void:
	_show_spell_impact(at, shot.direction)
	_damage_area(at, 1.25, shot.damage, RunBuild.FIRE, approach)
	if _run_finished:
		return
	_combos.touched_fire_and_water(self, at)
	if shot.burn_seconds <= 0.0 or _acid_extinguishes_fire(at):
		return
	var fire := SpellFireZone.new()
	fire.configure(shot.burn_seconds, shot.burn_damage, _time, _art_preview != null)
	fire.position = at + Vector3.UP * 0.028
	add_child(fire)
	_fire_zones.append(fire)


func _tick_fire_zones() -> void:
	for index in range(_fire_zones.size() - 1, -1, -1):
		var zone := _fire_zones[index]
		var ticks := zone.advance(_time)
		if ticks > 0:
			var at := Vector3(zone.position.x, 0, zone.position.z)
			_damage_area(at, SpellFireZone.RADIUS, zone.damage * ticks, RunBuild.FIRE)
		if _run_finished:
			return
		if zone.is_queued_for_deletion():
			_fire_zones.remove_at(index)


func _damage_area(at: Vector3, radius: float, damage: int, id: StringName, approach := Vector3.INF) -> void:
	var targets := _enemies_near(at, radius)
	if not _enemy_grid.ready:
		targets = targets.duplicate()
	for index in range(targets.size() - 1, -1, -1):
		var enemy := targets[index]
		if not is_instance_valid(enemy) or enemy.hp <= 0:
			continue
		var distance := at.distance_squared_to(enemy.position)
		if distance > radius * radius:
			continue
		if at == enemy.position or not _wall_between(at, enemy.position):
			_deal_spell_damage(enemy, damage, id, approach if distance < 0.001 and approach.is_finite() else at)
			if _run_finished:
				return


func _award_xp(amount: int) -> void:
	_sound.cue(&"pickup")
	var already_offered := not _build.choices.is_empty()
	_build.award(amount * (2 if _time < _economy.xp_bonus_until else 1), _rng, _level_heal_amount() > 0)
	if not already_offered and not _build.choices.is_empty() and _player.hp > 0:
		get_tree().paused = true
		_upgrade_menu.display(_build, _level_heal_amount())
		_sound.cue(&"upgrade")


func _choose_upgrade(index: int) -> void:
	if index < 0 or index >= _build.choices.size() or _player.hp <= 0:
		return
	var healing := _level_heal_amount() if _build.choices[index] == RunBuild.HEAL else 0
	var evolved_before := _current_evolutions()
	var choice := _build.choose(index, _rng, _player.hp + healing < _player.max_hp)
	if choice == &"":
		return
	_sound.cue(&"upgrade")
	_announce_evolution(evolved_before)
	if choice == RunBuild.AFTERMATH:
		_aftermath_live = _live_disaster_mask()
	if choice == RunBuild.HEAL:
		_player.hp += healing
	if _build.choices.is_empty():
		_upgrade_menu.hide()
		get_tree().paused = false
	else:
		_upgrade_menu.display(_build, _level_heal_amount())
	_update_hud()


func _level_heal_amount() -> int:
	return mini(roundi(_player.max_hp * 0.30), maxi(0, _player.max_hp - _player.hp))


func _apply_shop_rank(id: StringName, weapon: bool) -> bool:
	var before := _current_evolutions()
	if not (_build.upgrade_owned_weapon(id) if weapon else _build.grant_passive(id)):
		return false
	_announce_evolution(before)
	return true


func _current_evolutions() -> Array[StringName]:
	var evolved: Array[StringName] = []
	for id: StringName in RunBuild.WEAPONS:
		if _build.evolved(id):
			evolved.append(id)
	return evolved


func _announce_evolution(evolved_before: Array[StringName]) -> void:
	var names := PackedStringArray()
	for id: StringName in RunBuild.WEAPONS:
		if id not in evolved_before and _build.evolved(id):
			_journal.see("evolution." + String(id))
			names.append(_build.title(id))
	if not names.is_empty():
		_hud.show_evolution(" / ".join(names), _time)


func _prepare_acid() -> void:
	for index in range(_rains.size() - 1, -1, -1):
		_rains[index].prepare_combat_frame(_time)


func _tick_storm(delta: float) -> void:
	if _run_finished:
		return
	# Preparing rain is idempotent. Periodic damage and lifetime advance only here.
	_prepare_acid()
	_volumes.sync_flood_fronts(_time)
	_regional_weather.advance(self)
	if _run_finished:
		return
	_volumes.advance(self, delta)
	if _run_finished:
		return
	_advance_hazards(_meteors, delta)
	_advance_hazards(_strikes, delta)
	_advance_hazards(_rains, delta)
	_advance_hazards(_poison_bottles, delta)
	if _run_finished:
		return
	for index in range(_boss_fires.size() - 1, -1, -1):
		var fire := _boss_fires[index]
		fire.advance(self)
		if fire.is_queued_for_deletion():
			_boss_fires.remove_at(index)
	if _bolts_left > 0 and _time + 0.0001 >= _next_bolt_at:
		var locked := _thunder_locked
		var at := _thunder_locked_point if locked else _lightning_target() + _thunder_shift
		var bolt := _add_lightning(at, true, &"", _next_bolt_at if locked else INF)
		if _next_bolt_at == _thunder_first_at - Lightning.LEAD:
			_thunder_first_warning_impact_at = bolt.started_at + Lightning.LEAD
		_thunder_locked = false
		_bolts_left -= 1
		_next_bolt_at += _thunder_interval
		if locked:
			# A formal lock already showed the strike warning before the sprite existed.
			bolt.advance(_time)
			if _run_finished:
				return
	_tick_extra_thunder()
	if _storm.should_warn(_time):
		_start_scheduled_disaster()
	_start_timed_overlays()
	_schedule_rain_rite()
	_refresh_foresight()
	_combos.advance(self)
	if _run_finished:
		return
	if RunBuild.AFTERMATH in _build.perks:
		_resolve_aftermath()
	_sync_weather_sound()
	_update_storm_light()


func _update_storm_light() -> void:
	var active := _active_disaster_at(_player.position)
	var outlook := not _run_finished and _storm.first_outlook(_time)
	var natural_light := _baseline_sun()
	var dim := smoothstep(Storm.FIRST_OUTLOOK, Storm.FIRST_OUTLOOK + 4.0, _time) if outlook else 0.0
	_sun.light_color = _weather_tint(active)
	if active == &"" and not _terrain.sandstorm():
		_sun.light_color = _sun.light_color.lerp(Color("#bdcbd8"), _ambient_weather.shade * 0.45)
		natural_light *= 1.0 - 0.13 * _ambient_weather.shade
	_sun.light_energy = 0.57 if active != &"" else lerpf(natural_light, 0.57, dim)
	if outlook and active == &"":
		_sun.light_color = _sun.light_color.lerp(Color("#abaece"), dim * 0.52)


func _live_disaster_mask() -> int:
	var mask := 0
	var bit := 1
	for kind: StringName in Storm.NAMES:
		if _is_live_for_aftermath(kind):
			mask |= bit
		bit <<= 1
	return mask


func _is_live_for_aftermath(kind: StringName) -> bool:
	if (kind == Storm.ACID or kind == Storm.METEOR or kind == Storm.MAGMA) and _combos.residual_damage_live(kind, _time):
		return true
	match kind:
		Storm.METEOR:
			if _combos.thermal_damage_pending():
				return true
			for meteor in _meteors:
				if meteor.has_landed() and not meteor.is_queued_for_deletion():
					return true
		Storm.THUNDER: return _thunder_live()
		Storm.ACID:
			for rain in _rains:
				if rain.live and not rain.is_queued_for_deletion():
					return true
		Storm.BLIZZARD: return _regional_weather.blizzard_live(_time)
		Storm.MAGMA, Storm.QUAKE: return _regional_weather.live_fissure(kind)
		Storm.TORNADO: return _volumes.tornado_damage_live(self)
		Storm.FLOOD: return _volumes.flood_live(_time)
	return false


func _resolve_aftermath() -> void:
	var live := _live_disaster_mask()
	var ended := _aftermath_live & ~live
	_aftermath_live = live
	if ended == 0 or _run_finished or _player.hp <= 0 or _player.hp >= _player.max_hp:
		return
	var count := 0
	while ended != 0:
		ended &= ended - 1
		count += 1
	var before := _player.hp
	_player.hp = mini(_player.max_hp, before + count * roundi(_player.max_hp * 0.20))
	_hud.show_notice("灾后余生 · 恢复 %d 生命" % (_player.hp - before), _time)


func _sync_weather_sound() -> void:
	if _in_active_acid(_player.position):
		_sound.set_weather(&"rain")
	elif _regional_weather.blizzard_live(_time):
		_sound.set_weather(&"snow")
	elif _terrain.sandstorm():
		_sound.set_weather(&"sand")
	elif _storm.first_outlook(_time):
		_sound.set_weather(&"outlook")
	elif _ambient_weather.raining():
		_sound.set_weather(&"rain")
	else:
		_sound.set_weather(&"")


func _schedule_rain_rite() -> void:
	if biome != Biomes.WOODS or _ritual_index >= RITUAL_TIMES.size() or _wet_cultist_kills >= RAIN_HUNT_GOAL:
		return
	if _time < RITUAL_TIMES[_ritual_index]:
		return
	if _has_full_acid() or (is_instance_valid(_ritual_rain) and not _ritual_rain.is_queued_for_deletion()):
		return
	_ritual_rain = _add_acid(_player.position, true, RITUAL_RADIUS)
	_ritual_index += 1
	_ritual_wave_at = _time + AcidRain.WARNING
	_hud.show_notice("酸雨祭团 · 可离开紫圈或迎战", _time)


func _advance_hazards(events: Array, delta: float) -> void:
	for index in range(events.size() - 1, -1, -1):
		if _run_finished:
			return
		var event: Node3D = events[index]
		if event is PoisonBottle:
			event.advance(self)
		elif event is Lightning or event is Meteor or event is AcidRain:
			event.advance(_time)
		else:
			event.advance(delta)
		if _run_finished:
			return
		if event.is_queued_for_deletion():
			events.remove_at(index)


func _start_scheduled_disaster() -> void:
	var kind := _storm.next_kind
	var impact_at := _storm.next_impact
	var can_shift := _can_guide(kind)
	var meta_frequency := 1.0 + _hero.meta.rank(Meta.FREQUENCY) * 0.10
	var frequency := _build.disaster_frequency_multiplier() * meta_frequency * _wrath_density()
	var already_active := _natural_slot_busy(kind)
	var shift := _storm.take_offset(impact_at, frequency, can_shift and not already_active)
	_storm.roll_successor(_rng, not already_active)
	if not already_active:
		if not shift.is_zero_approx():
			_journal.add("total.guides")
			_hud.show_guide_applied(shift, _time)
		var planned := _foresight if is_instance_valid(_foresight) and _foresight.kind == kind and _foresight.impact_at == impact_at else null
		_start_disaster(kind, shift, impact_at, planned)
	_clear_foresight()


func _can_guide(kind: StringName) -> bool:
	return kind != Storm.ACID and kind != Storm.BLIZZARD and kind != Storm.FLOOD


func _refresh_foresight() -> void:
	if RunBuild.FORESIGHT not in _build.perks:
		_clear_foresight()
		return
	var kind := _storm.next_kind
	if _run_finished or _natural_slot_busy(kind) or _storm.should_warn(_time) or not _storm.should_warn(_time + 3.0):
		_clear_foresight()
		return
	if not is_instance_valid(_foresight) or _foresight.kind != kind or _foresight.impact_at != _storm.next_impact:
		_clear_foresight()
		_foresight = StormForesight.new()
		_foresight.kind = kind
		_foresight.impact_at = _storm.next_impact
		_foresight.anchor = _player.position.slide(Vector3.UP)
		add_child(_foresight)
		_add_foresight_marks(_foresight)
	_foresight.position = _foresight.anchor + (_storm.guide_offset if _can_guide(kind) else Vector3.ZERO)


func _add_foresight_marks(forecast: StormForesight) -> void:
	match forecast.kind:
		Storm.METEOR:
			forecast.meteor_offsets = _meteor_offsets(_storm.next_impact - _storm.warning_lead())
			for offset in forecast.meteor_offsets:
				forecast.ring(offset, Meteor.RADIUS)
		Storm.THUNDER:
			forecast.anchor = _lightning_target().slide(Vector3.UP)
			forecast.ring(Vector3.ZERO, Lightning.RADIUS)
		Storm.TORNADO:
			forecast.ring(Vector3.ZERO, VolumeWeather.RADIUS)
		Storm.QUAKE, Storm.MAGMA:
			var count := RegionalWeather.fissure_count(forecast.kind)
			for i in range(count):
				var center := RegionalWeather.fissure_offset(i, count) + Vector3.UP * RegionalWeather.FISSURE_Y
				forecast.strip(center, RegionalWeather.fissure_size(forecast.kind), RegionalWeather.fissure_angle(i))
		Storm.FLOOD:
			forecast.anchor = Ruins.chunk_center(forecast.anchor)
			forecast.flood_side = _volumes.choose_flood_side(self)
			var center := Vector3.RIGHT * forecast.flood_side * VolumeWeather.MAP_EDGE + Vector3.UP * VolumeWeather.FLOOD_FRONT_Y
			forecast.strip(center, Vector2(0.18, VolumeWeather.MAP_EDGE * 2.0), 0.0, true)


func _clear_foresight() -> void:
	if is_instance_valid(_foresight):
		_foresight.hide()
		_foresight.queue_free()
		_foresight = null


func _start_disaster(kind: StringName, shift := Vector3.ZERO, impact_at := -1.0, planned: StormForesight = null) -> void:
	var at := (planned.anchor if planned != null else _player.position) + shift
	if kind == Storm.METEOR:
		_sound.cue(&"warning")
	match kind:
		Storm.METEOR:
			if planned == null:
				_start_meteor_swarm(at)
			else:
				_start_meteor_swarm(at, planned.meteor_offsets)
		Storm.THUNDER:
			if impact_at < 0.0:
				_queue_extra_thunder(_time + 2.0, shift)
				return
			_bolts_left = _lightning_volley_size()
			_next_bolt_at = impact_at - Lightning.LEAD
			_thunder_interval = BOLT_INTERVAL / _wrath_density()
			_thunder_shift = shift
			_thunder_locked = planned != null
			_thunder_locked_point = at
			_thunder_outlook_at = _time
			_thunder_first_at = impact_at
			_thunder_first_warning_impact_at = -INF
			_sound.cue(&"thunder_warning")
		Storm.ACID:
			_add_acid(_player.position, false)
		Storm.MAGMA, Storm.QUAKE, Storm.BLIZZARD:
			_regional_weather.start(self, kind, at)
		Storm.TORNADO, Storm.FLOOD:
			_volumes.start(self, kind, at, planned.flood_side if planned != null else 0.0)


func _start_altar_disaster(kind: StringName) -> void:
	if kind != Storm.THUNDER:
		_start_disaster(kind)
		return
	_queue_extra_thunder(_time + 2.0)


func _queue_extra_thunder(first_at: float, shift := Vector3.ZERO) -> void:
	# Altar and rage volleys must not overwrite a natural warning or its cadence.
	var wave := ExtraThunder.new()
	wave.warned_at = _time
	wave.first_at = first_at
	wave.next_marker_at = wave.first_at - Lightning.LEAD
	wave.interval = BOLT_INTERVAL / _wrath_density()
	wave.remaining = _lightning_volley_size()
	wave.shift = shift
	_extra_thunder.append(wave)
	_sound.cue(&"thunder_warning")


func _lightning_volley_size() -> int:
	return roundi(BOLT_COUNT * (1.0 + _hero.meta.rank(Meta.DURATION) * 0.10)) * _wrath_density()


func _tick_extra_thunder() -> void:
	for i in range(_extra_thunder.size() - 1, -1, -1):
		var wave := _extra_thunder[i]
		if _time + 0.0001 < wave.next_marker_at:
			continue
		var bolt := _add_lightning(_lightning_target() + wave.shift)
		if wave.next_marker_at == wave.first_at - Lightning.LEAD:
			wave.first_warning_impact_at = bolt.started_at + Lightning.LEAD
		wave.remaining -= 1
		wave.next_marker_at += wave.interval
		if wave.remaining == 0:
			_extra_thunder.remove_at(i)


func _start_timed_overlays() -> void:
	if not _companion_started and _time >= 600.0:
		_companion_started = true
		var pairs := {
			Biomes.WOODS: [Storm.THUNDER, Storm.BLIZZARD],
			Biomes.WASTES: [Storm.MAGMA, Storm.QUAKE],
			Biomes.FROST: [Storm.BLIZZARD, Storm.TORNADO],
			Biomes.KING: [Storm.QUAKE, Storm.FLOOD],
		}
		for kind: StringName in pairs[biome]:
			_storm.open_kind(kind)
			if not _has_disaster(kind):
				_start_disaster(kind)
	if not _rage_opened and _time >= 1020.0:
		_rage_opened = true
		for unlocked: StringName in Storm.NAMES:
			_storm.open_kind(unlocked)
		for kind: StringName in [Storm.METEOR, Storm.THUNDER, Storm.TORNADO]:
			if not _has_disaster(kind):
				_start_disaster(kind)


func _natural_slot_busy(kind: StringName) -> bool:
	if kind == Storm.ACID:
		return _has_full_acid()
	if kind != Storm.THUNDER:
		return _has_disaster(kind)
	if _bolts_left > 0:
		return true
	for strike in _strikes:
		if strike.natural_volley and not strike.is_queued_for_deletion():
			return true
	return false


func _has_full_acid() -> bool:
	for rain in _rains:
		if rain.radius < 0.0 and not rain.is_queued_for_deletion():
			return true
	return false


func _has_disaster(kind: StringName) -> bool:
	match kind:
		Storm.ACID: return not _rains.is_empty()
		Storm.THUNDER: return _bolts_left > 0 or not _extra_thunder.is_empty() or not _strikes.is_empty()
		Storm.METEOR: return not _meteors.is_empty()
		Storm.TORNADO, Storm.FLOOD: return _volumes.has(kind)
	return _regional_weather.has_kind(kind)


func _active_disaster_at(at: Vector3) -> StringName:
	for kind: StringName in [Storm.ACID, Storm.THUNDER, Storm.METEOR, Storm.FLOOD, Storm.TORNADO, Storm.BLIZZARD, Storm.QUAKE, Storm.MAGMA]:
		if _weather_applies_at(kind, at):
			return kind
	return &""


func _weather_applies_at(kind: StringName, at: Vector3) -> bool:
	# Local acid keeps its independent schedule even when this point is outside it.
	if kind == Storm.ACID:
		for rain in _rains:
			if not rain.is_queued_for_deletion() and rain.contains(at) and (not rain.live or rain.active_left() > 0.0):
				return true
		return false
	if kind == Storm.BLIZZARD:
		return _regional_weather.blizzard_live(_time) or _regional_weather.blizzard_warning_left(_time) > 0.0
	# An expired event may still be queued to settle its last battle step.
	if kind == Storm.TORNADO or kind == Storm.FLOOD:
		return _volumes.has(kind, _time)
	if kind == Storm.QUAKE or kind == Storm.MAGMA:
		return _regional_weather.has_kind(kind, _time)
	return _has_disaster(kind)


func _ground_speed(at: Vector3) -> float:
	return minf(_terrain.movement(at), 0.6 if _volumes.flooded(at) else 1.0)


func _weather_tint(kind: StringName) -> Color:
	match kind:
		Storm.METEOR: return Color("#efaa84")
		Storm.THUNDER: return Color("#b4afee")
		Storm.ACID: return Color("#c888ed")
		Storm.MAGMA: return Color("#ff996b")
		Storm.QUAKE: return Color("#dbbb93")
		Storm.BLIZZARD: return Color("#accbf8")
		Storm.TORNADO: return Color("#d9c5a2")
		Storm.FLOOD: return Color("#a2cae9")
	if _terrain.sandstorm():
		return Color("#d9a871")
	return Color(Biomes.DATA[biome]["sun"])


func _lightning_target() -> Vector3:
	# Distinct from the telegraph: sample the target once, then keep the warned point fixed.
	if _enemies.is_empty() or _rng.randf() < 0.42:
		return _player.position
	var bats: Array[Actor] = []
	for enemy in _enemies:
		if enemy.kind == &"bat":
			bats.append(enemy)
	var targets := _enemies if bats.is_empty() else bats
	return targets[_rng.randi_range(0, targets.size() - 1)].position


func _add_lightning(at: Vector3, natural_volley := false, attack: StringName = &"", effect_start_at := INF) -> Lightning:
	_sound.cue(&"warning")
	var bolt := Lightning.new()
	bolt.natural_volley = natural_volley
	bolt.position = at.slide(Vector3.UP)
	add_child(bolt)
	bolt.start(_camera, _lightning_data, _time if effect_start_at == INF else effect_start_at, false, _art_preview != null)
	bolt.strike_at.connect(_on_lightning.bind(attack, bolt.started_at + Lightning.LEAD))
	_strikes.append(bolt)
	return bolt


func _on_lightning(at: Vector3, attack: StringName = &"", impact_at := INF) -> void:
	_sound.cue(&"thunder")
	var water := _conductive_water_at(at, impact_at)
	var net := not water.is_empty() and _build.combo_allowed(RunBuild.WATER_NET, _rng)
	var net_targets := PackedVector3Array()
	if net:
		_show_water_net(at)
	var player_wet := water.contains(_player.position)
	var damage := _lightning_damage(_player.position, at, player_wet)
	if damage > 0:
		var before := _player.hp
		_hit_player_with_disaster(damage, false, Storm.THUNDER, attack)
		if _run_finished:
			return
		if _player.hp < before and net and player_wet and not _player.position.is_equal_approx(at):
			net_targets.append(_player.position)
		if _player.hp > 0 and _time >= _thunder_control_ready and not _terrain.sheltered(_player.position, _time):
			var duration := 2.0 if net and player_wet else 1.0
			_player.stun_time = maxf(_player.stun_time, duration)
			_thunder_control_ready = _time + duration + BOLT_PLAYER_RECOVERY
	var chain_from := Vector3.ZERO
	var starts_chain := false
	for index in range(_enemies.size() - 1, -1, -1):
		var enemy := _enemies[index]
		var wet := water.contains(enemy.position)
		var bolt_damage := _lightning_after_resistance(enemy, _lightning_damage(enemy.position, at, wet))
		if bolt_damage == 0 or not _can_take_lightning(enemy):
			continue
		if net and wet and net_targets.size() < Hud.LightningArcs.MAX_PER_STRIKE and not enemy.position.is_equal_approx(at) and not net_targets.has(enemy.position):
			net_targets.append(enemy.position)
		enemy.stun_time = maxf(enemy.stun_time, 2.0 if net and wet else 1.0)
		bolt_damage = _combos.ice_resonance(self, enemy, bolt_damage)
		if not starts_chain:
			chain_from = enemy.position
			starts_chain = true
		_damage_enemy(enemy, bolt_damage, true, Storm.THUNDER)
		if _run_finished:
			return
	if not net_targets.is_empty():
		_hud.water_net_arcs.emit_strike(at, net_targets, _time)
	if character == Characters.ROLAND and starts_chain and _rng.randf() < 0.30:
		_roland_lightning_arc(chain_from, at, water)


func _conductive_water_at(at: Vector3, impact_at := INF) -> ConductiveWater:
	var pools := _terrain.water_regions(impact_at)
	var first_temporary_pool := pools.size()
	_elemental.append_spell_water_regions(pools, _time, impact_at)
	var after_temporary_pool := pools.size()
	var rects: Array[Rect2] = []
	var channel := _terrain.channel_water_rect(impact_at)
	if channel.has_area():
		rects.append(channel)
	_volumes.append_flood_water_rects(rects, _time, impact_at)
	# Procedural pools are entirely inside their own chunk. Only the strike and
	# explicit water shapes can reach an unloaded pool or connect it to a neighbor.
	var seen: Dictionary[Vector2i, bool] = {}
	_terrain.append_unloaded_water(pools, Rect2(Vector2(at.x, at.z), Vector2.ZERO), seen, impact_at)
	for i in range(first_temporary_pool, after_temporary_pool):
		var pool := pools[i]
		var radius := Vector2.ONE * pool.z
		_terrain.append_unloaded_water(pools, Rect2(Vector2(pool.x, pool.y) - radius, radius * 2.0), seen, impact_at)
	for rect in rects:
		_terrain.append_unloaded_water(pools, rect, seen, impact_at)
	var water := ConductiveWater.new()
	water.connect_at(at, pools, rects)
	return water


func _roland_lightning_arc(origin: Vector3, impact: Vector3, water: ConductiveWater) -> void:
	var chosen: Actor
	var best := 4.8 * 4.8
	for enemy in _enemies:
		var distance := enemy.position.distance_squared_to(origin)
		if distance < best and _can_take_lightning(enemy) and _lightning_damage(enemy.position, impact, water.contains(enemy.position)) == 0:
			chosen = enemy
			best = distance
	if chosen != null:
		_elemental._draw_arc(self, origin, chosen.position)
		var arc_damage := _combos.ice_resonance(self, chosen, _lightning_after_resistance(chosen, 15))
		_damage_enemy(chosen, arc_damage, true, Storm.THUNDER)


func _can_take_lightning(enemy: Actor) -> bool:
	return enemy.hp > 0 and enemy.immunity != Storm.THUNDER and _accepts_spell_status(enemy)


func _lightning_after_resistance(enemy: Actor, amount: int) -> int:
	return roundi(amount * 0.5) if enemy.kind == &"gargoyle" else amount


func _lightning_damage(point: Vector3, at: Vector3, wet: bool) -> int:
	if point.distance_squared_to(at) <= Lightning.RADIUS * Lightning.RADIUS:
		return 25
	return 15 if wet else 0


func _show_water_net(at: Vector3) -> void:
	if _camera.is_position_in_frustum(at):
		_hud.flash_combo(Color("#78cfff"), _time)
	var ring := preload("res://game/hazards/danger_ring.gd").new()
	ring.configure(1.27, Color("#83e1ff"))
	ring.position = at + Vector3.UP * 0.046
	add_child(ring)
	_expire_battle_visual(ring, 1.4)
	_journal.combo("链式雷网")
	_hud.show_notice("天象联动 · 链式雷网", _time)


func _is_water_at(at: Vector3) -> bool:
	return _volumes.flooded(at) or _elemental.is_spell_water(at, _time) or _terrain.natural_water_at(at)


func _meteor_touches_water(at: Vector3, landed_at: float) -> bool:
	return _terrain.natural_water_at(at, landed_at) or _volumes.flooded_at(at, landed_at, _time) \
		or _elemental.spell_water_at(at, landed_at, _time) or _ambient_weather.raining_at(biome, landed_at)


func _acid_active_at_time(at: Vector3, sample_at: float) -> bool:
	for acid in _rains:
		if acid.active_at(sample_at) and acid.contains(at):
			return true
	return false


func _add_acid(at: Vector3, localized: bool, local_radius := AcidRain.LOCAL_RADIUS) -> AcidRain:
	_sound.cue(&"acid_warning")
	var acid := AcidRain.new()
	acid.configure(localized, _hero.disaster_duration(), _time, local_radius)
	acid.position = at
	acid.began.connect(_on_acid_start)
	acid.damage_tick.connect(_on_acid_tick)
	add_child(acid)
	_rains.append(acid)
	return acid


func _rain_at(at: Vector3) -> bool:
	return _ambient_weather.raining() or _in_active_acid(at)


func _in_active_acid(at: Vector3) -> bool:
	for acid in _rains:
		if acid.active_left() > 0.0 and acid.contains(at):
			return true
	return false


func _active_acid_onset_at(at: Vector3) -> float:
	var earliest := INF
	for acid in _rains:
		if acid.active_left() > 0.0 and acid.contains(at):
			earliest = minf(earliest, acid.activation_at())
	return earliest


func _acid_extinguishes_fire(at: Vector3, before := INF) -> bool:
	if _active_acid_onset_at(at) >= before:
		return false
	_combos.extinguished_fire(self, at)
	return true


func _on_acid_start(acid: AcidRain) -> void:
	# If both deadlines fall in one step, expired fires still owe their last tick.
	var onset := acid.activation_at()
	for index in range(_fire_zones.size() - 1, -1, -1):
		var fire := _fire_zones[index]
		if not fire.expired(onset) and acid.contains(fire.position):
			_combos.extinguished_fire(self, fire.position)
			fire.hide()
			fire.queue_free()
			_fire_zones.remove_at(index)
	for meteor in _meteors:
		if meteor.is_burning() and not meteor.burn_expired(onset) and acid.contains(meteor.position):
			_combos.extinguished_fire(self, meteor.position)
			meteor.extinguish()
	# An XP pickup can pause before the periodic weather and fire damage steps.
	_volumes.retire_spent_scorches(self, acid)
	for index in range(_boss_fires.size() - 1, -1, -1):
		var fire := _boss_fires[index]
		# Expiry waits until all onsets have been sampled, including an earlier overlapping rain.
		if acid.contains(fire.position) and fire.retire_if_spent(self, false):
			_boss_fires.remove_at(index)


func _retire_expired_boss_fires() -> void:
	for index in range(_boss_fires.size() - 1, -1, -1):
		var fire := _boss_fires[index]
		if fire.expired(_time):
			fire.retire()
			_boss_fires.remove_at(index)


func _on_acid_tick(acid: AcidRain) -> void:
	if _run_finished:
		acid.stop_damage()
		return
	if acid.contains(_player.position) and not _terrain.sheltered(_player.position, _time):
		var multiplier := _hero.disaster_damage() * _build.disaster_damage_multiplier()
		var damage := _acid_amount(_player, multiplier)
		if damage > 0:
			_apply_disaster_damage(damage, Storm.ACID)
			if _run_finished:
				acid.stop_damage()
				return
	for index in range(_enemies.size() - 1, -1, -1):
		var enemy := _enemies[index]
		if not acid.contains(enemy.position) or enemy.immunity == Storm.ACID or not _accepts_spell_status(enemy):
			continue
		var multiplier := BossActor.DISASTER_DAMAGE_SCALE if enemy is BossActor else 1.0
		if _hero.meta.mastered(Storm.ACID):
			multiplier *= 1.05
		var damage := _acid_amount(enemy, multiplier)
		if damage > 0:
			var last_rain_tick := enemy.kind == &"cultist" and acid.active_left() <= 0.0 and not _in_active_acid(enemy.position)
			_damage_enemy(enemy, damage, false, Storm.ACID)
			if _run_finished:
				acid.stop_damage()
				return
			if last_rain_tick and enemy.hp <= 0:
				_wet_cultist_kills = mini(RAIN_HUNT_GOAL, _wet_cultist_kills + 1)


func _acid_amount(actor: Actor, multiplier: float) -> int:
	var accrued := actor.acid_damage_remainder + actor.max_hp * AcidRain.TICK_DAMAGE_FRACTION * multiplier
	var whole := floori(accrued + 0.00001)
	actor.acid_damage_remainder = maxf(0.0, accrued - whole)
	return whole


func _start_meteor_swarm(center: Vector3, offsets: Array[Vector3] = []) -> void:
	center = center.slide(Vector3.UP)
	for offset in (_meteor_offsets(_time) if offsets.is_empty() else offsets):
		_add_meteor(center + offset)


func _meteor_offsets(warning_at: float) -> Array[Vector3]:
	var count := mini(8, 3 + int(warning_at / 180.0)) * _wrath_density()
	var phase := _rng.randf_range(0.0, TAU)
	var offsets: Array[Vector3] = [Vector3.ZERO]
	for index in range(1, count):
		var angle := phase + TAU * (index - 1) / (count - 1)
		offsets.append(Vector3(cos(angle), 0, sin(angle)) * _rng.randf_range(2.7, 4.3))
	return offsets


func _add_meteor(center: Vector3) -> Meteor:
	_sound.cue(&"warning")
	var meteor := Meteor.new()
	meteor.painted = _art_preview != null
	meteor.configure(_camera, _meteor_data, _hero.disaster_duration(), _time)
	meteor.position = center
	meteor.impact_at.connect(_on_meteor_impact.bind(meteor))
	meteor.burn_at.connect(_on_meteor_burn)
	add_child(meteor)
	_meteors.append(meteor)
	return meteor


func _on_meteor_impact(center: Vector3, meteor: Meteor) -> void:
	_sound.cue(&"impact")
	if _camera.is_position_in_frustum(center):
		_shake_until = maxf(_shake_until, _time + Meteor.IMPACT_SECONDS)
		_hud.flash_meteor(_time)
	var landed_at := meteor.landing_at()
	var landed_in_acid := _acid_active_at_time(center, landed_at)
	if landed_in_acid or _meteor_touches_water(center, landed_at):
		_combos.steam_at_contact(self, center, Storm.METEOR)
	_combos.after_snow(self, center, landed_at)
	# Rain that starts after impact can still extinguish the new fire in this step.
	if landed_in_acid or _in_active_acid(center):
		_combos.extinguished_fire(self, center)
		meteor.extinguish()
	if _in_meteor_range(_player.position, center) and not _terrain.sheltered(_player.position, _time):
		_hit_player_with_disaster(30, false, Storm.METEOR, &"meteor_impact")
		if _run_finished:
			return
		_knockback = center.direction_to(_player.position)
		if _knockback.is_zero_approx():
			_knockback = _move_direction
		_knockback_time = METEOR_KNOCKBACK_SECONDS
		_player.lift_time = maxf(_player.lift_time, METEOR_KNOCKBACK_SECONDS)
	for index in range(_enemies.size() - 1, -1, -1):
		var enemy := _enemies[index]
		if not _in_meteor_range(enemy.position, center):
			continue
		if enemy is BossActor:
			var base := roundi(Meteor.BOSS_IMPACT_CAP / BossActor.DISASTER_DAMAGE_SCALE)
			_damage_enemy(enemy, base, true, Storm.METEOR, &"", Meteor.BOSS_IMPACT_CAP)
		else:
			var amount := ceili(enemy.hp * 0.65) if enemy.elite != &"" else enemy.hp
			_damage_enemy(enemy, amount, true, Storm.METEOR)
		if _run_finished:
			return


func _on_meteor_burn(center: Vector3) -> void:
	if _in_meteor_range(_player.position, center) and _is_grounded(_player):
		_hit_player_with_disaster(8, true, Storm.METEOR, &"meteor_fire")
		if _run_finished:
			return
	for index in range(_enemies.size() - 1, -1, -1):
		var enemy := _enemies[index]
		if _in_meteor_range(enemy.position, center):
			_damage_enemy(enemy, 8, true, Storm.METEOR, &"", 0, true)
			if _run_finished:
				return


func _in_meteor_range(at: Vector3, center: Vector3) -> bool:
	return Vector2(at.x - center.x, at.z - center.z).length_squared() <= Meteor.RADIUS * Meteor.RADIUS


func _in_meteor_fire(at: Vector3) -> bool:
	for meteor in _meteors:
		if meteor.provides_heat() and _in_meteor_range(at, meteor.position):
			return true
	return false


func _disaster_escape(enemy: Actor) -> Vector3:
	if _meteors.is_empty() and _regional_weather._events.is_empty():
		return Vector3.ZERO
	var at := enemy.position
	if enemy.immunity != Storm.METEOR:
		if _use_meteor_evasion_cells:
			var cell: Variant = _meteor_evasion_cells.get(_meteor_evasion_cell(at))
			if cell != null:
				for center: Vector3 in cell:
					if _in_meteor_range(at, center):
						return _meteor_escape_direction(at, center, enemy.turn_side)
		else:
			for meteor in _meteors:
				if _in_meteor_range(at, meteor.position) and _meteor_drives_evasion(meteor):
					return _meteor_escape_direction(at, meteor.position, enemy.turn_side)
	if not _regional_weather._events.is_empty() and not _is_airborne(enemy):
		return _regional_weather.fissure_escape(at, _time, enemy.immunity, enemy.turn_side)
	return Vector3.ZERO


func _index_meteor_evasion() -> void:
	_meteor_evasion_cells.clear()
	# Keep broad-phase bounds conservative when the exact radius test rounds onto the rim.
	var bound := Meteor.RADIUS + 0.0001
	var reach := Vector3(bound, 0.0, bound)
	for meteor in _meteors:
		if not _meteor_drives_evasion(meteor):
			continue
		var center := meteor.position
		var low := _meteor_evasion_cell(center - reach)
		var high := _meteor_evasion_cell(center + reach)
		for x in range(low.x, high.x + 1):
			for z in range(low.y, high.y + 1):
				var key := Vector2i(x, z)
				if not _meteor_evasion_cells.has(key):
					_meteor_evasion_cells[key] = PackedVector3Array()
				# Append in arrival order, retaining the first overlapping hazard's direction.
				_meteor_evasion_cells[key].append(center)


func _meteor_evasion_cell(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x / METEOR_EVASION_CELL), floori(point.z / METEOR_EVASION_CELL))


func _meteor_drives_evasion(meteor: Meteor) -> bool:
	return not meteor.is_queued_for_deletion() and meteor.threatens_evasion(_time, RegionalWeather.EVADE_LEAD)


func _meteor_escape_direction(at: Vector3, center: Vector3, turn_side: float) -> Vector3:
	var away := (at - center).slide(Vector3.UP)
	return Vector3.RIGHT * turn_side if away.is_zero_approx() else away.normalized()


func _immune_to_ground_fire() -> bool:
	return character == Characters.KANE


func _hit_player_with_disaster(damage: int, ground_fire := false, kind: StringName = &"", source: StringName = &"") -> void:
	if (ground_fire and _immune_to_ground_fire()) or _terrain.sheltered(_player.position, _time):
		return
	_apply_disaster_damage(roundi(damage * _hero.disaster_damage() * _build.disaster_damage_multiplier()), kind, source)


func _apply_disaster_damage(damage: int, kind: StringName = &"", source: StringName = &"") -> void:
	if _run_finished or _player.hp <= 0 or damage <= 0:
		return
	var before := _player.hp
	_player.take_hit(_hero.mitigate(damage))
	if _player.hp < before:
		_journal.record_damage(source if source != &"" else (kind if kind != &"" else &"disaster"), before - _player.hp)
		_sound.cue(&"hurt")
		_journal.add("total.hazard_hits")
		_journal.add("total.damage_hits")
		# A reflection can finish the battle and save this hit immediately.
		if kind == Storm.THUNDER:
			_journal.add("max.thunder_hits")
		elif kind == Storm.METEOR and source == &"meteor_impact":
			_journal.add("max.meteor_hits")
		if _player.hp > 0:
			_journal.contact(kind)
	if _player.hp > 0 and _player.hp < before and _wrath_density() == 3:
		# Reflection bypasses weather resistance and uses the boss's maximum HP.
		var boss := _final_boss
		var previous := boss.hp
		_apply_enemy_damage(boss, roundi(boss.max_hp * 0.05))
		if not _run_finished and boss.hp < previous:
			boss.note_reflection(previous - boss.hp)


func _wrath_density() -> int:
	return 3 if is_instance_valid(_final_boss) and _final_boss.phase == 3 else 1


func _is_boss(enemy: Actor) -> bool:
	return enemy is BossActor


func _is_airborne(enemy: Actor) -> bool:
	if enemy is BossActor:
		return enemy.airborne()
	return enemy.kind == &"bat" or enemy.kind == &"snow_mirage" or enemy is WrathElement or (enemy.kind == &"gargoyle" and enemy.ai_mode != &"stone")


func _is_grounded(actor: Actor) -> bool:
	return actor.lift_time <= 0.0 and not _is_airborne(actor)


func _accepts_spell_status(enemy: Actor) -> bool:
	if enemy is BossActor:
		return not enemy.invulnerable()
	if enemy is WrathElement:
		return enemy.vulnerable
	return enemy.ai_mode != &"stone"


func _deal_spell_damage(enemy: Actor, damage: int, id: StringName, attack_from := Vector3.INF) -> void:
	if _run_finished:
		return
	if id == RunBuild.WATER and enemy.kind == &"gargoyle" and enemy.ai_mode == &"stone" and not enemy.stone_extended:
		enemy.ai_until += 2.0
		enemy.stone_extended = true
	var before := enemy.hp
	var final_target := enemy == _final_boss
	damage = maxi(1, roundi(damage * _hero.attack_scale(self, id))) if damage > 0 else 0
	if is_instance_valid(_witch):
		damage = maxi(1, roundi(damage * (1.0 - PlagueWitch.CURSE_PENALTY / 100.0))) if damage > 0 else 0
	if id == RunBuild.CHAIN:
		damage = _combos.ice_resonance(self, enemy, _lightning_after_resistance(enemy, damage))
	if id == RunBuild.HOLY and enemy.kind == &"skeleton":
		damage *= 2
		if _build.passive_rank(RunBuild.HOLY_BADGE) > 0:
			damage = roundi(damage * 1.5)
	var critical := _build.passive_rank(RunBuild.MASK) * 0.05
	var critical_hit := critical > 0.0 and _rng.randf() < critical
	var impact := Vector3.ZERO
	if critical_hit:
		damage = roundi(damage * 1.5)
		impact = enemy.sprite.global_position + Vector3.UP * 0.55
	_damage_enemy(enemy, damage, false, &"", id, 0, false, attack_from)
	var dealt := before - enemy.hp
	if dealt <= 0 or _run_finished:
		return
	if critical_hit:
		_hud.critical_numbers.show_hit(_camera, impact, dealt)
	if not final_target or enemy.hp > 0:
		_heal_after_spell(id, dealt, enemy.hp == 0)


func _heal_after_spell(id: StringName, dealt: int, killed: bool) -> void:
	if _player.hp <= 0:
		return
	if id == RunBuild.HOLY and _build.at_max(RunBuild.HOLY) and killed:
		_player.hp = mini(_player.max_hp, _player.hp + 1)
	var rate := _build.passive_rank(RunBuild.FANG) * 0.02
	if rate > 0.0 and _player.hp < _player.max_hp:
		_life_steal_fraction += dealt * rate
		var recovered := floori(_life_steal_fraction + 0.00001)
		_life_steal_fraction = maxf(0.0, _life_steal_fraction - recovered)
		_player.hp = mini(_player.max_hp, _player.hp + recovered)

func _damage_enemy(enemy: Actor, damage: int, disaster := false, hazard: StringName = &"", weapon: StringName = &"", hit_cap := 0, burns := false, attack_from := Vector3.INF) -> void:
	if _run_finished or enemy.hp <= 0 or not _accepts_spell_status(enemy) or (hazard != &"" and enemy.immunity == hazard):
		return
	if disaster and hazard == Storm.METEOR and burns:
		damage = _mastery_damage(enemy, damage, hazard, 0.05)
	elif disaster and Meta.DAMAGE_BONUSES.has(hazard):
		damage = _mastery_damage(enemy, damage, hazard, Meta.DAMAGE_BONUSES[hazard])
	if enemy.elite == &"steel":
		damage = roundi(damage * 0.5)
	if disaster and enemy is BossActor:
		damage = roundi(damage * BossActor.DISASTER_DAMAGE_SCALE)
	if enemy.curse_time > 0.0:
		damage = roundi(damage * 1.10)
	# Steam shares the magma damage category, but only actual fire applies burning.
	burns = burns or weapon == RunBuild.FIRE
	if damage > 0 and enemy.kind == &"troll" and burns:
		enemy.burning_until = _time + TROLL_BURN_SECONDS
	var scorched := burns and enemy.kind == &"skeleton" and damage >= enemy.hp
	var scorched_at := enemy.position if scorched else Vector3.ZERO
	var before := enemy.hp
	_apply_enemy_damage(enemy, damage, hazard, weapon, hit_cap)
	if hazard == &"" and attack_from.is_finite() and enemy.hp < before:
		_journal.directional_hit(enemy, attack_from)
	if scorched and enemy.hp == 0:
		_show_scorched_bones(scorched_at)


func _mastery_damage(enemy: Actor, amount: int, kind: StringName, bonus: float) -> int:
	if not _hero.meta.mastered(kind):
		return amount
	# Keep fractional damage so low-damage ticks still benefit over time.
	var sum: float = enemy.mastery_damage_remainders.get(kind, 0.0) + amount * bonus
	var extra := floori(sum + 0.00001)
	enemy.mastery_damage_remainders[kind] = sum - extra
	return amount + extra


func _apply_enemy_damage(enemy: Actor, damage: int, hazard: StringName = &"", weapon: StringName = &"", hit_cap := 0) -> void:
	if enemy is BossActor:
		damage = enemy.incoming_limit(damage)
	# The impact limit applies to damage actually dealt, including boss vulnerability.
	if hit_cap > 0:
		damage = mini(damage, hit_cap)
	if damage <= 0:
		return
	var final_health := enemy.hp if enemy == _final_boss and weapon != &"" else 0
	enemy.take_hit(damage)
	enemy.hit_flash_until = _time + Actor.HIT_FLASH_DURATION
	_journal.hit_enemy(self, enemy, weapon, hazard, enemy.hp <= 0)
	if enemy is BossActor:
		var old_phase: int = enemy.phase
		enemy.after_damage()
		if old_phase != enemy.phase:
			_enemy_grid.ready = false
			_homing_cache.clear()
	if enemy.hp <= 0:
		if final_health > 0:
			# Include the finishing spell's healing in the settlement snapshot, not after it.
			_heal_after_spell(weapon, final_health, true)
		if Meta.CODEX.has(hazard):
			_pending_hazard_kills[hazard] = int(_pending_hazard_kills.get(hazard, 0)) + 1
		_defeat(enemy)


func _show_scorched_bones(at: Vector3) -> void:
	var pile := _fx_pool.take(SCORCHED_BONES, SCORCHED_BONES_FRAME, 0.040, at.slide(Vector3.UP) + Vector3.UP * 0.055, false, true)
	if pile != null:
		pile.basis = Basis(Vector3.RIGHT, -PI * 0.5)


func _update_hud() -> void:
	var time_left := -1.0
	var abyss_goal := ""
	if not _run_finished:
		if _rush:
			time_left = maxf(0.0, RUSH_LIMIT - _time)
		elif abyss:
			time_left = maxf(0.0, ABYSS_LIMIT - _time)
			abyss_goal = "最终首领已败" if _final_cleared else "击败最终首领"
	var disaster := &"" if _run_finished else _active_disaster_at(_player.position)
	_hud.update_status(_player.hp, _build, _kills, _time, _storm, disaster, time_left, abyss_goal, not _run_finished)
	_hud.set_waiting_chest(_build.title(_waiting_chest) if _waiting_chest != &"" and not _run_finished else "")
	_hud.set_shadow_step(character == Characters.VEYL and not _run_finished, _hero.shadow_step_left(_time), _hero.shadow_step_blocked(self), time_left >= 0.0)
	_hud.set_combo_tint(_time, _volumes.fire_glow_at(_player.position, _time) if not _run_finished else 0.0)
	var live_rain := false
	var full_rain_left := 0.0
	var acid_left := INF
	var full_acid_warning := false
	for rain in _rains:
		if rain.is_queued_for_deletion() or not rain.contains(_player.position):
			continue
		live_rain = live_rain or rain.active_left() > 0.0
		if rain.radius < 0.0:
			full_rain_left = maxf(full_rain_left, rain.active_left())
		if not rain.live:
			var left := rain.warning_left()
			if left < acid_left or (left == acid_left and rain.radius < 0.0):
				acid_left = left
				full_acid_warning = rain.radius < 0.0
	_hud.set_weather(_time, full_rain_left > 0.0)
	_hud.set_full_rain_timer(full_rain_left if not _run_finished else 0.0)
	var snow := not _run_finished and _regional_weather.blizzard_live(_time)
	var sand := not _run_finished and _terrain.sandstorm()
	var blind_left := _combos.sand_blind_left(_time)
	_combos.hide_expired_clouds(_time)
	_hud.set_ambient_weather(_time, _ambient_weather.kind, _ambient_weather.precipitation, not _run_finished, live_rain or snow or sand, _storm.buildup(_time))
	_hud.set_sand_blind(blind_left if not _run_finished else 0.0)
	_hud.set_visibility(PixelCamera.project_ui(_camera, _player.position), _camera.world_units_per_ui_pixel(), snow, sand, _combos.steam_at(_player.position, _time), blind_left > 0.0, snow and _regional_weather.blizzard_live(_time, true), not _run_finished and is_instance_valid(_witch) and _witch.phase == 2)
	_update_resistance_badge()
	_hud.set_snow(_time, snow)
	var locked_bolt := _thunder_locked_point if _thunder_locked and _bolts_left > 0 and _time + Lightning.IMPACT_EPSILON < _thunder_first_at else Vector3.INF
	_hud.set_lightning_warnings(_camera, _strikes, _time, not _run_finished, locked_bolt)
	_hud.water_net_arcs.project(_camera, _time, not _run_finished)
	_hud.ice_resonance_arcs.project(_camera, _time, not _run_finished)
	_hud.final_reflection_arcs.project(_camera, _time, not _run_finished)
	var recovery_outlines: Array[MeshInstance3D] = []
	if not _run_finished:
		recovery_outlines = _terrain.recovery_outlines(_player.position, _time)
		if is_instance_valid(_world.recovery_ring) and _world.recovery_ring.has_meta(&"world_boundary"):
			recovery_outlines.erase(_world.recovery_ring)
	_hud.project_recovery_outlines(_camera, recovery_outlines, _art_preview != null and biome == Biomes.WOODS)
	_update_ground_warnings()
	_hud.set_enemy_charge_warnings(_camera, _enemy_director.charge_warnings, MAGE_SPEED, not _run_finished, _time)
	var show_warmth := biome == Biomes.FROST and not _run_finished and _regional_weather.has_kind(Storm.BLIZZARD)
	var cold_left := _regional_weather.cold_damage_left(_time) if show_warmth and snow and not _terrain.warm(_time) else INF
	_hud.set_warmth(_terrain.warmth_hint(self, _player.position, CAMPFIRE_AT, _time) if show_warmth else "", cold_left)
	_hud.set_shelter(_terrain.shelter_hint(_player.position, _time) if not _run_finished else "")
	_hud.set_recovery_hint(_terrain.recovery_hint(_player.position, _time, _player.hp < _player.max_hp) if not _run_finished else "")
	_hud.set_flood_exposure(not _run_finished and _is_grounded(_player) and _volumes.flooded(_player.position))
	_hud.set_tornado_capture(not _run_finished and _player.hp > 0 and _volumes.holds(_player, _time))
	_update_boss_markers()
	_hud.set_coins(_coins, _has_revival)
	var landmark := _economy.nearby(self) if not _run_finished else &""
	var landmark_hint := _economy.hint(landmark, _storm.next_kind)
	if not _run_finished and landmark_hint.is_empty():
		landmark_hint = _economy.altar_direction(self)
	_hud.set_economy(landmark_hint, _economy.compasses, ceili(maxf(0.0, _economy.xp_bonus_until - _time)))
	_hud.set_merchant_hint(_economy.merchant_hint(_player.position, landmark) if not _run_finished else "")
	_hud.set_witch_status(_witch_status_hint())
	if live_rain or acid_left < INF:
		_hud.show_acid_status(live_rain, full_rain_left > 0.0)
	var hazard_names := PackedStringArray()
	if not _run_finished:
		for kind: StringName in Storm.NAMES:
			if _weather_applies_at(kind, _player.position):
				hazard_names.append(Storm.NAMES[kind])
	if hazard_names.size() > 1:
		_hud.show_hazard_overlap(" + ".join(hazard_names))
	_update_meteor_countdown(hazard_names.size() > 1)
	var thunder := _pending_thunder_outlook()
	var thunder_left := thunder.x
	var thunder_outlook := 0.0 if thunder_left > 0.0 and _thunder_live() else thunder_left
	_hud.set_thunder_outlook(thunder_outlook, thunder.y, hazard_names.size() > 1, _meteor_countdown > 0)
	var snow_left := _regional_weather.blizzard_warning_left(_time) if not _run_finished else 0.0
	var snow_outlook := snow_left if not snow else 0.0
	_hud.set_blizzard_outlook(snow_outlook, hazard_names.size() > 1, _meteor_countdown > 0 or thunder_outlook > 0.0)
	var acid_warning := acid_left if acid_left < INF and not _run_finished else 0.0
	_hud.set_acid_outlook(acid_warning if not live_rain else 0.0, hazard_names.size() > 1, _meteor_countdown > 0 or thunder_outlook > 0.0 or snow_outlook > 0.0, full_acid_warning)
	var followup_weather := thunder_left > thunder_outlook or (snow and snow_left > 0.0) or (live_rain and acid_warning > 0.0)
	_update_pending_weather(thunder_left, snow_left, acid_warning, not hazard_names.is_empty(), full_acid_warning, followup_weather)
	_hud.set_guide_outlook(_first_guide_hint())
	_hud.set_foresight(_foresight.kind if is_instance_valid(_foresight) and not _run_finished else &"")
	_update_boss_panel()
	_hud.set_overlays(not _run_finished and get_tree().paused and _build.choices.is_empty(), not _run_finished and Input.is_action_pressed(&"build") and _build.choices.is_empty(), _build, _passive_cursor)


func _first_guide_hint() -> String:
	if _run_finished or not _storm.first_outlook(_time):
		return ""
	if _storm.next_impact != Storm.FIRST_IMPACT:
		return "首灾已预警 · 新引导留给后续"
	if not _can_guide(_storm.next_kind):
		return "本轮不可偏移 · 蓄力可留给后续天灾"
	var remaining := maxf(0.0, _storm.warning_at() - _time)
	if not _storm.guide_offset.is_zero_approx():
		return "已蓄力 · %d秒后锁定偏移" % ceili(remaining)
	var wait := maxf(0.0, _storm.guide_ready_at - _time)
	if remaining + Storm.CLOCK_EPSILON < wait + Storm.GUIDE_SECONDS - _storm.guide_charge:
		return "即将锁定偏移 · 新引导留给后续"
	if wait > 0.0:
		return "引导冷却中 · %d秒后锁定偏移" % ceili(remaining)
	if _storm.guide_charge > 0.0:
		return "蓄力中 · %d秒后锁定偏移" % ceili(remaining)
	return "%s 长按 %.1f 秒\n随移动方向偏移 · %d秒后锁定" % [_hud.guide_binding_label(), Storm.GUIDE_SECONDS, ceili(remaining)]


func _witch_status_hint() -> String:
	if _run_finished:
		return ""
	if is_instance_valid(_witch):
		return "女巫诅咒 · 攻击力 −%d%%" % PlagueWitch.CURSE_PENALTY
	if _witch_started or (_ritual_index == 0 and _wet_cultist_kills == 0):
		return ""
	if _wet_cultist_kills >= RAIN_HUNT_GOAL:
		return "猎杀完成 · %02d:%02d" % [floori(WITCH_ARRIVAL / 60.0), int(WITCH_ARRIVAL) % 60]
	var progress := "%d/%d" % [_wet_cultist_kills, RAIN_HUNT_GOAL]
	if not is_instance_valid(_ritual_rain) or _ritual_rain.is_queued_for_deletion():
		return "雨中邪教徒 · " + progress
	if not _ritual_rain.live:
		return "祭团将至 %d秒 · %s" % [ceili(_ritual_rain.warning_left()), progress]
	var offset := (_ritual_rain.position - _player.position).slide(Vector3.UP)
	var distance := offset.length()
	var remaining := ceili(_ritual_rain.active_left())
	if remaining <= 0:
		return "雨中邪教徒 · " + progress
	if distance > RITUAL_SPAWN_REACH:
		return "%s 暂停 · %s · %ds" % [progress, Biomes.bearing_text(offset, distance), remaining]
	if distance > _ritual_rain.radius:
		return "%s · %s · %ds" % [progress, Biomes.bearing_text(offset, distance), remaining]
	return "雨中邪教徒 %s · 余%ds" % [progress, remaining]


func _update_resistance_badge() -> void:
	var sources := _enemy_director.resistant_elites
	var best := 5.0 * 5.0
	var selected: Actor
	var anchor := Vector2.ZERO
	if not _run_finished and _player.hp > 0:
		for i in range(sources.size() - 1, -1, -1):
			var enemy := sources[i].get_ref()
			if enemy == null or enemy.elite != &"resistant":
				sources.remove_at(i)
				continue
			var distance := _player.position.distance_squared_to(enemy.position)
			if distance > best or not _camera.is_position_in_frustum(enemy.sprite.global_position):
				continue
			var projected := PixelCamera.project_ui(_camera, enemy.sprite.global_position)
			if not _hud.can_read_enemy_at(projected) or _wall_between(_player.position, enemy.position):
				continue
			selected = enemy
			best = distance
			anchor = projected - Vector2(0, enemy.sprite.pixel_size * enemy.sprite.texture.get_height() / (_camera.world_units_per_ui_pixel() * 2.0))
	_hud.set_elite_resistance(selected.immunity if selected != null else &"", anchor)


func _update_ground_warnings() -> void:
	var masked := _hud.has_visibility_mask()
	if _run_finished:
		_hud.show_ground_warnings(false)
		return
	var dragon := _active_storm_dragon()
	var has_dragon_cues := dragon != null and dragon.has_ground_cues(_time)
	var has_forecast := is_instance_valid(_foresight) and _foresight.get_child_count() > 0
	var has_weather_geometry := (
		not _meteors.is_empty() or not _rains.is_empty() or _volumes.has_ground_outlines()
		or _combos.has_ground_outlines() or _regional_weather.has_ground_outlines() or has_forecast
	)
	if not masked and not has_weather_geometry and not has_dragon_cues:
		_hud.show_ground_warnings(false)
		return
	var rings: Array[MeshInstance3D] = []
	var strips: Array[MeshInstance3D] = []
	var centerlines: Array[MeshInstance3D] = []
	var active_rings: Array[MeshInstance3D] = []
	var active_strips: Array[MeshInstance3D] = []
	for meteor in _meteors:
		var ring := meteor.warning_ring(_time)
		if ring != null:
			rings.append(ring)
		else:
			ring = meteor.active_ring(_time)
			if ring != null:
				active_rings.append(ring)
	for rain in _rains:
		var ring := rain.warning_ring()
		if ring != null:
			rings.append(ring)
		else:
			ring = rain.active_ring()
			if ring != null:
				active_rings.append(ring)
	_volumes.collect_outlines(_time, rings, active_rings, centerlines)
	_combos.collect_active_outlines(_time, active_rings)
	_combos.collect_thermal_warnings(_time, rings)
	_regional_weather.collect_strip_outlines(_time, strips, active_strips)
	if has_dragon_cues:
		dragon.collect_ground_cues(_time, rings, strips, active_strips)
	var enabled := masked or has_forecast or not rings.is_empty() or not active_rings.is_empty() or not centerlines.is_empty() or not strips.is_empty() or not active_strips.is_empty()
	_hud.show_ground_warnings(enabled)
	if not enabled:
		return
	if masked:
		_collect_masked_ground_warnings(rings, active_rings)
	else:
		_hud.set_boss_sector(_camera, PackedVector3Array(), false)
	_hud.project_active_hazards(_camera, active_rings, active_strips)
	_hud.project_foresight(_camera, _foresight if has_forecast else null)
	_hud.project_ground_warnings(_camera, rings, strips, centerlines)


func _active_storm_dragon() -> StormDragon:
	for boss in _active_bosses:
		if boss is StormDragon:
			return boss
	return null


func _collect_masked_ground_warnings(rings: Array[MeshInstance3D], active_rings: Array[MeshInstance3D]) -> void:
	var demon: ScorchDemon
	_enemy_director.collect_ground_attacks(_time, rings, active_rings)
	for rock in _colossus_rocks:
		if not rock.has_live_source():
			var warning := rock.warning(_time)
			if warning != null:
				rings.append(warning)
	for bottle in _poison_bottles:
		bottle.collect_outlines(rings, active_rings)
	for fire in _boss_fires:
		var ring := fire.active_ring()
		if ring != null:
			active_rings.append(ring)
	for boss in _active_bosses:
		var ring: MeshInstance3D
		if boss is GargoyleLord:
			ring = boss.dive_warning()
		elif boss is EarthColossus:
			ring = boss.impact_warning(_time)
		elif boss is PlagueWitch:
			ring = boss.ambush_warning(_time)
		elif boss is ScorchDemon:
			demon = boss
		if ring != null:
			rings.append(ring)
	if demon != null:
		_hud.set_boss_sector(_camera, demon.flame_outline(_time), demon.flame_active(_time))
	else:
		_hud.set_boss_sector(_camera, PackedVector3Array(), false)


func _thunder_live() -> bool:
	if _bolts_left > 0 and _time >= _thunder_first_at:
		return true
	for wave in _extra_thunder:
		if _time >= wave.first_at:
			return true
	for strike in _strikes:
		if strike.has_struck() and not strike.is_queued_for_deletion():
			return true
	return false


func _pending_thunder_outlook() -> Vector2:
	if _run_finished:
		return Vector2.ZERO
	var first := _pending_thunder_impact_at(_thunder_first_at, _thunder_first_warning_impact_at)
	var warned := _thunder_outlook_at
	for wave in _extra_thunder:
		var impact_at := _pending_thunder_impact_at(wave.first_at, wave.first_warning_impact_at)
		if impact_at < first:
			first = impact_at
			warned = wave.warned_at
	return Vector2(first - _time, _time - warned) if first < INF else Vector2.ZERO


func _pending_thunder_impact_at(planned: float, actual: float) -> float:
	var due := actual if actual > -INF else planned
	return due if due > _time + Lightning.IMPACT_EPSILON else INF


func _update_boss_markers() -> void:
	var snow_lanes: Node3D
	var lord_lane: Node3D
	if not _run_finished:
		for encounter in _active_bosses:
			if encounter is SnowMaiden:
				snow_lanes = encounter._fan_preview
			elif encounter is GargoyleLord:
				lord_lane = encounter._charge_preview
	_hud.set_ice_fan(_camera, snow_lanes)
	_hud.set_lord_charge(_camera, lord_lane)
	if is_instance_valid(_final_boss) and not _run_finished:
		_hud.set_wrath_warning(_camera, _final_boss._barrage, _final_boss.warning_ring())
	else:
		_hud.set_wrath_warning(_camera, null, null)


func _update_boss_panel() -> void:
	var featured: BossActor = _final_boss if is_instance_valid(_final_boss) else _boss
	if _run_finished or not is_instance_valid(featured):
		_hud.set_boss(-1, 0, 0.0, _profile.stardust)
		return
	var arriving := PackedStringArray()
	if _boss_intro > 0.0:
		for newcomer in _boss_arrivals:
			arriving.append(newcomer.title)
	var secondary_attack := ""
	for encounter in _active_bosses:
		if encounter is StormDragon and encounter != featured:
			var cue: String = encounter.attack_hint()
			if not cue.is_empty():
				secondary_attack = "%s · %s" % [encounter.title, cue]
			break
	_hud.set_boss(featured.display_hp(), featured.phase, _boss_intro, _profile.stardust, featured.title, featured.max_hp, featured.objective_hint(), arriving, secondary_attack)


func _update_pending_weather(thunder: float, snow: float, acid: float, has_weather: bool, full_acid_warning: bool, followup_weather: bool) -> void:
	var ice := _regional_weather.ice_warning_left(_time) if not _run_finished else 0.0
	_hud.set_ice_warning(_camera, _regional_weather.ice_collapse.warning_region() if ice > 0.0 else Vector3.ZERO)
	if _run_finished or (not has_weather and ice <= 0.0):
		_hud.set_pending_weather({})
		return
	_hud.set_pending_weather({
		Storm.METEOR: _meteor_countdown,
		Storm.THUNDER: thunder,
		Storm.BLIZZARD: snow,
		Storm.ACID: acid,
		Storm.QUAKE: _regional_weather.warning_left(Storm.QUAKE, _time),
		Storm.MAGMA: _regional_weather.warning_left(Storm.MAGMA, _time),
		Storm.TORNADO: _volumes.warning_left(Storm.TORNADO, _time),
		Storm.FLOOD: _volumes.warning_left(Storm.FLOOD, _time),
		IceCollapse.COUNTDOWN_ID: ice,
	}, full_acid_warning, followup_weather)


func _update_meteor_countdown(overlap: bool) -> void:
	var remaining := INF
	if not _run_finished:
		for meteor in _meteors:
			var left := meteor.warning_left(_time)
			if left > 0.0:
				remaining = minf(remaining, left)
	var seconds := 0 if remaining == INF else ceili(remaining)
	if seconds != _meteor_countdown:
		_meteor_countdown = seconds
		if seconds > 0:
			_sound.cue(&"meteor_countdown")
	_hud.set_meteor_countdown(seconds, overlap)


func _make_fx(sheet: Texture2D, data: Dictionary, size: float, at: Vector3) -> PixelFx:
	var sprite := PixelFx.new()
	sprite.configure(sheet, data, size, _art_preview != null)
	sprite.position = at
	sprite.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(sprite)
	return sprite


func _remove_shot(index: int) -> void:
	var shot := _shots[index]
	var effect := shot.view as PixelFx
	if effect != null and effect.managed:
		_fx_pool.recycle(effect)
	else:
		shot.view.hide()
		shot.view.queue_free()
	shot.view = null
	shot.target = null
	_free_shots.append(shot)
	_shots.remove_at(index)


func _clear_projectiles() -> void:
	for i in range(_shots.size() - 1, -1, -1):
		_remove_shot(i)
	_fire_burst.clear()
	_homing_cache.clear()
	_enemy_director.clear_projectiles()


func _clear_transient_visuals() -> void:
	# One-shot animations and their cleanup timers stop when settlement pauses combat.
	for child in get_children():
		if (child is PixelFx and child != _campfire_fx) or child.has_meta(TIMED_BATTLE_VISUAL):
			child.hide()
			child.queue_free()
	_fx_pool.clear_active()
	_particles.clear()
	_hud.critical_numbers.clear()
	_hud.critical_numbers.hide()
	for enemy in _enemies:
		if is_instance_valid(enemy):
			enemy.hit_flash_until = 0.0
	_sync_crowd_visuals()


func _expire_battle_visual(view: Node3D, seconds: float) -> void:
	view.set_meta(TIMED_BATTLE_VISUAL, true)
	get_tree().create_timer(seconds, false, true).timeout.connect(view.queue_free)


func _defeat(enemy: Actor) -> void:
	_kills += 1
	var bounty := _economy.pay_bounties(self)
	if bounty > 0:
		_hud.show_notice("战斗赏金 +%d 金币" % bounty, _time)
	if enemy.elite != &"":
		_journal.add("total.elites")
	_journal.kill(_time, enemy.kind, enemy.encounter_id if enemy is BossActor else &"")
	if enemy is ScorchDemon and enemy.phase == 2:
		# The last ember can fall inside a reverse enemy traversal. Keep the dead
		# parent slot until that traversal is done; record the boss reward now.
		_erase_defeated_enemy.call_deferred(enemy)
	else:
		_enemies.erase(enemy)
	if enemy.kind == &"cultist" and _in_active_acid(enemy.position):
		_wet_cultist_kills = mini(RAIN_HUNT_GOAL, _wet_cultist_kills + 1)
	if enemy is BossActor:
		enemy.release_attack_bolts()
		enemy.clear_ground_attacks()
		_boss_kills += 1
		_boss_bonus_dust += maxi(0, enemy.dust_reward - 50)
		if enemy == _witch:
			_witch = null
		_reward_boss(enemy)
		_active_bosses.erase(enemy)
		_boss_arrivals.erase(enemy)
		_sound.set_boss(not _active_bosses.is_empty())
		_boss = _active_bosses.back() if not _active_bosses.is_empty() else null
		if enemy == _final_boss:
			_final_boss = null
			_final_defeated = true
			if _player.hp > 0:
				_confirm_final_clear()
	elif enemy is EncounterPart:
		enemy.broken.emit(enemy)
	elif enemy is WrathElement:
		var ground := _reward_ground(enemy.position)
		_drop_xp(_reward_ground(ground + Vector3.LEFT * 0.18), 5)
		_drop_xp(_reward_ground(ground + Vector3.RIGHT * 0.18), 5)
		if is_instance_valid(_final_boss):
			_final_boss.element_defeated(enemy)
			_homing_cache.clear()
	else:
		_drop_enemy_rewards(enemy)
		_actor_pool.recycle(enemy)
		return
	enemy.queue_free()


func _erase_defeated_enemy(enemy: Actor) -> void:
	_enemies.erase(enemy)


func _confirm_final_clear(show_ending := true) -> void:
	_final_cleared = true
	if not abyss:
		_finish_run(show_ending)


func _resolve_downed_player(show_ending := true) -> bool:
	# Damage and the boss's defeat can occur in the same hazard update. A cross
	# resolves first at the normal revival boundary before the kill is qualified.
	if not _try_revive():
		_finish_run(show_ending)
		return true
	if _final_defeated and not _final_cleared:
		_confirm_final_clear(show_ending)
	return _run_finished


func _finish_run(show_ending := true) -> void:
	if _run_finished:
		return
	# Include tiers qualified by a same-frame revival or the time limit in the saved income.
	_economy.pay_bounties(self)
	# A finishing hit can settle before the weather bookkeeping or retire its events.
	if _player.hp > 0:
		_record_step_rain()
		_record_step_snow()
		_journal.track_flood_survival(self)
	_run_finished = true
	_hero.clear_battle_effects()
	_clear_projectiles()
	# A landing or burn can settle the run inside Meteor.advance's signal callback.
	for meteor in _meteors:
		meteor.cancel()
	_hud.clear_meteor_flash()
	_hud.clear_combo_flash()
	for strike in _strikes:
		strike.cancel()
	_strikes.clear()
	_bolts_left = 0
	_thunder_locked = false
	_extra_thunder.clear()
	for rain in _rains:
		rain.cancel()
	_rains.clear()
	_volumes.clear_battle_effects(self)
	_regional_weather.clear_battle_effects()
	for boss in _active_bosses:
		boss.clear_ground_attacks()
	for rock in _colossus_rocks:
		rock.cancel()
	_colossus_rocks.clear()
	for effects: Array in [_fire_zones, _boss_fires, _poison_bottles]:
		for effect: Node3D in effects:
			effect.hide()
			effect.queue_free()
		effects.clear()
	_enemy_director.clear_ground_attacks()
	_combos.clear_battle_effects()
	_elemental.clear_battle_effects(self)
	_clear_arcane_orbiters()
	_clear_transient_visuals()
	_clear_foresight()
	_hud.set_foresight(&"")
	_settlement_won = _player.hp > 0 and _final_cleared and (not abyss or _time >= ABYSS_LIMIT) and (not _rush or _time < RUSH_LIMIT)
	if _settlement_won:
		if abyss:
			if _kills >= Economy.ABYSS_BOUNTY_KILLS:
				_abyss_bounty_paid = _credit_coins(Economy.ABYSS_BOUNTY_GOLD)
		else:
			# These victories end combat immediately, so there is no pickup step.
			_credit_coins(BOSS_GOLD)
	_save_finished_run(show_ending)


func _save_finished_run(show_ending: bool) -> bool:
	var won := _settlement_won
	var bonus_minutes := floori(maxf(0.0, _time - FINAL_ARRIVAL) / 60.0) if abyss else 0
	var reward := Economy.stardust_reward(_time, _kills, _boss_kills, _boss_bonus_dust, won, _final_cleared, bonus_minutes)
	var wastes := _kills if biome == Biomes.WASTES and not _wastes_flushed else 0
	var first_true_ending := _final_cleared and not _profile.true_ending
	var daily_centiseconds := floori(_time * 100.0 + 0.00001) if not _daily_day.is_empty() else -1
	@warning_ignore("integer_division")
	var seconds := daily_centiseconds / 100 if daily_centiseconds >= 0 else int(_time)
	var result := _profile.settle_run(reward[&"total"] - _paid_boss_dust, seconds, abyss, _final_cleared, won, not _healing_item_used, wastes, _pending_hazard_kills, _journal.report(self, won), _daily_day, _kills, _rush, daily_centiseconds, _deferred_rewards)
	if result == OK:
		_settlement_reward = reward
		_mark_progress_saved()
	get_tree().paused = true
	_upgrade_menu.hide()
	_update_hud()
	var cause := Journal.damage_name(_journal.last_hit) if _player.hp <= 0 and _journal.last_hit != &"" else ""
	var daily_time := Daily.format_time(seconds, daily_centiseconds) if daily_centiseconds >= 0 else ""
	var deadline_reached := (_rush and _time >= RUSH_LIMIT) or (abyss and _time >= ABYSS_LIMIT)
	_hud.show_run_result(won, abyss, seconds, _kills, _boss_kills, reward, bonus_minutes, _final_cleared, result == OK, "极速" if _rush else ("每日" if _daily_day != "" else ""), cause, daily_time, deadline_reached, _abyss_bounty_paid)
	if result == OK and _profile.backup_needs_refresh:
		_hud.show_result_backup_warning()
	if result != OK:
		push_warning("Cannot save expedition result: %s" % error_string(result))
	if show_ending and first_true_ending and result == OK:
		var art := ArtStyle.hero(character) if _art_preview != null else null
		_ending.present(art if art != null else _player.portrait_art(), art != null)
		_sound.ending()
	else:
		_on_ending_closed()
	return result == OK


func _on_ending_closed() -> void:
	_sound.set_boss(false)
	_sound.set_weather(&"")


func _on_desktop_closing() -> void:
	if get_tree().current_scene == self and not _save_before_leaving(false):
		get_tree().root.get_node("DesktopShutdown").cancel_close()


func _save_before_leaving(show_ending: bool) -> bool:
	if _journal.committed:
		return true
	# Navigation can arrive after lethal damage but before the next physics step.
	if not _run_finished and _player.hp <= 0 and _resolve_downed_player(show_ending):
		return _journal.committed and not _ending.visible
	if _run_finished:
		# Retry the full settlement, not the smaller mid-run progress write.
		return _save_finished_run(show_ending) and not _ending.visible
	if _flush_wastes_kills():
		return true
	_hud.show_progress_save_error()
	return false


func _flush_wastes_kills() -> bool:
	if _journal.committed:
		return true
	var amount := _kills if biome == Biomes.WASTES and not _wastes_flushed else 0
	var report := _journal.report(self, false)
	var result := _profile.record_wastes_kills(amount, _pending_hazard_kills, report, _deferred_rewards)
	if result != OK:
		push_warning("Cannot save expedition progress: %s" % error_string(result))
		return false
	_mark_progress_saved()
	return true


func _mark_progress_saved() -> void:
	_journal.committed = true
	_wastes_flushed = true
	_pending_hazard_kills.clear()
	_deferred_rewards.clear()


func _defer_character_unlock(id: StringName) -> void:
	if id != &"" and id not in _profile.unlocked_characters and id not in _deferred_rewards.characters:
		_deferred_rewards.characters.append(id)


func _drop_enemy_rewards(enemy: Actor) -> void:
	var at := _reward_ground(enemy.position)
	if _item_roll(0.05):
		_drop_field_item(at, HEAL_POTION)
	var xp := enemy.xp_reward
	var index := 0
	var slots_protected := false
	while xp > 0:
		var value := 20 if xp >= 20 else (5 if xp >= 5 else 1)
		var angle := index * 2.4
		var offset := Vector3(cos(angle), 0, sin(angle)) * (0.11 * index)
		var point := at if index == 0 else _reward_ground(at + offset)
		if slots_protected:
			_xp_cache.bank(point, value)
		else:
			slots_protected = _drop_xp(point, value)
		xp -= value
		index += 1
	if enemy.elite != &"":
		_drop_coins(at, _rng.randi_range(10, 20))
		if _item_roll(0.20):
			_drop_field_item(at, MAGNET_FLOWER)
		if enemy.wave_chest:
			_drop_chest(at)
	elif enemy.kind == &"goblin" and _rng.randf() < 0.10:
		_drop_coins(at, 1)
	if enemy.elite == &"split":
		for i in range(mini(3, _ordinary_enemy_slots())):
			var angle := TAU * i / 3
			var offset := Vector3(cos(angle), 0, sin(angle)) * 0.86
			var child := _spawn(&"skeleton", _open_wave_position(enemy.position, offset))
			child.sprite.pixel_size *= 0.70
			child.max_hp = maxi(1, roundi(child.max_hp * 0.5))
			child.hp = child.max_hp


func _drop_coins(at: Vector3, amount: int) -> void:
	if _coin_drops.size() >= MAX_DROPS:
		_coin_cache.bank(at, amount)
		return
	_spawn_coin(at, amount)


func _spawn_coin(at: Vector3, amount: int) -> void:
	var coin := _pickup_icon(at + Vector3.UP * 0.12, COIN_DROP_FRAME)
	coin.set_meta("coins", amount)
	_coin_drops.append(coin)


func _tick_coins() -> void:
	for i in range(_coin_drops.size() - 1, -1, -1):
		var coin := _coin_drops[i]
		if _coin_pickup_open(coin.position.slide(Vector3.UP)):
			_credit_coins(int(coin.get_meta("coins")))
			_coin_drops.remove_at(i)
			_recycle_pickup(coin)
	_restore_cached_coins()


func _coin_pickup_open(at: Vector3) -> bool:
	return at.distance_squared_to(_player.position) <= COIN_PICKUP_REACH * COIN_PICKUP_REACH and not _wall_between(at, _player.position)


func _restore_cached_coins() -> void:
	if _coin_cache.is_empty() or _time < _next_coin_cache_scan:
		return
	_next_coin_cache_scan = _time + COIN_CACHE_SCAN_INTERVAL
	var at := _player.position.slide(Vector3.UP)
	if not _coin_cache.has_nearby_cells(at, COIN_RESTORE_REACH):
		return
	for _i in range(COIN_CACHE_RELEASE_LIMIT):
		var slot := -1
		var reach := COIN_RESTORE_REACH
		var can_restore := Callable()
		if _coin_drops.size() >= MAX_DROPS:
			slot = _distant_coin_slot(at)
			if slot < 0:
				# Any remaining visible coin is beyond collection range or behind cover.
				# Only a collectible cached coin can replace one without causing churn.
				slot = 0
				reach = COIN_PICKUP_REACH + 0.0001
				can_restore = _coin_pickup_open
		var saved := _coin_cache.take_near(at, reach, can_restore)
		if saved.w <= 0:
			return
		if slot >= 0:
			var displaced: Node3D = _coin_drops.pop_at(slot)
			_coin_cache.bank(displaced.position.slide(Vector3.UP), int(displaced.get_meta("coins")))
			_recycle_pickup(displaced)
		_spawn_coin(GroundDropCache.position(saved), int(saved.w))


func _distant_coin_slot(at: Vector3) -> int:
	for i in range(_coin_drops.size()):
		if _coin_drops[i].position.slide(Vector3.UP).distance_squared_to(at) >= COIN_RESTORE_REACH * COIN_RESTORE_REACH:
			return i
	return -1


func _credit_coins(base: int) -> int:
	_coin_fraction += base * _hero.meta.rank(Meta.GOLD) * 0.10
	var extra := floori(_coin_fraction + 0.00001)
	_coin_fraction -= extra
	var earned := base + extra
	_coins += earned
	_sound.cue(&"coin")
	_journal.add("max.gold", earned)
	return earned


func _tick_boss(delta: float) -> void:
	if not _motion_lab and not _boss_started and _time >= BOSS_ARRIVAL:
		_spawn_boss(_spawn_edge())
	if not _motion_lab and not _dragon_started and _time >= DRAGON_ARRIVAL:
		_dragon_started = true
		if biome == Biomes.FROST and _player.hp > 0 and Characters.AISHA not in _profile.unlocked_characters:
			if _profile.unlock_character(Characters.AISHA) == OK:
				_hud.show_notice("已解锁冰封女巫 · 艾莎", _time)
			else:
				_defer_character_unlock(Characters.AISHA)
		var dragon := StormDragon.new()
		dragon.setup(self)
		_register_boss(dragon, _spawn_edge())
	if not _motion_lab and not _witch_started and _time >= WITCH_ARRIVAL and _wet_cultist_kills >= RAIN_HUNT_GOAL:
		_witch_started = true
		_witch = PlagueWitch.new()
		_witch.setup(self)
		_register_boss(_witch, _spawn_edge())
	if not _motion_lab and not _final_spawned and _time >= (RUSH_ARRIVAL if _rush else FINAL_ARRIVAL):
		_final_spawned = true
		_final_boss = WildWrath.new()
		_final_boss.setup(self)
		_register_boss(_final_boss, _spawn_edge())
	for boss in _active_bosses.duplicate():
		if boss.hp > 0:
			boss.tick(delta, _player.position)
	for i in range(_colossus_rocks.size() - 1, -1, -1):
		var rock := _colossus_rocks[i]
		# Live colossi resolve their rocks in the original boss action order.
		if rock.is_queued_for_deletion() or (not rock.has_live_source() and rock.advance(self)):
			_colossus_rocks.remove_at(i)


func _throw_colossus_rock(source: EarthColossus, from: Vector3, target: Vector3) -> ColossusRock:
	var rock := ColossusRock.new()
	add_child(rock)
	rock.launch(self, source, from, target)
	_colossus_rocks.append(rock)
	return rock


func _spawn_boss(at: Vector3) -> void:
	_boss_started = true
	var encounter: Variant
	match biome:
		Biomes.WASTES: encounter = ScorchDemon.new()
		Biomes.FROST: encounter = SnowMaiden.new()
		Biomes.KING: encounter = EarthColossus.new()
	if encounter != null:
		encounter.setup(self)
		_register_boss(encounter, at)
		return
	var lord := GargoyleLord.new()
	lord.setup(self)
	lord.hit_area.connect(func(center: Vector3, radius: float, damage: int, attack: StringName) -> void:
		_on_boss_hit(center, radius, damage, lord, attack)
	)
	lord.summon_children.connect(_summon_gargoyles)
	lord.summon_acid.connect(func(center: Vector3) -> void: _add_acid(center, true))
	_register_boss(lord, at)


func _register_boss(boss: BossActor, at: Vector3) -> void:
	_boss = boss
	if _boss_intro < 1.0:
		_boss_arrivals.clear()
	_boss_arrivals.append(boss)
	_boss_intro = 1.0
	boss.position = at
	add_child(boss)
	if _art_preview != null:
		_art_preview.style_boss(boss)
	_enemies.append(boss)
	_active_bosses.append(boss)
	_sound.set_boss(true)
	_sound.cue(&"roar" if boss.encounter_id == &"storm_dragon" or boss.encounter_id == &"wild_wrath" else &"horn")


func _on_boss_hit(at: Vector3, radius: float, damage: int, attacker: Actor = null, source: StringName = &"") -> void:
	if at.distance_squared_to(_player.position) <= radius * radius:
		_hurt_player(damage, attacker, source)


func _summon_gargoyles(at: Vector3) -> void:
	if _ordinary_enemy_slots() < 6:
		return
	for i in range(6):
		var angle := TAU * i / 6
		var offset := Vector3(cos(angle), 0, sin(angle)) * 1.4
		_spawn(&"gargoyle", _open_wave_position(at, offset))


func _reward_boss(boss: BossActor) -> void:
	var at := _reward_ground(boss.position)
	for index in range(3):
		var angle := TAU * index / 3
		_drop_xp(_reward_ground(at + Vector3(cos(angle), 0, sin(angle)) * 0.65), 20)
	_drop_chest(at, boss.chest_items)
	if boss != _final_boss or abyss:
		_drop_coins(at, BOSS_GOLD)
	var first_unlock := boss.character_reward != &"" and boss.character_reward not in _profile.unlocked_characters
	if boss.dust_reward > 0 and _profile.credit_stardust(boss.dust_reward, boss.character_reward) == OK:
		_paid_boss_dust += boss.dust_reward
		var text := "%s已倒下  ·  +%d 粉尘" % [boss.title, boss.dust_reward]
		if first_unlock:
			text += "  ·  解锁%s" % ("罗兰" if boss.character_reward == &"roland" else "薇尔")
		_hud.show_notice(text, _time)
	elif boss.dust_reward > 0:
		_deferred_rewards.boss_dust += boss.dust_reward
		_defer_character_unlock(boss.character_reward)
		_hud.show_notice("%s已倒下  ·  首领奖励待保存" % boss.title, _time)
	else:
		_hud.show_notice("%s已倒下  ·  奖励计入结算" % boss.title, _time)


func _reward_ground(at: Vector3, for_spawn := false) -> Vector3:
	var walls := _world.crowd_walls
	var blocked := walls.contains(at) or (for_spawn and _active_ice_wall_blocks_spawn(at))
	if not blocked and _world.is_chunk_loaded(at):
		return at
	var margin := _player.safe_margin
	# Offscreen deaths must respect the same geometry that will stream in later.
	var unloaded := _world.unloaded_frontier_footprints(at, REWARD_RELOCATION_RADII.back(), Actor.BODY_RADIUS + margin)
	if not blocked and not _in_unloaded_obstacle(at, unloaded):
		return at
	var player_at := _player.position
	var player_pose := _player.global_transform
	var prefer_reachable := player_at.distance_squared_to(at) <= Ruins.CHUNK_SIZE * Ruins.CHUNK_SIZE
	var fallback := Vector3.INF
	for distance: float in REWARD_RELOCATION_RADII:
		var sites: Array[Vector3] = []
		var gaps := PackedFloat64Array()
		var ordered: Array[int] = []
		for i in range(16):
			var offset := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 16.0) * distance
			var candidate := at + offset
			if walls.contains(candidate) or _in_unloaded_obstacle(candidate, unloaded):
				continue
			if for_spawn and _active_ice_wall_blocks_spawn(candidate):
				continue
			ordered.append(sites.size())
			sites.append(candidate)
			gaps.append(candidate.distance_squared_to(player_at))
		# Try the nearest clear points first, preserving the original angle order on ties.
		ordered.sort_custom(func(a: int, b: int) -> bool:
			return a < b if gaps[a] == gaps[b] else gaps[a] < gaps[b]
		)
		for entry in ordered:
			var candidate := sites[entry]
			var standing := player_pose
			standing.origin = to_global(candidate)
			if _player.test_move(standing, Vector3.ZERO, null, margin, true):
				continue
			if not prefer_reachable or not _player.test_move(player_pose, standing.origin - player_pose.origin, null, margin):
				return candidate
			if not fallback.is_finite():
				fallback = candidate
	return fallback if fallback.is_finite() else player_at


func _in_unloaded_obstacle(at: Vector3, footprints: Array[Rect2]) -> bool:
	var ground := Vector2(at.x, at.z)
	for footprint in footprints:
		if footprint.has_point(ground):
			return true
	return false


func _drop_chest(at: Vector3, items: Array[StringName] = []) -> void:
	var chest := Sprite3D.new()
	chest.texture = CHEST_ART
	chest.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	chest.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	chest.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	chest.pixel_size = 0.046 if not items.is_empty() else 0.039
	if _art_preview != null:
		var id := &"chest" if items.is_empty() else &"wood_chest"
		var art := Painted.item(id) if id == &"chest" else Painted.prop(id)
		Painted.style_sprite(chest, art, 0.68 if items.is_empty() else 0.85)
	chest.position = at + Vector3.UP * 0.46
	if items.is_empty():
		chest.set_meta("elite", true)
	else:
		chest.set_meta("items", items)
	add_child(chest)
	_boss_treasures.append(chest)


func _tick_treasures() -> void:
	var before: Array[StringName] = []
	var opened := false
	_waiting_chest = &""
	for index in range(_boss_treasures.size() - 1, -1, -1):
		var chest := _boss_treasures[index]
		var point := Vector3(chest.position.x, 0, chest.position.z)
		if point.distance_squared_to(_player.position) > 0.65 * 0.65:
			continue
		if point.distance_squared_to(_player.position) > 0.001 and _wall_between(point, _player.position):
			continue
		if not chest.get_meta("elite", false):
			var missing := _blocked_chest_passive(chest.get_meta("items"))
			if missing != &"":
				if _waiting_chest == &"":
					_waiting_chest = missing
				continue
		if not opened:
			before = _current_evolutions()
			opened = true
		_journal.add("total.chests")
		if chest.get_meta("elite", false):
			_open_elite_chest()
			_roll_chest_item(point)
			chest.queue_free()
			_boss_treasures.remove_at(index)
			continue
		var items: Array[StringName] = chest.get_meta("items")
		var start := _rng.randi_range(0, items.size() - 1)
		var granted := &""
		for step in range(items.size()):
			var item := items[(start + step) % items.size()]
			if _build.grant_passive(item):
				granted = item
				break
		_hud.show_notice("首领宝箱  ·  奖励均已满级" if granted == &"" else "首领宝箱  ·  获得%s" % _build.title(granted), _time)
		_roll_chest_item(point)
		chest.queue_free()
		_boss_treasures.remove_at(index)
	if opened:
		_announce_evolution(before)


func _blocked_chest_passive(items: Array[StringName]) -> StringName:
	if _build.passives.size() < RunBuild.MAX_SLOTS:
		return &""
	var first_missing: StringName = &""
	for id in items:
		if _build.can_grant_passive(id):
			return &""
		if first_missing == &"" and not _build.passives.has(id):
			first_missing = id
	return first_missing


func _open_elite_chest() -> void:
	var options: Array[StringName] = []
	for id in _build.eligible():
		if RunBuild.PASSIVES.has(id):
			options.append(id)
	if options.is_empty():
		_hud.show_notice("精英宝箱 · 被动已满级", _time)
		return
	var item := options[_rng.randi_range(0, options.size() - 1)]
	_build.grant_passive(item)
	_hud.show_notice("精英宝箱 · 获得%s" % _build.title(item), _time)


func _item_roll(chance: float) -> bool:
	var luck := _build.character_luck + _build.passive_rank(RunBuild.HORSESHOE) * 0.10
	return _loot_rng.randf() < minf(1.0, chance * (1.0 + luck))


func _roll_chest_item(at: Vector3) -> void:
	if not _has_revival and not _revival_used and _item_roll(0.05):
		_drop_field_item(at, REVIVAL_CROSS)
	if _item_roll(0.10):
		_drop_field_item(at, WEATHER_COMPASS)


func _drop_field_item(at: Vector3, id: StringName) -> Node3D:
	if _field_items.size() >= MAX_DROPS:
		var potion_slot := -1
		for index in range(_field_items.size()):
			if _field_items[index].get_meta("field_item") == HEAL_POTION:
				potion_slot = index
				break
		if potion_slot < 0:
			return null
		var old_potion: Node3D = _field_items.pop_at(potion_slot)
		old_potion.hide()
		old_potion.queue_free()
	var view := Sprite3D.new()
	view.texture = ITEM_TEXTURES[id]
	view.billboard = StandardMaterial3D.BILLBOARD_ENABLED
	view.texture_filter = StandardMaterial3D.TEXTURE_FILTER_NEAREST
	view.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	view.pixel_size = 0.033
	if _art_preview != null:
		Painted.style_sprite(view, Painted.item(id), 0.48)
	view.position = at + Vector3.UP * 0.25
	add_child(view)
	view.set_meta("field_item", id)
	_field_items.append(view)
	return view


func _tick_field_items() -> void:
	if _player.hp <= 0:
		return
	var magnetic_xp := 0
	for i in range(_field_items.size() - 1, -1, -1):
		var item := _field_items[i]
		var position_on_ground := item.position.slide(Vector3.UP)
		var squared := position_on_ground.distance_squared_to(_player.position)
		if squared > 0.72 * 0.72 or (squared > 0.001 and _wall_between(position_on_ground, _player.position)):
			continue
		var id: StringName = item.get_meta("field_item")
		if id == MAGNET_FLOWER:
			magnetic_xp += _magnetize_field_xp()
		elif not _apply_field_item(id):
			continue
		item.queue_free()
		_field_items.remove_at(i)
	# Resolve health pickups before cached XP can open an upgrade offer.
	if magnetic_xp > 0:
		_award_xp(magnetic_xp)


func _apply_field_item(id: StringName) -> bool:
	match id:
		HEAL_POTION:
			if _player.hp >= _player.max_hp:
				return false
			_use_healing_potion()
		REVIVAL_CROSS:
			if _has_revival or _revival_used:
				return false
			_has_revival = true
			_hud.show_notice("拾取复活十字架 · 本局可复活一次", _time)
		WEATHER_COMPASS:
			_economy.compasses += 1
			_hud.show_notice("拾取气象罗盘 · 按 Q / Y 切换降雨", _time)
		_:
			return false
	return true


func _magnetize_field_xp() -> int:
	for orb in _orbs:
		orb.set_meta("magnetized", true)
		if orb.position.slide(Vector3.UP).distance_squared_to(_player.position) >= 144.0:
			orb.set_meta("magnet_far", true)
	var cached := _xp_cache.magnetize(_player.position)
	if cached.x > 0:
		_journal.add("total.magnet_far", cached.y)
		_particles.sparkle(_player.position + Vector3.UP * 0.50)
	_hud.show_notice("磁力花 · 吸引场上经验宝石", _time)
	return cached.x


func _use_healing_potion() -> void:
	_player.hp = mini(_player.max_hp, _player.hp + roundi(_player.max_hp * 0.50))
	_healing_item_used = true
	_hud.show_notice("使用血瓶 · 恢复 50% 最大生命", _time)


func _try_revive() -> bool:
	if not _has_revival or _revival_used:
		return false
	_has_revival = false
	_revival_used = true
	_journal.interrupt_continuous_progress(_enemies, _time)
	_player.hp = roundi(_player.max_hp * 0.50)
	_player.stun_time = 0.0
	# Cancelled paralysis enters recovery now, without refreshing any remaining recovery.
	_thunder_control_ready = minf(_thunder_control_ready, _time + BOLT_PLAYER_RECOVERY)
	_player.hurt_time = 1.0
	_player.spell_push = Vector3.ZERO
	_volumes.clear_player_wind(_player, _time)
	_knockback_time = 0.0
	var new_unlock := Characters.GARETH not in _profile.unlocked_characters
	if _profile.record_revival() != OK:
		_deferred_rewards.revivals = 1
		push_warning("Cannot record revival")
	new_unlock = new_unlock and Characters.GARETH in _profile.unlocked_characters
	_hud.show_notice("复活 · 已解锁加雷斯" if new_unlock else "复活 · 恢复 50% 最大生命", _time)
	return true


# A complete negative scan is reusable only within the same synchronous reward batch.
func _drop_xp(at: Vector3, amount: int) -> bool:
	assert(amount == 1 or amount == 5 or amount == 20)
	if _orbs.size() >= MAX_DROPS:
		var reach := _xp_pickup_reach()
		# Overflow outside pickup range goes straight to the cache, not through a visible gem.
		var goal := _player.position + Vector3.UP * 0.24
		var slot := -1
		var slots_protected := false
		if at.distance_squared_to(_player.position) < reach * reach:
			slot = _distant_xp_slot(goal, reach)
			if slot < 0 and _xp_path_open(at, goal):
				slot = _blocked_xp_slot(goal)
				slots_protected = slot < 0
		if slot < 0:
			_xp_cache.bank(at, amount)
			return slots_protected
		_cache_xp_orb(slot)
	_spawn_xp_orb(at, amount)
	return false


func _cache_xp_orb(index: int) -> void:
	var orb := _orbs[index]
	_xp_cache.bank(orb.position - Vector3.UP * 0.24, int(orb.get_meta("xp")))
	_orbs.remove_at(index)
	_recycle_pickup(orb)


func _spawn_xp_orb(at: Vector3, amount: int) -> void:
	var orb := _pickup_icon(at + Vector3.UP * 0.24, XP_DROP_FRAMES[amount])
	orb.set_meta("xp", amount)
	_orbs.append(orb)


func _pickup_icon(at: Vector3, frame: int) -> Sprite3D:
	var view: Sprite3D = _free_pickup_icons.pop_back() if not _free_pickup_icons.is_empty() else null
	if view == null:
		view = Sprite3D.new()
		view.texture = DROP_ICONS
		view.hframes = 4
		view.pixel_size = 0.050
		view.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		view.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		view.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(view)
	if _art_preview != null:
		var id := &"coin" if frame == COIN_DROP_FRAME else &"experience"
		var art := Painted.item(id)
		if art != null:
			view.hframes = 1
			view.frame = 0
			view.modulate = [Color("#b2ebff"), Color("#a0ffd0"), Color("#e1c4ff"), Color.WHITE][frame]
			Painted.style_sprite(view, art, 0.35 if frame <= 0 or id == &"coin" else (0.36 + frame * 0.05))
		else:
			view.frame = frame
	else:
		view.frame = frame
	view.position = at
	view.show()
	return view


func _recycle_pickup(view: Node3D) -> void:
	view.hide()
	for key in view.get_meta_list():
		view.remove_meta(key)
	_free_pickup_icons.append(view as Sprite3D)


func _gem(at: Vector3, color: Color, radius: float) -> Node3D:
	var view := MeshInstance3D.new()
	var mesh: PrimitiveMesh
	if _art_preview != null:
		var seed := SphereMesh.new()
		seed.radius = radius * 0.48
		seed.height = radius * 1.25
		seed.radial_segments = 8
		seed.rings = 3
		mesh = seed
	else:
		var cube := BoxMesh.new()
		cube.size = Vector3.ONE * radius
		mesh = cube
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	mesh.material = material
	view.mesh = mesh
	view.position = at
	view.rotation = Vector3(0.4, 0.44, 0.72)
	add_child(view)
	return view


func _setup_world_view() -> void:
	var root := get_viewport()
	root.disable_3d = true
	_world_view = SubViewport.new()
	_world_view.size = WORLD_VIEW_SIZE if _art_preview == null else WORLD_VIEW_SIZE * 2
	# Only the battle camera renders the shared 3D scene; the UI stays on the root canvas.
	_world_view.world_3d = get_world_3d()
	_world_view.world_2d = World2D.new()
	_world_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_world_view)
	_camera = PixelCamera.new()
	if _art_preview != null:
		_camera.ui_projection_scale = 0.5
	_world_view.add_child(_camera)
	_camera.configure_view(CAMERA_OFFSET)
	_camera.current = true
	var image := TextureRect.new()
	image.texture = _world_view.get_texture()
	image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if _art_preview == null else CanvasItem.TEXTURE_FILTER_LINEAR
	if chronicle_requested:
		image.material = Chronicle.press(biome)
	elif _art_preview != null and biome == Biomes.WOODS:
		var grade := ShaderMaterial.new()
		grade.shader = WOODLAND_GRADE
		image.material = grade
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(image)
	image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _hurt_player(amount: int, attacker: Actor = null, source: StringName = &"") -> int:
	if _run_finished or _player.hurt_time > 0.0 or _player.hp <= 0:
		return 0
	var before := _player.hp
	var effective := _hero.mitigate(amount)
	if effective == 0:
		return 0
	_player.take_hit(effective)
	var dealt := before - _player.hp
	if dealt > 0 and is_instance_valid(attacker) and attacker.hp > 0 and not attacker.is_queued_for_deletion() and attacker.elite == &"leech":
		attacker.hp = mini(attacker.max_hp, attacker.hp + dealt)
	_journal.record_damage(source if source != &"" else Journal.actor_source(attacker), dealt, attacker)
	_sound.cue(&"hurt")
	_journal.add("total.damage_hits")
	_hero.frost_reaction(self, attacker)
	return dealt


func _spell_target(at: Vector3, limit: float) -> Actor:
	if not _combos.sand_blind(_time) and is_instance_valid(_final_boss):
		var target: Actor = _final_boss.exposed_element() if _final_boss.invulnerable() else _final_boss
		if target != null and target.hp > 0 and at.distance_squared_to(target.position) < limit * limit:
			if not _wall_between(at, target.position) and not _combos.occludes_aim(at, target.position, _time):
				return target
	return _nearest_enemy(at, limit, true)


func _nearest_enemy(at: Vector3, limit: float, for_aim := false) -> Actor:
	_prepare_enemy_grid()
	if _enemy_grid.ready:
		return _enemy_grid.nearest(at, limit, self, for_aim)
	var nearest: Actor
	var best := limit * limit
	for enemy in _enemies:
		if enemy.hp <= 0 or (enemy is BossActor and enemy.invulnerable()) or (enemy is WrathElement and not enemy.vulnerable):
			continue
		if for_aim and enemy.ai_mode == &"stone":
			continue
		var distance := at.distance_squared_to(enemy.position)
		if distance < best and not _wall_between(at, enemy.position):
			if for_aim and _combos.occludes_aim(at, enemy.position, _time):
				continue
			best = distance
			nearest = enemy
	return nearest


func _enemies_near(at: Vector3, radius: float) -> Array[Actor]:
	_prepare_enemy_grid()
	return _enemy_grid.query(at, radius) if _enemy_grid.ready else _enemies


func _orb_contact(at: Vector3, reach: float, id: StringName) -> Actor:
	var nearest := _nearest_enemy(at, reach)
	if nearest == null or _orb_ready(nearest, id):
		return nearest
	# Only scan the local area if the nearest enemy would absorb the contact without taking a hit.
	var best := reach * reach
	var selected: Actor
	for enemy in _enemies_near(at, reach):
		var distance := at.distance_squared_to(enemy.position)
		if distance > best or (distance == best and (selected == null or not _enemy_grid.ready or enemy.grid_order >= selected.grid_order)):
			continue
		if _orb_ready(enemy, id) and not _wall_between(at, enemy.position):
			best = distance
			selected = enemy
	return selected


func _orb_ready(enemy: Actor, id: StringName) -> bool:
	var ready_at := enemy.orbit_ready_at if id == RunBuild.ARCANE else enemy.shadow_ready_at
	return enemy.hp > 0 and not enemy.is_queued_for_deletion() and ready_at <= _time and _accepts_spell_status(enemy)


func _prepare_enemy_grid() -> void:
	if _enemy_grid_pending:
		_enemy_grid_pending = false
		_enemy_grid.rebuild(_enemies)


func _steer(enemy: Actor, direction: Vector3) -> Vector3:
	var at := enemy.position
	var crowd := not _crowd_ice_rays and enemy.uses_crowd_motion() and not enemy.crowd_walls.contains(at)
	if crowd and enemy.collision_mask == 0:
		return direction
	if _steering_path(enemy, at, direction, 0.85, crowd):
		return direction
	for turn in [60, 100, 140]:
		var tangent := direction.rotated(Vector3.UP, deg_to_rad(turn) * enemy.turn_side)
		if _steering_path(enemy, at, tangent, 0.9, crowd):
			return tangent
	enemy.turn_side *= -1.0
	return direction


func _steering_path(enemy: Actor, from: Vector3, direction: Vector3, distance: float, crowd: bool) -> bool:
	var to := from + direction * distance
	return enemy.crowd_walls.clear_path(from, to) if crowd else not _wall_between(from, to)


func _wall_between(a: Vector3, b: Vector3) -> bool:
	return _wall_ray(a + COVER_RAY_OFFSET, b + COVER_RAY_OFFSET)


func _wall_ray(a: Vector3, b: Vector3) -> bool:
	# Distant encounters in the streamed world can span hundreds of empty grid cells.
	if (_crowd_static_rays or (_crowd_ice_rays and _outside_ice_ray_bounds(a, b))) and a.distance_squared_to(b) <= Ruins.CHUNK_SIZE * Ruins.CHUNK_SIZE:
		return _world.crowd_walls.blocks_ray(a, b)
	return not _physics_wall_hit(a, b).is_empty()


func _outside_ice_ray_bounds(a: Vector3, b: Vector3) -> bool:
	# Only disjoint ray bounds skip physics; boundary and overlapping rays stay native.
	var lower := _ice_ray_bounds.position
	var upper := _ice_ray_bounds.end
	return ((a.x < lower.x and b.x < lower.x) or (a.x > upper.x and b.x > upper.x)
		or (a.z < lower.z and b.z < lower.z) or (a.z > upper.z and b.z > upper.z)
		or (a.y < lower.y and b.y < lower.y) or (a.y > upper.y and b.y > upper.y))


func _short_cover_clear_of_ice(start: Vector3, reach: float) -> bool:
	# Every candidate ray fits inside this box, allowing for rounding its endpoints.
	var spread := Vector3.ONE * (reach + 0.001)
	return _outside_ice_ray_bounds(start - spread, start + spread)


func _physics_wall_hit(a: Vector3, b: Vector3) -> Dictionary:
	_wall_query.from = a
	_wall_query.to = b
	_wall_query.collision_mask = 1
	return get_world_3d().direct_space_state.intersect_ray(_wall_query)


func _spawn(kind: StringName, at: Vector3) -> Actor:
	var enemy := _actor_pool.take(kind, at)
	_enemy_grid.ready = false
	_enemy_director.configure_spawn(enemy, _time)
	_enemies.append(enemy)
	return enemy


func _make_actor(kind: StringName, at: Vector3) -> Actor:
	var actor := Actor.new()
	actor.configure(kind)
	actor.position = at
	add_child(actor)
	return actor


func _update_camera(weight: float) -> void:
	var shake := roundf(sin(_time * 68.0) * 2.0) if _time < _shake_until else 0.0
	var cinematic := PixelCamera.intro_strength(_boss_intro) if is_instance_valid(_boss) else 0.0
	_camera.follow(_player.global_position + CAMERA_OFFSET, weight, cinematic, shake)
	_hud.player_silhouette.sync(_player.sprite, PixelCamera.project_ui(_camera, _player.sprite.global_position), _camera.world_units_per_ui_pixel())
	_sync_crowd_visuals()


func _sync_crowd_visuals() -> void:
	if _art_preview != null:
		var can_prepare := not _run_finished and _player.stun_time <= 0.0 and _build.weapons.has(RunBuild.ARCANE) and not _build.evolved(RunBuild.ARCANE) and _enemy_director.available_projectile_slots(self) > 0
		_art_preview.sync_player(_player, _camera, _time, can_prepare, _paint_prep_for_hero())
		_art_preview.sync_wolves(_enemies, _camera, _time)
		_art_preview.sync_woodland_units(_enemies, _camera)
	_crowd_visuals.sync(_enemies, _camera.global_basis, crowd_motion_enabled and _enemies.size() >= EnemyGrid.BUILDS_AT, _time, _art_preview != null)
	var warnings := PackedStringArray()
	for boss in _active_bosses:
		if is_instance_valid(boss) and boss.hp > 0:
			if _art_preview != null:
				var cue := _art_preview.sync_boss(boss, _time)
				if not cue.is_empty():
					warnings.append(cue)
			boss.sync_sprite_effects(_time < boss.hit_flash_until, _time < boss.frozen_until)
	if _art_preview != null:
		_hud.set_painted_boss_cues(warnings if not _run_finished else PackedStringArray())


func _paint_prep_for_hero() -> bool:
	if character == Characters.MAUD or _run_finished or _player.hp <= 0 or _player.stun_time > 0.0:
		return false
	var id: StringName = _hero.data["weapon"]
	if not _build.weapons.has(id):
		return false
	var remaining := _fire_cooldown if id == RunBuild.FIRE else _elemental.paint_ready_at(id, _build.shot_count(id)) - _time
	if remaining <= 0.0 or remaining > 0.19:
		return false
	if id == RunBuild.CURSE:
		return true
	if _enemy_director.available_projectile_slots(self) <= 0 and id in [RunBuild.FIRE, RunBuild.WATER, RunBuild.ICE, RunBuild.HOLY] and not _build.evolved(id):
		return false
	for enemy in _enemies:
		if enemy.hp <= 0 or enemy.ai_mode == &"stone" or (enemy is BossActor and enemy.invulnerable()):
			continue
		if enemy.position.distance_squared_to(_player.position) < 8.2 * 8.2 and not _wall_between(_player.position, enemy.position) and not _combos.occludes_aim(_player.position, enemy.position, _time):
			return true
	return false


func _baseline_sun() -> float:
	return 0.68 if biome == Biomes.FROST else 0.85


func _add_lighting() -> void:
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#d6ddc9")
	environment.ambient_light_energy = 0.52 if biome == Biomes.FROST else 0.66
	environment.glow_enabled = false
	world.environment = environment
	add_child(world)
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-62, -31, 0)
	_sun.light_color = Color(Biomes.DATA[biome]["sun"])
	_sun.light_energy = _baseline_sun()
	_sun.shadow_enabled = true
	_sun.shadow_blur = 0.0
	if _art_preview != null and biome == Biomes.WOODS:
		_sun.rotation_degrees = WoodlandShadow.SUN_ROTATION
		_sun.shadow_blur = 1.15
		_sun.shadow_opacity = 0.72
	add_child(_sun)


func _bind_controls() -> void:
	for i in range(Economy.ORDER.size()):
		var action := StringName("shop_%d" % i)
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			var key := InputEventKey.new()
			key.physical_keycode = KEY_1 + i
			InputMap.action_add_event(action, key)
	for action: StringName in INPUT_BINDINGS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for key: Key in INPUT_BINDINGS[action]:
			var event := InputEventKey.new()
			event.physical_keycode = key
			InputMap.action_add_event(action, event)
		if GAMEPAD_AXES.has(action):
			var joystick := InputEventJoypadMotion.new()
			joystick.device = ANY_JOYPAD
			joystick.axis = GAMEPAD_AXES[action][0]
			joystick.axis_value = GAMEPAD_AXES[action][1]
			InputMap.action_add_event(action, joystick)
		if GAMEPAD_BUTTONS.has(action):
			var button := InputEventJoypadButton.new()
			button.device = ANY_JOYPAD
			button.button_index = GAMEPAD_BUTTONS[action]
			InputMap.action_add_event(action, button)


func _read_metadata(asset: String) -> Dictionary:
	return PixelFx.metadata_for(asset)
