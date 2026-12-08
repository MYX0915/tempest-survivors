extends Node3D

const CrowdWalls = preload("res://game/crowd_walls.gd")
const Painted = preload("res://game/painted_world.gd")
const ArtStyle = preload("res://game/art_style_catalog.gd")
const Biomes = preload("res://game/biomes.gd")
const PixelFx = preload("res://game/fx.gd")
const GroundRing = preload("res://game/hazards/danger_ring.gd")
const Landmark = preload("res://game/landmark_view.gd")
const CAMPFIRE := preload("res://assets/fx/campfire.png")
const WOODLAND_GROUND := preload("res://game/woodland_ground.gdshader")
const WOODLAND_PUDDLE := preload("res://game/woodland_puddle.gdshader")
const WOODLAND_PROP := preload("res://game/woodland_prop.gdshader")
const Chronicle := preload("res://game/chronicle/palette.gd")
const Shoreline := preload("res://game/chronicle/shoreline.gd")
const CHRONICLE_EMBER := preload("res://game/chronicle/ember.gdshader")
const TERRAIN_CUE := preload("res://game/chronicle/terrain_cue.gdshader")
const CUE_WATER := 0
const CUE_OASIS := 1
const CUE_ICE := 2
const CUE_BROKEN := 3
const WoodlandShadow = preload("res://game/woodland_shadow.gd")
const PUDDLES := [Vector3(-5.7, 0, -2.0), Vector3(6.2, 0, 4.8)]
const PUDDLE_RADIUS := 1.38
const CHUNK_SIZE := 32.0
const HALF_CHUNK := CHUNK_SIZE * 0.5
const FRONTIER_TIDE_EXTENSION := 0.85
const BROKEN_ICE_TINT := Color("#396f9b")
const ALTAR_CHANCE := 4
const TREE_SOLID := Vector3(0.32, 1.2, 0.34)
const RIDGE_SOLID := Vector3(2.6, 0.8, 2.6 * 0.71)
const SNOW_TREE_SOLID := Vector3(0.38, 1.32, 0.38)
const ALTAR_SOLID := Vector3(1.12, 0.88, 1.0)
const FRONTIER_SOLIDS := {
	Biomes.WOODS: TREE_SOLID, Biomes.WASTES: RIDGE_SOLID,
	Biomes.FROST: SNOW_TREE_SOLID, Biomes.KING: ALTAR_SOLID,
}

class FrontierSite:
	var cell: Vector2i
	var at: Vector3
	var radius: float
	var broken := false
	var surface: MeshInstance3D
	var bank: MeshInstance3D
	var hearth: Node3D

	func contains(point: Vector3, extra := 0.0) -> bool:
		return Biomes.circle_at(point, at, radius + extra)

var crowd_walls := CrowdWalls.new()
var preview_floor: Texture2D
var chronicle := false

var biome: StringName = Biomes.WOODS
var _stone: Color
var _dark_stone: Color
var ice: Array[MeshInstance3D] = []
var flooded_bank: MeshInstance3D
var recovery_ring: GroundRing
var _seed: int
var _focus := Vector2i.ZERO
var _chunks: Dictionary[Vector2i, Node3D] = {}
var _frontier_sites: Dictionary[Vector2i, FrontierSite] = {}
var _frontier_altars: Dictionary[Vector2i, Node3D] = {}
var _broken_frontier_ice: Dictionary[Vector2i, bool] = {}
var _frontier_tide := false
var _campfire_metadata: Dictionary
var _ground_mesh: PlaneMesh
var _frontier_mesh: PlaneMesh
var _frontier_site_mesh: CylinderMesh
var _terrain_cue_plane: PlaneMesh
var _building: Node3D
var _frontier_box_meshes: Dictionary[Vector3, BoxMesh] = {}
var _frontier_box_materials: Dictionary[Color, StandardMaterial3D] = {}
var _frontier_box_shapes: Dictionary[Vector3, BoxShape3D] = {}
var _woodland_prop_materials: Dictionary[StringName, ShaderMaterial] = {}


func configure(id: StringName, seed_value: int) -> void:
	biome = id
	_seed = seed_value


