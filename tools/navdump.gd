extends SceneTree
## A saved navmesh's sample points for tools/blender/o42_shrink_anchors.py: every polygon's middle, its edges' middles
## and its corners (a narrow door's polygons have their corners at its jambs), as JSON [[x, y, z], ...] (Godot
## coordinates, deduplicated to 0.25 m): -- <nav.res> <out.json>
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var nm: NavigationMesh = ResourceLoader.load(args[0])
	var v := nm.get_vertices()
	var out := []
	var seen := {}
	var add := func(q: Vector3) -> void:
		var key := Vector3i((q / 0.25).round())
		if not seen.has(key):
			seen[key] = true
			out.append([snappedf(q.x, 0.01), snappedf(q.y, 0.01), snappedf(q.z, 0.01)])
	for i in nm.get_polygon_count():
		var c := Vector3.ZERO
		var p := nm.get_polygon(i)
		for k in p.size():
			c += v[p[k]]
			add.call(v[p[k]])
			add.call((v[p[k]] + v[p[(k + 1) % p.size()]]) / 2.0)
		add.call(c / p.size())
	var f := FileAccess.open(args[1], FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	print("dumped ", out.size())
	quit()
