class_name Mount
extends RefCounted
## Mounts (docs/MMO_SYSTEMS.md): a personal hoverbike (assets/models/mounts/hoverbike.glb, tools/blender/
## build_hoverbike.py) bought from the Docks' dealer on Outpost-42 at level HOVERBIKE_LEVEL for HOVERBIKE_COST, and a
## rental speeder (speeder.glb) from Ashfall's post at level SPEEDER_LEVEL, RENT_MINUTES real minutes for RENT_COST.
## Z ("toggle_mount") summons / dismisses it. Riding is for the open Ashen Reaches: not indoors (a building, the cave,
## a ruin: Atmosphere.is_indoors), not in Outpost-42's sanctuary streets, not in the Underdeep. Taking damage, a fight,
## a cast, sitting, dying or walking indoors puts you back on your feet.
## State: QuestLog.mmo.mount {"owned": bool, "rented_until": unix time}.

const HOVERBIKE_LEVEL := 20
const HOVERBIKE_COST := 1500
const HOVERBIKE_SPEED := 1.8
const SPEEDER_LEVEL := 10
const RENT_COST := 25
const RENT_MINUTES := 30.0
const SPEEDER_SPEED := 1.4
const DECK_Z := 0.46
const MODELS := {"hoverbike": "res://assets/models/mounts/hoverbike.glb", "speeder": "res://assets/models/mounts/speeder.glb"}


static func _s() -> Dictionary:
	return Mmo.section("mount")


static func owned() -> bool:
	return bool(_s().get("owned", false))


static func rental_left() -> float:
	return maxf(float(_s().get("rented_until", 0.0)) - Mmo.now(), 0.0)


## The mount you'd summon: "hoverbike", "speeder" (rented) or "".
static func available() -> String:
	if owned():
		return "hoverbike"
	if rental_left() > 0.0:
		return "speeder"
	return ""


static func bike_of(player: Node) -> Node3D:
	if player == null or not is_instance_valid(player):
		return null
	var v := player.get_node_or_null("Visual")
	return v.get_node_or_null("Mount") as Node3D if v else null


static func is_mounted(player: Node) -> bool:
	return bike_of(player) != null


static func speed_factor(player: Node) -> float:
	var b := bike_of(player)
	if b == null:
		return 1.0
	return HOVERBIKE_SPEED if String(b.get_meta("kind", "")) == "hoverbike" else SPEEDER_SPEED


## Why you can't ride here and now ("" = you can).
static func ride_problem(player: Node3D) -> String:
	if player == null:
		return "No rider."
	var tree := player.get_tree()
	if player.has_method("is_dead") and player.is_dead():
		return "You can't ride while dead."
	if available() == "":
		return "You have no mount. Hoverbikes are sold at Outpost-42's Docks (level %d); speeders are rented at Ashfall (level %d)." % [HOVERBIKE_LEVEL, SPEEDER_LEVEL]
	if player.get("abilities") and (player.abilities.in_combat() or player.abilities.is_casting()):
		return "You can't summon a mount in combat."
	var city := Outpost42City.current(tree)
	if (city and city.inside) or Outpost42City.in_sanctuary(tree):
		return "No riding in Outpost-42's sanctuary streets."
	if Underdeep.current(tree):
		return "There's no room to ride down here."
	var atmo := tree.current_scene.get_node_or_null("Atmosphere") if tree.current_scene else null
	if atmo and atmo.has_method("is_indoors") and atmo.is_indoors():
		return "You can't ride indoors."
	if player.get("seat") != null:
		return "Stand up first."
	return ""


## Z: summons or dismisses.
static func toggle(player: Node3D) -> void:
	if is_mounted(player):
		dismount(player)
		return
	var why := ride_problem(player)
	if why != "":
		QuestLog.instance().notify.emit(why, "system")
		return
	mount(player, available())


static func mount(player: Node3D, kind: String) -> bool:
	var vis := player.get_node_or_null("Visual") as Node3D
	if vis == null or kind == "" or is_mounted(player):
		return false
	var bike := Bike.new()
	bike.name = "Mount"
	bike.set_meta("kind", kind)
	if ResourceLoader.exists(MODELS[kind]):
		bike.add_child((load(MODELS[kind]) as PackedScene).instantiate())
	vis.add_child(bike)
	bike.position = Vector3(0, -DECK_Z, 0)
	vis.position.y += DECK_Z
	if player.has_method("stop_emote"):
		player.stop_emote()
	CombatFX.sparks(player.get_tree().current_scene, player.global_position + Vector3.UP * 0.4, 14, Color(0.4, 0.85, 1.0), 2.5, 0.5)
	QuestLog.instance().notify.emit("You summon your %s." % ("hoverbike" if kind == "hoverbike" else "rental speeder"), "system")
	return true


