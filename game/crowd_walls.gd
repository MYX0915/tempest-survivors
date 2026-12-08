extends RefCounted

const CELL := 2.0
const CLEARANCE := 0.25
var _cells: Dictionary = {}
var _ray_cells: Dictionary = {}


func add_box(at: Vector3, size: Vector3) -> void:
	_index_box(at, size, true)


func remove_box(at: Vector3, size: Vector3) -> void:
	_index_box(at, size, false)


func _index_box(at: Vector3, size: Vector3, add: bool) -> void:
	var box := AABB(at - size * 0.5, size)
	var extent := Vector2(size.x, size.z)
	var rectangle := Rect2(Vector2(at.x, at.z) - extent * 0.5, extent).grow(CLEARANCE)
	var lo := _key(rectangle.position)
	var hi := _key(rectangle.end)
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var key := Vector2i(x, z)
			_update_cell(_cells, key, rectangle, add)
			_update_cell(_ray_cells, key, box, add)


func _update_cell(cells: Dictionary, key: Vector2i, value: Variant, add: bool) -> void:
	if add:
		if not cells.has(key):
			cells[key] = []
		cells[key].append(value)
	elif cells.has(key):
		cells[key].erase(value)
		if cells[key].is_empty():
			cells.erase(key)


func contains(point: Vector3) -> bool:
	var at := Vector2(point.x, point.z)
	var cell: Variant = _cells.get(_key(at))
	if cell != null:
		for rectangle: Rect2 in cell:
			if rectangle.has_point(at):
				return true
	return false


func clear_path(from: Vector3, to: Vector3) -> bool:
	# Steering probes are shorter than 0.9m; check the whole segment.
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	var lo := _key(a.min(b))
	var hi := _key(a.max(b))
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var cell: Variant = _cells.get(Vector2i(x, z))
			if cell == null:
				continue
			for rectangle: Rect2 in cell:
				if _touches(rectangle, a, b):
					return false
	return true


func empty_body_cells(from: Vector3, to: Vector3, radius: float) -> bool:
	# Each indexed rectangle already includes CLEARANCE. Any candidate cell
	# conservatively sends the movement back to the physics solver.
	var extra := maxf(0.0, radius - CLEARANCE)
	var lo := Vector2i(floori((minf(from.x, to.x) - extra) / CELL), floori((minf(from.z, to.z) - extra) / CELL))
	var hi := Vector2i(floori((maxf(from.x, to.x) + extra) / CELL), floori((maxf(from.z, to.z) + extra) / CELL))
	if lo == hi:
		return not _cells.has(lo)
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			if _cells.has(Vector2i(x, z)):
				return false
	return true


func slide(from: Vector3, motion: Vector3) -> Vector3:
	var to := from + motion
	# Crowd pursuit steps are shorter than the narrowest collider.
	if not contains(to):
		return to
	var along_x := from + Vector3(motion.x, 0.0, 0.0)
	var along_z := from + Vector3(0.0, 0.0, motion.z)
	if not contains(along_x):
		return along_x
	return along_z if not contains(along_z) else from


func blocks_ray(from: Vector3, to: Vector3) -> bool:
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	var lo := _key(a.min(b))
	var hi := _key(a.max(b))
	# Long segments can cross the same collider in several cells. The first hit is sufficient.
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var cell: Variant = _ray_cells.get(Vector2i(x, z))
			if cell == null:
				continue
			for box: AABB in cell:
				# Match the default ray query: a ray originating inside this body does not hit it.
				if not box.has_point(from) and box.intersects_segment(from, to) != null:
					return true
	return false


func first_ray_hit(from: Vector3, to: Vector3) -> Vector3:
	var lo := Vector2i(floori(minf(from.x, to.x) / CELL), floori(minf(from.z, to.z) / CELL))
	var hi := Vector2i(floori(maxf(from.x, to.x) / CELL), floori(maxf(from.z, to.z) / CELL))
	var nearest := Vector3.INF
	var closest := INF
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var cell: Variant = _ray_cells.get(Vector2i(x, z))
			if cell == null:
				continue
			for box: AABB in cell:
				if box.has_point(from):
					continue
				var hit: Variant = box.intersects_segment(from, to)
				if hit == null:
					continue
				var distance := from.distance_squared_to(hit)
				if distance < closest:
					closest = distance
					nearest = hit
	return nearest


func gather_local_ray_boxes(from: Vector3, reach: float, boxes: Array[AABB]) -> void:
	boxes.clear()
	var at := Vector2(from.x, from.z)
	var lo := _key(at - Vector2.ONE * reach)
	var hi := _key(at + Vector2.ONE * reach)
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var cell: Variant = _ray_cells.get(Vector2i(x, z))
			if cell == null:
				continue
			for box: AABB in cell:
				if not box.has_point(from) and box.end.y >= from.y - reach and box.position.y <= from.y + reach and box not in boxes:
					boxes.append(box)


func _touches(rectangle: Rect2, from: Vector2, to: Vector2) -> bool:
	var enter := 0.0
	var leave := 1.0
	var axis := to - from
	for i in range(2):
		if absf(axis[i]) < 0.00001:
			if from[i] < rectangle.position[i] or from[i] > rectangle.end[i]:
				return false
			continue
		var first := (rectangle.position[i] - from[i]) / axis[i]
		var last := (rectangle.end[i] - from[i]) / axis[i]
		enter = maxf(enter, minf(first, last))
		leave = minf(leave, maxf(first, last))
		if enter > leave:
			return false
	return true


func _key(at: Vector2) -> Vector2i:
	return Vector2i(floori(at.x / CELL), floori(at.y / CELL))
