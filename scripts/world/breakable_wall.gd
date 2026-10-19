class_name BreakableWall
extends Node3D
## A cracked wall panel in the zone model (a mesh named *_Breakable, e.g. WorkersBlock_CrackedWall_Breakable in the
## Ashwright Workers' Block): F next to it kicks it in -- the panel and its collision go, a puff of dust, a message --
## and whatever it hid (a cache) is open. tools/build_outpost_test.gd puts one beside every *_Breakable mesh.

## The panel (MeshInstance3D, with the StaticBody3D outpost_import.gd gave it).
@export var wall_path: NodePath

var npc_id := "breakable_wall"
var interact_range := 2.4
var conversation_range := 3.0
var broken := false

var _hint: Label3D


func _ready() -> void:
	_hint = Label3D.new()
	_hint.no_depth_test = true          # (over the world: never cut by the wall or rock next to it; shown up close only)
	_hint.render_priority = 10
	_hint.name = "Hint"
	_hint.text = "[F] Kick the cracked wall"
	_hint.position.y = 1.6
	_hint.font_size = 30
	_hint.outline_size = 12
	_hint.pixel_size = 0.0045
	_hint.modulate = Color(1, 0.85, 0.2)
	_hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hint.visible = false
	add_child(_hint)
	add_to_group(&"interactable")


func _process(_delta: float) -> void:
	var player := Interaction.instance().get_player()
	_hint.visible = not broken and player != null and Interaction.flat_distance(self, player) <= interact_range \
		and not Interaction.instance().dialogue_active


func interact() -> void:
	if broken:
		return
	broken = true
	remove_from_group(&"interactable")
	_hint.visible = false
	var wall := get_node_or_null(wall_path) as Node3D
	if wall:
		wall.visible = false
		for body in wall.find_children("*", "StaticBody3D", true, false):
			body.queue_free()
	CombatFX.sparks(get_tree().current_scene, global_position + Vector3.UP * 1.2, 30, Color(0.7, 0.64, 0.55), 2.5, 0.9)
	QuestLog.instance().notify.emit("The cracked wall gives way.", "system")
