class_name Leveling
extends RefCounted
## The Ashen Reaches' level map (data/leveling.json; docs/LEVELING.md): which area a point is in, which quest hub's
## region it belongs to, and the level a mob spawned there gets. tools/build_outpost_test.gd levels every camp and wild
## spawn with level_for(); the quest log, the maps (quest area circles), the Wanted Boards (each posts its own region's
## bounties) and the zone-complete check read the areas and hubs.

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


## [low, high] at `p`: its area's band, else its hub region's wild band for its distance from the station.
static func band_at(p: Vector3) -> Vector2i:
	var id := band_area(p)
	if id != "":
		return levels(id)
	var d := Vector2(p.x, p.z).length()
	for b: Array in hub(hub_at(p)).get("wild", []):
		if d <= float(b[0]):
			return Vector2i(int(b[1][0]), int(b[1][1]))
	return Vector2i(1, 1)


## The quest hubs: id -> {name, area (the hub's own area), levels [low, high], areas (its region), givers (the NPCs
## whose quests it owns), wild ([max distance from the station, [low, high]] bands for mobs outside every area)}.
static func hubs() -> Dictionary:
	return data().get("hubs", {})


static func hub(id: String) -> Dictionary:
	return hubs().get(id, {})


## The hub whose region holds `area_id` ("" if none).
static func hub_of_area(area_id: String) -> String:
	for id: String in hubs():
		if area_id in hub(id).get("areas", []):
			return id
	return ""


## The hub whose quests `giver` (an NPC's display name) belongs to ("" if none; the Wanted Boards stand in every hub).
static func hub_of_giver(giver: String) -> String:
	for id: String in hubs():
		if giver in hub(id).get("givers", []):
			return id
	return ""


## The hub region `p` lies in: the area it's in (or near) decides; elsewhere the nearest hub.
static func hub_at(p: Vector3) -> String:
	var a := band_area(p)
	if a != "" and hub_of_area(a) != "":
		return hub_of_area(a)
	var best := ""
	var best_d := INF
	for id: String in hubs():
		var c := centre(String(hub(id).get("area", "")))
		var d := Vector2(p.x - c.x, p.z - c.z).length()
		if d < best_d:
			best = id
			best_d = d
	return best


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
