extends SceneTree
## The spots the Sci-Fi Worlds dressing pass must keep clear that the .blend files don't hold: the roster's NPCs and
## guards, the quest pickups, camps, lairs, rest spots, triggers, spawns, caches and gathering nodes, as the built
## test scene places them -> tools/blender/scifi_worlds_keepclear.json ([name, Blender x, y, z] each), which
## tools/blender/scifi_worlds_dress.py reads.
##   godot --headless --path . -s res://tools/scifi_worlds_keepclear.gd     (after tools/build_outpost_test.gd)

const OUT := "res://tools/blender/scifi_worlds_keepclear.json"


func _initialize() -> void:
	var scene: Node = load("res://scenes/test/outpost_test.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	var out := []
	for n in scene.find_children("*", "Node3D", true, false):
		var nm := String(n.name)
		if nm.begins_with("SFW_"):
			continue
		if nm.begins_with("Gather_") or nm.begins_with("Camp") or nm.contains("Lair") or nm.contains("RestSpot") or nm.contains("Trigger") \
				or nm.begins_with("NPC_") or nm.begins_with("Guard_") or nm.contains("Spawn") or nm.contains("Cache") \
				or nm.contains("EchoLog") or nm.contains("Node_") or nm.contains("Board"):
			var p := (n as Node3D).global_position
			out.append([nm, snappedf(p.x, 0.01), snappedf(-p.z, 0.01), snappedf(p.y, 0.01)])     # (Godot -> Blender axes)
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "", false))
	f.close()
	print("[keepclear] %d spots -> %s" % [out.size(), OUT])
	quit()
