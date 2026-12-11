extends SceneTree
## World integrity audit: holes, floating props, navmesh holes and dead-end doors and stairs, measured with rays
## (docs/OUTPOST42.md "World integrity"). Three worlds:
##   city      Outpost-42: every chunk (tools/bake_o42_nav.gd's way), its baked navmesh (city/nav.res)
##   ashfall   Ashfall Station: the outpost model, the scene's navmesh round it
##   reaches   the Ashen Reaches: the terrain and the zone, the same navmesh outside the station
## Two collision layers are read:
##   world     layer 1, what the player stands on and walks into
##   visual    everything drawn: a trimesh of every visible mesh, one body per prop (MultiMesh instances and the loose
##             parts of the merged "fill" meshes each get their own), on VIS_LAYER, both faces -- built by this tool
## The walkable area is the navmesh, sampled on a STEP m grid. The checks:
##   FLOOR_HOLE      walkable, but no world floor under it: you fall through
##   UNSEEN_FLOOR    a world floor nothing draws: you see the void under your feet
##   FALL_VOID       off a walkable edge, nothing in the way and no floor below for 80 m: a drop into space
##   VOID_VIEW       from eye height, a ray (all round, down and up in the city; down and level outdoors) leaves the
##                   world without touching anything drawn: a gap you see the void through
##   NAV_HOLE        floor with headroom and nothing standing on it, walkable all round, but no navmesh: NPCs and
##                   crowds route round a hole that isn't there
##   PROP_FLOAT      a prop touching nothing (FLY props -- holograms, drones, ships -- excepted), or a standing prop
##                   with nothing under it for more than FLOAT_GAP
##   PROP_SUNK       a standing prop whose floor is more than SUNK_DEPTH above its base (a deck a tall prop passes up
##                   through, with a floor under it, isn't its floor)
##   PROP_IN_WALL    a standing prop more than IN_WALL into a wall / building (and more than a quarter of its depth)
##   STAIR_NOWHERE   a flight whose foot or top has no navmesh, or isn't reachable from the arrival
##   DOOR_NOWHERE    a door with no open floor on either side; DOOR_DROP: one side opens onto a drop (pieces under
##                   DOOR_MIN_H tall are the doorway's trim, not doors)
##   FURN_STACKED    furniture (FURNITURE: chairs, tables, sofas, beds, counters, shelves, cabinets ...) standing on
##                   other furniture, or up on something over the floor (a chair on a table top); what's meant to sit on
##                   furniture (goods on shelves, cups on tables) isn't furniture and isn't asked
##   FURN_CLIP       furniture inside other furniture, or a seat with a table top over it (pushed in under it)
##   SIGN_OVERLAP    two signs (neon, holo-ads, screens, posters, billboards, sign plates: SIGN_SRC) in one spot: one
##                   cuts through the other, or they overlap in one plane (a word on its own plate -- one inside the
##                   other -- is a sign, not two)
##   SIGN_IN_WALL    a sign whose face runs into a wall or a building: more than SIGN_INTO of it past a surface
##   DOOR_ON_STAIRS  a door, shutter or shop front standing on a flight of stairs or across its way (the city's door
##                   markers against stairs.json; any world: a door whose two ends stand on floors at different heights)
## Exceptions on purpose (the hangar mouth's open side, say) are listed with their reasons in ALLOW.
## Report: user://test_runs/verify_world_integrity/<world>.json, and the findings' spots for the shot tool in
## assets/renders/outpost42/audit/<world>_spots.json.
## Run: godot --headless --path . -s res://tools/verify_world_integrity.gd [-- city ashfall reaches]  (exit 1 on a FAIL)

const TestEnv := preload("res://tools/test_env.gd")
const BakeNav := preload("res://tools/bake_o42_nav.gd")

const VIS_LAYER := 1 << 19
## The city's exterior (the Views chunk: the outer ring, the planet, the far stations), drawn behind every window: a
## view ray ending on it sees the station outside, not the void. Only view rays test it.
const VIEWS_LAYER := 1 << 20
const WORLD := 1
const ALLOW := "res://tools/world_integrity_allow.json"
const SPOTS_DIR := "res://assets/renders/outpost42/audit/"
const STEP := {"city": 1.0, "ashfall": 1.0, "reaches": 2.0}
## Void-view rays are cast from every VIEW_EVERY-th sample on each axis.
const VIEW_EVERY := {"city": 5, "ashfall": 5, "reaches": 6}
const VIEW_LEN := 320.0
const EYE := 1.6
const FLOAT_GAP := 0.12
const SUNK_DEPTH := 0.2
const IN_WALL := 0.3
const CLUSTER := {"VOID_VIEW": 8.0, "FALL_VOID": 3.0, "NAV_HOLE": 2.5}
## Props bigger than this (any side) are architecture, not props.
const PROP_MAX := 12.0
## Merged meshes whose loose parts are props, each tested on its own.
const FILL := ["IVStand", "Fill", "Dress", "Clutter", "Furniture", "Props", "Seating", "Booth", "Bar", "Stall", "Craft",
	"GameRoom", "Arboretum", "Lounge", "EventHorizon", "Range", "Barracks", "Medical", "Terminal", "Customs", "Stage"]
## Always tested piece by piece: a row of separate things merged into one mesh (an opened shop's goods on its shelves).
const SPLIT := ["Goods"]
## Never props (architecture, or merged sheets of hanging things).
const ARCH := ["Floor", "Shell", "Buildings", "Facades", "Roofs", "Roof", "Ceiling", "Glass", "Streets", "Skylights",
	"Wall", "Vault", "Dome", "Deck", "Track", "Ring", "Terrain", "Ground", "Cliff", "Rock", "Hull", "Gallery", "Arcade",
	"Platform", "Ramp", "Stair", "Steps", "Pylon", "Drum", "Spire", "Tower", "Window", "Overhead", "HangingNeon",
	# (the pack's building kit: railings, bridges, lift shafts, silos, pods, columns, barriers meet walls and decks
	# by design -- a railing's posts go into its deck)
	"Railing", "Bridge", "Elevator", "Silo", "Pod_", "Corp_", "Column", "Barrier", "Greeble", "Parapet", "Backing",
	# (Outpost-42's QOL pass: a storefront's bay walls meet the building they close, by design)
	"ShopBay"]
## The ground outdoors: props bedded into it (half-buried wreckage, a crate's downhill edge on a slope) aren't sunk.
const TERRAIN := ["Terrain", "Ground", "Cliff", "Rock", "Dune", "Heightmap", "SandDrift"]
## Meant to hang free: holograms, drones, ships, light beams, steam, cables strung across.
const FLY := ["Holo", "Drone", "Hologram", "Logo", "Ship", "Traffic", "Courier", "Hauler", "Shuttle", "Beam", "Planet",
	"Steam", "Spark", "Shield", "ForceField", "Fog", "Cable", "Lantern", "Orrery", "Orbit", "Crane", "Bird", "Dust"]
## Hang on walls and ceilings: only "touches something" is asked of them.
const HANG := ["Sign", "Mount", "Neon", "Screen", "Billboard", "Symbol", "Banner", "Plate", "Text", "Lamp", "Light_04", "Poster",
	"Flag", "Clock", "Vent", "Pipe", "Wire", "Strip", "Lit", "Window", "Frame", "Panel", "Board", "Speaker", "Camera",
	"Light_1", "Spot", "Hanging", "Mural", "Logo", "Decal", "Puddle", "Glow", "Cross", "Bulkhead", "Shade", "WarningLight",
	# (painted or burnt onto a wall, and fittings plumbed into one: they're meant to sit in it)
	"Graffiti", "Scorch", "Drips", "Stain", "Valves"]
## Exits: a door's floor may be the lift car's, a hatch's, etc.
## Never split into loose parts (a tree's leaf clusters float by design): tested whole, as architecture.
const NO_ISLANDS := ["Preset", "Plant", "Tree", "Palm", "Foliage", "Flower", "Bush", "Fern", "Grass", "Vine"]
const DOOR := ["Door"]
## A "Door" piece shorter than this is the doorway's trim (a lamp, sign, shutter box or bar over it), not a way through.
const DOOR_MIN_H := 1.6
## Eyes and floor samples sit this far off the sampling grid: a ray cast along a whole-metre line runs exactly down the
## edges of a 2.5 m terrain grid and slips between its triangles (a crack that isn't there).
## The navmesh bakes this clear of walls (bake_navmesh.gd agent_radius 0.75, plus a cell): floor closer to a wall
## than this has no navmesh by design.
const NAV_CLEAR := 1.05
const GRID_OFF := Vector3(0.013, 0.0, 0.017)
const NOT_DOOR := ["Doorway", "Garage", "Elevator", "Hatch", "Frame", "Indoor", "Outdoor"]
## Furniture: must stand on a floor, not on other furniture, and not inside it.
const FURNITURE := ["Chair", "Stool", "Sofa", "Couch", "Bench", "Table", "Desk", "Bed_", "Bunk", "Counter", "Shelf",
	"Shelves", "Cabinet", "Locker", "Armchair", "Dresser", "Wardrobe", "Sideboard"]
## Seats: nothing but air over them up to SEAT_CLEAR (a table top over a chair is the chair pushed in under it).
const SEATS := ["Chair", "Stool", "Sofa", "Couch", "Bench", "Armchair"]
const SEAT_CLEAR := 1.0
## Never furniture, whatever the name says: goods on shelves, things on tables, bits of a building.
const NOT_FURNITURE := ["Goods", "Fill", "Cup", "Mug", "Plate", "Bottle", "Sign", "Neon", "Lamp", "Screen", "Station_",
	"Building", "Barracks", "Bld_"]
## How far up off the floor (the navmesh round it) furniture may stand: a dais, a kerb.
const FURN_RAISED := 0.45
## Signs: what's drawn as a sign (merged meshes are split into their loose parts, each a sign).
const SIGN_SRC := ["Neon", "Screens", "HoloAd", "Sign_Text", "Sign_Plate", "Sign_Sub", "Billboard", "Poster", "Prop_Sign",
	"StreetSign"]
