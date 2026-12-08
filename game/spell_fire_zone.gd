extends MeshInstance3D

const Painted = preload("res://game/painted_world.gd")
const RADIUS := 1.6
const CLOCK_EPSILON := 0.0001

var damage: int
var duration: float
var started_at: float
var _next_tick := 1.0


func configure(seconds: float, damage_per_tick: int, now: float, painted := false) -> void:
	started_at = now
	duration = seconds
	damage = damage_per_tick
	var disk := CylinderMesh.new()
	disk.top_radius = RADIUS
	disk.bottom_radius = RADIUS
	disk.height = 0.018
	disk.radial_segments = 32
	mesh = disk
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1.0, 0.35, 0.08, 0.40)
	if painted:
		Painted.coat(material, &"lava")
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func expired(now: float) -> bool:
	return now - started_at + CLOCK_EPSILON >= duration


func advance(now: float) -> int:
	var elapsed := now - started_at
	var ticks := 0
	while _next_tick <= minf(elapsed + CLOCK_EPSILON, duration):
		ticks += 1
		_next_tick += 1.0
	if expired(now):
		hide()
		queue_free()
	return ticks
