extends SceneTree
## The visual sweep: walks a world with the game's own camera, at the player's height and zoom, and shoots it.
##
## Spots: the walkable ground (the navmesh, only what can be reached from the arrival: lifts and passages count) on a
## STEP m grid, one spot per cell and level, plus every Outpost-42 venue's middle. At each spot, six views: the four
## compass directions, looking up and looking down (the third-person camera, its normal zoom, the HUD hidden).
##
## Each view is rendered twice: as the game draws it, and with the sky swapped for flat magenta (fog and glow off). A pixel
## magenta only in the second is the void (the sky or space seen through a gap or a window); any other pixel is a
## surface. Per view: dark (the share of the frame that is a surface drawn near-black: unlit, a black filler panel,
## a pitch-dark corner), void (the share that is sky) and lum (the surfaces' mean brightness). A view is flagged when
## dark > FLAG_DARK, or lum < FLAG_DIM (a pitch-dark place), or, looking level, void > FLAG_VOID.
##
## Out (user://visual_sweep/<world>_<tag>/):
##   t/<spot>_<view>.jpg    every view's thumbnail
##   flag/<spot>_<view>.jpg every flagged view at full size
##   sheet_<n>.jpg          contact sheets: a row per spot (its id, place and six views; flagged views framed red,
##                          each captioned with dark / void / lum)
##   index.json             every spot and view with its numbers
## --compare <a> <b>: before / after sheets of the spots flagged in run <a> (each spot's row in <a>, then in <b>) to
## res://assets/renders/visual_sweep/<world>/<a>_<b>_<n>.jpg. Shoot <b> with --spots-from <a> to keep the same spots.
##
## --popin: walks the spots as one route instead (the navmesh's path from each to the next, at sprint speed, the camera
## looking where it goes) and watches everything that draws. Anything bigger than POP_SIZE that starts drawing within
## POP_NEAR m of the camera, in view and not behind a wall, is pop-in: its draw range ran out too close, its MultiMesh's
## range was measured from a far-off centre, or its chunk streamed in late. Report: <world>_popin.json (fails if any).
##
## Run (windowed: it renders):
##   godot --path . --resolution 1600x900 -s res://tools/visual_sweep.gd -- <city|ashfall|reaches> [--tag before]
##         [--step 12] [--region x0,z0,x1,z1] [--max N] [--from N] [--spots-from <tag>] [--popin]
##   godot --path . -s res://tools/visual_sweep.gd -- <world> --compare before after

const TestEnv := preload("res://tools/test_env.gd")
const BakeNav := preload("res://tools/bake_o42_nav.gd")
const OUT := "user://visual_sweep/"            # (not the test run folder: TestEnv clears that every run)
const SHEETS := "res://assets/renders/visual_sweep/"
const STEP := 12.0
## Two spots in one grid cell this far apart in height are on different levels (decks, galleries, the Underdecks).
const LEVEL := 3.5
const THUMB := Vector2i(256, 144)
const SPOTS_PER_SHEET := 8
## [name, yaw (0 = north, -Z), the camera pivot's pitch]
const VIEWS := [["N", 0.0, -0.12], ["E", -PI / 2, -0.12], ["S", PI, -0.12], ["W", PI / 2, -0.12], ["Up", 0.0, 0.95],
	["Down", 0.0, -1.1]]
const LEVEL_VIEWS := ["N", "E", "S", "W"]
## A surface pixel this dark (luminance, 0-1) is near-black.
const DARK := 0.035
const FLAG_DARK := 0.12
const FLAG_DIM := 0.07
const FLAG_VOID := 0.4
const MAGENTA := Color(1, 0, 1)
const POP_SIZE := 1.0
const POP_NEAR := 40.0
const SPRINT := 8.0
const METRIC := Vector2i(160, 90)
## Ashfall's clock, pinned.
const HOUR := 14.0

var _world := "city"
var _tag := "sweep"
var _step := STEP
var _region := Rect2()
var _max := 0
var _from := 0
var _spots_from := ""
var _scene: Node3D
var _player: CharacterBody3D
var _atmo: Atmosphere
var _pivot: Node3D
var _arm: SpringArm3D
var _zoom := 4.0
var _city: Outpost42City
var _map: RID
var _dir := ""
var _ok := true


