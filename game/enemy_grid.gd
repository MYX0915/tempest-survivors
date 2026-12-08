extends RefCounted

const Actor = preload("res://game/actor.gd")
const BossActor = preload("res://game/boss_actor.gd")
const WrathElement = preload("res://game/wrath_element.gd")

class Branch:
	var lo: Vector3
	var hi: Vector3
	var earliest := 0
	var first: Branch
	var second: Branch
	var actors: Array[Actor] = []

class Nearest:
	var actor: Actor
	var squared: float
const CELL := 2.5
# Short collision probes use finer buckets; homing and area effects keep their own indexes.
const HIT_CELL := 0.75
const HIT_BOUND_MARGIN_SQUARED := 0.00001
const COVER_RAY_OFFSET := Vector3.UP * 0.58
const BUILDS_AT := 40
const MAX_REFITS := 7

var ready := false
var _cells: Dictionary = {}
var _cells_ready := false
var _hit_cells: Dictionary = {}
var _snapshot: Array[Actor] = []
var _tree: Branch
var _tree_ready := false
var _tree_order: Array[Actor] = []
var _refits := 0
var _best := Nearest.new()
var _local_cover := false
var _local_cover_pending := false
var _local_limit := 0.0
var _local_ray_start: Vector3
var _local_boxes: Array[AABB] = []


func rebuild(enemies: Array[Actor]) -> void:
	_cells.clear()
	_cells_ready = false
	_hit_cells.clear()
	_tree_ready = false
	ready = enemies.size() >= BUILDS_AT
	if not ready:
		_snapshot = []
		_tree = null
		_tree_order.clear()
		return
	var live: Array[Actor] = []
	for enemy in enemies:
		if enemy.hp <= 0 or enemy.is_queued_for_deletion():
			continue
		enemy.grid_position = enemy.position
		enemy.grid_order = live.size()
		live.append(enemy)
	_snapshot = live
	_refits += 1
	if live.is_empty():
		_tree = null
		_tree_order.clear()


func _prepare_tree() -> void:
	if _tree_ready:
		return
	_tree_ready = true
	if _tree != null and _refits <= MAX_REFITS and _snapshot == _tree_order:
		# The current snapshot matches the old membership and tie-break order.
		_refit(_tree)
	else:
		_tree = _split(_snapshot, 0)
		_tree_order = _snapshot
		_refits = 0


func nearest(at: Vector3, limit: float, arena: Node, for_aim: bool) -> Actor:
	if _snapshot.is_empty():
		return null
	var short_hits := limit <= 0.5 and not for_aim
	var use_hit_cells: bool = short_hits and (arena._crowd_static_rays or arena._crowd_ice_rays)
	_local_cover = false
	_local_cover_pending = use_hit_cells
	_local_limit = limit
	if not use_hit_cells:
		_prepare_tree()
	_best.actor = null
	_best.squared = limit * limit
	var bound := _bound(_tree, at) if _tree_ready else 0.0
	if _tree_ready and bound >= _best.squared:
		return null
	# Ice changes wall checks, not which actors can be inside a short hit radius.
	if use_hit_cells:
		_search_hit_cells(at, limit, arena)
	else:
		_search(_tree, at, bound, arena, for_aim)
	var result := _best.actor
	_best.actor = null
	return result


func _search_hit_cells(at: Vector3, reach: float, arena: Node) -> void:
	if _hit_cells.is_empty():
		for actor in _snapshot:
			var key := _hit_cell(actor.grid_position)
			if not _hit_cells.has(key):
				var bucket: Array[Actor] = []
				_hit_cells[key] = bucket
			_hit_cells[key].append(actor)
	var spread := Vector3(reach, 0.0, reach)
	var low := _hit_cell(at - spread)
	var high := _hit_cell(at + spread)
	var center := _hit_cell(at)
	var local: Variant = _hit_cells.get(center)
	if local != null:
		_scan_hit_cell(local, at, arena)
	for x in range(low.x, high.x + 1):
		var dx := 0.0 if x == center.x else _hit_axis_distance(at.x, x)
		var dx_squared := dx * dx
		if dx_squared > _best.squared + HIT_BOUND_MARGIN_SQUARED:
			continue
		for z in range(low.y, high.y + 1):
			if x == center.x and z == center.y:
				continue
			var dz := 0.0 if z == center.y else _hit_axis_distance(at.z, z)
			# Be conservative about vector rounding and keep ties eligible for the original order.
			if dx_squared + dz * dz > _best.squared + HIT_BOUND_MARGIN_SQUARED:
				continue
			var entry: Variant = _hit_cells.get(Vector2i(x, z))
			if entry != null:
				_scan_hit_cell(entry, at, arena)


func _hit_axis_distance(value: float, cell: int) -> float:
	var minimum := cell * HIT_CELL
	return maxf(0.0, maxf(minimum - value, value - (minimum + HIT_CELL)))


