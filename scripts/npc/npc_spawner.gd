class_name NpcSpawner
extends Node3D
## Spawns every [NPC_*] section of data/npc_roster.cfg at the matching spawn empty in the outpost model (or in the
## zone: Kassius at his rig, the field hubs' people): sections with a model become Npc3D, role "interactable" becomes
## Terminal3D. Position and facing come from the empty (its -Z is the facing direction), or, for a section without an
## empty, from its roster position [x, y, z] and yaw (degrees).
## schedule (roster, optional): "day" (dawn and day) or "night" (dusk and night) -- the NPC is only there then: out of
## its hours it leaves the scene tree (no model, no talking), driven by the DayNightCycle. One character can have a day
## and a night section (NPC_Kassius_Day at his rig, NPC_Kassius_Night on the Last Light's stage).
## [Guard_*] sections are Ashfall Security (Guard3D): `post` names the GuardPost_* empty it stands at, `patrol` the
## GuardPatrol_<wall> route whose _01, _02 ... empties it walks (it starts at the first); every guard knows the gates
## (the GuardPost_*_Gate empties: the station's, and the field hubs' in the zone) it defends.

@export var spawn_root: NodePath = ^"../Outpost"
## Further roots searched for spawn empties not in the outpost.
@export var extra_roots: Array[NodePath] = [^"../Zone"]
@export var day_night_path: NodePath = ^"../Sun"

var spawned := {}     # section id -> node
var _schedule := {}   # section id -> "day" / "night"


func _ready() -> void:
	var root := get_node_or_null(spawn_root)
	if root == null:
		push_error("NpcSpawner: no spawn root at %s" % spawn_root)
		return
	var roots: Array[Node] = [root]
	for p in extra_roots:
		var r := get_node_or_null(p)
		if r:
			roots.append(r)
	var gates: Array[Vector3] = []
	for r in roots:
		for g in r.find_children("GuardPost_*_Gate", "", true, false):
			gates.append((g as Node3D).global_position)
	for section in CharacterCatalog.config().get_sections():
		var guard := section.begins_with("Guard_")
		if not section.begins_with("NPC_") and not guard:
			continue
		var marker_name := section
		var path: Array[Vector3] = []
		if guard:
			var route := String(CharacterCatalog.get_value(section, "patrol", ""))
			if route != "":
				var pts := root.find_children(route + "_*", "", true, false)
				pts.sort_custom(func(a: Node, b: Node) -> bool: return String(a.name) < String(b.name))
				for pt in pts:
					path.append((pt as Node3D).global_position)
				marker_name = String(pts[0].name) if not pts.is_empty() else route
			else:
				marker_name = String(CharacterCatalog.get_value(section, "post", ""))
		var marker: Node3D = null
		for r in roots:
			marker = r.find_child(marker_name, true, false) as Node3D
			if marker:
				break
		var at: Variant = CharacterCatalog.get_value(section, "position", null)
		if marker == null and not at is Array:
			push_warning("NpcSpawner: no spawn empty named %s" % marker_name)
			continue
		var node: Node3D
		if guard:
			node = Guard3D.new()
			(node as Guard3D).configure(Guard3D.Mode.PATROL if not path.is_empty() else Guard3D.Mode.POST, path, gates)
		elif String(CharacterCatalog.get_value(section, "role", "")) == "interactable":
			node = Terminal3D.new()
		elif CharacterCatalog.model_for(section) != "" or CharacterCatalog.appearance_for(section) is Dictionary:
			node = Npc3D.new()
		else:
			continue
		if not node.setup(section):
			node.free()
			continue
		add_child(node)
		if marker:
			var xf := marker.global_transform.orthonormalized()
			# keep only the yaw: NPCs stand upright
			var fwd := -xf.basis.z
			node.global_transform = Transform3D(Basis(Vector3.UP, atan2(-fwd.x, -fwd.z)), xf.origin)
		else:
			# no empty (NPCs added without re-exporting the hand-made station): roster position + yaw (degrees, the
			# way it faces: 0 = north / -Z, 90 = west)
			var pa: Array = at
			node.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(float(CharacterCatalog.get_value(section, "yaw", 0.0)))),
					Vector3(pa[0], pa[1], pa[2]))
		spawned[section] = node
		var sched := String(CharacterCatalog.get_value(section, "schedule", ""))
		if sched in ["day", "night"]:
			_schedule[section] = sched
	print("[npcs] spawned %d: %s" % [spawned.size(), ", ".join(PackedStringArray(spawned.keys()))])
	var dn := get_node_or_null(day_night_path) as DayNightCycle
	if dn:
		dn.time_of_day.connect(func(_h: float, _phase: StringName) -> void: _apply_schedule(dn.is_night()))
		_apply_schedule(dn.is_night())
	else:
		_apply_schedule(false)


## Is `id` there now (spawned, and within its hours)?
func is_present(id: String) -> bool:
	var n: Node = spawned.get(id)
	return n != null and n.is_inside_tree()


## Puts each scheduled NPC in the tree during its hours and takes it out otherwise (kept, not freed).
func _apply_schedule(night: bool) -> void:
	for id in _schedule:
		var n: Node3D = spawned[id]
		var want: bool = (_schedule[id] == "night") == night
		if want and n.get_parent() == null:
			var xf := n.transform
			add_child(n)
			n.transform = xf
		elif not want and n.get_parent() == self:
			remove_child(n)


func _exit_tree() -> void:
	for id in _schedule:
		var n: Node = spawned[id]
		if is_instance_valid(n) and n.get_parent() == null:
			n.queue_free()