func _ready() -> void:
	_stone = Color(Biomes.DATA[biome]["stone"])
	_dark_stone = _stone.darkened(0.24)
	if preview_floor == null:
		_ground_mesh = _make_ground_mesh(_ground_texture(), 0.5, 0.25)
		_frontier_mesh = _make_ground_mesh(_ground_texture(false), 1.0, 0.0)
	else:
		_ground_mesh = _make_ground_mesh(preview_floor, 1.0, 0.0)
		_frontier_mesh = _ground_mesh
	_add_ground(self, Vector3.ZERO, _ground_mesh)
	match biome:
		Biomes.WOODS: _woods()
		Biomes.WASTES: _wastes()
		Biomes.FROST: _frost()
		Biomes.KING: _king()
	_stream_chunks(_focus)


func _make_ground_mesh(texture: Texture2D, uv_scale: float, uv_offset: float) -> PlaneMesh:
	var plane := PlaneMesh.new()
	plane.size = Vector2(CHUNK_SIZE, CHUNK_SIZE)
	if chronicle:
		plane.material = Chronicle.ground(biome)
		return plane
	if biome == Biomes.WOODS and preview_floor != null:
		var woodland := ShaderMaterial.new()
		woodland.shader = WOODLAND_GROUND
		woodland.set_shader_parameter(&"woodland_floor", texture)
		plane.material = woodland
		return plane
	var ground_material := StandardMaterial3D.new()
	ground_material.albedo_texture = texture
	ground_material.texture_filter = StandardMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if texture == preview_floor else StandardMaterial3D.TEXTURE_FILTER_NEAREST
	ground_material.uv1_scale = Vector3(uv_scale, uv_scale, 1)
	ground_material.uv1_offset = Vector3(uv_offset, uv_offset, 0)
	plane.material = ground_material
	return plane


func _add_ground(parent: Node3D, at: Vector3, plane: PlaneMesh) -> void:
	var ground := MeshInstance3D.new()
	ground.position = at
	ground.mesh = plane
	parent.add_child(ground)


static func chunk_at(at: Vector3) -> Vector2i:
	return Vector2i(floori((at.x + HALF_CHUNK) / CHUNK_SIZE), floori((at.z + HALF_CHUNK) / CHUNK_SIZE))


static func chunk_center(at: Vector3) -> Vector3:
	return _chunk_origin(chunk_at(at))


static func _chunk_origin(key: Vector2i) -> Vector3:
	return Vector3(key.x * CHUNK_SIZE, 0, key.y * CHUNK_SIZE)


func is_chunk_loaded(at: Vector3) -> bool:
	var key := chunk_at(at)
	return key == Vector2i.ZERO or _chunks.has(key)


func unloaded_frontier_footprints(at: Vector3, reach: float, clearance: float) -> Array[Rect2]:
	var lo := chunk_at(at - Vector3.ONE * reach)
	var hi := chunk_at(at + Vector3.ONE * reach)
	var size: Vector3 = FRONTIER_SOLIDS[biome]
	var width := Vector2(size.x, size.z)
	var result: Array[Rect2] = []
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var key := Vector2i(x, z)
			if key == Vector2i.ZERO or _chunks.has(key):
				continue
			var origin := _chunk_origin(key)
			for point in _frontier_obstacle_points(origin, _frontier_rng(key)):
				var center := Vector2(point.x, point.z)
				result.append(Rect2(center - width * 0.5, width).grow(clearance))
	return result


func follow(at: Vector3) -> bool:
	var focus := chunk_at(at)
	if focus == _focus:
		return false
	_focus = focus
	_stream_chunks(focus)
	return true


func _stream_chunks(focus: Vector2i) -> void:
	for key: Vector2i in _chunks.keys():
		var difference := (key - focus).abs()
		if difference.x <= 1 and difference.y <= 1:
			continue
		var chunk := _chunks[key]
		for view in chunk.get_children():
			if view.has_meta("solid_size"):
				crowd_walls.remove_box(view.position, view.get_meta("solid_size"))
		remove_child(chunk)
		chunk.queue_free()
		_chunks.erase(key)
		_frontier_sites.erase(key)
		_frontier_altars.erase(key)
	for x in range(focus.x - 1, focus.x + 2):
		for z in range(focus.y - 1, focus.y + 2):
			var key := Vector2i(x, z)
			if key != Vector2i.ZERO and not _chunks.has(key):
				_build_chunk(key)


