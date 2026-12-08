class_name ShuttleTerminal
extends Node3D
## The Ashfall shuttle's terminals (ShuttleFlight):
##   "ashfall"   at the landing pad by Milo (ensure_ashfall() puts it there at runtime): once Up the Well is handed in, F
##               offers the flight up to Outpost-42 -- and handing it in to Milo launches it straight away
##   "docks"     at the shuttle's pad on Outpost-42's Arrival Docks (ShuttlePad_Ashfall; O42Places puts it there): F
##               offers the flight home, always; the Ship Terminal Attendant offers it too
## Interactable (Interaction): F opens a ChoiceMenu with the flight.

const QUEST := "up_the_well"

@export_enum("ashfall", "docks") var mode := "ashfall"

var npc_id := "shuttle_terminal"
var display_name := "Ashfall Shuttle"
var interact_range := 2.8
var conversation_range := 6.0
var _hint: Label3D


## Puts the Ashfall pad's terminal in the game scene (once) and hands-in of Up the Well to the flight.
static func ensure_ashfall(tree: SceneTree) -> void:
	var scene := tree.current_scene
	if scene == null or scene.get_node_or_null("Outpost") == null or scene.get_node_or_null("ShuttleTerminal_Ashfall"):
		return
	var t := ShuttleTerminal.new()
	t.name = "ShuttleTerminal_Ashfall"
	t.mode = "ashfall"
	scene.add_child(t)
	t.global_position = IntroCinematic.ARRIVAL + Vector3(-1.6, -0.25, 1.4)
	# (the terminal's own method, not a lambda capturing it: freed with the scene, it's disconnected with it)
	QuestLog.instance().quest_state_changed.connect(t._on_quest_state_changed)
	RecallBeacon.listen(tree)


## Can the shuttle fly up yet (Up the Well handed in to Milo)?
static func can_fly_up() -> bool:
	return QuestLog.instance().get_state(QUEST) == QuestLog.STATE_TURNED_IN or QuestLog.instance().flags.get("flown_up_the_well", false)


func _ready() -> void:
	npc_id = "shuttle_terminal_" + mode
	add_to_group(&"interactable")
	add_to_group(&"shuttle_terminal")
	_hint = Label3D.new()
	_hint.name = "Hint"
	_hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hint.no_depth_test = true
	_hint.font_size = 26
	_hint.outline_size = 10
	_hint.pixel_size = 0.004
	_hint.position.y = 1.7
	_hint.modulate = Color(1.0, 0.82, 0.45)
	_hint.visible = false
	add_child(_hint)


func _process(_d: float) -> void:
	var p := Interaction.instance().get_player()
	var usable := mode == "docks" or can_fly_up()
	interact_range = 2.8 if usable and p and absf(p.global_position.y - global_position.y) < 2.5 else 0.0
	_hint.text = "[F] Shuttle home to Ashfall" if mode == "docks" else "[F] Shuttle up to Outpost-42"
	_hint.visible = p != null and interact_range > 0.0 and Interaction.flat_distance(self, p) <= interact_range \
		and not Interaction.instance().dialogue_active


func interact() -> void:
	offer(get_tree(), mode, self)


## The flight offer (the terminals; the Ship Terminal Attendant).
static func offer(tree: SceneTree, which: String, source: Node3D) -> void:
	var p := Interaction.instance().get_player()
	if p == null or ShuttleFlight.busy():
		return
	if which == "docks":
		ChoiceMenu.open(tree, "Ashfall Shuttle", "The shuttle's fuelled and waiting on its pad.", ["Fly home to Ashfall Station"] as Array[String],
			func(i: int) -> void:
				if i == 0:
					ShuttleFlight.fly_down(tree, p), source)
	else:
		ChoiceMenu.open(tree, "Ashfall Shuttle", "Milo's patched her up. She'll make orbit.", ["Fly up the Well to Outpost-42"] as Array[String],
			func(i: int) -> void:
				if i == 0:
					ShuttleFlight.fly_up(tree, p), source)


## Handing Up the Well in to Milo: once the talk closes, the shuttle goes.
## Up the Well handed in to Milo: the flight up, straight away (once).
func _on_quest_state_changed(id: String) -> void:
	if id == QUEST and QuestLog.instance().get_state(QUEST) == QuestLog.STATE_TURNED_IN \
			and not QuestLog.instance().flags.get("flown_up_the_well", false):
		_launch_after_talk()


func _launch_after_talk() -> void:
	while Interaction.instance().dialogue_active:
		await get_tree().process_frame
	await get_tree().create_timer(0.6).timeout
	var p := Interaction.instance().get_player()
	if p:
		QuestLog.instance().notify.emit("Milo slaps the hatch release. \"Strap in. We're going up.\"", "story")
		ShuttleFlight.fly_up(get_tree(), p)
