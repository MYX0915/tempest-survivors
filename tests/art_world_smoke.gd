extends SceneTree

const Arena = preload("res://game/arena.gd")
const Painted = preload("res://game/painted_world.gd")
const Biomes = preload("res://game/biomes.gd")
const Storm = preload("res://game/storm.gd")
const Lightning = preload("res://game/hazards/lightning.gd")
const PixelFx = preload("res://game/fx.gd")
const Demon = preload("res://game/bosses/scorch_demon.gd")
const Ring = preload("res://game/hazards/danger_ring.gd")
const Camera = preload("res://game/camera_snap.gd")
const COVERED_PROPS := [&"monastery", &"waste_arch", &"longhouse", &"throne"]
const COVERED_SITES := [&"pond", &"lava", &"ice", &"river"]
const FX_LIST := [
	"acid-rain", "arcane-orb", "blizzard", "campfire", "earth-spike", "fire-tornado",
	"fireball", "flame-pillar", "geyser", "hit-spark", "holy-pillar", "ice-lance",
	"ice-shatter", "lightning-strike", "meteor", "poison-cloud", "quake", "smoke-bomb",
	"tornado", "void-orb", "water-orb", "wave-crash",
]

var _errors: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_maps()
	_check_woodland_presentation()
	_check_fx()
	_check_parts_and_items()
	for error in _errors:
		printerr("FAIL: ", error)
	if _errors.is_empty():
		print("PASS: four terrain families, authored landmarks, painted loot and boss parts, all 22 FX and unchanged warning geometry.")
	quit(int(not _errors.is_empty()))


func _arena(id := Biomes.WOODS, painted := true) -> Arena:
	var arena := Arena.new()
	arena.art_preview_requested = painted
	arena.profile_path = "user://painted-world-test.cfg"
	arena.run_seed_override = 81413
	arena.biome = id
	root.add_child(arena)
	arena.set_physics_process(false)
	return arena


func _check_maps() -> void:
	for i in range(Biomes.ORDER.size()):
		var id: StringName = Biomes.ORDER[i]
		var arena := _arena(id)
		var props: Array = []
		var surfaces: Array = []
		for node in arena._world.get_children():
			if node.has_meta(&"painted_prop"):
				props.append(node.get_meta(&"painted_prop"))
			if node.has_meta(&"painted_surface"):
				surfaces.append(node.get_meta(&"painted_surface"))
		_check(COVERED_PROPS[i] in props and COVERED_SITES[i] in surfaces, "%s has a unique landmark and native surface" % id)
		_check(Painted.map_panel(id) != null, "map card uses a dedicated illustration")
		var offset := Vector3(34.0, 0, 0)
		arena._world.follow(offset)
		_check(arena._world.frontier_site_at(Vector3(41, 0, 7), true).surface.has_meta(&"painted_surface"), "streamed environmental site reloads its texture")
		arena.free()


func _check_fx() -> void:
	for id: String in FX_LIST:
		var original := load("res://assets/fx/%s.png" % id) as Texture2D
		var data := PixelFx.metadata_for(id)
		var sprite := PixelFx.new()
		sprite.manual_lifetime = true
		sprite.configure(original, data, 0.02, true)
		var skin := Painted.effect(StringName(id))
		_check(skin != null and sprite.texture == skin and sprite._paint_active, "%s replaces original PixelFX art" % id)
		sprite.seek(0.29)
		_check(sprite._frame_end == int(data["frames"]) and sprite.texture == skin, "%s keeps the existing timeline and its painted atlas" % id)
		sprite.configure(original, data, 0.02, false)
		_check(not sprite._paint_active and sprite.texture is AtlasTexture and sprite.material_override == null, "pooled FX can return safely to original art")
		sprite.free()
	var arena := _arena()
	_check(arena._hud._painted_weather and arena._hud._rain.texture == Painted.effect(&"acid-rain"), "HUD weather uses painted animation")
	var bolt := Lightning.new()
	arena.add_child(bolt)
	bolt.start(arena._camera, arena._lightning_data, 0.0, true, true)
	var warning_size: Vector2 = (bolt._ring.mesh as PlaneMesh).size
	var strike_count := [0]
	bolt.strike_at.connect(func(_at: Vector3) -> void: strike_count[0] += 1)
	bolt.advance(Lightning.LEAD - 0.02)
	_check(bolt.warning_active(Lightning.LEAD - 0.02) and strike_count[0] == 0, "painted thunder still has the original warning")
	bolt.advance(Lightning.LEAD)
	_check(strike_count[0] == 1 and bolt._ring.mesh.size == warning_size and bolt._ring.material_override.albedo_texture == Painted.RING,
		"the new ring preserves lightning radius and exact hit time")
	arena.free()


