class_name Gatherable
extends Node3D
## A quest item lying in the world as itself (data/quest_items.json: its model, name, cast verb): Sporeleaf on the
## dunes, crates on the landing pad, cores in a basement, Vex's ledger on his desk. It replaces the old walk-over
## pickups (Collectible3D). Only interactable while a quest needs it (can_interact()): then it sparkles, a soft light
## picks it out, its name shows up close and the cursor turns into the gather hand over it (the player). Right-click
## it or press F: the player walks over, kneels to it (placeholder: the Interact clip) with a "Gathering..." cast bar
## (QuestItems.cast_time(), AbilitySystem.start_action: moving or taking damage interrupts it), then
## complete() -- QuestLog.record_collect(collect_type): the item goes to your quest items (a "use" object -- a dead
## beacon -- just changes: relit) and it's gone, back after its respawn time. Drops onto the floor below its placed
## position at startup (outdoor ones are placed high).

signal gathered

@export var collect_type := ""
@export var display_name := ""
## Seconds until it's back (0: the item's own / data/quest_items.json respawn).
@export var respawn_time := 0.0

## Interaction's fields (an interactable).
var npc_id := ""
var interact_range := 2.2
var conversation_range := 4.0
var item_id := ""
## Taken (gathered, waiting to come back) / a "use" object done.
var taken := false

var _model: Node3D
var _sparkle: GPUParticles3D
var _light: OmniLight3D
var _label: Label3D
var _done_light: OmniLight3D
var _respawn_left := 0.0


func _ready() -> void:
	add_to_group(&"gatherables")
	item_id = QuestItems.for_collect(collect_type)
	npc_id = "Gather_" + collect_type
	if display_name == "":
		display_name = QuestItems.item_name(item_id)
	_setup(QuestItems.instantiate(item_id) if item_id != "" else null)


## The model, the pick area, the light, the name label; dropped onto the floor below (ResourceNode shares it).
func _setup(model: Node3D) -> void:
	add_to_group(&"interactable")
	_model = model
	if _model:
		add_child(_model)
	var area := Area3D.new()                     # right-click picks it (Targeting.pick_any)
	area.name = "PickArea"
	area.collision_layer = Targeting.PICK_LAYER
	area.collision_mask = 0
	area.monitoring = false
	var cs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.55
	cs.shape = sph
	cs.position.y = 0.3
	area.add_child(cs)
	add_child(area)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.85, 0.45)
	_light.light_energy = 0.0
	_light.omni_range = 1.6
	_light.position.y = 0.5
	_light.shadow_enabled = true
	add_child(_light)
	_label = Label3D.new()
	_label.name = "NameLabel"
	_label.no_depth_test = true
	_label.render_priority = 10
	_label.visibility_range_end = 12.0
	_label.text = display_name
	_label.position.y = 0.9
	_label.font_size = 26
	_label.outline_size = 10
	_label.pixel_size = 0.004
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.modulate = Color(1.0, 0.88, 0.5)
	add_child(_label)
	await get_tree().physics_frame
	var hit := get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.5, global_position + Vector3.DOWN * 60.0, 1))
	if not hit.is_empty():
		global_position = hit.position
	_sparkle = CombatFX.sparkle(self, global_position + Vector3.UP * 0.25, 0.35)
	_refresh()


## Does a quest want it now (and is it here)?
func can_interact() -> bool:
	return not taken and is_inside_tree() and QuestLog.instance().wants_collect(collect_type)


func kind() -> String:
	return String(QuestItems.entry(item_id).get("kind", "gather"))


func verb() -> String:
	return String(QuestItems.entry(item_id).get("verb", "Gathering..."))


## The gather cast's seconds.
func cast_seconds() -> float:
	return QuestItems.cast_time()


## What the player is told when they try it and can't (can_interact() false).
func refusal() -> String:
	return "You don't need that right now."


## F / right-click: the player walks over and gathers it.
func interact() -> void:
	var player := Interaction.instance().get_player()
	if player and player.has_method("gather"):
		player.gather(self)


## The gather cast finished: the quest gets it; the object goes (a "use" one stays, done) until its respawn.
func complete() -> bool:
	if not can_interact():
		return false
	if not QuestLog.instance().record_collect(collect_type):
		return false
	var ql := QuestLog.instance()
	if kind() == "use":
		ql.notify.emit("%s: done." % display_name, "loot")
	else:
		ql.notify.emit("You gather [%s]." % QuestItems.item_name(item_id), "loot")
	taken = true
	_respawn_left = respawn_time if respawn_time > 0.0 else QuestItems.respawn(item_id)
	gathered.emit()
	_refresh()
	return true


func _process(delta: float) -> void:
	if taken:
		_respawn_left -= delta
		if _respawn_left <= 0.0:
			taken = false
			_refresh()
		return
	var want := can_interact()
	if want != _label.visible:
		_refresh()
	if want:
		_light.light_energy = 0.55 + 0.3 * sin(Time.get_ticks_msec() / 400.0)


## Shows it as it is now: gone (taken, a "use" object done -- relit), sparkling and lit while a quest wants it, else
## plain.
func _refresh() -> void:
	var want := can_interact()
	var use := kind() == "use"
	if _model:
		_model.visible = not taken or use
	if use:
		if _done_light == null:
			_done_light = OmniLight3D.new()
			_done_light.light_color = Color(0.45, 1.0, 0.5) if collect_type == "array_fuse" else Color(1.0, 0.65, 0.25)
			_done_light.light_energy = 1.4
			_done_light.omni_range = 3.0
			_done_light.shadow_enabled = true
			_done_light.position.y = 0.4 if collect_type == "array_fuse" else 1.0
			add_child(_done_light)
		_done_light.visible = taken
	_label.visible = want
	_light.visible = want
	if not want:
		_light.light_energy = 0.0
	if _sparkle:
		_sparkle.emitting = want