func _initialize() -> void:
	var args := Array(OS.get_cmdline_user_args())
	_world = String(args[0]) if not args.is_empty() and not String(args[0]).begins_with("--") else "city"
	if "--compare" in args:
		var i := args.find("--compare")
		var lim := int(args[args.find("--limit") + 1]) if "--limit" in args else 32
		await process_frame
		await _compare(String(args[i + 1]), String(args[i + 2]), lim)
		_exit(0)
		return
	# (in this process, not relaunched on the fixed clock: a long walk's output overflowed the relaunching parent's
	# buffer; the clock is pinned below instead)
	if not TestEnv.start(self, "visual_sweep", "operator", false, 60000.0):
		return
	for i in args.size():
		match String(args[i]):
			"--tag": _tag = String(args[i + 1])
			"--step": _step = float(args[i + 1])
			"--max": _max = int(args[i + 1])
			"--from": _from = int(args[i + 1])
			"--spots-from": _spots_from = String(args[i + 1])
			"--region":
				var r := String(args[i + 1]).split(",")
				_region = Rect2(float(r[0]), float(r[1]), float(r[2]) - float(r[0]), float(r[3]) - float(r[1]))
	if "--popin" in args:
		_tag = "popin"
	_dir = OUT + "%s_%s/" % [_world, _tag]
	_run("--popin" in args)


# ------------------------------------------------------------------ the world

func _run(popin: bool) -> void:
	_scene = load("res://scenes/test/outpost_test.tscn").instantiate()
	if _scene.has_node("Enemies"):
		_scene.get_node("Enemies").free()
	root.add_child(_scene)
	current_scene = _scene
	for i in 20:
		await physics_frame
	var sun := _scene.get_node_or_null("Sun") as DayNightCycle
	if sun:                                         # (Ashfall and the Reaches at early afternoon, every run alike)
		sun.paused = true
		sun.set_hour(HOUR)
	_player = _scene.get_node("TestPlayer3D") as CharacterBody3D
	_pivot = _player.get("_pivot") as Node3D
	_arm = _player.get("_arm") as SpringArm3D
	if _player.has_method("reset_camera"):
		_player.reset_camera()
	_zoom = _arm.spring_length if _arm else 4.0
	if _world == "city":
		_city = Outpost42City.instance(self)
		await _city.prepare(_city.markers["Spawn_Arrival"].xform.origin)
		_city.enter(_player)
		if _city.ceremony and _city.ceremony.get("running"):
			_city.ceremony.skip()
		for i in 30:
			await process_frame
	for c in root.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	_player.set_physics_process(false)            # (placed by hand: no falling, no walking off)
	for n in root.find_children("*", "Node3D", true, false):
		if n is Atmosphere:
			_atmo = n
			break
	var spots := await _spots()
	print("[sweep] %s: %d spots (%.0f m grid)" % [_world, spots.size(), _step])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_dir + "t"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_dir + "flag"))
	if popin:
		await _popin(spots)
	else:
		await _shoot(spots)
	print("[sweep] %s" % ("ALL OK" if _ok else "FAILED"))
	_exit(0 if _ok else 1)


## Quits; a windowed run can hang in the engine's teardown, so a thread kills the process if it is still here 15 s on.
func _exit(code: int) -> void:
	quit(code)
	var t := Thread.new()
	t.start(func() -> void:
		OS.delay_msec(15000)
		OS.kill(OS.get_process_id()))


## The world's local frame (the city's own space; Ashfall's world space) to world space and back.
func _g(p: Vector3) -> Vector3:
	return _city.to_global(p) if _city else p


func _l(p: Vector3) -> Vector3:
	return _city.to_local(p) if _city else p


