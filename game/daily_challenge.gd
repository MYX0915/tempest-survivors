extends RefCounted

const Biomes = preload("res://game/biomes.gd")


static func today() -> String:
	return Time.get_date_string_from_system(true)


static func is_date_key(value: String) -> bool:
	if value.length() != 10 or value[4] != "-" or value[7] != "-":
		return false
	for index in [0, 1, 2, 3, 5, 6, 8, 9]:
		var code := value.unicode_at(index)
		if code < 48 or code > 57:
			return false
	return true


static func is_valid_day(value: String) -> bool:
	if not is_date_key(value):
		return false
	var year := value.left(4).to_int()
	var month := value.substr(5, 2).to_int()
	var day := value.right(2).to_int()
	if year < 1 or month < 1 or month > 12 or day < 1:
		return false
	var last := 30 if month in [4, 6, 9, 11] else 31
	if month == 2:
		last = 29 if year % 4 == 0 and (year % 100 != 0 or year % 400 == 0) else 28
	return day <= last


static func seed_for(day: String) -> int:
	return ("wrath-daily-v1:" + day).sha256_text().substr(0, 7).hex_to_int()


static func map_for(day: String) -> StringName:
	return Biomes.ORDER[seed_for(day) % Biomes.ORDER.size()]


static func better(candidate: Dictionary, previous: Dictionary) -> bool:
	if previous.is_empty():
		return true
	if candidate["won"] != previous.get("won", false):
		return candidate["won"]
	if candidate["seconds"] != previous.get("seconds", 0):
		return candidate["seconds"] < previous.get("seconds", 0) if candidate["won"] else candidate["seconds"] > previous.get("seconds", 0)
	if candidate.has("elapsed_cs") and previous.has("elapsed_cs") and candidate["elapsed_cs"] != previous["elapsed_cs"]:
		return candidate["elapsed_cs"] < previous["elapsed_cs"] if candidate["won"] else candidate["elapsed_cs"] > previous["elapsed_cs"]
	return candidate["kills"] > previous.get("kills", 0)


static func format_time(seconds: int, elapsed_cs := -1) -> String:
	@warning_ignore("integer_division")
	var time := "%02d:%02d" % [seconds / 60, seconds % 60]
	return time if elapsed_cs < 0 else time + ".%02d" % (elapsed_cs % 100)
