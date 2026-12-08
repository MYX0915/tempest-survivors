extends RefCounted

const FIELD := preload("res://game/chronicle/field.gdshader")
const PRESS := preload("res://game/chronicle/press.gdshader")
const INK := Color("#101723")
const FRAME := Color("#344957")
const PAPER := Color("#ebddbe")
const BRASS := Color("#d7aa67")
const MAPS := {
	&"woods": [Color("#172a2b"), Color("#36534c"), Color("#adbc8c"), Color("#8fd2a3")],
	&"wastes": [Color("#352525"), Color("#885847"), Color("#caa271"), Color("#f2a077")],
	&"frost": [Color("#223444"), Color("#668da0"), Color("#bed8d7"), Color("#a4dcf2")],
	&"king": [Color("#282536"), Color("#656178"), Color("#adadba"), Color("#c3b0f2")],
}


static func ground(id: StringName) -> ShaderMaterial:
	var colors: Array = MAPS[id]
	var result := ShaderMaterial.new()
	result.shader = FIELD
	result.set_shader_parameter(&"gutter", colors[0])
	result.set_shader_parameter(&"pigment", colors[1])
	result.set_shader_parameter(&"stone", colors[2])
	result.set_shader_parameter(&"region", int(MAPS.keys().find(id)))
	return result


static func press(id: StringName) -> ShaderMaterial:
	var result := ShaderMaterial.new()
	result.shader = PRESS
	result.set_shader_parameter(&"cool_ink", MAPS[id][0].lerp(INK, 0.55))
	result.set_shader_parameter(&"map_ink", MAPS[id][1])
	return result


static func panel(fill: Color, edge: Color, margin := 4.0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.border_width_left = 2
	box.border_width_bottom = 1
	box.border_width_top = 1
	box.border_width_right = 1
	box.content_margin_left = margin
	box.content_margin_right = margin
	return box


static func bind_overlay(node: Node) -> void:
	if node is Button:
		var button := node as Button
		for state in [&"normal", &"hover", &"pressed", &"disabled", &"focus"]:
			var fill := INK.lightened(0.04 if state == &"normal" else 0.09)
			var border := FRAME
			if state == &"focus":
				fill = Color.TRANSPARENT
				border = BRASS
			elif state in [&"hover", &"pressed"]:
				border = BRASS.darkened(0.25)
			elif state == &"disabled":
				fill = INK.darkened(0.24)
			var current := button.get_theme_stylebox(state)
			var style := panel(fill, border, current.get_margin(SIDE_LEFT))
			style.content_margin_right = current.get_margin(SIDE_RIGHT)
			style.content_margin_top = current.get_margin(SIDE_TOP)
			style.content_margin_bottom = current.get_margin(SIDE_BOTTOM)
			button.add_theme_stylebox_override(state, style)
	for child in node.get_children():
		bind_overlay(child)
