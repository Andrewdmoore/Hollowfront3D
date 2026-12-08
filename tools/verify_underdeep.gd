extends SceneTree
## The Underdeep check (headless): godot --headless --path . -s res://tools/verify_underdeep.gd
## The dungeon on its own (scenes/dungeons/underdeep.tscn, tools/blender/underdeep_build.py), bare (no run built):
##   layout    the seven sections' rock shells (collision), the markers -- DungeonEntrance / DungeonExit, the three
##             boss arenas and their seals, the quarantine shutter, K-7's drone docks, the Matron's egg sacs,
##             DeeperPassage, 2 trash packs before K-7, 3-5 before the Matron and 3-5 before The Maw, six lore pickups
##             (their texts in data/secrets.json), three chests
##   walkable  a navmesh for the player (1.8 m tall, 0.4 m radius) reaches every marker from the entrance; one for a far
##             wider body (PARTY_RADIUS: a party of five side by side) still reaches all three bosses; the player's
##             height fits under the roof all the way; the floor never steps more than a stair
##   sealed    from every few metres along those routes, rays in every direction hit the dungeon's own rock: nowhere for
##             light (or the player) to get out
##   the hall  K-7's containment hall is ~24 m square, every one of its 6 x 6 grate tiles is open floor
##   the nest  The Maw's arena is ~40 m across, its middle clear for dodging, eight pillars round it for line of sight
##   lights    every section lit (dim: no Underdeep light over UD_MAX_ENERGY)
## Then in the game (outpost_test), the run (the player made tough enough to watch every mechanic land; TestDummy
## party members stand where a check needs someone):
##   instance  the seal at the back of The Breach shows the loading screen (name, levels) and puts the player in a
##             fresh instance (at the entrance, sun off, underground); its own navigation map; party scaling
##   sizing    each boss's (and a trash and an elite's pack's) health for five, over what a level-13 party of five in questing
##             gear does to it (PARTY_DPS: tools/verify_party.gd's meters), lands in its KILL_TIME window; alone, over
##             SOLO_DPS, in SOLO_TIME (very hard, not hopeless)
##   rescale   the party's size changing inside (four TestDummies join, then leave): everything not fighting re-sized
##             within a tick (a wounded mob stays as wounded), a mob in a fight once it's out, a boss never mid-fight
##   the way   the quest tracker's dungeon objectives ("Defeat Containment Warden K-7  0/1", the Matron optional, The
##             Maw) and where the next one is; the shut quarantine shutter says why (over it, its tooltip, in chat when
##             you walk into it), the arena doors too; K-7's square hall's corners count as in the fight; the dungeon
##             map (its image covers the navmesh), the route entrance -> K-7 -> shutter -> Nest and the Matron branch,
##             the minimap and map window in dungeon mode; after K-7: the shutter unlocks (green, its sound, UNSEALED)
##             and drops away, the tracker ticks it off
##   telegraphs on the floor under where they're cast (not on the head of whoever stands there: a grenade aimed at
##             you), decals reaching the floor across a slope
##   mobs      every trash and elite type is there in its pack (Lurkers burrowed: unseen, untargetable); elites and
##             bosses wear their silver / gold tags; each elite's mechanic fires with its telegraph (the Lurker's
##             ambush, the Carapace Guard's frontal block, the Ravager's line charge, the Spitter Mother's acid rain)
##   bosses    each one: the intro card in its arena, the seal closing on the pull, the boss bar (phase markers), every
##             mechanic firing with its telegraph (and its emote / raid warning), a wipe resetting it, and its death
##             opening the seals and leaving its loot (Reclaimed / Prototype only, one piece for the class; The Maw's
##             unique trinket); The Maw's roar: a pillar between you and it protects you, the pillar cracks, then
##             shatters; the pillars outlast a slow solo fight's roars
##   story     the lore pickups, the chests, "Into the Underdeep" completing on The Maw's death and Mira's follow-up
##             starting, the signal from the sealed passage
##   reset     out through the exit (the instance goes), back in: a fresh instance -- every pack and boss back
## Screenshots of every section and the three fights: tools/underdeep_render.gd (windowed).

const TestEnv := preload("res://tools/test_env.gd")
const SECTIONS := ["Entry", "Mine", "Annex", "Galleries", "SideCavern", "Void", "Nest"]
const PLAYER_RADIUS := 0.4
const PLAYER_HEIGHT := 1.8
const PARTY_RADIUS := 1.2
const UD_MAX_ENERGY := 2.0
const TRASH := ["ud_skitter", "ud_spitter", "ud_lurker"]
const ELITES := ["ud_carapace_guard", "ud_ravager", "ud_spitter_mother"]
const BOSSES := ["ud_warden_k7", "ud_brood_matron", "ud_the_maw"]
## A slow solo kill of The Maw (seconds): the pillars must outlast its roars.
const SLOW_MAW_FIGHT := 480.0
## What a level-13 party of five in questing gear does to each (damage per second; tools/verify_party.gd's meters,
## kill to kill: the mechanics' downtime counted) and how long its kill may take (s): the dungeon's tuning.
const PARTY_DPS := {"ud_warden_k7": 245.0, "ud_brood_matron": 209.0, "ud_the_maw": 122.0, "pack": 270.0, "elite_pack": 208.0}
const KILL_TIME := {"ud_warden_k7": Vector2(180.0, 240.0), "ud_brood_matron": Vector2(180.0, 240.0), "ud_the_maw": Vector2(240.0, 360.0),
	"pack": Vector2(25.0, 45.0), "elite_pack": Vector2(45.0, 75.0)}
## One level-13 damage dealer in questing gear on a boss alone (dps: a party damage dealer's, less the moving a solo
## fight takes), and how long a solo kill may take (s): very hard -- a long, careful fight -- never hopeless.
const SOLO_DPS := 55.0
const SOLO_TIME := Vector2(100.0, 300.0)


## A party member standing still where a check needs someone (group "player": Party counts it).
class TestDummy:
	extends Node3D
	var health := 100000.0
	var max_health := 100000.0
	var hits: Array[String] = []

	func take_damage(amount: float, source_name := "Unknown", _source: Node = null, _damage_type := "physical") -> void:
		hits.append(source_name)
		health -= amount

	func is_dead() -> bool:
		return false

	func aim_point() -> Vector3:
		return global_position + Vector3.UP * 1.2


var _ok := true
var _ud: Underdeep
var _scene: Node3D
var _player: Node3D
var _dummies: Array[TestDummy] = []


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
	_ud.populate = false
	world.add_child(_ud)
	for i in 6:
		await physics_frame
	_layout()
	await _walkable()
	_hall()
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
	var named := ["DungeonEntrance", "DungeonExit", "BossArena_Warden", "BossArena_Matron", "BossArena_Maw", "ArenaDoor_Warden",
		"ArenaDoor_Matron", "ArenaDoor_Maw", "QuarantineShutter", "DeeperPassage"].filter(func(n: String) -> bool: return _ud.marker(n) == null)
	_check(named.is_empty() and _ud.markers("WardenDock_").size() == 4 and _ud.markers("BroodSac_").size() == 6,
		"the three boss arenas and their seals, the quarantine shutter, K-7's 4 drone docks, the Matron's 6 egg sacs, the entrance / exit and the sealed deeper passage are marked%s" % (
			"" if named.is_empty() else " MISSING %s" % [named]))
	var packs := _ud.markers("TrashPack_")
	var before := {"warden": 0, "matron": 0, "maw": 0}
	for p in packs:
		var b := String((p.get_meta("extras", {}) as Dictionary).get("before", ""))
		before[b] = int(before.get(b, 0)) + 1
	_check(int(before.warden) == 2 and int(before.matron) >= 3 and int(before.matron) <= 5 and int(before.maw) >= 3 and int(before.maw) <= 5
		and packs.size() == Underdeep.PACKS.size(),
		"%d trash packs: %d before Containment Warden K-7, %d before the Brood Matron, %d before The Maw (a pack for each in Underdeep.PACKS)" % [
			packs.size(), before.warden, before.matron, before.maw])
	var lore := _ud.markers("Lore_")
	var texts := (JSON.parse_string(FileAccess.get_file_as_string("res://data/secrets.json")) as Dictionary).lore as Dictionary
	var keyed := lore.filter(func(m: Node3D) -> bool: return texts.has(String((m.get_meta("extras", {}) as Dictionary).get("lore_key", Underdeep.LORE_KEYS.get(String(m.name), "")))))
	_check(lore.size() == 6 and keyed.size() == 6 and texts.has("UD_DeepSignal"),
		"six lore pickups (Kessler's logs, Dara Okonkwo's notes) and the deep signal, each with its text in data/secrets.json (%d / %d)" % [keyed.size(), lore.size()])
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
	for n in ["DungeonExit", "BossArena_Warden", "BossArena_Matron", "BossArena_Maw", "DeeperPassage"]:
		targets.append(_ud.marker(n))
	for prefix in ["TrashPack_", "Lore_", "Chest_", "BroodSac_"]:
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
	for key in ["BossArena_Maw", "BossArena_Matron", "BossArena_Warden", "Lore_4", "DeeperPassage"]:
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
	for n in ["BossArena_Warden", "BossArena_Matron", "BossArena_Maw", "Lore_4"]:
		var path := _path(map, entry, _ud.marker(n).global_position)
		if path.is_empty() or path[path.size() - 1].distance_to(_ud.marker(n).global_position) > 2.5:
			wide.append("%s (ends %s)" % [n, (path[path.size() - 1] - _ud.global_position).snapped(Vector3.ONE * 0.1) if not path.is_empty() else "-"])
	_check(wide.is_empty(), "wide enough for a party: a %.1f m wide body reaches all three bosses and the lab%s" % [PARTY_RADIUS * 2.0, "" if wide.is_empty() else " BLOCKED %s" % ", ".join(wide)])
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


