extends RefCounted

# A circle stores its horizontal center in x/y, and its radius in z.
var circles: Array[Vector3] = []
var _rects: Array[Rect2] = []


func connect_at(at: Vector3, pools: Array[Vector3], rectangles: Array[Rect2]) -> void:
	circles.clear()
	_rects.clear()
	var pending_pools := pools.duplicate()
	var pending_rects := rectangles.duplicate()
	var point := Vector2(at.x, at.z)
	_connect_circle(Vector3(point.x, point.y, 0.0), pending_pools, pending_rects)
	var pool_index := 0
	var rect_index := 0
	while pool_index < circles.size() or rect_index < _rects.size():
		if pool_index < circles.size():
			_connect_circle(circles[pool_index], pending_pools, pending_rects)
			pool_index += 1
		else:
			_connect_rect(_rects[rect_index], pending_pools, pending_rects)
			rect_index += 1


func is_empty() -> bool:
	return circles.is_empty() and _rects.is_empty()


func contains(at: Vector3) -> bool:
	var point := Vector2(at.x, at.z)
	for pool in circles:
		if point.distance_squared_to(Vector2(pool.x, pool.y)) <= pool.z * pool.z:
			return true
	for rect in _rects:
		if _touches_rect(point, 0.0, rect):
			return true
	return false


func _connect_circle(circle: Vector3, pools: Array[Vector3], rects: Array[Rect2]) -> void:
	var center := Vector2(circle.x, circle.y)
	for i in range(pools.size() - 1, -1, -1):
		var pool := pools[i]
		var reach := circle.z + pool.z
		if center.distance_squared_to(Vector2(pool.x, pool.y)) <= reach * reach:
			circles.append(pool)
			pools.remove_at(i)
	for i in range(rects.size() - 1, -1, -1):
		if _touches_rect(center, circle.z, rects[i]):
			_rects.append(rects[i])
			rects.remove_at(i)


func _connect_rect(rect: Rect2, pools: Array[Vector3], rects: Array[Rect2]) -> void:
	for i in range(pools.size() - 1, -1, -1):
		var pool := pools[i]
		if _touches_rect(Vector2(pool.x, pool.y), pool.z, rect):
			circles.append(pool)
			pools.remove_at(i)
	for i in range(rects.size() - 1, -1, -1):
		if rect.intersects(rects[i], true):
			_rects.append(rects[i])
			rects.remove_at(i)


static func _touches_rect(center: Vector2, radius: float, rect: Rect2) -> bool:
	return center.distance_squared_to(center.clamp(rect.position, rect.end)) <= radius * radius
