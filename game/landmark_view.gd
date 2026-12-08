extends RefCounted

const Painted = preload("res://game/painted_world.gd")
const Ring = preload("res://game/hazards/danger_ring.gd")
const ALTAR_ART := preload("res://assets/actors/wild-altar.svg")
const ALTAR_COLOR := Color("#aeaded")
static var _ring_mesh: PlaneMesh
static var _ring_materials: Dictionary = {}


static func create(parent: Node3D, at: Vector3, art: Texture2D, color: Color, painted := false) -> Node3D:
	var landmark := Node3D.new()
	landmark.position = at
	parent.add_child(landmark)
	var sprite := Sprite3D.new()
	sprite.texture = art
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.position.y = 0.86
	sprite.pixel_size = 0.053
	if painted:
		var id := &"ritual_altar" if art == ALTAR_ART else &"merchant"
		Painted.style_sprite(sprite, Painted.prop(id), 1.55 if id == &"ritual_altar" else 1.70)
		sprite.set_meta(&"painted_landmark", id)
	landmark.add_child(sprite)
	if _ring_mesh == null:
		_ring_mesh = Ring.make_mesh(1.4)
	var key := [color, painted]
	if not _ring_materials.has(key):
		var ink := Ring.make_material(color)
		if painted:
			ink.albedo_texture = Painted.RING
			ink.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		_ring_materials[key] = ink
	var ring := MeshInstance3D.new()
	ring.mesh = _ring_mesh
	ring.material_override = _ring_materials[key]
	ring.position.y = 0.034
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	landmark.add_child(ring)
	return landmark
