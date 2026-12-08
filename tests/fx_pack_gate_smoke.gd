extends "res://tools/check_release_pack.gd"

const GEYSER := preload("res://assets/fx/geyser.png")


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		quit(2)
		return
	_check_fx()
	var file := FileAccess.get_file_as_string("res://assets/fx/geyser.json")
	var original: Dictionary = JSON.parse_string(file)
	_check(_fx_layout_problem(original, GEYSER).is_empty(), "the imported atlas matches every authored frame")
	var invalid := original.duplicate(true)
	invalid["meta"]["pixelfx"]["columns"] = 0
	_expect(invalid, "invalid frame grid or count")
	invalid = original.duplicate(true)
	invalid["meta"]["pixelfx"]["frames"] = 999
	_expect(invalid, "frame grid exceeds the atlas dimensions")
	invalid = original.duplicate(true)
	invalid["frames"][10]["frame"]["x"] += 1
	_expect(invalid, "frame 11 does not match its untrimmed grid cell")
	invalid = original.duplicate(true)
	invalid["meta"]["pixelfx"]["fps"] = 0
	_expect(invalid, "invalid animation playback settings")
	invalid = original.duplicate(true)
	invalid["frames"].pop_back()
	_expect(invalid, "frame records do not match the declared count")
	_check(not _fx_layout_problem(original, null).is_empty(), "missing atlas cannot pass")
	_check(not _fx_layout_problem(null, GEYSER).is_empty(), "missing metadata cannot pass")
	for error in _errors:
		printerr("FAIL: ", error)
	if _errors.is_empty():
		print("PASS: 22 PixelFX atlas layouts, frame bounds, alignment and invalid animation metadata.")
	quit(0 if _errors.is_empty() else 1)


func _expect(document: Dictionary, problem: String) -> void:
	_check(_fx_layout_problem(document, GEYSER) == problem, problem)