func _build_chunk(key: Vector2i) -> void:
	var chunk := Node3D.new()
	add_child(chunk)
	_chunks[key] = chunk
	var origin := _chunk_origin(key)
	_add_ground(chunk, origin, _frontier_mesh)
	var rng := _frontier_rng(key)
	_building = chunk
	for point in _frontier_obstacle_points(origin, rng):
		match biome:
			Biomes.WOODS: _tree(point)
			Biomes.WASTES: _ridge(point)
			Biomes.FROST: _snow_tree(point)
			Biomes.KING: altar(point)
	_building = null
	_add_frontier_site(key, origin, chunk, rng)
	_add_frontier_altar(key, origin, chunk)


func _frontier_rng(key: Vector2i) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(key.x, key.y, 0)) ^ _seed
	return rng


func _frontier_obstacle_points(origin: Vector3, rng: RandomNumberGenerator) -> Array[Vector3]:
	var points: Array[Vector3] = []
	for x in [-10.0, 0.0, 10.0]:
		for z in [-10.0, 0.0, 10.0]:
			var point := origin + Vector3(x + rng.randf_range(-2, 2), 0, z + rng.randf_range(-2, 2))
			if rng.randf() >= 0.18:
				points.append(point)
	return points


func _frontier_site_geometry(key: Vector2i, origin: Vector3, rng: RandomNumberGenerator) -> FrontierSite:
	var site := FrontierSite.new()
	site.cell = key
	site.at = origin + Vector3(5.0 if rng.randf() < 0.5 else -5.0, 0, 5.0 if rng.randf() < 0.5 else -5.0)
	site.radius = rng.randf_range(1.85, 2.35)
	site.broken = _broken_frontier_ice.has(key)
	return site


func _add_frontier_site(key: Vector2i, origin: Vector3, chunk: Node3D, rng: RandomNumberGenerator) -> void:
	var site := _frontier_site_geometry(key, origin, rng)
	var tint := Color("#405e68")
	match biome:
		Biomes.WASTES:
			tint = Color("#ed622f")
		Biomes.FROST:
			tint = BROKEN_ICE_TINT if site.broken else Color("#83c5d9")
			_add_hearth(site, origin * 2.0 - site.at, chunk)
		Biomes.KING:
			tint = Color("#3a5e79")
			site.bank = _puddle(site.at - Vector3.UP * 0.006, site.radius + FRONTIER_TIDE_EXTENSION, Color("#4c8097"), chunk, &"flood")
			site.bank.visible = _frontier_tide
	site.surface = _puddle(site.at, site.radius, tint, chunk, &"river" if site.broken else &"")
	if biome == Biomes.WASTES:
		site.surface.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var core := _puddle(site.at + Vector3.UP * 0.008, site.radius * 0.70, Color("#ffa24c"), chunk)
		core.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_frontier_sites[key] = site


func _add_hearth(site: FrontierSite, at: Vector3, chunk: Node3D) -> void:
	if _campfire_metadata.is_empty():
		_campfire_metadata = PixelFx.metadata_for("campfire")
	_paint_obstacle(&"hearth", at, 0.78, chunk)
	var fire := PixelFx.new()
	fire.configure(CAMPFIRE, _campfire_metadata, 0.022, preview_floor != null)
	fire.position = at + Vector3.UP * 0.04
	fire.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fire.process_mode = Node.PROCESS_MODE_PAUSABLE
	chunk.add_child(fire)
	site.hearth = fire


func _add_frontier_altar(key: Vector2i, origin: Vector3, chunk: Node3D) -> void:
	# Keep landmark rolls separate from the terrain and combat streams.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(key.x, key.y, 1)) ^ _seed
	if rng.randi_range(1, ALTAR_CHANCE) != 1:
		return
	var site := _frontier_sites[key]
	# The other diagonal avoids both the environmental site and its mirrored hearth.
	var offset := site.at - origin
	offset.z = -offset.z
	if rng.randi_range(0, 1) == 1:
		offset = -offset
	for sign_value: float in [1.0, -1.0]:
		var at := origin + offset * sign_value
		if crowd_walls.clear_path(at - Vector3.RIGHT, at + Vector3.RIGHT) and crowd_walls.clear_path(at - Vector3.BACK, at + Vector3.BACK):
			_frontier_altars[key] = Landmark.create(chunk, at, Landmark.ALTAR_ART, Landmark.ALTAR_COLOR, preview_floor != null)
			return


func frontier_altar_at(point: Vector3) -> Node3D:
	return _frontier_altars.get(chunk_at(point))


