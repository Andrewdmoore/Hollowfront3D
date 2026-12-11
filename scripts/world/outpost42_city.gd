class_name Outpost42City
extends Node3D
## Outpost-42, the capital city in orbit (docs/OUTPOST42.md; the .blend: assets/models/zones/outpost42.blend), as a zone
## of its own in the game scene: loaded at ORIGIN -- far from the Ashen Reaches and the Underdeep in every direction, so
## nothing down there reaches it -- when the shuttle brings the player up (ShuttleFlight), freed when they fly home.
##
## Streaming: the city is chunks (tools/blender/outpost42_export.py: a GLB per district, the ring's and the boulevards'
## dressing in four sectors). The hub, the ring's and the spokes' shells and the views outside are always there; every
## other chunk loads in the background once the player is within LOAD_DIST of one of its 20 m cells (city.json "cells":
## a quadrant is a ring sector, not its box) and goes again past UNLOAD_DIST (LOAD_DIST_BY overrides: the Spire is the
## city's landmark, seen from everywhere through the glass roofs). chunk_loaded / chunk_unloaded tell the rest (its
## people come and go with it: O42People).
## Per chunk:
##   materials   O42Materials (one shared material per name)
##   MultiMesh   every mesh placed often (instances.json: benches, sofas, planters, columns, the pack's floor tiles,
##               railings, gallery lamps) is one MultiMeshInstance3D per mesh, drawn to the same range as a single one
##               of its size would be; the "col" placements get collision (one static body, a shape each)
##   lights      the SHADOW_BUDGET nearest cast shadows (dual-paraboloid), every light fades out past its fade range
##   occluders   the big solid boxes of the chunk's building pieces (OCCLUDE_MIN): walls and towers hide what's behind
## The whole city:
##   sky         space (the title's sky, Ashfall 7 km below with its haze: OrbitView's look); fog volumes from the
##               FogVolume_<District> markers (real volumetric fog); a cool station key light, no sun
##   motion      o42_anim "rotate" / "hover" nodes (holo logos, drones), the docks' cranes on their rails (Crane_n
##               rail_x), the neon and holo-ads in their shaders (O42Materials)
##   sanctuary   no combat anywhere in the city (in_sanctuary(): AbilitySystem refuses hostile casts)
##   the rest    traffic past the windows (O42Traffic), the maglev (O42Tram), the people (O42People), lifts, seats,
##               discoveries, the pond, the Underdecks' secrets (O42Places), the arrival ceremony (O42Ceremony), the
##               city's sound (O42Audio)
## Markers: markers.json (every empty of the .blend: name, Godot transform in city space, properties); marker_xform()
## gives one in world space.

signal chunk_loaded(chunk: String, node: Node3D)
signal chunk_unloaded(chunk: String)
signal prepared

const DIR := "res://assets/models/zones/outpost42/city/"
const ORIGIN := Vector3(-6000.0, 0.0, 6000.0)
const DISPLAY_NAME := "Outpost-42"
const LOAD_DIST := 45.0
const UNLOAD_DIST := 75.0
## Streaming looks ahead: the chunks round where the player will be in PREFETCH s at their current pace load too (a
## district is in before it comes into view, not as it does).
const PREFETCH := 2.0
const LOAD_DIST_BY := {"KesslerSpire": 260.0, "ArrivalDocks": 80.0}
const STREAM_TICK := 0.25
## Districts this much past their load distance are loaded, built and their collision warmed ahead (not added to the
## tree): when the player walks into reach, adding one is only add_child.
const READY_AHEAD := 25.0
## Collision warming's share of a frame (ms): Jolt builds a shape the first time a body using it enters the space (a
## district's trimeshes: 10-30 ms at once), and keeps it built -- so a chunk's shapes go through WarmBody a few a frame
## before the chunk is added, and the chunk's own bodies then cost next to nothing.
const WARM_MS := 2.5
## Frames between two districts going into the tree (a district's first frames drawn cost a few ms more).
const ADD_GAP := 8
const SHADOW_BUDGET := 3
## Every chunk light's imported energy (scenes/outpost42/o42_import.gd) times this: the city's overall brightness.
const LIGHT_SCALE := 0.4
## How much of a lamp's light its fog volume catches (1.0 = Godot's default: pendants drew white-out cones).
const SPOT_FOG := 0.25
const OMNI_FOG := 0.5
## The station's fill: an even ambient (no corner is pitch black: the visual sweep, tools/visual_sweep.gd, measures it)
## and a soft shadowless key from above, so walls and steps read by their faces.
const AMBIENT := 1.1
## The glow pass's strength (the neon's halo). 0.45 with bloom smeared every sign's letters into one blob.
const GLOW_INTENSITY := 0.3
const KEY_ENERGY := 0.3
## The compact city's draw distances: lights fade from LIGHT_FADE m; every mesh and MultiMesh cell draws to a range by
## its size (RANGES: [largest size below, range]; bigger than the last always draws: buildings, facades, the shells), and
## fades in and out over the last RANGE_FADE of it (dithered) instead of snapping. Only small clutter is short-range;
## nothing over a metre starts drawing nearer than ~45 m (tools/visual_sweep.gd --popin checks it).
const LIGHT_FADE := 30.0
const RANGES := [[0.9, 36.0], [3.5, 75.0], [9.0, 140.0], [24.0, 260.0]]
const RANGE_FADE := 0.15
## MultiMesh pieces are split into cells this big: a MultiMesh's draw range is measured from its bounds' centre, so a
## district-wide one came and went all at once, wherever its pieces stood.
const INSTANCE_CELL := 24.0
const LIGHT_TICK := 0.4
## A box part of a chunk mesh at least this big in two directions occludes (m).
const OCCLUDE_MIN := 6.0
## Instanced placements no bigger than this (m) get one convex hull each; bigger ones (pack corridors: walked
## through) their trimesh.
const CONVEX_BELOW := 3.0
const MIN_LOADING := 1.2
const PLANET_RADIUS := 60000.0
const PLANET_BELOW := 7000.0
const ATMOSPHERE := 900.0
const SUN_DIR := Vector3(0.62, 0.28, -0.73)
## The player's camera sees this far while in the city (Ashfall's horizon 7 km down; the outer habitat ring).
const CAMERA_FAR := 120000.0

