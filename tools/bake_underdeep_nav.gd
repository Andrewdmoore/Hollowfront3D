extends SceneTree
## Bakes The Underdeep's navmesh (headless): godot --headless --path . -s res://tools/bake_underdeep_nav.gd
## The dungeon's own mesh for its mobs (scenes/dungeons/underdeep_nav.res): baked from its static collision (the rock
## shell, the props, the Nest's pillars) in the dungeon's local space with the zone navmesh's agent (tools/
## bake_navmesh.gd: 0.75 m radius, 1.75 m tall). Underdeep puts it on a navigation map of its own, so a mob's path and
## closest-point look-ups scan the dungeon's polygons only, never the whole zone's. Re-run after editing underdeep.blend.

const OUT := "res://scenes/dungeons/underdeep_nav.res"


func _initialize() -> void:
	_run()


func _run() -> void:
	var ud := (load("res://scenes/dungeons/underdeep.tscn") as PackedScene).instantiate() as Node3D
	ud.set_script(null)                     # the level alone: no lights logic, no portal, no spawns
	root.add_child(ud)
	await process_frame
	var nm := Underdeep.make_navmesh()
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, src, ud)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	var err := ResourceSaver.save(nm, OUT)
	print("[bake_underdeep_nav] %d polygons, %d vertices -> %s (%s)" % [nm.get_polygon_count(), nm.get_vertices().size(), OUT, error_string(err)])
	quit(0 if err == OK and nm.get_polygon_count() > 0 else 1)
