class_name MmoWorld
extends RefCounted
## Puts the MMO systems' terminals into the world (Mmo calls populate() once a second; it does the work once per scene
## and once per city visit):
##   Ashen Reaches  the med-stations (GhostRun.GRAVEYARDS, dropped onto the ground), Ashfall's strongbox beside Trader
##                  Sol on the Trade Deck and the speeder rental by the gate.
##   Outpost-42     the vault at the Grand Concourse's reserved bank spot (Reserved_Bank), the hoverbike dealer at the
##                  Arrival Docks (by Spawn_Arrival) and a med-station at the Med Bay (Spawn_Graveyard).
## The Underdeep's med-station appears at its entrance the first time a spirit is released in there
## (MedStation.ensure_near).

const META := &"mmo_world"


static func populate(tree: SceneTree) -> void:
	var scene := tree.current_scene
	if scene == null or not scene.is_inside_tree():
		return
	if not scene.has_meta(META) and scene.get_node_or_null("Npcs") and tree.get_first_node_in_group(&"player"):
		scene.set_meta(META, true)
		_reaches(tree, scene)
	var city := Outpost42City.current(tree)
	if city and city.inside and city.get_node_or_null("MmoKiosks") == null and city.has_marker("Spawn_Arrival"):
		_city(tree, city)


static func _ground(tree: SceneTree, x: float, z: float, fallback_y := 0.0) -> Vector3:
	var space := (tree.current_scene as Node3D).get_world_3d().direct_space_state if tree.current_scene is Node3D else null
	if space:
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, fallback_y + 60.0, z), Vector3(x, fallback_y - 60.0, z), 1)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			return hit.position
	return Vector3(x, fallback_y, z)


static func _place(parent: Node, k: MmoKiosk, at: Vector3, face: Vector3) -> MmoKiosk:
	parent.add_child(k)
	k.global_position = at
	var f := face - at
	f.y = 0.0
	if f.length() > 0.01:
		k.look_at(at + f, Vector3.UP, true)
	return k


static func _reaches(tree: SceneTree, scene: Node) -> void:
	var root := Node3D.new()
	root.name = "MmoKiosks"
	scene.add_child(root)
	for g: Array in GhostRun.GRAVEYARDS:
		var at := _ground(tree, float(g[1]), float(g[2]))
		_place(root, MedStation.new().setup_med(String(g[0])), at, at + Vector3(0, 0, 1))
	var sol := scene.get_node_or_null("Npcs/NPC_Vendor") as Node3D
	if sol:
		var side := sol.global_basis.x.normalized()
		var at := sol.global_position + side * 2.2
		_place(root, MmoKiosk.new().setup("bank_small"), at, at + sol.global_basis.z)
	var gate := scene.find_child("PlayerSpawn_Gate", true, false) as Node3D
	if gate:
		var f := -gate.global_basis.z
		var side := gate.global_basis.x
		var at := _ground(tree, gate.global_position.x + side.x * 3.5 + f.x * 2.0, gate.global_position.z + side.z * 3.5 + f.z * 2.0, gate.global_position.y)
		_place(root, MmoKiosk.new().setup("speeder"), at, at - f)


static func _city(tree: SceneTree, city: Outpost42City) -> void:
	var root := Node3D.new()
	root.name = "MmoKiosks"
	city.add_child(root)
	if city.has_marker("Reserved_Bank"):
		var xf := city.marker_xform("Reserved_Bank")
		_place(root, MmoKiosk.new().setup("bank"), xf.origin, xf.origin - xf.basis.z)
	var arr := city.marker_xform("Spawn_Arrival")
	var side := arr.basis.x.normalized()
	var at := arr.origin + side * 4.0 - arr.basis.z * 1.5
	_place(root, MmoKiosk.new().setup("hoverbike"), at, arr.origin)
	if city.has_marker("Spawn_Graveyard"):
		var g := city.marker_xform("Spawn_Graveyard")
		var gf := -g.basis.z
		gf.y = 0.0
		var ms := MedStation.new().setup_med("Med Bay Med-Station", true)
		_place(root, ms, g.origin + gf.normalized() * 2.5, g.origin)