static var _busy := false
## Tests / profiling: print what took longer than 20 ms on the main thread (a chunk built, someone spawned).
static var debug_timing := false
## Profiling: what the city did lately, [frame, what, ms] (debug_timing only).
static var events: Array = []


static func note(what: String, ms: float) -> void:
	if debug_timing:
		events.append([Engine.get_process_frames(), what, ms])
		if events.size() > 200:
			events.pop_front()

var inside := false
var is_prepared := false
var manifest := {}
var chunks := {}              # name -> {spec, state ("out" / "loading" / "in"), node}
var markers := {}             # name -> {xform: Transform3D (city space), props, parent, size}
var instances := {}           # chunk -> {LIB__mesh: {col: [...], nocol: [...]}}
var lib := {}                 # LIB__mesh -> Mesh
var _lib_shapes := {}
var _lights: Array[Light3D] = []
var _anims: Array = []        # [node, kind, base transform, phase, radius]
var _cranes: Array = []
var _stream_t := 0.0
var _stream_last := Vector3.INF
var _last_add_frame := -1
var _in_drum := false
var _warm_body: StaticBody3D
var _warmed := {}            # Shape3D -> true (built by Jolt already)
var _warm_queue: Array = []  # [chunk, Shape3D]
## Chunks loaded and built on the main thread instead of the loader / worker threads: under the headless dummy
## renderer (the verify tools, a dedicated server) whose resource tables aren't thread-safe -- meshes and materials
## made off the main thread there corrupt them ("Attempting to initialize the wrong RID", "Parameter "m" is null")
## and can crash it. The real renderers take resources from any thread.
var _sync_build := DisplayServer.get_name() == "headless"
## Inside the Concourse's drum the quadrants behind it aren't loaded (the drum and the dome hide them; they come in as
## you walk out into a spoke): the districts that sit behind the drum.
const BEHIND_DRUM := ["CommerceRing", "CivicQuarter", "AcademyWing", "ResidentialRing", "LeisureDeck", "Underdecks"]
## Inside the drum, a district behind it stays loaded only this near (the one you came in from, for the way back out).
const DRUM_KEEP := 45.0
var _light_t := 0.0
var _time := 0.0
var _saved := {}
var _dummy_env: WorldEnvironment
var environment: Environment
var planet: MeshInstance3D
var atmosphere: MeshInstance3D
var key_light: DirectionalLight3D
## Subsystems (added in _ready; tests reach them through here).
var traffic: Node
var tram: Node
var people: Node
var places: Node
var doors: Node
var audio: Node
var ceremony: Node
var life: Node
var jobs: Node
var race: Node


## The city in `tree`'s current scene, or null.
static func current(tree: SceneTree) -> Outpost42City:
	return tree.get_first_node_in_group(&"outpost42_city") as Outpost42City


## Is the player in the city now (sanctuary: no combat)?
static func in_sanctuary(tree: SceneTree) -> bool:
	var c := current(tree)
	return c != null and c.inside


## The city instance, made (not yet prepared) if there isn't one.
static func instance(tree: SceneTree) -> Outpost42City:
	var c := current(tree)
	if c == null:
		c = Outpost42City.new()
		c.name = "Outpost42City"
		tree.current_scene.add_child(c)
		c.global_position = ORIGIN
	return c


func _ready() -> void:
	add_to_group(&"outpost42_city")
	manifest = _json(DIR + "city.json")
	instances = _json(DIR + "instances.json")
	var ml: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + "markers.json"))
	for m: Dictionary in ml if ml is Array else []:
		markers[String(m.name)] = {"xform": _xf(m.xform), "props": m.get("props", {}), "parent": String(m.get("parent", "")),
			"size": float(m.get("size", 1.0)), "instance": String(m.get("instance", ""))}
	for c: Dictionary in manifest.get("chunks", []):
		chunks[String(c.name)] = {"spec": c, "state": "out", "node": null}
	O42Materials.prewarm()
	_load_lib()
	for key: String in lib:                     # (every placement's shape made now: the chunk builders only read them)
		_lib_shape(key)
	_warm_body = StaticBody3D.new()
	_warm_body.name = "WarmBody"
	_warm_body.collision_layer = 0
	_warm_body.collision_mask = 0
	add_child(_warm_body)
	_warm_body.position = Vector3(0.0, -5000.0, 0.0)          # (far under the city; touches nothing)
	_build_sky()
	_build_fog()
	visible = false
	for script_path in ["res://scripts/world/o42_traffic.gd", "res://scripts/world/o42_tram.gd", "res://scripts/world/o42_people.gd",
			"res://scripts/world/o42_places.gd", "res://scripts/world/o42_doors.gd", "res://scripts/world/o42_audio.gd", "res://scripts/world/o42_ceremony.gd",
			"res://scripts/world/o42_life.gd", "res://scripts/world/city_jobs.gd", "res://scripts/world/drone_race.gd"]:
		if ResourceLoader.exists(script_path):
			var n: Node = (load(script_path) as GDScript).new()
			add_child(n)
	traffic = get_node_or_null("O42Traffic")
	tram = get_node_or_null("O42Tram")
	people = get_node_or_null("O42People")
	places = get_node_or_null("O42Places")
	doors = get_node_or_null("O42Doors")
	audio = get_node_or_null("O42Audio")
	ceremony = get_node_or_null("O42Ceremony")
	life = get_node_or_null("O42Life")
	jobs = get_node_or_null("CityJobs")
	race = get_node_or_null("DroneRace")


