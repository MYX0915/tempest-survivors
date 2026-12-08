extends Sprite3D

signal expired(effect: Sprite3D)

const Painted = preload("res://game/painted_world.gd")
const PAINT_SHADER := preload("res://game/painted_fx.gdshader")
const SIZE_LIMIT := {
	&"arcane-orb": 0.45, &"fireball": 0.45, &"water-orb": 0.42,
	&"ice-lance": 0.38, &"void-orb": 0.55, &"ice-shatter": 0.66,
	&"hit-spark": 0.55, &"campfire": 0.82, &"weather-wind": 0.75,
}
const RISING := [&"flame-pillar", &"holy-pillar", &"campfire", &"lightning-strike", &"geyser", &"earth-spike"]
const VORTEX := [&"arcane-orb", &"void-orb", &"tornado", &"fire-tornado", &"smoke-bomb", &"poison-cloud", &"quake"]
var _paint_material: ShaderMaterial
var _paint_id: StringName
var _paint_active := false
var _paint_offset := Vector2.ZERO
var _segment_start := 0

var managed := false
var manual_lifetime := false

static var _frame_cache: Dictionary[Texture2D, Array] = {}

var _age := 0.0
var _frame_index := 0
var _frames: Array[AtlasTexture] = []
var _fps := 20.0
var _loop := false
var _frame_end := 0


static func metadata_for(asset: String) -> Dictionary:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/fx/%s.json" % asset))
	return data["meta"]["pixelfx"]


func configure(sheet: Texture2D, metadata: Dictionary, world_pixel: float, painted := false) -> void:
	_age = 0.0
	_segment_start = 0
	_frame_index = 0
	var size_data: Array = metadata["frameSize"]
	var pivot: Array = metadata["pivot"]
	var cell := Vector2(size_data[0], size_data[1])
	_fps = float(metadata["fps"])
	_loop = bool(metadata["loop"])
	_frames = frames_for(sheet, metadata)
	_frame_end = _frames.size()
	texture = _frames[0]
	offset = Vector2(cell.x * 0.5 - float(pivot[0]), float(pivot[1]) - cell.y * 0.5)
	texture_filter = StandardMaterial3D.TEXTURE_FILTER_NEAREST
	pixel_size = world_pixel
	material_override = null
	_paint_active = false
	if painted:
		_configure_paint(StringName(sheet.resource_path.get_file().get_basename()), cell, world_pixel)


func _configure_paint(id: StringName, cell: Vector2, world_pixel: float) -> void:
	var art := Painted.effect(id)
	if art == null:
		return
	_paint_active = true
	_paint_id = id
	texture = art
	texture_filter = StandardMaterial3D.TEXTURE_FILTER_LINEAR
	var visual_height := minf(clampf(cell.y * world_pixel * 0.66, 0.20, 2.8), float(SIZE_LIMIT.get(id, 2.8)))
	if id == &"lightning-strike":
		visual_height = 3.4
	pixel_size = visual_height / art.get_height()
	_paint_offset = Vector2.ZERO
	if id in RISING:
		_paint_offset.y = art.get_height() * 0.43
	offset = _paint_offset
	if _paint_material == null:
		_paint_material = ShaderMaterial.new()
		_paint_material.shader = PAINT_SHADER
	_paint_material.set_shader_parameter(&"ink", art)
	_paint_material.set_shader_parameter(&"flow", 1 if id in RISING else (2 if id in VORTEX else 0))
	material_override = _paint_material
	_refresh_paint()


func _refresh_paint() -> void:
	var step := _age * _fps - _segment_start
	var count := maxf(1.0, _frame_end - _segment_start)
	var phase := fposmod(step, count) / count if _loop else clampf(step / count, 0.0, 1.0)
	var strength := 1.0 if manual_lifetime or _loop else 1.0 - smoothstep(0.67, 1.0, phase)
	if _paint_id == &"lightning-strike":
		strength = 0.0 if _age < 0.76 else 1.0 - smoothstep(0.82, 1.12, _age)
	elif _paint_id == &"meteor":
		offset = _paint_offset + Vector2(-1.8, 3.4) * (1.0 - clampf(_age / 0.62, 0.0, 1.0)) / pixel_size
	_paint_material.render_priority = render_priority
	_paint_material.set_shader_parameter(&"phase", phase)
	_paint_material.set_shader_parameter(&"strength", strength)
	_paint_material.set_shader_parameter(&"face_view", billboard != BaseMaterial3D.BILLBOARD_DISABLED)



static func frames_for(sheet: Texture2D, metadata: Dictionary) -> Array[AtlasTexture]:
	if not _frame_cache.has(sheet):
		var size_data: Array = metadata["frameSize"]
		var cell := Vector2(size_data[0], size_data[1])
		_frame_cache[sheet] = _build_frames(sheet, cell, int(metadata["columns"]), int(metadata["frames"]))
	return _frame_cache[sheet]

static func _build_frames(sheet: Texture2D, cell: Vector2, columns: int, count: int) -> Array[AtlasTexture]:
	var frames: Array[AtlasTexture] = []
	for index in range(count):
		var frame := AtlasTexture.new()
		frame.atlas = sheet
		@warning_ignore("integer_division")
		frame.region = Rect2(Vector2(index % columns, index / columns) * cell, cell)
		frame.filter_clip = true
		frames.append(frame)
	return frames


func face_camera(camera: Camera3D, direction: Vector3) -> void:
	var axes := camera.global_basis
	var screen_direction: Vector2
	if camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
		# Orthographic projection preserves the projected direction at every position.
		screen_direction = Vector2(axes.x.dot(direction), -axes.y.dot(direction))
	else:
		screen_direction = camera.unproject_position(global_position + direction) - camera.unproject_position(global_position)
	global_basis = axes * Basis(Vector3.BACK, -screen_direction.angle())


func seek(seconds: float) -> void:
	_age = maxf(0.0, seconds)
	_refresh_frame()


func play_segment(first: int, count: int) -> void:
	var start := clampi(first, 0, _frames.size() - 1)
	_segment_start = start
	_frame_end = mini(start + maxi(1, count), _frames.size())
	_loop = false
	seek(float(start) / _fps)


func _process(delta: float) -> void:
	_age += delta
	_refresh_frame()


func _refresh_frame() -> void:
	if _paint_active:
		_refresh_paint()
	var frame := int(_age * _fps)
	if not _loop and frame >= _frame_end:
		if manual_lifetime:
			if _frame_index != _frame_end - 1:
				_frame_index = _frame_end - 1
				if not _paint_active:
					texture = _frames[_frame_index]
		elif managed:
			expired.emit(self)
		else:
			queue_free()
		return
	var next := frame % _frames.size()
	if next != _frame_index:
		_frame_index = next
		if not _paint_active:
			texture = _frames[next]
