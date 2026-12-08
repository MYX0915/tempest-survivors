extends Sprite2D

const SILHOUETTE := preload("res://game/player_silhouette.gdshader")
const OUTLINE := Color("#ffedb7")

var _shader := ShaderMaterial.new()
var _left := false


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_shader.shader = SILHOUETTE
	_shader.set_shader_parameter(&"outline", OUTLINE)
	material = _shader


func sync(source: Sprite3D, screen_anchor: Vector2, units_per_pixel: float) -> void:
	position = screen_anchor.round()
	if texture != source.texture:
		texture = source.texture
		_shader.set_shader_parameter(&"art_texture", texture)
	var pixels_per_texel := source.pixel_size / units_per_pixel
	if not is_equal_approx(scale.x, pixels_per_texel):
		scale = Vector2.ONE * pixels_per_texel
		_shader.set_shader_parameter(&"texels_per_pixel", 1.0 / pixels_per_texel)
	if _left != source.flip_h:
		_left = source.flip_h
		_shader.set_shader_parameter(&"face_left", _left)
	if modulate != source.modulate:
		modulate = source.modulate