## (strung across the streets, or the merged district lighting: not signs)
const NOT_SIGN := ["HangingNeon", "Lit_", "Strip", "Posts", "Mounts"]
## The part words of a built furniture piece (its own objects: the seat on its frame, the top on its base) and what's set
## on it on purpose (papers, keys, a map, bowls).
const PIECE_PARTS := ["Top", "Base", "Seat", "Seats", "Frame", "Legs", "Doors", "Drawers", "Cross", "Strap", "Panels",
	"Display", "Markers", "Keys", "Papers", "Map", "Bowls", "CoreUnit", "Stools", "StoolSeats", "Cushion"]
## Merged sign meshes that are one pack model each (its parts are one sign, not signs through each other).
const ONE_MODEL_SIGNS := ["RoofBillboard", "Billboard_", "PackScreens", "Wayfinding", "Sign_Text", "Sign_Sub",
	"StreetSign_Text", "NeonVending", "Prop_Sign_"]                              # (and a word's letters: kerned into each other, one sign)
## Parts of a merged sign mesh that aren't sign faces: light strips, rails and brackets, puddles, lamps, glass.
const NOT_SIGN_MATS := ["Strip", "Rail", "Puddle", "Light_", "Glass", "Floor", "Metal", "Steam", "Lamp"]
const SIGN_INTO := 0.15

var _ok := true
var _space: PhysicsDirectSpaceState3D
var _map: RID
var _root3: Node3D
var _world := ""
var _samples := {}            # Vector3i(ix, iy, iz) -> Vector3 (on the navmesh)
var _step := 1.0
var _findings: Array = []     # {type, at: Vector3, what, value, dir?}
var _props: Array = []        # {name, aabb, rid, kind, xf}
var _arch := {}               # body RID -> true (architecture: floors, walls, buildings)
var _shapes := {}             # Mesh -> ConcavePolygonShape3D
var _allow: Array = []
var _spawn := Vector3.ZERO
var _city: Outpost42City
var _scene: Node3D
## -- --step <m>: a coarser grid (quick looks); -- --only <chunk>: the city's samples in that chunk only
var _step_override := 0.0
var _only := ""


func _initialize() -> void:
	# (the real clock: nothing here is timed or random, and the output then streams as it goes)
	if not TestEnv.start(self, "verify_world_integrity", "", false, 7200.0):
		return
	_run()


## --voids: every view ray that escapes, unclustered, to SPOTS_DIR <world>_void_rays.json ([eye xyz, dir xyz]):
## tools/blender/outpost42_edges.py backs the gaps they escape through.
var _prop_of := {}            # body RID -> its _props entry
var _signs: Array = []        # {name, c, n, u, v, hu, hv, ht, chunk}
var _dump_voids := false
var _void_rays: Array = []


func _run() -> void:
	var all := Array(OS.get_cmdline_user_args())
	if "--step" in all:
		_step_override = float(all[all.find("--step") + 1])
		all.remove_at(all.find("--step") + 1)
	if "--voids" in all:
		_dump_voids = true
		all.erase("--voids")
	if "--only" in all:
		_only = String(all[all.find("--only") + 1])
		all.remove_at(all.find("--only") + 1)
	var args := all.filter(func(a: String) -> bool: return not a.begins_with("--"))
	var worlds: Array = args if not args.is_empty() else ["city", "ashfall", "reaches"]
	var allow: Variant = JSON.parse_string(FileAccess.get_file_as_string(ALLOW)) if FileAccess.file_exists(ALLOW) else []
	_allow = allow if allow is Array else []
	var summary := []
	for w: String in worlds:
		var fails := await _audit(w)
		summary.append("%s %d" % [w, fails])
	print("[integrity] %s (%s)" % ["ALL OK" if _ok else "FAILED", ", ".join(summary)])
	quit(0 if _ok else 1)


# ------------------------------------------------------------------ the worlds

func _audit(w: String) -> int:
	_world = w
	_step = _step_override if _step_override > 0.0 else float(STEP[w])
	_findings.clear()
	_props.clear()
	_arch.clear()
	_prop_of.clear()
	_signs.clear()
	_samples.clear()
	var t0 := Time.get_ticks_msec()
	print("[integrity] ===== %s" % w)
	if w == "city":
		await _load_city()
	else:
		await _load_ashfall()
	for i in 4:
		await physics_frame
	_space = _root3.get_world_3d().direct_space_state
	print("[integrity] %s: %d props, %d architecture bodies, %d walkable samples (%.1f m grid) in %d s" % [
		w, _props.size(), _arch.size(), _samples.size(), _step, (Time.get_ticks_msec() - t0) / 1000])
	if OS.get_environment("AUDIT_PROBE") != "":
		_probe(OS.get_environment("AUDIT_PROBE"))
		return 0
	_check_floors()
	print("[integrity]   floors checked (%d s)" % ((Time.get_ticks_msec() - t0) / 1000))
	_check_views()
	print("[integrity]   views checked (%d s)" % ((Time.get_ticks_msec() - t0) / 1000))
	if _dump_voids:
		var f := FileAccess.open(SPOTS_DIR + "%s_void_rays.json" % w, FileAccess.WRITE)
		f.store_string(JSON.stringify(_void_rays))
		print("[integrity]   %d escaping view rays -> %s_void_rays.json" % [_void_rays.size(), w])
	_check_props()
	print("[integrity]   props checked (%d s)" % ((Time.get_ticks_msec() - t0) / 1000))
	_check_furniture()
	_check_signs()
	print("[integrity]   furniture (%d) and signs (%d) checked (%d s)" % [_props.filter(func(p: Dictionary) -> bool:
		return _is_furniture(String(p.name))).size(), _signs.size(), (Time.get_ticks_msec() - t0) / 1000])
	await _check_ways()
	print("[integrity]   stairs and doors checked (%d s)" % ((Time.get_ticks_msec() - t0) / 1000))
	var fails := _report()
	_unload()
	for i in 4:
		await process_frame
	return fails


func _load_city() -> void:
	_root3 = Node3D.new()
	_root3.name = "Audit"
	root.add_child(_root3)
	current_scene = _root3
	await process_frame
	_city = Outpost42City.new()
	_city.name = "Outpost42City"
	_root3.add_child(_city)
	_city.global_position = Vector3.ZERO
	for k: String in _city.chunks:
		_city._request(k)
	while true:
		var pending := 0
		for k: String in _city.chunks:
			_city._poll(k)
			if _city.chunks[k].state == "loading":
				pending += 1
		if pending == 0:
			break
		await process_frame
	# (since the streaming rework a loaded chunk waits "ready", built but out of the tree, until the city's streaming
	# adds it: the audit adds every one itself -- without this it audited an empty city)
	for k: String in _city.chunks:
		if _city.chunks[k].state == "ready":
			_city._add_built(k)
	for i in 3:
		await physics_frame
	_spawn = (_city.markers["Spawn_Arrival"].xform as Transform3D).origin
	for k: String in _city.chunks:
		var node: Node3D = _city.chunks[k].node
		if node and k == "Views":
			_views_from(node)
		elif node:
			_visual_from(node, k)
	var nm := load(Outpost42City.DIR + "nav.res") as NavigationMesh
	await _nav(nm)
	var links := BakeNav.links_for(_city, _map)
	for i in 30:
		await physics_frame
	_sample_nav(nm, AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5)), false, links)


## Ashfall Station or the Ashen Reaches: the game's scene, static world only; the station's box splits the two.
func _load_ashfall() -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	for n in ["Npcs", "Enemies", "Navigation"]:
		if _scene.has_node(n):
			_scene.get_node(n).free()
	root.add_child(_scene)
	current_scene = _scene
	_root3 = _scene
	for i in 20:
		await physics_frame
	var player := _scene.get_node_or_null("TestPlayer3D") as Node3D
	if player:
		_spawn = player.global_position
		var co := player as CollisionObject3D
		co.collision_layer = 0
		co.collision_mask = 0
		player.process_mode = Node.PROCESS_MODE_DISABLED
	for c in _scene.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	var station := _box_of(_scene.get_node("Outpost"))
	print("[integrity] Ashfall Station's box: %s" % station)
	for n in ["Outpost", "Terrain", "Zone"]:
		_visual_from(_scene.get_node(n), n)
	var nm := load("res://assets/navigation/outpost_navmesh.res") as NavigationMesh
	await _nav(nm)
	# (the scene's own links: the wall walk's flights)
	var links: Array[RID] = []
	for ln in _scene.find_children("*", "NavigationLink3D", true, false):
		var lk := ln as NavigationLink3D
		var l := NavigationServer3D.link_create()
		NavigationServer3D.link_set_map(l, _map)
		NavigationServer3D.link_set_bidirectional(l, lk.bidirectional)
		NavigationServer3D.link_set_start_position(l, NavigationServer3D.map_get_closest_point(_map, lk.global_transform * lk.start_position))
		NavigationServer3D.link_set_end_position(l, NavigationServer3D.map_get_closest_point(_map, lk.global_transform * lk.end_position))
		links.append(l)
	for i in 3:
		await physics_frame
	_sample_nav(nm, station, _world == "reaches", links)


func _unload() -> void:
	if _map.is_valid():
		NavigationServer3D.free_rid(_map)
	_map = RID()
	if _root3:
		_root3.queue_free()
	_root3 = null
	_city = null
	_scene = null
	_shapes.clear()


## The horizontal box round a model's meshes (y unbounded).
func _box_of(n: Node) -> AABB:
	var box := AABB()
	var first := true
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		var b := mi.global_transform * mi.get_aabb()
		if b.size.x > 400.0 or b.size.z > 400.0:
			continue                                     # (the terrain skirt under the station)
		box = b if first else box.merge(b)
		first = false
	box.position.y = -1e4
	box.size.y = 2e4
	return box.grow(4.0)


# ------------------------------------------------------------------ the visual layer and the props

func _shape(mesh: Mesh) -> ConcavePolygonShape3D:
	if not _shapes.has(mesh):
		var s := mesh.create_trimesh_shape()
		if s:
			s.backface_collision = true
		_shapes[mesh] = s
	return _shapes[mesh]


## The Views chunk on VIEWS_LAYER alone (not floors, props or architecture).
func _views_from(node: Node3D) -> void:
	var holder := Node3D.new()
	holder.name = "ViewsLayer"
	_root3.add_child(holder)
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or mi.mesh.get_surface_count() == 0:
			continue
		var shape := _shape(mi.mesh)
		if shape:
			_body(holder, shape, mi.global_transform, String(mi.name), VIEWS_LAYER)