func _exit_tree() -> void:
	if is_instance_valid(_dummy_env) and _dummy_env.get_parent() == null:
		_dummy_env.free()
	for k: String in chunks:                    # (a chunk still building: wait for it, then drop it)
		var c: Dictionary = chunks[k]
		if c.has("task"):
			WorkerThreadPool.wait_for_task_completion(int(c.task))
			c.erase("task")
			if c.get("built") is Node:
				(c.built as Node).free()
			c.built = null
		elif c.state == "ready" and c.get("built") is Node:     # (built ahead, never added)
			(c.built as Node).free()
			c.built = null
	O42Materials.release_retired()              # (after the builders are done)


static func _json(path: String) -> Dictionary:
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return v if v is Dictionary else {}


static func _xf(a: Array) -> Transform3D:
	return Transform3D(Basis(Vector3(a[0], a[1], a[2]), Vector3(a[3], a[4], a[5]), Vector3(a[6], a[7], a[8])), Vector3(a[9], a[10], a[11]))


# ------------------------------------------------------------------ markers

func has_marker(n: String) -> bool:
	return markers.has(n)


## A marker's transform in world space (identity at the city's origin if there's none).
func marker_xform(n: String) -> Transform3D:
	var m: Dictionary = markers.get(n, {})
	return global_transform * (m.xform as Transform3D) if not m.is_empty() else global_transform


func marker_pos(n: String) -> Vector3:
	return marker_xform(n).origin


func marker_props(n: String) -> Dictionary:
	return (markers.get(n, {}) as Dictionary).get("props", {})


## Marker names starting with `prefix`, sorted naturally (Sit_Ring_2 before Sit_Ring_10).
func marker_names(prefix: String) -> Array[String]:
	var out: Array[String] = []
	for k: String in markers:
		if k.begins_with(prefix):
			out.append(k)
	out.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	return out


## The chunk whose cells hold city-space point `p` (nearest cell; "" if none within 40 m). Always-loaded chunks count
## only if nothing else does.
func chunk_at(p: Vector3, include_always := false) -> String:
	var best := ""
	var best_d := 40.0
	for k: String in chunks:
		var spec: Dictionary = chunks[k].spec
		if (bool(spec.always) and not include_always) or k == "Views":
			continue
		var d := _cell_distance(spec, p)
		if d < best_d:
			best_d = d
			best = k
	return best


## The district a world point is in, by name (the minimap's and the map's label): the Underdecks below the deck, the
## Concourse under its dome, a spoke by its direction, else its chunk's district (District_<name> "display").
const CONCOURSE_R := 58.0
const SPOKE_NAMES := {"E": "Meridian Avenue", "N": "Arrival Way", "W": "Hearth Row", "S": "Horizon Walk"}


func district_at(world: Vector3) -> String:
	var p := to_local(world)
	if p.y < -5.0:
		return "The Underdecks"
	if Vector2(p.x, p.z).length() < CONCOURSE_R:
		return "The Grand Concourse"
	var k := chunk_at(p, true)
	if k == "":
		return DISPLAY_NAME
	var d := String(chunks[k].spec.district)
	if d == "Boulevards":
		var a := fposmod(rad_to_deg(atan2(-p.z, p.x)) + 45.0, 360.0)
		return String(SPOKE_NAMES[["E", "N", "W", "S"][int(a / 90.0)]])
	if d == "RingPromenade":
		return "The Ring Promenade"
	return String(marker_props("District_" + d).get("display", d.capitalize()))


# ------------------------------------------------------------------ streaming

## Loads what's round city-space point `at` (and the always-loaded chunks) and waits for it: the arrival, behind the
## loading screen or the flight. `progress` (0..1) is called as it goes.
func prepare(at: Vector3, progress := Callable()) -> void:
	var want: Array[String] = []
	for k: String in chunks:
		if bool(chunks[k].spec.always) or _cell_distance(chunks[k].spec, at) < _load_dist(k):
			want.append(k)
	for k in want:
		chunks[k].want_in = true
		_request(k)
	var done := 0
	while done < want.size():
		done = 0
		_warm_step()
		for k in want:
			_poll(k)
			_try_add(k)
			if chunks[k].state == "in" or chunks[k].get("failed", false):
				done += 1
		if progress.is_valid():
			progress.call(0.6 * float(done) / float(want.size()))
		await get_tree().process_frame
	if people and people.has_method("prebuild"):
		await people.prebuild(func(f: float) -> void:
			if progress.is_valid():
				progress.call(0.6 + 0.4 * f))
	is_prepared = true
	prepared.emit()