## The spots, in walking order (each the nearest not yet visited), as local positions on the navmesh.
func _spots() -> Array:
	if _spots_from != "":
		var prev: Variant = JSON.parse_string(FileAccess.get_file_as_string(OUT + "%s_%s/index.json" % [_world, _spots_from]))
		var out := []
		for s: Dictionary in (prev as Dictionary).spots:
			out.append(Vector3(s.pos[0], s.pos[1], s.pos[2]))
		await _nav_map()
		return out
	var nm := await _nav_map()
	var spawn := _l(_player.global_position)
	if _city:
		spawn = (_city.markers["Spawn_Arrival"].xform as Transform3D).origin
	var from := NavigationServer3D.map_get_closest_point(_map, spawn)
	var station := _station_box()
	var cells := {}                 # Vector3i -> [point, distance to the cell's middle]
	var verts := nm.vertices
	var lattice := _step / 3.0
	for pi in nm.get_polygon_count():
		var poly := nm.get_polygon(pi)
		for t in range(1, poly.size() - 1):
			var a := verts[poly[0]]
			var b := verts[poly[t]]
			var c := verts[poly[t + 1]]
			var cand: Array[Vector3] = [(a + b + c) / 3.0]
			var x0 := minf(a.x, minf(b.x, c.x))
			var x1 := maxf(a.x, maxf(b.x, c.x))
			var z0 := minf(a.z, minf(b.z, c.z))
			var z1 := maxf(a.z, maxf(b.z, c.z))
			var x := ceilf(x0 / lattice) * lattice
			while x <= x1:
				var z := ceilf(z0 / lattice) * lattice
				while z <= z1:
					var bc := Geometry3D.get_triangle_barycentric_coords(Vector3(x, 0, z), Vector3(a.x, 0, a.z), Vector3(b.x, 0, b.z), Vector3(c.x, 0, c.z))
					if bc.x >= 0.0 and bc.y >= 0.0 and bc.z >= 0.0 and bc != Vector3.ZERO:
						cand.append(a * bc.x + b * bc.y + c * bc.z)
					z += lattice
				x += lattice
			for p in cand:
				if _world == "ashfall" and not _in_box(station, p) or _world == "reaches" and _in_box(station, p):
					continue
				if _region.size != Vector2.ZERO and not _region.has_point(Vector2(p.x, p.z)):
					continue
				var k := Vector3i(floori(p.x / _step), roundi(p.y / LEVEL), floori(p.z / _step))
				var mid := Vector2((k.x + 0.5) * _step, (k.z + 0.5) * _step)
				var d := Vector2(p.x, p.z).distance_to(mid)
				if not cells.has(k) or d < float(cells[k][1]):
					cells[k] = [p, d]
	var pts: Array = []
	for k: Vector3i in cells:
		pts.append(cells[k][0])
	if _city:                                      # (inside every venue)
		for n in _city.marker_names("Venue_"):
			var v: Vector3 = (_city.markers[n].xform as Transform3D).origin
			if _region.size == Vector2.ZERO or _region.has_point(Vector2(v.x, v.z)):
				pts.append(NavigationServer3D.map_get_closest_point(_map, v))
	# only what can be walked to from the arrival
	var reach: Array = []
	for p: Vector3 in pts:
		var path := _path(from, p)
		if path.size() > 0 and path[path.size() - 1].distance_to(p) < 1.0:
			reach.append(p)
	print("[sweep] %d cells on the navmesh, %d reached from the arrival" % [pts.size(), reach.size()])
	# walking order
	var out: Array = []
	var at := from
	var left := reach.duplicate()
	while not left.is_empty():
		var bi := 0
		var bd := INF
		for i in left.size():
			var d: float = at.distance_squared_to(left[i])
			if d < bd:
				bd = d
				bi = i
		at = left[bi]
		out.append(at)
		left.remove_at(bi)
	return out


func _nav_map() -> NavigationMesh:
	var nm: NavigationMesh = load(Outpost42City.DIR + "nav.res") if _city else load("res://assets/navigation/outpost_navmesh.res")
	_map = NavigationServer3D.map_create()
	NavigationServer3D.map_set_cell_size(_map, nm.cell_size)
	NavigationServer3D.map_set_cell_height(_map, nm.cell_height)
	NavigationServer3D.map_set_link_connection_radius(_map, 4.0)
	NavigationServer3D.map_set_active(_map, true)
	var region := NavigationServer3D.region_create()
	NavigationServer3D.region_set_map(region, _map)
	NavigationServer3D.region_set_navigation_mesh(region, nm)
	var probe := nm.vertices[nm.get_polygon(0)[0]]
	for i in 600:
		await physics_frame
		if NavigationServer3D.map_get_iteration_id(_map) > 0 and NavigationServer3D.map_get_closest_point(_map, probe).distance_to(probe) < 1.0:
			break
	if _city:
		BakeNav.links_for(_city, _map)
	else:
		for ln in _scene.find_children("*", "NavigationLink3D", true, false):
			var lk := ln as NavigationLink3D
			var l := NavigationServer3D.link_create()
			NavigationServer3D.link_set_map(l, _map)
			NavigationServer3D.link_set_bidirectional(l, lk.bidirectional)
			NavigationServer3D.link_set_start_position(l, NavigationServer3D.map_get_closest_point(_map, lk.global_transform * lk.start_position))
			NavigationServer3D.link_set_end_position(l, NavigationServer3D.map_get_closest_point(_map, lk.global_transform * lk.end_position))
	for i in 60:
		await physics_frame
	return nm


func _path(a: Vector3, b: Vector3) -> PackedVector3Array:
	var q := NavigationPathQueryParameters3D.new()
	q.map = _map
	q.start_position = a
	q.target_position = b
	q.path_search_max_polygons = 0
	var res := NavigationPathQueryResult3D.new()
	NavigationServer3D.query_path(q, res)
	return res.path


## Ashfall Station's footprint (its buildings' box): Ashfall inside, the Reaches outside.
func _station_box() -> AABB:
	if _city or not _scene.has_node("Outpost"):
		return AABB()
	var box := AABB()
	var first := true
	for m in _scene.get_node("Outpost").find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		var b := mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