func _body(parent: Node, shape: Shape3D, xf: Transform3D, what: String, layer := VIS_LAYER) -> RID:
	var b := StaticBody3D.new()
	b.collision_layer = layer
	b.collision_mask = 0
	b.set_meta(&"what", what)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	b.add_child(cs)
	parent.add_child(b)
	b.global_transform = xf
	return b.get_rid()


static func _has(nm: String, list: Array) -> bool:
	for s: String in list:
		if nm.contains(s):
			return true
	return false


func _visual_from(node: Node3D, chunk: String) -> void:
	var holder := Node3D.new()
	holder.name = "VisualLayer_" + chunk
	_root3.add_child(holder)
	var done := {}
	for g in node.find_children("*", "GeometryInstance3D", true, false):
		if not _shown(g as Node3D, node):
			continue
		if g is MultiMeshInstance3D:
			var mmi := g as MultiMeshInstance3D
			var mm := mmi.multimesh
			if mm == null or mm.mesh == null:
				continue
			# (the city splits a library mesh's placements into cells, each its own MultiMesh: its table is read once)
			var key := String(mmi.get_meta(&"lib", mmi.name))
			if done.has(key):
				continue
			done[key] = true
			var shape := _shape(mm.mesh)
			var nm := key.replace("LIB__", "")
			var maabb := mm.mesh.get_aabb()
			var floorish := nm.contains("Platform") or nm.contains("Tile") or _has(nm, ARCH)
			# (headless, the rendering server is a dummy: a MultiMesh reads back zero transforms -- every instance at
			# the origin. The city's instances come from its own table, as Outpost42City._build_instances laid them)
			var table: Array = []
			if _city and _city.instances.has(chunk) and (_city.instances[chunk] as Dictionary).has(key):
				var e: Dictionary = _city.instances[chunk][key]
				table = (e.col as Array) + (e.nocol as Array)
			var signy := _has(nm, SIGN_SRC) and not _has(nm, NOT_SIGN)
			for i in (table.size() if not table.is_empty() else mm.instance_count):
				var lx := Outpost42City._xf(table[i]) if i < table.size() else mm.get_instance_transform(i)
				if lx.basis.determinant() == 0.0:
					continue
				var xf := mmi.global_transform * lx
				if signy:
					_sign_box(nm, xf, maabb, chunk)
				var rid := _body(holder, shape, xf, nm)
				var box := xf * maabb
				if floorish or _too_big(box):
					_arch[rid] = true
				else:
					_props.append({"name": nm, "aabb": box, "rid": rid, "xf": xf, "chunk": chunk})
		elif g is MeshInstance3D:
			var mi := g as MeshInstance3D
			if mi.mesh == null or mi.mesh.get_surface_count() == 0:
				continue
			var nm := String(mi.name)
			var box := mi.global_transform * mi.get_aabb()
			if _has(nm, SIGN_SRC) and not _has(nm, NOT_SIGN):
				_sign_parts(mi, chunk)
			if not _has(nm, ARCH) and not _has(nm, NO_ISLANDS) and (_has(nm, FILL) and _too_big(box) or _has(nm, SPLIT)):
				_islands(holder, mi, chunk)
				continue
			var shape := _shape(mi.mesh)
			if shape == null:
				continue
			var rid := _body(holder, shape, mi.global_transform, nm)
			if _too_big(box) or _has(nm, ARCH):
				_arch[rid] = true
			else:
				_props.append({"name": nm, "aabb": box, "rid": rid, "xf": mi.global_transform, "chunk": chunk})


## Drawn when its world is shown (the city hides itself until you enter it): itself and its parents up to `top`.
static func _shown(n: Node3D, top: Node) -> bool:
	var x: Node = n
	while x and x != top:
		if x is Node3D and not (x as Node3D).visible:
			return false
		x = x.get_parent()
	return true


## The floor just outside a prop's box, on at least two sides, above its base by SUNK_DEPTH: it is sunk into that
## floor. (Only overhead -- a table top over a tucked-in chair, a canopy over a lamp -- it isn't.)
func _floor_up_beside(box: AABB, bottom: float, rid: RID) -> bool:
	var c := box.get_center()
	var up := 0
	for o: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		var x := c.x + o.x * (box.size.x * 0.5 + 0.3)
		var z := c.z + o.y * (box.size.z * 0.5 + 0.3)
		var h := _ray(Vector3(x, bottom + 1.2, z), Vector3(x, bottom - 1.0, z), VIS_LAYER, [rid])
		if not h.is_empty() and (h.position as Vector3).y - bottom > SUNK_DEPTH and (h.position as Vector3).y - bottom < 1.2:
			up += 1
	return up >= 2


func _too_big(b: AABB) -> bool:
	return b.size.x > PROP_MAX or b.size.z > PROP_MAX or b.size.y > PROP_MAX * 2.0


## A merged mesh's loose parts (faces joined through shared vertex positions), each its own body and prop.
func _islands(holder: Node3D, mi: MeshInstance3D, chunk: String) -> void:
	var tris := PackedVector3Array()
	for s in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(s)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ii: Variant = arr[Mesh.ARRAY_INDEX]
		if ii != null and (ii as PackedInt32Array).size() > 0:
			for i in ii:
				tris.append(vs[i])
		else:
			tris.append_array(vs)
	var nt := tris.size() / 3
	# union-find over welded vertex positions
	var key_of := func(v: Vector3) -> Vector3i: return Vector3i(roundi(v.x * 200.0), roundi(v.y * 200.0), roundi(v.z * 200.0))
	var vid := {}
	var parent := PackedInt32Array()
	var tri_v := PackedInt32Array()
	tri_v.resize(nt * 3)
	for t in nt * 3:
		var k: Vector3i = key_of.call(tris[t])
		if not vid.has(k):
			vid[k] = parent.size()
			parent.append(parent.size())
		tri_v[t] = vid[k]
	var find := func(x: int) -> int:
		var r := x
		while parent[r] != r:
			r = parent[r]
		var y := x
		while parent[y] != r:
			var nx := parent[y]
			parent[y] = r
			y = nx
		return r
	for t in nt:
		var a: int = find.call(tri_v[t * 3])
		for j in [1, 2]:
			var b: int = find.call(tri_v[t * 3 + j])
			if a != b:
				parent[b] = a
	var groups := {}
	for t in nt:
		var r: int = find.call(tri_v[t * 3])
		if not groups.has(r):
			groups[r] = PackedVector3Array()
		var g: PackedVector3Array = groups[r]
		g.append(tris[t * 3])
		g.append(tris[t * 3 + 1])
		g.append(tris[t * 3 + 2])
		groups[r] = g
	var xf := mi.global_transform
	var nm := String(mi.name)
	var n := 0
	for r: int in groups:
		var faces: PackedVector3Array = groups[r]
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		shape.backface_collision = true
		var rid := _body(holder, shape, xf, nm)
		var box := AABB(xf * faces[0], Vector3.ZERO)
		for v in faces:
			box = box.expand(xf * v)
		if _too_big(box):
			_arch[rid] = true
		else:
			_props.append({"name": "%s#%d" % [nm, n], "aabb": box, "rid": rid, "xf": xf, "chunk": chunk})
		n += 1


## A mesh's loose parts (faces joined through shared vertex positions, welded at 5 mm), in its own space.
static func face_groups(mesh: Mesh, skip_mats: Array = []) -> Array[PackedVector3Array]:
	var tris := PackedVector3Array()
	for s in mesh.get_surface_count():
		if not skip_mats.is_empty():
			var m := mesh.surface_get_material(s)
			var mn := "" if m == null else (m.resource_name if m.resource_name != "" else String(m.resource_path))
			if _has(mn, skip_mats):
				continue
		var arr := mesh.surface_get_arrays(s)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ii: Variant = arr[Mesh.ARRAY_INDEX]
		if ii != null and (ii as PackedInt32Array).size() > 0:
			for i in ii:
				tris.append(vs[i])
		else:
			tris.append_array(vs)
	var nt := tris.size() / 3
	var vid := {}
	var parent := PackedInt32Array()
	var tri_v := PackedInt32Array()
	tri_v.resize(nt * 3)
	for t in nt * 3:
		var v := tris[t]
		var k := Vector3i(roundi(v.x * 200.0), roundi(v.y * 200.0), roundi(v.z * 200.0))
		if not vid.has(k):
			vid[k] = parent.size()
			parent.append(parent.size())
		tri_v[t] = vid[k]
	for t in nt:
		var a := _root_of(parent, tri_v[t * 3])
		for j in [1, 2]:
			var b := _root_of(parent, tri_v[t * 3 + j])
			if a != b:
				parent[b] = a
	var groups := {}
	for t in nt:
		var r := _root_of(parent, tri_v[t * 3])
		if not groups.has(r):
			groups[r] = PackedVector3Array()
		var g: PackedVector3Array = groups[r]
		g.append(tris[t * 3])
		g.append(tris[t * 3 + 1])
		g.append(tris[t * 3 + 2])
		groups[r] = g
	var out: Array[PackedVector3Array] = []
	for r: int in groups:
		out.append(groups[r])
	return out


static func _root_of(parent: PackedInt32Array, x: int) -> int:
	var r := x
	while parent[r] != r:
		r = parent[r]
	while parent[x] != r:
		var nx := parent[x]
		parent[x] = r
		x = nx
	return r


## A merged sign mesh's loose parts, each a sign.
func _sign_parts(mi: MeshInstance3D, chunk: String) -> void:
	var xf := mi.global_transform
	var n := 0
	for faces in face_groups(mi.mesh, NOT_SIGN_MATS):
		var w := PackedVector3Array()
		for v in faces:
			w.append(xf * v)
		_sign_rect("%s#%d" % [mi.name, n], w, chunk)
		n += 1


## A sign prop placed whole: its box's corners.
func _sign_box(nm: String, xf: Transform3D, local: AABB, chunk: String) -> void:
	var w := PackedVector3Array()
	for i in 8:
		w.append(xf * local.get_endpoint(i))
	_sign_rect(nm, w, chunk, [xf.basis.x.normalized(), xf.basis.y.normalized(), xf.basis.z.normalized()])


