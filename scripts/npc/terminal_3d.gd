class_name Terminal3D
extends Node3D
## An interactable terminal with no NPC (the Wanted Board). F opens its panel via Interaction.instance().terminal_interacted;
## the panel closes when the player walks away, like dialogue. Right-click (a pick area on Targeting.PICK_LAYER) opens it too.

var npc_id := ""
var display_name := ""
## The quest hub it stands in (roster `hub`; data/leveling.json hubs): a Wanted Board posts only that region's bounties.
var hub := ""
var interact_range := 2.2
var conversation_range := 4.0

var _hint_label: Label3D


func setup(id: String) -> bool:
	npc_id = id
	name = id
	display_name = String(CharacterCatalog.get_value(id, "display_name", id))
	hub = String(CharacterCatalog.get_value(id, "hub", ""))
	_hint_label = Label3D.new()
	_hint_label.no_depth_test = true          # (over the world: never cut by the wall or rock next to it; shown up close only)
	_hint_label.render_priority = 10
	_hint_label.name = "Hint"
	_hint_label.text = "[F] %s" % display_name
	_hint_label.position.y = 1.45
	_hint_label.font_size = 32
	_hint_label.outline_size = 12
	_hint_label.pixel_size = 0.0045
	_hint_label.modulate = Color(1, 0.85, 0.2)
	_hint_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hint_label.visible = false
	add_child(_hint_label)
	var pick := Area3D.new()             # right-click target (Targeting.pick_any)
	pick.name = "Pick"
	pick.collision_layer = Targeting.PICK_LAYER
	pick.collision_mask = 0
	pick.monitoring = false
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.4, 1.8, 1.0)
	cs.shape = box
	cs.position.y = 0.9
	pick.add_child(cs)
	add_child(pick)
	add_to_group(&"interactable")
	return true


func _process(_delta: float) -> void:
	var player := Interaction.instance().get_player()
	if player:
		_hint_label.visible = Interaction.flat_distance(self, player) <= interact_range and not Interaction.instance().dialogue_active


func interact() -> void:
	Interaction.instance().open(self)
	Interaction.instance().terminal_interacted.emit(self)