# ------------------------------------------------------------------ the containment hall

func _hall() -> void:
	print("[underdeep] ---- the containment hall")
	var m := _ud.marker("BossArena_Warden")
	var ex: Dictionary = m.get_meta("extras", {})
	var tile := float(ex.get("tile", 0.0))
	var grid := int(ex.get("grid", 0))
	var c := m.global_position
	var space := _ud.get_world_3d().direct_space_state
	var open := 0
	for i in grid:
		for j in grid:
			var p := c + Vector3(tile * (i - (grid - 1) * 0.5), 0.0, tile * (j - (grid - 1) * 0.5))
			var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 3.0, p + Vector3.DOWN * 2.0, 1))
			var sp := PhysicsShapeQueryParameters3D.new()
			var s := SphereShape3D.new()
			s.radius = 0.8
			sp.shape = s
			sp.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * 1.0)
			sp.collision_mask = 1
			if not down.is_empty() and absf(down.position.y - c.y) < 0.2 and space.intersect_shape(sp, 1).is_empty():
				open += 1
	var span := 0.0
	for d in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(c + Vector3.UP * 1.5, c + Vector3.UP * 1.5 + d * 40.0, 1))
		span += (h.position - c - Vector3.UP * 1.5).length() if not h.is_empty() else 40.0
	_check(grid == 6 and is_equal_approx(tile, 4.0) and open == grid * grid and absf(span * 0.5 - 24.0) < 1.5,
		"K-7's containment hall: %.0f m across, all %d of its %d x %d grate tiles open floor" % [span * 0.5, open, grid, grid])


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
			if String(h.collider.get_parent().name).begins_with("UD_Nest_Pillar_"):
				pillars[String(h.collider.get_parent().name)] = true
			from = h.position + d * 0.6
	walls.sort()
	var med: float = walls[walls.size() / 2] if not walls.is_empty() else 0.0
	_check(walls.size() >= 56 and med > 18.0 and med < 22.5, "The Maw's arena is %.0f m across (median radius %.1f m, %d of 72 rays to the wall)" % [med * 2.0, med, walls.size()])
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
	_check(blocked == 0, "its middle (18 m) is clear floor for dodging (%d blocked spots)" % blocked)
	var objs := _ud.find_children("UD_Nest_Pillar_*", "MeshInstance3D", true, false).filter(func(n: Node) -> bool: return not String(n.name).contains("Resin"))
	_check(objs.size() == 8 and pillars.size() == 8, "eight pillars round it for line of sight, each its own object (%d objects, %d seen from the middle)" % [objs.size(), pillars.size()])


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


# ------------------------------------------------------------------ in the game

func _in_game() -> void:
	print("[underdeep] ---- in the game: the instance")
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(_scene)
	current_scene = _scene
	for i in 30:
		await physics_frame
	QuestLog.instance().reset()
	_player = _scene.get_node("TestPlayer3D")
	QuestLog.instance().grant(PlayerStats.xp_for_level(13), 0)
	await _frames(5)
	var portal := _scene.find_child("UnderdeepPortal", true, false) as DungeonPortal
	_check(portal != null, "a portal at Hale's seal at the back of The Breach")
	if portal == null:
		return
	_player.global_position = portal.global_position + (-portal.global_basis.z) * 1.2 + Vector3.UP * 0.2
	await _frames(10)
	var sun := _scene.get_node("Sun") as Node3D
	_check(Interaction.instance().nearest_in_range() == portal, "F at the seal picks the portal")
	portal.interact()
	await _frames(2)
	var screen := get_first_node_in_group(&"loading_screen") as LoadingScreen
	var sub := screen.find_child("Subtitle", true, false) as Label if screen else null
	_check(screen != null and screen.title == "The Underdeep" and sub != null and sub.text.contains("12-14"),
		"the loading screen: %s, \"%s\"" % [screen.title if screen else "-", sub.text if sub else "-"])
	_ud = await _wait_inside()
	if _ud == null:
		_check(false, "the instance loaded and the player is in it")
		return
	await _frames(90)
	var atmo := get_first_node_in_group(&"atmosphere")
	_check(_player.global_position.distance_to(_ud.marker("DungeonEntrance").global_position) < 3.0 and not sun.visible and _ud.inside
		and float(atmo.get("cave_blend")) > 0.5 and _ud.global_position == Underdeep.ORIGIN,
		"in: the player at the dungeon's entrance (%.1f m), the sun off (%s), underground (cave blend %.2f)" % [
			_player.global_position.distance_to(_ud.marker("DungeonEntrance").global_position), not sun.visible, float(atmo.get("cave_blend"))])
	var mobs := _ud.mobs()
	var own_map := mobs.all(func(e: EnemyDrone) -> bool: return e.nav_map() == _ud.nav_map()) and _ud.nav_map() != _ud.get_world_3d().navigation_map
	var probe := NavigationServer3D.map_get_closest_point(_ud.nav_map(), _ud.marker("BossArena_Maw").global_position)
	_check(own_map and probe.distance_to(_ud.marker("BossArena_Maw").global_position) < 1.5,
		"the instance's own navigation map: every one of its %d mobs paths on it, and it reaches The Nest" % mobs.size())
	var s1 := Underdeep.scaling(1)
	var s5 := Underdeep.scaling(5)
	_check(s1 == Vector2.ONE and _ud.party_size == 1 and is_equal_approx(s5.x, 5.0) and is_equal_approx(s5.y, 2.0),
		"party scaling: solo x%.1f health / x%.1f damage (this instance: a party of %d), five x%.1f / x%.1f" % [s1.x, s1.y, _ud.party_size, s5.x, s5.y])
	_sizing()
	await _rescale()
	var lore := _ud.find_children("Inspect_Lore_*", "Node3D", true, false)
	_check(lore.size() == 6, "its six lore pickups are there to read (%d)" % lore.size())
	_fortify()
	await _guidance()
	await _telegraphs()
	await _mobs()
	await _warden()
	await _matron()
	await _maw()
	await _chests()
	await _reset_run()


## Waits for the instance to be built and the player in it.
## The tuning: each boss's (and two packs': a trash pack's, an elite's) health sized for five, over what a party of five does to it
## (PARTY_DPS), lands in its KILL_TIME window -- and alone (this instance is solo), over SOLO_DPS, in SOLO_TIME.
func _sizing() -> void:
	var s5 := Underdeep.scaling(5)
	var rows := PackedStringArray()
	var bad := PackedStringArray()
	var health := {}
	for b: String in BOSSES:
		health[b] = _first(b).max_health
	for pk in [["pack", 6], ["elite_pack", 4]]:                  # (verify_party's timed pulls: five Skitters; a Spitter Mother's)
		health[pk[0]] = 0.0
		for e in (_ud.find_child("Pack_%d" % pk[1], true, false) as Node3D).get_children():
			if e is EnemyDrone:
				health[pk[0]] += (e as EnemyDrone).max_health
	for k: String in health:
		var party_t: float = health[k] * s5.x / float(PARTY_DPS[k])
		var w: Vector2 = KILL_TIME[k]
		var ok := party_t >= w.x and party_t <= w.y
		var line := "%s %.0f health for five: %.0f s (%.0f-%.0f)" % [k, health[k] * s5.x, party_t, w.x, w.y]
		if BOSSES.has(k):
			var solo_t: float = health[k] / SOLO_DPS
			ok = ok and solo_t >= SOLO_TIME.x and solo_t <= SOLO_TIME.y
			var b := _first(k)
			line += ", alone %.0f s (its blows %.0f every %.1f s)" % [solo_t, b.attack_damage, b.attack_interval]
		rows.append(line)
		if not ok:
			bad.append(k)
	_check(bad.is_empty(), "sized for a party of five in questing gear and for one alone: %s%s" % ["; ".join(rows), "" if bad.is_empty() else " OUT OF RANGE: " + ", ".join(bad)])


