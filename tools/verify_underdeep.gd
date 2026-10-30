extends SceneTree
## The Underdeep check (headless): godot --headless --path . -s res://tools/verify_underdeep.gd
## The dungeon on its own (scenes/dungeons/underdeep.tscn, tools/blender/underdeep_build.py):
##   layout    the seven sections' rock shells (collision), the markers -- DungeonEntrance / DungeonExit, both boss
##             arenas, DeeperPassage, 5-7 trash packs before the Matron and ~4 before The Maw, six lore pickups (their
##             texts in data/secrets.json), three chests
##   walkable  a navmesh for the player (1.8 m tall, 0.4 m radius) reaches every marker from the entrance; one for a far
##             wider body (PARTY_RADIUS: a party of five side by side) still reaches both bosses; the player's height
##             fits under the roof all the way; the floor never steps more than a stair
##   sealed    from every few metres along those routes, rays in every direction hit the dungeon's own rock: nowhere for
##             light (or the player) to get out
##   the nest  The Maw's arena is ~40 m across, its middle clear for dodging, pillars round it for line of sight
##   lights    every section lit (dim: no Underdeep light over UD_MAX_ENERGY)
## Then in the game (outpost_test): the seal at the back of The Breach takes the player in (the sun off, underground,
## the lore pickups there), the exit brings them back to The Breach.

const TestEnv := preload("res://tools/test_env.gd")
const SECTIONS := ["Entry", "Mine", "Annex", "Galleries", "SideCavern", "Void", "Nest"]
const PLAYER_RADIUS := 0.4
const PLAYER_HEIGHT := 1.8
const PARTY_RADIUS := 1.2
const UD_MAX_ENERGY := 2.0

var _ok := true
var _ud: Underdeep


func _initialize() -> void:
	if not TestEnv.start(self, "verify_underdeep"):
		return
	_run()


func _run() -> void:
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	current_scene = world
	_ud = (load(Underdeep.SCENE) as PackedScene).instantiate() as Underdeep
	world.add_child(_ud)
	for i in 6:
		await physics_frame
	_layout()
	await _walkable()
	_nest()
	_lights()
	_ud.queue_free()
	world.queue_free()
	await physics_frame
	await _in_game()
	print("[underdeep] all ok: ", _ok)
	quit(0 if _ok else 1)


# ------------------------------------------------------------------ layout and markers

func _layout() -> void:
	print("[underdeep] ---- layout")
	var missing := PackedStringArray()
	for s in SECTIONS:
		var mi := _ud.find_child("Terrain_Cave_Underdeep_" + s, true, false) as MeshInstance3D
		if mi == null or mi.find_children("*", "StaticBody3D", true, false).is_empty():
			missing.append(s)
	_check(missing.is_empty(), "the seven sections' rock shells, each with collision%s" % ("" if missing.is_empty() else " MISSING %s" % ", ".join(missing)))
	var named := ["DungeonEntrance", "DungeonExit", "BossArena_Matron", "BossArena_Maw", "DeeperPassage"].filter(func(n: String) -> bool: return _ud.marker(n) == null)
	_check(named.is_empty(), "DungeonEntrance, DungeonExit, both boss arenas and the sealed deeper passage are marked%s" % ("" if named.is_empty() else " MISSING %s" % [named]))
	var packs := _ud.markers("TrashPack_")
	var before := {"matron": 0, "maw": 0}
	for p in packs:
		var b := String((p.get_meta("extras", {}) as Dictionary).get("before", ""))
		before[b] = int(before.get(b, 0)) + 1
	_check(int(before.matron) >= 5 and int(before.matron) <= 7 and int(before.maw) >= 3 and int(before.maw) <= 5,
		"%d trash packs: %d before the Brood Matron, %d before The Maw" % [packs.size(), before.matron, before.maw])
	var lore := _ud.markers("Lore_")
	var texts := (JSON.parse_string(FileAccess.get_file_as_string("res://data/secrets.json")) as Dictionary).lore as Dictionary
	var keyed := lore.filter(func(m: Node3D) -> bool: return texts.has(String((m.get_meta("extras", {}) as Dictionary).get("lore_key", Underdeep.LORE_KEYS.get(String(m.name), "")))))
	_check(lore.size() == 6 and keyed.size() == 6, "six lore pickups (Kessler's logs, Dara Okonkwo's notes), each with its text in data/secrets.json (%d / %d)" % [keyed.size(), lore.size()])
	_check(_ud.markers("Chest_").size() == 3, "three chests (%d)" % _ud.markers("Chest_").size())