static func _in_box(box: AABB, p: Vector3) -> bool:
	return p.x >= box.position.x and p.x <= box.end.x and p.z >= box.position.z and p.z <= box.end.z


## Stands the player at local point p (the world streamed in round it first) and waits for it to settle.
func _place(p: Vector3, frames := 20) -> void:
	if _city:
		for i in 900:
			_city.stream(p)
			var loading := _city.chunks.keys().filter(func(k: String) -> bool: return _city.chunks[k].state == "loading")
			if i > 3 and loading.is_empty():
				break
			await process_frame
	_player.global_position = _g(p) + Vector3.UP * 0.02
	_player.velocity = Vector3.ZERO
	for i in frames:
		await process_frame
	# the atmosphere eases its indoor / cave / ruin light in over a second or so (as the player walks in): wait for it
	# to settle, or a cave is shot with the sky's light and no lamp
	if _atmo:
		var last := -1.0
		for i in 240:
			var b := _atmo.indoor_blend + 2.0 * _atmo.cave_blend + 4.0 * _atmo.ruin_blend
			if i > 2 and absf(b - last) < 1e-4:
				break
			last = b
			await process_frame


func _aim(yaw: float, pitch: float) -> void:
	_player.rotation.y = yaw
	if _pivot:
		_pivot.global_rotation.y = yaw
		_pivot.rotation.x = pitch
	if _arm:
		_arm.spring_length = _zoom


# ------------------------------------------------------------------ shooting

func _shoot(spots: Array) -> void:
	var index := {"world": _world, "tag": _tag, "step": _step, "spots": []}
	var rows: Array = []
	var sheet := 0
	var flagged := 0
	var t0 := Time.get_ticks_msec()
	var last := mini(spots.size(), _from + _max) if _max > 0 else spots.size()
	for si in range(_from, last):
		var p: Vector3 = spots[si]
		await _place(p)
		var rec := {"id": si, "pos": [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)], "views": {}}
		for v: Array in VIEWS:
			_aim(float(v[1]), float(v[2]))
			for i in 6:
				await process_frame
			var img := await _grab()
			var m := await _measure(img)
			var flag: bool = m.dark > FLAG_DARK or m.lum < FLAG_DIM or (String(v[0]) in LEVEL_VIEWS and m.void > FLAG_VOID)
			m["flag"] = flag
			var dpx: PackedInt32Array = m._dark_px
			m.erase("_dark_px")
			if flag and dpx.size() > 0:
				m["dark_by"] = await _identify(dpx)
				for e: Array in m.dark_by:
					_dark_total[e[0]] = float(_dark_total.get(e[0], 0.0)) + float(e[1])
			rec.views[v[0]] = m
			var th := img.duplicate() as Image
			th.resize(THUMB.x, THUMB.y, Image.INTERPOLATE_BILINEAR)
			th.save_jpg(_dir + "t/%04d_%s.jpg" % [si, v[0]], 0.85)
			if flag:
				flagged += 1
				img.save_jpg(_dir + "flag/%04d_%s.jpg" % [si, v[0]], 0.85)
		index.spots.append(rec)
		rows.append(rec)
		if rows.size() == SPOTS_PER_SHEET or si == last - 1:
			await _sheet(rows, [_dir], _dir + "sheet_%03d.jpg" % sheet, "%s  %s  sheet %d" % [_world, _tag, sheet])
			sheet += 1
			rows = []
			FileAccess.open(_dir + "index.json", FileAccess.WRITE).store_string(JSON.stringify(index))
		if si % 10 == 0:
			print("[sweep] spot %d / %d (%.1f min, %d flagged views)" % [si, last, (Time.get_ticks_msec() - t0) / 60000.0, flagged])
	FileAccess.open(_dir + "index.json", FileAccess.WRITE).store_string(JSON.stringify(index))
	var spots_flagged: Array = index.spots.filter(func(s: Dictionary) -> bool:
		return (s.views as Dictionary).values().any(func(m: Dictionary) -> bool: return m.flag))
	print("[sweep] %s %s: %d spots, %d views flagged at %d spots, %d sheets -> %s" % [_world, _tag, index.spots.size(), flagged,
		spots_flagged.size(), sheet, ProjectSettings.globalize_path(_dir)])
	var worst := _dark_total.keys()
	worst.sort_custom(func(x: String, y: String) -> bool: return float(_dark_total[x]) > float(_dark_total[y]))
	print("[sweep] what the dark is (summed share of the frame over the flagged views):")
	for k: String in worst.slice(0, 40):
		print("[sweep]   %6.2f  %s" % [float(_dark_total[k]), k])
	print("[sweep] flagged spots: %s" % ", ".join(spots_flagged.map(func(s: Dictionary) -> String:
		return "%d (%s)" % [s.id, ",".join((s.views as Dictionary).keys().filter(func(k: String) -> bool: return s.views[k].flag))])))


