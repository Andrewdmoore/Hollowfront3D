class_name MapMarkers
extends RefCounted
## Shared data for the minimap and the zone map: the map image and the world area it covers, plus what to mark on it,
## gathered from the running scene -- points of interest (QuestTrigger3Ds with a display_name), discovered locations
## (DiscoveryTrigger3Ds: what the zone map reveals), quest objectives
## (QuestLog.get_objective_target(): the trigger a quest points at, or the giver once it's ready to turn in), drone
## camps, the player and the camera heading. Map space: X = world X (east), Y = world Z (south), so north is up.

## The zone inside its boundary cliffs: 840 m east-west by 600 m north-south (tools/blender/zone_layout.py EXTENT_X / _Y).
const WORLD_RECT := Rect2(-420.0, -300.0, 840.0, 600.0)
## Rendered by tools/render_zone_map.gd.
const MAP_TEXTURE := "res://assets/ui/maps/ashen_reaches_map.png"
const ZONE_NAME := "Ashen Reaches"

const COL_POI := Color(0.45, 0.85, 0.95)
const COL_OBJECTIVE_MAIN := Color(1.0, 0.85, 0.2)
const COL_OBJECTIVE_SIDE := Color(0.55, 0.9, 0.7)
const COL_ENEMY := Color(0.9, 0.2, 0.2)
const COL_ALLY := Color(0.3, 0.9, 0.3)
const COL_PLAYER := Color(1.0, 1.0, 1.0)
const COL_STATION := Color(0.25, 0.9, 0.95)
const COL_ROUTE := Color(1.0, 0.82, 0.3)
const COL_BOSS := Color(1.0, 0.3, 0.22)
const COL_DONE := Color(0.55, 0.55, 0.55)
const COL_SEALED := Color(1.0, 0.3, 0.22)
const COL_OPEN := Color(0.4, 1.0, 0.5)

static var _dungeon_tex: Texture2D


static func map_texture() -> Texture2D:
	return load(MAP_TEXTURE) as Texture2D if ResourceLoader.exists(MAP_TEXTURE) else null


## World position -> 0..1 across the map image.
static func world_to_uv(p: Vector3) -> Vector2:
	return Vector2((p.x - WORLD_RECT.position.x) / WORLD_RECT.size.x, (p.z - WORLD_RECT.position.y) / WORLD_RECT.size.y)


static func flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


static func player(tree: SceneTree) -> Node3D:
	return tree.get_first_node_in_group(&"player") as Node3D


## Direction the camera looks, as a map-space angle (0 = east, PI/2 = south).
static func heading(viewport: Viewport) -> float:
	var cam := viewport.get_camera_3d()
	if cam == null:
		return -PI / 2.0
	var f := -cam.global_basis.z
	return Vector2(f.x, f.z).angle()


## [{id, name, pos}] for every named QuestTrigger3D.
static func pois(tree: SceneTree) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for t in tree.get_nodes_in_group(&"quest_location"):
		if String(t.get("display_name")).is_empty():
			continue
		out.append({"id": String(t.get("location_id")), "name": String(t.get("display_name")),
				"pos": (t as Node3D).global_position})
	return out


## [{key, name, pos, discovered}] for every DiscoveryTrigger3D (the zone map names only the discovered ones).
static func discoveries(tree: SceneTree) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for t in tree.get_nodes_in_group(&"discovery"):
		if String(t.get("key")).begins_with("O42_"):      # (Outpost-42's: not on the Reaches' map)
			continue
		out.append({"key": String(t.get("key")), "name": String(t.call("display_name")), "pos": (t as Node3D).global_position,
				"discovered": bool(t.call("is_discovered"))})
	return out


## [{quest_id, title, pos, main, turn_in, radius}] for tracked quests that have somewhere to point. While the objective is
## out in the world, a quest whose poi / area is a data/leveling.json area gets that area's circle (radius > 0: the
## maps draw the WoW-style quest area) and, when no trigger marks it, the area's centre.
static func objectives(tree: SceneTree) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var log := QuestLog.instance()
	for quest_id in log.get_tracked_quest_ids():
		var target := log.get_objective_target(quest_id)
		var node: Node3D = null
		if target.has("location"):
			for t in tree.get_nodes_in_group(&"quest_location"):
				if t.has_method("matches") and t.matches(String(target["location"])):
					node = t
					break
		elif target.has("npc"):
			for n in tree.get_nodes_in_group(&"interactable"):
				if String(n.get("display_name")) == String(target["npc"]) and n is Node3D:
					node = n
					break
		var data := QuestData.get_quest_data(quest_id)
		var area := String(data.get("poi", data.get("area", "")))
		var in_world := not target.has("npc")
		var radius := 0.0
		var pos := node.global_position if node else Vector3.INF
		if in_world and not Leveling.area(area).is_empty():
			radius = Leveling.radius(area)
			if node == null:
				pos = Leveling.centre(area)
		if pos == Vector3.INF:
			continue
		out.append({"quest_id": quest_id, "title": String(data.get("title", quest_id)), "pos": pos,
				"main": String(data.get("quest_type", "main")) != "side", "turn_in": target.has("npc"),
				"radius": radius, "area_centre": Leveling.centre(area) if radius > 0.0 else pos})
	return out


