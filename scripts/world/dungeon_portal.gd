class_name DungeonPortal
extends Node3D
## The way into and out of The Underdeep (scripts/world/underdeep.gd): F at Hale's seal at the back of The Breach
## (mode "enter": tools/build_outpost_test.gd puts one at POI_UnderdeepEntrance) loads a fresh instance of the dungeon
## behind a loading screen and puts the player at its DungeonEntrance; F at its DungeonExit (mode "exit": the dungeon
## adds it) brings them back here and closes the instance.

@export_enum("enter", "exit") var mode := "enter"

var npc_id := "dungeon_portal"
var display_name := "The Underdeep"
var interact_range := 2.6
var conversation_range := 4.0
var _hint: Label3D


func _ready() -> void:
	npc_id = "underdeep_" + mode
	_hint = Label3D.new()
	_hint.name = "Hint"
	_hint.text = "[F] Squeeze through into the Underdeep" if mode == "enter" else "[F] Climb back out to The Breach"
	_hint.no_depth_test = true
	_hint.render_priority = 10
	_hint.position.y = 1.4
	_hint.font_size = 26
	_hint.outline_size = 10
	_hint.pixel_size = 0.004
	_hint.modulate = Color(0.55, 0.95, 0.85)
	_hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hint.visible = false
	add_child(_hint)
	add_to_group(&"interactable")
	add_to_group(&"dungeon_portal")


func _process(_delta: float) -> void:
	var player := Interaction.instance().get_player()
	if player == null:
		return
	var level := absf(player.global_position.y - global_position.y) <= 2.5
	interact_range = 2.6 if level else 0.0
	_hint.visible = level and Interaction.flat_distance(self, player) <= interact_range and not Interaction.instance().dialogue_active


func interact() -> void:
	var player := Interaction.instance().get_player()
	if player == null:
		return
	if mode == "enter":
		Underdeep.enter_instance(get_tree(), player, global_transform)      # a loading screen, a fresh instance
	else:
		var u := get_tree().get_first_node_in_group(&"underdeep") as Underdeep
		if u:
			u.leave(player)
