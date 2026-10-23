class_name Leveling
extends RefCounted
## The Ashen Reaches' level map (data/leveling.json; docs/LEVELING.md): which area a point is in and the level a mob
## spawned there gets. tools/build_outpost_test.gd levels every camp and wild spawn with level_for(); the quest log,
## the maps (quest area circles) and the zone-complete check read the areas.

const DATA := "res://data/leveling.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
		_data = parsed if parsed is Dictionary else {}
	return _data


static func areas() -> Dictionary:
	return data().get("areas", {})


static func area(id: String) -> Dictionary:
	return areas().get(id, {})


static func centre(id: String) -> Vector3:
	var c: Array = area(id).get("centre", [0, 0])
	return Vector3(float(c[0]), 0.0, float(c[1]))


static func radius(id: String) -> float:
	return float(area(id).get("radius", 0.0))


## [low, high] of an area.
static func levels(id: String) -> Vector2i:
	var l: Array = area(id).get("levels", [1, 1])
	return Vector2i(int(l[0]), int(l[1]))


## The area `p` is in (the smallest whose circle holds it), "" if none.
static func area_at(p: Vector3) -> String:
	var best := ""
	var best_r := INF
	for id: String in areas():
		var r := radius(id)
		if Vector2(p.x - centre(id).x, p.z - centre(id).z).length() <= r and r < best_r:
			best = id
			best_r = r
	return best


## The area whose band applies at `p`: the one it's in, else the nearest within reach x its radius ("" if none).
static func band_area(p: Vector3) -> String:
	var inside := area_at(p)
	if inside != "":
		return inside
	var best := ""
	var best_d := INF
	for id: String in areas():
		var d := Vector2(p.x - centre(id).x, p.z - centre(id).z).length()
		if d <= radius(id) * float(data().get("reach", 1.6)) and d / radius(id) < best_d:
			best = id
			best_d = d / radius(id)
	return best


## [low, high] at `p`: its area's band, else the distance band from the station.
static func band_at(p: Vector3) -> Vector2i:
	var id := band_area(p)
	if id != "":
		return levels(id)
	var d := Vector2(p.x, p.z).length()
	for b: Array in data().get("distance_bands", []):
		if d <= float(b[0]):
			return Vector2i(int(b[1][0]), int(b[1][1]))
	return Vector2i(1, 1)


## The level of a `enemy_type` spawned at `p`: the band's low end plus the type's band_offset (capped at the high
## end), +0 / +1 by position for wild mobs (jitter); elites: the low end + elite_bonus.
static func level_for(enemy_type: String, p: Vector3, jitter := false) -> int:
	var band := band_at(p)
	var t := EnemyTypes.get_enemy_data(enemy_type)
	if bool(t.get("elite", false)):
		return band.x + int(data().get("elite_bonus", 2))
	var lvl := band.x + int(t.get("band_offset", 0))
	if jitter:
		lvl += absi(hash(Vector2i(roundi(p.x), roundi(p.z)))) % 2
	return clampi(lvl, band.x, band.y)


## The path's areas in order (data path).
static func path() -> Array:
	return data().get("path", [])