func _check_woodland_presentation() -> void:
	var arena := _arena()
	var stone_views := 0
	var covered_colliders := 0
	var tree_heights := {}
	var dominant_arch := false
	var muddy_basins := 0
	var altar_scale := true
	var wall_heights := {}
	for node in arena._world.get_children():
		var prop: StringName = node.get_meta(&"painted_prop", &"")
		if prop in [&"wall", &"monastery"]:
			stone_views += 1
		var scenery := node as Sprite3D
		if scenery != null:
			var height := scenery.pixel_size * scenery.texture.get_height()
			if prop == &"tree":
				if scenery.material_override.get_shader_parameter(&"tree_shape"):
					tree_heights[roundi(height * 100.0)] = true
			elif prop == &"monastery":
				dominant_arch = is_equal_approx(height, 1.78 * 2.0)
			elif prop == &"altar":
				var width := scenery.texture.get_width() * scenery.pixel_size * scenery.scale.x
				altar_scale = altar_scale and is_equal_approx(height, 1.28) and is_equal_approx(width, 1.55)
			elif prop == &"wall":
				wall_heights[roundi(height * 100.0)] = true
		if node.has_meta(&"solid_size") and is_equal_approx(node.position.y, 0.58):
			if not node.visible and node.get_child(0) is StaticBody3D:
				covered_colliders += 1
		if node.get_meta(&"painted_surface", &"") == &"pond":
			var basin := node.material_override as ShaderMaterial
			if basin != null and is_equal_approx(basin.get_shader_parameter(&"mesh_radius"), arena._world.PUDDLE_RADIUS):
				muddy_basins += 1
	_check(stone_views == 4 and covered_colliders == 4, "woodland masonry replaces the four block visuals without removing their colliders")
	_check(tree_heights.size() >= 3 and tree_heights.keys().min() >= 445
		and tree_heights.keys().max() <= 534 and dominant_arch and altar_scale and wall_heights.size() == 2
		and wall_heights.has(110) and wall_heights.has(152),
		"woodland preserves tall landmarks while the small walls and altars fit the knee-to-waist scale")
	_check(muddy_basins == 2, "both woodland puddles use their original world radius for the mud-edge material")
	var recovery := arena._world.recovery_ring
	arena._hud.project_recovery_outlines(arena._camera, [recovery], true)
	var marker := arena._hud._recovery_rings.get_child(0) as Sprite2D
	var edge := Camera.project_ui(arena._camera, recovery.global_position + Vector3.RIGHT * Biomes.HEAL_STATUE_RADIUS)
	var midpoint := Camera.project_ui(arena._camera, recovery.global_position)
	_check(is_equal_approx(marker.scale.x * marker.texture.get_width(), 2.0 * absf(edge.x - midpoint.x))
		and marker.modulate.a < 0.65, "painted recovery ring uses its own texture size and a quieter tint")
	var wolf := arena._spawn(&"werewolf", Vector3.RIGHT * 3.0)
	var bat := arena._spawn(&"bat", Vector3.BACK * 2.0)
	arena._enemy_director.step(arena, wolf, 0.0, 0)
	arena._sync_crowd_visuals()
	arena._update_hud()
	var arrow := arena._hud._enemy_charge_warnings.get_child(0) as Line2D
	var motion: Vector3 = arena._enemy_director.pending_charge_motion(wolf, arena.MAGE_SPEED, arena._time)
	var warning_tip := Camera.project_ui(arena._camera, wolf.position + motion).round()
	_check(arrow.width > 2.0 and arrow.get_child_count() == 2 and arrow.points[1] == warning_tip,
		"high-contrast wolf cue keeps the original charge endpoint")
	var cast_direction := -arena._sun.global_basis.z.slide(Vector3.UP).normalized()
	var screen_cast := Camera.project_ui(arena._camera, cast_direction) - Camera.project_ui(arena._camera, Vector3.ZERO)
	_check(screen_cast.x > 0.0 and absf(screen_cast.x - screen_cast.y) < 0.7, "woodland key light projects down-right at approximately 45 degrees")
	for actor in [arena._player, wolf]:
		var shadow := actor.get_node_or_null("WoodlandContactShadow") as MeshInstance3D
		_check(shadow != null and shadow.position.slide(Vector3.UP).normalized().dot(cast_direction) > 0.99,
			"woodland contact shadow follows the same key light as scenery")
	var flight_shadow := bat.get_node_or_null("WoodlandContactShadow") as MeshInstance3D
	_check(flight_shadow != null and flight_shadow.position.y < 0.05 and flight_shadow.get_instance_shader_parameter(&"weight") < 0.6,
		"flying enemy uses a separate faint ground footprint")
	var amount := arena._particles.active
	arena._player.paint_distance = 1.05
	arena._woodland_footstep(1.02, Vector3.RIGHT)
	_check(arena._particles.active == amount + 3, "three dust flecks are emitted on a dry footfall")
	arena._woodland_footstep(1.04, Vector3.RIGHT)
	_check(arena._particles.active == amount + 3, "the passing frames do not produce another dust burst")
	arena.free()


func _check_parts_and_items() -> void:
	var arena := _arena(Biomes.WASTES)
	for id in Painted.ELITES:
		_check(Painted.elite(id) != null, "a painted split variant exists: %s" % id)
	for id in Painted.PARTS:
		_check(Painted.part(id) != null, "a painted boss add or prop exists: %s" % id)
	var chest_pos := Vector3(4, 0, 4)
	arena._drop_chest(chest_pos)
	_check(arena._boss_treasures.back().texture == Painted.item(&"chest"), "chest has a distinct painted pickup")
	var field := arena._drop_field_item(chest_pos, Arena.WEATHER_COMPASS) as Sprite3D
	_check(field.texture == Painted.item(&"weather_compass") and field.get_meta("field_item") == Arena.WEATHER_COMPASS,
		"field item replacement leaves the pickup identity intact")
	var demon := Demon.new()
	demon.setup(arena)
	arena._register_boss(demon, chest_pos)
	demon.hp = 1250
	demon.after_damage()
	arena._sync_crowd_visuals()
	_check(not demon.sprite.visible, "obsolete boss body stays hidden during a split")
	_check(demon._embers.size() == 3 and demon._embers[0].sprite.texture == Painted.part(&"demon_ember"),
		"phase split draws the new ember sprites using the original enemy slots")
	_check(demon._embers[0].sprite.pixel_size * demon._embers[0].sprite.texture.get_height() < 1.0,
		"painted summon doesn't inherit enormous world size from the HD boss")
	arena.free()


func _check(condition: bool, message: String) -> void:
	if not condition:
		_errors.append(message)
