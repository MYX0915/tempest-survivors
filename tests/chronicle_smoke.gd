extends SceneTree

const Arena = preload("res://game/arena.gd")
const Lobby = preload("res://game/expedition_menu.tscn")
const Biomes = preload("res://game/biomes.gd")
const Camera = preload("res://game/camera_snap.gd")
const Chronicle = preload("res://game/chronicle/palette.gd")
const Profile = preload("res://game/profile.gd")
const Ring = preload("res://game/hazards/danger_ring.gd")
const Shoreline = preload("res://game/chronicle/shoreline.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _landing_route()
	_test_shoreline()
	for id in Biomes.ORDER:
		_test_map(id)
	if failures == 0:
		print("PASS: default route, unchanged profile, all four engraving materials, seamless frontier, and true-sized HUD warnings.")
	quit(int(failures > 0))


func _landing_route() -> void:
	var path := "user://chronicle-route-smoke.cfg"
	var profile := Profile.new()
	profile.load_from(path)
	_check(profile.credit_stardust(28) == OK, "fixture saves a known wallet")
	var lobby := Lobby.instantiate()
	lobby.profile_path = path
	root.add_child(lobby)
	current_scene = lobby
	_check(lobby._chronicle and lobby._buttons.size() == 4, "normal lobby uses four chronicle cards")
	_check(lobby._buttons[0].get_child_count() > 0, "the illustrated emblem is attached")
	lobby._buttons[0].pressed.emit()
	await scene_changed
	var arena: Arena = current_scene
	arena.set_physics_process(false)
	_check(arena.chronicle_requested and arena._hud.chronicle and arena._art_preview != null, "default game route enters the chronicle")
	_check(arena.profile_path == path and arena._profile.stardust == 28, "view selection retains the existing save and wallet")
	arena.free()
	current_scene = null


func _test_map(id: StringName) -> void:
	var arena := Arena.new()
	arena.biome = id
	arena.run_seed_override = 67449
	arena.profile_path = "user://chronicle-terrain-smoke.cfg"
	arena.chronicle_requested = true
	root.add_child(arena)
	arena.set_physics_process(false)
	var field := arena._world._ground_mesh.material as ShaderMaterial
	_check(field.shader == Chronicle.FIELD and field.get_shader_parameter(&"region") == Biomes.ORDER.find(id), "ground shows the biome motif")
	_check(arena._world._frontier_mesh == arena._world._ground_mesh, "streamed ground shares seamless world-coordinate artwork")
	if id == Biomes.FROST:
		var sheet: MeshInstance3D = arena._world.ice[0]
		var shape: Mesh = sheet.mesh
		_check(shape is ArrayMesh and is_equal_approx(sheet.scale.x, Biomes.THIN_RADIUS), "thin ice gets an irregular skirt at the old gameplay radius")
		var cue := sheet.get_node_or_null("TerrainCue") as MeshInstance3D
		_check(cue != null and is_equal_approx(cue.global_basis.x.length(), Biomes.THIN_RADIUS)
			and cue.material_override.get_shader_parameter(&"kind") == arena._world.CUE_ICE,
			"ice cue uses the existing effective radius")
		_check(arena._terrain.break_ice_at(Biomes.THIN_ICE[0]) and sheet.mesh == shape
			and sheet.material_override.albedo_color == arena._world.BROKEN_ICE_TINT, "broken ice changes material without rerolling its outline")
		_check(cue != null and cue.material_override.get_shader_parameter(&"kind") == arena._world.CUE_BROKEN,
			"cracked ice is replaced by water ripples on break")
	if id == Biomes.WASTES:
		var recovery: MeshInstance3D = arena._world.recovery_ring
		var cue := recovery.get_node_or_null("TerrainCue") as MeshInstance3D
		_check(recovery.has_meta(&"world_boundary") and cue != null
			and is_equal_approx(cue.global_basis.x.length(), Biomes.OASIS_RADIUS), "oasis range is drawn once at its real radius")
	var ring := Ring.new()
	ring.configure(2.57, Color.ORANGE)
	arena.add_child(ring)
	arena._hud.project_ground_warnings(arena._camera, [ring], [], [])
	var projected := arena._hud._ground_rings.get_child(0) as Sprite2D
	var center := Camera.project_ui(arena._camera, ring.global_position)
	var edge := Camera.project_ui(arena._camera, ring.global_position + Vector3.RIGHT * 2.57)
	_check(is_equal_approx(projected.scale.x * projected.texture.get_width(), absf(edge.x - center.x) * 2.0),
		"chronicle warning texture does not change the gameplay radius")
	arena.free()


func _test_shoreline() -> void:
	var at := Vector3(2.1, 0.0, 5.7)
	var first := Shoreline.shape(67449, at)
	_check(first == Shoreline.shape(67449, at) and first != Shoreline.shape(67449, at + Vector3.RIGHT),
		"shoreline variation is stable for a location and distinct across pools")
	var points: PackedVector3Array = Shoreline.surface(first).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var edge_min := INF
	var edge_max := 0.0
	for i in range(Shoreline.SIDES):
		var reach := points[1 + 2 * Shoreline.SIDES + i].slide(Vector3.UP).length()
		edge_min = minf(edge_min, reach)
		edge_max = maxf(edge_max, reach)
	_check(edge_min >= 1.0 and edge_max - edge_min > 0.12, "sculpted shoreline covers the known extent with distinct lobes")
	var feathered: Array = Shoreline.surface(first, true).surface_get_arrays(0)
	var colors: PackedColorArray = feathered[Mesh.ARRAY_COLOR]
	_check(feathered[Mesh.ARRAY_VERTEX] == points and colors[1 + Shoreline.SIDES].a == 1.0
		and colors[1 + 2 * Shoreline.SIDES].a == 0.0, "feather changes only rim opacity, not the shoreline shape")


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)
