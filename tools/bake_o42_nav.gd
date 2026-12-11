extends SceneTree
## Outpost-42's navigation, baked offline (the game never queries it: Outpost42City has no navigation map):
##   assets/models/zones/outpost42/city/nav.res      the city's navmesh (city space), from every chunk's collision and
##                                                   the MultiMesh placements' (tools/verify_outpost42.gd checks every
##                                                   NPC is reachable from the arrival on it)
##   assets/models/zones/outpost42/city/routes.json  where the crowds walk (O42People): per chunk, ROUTES_PER loops of
##                                                   stops -- a seat to sit on, a shopfront or stall to browse, an arcade
##                                                   cabinet, a telescope, a notice board, somewhere to stand -- with the
##                                                   walked path of each leg; "patrols": security's beats (a spoke's
##                                                   length, an arc of the ring)
## Run after outpost42_export.py + import:  godot --headless --path . -s res://tools/bake_o42_nav.gd

const DIR := "res://assets/models/zones/outpost42/city/"
const ROUTES_PER := {"default": 7, "sector": 3, "RingPromenade_Arch": 10, "Boulevards_Arch": 8}
const STOPS := 4
const SEED := 4242
## Stops: marker prefix -> [act, stand-off in front (m), dwell range s]
const POI := {
	"Sit_": ["sit", 0.55, [25.0, 70.0]],
	"NPC_Vendor_": ["shop", 1.6, [6.0, 14.0]],
	"NPC_StreetVendor_": ["shop", 1.6, [5.0, 12.0]],
	"NPC_BlackMarket_Vendor_": ["shop", 1.5, [6.0, 12.0]],
	"Arcade_Cabinet_": ["arcade", 0.9, [20.0, 45.0]],
	"Telescope_": ["look", 0.8, [10.0, 20.0]],
	"NoticeBoard_": ["look", 1.5, [6.0, 12.0]],
	"HoloCard_Table_": ["look", 1.4, [8.0, 16.0]],
	"Chess_Table_": ["look", 1.4, [8.0, 16.0]],
	"Craft_": ["look", 1.3, [8.0, 14.0]],
}

const TestEnv := preload("res://tools/test_env.gd")

var _city: Outpost42City
var _map: RID
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	if not TestEnv.start(self, "bake_o42_nav", ""):
		return
	_run()