## A sign as a flat rectangle: its plane's normal (the thinnest of the three ways across its points: the face of a
## plate, the quad of a word), a horizontal axis in that plane, its third axis, and the half sizes along them.
func _sign_rect(nm: String, pts: PackedVector3Array, chunk: String, extra: Array[Vector3] = []) -> void:
	if pts.size() < 3:
		return
	var c := Vector3.ZERO
	for v in pts:
		c += v
	c /= pts.size()
	var best: Array = []
	for nrm: Vector3 in _normal_candidates(pts) + extra:
		var u := nrm.cross(Vector3.UP)
		u = Vector3.RIGHT if u.length() < 0.2 else u.normalized()
		var v := nrm.cross(u).normalized()
		var e := [0.0, 0.0, 0.0]
		for p in pts:
			var d := p - c
			e[0] = maxf(e[0], absf(d.dot(u)))
			e[1] = maxf(e[1], absf(d.dot(v)))
			e[2] = maxf(e[2], absf(d.dot(nrm)))
		if best.is_empty() or e[2] < float(best[4]) - 0.005:
			best = [nrm, u, v, e[0], e[2], e[1]]
	var hu: float = best[3]
	var hv: float = best[5]
	if maxf(hu, hv) < 0.12 or maxf(hu, hv) > 15.0 or float(best[4]) > 0.35 * maxf(hu, hv):
		return                                     # (a speck, a whole facade, or not flat: a box, not a sign)
	if minf(hu, hv) < 0.06:
		return                                     # (a ribbon of light, a tube: no face to read)
	_signs.append({"name": nm, "c": c, "n": best[0], "u": best[1], "v": best[2], "hu": hu, "hv": hv, "ht": best[4],
		"chunk": chunk})


## Candidate normals for a flat thing: its biggest triangle's, and the three world axes' horizontal ones.
static func _normal_candidates(pts: PackedVector3Array) -> Array[Vector3]:
	var out: Array[Vector3] = [Vector3.RIGHT, Vector3.BACK, Vector3.UP]
	var big := 0.0
	var bn := Vector3.ZERO
	for t in range(0, pts.size() - 2, 3):
		var cr := (pts[t + 1] - pts[t]).cross(pts[t + 2] - pts[t])
		if cr.length() > big:
			big = cr.length()
			bn = cr.normalized()
	if big > 0.0:
		out.push_front(bn)
		var h := Vector3(bn.x, 0.0, bn.z)
		if h.length() > 0.3:
			out.append(h.normalized())
	return out


# ------------------------------------------------------------------ the navmesh and its samples

func _nav(nm: NavigationMesh) -> void:
	_map = NavigationServer3D.map_create()
	NavigationServer3D.map_set_cell_size(_map, nm.cell_size)
	NavigationServer3D.map_set_cell_height(_map, nm.cell_height)
	NavigationServer3D.map_set_active(_map, true)
	NavigationServer3D.map_set_link_connection_radius(_map, 4.0)
	var region := NavigationServer3D.region_create()
	NavigationServer3D.region_set_map(region, _map)
	NavigationServer3D.region_set_navigation_mesh(region, nm)
	# (an iteration id alone isn't the region's polygons in the map: until they are, closest points come back as the
	# origin and every path is empty)
	var probe := nm.vertices[nm.get_polygon(0)[0]] if nm.get_polygon_count() > 0 else Vector3.ZERO
	for i in 600:
		await physics_frame
		if NavigationServer3D.map_get_iteration_id(_map) > 0 and NavigationServer3D.map_get_closest_point(_map, probe).distance_to(probe) < 1.0:
			break


## Samples the navmesh's polygons reachable from the arrival (shared edges, and the lifts' and passages' links):
## rooftops and sealed rooms the bake covered but nobody can get to aren't walkable ground.
func _sample_nav(nm: NavigationMesh, station: AABB, outside: bool, links: Array) -> void:
	var verts := nm.vertices
	var n := nm.get_polygon_count()
	var parent := PackedInt32Array()
	parent.resize(n)
	for i in n:
		parent[i] = i
	var find := func(x: int) -> int:
		while parent[x] != x:
			parent[x] = parent[parent[x]]
			x = parent[x]
		return x
	var join := func(a: int, b: int) -> void:
		var ra: int = find.call(a)
		var rb: int = find.call(b)
		if ra != rb:
			parent[rb] = ra
	var edges := {}
	for i in n:
		var poly := nm.get_polygon(i)
		for j in poly.size():
			var a := poly[j]
			var b := poly[(j + 1) % poly.size()]
			var k := Vector2i(mini(a, b), maxi(a, b))
			if edges.has(k):
				join.call(i, edges[k])
			else:
				edges[k] = i
	for l: RID in links:
		var p0 := _poly_at(nm, NavigationServer3D.link_get_start_position(l))
		var p1 := _poly_at(nm, NavigationServer3D.link_get_end_position(l))
		if p0 >= 0 and p1 >= 0:
			join.call(p0, p1)
	var start := _poly_at(nm, NavigationServer3D.map_get_closest_point(_map, _spawn))
	var home: int = find.call(start) if start >= 0 else -1
	# (the map also joins edges that only lie close -- edge_connection_margin -- which shared vertices miss: every
	# other piece gets one real path query from the arrival, uncapped)
	if home >= 0:
		var asked := {}
		var joined := 0
		var from := NavigationServer3D.map_get_closest_point(_map, _spawn)
		for p in n:
			var r: int = find.call(p)
			if r == find.call(home) or asked.has(r):
				continue
			asked[r] = true
			var poly := nm.get_polygon(p)
			var c := NavigationServer3D.map_get_closest_point(_map, (verts[poly[0]] + verts[poly[1]] + verts[poly[2]]) / 3.0)
			if _poly_at(nm, c) >= 0 and find.call(_poly_at(nm, c)) != r:
				continue                                 # (its closest point is another piece's: not this one)
			var q := NavigationPathQueryParameters3D.new()
			q.map = _map
			q.start_position = from
			q.target_position = c
			q.path_search_max_polygons = 0
			var res := NavigationPathQueryResult3D.new()
			NavigationServer3D.query_path(q, res)
			var path := res.path
			if path.size() > 0 and path[path.size() - 1].distance_to(c) < 0.5:
				join.call(home, r)
				joined += 1
		home = find.call(home)
		print("[integrity] navmesh: %d pieces apart by shared edges, %d of them reached by a path" % [asked.size(), joined])
	var kept := 0
	for p in n:
		if home >= 0 and find.call(p) != home:
			continue
		kept += 1
		var poly := nm.get_polygon(p)
		for t in range(1, poly.size() - 1):
			_sample_tri(verts[poly[0]], verts[poly[t]], verts[poly[t + 1]], station, outside)
	print("[integrity] navmesh: %d of %d polygons reachable from the arrival" % [kept, n])


## The polygon under point `q` (within 1 m above or below), -1 if none.
func _poly_at(nm: NavigationMesh, q: Vector3) -> int:
	var verts := nm.vertices
	var best := -1
	var best_d := 1.0
	for i in nm.get_polygon_count():
		var poly := nm.get_polygon(i)
		var pts := PackedVector2Array()
		var y := 0.0
		for v in poly:
			pts.append(Vector2(verts[v].x, verts[v].z))
			y += verts[v].y
		y /= poly.size()
		if absf(y - q.y) < best_d and Geometry2D.is_point_in_polygon(Vector2(q.x, q.z), pts):
			best_d = absf(y - q.y)
			best = i
	return best


func _sample_tri(a: Vector3, b: Vector3, c: Vector3, box: AABB, outside: bool) -> void:
	var lo := Vector2(minf(a.x, minf(b.x, c.x)), minf(a.z, minf(b.z, c.z)))
	var hi := Vector2(maxf(a.x, maxf(b.x, c.x)), maxf(a.z, maxf(b.z, c.z)))
	var d := (b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z)
	if absf(d) < 1e-6:
		return
	for ix in range(ceili(lo.x / _step), floori(hi.x / _step) + 1):
		for iz in range(ceili(lo.y / _step), floori(hi.y / _step) + 1):
			var x := ix * _step
			var z := iz * _step
			var w1 := ((b.x - x) * (c.z - z) - (c.x - x) * (b.z - z)) / d
			var w2 := ((c.x - x) * (a.z - z) - (a.x - x) * (c.z - z)) / d
			var w3 := 1.0 - w1 - w2
			if w1 < -1e-4 or w2 < -1e-4 or w3 < -1e-4:
				continue
			var p := Vector3(x, a.y * w1 + b.y * w2 + c.y * w3, z)
			if _world != "city" and box.has_point(p) == outside:
				continue
			if _only != "" and _city and _city.chunk_at(p) != _only:
				continue
			_samples[Vector3i(ix, roundi(p.y), iz)] = p


## Any wall within `r` of `p` (rays all round at 1 m)?
## Anything standing within `r` (+ a cell) at knee or chest height, solid or drawn: a wall, a sofa, a glass case -- the
## bake keeps its clearance from all of them.
func _wall_near(p: Vector3, r: float) -> bool:
	for h: float in [0.4, 1.0]:
		for i in 8:
			var d := Vector3(cos(TAU * i / 8.0), 0.0, sin(TAU * i / 8.0))
			var o := p + Vector3.UP * h
			if not _ray(o, o + d * (r + 0.1), WORLD | VIS_LAYER).is_empty():
				return true
	return false


func _on_nav(q: Vector3, horiz := 0.5, vert := 0.6) -> bool:
	var c := NavigationServer3D.map_get_closest_point(_map, q)
	return Vector2(c.x - q.x, c.z - q.z).length() <= horiz and absf(c.y - q.y) <= vert


func _ray(from: Vector3, to: Vector3, mask: int, exclude: Array[RID] = []) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, mask, exclude)
	q.hit_back_faces = true
	return _space.intersect_ray(q)


func _add(type: String, at: Vector3, what: String, value := 0.0, extra := {}) -> void:
	var f := {"type": type, "at": at, "what": what, "value": value}
	f.merge(extra)
	_findings.append(f)


# ------------------------------------------------------------------ floors, edges, nav holes

const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


func _sample_at(ix: int, iz: int, y: float) -> bool:
	for dy in [-1, 0, 1]:
		var k := Vector3i(ix, roundi(y) + dy, iz)
		if _samples.has(k) and absf((_samples[k] as Vector3).y - y) < 0.7:
			return true
	return false


