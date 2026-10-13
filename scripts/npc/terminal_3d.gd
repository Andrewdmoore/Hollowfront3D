class_name Terminal3D
extends Node3D
## An interactable terminal with no NPC (the Wanted Board). F opens its panel via Interaction.instance().terminal_interacted;
## the panel closes when the player walks away, like dialogue.

var npc_id := ""
var display_name := ""
var interact_range := 2.2
var conversation_range := 4.0

var _hint_label: Label3D


func setup(id: String) -> bool:
	npc_id = id
	name = id
	display_name = String(CharacterCatalog.get_value(id, "display_name", id))
	_hint_label = Label3D.new()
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
	add_to_group(&"interactable")
	return true


func _process(_delta: float) -> void:
	var player := Interaction.instance().get_player()
	if player:
		_hint_label.visible = Interaction.flat_distance(self, player) <= interact_range and not Interaction.instance().dialogue_active


func interact() -> void:
	Interaction.instance().open(self)
	Interaction.instance().terminal_interacted.emit(self)
