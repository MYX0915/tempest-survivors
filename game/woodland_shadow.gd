extends MeshInstance3D

const SHADOW := preload("res://game/woodland_contact_shadow.gdshader")
# Under the woodland camera, a ground projection falls down-right at 45 degrees.
const SUN_ROTATION := Vector3(-62, -142, 0)

static var _shared: PlaneMesh


func _init() -> void:
	if _shared == null:
		var material := ShaderMaterial.new()
		material.shader = SHADOW
		material.render_priority = -5
		_shared = PlaneMesh.new()
		_shared.size = Vector2.ONE
		_shared.material = material
	name = &"WoodlandContactShadow"
	mesh = _shared
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func place(anchor: Vector3, light_direction: Vector3, width: float, length: float, weight := 1.0) -> void:
	var groundward := light_direction.slide(Vector3.UP).normalized()
	rotation.y = atan2(groundward.x, groundward.z)
	position = anchor + Vector3.UP * 0.028 + groundward * length * 0.20
	scale = Vector3(width, 1.0, length)
	set_instance_shader_parameter(&"weight", weight)