## Scaling follows the party: four more join this solo instance (TestDummies: Party counts them) -- within a tick
## everything not in a fight is sized for five (a wounded mob stays as wounded; its damage too) and the waiting bosses
## with them, a mob already fighting keeps its size until it's out of the fight, then takes it; they leave while a
## boss is in its fight -- the rest go back to solo, the boss keeps its size until its fight is over.
func _rescale() -> void:
	print("[underdeep] ---- the party's size changes inside")
	var s5 := Underdeep.scaling(5)
	var idle := (_ud.find_child("Pack_6", true, false) as Node3D).get_child(0) as EnemyDrone      # (five Skitters, far in)
	var pack1: Array = (_ud.find_child("Pack_1", true, false) as Node3D).get_children().filter(func(n: Node) -> bool: return n is EnemyDrone)
	var fighter := pack1[0] as EnemyDrone
	var f := _ud.encounters["warden"] as BossEncounter
	var boss := f.boss
	idle.health = idle.max_health * 0.5
	var base := [idle.max_health, idle.attack_damage, fighter.max_health, boss.max_health, boss.attack_damage]
	var was := _player.global_position
	_put_player(_ud.marker("TrashPack_1").global_position + Vector3(0.0, 0.0, 4.0))         # (the Skitter fights you at its pack)
	fighter._enter_aggro(_player)
	await _frames(5)
	var at := _ud.marker("DungeonEntrance").global_position
	for i in 4:
		_dummy(at + Vector3(i * 0.8 - 1.2, 0.0, -2.0))
	await _frames(int(Underdeep.SCALE_TICK * 60) + 10)
	var a_ok := _ud.party_size == 5 and is_equal_approx(idle.max_health, base[0] * s5.x) and is_equal_approx(idle.health / idle.max_health, 0.5) 		and is_equal_approx(idle.attack_damage, base[1] * s5.y) and is_equal_approx(fighter.max_health, base[2]) and fighter.state == EnemyDrone.State.AGGRO 		and is_equal_approx(boss.max_health, base[3] * s5.x) and is_equal_approx(boss.attack_damage, base[4] * s5.y)
	if not a_ok:
		print("[underdeep]     the fighter: state %d, %.0f health; K-7 %.0f / %.1f" % [fighter.state, fighter.max_health, boss.max_health, boss.attack_damage])
	_check(a_ok and _chat_has("sized for a party of 5"), "four join: sized for a party of %d -- an idle Skitter %.0f -> %.0f health (still half: %.0f), its blows %.1f -> %.1f; K-7 waiting %.0f -> %.0f; the Skitter fighting you keeps %.0f" % [
		_ud.party_size, base[0], idle.max_health, idle.health, base[1], idle.attack_damage, base[3], boss.max_health, fighter.max_health])
	_put_player(was)
	for e in pack1:
		(e as EnemyDrone)._enter_returning()
	var home := await _frames_until(func() -> bool: return fighter.state == EnemyDrone.State.IDLE, 60 * 30)
	await _frames(int(Underdeep.SCALE_TICK * 60) + 10)
	_check(home and is_equal_approx(fighter.max_health, base[2] * s5.x), "out of its fight (home, %s), the Skitter takes the new size: %.0f -> %.0f health" % [home, base[2], fighter.max_health])
	# they leave while K-7 is in its fight (its own logic held still: nobody's really fighting it)
	f.process_mode = Node.PROCESS_MODE_DISABLED
	f.stage = BossEncounter.Stage.FIGHTING
	_free_dummies()
	await _frames(int(Underdeep.SCALE_TICK * 60) + 10)
	var b_ok := _ud.party_size == 1 and is_equal_approx(idle.max_health, base[0]) and is_equal_approx(fighter.max_health, base[2]) 		and is_equal_approx(boss.max_health, base[3] * s5.x)
	var mid := boss.max_health
	f.stage = BossEncounter.Stage.WAITING
	f.process_mode = Node.PROCESS_MODE_INHERIT
	await _frames(int(Underdeep.SCALE_TICK * 60) + 10)
	_check(b_ok and is_equal_approx(boss.max_health, base[3]) and _chat_has("sized for a party of 1"),
		"they leave mid-fight: back to solo (the Skitters %.0f, %.0f health) but K-7 keeps its size in its fight (%.0f), and takes solo once it's over (%.0f)" % [
		idle.max_health, fighter.max_health, mid, boss.max_health])
	idle.health = idle.max_health


func _wait_inside() -> Underdeep:
	for i in 900:
		await physics_frame
		var u := get_first_node_in_group(&"underdeep") as Underdeep
		if u and u.is_prepared and u.inside and get_first_node_in_group(&"loading_screen") == null:
			return u
	return null


# ------------------------------------------------------------------ finding the way

func _guidance() -> void:
	print("[underdeep] ---- in the game: the way through (objectives, doors, the map)")
	await _frames(15)
	var lines: PackedStringArray = _scene.get_node("QuestHud").call("tracker_lines")
	_check(lines.has("THE UNDERDEEP") and lines.has("  Defeat Containment Warden K-7  0/1") and lines.has("  Defeat the Brood Matron (optional)  0/1")
		and lines.has("  Defeat The Maw  0/1") and lines.has("  " + String(Underdeep.OBJECTIVES[0][3])),
		"the quest tracker leads with the dungeon's objectives and where the next one is: %s" % " | ".join(lines.slice(0, 7)))
	_check(_chat_has("Objective: Defeat Containment Warden K-7"), "coming in, chat says what to do first")
	# the shutter: shut, and it says why -- over it, as a tooltip, and when you walk into it
	var sh := _ud.shutter
	_put_player(_open_point(sh.global_position, 1.4))
	await _frames(10)
	var tip := SealTooltip.instance(self)
	await _frames(1)
	tip.point(sh, true)
	var tip_ok := tip.panel.visible and tip.title.text == "Sealed" and tip.body.text.contains("Defeat Containment Warden K-7")
	tip.point(sh, false)
	tip_ok = tip_ok and not tip.panel.visible
	_check(sh.closed and sh.label.visible and sh.label.text.begins_with("SEALED") and sh.label.text.contains("Defeat Containment Warden K-7")
		and tip_ok and _chat_has("Sealed. Defeat Containment Warden K-7 to open it."),
		"the quarantine shutter says why it's shut -- '%s' over it, the same in its tooltip, and in chat when you walk into it" % sh.label.text.replace("\n", ": "))
	var door_texts := PackedStringArray()
	for f: BossEncounter in _ud.encounters.values():
		if f.seals[0].lock_text.contains(f.display_name()):
			door_texts.append(f.seals[0].lock_text)
	_check(door_texts.size() == 3, "each arena door says it's sealed while its fight is on: %s" % " / ".join(door_texts))
	# the corners of K-7's square hall count as in the fight
	var wf := _ud.encounters["warden"] as WardenK7Fight
	var half := wf.tile * wf.grid * 0.5 - 0.8
	var corners := [Vector3(half, 0, half), Vector3(-half, 0, half), Vector3(half, 0, -half), Vector3(-half, 0, -half)]
	var back := _player.global_position
	var in_corners := 0
	for o in corners:                          # the fight's own check (in_arena), with you standing there
		_player.global_position = wf.arena_center + o + Vector3.UP * 0.1
		if wf.in_arena().has(_player):
			in_corners += 1
	_player.global_position = back
	_check(in_corners == 4 and not wf.covers(wf.arena_center + Vector3(half + 6.0, 0, 0)),
		"K-7's hall is square: standing in any of its corners keeps you in the fight (%d of 4; it used to reset it)" % in_corners)
	# the map
	var nm := load(Underdeep.NAV) as NavigationMesh
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for v in nm.get_vertices():
		lo = lo.min(Vector2(v.x, v.z))
		hi = hi.max(Vector2(v.x, v.z))
	var rect_ok := Underdeep.MAP_RECT.has_point(lo) and Underdeep.MAP_RECT.has_point(hi) and Underdeep.MAP_RECT.size.x - (hi.x - lo.x) < 24.0
	var tex := MapMarkers.dungeon_texture()
	_check(MapMarkers.dungeon(self) == _ud and tex != null and rect_ok
		and absf(tex.get_width() / float(tex.get_height()) - Underdeep.MAP_RECT.size.x / Underdeep.MAP_RECT.size.y) < 0.02,
		"the dungeon's map: its image (%s) covers its whole floor plan (MAP_RECT matches the navmesh)" % (str(tex.get_size()) if tex else "missing"))
	var main: PackedVector3Array = _ud.route.get("main", PackedVector3Array())
	var near_w := false
	for q in main:
		near_w = near_w or q.distance_to(wf.arena_center) < 4.0
	var mat_r: PackedVector3Array = _ud.route.get("matron", PackedVector3Array())
	_check(main.size() > 10 and main[0].distance_to(_ud.marker("DungeonEntrance").global_position) < 3.0 and near_w
		and main[main.size() - 1].distance_to(_ud.boss_spot("maw")) < 3.0 and mat_r.size() > 2
		and mat_r[mat_r.size() - 1].distance_to(_ud.boss_spot("matron")) < 3.0,
		"the route through it: entrance -> K-7's hall -> the shutter -> The Nest (%d points), and the branch to the Brood Matron" % main.size())
	var marks := MapMarkers.dungeon_marks(_ud)
	var bosses := marks.filter(func(m: Dictionary) -> bool: return m.kind == "boss")
	var sealed := marks.filter(func(m: Dictionary) -> bool: return m.kind == "seal" and m.closed)
	var minimap := _scene.get_node("Minimap")
	await _frames(40)
	var zm := _scene.get_node("ZoneMap") as ZoneMap
	zm.toggle()
	await _frames(3)
	var title := UIWindow.of(zm.panel).title_label.text
	zm.close()
	_check(bosses.size() == 3 and sealed.size() == 1 and (minimap.get("_location") as Label).text == "The Underdeep" and bool(minimap.get("_in_dungeon"))
		and title.begins_with("THE UNDERDEEP"),
		"the minimap and the map window (%s) show the dungeon: its three bosses, the one sealed door, the route, you" % title)