# ------------------------------------------------------------------ walkable

func _walkable() -> void:
	print("[underdeep] ---- walkable")
	var map := _ud.get_world_3d().navigation_map
	var walk := await _bake(PLAYER_RADIUS, map)
	var entry := _ud.marker("DungeonEntrance").global_position
	var bad := PackedStringArray()
	var routes := {}
	var targets: Array[Node3D] = []
	for n in ["DungeonExit", "BossArena_Matron", "BossArena_Maw", "DeeperPassage"]:
		targets.append(_ud.marker(n))
	for prefix in ["TrashPack_", "Lore_", "Chest_"]:
		targets.append_array(_ud.markers(prefix))
	for m in targets:
		var path := _path(map, entry, m.global_position)
		var near := NavigationServer3D.map_get_closest_point(map, m.global_position)
		var off := near - m.global_position
		# (reached = within the game's reach of it: the interaction range is flat, plus Inspectable's height limit -- a
		# datapad on a bench counts)
		if path.is_empty() or path[path.size() - 1].distance_to(near) > 0.6 or Vector2(off.x, off.z).length() > 1.5 or absf(off.y) > 1.3:
			bad.append("%s (ends %s)" % [m.name, (path[path.size() - 1] - _ud.global_position).snapped(Vector3.ONE * 0.1) if not path.is_empty() else "-"])
		routes[String(m.name)] = path
	_check(bad.is_empty(), "a 1.8 m player walks from the entrance to every one of %d markers%s" % [targets.size(), "" if bad.is_empty() else " UNREACHABLE %s" % ", ".join(bad)])
	# headroom and steps along the boss routes
	var low := 0
	var step := 0.0
	var space := _ud.get_world_3d().direct_space_state
	var samples: Array[Vector3] = []
	for key in ["BossArena_Maw", "BossArena_Matron", "Lore_4", "DeeperPassage"]:
		var pts := _resample(routes.get(key, PackedVector3Array()), 1.0)
		for i in pts.size():
			var p: Vector3 = pts[i]
			var up := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.3, p + Vector3.UP * (PLAYER_HEIGHT + 0.3), 1))
			low += int(not up.is_empty())
			if i > 0:
				var run := Vector2(p.x - pts[i - 1].x, p.z - pts[i - 1].z).length()
				if run > 0.5:
					step = maxf(step, absf(p.y - pts[i - 1].y) / run)
			samples.append(p)
	_check(low == 0 and step < tan(deg_to_rad(40.0)), "the player fits under the roof all the way (%d low spots); the steepest grade %.0f deg (40 at most)" % [low, rad_to_deg(atan(step))])
	NavigationServer3D.free_rid(walk)
	await physics_frame
	var party := await _bake(PARTY_RADIUS, map)
	var wide := PackedStringArray()
	for n in ["BossArena_Matron", "BossArena_Maw", "Lore_4"]:
		var path := _path(map, entry, _ud.marker(n).global_position)
		if path.is_empty() or path[path.size() - 1].distance_to(_ud.marker(n).global_position) > 2.5:
			wide.append("%s (ends %s)" % [n, (path[path.size() - 1] - _ud.global_position).snapped(Vector3.ONE * 0.1) if not path.is_empty() else "-"])
	_check(wide.is_empty(), "wide enough for a party: a %.1f m wide body reaches both bosses and the lab%s" % [PARTY_RADIUS * 2.0, "" if wide.is_empty() else " BLOCKED %s" % ", ".join(wide)])
	NavigationServer3D.free_rid(party)
	# sealed: every direction from along the routes hits the dungeon's own rock
	var dirs: Array[Vector3] = []
	for i in 26:
		var y := 1.0 - 2.0 * (i + 0.5) / 26.0
		var r := sqrt(1.0 - y * y)
		var a := i * 2.39996
		dirs.append(Vector3(cos(a) * r, y, sin(a) * r))
	var leaks := 0
	var rays := 0
	for k in range(0, samples.size(), 4):
		var o: Vector3 = samples[k] + Vector3.UP * 1.5
		for d in dirs:
			rays += 1
			var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(o, o + d * 400.0, 1))
			if h.is_empty() or not _ud.is_ancestor_of(h.collider):
				leaks += 1
	_check(leaks == 0, "sealed: %d rays from along the routes all hit the dungeon's own rock (%d escaped)" % [rays, leaks])