## [{pos, level, types}] per drone camp (EnemySpawnPoint), camps closer than 12 m merged.
static func camps(tree: SceneTree) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sp in tree.get_nodes_in_group(&"enemy_camp"):
		var p := (sp as Node3D).global_position
		var lvl := int(sp.get("level_override"))
		var merged := false
		for c in out:
			if flat(c["pos"]).distance_to(flat(p)) < 12.0:
				c["level"] = maxi(c["level"], lvl)
				merged = true
				break
		if not merged:
			out.append({"pos": p, "level": lvl})
	return out


static func diamond(c: Vector2, h: float) -> PackedVector2Array:
	return PackedVector2Array([c + Vector2(h, 0), c + Vector2(0, -h), c + Vector2(-h, 0), c + Vector2(0, h)])


## Player arrow pointing along `angle` (map space).
static func arrow(c: Vector2, angle: float, s: float) -> PackedVector2Array:
	var pts := PackedVector2Array([Vector2(s, 0), Vector2(-s * 0.7, -s * 0.65), Vector2(-s * 0.35, 0), Vector2(-s * 0.7, s * 0.65)])
	for i in pts.size():
		pts[i] = c + pts[i].rotated(angle)
	return pts


# ------------------------------------------------------------------ dungeons

## The dungeon instance the player is in (null outside): the maps draw it instead of the zone.
static func dungeon(tree: SceneTree) -> Underdeep:
	return Underdeep.current(tree)


static func dungeon_texture() -> Texture2D:
	if _dungeon_tex == null and ResourceLoader.exists(Underdeep.MAP_TEXTURE):
		_dungeon_tex = load(Underdeep.MAP_TEXTURE) as Texture2D
	return _dungeon_tex


## What the dungeon map marks: [{kind: "boss" / "seal" / "entrance" / "exit", pos, name, done / closed, optional}].
static func dungeon_marks(u: Underdeep) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for o in u.objectives():
		var boss_name := String(o.text).trim_prefix("Defeat ")
		out.append({"kind": "boss", "pos": u.boss_spot(o.id), "name": boss_name.left(1).to_upper() + boss_name.substr(1), "done": o.done,
			"optional": o.optional, "next": o.next})
	for seal in u.find_children("*", "ArenaSeal", true, false):
		var sl := seal as ArenaSeal
		out.append({"kind": "seal", "pos": sl.global_position, "name": sl.map_text, "closed": sl.closed,
			"yaw": sl.global_rotation.y, "width": sl.width})
	for m in [["DungeonEntrance", "entrance", "Entrance"], ["DungeonExit", "exit", "Exit"]]:
		var n := u.marker(m[0])
		if n:
			out.append({"kind": m[1], "pos": n.global_position, "name": m[2]})
	return out


## The dungeon's route lines (world points), main first.
static func dungeon_route(u: Underdeep) -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = []
	for k in ["main", "matron"]:
		if u.route.has(k):
			out.append(u.route[k])
	return out


# ------------------------------------------------------------------ Outpost-42

## The city's map image (tools/blender/o42_city_map.py): a top-down cut at walking height, CITY_RECT (city space x / z).
const CITY_TEXTURE := "res://assets/ui/maps/outpost42_map.png"
const CITY_RECT := Rect2(-180.0, -180.0, 360.0, 360.0)
const COL_VENUE := Color(1.0, 0.45, 0.85)
const COL_SHOP := Color(1.0, 0.75, 0.3)
const COL_TRAM := Color(0.35, 0.85, 1.0)
const COL_KIOSK := Color(0.6, 1.0, 0.75)

static var _city_tex: Texture2D


## The city the player is in (null outside it): the maps draw it instead of the zone.
static func city(tree: SceneTree) -> Outpost42City:
	var c := Outpost42City.current(tree)
	return c if c and c.inside else null


static func city_texture() -> Texture2D:
	if _city_tex == null and ResourceLoader.exists(CITY_TEXTURE):
		_city_tex = load(CITY_TEXTURE) as Texture2D
	return _city_tex


## A world point -> 0..1 across the city's map image.
static func city_uv(c: Outpost42City, p: Vector3) -> Vector2:
	var l := c.to_local(p)
	return Vector2((l.x - CITY_RECT.position.x) / CITY_RECT.size.x, (l.z - CITY_RECT.position.y) / CITY_RECT.size.y)


## The city's map area in world x / z (the minimap's crop).
static func city_world_rect(c: Outpost42City) -> Rect2:
	return Rect2(flat(c.global_position) + CITY_RECT.position, CITY_RECT.size)


