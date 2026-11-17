class_name ResourceNode
extends Gatherable
## A gathering node in the world (data/professions.json nodes): a scrap heap, a ferrite vein, a hauler wreck, a
## Sporeleaf patch, Dune Thistle, Ashblossom, Glowcap -- and a looted drone's wreckage (LootCorpse adds one: single
## use). Placed from the zone .blend's ProfNode_<node id>_NN empties (tools/blender/zone_nodes.py; build_outpost_test.gd
## puts one of these at each). It shows its name, a soft light and its sparkle only to a character who knows its
## profession (Salvaging / Botany); right-click or F walks over and works it with a cast bar (Gatherable's flow), then
## Professions.gather(): the yield into the bags, a skill-up roll. Below the node's skill it refuses ("Requires
## Botany 40"). Worked, it's gone until its respawn time. A Survey Scanner marks it for a while (scanned_for()).
## Group "resource_nodes".

@export var node_type := ""
## The skill it needs (-1: the node type's own; drone wreckage: by the drone's level).
@export var required_skill := -1
## Gone for good once worked (a corpse's wreckage).
@export var single_use := false

var _scan_left := 0.0


func _ready() -> void:
	add_to_group(&"resource_nodes")
	var n := Professions.node_info(node_type)
	npc_id = "Node_" + node_type
	if display_name == "":
		display_name = String(n.get("name", node_type.capitalize()))
	if respawn_time <= 0.0:
		respawn_time = float(n.get("respawn", 120.0))
	_setup(Professions.prop(String(n.get("model"))) if n.has("model") else null)


func profession() -> String:
	return String(Professions.node_info(node_type).get("profession", ""))


func skill_needed() -> int:
	return required_skill if required_skill >= 0 else int(Professions.node_info(node_type).get("skill", 1))


## Shown (name, light, sparkle) to a character who knows its profession -- or while a scanner marks it.
func highlighted() -> bool:
	return not taken and is_inside_tree() and (Professions.knows(profession()) or _scan_left > 0.0)


## Workable now: known profession, skill enough, not taken.
func can_interact() -> bool:
	return not taken and is_inside_tree() and Professions.gather_problem(node_type, skill_needed()) == ""


func refusal() -> String:
	return "Already worked." if taken else Professions.gather_problem(node_type, skill_needed())


func kind() -> String:
	return "gather"


func verb() -> String:
	return String(Professions.info(profession()).get("verb", "Gathering..."))


func cast_seconds() -> float:
	return float(Professions.node_info(node_type).get("cast", 2.5))


## The difficulty colour for the player (orange .. grey), for the label.
func color_name() -> String:
	return Professions.color(Professions.skill(profession()), skill_needed()) if Professions.knows(profession()) else "grey"


## The gather cast finished: the yield and the skill-up; gone until its respawn (for good: single use).
func complete() -> bool:
	if not can_interact():
		return false
	Professions.gather(node_type, skill_needed())
	taken = true
	_respawn_left = respawn_time
	gathered.emit()
	_refresh()
	if single_use:
		var p := get_parent()
		if p and p.has_method("fade"):
			p.fade()
		else:
			queue_free()
	return true


## A Survey Scanner marks it for `seconds`.
func scanned_for(seconds: float) -> void:
	_scan_left = maxf(_scan_left, seconds)
	_refresh()


## Is it marked by a scanner now (the minimap shows it)?
func scanned() -> bool:
	return _scan_left > 0.0 and not taken


func _process(delta: float) -> void:
	if _scan_left > 0.0:
		_scan_left -= delta
		if _scan_left <= 0.0:
			_refresh()
	if taken:
		if single_use:
			return
		_respawn_left -= delta
		if _respawn_left <= 0.0:
			taken = false
			_refresh()
		return
	var lit := highlighted()
	if lit != _label.visible:
		_refresh()
	if lit:
		_light.light_energy = 0.45 + 0.25 * sin(Time.get_ticks_msec() / 450.0)


func _refresh() -> void:
	if _label == null:
		return
	var lit := highlighted()
	if _model:
		_model.visible = not taken
	_label.visible = lit
	_label.text = "%s (%d)" % [display_name, skill_needed()] if Professions.knows(profession()) else display_name
	_label.modulate = Professions.color_value(color_name()) if Professions.knows(profession()) else Color(0.75, 0.9, 1.0)
	_light.visible = lit
	_light.light_color = Color(0.55, 1.0, 0.6) if profession() == "botany" else Color(0.55, 0.85, 1.0)
	if not lit:
		_light.light_energy = 0.0
	if _sparkle:
		_sparkle.emitting = lit