func _check_floors() -> void:
	for k: Vector3i in _samples:
		var p: Vector3 = _samples[k]
		# (the navmesh doesn't follow rough ground closely: over rocks and ridges its polygons pass up to ~1.5 m above or
		# below the surface, so the floor is looked for from 1.8 m over the sample -- under an NPC's headroom, so no deck
		# above stands in for a missing floor -- to 2.5 m under it)
		var h := _ray(p + Vector3.UP * 1.8, p + Vector3.DOWN * 2.5, WORLD)
		# (a sample on a whole metre lies on the terrain's triangle edges, and a ray straight down an edge can slip
		# between its two triangles: a hole only if it misses a few centimetres round too)
		for o: Vector3 in [Vector3(0.07, 0, 0.05), Vector3(-0.05, 0, 0.07), Vector3(-0.07, 0, -0.05), Vector3(0.05, 0, -0.07)]:
			if not h.is_empty():
				break
			h = _ray(p + o + Vector3.UP * 1.8, p + o + Vector3.DOWN * 2.5, WORLD)
		if h.is_empty():
			_add("FLOOR_HOLE", p, "no floor under walkable ground")
			continue
		var v := _ray(p + Vector3.UP * 1.8, p + Vector3.DOWN * 2.5, VIS_LAYER)
		for o: Vector3 in [Vector3(0.07, 0, 0.05), Vector3(-0.05, 0, 0.07), Vector3(-0.07, 0, -0.05), Vector3(0.05, 0, -0.07)]:
			if not v.is_empty():
				break
			v = _ray(p + o + Vector3.UP * 1.8, p + o + Vector3.DOWN * 2.5, VIS_LAYER)
		if v.is_empty():
			_add("UNSEEN_FLOOR", p, "a floor you walk on that nothing draws (%s)" % _name_of(h))
		for d: Vector2i in DIRS:
			if _sample_at(k.x + d.x, k.z + d.y, p.y):
				continue
			var dir := Vector3(d.x, 0.0, d.y)
			var q := p + dir * (_step * 0.5 + 0.55)
			if _on_nav(q, 0.35):
				continue
			# (on a slope, measured from the floor at q: the sample's own height is off by the rise)
			var qf := _ray(q + Vector3.UP * 0.8, q + Vector3.DOWN * 0.8, WORLD)
			if not qf.is_empty() and _on_nav(qf.position, 0.35):
				continue
			# an edge: is it walled, and what's past it?
			var low := _ray(p + Vector3.UP * 0.4, q + Vector3.UP * 0.4 + dir * 0.8, WORLD)
			var high := _ray(p + Vector3.UP * 1.2, q + Vector3.UP * 1.2 + dir * 0.8, WORLD)
			if low.is_empty() and high.is_empty():
				var down := _ray(q + Vector3.UP * 0.5, q + Vector3.DOWN * 80.0, WORLD)
				for o: Vector3 in [Vector3(0.07, 0, 0.05), Vector3(-0.05, 0, 0.07), Vector3(-0.07, 0, -0.05)]:
					if not down.is_empty():
						break                               # (a ray down a terrain triangle's edge slips through)
					down = _ray(q + o + Vector3.UP * 0.5, q + o + Vector3.DOWN * 80.0, WORLD)
				if down.is_empty():
					_add("FALL_VOID", q, "an open edge over nothing (from %s)" % p.snapped(Vector3.ONE * 0.01), 80.0, {"dir": dir})
				elif p.y - (down.position as Vector3).y > 2.5:
					_add("LEDGE", q, "an unguarded drop of %.1f m" % (p.y - (down.position as Vector3).y), p.y - (down.position as Vector3).y, {"dir": dir})
			# a nav hole: floor, headroom and nothing there, with walkable ground all round it
			var c := p + dir * _step
			var fl := _ray(c + Vector3.UP * 0.6, c + Vector3.DOWN * 0.5, WORLD)
			if fl.is_empty() or (fl.normal as Vector3).y < 0.85:
				continue
			if _has(_name_of(fl), ["Rock", "Outcrop"]):
				continue                               # (a rock's crown, above the bake's climb: nobody paths onto it)
			var fp: Vector3 = fl.position
			if absf(fp.y - p.y) > 0.3:
				continue                               # (a tabletop, a step: not this floor)
			if not _ray(fp + Vector3.UP * 0.1, fp + Vector3.UP * 1.9, WORLD).is_empty():
				continue
			if _blocked(fp) or _enclosed(fp):
				continue
			if _wall_near(fp, NAV_CLEAR):
				continue                               # (the bake's clearance beside a wall: thin inner walls)
			var round_n := 0
			for e: Vector2i in DIRS:
				if _on_nav(fp + Vector3(e.x, 0.0, e.y) * 2.5, 0.4, 0.5):
					round_n += 1
			if round_n == 4:
				_add("NAV_HOLE", fp, "open floor without navmesh, walkable all round")


## AUDIT_PROBE="x,y,z>x,y,z;...": every hit along each ray on both layers (what's there, for fixing).
func _probe(spec: String) -> void:
	for seg in spec.split(";"):
		var a := _v3(seg.get_slice(">", 0))
		var b := _v3(seg.get_slice(">", 1))
		for layer: int in [WORLD, VIS_LAYER]:
			var ex: Array[RID] = []
			var hits := []
			for i in 8:
				var h := _ray(a, b, layer, ex)
				if h.is_empty():
					break
				hits.append("%s @%s n%s" % [_name_of(h), (h.position as Vector3).snapped(Vector3.ONE * 0.01), (h.normal as Vector3).snapped(Vector3.ONE * 0.1)])
				ex.append(h.rid)
			print("[probe] %s %s: %s" % ["world " if layer == WORLD else "visual", seg, hits])


static func _v3(t: String) -> Vector3:
	var p := t.split(",")
	return Vector3(float(p[0]), float(p[1]), float(p[2]))


## True if `fp` is inside a column or a cubby no NPC fits: rays out level at chest height meet a surface within 1.2 m on
## most sides, solid or only drawn (a shape query from inside a hollow trimesh tube touches no surface).
func _enclosed(fp: Vector3) -> bool:
	for layer: int in [WORLD, VIS_LAYER]:
		var n := 0
		for i in 8:
			var a := TAU * i / 8.0
			var d := Vector3(cos(a), 0.0, sin(a))
			var o := fp + Vector3.UP * 1.0
			var h := _ray(o, o + d * 1.2, layer)
			if not h.is_empty():
				n += 1                                 # (either face: some columns are built inside out)
		if n >= 6:
			return true                                # (inside a column: drawn or solid, the navmesh is right to skip it)
	return false


func _blocked(fp: Vector3) -> bool:
	var sh := CylinderShape3D.new()
	sh.radius = 0.55
	sh.height = 1.5
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.transform = Transform3D(Basis.IDENTITY, fp + Vector3.UP * 0.95)
	q.collision_mask = WORLD
	return not _space.intersect_shape(q, 1).is_empty()


func _name_of(h: Dictionary) -> String:
	var o: Object = h.get("collider")
	if o is Node:
		var n := o as Node
		if n.has_meta(&"what"):
			return String(n.get_meta(&"what"))
		var p := n.get_parent()
		return "%s/%s" % [p.name if p else "", n.name]
	return "?"


## A view ray that met nothing is a gap only if its neighbours (half a degree round it) meet nothing too: a single ray
## can slip along a shared edge between two terrain triangles where nothing is open.
func _void_too(eye: Vector3, az: float, er: float) -> bool:
	for d: Vector2 in [Vector2(0.009, 0.0), Vector2(-0.009, 0.0), Vector2(0.0, 0.009)]:
		var a := az + d.x
		var e := clampf(er + d.y, -PI / 2.0, PI / 2.0)
		var dir := Vector3(cos(a) * cos(e), sin(e), sin(a) * cos(e))
		if not _ray(eye, eye + dir * VIEW_LEN, VIS_LAYER | VIEWS_LAYER).is_empty():
			return false
	return true


func _check_views() -> void:
	_void_rays.clear()
	var every := int(VIEW_EVERY[_world])
	var elev: Array = [-75.0, -35.0, -12.0, 0.0, 25.0, 60.0, 90.0] if _world == "city" else [-75.0, -35.0, -12.0]
	for k: Vector3i in _samples:
		if posmod(k.x, every) != 0 or posmod(k.z, every) != 0:
			continue
		var eye: Vector3 = _samples[k] + Vector3.UP * EYE + GRID_OFF
		for e: float in elev:
			var n := 1 if e == 90.0 else 24
			for i in n:
				var az := TAU * i / n
				var er := deg_to_rad(e)
				var dir := Vector3(cos(az) * cos(er), sin(er), sin(az) * cos(er))
				if _ray(eye, eye + dir * VIEW_LEN, VIS_LAYER | VIEWS_LAYER).is_empty() and _void_too(eye, az, er):
					_void_rays.append([eye.x, eye.y, eye.z, dir.x, dir.y, dir.z])
					_add("VOID_VIEW", eye, "the void through a gap, looking %s" % _dir_name(dir), 0.0, {"dir": dir})


static func _dir_name(d: Vector3) -> String:
	if d.y > 0.95:
		return "straight up"
	var az := fposmod(rad_to_deg(atan2(-d.z, d.x)), 360.0)
	var names := ["east", "north-east", "north", "north-west", "west", "south-west", "south", "south-east"]
	var s: String = names[int(round(az / 45.0)) % 8]
	return "%s, %d deg %s" % [s, absi(int(round(rad_to_deg(asin(d.y))))), "down" if d.y < 0.0 else "up"]


# ------------------------------------------------------------------ props