func _load_dist(k: String) -> float:
	return float(LOAD_DIST_BY.get(String(chunks[k].spec.district), LOAD_DIST))


## Distance (m) from city-space point `p` to the chunk's nearest occupied cell (the cell's own extent taken off), with
## the height outside its box.
func _cell_distance(spec: Dictionary, p: Vector3) -> float:
	var cell := float(manifest.get("cell", 20.0))
	var best := INF
	for c: Array in spec.cells:
		var cx := (float(c[0]) + 0.5) * cell
		var cz := (float(c[1]) + 0.5) * cell
		var dx := maxf(absf(p.x - cx) - cell * 0.5, 0.0)
		var dz := maxf(absf(p.z - cz) - cell * 0.5, 0.0)
		best = minf(best, dx * dx + dz * dz)
	var a: Array = spec.aabb
	var dy := maxf(maxf(float(a[1]) - p.y, p.y - (float(a[1]) + float(a[4]))), 0.0)
	return sqrt(best + dy * dy)


func _request(k: String) -> void:
	var c: Dictionary = chunks[k]
	if c.state != "out" or c.get("failed", false):
		return
	c.state = "loading"
	if _sync_build:                             # (no threads: see _sync_build)
		c.packed = ResourceLoader.load(String(c.spec.glb), "PackedScene")
		return
	ResourceLoader.load_threaded_request(String(c.spec.glb), "PackedScene", true)


func _poll(k: String) -> void:
	var c: Dictionary = chunks[k]
	if c.state != "loading":
		return
	if _sync_build:                             # loaded in _request; built and added here, on the main thread
		var loaded := c.get("packed") as PackedScene
		c.erase("packed")
		if loaded == null:
			push_error("Outpost42City: chunk %s failed to load" % k)
			c.state = "out"
			c.failed = true
			return
		_build_chunk(k, loaded)
		if c.get("want_in", false):
			_add_built(k)
		else:
			_build_instances(k, c.built as Node3D)   # (built ahead, as on the threaded path: added when in reach)
			c.state = "ready"
		return
	var path := String(c.spec.glb)
	var st := ResourceLoader.THREAD_LOAD_LOADED if c.has("task") else ResourceLoader.load_threaded_get_status(path)
	if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	if st != ResourceLoader.THREAD_LOAD_LOADED:
		push_error("Outpost42City: chunk %s failed to load (%d)" % [k, st])
		c.state = "out"
		c.failed = true                             # (prepare() stops waiting for it; streaming won't retry it)
		return
	if not c.has("task"):
		# built off the main thread (instanced, materials, MultiMesh, collision nodes: nothing in the tree yet);
		# only adding it to the tree happens here (no hitch when a district streams in)
		var packed := ResourceLoader.load_threaded_get(path) as PackedScene
		c.built = null
		c.task = WorkerThreadPool.add_task(_build_chunk.bind(k, packed), true, "o42 chunk " + k)
		return
	if not WorkerThreadPool.is_task_completed(int(c.task)):
		return
	WorkerThreadPool.wait_for_task_completion(int(c.task))
	c.erase("task")
	if c.get("want_out", false) or c.built == null:
		_add_built(k)                            # (drops it)
		return
	_build_instances(k, c.built as Node3D)       # (MultiMeshes and their collision nodes, still out of the tree)
	_queue_warm(k, c.built as Node3D)
	c.state = "ready"


## The chunk's shapes Jolt hasn't built yet, onto the warm queue.
func _queue_warm(k: String, node: Node3D) -> void:
	var seen := {}
	for cs in node.find_children("*", "CollisionShape3D", true, false):
		var sh := (cs as CollisionShape3D).shape
		if sh and not _warmed.has(sh) and not seen.has(sh):
			seen[sh] = true
			_warm_queue.append([k, sh])


## A few shapes through the warm body (WARM_MS of this frame).
func _warm_step() -> void:
	var t0 := Time.get_ticks_usec()
	while not _warm_queue.is_empty() and (Time.get_ticks_usec() - t0) < WARM_MS * 1000.0:
		var e: Array = _warm_queue.pop_front()
		var sh := e[1] as Shape3D
		if _warmed.has(sh) or chunks[String(e[0])].state != "ready":
			continue                             # (done already, or its chunk went)
		var cs := CollisionShape3D.new()
		cs.shape = sh
		_warm_body.add_child(cs)                 # (Jolt builds it here)
		_warm_body.remove_child(cs)
		cs.free()
		_warmed[sh] = true


func _warming(k: String) -> bool:
	for e: Array in _warm_queue:
		if String(e[0]) == k:
			return true
	return false


## A ready chunk (built, warmed) into the tree, if this frame hasn't had one yet.
func _try_add(k: String) -> void:
	var c: Dictionary = chunks[k]
	if c.state != "ready" or _warming(k):
		return
	if Engine.get_process_frames() - _last_add_frame < ADD_GAP and is_prepared and not _sync_build:
		return                                   # (one district into the tree every ADD_GAP frames: no pile-up)
	_last_add_frame = Engine.get_process_frames()
	_add_built(k)


