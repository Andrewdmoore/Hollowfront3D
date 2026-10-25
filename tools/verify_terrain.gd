extends SceneTree
## Terrain integrity check (headless): godot --headless --path . -s res://tools/verify_terrain.gd
## Sweeps the whole zone (the local terrain and the Ashen Reaches ring, +/-HALF_X by +/-HALF m) on a STEP m grid of rays straight
## down against the world (collision layer 1) and reports:
##   - holes: no ground under a point (a ray from high above finds nothing down to FLOOR_Y), confirmed by dropping a
##     player-sized sphere there (so a crack too thin for a body doesn't count) -- the player falls out of the world
##   - open edges: the terrain steps up more than CRAWL_GAP between two neighbouring points with no wall between them
##     at body height and no floor under the higher one -- walking off the low side takes you in under the high side's
##     edge into nothing (a seam between terrain pieces that don't meet: you fall through the map)
##   - crawl spaces: a terrain surface (a Terrain_* mesh: the sand, the drifts) with a walkable floor CRAWL_GAP m or
##     more under it, open space there (a body-sized capsule fits: not the inside of a solid pad) and a way in -- the
##     same floor uncovered right beside it, room for a body there and nothing between it and the covered point at
##     body height (a sheet of sand whose edge stands off the ground: a tent). A rock buried under the sand (the sheet
##     meets the rock: sealed), the inside of a building's plinth don't count. The Underdeep cave, the secret canyon cave and
##     the buildings (the Atmosphere's interior areas) are meant to be under things and are left out.
## Each finding is grouped with the others within CLUSTER m and printed with its position. Sandboxed (tools/test_env.gd).

const TestEnv := preload("res://tools/test_env.gd")

const HALF := 285.0                 # north-south (z)
const HALF_X := 405.0               # east-west (x): the zone runs +-420 m there
const STEP := 2.0
const TOP := 150.0
const FLOOR_Y := -80.0
## the least room (m) under a terrain surface that counts as a space to get under
const CRAWL_GAP := 1.2
const CLUSTER := 6.0
## the sphere dropped to confirm a hole (m): about a player's capsule radius
const BODY_RADIUS := 0.3

var _ok := true


func _initialize() -> void:
	if not TestEnv.start(self, "verify_terrain", ""):
		return
	_run.call_deferred()


func _check(cond: bool, what: String) -> void:
	print("[terrain] %s %s" % ["ok  " if cond else "FAIL", what])
	_ok = _ok and cond


