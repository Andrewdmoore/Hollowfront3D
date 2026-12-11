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

## What F uses now (nearest_in_range, kept up every frame): the HUD prompt names it ("[F] Talk to Kaia Brandt"), and
## only its own floating hint shows -- the others in reach hide theirs (a cluster of seats, a door and a vendor: one
## clear prompt). An interactable can name its action with interact_prompt() -> String; otherwise its hint's text,
## or "Talk to <name>" for a person.
var focus: Node = null
var _prompt_layer: CanvasLayer
var _prompt_panel: PanelContainer
var _prompt_label: Label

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


func _ready() -> void:
	process_priority = 1000             # (after every interactable's own _process: their hints are set by then)


func _process(_delta: float) -> void:
	_update_focus()
	if current == null:
		return
	if not is_instance_valid(current):
		current = null
		dialogue_active = false
		return
	var player := get_player()
	if player and flat_distance(player, current) > float(current.conversation_range):
		close(true)


func _update_focus() -> void:
	var player := get_player()
	focus = nearest_in_range() if player and not dialogue_active and not ChatBox.typing else null
	for n in _tree().get_nodes_in_group(&"interactable"):
		if n == focus:
			continue
		for prop: StringName in [&"_hint", &"_hint_label"]:
			var h: Variant = n.get(prop)
			if h is Label3D and (h as Label3D).visible:
				(h as Label3D).visible = false
	var text := prompt_text(focus) if focus else ""
	if text == "" and _prompt_layer == null:
		return
	if _prompt_layer == null:
		_build_prompt()
	_prompt_panel.visible = text != ""
	if text != "" and _prompt_label.text != text:
		_prompt_label.text = text
		_prompt_panel.reset_size()


## "[F] <what>" for an interactable (empty: it says nothing).
static func prompt_text(n: Node) -> String:
	if n == null or not is_instance_valid(n):
		return ""
	var t := ""
	if n.has_method("interact_prompt"):
		t = String(n.interact_prompt())
	else:
		for prop: StringName in [&"_hint", &"_hint_label"]:
			var h: Variant = n.get(prop)
			if h is Label3D:
				t = (h as Label3D).text
				break
		var who := String(n.get("display_name")) if n.get("display_name") != null else ""
		if n is Npc3D and who != "":
			t = ("Talk to %s  (shop)" if String(n.get("role")) == "vendor" else "Talk to %s") % who
	t = t.strip_edges().trim_prefix("[F]").strip_edges()
	return "[F]  " + t if t != "" else ""


func _build_prompt() -> void:
	_prompt_layer = CanvasLayer.new()
	_prompt_layer.name = "InteractPrompt"
	_prompt_layer.layer = 5
	add_child(_prompt_layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_layer.add_child(root)
	_prompt_panel = PanelContainer.new()
	_prompt_panel.name = "Prompt"
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.06, 0.09, 0.82)
	sb.border_color = UIKit.CYAN
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 18.0
	sb.content_margin_right = 18.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	_prompt_panel.add_theme_stylebox_override(&"panel", sb)
	_prompt_label = Label.new()
	_prompt_label.add_theme_font_override(&"font", UIKit.font("bold"))
	_prompt_label.add_theme_font_size_override(&"font_size", 22)
	_prompt_label.add_theme_color_override(&"font_color", UIKit.TEXT)
	_prompt_label.add_theme_color_override(&"font_outline_color", Color(0, 0, 0, 0.9))
	_prompt_label.add_theme_constant_override(&"outline_size", 4)
	_prompt_panel.add_child(_prompt_label)
	root.add_child(_prompt_panel)
	_prompt_panel.anchor_left = 0.5
	_prompt_panel.anchor_right = 0.5
	_prompt_panel.anchor_top = 1.0
	_prompt_panel.anchor_bottom = 1.0
	_prompt_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_prompt_panel.offset_bottom = -250.0
	_prompt_panel.offset_top = -250.0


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
	var ghost: bool = player.get("ghost") == true
	for n in _tree().get_nodes_in_group(&"interactable"):
		if n is Node3D and absf((n as Node3D).global_position.y - player.global_position.y) > FLOOR_GAP:
			continue
		var d := float(n.interact_distance(player)) if n.has_method("interact_distance") else flat_distance(player, n)
		if ghost and n.get("ghost_ok") != true:
			continue                          # (a spirit talks to nobody but the medic: GhostRun)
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