func _run() -> void:
	var root3 := Node3D.new()
	root3.name = "Bake"
	root.add_child(root3)
	current_scene = root3
	await process_frame
	_city = Outpost42City.new()
	_city.name = "Outpost42City"
	root3.add_child(_city)
	_city.global_position = Vector3.ZERO
	for k: String in _city.chunks:
		if k != "Views":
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
	# adds it: the bake adds every one itself -- without this it baked an empty city)
	for k: String in _city.chunks:
		if _city.chunks[k].state == "ready":
			_city._add_built(k)
	for i in 3:
		await physics_frame
	print("[o42_nav] chunks in: %s" % [_city.loaded_chunks()])
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.cell_size = 0.15         # (0.3 ceiled the 0.45 m agent radius to 0.6: a 3 m door at 45 deg to the grid was a coin toss)
	nm.cell_height = 0.2
	nm.agent_radius = 0.45
	nm.agent_height = 1.8
	nm.agent_max_climb = 0.5
	nm.agent_max_slope = 46.0
	nm.region_min_size = 8.0
	nm.edge_max_error = 1.6
	nm.filter_baking_aabb = AABB(Vector3(-235.0, -14.0, -235.0), Vector3(470.0, 46.0, 470.0))   # (the shrunk city, with room)
	if OS.get_environment("O42_NAV_RAY") != "":        # (debug: what the physics hits along a line: x0,z0,x1,z1)
		var g := OS.get_environment("O42_NAV_RAY").split(",")
		var ss := _city.get_world_3d().direct_space_state
		for h: float in [0.1, 0.3, 0.6, 1.0, 1.6]:
			var a := Vector3(float(g[0]), h, float(g[1]))
			var b := Vector3(float(g[2]), h, float(g[3]))
			var hit := ss.intersect_ray(PhysicsRayQueryParameters3D.create(a, b))
			print("[o42_nav] ray h%.1f: %s" % [h, ("%s at %s" % [_city.get_path_to(hit.collider), (hit.position as Vector3).snappedf(0.01)]) if not hit.is_empty() else "clear"])
		var down := ss.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(float(g[2]), 3.0, float(g[3])), Vector3(float(g[2]), -1.0, float(g[3]))))
		print("[o42_nav] down: %s" % [("%s at %s" % [_city.get_path_to(down.collider), down.position]) if not down.is_empty() else "clear"])
	if OS.get_environment("O42_NAV_DROP") != "":       # (debug: bake without the colliders whose path names any of these)
		var pats := OS.get_environment("O42_NAV_DROP").split(",")
		var dropped := 0
		for b in _city.find_children("*", "CollisionObject3D", true, false):
			var path := String(_city.get_path_to(b))
			for pt in pats:
				if path.contains(pt):
					b.get_parent().remove_child(b)
					dropped += 1
					break
		print("[o42_nav] debug: dropped %d colliders matching %s" % [dropped, pats])
	var src := NavigationMeshSourceGeometryData3D.new()
	var t0 := Time.get_ticks_msec()
	NavigationServer3D.parse_source_geometry_data(nm, src, _city)
	print("[o42_nav] parsed in %d ms" % (Time.get_ticks_msec() - t0))
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	print("[o42_nav] baked in %d ms: %d polygons, %d vertices" % [Time.get_ticks_msec() - t0, nm.get_polygon_count(), nm.vertices.size()])
	ResourceSaver.save(nm, DIR + "nav.res")
	_map = NavigationServer3D.map_create()
	NavigationServer3D.map_set_cell_size(_map, nm.cell_size)
	NavigationServer3D.map_set_cell_height(_map, nm.cell_height)
	NavigationServer3D.map_set_active(_map, true)
	var region := NavigationServer3D.region_create()
	NavigationServer3D.region_set_map(region, _map)
	NavigationServer3D.region_set_navigation_mesh(region, nm)
	NavigationServer3D.map_set_link_connection_radius(_map, 4.0)
	var spawn: Vector3 = (_city.markers["Spawn_Arrival"].xform as Transform3D).origin
	for i in 600:
		await physics_frame
		if NavigationServer3D.map_get_iteration_id(_map) > 0 and NavigationServer3D.map_get_closest_point(_map, spawn) != Vector3.ZERO:
			break
	var links := links_for(_city, _map)
	for i in 120:
		await physics_frame
	_rng.seed = SEED
	var routes := {}
	var stops_by_chunk := _stops()
	var total := 0
	for k: String in stops_by_chunk:
		var list: Array = stops_by_chunk[k]
		var n := int(ROUTES_PER.get(k, ROUTES_PER.sector if k.right(2) in ["_N", "_E", "_S", "_W"] else ROUTES_PER.default))
		var out: Array = []
		var tries := 0
		while out.size() < n and tries < n * 12 and list.size() >= 2:
			tries += 1
			var r := _route(list)
			if not r.is_empty():
				out.append(r)
		routes[k] = out
		total += out.size()
		print("[o42_nav] %-20s %3d stops, %d routes" % [k, list.size(), out.size()])
	routes["patrols"] = _patrols()
	if OS.get_environment("O42_NAV_GRID") != "":       # (debug: an ASCII map of what the arrival reaches, x across, z down)
		var g := OS.get_environment("O42_NAV_GRID").split(",")
		var gfrom := spawn
		if g.size() > 5:
			gfrom = NavigationServer3D.map_get_closest_point(_map, Vector3(float(g[4]), 0.0, float(g[5])))
		var st := float(g[6]) if g.size() > 6 else 3.0
		var zf := float(g[2])
		while zf < float(g[3]):
			var row := "%6.1f " % zf
			var xf := float(g[0])
			while xf < float(g[1]):
				var xi := xf
				var zi := zf
				xf += st
				var c := NavigationServer3D.map_get_closest_point(_map, Vector3(xi, 0.0, zi))
				if Vector2(c.x - xi, c.z - zi).length() > st * 0.34 or absf(c.y) > 2.0:
					row += " "
				else:
					row += "#" if _reaches(gfrom, c) else "o"
			print(row)
			zf += st
	var reach := _npc_reach(spawn)
	routes["npc_spots"] = reach.spots
	routes["npc_talk"] = reach.talk
	routes["chatter"] = _chatter_spots(routes, spawn)
	var f := FileAccess.open(DIR + "routes.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(routes, "", false))
	f.close()
	print("[o42_nav] %d routes, %d patrols -> %sroutes.json" % [total, (routes.patrols as Dictionary).size(), DIR])
	for l in links:
		NavigationServer3D.free_rid(l)
	NavigationServer3D.free_rid(region)
	NavigationServer3D.free_rid(_map)
	quit()


## Navigation links for what the mesh can't join (tools/verify_outpost42.gd uses the same): every lift's levels (from
## each level's panel spot, snapped to the mesh) and every hidden passage (Secret_n -> Secret_n_Exit).
static func links_for(city: Outpost42City, map: RID) -> Array[RID]:
	var out: Array[RID] = []
	var pairs: Array = []
	for n in city.marker_names("Elevator_"):
		var lv: Array = city.marker_props(n).get("levels", [])
		var xf: Transform3D = city.markers[n].xform
		var f := (-xf.basis.z).normalized() * 1.4
		for k in range(1, lv.size()):
			pairs.append([Vector3(xf.origin.x, float(lv[k - 1]), xf.origin.z) + f, Vector3(xf.origin.x, float(lv[k]), xf.origin.z) + f])
	for n in city.marker_names("Secret_"):
		if city.has_marker(n + "_Exit"):
			pairs.append([(city.markers[n].xform as Transform3D).origin, (city.markers[n + "_Exit"].xform as Transform3D).origin])
	for p: Array in pairs:
		var l := NavigationServer3D.link_create()
		NavigationServer3D.link_set_map(l, map)
		NavigationServer3D.link_set_bidirectional(l, true)
		NavigationServer3D.link_set_start_position(l, NavigationServer3D.map_get_closest_point(map, p[0]))
		NavigationServer3D.link_set_end_position(l, NavigationServer3D.map_get_closest_point(map, p[1]))
		out.append(l)
	return out


## Is `p` reachable from `from` (the path ends within 1.5 m of it)?
## Where O42Life stands its chatter groups: open floor CHAT_OFFSET m to the side of the crowd's routes (so the walkers
## pass by, not through), a clear CHAT_CLEAR m round it on the same floor, reachable, CHAT_GAP m apart, CHAT_MAX a chunk.
## {chunk: [[x, y, z], ...]}.
const CHAT_OFFSET := 3.0
const CHAT_CLEAR := 1.5
const CHAT_GAP := 14.0
const CHAT_MAX := 8


func _chatter_spots(routes: Dictionary, spawn: Vector3) -> Dictionary:
	var out := {}
	var all: Array[Vector3] = []
	var total := 0
	for k: String in routes:
		if not routes[k] is Array or k in ["patrols"]:
			continue
		var line_pts: Array[Vector3] = []
		for r: Dictionary in routes[k]:
			for leg: Array in r.legs:
				for q: Array in leg:
					line_pts.append(Vector3(float(q[0]), float(q[1]), float(q[2])))
		var spots: Array = []
		for i in range(0, line_pts.size() - 1, 6):
			if spots.size() >= CHAT_MAX:
				break
			var a := line_pts[i]
			var d := line_pts[i + 1] - a
			d.y = 0.0
			if d.length() < 0.3:
				continue
			var side := Vector3(-d.z, 0.0, d.x).normalized()
			for sgn in [1.0, -1.0]:
				var c: Vector3 = a + side * CHAT_OFFSET * sgn
				var p := NavigationServer3D.map_get_closest_point(_map, c)
				if Vector2(p.x - c.x, p.z - c.z).length() > 0.25 or absf(p.y - a.y) > 0.3:
					continue
				var clear := true
				for j in 8:
					var e := p + Vector3(cos(j * TAU / 8.0), 0.0, sin(j * TAU / 8.0)) * CHAT_CLEAR
					var ep := NavigationServer3D.map_get_closest_point(_map, e)
					if Vector2(ep.x - e.x, ep.z - e.z).length() > 0.2 or absf(ep.y - p.y) > 0.25:
						clear = false
						break
				if not clear:
					continue
				var near_line := false
				for q in line_pts:
					if Vector2(q.x - p.x, q.z - p.z).length() < CHAT_OFFSET - 0.6 and absf(q.y - p.y) < 1.0:
						near_line = true
						break
				if near_line:
					continue
				var crowded := false
				for o in all:
					if o.distance_to(p) < CHAT_GAP:
						crowded = true
						break
				if crowded or not _reaches(spawn, p):
					continue
				spots.append([snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)])
				all.append(p)
				break
		out[k] = spots
		total += spots.size()
	print("[o42_nav] %d chatter spots" % total)
	return out


