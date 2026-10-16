class_name NpcSpawner
extends Node3D
## Spawns every [NPC_*] section of data/npc_roster.cfg at the matching spawn empty in the outpost model:
## sections with a model become Npc3D, role "interactable" becomes Terminal3D. Position and facing come from
## the empty (its -Z is the facing direction).

@export var spawn_root: NodePath = ^"../Outpost"

var spawned := {}     # section id -> node


func _ready() -> void:
	var root := get_node_or_null(spawn_root)
	if root == null:
		push_error("NpcSpawner: no spawn root at %s" % spawn_root)
		return
	for section in CharacterCatalog.config().get_sections():
		if not section.begins_with("NPC_"):
			continue
		var marker := root.find_child(section, true, false) as Node3D
		if marker == null:
			push_warning("NpcSpawner: no spawn empty named %s" % section)
			continue
		var node: Node3D
		if String(CharacterCatalog.get_value(section, "role", "")) == "interactable":
			node = Terminal3D.new()
		elif CharacterCatalog.model_for(section) != "" or CharacterCatalog.get_value(section, "appearance") is Dictionary:
			node = Npc3D.new()
		else:
			continue
		if not node.setup(section):
			node.free()
			continue
		add_child(node)
		var xf := marker.global_transform.orthonormalized()
		# keep only the yaw: NPCs stand upright
		var fwd := -xf.basis.z
		node.global_transform = Transform3D(Basis(Vector3.UP, atan2(-fwd.x, -fwd.z)), xf.origin)
		spawned[section] = node
	print("[npcs] spawned %d: %s" % [spawned.size(), ", ".join(PackedStringArray(spawned.keys()))])