func _check_props() -> void:
	for p: Dictionary in _props:
		var nm := String(p.name)
		var label := "%s [%s]" % [nm, p.chunk]
		if _only != "" and String(p.chunk) != _only:
			continue
		if _has(nm, FLY):
			continue
		var box: AABB = p.aabb
		var rid: RID = p.rid
		var ex: Array[RID] = [rid]
		var c := box.get_center()
		var bottom := box.position.y
		if box.size.length() < 0.05:
			continue
		# touching anything at all?
		var q := PhysicsShapeQueryParameters3D.new()
		var bs := BoxShape3D.new()
		bs.size = box.size + Vector3.ONE * 0.2
		q.shape = bs
		q.transform = Transform3D(Basis.IDENTITY, c)
		q.collision_mask = VIS_LAYER
		q.exclude = ex
		var touching := _space.intersect_shape(q, 4)
		if touching.is_empty():
			var below := _ray(Vector3(c.x, bottom, c.z), Vector3(c.x, bottom - 40.0, c.z), VIS_LAYER, ex)
			var gap := bottom - (below.position as Vector3).y if not below.is_empty() else 40.0
			_add("PROP_FLOAT", c, "%s touches nothing (%.2f m over what's below)" % [label, gap], gap)
			continue
		if _has(nm, HANG):
			continue
		# a standing prop: what's under its foot, and where is the floor?
		var pts := [Vector2(0, 0), Vector2(0.3, 0.3), Vector2(-0.3, 0.3), Vector2(0.3, -0.3), Vector2(-0.3, -0.3)]
		var supported := false
		var gaps: Array[float] = []
		var sunk := 0
		var sunk_d := 0.0
		for o: Vector2 in pts:
			var x := c.x + o.x * box.size.x
			var z := c.z + o.y * box.size.z
			var h := _ray(Vector3(x, bottom + minf(0.5, box.size.y * 0.5), z), Vector3(x, bottom - 3.0, z), VIS_LAYER, ex)
			if not h.is_empty():
				var g := bottom - (h.position as Vector3).y
				gaps.append(g)
				if g <= FLOAT_GAP:
					supported = true
			# the architecture's floor from above (through anything else standing here)
			var top := box.end.y + 0.2
			var ex2: Array[RID] = [rid]
			for j in 4:
				var a := _ray(Vector3(x, top, z), Vector3(x, bottom - 0.6, z), VIS_LAYER, ex2)
				if a.is_empty():
					break
				if _arch.has(a.rid) and (a.normal as Vector3).y > 0.7 and _has(_name_of(a), TERRAIN):
					break                                 # (bedded into the ground: by design outdoors)
				if _arch.has(a.rid) and (a.normal as Vector3).y > 0.7:
					var d := (a.position as Vector3).y - bottom
					# (a tall prop standing on the floor below, up through a deck -- gate pillars through the wall walk:
					# the deck isn't its floor)
					var through := false
					if d > 1.0:
						var ex3: Array[RID] = ex2.duplicate()
						ex3.append(a.rid)
						var low := _ray((a.position as Vector3) + Vector3.DOWN * 0.1, Vector3(x, bottom - 0.6, z), VIS_LAYER, ex3)
						through = not low.is_empty() and (low.normal as Vector3).y > 0.7
					if d > SUNK_DEPTH and d < box.size.y and not through:
						sunk += 1
						sunk_d = maxf(sunk_d, d)
					break
				ex2.append(a.rid)
		if not supported and not gaps.is_empty() and gaps.min() < 3.0 and not _held(q, box):
			_add("PROP_FLOAT", c, "%s hangs %.2f m over the floor" % [label, gaps.min()], gaps.min())
		elif not supported and gaps.is_empty() and not _held(q, box):
			_add("PROP_FLOAT", c, "%s stands on nothing" % label, 3.0)
		if sunk >= 3 and _floor_up_beside(box, bottom, rid):
			_add("PROP_SUNK", c, "%s sunk %.2f m into the floor" % [label, sunk_d], sunk_d)
		# into a wall? (not a door: it stands in its wall)
		if _has(nm, DOOR) and not _has(nm, NOT_DOOR):
			continue
		var y := bottom + minf(0.6, box.size.y * 0.5)
		for ax in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
			var half := absf((ax as Vector3).dot(box.size)) * 0.5
			var from := Vector3(c.x, y, c.z)
			var a := _ray(from, from + (ax as Vector3) * half, VIS_LAYER, ex)
			if a.is_empty() or not _arch.has(a.rid):
				continue
			if _has(_name_of(a), TERRAIN) or _same_assembly(nm, _name_of(a)):
				continue                                  # (bedded into a slope outdoors; a part of its own machine)
			var depth := half - from.distance_to(a.position)
			if depth > IN_WALL and depth > half * 0.5:
				_add("PROP_IN_WALL", c, "%s %.2f m into %s" % [label, depth, _name_of(a)], depth, {"dir": ax})
				break


## True if prop `a` and the piece it meets are parts of one thing: "SupplyCamp_Crawler_Wheels" and
## "SupplyCamp_Crawler_Body", "RelayStation_Mast_Dish" and "RelayStation_Mast" (their names agree up to the part).
static func _same_assembly(a: String, b: String) -> bool:
	var pa := a.trim_prefix("SFW_").split("_")
	var pb := b.trim_prefix("SFW_").split("_")
	return pa.size() >= 3 and pb.size() >= 2 and pa[0] == pb[0] and pa[1] == pb[1]


## Held by what it touches low down: a contact in the lower 40 % of it (resting on a ledge or a bracket, a screen
## on its cabinet's face, a tabletop on its pedestal). One touching it only up top or not at all, over a gap, floats.
func _held(q: PhysicsShapeQueryParameters3D, box: AABB) -> bool:
	var pts := _space.collide_shape(q, 32)
	var low := box.position.y + box.size.y * 0.4 + 0.1
	var high := box.end.y - box.size.y * 0.15 - 0.05
	for i in range(1, pts.size(), 2):
		var y := (pts[i] as Vector3).y
		if y <= low or y >= high:                # (resting on something, or hung from above: a pendant lamp's cable)
			return true
	return false


# ------------------------------------------------------------------ furniture and signs

func _is_furniture(nm: String) -> bool:
	return _has(nm, FURNITURE) and not _has(nm, NOT_FURNITURE) and not _has(nm, ARCH)


func _check_furniture() -> void:
	for p: Dictionary in _props:
		_prop_of[p.rid] = p
	for p: Dictionary in _props:
		var nm := String(p.name)
		if not _is_furniture(nm) or (_only != "" and String(p.chunk) != _only):
			continue
		var label := "%s [%s]" % [nm, p.chunk]
		var box: AABB = p.aabb
		var rid: RID = p.rid
		var ex: Array[RID] = [rid]
		var c := box.get_center()
		var bottom := box.position.y
		# what it stands on
		var on := {}
		var on_floor := 0
		var on_own := 0                                # (on a part of its own piece: a top on its base)
		for o: Vector2 in [Vector2(0, 0), Vector2(0.3, 0.3), Vector2(-0.3, 0.3), Vector2(0.3, -0.3), Vector2(-0.3, -0.3)]:
			var x := c.x + o.x * box.size.x
			var z := c.z + o.y * box.size.z
			var h := _ray(Vector3(x, bottom + minf(0.3, box.size.y * 0.4), z), Vector3(x, bottom - 0.4, z), VIS_LAYER, ex)
			if h.is_empty() or bottom - (h.position as Vector3).y > FLOAT_GAP + 0.05:
				continue
			var under: Variant = _prop_of.get(h.rid)
			if under != null and _is_furniture(String((under as Dictionary).name)) and not _one_piece(nm, String((under as Dictionary).name)):
				on[String((under as Dictionary).name)] = int(on.get(String((under as Dictionary).name), 0)) + 1
			else:
				on_floor += 1
				if under != null and _one_piece(nm, String((under as Dictionary).name)):
					on_own += 1
		var top_on := ""
		for k: String in on:
			if int(on[k]) >= 2:
				top_on = k
		if top_on != "":
			_add("FURN_STACKED", c, "%s stands on %s" % [label, top_on], 1.0)
			continue
		# up on something over the floor: the walkable floor round it is well below its foot, and what holds it up ends
		# within a stride of it on most sides (a table top, a crate -- not a deck or a dais)
		var np := NavigationServer3D.map_get_closest_point(_map, Vector3(c.x, bottom, c.z))
		if on_own < 2 and Vector2(np.x - c.x, np.z - c.z).length() < 2.5 and bottom - np.y > FURN_RAISED:
			var ends := 0
			for o: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
				var x := c.x + o.x * (box.size.x * 0.5 + 0.6)
				var z := c.z + o.y * (box.size.z * 0.5 + 0.6)
				var h := _ray(Vector3(x, bottom + 0.1, z), Vector3(x, bottom - 0.3, z), VIS_LAYER, ex)
				if h.is_empty():
					ends += 1
			if ends >= 2 and not _held_by_own(p):            # (a chair at a table's edge: two sides over the top)
				_add("FURN_STACKED", c, "%s stands %.2f m up over the floor" % [label, bottom - np.y], bottom - np.y)
				continue
		# inside other furniture: its core (the middle 60 % across, from 0.2 m up) meets another piece's faces
		var q := PhysicsShapeQueryParameters3D.new()
		var bs := BoxShape3D.new()
		var hy := maxf(0.1, box.size.y * 0.7 - 0.2)
		bs.size = Vector3(box.size.x * 0.6, hy, box.size.z * 0.6)
		q.shape = bs
		q.transform = Transform3D(Basis.IDENTITY, Vector3(c.x, bottom + 0.2 + hy * 0.5, c.z))
		q.collision_mask = VIS_LAYER
		q.exclude = ex
		var inside := ""
		for hit: Dictionary in _space.intersect_shape(q, 8):
			var other: Variant = _prop_of.get(hit.rid)
			if other != null and _is_furniture(String((other as Dictionary).name)) and (other as Dictionary).rid != rid \
					and not _one_piece(nm, String((other as Dictionary).name)):
				inside = String((other as Dictionary).name)
				break
		if inside != "":
			_add("FURN_CLIP", c, "%s is inside %s" % [label, inside], 1.0)
			continue
		# a seat with something over it (pushed in under a table top)
		if _has(nm, SEATS):
			var up := _ray(Vector3(c.x, bottom + 0.3, c.z), Vector3(c.x, bottom + SEAT_CLEAR, c.z), VIS_LAYER, ex)
			if not up.is_empty() and (up.position as Vector3).y > box.end.y - 0.05 and not _one_piece(nm, _name_of(up)):
				_add("FURN_CLIP", c, "%s is pushed in under %s" % [label, _name_of(up)], 1.0)


## Held up by a part of its own piece (a table top on its base, a cross on its cabinet's doors): their boxes touch.
func _held_by_own(p: Dictionary) -> bool:
	var box: AABB = (p.aabb as AABB).grow(0.05)
	for o: Dictionary in _props:
		if o.rid != p.rid and _one_piece(String(p.name), String(o.name)) and box.intersects(o.aabb):
			return true
	return false