## Telegraphs lie on the floor under them -- not on whoever stands there (the player's capsule is on the world layer:
## a ray from above used to land on their head) -- and follow slopes.
func _telegraphs() -> void:
	print("[underdeep] ---- telegraphs on the floor")
	_put_player(_ud.marker("DungeonEntrance").global_position + Vector3.UP * 0.1)
	await _frames(20)
	var feet := _player.global_position
	var t := Telegraph.circle(_ud, feet, 2.0, 1.0)
	var decals := t.find_children("*", "Decal", false, false)
	_check(absf(t.global_position.y - feet.y) < 0.3 and decals.size() >= 3 and t.contains(feet),
		"a circle cast at your feet lies on the floor (%.2f m from your feet, not %.1f m up at your head), drawn as %d ground decals" % [
			t.global_position.y - feet.y, PLAYER_HEIGHT, decals.size()])
	t.queue_free()
	var g := FireGrenade.throw(_ud, feet + Vector3(0, 2.5, 3.0), feet, 3.2, 1.4, 1.0, "Test", null, Color(1.0, 0.45, 0.1))
	var ring := g.get("_ring") as Telegraph
	_check(absf(g.global_position.y - feet.y) < 0.3 and ring != null and absf(ring.global_position.y - feet.y) < 0.3,
		"a Torchman's grenade aimed at you: its ring on the floor under you (%.2f m), not on your head" % (g.global_position.y - feet.y))
	g.queue_free()
	if is_instance_valid(ring):
		ring.queue_free()
	# a slope: two route points a few metres apart with the most drop between them
	var main: PackedVector3Array = _ud.route.get("main", PackedVector3Array())
	var a := Vector3.ZERO
	var b := Vector3.ZERO
	for i in main.size():
		for j in range(i + 1, mini(i + 12, main.size())):
			var flat := Vector2(main[j].x - main[i].x, main[j].z - main[i].z).length()
			if flat > 2.0 and flat < 3.6 and absf(main[j].y - main[i].y) > absf(b.y - a.y):
				a = main[i]
				b = main[j]
	var ts := Telegraph.circle(_ud, (a + b) * 0.5, Vector2(b.x - a.x, b.z - a.z).length() * 0.5 + 0.4, 1.0)
	var d := ts.find_children("*", "Decal", false, false)
	var tall := (d[0] as Decal).size.y if not d.is_empty() else 0.0
	var fa := Telegraph.floor_point(ts, a)
	var fb := Telegraph.floor_point(ts, b)
	_check(absf(fb.y - fa.y) > 0.4 and tall >= absf(fb.y - fa.y) and ts.contains(fa) and ts.contains(fb),
		"on a slope (%.1f m of drop across it) the decal's box reaches the floor at both edges (%.1f m tall), and both count as inside" % [absf(fb.y - fa.y), tall])
	ts.queue_free()
	await _frames(2)


# ------------------------------------------------------------------ mobs

func _mobs() -> void:
	print("[underdeep] ---- in the game: trash and elites")
	var by_type := {}
	for e in _ud.mobs():
		by_type[e.enemy_type] = int(by_type.get(e.enemy_type, 0)) + 1
	var missing := (TRASH + ELITES + BOSSES + ["ud_egg_sac"]).filter(func(t: String) -> bool: return not by_type.has(t))
	_check(missing.is_empty() and int(by_type.get("ud_egg_sac", 0)) == 6,
		"every trash and elite type is in its pack, the three bosses in their arenas, the Matron's 6 egg sacs: %s%s" % [by_type, "" if missing.is_empty() else " MISSING %s" % [missing]])
	var lurkers := _ud.mobs().filter(func(e: EnemyDrone) -> bool: return e.enemy_type == "ud_lurker")
	_check(not lurkers.is_empty() and lurkers.all(func(e: EnemyDrone) -> bool: return e.immune and e.collision_layer == 0 and not e.model().visible),
		"the Lurkers wait burrowed: unseen, untargetable, immune (%d)" % lurkers.size())
	var tags := _ud.mobs().map(func(e: EnemyDrone) -> String:
		var t := e.get_node_or_null("EliteTag") as Label3D
		return "%s=%s" % [e.enemy_type, t.text if t else ""])
	var tag_ok := _ud.mobs().all(func(e: EnemyDrone) -> bool:
		var t := e.get_node_or_null("EliteTag") as Label3D
		if e.enemy_type in BOSSES:
			return t != null and t.text.contains("BOSS") and t.modulate == UIKit.BOSS_TRIM
		if e.enemy_type in ELITES:
			return t != null and t.text.contains("ELITE") and t.modulate == UIKit.ELITE_TRIM
		return t == null)
	_check(tag_ok, "elites wear a silver ELITE tag and bar trim, bosses a gold BOSS one, trash neither")
	# the Lurker's ambush
	var lurker: EnemyDrone = lurkers[0]
	_put_player(_open_point(lurker.global_position, 3.0))
	var tele := (await _wait_telegraph(Telegraph.Shape.CIRCLE, lurker.global_position, 8.0, 60)) != null      # (it's freed once it fires)
	await _frames(70)
	_check(tele and not lurker.immune and lurker.model().visible and lurker.collision_layer == EnemyDrone.ENEMY_LAYER and lurker.state == EnemyDrone.State.AGGRO,
		"a Lurker erupts under whoever walks over it: a ripple telegraph, then it's up and fighting")
	await _clear_around(lurker.global_position, 14.0)
	# the Carapace Guard's frontal block
	var guard := _first("ud_carapace_guard")
	_put_player(guard.global_position + (-guard.global_basis.z) * 5.0)
	await _frames(3)
	guard.health = guard.max_health
	var front_from := guard.global_position + (-guard.global_basis.z) * 3.0
	var back_from := guard.global_position + guard.global_basis.z * 3.0
	var hit_from := func(at: Vector3) -> float:
		var src := Node3D.new()
		_scene.add_child(src)
		src.global_position = at
		var before := guard.health
		guard.take_damage(100.0, false, src)
		src.queue_free()
		return before - guard.health
	var front: float = hit_from.call(front_from)
	var back: float = hit_from.call(back_from)
	_check(front < back * 0.35 and back >= 99.0 and guard.turn_rate < EnemyDrone.TURN_RATE * 0.5,
		"a Carapace Guard's shell blocks a hit from the front (%.0f of 100 lands) but not from behind (%.0f); it turns slowly" % [front, back])
	await _clear_around(guard.global_position, 12.0)
	# the Ravager's line charge
	var rav := _first("ud_ravager")
	_put_player(_open_point(rav.global_position, 9.0))
	await _frames(5)
	rav.elite_mechanic.set("_cd", 0.0)
	var start := rav.global_position
	var line_t := (await _wait_telegraph(Telegraph.Shape.LINE, start, 6.0, 240)) != null
	await _frames(160)
	_check(line_t and rav.global_position.distance_to(start) > 4.0,
		"a Ravager marks a line to the weakest of you and charges down it (moved %.1f m)" % rav.global_position.distance_to(start))
	await _clear_around(rav.global_position, 16.0)
	# the Spitter Mother's acid rain
	var mother := _first("ud_spitter_mother")
	_put_player(_open_point(mother.global_position, 7.0))
	await _frames(5)
	mother.elite_mechanic.set("_cd", 0.0)
	await _frames(20)
	var acid := get_nodes_in_group(&"telegraph").filter(func(t: Telegraph) -> bool: return t.color == Telegraph.ACID and t.global_position.distance_to(_player.global_position) < 9.0)
	await _frames(150)
	var burned := (_player.get("abilities") as AbilitySystem).has_debuff("poison")
	_check(acid.size() >= 3 and burned, "a Spitter Mother rains acid: %d circles round you fill and land (Acid Burn on you: %s)" % [acid.size(), burned])
	await _clear_around(mother.global_position, 16.0)
	_fortify()


