class_name CityFood
extends RefCounted
## Outpost-42's food and drink buffs (Inventory.use_item): the bar's and the diner's menu, the noodle bars and street
## stalls give a small "Well Fed" / "Tipsy" buff on top of their health over time -- one food and one drink buff at a
## time (a new one replaces the old). Toys and vanity goods (effect "toy") from the new shops: a moment of fun, a
## cosmetic aura, or something to read.

const FOOD_TIME := 900.0
const DRINK_TIME := 600.0
## item name -> [buff name, stat bonus, haste, food / drink]
const BUFFS := {
	"Astro Burger": ["Well Fed: Astro Burger", {"vitality": 6}, 0.0, "food"],
	"Comet Fries": ["Well Fed: Comet Fries", {"vitality": 3}, 0.0, "food"],
	"Noodle Bowl": ["Well Fed: Noodle Bowl", {"synapse": 5}, 0.0, "food"],
	"Pork-Free Dumplings": ["Well Fed: Dumplings", {"power": 4}, 0.0, "food"],
	"Grill Skewers": ["Well Fed: Skewers", {"precision": 4}, 0.0, "food"],
	"Nebula Shake": ["Sugar Rush", {"precision": 3}, 0.0, "drink"],
	"Event Horizon": ["Event Horizon Glow", {}, 0.03, "drink"],
	"Orbital Lager": ["Tipsy", {"power": 3}, 0.0, "drink"],
	"Synth-Sake": ["Warm Inside", {"synapse": 3}, 0.0, "drink"],
	"Starlight Tea": ["Calm Focus", {"synapse": 2}, 0.0, "drink"],
}
## toy item name -> [aura name (cosmetic, "" none), seconds, the line it says, an emote to play]
const TOYS := {
	"Holo-Ink Tattoo": ["Holo-Ink", 3600.0, "Your new tattoo shimmers into life on your forearm -- a little drone, looping round your wrist.", "cheer"],
	"Hydroponic Rose": ["Carrying a Rose", 1800.0, "You tuck the rose into your collar. It smells of lamp-light and somewhere else.", ""],
	"Pocket Disco Ball": ["", 0.0, "You toss the little ball up; it hangs there, spinning, throwing light everywhere.", "dance"],
	"Pulp Novel Datachip": ["", 0.0, "\"DEEP STATION BLUES -- Chapter 1. The dame walked in with ash on her boots and trouble in her eyes...\" You read until the chapter ends.", ""],
}


static func buff_for(item_name: String) -> Array:
	return BUFFS.get(item_name, [])


## The food / drink buff of `item_name` on the player (replacing their last one of that kind). False if it has none.
static func apply(item_name: String, player: Node) -> bool:
	var b := buff_for(item_name)
	if b.is_empty() or player == null or player.get("abilities") == null:
		return false
	var kind := String(b[3])
	var buffs: Array = player.abilities.buffs
	for i in range(buffs.size() - 1, -1, -1):          # (one food buff and one drink buff at a time)
		if (buffs[i].ability as Ability).get_meta(&"city_food", "") == kind:
			buffs.remove_at(i)
	var a := Ability.new()
	a.ability_name = String(b[0])
	a.type = "buff"
	a.target_type = "self"
	a.duration = FOOD_TIME if kind == "food" else DRINK_TIME
	a.stat_bonus = (b[1] as Dictionary).duplicate()
	a.haste_bonus = float(b[2])
	a.icon_color = Color(0.95, 0.75, 0.35) if kind == "food" else Color(0.6, 0.8, 1.0)
	a.icon_texture = UIIcons.aura(a.ability_name)
	a.set_meta(&"city_food", kind)
	player.abilities.add_buff(a)
	return true


## A toy / vanity good: its line, its emote, its cosmetic aura. False if it isn't one.
static func use_toy(item_name: String, player: Node) -> bool:
	if not TOYS.has(item_name):
		return false
	var t: Array = TOYS[item_name]
	QuestLog.instance().notify.emit(String(t[2]), "story")
	if String(t[3]) != "" and player and player.has_method("play_emote"):
		player.play_emote(String(t[3]))
	if String(t[0]) != "" and player and player.get("abilities") != null:
		var a := Ability.new()
		a.ability_name = String(t[0])
		a.type = "buff"
		a.target_type = "self"
		a.duration = float(t[1])
		a.icon_color = Color(1.0, 0.5, 0.9)
		a.icon_texture = UIIcons.aura(a.ability_name)
		player.abilities.add_buff(a)
	return true