func _grab() -> Image:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


## The view's numbers: it is shot again with the sky flat magenta to tell the void from surfaces.
func _measure(img: Image) -> Dictionary:
	var cam := root.get_viewport().get_camera_3d()
	var env: Environment = cam.environment if cam and cam.environment else root.find_world_3d().environment
	var keep := {}
	if env:
		keep = {"background_mode": env.background_mode, "background_color": env.background_color, "fog_enabled": env.fog_enabled,
			"volumetric_fog_enabled": env.volumetric_fog_enabled, "glow_enabled": env.glow_enabled, "background_energy_multiplier": env.background_energy_multiplier}
		env.background_mode = Environment.BG_COLOR
		env.background_color = MAGENTA
		env.background_energy_multiplier = 1.0
		env.fog_enabled = false
		env.volumetric_fog_enabled = false
		env.glow_enabled = false
	var hidden: Array[Node3D] = []            # (the planet and anything else standing in for the sky far off)
	for n in get_nodes_in_group(&"sky_stand_in"):
		if (n as Node3D).visible:
			(n as Node3D).visible = false
			hidden.append(n)
	for i in 2:
		await process_frame
	var sky := await _grab()
	if env:
		for k: String in keep:
			env.set(k, keep[k])
	for n in hidden:
		n.visible = true
	var a := img.duplicate() as Image
	a.resize(METRIC.x, METRIC.y, Image.INTERPOLATE_BILINEAR)
	sky.resize(METRIC.x, METRIC.y, Image.INTERPOLATE_BILINEAR)
	var nv := 0
	var nd := 0
	var lum := 0.0
	var ns := 0
	var dpx := PackedInt32Array()
	for y in METRIC.y:
		for x in METRIC.x:
			var s := sky.get_pixel(x, y)
			var c := a.get_pixel(x, y)
			if _magenta(s) and not _magenta(c):
				nv += 1
				continue
			var l := c.get_luminance()
			ns += 1
			lum += l
			if l < DARK:
				nd += 1
				dpx.append(y * METRIC.x + x)
	var n := float(METRIC.x * METRIC.y)
	return {"dark": snappedf(nd / n, 0.001), "void": snappedf(nv / n, 0.001), "lum": snappedf(lum / maxf(ns, 1), 0.001), "_dark_px": dpx}


## What the dark pixels are: the view drawn again with every mesh flat in a colour of its own (unshaded, no tonemap,
## fog or glow), the dark pixels' colours counted back to meshes. [[name, share of the frame], ...], the top few.
var _dark_total := {}
var _id_mats: Array[StandardMaterial3D] = []


func _id_mat(i: int) -> StandardMaterial3D:
	while _id_mats.size() <= i:
		var k := _id_mats.size()
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color8((k % 32) * 8 + 4, ((k / 32) % 32) * 8 + 4, ((k / 1024) % 32) * 8 + 4)
		m.disable_fog = true
		_id_mats.append(m)
	return _id_mats[i]


func _identify(px: PackedInt32Array) -> Array:
	var cam := root.get_viewport().get_camera_3d()
	var env: Environment = cam.environment if cam and cam.environment else root.find_world_3d().environment
	var keep := {}
	if env:
		keep = {"background_mode": env.background_mode, "background_color": env.background_color, "fog_enabled": env.fog_enabled,
			"volumetric_fog_enabled": env.volumetric_fog_enabled, "glow_enabled": env.glow_enabled, "tonemap_mode": env.tonemap_mode,
			"tonemap_exposure": env.tonemap_exposure, "background_energy_multiplier": env.background_energy_multiplier}
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color.BLACK
		env.fog_enabled = false
		env.volumetric_fog_enabled = false
		env.glow_enabled = false
		env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		env.tonemap_exposure = 1.0
	var nodes: Array = [null]
	var saved: Array = []
	for g in (_city if _city else _scene).find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		if gi is Label3D or gi is GPUParticles3D or gi is CPUParticles3D or not gi.is_visible_in_tree():
			continue
		saved.append([gi, gi.material_override, gi.transparency])
		gi.material_override = _id_mat(nodes.size())
		gi.transparency = 0.0
		nodes.append(gi)
	for i in 2:
		await process_frame
	var ids := await _grab()
	for e: Array in saved:
		if is_instance_valid(e[0]):
			(e[0] as GeometryInstance3D).material_override = e[1]
			(e[0] as GeometryInstance3D).transparency = e[2]
	if env:
		for k: String in keep:
			env.set(k, keep[k])
	ids.resize(METRIC.x, METRIC.y, Image.INTERPOLATE_NEAREST)
	var count := {}
	for q in px:
		var c := ids.get_pixel(q % METRIC.x, q / METRIC.x)
		var k := roundi((c.r8 - 4) / 8.0) + roundi((c.g8 - 4) / 8.0) * 32 + roundi((c.b8 - 4) / 8.0) * 1024
		var nm := "(nothing: the background)"
		if c.r8 >= 2 or c.g8 >= 2 or c.b8 >= 2:
			nm = "(unknown)"
			if k > 0 and k < nodes.size() and is_instance_valid(nodes[k]):
				var gi: GeometryInstance3D = nodes[k]
				nm = "%s/%s" % [gi.get_parent().name, String(gi.get_meta(&"lib", gi.name))]
		count[nm] = int(count.get(nm, 0)) + 1
	var out: Array = []
	for k: String in count:
		out.append([k, snappedf(count[k] / float(METRIC.x * METRIC.y), 0.001)])
	out.sort_custom(func(x: Array, y: Array) -> bool: return float(x[1]) > float(y[1]))
	return out.slice(0, 4)