## The chunk _build_chunk() made, into the tree (or dropped, if it went out of range while loading).
func _add_built(k: String) -> void:
	var c: Dictionary = chunks[k]
	var node := c.built as Node3D
	c.built = null
	if c.get("want_out", false) or node == null:      # (it went out of range while loading)
		if node:
			node.free()
		c.state = "out"
		c.want_out = false
		return
	var t0 := Time.get_ticks_usec()
	if node.get_node_or_null("Instances") == null:
		_build_instances(k, node)                # (the main-thread path: not built while it loaded)
	var ta := Time.get_ticks_usec()
	add_child(node)
	var tb := Time.get_ticks_usec()
	_register(node)
	var tc := Time.get_ticks_usec()
	O42Materials.dress(node, String(c.spec.district))
	c.node = node
	c.state = "in"
	var t1 := Time.get_ticks_usec()
	chunk_loaded.emit(k, node)
	note("add %s [inst %.0f tree %.0f reg %.0f dress %.0f signal %.0f]" % [k, (ta - t0) / 1000.0, (tb - ta) / 1000.0, (tc - tb) / 1000.0, (t1 - tc) / 1000.0, (Time.get_ticks_usec() - t1) / 1000.0], (Time.get_ticks_usec() - t0) / 1000.0)


## A worker thread's part: the chunk instanced and its materials swapped (from the prewarmed cache), out of the tree.
func _build_chunk(k: String, packed: PackedScene) -> void:
	var node := packed.instantiate() as Node3D
	node.name = "Chunk_" + k
	O42Materials.apply(node)
	chunks[k].built = node


func _unload(k: String) -> void:
	var c: Dictionary = chunks[k]
	if c.state == "loading":                    # (dropped when it's done loading / building)
		c.want_out = true
		return
	if c.state == "ready":                      # (built ahead, never added: just dropped)
		if c.get("built") is Node:
			(c.built as Node).free()
		c.built = null
		c.state = "out"
		c.want_in = false
		return
	if c.state != "in":
		return
	var node: Node3D = c.node
	_lights = _lights.filter(func(l: Light3D) -> bool: return is_instance_valid(l) and not node.is_ancestor_of(l))
	_anims = _anims.filter(func(a: Array) -> bool: return is_instance_valid(a[0]) and not node.is_ancestor_of(a[0]))
	_cranes = _cranes.filter(func(a: Array) -> bool: return is_instance_valid(a[0]) and not node.is_ancestor_of(a[0]))
	var t0 := Time.get_ticks_usec()
	chunk_unloaded.emit(k)
	node.queue_free()
	note("unload " + k, (Time.get_ticks_usec() - t0) / 1000.0)
	c.node = null
	c.state = "out"


## Every chunk in reach of city-space point `p` (or of `ahead`, where the player is heading) loads, every one past its
## unload distance from both goes (always-loaded ones stay).
func stream(p: Vector3, ahead := Vector3.INF) -> void:
	if ahead == Vector3.INF:
		ahead = p
	# (in the drum: past 6 m inside its wall going in, out only past 2 m inside it -- skirting the wall doesn't swap the
	# quadrants in and out)
	var r := Vector2(p.x, p.z).length()
	_in_drum = p.y > -2.0 and r < CONCOURSE_R - (2.0 if _in_drum else 6.0)
	var in_drum := _in_drum
	# (heading into the drum: the quadrants behind it would go again in a moment -- built ahead, but not added)
	var drum_ahead := ahead.y > -2.0 and Vector2(ahead.x, ahead.z).length() < CONCOURSE_R - 6.0
	for k: String in chunks:
		var c: Dictionary = chunks[k]
		_poll(k)
		if bool(c.spec.always):
			c.want_in = true
			_request(k)
			continue
		var d := minf(_cell_distance(c.spec, p), _cell_distance(c.spec, ahead))
		var near := _load_dist(k)
		if in_drum and String(c.spec.district) in BEHIND_DRUM:
			# (inside the drum its walls hide these: none loads; one loaded on the way in stays only as near as the
			# gate you came through (DRUM_KEEP), or the Concourse draws whole quadrants it can't see)
			c.want_in = false
			if c.state == "ready" and d < near + READY_AHEAD + (UNLOAD_DIST - LOAD_DIST):
				continue                         # (built ahead, out of the tree: kept for the way out)
			if c.state != "out" and _cell_distance(c.spec, p) > DRUM_KEEP:
				_unload(k)
			continue
		c.want_in = d < near and not (drum_ahead and String(c.spec.district) in BEHIND_DRUM)
		if d < near + READY_AHEAD:
			if c.state == "loading" and c.get("want_out", false):
				c.want_out = false
			_request(k)                          # (past `near`: loaded, built and warmed ahead, added when in reach)
		elif d > near + READY_AHEAD + (UNLOAD_DIST - LOAD_DIST):
			_unload(k)
		elif c.state == "in" and d > near + (UNLOAD_DIST - LOAD_DIST):
			_unload(k)


func loaded_chunks() -> Array[String]:
	var out: Array[String] = []
	for k: String in chunks:
		if chunks[k].state == "in":
			out.append(k)
	return out


func is_loaded(k: String) -> bool:
	return chunks.has(k) and chunks[k].state == "in"


# ------------------------------------------------------------------ instances (MultiMesh) and collision

func _load_lib() -> void:
	var scene := (load(String(manifest.get("lib", DIR + "lib.glb"))) as PackedScene).instantiate()
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		var m := (mi as MeshInstance3D).mesh
		O42Materials.apply_mesh(m)
		lib[String(mi.name)] = m
	scene.free()


func _lib_shape(key: String) -> Shape3D:
	if not _lib_shapes.has(key):
		var m: Mesh = lib[key]
		var s := m.get_aabb().size
		_lib_shapes[key] = m.create_convex_shape(true, true) if maxf(s.x, maxf(s.y, s.z)) < CONVEX_BELOW else m.create_trimesh_shape()
	return _lib_shapes[key]


