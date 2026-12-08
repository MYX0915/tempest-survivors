extends RefCounted

const FONT := preload("res://assets/fonts/NotoSansCJKsc-Regular.otf")


static func style(control: Control, height: int) -> void:
	var size := 18 if height >= 16 else (14 if height >= 12 else 10)
	control.add_theme_font_override("font", FONT)
	control.add_theme_font_size_override("font_size", size)