func _run() -> void:
	var scene: Node3D = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	for i in 20:
		await physics_frame
	var player := scene.get_node("TestPlayer3D") as CollisionObject3D
	var space := scene.get_world_3d().direct_space_state
	# what's meant to be under the ground: the interior areas (the cave's shells, the canyon cave, the buildings)
	var excused: Array[AABB] = []
	var atmo := scene.get_node_or_null("Atmosphere")
	if atmo:
		for area in atmo.get_children():
			if area is Area3D and String(area.name).begins_with("Interior_"):
				for cs in area.get_children():
					if cs is CollisionShape3D and (cs as CollisionShape3D).shape is BoxShape3D:
						var size: Vector3 = ((cs as CollisionShape3D).shape as BoxShape3D).size
						var t := (cs as CollisionShape3D).global_transform
						excused.append((t * AABB(-size * 0.5, size)).grow(1.5))
	var holes: Array[Vector3] = []
	var crawl: Array[Vector3] = []
	var crawl_what := {}         # a point -> "upper mesh / lower mesh" (the first of each group is printed)
	var sphere := SphereShape3D.new()
	sphere.radius = BODY_RADIUS
	var nx := int(HALF_X * 2.0 / STEP) + 1
	var nz := int(HALF * 2.0 / STEP) + 1
	var checked := 0
	var first_y := PackedFloat32Array()      # per grid point: the first surface's height (NAN: none)
	first_y.resize(nx * nz)
	var terrain_at: Array[bool] = []         # per grid point: the first surface is terrain
	terrain_at.resize(nx * nz)
	var cave_at: Array[bool] = []            # per grid point: the first surface is the cave (its mouth: meant to be under)
	cave_at.resize(nx * nz)
	var candidates := []                     # [ix, iz, floor point, what]
	var capsule := CapsuleShape3D.new()
	capsule.radius = BODY_RADIUS
	for iz in nz:
		for ix in nx:
			var x := -HALF_X + ix * STEP
			var z := -HALF + iz * STEP
			checked += 1
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, TOP, z), Vector3(x, FLOOR_Y, z), 1)
			q.exclude = [player.get_rid()]
			var hit := space.intersect_ray(q)
			first_y[iz * nx + ix] = NAN if hit.is_empty() else (hit.position as Vector3).y
			terrain_at[iz * nx + ix] = not hit.is_empty() and _is_terrain(hit.collider)
			cave_at[iz * nx + ix] = not hit.is_empty() and _mesh_name(hit.collider).begins_with("Terrain_Cave")
			if hit.is_empty():
				# confirm with a body-sized sphere: a crack a ray slips through isn't a hole a player falls through
				var sq := PhysicsShapeQueryParameters3D.new()
				sq.shape = sphere
				sq.transform = Transform3D(Basis(), Vector3(x, TOP, z))
				sq.motion = Vector3(0, FLOOR_Y - TOP, 0)
				sq.collision_mask = 1
				sq.exclude = [player.get_rid()]
				var frac := space.cast_motion(sq)
				if frac.is_empty() or frac[1] >= 1.0:
					holes.append(Vector3(x, 0, z))
				continue
			var top: Vector3 = hit.position
			if not _is_terrain(hit.collider):
				continue
			# under the terrain surface: the next surface down (left out: the surface just hit)
			var q2 := PhysicsRayQueryParameters3D.create(top + Vector3.DOWN * 0.05, Vector3(x, FLOOR_Y, z), 1)
			q2.exclude = [player.get_rid(), hit.rid]
			q2.hit_back_faces = false
			var below := space.intersect_ray(q2)
			if below.is_empty() or (below.normal as Vector3).y < 0.7 or String(_mesh_name(below.collider)).begins_with("Terrain_Cave"):
				continue                     # (the cave mouth's overhang is the cave)
			var low: Vector3 = below.position
			if top.y - low.y < CRAWL_GAP or excused.any(func(b: AABB) -> bool: return b.has_point(low + Vector3.UP * 0.5)):
				continue
			# room for a body there (not the inside of a solid pad or rock)
			capsule.height = minf(top.y - low.y - 0.1, 1.2)
			var cq := PhysicsShapeQueryParameters3D.new()
			cq.shape = capsule
			cq.transform = Transform3D(Basis(), low + Vector3.UP * (capsule.height * 0.5 + 0.05))
			cq.collision_mask = 1
			cq.exclude = [player.get_rid()]
			if not space.intersect_shape(cq, 1).is_empty():
				continue
			candidates.append([ix, iz, low, "%s over %s (gap %.1f m)" % [_mesh_name(hit.collider), _mesh_name(below.collider), top.y - low.y]])
	# a way in: a neighbouring point whose first surface is that same floor, uncovered, and a body moving from there
	# in under the cover at chest height meets nothing (a dune sheet over a buried rock's top meets the rock: sealed)
	for c: Array in candidates:
		var low: Vector3 = c[2]
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var jx := int(c[0]) + d.x
			var jz := int(c[1]) + d.y
			if jx < 0 or jz < 0 or jx >= nx or jz >= nz:
				continue
			var y := first_y[jz * nx + jx]
			if is_nan(y) or absf(y - low.y) >= 0.6:
				continue
			# (rays, not a shape cast: Jolt's cast ignores a face the shape starts against, and the start beside a steep
			# drift or a pad's slope touches it -- so the start must be clear, and rays at body height must pass)
			var start := Vector3(-HALF_X + jx * STEP, low.y + BODY_RADIUS + 0.35, -HALF + jz * STEP)
			var sq := PhysicsShapeQueryParameters3D.new()
			sq.shape = sphere
			sq.transform = Transform3D(Basis(), start)
			sq.collision_mask = 1
			sq.exclude = [player.get_rid()]
			if not space.intersect_shape(sq, 1).is_empty():
				continue
			var blocked := false
			for h: float in [0.4, 0.8]:
				var rq := PhysicsRayQueryParameters3D.create(Vector3(start.x, low.y + h, start.z), low + Vector3.UP * h, 1)
				rq.exclude = [player.get_rid()]
				rq.hit_back_faces = true
				blocked = blocked or not space.intersect_ray(rq).is_empty()
			if not blocked:
				crawl.append(low)
				crawl_what[low] = "%s, open towards (%+d, %+d)" % [c[3], d.x, d.y]
				break
	# open edges: a step up to a neighbour with nothing between at body height and nothing under the high side
	var edges: Array[Vector3] = []
	var edge_what := {}
	for iz in nz:
		for ix in nx:
			var ya := first_y[iz * nx + ix]
			if is_nan(ya) or cave_at[iz * nx + ix]:
				continue
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var jx := ix + d.x
				var jz := iz + d.y
				if jx < 0 or jz < 0 or jx >= nx or jz >= nz:
					continue
				var yb := first_y[jz * nx + jx]
				if is_nan(yb) or yb < ya + CRAWL_GAP or not terrain_at[jz * nx + jx]:
					continue                         # (a prop's top over the ground isn't a terrain seam)
				var a := Vector3(-HALF_X + ix * STEP, ya, -HALF + iz * STEP)
				var b := Vector3(-HALF_X + jx * STEP, ya, -HALF + jz * STEP)
				if excused.any(func(e: AABB) -> bool: return e.has_point(a + Vector3.UP * 0.5) or e.has_point(b + Vector3.UP * 0.5)):
					continue
				var wq := PhysicsRayQueryParameters3D.create(a + Vector3.UP * 0.9, b + Vector3.UP * 0.9, 1)
				wq.exclude = [player.get_rid()]
				wq.hit_back_faces = true
				if not space.intersect_ray(wq).is_empty():
					continue                     # a wall (the cliff face): fine
				var fq := PhysicsRayQueryParameters3D.create(b + Vector3.UP * 0.5, b + Vector3.DOWN * 3.0, 1)
				fq.exclude = [player.get_rid()]
				fq.hit_back_faces = false
				if space.intersect_ray(fq).is_empty():
					edges.append(a)
					var hq := PhysicsRayQueryParameters3D.create(Vector3(b.x, TOP, b.z), Vector3(b.x, FLOOR_Y, b.z), 1)
					hq.exclude = [player.get_rid()]
					var hh := space.intersect_ray(hq)
					edge_what[a] = "%s at y %.1f on the high side (%+d, %+d)" % [_mesh_name(hh.get("collider")), yb, d.x, d.y]
	var hole_groups := _cluster(holes)
	var edge_groups := _cluster(edges)
	var crawl_groups := _cluster(crawl)
	print("[terrain] %d points (%.0f m grid, +/-%.0f x +/-%.0f m), %d excused interior areas" % [checked, STEP, HALF_X, HALF, excused.size()])
	for g: Array in hole_groups:
		print("[terrain]   hole: %d point(s) round (%.1f, %.1f)" % [g[1], (g[0] as Vector3).x, (g[0] as Vector3).z])
	for g: Array in edge_groups:
		print("[terrain]   open edge into nothing: %d point(s) round (%.1f, %.1f, floor y %.1f): %s" % [g[1], (g[0] as Vector3).x, (g[0] as Vector3).z, (g[0] as Vector3).y,
			edge_what.get(g[0], "")])
	for g: Array in crawl_groups:
		print("[terrain]   crawl space: %d point(s) round (%.1f, %.1f, floor y %.1f): %s" % [g[1], (g[0] as Vector3).x, (g[0] as Vector3).z,
			(g[0] as Vector3).y, crawl_what.get(g[0], "")])
	_check(hole_groups.is_empty(), "no holes: ground under every point of the zone (%d)" % holes.size())
	_check(edge_groups.is_empty(), "no open edges: no step up between two points that leaves a gap to walk in under (%d)" % edges.size())
	_check(crawl_groups.is_empty(), "no crawl spaces: nowhere to get under the terrain outside the caves and buildings (%d)" % crawl.size())
	print("[terrain] all ok: %s" % _ok)
	quit(0 if _ok else 1)


## Terrain: a collider on a Terrain_* mesh (the sand, the drifts, the canyon walls), not a building or a prop.
func _is_terrain(c: Object) -> bool:
	var node := c as Node
	while node:
		if String(node.name).begins_with("Terrain_"):
			return not String(node.name).begins_with("Terrain_Cave")
		node = node.get_parent()
	return false


## The mesh a collider belongs to (its parent's name).
func _mesh_name(c: Object) -> String:
	var node := c as Node
	return String(node.get_parent().name) if node and node.get_parent() else "?"


## Points grouped (within CLUSTER of the group's first point): [[centre, count], ...]
func _cluster(pts: Array[Vector3]) -> Array:
	var groups := []
	for p in pts:
		var put := false
		for g: Array in groups:
			if Vector2(p.x, p.z).distance_to(Vector2((g[0] as Vector3).x, (g[0] as Vector3).z)) < CLUSTER * maxf(1.0, sqrt(float(g[1]))):
				g[1] = int(g[1]) + 1
				put = true
				break
		if not put:
			groups.append([p, 1])
	return groups
