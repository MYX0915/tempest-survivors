extends Node3D

const Catalog = preload("res://game/enemy_catalog.gd")
const Actor = preload("res://game/actor.gd")
const Painted = preload("res://game/painted_world.gd")
const ArtStyle = preload("res://game/art_style_catalog.gd")
const Motion = preload("res://game/painted_motion.gd")
const CAPACITY := 520
const ART_HEIGHT := {
	&"skeleton": 1.53, &"goblin": 1.15, &"bat": 1.05,
	&"cultist": 1.53, &"gargoyle": 1.70, &"troll": 2.20,
}

class Band:
	var view: MultiMeshInstance3D
	var used := 0
	var size: Vector2
	var centers: AABB
	var padding := 0.0

var _bands: Dictionary = {}
var woodland_palette := false
var chronicle := false


func sync(enemies: Array[Actor], camera_basis: Basis, dense: bool, now := 0.0, painted := false) -> void:
	for band: Band in _bands.values():
		band.used = 0
		band.padding = 0.0
	for enemy in enemies:
		if not is_instance_valid(enemy) or enemy.hp <= 0:
			continue
		var sprite := enemy.sprite
		if enemy.preview_replaces_sprite:
			sprite.hide()
			continue
		if enemy.elite == &"summon":
			enemy.align_summon_smoke()
		var flashing := now < enemy.hit_flash_until
		var frozen := now < enemy.frozen_until
		var art: Texture2D = (Painted.elite(enemy.kind) if enemy.elite == &"split" else ArtStyle.enemy(enemy.kind)) if painted else null
		if art == null and (not dense or not Catalog.PROFILES.has(enemy.kind)):
			enemy.sync_sprite_effects(flashing, frozen)
			if not sprite.visible:
				sprite.show()
			continue
		var painted_enemy := art != null
		var animated: Texture2D
		if painted_enemy:
			if enemy.elite == &"split":
				animated = Motion.split_frame(enemy.kind, Motion.split_enemy_pose(enemy, now))
			else:
				animated = Motion.frame(enemy.kind, Motion.enemy_pose(enemy, now))
		var texture := (animated if animated != null else art) if painted_enemy else sprite.texture
		var band: Band = _bands.get(texture)
		if band == null:
			band = _make_band(texture, painted_enemy, enemy.kind == &"skeleton")
			_bands[texture] = band
		if band.used >= CAPACITY:
			enemy.sync_sprite_effects(flashing, frozen)
			sprite.show()
			continue
		if sprite.visible:
			sprite.hide()
		var flip := sprite.flip_h
		var height := band.size.y * sprite.pixel_size
		var center := sprite.global_position
		if painted_enemy:
			flip = not enemy.paint_left if Motion.is_gait(animated) else not flip
			var nominal := float(ART_HEIGHT[enemy.kind]) * (1.15 if enemy.elite != &"" else 1.0)
			height = nominal
			if Motion.is_gait(animated):
				height *= band.size.y / Motion.units(animated)
			if enemy.kind != &"bat" and enemy.kind != &"gargoyle":
				center = enemy.global_position + Vector3.UP * (sprite.position.y - (0.98 if enemy.kind == &"troll" else 0.62))
				center += camera_basis.y * (height * 0.48 + 0.04)
			elif Motion.is_gait(animated):
				var body_pad := Motion.body_padding(animated) * nominal / Motion.units(animated)
				center += camera_basis.y * ((height - nominal) * 0.5 - body_pad)
			if animated != null:
				center += camera_basis.x * (Motion.pivot(animated) * height / band.size.y * (-1.0 if flip else 1.0))
		var width := band.size.aspect() * height * (-1.0 if flip else 1.0)
		var basis := camera_basis * Basis.from_scale(Vector3(width, height, 1.0))
		var mesh := band.view.multimesh
		band.centers = AABB(center, Vector3.ZERO) if band.used == 0 else band.centers.expand(center)
		band.padding = maxf(band.padding, (absf(width) + height) * 0.5)
		mesh.set_instance_transform(band.used, Transform3D(basis, center))
		var tint := sprite.modulate
		tint.a = (0.72 if painted_enemy else 1.0) if flashing else (0.25 if frozen else 0.0)
		mesh.set_instance_color(band.used, tint)
		band.used += 1
	for band: Band in _bands.values():
		var mesh := band.view.multimesh
		if band.used > 0:
			mesh.custom_aabb = band.centers.grow(band.padding)
		mesh.visible_instance_count = band.used


func _make_band(art: Texture2D, painted := false, skeleton := false) -> Band:
	var band := Band.new()
	band.size = art.get_size()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var material := ShaderMaterial.new()
	material.shader = Actor.EnemySprite
	material.set_shader_parameter(&"paint", painted)
	material.set_shader_parameter(&"painted_art" if painted else &"art", art)
	material.set_shader_parameter(&"frozen_tint", Actor.FROZEN_TINT)
	material.set_shader_parameter(&"etched", painted and chronicle)
	if painted and woodland_palette:
		material.set_shader_parameter(&"woodland_palette", true)
		if skeleton:
			material.set_shader_parameter(&"bone_outline", Vector2(1.0 / band.size.aspect(), 1.0) / 35.0)
	quad.material = material
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.use_colors = true
	mesh.mesh = quad
	mesh.instance_count = CAPACITY
	mesh.visible_instance_count = 0
	band.view = MultiMeshInstance3D.new()
	band.view.multimesh = mesh
	band.view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(band.view)
	return band
