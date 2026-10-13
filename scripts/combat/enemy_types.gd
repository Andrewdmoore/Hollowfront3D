class_name EnemyTypes
extends RefCounted
## Enemy definitions from data/enemy_types.json (ported from the 2D enemy_types.gd; see the file's _about for the
## pixel -> metre conversion).

const PATH := "res://data/enemy_types.json"

static var _data: Dictionary = {}


static func table() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = parsed if parsed is Dictionary else {}
	return _data


static func get_enemy_data(enemy_type: String) -> Dictionary:
	return table().get("types", {}).get(enemy_type, {})


static func get_value(key: String, default: Variant) -> Variant:
	return table().get(key, default)