func _build_instances(k: String, node: Node3D) -> void:
	var ci: Dictionary = instances.get(k, {})
	if ci.is_empty():
		return
	var root := Node3D.new()
	root.name = "Instances"
	node.add_child(root)
	var body := StaticBody3D.new()
	body.name = "InstanceCollision"
	root.add_child(body)
	for key: String in ci:
		var mesh: Mesh = lib.get(key)
		if mesh == null:
			push_warning("Outpost42City: no library mesh %s" % key)
			continue
		var list: Array = (ci[key].col as Array) + (ci[key].nocol as Array)
		var maabb := mesh.get_aabb()
		var s := maabb.size
		var size := maxf(s.x, maxf(s.y, s.z))
		var r := range_for(size)
		# (ranged pieces: one MultiMesh per INSTANCE_CELL cell, its range measured from its own few pieces)
		var cells := {}
		for i in list.size():
			var x := _xf(list[i])
			var ck := Vector2i(floori(x.origin.x / INSTANCE_CELL), floori(x.origin.z / INSTANCE_CELL)) if r > 0.0 else Vector2i.ZERO
			if not cells.has(ck):
				cells[ck] = []
			cells[ck].append(x)
		var n := 0
		for ck: Vector2i in cells:
			var xs: Array = cells[ck]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = xs.size()
			var box := AABB()
			for i in xs.size():
				mm.set_instance_transform(i, xs[i])
				box = ((xs[i] as Transform3D) * maabb) if i == 0 else box.merge((xs[i] as Transform3D) * maabb)
			mm.custom_aabb = box                      # (its bounds stated: culling never has to guess them)
			var mmi := MultiMeshInstance3D.new()
			mmi.name = key if cells.size() == 1 else "%s_%d" % [key, n]
			mmi.set_meta(&"lib", key)
			mmi.multimesh = mm
			set_range(mmi, size)
			if key.contains("Platform"):
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if key.contains("Platform_Large"):
					mmi.material_override = O42Materials.tile_material()   # (the deck's panels on the pack's plain slabs)
			elif size < 2.0:
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mmi)
			n += 1
		var shape: Shape3D = null
		for x: Array in ci[key].col:
			if shape == null:
				shape = _lib_shape(key)
			var cs := CollisionShape3D.new()
			cs.shape = shape
			cs.transform = _xf(x)
			body.add_child(cs)
			cs.set_meta(&"lib", key)                    # (which prop: tools/verify_stairs.gd names what's in the way)


## Draw range by size (RANGES), fading in over its last RANGE_FADE; 0 = always.
static func range_for(size: float) -> float:
	for r: Array in RANGES:
		if size < float(r[0]):
			return float(r[1])
	return 0.0


static func set_range(gi: GeometryInstance3D, size: float) -> void:
	var r := range_for(size)
	gi.visibility_range_end = r
	gi.visibility_range_end_margin = maxf(4.0, r * RANGE_FADE) if r > 0.0 else 0.0
	gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF if r > 0.0 else GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED


func _register(node: Node3D) -> void:
	for l in node.find_children("*", "Light3D", true, false):
		var li := l as Light3D
		li.set_meta(&"casts", not String(li.name).contains("Neon") and not String(li.name).contains("Tram"))
		li.light_energy = float(li.get_meta(&"on_energy", li.light_energy)) * LIGHT_SCALE
		# (in the districts' fog volumes a lamp's full share drew a solid white cone under it: a haze, not a beam)
		li.light_volumetric_fog_energy = SPOT_FOG if li is SpotLight3D else OMNI_FOG
		li.distance_fade_begin = LIGHT_FADE                # (the compact city: lights packed close, fade them sooner)
		li.distance_fade_length = 8.0
		li.distance_fade_shadow = 20.0
		_lights.append(li)
	for g in node.find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		if gi.has_meta(&"o42_ranged") or gi is MultiMeshInstance3D or gi.visibility_range_end <= 0.0:
			continue                              # (the import leaves the shells, landmarks and Views unranged)
		gi.set_meta(&"o42_ranged", true)
		var sz := (gi.global_transform.basis * gi.get_aabb().size).abs()
		set_range(gi, maxf(sz.x, maxf(sz.y, sz.z)))
	for n in node.find_children("*", "Node3D", true, false):
		var ex: Dictionary = n.get_meta("extras", {}) if n.has_meta("extras") else {}
		var kind := String(ex.get("o42_anim", ""))
		if kind in ["rotate", "hover"]:
			_anims.append([n, kind, (n as Node3D).transform, randf() * TAU, float(ex.get("radius", 4.0))])
	# the docks' cranes on their rails
	for cname in marker_names("Crane_"):
		var cm := String(cname)
		var crane := node.find_child(cm.replace("Crane_", "Docks_Crane_") + "*", true, false) as Node3D
		if crane:
			var rail: Array = marker_props(cm).get("rail_x", [-100.0, 100.0])
			_cranes.append([crane, crane.position, float(rail[0]), float(rail[1]), randf() * TAU])


# ------------------------------------------------------------------ sky, light, fog

