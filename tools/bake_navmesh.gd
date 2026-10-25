extends SceneTree
## Bakes the navigation mesh drones path on (station, the local terrain and the whole Ashen Reaches zone) from the
## collision shapes of the Terrain, Outpost and Zone models, and saves it for the scene's NavigationRegion3D.
## Run after changing the outpost / terrain models: godot --headless --path . -s res://tools/bake_navmesh.gd

const OUT := "res://assets/navigation/outpost_navmesh.res"
## Godot-space box the mesh covers: everything inside the zone's boundary walls (+-420 m east-west, +-300 m north-south:
## tools/blender/zone_layout.py), from the canyon floors up to the sensor-array rise.
const BAKE_AABB := AABB(Vector3(-420, -40, -300), Vector3(840, 110, 600))


## Sandboxed like the verify tools (tools/test_env.gd): the scene it loads has the game's save logic in it, and a
## build step must never read or write the player's own saves.
const TestEnv := preload("res://tools/test_env.gd")


func _initialize() -> void:
	if not TestEnv.start(self, "bake_navmesh", ""):
		return
	var scene: Node3D = load("res://scenes/test/outpost_test.tscn").instantiate()
	# only the static world: NPCs, drones and UI don't belong in the mesh
	for n in ["Npcs", "Enemies", "Navigation"]:
		if scene.has_node(n):
			scene.get_node(n).free()
	root.add_child(scene)
	for i in 3:
		await physics_frame
	for n in ["Terrain", "Outpost", "Zone"]:
		scene.get_node(n).add_to_group(&"navmesh_source", true)
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	nm.geometry_source_group_name = &"navmesh_source"
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.agent_radius = 0.75
	nm.agent_height = 1.75
	nm.agent_max_climb = 0.5
	nm.agent_max_slope = 40.0
	nm.region_min_size = 4.0
	nm.filter_baking_aabb = BAKE_AABB
	var src := NavigationMeshSourceGeometryData3D.new()
	var t0 := Time.get_ticks_msec()
	NavigationServer3D.parse_source_geometry_data(nm, src, scene)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT.get_base_dir()))
	var err := ResourceSaver.save(nm, OUT)
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for v in nm.get_vertices():
		lo = lo.min(v)
		hi = hi.max(v)
	print("[navmesh] %d polygons, %d vertices, bounds %s..%s, baked in %d ms -> %s err=%d" % [nm.get_polygon_count(),
		nm.get_vertices().size(), lo.snappedf(0.1), hi.snappedf(0.1), Time.get_ticks_msec() - t0, OUT, err])
	quit()