static func _magenta(c: Color) -> bool:
	return c.r > 0.45 and c.b > 0.45 and c.g < 0.22


# ------------------------------------------------------------------ contact sheets

const LABEL_W := 190
const CAP_H := 18
const HEAD_H := 34


## A contact sheet: per row, a spot (from each of the run folders `dirs`, one row each) -- its id and place, then its
## six thumbnails, each captioned, flagged ones framed red.
func _sheet(rows: Array, dirs: Array, path: String, title: String) -> void:
	var row_h := THUMB.y + CAP_H + 6
	var w := LABEL_W + THUMB.x * VIEWS.size() + 8
	var h := HEAD_H + row_h * rows.size() * dirs.size() + 6
	var vp := SubViewport.new()
	vp.size = Vector2i(w, h)
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	vp.disable_3d = true
	root.add_child(vp)
	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.1, 0.12)
	bg.size = Vector2(w, h)
	vp.add_child(bg)
	var head := Label.new()
	head.text = title
	head.position = Vector2(8, 6)
	head.add_theme_font_size_override(&"font_size", 18)
	vp.add_child(head)
	var y := HEAD_H
	for rec: Dictionary in rows:
		for di in dirs.size():
			var d: String = dirs[di]
			var views: Dictionary = rec.get("views_by", {}).get(d, rec.views) if rec.has("views_by") else rec.views
			var lab := Label.new()
			var p: Array = rec.pos
			lab.text = "#%d%s\n(%.0f, %.0f, %.0f)" % [rec.id, ("  " + String(rec.get("tags", [])[di])) if rec.has("tags") else "", p[0], p[1], p[2]]
			lab.position = Vector2(8, y + 8)
			lab.add_theme_font_size_override(&"font_size", 15)
			vp.add_child(lab)
			for vi in VIEWS.size():
				var vn: String = VIEWS[vi][0]
				var x := LABEL_W + vi * THUMB.x
				var file := d + "t/%04d_%s.jpg" % [rec.id, vn]
				if FileAccess.file_exists(file):
					var tr := TextureRect.new()
					tr.texture = ImageTexture.create_from_image(Image.load_from_file(ProjectSettings.globalize_path(file)))
					tr.position = Vector2(x, y)
					tr.size = Vector2(THUMB.x - 3, THUMB.y)
					tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
					vp.add_child(tr)
				var m: Dictionary = views.get(vn, {})
				var cap := Label.new()
				cap.text = "%s  dark %d%%  void %d%%  lum %.2f" % [vn, roundi(float(m.get("dark", 0)) * 100), roundi(float(m.get("void", 0)) * 100), float(m.get("lum", 0))]
				cap.position = Vector2(x + 2, y + THUMB.y)
				cap.add_theme_font_size_override(&"font_size", 12)
				if bool(m.get("flag", false)):
					cap.add_theme_color_override(&"font_color", Color(1, 0.35, 0.3))
					var fr := ReferenceRect.new()
					fr.editor_only = false
					fr.border_color = Color(1, 0.2, 0.15)
					fr.border_width = 3.0
					fr.position = Vector2(x, y)
					fr.size = Vector2(THUMB.x - 3, THUMB.y)
					vp.add_child(fr)
				vp.add_child(cap)
			y += row_h
	for i in 3:
		await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	img.save_jpg(path, 0.88)
	vp.queue_free()


