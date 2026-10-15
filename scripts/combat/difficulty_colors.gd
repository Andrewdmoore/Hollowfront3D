class_name DifficultyColors
extends RefCounted
## Classic-MMO difficulty colour for an enemy level relative to the player's (ported verbatim from the 2D project).

const EVEN_RANGE := 2      ## within +/- this of the player: yellow (even match)
const DANGEROUS_DIFF := 5  ## at or above this: red (dangerous)

const COLOR_TRIVIAL := Color(0.6, 0.6, 0.6, 1)
const COLOR_EASY := Color(0.3, 0.9, 0.3, 1)
const COLOR_EVEN := Color(1.0, 1.0, 0.3, 1)
const COLOR_HARD := Color(1.0, 0.6, 0.1, 1)
const COLOR_DANGEROUS := Color(0.9, 0.2, 0.2, 1)


## Gray (trivial) exactly when the kill is worth no XP (KillXP: Classic's zero-difference line, wider as you level).
static func get_color(enemy_level: int, player_level: int) -> Color:
	var diff := enemy_level - player_level
	if KillXP.is_gray(enemy_level, player_level):
		return COLOR_TRIVIAL
	if diff >= DANGEROUS_DIFF:
		return COLOR_DANGEROUS
	if absi(diff) <= EVEN_RANGE:
		return COLOR_EVEN
	if diff < 0:
		return COLOR_EASY
	return COLOR_HARD
