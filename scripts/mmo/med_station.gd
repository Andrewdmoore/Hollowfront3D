class_name MedStation
extends MmoKiosk
## A graveyard (WoW's spirit healer, as a med-station kiosk): where a released spirit appears and where the medic's
## resurrection is asked for (MmoKiosk "med"). Group "med_stations"; GhostRun picks the nearest.

## Inside an instance or the city (placed at the respawn_override's spot, not one of the Reaches' own).
var indoor := false


func _init() -> void:
	add_to_group(&"med_stations")


func setup_med(title: String, is_indoor := false) -> MedStation:
	indoor = is_indoor
	ghost_ok = true
	setup("med", title)
	return self


## One at `xf` (a respawn_override's spot) unless there's one within 10 m already.
static func ensure_near(tree: SceneTree, xf: Transform3D) -> void:
	for m in tree.get_nodes_in_group(&"med_stations"):
		if (m as Node3D).global_position.distance_to(xf.origin) < 10.0:
			return
	var ms := MedStation.new()
	ms.solid = false
	ms.setup_med("Med-Station", true)
	tree.current_scene.add_child(ms)
	var f := -xf.basis.z
	f.y = 0.0
	f = f.normalized() if f.length() > 0.01 else Vector3.FORWARD
	ms.global_position = xf.origin + f * 2.5 + Vector3.UP * 0.02
	ms.look_at(xf.origin + Vector3.UP * 0.02, Vector3.UP, true)