func _reaches(from: Vector3, p: Vector3) -> bool:
	var path := _path(from, p)
	return path.size() >= 2 and path[path.size() - 1].distance_to(p) < 1.5


## Every named NPC (NPC_* marker): where a player stands to talk to them -- a reachable point within TALK m (flat, the
## same floor) -- and, for those with none (a booth with no stair, a hall closed by a solid door model), the nearest
## reachable spot within NPC_SHIFT m (plus the drop from a raised booth), where O42People stands them instead.
## Returns {"talk": {marker: [x, y, z]}, "spots": {marker: [x, y, z, yaw]}}.
const TALK := 2.8
## Counter staff (shopkeepers, the named shops' vendors, the diner's cook, the karaoke host, the bartender).
const COUNTER := ["NPC_Shopkeeper_", "NPC_Vendor_Armor", "NPC_Vendor_Weapons", "NPC_Vendor_Consumables", "NPC_Vendor_ProfessionSupplies",
	"NPC_Vendor_General", "NPC_Cook_", "NPC_KaraokeHost", "NPC_Bartender"]
const NPC_SHIFT := 40.0


func _npc_reach(spawn: Vector3) -> Dictionary:
	var talk := {}
	var spots := {}
	for n: String in _city.markers:
		if not n.begins_with("NPC_"):
			continue
		var xf: Transform3D = _city.markers[n].xform
		var at := xf.origin
		var stand := Vector3.INF
		if COUNTER.any(func(pre: String) -> bool: return n.begins_with(pre)):                 # (behind a counter: talked to across it, from the customers' side)
			var fw := -xf.basis.z
			fw.y = 0.0
			for r: float in [1.5, 2.0, 2.5]:
				var c := NavigationServer3D.map_get_closest_point(_map, at + fw.normalized() * r)
				if Vector2(c.x - at.x, c.z - at.z).length() <= TALK and absf(c.y - at.y) < 1.5 and (c - at).dot(fw) > 0.6 and _reaches(spawn, c):
					stand = c
					break
		if stand == Vector3.INF:
			stand = _reachable_near(spawn, at, TALK, false)
		if stand != Vector3.INF:
			talk[n] = [snappedf(stand.x, 0.01), snappedf(stand.y, 0.01), snappedf(stand.z, 0.01)]
			continue
		var best := _reachable_near(spawn, at, NPC_SHIFT, true)
		if best == Vector3.INF:
			print("[o42_nav] %s: NO reachable spot near it" % n)
			continue
		var face := at - best
		face.y = 0.0
		var fw := -xf.basis.z
		var yaw := atan2(-face.x, -face.z) if face.length() > 0.3 else atan2(-fw.x, -fw.z)
		spots[n] = [snappedf(best.x, 0.01), snappedf(best.y, 0.01), snappedf(best.z, 0.01), yaw]
		talk[n] = [snappedf(best.x, 0.01), snappedf(best.y, 0.01), snappedf(best.z, 0.01)]
		var near := NavigationServer3D.map_get_closest_point(_map, at)
		var why := ("navmesh %.1f m from it, not joined to the arrival" % near.distance_to(at)) if near.distance_to(at) < TALK 				else ("no navmesh within %.1f m: the nearest is %.1f m off at %s" % [TALK, near.distance_to(at), near.snappedf(0.1)])
		print("[o42_nav] %s can't be walked up to: stands %.1f m from its marker (%s)" % [n, best.distance_to(at), why])
		if OS.get_environment("O42_NAV_DEBUG") != "":
			var c0 := NavigationServer3D.map_get_closest_point(_map, at + Vector3(0, 0, 5))
			var pth := _path(spawn, c0)
			print("    path to %s: %d pts, end %s, last 6: %s" % [c0, pth.size(), pth[pth.size() - 1] if pth.size() else Vector3.INF, Array(pth.slice(max(0, pth.size() - 6)))])
			for k in 8:
				var a := TAU * k / 8.0
				for r: float in [1.2, 2.0, 2.8]:
					var c := NavigationServer3D.map_get_closest_point(_map, at + Vector3(cos(a) * r, 0.0, sin(a) * r))
					print("    dir %d r %.1f -> %s flat %.2f reach %s" % [k, r, c.snappedf(0.01), Vector2(c.x - at.x, c.z - at.z).length(), _reaches(spawn, c)])
	return {"talk": talk, "spots": spots}


