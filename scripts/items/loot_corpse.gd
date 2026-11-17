class_name LootCorpse
extends Node3D
## What a kill leaves on the ground: the dropped wreck / creature model, plus the loot rolled for it (Credits and
## Items, LootGenerator.roll()). With loot it glints (CombatFX.sparkle) and can be right-clicked (a pick Area3D on
## Targeting.PICK_LAYER) to open the LootWindow; once emptied it fades out. Without loot, or if it's left alone for
## LOOT_LINGER seconds, it fades on its own (after EMPTY_LINGER).

signal emptied

const LOOT_RANGE := 5.0
const EMPTY_LINGER := 12.0
const LOOT_LINGER := 300.0
const FADE_TIME := 1.6

var source_name := ""
var credits := 0
var items: Array[Item] = []
var model: Node3D
var _area: Area3D
var _sparkle: GPUParticles3D
var _fading := false
var _pick_height := 0.8
var _pick_radius := 1.0
## A drone's wreck a Salvaging character can strip once it's looted: the skill it needs (-1: none). Its wreckage (a
## single-use ResourceNode) appears when the loot's gone; the corpse fades after it's worked (or LOOT_LINGER).
var salvage_skill := -1
var salvage_node: ResourceNode


## Call before adding to the tree. `loot`: {"credits", "items"} (empty = nothing to loot).
func setup(new_model: Node3D, loot: Dictionary, display_name: String, pick_height: float, pick_radius: float) -> void:
	model = new_model
	source_name = display_name
	credits = int(loot.get("credits", 0))
	for it in loot.get("items", []):
		items.append(it)
	_pick_height = pick_height
	_pick_radius = pick_radius


func _ready() -> void:
	if not has_loot():
		if not _offer_salvage():
			get_tree().create_timer(EMPTY_LINGER).timeout.connect(fade)
		return
	add_to_group(&"loot")
	_area = Area3D.new()
	_area.name = "Pick"
	_area.collision_layer = Targeting.PICK_LAYER
	_area.collision_mask = 0
	_area.monitoring = false
	var cs := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = _pick_radius
	cs.shape = sphere
	cs.position.y = _pick_height
	_area.add_child(cs)
	add_child(_area)
	_sparkle = CombatFX.sparkle(self, global_position + Vector3.UP * _pick_height, _pick_radius * 0.7)
	for it in items:                      # a story drop (Vex's token, the memory core) lies on the body as itself
		var qi := QuestItems.id_named(it.item_name) if it.slot_type == "quest" else ""
		if qi != "" and QuestItems.entry(qi).get("on_body", false):
			var m := QuestItems.instantiate(qi)
			if m:
				m.name = "QuestDrop_" + qi
				m.scale = Vector3.ONE * 1.6
				add_child(m)
				m.position = Vector3(0.35, 0.05, 0.25)
				var glow := OmniLight3D.new()
				glow.light_color = Color(1.0, 0.85, 0.4)
				glow.light_energy = 0.8
				glow.omni_range = 1.2
				glow.position.y = 0.25
				m.add_child(glow)
	get_tree().create_timer(LOOT_LINGER).timeout.connect(fade)


func has_loot() -> bool:
	return credits > 0 or not items.is_empty()


## Name for the loot window header.
func display_name() -> String:
	return source_name


func in_reach(player: Node3D) -> bool:
	return player != null and Interaction.flat_distance(self, player) <= LOOT_RANGE


func take_credits() -> void:
	if credits <= 0:
		return
	var amount := credits
	credits = 0
	QuestLog.instance().grant(0.0, amount)
	QuestLog.instance().notify.emit("You loot %d Credits." % amount, "loot")
	_check_empty()


## Moves item `index` into the bags (a quest item into your quest items, counting for its quest). False (it stays
## here) if the bags are full.
func take_item(index: int) -> bool:
	if index < 0 or index >= items.size():
		return false
	var it := items[index]
	var shown := it.item_name + (" x%d" % it.stack_count if it.stack_count > 1 else "")
	if it.slot_type == "quest":
		items.remove_at(index)
		var on_body := get_node_or_null("QuestDrop_" + QuestItems.id_named(it.item_name))
		if on_body:
			on_body.queue_free()
		if QuestLog.instance().loot_quest_item(it.item_name):
			QuestLog.instance().notify.emit("You loot [%s]." % shown, "loot")
		else:
			QuestLog.instance().notify.emit("You don't need [%s] any more." % shown, "system")
		_check_empty()
		return true
	if not QuestLog.instance().bags.add_item(it):
		QuestLog.instance().notify.emit("Your bags are full.", "system")
		return false
	items.remove_at(index)
	QuestLog.instance().notify.emit("You loot [%s]." % shown, "loot")
	_check_empty()
	return true


## Takes everything that fits. True if the corpse is empty afterwards.
func loot_all() -> bool:
	take_credits()
	var i := 0
	while i < items.size():
		if not take_item(i):
			i += 1
	return not has_loot()


## Sinks a little while turning transparent, then frees itself (and the model).
func fade() -> void:
	if _fading or not is_inside_tree():
		return
	_fading = true
	remove_from_group(&"loot")
	if _area:
		_area.queue_free()
	if _sparkle:
		_sparkle.emitting = false
	var tw := create_tween().set_parallel(true)
	if model and is_instance_valid(model):
		for g in model.find_children("*", "GeometryInstance3D", true, false):
			tw.tween_property(g, "transparency", 1.0, FADE_TIME)
		tw.tween_property(model, "position:y", model.position.y - 0.35, FADE_TIME)
	tw.chain().tween_callback(queue_free)


func is_fading() -> bool:
	return _fading


func _check_empty() -> void:
	if not has_loot():
		emptied.emit()
		if not _offer_salvage():
			fade()


## The looted wreck becomes drone wreckage to salvage (a Salvaging character only); true if it did. It stays for
## LOOT_LINGER, then fades.
func _offer_salvage() -> bool:
	if salvage_skill < 0 or salvage_node != null or _fading or not Professions.knows("salvaging"):
		return false
	remove_from_group(&"loot")
	if _area:
		_area.queue_free()
		_area = null
	if _sparkle:
		_sparkle.emitting = false
	salvage_node = ResourceNode.new()
	salvage_node.name = "Wreckage"
	salvage_node.node_type = "drone_wreckage"
	salvage_node.required_skill = salvage_skill
	salvage_node.single_use = true
	add_child(salvage_node)
	get_tree().create_timer(LOOT_LINGER).timeout.connect(fade)
	return true
