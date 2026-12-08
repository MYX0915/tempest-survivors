extends MeshInstance3D

const Painted = preload("res://game/painted_world.gd")
const PIXEL_RING := preload("res://assets/hud/danger-ring.png")

var _material: StandardMaterial3D


func _ready() -> void:
	if _material != null and Painted.active_at(self):
		_material.albedo_texture = Painted.RING
		_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR


func configure(radius: float, tint: Color) -> void:
	mesh = make_mesh(radius)
	_material = make_material(tint)
	material_override = _material
	position.y = 0.034
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func make_mesh(radius: float) -> PlaneMesh:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * radius * 2.0
	return plane


static func make_material(tint: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_texture = PIXEL_RING
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	material.no_depth_test = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.render_priority = 10
	material.albedo_color = tint
	return material


func set_tint(tint: Color) -> void:
	_material.albedo_color = tint
