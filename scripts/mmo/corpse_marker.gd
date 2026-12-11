class_name CorpseMarker
extends RefCounted
## Where your body lies while you're a ghost (GhostRun): a pillar of light (GhostScreen.Marker) in group "corpse_marker".


static func place(tree: SceneTree, at: Vector3) -> void:
	clear(tree)
	if at == Vector3.INF or tree.current_scene == null:
		return
	var m := GhostScreen.Marker.new()
	m.name = "CorpseMarker"
	m.add_to_group(&"corpse_marker")
	tree.current_scene.add_child(m)
	m.global_position = at


static func clear(tree: SceneTree) -> void:
	for m in tree.get_nodes_in_group(&"corpse_marker"):
		m.queue_free()


static func current(tree: SceneTree) -> Node3D:
	for m in tree.get_nodes_in_group(&"corpse_marker"):
		if not m.is_queued_for_deletion():
			return m as Node3D
	return null