## The nearest point reachable from `from` within `reach` m (flat) of `at` -- on its floor (|dy| < 1.5), or with
## `any_floor` also on the deck below a raised spot.
func _reachable_near(from: Vector3, at: Vector3, reach: float, any_floor: bool) -> Vector3:
	var best := Vector3.INF
	var dys := [0.0, -at.y, -at.y - 12.0] if any_floor else [0.0]
	for r in [0.0, 0.8, 1.5, 2.2, 2.8, 4.0, 6.0, 9.0, 12.0, 16.0, 20.0, 24.0, 30.0, 36.0, 40.0]:
		if r > reach:
			break
		for k in (1 if r == 0.0 else 16):
			var a := TAU * k / 16.0
			for dy: float in dys:
				var c := NavigationServer3D.map_get_closest_point(_map, at + Vector3(cos(a) * r, dy, sin(a) * r))
				var flat := Vector2(c.x - at.x, c.z - at.z).length()
				if flat > reach or (not any_floor and absf(c.y - at.y) > 1.5):
					continue
				if c.distance_to(at) < best.distance_to(at) and _reaches(from, c):
					best = c
		if best != Vector3.INF:
			break
	return best


## Every stop marker by the chunk it stands in: {chunk: [{at, face (yaw), act, marker, dwell}]}.
func _stops() -> Dictionary:
	var out := {}
	for name: String in _city.markers:
		var spec: Array = []
		for p: String in POI:
			if name.begins_with(p):
				spec = POI[p]
				break
		if spec.is_empty() or name.begins_with("Sit_Ceremony"):
			continue
		var xf: Transform3D = _city.markers[name].xform
		var fwd := -xf.basis.z
		fwd.y = 0.0
		fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD
		# a seat: stand in front of it, face its way; anything else: stand in front of it, face it
		var at := xf.origin + fwd * float(spec[1])
		var face := atan2(-fwd.x, -fwd.z) if spec[0] == "sit" else atan2(fwd.x, fwd.z)
		var q := NavigationServer3D.map_get_closest_point(_map, at)
		if q.distance_to(at) > 2.0:
			continue
		var ch := _city.chunk_at(xf.origin, true)
		if ch == "":
			continue
		(out.get_or_add(ch, []) as Array).append({"at": [q.x, q.y, q.z], "face": face, "act": spec[0], "marker": name,
			"seat": [xf.origin.x, xf.origin.y, xf.origin.z], "dwell": spec[2]})
	return out


