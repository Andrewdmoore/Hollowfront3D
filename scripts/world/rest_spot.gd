class_name RestSpot
extends Node3D
## A field hub's fire (the Worker Camp, Waystation Four; data/zone_content.json rest_spots): standing within `radius`
## out of combat, the player's health comes back MULTIPLIER x as fast (the player's rest bonus, renewed while they stay;
## a hit ends it as eating does). The first time in a visit it says so ("Resting by the fire").

const MULTIPLIER := 4.0
const RENEW := 1.5

@export var radius := 6.0
@export var display_name := "the fire"

var _inside := false
var _t := 0.0


func _ready() -> void:
	add_to_group(&"rest_spot")


func _physics_process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.5
	var p := get_tree().get_first_node_in_group(&"player") as Node3D
	if p == null:
		return
	var near := Vector2(p.global_position.x - global_position.x, p.global_position.z - global_position.z).length() <= radius \
			and absf(p.global_position.y - global_position.y) < 4.0
	if near and p.has_method("set_rest_bonus") and float(p.get("_since_combat")) > 3.0:
		p.set_rest_bonus(MULTIPLIER, RENEW)
		if not _inside:
			QuestLog.instance().notify.emit("Resting by %s: you recover faster here." % display_name, "system")
	_inside = near


## Is the player resting here now (tests)?
func is_resting() -> bool:
	return _inside
