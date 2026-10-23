class_name QuestTrigger3D
extends Area3D
## Reach-location trigger (ported from the 2D quest_trigger.gd). When the player enters, QuestLog.record_location()
## completes any active "location" objective with this id (or one of `aliases`, so a zone POI can also stand in for
## a 2D quest's own location id). Unlike 2D it re-arms, so a quest accepted later can still be completed here.
## The box is `size`. Triggers with a display_name are zone points of interest: the minimap / zone map list them
## (group "quest_location"), entering one announces it, and active quests that point at it ("poi") get a reminder.
## approach_message (optional) is shown every time the player walks in (short cooldown), e.g. a sealed way.

const ANNOUNCE_COOLDOWN := 60.0
const APPROACH_COOLDOWN := 8.0

@export var location_id := ""
@export var aliases := PackedStringArray()
@export var display_name := ""
@export var size := Vector3(12, 20, 12)
@export var approach_message := ""

var _last_announce := -INF
var _last_approach := -INF


func _ready() -> void:
	monitorable = false
	collision_mask = 2       # the player's own layer (test_player_3d.gd PLAYER_LAYER)
	add_to_group(&"quest_location")
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	add_child(cs)
	body_entered.connect(_on_body_entered)
	QuestLog.instance().quest_state_changed.connect(_on_quest_changed)


## A quest was accepted (or changed) while the player already stands in here: its location objective counts now
## (entering is what fires body_entered, and they're already in).
func _on_quest_changed(quest_id: String) -> void:
	if quest_id == "" or not is_inside_tree():
		return
	var objective: Dictionary = QuestData.get_quest_data(quest_id).get("objective", {})
	if String(objective.get("type", "")) != "location" or not matches(String(objective.get("id", ""))) 			or QuestLog.instance().get_state(quest_id) != QuestLog.STATE_ACTIVE:
		return
	for body in get_overlapping_bodies():
		if body.is_in_group(&"player"):
			QuestLog.instance().record_location.call_deferred(String(objective.get("id", "")))
			return


## True if this trigger answers to `id` (its location_id or an alias).
func matches(id: String) -> bool:
	return id == location_id or aliases.has(id)


func _on_body_entered(body: Node3D) -> void:
	if not body.is_in_group(&"player"):
		return
	var log := QuestLog.instance()
	var now := Time.get_ticks_msec() / 1000.0
	if not display_name.is_empty() and now - _last_announce > ANNOUNCE_COOLDOWN:
		_last_announce = now
		log.notify.emit("Entering: %s" % display_name, "system")
		for quest_id in log.get_quests_at_poi(location_id):
			log.notify.emit("%s -- %s" % [QuestData.get_quest_data(quest_id).get("title", quest_id),
					log.get_objective_text(quest_id)], "story")
	if not approach_message.is_empty() and now - _last_approach > APPROACH_COOLDOWN:
		_last_approach = now
		log.notify.emit(approach_message, "story")
	log.record_location(location_id)
	for a in aliases:
		log.record_location(a)