## Before / after: the spots flagged in run a, each shown from run a and then run b.
## Before / after sheets: the `limit` spots worst in run `a` (most views flagged, then darkest), each beside run `b`.
func _compare(a: String, b: String, limit := 32) -> void:
	var da := OUT + "%s_%s/" % [_world, a]
	var db := OUT + "%s_%s/" % [_world, b]
	var ia: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(da + "index.json"))
	var ib: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(db + "index.json"))
	var by_b := {}
	for s: Dictionary in ib.spots:
		by_b[int(s.id)] = s
	var rows: Array = []
	for s: Dictionary in ia.spots:
		if not (s.views as Dictionary).values().any(func(m: Dictionary) -> bool: return m.flag):
			continue
		var r := s.duplicate()
		r["views_by"] = {da: s.views, db: (by_b.get(int(s.id), {}) as Dictionary).get("views", {})}
		r["tags"] = [a, b]
		rows.append(r)
	var flagged := rows.size()
	rows.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		var fx := (x.views as Dictionary).values().filter(func(m: Dictionary) -> bool: return m.flag).size()
		var fy := (y.views as Dictionary).values().filter(func(m: Dictionary) -> bool: return m.flag).size()
		if fx != fy:
			return fx > fy
		return int(x.id) < int(y.id))
	rows = rows.slice(0, limit)
	rows.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return int(x.id) < int(y.id))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHEETS + _world))
	var still := 0
	for r: Dictionary in rows:
		still += int((r.views_by[db] as Dictionary).values().any(func(m: Dictionary) -> bool: return m.flag))
	var n := 0
	for i in range(0, rows.size(), SPOTS_PER_SHEET / 2):
		await _sheet(rows.slice(i, i + SPOTS_PER_SHEET / 2), [da, db], SHEETS + "%s/%s_%s_%03d.jpg" % [_world, a, b, n],
			"%s: %s / %s (the spots flagged in %s)" % [_world, a, b, a])
		n += 1
	print("[sweep] %s: %d spots flagged in %s (the worst %d shown); of those, %d still flagged in %s; %d sheets -> %s%s/" % [_world, flagged, a, rows.size(), still, b, n, SHEETS, _world])


# ------------------------------------------------------------------ pop-in

var _geo := {}                  # instance id -> record
var _pops: Array = []
var _why := {"changes": 0, "small": 0, "far": 0, "off screen": 0, "behind a wall": 0}
var _cam: Camera3D
var _space: PhysicsDirectSpaceState3D


func _popin(spots: Array) -> void:
	_space = _player.get_world_3d().direct_space_state
	var last := mini(spots.size(), _from + _max) if _max > 0 else spots.size()
	await _place(spots[_from], 40)
	_cam = root.get_viewport().get_camera_3d()
	_scan(true)
	var walked := 0.0
	var t0 := Time.get_ticks_msec()
	for si in range(_from + 1, last):
		var a := _l(_player.global_position)
		var b: Vector3 = spots[si]
		var path := _path(NavigationServer3D.map_get_closest_point(_map, a), b)
		var plen := 0.0
		for i in range(1, path.size()):
			plen += path[i - 1].distance_to(path[i])
		if path.size() < 2 or plen > a.distance_to(b) * 3.0 + 40.0:
			await _place(b, 30)                     # (a jump: what streams in meanwhile isn't pop-in)
			_scan(true)
			continue
		var i := 1
		var at := path[0]
		while i < path.size():
			var step := SPRINT / 60.0           # (a 60 fps frame's worth: the route's pace, however fast it renders)
			var to := path[i]
			var d := at.distance_to(to)
			var dir := (to - at)
			if d <= step:
				at = to
				i += 1
			else:
				at += dir.normalized() * step
			walked += minf(step, d)
			if Vector2(dir.x, dir.z).length() > 0.05:
				_aim(atan2(-dir.x, -dir.z), -0.12)
			_player.global_position = _g(at)
			await process_frame
			_check()
		if si % 25 == 0:
			print("[sweep] popin: spot %d / %d, %.0f m walked, %d pops (%.1f min) %s, %d drawn things" % [si, last, walked, _pops.size(), (Time.get_ticks_msec() - t0) / 60000.0, _why, _geo.size()])
	# the report
	var by := {}
	for p: Dictionary in _pops:
		var k := String(p.what)
		if not by.has(k) or float(p.dist) < float(by[k].dist):
			by[k] = p
	var worst := by.values()
	worst.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x.dist) < float(y.dist))
	FileAccess.open(OUT + "%s_popin.json" % _world, FileAccess.WRITE).store_string(JSON.stringify({"walked": walked, "pops": _pops}, " "))
	for p: Dictionary in worst.slice(0, 40):
		print("[sweep]   pop  %-60s %5.1f m  %4.1f m big  %s  at (%.0f, %.0f, %.0f)" % [p.what, p.dist, p.size, p.why, p.at[0], p.at[1], p.at[2]])
	_ok = _pops.is_empty()
	print("[sweep] popin %s: %.0f m walked at %.0f m/s, %d things bigger than %.0f m popped in within %.0f m (%d different)" % [
		"ok  " if _ok else "FAIL", walked, SPRINT, _pops.size(), POP_SIZE, POP_NEAR, by.size()])