## Two loose parts of one merged furniture mesh ("X#3", "X#4": a table's top and its pedestal) are one piece.
static func _one_piece(a: String, b: String) -> bool:
	if a.contains("#") and b.contains("#") and a.get_slice("#", 0) == b.get_slice("#", 0):
		return true
	# a built piece's named parts ("Galley_Stool_01" + "_Seat", "TallTable_02_Top" on "_Base", a counter's "_Top" on
	# its "_Panels_A", the papers on "MedBay_Desk"): with the part words off the end, one name starts the other
	var x := _piece_base(a)
	var y := _piece_base(b)
	return x != "" and y != "" and (x.begins_with(y) or y.begins_with(x))


## A furniture name without "#n", "_NoCol" and its trailing part words (PIECE_PARTS, a single capital: "Panels_A").
static func _piece_base(n: String) -> String:
	var segs := n.get_slice("#", 0).trim_suffix("_NoCol").split("_")
	while segs.size() > 1 and (segs[-1] in PIECE_PARTS or (segs[-1].length() == 1 and segs[-1] == segs[-1].to_upper() and not segs[-1].is_valid_int())):
		segs.resize(segs.size() - 1)
	return "_".join(segs)


## A ray that passes through signs (the merged sign sheets are architecture to the other checks): the first thing
## that isn't one.
func _ray_past_signs(from: Vector3, to: Vector3) -> Dictionary:
	var ex: Array[RID] = []
	for i in 6:
		var h := _ray(from, to, VIS_LAYER, ex)
		if h.is_empty() or not _has(_name_of(h), SIGN_SRC):
			return h
		ex.append(h.rid)
	return {}


func _check_signs() -> void:
	# into walls: from just in front of its face, along its face to each edge; a wall met on the way cuts it off
	for sg: Dictionary in _signs:
		if _only != "" and String(sg.chunk) != _only:
			continue
		var c: Vector3 = sg.c
		var n: Vector3 = sg.n
		var front := n
		var fwd := _ray_past_signs(c + n * (float(sg.ht) + 0.02), c + n * 0.5)
		var back := _ray_past_signs(c - n * (float(sg.ht) + 0.02), c - n * 0.5)
		if not fwd.is_empty() and back.is_empty():
			front = -n
		var face := c + front * (float(sg.ht) + 0.04)
		var worst := 0.0
		var what := ""
		var wdir := Vector3.ZERO
		var free := {}                                 # (room on each side, for the fix: tools/blender/outpost42_placement.py)
		for ax: Array in [[sg.u, sg.hu], [-(sg.u as Vector3), sg.hu], [sg.v, sg.hv], [-(sg.v as Vector3), sg.hv]]:
			var d: Vector3 = ax[0]
			var half: float = ax[1]
			var h := _ray_past_signs(face, face + d * half)
			if h.is_empty() or _has(_name_of(h), TERRAIN):
				continue
			var past := half - face.distance_to(h.position)
			if past > SIGN_INTO and past > half * 0.12 and past > worst:
				worst = past
				what = _name_of(h)
				wdir = d
		if worst > 0.0:
			# the room the other way, from the sign's edge there (the fix slides it back that far at most)
			var opp := _ray_past_signs(face, face - wdir * (float(sg.hu) * absf(wdir.dot(sg.u)) + float(sg.hv) * absf(wdir.dot(sg.v)) + 3.0))
			var room := 3.0 if opp.is_empty() else face.distance_to(opp.position) - (float(sg.hu) * absf(wdir.dot(sg.u)) + float(sg.hv) * absf(wdir.dot(sg.v)))
			_add("SIGN_IN_WALL", c, "%s [%s] runs %.2f m into %s" % [sg.name, sg.chunk, worst, what], worst,
				{"dir": wdir, "room": maxf(room, 0.0), "face": face, "n": (face - c).normalized()})
	# two in one spot
	var grid := {}
	for i in _signs.size():
		var c: Vector3 = _signs[i].c
		var k := Vector3i(floori(c.x / 4.0), floori(c.y / 4.0), floori(c.z / 4.0))
		if not grid.has(k):
			grid[k] = []
		(grid[k] as Array).append(i)
	for i in _signs.size():
		var a: Dictionary = _signs[i]
		if _only != "" and String(a.chunk) != _only:
			continue
		var ca: Vector3 = a.c
		var k0 := Vector3i(floori(ca.x / 4.0), floori(ca.y / 4.0), floori(ca.z / 4.0))
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				for dz in [-1, 0, 1]:
					for j: int in grid.get(k0 + Vector3i(dx, dy, dz), []):
						if j <= i:
							continue
						var why := _sign_clash(a, _signs[j])
						if why != "":
							_add("SIGN_OVERLAP", (ca + (_signs[j].c as Vector3)) * 0.5, "%s [%s] %s %s" % [a.name, a.chunk, why,
								_signs[j].name], 1.0, {"ca": ca, "cb": _signs[j].c, "areas": [float(a.hu) * float(a.hv),
								float(_signs[j].hu) * float(_signs[j].hv)]})


## How two signs clash: "cuts through" (one passes through the other's face) or "overlaps" (in one plane, partly over
## each other); "" if they don't -- apart, or one wholly inside the other (a word on its plate: one sign).
static func _sign_clash(a: Dictionary, b: Dictionary) -> String:
	if (a.c as Vector3).distance_to(b.c) > float(a.hu) + float(a.hv) + float(b.hu) + float(b.hv):
		return ""
	if _same_sign(String(a.name), String(b.name)):
		return ""
	# b's face sampled on a grid, measured in a's frame
	var inside := 0
	var pos := 0
	var neg := 0
	var total := 0
	for i in 7:
		for j in 5:
			var p: Vector3 = (b.c as Vector3) + (b.u as Vector3) * float(b.hu) * (i / 3.0 - 1.0) + (b.v as Vector3) * float(b.hv) * (j / 2.0 - 1.0)
			total += 1
			var d := p - (a.c as Vector3)
			if absf(d.dot(a.u)) > float(a.hu) - 0.02 or absf(d.dot(a.v)) > float(a.hv) - 0.02:
				continue
			inside += 1
			var t := d.dot(a.n)
			if t > float(a.ht) + 0.03:
				pos += 1
			elif t < -float(a.ht) - 0.03:
				neg += 1
	var parallel := absf((a.n as Vector3).dot(b.n)) > 0.9
	if not parallel and pos > 0 and neg > 0:
		return "cuts through"
	if parallel and inside > 0:
		var gap := absf(((b.c as Vector3) - (a.c as Vector3)).dot(a.n))
		var share := float(inside) / total
		var a_area := float(a.hu) * float(a.hv)
		var b_area := float(b.hu) * float(b.hv)
		# (one wholly within the other: a word on its plate, a screen in its frame)
		if gap < 0.25 and share < 0.9 and share > 0.15 and not _covers(a, b) and not _covers(b, a) and minf(a_area, b_area) > 0.04:
			return "overlaps"
	return ""


## a's rectangle holds all of b's (in a's plane, a few cm to spare).
static func _covers(a: Dictionary, b: Dictionary) -> bool:
	for su in [-1.0, 1.0]:
		for sv in [-1.0, 1.0]:
			var p: Vector3 = (b.c as Vector3) + (b.u as Vector3) * float(b.hu) * su + (b.v as Vector3) * float(b.hv) * sv
			var d := p - (a.c as Vector3)
			if absf(d.dot(a.u)) > float(a.hu) + 0.06 or absf(d.dot(a.v)) > float(a.hv) + 0.06:
				return false
	return true


## Parts of one sign: "Tram_Station_3_Sign_Plate" and "Tram_Station_3_Sign_Text" (the same name up to the part).
static func _same_sign(a: String, b: String) -> bool:
	var ka := a.get_slice("#", 0)
	var kb := b.get_slice("#", 0)
	for part in ["_Plate", "_Text", "_Sub"]:
		ka = ka.replace(part, "")
		kb = kb.replace(part, "")
	if a.contains("#") and b.contains("#") and a.get_slice("#", 0) == b.get_slice("#", 0):
		# (two loose parts of one merged sheet: two signs -- unless the sheet is one pack billboard, frame and face)
		return _has(a.get_slice("#", 0), ONE_MODEL_SIGNS)
	return ka.trim_suffix("_NoCol") == kb.trim_suffix("_NoCol")


# ------------------------------------------------------------------ stairs and doors

func _check_ways() -> void:
	var flights: Array = []                    # [name, foot, top]
	if _world == "city":
		for s: Dictionary in (Outpost42City._json(Outpost42City.DIR + "stairs.json").get("stairs", []) as Array):
			flights.append([String(s.name), _v(s.foot), _v(s.top)])
	elif _world == "ashfall":
		for nm in ["MainHall_Stair", "Walkway_Stair_East", "Walkway_Stair_North", "Walkway_Stair_West"]:
			var n := _scene.find_child(nm, true, false) as Node3D
			if n:
				flights.append(_ends(nm, n))
	else:
		for nm in ["WorkersBlock_StairRamp", "PumpStation_BasementRamp"]:
			var n := _scene.find_child(nm, true, false) as Node3D
			if n:
				flights.append(_ends(nm, n))
	var start := NavigationServer3D.map_get_closest_point(_map, _spawn)
	for f: Array in flights:
		if (f[1] as Vector3) == Vector3.INF:
			_add("STAIR_NOWHERE", f[2], "%s: its two ends not found" % f[0])
			continue
		var foot: Vector3 = f[1]
		var top: Vector3 = f[2]
		var along := (top - foot) * Vector3(1, 0, 1)
		along = along.normalized()
		for end in [[foot - along * 0.8, "foot"], [top + along * 0.8, "top"]]:
			var at: Vector3 = end[0]
			if not _on_nav(at, 1.0, 0.6):
				_add("STAIR_NOWHERE", at, "%s: no walkable ground at its %s" % [f[0], end[1]])
				continue
			# (query_path, no polygon limit: map_get_path stops at 4096 polygons, short of the far side of the city
			# at 0.15 m cells)
			var q := NavigationPathQueryParameters3D.new()
			q.map = _map
			q.start_position = start
			q.target_position = NavigationServer3D.map_get_closest_point(_map, at)
			q.path_search_max_polygons = 0
			var res := NavigationPathQueryResult3D.new()
			NavigationServer3D.query_path(q, res)
			var path := res.path
			if path.is_empty() or path[path.size() - 1].distance_to(at) > 1.5:
				_add("STAIR_NOWHERE", at, "%s: its %s can't be reached from the arrival (the path ends at %s)" % [f[0], end[1],
					(path[path.size() - 1] as Vector3).snapped(Vector3.ONE * 0.1) if not path.is_empty() else "nowhere"])
	for p: Dictionary in _props:
		var nm := String(p.name)
		if _only != "" and String(p.chunk) != _only:
			continue
		if not _has(nm, DOOR) or _has(nm, NOT_DOOR) or (p.aabb as AABB).size.y < DOOR_MIN_H:
			continue
		_check_door(p)
		_door_level(p)
	if _world == "city":
		_fronts_on_stairs()