# ------------------------------------------------------------------ Containment Warden K-7

func _warden() -> void:
	print("[underdeep] ---- Boss 1: Containment Warden K-7")
	var f := _ud.encounters["warden"] as WardenK7Fight
	var boss := f.boss
	var c := f.arena_center
	await _clear_around(_ud.marker("TrashPack_1").global_position, 30.0)
	_check(f.seals[0] != null and not f.seals[0].closed and _ud.shutter.closed, "the hall's seal stands open; the quarantine shutter down the corridor is shut")
	_put_player(c + Vector3(0.0, 0.0, 7.0))
	await _frames(20)
	var bar := BossBar.instance(self)
	_check(bar.intro_text() == "Containment Warden K-7", "walking in: the intro card (%s)" % bar.intro_text())
	boss.take_damage(1.0, false, _player)
	await _frames(5)
	_hold(f, ["_sweep_cd", "_lock_cd", "_drone_cd", "_purge_cd"])
	_check(f.stage == BossEncounter.Stage.FIGHTING and f.seals[0].closed and bar.shown and bar.boss_name == "Containment Warden K-7"
		and bar.find_child("Phase_30", true, false) != null, "the pull: the seal closes behind you, the boss bar shows (a marker at 30%)")
	# Quarantine Sweep: a dummy on the floor is swept, one in the air (a jump) isn't
	var on_floor := _dummy(c + Vector3(6.0, 0.0, 0.0))
	var in_air := _dummy(c + Vector3(-6.0, 0.9, 0.0))
	f.set("_sweep_cd", 0.0)
	var warn := await _frames_until(func() -> bool: return bar.warning_text().contains("SWEEP"), 30)
	var line_t := get_nodes_in_group(&"telegraph").filter(func(t: Telegraph) -> bool: return t.shape == Telegraph.Shape.LINE)
	await _frames(30)
	var filling: float = line_t[0].fraction() if not line_t.is_empty() and is_instance_valid(line_t[0]) else 0.0
	await _frames(int((WardenK7Fight.SWEEP_WIND + WardenK7Fight.SWEEP_TIME) * 60) + 20)
	_check(warn and not line_t.is_empty() and filling > 0.05 and filling < 0.95 and on_floor.hits.has("Quarantine Sweep") and not in_air.hits.has("Quarantine Sweep")
		and int(f.counts.get("sweep_jumped", 0)) >= 1,
		"Quarantine Sweep: the raid warning, a line filling (%.0f%% half a second in), then the beam turns round the hall -- it hits the one on the floor, the one in the air clears it" % [filling * 100.0])
	_free_dummies()
	_fortify()
	# Lockdown Field
	var caged := _dummy(c + Vector3(3.0, 0.0, -3.0))
	f.set("_lock_cd", 0.0)
	await _frames(3)
	var rings := get_nodes_in_group(&"telegraph").filter(func(t: Telegraph) -> bool: return t.color == Telegraph.ENERGY)
	await _frames(int(WardenK7Fight.LOCK_WIND * 60) + 10)
	_check(rings.size() >= 3 and caged.hits.has("Lockdown Field") and int(f.counts.get("caged", 0)) >= 1 and _ud.find_child("LockdownCage", true, false) != null,
		"Lockdown Field: %d marked zones fill, then close into energy cages round whoever stayed in them" % rings.size())
	_free_dummies()
	_fortify()
	# Repair Drones
	boss.health = boss.max_health * 0.6
	f.set("_drone_cd", 0.0)
	await _frames(3)
	var drones := f.drones.duplicate()
	# each flies to its spot and finishes a 3 s beam (up to 14 s: the nav map syncs on its own thread, so a busy machine
	# can hand a drone its first path a little late)
	await _frames_until(func() -> bool: return drones.all(func(d: Variant) -> bool: return is_instance_valid(d) and (d as RepairDrone).beams > 0), 60 * 14)
	var beams := drones.map(func(d: Variant) -> int: return (d as RepairDrone).beams if is_instance_valid(d) else 0)
	var healed := boss.health > boss.max_health * 0.6 + 1.0
	var d0: RepairDrone = drones[0]
	await _frames_until(func() -> bool: return d0.is_casting(), 200)
	var interrupted := d0.interrupt_cast(_player)
	for d in drones:
		(d as RepairDrone).take_damage(99999.0, false, _player)
	await _frames(3)
	_check(drones.size() == 2 and healed and interrupted and drones.all(func(d: Variant) -> bool: return not is_instance_valid(d) or (d as RepairDrone).is_dead()),
		"Repair Drones: two drop in and beam the Warden back up (beams %s, %.0f%% -> %.0f%%); a beam can be interrupted, the drones shot down" % [
			beams, 60.0, boss.get_health_fraction() * 100.0])
	# Purge Protocol below 30%
	boss.health = boss.max_health * 0.29
	await _frames(3)
	var vent_dummy := _dummy(f.tiles()[0])          # tile (0, 0): checker vents it first
	var safe_dummy := _dummy(f.tiles()[1])          # tile (0, 1): safe
	f.set("_purge_cd", 0.0)
	await _frames(3)
	var squares := get_nodes_in_group(&"telegraph").filter(func(t: Telegraph) -> bool: return t.shape == Telegraph.Shape.SQUARE)
	var safe := squares.filter(func(t: Telegraph) -> bool: return t.color == Telegraph.SAFE)
	await _frames(int(WardenK7Fight.PURGE_WIND * 60) + 10)
	_check(f.purging and squares.size() == 36 and safe.size() == 18 and vent_dummy.hits.has("Purge Protocol") and not safe_dummy.hits.has("Purge Protocol"),
		"Purge Protocol below 30%%: the grates vent in a pattern -- %d tiles, %d marked safe; steam hits the one on a vent, not the one on a safe grate" % [squares.size(), safe.size()])
	_free_dummies()
	_hold(f, ["_sweep_cd", "_lock_cd", "_drone_cd", "_purge_cd"])
	# the kill
	await _kill(boss)
	await _frames(10)
	var corpse := _corpse("Boss_ud_warden_k7")
	_check(f.stage == BossEncounter.Stage.DEFEATED and not f.seals[0].closed and not _ud.shutter.closed and not bar.shown,
		"K-7 falls: the seal opens, the boss bar goes, the quarantine shutter down the corridor opens")
	var sound := _ud.shutter.find_child("SealSound_Open", true, false) != null
	var unlocking := _ud.shutter.opening()
	_put_player(_ud.shutter.global_position + _ud.shutter.global_basis.z * 4.0)
	await _frames(5)
	var flash := _ud.shutter.label.visible and _ud.shutter.label.text == "UNSEALED"
	await _frames(90)
	_check(_ud.shutter.unlocks == 1 and sound and unlocking and flash and _ud.shutter.wall_gone() and _chat_has("The quarantine shutter grinds open"),
		"the shutter visibly unlocks and opens: green, then down into the floor with its sound, UNSEALED over it, the story line in chat")
	var lines: PackedStringArray = _scene.get_node("QuestHud").call("tracker_lines")
	_check(lines.has("  Defeat Containment Warden K-7  1/1") and lines.has("  Defeat The Maw  0/1") and lines.has("  " + String(Underdeep.OBJECTIVES[2][3])),
		"the tracker ticks K-7 off (1/1) and points on to The Maw: %s" % " | ".join(lines.slice(0, 6)))
	_check_loot(corpse, "ud_warden_k7")
	_fortify()


# ------------------------------------------------------------------ the Brood Matron

