class_name KillXP
extends RefCounted
## Classic-style XP for a kill (data/classes.json kill_xp): a same-level kill is worth 45 + 5 x level; each level the mob
## is above you adds 5% of that, each level below takes away 1 / zero_difference of it, down to 0 at the gray (trivial)
## line; elites and bosses are worth elite_multiplier (x2).


static func _rules() -> Dictionary:
	return PlayerStats.class_table().get("kill_xp", {})


## The number of levels below the player at which a mob stops giving XP (Classic's "zero difference").
static func zero_difference(player_level: int) -> int:
	var zd := 5
	for step: Array in _rules().get("zero_difference", [[1, 5]]):
		if player_level >= int(step[0]):
			zd = int(step[1])
	return zd


## A mob this far below the player is gray: trivial, worth no XP.
static func is_gray(mob_level: int, player_level: int) -> bool:
	return player_level - mob_level >= zero_difference(player_level)


## XP for killing a level `mob_level` enemy at `player_level` (elite: x elite_multiplier).
static func for_kill(player_level: int, mob_level: int, elite := false) -> float:
	var r := _rules()
	var base := float(r.get("base", 45.0)) + float(r.get("per_level", 5.0)) * player_level
	var xp := base
	if mob_level > player_level:
		xp = base * (1.0 + float(r.get("higher_per_level", 0.05)) * (mob_level - player_level))
	elif mob_level < player_level:
		xp = base * maxf(1.0 - float(player_level - mob_level) / zero_difference(player_level), 0.0)
	if elite:
		xp *= float(r.get("elite_multiplier", 2.0))
	return roundf(xp)


## What a same-level kill is worth at `level` (quests are priced in these).
static func same_level(level: int) -> float:
	return for_kill(level, level)