func _path(a: Vector3, b: Vector3) -> PackedVector3Array:
	var qp := NavigationPathQueryParameters3D.new()
	qp.map = _map
	qp.start_position = a
	qp.target_position = b
	qp.path_search_max_polygons = 0
	qp.simplify_path = true
	qp.simplify_epsilon = 0.3
	var res := NavigationPathQueryResult3D.new()
	NavigationServer3D.query_path(qp, res)
	return res.path


## A loop of STOPS stops from `list`, every leg walkable (its path ends at the stop); {} if not.
func _route(list: Array) -> Dictionary:
	var picks: Array = []
	var idx := range(list.size())
	for i in STOPS:
		picks.append(list[idx[_rng.randi() % idx.size()]])
	var legs: Array = []
	for i in picks.size():
		var a: Array = picks[i].at
		var b: Array = picks[(i + 1) % picks.size()].at
		var va := Vector3(a[0], a[1], a[2])
		var vb := Vector3(b[0], b[1], b[2])
		var p := _path(va, vb)
		if p.size() < 2 or p[p.size() - 1].distance_to(vb) > 1.0 or _length(p) > va.distance_to(vb) * 3.0 + 40.0:
			return {}
		var pts: Array = []
		for v in p:
			pts.append([snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)])
		legs.append(pts)
	return {"stops": picks, "legs": legs}


static func _length(p: PackedVector3Array) -> float:
	var l := 0.0
	for i in p.size() - 1:
		l += p[i].distance_to(p[i + 1])
	return l


## Security's beats: each spoke from the Concourse's mouth to the ring, and an arc of the ring in each quadrant.
func _patrols() -> Dictionary:
	var out := {}
	var n := 0
	for a in [90.0, 0.0, 270.0, 180.0]:
		var r := deg_to_rad(a)
		var p0 := Vector3(cos(r) * 82.0, 0.0, -sin(r) * 82.0)
		var p1 := Vector3(cos(r) * 275.0, 0.0, -sin(r) * 275.0)
		for pair in [[p0, p1], [Vector3(cos(r + 0.785) * 300.0, 0.0, -sin(r + 0.785) * 300.0), Vector3(cos(r + 0.26) * 300.0, 0.0, -sin(r + 0.26) * 300.0)]]:
			var a3 := NavigationServer3D.map_get_closest_point(_map, pair[0])
			var b3 := NavigationServer3D.map_get_closest_point(_map, pair[1])
			var there := _path(a3, b3)
			var back := _path(b3, a3)
			if there.size() >= 2 and back.size() >= 2 and there[there.size() - 1].distance_to(b3) < 1.0:
				var pts: Array = []
				for v in there + back:
					pts.append([snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)])
				n += 1
				out["beat_%d" % n] = {"chunk": _city.chunk_at(a3, true), "points": pts}
	return out
