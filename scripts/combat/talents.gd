class_name Talents
extends RefCounted
## One class's talents (WoW-Classic free spend, data/talents.json; docs/TALENTS.md lists every tree):
##  - a point a level from first_level (10) to the cap: points_for_level(); both of the class's spec trees open at
##    first_level and points go anywhere in them
##  - a node's tier needs tier_step (3) x (tier - 1) points already spent in its tree; the capstone (tier 8) needs
##    capstone_points (21); a prereq node must be at its max rank first; multi-rank nodes take a point per rank
##  - the first point in a tree grants that spec's baseline ability (data/classes.json specs.<id>.baseline); ability
##    nodes grant their ability; trainer abilities (QuestLog.trained) need a point in their spec's tree to be learned
##  - effects: every taken rank adds its per-rank values to mods() (value(key)); AbilitySystem / PlayerStats read them;
##    a tree's stance (Vanguard's Iron Stance) adds its effects once while the tree has a point in it
## QuestLog keeps one per class (QuestLog.talents_for(class_id)) and saves `ranks`. A copy (duplicate()) is how the
## talent window previews points before they're committed.

const DATA := "res://data/talents.json"

static var _data: Dictionary = {}

var class_id := ""
## node id -> rank
var ranks: Dictionary = {}
var _mods: Dictionary = {}
var _dirty := true


static func data() -> Dictionary:
	if _data.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
		_data = parsed if parsed is Dictionary else {}
	return _data


static func trees_for(cls: String) -> Array[String]:
	var out: Array[String] = []
	for id: String in data().get("trees", {}):
		if String(data().trees[id].get("class", "")) == cls:
			out.append(id)
	return out


static func tree(spec: String) -> Dictionary:
	return data().get("trees", {}).get(spec, {})


static func node(spec: String, id: String) -> Dictionary:
	for n: Dictionary in tree(spec).get("nodes", []):
		if n.id == id:
			return n
	return {}


## The tree a node id belongs to ("" if none).
static func spec_of(id: String) -> String:
	for spec: String in data().get("trees", {}):
		if not node(spec, id).is_empty():
			return spec
	return ""


static func first_level() -> int:
	return int(data().get("first_level", 10))


## Talent points a character of `level` has in all: one a level from first_level.
static func points_for_level(level: int) -> int:
	return clampi(level - first_level() + 1, 0, int(data().get("max_points", 31)))


## Points needed in a tree before a node of `tier` can be taken.
static func tier_requirement(tier: int) -> int:
	if tier >= int(data().get("capstone_tier", 8)):
		return int(data().get("capstone_points", 21))
	return int(data().get("tier_step", 3)) * (tier - 1)


## Credits a trainer asks to reset the talents of a character of `level`.
static func respec_cost(level: int) -> int:
	var c: Dictionary = data().get("respec_cost", {})
	return int(c.get("base", 50)) + int(c.get("per_level", 20)) * level


## The class a trainer NPC (roster id) teaches ("" if none).
static func trainer_class(npc_id: String) -> String:
	for spec: String in data().get("trees", {}):
		if String(tree(spec).get("trainer", "")) == npc_id or String(tree(spec).get("master_trainer", "")) == npc_id:
			return String(tree(spec).get("class", ""))
	return ""


## Is `npc_id` a master trainer (Outpost-42's: every rank; data/talents.json master_trainer)?
static func is_master(npc_id: String) -> bool:
	for spec: String in data().get("trees", {}):
		if String(tree(spec).get("master_trainer", "")) == npc_id:
			return true
	return false


## The trainer NPC (roster id) of a class ("" if none): the trainer of its spec trees.
static func trainer_for_class(class_id: String) -> String:
	for spec: String in trees_for(class_id):
		var t := String(tree(spec).get("trainer", ""))
		if t != "":
			return t
	return ""


func _init(cls := "") -> void:
	class_id = cls


func duplicate_state() -> Talents:
	var t := Talents.new(class_id)
	t.ranks = ranks.duplicate()
	return t


func rank(id: String) -> int:
	return int(ranks.get(id, 0))


## Points spent in `spec` (all trees when "").
func spent(spec := "") -> int:
	var n := 0
	for id: String in ranks:
		if spec == "" or not node(spec, id).is_empty():
			n += int(ranks[id])
	return n


func unspent(level: int) -> int:
	return points_for_level(level) - spent()


## Has the tree a point in it (its spec is open: baseline granted, trainer abilities learnable)?
func invested(spec: String) -> bool:
	return spent(spec) > 0