## Off the bike (`quiet`: no chat line -- death).
static func dismount(player: Node, quiet := false) -> void:
	var b := bike_of(player)
	if b == null:
		return
	var vis := b.get_parent() as Node3D
	vis.remove_child(b)
	b.queue_free()
	vis.position.y -= DECK_Z
	if not quiet:
		QuestLog.instance().notify.emit("You dismount.", "system")


## Once a second (Mmo): off the bike when riding stops being allowed (a fight, indoors, the city, the rental's end).
static func tick(tree: SceneTree) -> void:
	var p := tree.get_first_node_in_group(&"player") as Node3D
	if p == null or not is_mounted(p):
		return
	var b := bike_of(p)
	if String(b.get_meta("kind", "")) == "speeder" and rental_left() <= 0.0 and not owned():
		dismount(p, true)
		QuestLog.instance().notify.emit("Your speeder rental has run out: it flies itself home to Ashfall.", "system")
		return
	var why := ride_problem(p)
	if why != "" and not why.begins_with("You have no mount"):
		dismount(p, true)
		QuestLog.instance().notify.emit("You dismount. %s" % why, "system")


static func buy_problem() -> String:
	var ql := QuestLog.instance()
	if owned():
		return "You already own a hoverbike."
	if ql.player_level() < HOVERBIKE_LEVEL:
		return "Hoverbikes are sold to pilots of level %d and up." % HOVERBIKE_LEVEL
	if ql.credits < HOVERBIKE_COST:
		return "A hoverbike costs %d Credits." % HOVERBIKE_COST
	return ""


static func buy_hoverbike() -> String:
	var why := buy_problem()
	if why != "":
		return why
	var ql := QuestLog.instance()
	ql.grant(0.0, -HOVERBIKE_COST)
	_s()["owned"] = true
	ql.mark_changed()
	ql.notify.emit("You bought a hoverbike! Press Z in the open Reaches to ride it.", "system")
	return ""


static func rent_problem() -> String:
	var ql := QuestLog.instance()
	if owned():
		return "You've your own hoverbike."
	if ql.player_level() < SPEEDER_LEVEL:
		return "Speeders are rented to riders of level %d and up." % SPEEDER_LEVEL
	if ql.credits < RENT_COST:
		return "A rental costs %d Credits." % RENT_COST
	return ""


static func rent_speeder() -> String:
	var why := rent_problem()
	if why != "":
		return why
	var ql := QuestLog.instance()
	ql.grant(0.0, -RENT_COST)
	_s()["rented_until"] = maxf(float(_s().get("rented_until", 0.0)), Mmo.now()) + RENT_MINUTES * 60.0
	Mmo.count("rentals")
	ql.mark_changed()
	ql.notify.emit("Speeder rented for %d minutes. Press Z out in the Reaches to ride it." % int(RENT_MINUTES), "system")
	return ""


static func offer_hoverbike(tree: SceneTree, source: Node3D) -> void:
	var why := buy_problem()
	ChoiceMenu.open(tree, "HOVERBIKE DEALER", "A K-9 \"Dustrunner\" stand-up hoverbike: %d Credits, level %d. Fast across the open Reaches (not in the city's streets or indoors)." % [HOVERBIKE_COST, HOVERBIKE_LEVEL] \
		+ ("" if why == "" else "\n" + why), ["Buy the hoverbike (%d Credits)" % HOVERBIKE_COST, "Just looking"],
		func(i: int) -> void:
			if i == 0:
				var r := buy_hoverbike()
				if r != "":
					QuestLog.instance().notify.emit(r, "system"), source, [0] if why != "" else [])


static func offer_rental(tree: SceneTree, source: Node3D) -> void:
	var why := rent_problem()
	var left := rental_left()
	ChoiceMenu.open(tree, "SPEEDER RENTAL", "A patched-up speeder for %d minutes: %d Credits, level %d.%s" % [int(RENT_MINUTES), RENT_COST, SPEEDER_LEVEL,
		(" (%d min left on yours.)" % ceili(left / 60.0)) if left > 0.0 else ""] + ("" if why == "" else "\n" + why),
		["Rent a speeder (%d Credits)" % RENT_COST, "No thanks"],
		func(i: int) -> void:
			if i == 0:
				var r := rent_speeder()
				if r != "":
					QuestLog.instance().notify.emit(r, "system"), source, [0] if why != "" else [])


## The bike under the rider: a gentle hover bob and a lean into turns.
class Bike extends Node3D:
	var _t := 0.0
	var _last_yaw := 0.0

	func _process(delta: float) -> void:
		_t += delta
		var vis := get_parent() as Node3D
		var yaw := vis.global_rotation.y if vis else 0.0
		var turn := wrapf(yaw - _last_yaw, -PI, PI) / maxf(delta, 0.001)
		_last_yaw = yaw
		var model := get_child(0) as Node3D if get_child_count() > 0 else null
		if model:
			model.position.y = sin(_t * 2.6) * 0.035
			model.rotation.z = lerpf(model.rotation.z, clampf(-turn * 0.08, -0.25, 0.25), 1.0 - exp(-6.0 * delta))