func _scan_hit_cell(actors: Array[Actor], at: Vector3, arena: Node) -> void:
	for actor in actors:
		var point := actor.grid_position
		var distance := at.distance_squared_to(point)
		if distance > _best.squared or (distance == _best.squared and (_best.actor == null or actor.grid_order >= _best.actor.grid_order)):
			continue
		if actor.hp <= 0 or (actor is BossActor and actor.invulnerable()) or (actor is WrathElement and not actor.vulnerable):
			continue
		if not _covered(arena, at, point):
			_best.squared = distance
			_best.actor = actor


func _hit_cell(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / HIT_CELL), floori(at.z / HIT_CELL))


func _split(actors: Array[Actor], depth: int) -> Branch:
	var branch := Branch.new()
	branch.earliest = actors[0].grid_order
	_fit_actor_bounds(branch, actors)
	var span := branch.hi - branch.lo
	var axis := span.max_axis_index()
	if actors.size() <= 8 or span[axis] <= 0.0001 or depth >= 15:
		branch.actors = actors
		return branch
	var midpoint := branch.lo[axis] + span[axis] * 0.5
	var a: Array[Actor] = []
	var b: Array[Actor] = []
	for actor in actors:
		if actor.grid_position[axis] < midpoint:
			a.append(actor)
		else:
			b.append(actor)
	if a.is_empty() or b.is_empty():
		branch.actors = actors
	else:
		branch.first = _split(a, depth + 1)
		branch.second = _split(b, depth + 1)
	return branch


func _refit(branch: Branch) -> void:
	if branch.first == null:
		_fit_actor_bounds(branch, branch.actors)
		return
	_refit(branch.first)
	_refit(branch.second)
	branch.lo = branch.first.lo.min(branch.second.lo)
	branch.hi = branch.first.hi.max(branch.second.hi)


func _fit_actor_bounds(branch: Branch, actors: Array[Actor]) -> void:
	branch.lo = actors[0].grid_position
	branch.hi = branch.lo
	for actor in actors:
		var at := actor.grid_position
		branch.lo = branch.lo.min(at)
		branch.hi = branch.hi.max(at)


func _search(node: Branch, at: Vector3, bound: float, arena: Node, for_aim: bool) -> void:
	if bound > _best.squared or (bound == _best.squared and (_best.actor == null or node.earliest >= _best.actor.grid_order)):
		return
	if node.first != null:
		var left := _bound(node.first, at)
		var right := _bound(node.second, at)
		if left < right or (left == right and node.first.earliest < node.second.earliest):
			if left <= _best.squared:
				_search(node.first, at, left, arena, for_aim)
			if right <= _best.squared:
				_search(node.second, at, right, arena, for_aim)
		else:
			if right <= _best.squared:
				_search(node.second, at, right, arena, for_aim)
			if left <= _best.squared:
				_search(node.first, at, left, arena, for_aim)
		return
	for actor in node.actors:
		var point := actor.grid_position
		var distance := at.distance_squared_to(point)
		var replaces := distance < _best.squared or (distance == _best.squared and _best.actor != null and actor.grid_order < _best.actor.grid_order)
		if not replaces or actor.hp <= 0 or (actor is BossActor and actor.invulnerable()) or (actor is WrathElement and not actor.vulnerable):
			continue
		if for_aim and actor.ai_mode == &"stone":
			continue
		if _covered(arena, at, point):
			continue
		if for_aim and arena._combos.occludes_aim(at, point, arena._time):
			continue
		_best.squared = distance
		_best.actor = actor


func _covered(arena: Node, at: Vector3, point: Vector3) -> bool:
	if _local_cover_pending:
		_local_cover_pending = false
		_local_ray_start = at + COVER_RAY_OFFSET
		_local_cover = arena._crowd_static_rays or arena._short_cover_clear_of_ice(_local_ray_start, _local_limit)
		if _local_cover:
			arena._world.crowd_walls.gather_local_ray_boxes(_local_ray_start, _local_limit, _local_boxes)
	if not _local_cover:
		return arena._wall_between(at, point)
	if _local_boxes.is_empty():
		return false
	var finish := point + COVER_RAY_OFFSET
	for box in _local_boxes:
		if box.intersects_segment(_local_ray_start, finish) != null:
			return true
	return false


func _bound(node: Branch, at: Vector3) -> float:
	return at.distance_squared_to(at.clamp(node.lo, node.hi))


func query(at: Vector3, radius: float) -> Array[Actor]:
	if not _cells_ready:
		for actor in _snapshot:
			var key := _cell(actor.grid_position)
			if not _cells.has(key):
				_cells[key] = []
			_cells[key].append(actor)
		_cells_ready = true
	var result: Array[Actor] = []
	var low := _cell(at - Vector3(radius, 0, radius))
	var high := _cell(at + Vector3(radius, 0, radius))
	for x in range(low.x, high.x + 1):
		for z in range(low.y, high.y + 1):
			var entry: Variant = _cells.get(Vector2i(x, z))
			if entry != null:
				result.append_array(entry)
	return result


func _cell(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / CELL), floori(at.z / CELL))
