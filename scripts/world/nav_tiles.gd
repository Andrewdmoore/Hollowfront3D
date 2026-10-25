class_name NavTiles
extends RefCounted
## Small navigation maps for the mobs (docs/PERFORMANCE.md). Godot's map queries -- the closest point on the mesh, a
## path's start and end -- scan every polygon of the map: on the whole-zone navmesh (~78k polygons, 840 x 600 m) each
## costs ~2.4 ms, a path ~4.8 ms, and a room of Cinder Rats picking cover stalled frames for hundreds of ms. A mob
## never strays far from home (its leash), so it queries a tile map instead: the polygons of the TILE-m square its
## home is in plus MARGIN m all round (~5-8k polygons instead of ~78k: a tenth of the cost). The navigation server
## keeps ~1 KB a polygon (a tile ~5-10 MB), so only the ones in use exist: request() builds one on a worker thread as a
## camp nears the player (the PerfManager asks well before it wakes), map_for() hands back the world's map until
## it's ready, and evict() frees the tiles nothing asked for in a while. The player, the NPCs and the tools keep the
## world's map.

## A tile and the margin round it: a mob's leash (at most 50 m) and a path's detours stay inside.
const TILE := 80.0
const MARGIN := 55.0

static var _source: NavigationMesh
static var _origin := Vector2(-420.0, -300.0)
static var _buckets := {}          # Vector2i (TILE cell) -> PackedInt32Array of polygon indices (by centroid)
static var _maps := {}             # Vector2i -> map RID
static var _used := {}             # Vector2i -> Time.get_ticks_msec() it was last asked for
static var _tasks := {}            # Vector2i -> WorkerThreadPool task building its navmesh
static var _built := {}            # Vector2i -> NavigationMesh the task built (under _lock)
static var _lock := Mutex.new()


## Files the scene's navmesh polygons by tile (once, at load; ~0.1 s). Without it map_for() hands back the world map.
static func prepare(nm: NavigationMesh) -> void:
	clear()
	if nm == null:
		return
	_source = nm
	var verts := nm.get_vertices()
	for i in nm.get_polygon_count():
		var poly := nm.get_polygon(i)
		var c := Vector3.ZERO
		for k in poly:
			c += verts[k]
		c /= maxf(poly.size(), 1)
		var key := _cell(c)
		var bucket: PackedInt32Array = _buckets.get(key, PackedInt32Array())
		bucket.append(i)
		_buckets[key] = bucket                # (packed arrays are values: put it back)


static func clear() -> void:
	for id: int in _tasks.values():
		WorkerThreadPool.wait_for_task_completion(id)
	_tasks.clear()
	_built.clear()
	for key: Vector2i in _maps.keys():
		_free(key)
	_used.clear()
	_buckets.clear()
	_source = null


static func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori((p.x - _origin.x) / TILE), floori((p.z - _origin.y) / TILE))


## The map a mob whose home is `home` should query: its tile's, or `fallback` (the world's) while that's being built
## (or before prepare() ran).
static func map_for(home: Vector3, fallback: RID) -> RID:
	if _source == null:
		return fallback
	request(home)
	return _maps.get(_cell(home), fallback)


## Starts building the tile of `home` if it isn't there, takes it in once built, and marks it in use.
static func request(home: Vector3) -> void:
	if _source == null:
		return
	var key := _cell(home)
	_used[key] = Time.get_ticks_msec()
	if _maps.has(key):
		return
	if not _tasks.has(key):
		_tasks[key] = WorkerThreadPool.add_task(_build_task.bind(key), false, "nav tile")
	elif WorkerThreadPool.is_task_completed(_tasks[key]):
		_take(key)


## Builds the tile of `home` now, waiting for it (the tools; the game builds them in the background).
static func build_now(home: Vector3) -> void:
	if _source == null:
		return
	var key := _cell(home)
	request(home)
	if _tasks.has(key):
		_take(key)


## Takes in the tile `key`'s finished (or finishing) build as a map.
static func _take(key: Vector2i) -> void:
	WorkerThreadPool.wait_for_task_completion(_tasks[key])
	_tasks.erase(key)
	_lock.lock()
	var nm: NavigationMesh = _built[key]
	_built.erase(key)
	_lock.unlock()
	_maps[key] = _make_map(nm)


## Frees the tiles nothing has asked for in `idle_ms`.
static func evict(idle_ms: int) -> void:
	var now := Time.get_ticks_msec()
	for key: Vector2i in _maps.keys():
		if now - int(_used.get(key, 0)) > idle_ms:
			_free(key)


static func _free(key: Vector2i) -> void:
	var m: RID = _maps[key]
	for r in NavigationServer3D.map_get_regions(m):
		NavigationServer3D.free_rid(r)
	NavigationServer3D.free_rid(m)
	_maps.erase(key)


static func _build_task(key: Vector2i) -> void:
	var nm := build_mesh(key)
	_lock.lock()
	_built[key] = nm
	_lock.unlock()


static func _make_map(nm: NavigationMesh) -> RID:
	var map := NavigationServer3D.map_create()
	NavigationServer3D.map_set_cell_size(map, _source.cell_size)
	NavigationServer3D.map_set_cell_height(map, _source.cell_height)
	NavigationServer3D.map_set_active(map, true)
	var region := NavigationServer3D.region_create()
	NavigationServer3D.region_set_map(region, map)
	NavigationServer3D.region_set_navigation_mesh(region, nm)
	return map


## The tile's navmesh: every polygon whose centroid lies within the tile grown by MARGIN. (Runs on worker threads:
## it only reads the source mesh and the buckets.)
static func build_mesh(key: Vector2i) -> NavigationMesh:
	var lo := _origin + Vector2(key) * TILE - Vector2.ONE * MARGIN
	var hi := lo + Vector2.ONE * (TILE + 2.0 * MARGIN)
	var span := int(ceil(MARGIN / TILE))
	var verts := _source.get_vertices()
	var nm := NavigationMesh.new()
	nm.cell_size = _source.cell_size
	nm.cell_height = _source.cell_height
	nm.agent_radius = _source.agent_radius
	var remap := {}
	var out := PackedVector3Array()
	var polys: Array[PackedInt32Array] = []
	for dz in range(-span, span + 1):
		for dx in range(-span, span + 1):
			for i: int in _buckets.get(key + Vector2i(dx, dz), PackedInt32Array()):
				var poly := _source.get_polygon(i)
				var c := Vector3.ZERO
				for k in poly:
					c += verts[k]
				c /= maxf(poly.size(), 1)
				if c.x < lo.x or c.z < lo.y or c.x > hi.x or c.z > hi.y:
					continue
				var np := PackedInt32Array()
				for k in poly:
					if not remap.has(k):
						remap[k] = out.size()
						out.append(verts[k])
					np.append(remap[k])
				polys.append(np)
	nm.vertices = out
	for p in polys:
		nm.add_polygon(p)
	return nm


## Has prepare() run (the tiles are there to hand out)?
static func is_ready() -> bool:
	return _source != null


## Is the tile of `home` built?
static func has_tile(home: Vector3) -> bool:
	return _maps.has(_cell(home))


## How many tile maps exist (for the profiler / checks).
static func map_count() -> int:
	return _maps.size()
