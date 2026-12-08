extends RefCounted

const CELL := 4.0
var _cells: Dictionary[Vector2i, PackedVector4Array] = {}


func bank(at: Vector3, amount: int) -> void:
	var key := _key(at)
	var drops: PackedVector4Array = _cells.get(key, PackedVector4Array())
	drops.append(Vector4(at.x, at.y, at.z, amount))
	_cells[key] = drops


func is_empty() -> bool:
	return _cells.is_empty()


func has_nearby_cells(at: Vector3, reach: float) -> bool:
	var low := _key(at - Vector3.ONE * reach)
	var high := _key(at + Vector3.ONE * reach)
	for x in range(low.x, high.x + 1):
		for z in range(low.y, high.y + 1):
			if _cells.has(Vector2i(x, z)):
				return true
	return false


func take_near(at: Vector3, reach: float, can_restore := Callable()) -> Vector4:
	var low := _key(at - Vector3.ONE * reach)
	var high := _key(at + Vector3.ONE * reach)
	var best := reach * reach
	var found := -1
	var cell := Vector2i.ZERO
	for x in range(low.x, high.x + 1):
		for z in range(low.y, high.y + 1):
			var key := Vector2i(x, z)
			if not _cells.has(key):
				continue
			var drops := _cells[key]
			for i in range(drops.size()):
				var point := position(drops[i])
				var distance := at.distance_squared_to(point)
				if distance < best and (not can_restore.is_valid() or can_restore.call(point)):
					best = distance
					found = i
					cell = key
	if found < 0:
		return Vector4.ZERO
	var drops := _cells[cell]
	var drop := drops[found]
	drops.remove_at(found)
	if drops.is_empty():
		_cells.erase(cell)
	else:
		_cells[cell] = drops
	return drop


func magnetize(at: Vector3) -> Vector2i:
	# Only the experience cache is drained by the magnet flower.
	var result := Vector2i.ZERO
	for gems in _cells.values():
		for gem: Vector4 in gems:
			result.x += int(gem.w)
			if at.distance_squared_to(position(gem).slide(Vector3.UP)) >= 144.0:
				result.y += 1
	_cells.clear()
	return result


static func position(drop: Vector4) -> Vector3:
	return Vector3(drop.x, drop.y, drop.z)


func _key(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / CELL), floori(at.z / CELL))
