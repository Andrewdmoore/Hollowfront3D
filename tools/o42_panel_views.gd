extends SceneTree
## Which of Outpost-42's backing panels (tools/blender/outpost42_edges.py: O42Fix_Backing_*) can be seen from where people
## walk: every navmesh vertex's eye point (1.6 m up, one per 2 m cell) looks at every panel face within REACH m that
## faces it; an unobstructed ray (the panels have no collision, so a ray that reaches the face sees it) counts.
## In: a dump of the panel faces (JSON [{obj, face, c, n, area, mat}], Godot city space); out: the same with
## "views" (eye points that see it), "eye" (the nearest) and "dist".
## Run: godot --headless --path . -s res://tools/o42_panel_views.gd -- <in.json> <out.json>

const REACH := 40.0
const MIN_AREA := 0.6
const CELL := 2.0

var _city: Outpost42City


func _initialize() -> void:
	_run()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var faces: Array = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var root3 := Node3D.new()
	root.add_child(root3)
	current_scene = root3
	await process_frame
	_city = Outpost42City.new()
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
	for i in 3:
		await physics_frame
	var nm: NavigationMesh = load(Outpost42City.DIR + "nav.res")
	var eyes := {}
	for v in nm.vertices:
		var key := Vector3i(int(floor(v.x / CELL)), int(round(v.y)), int(floor(v.z / CELL)))
		if not eyes.has(key):
			eyes[key] = v + Vector3.UP * 1.6
	var eye_list: Array = eyes.values()
	print("[o42_panel_views] %d faces, %d eye points" % [faces.size(), eye_list.size()])
	var space := root3.get_world_3d().direct_space_state
	var seen := 0
	for f: Dictionary in faces:
		f["views"] = 0
		if float(f.area) < MIN_AREA:
			continue
		var c := Vector3(f.c[0], f.c[1], f.c[2])
		var n := Vector3(f.n[0], f.n[1], f.n[2])
		var best := INF
		for e: Vector3 in eye_list:
			var d := e.distance_to(c)
			if d > REACH or (e - c).dot(n) <= 0.05 * d:
				continue
			var q := PhysicsRayQueryParameters3D.create(e, c + n * 0.06)
			if space.intersect_ray(q).is_empty():
				f.views = int(f.views) + 1
				if d < best:
					best = d
					f["eye"] = [e.x, e.y, e.z]
		if int(f.views) > 0:
			f["dist"] = best
			seen += 1
	FileAccess.open(args[1], FileAccess.WRITE).store_string(JSON.stringify(faces))
	print("[o42_panel_views] %d faces seen from somewhere -> %s" % [seen, args[1]])
	quit()