## Why a point can't go into `id` now ("" if it can).
func add_problem(spec: String, id: String, level: int) -> String:
	var n := node(spec, id)
	if n.is_empty() or not trees_for(class_id).has(spec):
		return "Not a talent of this class"
	if level < first_level():
		return "Talents open at level %d" % first_level()
	if rank(id) >= int(n.max_rank):
		return "Already at its highest rank"
	if unspent(level) <= 0:
		return "No talent points left"
	var need := tier_requirement(int(n.tier))
	if spent(spec) < need:
		return "Requires %d points in %s" % [need, String(tree(spec).get("display_name", spec))]
	var pre := String(n.get("prereq", ""))
	if pre != "" and rank(pre) < int(node(spec, pre).max_rank):
		return "Requires %s (%d/%d)" % [String(node(spec, pre).name), rank(pre), int(node(spec, pre).max_rank)]
	return ""


func can_add(spec: String, id: String, level: int) -> bool:
	return add_problem(spec, id, level) == ""


## Puts a point into `id`. False (nothing changed) if the rules don't allow it.
func add(spec: String, id: String, level: int) -> bool:
	if not can_add(spec, id, level):
		return false
	ranks[id] = rank(id) + 1
	_dirty = true
	return true


## Takes a point back out of `id` (the talent window's preview only: committed points come back with a respec).
## Refused if another taken node depends on it or the tier counts would break.
func remove(spec: String, id: String) -> bool:
	if rank(id) <= 0:
		return false
	var test := duplicate_state()
	test.ranks[id] = rank(id) - 1
	if test.ranks[id] == 0:
		test.ranks.erase(id)
	if not test.is_valid():
		return false
	ranks = test.ranks
	_dirty = true
	return true


## Every taken node still meets its tier and prereq (counting only points in lower tiers).
func is_valid() -> bool:
	for spec in trees_for(class_id):
		for n: Dictionary in tree(spec).get("nodes", []):
			if rank(n.id) <= 0:
				continue
			var below := 0
			for m: Dictionary in tree(spec).nodes:
				if int(m.tier) < int(n.tier):
					below += rank(m.id)
			if below < tier_requirement(int(n.tier)):
				return false
			var pre := String(n.get("prereq", ""))
			if pre != "" and rank(pre) < int(node(spec, pre).max_rank):
				return false
	return true


## The stance of `spec` ({name, icon, effects, description}, read like a node; {} if it has none): on while the
## tree has a point in it.
static func stance(spec: String) -> Dictionary:
	return tree(spec).get("stance", {})


## Back to no points at all (a respec).
func reset() -> void:
	ranks.clear()
	_dirty = true


## Ability names the talents grant: invested specs' baselines and the ability nodes taken.
func granted_abilities() -> Array[String]:
	var out: Array[String] = []
	for spec in trees_for(class_id):
		if invested(spec):
			out.append(String(tree(spec).get("baseline", "")))
		for n: Dictionary in tree(spec).get("nodes", []):
			if n.has("ability") and rank(n.id) > 0:
				out.append(String(n.ability))
	return out


## Summed effect values of every taken rank: key -> total.
func mods() -> Dictionary:
	if _dirty:
		_mods.clear()
		for spec in trees_for(class_id):
			if invested(spec):
				for e: Array in stance(spec).get("effects", []):
					_mods[e[0]] = float(_mods.get(e[0], 0.0)) + float(e[1])
			for n: Dictionary in tree(spec).get("nodes", []):
				var r := rank(n.id)
				if r <= 0:
					continue
				for e: Array in n.get("effects", []):
					_mods[e[0]] = float(_mods.get(e[0], 0.0)) + float(e[1]) * r
		_dirty = false
	return _mods


func value(key: String) -> float:
	return float(mods().get(key, 0.0))


## A node's description with its values at `r` (the tooltip's current / next rank lines).
static func describe(n: Dictionary, r: int) -> String:
	var text := String(n.get("description", ""))
	var effects: Array = n.get("effects", [])
	for i in effects.size():
		text = text.replace("{%d}" % i, format_value(effects[i], maxi(r, 1)))
	return text


static func format_value(e: Array, r: int) -> String:
	var v := float(e[1]) * r
	match String(e[2]):
		"pct":
			return ("%+.0f%%" if v < 0.0 else "%.0f%%") % (v * 100.0) if absf(v * 100.0 - roundf(v * 100.0)) < 0.01 else "%.1f%%" % (v * 100.0)
		"s":
			return "%.1f s" % absf(v) if absf(v) - floorf(absf(v)) > 0.01 else "%d s" % roundi(absf(v))
		"m":
			return "%.1f m" % v if v - floorf(v) > 0.01 else "%d m" % roundi(v)
		"x":
			return "x%.2f" % v
		"flag":
			return ""
	return ("%+.0f" % v) if v < 0.0 else ("%.0f" % v if absf(v - roundf(v)) < 0.01 else "%.1f" % v)


func to_dict() -> Dictionary:
	return ranks.duplicate()


func from_dict(d: Dictionary) -> void:
	ranks.clear()
	for id in d:
		if int(d[id]) > 0 and not node(spec_of(String(id)), String(id)).is_empty():
			ranks[String(id)] = int(d[id])
	_dirty = true