func _build_sky() -> void:
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://assets/shaders/space_sky.gdshader")
	sky_mat.set_shader_parameter(&"sun_direction", SUN_DIR)
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.52, 0.56, 0.66)
	environment.ambient_light_energy = AMBIENT
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = 1.0
	# (a soft neon halo, not a wash: no bloom of the whole frame, and only what's lit over the threshold glows --
	# O42Materials.EMIT_CAP and the neon / holo shaders' caps keep signs and screens just over it, readable)
	environment.glow_enabled = true
	environment.glow_intensity = GLOW_INTENSITY
	environment.glow_strength = 0.75
	environment.glow_bloom = 0.0
	environment.glow_hdr_threshold = 1.2
	environment.set_glow_level(1, 0.0)
	environment.set_glow_level(2, 0.55)
	environment.set_glow_level(3, 0.3)
	environment.set_glow_level(4, 0.1)
	environment.volumetric_fog_enabled = true
	environment.volumetric_fog_density = 0.0
	environment.volumetric_fog_albedo = Color(0.6, 0.66, 0.75)
	environment.volumetric_fog_length = 90.0
	environment.volumetric_fog_detail_spread = 1.6
	environment.volumetric_fog_ambient_inject = 0.35
	environment.volumetric_fog_sky_affect = 0.0
	environment.ssao_enabled = false
	_dummy_env = WorldEnvironment.new()
	_dummy_env.name = "DummyEnvironment"
	_dummy_env.environment = Environment.new()
	key_light = DirectionalLight3D.new()
	key_light.name = "StationKeyLight"
	key_light.light_color = Color(0.80, 0.86, 1.0)
	key_light.light_energy = KEY_ENERGY
	key_light.shadow_enabled = false
	key_light.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	key_light.visible = false
	add_child(key_light)
	key_light.look_at_from_position(Vector3.ZERO, Vector3(-0.3, -1.0, 0.45), Vector3.FORWARD)
	var centre := Vector3(0.0, -PLANET_BELOW - PLANET_RADIUS, 0.0)
	planet = _sphere("Ashfall", PLANET_RADIUS, "res://assets/shaders/ashfall_planet.gdshader", 192, 96)
	planet.position = centre
	atmosphere = _sphere("Ashfall_Atmosphere", PLANET_RADIUS + ATMOSPHERE, "res://assets/shaders/ashfall_atmosphere.gdshader", 160, 80)
	atmosphere.position = centre
	var am := atmosphere.mesh.material as ShaderMaterial
	am.set_shader_parameter(&"planet_radius", PLANET_RADIUS - 12.0)
	am.set_shader_parameter(&"atmosphere_radius", PLANET_RADIUS + ATMOSPHERE)