func _matron() -> void:
	print("[underdeep] ---- Boss 2: The Brood Matron")
	var f := _ud.encounters["matron"] as BroodMatronFight
	var boss := f.boss
	var c := f.arena_center
	for k in range(3, 7):
		await _clear_around(_ud.marker("TrashPack_%d" % k).global_position, 14.0)
	_put_player(c + (_ud.marker("ArenaDoor_Matron").global_position - c).normalized() * 6.0)
	await _frames(20)
	var bar := BossBar.instance(self)
	_check(bar.intro_text() == "Brood Matron" or bar.intro_text() == boss.enemy_name, "walking in: the intro card (%s)" % bar.intro_text())
	boss.take_damage(1.0, false, _player)
	await _frames(5)
	_hold(f, ["_sac_cd", "_spray_cd", "_tunnel_cd"])
	_check(f.stage == BossEncounter.Stage.FIGHTING and f.seals[0].closed and bar.shown and f.intact_sacs().size() == 6,
		"the pull: the cavern's resin seal grows shut, the boss bar shows; her 6 egg sacs round the walls")
	# egg sacs: one called (solo) and burst in time (Frenzy); the next one left to hatch
	var interval := boss.attack_interval
	var called := await _call_sacs(f)
	var emoted := _chat_has("egg sacs begin to pulse")
	var first_n := called.size()
	for s in called:
		(s as EnemyDrone).take_damage(99999.0, false, _player)
	await _frames(5)
	called = await _call_sacs(f)
	await _frames(int(BroodMatronFight.SAC_HATCH * 60) + 20)
	var hatchlings := _ud.mobs().filter(func(e: EnemyDrone) -> bool: return e.enemy_type == "ud_skitter_hatchling")
	_check(first_n == 1 and f.sac_call() == 1 and emoted and f.frenzy == 1 and boss.attack_interval < interval * 0.9 and f.hatched == 1
		and hatchlings.size() == BroodMatronFight.HATCH_COUNT,
		"Egg Sacs: she calls one (solo; emote, a ring fills round it) -- burst in time: Frenzy x%d (attacks every %.1f s, was %.1f); the next, left alone, hatches %d Skitters" % [
			f.frenzy, boss.attack_interval, interval, hatchlings.size()])
	for h in hatchlings:
		(h as EnemyDrone).take_damage(99999.0, false, _player)
	_fortify()
	# Acid Spray: a cone in front of her
	await _frames(10)
	var tgt := boss.current_target()
	var ahead := boss.global_position + (tgt.global_position - boss.global_position).normalized() * 6.0 if tgt else c
	var sprayed := _dummy(Vector3(ahead.x, c.y, ahead.z))
	f.set("_spray_cd", 0.0)
	await _frames(3)
	var cones := get_nodes_in_group(&"telegraph").filter(func(t: Telegraph) -> bool: return t.shape == Telegraph.Shape.CONE)
	await _frames(int(BroodMatronFight.SPRAY_WIND * 60) + 10)
	_check(cones.size() == 1 and sprayed.hits.has("Acid Spray"), "Acid Spray: a cone in front of her fills, then acid hits whoever is in it")
	_free_dummies()
	_fortify()
	# Brood Tunnel
	f.set("_tunnel_cd", 0.0)
	await _frames(56)
	var under := boss.immune and not boss.model().visible
	await _frames(14)
	var exit_ring := get_nodes_in_group(&"telegraph").filter(func(t: Telegraph) -> bool: return t.shape == Telegraph.Shape.CIRCLE and is_equal_approx(t.radius, BroodMatronFight.TUNNEL_RADIUS))
	var exit_at: Vector3 = exit_ring[0].global_position if not exit_ring.is_empty() else Vector3.INF
	await _frames(int(BroodMatronFight.TUNNEL_WIND * 60) + 30)
	var pools: Array = f.get("_zones")
	_check(under and exit_ring.size() == 1 and Vector2(boss.global_position.x - exit_at.x, boss.global_position.z - exit_at.z).length() < 3.0
		and not boss.immune and boss.model().visible and pools.size() >= 1,
		"Brood Tunnel: she burrows, a circle marks where she'll come up, she bursts out there and leaves a pool of acid")
	_fortify()
	# a wipe resets the fight
	_put_player(_ud.marker("DungeonEntrance").global_position)
	await _frames(20)
	_check(f.stage == BossEncounter.Stage.WAITING and not f.seals[0].closed and not bar.shown and f.intact_sacs().size() == 6,
		"a wipe (nobody left in the cavern): the seal opens, the bar goes, her egg sacs are back (%d)" % f.intact_sacs().size())
	await _frames(60 * 6)
	_check(boss.get_health_fraction() > 0.99, "...and she's back to full health (%.0f%%)" % (boss.get_health_fraction() * 100.0))
	# the kill
	_put_player(c + Vector3(0.0, 0.0, 6.0))
	await _frames(20)
	boss.take_damage(1.0, false, _player)
	await _frames(5)
	_hold(f, ["_sac_cd", "_spray_cd", "_tunnel_cd"])
	await _kill(boss)
	await _frames(10)
	_check(f.stage == BossEncounter.Stage.DEFEATED and not f.seals[0].closed, "the Brood Matron dies: the seal peels back")
	_check_loot(_corpse("Boss_ud_brood_matron"), "ud_brood_matron")
	_fortify()


# ------------------------------------------------------------------ The Maw