## A navmesh for an agent of `radius` (PLAYER_HEIGHT tall) baked from the dungeon's collision onto `map`.
func _bake(radius: float, map: RID) -> RID:
	var nm := NavigationMesh.new()
	nm.agent_radius = radius
	nm.agent_height = PLAYER_HEIGHT
	nm.agent_max_climb = 0.45
	nm.agent_max_slope = 40.0
	nm.cell_size = 0.2
	nm.cell_height = 0.15
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, src, _ud)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	var region := NavigationServer3D.region_create()
	NavigationServer3D.region_set_map(region, map)
	NavigationServer3D.region_set_navigation_mesh(region, nm)
	var it := NavigationServer3D.map_get_iteration_id(map)
	for i in 300:
		await physics_frame
		if NavigationServer3D.map_get_iteration_id(map) != it and NavigationServer3D.map_get_closest_point(map, _ud.marker("DungeonEntrance").global_position) != Vector3.ZERO:
			break
	return region


func _path(map: RID, a: Vector3, b: Vector3) -> PackedVector3Array:
	var q := NavigationPathQueryParameters3D.new()
	q.map = map
	q.start_position = NavigationServer3D.map_get_closest_point(map, a)
	q.target_position = b
	q.path_search_max_polygons = 0
	var r := NavigationPathQueryResult3D.new()
	NavigationServer3D.query_path(q, r)
	return r.path


static func _resample(path: PackedVector3Array, step: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in range(1, path.size()):
		var a := path[i - 1]
		var b := path[i]
		var n := maxi(1, int(a.distance_to(b) / step))
		for k in n:
			out.append(a.lerp(b, float(k) / n))
	return out


# ------------------------------------------------------------------ the nest

func _nest() -> void:
	print("[underdeep] ---- The Nest")
	var c := _ud.marker("BossArena_Maw").global_position + Vector3.UP * 1.5
	var space := _ud.get_world_3d().direct_space_state
	var walls: Array[float] = []
	var pillars := {}
	for i in 72:
		var a := TAU * i / 72.0
		var d := Vector3(cos(a), 0.0, sin(a))
		var from := c
		for guard in 4:                                       # pass through what stands on the floor to the rock wall
			var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, c + d * 60.0, 1))
			if h.is_empty():
				break
			if String(h.collider.get_parent().name).begins_with("Terrain_Cave_Underdeep"):
				walls.append(Vector3(h.position.x - c.x, 0, h.position.z - c.z).length())
				break
			if String(h.collider.get_parent().name).begins_with("UD_Nest_Pillars"):
				pillars[snappedi(roundi(rad_to_deg(a)), 60)] = true
			from = h.position + d * 0.6
	walls.sort()
	var med: float = walls[walls.size() / 2] if not walls.is_empty() else 0.0
	_check(walls.size() >= 60 and med > 18.0 and med < 22.5, "The Maw's arena is %.0f m across (median radius %.1f m, %d of 72 rays to the wall)" % [med * 2.0, med, walls.size()])
	var blocked := 0
	for x in range(-9, 10, 2):
		for z in range(-9, 10, 2):
			if Vector2(x, z).length() > 9.0:
				continue
			var sp := PhysicsShapeQueryParameters3D.new()
			var s := SphereShape3D.new()
			s.radius = 0.5
			sp.shape = s
			sp.transform = Transform3D(Basis.IDENTITY, c + Vector3(x, -0.4, z))
			sp.collision_mask = 1
			blocked += int(not space.intersect_shape(sp, 1).is_empty())
	var cols := _ud.find_child("UD_Nest_Pillars", true, false)
	_check(blocked == 0, "its middle (18 m) is clear floor for dodging (%d blocked spots)" % blocked)
	_check(cols != null and pillars.size() >= 4, "pillars round it for line of sight (%d of 6 seen from the middle)" % pillars.size())


