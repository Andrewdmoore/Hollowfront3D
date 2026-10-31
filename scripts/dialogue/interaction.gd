class_name Interaction
extends Node
## Interaction state shared by NPCs, terminals and the dialogue UI (ported from the 2D project's interaction.gd).
## Access it with Interaction.instance(): the node is created under /root on first use, so it works in the game
## and in tool runs (godot -s) alike, without an autoload.
##  - F ("interact") uses the nearest node in group "interactable" whose interact_range covers the player.
##  - The open conversation closes by itself when the player walks beyond its conversation_range.
## Interactables provide: npc_id, interact_range, conversation_range, interact(); optionally interact_distance(player)
## (how far it counts as -- Pip's pool: from its rim, not its middle) and low_priority (only when no other interactable
## is in reach: F by Pip talks to Pip, not his pool) and can_interact() (false: skipped -- a Gatherable nobody needs).

signal npc_interacted(npc: Node)
signal terminal_interacted(terminal: Node)
signal dialogue_opened(npc_id: String)
signal dialogue_closed(npc_id: String)
## Emitted when the player walks out of range: every open panel closes.
signal force_close

## Interactables more than this far above / below the player are on another floor (the Main Hall: the Concourse's
## seats under the Command Post) and out of reach, however close they are across the floor.
const FLOOR_GAP := 2.0

var dialogue_active := false
## The NPC / terminal currently being talked to or used.
var current: Node = null

static var _instance: Interaction


static func instance() -> Interaction:
	if _instance == null or not is_instance_valid(_instance):
		_instance = Interaction.new()
		_instance.name = "Interaction"
		(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(_instance)
	return _instance


func _unhandled_input(event: InputEvent) -> void:
	if dialogue_active or not event.is_action_pressed("interact"):
		return
	var target := nearest_in_range()
	if target:
		target.interact()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if current == null:
		return
	if not is_instance_valid(current):
		current = null
		dialogue_active = false
		return
	var player := get_player()
	if player and flat_distance(player, current) > float(current.conversation_range):
		close(true)


func get_player() -> Node3D:
	return _tree().get_first_node_in_group(&"player") as Node3D


func nearest_in_range() -> Node:
	var player := get_player()
	if player == null:
		return null
	var best: Node = null
	var best_d := INF
	var fallback: Node = null                  # (low_priority ones -- Pip's pool -- only when nothing else is in reach)
	var fallback_d := INF
	for n in _tree().get_nodes_in_group(&"interactable"):
		if n is Node3D and absf((n as Node3D).global_position.y - player.global_position.y) > FLOOR_GAP:
			continue
		var d := float(n.interact_distance(player)) if n.has_method("interact_distance") else flat_distance(player, n)
		if d > float(n.interact_range) or (n.has_method("can_interact") and not n.can_interact()):
			continue                          # (a Gatherable no quest needs right now)
		if n.get("low_priority") == true:
			if d < fallback_d:
				fallback = n
				fallback_d = d
		elif d < best_d:
			best = n
			best_d = d
	return best if best else fallback


func open(node: Node) -> void:
	current = node
	dialogue_active = true
	dialogue_opened.emit(String(node.npc_id))


## walked_away = true when the player left conversation range (panels hide via force_close).
func close(walked_away := false) -> void:
	if current == null:
		return
	var id := String(current.npc_id) if is_instance_valid(current) else ""
	current = null
	dialogue_active = false
	if walked_away:
		force_close.emit()
	dialogue_closed.emit(id)


func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


static func flat_distance(a: Node, b: Node) -> float:
	var pa: Vector3 = (a as Node3D).global_position
	var pb: Vector3 = (b as Node3D).global_position
	return Vector2(pa.x - pb.x, pa.z - pb.z).length()