func _maw() -> void:
	print("[underdeep] ---- Boss 3: The Maw")
	var ql := QuestLog.instance()
	for id in ["what_the_drones_saw", "the_sealed_tunnel"]:
		ql.set("_quests", _merged(ql.get("_quests"), id, QuestLog.STATE_TURNED_IN))
	ql.accept_quest("into_the_underdeep")
	var f := _ud.encounters["maw"] as MawFight
	var boss := f.boss
	var c := f.arena_center
	for k in range(7, 11):
		await _clear_around(_ud.marker("TrashPack_%d" % k).global_position, 14.0)
	_check(f.pillars.size() == 8 and f.pillars.all(func(p: Array) -> bool: return p[2] != null) and f.pillar_uses() >= MawFight.roars_for(SLOW_MAW_FIGHT, SLOW_MAW_FIGHT * 0.25),
		"8 pillars, each with collision; between them they stop %d roars -- a slow solo kill (%.0f s, the last quarter enraged) sees %d" % [
			f.pillar_uses(), SLOW_MAW_FIGHT, MawFight.roars_for(SLOW_MAW_FIGHT, SLOW_MAW_FIGHT * 0.25)])
	_put_player(c + (_ud.marker("ArenaDoor_Maw").global_position - c).normalized() * 9.0)
	await _frames(20)
	var bar := BossBar.instance(self)
	_check(bar.intro_text() == "The Maw", "walking in: the intro card (%s)" % bar.intro_text())
	boss.take_damage(1.0, false, _player)
	await _frames(5)
	_hold(f, ["_roar_cd", "_burrow_cd", "_charge_cd", "_bite_cd"])
	_check(f.stage == BossEncounter.Stage.FIGHTING and f.seals[0].closed and bar.shown and bar.find_child("Phase_50", true, false) != null
		and bar.find_child("Phase_25", true, false) != null, "the pull: the Nest seals behind you, the boss bar shows (markers at 50% and 25%)")
	# Devouring Roar: hiding behind a pillar protects (and cracks it), standing in the open doesn't
	f.set("_roar_cd", 0.0)
	await _frames(3)
	var warned := bar.warning_text().contains("DEVOURING ROAR") and _chat_has("The Maw inhales deeply...")
	var safe_spots := get_nodes_in_group(&"telegraph").filter(func(t: Telegraph) -> bool: return t.color == Telegraph.SAFE).size()
	var k := _pillar_facing(f, boss)
	var hidden := _dummy(_behind_pillar(f, k, boss))
	var exposed := _dummy(_open_spot(f, boss))
	_hide_player(f, k, boss)
	await _frames(int(MawFight.ROAR_WIND * 60) + 10)
	_check(warned and safe_spots == 8 and not hidden.hits.has("Devouring Roar") and exposed.hits.has("Devouring Roar") and int(f.pillars[k][3]) == 1,
		"Devouring Roar: the warning (\"The Maw inhales deeply...\", %d safe spots marked), then the roar -- the one behind a pillar is spared, the one in the open isn't; the pillar cracks" % safe_spots)
	_fortify()
	# the second roar shatters it; the third finds whoever still hides there
	await _frames(40)
	f.set("_roar_cd", 0.0)
	await _frames(3)
	hidden.global_position = _behind_pillar(f, k, boss)
	_hide_player(f, k, boss)
	await _frames(int(MawFight.ROAR_WIND * 60) + 10)
	var body := f.pillars[k][2] as StaticBody3D
	_check(int(f.pillars[k][3]) == 2 and not (f.pillars[k][0] as MeshInstance3D).visible and body.collision_layer == 0 and not hidden.hits.has("Devouring Roar"),
		"the pillar's second roar shatters it (gone, no collision)")
	_fortify()
	await _frames(40)
	f.set("_roar_cd", 0.0)
	await _frames(3)
	hidden.global_position = _behind_pillar(f, k, boss)
	_hide_player(f, (k + 4) % 8, boss)
	await _frames(int(MawFight.ROAR_WIND * 60) + 10)
	_check(hidden.hits.has("Devouring Roar"), "...and the next roar finds whoever still hides where it stood")
	_free_dummies()
	_fortify()
	_hold(f, ["_roar_cd"])
	# Burrow & Erupt
	await _frames(30)
	f.set("_burrow_cd", 0.0)
	await _frames(50)
	var under := boss.immune and not boss.model().visible
	await _frames(10)
	var erupt := get_nodes_in_group(&"telegraph").filter(func(t: Telegraph) -> bool: return t.shape == Telegraph.Shape.CIRCLE and is_equal_approx(t.radius, MawFight.BURROW_RADIUS))
	await _frames(int(MawFight.BURROW_WIND * 60) + 40)
	_check(under and erupt.size() == 1 and boss.model().visible and int(f.counts.get("erupt", 0)) == 1 and f.pools >= 1,
		"Burrow & Erupt: it goes under, a circle marks where it erupts; it bursts out there and an acid pool stays")
	_fortify()
	# Charge
	await _frames(30)
	var from := boss.global_position
	f.set("_charge_cd", 0.0)
	await _frames(3)
	var lines := get_nodes_in_group(&"telegraph").filter(func(t: Telegraph) -> bool: return t.shape == Telegraph.Shape.LINE)
	await _frames(int(MawFight.CHARGE_WIND * 60) + 60)
	_check(lines.size() == 1 and boss.global_position.distance_to(from) > 4.0 and f.pools >= 2,
		"Charge: a line marked from it through its target, then it runs it (%.0f m) and leaves another pool" % boss.global_position.distance_to(from))
	_fortify()
	# Bite
	await _frames(30)
	_put_player(boss.global_position + (-boss.global_basis.z) * 4.0)
	await _frames(40)
	f.set("_bite_cd", 0.0)
	await _frames_until(func() -> bool: return int(f.counts.get("bite", 0)) >= 1, 120)
	var cones := get_nodes_in_group(&"telegraph").filter(func(t: Telegraph) -> bool: return t.shape == Telegraph.Shape.CONE)
	await _frames(int(MawFight.BITE_WIND * 60) + 10)
	_check(int(f.counts.get("bite", 0)) >= 1 and not cones.is_empty(), "Bite: a cone in front of it fills, then the jaws close")
	_fortify()
	# 50%: the ceiling comes down
	boss.health = boss.max_health * 0.49
	await _frames(10)
	var bar_warn := bar.warning_text()
	await _frames(60 * 4)
	var shadows := get_nodes_in_group(&"telegraph").filter(func(t: Telegraph) -> bool: return t.color == MawFight.SHADOW)
	await _frames(60 * 3)
	_check(f.collapsing and bar_warn.contains("CEILING") and int(f.counts.get("falling_rock", 0)) >= 2 and not shadows.is_empty(),
		"at 50%% the ceiling collapses: falling rocks, each a shadow growing on the floor until it lands (%d so far)" % int(f.counts.get("falling_rock", 0)))
	_fortify()
	# 25%: enraged, roars back to back
	boss.health = boss.max_health * 0.24
	await _frames(10)
	f.set("_roar_cd", 0.0)
	await _frames(3)
	var gap: float = f.get("_roar_cd")
	_check(f.enraged and boss.attack_interval < float(EnemyTypes.get_enemy_data("ud_the_maw").attack_interval) * 0.8 and is_equal_approx(gap, MawFight.ROAR_PAIR_GAP) and is_equal_approx(f.wind(1.0), MawFight.ENRAGE_WIND),
		"at 25%% it enrages: faster telegraphs (x%.1f), faster swings, and the next roar comes %.0f s after this one" % [f.wind(1.0), gap])
	_hide_player(f, (k + 2) % 8, boss)
	await _frames(int(MawFight.ROAR_WIND * MawFight.ENRAGE_WIND * 60) + 10)
	_fortify()
	_hold(f, ["_roar_cd", "_burrow_cd", "_charge_cd", "_bite_cd"])
	f.collapsing = false
	# the kill: loot, the quest, the signal
	await _kill(boss)
	await _frames(20)
	_check(f.stage == BossEncounter.Stage.DEFEATED and not f.seals[0].closed and not bar.shown, "The Maw dies: the Nest's seal opens, the boss bar goes")
	_check_loot(_corpse("Boss_ud_the_maw"), "ud_the_maw")
	var unique := _corpse("Boss_ud_the_maw").items.filter(func(it: Item) -> bool: return it.item_name == "The Maw's Last Tooth")
	_check(unique.size() == 1 and unique[0].slot_type == "augment" and unique[0].rarity == Item.Rarity.PROTOTYPE, "...and its unique trinket, The Maw's Last Tooth (Prototype)")
	_check(ql.get_state("into_the_underdeep") == QuestLog.STATE_TURNED_IN and ql.get_state("up_the_well") == QuestLog.STATE_ACTIVE
		and ql.flags.has("underdeep_maw_slain"),
		"\"Into the Underdeep\" completes on its death (Mira, on the comm) and her follow-up starts: \"Up the Well\" -- the shuttle")
	await _frames(60 * 5)
	_check(_ud.signal_heard and _ud.find_child("Inspect_DeepSignal", true, false) != null and _chat_has("Behind the resin seal"),
		"the final beat: a signal pulses from the sealed resin passage behind the Nest (and can be listened to there)")
	# Up the Well: Milo, at the shuttle
	var milo := "Hangar Tech Milo Reyes"
	ql.record_talk(milo)
	ql.turn_in("up_the_well")
	# (the flight itself and the ceremony are verify_outpost42's)
	var welcome := ql.get_state("a_heros_welcome")
	_check(ql.get_state("up_the_well") == QuestLog.STATE_TURNED_IN and ShuttleTerminal.can_fly_up()
		and (welcome == QuestLog.STATE_ACTIVE or ql.is_available("a_heros_welcome")),
		"\"Up the Well\": Milo at the shuttle -- the flight up to Outpost-42 open, \"A Hero's Welcome\" next (state %d)" % welcome)
	_fortify()


# ------------------------------------------------------------------ chests, reset

func _chests() -> void:
	print("[underdeep] ---- in the game: chests")
	var full := _ud.chests.filter(func(c: LootChest) -> bool: return c.has_loot())
	var c0: LootChest = _ud.chests[0]
	var got := c0.items.size()
	var bag_before := QuestLog.instance().bags.slots.filter(func(s: Variant) -> bool: return s != null).size()
	c0.loot_all()
	await _frames(40)
	var bag_after := QuestLog.instance().bags.slots.filter(func(s: Variant) -> bool: return s != null).size()
	var no_relic := _ud.chests.all(func(c: LootChest) -> bool: return c.items.all(func(it: Item) -> bool: return it.rarity != Item.Rarity.RELIC))
	_check(full.size() == 3 and got >= 1 and bag_after > bag_before and not c0.has_loot() and is_instance_valid(c0) and no_relic,
		"three chests hold loot (no Relics); emptied, the first stays, its lid open (%d items into the bags)" % (bag_after - bag_before))