# ------------------------------------------------------------------ lights

func _lights() -> void:
	print("[underdeep] ---- lights")
	var lights := _ud.find_children("Light_UD_*", "OmniLight3D", true, false)
	var dark := PackedStringArray()
	for s in SECTIONS:
		var mi := _ud.find_child("Terrain_Cave_Underdeep_" + s, true, false) as MeshInstance3D
		var box := mi.global_transform * mi.get_aabb()
		var n := lights.filter(func(l: OmniLight3D) -> bool: return box.grow(1.0).has_point(l.global_position)).size()
		if n < 2:
			dark.append("%s (%d)" % [s, n])
	var bright := lights.filter(func(l: OmniLight3D) -> bool: return l.light_energy > UD_MAX_ENERGY)
	_check(dark.is_empty() and bright.is_empty() and lights.size() >= 40, "%d lights, every section lit, none brighter than %.1f%s" % [lights.size(), UD_MAX_ENERGY,
		"" if dark.is_empty() else " DARK %s" % ", ".join(dark)])


# ------------------------------------------------------------------ in the game: through The Breach's seal

func _in_game() -> void:
	print("[underdeep] ---- in the game")
	var scene: Node3D = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 30:
		await physics_frame
	QuestLog.instance().reset()
	var player: Node3D = scene.get_node("TestPlayer3D")
	var portal := scene.find_child("UnderdeepPortal", true, false) as DungeonPortal
	_check(portal != null, "a portal at Hale's seal at the back of The Breach")
	if portal == null:
		return
	player.global_position = portal.global_position + (-portal.global_basis.z) * 1.2 + Vector3.UP * 0.2
	for i in 10:
		await physics_frame
	var sun := scene.get_node("Sun") as Node3D
	_check(Interaction.instance().nearest_in_range() == portal, "F at the seal picks the portal")
	portal.interact()
	for i in 90:
		await physics_frame
	var ud := get_first_node_in_group(&"underdeep") as Underdeep
	var at_entry: bool = ud != null and player.global_position.distance_to(ud.marker("DungeonEntrance").global_position) < 3.0
	var atmo := get_first_node_in_group(&"atmosphere")
	_check(at_entry and not sun.visible and ud.inside and float(atmo.get("cave_blend")) > 0.5,
		"in: the player at the dungeon's entrance (%.1f m), the sun off (%s), underground (cave blend %.2f)" % [
			player.global_position.distance_to(ud.marker("DungeonEntrance").global_position) if ud else -1.0, not sun.visible, float(atmo.get("cave_blend"))])
	var lore := ud.find_children("Inspect_Lore_*", "Node3D", true, false) if ud else []
	_check(lore.size() == 6, "its six lore pickups are there to read (%d)" % lore.size())
	var exit := ud.find_child("ExitPortal", true, false) as DungeonPortal if ud else null
	player.global_position = exit.global_position + Vector3.UP * 0.2
	for i in 10:
		await physics_frame
	_check(Interaction.instance().nearest_in_range() == exit, "F at the exit picks the way out")
	exit.interact()
	for i in 10:
		await physics_frame
	_check(player.global_position.distance_to(portal.global_position) < 3.0 and sun.visible and not ud.inside,
		"out: back at The Breach's seal (%.1f m), the sky back" % player.global_position.distance_to(portal.global_position))
	scene.queue_free()


func _check(cond: bool, what: String) -> void:
	print("[underdeep]   %s %s" % ["ok  " if cond else "FAIL", what])
	_ok = _ok and cond