## What the city's maps mark: [{kind: "venue" / "shop" / "tram" / "kiosk", name, pos (world), short}].
static var _marks: Array[Dictionary] = []
static var _marks_of := 0


static func city_marks(c: Outpost42City) -> Array[Dictionary]:
	if _marks_of == c.get_instance_id() and not _marks.is_empty():
		return _with_live(_marks, c)
	var out: Array[Dictionary] = []
	if c.doors:
		for v: Dictionary in c.doors.venues():
			out.append({"kind": "venue", "name": v.name, "short": String(v.name).trim_prefix("The "), "pos": v.pos})
		for s: Dictionary in c.doors.shops():
			# (a shop that sells: amber; a flavour shop, just a keeper to chat with: dimmer)
			out.append({"kind": "shop" if String(s.shop) != "flavor" else "shop_flavor", "name": s.name, "short": s.name, "pos": s.pos})
	if c.tram:
		for st: Dictionary in c.tram.stations:
			var lift := "Elevator_Tram_%d" % int(st.index)
			var at := c.marker_pos(lift) if c.has_marker(lift) else c.to_global(st.pos)
			out.append({"kind": "tram", "name": "Tram: %s" % st.name, "short": String(st.name), "pos": at, "index": int(st.index)})
	for n in c.marker_names("Kiosk_"):
		out.append({"kind": "kiosk", "name": "Directory", "short": "", "pos": c.marker_pos(n)})
	if c.race and (c.race as DroneRace).terminal:
		out.append({"kind": "fun", "name": "Drone Races", "short": "Drone Races", "pos": (c.race as DroneRace).terminal.global_position})
	for n in c.marker_names("NoticeBoard_"):
		out.append({"kind": "jobs", "name": "Odd-jobs board", "short": "", "pos": c.marker_pos(n)})
	if c.doors:                                   # (cached once the fronts are in: they don't move)
		_marks = out
		_marks_of = c.get_instance_id()
	return _with_live(out, c)


static func _with_live(fixed: Array[Dictionary], c: Outpost42City) -> Array[Dictionary]:
	var all: Array[Dictionary] = fixed.duplicate()
	all.append_array(live_marks(c))
	return all


## What moves on the city's maps (not cached): the odd-jobs' and stories' current spots.
static func live_marks(c: Outpost42City) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if c.jobs:
		for s: Dictionary in (c.jobs as CityJobs).active_spots():
			out.append({"kind": "job", "name": String(s.label), "short": "", "pos": s.pos})
	return out


## A map icon: venue a star-ish diamond, shop a square, tram a ringed dot, kiosk a small "i" dot.
static func draw_city_icon(ci: CanvasItem, kind: String, at: Vector2, s: float) -> void:
	match kind:
		"venue":
			ci.draw_colored_polygon(diamond(at, s + 2.5), Color(0, 0, 0, 0.85))
			ci.draw_colored_polygon(diamond(at, s), COL_VENUE)
			ci.draw_circle(at, s * 0.35, Color(1, 1, 1, 0.9))
		"shop":
			ci.draw_rect(Rect2(at - Vector2.ONE * (s * 0.7 + 2.0), Vector2.ONE * (s * 1.4 + 4.0)), Color(0, 0, 0, 0.85))
			ci.draw_rect(Rect2(at - Vector2.ONE * s * 0.7, Vector2.ONE * s * 1.4), COL_SHOP)
		"shop_flavor":
			ci.draw_rect(Rect2(at - Vector2.ONE * (s * 0.55 + 2.0), Vector2.ONE * (s * 1.1 + 4.0)), Color(0, 0, 0, 0.85))
			ci.draw_rect(Rect2(at - Vector2.ONE * s * 0.55, Vector2.ONE * s * 1.1), Color(COL_SHOP, 0.55))
		"job":
			ci.draw_colored_polygon(diamond(at, s + 3.0), Color(0, 0, 0, 0.9))
			ci.draw_colored_polygon(diamond(at, s + 1.0), Color(1.0, 0.82, 0.3))
			ci.draw_string(ThemeDB.fallback_font, at + Vector2(-2.5, 4.5), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, int(s * 1.4), Color(0.1, 0.06, 0.0))
		"jobs", "fun":
			ci.draw_circle(at, s * 0.8 + 2.0, Color(0, 0, 0, 0.85))
			ci.draw_circle(at, s * 0.8, Color(1.0, 0.82, 0.3) if kind == "jobs" else Color(1.0, 0.45, 0.85))
		"tram":
			ci.draw_circle(at, s + 2.0, Color(0, 0, 0, 0.85))
			ci.draw_circle(at, s, COL_TRAM)
			ci.draw_circle(at, s * 0.45, Color(0.02, 0.08, 0.12))
		_:
			ci.draw_circle(at, s * 0.7 + 1.5, Color(0, 0, 0, 0.85))
			ci.draw_circle(at, s * 0.7, COL_KIOSK)