func _reset_run() -> void:
	print("[underdeep] ---- in the game: out, and back in to a fresh instance")
	var first := _ud
	var exit := _ud.find_child("ExitPortal", true, false) as DungeonPortal
	_put_player(exit.global_position)
	await _frames(10)
	_check(Interaction.instance().nearest_in_range() == exit, "F at the exit picks the way out")
	exit.interact()
	await _frames(10)
	var portal := _scene.find_child("UnderdeepPortal", true, false) as DungeonPortal
	var sun := _scene.get_node("Sun") as Node3D
	_check(_player.global_position.distance_to(portal.global_position) < 3.0 and sun.visible and not is_instance_valid(first),
		"out: back at The Breach's seal (%.1f m), the sky back, the instance gone" % _player.global_position.distance_to(portal.global_position))
	Underdeep.forced_party_size = 3
	portal.interact()
	_ud = await _wait_inside()
	Underdeep.forced_party_size = 0
	if _ud == null:
		_check(false, "back in: a fresh instance")
		return
	var by_type := {}
	for e in _ud.mobs():
		by_type[e.enemy_type] = int(by_type.get(e.enemy_type, 0)) + 1
	var packs_n := 0
	for k in Underdeep.PACKS:
		packs_n += (Underdeep.PACKS[k] as Array).size()
	var trash_n := _ud.mobs().filter(func(e: EnemyDrone) -> bool: return e.get_parent().name.begins_with("Pack_")).size()
	var sk := _first("ud_skitter")
	var solo_hp := float(EnemyTypes.get_enemy_data("ud_skitter").max_health) * (1.0 + (sk.level - 1) * 0.04)
	_check(trash_n == packs_n and BOSSES.all(func(b: String) -> bool: return by_type.has(b)) and _ud.shutter.closed and _ud.chests.all(func(c: LootChest) -> bool: return c.has_loot())
		and _ud.party_size == 3 and absf(sk.max_health - solo_hp * Underdeep.scaling(3).x) < 1.0,
		"back in: a fresh instance -- all %d pack mobs, the three bosses, the shut shutter and full chests again; sized for a party of %d (a Skitter %.0f health, solo %.0f)" % [
			trash_n, _ud.party_size, sk.max_health, solo_hp])
	# dying in here brings you back at the entrance
	_player.call("respawn")
	await _frames(3)
	_check(_player.global_position.distance_to(_ud.marker("DungeonEntrance").global_position) < 2.0, "dying in here brings you back at the dungeon's entrance")
	_scene.queue_free()


# ------------------------------------------------------------------ helpers

func _check_loot(corpse: LootCorpse, boss_type: String) -> void:
	if corpse == null:
		_check(false, "%s left a corpse with its loot" % boss_type)
		return
	var gear := corpse.items.filter(func(it: Item) -> bool: return it.is_gear())
	var tiers := gear.all(func(it: Item) -> bool: return it.rarity == Item.Rarity.RECLAIMED or it.rarity == Item.Rarity.PROTOTYPE)
	var table: Array = (DungeonLoot.table().bosses as Dictionary)[boss_type].items
	var cls := DungeonLoot.looter_class()
	var mine := table.filter(func(e: Dictionary) -> bool: return String(e.get("class", "")) == cls).map(func(e: Dictionary) -> String: return String(e.name))
	var for_me := gear.filter(func(it: Item) -> bool: return mine.has(it.item_name))
	# the table over many kills: never anything but Reclaimed / Prototype
	var never_relic := true
	for i in 60:
		for it: Item in DungeonLoot.boss_roll(boss_type, 14).items:
			never_relic = never_relic and (not it.is_gear() or it.rarity == Item.Rarity.RECLAIMED or it.rarity == Item.Rarity.PROTOTYPE)
	_check(gear.size() >= 2 and tiers and not for_me.is_empty() and never_relic and corpse.credits > 0,
		"its loot: %s (%d Credits) -- Reclaimed / Prototype only (60 more kills: never a Relic), one for a %s" % [
			", ".join(gear.map(func(it: Item) -> String: return "%s [%s]" % [it.item_name, it.get_rarity_id()])), corpse.credits, cls])


func _corpse(boss_name: String) -> LootCorpse:
	return _ud.get_tree().current_scene.find_child("Corpse_" + boss_name, true, false) as LootCorpse


## A spot on the instance's navmesh about `dist` from `from` with a clear line to it (somewhere to stand in a tunnel).
func _open_point(from: Vector3, dist: float) -> Vector3:
	var space := _ud.get_world_3d().direct_space_state
	var best := from
	var best_err := INF
	for i in 24:
		var a := TAU * i / 24.0
		var p := NavigationServer3D.map_get_closest_point(_ud.nav_map(), from + Vector3(cos(a), 0.0, sin(a)) * dist)
		var flat := Vector2(p.x - from.x, p.z - from.z).length()
		var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(from + Vector3.UP * 1.0, p + Vector3.UP * 1.0, 1))
		if h.is_empty() and absf(p.y - from.y) < 1.5 and absf(flat - dist) < best_err:
			best_err = absf(flat - dist)
			best = p
	return best


## Has the Matron call her sacs now; the ones she called.
func _call_sacs(f: BroodMatronFight) -> Array:
	f.set("_sac_cd", 0.0)
	await _frames(3)
	f.set("_sac_cd", 9999.0)
	var ids := (f.get("_hatching") as Dictionary).keys()
	return f.intact_sacs().filter(func(s: EnemyDrone) -> bool: return ids.has(s.get_instance_id()))


func _first(type: String) -> EnemyDrone:
	for e in _ud.mobs():
		if e.enemy_type == type:
			return e
	return null


## The player made tough enough to watch every mechanic land (and healed up).
func _fortify() -> void:
	_player.set("max_health", 100000.0)
	_player.set("health", 100000.0)


func _put_player(at: Vector3) -> void:
	_player.global_position = at + Vector3.UP * 0.2
	_player.set("velocity", Vector3.ZERO)
	_fortify()


func _dummy(at: Vector3) -> TestDummy:
	var d := TestDummy.new()
	d.name = "TestDummy_%d" % _dummies.size()
	_ud.add_child(d)
	d.global_position = at
	d.add_to_group(&"player")
	_dummies.append(d)
	return d


func _free_dummies() -> void:
	for d in _dummies:
		if is_instance_valid(d):
			d.remove_from_group(&"player")
			d.queue_free()
	_dummies.clear()


## Stops a fight's own ability timers (so each check fires one at a time).
func _hold(f: BossEncounter, timers: Array) -> void:
	for t in timers:
		f.set(String(t), 9999.0)


## Kills the mobs round `at` (a pack in the way).
func _clear_around(at: Vector3, radius: float) -> void:
	for e in _ud.mobs():
		if e.enemy_type in BOSSES or e.enemy_type == "ud_egg_sac":
			continue
		if e.global_position.distance_to(at) <= radius:
			e.immune = false
			e.take_damage(999999.0, false, _player)
	await _frames(5)
	_fortify()


func _kill(boss: EnemyDrone) -> void:
	boss.immune = false
	boss.take_damage(boss.health + 10.0, false, _player)
	await _frames(3)


func _wait_telegraph(shape: Telegraph.Shape, near: Vector3, within: float, frames: int) -> Telegraph:
	for i in frames:
		await physics_frame
		for t in get_nodes_in_group(&"telegraph"):
			if (t as Telegraph).shape == shape and (t as Telegraph).global_position.distance_to(near) <= within:
				return t as Telegraph
	return null


## The pillar between the boss and the arena's far side nearest its front (one to hide behind).
func _pillar_facing(f: MawFight, boss: EnemyDrone) -> int:
	var best := 0
	var best_d := INF
	for k in f.pillars.size():
		var mi := f.pillars[k][0] as MeshInstance3D
		var d := (mi.global_transform * mi.get_aabb().get_center()).distance_to(boss.global_position)
		if d < best_d:
			best_d = d
			best = k
	return best


## A spot in pillar k's shadow, seen from the boss.
func _behind_pillar(f: MawFight, k: int, boss: EnemyDrone) -> Vector3:
	var mi := f.pillars[k][0] as MeshInstance3D
	var c := mi.global_transform * mi.get_aabb().get_center()
	var away := c - boss.global_position
	away.y = 0.0
	return Vector3(c.x, f.arena_center.y, c.z) + away.normalized() * 3.0


## Somewhere in the open: on the boss's side of the arena, away from every pillar.
func _open_spot(f: MawFight, boss: EnemyDrone) -> Vector3:
	var to_c := f.arena_center - boss.global_position
	to_c.y = 0.0
	var p := boss.global_position + to_c.normalized() * 5.0 if to_c.length() > 1.0 else f.arena_center + Vector3(5.0, 0.0, 0.0)
	return Vector3(p.x, f.arena_center.y, p.z)


func _hide_player(f: MawFight, k: int, boss: EnemyDrone) -> void:
	_put_player(_behind_pillar(f, k, boss) + Vector3(0.0, 0.0, 0.0))


func _merged(q: Dictionary, id: String, state: int) -> Dictionary:
	q[id] = {"state": state, "progress": 0}
	return q


func _chat_has(text: String) -> bool:
	return Chat.instance().history.any(func(m: Dictionary) -> bool: return String(m.get("text", "")).contains(text))


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _frames_until(cond: Callable, limit: int) -> bool:
	for i in limit:
		if cond.call():
			return true
		await physics_frame
	return cond.call()


func _check(cond: bool, what: String) -> void:
	print("[underdeep]   %s %s" % ["ok  " if cond else "FAIL", what])
	_ok = _ok and cond