## Registers what draws in the world now (fresh = everything already there counts as seen).
func _scan(fresh: bool) -> void:
	var roots: Array[Node] = []
	roots.append(_city if _city else _scene)
	var seen := {}
	for r in roots:
		for g in r.find_children("*", "GeometryInstance3D", true, false):
			var gi := g as GeometryInstance3D
			if gi is Label3D or gi is GPUParticles3D or gi is CPUParticles3D or _player.is_ancestor_of(gi):
				continue
			var id := gi.get_instance_id()
			seen[id] = true
			if not _geo.has(id):
				_geo[id] = _record(gi)
				if not fresh:
					_geo[id].drawn = false
			if fresh:
				_geo[id].drawn = _drawn(_geo[id])
	for id in _geo.keys():
		if not seen.has(id):
			_geo.erase(id)


func _record(gi: GeometryInstance3D) -> Dictionary:
	var box := gi.global_transform * gi.get_aabb()
	var rec := {"node": gi, "box": box, "centre": box.get_center(), "size": maxf(box.size.x, maxf(box.size.y, box.size.z)),
		"end": gi.visibility_range_end, "begin": gi.visibility_range_begin, "drawn": true,
		"margin": gi.visibility_range_end_margin if gi.visibility_range_fade_mode != GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED else 0.0}
	return rec


func _drawn(r: Dictionary) -> bool:
	if not is_instance_valid(r.node):
		return false
	var gi: GeometryInstance3D = r.node
	if not gi.is_visible_in_tree():
		return false
	var d := _cam.global_position.distance_to(r.centre)
	return (float(r.end) <= 0.0 or d < float(r.end) + float(r.margin)) and d >= float(r.begin)


var _scan_t := 0


func _check() -> void:
	_cam = root.get_viewport().get_camera_3d()
	_scan_t += 1
	if _scan_t % 8 == 0:
		_scan(false)
	var cp := _cam.global_position
	for id in _geo:
		var r: Dictionary = _geo[id]
		var now := _drawn(r)
		if now and not bool(r.drawn) and is_instance_valid(r.node):
			_why.changes += 1
			var why := "streamed in" if float(r.end) <= 0.0 or cp.distance_to(r.centre) < float(r.end) - 2.0 else "draw range %.0f m" % (float(r.end) + float(r.margin))
			var gi: GeometryInstance3D = r.node
			if gi is MultiMeshInstance3D:
				var mm := (gi as MultiMeshInstance3D).multimesh
				var ma := mm.mesh.get_aabb() if mm and mm.mesh else AABB()
				for k in (mm.instance_count if mm else 0):
					var b := gi.global_transform * mm.get_instance_transform(k) * ma
					_pop_if(gi, b, why + " (MultiMesh, from its centre %.0f m off)" % cp.distance_to(r.centre))
			else:
				_pop_if(gi, r.box, why)
		r.drawn = now


func _pop_if(gi: GeometryInstance3D, b: AABB, why: String) -> void:
	var size := maxf(b.size.x, maxf(b.size.y, b.size.z))
	if size <= POP_SIZE:
		_why.small += 1
		return
	var cp := _cam.global_position
	var near := Vector3(clampf(cp.x, b.position.x, b.end.x), clampf(cp.y, b.position.y, b.end.y), clampf(cp.z, b.position.z, b.end.z))
	var d := cp.distance_to(near)
	if d > POP_NEAR:
		_why.far += 1
		return
	var c := b.get_center()
	if not (_cam.is_position_in_frustum(c) or _cam.is_position_in_frustum(near)):
		_why["off screen"] += 1
		return
	var hit := _space.intersect_ray(PhysicsRayQueryParameters3D.create(cp, c, 1, [_player.get_rid()]))
	if not hit.is_empty() and not b.grow(0.6).has_point(hit.position) and cp.distance_to(hit.position) < cp.distance_to(c) - size * 0.5 - 0.5:
		_why["behind a wall"] += 1
		return                                         # (behind a wall)
	var path := String(gi.get_path())
	var at := _l(near)
	_pops.append({"what": path.get_slice("/", path.get_slice_count("/") - 2) + "/" + String(gi.name), "dist": snappedf(d, 0.1),
		"size": snappedf(size, 0.1), "why": why, "at": [snappedf(at.x, 0.1), snappedf(at.y, 0.1), snappedf(at.z, 0.1)]})