func _sphere(node_name: String, r: float, shader: String, radial: int, rings: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = radial
	m.rings = rings
	var mat := ShaderMaterial.new()
	mat.shader = load(shader)
	mat.set_shader_parameter(&"sun_direction", SUN_DIR)
	m.material = mat
	mi.mesh = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## The FogVolume_<District> markers: a box of volumetric fog each (extents, density, albedo).
func _build_fog() -> void:
	for n in marker_names("FogVolume_"):
		var p := marker_props(n)
		var ext: Array = p.get("extents", [40.0, 40.0, 10.0])
		var alb: Array = p.get("albedo", [0.6, 0.65, 0.75])
		var fv := FogVolume.new()
		fv.name = n
		fv.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
		# (extents are Blender's x, y, z half sizes: Godot's x, z, y)
		fv.size = Vector3(float(ext[0]), float(ext[2]), float(ext[1])) * 2.0
		var fm := FogMaterial.new()
		fm.density = clampf(float(p.get("density", 0.01)) * 0.35, 0.001, 0.012)
		fm.albedo = Color(float(alb[0]), float(alb[1]), float(alb[2]))
		fm.edge_fade = 0.25
		fv.material = fm
		add_child(fv)
		fv.transform = Transform3D(Basis(), (markers[n].xform as Transform3D).origin)


# ------------------------------------------------------------------ in and out

## The player arrives: the zone below hidden, the city's sky, light and fog on, the player at `at` (a marker).
func enter(player: Node3D, at: String = "Spawn_Arrival") -> void:
	var scene := get_tree().current_scene
	_saved.clear()
	for n in ["Terrain", "Outpost", "Zone", "Atmosphere", "Sun"]:
		var node := scene.get_node_or_null(n) as Node3D
		if node:
			_saved[n] = node.visible
			node.visible = false
	var atmo := scene.get_node_or_null("Atmosphere")
	if atmo:
		_saved["atmo_mode"] = atmo.process_mode
		atmo.process_mode = Node.PROCESS_MODE_DISABLED
		for a in atmo.find_children("*", "AudioStreamPlayer", true, false):
			(a as AudioStreamPlayer).stream_paused = true
	var we := scene.get_node_or_null("WorldEnvironment") as WorldEnvironment
	var sun := scene.get_node_or_null("Sun")
	if we:
		_saved["env"] = we.environment
		we.environment = environment
		if sun and "world_environment" in sun:          # (the clock keeps running, lighting a stand-in sky)
			_saved["sun_we"] = sun.world_environment
			sun.world_environment = _dummy_env
	var cam := get_viewport().get_camera_3d()
	if cam:
		_saved["cam_far"] = cam.far
		cam.far = CAMERA_FAR
	visible = true
	key_light.visible = true
	inside = true
	add_to_group(&"respawn_override")
	_put(player, marker_xform(at))
	stream(to_local(player.global_position))
	_update_lights(player.global_position)
	QuestLog.instance().set_flag("visited_outpost42")
	QuestLog.instance().notify.emit("Outpost-42. A sanctuary: weapons stay holstered here.", "system")
	if audio and audio.has_method("start"):
		audio.start()


## The player leaves for `back_to` (world): everything below as it was; the city freed (a fresh one next time).
func leave(player: Node3D, back_to: Transform3D, free_city := true) -> void:
	inside = false
	remove_from_group(&"respawn_override")
	var scene := get_tree().current_scene
	for n in ["Terrain", "Outpost", "Zone", "Atmosphere", "Sun"]:
		var node := scene.get_node_or_null(n) as Node3D
		if node and _saved.has(n):
			node.visible = bool(_saved[n])
	var atmo := scene.get_node_or_null("Atmosphere")
	if atmo and _saved.has("atmo_mode"):
		atmo.process_mode = _saved["atmo_mode"]
		for a in atmo.find_children("*", "AudioStreamPlayer", true, false):
			(a as AudioStreamPlayer).stream_paused = false
	var we := scene.get_node_or_null("WorldEnvironment") as WorldEnvironment
	var sun := scene.get_node_or_null("Sun")
	if we and _saved.has("env"):
		we.environment = _saved["env"]
	if sun and _saved.has("sun_we"):
		sun.world_environment = _saved["sun_we"]
	var cam := get_viewport().get_camera_3d()
	if cam and _saved.has("cam_far"):
		cam.far = float(_saved["cam_far"])
	if audio and audio.has_method("stop"):
		audio.stop()
	_put(player, back_to)
	if free_city:
		remove_from_group(&"outpost42_city")
		queue_free()
	else:
		visible = false


static func _put(player: Node3D, xf: Transform3D) -> void:
	player.global_position = xf.origin + Vector3.UP * 0.1
	var fwd := -xf.basis.z
	fwd.y = 0.0
	if fwd.length() > 0.01:
		player.rotation.y = atan2(-fwd.x, -fwd.z)
	if "velocity" in player:
		player.velocity = Vector3.ZERO
	if player.has_method("reset_camera"):
		player.reset_camera()


## Where someone who falls in here comes back (Underdeep's respawn_override contract): the Med Bay.
func respawn_transform(_who: Node3D) -> Transform3D:
	return marker_xform("Spawn_Graveyard" if has_marker("Spawn_Graveyard") else "Spawn_Arrival")


# ------------------------------------------------------------------ every frame

func _process(delta: float) -> void:
	_time += delta
	(planet.mesh.material as ShaderMaterial).set_shader_parameter(&"spin", _time * 0.0012)
	if not inside:
		return
	var player := Interaction.instance().get_player()
	if player == null:
		return
	O42Materials.release_retired()
	_warm_step()
	for k: String in chunks:                    # (built-ahead districts in reach: one into the tree a frame)
		if chunks[k].state == "ready" and chunks[k].get("want_in", false):
			_try_add(k)
	_stream_t -= delta
	if _stream_t <= 0.0:
		_stream_t = STREAM_TICK
		var lp := to_local(player.global_position)
		var v := (lp - _stream_last) / STREAM_TICK if _stream_last != Vector3.INF else Vector3.ZERO
		_stream_last = lp
		if v.length() > 20.0:                     # (a teleport, not a pace)
			v = Vector3.ZERO
		stream(lp, lp + Vector3(v.x, 0.0, v.z) * PREFETCH)
	_light_t -= delta
	if _light_t <= 0.0:
		_light_t = LIGHT_TICK
		_update_lights(player.global_position)
	for a in _anims:
		var n := a[0] as Node3D
		if not is_instance_valid(n):
			continue
		var base: Transform3D = a[2]
		if a[1] == "rotate":
			n.transform = Transform3D(base.basis.rotated(Vector3.UP, _time * 0.35 + float(a[3])), base.origin)
		else:
			var r := float(a[4]) * 0.25
			n.transform = Transform3D(base.basis.rotated(Vector3.UP, sin(_time * 0.2 + float(a[3])) * 0.6),
				base.origin + Vector3(sin(_time * 0.21 + a[3]) * r, sin(_time * 1.1 + a[3]) * 0.35, cos(_time * 0.17 + a[3]) * r))
	for c in _cranes:
		var cr := c[0] as Node3D
		if is_instance_valid(cr):
			var t := (sin(_time * 0.05 + float(c[4])) + 1.0) * 0.5
			cr.position = Vector3(lerpf(float(c[2]), float(c[3]), t), (c[1] as Vector3).y, (c[1] as Vector3).z)


## The SHADOW_BUDGET nearest lights built to cast shadows do; the rest light without.
func _update_lights(p: Vector3) -> void:
	_lights = _lights.filter(func(l: Light3D) -> bool: return is_instance_valid(l))
	var cands: Array = []
	for l in _lights:
		if bool(l.get_meta(&"casts", true)) and l.is_visible_in_tree():
			var d := l.global_position.distance_to(p)
			if d < l.distance_fade_begin * 0.6:
				cands.append([d, l])
	cands.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var keep := {}
	for i in mini(SHADOW_BUDGET, cands.size()):
		keep[cands[i][1]] = true
	for l in _lights:
		var want := keep.has(l)
		if l.shadow_enabled != want:
			l.shadow_enabled = want


## How many lights cast shadows now (tests: within the budget).
func shadowed_lights() -> int:
	return _lights.filter(func(l: Light3D) -> bool: return is_instance_valid(l) and l.shadow_enabled).size()
