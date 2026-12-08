extends "res://game/actor.gd"

signal broken(part: Node3D)


func setup(role: StringName, art: Texture2D, health: int, scale: float, flying: bool) -> void:
	configure(&"gargoyle" if flying else &"skeleton")
	kind = role
	hp = health
	max_hp = health
	sprite.texture = art
	sprite.pixel_size = scale
	set_sprite_height(art.get_height() * scale * 0.5 + (0.45 if flying else 0.02))