func closest_frontier_altar(point: Vector3, max_distance: float) -> Node3D:
	var closest: Node3D
	var distance := max_distance * max_distance
	for key: Vector2i in _frontier_altars:
		var candidate := _frontier_altars[key]
		var squared := candidate.position.distance_squared_to(point)
		if squared <= distance:
			closest = candidate
			distance = squared
	return closest


func frontier_site_at(point: Vector3, include_unloaded := false) -> FrontierSite:
	var key := chunk_at(point)
	var site := _frontier_sites.get(key) as FrontierSite
	if site != null or not include_unloaded or key == Vector2i.ZERO:
		return site
	var origin := _chunk_origin(key)
	var rng := _frontier_rng(key)
	# Consume the same draws as chunk construction without creating any world nodes.
	_frontier_obstacle_points(origin, rng)
	return _frontier_site_geometry(key, origin, rng)


func frontier_sites() -> Array:
	return _frontier_sites.values()


func break_frontier_ice(cell: Vector2i) -> bool:
	if biome != Biomes.FROST or cell == Vector2i.ZERO or _broken_frontier_ice.has(cell):
		return false
	_broken_frontier_ice[cell] = true
	var site := _frontier_sites.get(cell) as FrontierSite
	if site != null:
		site.broken = true
		_paint_surface(site.surface, &"river")
		site.surface.material_override.albedo_color = BROKEN_ICE_TINT
	return true


func _woods() -> void:
	for point: Vector3 in PUDDLES:
		_puddle(point)

	wall(Vector3(-3.7, 0, -3), 4.7, 0.65)
	wall(Vector3(3.8, 0, 2.6), 4.5, 0.65)
	wall(Vector3(0.8, 0, -6.4), 2.5, 0.86, &"monastery")
	wall(Vector3(-6.3, 0, 3.0), 1.8, 0.78)
	for point in [Vector3(-9, 0, -7), Vector3(8, 0, -5), Vector3(9, 0, 7), Vector3(-9, 0, 8)]:
		altar(point)
	for point in [Vector3(-5.7, 0, 0.3), Vector3(5.8, 0, -2), Vector3(-6.8, 0, -5),
		Vector3(6.4, 0, -6.2), Vector3(-8.1, 0, 4.9), Vector3(6.4, 0, 6.3),
		Vector3(10.5, 0, 4.6), Vector3(-11.2, 0, -3.4), Vector3(10, 0, -2.1)]:
		_tree(point)
	if not _paint_obstacle(&"healing_statue", Biomes.HEAL_STATUE, 3.24):
		block(Biomes.HEAL_STATUE + Vector3.UP * 1.45, Vector3(0.42, 0.95, 0.42), Color("#96b7a6"), false)
		block(Biomes.HEAL_STATUE + Vector3.UP * 2.02, Vector3(0.39, 0.32, 0.39), Color("#b8d0b4"), false)
	_recovery_boundary(Biomes.HEAL_STATUE, Biomes.HEAL_STATUE_RADIUS)