## A door standing across steps: the floor under its two ends (along its width) at different heights.
func _door_level(p: Dictionary) -> void:
	var box: AABB = p.aabb
	var c := box.get_center()
	var w := Vector3.RIGHT if box.size.x > box.size.z else Vector3.BACK
	var half := absf(w.dot(box.size)) * 0.5 - 0.15
	var ys: Array[float] = []
	for s: float in [-1.0, 1.0]:
		var e := c + w * half * s
		var h := _ray(Vector3(e.x, box.position.y + 0.6, e.z), Vector3(e.x, box.position.y - 1.5, e.z), WORLD)
		if h.is_empty():
			return
		ys.append((h.position as Vector3).y)
	if absf(ys[0] - ys[1]) > 0.35:
		_add("DOOR_ON_STAIRS", c, "%s stands across steps (its ends' floors %.2f m apart)" % [p.name, absf(ys[0] - ys[1])],
			absf(ys[0] - ys[1]))


## The city's doors and shop fronts (Door_* markers: a front `width` wide, its face across the marker's X) against its
## flights (stairs.json: foot, top, width): a front whose face crosses a flight's band, at the flight's height, stands on
## the stairs or across their way.
func _fronts_on_stairs() -> void:
	var flights: Array = Outpost42City._json(Outpost42City.DIR + "stairs.json").get("stairs", [])
	for mk: String in _city.markers:
		if not mk.begins_with("Door_"):
			continue
		var xf: Transform3D = _city.markers[mk].xform
		var props: Dictionary = _city.marker_props(mk)
		var width := float(props.get("width", 2.0))
		var across := xf.basis.x.normalized()
		for f: Dictionary in flights:
			var foot := _v(f.foot)
			var top := _v(f.top)
			var along := Vector3(top.x - foot.x, 0.0, top.z - foot.z)
			var run := along.length()
			along /= run
			var side := Vector3(-along.z, 0.0, along.x)
			var hits := 0
			for i in 9:
				var q := xf.origin + across * width * (i / 8.0 - 0.5)
				var d := q - foot
				var a := d.dot(along)
				if absf(d.dot(side)) > float(f.width) * 0.5 + 0.1:
					continue
				if a >= 0.0 and a <= run:
					# (on the flight: steps there within a doorway's height of the front's floor -- not high overhead --
					# or going down under it: a front standing over a stairwell)
					var h := lerpf(foot.y, top.y, a / run)
					if h > q.y - 4.0 and h < q.y + 4.0:
						hits += 1
				elif i == 4 and a > -0.6 and a < run + 0.6 and absf(q.y - (foot.y if a < 0.0 else top.y)) < 0.5:
					hits += 2                                       # (its middle on a landing, a stride out)
			if hits >= 2:
				_add("DOOR_ON_STAIRS", xf.origin, "%s (%s, %s) stands across the flight %s" % [mk, props.get("role", "?"),
					props.get("label", ""), f.name], 1.0)
				break


static func _v(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


## A flight model's low and high ends: along its long side, the floor heights at both ends.
func _ends(nm: String, n: Node3D) -> Array:
	var box := AABB()
	var first := true
	for m in n.find_children("*", "MeshInstance3D", true, true) + ([n] if n is MeshInstance3D else []):
		var b := (m as MeshInstance3D).global_transform * (m as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	if first:
		return [nm, Vector3.INF, n.global_position]
	var c := box.get_center()
	var ax := Vector3.RIGHT * box.size.x * 0.5 if box.size.x > box.size.z else Vector3.BACK * box.size.z * 0.5
	var ends := []
	for s: float in [-1.0, 1.0]:
		var e := c + ax * s * 0.92
		var h := _ray(Vector3(e.x, box.end.y + 1.0, e.z), Vector3(e.x, box.position.y - 1.0, e.z), WORLD)
		ends.append(Vector3(e.x, (h.position as Vector3).y if not h.is_empty() else box.position.y, e.z))
	if (ends[0] as Vector3).y > (ends[1] as Vector3).y:
		ends.reverse()
	return [nm, ends[0], ends[1]]


func _check_door(p: Dictionary) -> void:
	var box: AABB = p.aabb
	var xf: Transform3D = p.xf
	var c := box.get_center()
	# its face: the thinner of its two horizontal sides
	var n := Vector3.RIGHT if box.size.x < box.size.z else Vector3.BACK
	var foot := box.position.y
	var open := 0
	var drop := false
	for s: float in [-1.0, 1.0]:
		var side := Vector3(c.x, foot, c.z) + n * s * (absf(n.dot(box.size)) * 0.5 + 0.7)
		var fl := _ray(side + Vector3.UP * 0.5, side + Vector3.DOWN * 1.0, WORLD)
		# (from just outside its face: an instanced door's own collision is part of its chunk's one body)
		var face := Vector3(c.x, foot + 1.0, c.z) + n * s * (absf(n.dot(box.size)) * 0.5 + 0.05)
		var wall := _ray(face, side + Vector3.UP * 1.0 + n * s * 0.3, WORLD)
		if not fl.is_empty() and wall.is_empty():
			open += 1
		elif fl.is_empty() and wall.is_empty():
			var deep := _ray(side + Vector3.UP * 0.5, side + Vector3.DOWN * 60.0, WORLD)
			if deep.is_empty() or foot - (deep.position as Vector3).y > 1.2:
				drop = true
	if drop:
		_add("DOOR_DROP", c, "%s opens onto a drop" % p.name)
	elif open == 0:
		_add("DOOR_NOWHERE", c, "%s: no open floor on either side" % p.name)


# ------------------------------------------------------------------ the report

const FAIL := ["FLOOR_HOLE", "UNSEEN_FLOOR", "FALL_VOID", "VOID_VIEW", "NAV_HOLE", "PROP_FLOAT", "PROP_SUNK",
	"PROP_IN_WALL", "STAIR_NOWHERE", "DOOR_NOWHERE", "DOOR_DROP", "FURN_STACKED", "FURN_CLIP", "SIGN_OVERLAP",
	"SIGN_IN_WALL", "DOOR_ON_STAIRS"]


func _allowed(f: Dictionary) -> String:
	for a: Dictionary in _allow:
		if String(a.get("world", _world)) != _world or String(a.get("type", f.type)) != String(f.type):
			continue
		if a.has("what") and not String(f.what).contains(String(a.what)):
			continue
		if a.has("near"):
			var at: Vector3 = f.at
			if at.distance_to(_v(a.near)) > float(a.get("radius", 3.0)):
				continue
		return String(a.get("why", "allowed"))
	return ""


func _report() -> int:
	# clusters: one finding per spot (CLUSTER m, else 2 m) and type
	var groups: Array = []
	for f: Dictionary in _findings:
		var r := float(CLUSTER.get(f.type, 2.0))
		var put := false
		for g: Dictionary in groups:
			if g.type == f.type and (g.at as Vector3).distance_to(f.at) < r and (g.what as String).get_slice(" ", 0) == (f.what as String).get_slice(" ", 0):
				g.n += 1
				g.value = maxf(float(g.value), float(f.value))
				put = true
				break
		if not put:
			var g := f.duplicate()
			g.n = 1
			groups.append(g)
	var by_type := {}
	var fails := 0
	var out: Array = []
	for g: Dictionary in groups:
		var why := _allowed(g)
		var fail: bool = g.type in FAIL and why == ""
		by_type[g.type] = int(by_type.get(g.type, 0)) + 1
		if fail:
			fails += 1
		var at: Vector3 = g.at
		var rec := {"type": g.type, "at": [snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01)], "what": g.what,
			"value": snappedf(float(g.value), 0.01), "n": g.n, "fail": fail, "allowed": why}
		if g.has("dir"):
			var d: Vector3 = g.dir
			rec["dir"] = [snappedf(d.x, 0.01), snappedf(d.y, 0.01), snappedf(d.z, 0.01)]
		if g.has("room"):
			rec["room"] = snappedf(float(g.room), 0.01)
		for k: String in ["ca", "cb"]:
			if g.has(k):
				var v: Vector3 = g[k]
				rec[k] = [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]
		if g.has("areas"):
			rec["areas"] = g.areas
		out.append(rec)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return [int(a.fail), String(a.type)] > [int(b.fail), String(b.type)] if a.fail != b.fail or a.type != b.type else int(a.n) > int(b.n))
	var limit := 400
	for rec: Dictionary in out:
		if not rec.fail and rec.type != "LEDGE":
			continue
		if limit <= 0:
			break
		limit -= 1
		var at: Array = rec.at
		print("[integrity]   %s %-13s (%7.1f, %5.1f, %7.1f) x%-3d %s%s" % ["FAIL" if rec.fail else "info", rec.type, at[0], at[1], at[2], rec.n, rec.what,
			("  [allowed: %s]" % rec.allowed) if rec.allowed != "" else ""])
	print("[integrity] %s: %d spots by type %s; %d fail" % [_world, out.size(), by_type, fails])
	var path := TestEnv.dir().path_join(_world + ".json")
	var fh := FileAccess.open(path, FileAccess.WRITE)
	if fh:
		fh.store_string(JSON.stringify({"world": _world, "findings": out}, "\t"))
		fh.close()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SPOTS_DIR))
	var spots := FileAccess.open(SPOTS_DIR + _world + "_spots.json", FileAccess.WRITE)
	if spots:
		spots.store_string(JSON.stringify(out.filter(func(r: Dictionary) -> bool: return r.fail), "\t"))
		spots.close()
	if fails > 0:
		_ok = false
	return fails
