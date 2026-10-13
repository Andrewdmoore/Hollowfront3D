class_name PlayerStats
extends RefCounted
## Player level and derived stats (minimal port of the 2D player.gd _recompute_stats() / gain_xp(), without gear or
## talents): level from total XP (2D curve: 100 * level XP per level), stat = base + growth * (level - 1),
## max_health = base_health + vitality * 5. Class data from data/classes.json.
## Plug-in point for the stat system port: replace / extend recompute().

const CLASSES := "res://data/classes.json"

var class_id := "operator"
var class_data: Dictionary = {}
var level := 1
var power := 0.0
var precision := 0.0
var vitality := 0.0
var synapse := 0.0
var max_health := 100.0

static var _classes: Dictionary = {}


static func class_table() -> Dictionary:
	if _classes.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CLASSES))
		_classes = parsed if parsed is Dictionary else {}
	return _classes


func _init(id := "operator") -> void:
	class_id = id
	class_data = class_table().get(id, class_table().get("operator", {}))
	recompute(0.0)


## Level for a total XP amount (2D: xp_to_next_level = 100 * level).
static func level_for_xp(total_xp: float) -> int:
	var lvl := 1
	var rest := total_xp
	while rest >= 100.0 * lvl:
		rest -= 100.0 * lvl
		lvl += 1
	return lvl


## XP into the current level and the amount needed for the next one.
static func xp_progress(total_xp: float) -> Vector2:
	var lvl := 1
	var rest := total_xp
	while rest >= 100.0 * lvl:
		rest -= 100.0 * lvl
		lvl += 1
	return Vector2(rest, 100.0 * lvl)


## Returns true if the level changed.
func recompute(total_xp: float) -> bool:
	var old := level
	level = level_for_xp(total_xp)
	var base: Dictionary = class_data.get("stat_base", {})
	var growth: Dictionary = class_data.get("stat_growth", {})
	var n := level - 1
	power = float(base.get("power", 0.0)) + float(growth.get("power", 0.0)) * n
	precision = float(base.get("precision", 0.0)) + float(growth.get("precision", 0.0)) * n
	vitality = float(base.get("vitality", 0.0)) + float(growth.get("vitality", 0.0)) * n
	synapse = float(base.get("synapse", 0.0)) + float(growth.get("synapse", 0.0)) * n
	max_health = float(class_data.get("base_health", 100.0)) + vitality * 5.0
	return level != old


func stat(stat_name: String) -> float:
	match stat_name:
		"power":
			return power
		"precision":
			return precision
		"vitality":
			return vitality
		"synapse":
			return synapse
	return 0.0