func _wastes() -> void:
	var ember: PlaneMesh
	if chronicle:
		var material := ShaderMaterial.new()
		material.shader = CHRONICLE_EMBER
		ember = PlaneMesh.new()
		ember.size = Vector2(Biomes.LAVA_WIDTH, Biomes.LAVA_STEP)
		ember.material = material
	for i in range(Biomes.LAVA_COUNT):
		var at := Vector3(Biomes.lava_x(i), 0.012, Biomes.lava_z(i))
		if ember != null:
			_add_ground(self, at, ember)
			continue
		var lava := block(at, Vector3(Biomes.LAVA_WIDTH, 0.022, Biomes.LAVA_STEP), Color("#ed622f"), false)
		(lava.material_override as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		if not _paint_surface(lava, &"lava"):
			block(at + Vector3(0.24, 0.015, 0), Vector3(0.15, 0.018, 1.15), Color("#ffbe65"), false)
	_puddle(Biomes.OASIS, Biomes.OASIS_RADIUS, Color("#428982"), null, &"pond")
	_paint_obstacle(&"oasis", Biomes.OASIS + Vector3.BACK * 1.2, 0.62)
	_recovery_boundary(Biomes.OASIS, Biomes.OASIS_RADIUS)
	if chronicle:
		recovery_ring.set_meta(&"world_boundary", true)
		_add_terrain_cue(recovery_ring, Biomes.OASIS_RADIUS, CUE_OASIS, 0.0)
	for z in [-9, -5, 0, 7]:
		var at := Vector3(-11.5, 0, z)
		var painted := _paint_obstacle(&"waste_arch", at + Vector3.RIGHT * 0.5, 1.85)
		for rib in range(3):
			var base := at + Vector3(rib * 0.52, 0.6, 0)
			var support := block(base, Vector3(0.24, 1.18, 0.38), Color("#d8bc8e"), true)
			support.visible = not painted
			if not painted:
				block(base + Vector3(0.21, 0.55, 0), Vector3(0.45, 0.24, 0.35), Color("#d8bc8e"), false)
	for pt in [Vector3(11, 0, -8), Vector3(-8, 0, -5), Vector3(9, 0, 7)]:
		_ridge(pt)


func _recovery_boundary(at: Vector3, radius: float) -> void:
	recovery_ring = GroundRing.new()
	recovery_ring.configure(radius, Color("#a9e3ac"))
	recovery_ring.layers = 0
	recovery_ring.position = at + Vector3.UP * 0.045
	add_child(recovery_ring)


func _ridge(at: Vector3) -> void:
	var solid := block(at + Vector3.UP * 0.4, RIDGE_SOLID, _stone, true)
	if _paint_obstacle(&"ridge", at, 1.8):
		solid.hide()
		return
	for layer in range(1, 3):
		var diameter := 2.6 - layer * 0.65
		block(at + Vector3.UP * (0.4 + layer * 0.66), Vector3(diameter, 0.8, diameter * 0.71), _stone.darkened(layer * 0.11), false)


func _frost() -> void:
	for at: Vector3 in Biomes.THIN_ICE:
		ice.append(_puddle(at, Biomes.THIN_RADIUS, Color("#83c5d9")))
	for at in [Vector3(-7.7, 0, -8), Vector3(7.2, 0, -7.0), Vector3(-8.3, 0, 8.1), Vector3(12.2, 0, 5.6)]:
		_snow_tree(at)
	wall(Vector3(-7.2, 0, -5.0), 5.8, 0.8)
	wall(Vector3(7.2, 0, -6.8), 7.5, 0.8)
	for at in [Vector3(-4.6, 0, -5), Vector3(3.8, 0, -6.8)]:
		var beam := block(at + Vector3.UP * 0.50, Vector3(0.64, 1.0, 3.3), Color("#66574e"), true)
		if _paint_obstacle(&"longhouse", at, 1.88):
			beam.hide()
		else:
			block(at + Vector3.UP * 1.10, Vector3(0.7, 0.22, 3.4), Color("#c0deed"), false)


func _snow_tree(at: Vector3) -> void:
	var solid := block(at + Vector3.UP * 0.66, SNOW_TREE_SOLID, Color("#454650"), true)
	if _paint_obstacle(&"snow_tree", at, 2.75):
		solid.hide()
		return
	for tier in range(3):
		var w := 1.55 - tier * 0.37
		var top: Vector3 = at + Vector3.UP * (1.15 + tier * 0.48)
		block(top, Vector3(w, 0.53, w), Color("#496b72"), false)
		block(top + Vector3.UP * 0.29, Vector3(w * 1.07, 0.13, w * 1.07), Color("#b2d2da"), false)


func _king() -> void:
	wall(Vector3(-6.2, 0, -5), 6.3, 0.92)
	wall(Vector3(6.1, 0, -5), 6.0, 0.92)
	wall(Vector3(-8, 0, 5), 5.0, 0.86)
	wall(Vector3(5, 0, 5.4), 4.6, 0.86)
	var at := Biomes.THRONE_LOOT
	var dais := block(at + Vector3(0, 0.20, -0.75), Vector3(3.6, 0.4, 2.9), _dark_stone, false)
	var throne := block(at + Vector3(0, 0.70, -1.75), Vector3(1.8, 1.4, 0.72), _stone, true)
	if _paint_obstacle(&"throne", at + Vector3.FORWARD * 1.75, 2.1):
		dais.hide()
		throne.hide()
	for x in [-3.2, 3.2]:
		for z in [-9.0, -3.0, 3.0, 10.0]:
			var column := block(Vector3(x, 0.78, z), Vector3(0.78, 1.56, 0.72), _stone, true)
			if _paint_obstacle(&"column", Vector3(x, 0, z), 1.72):
				column.hide()
			else:
				block(Vector3(x, 1.63, z), Vector3(1.04, 0.21, 0.96), _stone.lightened(0.13), false)
	var river := block(Vector3(Biomes.CHANNEL_X, 0.012, 0), Vector3(Biomes.CHANNEL_WIDTH, 0.022, Biomes.RIVER_DEPTH), Color("#3a5e79"), false)
	_paint_surface(river, &"river", Vector3(1.0, 8.0, 1.0))
	flooded_bank = block(Vector3(Biomes.CHANNEL_X - 0.6, 0.028, 0), Vector3(Biomes.TIDE_WIDTH, 0.025, Biomes.RIVER_DEPTH), Color("#4c8097"), false)
	_paint_surface(flooded_bank, &"flood", Vector3(1.0, 7.0, 1.0))
	flooded_bank.hide()


func break_ice(index: int) -> void:
	_paint_surface(ice[index], &"river")
	(ice[index].material_override as StandardMaterial3D).albedo_color = BROKEN_ICE_TINT


func set_tide(active: bool) -> void:
	if _frontier_tide == active:
		return
	_frontier_tide = active
	if flooded_bank != null:
		flooded_bank.visible = active
	for site: FrontierSite in _frontier_sites.values():
		if site.bank != null:
			site.bank.visible = active


static func water_at(at: Vector3) -> int:
	for i in range(PUDDLES.size()):
		if (at - PUDDLES[i]).slide(Vector3.UP).length_squared() <= PUDDLE_RADIUS * PUDDLE_RADIUS:
			return i
	return -1


func _puddle(at: Vector3, radius := PUDDLE_RADIUS, tint := Color("#405e68"), parent: Node3D = null, variant: StringName = &"") -> MeshInstance3D:
	var view := MeshInstance3D.new()
	var sculpted := chronicle and (biome != Biomes.WASTES or variant == &"pond")
	var annotated := sculpted and biome != Biomes.KING
	var outline := Vector3.ZERO
	if sculpted:
		outline = Shoreline.shape(_seed, at)
		view.mesh = Shoreline.surface(outline, annotated)
		view.scale = Vector3(radius, 1, radius)
	elif parent == null:
		view.mesh = _puddle_mesh(radius)
	else:
		if _frontier_site_mesh == null:
			_frontier_site_mesh = _puddle_mesh(1.0)
		view.mesh = _frontier_site_mesh
		view.scale = Vector3(radius, 1, radius)
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = 0.58
	material.vertex_color_use_as_albedo = sculpted
	if annotated:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.render_priority = -7
	view.material_override = material
	view.position = at + Vector3.UP * 0.011
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(self if parent == null else parent).add_child(view)
	if annotated:
		var kind := CUE_WATER
		if biome == Biomes.FROST:
			kind = CUE_BROKEN if variant == &"river" else CUE_ICE
		elif biome == Biomes.WASTES:
			kind = CUE_OASIS
		_add_terrain_cue(view, 1.0, kind, outline.x, kind != CUE_OASIS)
	if biome == Biomes.WOODS and preview_floor != null:
		var basin := ShaderMaterial.new()
		basin.shader = WOODLAND_PUDDLE
		basin.render_priority = -7
		basin.set_shader_parameter(&"mesh_radius", radius if parent == null and not sculpted else 1.0)
		basin.set_shader_parameter(&"natural_shore", sculpted)
		basin.set_shader_parameter(&"outline", outline)
		view.material_override = basin
		view.set_meta(&"painted_surface", &"pond")
		return view
	if variant == &"":
		variant = [&"pond", &"lava", &"ice", &"river"][Biomes.ORDER.find(biome)]
	_paint_surface(view, variant)
	return view


func _add_terrain_cue(parent: Node3D, radius: float, kind: int, phase: float, boundary := true) -> void:
	if _terrain_cue_plane == null:
		_terrain_cue_plane = PlaneMesh.new()
		_terrain_cue_plane.size = Vector2.ONE * 2.10
	var cue := MeshInstance3D.new()
	cue.name = &"TerrainCue"
	cue.mesh = _terrain_cue_plane
	cue.scale = Vector3(radius, 1.0, radius)
	cue.position.y = 0.021
	cue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = TERRAIN_CUE
	material.render_priority = -6
	material.set_shader_parameter(&"kind", kind)
	material.set_shader_parameter(&"phase", phase)
	material.set_shader_parameter(&"boundary", boundary)
	cue.material_override = material
	parent.add_child(cue)


func _puddle_mesh(radius: float) -> CylinderMesh:
	var surface := CylinderMesh.new()
	surface.top_radius = radius
	surface.bottom_radius = radius
	surface.height = 0.02
	surface.radial_segments = 18
	return surface


func _tree(at: Vector3) -> void:
	var solid := block(at + Vector3.UP * 0.60, TREE_SOLID, Color("#39352c"), true)
	# Use the root location for visual variation without advancing the frontier generator.
	var pattern := hash(Vector2i(roundi(at.x * 10.0), roundi(at.z * 10.0)))
	var height := 4.45 + 0.27 * float(posmod(pattern, 4))
	if _paint_obstacle(&"tree", at, height, null, height * 0.79, posmod(pattern, 7) < 3):
		solid.hide()
		return
	block(at + Vector3.UP * 1.38, Vector3(1.50, 0.56, 1.04), Color("#34483d"), false)
	block(at + Vector3.UP * 1.86, Vector3(1.08, 0.52, 0.82), Color("#3d5444"), false)
	block(at + Vector3.UP * 2.28, Vector3(0.57, 0.42, 0.49), Color("#4b5c46"), false)


func wall(at: Vector3, length: float, width: float, woodland_prop := &"wall") -> void:
	var solid := block(at + Vector3.UP * 0.58, Vector3(length, 1.16, width), _dark_stone, true)
	if biome == Biomes.WOODS or chronicle:
		var is_arch := woodland_prop == &"monastery"
		var height := 3.56 if is_arch else (1.10 if length < 2.0 else 1.52)
		var visual_width := length * 1.12 if is_arch else length
		if _paint_obstacle(woodland_prop, at, height, null, visual_width, not is_arch and at.z > 0.0):
			solid.hide()
			return
	if _paint_surface(solid, &"masonry", Vector3(length / 1.35, 1.0, 1.0)):
		return
	var stones := maxi(2, roundi(length / 0.56))
	for row in range(3):
		for column in range(stones):
			var pitch := length / stones
			var x := -length / 2.0 + pitch * (column + 0.5)
			var y := 0.18 + row * 0.4
			var tint := _stone.lightened(0.04 * ((row + column * 3) % 4))
			block(at + Vector3(x, y, 0), Vector3(pitch - 0.038, 0.35, width + 0.04), tint, false)


func altar(at: Vector3) -> void:
	var solid := block(at + Vector3.UP * 0.46, ALTAR_SOLID, _stone, true)
	var woodland := biome == Biomes.WOODS
	if _paint_obstacle(&"altar", at, 1.28 if woodland else 1.18, null, 1.55 if woodland else 0.0):
		solid.hide()
		return
	block(at + Vector3.UP * 0.12, Vector3(1.55, 0.24, 1.46), _dark_stone, false)
	block(at + Vector3.UP * 0.94, Vector3(1.32, 0.21, 1.16), _stone.lightened(0.21), false)
	block(at + Vector3.UP * 1.06, Vector3(0.28, 0.035, 0.28), Color("#e0b877"), false)


func _paint_obstacle(id: StringName, at: Vector3, height: float, owner_node: Node3D = null, fit_width := 0.0, mirror := false) -> bool:
	if preview_floor == null:
		return false
	var art := ArtStyle.scenery(id)
	if art == null:
		art = Painted.prop(id)
	if art == null:
		return false
	var view := Sprite3D.new()
	view.texture = art
	view.pixel_size = height / art.get_height()
	view.position = at + Vector3.UP * 0.04
	view.offset.y = art.get_height() * 0.5 - 4.0
	view.billboard = StandardMaterial3D.BILLBOARD_ENABLED
	view.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	view.texture_filter = StandardMaterial3D.TEXTURE_FILTER_LINEAR
	if chronicle or (biome == Biomes.WOODS and id in [&"tree", &"monastery", &"wall", &"altar", &"healing_statue"]):
		view.material_override = _woodland_prop_material(id, art)
	view.flip_h = mirror
	if fit_width > 0.0:
		view.scale.x = fit_width / (art.get_width() * view.pixel_size)
	var parent := owner_node if owner_node != null else (self if _building == null else _building)
	view.set_meta(&"painted_prop", id)
	parent.add_child(view)
	if biome == Biomes.WOODS:
		var shadow := WoodlandShadow.new()
		var direction := -Basis.from_euler(WoodlandShadow.SUN_ROTATION * PI / 180.0).z
		var footprint := fit_width * 0.83 if fit_width > 0.0 else height * 0.67
		if id == &"tree":
			footprint = height * 0.34
		shadow.place(at, direction, footprint, maxf(0.92, height * 0.68), 0.72)
		parent.add_child(shadow)
	return true


func _woodland_prop_material(id: StringName, art: Texture2D) -> ShaderMaterial:
	if not _woodland_prop_materials.has(id):
		var material := ShaderMaterial.new()
		material.shader = WOODLAND_PROP
		material.set_shader_parameter(&"ink", art)
		material.set_shader_parameter(&"tree_shape", id == &"tree")
		material.set_shader_parameter(&"etched", chronicle)
		if chronicle and biome == Biomes.FROST:
			material.set_shader_parameter(&"stone_tint", Vector3(0.91, 0.99, 1.18))
		elif chronicle and biome == Biomes.KING:
			material.set_shader_parameter(&"stone_tint", Vector3(1.00, 0.96, 1.10))
		_woodland_prop_materials[id] = material
	return _woodland_prop_materials[id]


func _paint_surface(view: MeshInstance3D, id: StringName, repeat := Vector3.ONE) -> bool:
	if preview_floor == null or view == null:
		return false
	var art := Painted.surface(id)
	if art == null:
		return false
	var material := (view.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
	material.albedo_texture = art
	material.albedo_color = Color.WHITE
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	material.uv1_scale = repeat
	view.material_override = material
	view.set_meta(&"painted_surface", id)
	if id == &"river" and biome == Biomes.FROST and chronicle:
		var cue := view.get_node_or_null("TerrainCue") as MeshInstance3D
		if cue != null:
			(cue.material_override as ShaderMaterial).set_shader_parameter(&"kind", CUE_BROKEN)
	return true


func block(at: Vector3, size: Vector3, tint: Color, solid: bool) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	# Only repeating frontier obstacles share resources. Sites and authored landmarks can change appearance.
	var frontier := _building != null
	var mesh := _frontier_box_meshes.get(size) as BoxMesh if frontier else null
	if mesh == null:
		mesh = BoxMesh.new()
		mesh.size = size
		if frontier:
			_frontier_box_meshes[size] = mesh
	var material := _frontier_box_materials.get(tint) as StandardMaterial3D if frontier else null
	if material == null:
		material = StandardMaterial3D.new()
		material.albedo_color = tint
		if frontier:
			_frontier_box_materials[tint] = material
	view.material_override = material
	view.mesh = mesh
	view.position = at
	var parent := self if _building == null else _building
	parent.add_child(view)
	if solid:
		view.set_meta("solid_size", size)
		crowd_walls.add_box(at, size)
		var body := StaticBody3D.new()
		var collider := CollisionShape3D.new()
		var bounds := _frontier_box_shapes.get(size) as BoxShape3D if frontier else null
		if bounds == null:
			bounds = BoxShape3D.new()
			bounds.size = size
			if frontier:
				_frontier_box_shapes[size] = bounds
		collider.shape = bounds
		body.add_child(collider)
		view.add_child(body)
	return view


func _ground_texture(authored := true) -> Texture2D:
	var tiles := 64 if authored else 32
	var image := Image.create_empty(tiles * 16, tiles * 16, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 713
	var grass := Color(Biomes.DATA[biome]["ground"])
	var road := Color(Biomes.DATA[biome]["path"])
	for tile_y in range(tiles):
		for tile_x in range(tiles):
			var middle := 32.0 + sin(tile_y * 0.27) * 1.8
			var on_road := absf(tile_x - middle) < rng.randf_range(1.4, 2.9)
			if biome == Biomes.KING:
				on_road = absf(tile_x - 32.0) < 8.0 and absf(tile_y - 33.0) < 12.0
			elif biome == Biomes.WASTES:
				on_road = sin(tile_x * 0.26 + tile_y * 0.31) > 0.52
			var tint := road if authored and on_road else grass
			var x := tile_x * 16
			var y := tile_y * 16
			image.fill_rect(Rect2i(x, y, 16, 16), tint.darkened(rng.randf() * 0.09))
			for _i in range(8):
				var dx := rng.randi_range(0, 13)
				var dy := rng.randi_range(0, 14)
				var fleck := tint.lightened(rng.randf_range(0.025, 0.095))
				image.fill_rect(Rect2i(x + dx, y + dy, rng.randi_range(1, 3), 1), fleck)
	return ImageTexture.create_from_image(image)
