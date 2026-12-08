extends Camera3D

const PLAY_SIZE := 17.5
const INTRO_ZOOM := 1.20

var _smoothed := Vector3.ZERO
var _initialized := false
var _play_origin := Vector3.ZERO
var _matches_play_view := true
var ui_projection_scale := 1.0:
	set(value):
		ui_projection_scale = value
		set_meta(&"ui_projection_scale", value)


func configure_view(view_offset: Vector3) -> void:
	projection = PROJECTION_ORTHOGONAL
	keep_aspect = KEEP_HEIGHT
	global_basis = Basis.looking_at(-view_offset, Vector3.UP)


static func intro_strength(remaining: float) -> float:
	return smoothstep(0.0, 0.30, remaining) * smoothstep(0.0, 0.18, 1.0 - remaining)


func follow(target: Vector3, weight: float, cinematic := 0.0, shake_pixels := 0.0) -> void:
	_smoothed = _smoothed.lerp(target, weight) if _initialized else target
	_initialized = true
	var view_space := global_basis.transposed() * _smoothed
	var height := maxf(1.0, get_viewport().get_visible_rect().size.y)
	var next_size := PLAY_SIZE * lerpf(1.0, INTRO_ZOOM, cinematic)
	if size != next_size:
		size = next_size
	var step := size / height
	_matches_play_view = ui_projection_scale == 1.0 and size == PLAY_SIZE and shake_pixels == 0.0
	if not _matches_play_view:
		# Zoom and shake are presentation effects, not changes to spell reach.
		_play_origin = _snapped_view(view_space, PLAY_SIZE / (height * ui_projection_scale), 0.0)
	if ui_projection_scale == 1.0:
		global_position = global_basis * _snapped_view(view_space, step, shake_pixels)
	else:
		# Smooth painted movement without changing the snapped combat projection.
		view_space.x += shake_pixels * step / ui_projection_scale
		global_position = global_basis * view_space


func _snapped_view(at: Vector3, step: float, shake_pixels: float) -> Vector3:
	return Vector3(snappedf(at.x, step) + shake_pixels * step, snappedf(at.y, step), at.z)


func is_in_combat_view(point: Vector3) -> bool:
	if _matches_play_view:
		return is_position_in_frustum(point)
	var view := global_basis.transposed() * point - _play_origin
	var half_height := PLAY_SIZE * 0.5
	var viewport_size := get_viewport().get_visible_rect().size
	var half_width := half_height * viewport_size.x / maxf(1.0, viewport_size.y)
	return absf(view.x) <= half_width and absf(view.y) <= half_height and -view.z >= near and -view.z <= far


func world_units_per_pixel() -> float:
	return size / maxf(1.0, get_viewport().get_visible_rect().size.y)


func world_units_per_ui_pixel() -> float:
	return world_units_per_pixel() / ui_projection_scale


static func project_ui(camera: Camera3D, at: Vector3) -> Vector2:
	# HUD stays at logical 480×270 even when the battle buffer is supersampled.
	return camera.unproject_position(at) * float(camera.get_meta(&"ui_projection_scale", 1.0))
