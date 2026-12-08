extends "res://game/actor.gd"

const ART := preload("res://assets/actors/wrath-element.svg")
const LABELS := ["火", "冰", "雷", "土"]
const TINTS := [Color("#ff7956"), Color("#9ce1ff"), Color("#ca98fb"), Color("#f4c082")]

var element := 0
var vulnerable := false
var next_shot := 0.0


func setup(index: int) -> void:
	configure(&"gargoyle")
	kind = &"wrath_element"
	element = index
	max_hp = 800
	hp = max_hp
	sprite.texture = ART
	sprite.pixel_size = 0.055
	set_sprite_height(1.02)
	base_tint = TINTS[index]


func presentation(selected: bool) -> void:
	vulnerable = selected
	base_tint = TINTS[element] if selected else TINTS[element].darkened(0.50)
	if hurt_time <= 0.0:
		sprite.modulate = base_tint
